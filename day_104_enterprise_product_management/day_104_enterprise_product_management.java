import java.net.URI;
import java.time.Instant;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

/**
 * Enterprise Product Management and Governance System.
 * Compatible with Java 17.
 */
public class EnterpriseProductManagement {

    enum Role {
        ADMIN,
        PRODUCT_MANAGER,
        SECURITY_OFFICER,
        COMPLIANCE_OFFICER,
        DEVELOPER,
        VIEWER
    }

    enum Classification {
        PUBLIC,
        INTERNAL,
        CONFIDENTIAL,
        RESTRICTED
    }

    enum Status {
        DRAFT,
        UNDER_REVIEW,
        APPROVED,
        IMPLEMENTED,
        REJECTED
    }

    static final class GovernanceException extends RuntimeException {
        GovernanceException(String message) {
            super(message);
        }
    }

    static final class User {
        final String id;
        final String name;
        final Role role;
        boolean active;

        User(String name, Role role) {
            this.id = UUID.randomUUID().toString();
            this.name = name;
            this.role = role;
            this.active = true;
        }
    }

    static final class Requirement {
        final String id;
        final String ownerId;
        final Instant createdAt;

        String title;
        String description;
        Classification classification;
        Status status;
        int priority;
        int version;
        List<String> compliance;

        Requirement(
                String title,
                String description,
                String ownerId,
                Classification classification,
                int priority,
                List<String> compliance
        ) {
            this.id = UUID.randomUUID().toString();
            this.title = title;
            this.description = description;
            this.ownerId = ownerId;
            this.classification = classification;
            this.priority = priority;
            this.compliance = new ArrayList<>(compliance);
            this.status = Status.DRAFT;
            this.version = 1;
            this.createdAt = Instant.now();
        }
    }

    static final class Integration {
        final String id;
        final String name;
        final String endpoint;
        final String ownerId;
        final boolean active;

        Integration(String name, String endpoint, String ownerId) {
            this.id = UUID.randomUUID().toString();
            this.name = name;
            this.endpoint = endpoint;
            this.ownerId = ownerId;
            this.active = true;
        }
    }

    static final class AuditEvent {
        final String id;
        final String actorId;
        final String action;
        final String resource;
        final Instant timestamp;

        AuditEvent(String actorId, String action, String resource) {
            this.id = UUID.randomUUID().toString();
            this.actorId = actorId;
            this.action = action;
            this.resource = resource;
            this.timestamp = Instant.now();
        }
    }

    static final class EnterpriseProductManager {

        private static final Set<String> FRAMEWORKS = Set.of(
                "ISO27001", "SOC2", "GDPR",
                "NIST", "HIPAA", "PCI_DSS"
        );

        private static final Map<Role, Set<String>> PERMISSIONS =
                Map.of(
                        Role.ADMIN, Set.of("*"),
                        Role.PRODUCT_MANAGER, Set.of(
                                "requirement.create",
                                "requirement.update",
                                "requirement.submit",
                                "requirement.approve",
                                "integration.create",
                                "requirement.read"
                        ),
                        Role.SECURITY_OFFICER, Set.of(
                                "requirement.read",
                                "requirement.security",
                                "integration.create"
                        ),
                        Role.COMPLIANCE_OFFICER, Set.of(
                                "requirement.read",
                                "requirement.compliance",
                                "requirement.approve"
                        ),
                        Role.DEVELOPER, Set.of(
                                "requirement.read",
                                "requirement.implement"
                        ),
                        Role.VIEWER, Set.of("requirement.read")
                );

        private static final Map<Classification, Integer> CLEARANCE =
                Map.of(
                        Classification.PUBLIC, 1,
                        Classification.INTERNAL, 2,
                        Classification.CONFIDENTIAL, 3,
                        Classification.RESTRICTED, 4
                );

        private static final Map<Role, Integer> ROLE_CLEARANCE =
                Map.of(
                        Role.ADMIN, 4,
                        Role.PRODUCT_MANAGER, 3,
                        Role.SECURITY_OFFICER, 4,
                        Role.COMPLIANCE_OFFICER, 3,
                        Role.DEVELOPER, 2,
                        Role.VIEWER, 1
                );

        private final Map<String, User> users = new HashMap<>();
        private final Map<String, Requirement> requirements = new HashMap<>();
        private final Map<String, Integration> integrations = new HashMap<>();
        private final List<AuditEvent> auditLog = new ArrayList<>();

        private void audit(User actor, String action, String resource) {
            auditLog.add(new AuditEvent(actor.id, action, resource));
        }

        private void authorize(User actor, String permission) {
            if (actor == null ||
                    users.get(actor.id) != actor ||
                    !actor.active) {
                throw new GovernanceException("Invalid or inactive user.");
            }

            Set<String> allowed = PERMISSIONS.get(actor.role);

            if (!allowed.contains("*") && !allowed.contains(permission)) {
                throw new GovernanceException(
                        "Access denied: " + actor.role +
                                " cannot perform " + permission
                );
            }
        }

        private static void validateText(
                String value, int maximum, String field
        ) {
            if (value == null ||
                    value.isBlank() ||
                    value.length() > maximum) {
                throw new IllegalArgumentException(
                        "Invalid " + field + "."
                );
            }
        }

        private static void validatePriority(int priority) {
            if (priority < 1 || priority > 5) {
                throw new IllegalArgumentException(
                        "Priority must be between 1 and 5."
                );
            }
        }

        private static List<String> validateFrameworks(
                List<String> frameworks
        ) {
            if (frameworks == null || frameworks.size() > 20) {
                throw new IllegalArgumentException(
                        "Invalid compliance framework list."
                );
            }

            Set<String> unique = new HashSet<>();

            for (String framework : frameworks) {
                if (!FRAMEWORKS.contains(framework)) {
                    throw new IllegalArgumentException(
                            "Unsupported framework: " + framework
                    );
                }

                if (!unique.add(framework)) {
                    throw new IllegalArgumentException(
                            "Duplicate framework: " + framework
                    );
                }
            }

            return List.copyOf(frameworks);
        }

        private Requirement findRequirement(String id) {
            if (id == null || !requirements.containsKey(id)) {
                throw new GovernanceException("Requirement not found.");
            }

            return requirements.get(id);
        }

        User registerUser(String name, Role role) {
            validateText(name, 100, "user name");

            if (role == null) {
                throw new IllegalArgumentException("Invalid role.");
            }

            User user = new User(name.trim(), role);
            users.put(user.id, user);

            audit(user, "USER_REGISTERED", user.id);
            return user;
        }

        Requirement createRequirement(
                User actor,
                String title,
                String description,
                int priority,
                Classification classification,
                List<String> compliance
        ) {
            authorize(actor, "requirement.create");

            validateText(title, 200, "title");
            validateText(description, 5000, "description");
            validatePriority(priority);

            if (classification == null) {
                throw new IllegalArgumentException(
                        "Classification is required."
                );
            }

            List<String> validated = validateFrameworks(compliance);

            Requirement requirement = new Requirement(
                    title.trim(),
                    description.trim(),
                    actor.id,
                    classification,
                    priority,
                    validated
            );

            requirements.put(requirement.id, requirement);

            audit(actor, "REQUIREMENT_CREATED", requirement.id);
            return requirement;
        }

        void updateRequirement(
                User actor,
                String id,
                String title,
                String description,
                int priority
        ) {
            authorize(actor, "requirement.update");

            Requirement requirement = findRequirement(id);

            if (actor.role != Role.ADMIN &&
                    !requirement.ownerId.equals(actor.id)) {
                throw new GovernanceException(
                        "Only owner or administrator can update."
                );
            }

            if (requirement.status != Status.DRAFT &&
                    requirement.status != Status.REJECTED) {
                throw new GovernanceException(
                        "Requirement is not editable."
                );
            }

            validateText(title, 200, "title");
            validateText(description, 5000, "description");
            validatePriority(priority);

            requirement.title = title.trim();
            requirement.description = description.trim();
            requirement.priority = priority;
            requirement.version++;

            audit(actor, "REQUIREMENT_UPDATED", id);
        }

        void submitRequirement(User actor, String id) {
            authorize(actor, "requirement.submit");

            Requirement requirement = findRequirement(id);

            if (actor.role != Role.ADMIN &&
                    !requirement.ownerId.equals(actor.id)) {
                throw new GovernanceException("Only owner can submit.");
            }

            if (requirement.status != Status.DRAFT &&
                    requirement.status != Status.REJECTED) {
                throw new GovernanceException(
                        "Invalid submission state."
                );
            }

            requirement.status = Status.UNDER_REVIEW;
            requirement.version++;

            audit(actor, "REQUIREMENT_SUBMITTED", id);
        }

        void approveRequirement(User actor, String id) {
            authorize(actor, "requirement.approve");

            Requirement requirement = findRequirement(id);

            if (actor.role != Role.ADMIN &&
                    requirement.ownerId.equals(actor.id)) {
                throw new GovernanceException(
                        "Owners cannot approve their own requirements."
                );
            }

            if (requirement.status != Status.UNDER_REVIEW) {
                throw new GovernanceException(
                        "Requirement must be under review."
                );
            }

            requirement.status = Status.APPROVED;
            requirement.version++;

            audit(actor, "REQUIREMENT_APPROVED", id);
        }

        void changeClassification(
                User actor, String id, Classification classification
        ) {
            authorize(actor, "requirement.security");

            if (classification == null) {
                throw new IllegalArgumentException(
                        "Invalid classification."
                );
            }

            Requirement requirement = findRequirement(id);

            requirement.classification = classification;
            requirement.version++;

            audit(actor, "CLASSIFICATION_CHANGED", id);
        }

        void mapCompliance(
                User actor, String id, List<String> frameworks
        ) {
            authorize(actor, "requirement.compliance");

            List<String> validated = validateFrameworks(frameworks);
            Requirement requirement = findRequirement(id);

            requirement.compliance = new ArrayList<>(validated);
            requirement.version++;

            audit(actor, "COMPLIANCE_MAPPED", id);
        }

        void implementRequirement(User actor, String id) {
            authorize(actor, "requirement.implement");

            Requirement requirement = findRequirement(id);

            if (requirement.status != Status.APPROVED) {
                throw new GovernanceException(
                        "Only approved requirements can be implemented."
                );
            }

            requirement.status = Status.IMPLEMENTED;
            requirement.version++;

            audit(actor, "REQUIREMENT_IMPLEMENTED", id);
        }

        Integration registerIntegration(
                User actor, String name, String endpoint
        ) {
            authorize(actor, "integration.create");

            validateText(name, 100, "integration name");
            validateText(endpoint, 2048, "endpoint");

            URI uri;

            try {
                uri = URI.create(endpoint);
            } catch (IllegalArgumentException exception) {
                throw new IllegalArgumentException(
                        "Invalid integration URL.", exception
                );
            }

            if (!"https".equalsIgnoreCase(uri.getScheme()) ||
                    uri.getHost() == null ||
                    uri.getUserInfo() != null ||
                    uri.getHost().equalsIgnoreCase("localhost") ||
                    !uri.getHost().contains(".")) {
                throw new IllegalArgumentException(
                        "Integration must use a valid HTTPS endpoint."
                );
            }

            Integration integration = new Integration(
                    name.trim(), uri.toString(), actor.id
            );

            integrations.put(integration.id, integration);

            audit(actor, "INTEGRATION_REGISTERED", integration.id);
            return integration;
        }

        Requirement getRequirement(User actor, String id) {
            authorize(actor, "requirement.read");

            Requirement requirement = findRequirement(id);

            if (ROLE_CLEARANCE.get(actor.role) <
                    CLEARANCE.get(requirement.classification)) {
                throw new GovernanceException(
                        "Insufficient security clearance."
                );
            }

            return requirement;
        }

        void printReport(User actor) {
            authorize(actor, "requirement.read");

            Map<Status, Integer> distribution =
                    new EnumMap<>(Status.class);

            for (Status status : Status.values()) {
                distribution.put(status, 0);
            }

            for (Requirement requirement : requirements.values()) {
                distribution.merge(
                        requirement.status, 1, Integer::sum
                );
            }

            System.out.println("\nENTERPRISE PRODUCT MANAGEMENT REPORT");
            System.out.println("-------------------------------------");
            System.out.println(
                    "Total requirements: " + requirements.size()
            );
            System.out.println(
                    "Total integrations: " + integrations.size()
            );
            System.out.println(
                    "Audit events: " + auditLog.size()
            );

            distribution.forEach((status, count) ->
                    System.out.println(status + ": " + count)
            );
        }

        void printAuditLog(User actor) {
            authorize(actor, "requirement.read");

            System.out.println("\nAUDIT HISTORY");

            for (AuditEvent event : auditLog) {
                System.out.printf(
                        "%s | %s | %s | %s%n",
                        event.timestamp,
                        event.actorId,
                        event.action,
                        event.resource
                );
            }
        }
    }

    public static void main(String[] args) {
        try {
            EnterpriseProductManager manager =
                    new EnterpriseProductManager();

            User admin = manager.registerUser(
                    "Enterprise Administrator", Role.ADMIN
            );

            User product = manager.registerUser(
                    "Product Manager", Role.PRODUCT_MANAGER
            );

            User security = manager.registerUser(
                    "Security Officer", Role.SECURITY_OFFICER
            );

            User compliance = manager.registerUser(
                    "Compliance Officer", Role.COMPLIANCE_OFFICER
            );

            User developer = manager.registerUser(
                    "Developer", Role.DEVELOPER
            );

            Requirement requirement = manager.createRequirement(
                    product,
                    "Centralized Identity Management",
                    "Implement enterprise SSO, MFA, identity auditing and access controls.",
                    5,
                    Classification.CONFIDENTIAL,
                    List.of("ISO27001", "SOC2", "GDPR")
            );

            manager.submitRequirement(product, requirement.id);
            manager.approveRequirement(security, requirement.id);
            manager.implementRequirement(developer, requirement.id);

            manager.mapCompliance(
                    compliance,
                    requirement.id,
                    List.of("ISO27001", "SOC2", "GDPR", "NIST")
            );

            manager.registerIntegration(
                    admin,
                    "Enterprise Identity Provider",
                    "https://identity.example.com/api/v1"
            );

            Requirement result =
                    manager.getRequirement(admin, requirement.id);

            System.out.println("REQUIREMENT DETAILS");
            System.out.println("-------------------");
            System.out.println("ID: " + result.id);
            System.out.println("Title: " + result.title);
            System.out.println("Owner: " + result.ownerId);
            System.out.println(
                    "Classification: " + result.classification
            );
            System.out.println("Status: " + result.status);
            System.out.println("Priority: " + result.priority);
            System.out.println("Version: " + result.version);
            System.out.println("Compliance: " + result.compliance);

            manager.printReport(admin);
            manager.printAuditLog(admin);

        } catch (RuntimeException exception) {
            System.err.println(
                    "ERROR: " + exception.getMessage()
            );
            System.exit(1);
        }
    }
}
