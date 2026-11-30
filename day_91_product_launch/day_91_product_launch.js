"use strict";

/*
 * Product Launch Event-Driven Governance Engine
 *
 * Node.js 18+
 * No external dependencies.
 *
 * Demonstrates asynchronous readiness checks, event-driven workflows,
 * dependency resolution, stakeholder authorization, risk evaluation,
 * launch approval and controlled release execution.
 */

const { EventEmitter } = require("node:events");
const crypto = require("node:crypto");
const fs = require("node:fs/promises");

class LaunchError extends Error {}
class ValidationError extends LaunchError {}
class PolicyError extends LaunchError {}
class DependencyError extends LaunchError {}

const LaunchState = Object.freeze({
    PLANNING: "PLANNING",
    IN_PROGRESS: "IN_PROGRESS",
    READY: "READY",
    APPROVED: "APPROVED",
    LAUNCHED: "LAUNCHED",
    PAUSED: "PAUSED",
    CANCELLED: "CANCELLED",
    ROLLED_BACK: "ROLLED_BACK"
});

const TaskState = Object.freeze({
    PENDING: "PENDING",
    RUNNING: "RUNNING",
    COMPLETED: "COMPLETED",
    BLOCKED: "BLOCKED"
});

const Severity = Object.freeze({
    LOW: "LOW",
    MEDIUM: "MEDIUM",
    HIGH: "HIGH",
    CRITICAL: "CRITICAL"
});

function requireText(value, field) {
    if (typeof value !== "string" || value.trim().length === 0) {
        throw new ValidationError(`${field} must be a non-empty string.`);
    }
    return value.trim();
}

function riskSeverity(probability, impact) {
    const score = probability * impact;

    if (score >= 20) return Severity.CRITICAL;
    if (score >= 12) return Severity.HIGH;
    if (score >= 6) return Severity.MEDIUM;

    return Severity.LOW;
}

class Stakeholder {
    constructor({ id, name, department, email, authority = false }) {
        this.id = requireText(id, "Stakeholder ID");
        this.name = requireText(name, "Stakeholder name");
        this.department = requireText(department, "Department");
        this.email = requireText(email, "Email");

        if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(this.email)) {
            throw new ValidationError("Invalid stakeholder email.");
        }

        this.authority = Boolean(authority);
        Object.freeze(this);
    }
}

class LaunchTask {
    constructor({
        id,
        name,
        ownerId,
        dependencies = [],
        department,
        priority = 3
    }) {
        this.id = requireText(id, "Task ID");
        this.name = requireText(name, "Task name");
        this.ownerId = requireText(ownerId, "Task owner");
        this.department = requireText(department, "Department");

        if (!Array.isArray(dependencies)) {
            throw new ValidationError("Dependencies must be an array.");
        }

        if (new Set(dependencies).size !== dependencies.length) {
            throw new ValidationError("Duplicate task dependencies.");
        }

        if (!Number.isInteger(priority) || priority < 1 || priority > 5) {
            throw new ValidationError("Priority must be between 1 and 5.");
        }

        this.dependencies = new Set(dependencies);
        this.priority = priority;
        this.state = TaskState.PENDING;
        this.completedAt = null;
    }
}

class Risk {
    constructor({
        id,
        description,
        probability,
        impact,
        mitigation,
        ownerId
    }) {
        this.id = requireText(id, "Risk ID");
        this.description = requireText(description, "Risk description");
        this.mitigation = requireText(mitigation, "Mitigation");
        this.ownerId = requireText(ownerId, "Risk owner");

        for (const [field, value] of [
            ["Probability", probability],
            ["Impact", impact]
        ]) {
            if (!Number.isInteger(value) || value < 1 || value > 5) {
                throw new ValidationError(`${field} must be between 1 and 5.`);
            }
        }

        this.probability = probability;
        this.impact = impact;
        this.score = probability * impact;
        this.severity = riskSeverity(probability, impact);
        this.resolved = false;
    }
}

class ReadinessGate {
    constructor({ id, name, mandatory = true, validator }) {
        this.id = requireText(id, "Gate ID");
        this.name = requireText(name, "Gate name");

        if (typeof validator !== "function") {
            throw new ValidationError("Gate validator must be a function.");
        }

        this.mandatory = Boolean(mandatory);
        this.validator = validator;
        this.status = "PENDING";
        this.evidence = null;
    }

    async evaluate(context) {
        try {
            const result = await this.validator(context);

            if (
                !result ||
                typeof result.passed !== "boolean" ||
                typeof result.evidence !== "string" ||
                !result.evidence.trim()
            ) {
                throw new ValidationError("Invalid gate evaluation result.");
            }

            this.status = result.passed ? "PASSED" : "FAILED";
            this.evidence = result.evidence;

            return {
                gate: this.name,
                status: this.status,
                evidence: this.evidence
            };
        } catch (error) {
            this.status = "FAILED";
            this.evidence = error.message;

            return {
                gate: this.name,
                status: "FAILED",
                evidence: error.message
            };
        }
    }
}

class ProductLaunch extends EventEmitter {
    constructor({ product, market, releaseDate, strategy }) {
        super();

        this.id = crypto.randomUUID();
        this.product = requireText(product, "Product");
        this.market = requireText(market, "Market");
        this.strategy = requireText(strategy, "Strategy");

        if (!/^\d{4}-\d{2}-\d{2}$/.test(releaseDate)) {
            throw new ValidationError("Release date must use YYYY-MM-DD.");
        }

        const parsedDate = new Date(`${releaseDate}T00:00:00.000Z`);

        if (
            Number.isNaN(parsedDate.getTime()) ||
            parsedDate.toISOString().slice(0, 10) !== releaseDate
        ) {
            throw new ValidationError("Invalid release date.");
        }

        this.releaseDate = releaseDate;
        this.state = LaunchState.PLANNING;

        this.stakeholders = new Map();
        this.tasks = new Map();
        this.risks = new Map();
        this.gates = new Map();
        this.eventHistory = [];

        this.on("event", event => {
            this.eventHistory.push(event);
            console.log(`[EVENT] ${event.type}: ${event.message}`);
        });
    }

    record(type, message, metadata = {}) {
        const event = Object.freeze({
            id: crypto.randomUUID(),
            type,
            message,
            metadata: structuredClone(metadata),
            timestamp: new Date().toISOString()
        });

        this.emit("event", event);
    }

    requireState(...allowedStates) {
        if (!allowedStates.includes(this.state)) {
            throw new PolicyError(
                `Operation not allowed in state ${this.state}.`
            );
        }
    }

    addStakeholder(data) {
        const stakeholder = new Stakeholder(data);

        if (this.stakeholders.has(stakeholder.id)) {
            throw new ValidationError("Duplicate stakeholder.");
        }

        this.stakeholders.set(stakeholder.id, stakeholder);
        this.record("STAKEHOLDER_REGISTERED", stakeholder.name);
    }

    addTask(data) {
        this.requireState(LaunchState.PLANNING, LaunchState.IN_PROGRESS);

        const task = new LaunchTask(data);

        if (this.tasks.has(task.id)) {
            throw new ValidationError("Duplicate task.");
        }

        if (!this.stakeholders.has(task.ownerId)) {
            throw new ValidationError("Task owner is not registered.");
        }

        this.tasks.set(task.id, task);

        try {
            this.getExecutionOrder();
        } catch (error) {
            this.tasks.delete(task.id);
            throw error;
        }

        this.record("TASK_REGISTERED", task.name);
    }

    getExecutionOrder() {
        const indegree = new Map();
        const graph = new Map();

        for (const id of this.tasks.keys()) {
            indegree.set(id, 0);
            graph.set(id, []);
        }

        for (const task of this.tasks.values()) {
            for (const dependency of task.dependencies) {
                if (!this.tasks.has(dependency)) {
                    throw new DependencyError(
                        `Unknown dependency: ${dependency}`
                    );
                }

                graph.get(dependency).push(task.id);
                indegree.set(task.id, indegree.get(task.id) + 1);
            }
        }

        const queue = [...indegree.entries()]
            .filter(([, degree]) => degree === 0)
            .map(([id]) => id)
            .sort();

        const order = [];

        while (queue.length > 0) {
            const current = queue.shift();
            order.push(current);

            for (const dependent of graph.get(current)) {
                indegree.set(dependent, indegree.get(dependent) - 1);

                if (indegree.get(dependent) === 0) {
                    queue.push(dependent);
                    queue.sort();
                }
            }
        }

        if (order.length !== this.tasks.size) {
            throw new DependencyError("Circular dependency detected.");
        }

        return order;
    }

    async executeTask(id) {
        this.requireState(LaunchState.PLANNING, LaunchState.IN_PROGRESS);

        const task = this.tasks.get(id);

        if (!task) {
            throw new ValidationError(`Unknown task: ${id}`);
        }

        if (task.state === TaskState.COMPLETED) {
            return;
        }

        for (const dependency of task.dependencies) {
            if (this.tasks.get(dependency).state !== TaskState.COMPLETED) {
                task.state = TaskState.BLOCKED;
                throw new DependencyError(
                    `Task ${id} is blocked by ${dependency}.`
                );
            }
        }

        task.state = TaskState.RUNNING;
        this.state = LaunchState.IN_PROGRESS;

        this.record("TASK_STARTED", task.name);

        // Simulates asynchronous work without external services.
        await new Promise(resolve => setImmediate(resolve));

        task.state = TaskState.COMPLETED;
        task.completedAt = new Date().toISOString();

        this.record("TASK_COMPLETED", task.name);
    }

    addRisk(data) {
        const risk = new Risk(data);

        if (this.risks.has(risk.id)) {
            throw new ValidationError("Duplicate risk.");
        }

        if (!this.stakeholders.has(risk.ownerId)) {
            throw new ValidationError("Risk owner is not registered.");
        }

        this.risks.set(risk.id, risk);
        this.record("RISK_REGISTERED", risk.description);
    }

    resolveRisk(id, resolution) {
        const risk = this.risks.get(id);

        if (!risk) {
            throw new ValidationError("Risk does not exist.");
        }

        risk.resolved = true;
        risk.resolution = requireText(resolution, "Resolution");

        this.record("RISK_RESOLVED", risk.description);
    }

    addGate(data) {
        const gate = new ReadinessGate(data);

        if (this.gates.has(gate.id)) {
            throw new ValidationError("Duplicate gate.");
        }

        this.gates.set(gate.id, gate);
    }

    async evaluateReadiness() {
        this.requireState(LaunchState.PLANNING, LaunchState.IN_PROGRESS);

        const results = await Promise.all(
            [...this.gates.values()].map(gate => gate.evaluate(this))
        );

        const incompleteTasks = [...this.tasks.values()]
            .filter(task => task.state !== TaskState.COMPLETED)
            .map(task => task.id);

        const unresolvedHighRisks = [...this.risks.values()]
            .filter(risk =>
                !risk.resolved &&
                [Severity.HIGH, Severity.CRITICAL].includes(risk.severity)
            )
            .map(risk => risk.id);

        const failedGates = results
            .filter(result => {
                const gate = [...this.gates.values()]
                    .find(item => item.name === result.gate);

                return gate.mandatory && result.status !== "PASSED";
            })
            .map(result => result.gate);

        const ready =
            incompleteTasks.length === 0 &&
            unresolvedHighRisks.length === 0 &&
            failedGates.length === 0;

        if (ready) {
            this.state = LaunchState.READY;
        }

        return Object.freeze({
            ready,
            tasksPending: incompleteTasks,
            unresolvedHighRisks,
            failedMandatoryGates: failedGates,
            gateResults: results
        });
    }

    approve(approverId) {
        this.requireState(LaunchState.READY);

        const approver = this.stakeholders.get(approverId);

        if (!approver || !approver.authority) {
            throw new PolicyError("Launch approval authority is required.");
        }

        this.state = LaunchState.APPROVED;
        this.record("LAUNCH_APPROVED", approver.name);
    }

    launch() {
        this.requireState(LaunchState.APPROVED);

        const currentDate = new Date().toISOString().slice(0, 10);

        if (currentDate < this.releaseDate) {
            throw new PolicyError("Scheduled release date has not arrived.");
        }

        this.state = LaunchState.LAUNCHED;
        this.record("PRODUCT_RELEASED", this.product);
    }

    pause(reason) {
        this.requireState(
            LaunchState.IN_PROGRESS,
            LaunchState.READY,
            LaunchState.APPROVED,
            LaunchState.LAUNCHED
        );

        this.state = LaunchState.PAUSED;
        this.record("LAUNCH_PAUSED", requireText(reason, "Pause reason"));
    }

    rollback(reason) {
        this.requireState(LaunchState.LAUNCHED);

        this.state = LaunchState.ROLLED_BACK;
        this.record("RELEASE_ROLLED_BACK", requireText(reason, "Reason"));
    }

    report() {
        const tasks = [...this.tasks.values()];
        const completed = tasks.filter(
            task => task.state === TaskState.COMPLETED
        ).length;

        const risks = [...this.risks.values()];

        return {
            launchId: this.id,
            product: this.product,
            market: this.market,
            releaseDate: this.releaseDate,
            state: this.state,
            completionPercentage: tasks.length
                ? Number((completed / tasks.length * 100).toFixed(2))
                : 0,
            taskCount: tasks.length,
            completedTasks: completed,
            unresolvedRisks: risks.filter(risk => !risk.resolved).length,
            eventCount: this.eventHistory.length
        };
    }

    async exportReport(path) {
        const output = {
            report: this.report(),
            tasks: [...this.tasks.values()].map(task => ({
                id: task.id,
                name: task.name,
                owner: task.ownerId,
                state: task.state,
                dependencies: [...task.dependencies]
            })),
            risks: [...this.risks.values()].map(risk => ({
                id: risk.id,
                score: risk.score,
                severity: risk.severity,
                resolved: risk.resolved
            })),
            events: this.eventHistory
        };

        // Write reports to a controlled destination with restrictive permissions.
        await fs.writeFile(path, JSON.stringify(output, null, 2), {
            encoding: "utf8",
            mode: 0o600
        });
    }
}

async function main() {
    const launch = new ProductLaunch({
        product: "MarketPrism Analytics",
        market: "India",
        releaseDate: new Date().toISOString().slice(0, 10),
        strategy: "Phased B2B market introduction"
    });

    launch.addStakeholder({
        id: "P1",
        name: "Product Director",
        department: "Product",
        email: "director@example.com",
        authority: true
    });

    launch.addStakeholder({
        id: "E1",
        name: "Engineering Manager",
        department: "Engineering",
        email: "engineering@example.com"
    });

    launch.addStakeholder({
        id: "S1",
        name: "Security Manager",
        department: "Security",
        email: "security@example.com"
    });

    launch.addStakeholder({
        id: "M1",
        name: "Marketing Manager",
        department: "Marketing",
        email: "marketing@example.com"
    });

    launch.addTask({
        id: "A",
        name: "Approve product scope",
        ownerId: "P1",
        department: "Product"
    });

    launch.addTask({
        id: "B",
        name: "Deploy production infrastructure",
        ownerId: "E1",
        department: "Engineering",
        dependencies: ["A"]
    });

    launch.addTask({
        id: "C",
        name: "Complete security assessment",
        ownerId: "S1",
        department: "Security",
        dependencies: ["B"]
    });

    launch.addTask({
        id: "D",
        name: "Prepare marketing campaign",
        ownerId: "M1",
        department: "Marketing",
        dependencies: ["A"]
    });

    launch.addTask({
        id: "E",
        name: "Validate customer support readiness",
        ownerId: "P1",
        department: "Operations",
        dependencies: ["C", "D"]
    });

    launch.addRisk({
        id: "R1",
        description: "Unexpected production load",
        probability: 3,
        impact: 4,
        mitigation: "Load testing and autoscaling",
        ownerId: "E1"
    });

    launch.addRisk({
        id: "R2",
        description: "Security vulnerability",
        probability: 2,
        impact: 5,
        mitigation: "Security testing and access control",
        ownerId: "S1"
    });

    launch.addGate({
        id: "G1",
        name: "Technical readiness",
        validator: async context => ({
            passed: [...context.tasks.values()].every(
                task => task.state === TaskState.COMPLETED
            ),
            evidence: "All implementation tasks completed."
        })
    });

    launch.addGate({
        id: "G2",
        name: "Security readiness",
        validator: async context => ({
            passed: [...context.risks.values()]
                .filter(risk => risk.ownerId === "S1")
                .every(risk => risk.resolved),
            evidence: "Security-owned risks reviewed."
        })
    });

    launch.addGate({
        id: "G3",
        name: "Marketing readiness",
        validator: async () => ({
            passed: true,
            evidence: "Campaign materials approved."
        })
    });

    console.log("\nTASK EXECUTION ORDER");

    const executionOrder = launch.getExecutionOrder();
    console.log(executionOrder.join(" -> "));

    for (const taskId of executionOrder) {
        await launch.executeTask(taskId);
    }

    launch.resolveRisk("R1", "Load tests passed and autoscaling verified");
    launch.resolveRisk("R2", "Security assessment completed");

    console.log("\nREADINESS EVALUATION");

    const readiness = await launch.evaluateReadiness();
    console.log(JSON.stringify(readiness, null, 2));

    if (!readiness.ready) {
        throw new PolicyError("Launch readiness requirements failed.");
    }

    launch.approve("P1");
    launch.launch();

    console.log("\nLAUNCH REPORT");
    console.log(JSON.stringify(launch.report(), null, 2));

    await launch.exportReport("product_launch_report.json");

    // Demonstrate rejection of an invalid transition.
    try {
        launch.approve("P1");
    } catch (error) {
        console.log("\nEXPECTED POLICY ERROR:", error.message);
    }

    // Demonstrate dependency-cycle detection.
    try {
        launch.addTask({
            id: "F",
            name: "Circular task",
            ownerId: "P1",
            department: "Product",
            dependencies: ["F"]
        });
    } catch (error) {
        console.log("EXPECTED DEPENDENCY ERROR:", error.message);
    }
}

main().catch(error => {
    console.error("LAUNCH EXECUTION FAILED:", error.message);
    process.exitCode = 1;
});
