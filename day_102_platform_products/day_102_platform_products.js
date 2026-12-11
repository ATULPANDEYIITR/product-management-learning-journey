"use strict";

/*
 * Platform Products: API Gateway and Developer Ecosystem
 *
 * Runtime: Node.js 18+
 * Dependencies: Node.js standard library only.
 *
 * Models:
 * - API products and versioned endpoints
 * - Developer onboarding and application registration
 * - API credentials and scope authorization
 * - Subscription plans and request quotas
 * - Asynchronous request processing
 * - Rate limiting and idempotency
 * - Marketplace provider-consumer interactions
 * - Direct and cross-side network effects
 * - Platform policy enforcement and audit events
 */

const crypto = require("node:crypto");
const fs = require("node:fs/promises");
const path = require("node:path");
const EventEmitter = require("node:events");

// ============================================================
// ERRORS
// ============================================================

class PlatformError extends Error {
    constructor(message, code = "PLATFORM_ERROR") {
        super(message);
        this.name = "PlatformError";
        this.code = code;
    }
}

class ValidationError extends PlatformError {
    constructor(message) {
        super(message, "VALIDATION_ERROR");
    }
}

class AuthorizationError extends PlatformError {
    constructor(message) {
        super(message, "AUTHORIZATION_ERROR");
    }
}

class QuotaError extends PlatformError {
    constructor(message) {
        super(message, "QUOTA_EXCEEDED");
    }
}

class StateError extends PlatformError {
    constructor(message) {
        super(message, "INVALID_STATE");
    }
}

// ============================================================
// VALIDATION
// ============================================================

function requireString(value, field, maxLength = 120) {
    if (
        typeof value !== "string" ||
        value.trim().length === 0 ||
        value.length > maxLength
    ) {
        throw new ValidationError(`Invalid ${field}`);
    }

    return value.trim();
}

function requirePositiveInteger(value, field) {
    if (!Number.isSafeInteger(value) || value <= 0) {
        throw new ValidationError(`${field} must be a positive integer`);
    }

    return value;
}

function makeId(prefix) {
    return `${prefix}_${crypto.randomUUID()}`;
}

function sha256(value) {
    return crypto.createHash("sha256").update(value).digest("hex");
}

// ============================================================
// API PRODUCT CATALOG
// ============================================================

class ApiProduct {
    constructor({
        id,
        name,
        version,
        description,
        endpoints,
        status = "active",
    }) {
        this.id = requireString(id, "product ID");
        this.name = requireString(name, "product name");
        this.version = requireString(version, "API version");
        this.description = requireString(description, "description", 500);
        this.status = status;
        this.endpoints = new Map();

        if (!["active", "maintenance", "retired"].includes(status)) {
            throw new ValidationError("Invalid product status");
        }

        if (!Array.isArray(endpoints) || endpoints.length === 0) {
            throw new ValidationError("At least one endpoint is required");
        }

        for (const endpoint of endpoints) {
            this.addEndpoint(endpoint);
        }
    }

    addEndpoint({ path: endpointPath, method, scope, cost = 1 }) {
        const normalizedPath = requireString(endpointPath, "endpoint path");

        if (!normalizedPath.startsWith("/")) {
            throw new ValidationError("Endpoint path must start with /");
        }

        const normalizedMethod = requireString(method, "HTTP method").toUpperCase();

        if (!["GET", "POST", "PUT", "PATCH", "DELETE"].includes(normalizedMethod)) {
            throw new ValidationError("Unsupported HTTP method");
        }

        if (!Number.isFinite(cost) || cost <= 0) {
            throw new ValidationError("Endpoint cost must be positive");
        }

        const normalizedScope = requireString(scope, "required scope");
        const key = `${normalizedMethod}:${normalizedPath}`;

        if (this.endpoints.has(key)) {
            throw new ValidationError("Duplicate endpoint");
        }

        this.endpoints.set(key, Object.freeze({
            path: normalizedPath,
            method: normalizedMethod,
            scope: normalizedScope,
            cost,
        }));
    }

    getEndpoint(method, endpointPath) {
        return this.endpoints.get(
            `${method.toUpperCase()}:${endpointPath}`
        );
    }
}

// ============================================================
// DEVELOPER AND APPLICATION MANAGEMENT
// ============================================================

class Developer {
    constructor({ id, organization, email }) {
        this.id = requireString(id, "developer ID");
        this.organization = requireString(organization, "organization");
        this.email = requireString(email, "email");

        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(this.email)) {
            throw new ValidationError("Invalid email address");
        }

        this.status = "pending";
        this.applicationIds = new Set();
    }

    verify() {
        if (this.status === "suspended") {
            throw new StateError("Suspended developer cannot be verified");
        }

        this.status = "verified";
    }
}

class Application {
    constructor({ id, developerId, productId, name, requestedScopes }) {
        this.id = requireString(id, "application ID");
        this.developerId = requireString(developerId, "developer ID");
        this.productId = requireString(productId, "product ID");
        this.name = requireString(name, "application name");

        if (!(requestedScopes instanceof Set) || requestedScopes.size === 0) {
            throw new ValidationError("At least one scope is required");
        }

        this.requestedScopes = new Set(requestedScopes);
        this.approvedScopes = new Set();
        this.status = "draft";
        this.createdAt = new Date();
        this.requestCount = 0;
    }
}

// ============================================================
// SUBSCRIPTION AND USAGE CONTROL
// ============================================================

class Subscription {
    constructor({
        id,
        applicationId,
        tier,
        monthlyQuota,
        pricePerThousand,
    }) {
        this.id = requireString(id, "subscription ID");
        this.applicationId = requireString(applicationId, "application ID");
        this.tier = requireString(tier, "tier");

        this.monthlyQuota = requirePositiveInteger(
            monthlyQuota,
            "monthly quota"
        );

        if (!Number.isFinite(pricePerThousand) || pricePerThousand < 0) {
            throw new ValidationError("Invalid API price");
        }

        this.pricePerThousand = pricePerThousand;
        this.usage = 0;
        this.status = "active";
    }

    get remainingQuota() {
        return Math.max(0, this.monthlyQuota - this.usage);
    }

    get estimatedCost() {
        return this.usage * this.pricePerThousand / 1000;
    }

    canConsume(amount) {
        return (
            this.status === "active" &&
            amount > 0 &&
            this.usage + amount <= this.monthlyQuota
        );
    }

    consume(amount) {
        requirePositiveInteger(amount, "usage amount");

        if (this.status !== "active") {
            throw new StateError("Subscription is inactive");
        }

        if (!this.canConsume(amount)) {
            throw new QuotaError("Monthly subscription quota exceeded");
        }

        this.usage += amount;
    }
}

// ============================================================
// TOKEN BUCKET RATE LIMITER
// ============================================================

class TokenBucket {
    constructor({ capacity, refillPerSecond }) {
        this.capacity = requirePositiveInteger(capacity, "capacity");

        if (!Number.isFinite(refillPerSecond) || refillPerSecond <= 0) {
            throw new ValidationError("Invalid refill rate");
        }

        this.refillPerSecond = refillPerSecond;
        this.tokens = capacity;
        this.lastRefill = Date.now();
    }

    consume(amount = 1) {
        requirePositiveInteger(amount, "token amount");

        const now = Date.now();
        const elapsed = Math.max(0, now - this.lastRefill) / 1000;

        this.tokens = Math.min(
            this.capacity,
            this.tokens + elapsed * this.refillPerSecond
        );

        this.lastRefill = now;

        if (this.tokens < amount) {
            return false;
        }

        this.tokens -= amount;
        return true;
    }
}

// ============================================================
// NETWORK EFFECTS
// ============================================================

class NetworkModel {
    static metcalfeValue(n) {
        requirePositiveInteger(n, "participant count");
        return n * (n - 1) / 2;
    }

    static evaluate(participants) {
        const providers = participants.filter(
            item => item.role === "provider" || item.role === "both"
        );

        const consumers = participants.filter(
            item => item.role === "consumer" || item.role === "both"
        );

        const averageQuality = items => {
            if (items.length === 0) return 0;

            return items.reduce(
                (sum, item) => sum + item.quality,
                0
            ) / items.length;
        };

        const providerQuality = averageQuality(providers);
        const consumerQuality = averageQuality(consumers);

        const crossSideValue = providers.length * consumers.length;

        return {
            providers: providers.length,
            consumers: consumers.length,
            directValue:
                NetworkModel.metcalfeValue(
                    Math.max(1, providers.length)
                ) +
                NetworkModel.metcalfeValue(
                    Math.max(1, consumers.length)
                ),
            crossSideValue,
            qualityAdjustedValue:
                crossSideValue *
                (
                    providers.length && consumers.length
                        ? (providerQuality + consumerQuality) / 2
                        : 0
                ),
        };
    }
}

// ============================================================
// EVENT-DRIVEN PLATFORM ENGINE
// ============================================================

class PlatformEngine extends EventEmitter {
    constructor({ platformId, platformName, globalQuota }) {
        super();

        this.platformId = requireString(platformId, "platform ID");
        this.platformName = requireString(platformName, "platform name");
        this.globalQuota = requirePositiveInteger(
            globalQuota,
            "global quota"
        );

        this.globalUsage = 0;
        this.status = "active";

        this.products = new Map();
        this.developers = new Map();
        this.applications = new Map();
        this.subscriptions = new Map();
        this.credentials = new Map();
        this.rateLimiters = new Map();
        this.idempotency = new Map();
        this.participants = new Map();
        this.audit = [];

        this.on("api:success", event => {
            this.recordAudit("API_SUCCESS", event);
        });

        this.on("api:failure", event => {
            this.recordAudit("API_FAILURE", event);
        });

        this.on("application:approved", event => {
            this.recordAudit("APPLICATION_APPROVED", event);
        });
    }

    recordAudit(event, details) {
        this.audit.push({
            id: makeId("audit"),
            event,
            details,
            timestamp: new Date().toISOString(),
        });
    }

    addProduct(product) {
        if (this.products.has(product.id)) {
            throw new ValidationError("Product already registered");
        }

        this.products.set(product.id, product);
        this.recordAudit("PRODUCT_REGISTERED", { id: product.id });
    }

    registerDeveloper(developer) {
        if (this.developers.has(developer.id)) {
            throw new ValidationError("Developer already exists");
        }

        const duplicate = [...this.developers.values()].some(
            item => item.email.toLowerCase() === developer.email.toLowerCase()
        );

        if (duplicate) {
            throw new ValidationError("Email already registered");
        }

        this.developers.set(developer.id, developer);
        this.recordAudit("DEVELOPER_REGISTERED", { id: developer.id });
    }

    verifyDeveloper(developerId) {
        const developer = this.developers.get(developerId);

        if (!developer) {
            throw new ValidationError("Unknown developer");
        }

        developer.verify();
        this.recordAudit("DEVELOPER_VERIFIED", { id: developerId });
    }

    submitApplication(application) {
        const developer = this.developers.get(application.developerId);

        if (!developer || developer.status !== "verified") {
            throw new AuthorizationError(
                "Verified developer identity is required"
            );
        }

        if (!this.products.has(application.productId)) {
            throw new ValidationError("Unknown API product");
        }

        if (this.applications.has(application.id)) {
            throw new ValidationError("Application already exists");
        }

        application.status = "under_review";

        this.applications.set(application.id, application);
        developer.applicationIds.add(application.id);

        this.recordAudit("APPLICATION_SUBMITTED", {
            id: application.id,
        });
    }

    reviewApplication(applicationId, approvedScopes, approved) {
        const application = this.applications.get(applicationId);

        if (!application || application.status !== "under_review") {
            throw new StateError("Application is not awaiting review");
        }

        if (!approved) {
            application.status = "rejected";
            this.recordAudit("APPLICATION_REJECTED", { applicationId });
            return;
        }

        if (!(approvedScopes instanceof Set) || approvedScopes.size === 0) {
            throw new ValidationError("Approved scopes cannot be empty");
        }

        for (const scope of approvedScopes) {
            if (!application.requestedScopes.has(scope)) {
                throw new AuthorizationError(
                    `Unrequested scope cannot be approved: ${scope}`
                );
            }
        }

        application.approvedScopes = new Set(approvedScopes);
        application.status = "approved";

        this.emit("application:approved", { applicationId });
    }

    createSubscription(subscription) {
        const application = this.applications.get(
            subscription.applicationId
        );

        if (!application || application.status !== "approved") {
            throw new AuthorizationError(
                "Application approval is required"
            );
        }

        if (this.subscriptions.has(subscription.id)) {
            throw new ValidationError("Duplicate subscription");
        }

        this.subscriptions.set(subscription.id, subscription);

        this.rateLimiters.set(
            subscription.id,
            new TokenBucket({
                capacity: 100,
                refillPerSecond: 20,
            })
        );
    }

    issueCredential(applicationId, subscriptionId) {
        const application = this.applications.get(applicationId);
        const subscription = this.subscriptions.get(subscriptionId);

        if (
            !application ||
            application.status !== "approved" ||
            !subscription ||
            subscription.applicationId !== applicationId ||
            subscription.status !== "active"
        ) {
            throw new AuthorizationError("Invalid credential assignment");
        }

        const token = crypto.randomBytes(32).toString("hex");
        const tokenHash = sha256(token);

        this.credentials.set(tokenHash, {
            applicationId,
            subscriptionId,
            createdAt: new Date().toISOString(),
            revoked: false,
        });

        this.recordAudit("CREDENTIAL_ISSUED", { applicationId });

        // The plaintext token is returned once and never stored.
        return token;
    }

    revokeCredential(token) {
        const record = this.credentials.get(sha256(token));

        if (!record) {
            throw new ValidationError("Unknown credential");
        }

        record.revoked = true;
        this.recordAudit("CREDENTIAL_REVOKED", {
            applicationId: record.applicationId,
        });
    }

    async request({
        token,
        productId,
        method,
        endpointPath,
        idempotencyKey,
        payload = null,
    }) {
        try {
            if (this.status !== "active") {
                throw new StateError("Platform is unavailable");
            }

            if (typeof token !== "string" || token.length < 32) {
                throw new AuthorizationError("Invalid credential format");
            }

            const credential = this.credentials.get(sha256(token));

            if (!credential || credential.revoked) {
                throw new AuthorizationError(
                    "Invalid or revoked API credential"
                );
            }

            const application = this.applications.get(
                credential.applicationId
            );

            const subscription = this.subscriptions.get(
                credential.subscriptionId
            );

            if (
                !application ||
                application.status !== "approved" ||
                !subscription ||
                subscription.status !== "active"
            ) {
                throw new AuthorizationError(
                    "Application or subscription is inactive"
                );
            }

            if (application.productId !== productId) {
                throw new AuthorizationError(
                    "Credential is not assigned to this product"
                );
            }

            const product = this.products.get(productId);

            if (!product || product.status !== "active") {
                throw new StateError("API product is unavailable");
            }

            const endpoint = product.getEndpoint(method, endpointPath);

            if (!endpoint) {
                throw new ValidationError("Endpoint not found");
            }

            if (!application.approvedScopes.has(endpoint.scope)) {
                throw new AuthorizationError(
                    "Required API scope is not approved"
                );
            }

            if (
                typeof idempotencyKey !== "string" ||
                !/^[A-Za-z0-9_-]{8,100}$/.test(idempotencyKey)
            ) {
                throw new ValidationError("Invalid idempotency key");
            }

            const idempotencyId =
                `${credential.applicationId}:${idempotencyKey}`;

            if (this.idempotency.has(idempotencyId)) {
                return this.idempotency.get(idempotencyId);
            }

            const limiter = this.rateLimiters.get(subscription.id);

            if (!limiter.consume(1)) {
                throw new QuotaError("Rate limit exceeded");
            }

            const cost = endpoint.cost;

            if (!subscription.canConsume(cost)) {
                throw new QuotaError("Subscription quota exceeded");
            }

            if (this.globalUsage + cost > this.globalQuota) {
                throw new QuotaError("Platform-wide quota exceeded");
            }

            // Commit counters only after every policy check succeeds.
            subscription.consume(cost);
            this.globalUsage += cost;
            application.requestCount += 1;

            const response = Object.freeze({
                requestId: makeId("request"),
                applicationId: application.id,
                productId: product.id,
                endpoint: endpoint.path,
                method: endpoint.method,
                status: 200,
                usageCost: cost,
                estimatedCharge:
                    cost * subscription.pricePerThousand / 1000,
                timestamp: new Date().toISOString(),
                payloadAccepted: payload !== null,
            });

            this.idempotency.set(idempotencyId, response);

            this.emit("api:success", {
                applicationId: application.id,
                productId: product.id,
                requestId: response.requestId,
            });

            return response;
        } catch (error) {
            this.emit("api:failure", {
                code: error.code || "INTERNAL_ERROR",
                message: error.message,
            });

            throw error;
        }
    }

    addParticipant({ id, role, quality = 1 }) {
        requireString(id, "participant ID");

        if (!["provider", "consumer", "both"].includes(role)) {
            throw new ValidationError("Invalid participant role");
        }

        if (!Number.isFinite(quality) || quality < 0 || quality > 1) {
            throw new ValidationError("Quality must be between 0 and 1");
        }

        if (this.participants.has(id)) {
            throw new ValidationError("Participant already exists");
        }

        this.participants.set(id, { id, role, quality });
    }

    getNetworkMetrics() {
        return NetworkModel.evaluate([...this.participants.values()]);
    }

    getReport() {
        const applications = [...this.applications.values()];
        const subscriptions = [...this.subscriptions.values()];

        return {
            platform: this.platformName,
            products: this.products.size,
            developers: this.developers.size,
            applications: applications.length,
            approvedApplications: applications.filter(
                a => a.status === "approved"
            ).length,
            totalRequests: applications.reduce(
                (sum, a) => sum + a.requestCount,
                0
            ),
            globalUsage: this.globalUsage,
            estimatedRevenue: subscriptions.reduce(
                (sum, s) => sum + s.estimatedCost,
                0
            ),
            network: this.getNetworkMetrics(),
        };
    }

    async saveSnapshot(filePath) {
        const snapshot = {
            platformId: this.platformId,
            platformName: this.platformName,
            globalUsage: this.globalUsage,
            products: [...this.products.values()].map(p => ({
                id: p.id,
                name: p.name,
                version: p.version,
                status: p.status,
                endpoints: [...p.endpoints.values()],
            })),
            applications: [...this.applications.values()].map(a => ({
                id: a.id,
                developerId: a.developerId,
                productId: a.productId,
                status: a.status,
                approvedScopes: [...a.approvedScopes],
                requestCount: a.requestCount,
            })),
            audit: this.audit,
        };

        const absolute = path.resolve(filePath);
        const temporary = `${absolute}.${crypto.randomUUID()}.tmp`;

        try {
            await fs.mkdir(path.dirname(absolute), { recursive: true });
            await fs.writeFile(
                temporary,
                JSON.stringify(snapshot, null, 2),
                { encoding: "utf8", mode: 0o600, flag: "wx" }
            );
            await fs.rename(temporary, absolute);
        } catch (error) {
            await fs.rm(temporary, { force: true }).catch(() => {});
            throw error;
        }
    }
}

// ============================================================
// INTEGRATION TESTS
// ============================================================

const assert = require("node:assert/strict");

async function runTests() {
    const engine = new PlatformEngine({
        platformId: "enterprise_platform",
        platformName: "Enterprise Developer Platform",
        globalQuota: 10000,
    });

    engine.addProduct(new ApiProduct({
        id: "inventory_api",
        name: "Inventory API",
        version: "v1",
        description: "Enterprise inventory integration API",
        endpoints: [
            {
                path: "/items",
                method: "GET",
                scope: "inventory:read",
                cost: 2,
            },
            {
                path: "/items",
                method: "POST",
                scope: "inventory:write",
                cost: 5,
            },
        ],
    }));

    const developer = new Developer({
        id: "developer_acme",
        organization: "Acme Technologies",
        email: "api@acme.example",
    });

    engine.registerDeveloper(developer);
    engine.verifyDeveloper(developer.id);

    const application = new Application({
        id: "app_inventory",
        developerId: developer.id,
        productId: "inventory_api",
        name: "Inventory Connector",
        requestedScopes: new Set([
            "inventory:read",
            "inventory:write",
        ]),
    });

    engine.submitApplication(application);

    engine.reviewApplication(
        application.id,
        new Set(["inventory:read"]),
        true
    );

    const subscription = new Subscription({
        id: "sub_enterprise",
        applicationId: application.id,
        tier: "enterprise",
        monthlyQuota: 500,
        pricePerThousand: 3,
    });

    engine.createSubscription(subscription);

    const token = engine.issueCredential(
        application.id,
        subscription.id
    );

    const request = {
        token,
        productId: "inventory_api",
        method: "GET",
        endpointPath: "/items",
        idempotencyKey: "request_000001",
    };

    const first = await engine.request(request);
    assert.equal(first.status, 200);
    assert.equal(subscription.usage, 2);

    // Repeating the same idempotency key does not charge twice.
    const repeated = await engine.request(request);
    assert.equal(repeated.requestId, first.requestId);
    assert.equal(subscription.usage, 2);

    await assert.rejects(
        engine.request({
            ...request,
            method: "POST",
            idempotencyKey: "request_000002",
        }),
        AuthorizationError
    );

    engine.revokeCredential(token);

    await assert.rejects(
        engine.request({
            ...request,
            idempotencyKey: "request_000003",
        }),
        AuthorizationError
    );

    engine.addParticipant({
        id: "supplier_01",
        role: "provider",
        quality: 0.95,
    });

    engine.addParticipant({
        id: "buyer_01",
        role: "consumer",
        quality: 0.9,
    });

    const metrics = engine.getNetworkMetrics();
    assert.equal(metrics.crossSideValue, 1);

    console.log("All integration tests passed.");
}

// ============================================================
// EXECUTABLE SCENARIO
// ============================================================

async function main() {
    const engine = new PlatformEngine({
        platformId: "marketplace_001",
        platformName: "Enterprise API Marketplace",
        globalQuota: 1_000_000,
    });

    engine.addProduct(new ApiProduct({
        id: "commerce_api",
        name: "Commerce API",
        version: "v1",
        description: "Product discovery and order integration",
        endpoints: [
            {
                path: "/catalog",
                method: "GET",
                scope: "catalog:read",
                cost: 1,
            },
            {
                path: "/orders",
                method: "POST",
                scope: "orders:write",
                cost: 3,
            },
        ],
    }));

    const developer = new Developer({
        id: "dev_001",
        organization: "Acme Technologies",
        email: "developer@acme.example",
    });

    engine.registerDeveloper(developer);
    engine.verifyDeveloper(developer.id);

    const application = new Application({
        id: "app_001",
        developerId: developer.id,
        productId: "commerce_api",
        name: "Acme Commerce Connector",
        requestedScopes: new Set([
            "catalog:read",
            "orders:write",
        ]),
    });

    engine.submitApplication(application);

    engine.reviewApplication(
        application.id,
        new Set(["catalog:read", "orders:write"]),
        true
    );

    const subscription = new Subscription({
        id: "sub_001",
        applicationId: application.id,
        tier: "enterprise",
        monthlyQuota: 100000,
        pricePerThousand: 2,
    });

    engine.createSubscription(subscription);

    const token = engine.issueCredential(
        application.id,
        subscription.id
    );

    const response = await engine.request({
        token,
        productId: "commerce_api",
        method: "GET",
        endpointPath: "/catalog",
        idempotencyKey: "catalog_000001",
    });

    engine.addParticipant({
        id: "provider_001",
        role: "provider",
        quality: 0.96,
    });

    engine.addParticipant({
        id: "consumer_001",
        role: "consumer",
        quality: 0.92,
    });

    console.log("\nAPI RESPONSE");
    console.log(JSON.stringify(response, null, 2));

    console.log("\nPLATFORM REPORT");
    console.log(JSON.stringify(engine.getReport(), null, 2));

    console.log("\nAUDIT EVENTS:", engine.audit.length);

    await runTests();
}

if (require.main === module) {
    main().catch(error => {
        console.error("Platform execution failed:", error.message);
        process.exitCode = 1;
    });
}

module.exports = {
    PlatformEngine,
    ApiProduct,
    Developer,
    Application,
    Subscription,
    NetworkModel,
    TokenBucket,
    PlatformError,
    ValidationError,
    AuthorizationError,
    QuotaError,
    StateError,
};
