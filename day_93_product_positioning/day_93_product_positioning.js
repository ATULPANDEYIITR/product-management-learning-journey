"use strict";

/*
 * Product Positioning and Competitive Intelligence System.
 *
 * Node.js 18+
 * No external dependencies.
 *
 * Implements event-driven competitive analysis, market segmentation,
 * differentiation evaluation, and value proposition management.
 */

const { EventEmitter } = require("node:events");
const fs = require("node:fs/promises");

class PositioningError extends Error {}
class ValidationError extends PositioningError {}
class ProductNotFoundError extends PositioningError {}
class EvidenceError extends PositioningError {}

const STRATEGIES = Object.freeze({
    COST_LEADERSHIP: "cost_leadership",
    DIFFERENTIATION: "differentiation",
    FOCUS: "focus",
    PREMIUM: "premium",
    BALANCED: "balanced"
});

const REQUIRED_ATTRIBUTES = Object.freeze([
    "quality",
    "innovation",
    "reliability",
    "customerSupport"
]);

function validateText(value, field) {
    if (typeof value !== "string" || value.trim().length === 0) {
        throw new ValidationError(`${field} must be a non-empty string.`);
    }

    return value.trim();
}

function validateRating(value, field) {
    if (
        typeof value !== "number" ||
        !Number.isFinite(value) ||
        value < 0 ||
        value > 10
    ) {
        throw new ValidationError(`${field} must be between 0 and 10.`);
    }
}

function validatePrice(value) {
    if (!Number.isFinite(value) || value <= 0) {
        throw new ValidationError("Price must be a positive finite number.");
    }
}

function createProduct(data) {
    if (!data || typeof data !== "object") {
        throw new ValidationError("Product data must be an object.");
    }

    validatePrice(data.price);

    for (const attribute of REQUIRED_ATTRIBUTES) {
        validateRating(data[attribute], attribute);
    }

    const features = new Set(
        (data.features || []).map(feature =>
            validateText(feature, "Feature").toLowerCase()
        )
    );

    return Object.freeze({
        id: validateText(data.id, "Product ID"),
        name: validateText(data.name, "Product name"),
        company: validateText(data.company, "Company"),
        category: validateText(data.category, "Category"),
        price: data.price,
        quality: data.quality,
        innovation: data.innovation,
        reliability: data.reliability,
        customerSupport: data.customerSupport,
        features
    });
}

class MarketSegment {
    constructor(data) {
        this.name = validateText(data.name, "Segment name");

        this.preferences = Object.freeze({
            price: data.priceSensitivity,
            quality: data.qualityImportance,
            innovation: data.innovationImportance
        });

        for (const [key, value] of Object.entries(this.preferences)) {
            validateRating(value, key);
        }

        if (!Array.isArray(data.needs) || data.needs.length === 0) {
            throw new ValidationError("At least one customer need is required.");
        }

        this.needs = Object.freeze(
            data.needs.map(need => validateText(need, "Customer need"))
        );

        Object.freeze(this);
    }
}

class CompetitivePositioningSystem extends EventEmitter {
    #products = new Map();
    #segments = new Map();
    #policies = new Map();
    #reviews = new Map();

    constructor() {
        super();

        this.setPolicy("default", {
            weights: {
                price: 1,
                quality: 1,
                innovation: 1,
                reliability: 1,
                customerSupport: 0.8
            },
            threshold: 1.5
        });
    }

    setPolicy(name, policy) {
        const key = validateText(name, "Policy name");

        const expected = [
            "price",
            "quality",
            "innovation",
            "reliability",
            "customerSupport"
        ];

        if (!policy || typeof policy.weights !== "object") {
            throw new ValidationError("A valid weight configuration is required.");
        }

        const keys = Object.keys(policy.weights);

        if (
            expected.some(key => !keys.includes(key)) ||
            keys.some(key => !expected.includes(key))
        ) {
            throw new ValidationError("Policy weights are incomplete or invalid.");
        }

        const weights = {};

        for (const key of expected) {
            const value = policy.weights[key];

            if (!Number.isFinite(value) || value < 0) {
                throw new ValidationError(`Invalid weight: ${key}`);
            }

            weights[key] = value;
        }

        if (Object.values(weights).reduce((a, b) => a + b, 0) === 0) {
            throw new ValidationError("At least one weight must be positive.");
        }

        const threshold = policy.threshold ?? 1.5;

        if (!Number.isFinite(threshold) || threshold < 0) {
            throw new ValidationError("Invalid differentiation threshold.");
        }

        this.#policies.set(key, Object.freeze({
            weights: Object.freeze(weights),
            threshold
        }));
    }

    registerProduct(data) {
        const product = createProduct(data);

        if (this.#products.has(product.id)) {
            throw new ValidationError(`Duplicate product: ${product.id}`);
        }

        this.#products.set(product.id, product);

        this.emit("product:registered", {
            productId: product.id,
            timestamp: new Date().toISOString()
        });

        return product.id;
    }

    registerSegment(data) {
        const segment = new MarketSegment(data);
        const key = segment.name.toLowerCase();

        if (this.#segments.has(key)) {
            throw new ValidationError("Customer segment already exists.");
        }

        this.#segments.set(key, segment);

        this.emit("segment:registered", { name: segment.name });
    }

    getProduct(id) {
        const product = this.#products.get(id);

        if (!product) {
            throw new ProductNotFoundError(`Product not found: ${id}`);
        }

        return product;
    }

    calculatePreferences(segment) {
        const weights = {
            price: segment.preferences.price,
            quality: segment.preferences.quality,
            innovation: segment.preferences.innovation,
            reliability: segment.preferences.quality,
            customerSupport: segment.preferences.quality
        };

        const total = Object.values(weights).reduce((sum, value) => sum + value, 0);

        if (total === 0) {
            throw new ValidationError("Segment preferences cannot all be zero.");
        }

        return Object.fromEntries(
            Object.entries(weights).map(([key, value]) => [
                key,
                value / total
            ])
        );
    }

    calculateAttributes(product, maximumPrice) {
        return {
            price: 10 * (1 - product.price / maximumPrice),
            quality: product.quality,
            innovation: product.innovation,
            reliability: product.reliability,
            customerSupport: product.customerSupport
        };
    }

    score(product, segment, maximumPrice, policy) {
        const preferences = this.calculatePreferences(segment);
        const attributes = this.calculateAttributes(product, maximumPrice);

        let score = 0;

        for (const [key, weight] of Object.entries(policy.weights)) {
            score += attributes[key] * weight * preferences[key];
        }

        return Number(score.toFixed(2));
    }

    evaluate(targetId, competitorIds, segmentName, policyName = "default") {
        const target = this.getProduct(targetId);
        const segment = this.#segments.get(segmentName.toLowerCase());
        const policy = this.#policies.get(policyName);

        if (!segment) {
            throw new ValidationError("Unknown customer segment.");
        }

        if (!policy) {
            throw new ValidationError("Unknown positioning policy.");
        }

        if (!Array.isArray(competitorIds) || competitorIds.length === 0) {
            throw new EvidenceError("At least one competitor is required.");
        }

        if (new Set(competitorIds).size !== competitorIds.length) {
            throw new ValidationError("Duplicate competitor identifiers.");
        }

        const competitors = competitorIds.map(id => this.getProduct(id));

        if (competitors.some(product => product.id === targetId)) {
            throw new ValidationError("Target product cannot be its own competitor.");
        }

        if (competitors.some(product => product.category !== target.category)) {
            throw new ValidationError("Competitors must belong to the same category.");
        }

        const maximumPrice = Math.max(
            target.price,
            ...competitors.map(product => product.price)
        );

        const targetScore = this.score(target, segment, maximumPrice, policy);

        const competitorScores = competitors.map(product =>
            this.score(product, segment, maximumPrice, policy)
        );

        const average = competitorScores.reduce((sum, value) => sum + value, 0)
            / competitorScores.length;

        const differences = {};

        for (const key of [
            "price",
            "quality",
            "innovation",
            "reliability",
            "customerSupport"
        ]) {
            const targetValue = this.calculateAttributes(target, maximumPrice)[key];

            const competitorAverage = competitors.reduce(
                (sum, product) =>
                    sum + this.calculateAttributes(product, maximumPrice)[key],
                0
            ) / competitors.length;

            differences[key] = Number(
                (targetValue - competitorAverage).toFixed(2)
            );
        }

        const advantages = Object.entries(differences)
            .filter(([, difference]) => difference >= policy.threshold)
            .map(([key]) => key);

        const gaps = Object.entries(differences)
            .filter(([, difference]) => difference <= -policy.threshold)
            .map(([key]) => key);

        let strategy = STRATEGIES.BALANCED;

        if (differences.price >= 2) {
            strategy = STRATEGIES.COST_LEADERSHIP;
        } else if (differences.quality >= 2 || differences.innovation >= 2) {
            strategy = STRATEGIES.DIFFERENTIATION;
        } else if (targetScore >= 8) {
            strategy = STRATEGIES.PREMIUM;
        } else if (advantages.length > 0) {
            strategy = STRATEGIES.FOCUS;
        }

        const strongest = Object.entries(differences)
            .sort((a, b) => b[1] - a[1])[0];

        const valueProposition = strongest[1] > 0
            ? `${target.name} delivers a measurable ${strongest[0]} advantage for ${segment.name}.`
            : `${target.name} serves ${segment.name} through its combined product attributes.`;

        const result = Object.freeze({
            productId: target.id,
            segment: segment.name,
            score: targetScore,
            competitorAverage: Number(average.toFixed(2)),
            marketPosition: targetScore >= Math.max(...competitorScores)
                ? "leader"
                : targetScore > average ? "challenger" : "follower",
            strategy,
            differences: Object.freeze(differences),
            advantages: Object.freeze(advantages),
            gaps: Object.freeze(gaps),
            valueProposition
        });

        this.emit("positioning:evaluated", result);

        return result;
    }

    /*
     * Customer research is stored separately from product attributes.
     * A claimed advantage is not automatically accepted as verified evidence.
     */
    addEvidence(productId, evidence) {
        this.getProduct(productId);

        if (!evidence || typeof evidence !== "object") {
            throw new ValidationError("Evidence must be an object.");
        }

        const type = validateText(evidence.type, "Evidence type");
        const description = validateText(evidence.description, "Description");

        if (evidence.verified !== true) {
            throw new EvidenceError("Only verified evidence can be registered.");
        }

        const record = Object.freeze({
            type,
            description,
            verified: true,
            recordedAt: new Date().toISOString()
        });

        if (!this.#reviews.has(productId)) {
            this.#reviews.set(productId, []);
        }

        this.#reviews.get(productId).push(record);

        this.emit("evidence:registered", { productId, type });
    }

    getEvidence(productId) {
        this.getProduct(productId);
        return [...(this.#reviews.get(productId) || [])];
    }

    async generateReport(results, filename) {
        if (!Array.isArray(results) || results.length === 0) {
            throw new EvidenceError("Cannot generate an empty report.");
        }

        if (typeof filename !== "string" || !filename.endsWith(".json")) {
            throw new ValidationError("Report must use a JSON filename.");
        }

        const content = JSON.stringify({
            generatedAt: new Date().toISOString(),
            resultCount: results.length,
            results
        }, null, 2);

        await fs.writeFile(filename, content, {
            encoding: "utf8",
            flag: "wx",
            mode: 0o600
        });

        this.emit("report:generated", { filename });
    }
}

async function main() {
    const system = new CompetitivePositioningSystem();

    system.on("product:registered", event => {
        console.log("Product registered:", event.productId);
    });

    system.on("positioning:evaluated", result => {
        console.log("Evaluation completed:", result.productId);
    });

    system.on("evidence:registered", event => {
        console.log("Verified evidence recorded:", event.type);
    });

    system.on("report:generated", event => {
        console.log("Report created:", event.filename);
    });

    system.registerSegment({
        name: "Enterprise Customers",
        needs: ["security", "reliability", "scalability"],
        priceSensitivity: 4,
        qualityImportance: 9,
        innovationImportance: 8
    });

    system.registerProduct({
        id: "P001",
        name: "Nexus Enterprise",
        company: "Nexus Systems",
        category: "Enterprise Software",
        price: 1200,
        quality: 9.2,
        innovation: 9,
        reliability: 9.5,
        customerSupport: 9,
        features: ["Security", "Automation", "Analytics"]
    });

    system.registerProduct({
        id: "P002",
        name: "Core Business Suite",
        company: "Core Technologies",
        category: "Enterprise Software",
        price: 950,
        quality: 8,
        innovation: 7,
        reliability: 8.2,
        customerSupport: 7.5,
        features: ["Analytics", "Reporting"]
    });

    system.registerProduct({
        id: "P003",
        name: "Velocity Platform",
        company: "Velocity Labs",
        category: "Enterprise Software",
        price: 1500,
        quality: 8.7,
        innovation: 9.5,
        reliability: 8.5,
        customerSupport: 8,
        features: ["Automation", "Integration"]
    });

    system.addEvidence("P001", {
        type: "customer_validation",
        description: "Verified enterprise customer satisfaction assessment.",
        verified: true
    });

    const results = [];

    for (const targetId of ["P001", "P002", "P003"]) {
        const competitors = ["P001", "P002", "P003"]
            .filter(id => id !== targetId);

        results.push(
            system.evaluate(
                targetId,
                competitors,
                "enterprise customers"
            )
        );
    }

    console.log("\nCOMPETITIVE POSITIONING");
    console.log("=======================");

    console.table(results.map(result => ({
        product: result.productId,
        score: result.score,
        position: result.marketPosition,
        strategy: result.strategy
    })));

    for (const result of results) {
        console.log(`\n${result.productId}: ${result.valueProposition}`);
        console.log("Advantages:", result.advantages);
        console.log("Gaps:", result.gaps);
    }

    console.log("\nVerified evidence:", system.getEvidence("P001").length);

    // The report is intentionally created only if the file does not exist.
    try {
        await system.generateReport(results, "positioning_results.json");
    } catch (error) {
        if (error.code === "EEXIST") {
            console.error("Report already exists. No file was overwritten.");
        } else {
            throw error;
        }
    }

    // Invalid product data must be rejected.
    try {
        system.registerProduct({
            id: "INVALID",
            name: "Invalid Product",
            company: "Example",
            category: "Enterprise Software",
            price: -100,
            quality: 5,
            innovation: 5,
            reliability: 5,
            customerSupport: 5
        });
    } catch (error) {
        console.log("\nValidation test passed:", error.message);
    }
}

main().catch(error => {
    console.error("Positioning system failure:", error.message);
    process.exitCode = 1;
});
