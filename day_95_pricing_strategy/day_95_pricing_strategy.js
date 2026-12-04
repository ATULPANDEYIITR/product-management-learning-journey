"use strict";

const { EventEmitter } = require("node:events");
const { randomUUID } = require("node:crypto");

class PricingError extends Error {
    constructor(message) {
        super(message);
        this.name = "PricingError";
    }
}

const Strategy = Object.freeze({
    COST_PLUS: "cost_plus",
    VALUE_BASED: "value_based",
    COMPETITIVE: "competitive",
    FREEMIUM: "freemium",
    SUBSCRIPTION: "subscription",
    USAGE_BASED: "usage_based"
});

function assertFiniteNonNegative(value, name) {
    if (typeof value !== "number" ||
        !Number.isFinite(value) ||
        value < 0) {
        throw new PricingError(`${name} must be a finite nonnegative number.`);
    }
}

function roundMoney(value) {
    return Math.round((value + Number.EPSILON) * 100) / 100;
}

class Product {
    constructor({
        id,
        name,
        unitCost,
        perceivedValue,
        competitorPrices = [],
        currency = "INR"
    }) {
        if (!id || !name || typeof id !== "string" || typeof name !== "string") {
            throw new PricingError("Product ID and name are required.");
        }

        assertFiniteNonNegative(unitCost, "Unit cost");
        assertFiniteNonNegative(perceivedValue, "Perceived value");

        if (!Array.isArray(competitorPrices) ||
            competitorPrices.some(p => !Number.isFinite(p) || p <= 0)) {
            throw new PricingError("Competitor prices must be positive numbers.");
        }

        if (!/^[A-Z]{3}$/.test(currency)) {
            throw new PricingError("Currency must be a three-letter uppercase code.");
        }

        this.id = id;
        this.name = name;
        this.unitCost = unitCost;
        this.perceivedValue = perceivedValue;
        this.competitorPrices = Object.freeze([...competitorPrices]);
        this.currency = currency;
        Object.freeze(this);
    }
}

class PricingPolicy {
    static costPlus(product, markupPercent) {
        assertFiniteNonNegative(markupPercent, "Markup");

        const price = product.unitCost * (1 + markupPercent / 100);

        return {
            strategy: Strategy.COST_PLUS,
            price: roundMoney(price),
            currency: product.currency,
            details: {
                markupPercent,
                unitCost: product.unitCost,
                grossMarginPercent: price > 0
                    ? roundMoney((price - product.unitCost) / price * 100)
                    : null
            }
        };
    }

    static valueBased(product, capturePercent) {
        if (!Number.isFinite(capturePercent) ||
            capturePercent < 0 || capturePercent > 100) {
            throw new PricingError("Value capture must be between 0 and 100.");
        }

        const price = product.perceivedValue * capturePercent / 100;

        return {
            strategy: Strategy.VALUE_BASED,
            price: roundMoney(price),
            currency: product.currency,
            details: {
                perceivedValue: product.perceivedValue,
                capturePercent,
                customerRetainedValue: roundMoney(
                    product.perceivedValue - price
                )
            }
        };
    }

    static competitive(product, adjustmentPercent = 0) {
        if (product.competitorPrices.length === 0) {
            throw new PricingError("Competitor data is required.");
        }

        if (!Number.isFinite(adjustmentPercent)) {
            throw new PricingError("Adjustment must be finite.");
        }

        const sorted = [...product.competitorPrices].sort((a, b) => a - b);
        const middle = Math.floor(sorted.length / 2);
        const median = sorted.length % 2
            ? sorted[middle]
            : (sorted[middle - 1] + sorted[middle]) / 2;

        return {
            strategy: Strategy.COMPETITIVE,
            price: roundMoney(median * (1 + adjustmentPercent / 100)),
            currency: product.currency,
            details: {
                competitorMedian: median,
                competitorRange: [sorted[0], sorted[sorted.length - 1]],
                adjustmentPercent
            }
        };
    }

    static freemium(product, premiumPrice, freeLimit, premiumLimit) {
        assertFiniteNonNegative(premiumPrice, "Premium price");

        if (premiumPrice === 0 ||
            !Number.isSafeInteger(freeLimit) ||
            !Number.isSafeInteger(premiumLimit) ||
            freeLimit < 0 || premiumLimit <= freeLimit) {
            throw new PricingError("Invalid freemium tier configuration.");
        }

        return {
            strategy: Strategy.FREEMIUM,
            price: roundMoney(premiumPrice),
            currency: product.currency,
            details: {
                freeTierPrice: 0,
                freeUsageLimit: freeLimit,
                premiumUsageLimit: premiumLimit
            }
        };
    }

    static subscription(
        product,
        monthlyPrice,
        period = "monthly",
        annualDiscountPercent = 0
    ) {
        assertFiniteNonNegative(monthlyPrice, "Monthly price");

        if (monthlyPrice === 0 ||
            !["monthly", "annual"].includes(period) ||
            !Number.isFinite(annualDiscountPercent) ||
            annualDiscountPercent < 0 || annualDiscountPercent >= 100) {
            throw new PricingError("Invalid subscription configuration.");
        }

        const price = period === "annual"
            ? monthlyPrice * 12 * (1 - annualDiscountPercent / 100)
            : monthlyPrice;

        return {
            strategy: Strategy.SUBSCRIPTION,
            price: roundMoney(price),
            currency: product.currency,
            details: {
                billingPeriod: period,
                annualDiscountPercent:
                    period === "annual" ? annualDiscountPercent : 0,
                monthlyEquivalent: roundMoney(
                    period === "annual" ? price / 12 : price
                )
            }
        };
    }

    static usageBased(
        product,
        units,
        rate,
        includedUnits = 0,
        minimumCharge = 0
    ) {
        for (const [name, value] of Object.entries({
            units, rate, includedUnits, minimumCharge
        })) {
            assertFiniteNonNegative(value, name);
        }

        if (!Number.isSafeInteger(units) ||
            !Number.isSafeInteger(includedUnits)) {
            throw new PricingError("Usage quantities must be integers.");
        }

        const billableUnits = Math.max(0, units - includedUnits);
        const variableCharge = billableUnits * rate;
        const total = Math.max(variableCharge, minimumCharge);

        return {
            strategy: Strategy.USAGE_BASED,
            price: roundMoney(total),
            currency: product.currency,
            details: {
                units,
                includedUnits,
                billableUnits,
                rate,
                variableCharge: roundMoney(variableCharge),
                minimumCharge
            }
        };
    }
}

class PricingEventBus extends EventEmitter {
    publish(eventName, payload) {
        this.emit(eventName, Object.freeze({
            eventId: randomUUID(),
            occurredAt: new Date().toISOString(),
            ...payload
        }));
    }
}

class PricingRepository {
    #records = new Map();

    save(product, result) {
        const key = `${product.id}:${result.strategy}`;
        const record = Object.freeze({
            productId: product.id,
            productName: product.name,
            ...result,
            updatedAt: new Date().toISOString()
        });

        this.#records.set(key, record);
        return record;
    }

    find(productId, strategy) {
        return this.#records.get(`${productId}:${strategy}`) ?? null;
    }

    list() {
        return [...this.#records.values()];
    }
}

class PricingWorkflow {
    constructor(repository, events) {
        this.repository = repository;
        this.events = events;
    }

    async evaluate(product, strategy, parameters) {
        // Yield asynchronously so the workflow can be integrated with
        // external market-data and approval services.
        await Promise.resolve();

        const policies = {
            [Strategy.COST_PLUS]: () =>
                PricingPolicy.costPlus(product, parameters.markupPercent),

            [Strategy.VALUE_BASED]: () =>
                PricingPolicy.valueBased(product, parameters.capturePercent),

            [Strategy.COMPETITIVE]: () =>
                PricingPolicy.competitive(product, parameters.adjustmentPercent),

            [Strategy.FREEMIUM]: () =>
                PricingPolicy.freemium(
                    product,
                    parameters.premiumPrice,
                    parameters.freeLimit,
                    parameters.premiumLimit
                ),

            [Strategy.SUBSCRIPTION]: () =>
                PricingPolicy.subscription(
                    product,
                    parameters.monthlyPrice,
                    parameters.period,
                    parameters.annualDiscountPercent
                ),

            [Strategy.USAGE_BASED]: () =>
                PricingPolicy.usageBased(
                    product,
                    parameters.units,
                    parameters.rate,
                    parameters.includedUnits,
                    parameters.minimumCharge
                )
        };

        const policy = policies[strategy];
        if (!policy) {
            throw new PricingError(`Unsupported strategy: ${strategy}`);
        }

        try {
            const result = policy();

            if (!Number.isFinite(result.price) || result.price < 0) {
                throw new PricingError("Policy returned an invalid price.");
            }

            const saved = this.repository.save(product, result);

            this.events.publish("price.evaluated", {
                productId: product.id,
                strategy,
                price: saved.price,
                currency: saved.currency
            });

            return saved;
        } catch (error) {
            this.events.publish("price.failed", {
                productId: product.id,
                strategy,
                error: error.message
            });
            throw error;
        }
    }
}

class DemandModel {
    static calculate({
        potentialCustomers,
        conversionRate,
        price,
        variableCost,
        fixedCost
    }) {
        if (!Number.isSafeInteger(potentialCustomers) ||
            potentialCustomers < 0 ||
            !Number.isFinite(conversionRate) ||
            conversionRate < 0 || conversionRate > 1) {
            throw new PricingError("Invalid demand assumptions.");
        }

        for (const [name, value] of Object.entries({
            price, variableCost, fixedCost
        })) {
            assertFiniteNonNegative(value, name);
        }

        const customers = Math.floor(
            potentialCustomers * conversionRate
        );

        const revenue = customers * price;
        const expenses = customers * variableCost;
        const contribution = price - variableCost;

        return {
            customers,
            revenue: roundMoney(revenue),
            variableExpenses: roundMoney(expenses),
            fixedCost,
            profit: roundMoney(revenue - expenses - fixedCost),
            breakEvenCustomers: contribution > 0
                ? Math.ceil(fixedCost / contribution)
                : null
        };
    }
}

async function run() {
    const events = new PricingEventBus();
    const repository = new PricingRepository();
    const workflow = new PricingWorkflow(repository, events);

    events.on("price.evaluated", event => {
        console.log("PRICE EVALUATED:", event);
    });

    events.on("price.failed", event => {
        console.error("PRICE FAILED:", event);
    });

    const product = new Product({
        id: "SAAS-001",
        name: "Business Intelligence Platform",
        unitCost: 450,
        perceivedValue: 5000,
        competitorPrices: [999, 1299, 1499, 1799]
    });

    const scenarios = [
        [Strategy.COST_PLUS, { markupPercent: 50 }],
        [Strategy.VALUE_BASED, { capturePercent: 25 }],
        [Strategy.COMPETITIVE, { adjustmentPercent: -5 }],
        [Strategy.FREEMIUM, {
            premiumPrice: 999,
            freeLimit: 100,
            premiumLimit: 5000
        }],
        [Strategy.SUBSCRIPTION, {
            monthlyPrice: 1200,
            period: "annual",
            annualDiscountPercent: 15
        }],
        [Strategy.USAGE_BASED, {
            units: 2500,
            rate: 0.8,
            includedUnits: 500,
            minimumCharge: 100
        }]
    ];

    for (const [strategy, parameters] of scenarios) {
        const result = await workflow.evaluate(
            product,
            strategy,
            parameters
        );
        console.log("SAVED PRICE:", result.price, result.currency);
    }

    console.log("\nDemand analysis:");
    console.log(DemandModel.calculate({
        potentialCustomers: 10000,
        conversionRate: 0.08,
        price: 1200,
        variableCost: 350,
        fixedCost: 250000
    }));

    console.log("\nPublished pricing records:", repository.list().length);

    try {
        await workflow.evaluate(product, Strategy.USAGE_BASED, {
            units: -10,
            rate: 2
        });
    } catch (error) {
        console.log("Expected validation failure:", error.message);
    }
}

run().catch(error => {
    console.error("Application failure:", error.message);
    process.exitCode = 1;
});
