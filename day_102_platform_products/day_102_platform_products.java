import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicLong;
import java.util.stream.Collectors;

/*
 * Platform Products: Enterprise Platform Governance System
 *
 * Java 17 implementation.
 *
 * Enterprise concerns:
 * - Multi-tenant developer management
 * - API product lifecycle
 * - Application approval workflow
 * - OAuth-style scope authorization
 * - Subscription contracts
 * - Usage accounting and quota enforcement
 * - Platform ecosystem network effects
 * - Immutable domain records
 * - Audit events
 * - Concurrent request processing
 *
 * Run:
 * javac PlatformProducts.java
 * java PlatformProducts
 */

public class PlatformProducts {

    // ========================================================
    // EXCEPTIONS
    // ========================================================

    static class PlatformException extends RuntimeException {
        PlatformException(String message) {
            super(message);
        }
    }

    static class ValidationException extends PlatformException {
        ValidationException(String message) {
            super(message);
        }
    }

    static class AuthorizationException extends PlatformException {
        AuthorizationException(String message) {
            super(message);
        }
    }

    static class QuotaException extends PlatformException {
        QuotaException(String message) {
            super(message);
        }
    }

    static class StateException extends PlatformException {
        StateException(String message) {
            super(message);
        }
    }

    // ========================================================
    // DOMAIN ENUMS
    // ========================================================

    enum PlatformStatus {
        ACTIVE,
        MAINTENANCE,
        SUSPENDED
    }

    enum DeveloperStatus {
        PENDING,
        VERIFIED,
        SUSPENDED
    }

    enum ApplicationStatus {
        DRAFT,
        SUBMITTED,
        APPROVED,
        REJECTED,
        SUSPENDED
    }

    enum SubscriptionStatus {
        ACTIVE,
        EXPIRED,
        CANCELLED
    }

    enum ParticipantRole {
        PROVIDER,
        CONSUMER,
        BOTH
    }

    enum AuditType {
        PRODUCT_REGISTERED,
        DEVELOPER_REGISTERED,
        DEVELOPER_VERIFIED,
        APPLICATION_SUBMITTED,
        APPLICATION_APPROVED,
        APPLICATION_REJECTED,
        SUBSCRIPTION_CREATED,
        CREDENTIAL_ISSUED,
        API_REQUEST,
        CREDENTIAL_REVOKED
    }

    // ========================================================
    // VALIDATION
    // ========================================================

    static String required(String value, String field) {
        if (value == null || value.isBlank() || value.length() > 200) {
            throw new ValidationException("Invalid " + field);
        }

        return value.trim();
    }

    static long positive(long value, String field) {
        if (value <= 0) {
            throw new ValidationException(
                field + " must be positive"
            );
        }

        return value;
    }

    static double nonnegative(double value, String field) {
        if (!Double.isFinite(value) || value < 0) {
            throw new ValidationException(
                "Invalid " + field
            );
        }

        return value;
    }

    // ========================================================
    // IMMUTABLE DOMAIN RECORDS
    // ========================================================

    record ApiEndpoint(
        String path,
        String method,
        String scope,
        long quotaCost
    ) {
        ApiEndpoint {
            path = required(path, "endpoint path");
            method = required(method, "HTTP method").toUpperCase();
            scope = required(scope, "scope");
            positive(quotaCost, "quota cost");

            if (!path.startsWith("/")) {
                throw new ValidationException(
                    "Endpoint must start with /"
                );
            }

            if (!Set.of("GET", "POST", "PUT", "PATCH", "DELETE")
                    .contains(method)) {
                throw new ValidationException(
                    "Unsupported HTTP method"
                );
            }
        }
    }

    record AuditEvent(
        String id,
        AuditType type,
        String entityId,
        Instant occurredAt,
        String details
    ) {}

    record NetworkMetrics(
        int providers,
        int consumers,
        double directValue,
        double crossSideValue,
        double qualityAdjustedValue
    ) {}

    record ApiResponse(
        String requestId,
        String applicationId,
        String productId,
        String endpoint,
        int statusCode,
        long quotaConsumed,
        double charge,
        Instant timestamp
    ) {}

    record PlatformReport(
        String platformName,
        int products,
        int developers,
        int applications,
        long apiRequests,
        long globalUsage,
        double revenue,
        NetworkMetrics network
    ) {}

    // ========================================================
    // API PRODUCT
    // ========================================================

    static final class ApiProduct {
        private final String id;
        private final String name;
        private final String version;

        private final Map<String, ApiEndpoint> endpoints =
            new HashMap<>();

        private volatile boolean active = true;

        ApiProduct(
            String id,
            String name,
            String version,
            List<ApiEndpoint> endpoints
        ) {
            this.id = required(id, "product ID");
            this.name = required(name, "product name");
            this.version = required(version, "version");

            if (endpoints == null || endpoints.isEmpty()) {
                throw new ValidationException(
                    "API product requires endpoints"
                );
            }

            for (ApiEndpoint endpoint : endpoints) {
                String key = key(endpoint.method(), endpoint.path());

                if (this.endpoints.putIfAbsent(key, endpoint) != null) {
                    throw new ValidationException(
                        "Duplicate API endpoint"
                    );
                }
            }
        }

        private String key(String method, String path) {
            return method + ":" + path;
        }

        ApiEndpoint findEndpoint(String method, String path) {
            return endpoints.get(key(method.toUpperCase(), path));
        }

        String id() {
            return id;
        }

        String name() {
            return name;
        }

        boolean active() {
            return active;
        }

        void deactivate() {
            active = false;
        }
    }

    // ========================================================
    // DEVELOPER
    // ========================================================

    static final class Developer {
        private final String id;
        private final String organization;
        private final String email;

        private volatile DeveloperStatus status =
            DeveloperStatus.PENDING;

        private final Set<String> applications =
            ConcurrentHashMap.newKeySet();

        Developer(String id, String organization, String email) {
            this.id = required(id, "developer ID");
            this.organization = required(organization, "organization");
            this.email = required(email, "email");

            if (!email.matches("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$")) {
                throw new ValidationException("Invalid email");
            }
        }

        void verify() {
            if (status == DeveloperStatus.SUSPENDED) {
                throw new StateException(
                    "Suspended developer cannot be verified"
                );
            }

            status = DeveloperStatus.VERIFIED;
        }

        String id() {
            return id;
        }

        String email() {
            return email;
        }

        DeveloperStatus status() {
            return status;
        }
    }

    // ========================================================
    // APPLICATION
    // ========================================================

    static final class Application {
        private final String id;
        private final String developerId;
        private final String productId;
        private final String name;

        private final Set<String> requestedScopes;
        private Set<String> approvedScopes = Set.of();

        private volatile ApplicationStatus status =
            ApplicationStatus.DRAFT;

        private final AtomicLong requests = new AtomicLong();

        Application(
            String id,
            String developerId,
            String productId,
            String name,
            Set<String> requestedScopes
        ) {
            this.id = required(id, "application ID");
            this.developerId = required(developerId, "developer ID");
            this.productId = required(productId, "product ID");
            this.name = required(name, "application name");

            if (requestedScopes == null || requestedScopes.isEmpty()) {
                throw new ValidationException(
                    "Application needs at least one scope"
                );
            }

            this.requestedScopes = Set.copyOf(requestedScopes);
        }

        synchronized void submit() {
            if (status != ApplicationStatus.DRAFT) {
                throw new StateException(
                    "Only draft applications can be submitted"
                );
            }

            status = ApplicationStatus.SUBMITTED;
        }

        synchronized void approve(Set<String> scopes) {
            if (status != ApplicationStatus.SUBMITTED) {
                throw new StateException(
                    "Application is not awaiting review"
                );
            }

            if (scopes == null || scopes.isEmpty() ||
                !requestedScopes.containsAll(scopes)) {
                throw new AuthorizationException(
                    "Approved scopes must be requested scopes"
                );
            }

            approvedScopes = Set.copyOf(scopes);
            status = ApplicationStatus.APPROVED;
        }

        synchronized void reject() {
            if (status != ApplicationStatus.SUBMITTED) {
                throw new StateException("Invalid rejection transition");
            }

            status = ApplicationStatus.REJECTED;
        }

        void recordRequest() {
            requests.incrementAndGet();
        }

        boolean hasScope(String scope) {
            return approvedScopes.contains(scope);
        }

        String id() {
            return id;
        }

        String developerId() {
            return developerId;
        }

        String productId() {
            return productId;
        }

        ApplicationStatus status() {
            return status;
        }

        long requestCount() {
            return requests.get();
        }
    }

    // ========================================================
    // SUBSCRIPTION
    // ========================================================

    static final class Subscription {
        private final String id;
        private final String applicationId;
        private final String tier;
        private final long quota;
        private final double pricePerThousand;

        private final AtomicLong usage = new AtomicLong();

        private volatile SubscriptionStatus status =
            SubscriptionStatus.ACTIVE;

        Subscription(
            String id,
            String applicationId,
            String tier,
            long quota,
            double pricePerThousand
        ) {
            this.id = required(id, "subscription ID");
            this.applicationId = required(
                applicationId,
                "application ID"
            );

            this.tier = required(tier, "subscription tier");
            this.quota = positive(quota, "subscription quota");
            this.pricePerThousand = nonnegative(
                pricePerThousand,
                "price"
            );
        }

        synchronized void consume(long amount) {
            positive(amount, "usage amount");

            if (status != SubscriptionStatus.ACTIVE) {
                throw new StateException(
                    "Subscription is not active"
                );
            }

            long current = usage.get();

            // Subtraction avoids overflow in current + amount.
            if (current > quota || amount > quota - current) {
                throw new QuotaException(
                    "Subscription quota exceeded"
                );
            }

            usage.set(current + amount);
        }

        long remaining() {
            return Math.max(0, quota - usage.get());
        }

        long usage() {
            return usage.get();
        }

        double estimatedRevenue() {
            return usage() * pricePerThousand / 1000.0;
        }

        String id() {
            return id;
        }

        String applicationId() {
            return applicationId;
        }

        SubscriptionStatus status() {
            return status;
        }

        void cancel() {
            status = SubscriptionStatus.CANCELLED;
        }
    }

    // ========================================================
    // PARTICIPANTS AND NETWORK ANALYSIS
    // ========================================================

    record Participant(
        String id,
        ParticipantRole role,
        double quality
    ) {
        Participant {
            id = required(id, "participant ID");
            Objects.requireNonNull(role);

            if (!Double.isFinite(quality) ||
                quality < 0 || quality > 1) {
                throw new ValidationException(
                    "Quality must be between 0 and 1"
                );
            }
        }
    }

    static final class NetworkAnalyzer {

        static double metcalfe(int n) {
            if (n < 0) {
                throw new ValidationException(
                    "Participant count cannot be negative"
                );
            }

            return (double) n * (n - 1) / 2.0;
        }

        static NetworkMetrics evaluate(List<Participant> participants) {
            int providers = 0;
            int consumers = 0;

            double providerQuality = 0;
            double consumerQuality = 0;

            for (Participant participant : participants) {
                if (participant.role() == ParticipantRole.PROVIDER ||
                    participant.role() == ParticipantRole.BOTH) {
                    providers++;
                    providerQuality += participant.quality();
                }

                if (participant.role() == ParticipantRole.CONSUMER ||
                    participant.role() == ParticipantRole.BOTH) {
                    consumers++;
                    consumerQuality += participant.quality();
                }
            }

            double providerAverage = providers == 0
                ? 0
                : providerQuality / providers;

            double consumerAverage = consumers == 0
                ? 0
                : consumerQuality / consumers;

            double crossSide = (double) providers * consumers;

            double quality = providers > 0 && consumers > 0
                ? (providerAverage + consumerAverage) / 2
                : 0;

            return new NetworkMetrics(
                providers,
                consumers,
                metcalfe(providers) + metcalfe(consumers),
                crossSide,
                crossSide * quality
            );
        }
    }

    // ========================================================
    // PLATFORM SERVICE
    // ========================================================

    static final class PlatformService {

        private final String platformId;
        private final String platformName;

        private volatile PlatformStatus status =
            PlatformStatus.ACTIVE;

        private final long globalQuota;
        private final AtomicLong globalUsage = new AtomicLong();

        private final Map<String, ApiProduct> products =
            new ConcurrentHashMap<>();

        private final Map<String, Developer> developers =
            new ConcurrentHashMap<>();

        private final Map<String, Application> applications =
            new ConcurrentHashMap<>();

        private final Map<String, Subscription> subscriptions =
            new ConcurrentHashMap<>();

        private final Map<String, String> credentials =
            new ConcurrentHashMap<>();

        private final Map<String, Participant> participants =
            new ConcurrentHashMap<>();

        private final List<AuditEvent> audit =
            Collections.synchronizedList(new ArrayList<>());

        PlatformService(
            String platformId,
            String platformName,
            long globalQuota
        ) {
            this.platformId = required(platformId, "platform ID");
            this.platformName = required(
                platformName,
                "platform name"
            );

            this.globalQuota = positive(
                globalQuota,
                "global quota"
            );
        }

        private void log(AuditType type, String entityId, String details) {
            audit.add(new AuditEvent(
                UUID.randomUUID().toString(),
                type,
                entityId,
                Instant.now(),
                details
            ));
        }

        void registerProduct(ApiProduct product) {
            if (products.putIfAbsent(product.id(), product) != null) {
                throw new ValidationException(
                    "Product already registered"
                );
            }

            log(
                AuditType.PRODUCT_REGISTERED,
                product.id(),
                product.name()
            );
        }

        void registerDeveloper(Developer developer) {
            boolean duplicateEmail = developers.values()
                .stream()
                .anyMatch(existing ->
                    existing.email().equalsIgnoreCase(developer.email())
                );

            if (duplicateEmail) {
                throw new ValidationException(
                    "Developer email already exists"
                );
            }

            if (developers.putIfAbsent(
                    developer.id(),
                    developer
                ) != null) {
                throw new ValidationException(
                    "Developer already exists"
                );
            }

            log(
                AuditType.DEVELOPER_REGISTERED,
                developer.id(),
                developer.email()
            );
        }

        void verifyDeveloper(String developerId) {
            Developer developer = developers.get(developerId);

            if (developer == null) {
                throw new ValidationException("Unknown developer");
            }

            developer.verify();

            log(
                AuditType.DEVELOPER_VERIFIED,
                developerId,
                "Identity verified"
            );
        }

        void submitApplication(Application application) {
            Developer developer = developers.get(
                application.developerId
            );

            if (developer == null ||
                developer.status() != DeveloperStatus.VERIFIED) {
                throw new AuthorizationException(
                    "Verified developer required"
                );
            }

            if (!products.containsKey(application.productId)) {
                throw new ValidationException("Unknown API product");
            }

            if (applications.containsKey(application.id())) {
                throw new ValidationException(
                    "Duplicate application"
                );
            }

            application.submit();

            if (applications.putIfAbsent(
                    application.id(),
                    application
                ) != null) {
                throw new ValidationException(
                    "Application registration conflict"
                );
            }

            developer.applications.add(application.id());

            log(
                AuditType.APPLICATION_SUBMITTED,
                application.id(),
                application.productId
            );
        }

        void approveApplication(
            String applicationId,
            Set<String> scopes
        ) {
            Application application = applications.get(applicationId);

            if (application == null) {
                throw new ValidationException("Unknown application");
            }

            application.approve(scopes);

            log(
                AuditType.APPLICATION_APPROVED,
                applicationId,
                String.join(",", scopes)
            );
        }

        void rejectApplication(String applicationId) {
            Application application = applications.get(applicationId);

            if (application == null) {
                throw new ValidationException("Unknown application");
            }

            application.reject();

            log(
                AuditType.APPLICATION_REJECTED,
                applicationId,
                "Rejected"
            );
        }

        void createSubscription(Subscription subscription) {
            Application application = applications.get(
                subscription.applicationId()
            );

            if (application == null ||
                application.status() != ApplicationStatus.APPROVED) {
                throw new AuthorizationException(
                    "Approved application required"
                );
            }

            if (subscriptions.putIfAbsent(
                    subscription.id(),
                    subscription
                ) != null) {
                throw new ValidationException(
                    "Duplicate subscription"
                );
            }

            log(
                AuditType.SUBSCRIPTION_CREATED,
                subscription.id(),
                subscription.applicationId()
            );
        }

        String issueCredential(
            String applicationId,
            String subscriptionId
        ) {
            Application application = applications.get(applicationId);
            Subscription subscription = subscriptions.get(subscriptionId);

            if (application == null ||
                application.status() != ApplicationStatus.APPROVED ||
                subscription == null ||
                !subscription.applicationId().equals(applicationId) ||
                subscription.status() != SubscriptionStatus.ACTIVE) {
                throw new AuthorizationException(
                    "Invalid credential assignment"
                );
            }

            String credential = UUID.randomUUID().toString()
                .replace("-", "")
                + UUID.randomUUID().toString().replace("-", "");

            credentials.put(credential, subscriptionId);

            log(
                AuditType.CREDENTIAL_ISSUED,
                applicationId,
                "Credential issued"
            );

            return credential;
        }

        void revokeCredential(String credential) {
            if (credentials.remove(credential) == null) {
                throw new ValidationException(
                    "Unknown credential"
                );
            }

            log(
                AuditType.CREDENTIAL_REVOKED,
                credential,
                "Credential revoked"
            );
        }

        synchronized ApiResponse processRequest(
            String credential,
            String productId,
            String method,
            String endpointPath
        ) {
            if (status != PlatformStatus.ACTIVE) {
                throw new StateException("Platform unavailable");
            }

            String subscriptionId = credentials.get(credential);

            if (subscriptionId == null) {
                throw new AuthorizationException(
                    "Invalid API credential"
                );
            }

            Subscription subscription = subscriptions.get(subscriptionId);

            if (subscription == null ||
                subscription.status() != SubscriptionStatus.ACTIVE) {
                throw new AuthorizationException(
                    "Subscription inactive"
                );
            }

            Application application = applications.get(
                subscription.applicationId()
            );

            ApiProduct product = products.get(productId);

            if (application == null ||
                application.status() != ApplicationStatus.APPROVED) {
                throw new AuthorizationException(
                    "Application inactive"
                );
            }

            if (product == null || !product.active() ||
                !application.productId().equals(productId)) {
                throw new StateException("API product unavailable");
            }

            ApiEndpoint endpoint = product.findEndpoint(
                method,
                endpointPath
            );

            if (endpoint == null) {
                throw new ValidationException("Endpoint not found");
            }

            if (!application.hasScope(endpoint.scope())) {
                throw new AuthorizationException(
                    "Required API scope not approved"
                );
            }

            long cost = endpoint.quotaCost();
            long currentGlobal = globalUsage.get();

            if (subscription.remaining() < cost ||
                currentGlobal > globalQuota ||
                cost > globalQuota - currentGlobal) {
                throw new QuotaException(
                    "Platform or subscription quota exceeded"
                );
            }

            // The service monitor serializes the two quota updates.
            // Production systems should use an atomic database transaction
            // or a distributed quota service.
            subscription.consume(cost);
            globalUsage.set(currentGlobal + cost);

            application.recordRequest();

            double charge = cost * 2.5 / 1000.0;

            log(
                AuditType.API_REQUEST,
                application.id(),
                endpoint.method() + " " + endpoint.path()
            );

            return new ApiResponse(
                UUID.randomUUID().toString(),
                application.id(),
                product.id(),
                endpoint.path(),
                200,
                cost,
                charge,
                Instant.now()
            );
        }

        void addParticipant(Participant participant) {
            if (participants.putIfAbsent(
                    participant.id(),
                    participant
                ) != null) {
                throw new ValidationException(
                    "Participant already registered"
                );
            }
        }

        NetworkMetrics networkMetrics() {
            return NetworkAnalyzer.evaluate(
                List.copyOf(participants.values())
            );
        }

        PlatformReport report() {
            long requests = applications.values()
                .stream()
                .mapToLong(Application::requestCount)
                .sum();

            double revenue = subscriptions.values()
                .stream()
                .mapToDouble(Subscription::estimatedRevenue)
                .sum();

            return new PlatformReport(
                platformName,
                products.size(),
                developers.size(),
                applications.size(),
                requests,
                globalUsage.get(),
                revenue,
                networkMetrics()
            );
        }

        List<AuditEvent> auditEvents() {
            synchronized (audit) {
                return List.copyOf(audit);
            }
        }
    }

    // ========================================================
    // DEMONSTRATION AND TESTS
    // ========================================================

    static void runTests() {
        if (NetworkAnalyzer.metcalfe(5) != 10.0) {
            throw new AssertionError("Metcalfe test failed");
        }

        NetworkMetrics metrics = NetworkAnalyzer.evaluate(List.of(
            new Participant("p1", ParticipantRole.PROVIDER, 1.0),
            new Participant("p2", ParticipantRole.PROVIDER, 0.8),
            new Participant("c1", ParticipantRole.CONSUMER, 0.9)
        ));

        if (metrics.providers() != 2 ||
            metrics.consumers() != 1 ||
            metrics.crossSideValue() != 2.0) {
            throw new AssertionError("Network calculation failed");
        }

        boolean rejected = false;

        try {
            new Subscription("s", "a", "enterprise", 0, 1.0);
        } catch (ValidationException exception) {
            rejected = true;
        }

        if (!rejected) {
            throw new AssertionError("Invalid quota was accepted");
        }

        System.out.println("Java 17 tests passed.");
    }

    public static void main(String[] args) {
        try {
            PlatformService service = new PlatformService(
                "platform_enterprise",
                "Enterprise Developer Marketplace",
                500000
            );

            ApiProduct product = new ApiProduct(
                "commerce_api",
                "Commerce API",
                "v1",
                List.of(
                    new ApiEndpoint(
                        "/catalog",
                        "GET",
                        "catalog:read",
                        1
                    ),
                    new ApiEndpoint(
                        "/orders",
                        "POST",
                        "orders:write",
                        3
                    )
                )
            );

            service.registerProduct(product);

            Developer developer = new Developer(
                "developer_acme",
                "Acme Technologies",
                "api@acme.example"
            );

            service.registerDeveloper(developer);
            service.verifyDeveloper(developer.id());

            Application application = new Application(
                "app_acme",
                developer.id(),
                product.id(),
                "Acme Commerce Connector",
                Set.of("catalog:read", "orders:write")
            );

            service.submitApplication(application);

            service.approveApplication(
                application.id(),
                Set.of("catalog:read")
            );

            Subscription subscription = new Subscription(
                "subscription_enterprise",
                application.id(),
                "enterprise",
                100000,
                2.5
            );

            service.createSubscription(subscription);

            String credential = service.issueCredential(
                application.id(),
                subscription.id()
            );

            ApiResponse response = service.processRequest(
                credential,
                product.id(),
                "GET",
                "/catalog"
            );

            System.out.println("\nAPI RESPONSE");
            System.out.println(response);

            try {
                service.processRequest(
                    credential,
                    product.id(),
                    "POST",
                    "/orders"
                );
            } catch (AuthorizationException exception) {
                System.out.println(
                    "Restricted API call: " + exception.getMessage()
                );
            }

            service.addParticipant(
                new Participant(
                    "supplier_01",
                    ParticipantRole.PROVIDER,
                    0.95
                )
            );

            service.addParticipant(
                new Participant(
                    "buyer_01",
                    ParticipantRole.CONSUMER,
                    0.92
                )
            );

            PlatformReport report = service.report();

            System.out.println("\nPLATFORM REPORT");
            System.out.println(report);

            System.out.println(
                "\nAudit events: " + service.auditEvents().size()
            );

            runTests();

        } catch (PlatformException exception) {
            System.err.println(
                "Platform failure [" +
                exception.getClass().getSimpleName() +
                "]: " + exception.getMessage()
            );

            System.exit(1);
        }
    }
}
