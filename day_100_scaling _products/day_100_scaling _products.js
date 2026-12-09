
"use strict";

/**
 * Product Scaling Control Plane
 *
 * Event-driven model for infrastructure scaling, regional operations,
 * service ownership, localization, deployment safety, and reliability.
 *
 * Runtime: Node.js 18+
 */

const { EventEmitter } = require("node:events");
const crypto = require("node:crypto");
const fs = require("node:fs/promises");

class ScalingError extends Error {
    constructor(message, code = "SCALING_ERROR") {
        super(message);
        this.name = "ScalingError";
        this.code = code;
    }
}

const RegionState = Object.freeze({
    ACTIVE: "active",
    DEGRADED: "degraded",
    OFFLINE: "offline"
});

const DeploymentState = Object.freeze({
    PENDING: "pending",
    HEALTHY: "healthy",
    FAILED: "failed",
    ROLLED_BACK: "rolled_back"
});

const requiredString = (value, field) => {
    if (typeof value !== "string" || !value.trim()) {
        throw new ScalingError(`${field} is required`, "VALIDATION");
    }
    return value.trim();
};

const finiteNumber = (value, field, minimum = 0) => {
    if (
        typeof value !== "number" ||
        !Number.isFinite(value) ||
        value < minimum
    ) {
        throw new ScalingError(`Invalid ${field}`, "VALIDATION");
    }
    return value;
};

class Service {
    constructor({
        name,
        replicas,
        minReplicas,
        maxReplicas,
        capacityPerReplica,
        targetUtilization = 0.7,
        critical = false
    }) {
        this.name = requiredString(name, "Service name");
        this.replicas = finiteNumber(replicas, "replicas", 1);
        this.minReplicas = finiteNumber(minReplicas, "minimum replicas", 1);
        this.maxReplicas = finiteNumber(maxReplicas, "maximum replicas", 1);
        this.capacityPerReplica = finiteNumber(
            capacityPerReplica,
            "capacity"
        );
        this.targetUtilization = finiteNumber(
            targetUtilization,
            "target utilization"
        );
        this.critical = Boolean(critical);

        if (
            !Number.isInteger(this.replicas) ||
            !Number.isInteger(this.minReplicas) ||
            !Number.isInteger(this.maxReplicas) ||
            this.minReplicas > this.replicas ||
            this.replicas > this.maxReplicas ||
            this.targetUtilization > 1 ||
            this.targetUtilization <= 0 ||
            this.capacityPerReplica <= 0
        ) {
            throw new ScalingError(
                `Invalid scaling configuration for ${this.name}`,
                "VALIDATION"
            );
        }
    }

    capacity() {
        return this.replicas * this.capacityPerReplica;
    }
}

class RegionalRegistry {
    #regions = new Map();

    register(region) {
        const id = requiredString(region.id, "Region ID");

        if (this.#regions.has(id)) {
            throw new ScalingError("Region already exists", "DUPLICATE");
        }

        this.#regions.set(id, Object.freeze({
            id,
            country: requiredString(region.country, "Country"),
            language: requiredString(region.language, "Language"),
            currency: requiredString(region.currency, "Currency"),
            timezone: requiredString(region.timezone, "Timezone"),
            dataResidency: Boolean(region.dataResidency),
            state: region.state ?? RegionState.ACTIVE
        }));
    }

    get(id) {
        const region = this.#regions.get(id);
        if (!region) {
            throw new ScalingError(`Unknown region ${id}`, "NOT_FOUND");
        }
        return region;
    }

    available() {
        return [...this.#regions.values()].filter(
            region => region.state === RegionState.ACTIVE
        );
    }
}

class DemandWindow {
    #samples = [];

    record(timestamp, requests) {
        finiteNumber(timestamp, "timestamp");
        finiteNumber(requests, "requests");

        this.#samples.push({ timestamp, requests });

        // Retain only the latest 1000 observations.
        if (this.#samples.length > 1000) {
            this.#samples.shift();
        }
    }

    forecast() {
        if (!this.#samples.length) return 0;

        const recent = this.#samples.slice(-5);
        const totalWeight = recent.reduce(
            (_, sample, index) => _ + index + 1,
            0
        );

        const weightedDemand = recent.reduce(
            (sum, sample, index) =>
                sum + sample.requests * (index + 1),
            0
        );

        return Math.ceil(weightedDemand / totalWeight);
    }
}

class ScalingPolicy {
    constructor({
        cooldownMs = 60000,
        maximumChangeRatio = 0.5,
        scaleInEnabled = true
    } = {}) {
        this.cooldownMs = finiteNumber(cooldownMs, "cooldown");
        this.maximumChangeRatio = finiteNumber(
            maximumChangeRatio,
            "maximum change ratio"
        );

        if (maximumChangeRatio > 1) {
            throw new ScalingError("Change ratio cannot exceed 1");
        }

        this.scaleInEnabled = scaleInEnabled;
        this.lastChange = new Map();
    }

    evaluate(service, demand, now = Date.now()) {
        finiteNumber(demand, "demand");

        const targetCapacity =
            service.capacityPerReplica * service.targetUtilization;

        const required = Math.max(
            service.minReplicas,
            Math.ceil(demand / targetCapacity)
        );

        const bounded = Math.min(required, service.maxReplicas);
        const previous = service.replicas;
        const last = this.lastChange.get(service.name) ?? 0;

        if (now < last) {
            throw new ScalingError("Clock moved backwards");
        }

        if (now - last < this.cooldownMs && bounded !== previous) {
            return {
                service: service.name,
                action: "cooldown",
                replicas: previous,
                demand
            };
        }

        let desired = bounded;

        if (!this.scaleInEnabled && desired < previous) {
            desired = previous;
        }

        const maximumChange = Math.max(
            1,
            Math.floor(previous * this.maximumChangeRatio)
        );

        desired = Math.min(
            previous + maximumChange,
            Math.max(previous - maximumChange, desired)
        );

        const changed = desired !== previous;
        service.replicas = desired;

        if (changed) {
            this.lastChange.set(service.name, now);
        }

        const capacity = service.capacity();

        return {
            service: service.name,
            action: changed
                ? desired > previous ? "scale_out" : "scale_in"
                : "maintain",
            previous,
            desired,
            demand,
            capacity,
            utilization: capacity
                ? Number((demand / capacity * 100).toFixed(2))
                : 0,
            saturated: demand > capacity
        };
    }
}

class DeploymentController extends EventEmitter {
    #deployments = new Map();

    async deploy(service, region, healthCheck) {
        const deploymentId = crypto.randomUUID();

        if (region.state === RegionState.OFFLINE) {
            throw new ScalingError(
                "Deployment blocked: region offline",
                "REGION_UNAVAILABLE"
            );
        }

        const deployment = {
            id: deploymentId,
            service,
            region: region.id,
            state: DeploymentState.PENDING,
            createdAt: new Date().toISOString()
        };

        this.#deployments.set(deploymentId, deployment);
        this.emit("deployment.started", { ...deployment });

        try {
            if (typeof healthCheck !== "function") {
                throw new ScalingError("Health check is required");
            }

            const healthy = await healthCheck();

            deployment.state = healthy
                ? DeploymentState.HEALTHY
                : DeploymentState.FAILED;

            if (!healthy) {
                deployment.state = DeploymentState.ROLLED_BACK;
            }

            this.emit("deployment.completed", { ...deployment });
            return { ...deployment };
        } catch (error) {
            deployment.state = DeploymentState.ROLLED_BACK;

            this.emit("deployment.rolled_back", {
                ...deployment,
                error: error.message
            });

            throw new ScalingError(
                `Deployment rolled back: ${error.message}`,
                "DEPLOYMENT_FAILED"
            );
        }
    }

    list() {
        return [...this.#deployments.values()].map(
            deployment => ({ ...deployment })
        );
    }
}

class ReliabilityService {
    #requests = [];
    #latencies = [];

    constructor({
        availabilitySlo = 99.9,
        latencySloMs = 500,
        errorBudget = 0.001
    } = {}) {
        this.availabilitySlo = availabilitySlo;
        this.latencySloMs = latencySloMs;
        this.errorBudget = errorBudget;

        if (
            availabilitySlo <= 0 ||
            availabilitySlo > 100 ||
            latencySloMs <= 0 ||
            errorBudget < 0 ||
            errorBudget >= 1
        ) {
            throw new ScalingError("Invalid SLO configuration");
        }
    }

    record(latency, successful) {
        finiteNumber(latency, "latency");

        if (typeof successful !== "boolean") {
            throw new ScalingError("Success state must be boolean");
        }

        this.#requests.push(successful);
        this.#latencies.push(latency);

        if (this.#requests.length > 100000) {
            this.#requests.shift();
            this.#latencies.shift();
        }
    }

    evaluate() {
        const total = this.#requests.length;

        if (!total) {
            return {
                availability: 100,
                p95: 0,
                status: "NO_DATA"
            };
        }

        const successes = this.#requests.filter(Boolean).length;
        const availability = successes / total * 100;
        const sorted = [...this.#latencies].sort((a, b) => a - b);
        const p95 = sorted[Math.ceil(total * 0.95) - 1];

        const errorRate = 1 - successes / total;

        return {
            total,
            availability,
            p95,
            errorRate,
            errorBudgetRemaining: Math.max(
                0,
                this.errorBudget - errorRate
            ),
            status:
                availability >= this.availabilitySlo &&
                p95 <= this.latencySloMs
                    ? "HEALTHY"
                    : "SLO_BREACHED"
        };
    }
}

class OwnershipRegistry {
    #owners = new Map();

    assign(domain, team) {
        requiredString(domain, "Domain");
        requiredString(team, "Team");
        this.#owners.set(domain, team);
    }

    resolve(domain) {
        const team = this.#owners.get(domain);

        if (!team) {
            throw new ScalingError(
                `No owner for ${domain}`,
                "OWNER_NOT_FOUND"
            );
        }

        return team;
    }
}

class ProductControlPlane extends EventEmitter {
    constructor(config) {
        super();

        this.product = requiredString(config.product, "Product name");
        this.services = new Map();

        for (const definition of config.services) {
            const service = new Service(definition);
            if (this.services.has(service.name)) {
                throw new ScalingError("Duplicate service");
            }
            this.services.set(service.name, service);
        }

        this.regions = new RegionalRegistry();
        config.regions.forEach(region => this.regions.register(region));

        this.policy = new ScalingPolicy(config.scalingPolicy);
        this.deployments = new DeploymentController();
        this.reliability = new ReliabilityService(config.slo);
        this.ownership = new OwnershipRegistry();
        this.demands = new Map();

        this.deployments.on("deployment.rolled_back", event => {
            this.emit("incident.deployment_rollback", event);
        });
    }

    scale(serviceName, requests, now = Date.now()) {
        const service = this.services.get(serviceName);

        if (!service) {
            throw new ScalingError("Service not found");
        }

        let window = this.demands.get(serviceName);

        if (!window) {
            window = new DemandWindow();
            this.demands.set(serviceName, window);
        }

        window.record(now, requests);

        const forecast = window.forecast();
        const result = this.policy.evaluate(service, forecast, now);

        this.emit("scaling.evaluated", result);

        if (result.saturated) {
            this.emit("capacity.saturated", result);
        }

        return result;
    }

    async deploy(serviceName, regionId, healthCheck) {
        const service = this.services.get(serviceName);

        if (!service) {
            throw new ScalingError("Service not found");
        }

        const region = this.regions.get(regionId);

        return this.deployments.deploy(
            serviceName,
            region,
            healthCheck
        );
    }

    report() {
        return {
            product: this.product,
            generatedAt: new Date().toISOString(),
            services: [...this.services.values()].map(service => ({
                name: service.name,
                replicas: service.replicas,
                capacity: service.capacity()
            })),
            activeRegions: this.regions.available().map(r => r.id),
            reliability: this.reliability.evaluate(),
            deployments: this.deployments.list()
        };
    }
}

async function main() {
    const controlPlane = new ProductControlPlane({
        product: "Global Commerce Platform",

        services: [
            {
                name: "api",
                replicas: 3,
                minReplicas: 2,
                maxReplicas: 20,
                capacityPerReplica: 1000,
                targetUtilization: 0.7,
                critical: true
            },
            {
                name: "worker",
                replicas: 2,
                minReplicas: 1,
                maxReplicas: 12,
                capacityPerReplica: 500,
                targetUtilization: 0.7
            },
            {
                name: "database",
                replicas: 2,
                minReplicas: 2,
                maxReplicas: 8,
                capacityPerReplica: 1500,
                targetUtilization: 0.65,
                critical: true
            }
        ],

        regions: [
            {
                id: "india",
                country: "India",
                language: "en-IN",
                currency: "INR",
                timezone: "Asia/Kolkata",
                dataResidency: true
            },
            {
                id: "europe",
                country: "Germany",
                language: "de-DE",
                currency: "EUR",
                timezone: "Europe/Berlin"
            },
            {
                id: "us",
                country: "United States",
                language: "en-US",
                currency: "USD",
                timezone: "America/New_York"
            }
        ],

        scalingPolicy: {
            cooldownMs: 1000,
            maximumChangeRatio: 0.5
        },

        slo: {
            availabilitySlo: 99.9,
            latencySloMs: 500,
            errorBudget: 0.001
        }
    });

    controlPlane.ownership.assign("infrastructure", "Platform Engineering");
    controlPlane.ownership.assign("reliability", "SRE");
    controlPlane.ownership.assign("security", "Security Engineering");
    controlPlane.ownership.assign("localization", "Regional Product Teams");

    controlPlane.on("capacity.saturated", event => {
        console.error("CAPACITY ALERT:", event.service);
    });

    controlPlane.on("scaling.evaluated", event => {
        console.log("SCALING:", JSON.stringify(event));
    });

    for (const demand of [1200, 3500, 8500, 14000, 2500]) {
        const result = controlPlane.scale("api", demand);
        console.log(result);
        await new Promise(resolve => setTimeout(resolve, 1100));
    }

    for (const request of [
        [120, true],
        [180, true],
        [650, false],
        [200, true],
        [300, true]
    ]) {
        controlPlane.reliability.record(...request);
    }

    const deployment = await controlPlane.deploy(
        "api",
        "india",
        async () => true
    );

    console.log("DEPLOYMENT:", deployment);

    const report = controlPlane.report();
    const output = JSON.stringify(report, null, 2);

    console.log("\nFINAL PRODUCT REPORT\n", output);

    await fs.writeFile(
        "scaling-report.json",
        output + "\n",
        { encoding: "utf8", mode: 0o600 }
    );
}

if (require.main === module) {
    main().catch(error => {
        console.error("CONTROL PLANE FAILURE:", error.message);
        process.exitCode = 1;
    });
}

module.exports = {
    Service,
    RegionalRegistry,
    ScalingPolicy,
    ReliabilityService,
    OwnershipRegistry,
    ProductControlPlane
};
