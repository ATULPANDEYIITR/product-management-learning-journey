"use strict";

/*
 * Product-Market Fit Event-Driven Measurement Engine
 *
 * Node.js 18+
 * No external dependencies.
 *
 * Focus:
 * - Event-driven product analytics
 * - Sean Ellis survey processing
 * - Behavioral retention
 * - Acquisition attribution
 * - Organic growth
 * - Qualitative signal classification
 * - PMF policy evaluation
 */

const { EventEmitter } = require("node:events");
const fs = require("node:fs/promises");
const crypto = require("node:crypto");

class ValidationError extends Error {
    constructor(message) {
        super(message);
        this.name = "ValidationError";
    }
}

class MetricError extends Error {
    constructor(message) {
        super(message);
        this.name = "MetricError";
    }
}

const SurveyAnswer = Object.freeze({
    VERY: "very disappointed",
    SOMEWHAT: "somewhat disappointed",
    NOT: "not disappointed",
    NA: "not applicable"
});

const SignalCategory = Object.freeze({
    RETENTION: "retention",
    REFERRAL: "referral",
    WILLINGNESS_TO_PAY: "willingness_to_pay",
    WORKFLOW_DEPENDENCY: "workflow_dependency",
    CUSTOMER_URGENCY: "customer_urgency",
    COMPETITOR_REPLACEMENT: "competitor_replacement"
});

function validateDate(value, field) {
    const date = new Date(value);

    if (!Number.isFinite(date.getTime())) {
        throw new ValidationError(`${field} must be a valid date.`);
    }

    return date;
}

function validateCustomer(customer) {
    if (!customer || typeof customer !== "object") {
        throw new ValidationError("Customer must be an object.");
    }

    if (!customer.id || !customer.channel) {
        throw new ValidationError("Customer ID and channel are required.");
    }

    if (
        !Number.isFinite(customer.revenue) ||
        customer.revenue < 0
    ) {
        throw new ValidationError("Revenue must be nonnegative.");
    }

    if (
        !Number.isInteger(customer.referrals) ||
        customer.referrals < 0
    ) {
        throw new ValidationError("Referrals must be a nonnegative integer.");
    }

    return Object.freeze({
        ...customer,
        signupDate: validateDate(customer.signupDate, "signupDate"),
        channel: customer.channel.toLowerCase()
    });
}

class PMFEventBus extends EventEmitter {
    constructor() {
        super();
        this.setMaxListeners(50);
    }

    publish(type, payload) {
        this.emit(type, Object.freeze({
            ...payload,
            emittedAt: new Date().toISOString()
        }));
    }
}

class ProductAnalytics {
    constructor() {
        this.customers = new Map();
        this.events = [];
        this.surveys = new Map();
        this.signals = [];
        this.bus = new PMFEventBus();

        this.bus.on("customer.created", event => {
            this.customers.set(event.customer.id, event.customer);
        });

        this.bus.on("product.used", event => {
            this.events.push(event);
        });

        this.bus.on("survey.submitted", event => {
            this.surveys.set(event.response.respondentId, event.response);
        });

        this.bus.on("signal.recorded", event => {
            this.signals.push(event.signal);
        });
    }

    registerCustomer(input) {
        const customer = validateCustomer(input);

        if (this.customers.has(customer.id)) {
            throw new ValidationError("Customer already exists.");
        }

        this.bus.publish("customer.created", { customer });
    }

    recordUsage(customerId, eventName, timestamp = new Date()) {
        if (!this.customers.has(customerId)) {
            throw new ValidationError("Unknown customer.");
        }

        if (typeof eventName !== "string" || !eventName.trim()) {
            throw new ValidationError("Event name is required.");
        }

        const eventDate = validateDate(timestamp, "timestamp");

        this.bus.publish("product.used", {
            customerId,
            eventName: eventName.trim(),
            eventDate
        });
    }

    submitSurvey(response) {
        const allowed = Object.values(SurveyAnswer);

        if (
            !response.respondentId ||
            !allowed.includes(response.answer)
        ) {
            throw new ValidationError("Invalid survey response.");
        }

        if (this.surveys.has(response.respondentId)) {
            throw new ValidationError("Duplicate respondent.");
        }

        this.bus.publish("survey.submitted", {
            response: Object.freeze({ ...response })
        });
    }

    recordSignal(signal) {
        if (!Object.values(SignalCategory).includes(signal.category)) {
            throw new ValidationError("Unknown qualitative signal.");
        }

        if (
            !Number.isInteger(signal.strength) ||
            signal.strength < 1 ||
            signal.strength > 5
        ) {
            throw new ValidationError("Signal strength must be 1-5.");
        }

        if (
            !signal.customerId ||
            !this.customers.has(signal.customerId) ||
            !signal.evidence?.trim()
        ) {
            throw new ValidationError("Valid customer and evidence required.");
        }

        const stored = Object.freeze({
            ...signal,
            evidence: signal.evidence.trim()
        });

        this.bus.publish("signal.recorded", { signal: stored });
    }

    getSeanEllisScore() {
        const total = this.surveys.size;

        if (total === 0) {
            return { score: 0, sampleSize: 0 };
        }

        const positive = [...this.surveys.values()]
            .filter(r => r.answer === SurveyAnswer.VERY).length;

        return {
            score: Number((positive / total * 100).toFixed(2)),
            sampleSize: total
        };
    }

    getRetention(start, end) {
        const startDate = validateDate(start, "start");
        const endDate = validateDate(end, "end");

        if (endDate <= startDate) {
            throw new ValidationError("Invalid retention period.");
        }

        const eligible = [...this.customers.values()]
            .filter(c =>
                c.signupDate >= startDate &&
                c.signupDate <= endDate
            );

        if (eligible.length === 0) return 0;

        const active = new Set(
            this.events
                .filter(e => e.eventDate >= endDate)
                .map(e => e.customerId)
        );

        return Number((
            eligible.filter(c => active.has(c.id)).length /
            eligible.length * 100
        ).toFixed(2));
    }

    getAcquisitionMetrics() {
        const customers = [...this.customers.values()];
        const total = customers.length;

        if (total === 0) {
            return { organicShare: 0, referralsPerCustomer: 0 };
        }

        const organicChannels = new Set([
            "organic",
            "referral",
            "word_of_mouth"
        ]);

        const organic = customers.filter(
            c => organicChannels.has(c.channel)
        ).length;

        const referrals = customers.reduce(
            (sum, c) => sum + c.referrals,
            0
        );

        return {
            organicShare: Number((organic / total * 100).toFixed(2)),
            referralsPerCustomer: Number((referrals / total).toFixed(2))
        };
    }

    getQualitativeMetrics() {
        if (this.signals.length === 0) {
            return { score: 0, count: 0, categories: {} };
        }

        const categories = new Map();

        for (const signal of this.signals) {
            categories.set(
                signal.category,
                (categories.get(signal.category) || 0) + 1
            );
        }

        const average = this.signals.reduce(
            (sum, s) => sum + s.strength, 0
        ) / this.signals.length;

        return {
            score: Number((average / 5 * 100).toFixed(2)),
            count: this.signals.length,
            categories: Object.fromEntries(categories)
        };
    }

    getCohorts() {
        const cohorts = new Map();
        const activity = new Map();

        const monthKey = date =>
            `${date.getUTCFullYear()}-${String(
                date.getUTCMonth() + 1
            ).padStart(2, "0")}`;

        for (const customer of this.customers.values()) {
            const key = monthKey(customer.signupDate);

            if (!cohorts.has(key)) cohorts.set(key, new Set());
            cohorts.get(key).add(customer.id);
        }

        for (const event of this.events) {
            const key = monthKey(event.eventDate);

            if (!activity.has(event.customerId)) {
                activity.set(event.customerId, new Set());
            }

            activity.get(event.customerId).add(key);
        }

        const results = {};

        for (const [cohort, ids] of cohorts) {
            const [year, month] = cohort.split("-").map(Number);
            results[cohort] = {};

            for (let offset = 0; offset < 12; offset++) {
                const target = new Date(
                    Date.UTC(year, month - 1 + offset, 1)
                );

                const targetKey = monthKey(target);

                const retained = [...ids].filter(id =>
                    offset === 0 ||
                    activity.get(id)?.has(targetKey)
                ).length;

                results[cohort][offset] = Number(
                    (retained / ids.size * 100).toFixed(2)
                );
            }
        }

        return results;
    }

    evaluate(policy = {}) {
        const threshold = policy.ellisThreshold ?? 40;
        const minimumSample = policy.minimumSample ?? 40;
        const retentionThreshold = policy.retentionThreshold ?? 40;

        for (const value of [
            threshold,
            retentionThreshold
        ]) {
            if (!Number.isFinite(value) || value < 0 || value > 100) {
                throw new ValidationError("Threshold must be 0-100.");
            }
        }

        if (!Number.isInteger(minimumSample) || minimumSample < 1) {
            throw new ValidationError("Minimum sample must be positive.");
        }

        const survey = this.getSeanEllisScore();
        const acquisition = this.getAcquisitionMetrics();
        const qualitative = this.getQualitativeMetrics();

        const activeCustomers = [...this.customers.values()]
            .filter(c => c.active).length;

        const revenue = [...this.customers.values()]
            .reduce((sum, c) => sum + c.revenue, 0);

        const indicators = {
            survey: survey.score >= threshold &&
                survey.sampleSize >= minimumSample,
            retention: policy.retentionRate !== undefined &&
                policy.retentionRate >= retentionThreshold,
            organic: acquisition.organicShare >= 20,
            qualitative: qualitative.score >= 60,
            activeCustomers: activeCustomers > 0
        };

        const passed = Object.values(indicators).filter(Boolean).length;

        let classification = "PMF_NOT_VALIDATED";

        if (
            indicators.survey &&
            indicators.retention &&
            passed >= 4
        ) {
            classification = "STRONG_PMF_EVIDENCE";
        } else if (passed >= 3) {
            classification = "EMERGING_PMF_EVIDENCE";
        }

        return Object.freeze({
            reportId: crypto.randomUUID(),
            generatedAt: new Date().toISOString(),
            survey,
            acquisition,
            qualitative,
            activeCustomers,
            revenue: Number(revenue.toFixed(2)),
            indicators,
            classification
        });
    }
}

async function saveReport(report, filePath) {
    if (!filePath.endsWith(".json")) {
        throw new ValidationError("Report path must end in .json.");
    }

    const temporaryPath = `${filePath}.tmp`;
    const handle = await fs.open(temporaryPath, "wx", 0o600);

    try {
        await handle.writeFile(
            JSON.stringify(report, null, 2),
            "utf8"
        );
        await handle.sync();
    } finally {
        await handle.close();
    }

    await fs.rename(temporaryPath, filePath);
}

async function main() {
    const analytics = new ProductAnalytics();

    const customers = [
        {
            id: "C001",
            signupDate: "2026-01-05",
            channel: "organic",
            revenue: 999,
            referrals: 3,
            active: true
        },
        {
            id: "C002",
            signupDate: "2026-01-10",
            channel: "paid",
            revenue: 499,
            referrals: 1,
            active: true
        },
        {
            id: "C003",
            signupDate: "2026-02-03",
            channel: "referral",
            revenue: 999,
            referrals: 4,
            active: true
        },
        {
            id: "C004",
            signupDate: "2026-02-15",
            channel: "paid",
            revenue: 0,
            referrals: 0,
            active: false
        }
    ];

    for (const customer of customers) {
        analytics.registerCustomer(customer);
    }

    const responses = [
        SurveyAnswer.VERY,
        SurveyAnswer.VERY,
        SurveyAnswer.SOMEWHAT,
        SurveyAnswer.NOT
    ];

    responses.forEach((answer, index) => {
        analytics.submitSurvey({
            respondentId: `R00${index + 1}`,
            answer
        });
    });

    analytics.recordUsage("C001", "core_action", "2026-03-01");
    analytics.recordUsage("C001", "core_action", "2026-04-01");
    analytics.recordUsage("C002", "core_action", "2026-04-02");
    analytics.recordUsage("C003", "core_action", "2026-04-03");

    analytics.recordSignal({
        customerId: "C001",
        category: SignalCategory.WORKFLOW_DEPENDENCY,
        strength: 5,
        evidence: "The product is part of a daily business workflow."
    });

    analytics.recordSignal({
        customerId: "C003",
        category: SignalCategory.REFERRAL,
        strength: 4,
        evidence: "Introduced several colleagues."
    });

    const retention = analytics.getRetention(
        "2026-01-01",
        "2026-03-31"
    );

    const report = analytics.evaluate({
        minimumSample: 4,
        retentionRate: retention,
        retentionThreshold: 40
    });

    console.log("RETENTION:", retention);
    console.log("COHORTS:", analytics.getCohorts());
    console.log("PMF REPORT:", report);

    await saveReport(report, "pmf_javascript_report.json");
}

if (require.main === module) {
    main().catch(error => {
        console.error("PMF processing failed:", error.message);
        process.exitCode = 1;
    });
}

module.exports = {
    ProductAnalytics,
    PMFEventBus,
    SurveyAnswer,
    SignalCategory,
    ValidationError
};
