"use strict";

/**
 * Enterprise Product Management and Governance System.
 * Node.js 18+; no external dependencies.
 */

const crypto = require("node:crypto");

const Role = Object.freeze({
    ADMIN: "ADMIN",
    PRODUCT_MANAGER: "PRODUCT_MANAGER",
    SECURITY_OFFICER: "SECURITY_OFFICER",
    COMPLIANCE_OFFICER: "COMPLIANCE_OFFICER",
    DEVELOPER: "DEVELOPER",
    VIEWER: "VIEWER"
});

const Classification = Object.freeze({
    PUBLIC: "PUBLIC",
    INTERNAL: "INTERNAL",
    CONFIDENTIAL: "CONFIDENTIAL",
    RESTRICTED: "RESTRICTED"
});

const Status = Object.freeze({
    DRAFT: "DRAFT",
    UNDER_REVIEW: "UNDER_REVIEW",
    APPROVED: "APPROVED",
    IMPLEMENTED: "IMPLEMENTED",
    REJECTED: "REJECTED"
});

class GovernanceError extends Error {
    constructor(message) {
        super(message);
        this.name = "GovernanceError";
    }
}

class EnterpriseProductManager {
    static FRAMEWORKS = new Set([
        "ISO27001", "SOC2", "GDPR", "NIST", "HIPAA", "PCI_DSS"
    ]);

    static PERMISSIONS = Object.freeze({
        ADMIN: new Set(["*"]),
        PRODUCT_MANAGER: new Set([
            "requirement.create", "requirement.update",
            "requirement.submit", "requirement.approve",
            "integration.create", "requirement.read"
        ]),
        SECURITY_OFFICER: new Set([
            "requirement.read", "requirement.security",
            "integration.create"
        ]),
        COMPLIANCE_OFFICER: new Set([
            "requirement.read", "requirement.compliance",
            "requirement.approve"
        ]),
        DEVELOPER: new Set([
            "requirement.read", "requirement.implement"
        ]),
        VIEWER: new Set(["requirement.read"])
    });

    static CLEARANCE = Object.freeze({
        PUBLIC: 1,
        INTERNAL: 2,
        CONFIDENTIAL: 3,
        RESTRICTED: 4
    });

    static ROLE_CLEARANCE = Object.freeze({
        ADMIN: 4,
        PRODUCT_MANAGER: 3,
        SECURITY_OFFICER: 4,
        COMPLIANCE_OFFICER: 3,
        DEVELOPER: 2,
        VIEWER: 1
    });

    constructor() {
        this.users = new Map();
        this.requirements = new Map();
        this.integrations = new Map();
        this.auditLog = [];
    }

    id() {
        return crypto.randomUUID();
    }

    audit(actor, action, resource) {
        this.auditLog.push(Object.freeze({
            eventId: this.id(),
            actorId: actor.id,
            action,
            resource,
            timestamp: new Date().toISOString()
        }));
    }

    authorize(actor, permission) {
        if (!actor || !this.users.has(actor.id) ||
            this.users.get(actor.id) !== actor || !actor.active) {
            throw new GovernanceError("Invalid or inactive user.");
        }

        const permissions = EnterpriseProductManager.PERMISSIONS[actor.role];

        if (!permissions ||
            (!permissions.has("*") && !permissions.has(permission))) {
            throw new GovernanceError(
                `Access denied: ${actor.role} cannot perform ${permission}.`
            );
        }
    }

    registerUser(name, role) {
        if (typeof name !== "string" || !name.trim() || name.length > 100) {
            throw new TypeError("Name must contain 1-100 characters.");
        }

        if (!Object.hasOwn(EnterpriseProductManager.PERMISSIONS, role)) {
            throw new TypeError("Invalid user role.");
        }

        const user = {
            id: this.id(),
            name: name.trim(),
            role,
            active: true
        };

        this.users.set(user.id, user);
        this.audit(user, "USER_REGISTERED", user.id);
        return user;
    }

    validateFrameworks(frameworks) {
        if (!Array.isArray(frameworks) || frameworks.length > 20) {
            throw new TypeError("Frameworks must be an array of at most 20 items.");
        }

        if (new Set(frameworks).size !== frameworks.length) {
            throw new TypeError("Duplicate compliance frameworks.");
        }

        for (const framework of frameworks) {
            if (!EnterpriseProductManager.FRAMEWORKS.has(framework)) {
                throw new TypeError(`Unsupported framework: ${framework}`);
            }
        }
    }

    getRequirementInternal(id) {
        if (typeof id !== "string") {
            throw new TypeError("Invalid requirement ID.");
        }

        const requirement = this.requirements.get(id);

        if (!requirement) {
            throw new GovernanceError("Requirement not found.");
        }

        return requirement;
    }

    createRequirement(actor, data) {
        this.authorize(actor, "requirement.create");

        const {
            title,
            description,
            priority,
            classification,
            compliance = []
        } = data;

        if (typeof title !== "string" || !title.trim() || title.length > 200) {
            throw new TypeError("Title must contain 1-200 characters.");
        }

        if (typeof description !== "string" ||
            !description.trim() || description.length > 5000) {
            throw new TypeError("Description must contain 1-5000 characters.");
        }

        if (!Number.isInteger(priority) || priority < 1 || priority > 5) {
            throw new TypeError("Priority must be an integer between 1 and 5.");
        }

        if (!Object.hasOwn(Classification, classification)) {
            throw new TypeError("Invalid security classification.");
        }

        this.validateFrameworks(compliance);

        const requirement = {
            id: this.id(),
            title: title.trim(),
            description: description.trim(),
            ownerId: actor.id,
            classification,
            status: Status.DRAFT,
            priority,
            compliance: [...compliance],
            version: 1,
            createdAt: new Date().toISOString()
        };

        this.requirements.set(requirement.id, requirement);
        this.audit(actor, "REQUIREMENT_CREATED", requirement.id);
        return structuredClone(requirement);
    }

    updateRequirement(actor, id, changes) {
        this.authorize(actor, "requirement.update");

        const requirement = this.getRequirementInternal(id);

        if (actor.role !== Role.ADMIN && requirement.ownerId !== actor.id) {
            throw new GovernanceError("Only the owner or administrator can update.");
        }

        if (![Status.DRAFT, Status.REJECTED].includes(requirement.status)) {
            throw new GovernanceError("Requirement is not editable.");
        }

        const allowed = new Set(["title", "description", "priority"]);

        for (const key of Object.keys(changes)) {
            if (!allowed.has(key)) {
                throw new TypeError(`Unsupported field: ${key}`);
            }
        }

        if (Object.hasOwn(changes, "title")) {
            if (typeof changes.title !== "string" ||
                !changes.title.trim() || changes.title.length > 200) {
                throw new TypeError("Invalid title.");
            }
            requirement.title = changes.title.trim();
        }

        if (Object.hasOwn(changes, "description")) {
            if (typeof changes.description !== "string" ||
                !changes.description.trim() || changes.description.length > 5000) {
                throw new TypeError("Invalid description.");
            }
            requirement.description = changes.description.trim();
        }

        if (Object.hasOwn(changes, "priority")) {
            if (!Number.isInteger(changes.priority) ||
                changes.priority < 1 || changes.priority > 5) {
                throw new TypeError("Invalid priority.");
            }
            requirement.priority = changes.priority;
        }

        requirement.version++;
        this.audit(actor, "REQUIREMENT_UPDATED", id);
    }

    submitRequirement(actor, id) {
        this.authorize(actor, "requirement.submit");
        const requirement = this.getRequirementInternal(id);

        if (actor.role !== Role.ADMIN && requirement.ownerId !== actor.id) {
            throw new GovernanceError("Only the owner can submit.");
        }

        if (![Status.DRAFT, Status.REJECTED].includes(requirement.status)) {
            throw new GovernanceError("Invalid submission state.");
        }

        requirement.status = Status.UNDER_REVIEW;
        requirement.version++;
        this.audit(actor, "REQUIREMENT_SUBMITTED", id);
    }

    approveRequirement(actor, id) {
        this.authorize(actor, "requirement.approve");
        const requirement = this.getRequirementInternal(id);

        if (actor.role !== Role.ADMIN && requirement.ownerId === actor.id) {
            throw new GovernanceError("Owners cannot approve their own requirements.");
        }

        if (requirement.status !== Status.UNDER_REVIEW) {
            throw new GovernanceError("Requirement must be under review.");
        }

        requirement.status = Status.APPROVED;
        requirement.version++;
        this.audit(actor, "REQUIREMENT_APPROVED", id);
    }

    changeClassification(actor, id, classification) {
        this.authorize(actor, "requirement.security");

        if (!Object.hasOwn(Classification, classification)) {
            throw new TypeError("Invalid classification.");
        }

        const requirement = this.getRequirementInternal(id);
        requirement.classification = classification;
        requirement.version++;

        this.audit(actor, "CLASSIFICATION_CHANGED", id);
    }

    mapCompliance(actor, id, frameworks) {
        this.authorize(actor, "requirement.compliance");
        this.validateFrameworks(frameworks);

        const requirement = this.getRequirementInternal(id);
        requirement.compliance = [...frameworks];
        requirement.version++;

        this.audit(actor, "COMPLIANCE_MAPPED", id);
    }

    implementRequirement(actor, id) {
        this.authorize(actor, "requirement.implement");
        const requirement = this.getRequirementInternal(id);

        if (requirement.status !== Status.APPROVED) {
            throw new GovernanceError("Only approved requirements can be implemented.");
        }

        requirement.status = Status.IMPLEMENTED;
        requirement.version++;

        this.audit(actor, "REQUIREMENT_IMPLEMENTED", id);
    }

    registerIntegration(actor, name, endpoint) {
        this.authorize(actor, "integration.create");

        if (typeof name !== "string" || !name.trim() || name.length > 100) {
            throw new TypeError("Invalid integration name.");
        }

        if (typeof endpoint !== "string" || endpoint.length > 2048) {
            throw new TypeError("Invalid endpoint.");
        }

        let parsed;

        try {
            parsed = new URL(endpoint);
        } catch {
            throw new TypeError("Invalid integration URL.");
        }

        if (parsed.protocol !== "https:" ||
            !parsed.hostname ||
            parsed.username ||
            parsed.password ||
            parsed.hostname === "localhost" ||
            !parsed.hostname.includes(".")) {
            throw new TypeError("Integration must use a valid HTTPS endpoint.");
        }

        const integration = {
            id: this.id(),
            name: name.trim(),
            endpoint: parsed.toString(),
            ownerId: actor.id,
            active: true
        };

        this.integrations.set(integration.id, integration);
        this.audit(actor, "INTEGRATION_REGISTERED", integration.id);

        return structuredClone(integration);
    }

    getRequirement(actor, id) {
        this.authorize(actor, "requirement.read");

        const requirement = this.getRequirementInternal(id);
        const clearance = EnterpriseProductManager.CLEARANCE;
        const roleClearance = EnterpriseProductManager.ROLE_CLEARANCE;

        if (roleClearance[actor.role] < clearance[requirement.classification]) {
            throw new GovernanceError("Insufficient security clearance.");
        }

        return structuredClone(requirement);
    }

    report(actor) {
        this.authorize(actor, "requirement.read");

        const distribution = Object.fromEntries(
            Object.values(Status).map(status => [status, 0])
        );

        for (const requirement of this.requirements.values()) {
            distribution[requirement.status]++;
        }

        return {
            totalRequirements: this.requirements.size,
            statusDistribution: distribution,
            totalIntegrations: this.integrations.size,
            auditEvents: this.auditLog.length
        };
    }
}

function runDemo() {
    const manager = new EnterpriseProductManager();

    const admin = manager.registerUser("Enterprise Administrator", Role.ADMIN);
    const product = manager.registerUser("Product Manager", Role.PRODUCT_MANAGER);
    const security = manager.registerUser("Security Officer", Role.SECURITY_OFFICER);
    const compliance = manager.registerUser("Compliance Officer", Role.COMPLIANCE_OFFICER);
    const developer = manager.registerUser("Developer", Role.DEVELOPER);

    const requirement = manager.createRequirement(product, {
        title: "Centralized Identity Management",
        description: "Implement enterprise SSO, MFA, identity auditing and access controls.",
        priority: 5,
        classification: Classification.CONFIDENTIAL,
        compliance: ["ISO27001", "SOC2", "GDPR"]
    });

    manager.submitRequirement(product, requirement.id);
    manager.approveRequirement(security, requirement.id);
    manager.implementRequirement(developer, requirement.id);

    manager.mapCompliance(compliance, requirement.id, [
        "ISO27001", "SOC2", "GDPR", "NIST"
    ]);

    manager.registerIntegration(
        admin,
        "Enterprise Identity Provider",
        "https://identity.example.com/api/v1"
    );

    console.log(JSON.stringify({
        requirement: manager.getRequirement(admin, requirement.id),
        report: manager.report(admin),
        auditLog: manager.auditLog
    }, null, 2));
}

if (require.main === module) {
    try {
        if (process.argv.includes("--demo")) {
            runDemo();
        } else {
            console.log("Usage: node enterprise-product-management.js --demo");
        }
    } catch (error) {
        console.error(`${error.name}: ${error.message}`);
        process.exitCode = 1;
    }
}

module.exports = {
    EnterpriseProductManager,
    Role,
    Classification,
    Status,
    GovernanceError
};
