import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.Instant;
import java.time.Duration;
import java.util.*;
import java.util.concurrent.locks.ReentrantLock;
import java.util.stream.Collectors;

/*
 * Marketplace Products: Enterprise Marketplace Management.
 *
 * Java 17 implementation:
 * - Immutable domain records.
 * - Repository-style in-memory storage.
 * - Explicit order state transitions.
 * - Seller and buyer eligibility.
 * - Price-time matching.
 * - Transactional inventory updates.
 * - Commission and payout calculation.
 * - Marketplace liquidity and performance metrics.
 * - Command idempotency.
 * - Validation and concurrency control.
 */

public class MarketplaceEnterprise {

    enum OrderStatus {
        OPEN,
        PARTIALLY_FILLED,
        FILLED,
        CANCELLED,
        EXPIRED
    }

    enum ListingStatus {
        ACTIVE,
        PAUSED,
        SOLD_OUT
    }

    static class MarketplaceException extends RuntimeException {
        MarketplaceException(String message) {
            super(message);
        }
    }

    record Seller(
        String id,
        String name,
        boolean active
    ) {}

    record Buyer(
        String id,
        String name,
        boolean active
    ) {}

    record Product(
        String id,
        String name,
        String category
    ) {}

    record Trade(
        String id,
        String orderId,
        String listingId,
        String buyerId,
        String sellerId,
        String productId,
        int quantity,
        BigDecimal unitPrice,
        BigDecimal grossValue,
        BigDecimal platformFee,
        BigDecimal sellerPayout,
        Instant executedAt
    ) {}

    record MarketplaceMetrics(
        int activeSellers,
        int activeBuyers,
        int activeListings,
        int supply,
        int demand,
        int tradeCount,
        int unitsTraded,
        BigDecimal gmv,
        BigDecimal revenue,
        BigDecimal sellerPayout,
        BigDecimal effectiveTakeRate,
        BigDecimal fillRate,
        BigDecimal averageOrderValue
    ) {}

    static class Listing {
        private final String id;
        private final String sellerId;
        private final String productId;
        private final BigDecimal price;
        private int available;
        private ListingStatus status;
        private final Instant createdAt;

        Listing(
            String id,
            String sellerId,
            String productId,
            BigDecimal price,
            int quantity
        ) {
            this.id = id;
            this.sellerId = sellerId;
            this.productId = productId;
            this.price = price;
            this.available = quantity;
            this.status = ListingStatus.ACTIVE;
            this.createdAt = Instant.now();
        }

        void reduceInventory(int quantity) {
            if (quantity <= 0 || quantity > available) {
                throw new MarketplaceException(
                    "Invalid inventory reduction"
                );
            }

            available -= quantity;

            if (available == 0) {
                status = ListingStatus.SOLD_OUT;
            }
        }

        String id() { return id; }
        String sellerId() { return sellerId; }
        String productId() { return productId; }
        BigDecimal price() { return price; }
        int available() { return available; }
        ListingStatus status() { return status; }
        Instant createdAt() { return createdAt; }
    }

    static class PurchaseOrder {
        private final String id;
        private final String buyerId;
        private final String productId;
        private final BigDecimal maximumPrice;
        private final int requested;
        private int remaining;
        private OrderStatus status;
        private final Instant expiresAt;

        PurchaseOrder(
            String id,
            String buyerId,
            String productId,
            BigDecimal maximumPrice,
            int quantity,
            Instant expiresAt
        ) {
            this.id = id;
            this.buyerId = buyerId;
            this.productId = productId;
            this.maximumPrice = maximumPrice;
            this.requested = quantity;
            this.remaining = quantity;
            this.status = OrderStatus.OPEN;
            this.expiresAt = expiresAt;
        }

        void fill(int quantity) {
            if (
                quantity <= 0 ||
                quantity > remaining ||
                (
                    status != OrderStatus.OPEN &&
                    status != OrderStatus.PARTIALLY_FILLED
                )
            ) {
                throw new MarketplaceException(
                    "Invalid order fill transition"
                );
            }

            remaining -= quantity;

            status = remaining == 0
                ? OrderStatus.FILLED
                : OrderStatus.PARTIALLY_FILLED;
        }

        void expire() {
            if (
                status == OrderStatus.OPEN ||
                status == OrderStatus.PARTIALLY_FILLED
            ) {
                status = OrderStatus.EXPIRED;
            }
        }

        void cancel() {
            if (
                status != OrderStatus.OPEN &&
                status != OrderStatus.PARTIALLY_FILLED
            ) {
                throw new MarketplaceException(
                    "Order cannot be cancelled"
                );
            }

            status = OrderStatus.CANCELLED;
        }

        String id() { return id; }
        String buyerId() { return buyerId; }
        String productId() { return productId; }
        BigDecimal maximumPrice() { return maximumPrice; }
        int requested() { return requested; }
        int remaining() { return remaining; }
        OrderStatus status() { return status; }
        Instant expiresAt() { return expiresAt; }
    }

    static class MarketplaceService {

        private final Map<String, Seller> sellers =
            new HashMap<>();

        private final Map<String, Buyer> buyers =
            new HashMap<>();

        private final Map<String, Product> products =
            new HashMap<>();

        private final Map<String, Listing> listings =
            new HashMap<>();

        private final Map<String, PurchaseOrder> orders =
            new HashMap<>();

        private final List<Trade> trades =
            new ArrayList<>();

        private final Set<String> processedCommands =
            new HashSet<>();

        private final BigDecimal takeRate;

        private final ReentrantLock transactionLock =
            new ReentrantLock();

        MarketplaceService(BigDecimal takeRate) {
            if (
                takeRate == null ||
                takeRate.compareTo(BigDecimal.ZERO) < 0 ||
                takeRate.compareTo(BigDecimal.ONE) > 0
            ) {
                throw new MarketplaceException(
                    "Take rate must be between zero and one"
                );
            }

            this.takeRate = takeRate;
        }

        private String newId() {
            return UUID.randomUUID().toString();
        }

        private void validateName(String value, String field) {
            if (value == null || value.isBlank()) {
                throw new MarketplaceException(
                    field + " is required"
                );
            }
        }

        private void validateQuantity(int quantity) {
            if (quantity <= 0) {
                throw new MarketplaceException(
                    "Quantity must be positive"
                );
            }
        }

        private BigDecimal validatePrice(BigDecimal price) {
            if (
                price == null ||
                price.compareTo(BigDecimal.ZERO) <= 0
            ) {
                throw new MarketplaceException(
                    "Price must be positive"
                );
            }

            return price.setScale(2, RoundingMode.HALF_UP);
        }

        Seller registerSeller(String name) {
            validateName(name, "Seller name");

            Seller seller = new Seller(
                newId(),
                name.trim(),
                true
            );

            sellers.put(seller.id(), seller);
            return seller;
        }

        Buyer registerBuyer(String name) {
            validateName(name, "Buyer name");

            Buyer buyer = new Buyer(
                newId(),
                name.trim(),
                true
            );

            buyers.put(buyer.id(), buyer);
            return buyer;
        }

        Product addProduct(String name, String category) {
            validateName(name, "Product name");
            validateName(category, "Category");

            Product product = new Product(
                newId(),
                name.trim(),
                category.trim()
            );

            products.put(product.id(), product);
            return product;
        }

        Listing createListing(
            String sellerId,
            String productId,
            BigDecimal price,
            int quantity
        ) {
            Seller seller = sellers.get(sellerId);

            if (seller == null || !seller.active()) {
                throw new MarketplaceException(
                    "Seller is unavailable"
                );
            }

            if (!products.containsKey(productId)) {
                throw new MarketplaceException(
                    "Unknown product"
                );
            }

            validateQuantity(quantity);

            Listing listing = new Listing(
                newId(),
                sellerId,
                productId,
                validatePrice(price),
                quantity
            );

            listings.put(listing.id(), listing);
            return listing;
        }

        PurchaseOrder placeOrder(
            String buyerId,
            String productId,
            BigDecimal maximumPrice,
            int quantity,
            Duration validity
        ) {
            Buyer buyer = buyers.get(buyerId);

            if (buyer == null || !buyer.active()) {
                throw new MarketplaceException(
                    "Buyer is unavailable"
                );
            }

            if (!products.containsKey(productId)) {
                throw new MarketplaceException(
                    "Unknown product"
                );
            }

            validateQuantity(quantity);

            if (
                validity == null ||
                validity.isZero() ||
                validity.isNegative()
            ) {
                throw new MarketplaceException(
                    "Order validity must be positive"
                );
            }

            PurchaseOrder order = new PurchaseOrder(
                newId(),
                buyerId,
                productId,
                validatePrice(maximumPrice),
                quantity,
                Instant.now().plus(validity)
            );

            orders.put(order.id(), order);
            return order;
        }

        List<Trade> matchOrder(
            String orderId,
            String commandId
        ) {
            transactionLock.lock();

            try {
                PurchaseOrder order = orders.get(orderId);

                if (order == null) {
                    throw new MarketplaceException(
                        "Order not found"
                    );
                }

                if (
                    commandId == null ||
                    commandId.isBlank()
                ) {
                    throw new MarketplaceException(
                        "Command identifier required"
                    );
                }

                if (processedCommands.contains(commandId)) {
                    return List.of();
                }

                if (
                    order.status() != OrderStatus.OPEN &&
                    order.status() != OrderStatus.PARTIALLY_FILLED
                ) {
                    throw new MarketplaceException(
                        "Order is not matchable"
                    );
                }

                if (!Instant.now().isBefore(order.expiresAt())) {
                    order.expire();
                    return List.of();
                }

                List<Listing> candidates = listings.values()
                    .stream()
                    .filter(listing -> {
                        Seller seller = sellers.get(
                            listing.sellerId()
                        );

                        return (
                            listing.productId().equals(
                                order.productId()
                            ) &&
                            listing.status() == ListingStatus.ACTIVE &&
                            listing.available() > 0 &&
                            listing.price().compareTo(
                                order.maximumPrice()
                            ) <= 0 &&
                            seller != null &&
                            seller.active() &&
                            !listing.sellerId().equals(
                                order.buyerId()
                            )
                        );
                    })
                    .sorted(
                        Comparator
                            .comparing(Listing::price)
                            .thenComparing(Listing::createdAt)
                            .thenComparing(Listing::id)
                    )
                    .collect(Collectors.toList());

                List<Trade> executed = new ArrayList<>();

                for (Listing listing : candidates) {
                    if (order.remaining() == 0) {
                        break;
                    }

                    int quantity = Math.min(
                        listing.available(),
                        order.remaining()
                    );

                    BigDecimal gross = listing.price()
                        .multiply(BigDecimal.valueOf(quantity))
                        .setScale(2, RoundingMode.HALF_UP);

                    BigDecimal fee = gross.multiply(takeRate)
                        .setScale(2, RoundingMode.HALF_UP);

                    BigDecimal payout = gross.subtract(fee);

                    Trade trade = new Trade(
                        newId(),
                        order.id(),
                        listing.id(),
                        order.buyerId(),
                        listing.sellerId(),
                        order.productId(),
                        quantity,
                        listing.price(),
                        gross,
                        fee,
                        payout,
                        Instant.now()
                    );

                    // All state mutations are protected by one lock.
                    listing.reduceInventory(quantity);
                    order.fill(quantity);

                    trades.add(trade);
                    executed.add(trade);
                }

                processedCommands.add(commandId);

                return List.copyOf(executed);

            } finally {
                transactionLock.unlock();
            }
        }

        void cancelOrder(String orderId) {
            PurchaseOrder order = orders.get(orderId);

            if (order == null) {
                throw new MarketplaceException(
                    "Order not found"
                );
            }

            order.cancel();
        }

        int supply(String productId) {
            return listings.values()
                .stream()
                .filter(listing ->
                    listing.productId().equals(productId) &&
                    listing.status() == ListingStatus.ACTIVE &&
                    sellers.get(listing.sellerId()) != null &&
                    sellers.get(listing.sellerId()).active()
                )
                .mapToInt(Listing::available)
                .sum();
        }

        int demand(String productId) {
            Instant now = Instant.now();

            return orders.values()
                .stream()
                .filter(order ->
                    order.productId().equals(productId) &&
                    (
                        order.status() == OrderStatus.OPEN ||
                        order.status() ==
                            OrderStatus.PARTIALLY_FILLED
                    ) &&
                    now.isBefore(order.expiresAt())
                )
                .mapToInt(PurchaseOrder::remaining)
                .sum();
        }

        MarketplaceMetrics calculateMetrics() {
            BigDecimal gmv = trades.stream()
                .map(Trade::grossValue)
                .reduce(BigDecimal.ZERO, BigDecimal::add);

            BigDecimal revenue = trades.stream()
                .map(Trade::platformFee)
                .reduce(BigDecimal.ZERO, BigDecimal::add);

            int units = trades.stream()
                .mapToInt(Trade::quantity)
                .sum();

            int requested = orders.values()
                .stream()
                .mapToInt(PurchaseOrder::requested)
                .sum();

            int completedOrderCount = (int) trades.stream()
                .map(Trade::orderId)
                .distinct()
                .count();

            BigDecimal effectiveTakeRate =
                gmv.signum() == 0
                    ? BigDecimal.ZERO
                    : revenue.divide(
                        gmv,
                        6,
                        RoundingMode.HALF_UP
                    );

            BigDecimal fillRate =
                requested == 0
                    ? BigDecimal.ZERO
                    : BigDecimal.valueOf(units).divide(
                        BigDecimal.valueOf(requested),
                        6,
                        RoundingMode.HALF_UP
                    );

            BigDecimal averageOrderValue =
                completedOrderCount == 0
                    ? BigDecimal.ZERO
                    : gmv.divide(
                        BigDecimal.valueOf(completedOrderCount),
                        2,
                        RoundingMode.HALF_UP
                    );

            int totalSupply = products.keySet()
                .stream()
                .mapToInt(this::supply)
                .sum();

            int totalDemand = products.keySet()
                .stream()
                .mapToInt(this::demand)
                .sum();

            return new MarketplaceMetrics(
                (int) sellers.values().stream()
                    .filter(Seller::active).count(),

                (int) buyers.values().stream()
                    .filter(Buyer::active).count(),

                (int) listings.values().stream()
                    .filter(l ->
                        l.status() == ListingStatus.ACTIVE
                    ).count(),

                totalSupply,
                totalDemand,
                trades.size(),
                units,
                gmv.setScale(2, RoundingMode.HALF_UP),
                revenue.setScale(2, RoundingMode.HALF_UP),
                gmv.subtract(revenue).setScale(
                    2,
                    RoundingMode.HALF_UP
                ),
                effectiveTakeRate,
                fillRate,
                averageOrderValue
            );
        }

        void printReport() {
            MarketplaceMetrics m = calculateMetrics();

            System.out.println("\nENTERPRISE MARKETPLACE REPORT");
            System.out.println("----------------------------------");
            System.out.println("Active sellers: " + m.activeSellers());
            System.out.println("Active buyers: " + m.activeBuyers());
            System.out.println("Active listings: " + m.activeListings());
            System.out.println("Supply: " + m.supply());
            System.out.println("Demand: " + m.demand());
            System.out.println("Trades: " + m.tradeCount());
            System.out.println("Units traded: " + m.unitsTraded());
            System.out.println("GMV: " + m.gmv());
            System.out.println("Revenue: " + m.revenue());
            System.out.println("Seller payout: " + m.sellerPayout());
            System.out.println(
                "Take rate: " +
                m.effectiveTakeRate().multiply(
                    BigDecimal.valueOf(100)
                ) + "%"
            );
            System.out.println(
                "Fill rate: " +
                m.fillRate().multiply(
                    BigDecimal.valueOf(100)
                ) + "%"
            );
            System.out.println(
                "Average order value: " +
                m.averageOrderValue()
            );
        }
    }

    public static void main(String[] args) {
        try {
            MarketplaceService market =
                new MarketplaceService(
                    new BigDecimal("0.08")
                );

            Seller sellerA = market.registerSeller(
                "Technology Supplies"
            );

            Seller sellerB = market.registerSeller(
                "Enterprise Systems"
            );

            Buyer buyer = market.registerBuyer(
                "Corporate Buyer"
            );

            Product laptop = market.addProduct(
                "Enterprise Laptop",
                "Electronics"
            );

            market.createListing(
                sellerA.id(),
                laptop.id(),
                new BigDecimal("45000"),
                10
            );

            market.createListing(
                sellerB.id(),
                laptop.id(),
                new BigDecimal("43000"),
                5
            );

            PurchaseOrder order = market.placeOrder(
                buyer.id(),
                laptop.id(),
                new BigDecimal("46000"),
                8,
                Duration.ofHours(1)
            );

            System.out.println(
                "Initial supply: " +
                market.supply(laptop.id())
            );

            System.out.println(
                "Initial demand: " +
                market.demand(laptop.id())
            );

            List<Trade> executed = market.matchOrder(
                order.id(),
                "enterprise-command-001"
            );

            for (Trade trade : executed) {
                System.out.println(
                    "Trade: " + trade.quantity() +
                    " units, GMV=" + trade.grossValue() +
                    ", fee=" + trade.platformFee() +
                    ", payout=" + trade.sellerPayout()
                );
            }

            market.printReport();

        } catch (MarketplaceException exception) {
            System.err.println(
                "Marketplace operation failed: " +
                exception.getMessage()
            );

            System.exit(1);
        }
    }
}
