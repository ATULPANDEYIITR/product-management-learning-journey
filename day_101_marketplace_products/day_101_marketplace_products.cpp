#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <optional>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

/*
 * Marketplace Products: C++17 Matching and Liquidity Engine.
 *
 * Features:
 * - Domain modeling.
 * - Supply and demand.
 * - Price-time priority matching.
 * - Inventory management.
 * - Order state transitions.
 * - Commission calculation.
 * - GMV and marketplace metrics.
 * - Idempotent matching commands.
 * - Protected state transitions.
 */

using namespace std;

enum class OrderStatus {
    Open,
    PartiallyFilled,
    Filled,
    Cancelled,
    Expired
};

string statusName(OrderStatus status) {
    switch (status) {
        case OrderStatus::Open: return "OPEN";
        case OrderStatus::PartiallyFilled: return "PARTIAL";
        case OrderStatus::Filled: return "FILLED";
        case OrderStatus::Cancelled: return "CANCELLED";
        case OrderStatus::Expired: return "EXPIRED";
    }

    return "UNKNOWN";
}

class MarketplaceException : public runtime_error {
public:
    explicit MarketplaceException(const string& message)
        : runtime_error(message) {}
};

struct Seller {
    int id;
    string name;
    bool active = true;
};

struct Buyer {
    int id;
    string name;
    bool active = true;
};

struct Product {
    int id;
    string name;
    string category;
};

struct Listing {
    int id;
    int sellerId;
    int productId;
    double price;
    int available;
    long long createdAt;
    bool active = true;
};

struct PurchaseOrder {
    int id;
    int buyerId;
    int productId;
    double maximumPrice;
    int requested;
    int remaining;
    OrderStatus status = OrderStatus::Open;
    long long expiresAt;
};

struct Trade {
    int id;
    int orderId;
    int listingId;
    int buyerId;
    int sellerId;
    int quantity;
    double unitPrice;
    double gross;
    double fee;
    double payout;
};

struct Metrics {
    int supply = 0;
    int demand = 0;
    int trades = 0;
    int unitsTraded = 0;
    double gmv = 0.0;
    double revenue = 0.0;
    double sellerPayout = 0.0;
    double takeRate = 0.0;
    double fillRate = 0.0;
};

class Marketplace {
private:
    unordered_map<int, Seller> sellers;
    unordered_map<int, Buyer> buyers;
    unordered_map<int, Product> products;
    unordered_map<int, Listing> listings;
    unordered_map<int, PurchaseOrder> orders;

    vector<Trade> trades;
    unordered_set<string> processedCommands;

    int nextSellerId = 1;
    int nextBuyerId = 1;
    int nextProductId = 1;
    int nextListingId = 1;
    int nextOrderId = 1;
    int nextTradeId = 1;

    double commissionRate;

    static void validatePositive(int value, const string& field) {
        if (value <= 0) {
            throw MarketplaceException(
                field + " must be positive"
            );
        }
    }

    static void validatePrice(double value) {
        if (!isfinite(value) || value <= 0) {
            throw MarketplaceException(
                "Price must be finite and positive"
            );
        }
    }

    static double roundMoney(double value) {
        return round(value * 100.0) / 100.0;
    }

    void validateOrderState(const PurchaseOrder& order) const {
        if (
            order.status != OrderStatus::Open &&
            order.status != OrderStatus::PartiallyFilled
        ) {
            throw MarketplaceException(
                "Order is not eligible for matching"
            );
        }
    }

public:
    explicit Marketplace(double rate = 0.10)
        : commissionRate(rate) {

        if (!isfinite(rate) || rate < 0 || rate > 1) {
            throw MarketplaceException(
                "Commission must be between zero and one"
            );
        }
    }

    int registerSeller(const string& name) {
        if (name.empty()) {
            throw MarketplaceException("Seller name required");
        }

        int id = nextSellerId++;

        sellers.emplace(
            id,
            Seller{id, name, true}
        );

        return id;
    }

    int registerBuyer(const string& name) {
        if (name.empty()) {
            throw MarketplaceException("Buyer name required");
        }

        int id = nextBuyerId++;

        buyers.emplace(
            id,
            Buyer{id, name, true}
        );

        return id;
    }

    int addProduct(
        const string& name,
        const string& category
    ) {
        if (name.empty() || category.empty()) {
            throw MarketplaceException(
                "Product name and category required"
            );
        }

        int id = nextProductId++;

        products.emplace(
            id,
            Product{id, name, category}
        );

        return id;
    }

    int createListing(
        int sellerId,
        int productId,
        double price,
        int quantity,
        long long timestamp
    ) {
        auto seller = sellers.find(sellerId);

        if (
            seller == sellers.end() ||
            !seller->second.active
        ) {
            throw MarketplaceException(
                "Seller unavailable"
            );
        }

        if (products.find(productId) == products.end()) {
            throw MarketplaceException("Unknown product");
        }

        validatePrice(price);
        validatePositive(quantity, "Quantity");

        int id = nextListingId++;

        listings.emplace(
            id,
            Listing{
                id,
                sellerId,
                productId,
                roundMoney(price),
                quantity,
                timestamp,
                true
            }
        );

        return id;
    }

    int placeOrder(
        int buyerId,
        int productId,
        double maximumPrice,
        int quantity,
        long long expiresAt
    ) {
        auto buyer = buyers.find(buyerId);

        if (
            buyer == buyers.end() ||
            !buyer->second.active
        ) {
            throw MarketplaceException(
                "Buyer unavailable"
            );
        }

        if (products.find(productId) == products.end()) {
            throw MarketplaceException("Unknown product");
        }

        validatePrice(maximumPrice);
        validatePositive(quantity, "Quantity");

        int id = nextOrderId++;

        orders.emplace(
            id,
            PurchaseOrder{
                id,
                buyerId,
                productId,
                roundMoney(maximumPrice),
                quantity,
                quantity,
                OrderStatus::Open,
                expiresAt
            }
        );

        return id;
    }

    vector<Trade> matchOrder(
        int orderId,
        const string& commandId,
        long long currentTime
    ) {
        auto orderIterator = orders.find(orderId);

        if (orderIterator == orders.end()) {
            throw MarketplaceException("Order not found");
        }

        if (commandId.empty()) {
            throw MarketplaceException(
                "Command identifier is required"
            );
        }

        if (processedCommands.count(commandId)) {
            return {};
        }

        PurchaseOrder& order = orderIterator->second;

        validateOrderState(order);

        if (currentTime >= order.expiresAt) {
            order.status = OrderStatus::Expired;
            return {};
        }

        vector<Listing*> candidates;

        for (auto& entry : listings) {
            Listing& listing = entry.second;

            auto seller = sellers.find(listing.sellerId);

            if (
                listing.productId == order.productId &&
                listing.available > 0 &&
                listing.active &&
                listing.price <= order.maximumPrice &&
                seller != sellers.end() &&
                seller->second.active &&
                listing.sellerId != order.buyerId
            ) {
                candidates.push_back(&listing);
            }
        }

        sort(
            candidates.begin(),
            candidates.end(),
            [](const Listing* a, const Listing* b) {
                if (a->price != b->price) {
                    return a->price < b->price;
                }

                if (a->createdAt != b->createdAt) {
                    return a->createdAt < b->createdAt;
                }

                return a->id < b->id;
            }
        );

        vector<Trade> executed;

        for (Listing* listing : candidates) {
            if (order.remaining == 0) {
                break;
            }

            int quantity = min(
                order.remaining,
                listing->available
            );

            double gross = roundMoney(
                listing->price * quantity
            );

            double fee = roundMoney(
                gross * commissionRate
            );

            double payout = roundMoney(gross - fee);

            Trade trade{
                nextTradeId++,
                order.id,
                listing->id,
                order.buyerId,
                listing->sellerId,
                quantity,
                listing->price,
                gross,
                fee,
                payout
            };

            // Inventory and demand are updated together.
            listing->available -= quantity;
            order.remaining -= quantity;

            if (listing->available == 0) {
                listing->active = false;
            }

            trades.push_back(trade);
            executed.push_back(trade);
        }

        if (order.remaining == 0) {
            order.status = OrderStatus::Filled;
        } else if (order.remaining < order.requested) {
            order.status = OrderStatus::PartiallyFilled;
        } else {
            order.status = OrderStatus::Open;
        }

        processedCommands.insert(commandId);

        return executed;
    }

    void cancelOrder(int orderId) {
        auto iterator = orders.find(orderId);

        if (iterator == orders.end()) {
            throw MarketplaceException("Order not found");
        }

        PurchaseOrder& order = iterator->second;

        validateOrderState(order);
        order.status = OrderStatus::Cancelled;
    }

    int getSupply(int productId) const {
        int total = 0;

        for (const auto& entry : listings) {
            const Listing& listing = entry.second;

            auto seller = sellers.find(listing.sellerId);

            if (
                listing.productId == productId &&
                listing.active &&
                seller != sellers.end() &&
                seller->second.active
            ) {
                total += listing.available;
            }
        }

        return total;
    }

    int getDemand(int productId) const {
        int total = 0;

        for (const auto& entry : orders) {
            const PurchaseOrder& order = entry.second;

            if (
                order.productId == productId &&
                (
                    order.status == OrderStatus::Open ||
                    order.status == OrderStatus::PartiallyFilled
                )
            ) {
                total += order.remaining;
            }
        }

        return total;
    }

    Metrics calculateMetrics() const {
        Metrics metrics;

        metrics.trades = static_cast<int>(trades.size());

        int totalRequested = 0;

        for (const auto& entry : orders) {
            totalRequested += entry.second.requested;
        }

        for (const Trade& trade : trades) {
            metrics.gmv += trade.gross;
            metrics.revenue += trade.fee;
            metrics.unitsTraded += trade.quantity;
        }

        metrics.sellerPayout =
            roundMoney(metrics.gmv - metrics.revenue);

        if (metrics.gmv > 0) {
            metrics.takeRate =
                metrics.revenue / metrics.gmv;
        }

        if (totalRequested > 0) {
            metrics.fillRate =
                static_cast<double>(metrics.unitsTraded)
                / totalRequested;
        }

        for (const auto& entry : products) {
            metrics.supply += getSupply(entry.first);
            metrics.demand += getDemand(entry.first);
        }

        metrics.gmv = roundMoney(metrics.gmv);
        metrics.revenue = roundMoney(metrics.revenue);

        return metrics;
    }

    void printReport() const {
        Metrics m = calculateMetrics();

        cout << fixed << setprecision(2);

        cout << "\nMARKETPLACE REPORT\n";
        cout << "-----------------------------\n";
        cout << "Supply: " << m.supply << '\n';
        cout << "Demand: " << m.demand << '\n';
        cout << "Trades: " << m.trades << '\n';
        cout << "Units traded: " << m.unitsTraded << '\n';
        cout << "GMV: " << m.gmv << '\n';
        cout << "Platform revenue: " << m.revenue << '\n';
        cout << "Seller payout: " << m.sellerPayout << '\n';
        cout << "Effective take rate: "
             << m.takeRate * 100 << "%\n";
        cout << "Fill rate: "
             << m.fillRate * 100 << "%\n";
    }

    void printOrders() const {
        for (const auto& entry : orders) {
            const PurchaseOrder& order = entry.second;

            cout << "Order " << order.id
                 << ": " << statusName(order.status)
                 << ", remaining=" << order.remaining
                 << '\n';
        }
    }
};

int main() {
    try {
        Marketplace market(0.08);

        int sellerA = market.registerSeller(
            "Technology Supplies"
        );

        int sellerB = market.registerSeller(
            "Enterprise Systems"
        );

        int buyer = market.registerBuyer(
            "Corporate Buyer"
        );

        int laptop = market.addProduct(
            "Enterprise Laptop",
            "Electronics"
        );

        market.createListing(
            sellerA,
            laptop,
            45000.00,
            10,
            100
        );

        market.createListing(
            sellerB,
            laptop,
            43000.00,
            5,
            90
        );

        int order = market.placeOrder(
            buyer,
            laptop,
            46000.00,
            8,
            10000
        );

        cout << "INITIAL MARKET STATE\n";
        cout << "Supply: "
             << market.getSupply(laptop) << '\n';

        cout << "Demand: "
             << market.getDemand(laptop) << '\n';

        vector<Trade> trades = market.matchOrder(
            order,
            "command-001",
            1000
        );

        cout << "\nEXECUTED TRADES\n";

        for (const Trade& trade : trades) {
            cout << "Trade " << trade.id
                 << " | quantity=" << trade.quantity
                 << " | price=" << trade.unitPrice
                 << " | GMV=" << trade.gross
                 << " | fee=" << trade.fee
                 << " | payout=" << trade.payout
                 << '\n';
        }

        // Repeated command does not execute duplicate trades.
        auto duplicate = market.matchOrder(
            order,
            "command-001",
            1000
        );

        if (duplicate.empty()) {
            cout << "\nDuplicate command safely ignored.\n";
        }

        market.printOrders();
        market.printReport();

        return 0;

    } catch (const exception& error) {
        cerr << "Marketplace error: "
             << error.what() << '\n';

        return 1;
    }
}
