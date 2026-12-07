"use strict";

/*
 * Product-Led Growth Event Engine
 *
 * Node.js 18+
 *
 * Demonstrates:
 * - Event-driven product analytics
 * - Freemium and trial acquisition
 * - Activation scoring
 * - Feature entitlements
 * - Self-service conversion
 * - Usage-triggered expansion
 * - Referral attribution
 * - Retention and funnel analysis
 * - Asynchronous event processing
 */

const { EventEmitter } = require("node:events");
const { randomUUID } = require("node:crypto");
const fs = require("node:fs/promises");

const PLAN = Object.freeze({
    FREE: "free",
    TRIAL: "trial",
    PRO: "pro",
    BUSINESS: "business"
});

const STATUS = Object.freeze({
    NONE: "none",
    TRIALING: "trialing",
    ACTIVE: "active",
    CANCELLED: "cancelled",
    EXPIRED: "expired"
});

const PRICE = Object.freeze({
    free: 0,
    trial: 0,
    pro: 49,
    business: 199
});

const LIMITS = Object.freeze({
    free: 3,
    trial: 20,
    pro: 100,
    business: 1000
});

const ACTIVATION_EVENTS = new Set([
    "project_created",
    "report_generated",
    "collaborator_invited"
]);

class GrowthError extends Error {
    constructor(message) {
        super(message);
        this.name = "GrowthError";
    }
}

class ValidationError extends GrowthError {
    constructor(message) {
        super(message);
        this.name = "ValidationError";
    }
}

class PolicyError extends GrowthError {
    constructor(message) {
        super(message);
        this.name = "PolicyError";
    }
}

class GrowthEventBus extends EventEmitter {
    constructor() {
        super({ captureRejections: true });
        this.setMaxListeners(100);
        this.on("error", error => {
            console.error("Event processing error:", error.message);
        });
    }

    publish(event) {
        this.emit("growth-event", Object.freeze(event));
    }
}

class ProductAnalytics {
    constructor() {
        this.events = [];
        this.eventIds = new Set();
        this.userActivity = new Map();
        this.bus = new GrowthEventBus();

        this.bus.on("growth-event", event => {
            if (this.eventIds.has(event.id)) {
                return;
            }

            this.eventIds.add(event.id);
            this.events.push(event);

            const activity = this.userActivity.get(event.userId) || [];
            activity.push(event);
            this.userActivity.set(event.userId, activity);
        });
    }

    track(userId, type, properties = {}) {
        if (!userId || !type) {
            throw new ValidationError("Event user and type are required.");
        }

        const event = {
            id: randomUUID(),
            userId,
            type,
            properties: structuredClone(properties),
            timestamp: new Date().toISOString()
        };

        this.bus.publish(event);
        return event;
    }

    count(type) {
        return this.events.filter(event => event.type === type).length;
    }

    eventsFor(userId) {
        return [...(this.userActivity.get(userId) || [])];
    }

    funnel() {
        const stages = [
            "signup",
            "onboarding_completed",
            "activation",
            "upgrade"
        ];

        const result = {};

        for (const stage of stages) {
            result[stage] = this.count(stage);
        }

        return result;
    }
}

class GrowthPolicy {
    constructor({
        trialDays = 14,
        activationThreshold = 3,
        freeInvitationLimit = 5,
        expansionUsageThreshold = 50
    } = {}) {
        if (!Number.isInteger(trialDays) || trialDays < 1 || trialDays > 90) {
            throw new ValidationError("Trial duration must be 1-90 days.");
        }

        this.trialDays = trialDays;
        this.activationThreshold = activationThreshold;
        this.freeInvitationLimit = freeInvitationLimit;
        this.expansionUsageThreshold = expansionUsageThreshold;
    }

    canActivate(user) {
        return user.activationEvents.size >= this.activationThreshold;
    }

    canUpgrade(user) {
        return (
            user.activated &&
            user.status !== STATUS.ACTIVE &&
            user.plan !== PLAN.BUSINESS
        );
    }

    canExpand(user) {
        return (
            user.plan === PLAN.PRO &&
            user.status === STATUS.ACTIVE &&
            user.monthlyUsage >= this.expansionUsageThreshold
        );
    }
}

class ProductGrowthService {
    constructor(policy = new GrowthPolicy()) {
        this.policy = policy;
        this.analytics = new ProductAnalytics();

        this.users = new Map();
        this.emailIndex = new Map();
        this.revenue = 0;

        this.analytics.bus.on("growth-event", event => {
            if (event.type === "feature_used") {
                const user = this.users.get(event.userId);
                if (user) {
                    user.activationEvents.add(event.properties.feature);
                }
            }
        });
    }

    signup({ email, trial = false, referredBy = null }) {
        if (
            typeof email !== "string" ||
            !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)
        ) {
            throw new ValidationError("Invalid email address.");
        }

        const normalizedEmail = email.toLowerCase();

        if (this.emailIndex.has(normalizedEmail)) {
            throw new PolicyError("Email already registered.");
        }

        if (referredBy && !this.users.has(referredBy)) {
            throw new ValidationError("Unknown referral source.");
        }

        const createdAt = new Date();

        const user = {
            id: randomUUID(),
            email: normalizedEmail,
            createdAt,
            plan: trial ? PLAN.TRIAL : PLAN.FREE,
            status: trial ? STATUS.TRIALING : STATUS.NONE,
            trialEndsAt: trial
                ? new Date(
                    createdAt.getTime() +
                    this.policy.trialDays * 86400000
                )
                : null,
            activationEvents: new Set(),
            activated: false,
            monthlyUsage: 0,
            invitations: 0,
            referredBy,
            lastActive: createdAt
        };

        this.users.set(user.id, user);
        this.emailIndex.set(normalizedEmail, user.id);

        this.analytics.track(user.id, "signup", {
            acquisition: trial ? "free_trial" : "freemium"
        });

        if (trial) {
            this.analytics.track(user.id, "trial_started");
        }

        if (referredBy) {
            this.analytics.track(user.id, "referral", { referredBy });
        }

        return user;
    }

    completeOnboarding(userId) {
        const user = this.getUser(userId);

        user.lastActive = new Date();

        this.analytics.track(userId, "onboarding_completed");
    }

    useFeature(userId, feature) {
        const user = this.getUser(userId);

        if (!ACTIVATION_EVENTS.has(feature)) {
            throw new ValidationError("Unsupported core feature.");
        }

        this.expireTrial(user);

        if (
            user.activationEvents.size >= LIMITS[user.plan] &&
            !user.activationEvents.has(feature)
        ) {
            throw new PolicyError("Plan usage limit exceeded.");
        }

        user.monthlyUsage += 1;
        user.lastActive = new Date();

        this.analytics.track(userId, "feature_used", { feature });

        // Event delivery is synchronous in this in-memory implementation.
        if (this.policy.canActivate(user) && !user.activated) {
            user.activated = true;

            this.analytics.track(userId, "activation", {
                milestone: "core_value"
            });
        }

        return user.activated;
    }

    inviteCollaborator(userId) {
        const user = this.getUser(userId);

        if (
            user.plan === PLAN.FREE &&
            user.invitations >= this.policy.freeInvitationLimit
        ) {
            throw new PolicyError("Free invitation quota exceeded.");
        }

        user.invitations += 1;

        this.analytics.track(userId, "collaborator_invited", {
            invitationNumber: user.invitations
        });
    }

    upgrade(userId, targetPlan = PLAN.PRO) {
        const user = this.getUser(userId);

        if (![PLAN.PRO, PLAN.BUSINESS].includes(targetPlan)) {
            throw new ValidationError("Invalid paid plan.");
        }

        if (!this.policy.canUpgrade(user)) {
            throw new PolicyError("Upgrade conditions are not satisfied.");
        }

        const previousPlan = user.plan;

        user.plan = targetPlan;
        user.status = STATUS.ACTIVE;
        user.trialEndsAt = null;

        this.revenue += PRICE[targetPlan];

        this.analytics.track(userId, "upgrade", {
            previousPlan,
            targetPlan,
            monthlyRevenue: PRICE[targetPlan]
        });
    }

    expand(userId) {
        const user = this.getUser(userId);

        if (!this.policy.canExpand(user)) {
            return false;
        }

        this.revenue -= PRICE[PLAN.PRO];
        this.revenue += PRICE[PLAN.BUSINESS];

        user.plan = PLAN.BUSINESS;

        this.analytics.track(userId, "expansion", {
            previousPlan: PLAN.PRO,
            newPlan: PLAN.BUSINESS,
            monthlyRevenue: PRICE[PLAN.BUSINESS]
        });

        return true;
    }

    cancel(userId) {
        const user = this.getUser(userId);

        if (user.status !== STATUS.ACTIVE) {
            throw new PolicyError("No active subscription.");
        }

        this.revenue -= PRICE[user.plan];
        this.revenue = Math.max(0, this.revenue);

        user.plan = PLAN.FREE;
        user.status = STATUS.CANCELLED;

        this.analytics.track(userId, "cancellation");
    }

    expireTrial(user) {
        if (
            user.status === STATUS.TRIALING &&
            user.trialEndsAt &&
            Date.now() >= user.trialEndsAt.getTime()
        ) {
            user.plan = PLAN.FREE;
            user.status = STATUS.EXPIRED;

            this.analytics.track(user.id, "trial_expired");
            return true;
        }

        return false;
    }

    async processExpirations() {
        let expired = 0;

        for (const user of this.users.values()) {
            if (this.expireTrial(user)) {
                expired += 1;
            }
        }

        return expired;
    }

    metrics() {
        const users = [...this.users.values()];
        const total = users.length;

        const activated = users.filter(user => user.activated).length;
        const paying = users.filter(user => user.status === STATUS.ACTIVE).length;
        const trials = this.analytics.count("trial_started");
        const trialConversions = this.analytics.events.filter(event =>
            event.type === "upgrade" &&
            this.analytics.eventsFor(event.userId).some(
                item => item.type === "trial_started"
            )
        ).length;

        const cancellations = this.analytics.count("cancellation");

        return {
            signups: total,
            activated,
            paying,
            trials,
            activationRate: total
                ? Number((activated / total * 100).toFixed(2))
                : 0,
            conversionRate: total
                ? Number((paying / total * 100).toFixed(2))
                : 0,
            trialConversionRate: trials
                ? Number((trialConversions / trials * 100).toFixed(2))
                : 0,
            monthlyRecurringRevenue: Number(this.revenue.toFixed(2)),
            averageRevenuePerPayingUser: paying
                ? Number((this.revenue / paying).toFixed(2))
                : 0,
            cancellations
        };
    }

    async exportReport(filename = "product-growth-report.json") {
        if (
            typeof filename !== "string" ||
            filename.includes("..") ||
            filename.includes("/") ||
            filename.includes("\\")
        ) {
            throw new ValidationError("Unsafe report filename.");
        }

        const report = {
            generatedAt: new Date().toISOString(),
            metrics: this.metrics(),
            funnel: this.analytics.funnel(),
            eventCount: this.analytics.events.length
        };

        await fs.writeFile(
            filename,
            JSON.stringify(report, null, 2),
            { encoding: "utf8", flag: "w" }
        );

        return report;
    }

    getUser(userId) {
        const user = this.users.get(userId);

        if (!user) {
            throw new ValidationError("User not found.");
        }

        return user;
    }
}

async function main() {
    const service = new ProductGrowthService();

    const alice = service.signup({
        email: "alice@example.com",
        trial: true
    });

    const bob = service.signup({
        email: "bob@example.com",
        referredBy: alice.id
    });

    service.completeOnboarding(alice.id);

    for (const feature of ACTIVATION_EVENTS) {
        service.useFeature(alice.id, feature);
    }

    service.upgrade(alice.id, PLAN.PRO);
    service.inviteCollaborator(alice.id);

    service.completeOnboarding(bob.id);

    for (const feature of ACTIVATION_EVENTS) {
        service.useFeature(bob.id, feature);
    }

    // Simulate sustained product usage.
    alice.monthlyUsage = 65;

    const expanded = service.expand(alice.id);

    console.log("PRODUCT-LED GROWTH");
    console.log("==================");
    console.log(JSON.stringify(service.metrics(), null, 2));

    console.log("\nFUNNEL");
    console.log(JSON.stringify(service.analytics.funnel(), null, 2));

    console.log("\nEXPANSION:", expanded);

    if (!alice.activated || !bob.activated || !expanded) {
        throw new Error("Growth workflow assertions failed.");
    }

    await service.exportReport();

    console.log("\nReport exported successfully.");
}

main().catch(error => {
    console.error(`${error.name}: ${error.message}`);
    process.exitCode = 1;
});
