"use strict";

/*
 * Growth Product Management
 *
 * Event-driven growth measurement and experimentation engine.
 * Runtime: Node.js 18+
 * Dependencies: Node.js standard library only.
 */

const { EventEmitter } = require("node:events");
const { randomUUID } = require("node:crypto");

const Channel = Object.freeze({
    ORGANIC: "organic",
    PAID: "paid",
    REFERRAL: "referral",
    CONTENT: "content",
    PARTNERSHIP: "partnership"
});

const Lifecycle = Object.freeze({
    ACQUIRED: "acquired",
    ACTIVATED: "activated",
    RETAINED: "retained",
    PAYING: "paying",
    CHURNED: "churned"
});

const VALID_CHANNELS = new Set(Object.values(Channel));

function assertNumber(value, name, minimum = 0) {
    if (
        typeof value !== "number" ||
        !Number.isFinite(value) ||
        value < minimum
    ) {
        throw new TypeError(`${name} must be a finite number >= ${minimum}`);
    }
}

class User {
    constructor({ id, channel, signupAt = new Date() }) {
        if (!id || typeof id !== "string") {
            throw new TypeError("User ID must be a non-empty string.");
        }

        if (!VALID_CHANNELS.has(channel)) {
            throw new TypeError("Invalid acquisition channel.");
        }

        if (!(signupAt instanceof Date) || Number.isNaN(signupAt.getTime())) {
            throw new TypeError("Invalid signup date.");
        }

        this.id = id;
        this.channel = channel;
        this.signupAt = new Date(signupAt);
        this.activatedAt = null;
        this.lifecycle = Lifecycle.ACQUIRED;
        this.retentionDays = new Set();
        this.revenue = 0;
        this.referrals = new Set();
    }

    activate(date = new Date()) {
        if (this.lifecycle === Lifecycle.CHURNED) {
            throw new Error("Churned users cannot be activated.");
        }

        if (date < this.signupAt) {
            throw new Error("Activation cannot precede signup.");
        }

        this.activatedAt = new Date(date);
        this.lifecycle = Lifecycle.ACTIVATED;
    }

    retain(day) {
        assertNumber(day, "Retention day");

        if (!Number.isInteger(day)) {
            throw new TypeError("Retention day must be an integer.");
        }

        if (!this.activatedAt) {
            throw new Error("Activation is required before retention.");
        }

        this.retentionDays.add(day);
        this.lifecycle = Lifecycle.RETAINED;
    }

    purchase(amount) {
        assertNumber(amount, "Purchase amount");

        if (amount <= 0) {
            throw new RangeError("Purchase amount must be positive.");
        }

        if (this.lifecycle === Lifecycle.CHURNED) {
            throw new Error("Churned users cannot purchase.");
        }

        this.revenue += amount;
        this.lifecycle = Lifecycle.PAYING;
    }

    churn() {
        this.lifecycle = Lifecycle.CHURNED;
    }
}

class Experiment {
    constructor(name, hypothesis) {
        if (!name || !hypothesis) {
            throw new Error("Experiment name and hypothesis are required.");
        }

        this.id = randomUUID();
        this.name = name;
        this.hypothesis = hypothesis;
        this.groups = new Map();
        this.status = "running";
    }

    addGroup(name, visitors, conversions) {
        if (this.status !== "running") {
            throw new Error("Experiment is not running.");
        }

        if (!name || this.groups.has(name)) {
            throw new Error("Group name must be unique.");
        }

        assertNumber(visitors, "Visitors", 1);
        assertNumber(conversions, "Conversions");

        if (
            !Number.isInteger(visitors) ||
            !Number.isInteger(conversions) ||
            conversions > visitors
        ) {
            throw new RangeError("Invalid experiment sample.");
        }

        this.groups.set(name, { visitors, conversions });
    }

    evaluate(controlName, variantName) {
        if (this.groups.size < 2) {
            throw new Error("At least two groups are required.");
        }

        const control = this.groups.get(controlName);
        const variant = this.groups.get(variantName);

        if (!control || !variant) {
            throw new Error("Control or variant group does not exist.");
        }

        const controlRate = control.conversions / control.visitors;
        const variantRate = variant.conversions / variant.visitors;
        const absoluteLift = variantRate - controlRate;

        this.status = "completed";

        return Object.freeze({
            controlRate,
            variantRate,
            absoluteLift,
            relativeLift: controlRate
                ? absoluteLift / controlRate
                : null,
            direction: Math.sign(absoluteLift),
            statisticallyValidated: false
        });
    }
}

class GrowthProduct extends EventEmitter {
    #users = new Map();
    #marketingSpend = new Map();

    constructor(name) {
        super();

        if (!name || typeof name !== "string") {
            throw new TypeError("Product name is required.");
        }

        this.name = name;
        this.on("error", (error) => {
            console.error("Growth event failure:", error.message);
        });
    }

    registerUser(channel) {
        const user = new User({
            id: randomUUID(),
            channel
        });

        this.#users.set(user.id, user);

        this.emit("growth:event", {
            type: "signup",
            userId: user.id,
            channel
        });

        return user.id;
    }

    #getUser(id) {
        const user = this.#users.get(id);

        if (!user) {
            throw new Error(`Unknown user: ${id}`);
        }

        return user;
    }

    activate(id) {
        const user = this.#getUser(id);
        user.activate();

        this.emit("growth:event", {
            type: "activation",
            userId: id
        });
    }

    retain(id, day) {
        const user = this.#getUser(id);
        user.retain(day);

        this.emit("growth:event", {
            type: "retention",
            userId: id,
            day
        });
    }

    purchase(id, amount) {
        const user = this.#getUser(id);
        user.purchase(amount);

        this.emit("growth:event", {
            type: "purchase",
            userId: id,
            amount
        });
    }

    refer(referrerId, channel = Channel.REFERRAL) {
        const referrer = this.#getUser(referrerId);
        const newId = this.registerUser(channel);

        referrer.referrals.add(newId);

        this.emit("growth:event", {
            type: "referral",
            referrerId,
            referredId: newId
        });

        return newId;
    }

    recordSpend(channel, amount) {
        if (!VALID_CHANNELS.has(channel)) {
            throw new Error("Unknown marketing channel.");
        }

        assertNumber(amount, "Marketing spend");

        this.#marketingSpend.set(
            channel,
            (this.#marketingSpend.get(channel) || 0) + amount
        );
    }

    users() {
        return Array.from(this.#users.values());
    }

    getMetrics() {
        const users = this.users();
        const count = users.length;

        const activated = users.filter(
            u => u.activatedAt !== null
        ).length;

        const paying = users.filter(u => u.revenue > 0);
        const revenue = users.reduce((sum, u) => sum + u.revenue, 0);

        const day7 = users.filter(
            u => u.retentionDays.has(7)
        ).length;

        const referrals = users.reduce(
            (sum, u) => sum + u.referrals.size,
            0
        );

        const acquisition = {};

        for (const channel of VALID_CHANNELS) {
            const acquired = users.filter(
                u => u.channel === channel
            ).length;

            acquisition[channel] = {
                users: acquired,
                spend: this.#marketingSpend.get(channel) || 0,
                cac: acquired
                    ? (this.#marketingSpend.get(channel) || 0) / acquired
                    : null
            };
        }

        return Object.freeze({
            product: this.name,
            acquisition: count,
            activation: activated,
            activationRate: count ? activated / count : 0,
            day7Retention: count ? day7 / count : 0,
            payingUsers: paying.length,
            paymentConversion: count ? paying.length / count : 0,
            revenue,
            arpu: count ? revenue / count : 0,
            arppu: paying.length ? revenue / paying.length : 0,
            referralCoefficient: count ? referrals / count : 0,
            channels: acquisition
        });
    }

    evaluateUnitEconomics({
        monthlyRevenue,
        monthlyChurn,
        grossMargin,
        cac
    }) {
        assertNumber(monthlyRevenue, "Monthly revenue");
        assertNumber(cac, "CAC");

        if (
            typeof monthlyChurn !== "number" ||
            monthlyChurn <= 0 ||
            monthlyChurn > 1
        ) {
            throw new RangeError("Monthly churn must be in (0, 1].");
        }

        if (
            typeof grossMargin !== "number" ||
            grossMargin < 0 ||
            grossMargin > 1
        ) {
            throw new RangeError("Gross margin must be between 0 and 1.");
        }

        const ltv = monthlyRevenue * grossMargin / monthlyChurn;

        return {
            ltv,
            cac,
            ltvCacRatio: cac > 0 ? ltv / cac : null
        };
    }
}

async function runExperiment(experiment) {
    // Promise-based execution makes experiment processing composable.
    await Promise.resolve();

    return experiment.evaluate("control", "variant");
}

async function main() {
    const product = new GrowthProduct("Growth Analytics Platform");

    product.on("growth:event", event => {
        console.log("EVENT", event.type, event.userId || event.referredId);
    });

    const userIds = [];

    for (let i = 0; i < 50; i++) {
        const channels = Object.values(Channel);
        const id = product.registerUser(channels[i % channels.length]);

        userIds.push(id);

        if (i % 5 !== 0) {
            product.activate(id);
            product.retain(id, 7);
        }

        if (i % 4 === 0) {
            product.purchase(id, 499);
        }

        if (i % 10 === 0) {
            product.refer(id);
        }
    }

    product.recordSpend(Channel.PAID, 10000);
    product.recordSpend(Channel.CONTENT, 2500);
    product.recordSpend(Channel.ORGANIC, 500);

    console.log("\nGROWTH METRICS");
    console.log(JSON.stringify(product.getMetrics(), null, 2));

    const experiment = new Experiment(
        "Onboarding Optimization",
        "A shorter onboarding journey increases activation."
    );

    experiment.addGroup("control", 500, 320);
    experiment.addGroup("variant", 500, 370);

    console.log("\nEXPERIMENT");
    console.log(await runExperiment(experiment));

    console.log("\nUNIT ECONOMICS");
    console.log(product.evaluateUnitEconomics({
        monthlyRevenue: 499,
        monthlyChurn: 0.05,
        grossMargin: 0.80,
        cac: 250
    }));

    console.log("\nVALIDATION");
    console.log("Unique users:", new Set(userIds).size);
    console.log("All processing completed.");
}

main().catch(error => {
    console.error("Application failure:", error.message);
    process.exitCode = 1;
});
