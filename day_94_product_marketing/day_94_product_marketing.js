"use strict";

/*
 * Product Marketing Campaign Intelligence
 *
 * Event-driven campaign management, persona targeting,
 * messaging validation, segmentation and performance evaluation.
 *
 * Runtime: Node.js 18+
 */

const EventEmitter = require("node:events");
const fs = require("node:fs/promises");

class MarketingError extends Error {}

class ValidationError extends MarketingError {}

class BudgetExceededError extends MarketingError {}

const CampaignStatus = Object.freeze({
    DRAFT: "draft",
    APPROVED: "approved",
    ACTIVE: "active",
    PAUSED: "paused",
    COMPLETED: "completed"
});

const AllowedTransitions = Object.freeze({
    draft: ["approved"],
    approved: ["active"],
    active: ["paused", "completed"],
    paused: ["active", "completed"],
    completed: []
});

const Channels = Object.freeze([
    "email",
    "social",
    "search",
    "content",
    "webinar"
]);

function requireString(value, field) {
    if (typeof value !== "string" || !value.trim()) {
        throw new ValidationError(`${field} must be a non-empty string`);
    }
}

function requireNonNegative(value, field) {
    if (!Number.isFinite(value) || value < 0) {
        throw new ValidationError(`${field} must be non-negative`);
    }
}

class Persona {
    constructor(data) {
        requireString(data.id, "Persona ID");
        requireString(data.name, "Persona name");
        requireString(data.jobRole, "Job role");
        requireString(data.painPoint, "Pain point");

        this.id = data.id;
        this.name = data.name;
        this.industry = data.industry;
        this.jobRole = data.jobRole;
        this.companySize = data.companySize;
        this.painPoint = data.painPoint;
        this.motivation = data.motivation;
        this.preferredChannel = data.preferredChannel;

        if (!Channels.includes(this.preferredChannel)) {
            throw new ValidationError("Unsupported preferred channel");
        }

        Object.freeze(this);
    }
}

class Product {
    constructor(data) {
        requireString(data.id, "Product ID");
        requireString(data.name, "Product name");
        requireString(data.valueProposition, "Value proposition");

        requireNonNegative(data.price, "Product price");

        this.id = data.id;
        this.name = data.name;
        this.category = data.category;
        this.valueProposition = data.valueProposition;
        this.differentiator = data.differentiator;
        this.price = data.price;

        Object.freeze(this);
    }
}

class Message {
    constructor(data) {
        for (const field of [
            "id",
            "productId",
            "personaId",
            "headline",
            "coreMessage",
            "callToAction",
            "proofPoint"
        ]) {
            requireString(data[field], field);
        }

        Object.assign(this, data);
        Object.freeze(this);
    }
}

class Customer {
    constructor(data) {
        requireString(data.id, "Customer ID");
        requireString(data.email, "Email");

        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(data.email)) {
            throw new ValidationError("Invalid email format");
        }

        requireNonNegative(data.revenue, "Annual revenue");

        if (!Number.isFinite(data.engagement) ||
            data.engagement < 0 ||
            data.engagement > 100) {
            throw new ValidationError("Engagement must be between 0 and 100");
        }

        Object.assign(this, data);
    }
}

class Campaign {
    constructor(data) {
        requireString(data.id, "Campaign ID");
        requireString(data.name, "Campaign name");

        requireNonNegative(data.budget, "Campaign budget");

        if (data.budget === 0) {
            throw new ValidationError("Campaign budget must be positive");
        }

        if (!Array.isArray(data.channels) || data.channels.length === 0) {
            throw new ValidationError("At least one channel is required");
        }

        if (new Set(data.channels).size !== data.channels.length) {
            throw new ValidationError("Duplicate channels are not allowed");
        }

        for (const channel of data.channels) {
            if (!Channels.includes(channel)) {
                throw new ValidationError(`Invalid channel: ${channel}`);
            }
        }

        const start = new Date(data.startDate);
        const end = new Date(data.endDate);

        if (
            Number.isNaN(start.getTime()) ||
            Number.isNaN(end.getTime()) ||
            end < start
        ) {
            throw new ValidationError("Invalid campaign date range");
        }

        this.id = data.id;
        this.name = data.name;
        this.productId = data.productId;
        this.personaId = data.personaId;
        this.messageId = data.messageId;
        this.channels = [...data.channels];
        this.budget = data.budget;
        this.startDate = start;
        this.endDate = end;

        this.status = CampaignStatus.DRAFT;
        this.spent = 0;

        this.performance = {
            impressions: 0,
            clicks: 0,
            leads: 0,
            conversions: 0,
            revenue: 0
        };
    }

    recordSpend(amount) {
        requireNonNegative(amount, "Spend");

        if (amount === 0) {
            throw new ValidationError("Spend must be positive");
        }

        if (this.spent + amount > this.budget) {
            throw new BudgetExceededError("Campaign budget exceeded");
        }

        this.spent += amount;
    }

    recordEvent(event) {
        const { impressions, clicks, leads, conversions, revenue } = event;

        for (const [field, value] of Object.entries({
            impressions,
            clicks,
            leads,
            conversions,
            revenue
        })) {
            requireNonNegative(value, field);
        }

        if (
            clicks > impressions ||
            leads > clicks ||
            conversions > leads
        ) {
            throw new ValidationError("Invalid conversion funnel sequence");
        }

        for (const field of [
            "impressions",
            "clicks",
            "leads",
            "conversions",
            "revenue"
        ]) {
            this.performance[field] += event[field];
        }
    }

    getMetrics() {
        const p = this.performance;

        return Object.freeze({
            ctr: p.impressions ? p.clicks / p.impressions : 0,
            leadRate: p.clicks ? p.leads / p.clicks : 0,
            conversionRate: p.leads ? p.conversions / p.leads : 0,
            costPerClick: p.clicks ? this.spent / p.clicks : 0,
            costPerAcquisition: p.conversions
                ? this.spent / p.conversions : 0,
            roas: this.spent ? p.revenue / this.spent : 0,
            budgetUtilization: this.spent / this.budget
        });
    }
}

class MarketingEngine extends EventEmitter {
    constructor() {
        super();

        this.products = new Map();
        this.personas = new Map();
        this.customers = new Map();
        this.messages = new Map();
        this.campaigns = new Map();

        this.eventLog = [];
    }

    addEntity(collection, entity) {
        if (collection.has(entity.id)) {
            throw new ValidationError(`Duplicate ID: ${entity.id}`);
        }

        collection.set(entity.id, entity);
    }

    registerProduct(data) {
        const product = new Product(data);
        this.addEntity(this.products, product);
        return product;
    }

    registerPersona(data) {
        const persona = new Persona(data);
        this.addEntity(this.personas, persona);
        return persona;
    }

    registerCustomer(data) {
        const customer = new Customer(data);

        if (!this.personas.has(customer.personaId)) {
            throw new ValidationError("Customer persona does not exist");
        }

        this.addEntity(this.customers, customer);
        return customer;
    }

    registerMessage(data) {
        const message = new Message(data);

        const product = this.products.get(message.productId);
        const persona = this.personas.get(message.personaId);

        if (!product || !persona) {
            throw new ValidationError("Message references unknown entities");
        }

        this.addEntity(this.messages, message);
        return message;
    }

    registerCampaign(data) {
        const campaign = new Campaign(data);

        const product = this.products.get(campaign.productId);
        const persona = this.personas.get(campaign.personaId);
        const message = this.messages.get(campaign.messageId);

        if (!product || !persona || !message) {
            throw new ValidationError("Campaign references unknown entities");
        }

        if (
            message.productId !== campaign.productId ||
            message.personaId !== campaign.personaId
        ) {
            throw new ValidationError("Campaign messaging mismatch");
        }

        this.addEntity(this.campaigns, campaign);
        this.emitEvent("campaign.created", { campaignId: campaign.id });

        return campaign;
    }

    emitEvent(type, payload) {
        const event = Object.freeze({
            type,
            payload: Object.freeze({ ...payload }),
            timestamp: new Date().toISOString()
        });

        this.eventLog.push(event);
        this.emit(type, event);
    }

    transition(campaignId, nextStatus) {
        const campaign = this.campaigns.get(campaignId);

        if (!campaign) {
            throw new ValidationError("Campaign not found");
        }

        if (!AllowedTransitions[campaign.status].includes(nextStatus)) {
            throw new ValidationError(
                `Invalid status transition: ${campaign.status} -> ${nextStatus}`
            );
        }

        const previous = campaign.status;
        campaign.status = nextStatus;

        this.emitEvent("campaign.status.changed", {
            campaignId,
            previous,
            next: nextStatus
        });
    }

    recordSpend(campaignId, amount) {
        const campaign = this.campaigns.get(campaignId);

        if (!campaign) {
            throw new ValidationError("Campaign not found");
        }

        if (campaign.status !== CampaignStatus.ACTIVE) {
            throw new ValidationError("Campaign is not active");
        }

        campaign.recordSpend(amount);

        this.emitEvent("campaign.spend.recorded", {
            campaignId,
            amount
        });
    }

    recordPerformance(campaignId, event) {
        const campaign = this.campaigns.get(campaignId);

        if (!campaign) {
            throw new ValidationError("Campaign not found");
        }

        if (campaign.status !== CampaignStatus.ACTIVE) {
            throw new ValidationError("Campaign is not active");
        }

        campaign.recordEvent(event);

        this.emitEvent("campaign.performance.recorded", {
            campaignId,
            ...event
        });
    }

    segmentCustomers() {
        const segments = new Map([
            ["high", []],
            ["medium", []],
            ["low", []]
        ]);

        for (const customer of this.customers.values()) {
            const segment =
                customer.engagement >= 75 ? "high" :
                customer.engagement >= 40 ? "medium" : "low";

            segments.get(segment).push(customer.id);
        }

        return segments;
    }

    async evaluateCampaign(campaignId) {
        // Asynchronous evaluation allows the service to be integrated
        // with external analytics and reporting pipelines.
        await Promise.resolve();

        const campaign = this.campaigns.get(campaignId);

        if (!campaign) {
            throw new ValidationError("Campaign not found");
        }

        const metrics = campaign.getMetrics();
        const p = campaign.performance;

        let recommendation;

        if (!p.impressions) {
            recommendation = "Collect sufficient impression data";
        } else if (metrics.ctr < 0.02) {
            recommendation = "Review targeting and positioning";
        } else if (metrics.conversionRate < 0.10) {
            recommendation = "Improve landing page conversion";
        } else if (metrics.roas < 1) {
            recommendation = "Review campaign acquisition economics";
        } else {
            recommendation = "Maintain campaign and monitor performance";
        }

        return {
            campaignId,
            metrics,
            recommendation
        };
    }

    async exportReport(filename) {
        const report = {
            generatedAt: new Date().toISOString(),
            campaigns: [],
            customerSegments: Object.fromEntries(
                [...this.segmentCustomers()].map(([key, values]) => [
                    key,
                    values.length
                ])
            ),
            eventCount: this.eventLog.length
        };

        for (const campaign of this.campaigns.values()) {
            report.campaigns.push({
                id: campaign.id,
                name: campaign.name,
                status: campaign.status,
                budget: campaign.budget,
                spent: campaign.spent,
                metrics: campaign.getMetrics()
            });
        }

        await fs.writeFile(
            filename,
            JSON.stringify(report, null, 2),
            { encoding: "utf8", flag: "w" }
        );

        return report;
    }
}

async function main() {
    const engine = new MarketingEngine();

    engine.on("campaign.status.changed", event => {
        console.log("STATUS EVENT:", event.payload);
    });

    engine.registerProduct({
        id: "P-100",
        name: "Enterprise Analytics",
        category: "Enterprise Software",
        valueProposition: "Centralized business analytics",
        differentiator: "Enterprise governance",
        price: 120000
    });

    engine.registerPersona({
        id: "PERSONA-IT",
        name: "Enterprise IT Director",
        industry: "Technology",
        jobRole: "IT Director",
        companySize: "Large",
        painPoint: "Fragmented reporting",
        motivation: "Operational visibility",
        preferredChannel: "webinar"
    });

    engine.registerCustomer({
        id: "C-100",
        name: "Northstar Technologies",
        email: "buyer@northstar.example",
        revenue: 50000000,
        engagement: 85,
        personaId: "PERSONA-IT"
    });

    engine.registerMessage({
        id: "M-100",
        productId: "P-100",
        personaId: "PERSONA-IT",
        headline: "Transform enterprise analytics",
        coreMessage: "Centralize operational intelligence",
        callToAction: "Request a demonstration",
        proofPoint: "Enterprise governance capabilities"
    });

    engine.registerCampaign({
        id: "CAM-100",
        name: "Enterprise Launch",
        productId: "P-100",
        personaId: "PERSONA-IT",
        messageId: "M-100",
        channels: ["email", "webinar", "content"],
        budget: 50000,
        startDate: "2026-12-01",
        endDate: "2027-01-31"
    });

    engine.transition("CAM-100", CampaignStatus.APPROVED);
    engine.transition("CAM-100", CampaignStatus.ACTIVE);

    engine.recordSpend("CAM-100", 12000);

    engine.recordPerformance("CAM-100", {
        impressions: 50000,
        clicks: 2500,
        leads: 400,
        conversions: 40,
        revenue: 160000
    });

    console.log(
        "\nCAMPAIGN EVALUATION:",
        await engine.evaluateCampaign("CAM-100")
    );

    console.log("\nCUSTOMER SEGMENTS:");
    console.log(
        Object.fromEntries(
            [...engine.segmentCustomers()].map(([key, value]) => [
                key,
                value
            ])
        )
    );

    await engine.exportReport("marketing_report.json");

    try {
        engine.recordSpend("CAM-100", 50000);
    } catch (error) {
        if (!(error instanceof BudgetExceededError)) {
            throw error;
        }

        console.error("EXPECTED BUDGET ERROR:", error.message);
    }

    console.log("\nEVENTS RECORDED:", engine.eventLog.length);
}

main().catch(error => {
    console.error("MARKETING SYSTEM FAILURE:", error.message);
    process.exitCode = 1;
});
