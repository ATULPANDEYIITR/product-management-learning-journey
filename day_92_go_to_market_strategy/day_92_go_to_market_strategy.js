"use strict";

/*
 * Go-To-Market Strategy and Execution Platform
 * Scenario: B2B cybersecurity SaaS launch in India.
 *
 * Runtime: Node.js 18+
 * Dependencies: Node.js standard library only.
 *
 * Features:
 * - Dynamic market segmentation
 * - ICP qualification
 * - Positioning and message management
 * - Channel budget allocation
 * - Pricing and unit economics
 * - Event-driven campaign execution
 * - Launch task dependency management
 * - Funnel analytics
 * - Strategy validation and JSON reporting
 */

const fs = require("node:fs/promises");
const EventEmitter = require("node:events");

class ValidationError extends Error {
    constructor(message) {
        super(message);
        this.name = "ValidationError";
    }
}

class BudgetError extends Error {
    constructor(message) {
        super(message);
        this.name = "BudgetError";
    }
}

const SEGMENTS = Object.freeze({
    STARTUP: "startup",
    MID_MARKET: "mid_market",
    ENTERPRISE: "enterprise",
    GOVERNMENT: "government"
});

const CHANNELS = Object.freeze({
    CONTENT: "content",
    SEARCH: "search",
    LINKEDIN: "linkedin",
    PARTNER: "partner",
    DIRECT: "direct",
    WEBINAR: "webinar"
});

const LAUNCH_STATES = Object.freeze({
    PLANNED: "planned",
    IN_PROGRESS: "in_progress",
    COMPLETED: "completed",
    BLOCKED: "blocked"
});

function requireText(value, field) {
    if (typeof value !== "string" || !value.trim()) {
        throw new ValidationError(`${field} is required.`);
    }
}

function requireNonNegative(value, field) {
    if (!Number.isFinite(value) || value < 0) {
        throw new ValidationError(
            `${field} must be a non-negative number.`
        );
    }
}

function requireRange(value, min, max, field) {
    if (!Number.isFinite(value) || value < min || value > max) {
        throw new ValidationError(
            `${field} must be between ${min} and ${max}.`
        );
    }
}

class MarketSegment {
    constructor({
        name,
        category,
        customers,
        annualContractValue,
        pain,
        readiness,
        competition,
        accessibility
    }) {
        requireText(name, "Segment name");

        requireNonNegative(customers, "Customer count");
        requireNonNegative(
            annualContractValue,
            "Annual contract value"
        );

        for (const [field, value] of Object.entries({
            pain,
            readiness,
            competition,
            accessibility
        })) {
            requireRange(value, 1, 10, field);
        }

        this.name = name;
        this.category = category;
        this.customers = customers;
        this.annualContractValue = annualContractValue;
        this.pain = pain;
        this.readiness = readiness;
        this.competition = competition;
        this.accessibility = accessibility;
    }

    get marketSize() {
        return this.customers * this.annualContractValue;
    }

    get score() {
        return (
            this.pain * 0.30 +
            this.readiness * 0.25 +
            this.accessibility * 0.25 +
            (11 - this.competition) * 0.20
        );
    }
}

class ICP {
    constructor({
        industry,
        minimumEmployees,
        maximumEmployees,
        minimumRevenue,
        requiresSecurityTeam
    }) {
        requireText(industry, "Industry");

        if (
            !Number.isInteger(minimumEmployees) ||
            !Number.isInteger(maximumEmployees) ||
            minimumEmployees < 0 ||
            maximumEmployees < minimumEmployees
        ) {
            throw new ValidationError("Invalid employee range.");
        }

        requireNonNegative(minimumRevenue, "Minimum revenue");

        this.industry = industry.toLowerCase();
        this.minimumEmployees = minimumEmployees;
        this.maximumEmployees = maximumEmployees;
        this.minimumRevenue = minimumRevenue;
        this.requiresSecurityTeam = requiresSecurityTeam;
    }

    qualifies(account) {
        return (
            String(account.industry || "").toLowerCase() === this.industry &&
            Number.isInteger(account.employees) &&
            account.employees >= this.minimumEmployees &&
            account.employees <= this.maximumEmployees &&
            Number.isFinite(account.revenue) &&
            account.revenue >= this.minimumRevenue &&
            (
                !this.requiresSecurityTeam ||
                account.securityTeam === true
            )
        );
    }
}

class PositioningFramework {
    constructor({
        category,
        audience,
        problem,
        solution,
        differentiation,
        evidence
    }) {
        for (const [key, value] of Object.entries({
            category,
            audience,
            problem,
            solution,
            differentiation
        })) {
            requireText(value, key);
        }

        if (!Array.isArray(evidence) || evidence.length === 0) {
            throw new ValidationError(
                "At least one evidence point is required."
            );
        }

        this.category = category;
        this.audience = audience;
        this.problem = problem;
        this.solution = solution;
        this.differentiation = differentiation;
        this.evidence = [...evidence];
    }

    createStatement() {
        return (
            `For ${this.audience}, ${this.category} solves ` +
            `${this.problem}. Unlike conventional alternatives, ` +
            `${this.differentiation}. The solution provides ${this.solution}.`
        );
    }
}

class PricingTier {
    constructor({
        name,
        monthlyPrice,
        annualDiscount,
        onboardingFee,
        monthlyCost
    }) {
        requireText(name, "Pricing tier");

        requireRange(monthlyPrice, 0.01, Number.MAX_SAFE_INTEGER, "Price");
        requireRange(annualDiscount, 0, 0.99, "Discount");
        requireNonNegative(onboardingFee, "Onboarding fee");
        requireNonNegative(monthlyCost, "Monthly cost");

        this.name = name;
        this.monthlyPrice = monthlyPrice;
        this.annualDiscount = annualDiscount;
        this.onboardingFee = onboardingFee;
        this.monthlyCost = monthlyCost;
    }

    get annualContractValue() {
        return (
            this.monthlyPrice * 12 * (1 - this.annualDiscount) +
            this.onboardingFee
        );
    }

    get grossMargin() {
        return (
            (this.monthlyPrice - this.monthlyCost) /
            this.monthlyPrice
        );
    }
}

class CampaignChannel {
    constructor({
        name,
        budget,
        leads,
        conversionRate,
        annualRevenuePerCustomer
    }) {
        requireText(name, "Channel name");
        requireNonNegative(budget, "Budget");
        requireNonNegative(leads, "Leads");
        requireRange(conversionRate, 0, 1, "Conversion rate");
        requireNonNegative(
            annualRevenuePerCustomer,
            "Annual revenue"
        );

        this.name = name;
        this.budget = budget;
        this.leads = leads;
        this.conversionRate = conversionRate;
        this.annualRevenuePerCustomer = annualRevenuePerCustomer;
    }

    get expectedCustomers() {
        return this.leads * this.conversionRate;
    }

    get acquisitionCost() {
        return this.expectedCustomers === 0
            ? null
            : this.budget / this.expectedCustomers;
    }

    get expectedRevenue() {
        return this.expectedCustomers *
            this.annualRevenuePerCustomer;
    }

    get marketingROI() {
        if (this.budget === 0) {
            return this.expectedRevenue > 0 ? Infinity : 0;
        }

        return (
            (this.expectedRevenue - this.budget) / this.budget
        );
    }
}

class LaunchTask {
    constructor({ id, title, owner, dueDate, dependency = null }) {
        requireText(id, "Task ID");
        requireText(title, "Task title");
        requireText(owner, "Task owner");

        const parsedDate = new Date(dueDate);

        if (Number.isNaN(parsedDate.getTime())) {
            throw new ValidationError("Invalid task date.");
        }

        this.id = id;
        this.title = title;
        this.owner = owner;
        this.dueDate = parsedDate;
        this.dependency = dependency;
        this.state = LAUNCH_STATES.PLANNED;
    }
}

class LaunchManager extends EventEmitter {
    #tasks = new Map();

    addTask(task) {
        if (this.#tasks.has(task.id)) {
            throw new ValidationError(
                `Duplicate task ID: ${task.id}`
            );
        }

        this.#tasks.set(task.id, task);
    }

    validateDependencies() {
        for (const task of this.#tasks.values()) {
            if (
                task.dependency !== null &&
                !this.#tasks.has(task.dependency)
            ) {
                throw new ValidationError(
                    `Unknown dependency: ${task.dependency}`
                );
            }
        }

        // Detect cycles using depth-first traversal.
        const visiting = new Set();
        const visited = new Set();

        const visit = (id) => {
            if (visiting.has(id)) {
                throw new ValidationError(
                    `Circular task dependency at ${id}`
                );
            }

            if (visited.has(id)) {
                return;
            }

            visiting.add(id);

            const task = this.#tasks.get(id);

            if (task.dependency !== null) {
                visit(task.dependency);
            }

            visiting.delete(id);
            visited.add(id);
        };

        for (const id of this.#tasks.keys()) {
            visit(id);
        }
    }

    transition(id, newState) {
        const task = this.#tasks.get(id);

        if (!task) {
            throw new ValidationError(`Unknown task: ${id}`);
        }

        if (!Object.values(LAUNCH_STATES).includes(newState)) {
            throw new ValidationError("Invalid launch state.");
        }

        if (newState === LAUNCH_STATES.COMPLETED) {
            if (task.dependency) {
                const dependency = this.#tasks.get(task.dependency);

                if (
                    dependency.state !== LAUNCH_STATES.COMPLETED
                ) {
                    throw new ValidationError(
                        "Dependency has not been completed."
                    );
                }
            }
        }

        const previousState = task.state;
        task.state = newState;

        this.emit("taskTransition", {
            taskId: id,
            previousState,
            newState
        });
    }

    get tasks() {
        return [...this.#tasks.values()];
    }

    get completionRate() {
        if (this.#tasks.size === 0) return 0;

        const completed = this.tasks.filter(
            task => task.state === LAUNCH_STATES.COMPLETED
        ).length;

        return completed / this.#tasks.size;
    }

    getOverdue(referenceDate = new Date()) {
        return this.tasks.filter(
            task =>
                task.state !== LAUNCH_STATES.COMPLETED &&
                task.dueDate < referenceDate
        );
    }
}

class FunnelAnalytics {
    constructor({
        impressions,
        visitors,
        leads,
        qualifiedLeads,
        opportunities,
        customers,
        revenue,
        marketingSpend
    }) {
        const counts = {
            impressions,
            visitors,
            leads,
            qualifiedLeads,
            opportunities,
            customers
        };

        for (const [name, value] of Object.entries(counts)) {
            if (!Number.isInteger(value) || value < 0) {
                throw new ValidationError(
                    `${name} must be a non-negative integer.`
                );
            }
        }

        requireNonNegative(revenue, "Revenue");
        requireNonNegative(marketingSpend, "Marketing spend");

        if (
            visitors > impressions ||
            leads > visitors ||
            qualifiedLeads > leads ||
            opportunities > qualifiedLeads ||
            customers > opportunities
        ) {
            throw new ValidationError("Invalid funnel progression.");
        }

        Object.assign(this, counts, { revenue, marketingSpend });
    }

    static rate(numerator, denominator) {
        return denominator === 0 ? 0 : numerator / denominator;
    }

    report() {
        return {
            impressionToVisitor: FunnelAnalytics.rate(
                this.visitors, this.impressions
            ),
            visitorToLead: FunnelAnalytics.rate(
                this.leads, this.visitors
            ),
            leadQualification: FunnelAnalytics.rate(
                this.qualifiedLeads, this.leads
            ),
            opportunityConversion: FunnelAnalytics.rate(
                this.opportunities, this.qualifiedLeads
            ),
            customerConversion: FunnelAnalytics.rate(
                this.customers, this.opportunities
            ),
            CAC: this.customers === 0
                ? null
                : this.marketingSpend / this.customers,
            revenue: this.revenue,
            marketingSpend: this.marketingSpend
        };
    }
}

class GTMPlatform extends EventEmitter {
    constructor({ product, totalBudget }) {
        super();

        requireText(product, "Product");
        requireRange(
            totalBudget, 0.01, Number.MAX_SAFE_INTEGER, "Budget"
        );

        this.product = product;
        this.totalBudget = totalBudget;
        this.segments = [];
        this.channels = [];
        this.pricing = [];
        this.messages = [];
    }

    addSegment(segment) {
        this.segments.push(segment);
    }

    addChannel(channel) {
        this.channels.push(channel);
        this.emit("channelAdded", {
            name: channel.name,
            budget: channel.budget
        });
    }

    addPricing(tier) {
        this.pricing.push(tier);
    }

    addMessage(message) {
        requireText(message.audience, "Audience");
        requireText(message.headline, "Headline");
        requireText(message.callToAction, "CTA");

        this.messages.push(Object.freeze({ ...message }));
    }

    get allocatedBudget() {
        return this.channels.reduce(
            (sum, channel) => sum + channel.budget,
            0
        );
    }

    validateBudget() {
        if (this.allocatedBudget > this.totalBudget) {
            throw new BudgetError(
                `Allocated ${this.allocatedBudget} exceeds ` +
                `budget ${this.totalBudget}.`
            );
        }
    }

    marketRanking() {
        return [...this.segments].sort(
            (a, b) => b.score - a.score
        );
    }

    channelReport() {
        this.validateBudget();

        return this.channels.map(channel => ({
            name: channel.name,
            budget: channel.budget,
            expectedCustomers: channel.expectedCustomers,
            CAC: channel.acquisitionCost,
            expectedRevenue: channel.expectedRevenue,
            marketingROI: channel.marketingROI
        }));
    }

    report() {
        return {
            product: this.product,
            totalBudget: this.totalBudget,
            allocatedBudget: this.allocatedBudget,
            marketRanking: this.marketRanking(),
            channels: this.channelReport(),
            pricing: this.pricing.map(tier => ({
                name: tier.name,
                monthlyPrice: tier.monthlyPrice,
                ACV: tier.annualContractValue,
                grossMargin: tier.grossMargin
            })),
            messages: this.messages
        };
    }
}

async function exportReport(report, filename) {
    if (
        typeof filename !== "string" ||
        !/^[a-zA-Z0-9_-]+\.json$/.test(filename)
    ) {
        throw new ValidationError("Invalid report filename.");
    }

    const content = JSON.stringify(report, null, 2);

    await fs.writeFile(filename, content, {
        encoding: "utf8",
        flag: "w",
        mode: 0o600
    });
}

async function main() {
    const platform = new GTMPlatform({
        product: "SentinelSphere",
        totalBudget: 2_000_000
    });

    platform.on("channelAdded", event => {
        console.log(
            `Campaign registered: ${event.name}, ` +
            `Budget: INR ${event.budget.toLocaleString("en-IN")}`
        );
    });

    platform.addSegment(new MarketSegment({
        name: "Indian Mid-Market Technology",
        category: SEGMENTS.MID_MARKET,
        customers: 12000,
        annualContractValue: 450000,
        pain: 9,
        readiness: 8,
        competition: 6,
        accessibility: 9
    }));

    platform.addSegment(new MarketSegment({
        name: "Large Enterprises",
        category: SEGMENTS.ENTERPRISE,
        customers: 2500,
        annualContractValue: 1800000,
        pain: 9,
        readiness: 7,
        competition: 8,
        accessibility: 6
    }));

    platform.addSegment(new MarketSegment({
        name: "Technology Startups",
        category: SEGMENTS.STARTUP,
        customers: 18000,
        annualContractValue: 150000,
        pain: 7,
        readiness: 7,
        competition: 7,
        accessibility: 9
    }));

    const icp = new ICP({
        industry: "technology",
        minimumEmployees: 100,
        maximumEmployees: 2000,
        minimumRevenue: 50_000_000,
        requiresSecurityTeam: true
    });

    const accounts = [
        {
            name: "Alpha Technologies",
            industry: "technology",
            employees: 450,
            revenue: 250_000_000,
            securityTeam: true
        },
        {
            name: "Beta Startup",
            industry: "technology",
            employees: 30,
            revenue: 10_000_000,
            securityTeam: false
        }
    ];

    const positioning = new PositioningFramework({
        category: "Cloud Security and Attack Surface Management",
        audience: "Indian mid-market technology companies",
        problem: "limited visibility into exposed digital assets",
        solution: "continuous asset discovery and prioritized risk visibility",
        differentiation: "integrates exposure discovery with actionable risk prioritization",
        evidence: [
            "Measured discovery coverage",
            "Documented remediation outcomes"
        ]
    });

    platform.addMessage({
        audience: "CISOs",
        headline: "Know what is exposed before attackers find it.",
        valueProposition: positioning.createStatement(),
        callToAction: "Request a security exposure assessment"
    });

    const channels = [
        new CampaignChannel({
            name: CHANNELS.LINKEDIN,
            budget: 400000,
            leads: 800,
            conversionRate: 0.025,
            annualRevenuePerCustomer: 450000
        }),
        new CampaignChannel({
            name: CHANNELS.CONTENT,
            budget: 250000,
            leads: 500,
            conversionRate: 0.03,
            annualRevenuePerCustomer: 450000
        }),
        new CampaignChannel({
            name: CHANNELS.PARTNER,
            budget: 450000,
            leads: 300,
            conversionRate: 0.08,
            annualRevenuePerCustomer: 450000
        }),
        new CampaignChannel({
            name: CHANNELS.DIRECT,
            budget: 500000,
            leads: 200,
            conversionRate: 0.12,
            annualRevenuePerCustomer: 450000
        }),
        new CampaignChannel({
            name: CHANNELS.WEBINAR,
            budget: 200000,
            leads: 400,
            conversionRate: 0.04,
            annualRevenuePerCustomer: 450000
        }),
        new CampaignChannel({
            name: CHANNELS.SEARCH,
            budget: 200000,
            leads: 600,
            conversionRate: 0.02,
            annualRevenuePerCustomer: 450000
        })
    ];

    channels.forEach(channel => platform.addChannel(channel));

    platform.addPricing(new PricingTier({
        name: "Professional",
        monthlyPrice: 25000,
        annualDiscount: 0.10,
        onboardingFee: 50000,
        monthlyCost: 9000
    }));

    platform.addPricing(new PricingTier({
        name: "Business",
        monthlyPrice: 45000,
        annualDiscount: 0.12,
        onboardingFee: 100000,
        monthlyCost: 14000
    }));

    platform.addPricing(new PricingTier({
        name: "Enterprise",
        monthlyPrice: 120000,
        annualDiscount: 0.15,
        onboardingFee: 250000,
        monthlyCost: 36000
    }));

    const launch = new LaunchManager();

    launch.on("taskTransition", event => {
        console.log("Launch event:", event);
    });

    [
        {
            id: "research",
            title: "Customer interviews",
            owner: "Product Marketing",
            dueDate: "2027-01-05"
        },
        {
            id: "icp",
            title: "ICP validation",
            owner: "Sales Strategy",
            dueDate: "2027-01-15",
            dependency: "research"
        },
        {
            id: "pilot",
            title: "Pilot deployment",
            owner: "Engineering",
            dueDate: "2027-01-30",
            dependency: "icp"
        },
        {
            id: "messaging",
            title: "Positioning validation",
            owner: "Marketing",
            dueDate: "2027-02-05",
            dependency: "icp"
        },
        {
            id: "enablement",
            title: "Sales enablement",
            owner: "Sales Operations",
            dueDate: "2027-02-15",
            dependency: "pilot"
        },
        {
            id: "launch",
            title: "Public launch",
            owner: "Marketing",
            dueDate: "2027-03-01",
            dependency: "enablement"
        }
    ].forEach(task => launch.addTask(new LaunchTask(task)));

    launch.validateDependencies();

    const kpis = new FunnelAnalytics({
        impressions: 250000,
        visitors: 15000,
        leads: 1200,
        qualifiedLeads: 360,
        opportunities: 120,
        customers: 24,
        revenue: 10800000,
        marketingSpend: 2000000
    });

    const report = platform.report();

    console.log("\nMARKET PRIORITIES");

    for (const segment of platform.marketRanking()) {
        console.log(
            `${segment.name}: ${segment.score.toFixed(2)}/10`
        );
    }

    console.log("\nICP QUALIFICATION");

    for (const account of accounts) {
        console.log(
            `${account.name}: ${icp.qualifies(account) ? "QUALIFIED" : "NOT QUALIFIED"}`
        );
    }

    console.log("\nPOSITIONING");
    console.log(positioning.createStatement());

    console.log("\nCHANNEL PERFORMANCE");
    console.table(platform.channelReport());

    console.log("\nPRICING");
    console.table(report.pricing);

    console.log("\nFUNNEL ANALYTICS");
    console.table(kpis.report());

    console.log("\nLAUNCH TASKS");

    for (const task of launch.tasks) {
        console.log(
            `${task.id}: ${task.title} [${task.state}]`
        );
    }

    // Execute launch transitions in dependency order.
    for (const id of [
        "research",
        "icp",
        "pilot",
        "messaging",
        "enablement",
        "launch"
    ]) {
        launch.transition(id, LAUNCH_STATES.COMPLETED);
    }

    report.launch = {
        tasks: launch.tasks.map(task => ({
            id: task.id,
            title: task.title,
            state: task.state
        })),
        completionRate: launch.completionRate
    };

    report.kpis = kpis.report();

    await exportReport(report, "gtm_strategy_report.json");

    console.log("\nReport exported successfully.");
}

main().catch(error => {
    console.error(`${error.name}: ${error.message}`);
    process.exitCode = 1;
});
