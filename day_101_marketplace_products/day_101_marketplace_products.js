"use strict";

/*
 * Marketplace Products
 *
 * Event-driven marketplace engine covering:
 * - Supply and demand.
 * - Listings and purchase orders.
 * - Price-time matching.
 * - Inventory reservation.
 * - Order lifecycle.
 * - Platform commission and seller payouts.
 * - Liquidity and financial metrics.
 * - Event processing and idempotency.
 *
 * Runtime: Node.js 18+
 */

const { EventEmitter } = require("node:events");
const crypto = require("node:crypto");

class MarketplaceError extends Error {
    constructor(message, code) {
        super(message);
        this.name = "MarketplaceError";
        this.code = code;
    }
}

const OrderStatus = Object.freeze({
    OPEN: "OPEN",
    PARTIAL: "PARTIAL",
    FILLED: "FILLED",
    CANCELLED: "CANCELLED",
    EXPIRED: "EXPIRED"
});

function requirePositiveInteger(value, field) {
    if (!Number.isSafeInteger(value) || value <= 0) {
        throw new MarketplaceError(
            `${field} must be a positive safe integer`,
            "INVALID_INPUT"
        );
    }
}

function requireMoney(value, field) {
    if (
        typeof value !== "number" ||
        !Number.isFinite(value) ||
        value <= 0
    ) {
        throw new MarketplaceError(
            `${field} must be a finite positive number`,
            "INVALID_PRICE"
        );
    }
}

function roundMoney(value) {
    return Math.round((value + Number.EPSILON) * 100) / 100;
}

class Marketplace extends EventEmitter {
    constructor({ takeRate = 0.10 } = {}) {
        super();

        if (
            !Number.isFinite(takeRate) ||
            takeRate < 0 ||
            takeRate > 1
        ) {
            throw new MarketplaceError(
                "Take rate must be between zero and one",
                "INVALID_TAKE_RATE"
            );
        }

        this.takeRate = takeRate;

        this.sellers = new Map();
        this.buyers = new Map();
        this.products = new Map();
        this.listings = new Map();
        this.orders = new Map();
        this.trades = new Map();

        this.processedCommands = new Set();
        this.events = [];
        this.nextSequence = 1;
    }

    createId(prefix) {
        return `${prefix}_${crypto.randomUUID()}`;
    }

    emitDomainEvent(type, payload) {
        const event = Object.freeze({
            sequence: this.nextSequence++,
            type,
            occurredAt: new Date().toISOString(),
            payload: Object.freeze({ ...payload })
        });

        this.events.push(event);
        this.emit(type, event);

        return event;
    }

    registerSeller(name) {
        if (typeof name !== "string" || !name.trim()) {
            throw new MarketplaceError(
                "Seller name is required",
                "INVALID_SELLER"
            );
        }

        const seller = {
            id: this.createId("seller"),
            name: name.trim(),
            active: true
        };

        this.sellers.set(seller.id, seller);
        this.emitDomainEvent("seller.registered", {
            sellerId: seller.id
        });

        return seller;
    }

    registerBuyer(name) {
        if (typeof name !== "string" || !name.trim()) {
            throw new MarketplaceError(
                "Buyer name is required",
                "INVALID_BUYER"
            );
        }

        const buyer = {
            id: this.createId("buyer"),
            name: name.trim(),
            active: true
        };

        this.buyers.set(buyer.id, buyer);
        this.emitDomainEvent("buyer.registered", {
            buyerId: buyer.id
        });

        return buyer;
    }

    addProduct(name, category) {
        if (
            typeof name !== "string" ||
            !name.trim() ||
            typeof category !== "string" ||
            !category.trim()
        ) {
            throw new MarketplaceError(
                "Product name and category are required",
                "INVALID_PRODUCT"
            );
        }

        const product = {
            id: this.createId("product"),
            name: name.trim(),
            category: category.trim()
        };

        this.products.set(product.id, product);
        return product;
    }

    createListing({
        sellerId,
        productId,
        price,
        quantity
    }) {
        const seller = this.sellers.get(sellerId);

        if (!seller || !seller.active) {
            throw new MarketplaceError(
                "Seller is unavailable",
                "SELLER_UNAVAILABLE"
            );
        }

        if (!this.products.has(productId)) {
            throw new MarketplaceError(
                "Product does not exist",
                "PRODUCT_NOT_FOUND"
            );
        }

        requireMoney(price, "price");
        requirePositiveInteger(quantity, "quantity");

        const listing = {
            id: this.createId("listing"),
            sellerId,
            productId,
            price: roundMoney(price),
            available: quantity,
            status: "ACTIVE",
            createdAt: Date.now()
        };

        this.listings.set(listing.id, listing);

        this.emitDomainEvent("listing.created", {
            listingId: listing.id,
            productId,
            quantity,
            price: listing.price
        });

        return listing;
    }

    placeOrder({
        buyerId,
        productId,
        maximumPrice,
        quantity,
        ttlMilliseconds = 3600000
    }) {
        const buyer = this.buyers.get(buyerId);

        if (!buyer || !buyer.active) {
            throw new MarketplaceError(
                "Buyer is unavailable",
                "BUYER_UNAVAILABLE"
            );
        }

        if (!this.products.has(productId)) {
            throw new MarketplaceError(
                "Product does not exist",
                "PRODUCT_NOT_FOUND"
            );
        }

        requireMoney(maximumPrice, "maximumPrice");
        requirePositiveInteger(quantity, "quantity");
        requirePositiveInteger(ttlMilliseconds, "ttlMilliseconds");

        const now = Date.now();

        const order = {
            id: this.createId("order"),
            buyerId,
            productId,
            maximumPrice: roundMoney(maximumPrice),
            requested: quantity,
            remaining: quantity,
            status: OrderStatus.OPEN,
            createdAt: now,
            expiresAt: now + ttlMilliseconds
        };

        this.orders.set(order.id, order);

        this.emitDomainEvent("order.placed", {
            orderId: order.id,
            productId,
            quantity
        });

        return order;
    }

    getEligibleListings(order) {
        return [...this.listings.values()]
            .filter(listing => {
                const seller = this.sellers.get(listing.sellerId);

                return (
                    listing.productId === order.productId &&
                    listing.available > 0 &&
                    listing.status === "ACTIVE" &&
                    listing.price <= order.maximumPrice &&
                    seller?.active &&
                    listing.sellerId !== order.buyerId
                );
            })
            .sort((a, b) =>
                a.price - b.price ||
                a.createdAt - b.createdAt ||
                a.id.localeCompare(b.id)
            );
    }

    executeMatch(orderId, commandId) {
        const order = this.orders.get(orderId);

        if (!order) {
            throw new MarketplaceError(
                "Order not found",
                "ORDER_NOT_FOUND"
            );
        }

        if (this.processedCommands.has(commandId)) {
            return [];
        }

        if (
            order.status !== OrderStatus.OPEN &&
            order.status !== OrderStatus.PARTIAL
        ) {
            throw new MarketplaceError(
                "Order is not matchable",
                "INVALID_ORDER_STATE"
            );
        }

        if (Date.now() >= order.expiresAt) {
            order.status = OrderStatus.EXPIRED;

            this.emitDomainEvent("order.expired", {
                orderId
            });

            return [];
        }

        const candidates = this.getEligibleListings(order);
        const executed = [];

        for (const listing of candidates) {
            if (order.remaining === 0) break;

            const quantity = Math.min(
                listing.available,
                order.remaining
            );

            const gross = roundMoney(listing.price * quantity);
            const fee = roundMoney(gross * this.takeRate);
            const payout = roundMoney(gross - fee);

            const trade = Object.freeze({
                id: this.createId("trade"),
                orderId,
                listingId: listing.id,
                buyerId: order.buyerId,
                sellerId: listing.sellerId,
                productId: order.productId,
                quantity,
                unitPrice: listing.price,
                gross,
                fee,
                payout,
                executedAt: new Date().toISOString()
            });

            // JavaScript's synchronous execution keeps this in-memory
            // state transition atomic within a single event-loop turn.
            listing.available -= quantity;
            order.remaining -= quantity;

            if (listing.available === 0) {
                listing.status = "SOLD_OUT";
            }

            this.trades.set(trade.id, trade);
            executed.push(trade);

            this.emitDomainEvent("trade.executed", {
                tradeId: trade.id,
                orderId,
                quantity,
                gross,
                fee
            });
        }

        order.status = order.remaining === 0
            ? OrderStatus.FILLED
            : order.remaining < order.requested
                ? OrderStatus.PARTIAL
                : OrderStatus.OPEN;

        this.processedCommands.add(commandId);

        this.emitDomainEvent("order.matching_completed", {
            orderId,
            remaining: order.remaining,
            status: order.status
        });

        return executed;
    }

    cancelOrder(orderId) {
        const order = this.orders.get(orderId);

        if (!order) {
            throw new MarketplaceError(
                "Order not found",
                "ORDER_NOT_FOUND"
            );
        }

        if (
            order.status !== OrderStatus.OPEN &&
            order.status !== OrderStatus.PARTIAL
        ) {
            throw new MarketplaceError(
                "Order cannot be cancelled",
                "INVALID_ORDER_STATE"
            );
        }

        order.status = OrderStatus.CANCELLED;

        this.emitDomainEvent("order.cancelled", {
            orderId
        });
    }

    getSupply(productId) {
        return [...this.listings.values()]
            .filter(listing =>
                listing.productId === productId &&
                listing.status === "ACTIVE" &&
                this.sellers.get(listing.sellerId)?.active
            )
            .reduce((total, listing) =>
                total + listing.available, 0
            );
    }

    getDemand(productId) {
        return [...this.orders.values()]
            .filter(order =>
                order.productId === productId &&
                [OrderStatus.OPEN, OrderStatus.PARTIAL]
                    .includes(order.status) &&
                order.expiresAt > Date.now()
            )
            .reduce((total, order) =>
                total + order.remaining, 0
            );
    }

    calculateMetrics() {
        const trades = [...this.trades.values()];

        const gmv = roundMoney(
            trades.reduce((sum, trade) => sum + trade.gross, 0)
        );

        const revenue = roundMoney(
            trades.reduce((sum, trade) => sum + trade.fee, 0)
        );

        const units = trades.reduce(
            (sum, trade) => sum + trade.quantity, 0
        );

        const requested = [...this.orders.values()]
            .reduce((sum, order) => sum + order.requested, 0);

        const filledOrders = new Set(
            trades.map(trade => trade.orderId)
        );

        return Object.freeze({
            sellers: [...this.sellers.values()]
                .filter(seller => seller.active).length,

            buyers: [...this.buyers.values()]
                .filter(buyer => buyer.active).length,

            listings: [...this.listings.values()]
                .filter(listing => listing.status === "ACTIVE").length,

            supply: [...this.products.keys()]
                .reduce((sum, id) => sum + this.getSupply(id), 0),

            demand: [...this.products.keys()]
                .reduce((sum, id) => sum + this.getDemand(id), 0),

            trades: trades.length,
            units,
            gmv,
            platformRevenue: revenue,
            sellerPayout: roundMoney(gmv - revenue),
            effectiveTakeRate: gmv === 0 ? 0 : revenue / gmv,
            fillRate: requested === 0 ? 0 : units / requested,
            averageOrderValue: filledOrders.size === 0
                ? 0
                : gmv / filledOrders.size
        });
    }

    getLiquidity(productId) {
        const supply = this.getSupply(productId);
        const demand = this.getDemand(productId);

        const matchedVolume = Math.min(supply, demand);

        return Object.freeze({
            supply,
            demand,
            matchedVolume,
            supplyDemandRatio: demand === 0
                ? null
                : supply / demand,
            indicativeFillCapacity: demand === 0
                ? 1
                : matchedVolume / demand
        });
    }
}

function runDemo() {
    const market = new Marketplace({ takeRate: 0.08 });

    market.on("trade.executed", event => {
        console.log(
            `Trade executed: ${event.payload.quantity} units`
        );
    });

    const sellerA = market.registerSeller("Technology Supplies");
    const sellerB = market.registerSeller("Enterprise Systems");
    const buyer = market.registerBuyer("Corporate Buyer");

    const product = market.addProduct(
        "Enterprise Laptop",
        "Electronics"
    );

    market.createListing({
        sellerId: sellerA.id,
        productId: product.id,
        price: 45000,
        quantity: 10
    });

    market.createListing({
        sellerId: sellerB.id,
        productId: product.id,
        price: 43000,
        quantity: 5
    });

    const order = market.placeOrder({
        buyerId: buyer.id,
        productId: product.id,
        maximumPrice: 46000,
        quantity: 8
    });

    console.log("Liquidity:", market.getLiquidity(product.id));

    market.executeMatch(
        order.id,
        crypto.randomUUID()
    );

    console.log("Metrics:", market.calculateMetrics());
}

function runTests() {
    const market = new Marketplace({ takeRate: 0.10 });

    const seller = market.registerSeller("Seller");
    const buyer = market.registerBuyer("Buyer");
    const product = market.addProduct("Phone", "Electronics");

    market.createListing({
        sellerId: seller.id,
        productId: product.id,
        price: 100,
        quantity: 2
    });

    const order = market.placeOrder({
        buyerId: buyer.id,
        productId: product.id,
        maximumPrice: 120,
        quantity: 5
    });

    const commandId = "test-command-1";

    const first = market.executeMatch(order.id, commandId);
    const second = market.executeMatch(order.id, commandId);

    console.assert(first.length === 1);
    console.assert(second.length === 0);
    console.assert(order.remaining === 3);
    console.assert(order.status === OrderStatus.PARTIAL);
    console.assert(market.calculateMetrics().gmv === 200);
}

if (require.main === module) {
    runTests();
    runDemo();
}

module.exports = {
    Marketplace,
    MarketplaceError,
    OrderStatus
};
