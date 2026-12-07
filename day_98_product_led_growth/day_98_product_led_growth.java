import java.time.Duration;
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
import java.util.regex.Pattern;
import java.util.stream.Collectors;

/**
 * Enterprise Product-Led Growth Management System.
 *
 * Java 17
 *
 * Models:
 * - Freemium and free-trial acquisition.
 * - Activation and onboarding.
 * - Product usage and entitlements.
 * - Self-service subscription conversion.
 * - Account expansion.
 * - Referral tracking.
 * - Revenue and funnel reporting.
 * - Lifecycle state transitions.
 */
public class ProductLedGrowth {

    enum Plan {
        FREE,
        TRIAL,
        PRO,
        BUSINESS
    }

    enum SubscriptionStatus {
        NONE,
        TRIALING,
        ACTIVE,
        EXPIRED,
        CANCELLED
    }

    enum LifecycleStage {
        SIGNED_UP,
        ONBOARDING,
        ACTIVATED,
        PAYING,
        EXPANDED,
        CHURNED
    }

    enum EventType {
        SIGNUP,
        ONBOARDING_COMPLETED,
        FEATURE_USED,
        ACTIVATION,
        TRIAL_STARTED,
        TRIAL_EXPIRED,
        UPGRADE,
        EXPANSION,
        CANCELLATION,
        REFERRAL
    }

    record PlanPolicy(
        double monthlyPrice,
        int featureLimit,
        int requiredActivationEvents
    ) {
        PlanPolicy {
            if (monthlyPrice < 0 || featureLimit < 1) {
                throw new IllegalArgumentException(
                    "Invalid plan policy."
                );
            }
        }
    }

    record GrowthEvent(
        UUID id,
        UUID userId,
        EventType type,
        Instant timestamp,
        Map<String, String> properties
    ) {
        GrowthEvent {
            Objects.requireNonNull(id);
            Objects.requireNonNull(userId);
            Objects.requireNonNull(type);
            Objects.requireNonNull(timestamp);

            properties = Map.copyOf(properties);
        }
    }

    record GrowthReport(
        long signups,
        long activatedUsers,
        long payingUsers,
        long trialUsers,
        double activationRate,
        double conversionRate,
        double monthlyRecurringRevenue,
        double averageRevenuePerPayingUser,
        long cancellations
    ) {}

    static class GrowthException extends RuntimeException {
        GrowthException(String message) {
            super(message);
        }
    }

    static class Account {
        private final UUID id;
        private final String email;
        private final Instant createdAt;

        private Plan plan;
        private SubscriptionStatus status;
        private LifecycleStage stage;

        private Instant trialEndsAt;
        private Instant activatedAt;

        private final Set<String> usedFeatures = new HashSet<>();
        private final Set<String> activationFeatures = new HashSet<>();

        private final UUID referredBy;

        private int monthlyUsage;
        private int invitations;

        Account(
            String email,
            Instant createdAt,
            boolean trial,
            UUID referredBy,
            Duration trialDuration
        ) {
            this.id = UUID.randomUUID();
            this.email = email;
            this.createdAt = createdAt;
            this.referredBy = referredBy;

            this.plan = trial ? Plan.TRIAL : Plan.FREE;

            this.status = trial
                ? SubscriptionStatus.TRIALING
                : SubscriptionStatus.NONE;

            this.stage = LifecycleStage.SIGNED_UP;

            this.trialEndsAt = trial
                ? createdAt.plus(trialDuration)
                : null;
        }

        UUID id() {
            return id;
        }

        String email() {
            return email;
        }

        Plan plan() {
            return plan;
        }

        SubscriptionStatus status() {
            return status;
        }

        LifecycleStage stage() {
            return stage;
        }

        boolean activated() {
            return activatedAt != null;
        }

        int monthlyUsage() {
            return monthlyUsage;
        }
    }

    interface GrowthEventListener {
        void onEvent(GrowthEvent event);
    }

    static class EventPublisher {
        private final List<GrowthEventListener> listeners =
            new ArrayList<>();

        void subscribe(GrowthEventListener listener) {
            listeners.add(Objects.requireNonNull(listener));
        }

        void publish(GrowthEvent event) {
            // A listener failure must not prevent other listeners
            // from receiving the same business event.
            for (GrowthEventListener listener : listeners) {
                try {
                    listener.onEvent(event);
                } catch (RuntimeException exception) {
                    System.err.println(
                        "Event listener failed: " +
                        exception.getMessage()
                    );
                }
            }
        }
    }

    static class GrowthService {

        private static final Pattern EMAIL_PATTERN =
            Pattern.compile("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$");

        private static final Set<String> CORE_FEATURES = Set.of(
            "project_created",
            "report_generated",
            "collaborator_invited"
        );

        private final Map<Plan, PlanPolicy> policies =
            new EnumMap<>(Plan.class);

        private final Map<UUID, Account> accounts = new HashMap<>();
        private final Map<String, UUID> emailIndex = new HashMap<>();

        private final List<GrowthEvent> events = new ArrayList<>();
        private final EventPublisher publisher = new EventPublisher();

        private final Duration trialDuration = Duration.ofDays(14);

        private double monthlyRecurringRevenue;

        GrowthService() {
            policies.put(
                Plan.FREE,
                new PlanPolicy(0, 3, 3)
            );

            policies.put(
                Plan.TRIAL,
                new PlanPolicy(0, 20, 3)
            );

            policies.put(
                Plan.PRO,
                new PlanPolicy(49, 100, 3)
            );

            policies.put(
                Plan.BUSINESS,
                new PlanPolicy(199, 1000, 3)
            );

            publisher.subscribe(this::storeEvent);
        }

        private void storeEvent(GrowthEvent event) {
            events.add(event);
        }

        private void emit(
            Account account,
            EventType type,
            Map<String, String> properties
        ) {
            GrowthEvent event = new GrowthEvent(
                UUID.randomUUID(),
                account.id,
                type,
                Instant.now(),
                properties
            );

            publisher.publish(event);
        }

        Account signup(
            String email,
            boolean trial,
            UUID referredBy
        ) {
            validateEmail(email);

            String normalized = email.toLowerCase();

            if (emailIndex.containsKey(normalized)) {
                throw new GrowthException(
                    "Email address already registered."
                );
            }

            if (
                referredBy != null &&
                !accounts.containsKey(referredBy)
            ) {
                throw new GrowthException(
                    "Referral account does not exist."
                );
            }

            Account account = new Account(
                normalized,
                Instant.now(),
                trial,
                referredBy,
                trialDuration
            );

            accounts.put(account.id, account);
            emailIndex.put(normalized, account.id);

            emit(
                account,
                EventType.SIGNUP,
                Map.of(
                    "acquisition_model",
                    trial ? "free_trial" : "freemium"
                )
            );

            if (trial) {
                emit(
                    account,
                    EventType.TRIAL_STARTED,
                    Map.of("duration_days", "14")
                );
            }

            if (referredBy != null) {
                emit(
                    account,
                    EventType.REFERRAL,
                    Map.of("referrer_id", referredBy.toString())
                );
            }

            return account;
        }

        void completeOnboarding(UUID userId) {
            Account account = getAccount(userId);

            if (
                account.stage != LifecycleStage.SIGNED_UP &&
                account.stage != LifecycleStage.ONBOARDING
            ) {
                throw new GrowthException(
                    "Invalid onboarding transition."
                );
            }

            account.stage = LifecycleStage.ONBOARDING;

            emit(
                account,
                EventType.ONBOARDING_COMPLETED,
                Map.of()
            );
        }

        boolean useFeature(UUID userId, String feature) {
            Account account = getAccount(userId);

            if (!CORE_FEATURES.contains(feature)) {
                throw new GrowthException(
                    "Feature is not part of the supported product."
                );
            }

            expireTrialIfNeeded(account, Instant.now());

            PlanPolicy policy = policies.get(account.plan);

            if (
                account.usedFeatures.size() >= policy.featureLimit() &&
                !account.usedFeatures.contains(feature)
            ) {
                throw new GrowthException(
                    "Subscription feature quota exceeded."
                );
            }

            account.usedFeatures.add(feature);
            account.activationFeatures.add(feature);
            account.monthlyUsage++;

            emit(
                account,
                EventType.FEATURE_USED,
                Map.of("feature", feature)
            );

            if (
                account.activationFeatures.containsAll(CORE_FEATURES) &&
                !account.activated()
            ) {
                account.activatedAt = Instant.now();
                account.stage = LifecycleStage.ACTIVATED;

                emit(
                    account,
                    EventType.ACTIVATION,
                    Map.of("milestone", "core_product_value")
                );
            }

            return account.activated();
        }

        void inviteCollaborator(UUID userId) {
            Account account = getAccount(userId);

            if (
                account.plan == Plan.FREE &&
                account.invitations >= 5
            ) {
                throw new GrowthException(
                    "Free plan invitation limit reached."
                );
            }

            account.invitations++;

            account.activationFeatures.add(
                "collaborator_invited"
            );

            emit(
                account,
                EventType.FEATURE_USED,
                Map.of("feature", "collaborator_invited")
            );

            checkActivation(account);
        }

        private void checkActivation(Account account) {
            if (
                account.activationFeatures.containsAll(CORE_FEATURES) &&
                !account.activated()
            ) {
                account.activatedAt = Instant.now();
                account.stage = LifecycleStage.ACTIVATED;

                emit(
                    account,
                    EventType.ACTIVATION,
                    Map.of("milestone", "core_product_value")
                );
            }
        }

        void upgrade(UUID userId, Plan targetPlan) {
            Account account = getAccount(userId);

            if (
                targetPlan != Plan.PRO &&
                targetPlan != Plan.BUSINESS
            ) {
                throw new GrowthException(
                    "Target plan must be a paid plan."
                );
            }

            if (!account.activated()) {
                throw new GrowthException(
                    "Activation is required before conversion."
                );
            }

            if (account.status == SubscriptionStatus.ACTIVE) {
                throw new GrowthException(
                    "Account already has an active subscription."
                );
            }

            Plan previousPlan = account.plan;

            account.plan = targetPlan;
            account.status = SubscriptionStatus.ACTIVE;
            account.trialEndsAt = null;
            account.stage = LifecycleStage.PAYING;

            monthlyRecurringRevenue +=
                policies.get(targetPlan).monthlyPrice();

            emit(
                account,
                EventType.UPGRADE,
                Map.of(
                    "previous_plan", previousPlan.name(),
                    "new_plan", targetPlan.name()
                )
            );
        }

        boolean evaluateExpansion(UUID userId) {
            Account account = getAccount(userId);

            if (
                account.plan != Plan.PRO ||
                account.status != SubscriptionStatus.ACTIVE ||
                account.monthlyUsage < 50
            ) {
                return false;
            }

            monthlyRecurringRevenue -=
                policies.get(Plan.PRO).monthlyPrice();

            monthlyRecurringRevenue +=
                policies.get(Plan.BUSINESS).monthlyPrice();

            account.plan = Plan.BUSINESS;
            account.stage = LifecycleStage.EXPANDED;

            emit(
                account,
                EventType.EXPANSION,
                Map.of(
                    "previous_plan", "PRO",
                    "new_plan", "BUSINESS",
                    "reason", "usage_threshold"
                )
            );

            return true;
        }

        void cancel(UUID userId) {
            Account account = getAccount(userId);

            if (account.status != SubscriptionStatus.ACTIVE) {
                throw new GrowthException(
                    "Account has no active subscription."
                );
            }

            monthlyRecurringRevenue -=
                policies.get(account.plan).monthlyPrice();

            monthlyRecurringRevenue = Math.max(
                0,
                monthlyRecurringRevenue
            );

            account.plan = Plan.FREE;
            account.status = SubscriptionStatus.CANCELLED;
            account.stage = LifecycleStage.CHURNED;

            emit(
                account,
                EventType.CANCELLATION,
                Map.of()
            );
        }

        boolean expireTrialIfNeeded(
            Account account,
            Instant now
        ) {
            if (
                account.status == SubscriptionStatus.TRIALING &&
                account.trialEndsAt != null &&
                !now.isBefore(account.trialEndsAt)
            ) {
                account.plan = Plan.FREE;
                account.status = SubscriptionStatus.EXPIRED;
                account.trialEndsAt = null;

                emit(
                    account,
                    EventType.TRIAL_EXPIRED,
                    Map.of("resulting_plan", "FREE")
                );

                return true;
            }

            return false;
        }

        int processTrialExpirations(Instant now) {
            int count = 0;

            for (Account account : accounts.values()) {
                if (expireTrialIfNeeded(account, now)) {
                    count++;
                }
            }

            return count;
        }

        GrowthReport generateReport() {
            long signups = accounts.size();

            long activated = accounts.values()
                .stream()
                .filter(Account::activated)
                .count();

            long paying = accounts.values()
                .stream()
                .filter(account ->
                    account.status == SubscriptionStatus.ACTIVE
                )
                .count();

            long trials = events.stream()
                .filter(event -> event.type() == EventType.TRIAL_STARTED)
                .count();

            long cancellations = events.stream()
                .filter(event ->
                    event.type() == EventType.CANCELLATION
                )
                .count();

            double activationRate = signups == 0
                ? 0
                : activated * 100.0 / signups;

            double conversionRate = signups == 0
                ? 0
                : paying * 100.0 / signups;

            double arppu = paying == 0
                ? 0
                : monthlyRecurringRevenue / paying;

            return new GrowthReport(
                signups,
                activated,
                paying,
                trials,
                activationRate,
                conversionRate,
                monthlyRecurringRevenue,
                arppu,
                cancellations
            );
        }

        Map<EventType, Long> eventAggregation() {
            return events.stream().collect(
                Collectors.groupingBy(
                    GrowthEvent::type,
                    () -> new EnumMap<>(EventType.class),
                    Collectors.counting()
                )
            );
        }

        List<GrowthEvent> getEvents() {
            return Collections.unmodifiableList(events);
        }

        private Account getAccount(UUID id) {
            Account account = accounts.get(id);

            if (account == null) {
                throw new GrowthException(
                    "Account not found."
                );
            }

            return account;
        }

        private void validateEmail(String email) {
            if (
                email == null ||
                email.length() > 254 ||
                !EMAIL_PATTERN.matcher(email).matches()
            ) {
                throw new GrowthException(
                    "Invalid email address."
                );
            }
        }
    }

    private static void printReport(GrowthReport report) {
        System.out.println("\nENTERPRISE PRODUCT GROWTH REPORT");
        System.out.println("--------------------------------");

        System.out.println("Signups: " + report.signups());
        System.out.println("Activated: " + report.activatedUsers());
        System.out.println("Paying: " + report.payingUsers());
        System.out.println("Trials: " + report.trialUsers());

        System.out.printf(
            "Activation rate: %.2f%%%n",
            report.activationRate()
        );

        System.out.printf(
            "Conversion rate: %.2f%%%n",
            report.conversionRate()
        );

        System.out.printf(
            "MRR: $%.2f%n",
            report.monthlyRecurringRevenue()
        );

        System.out.printf(
            "ARPPU: $%.2f%n",
            report.averageRevenuePerPayingUser()
        );

        System.out.println(
            "Cancellations: " + report.cancellations()
        );
    }

    public static void main(String[] args) {
        GrowthService service = new GrowthService();

        try {
            Account alice = service.signup(
                "alice@example.com",
                true,
                null
            );

            Account bob = service.signup(
                "bob@example.com",
                false,
                alice.id()
            );

            service.completeOnboarding(alice.id());
            service.completeOnboarding(bob.id());

            for (String feature : List.of(
                "project_created",
                "report_generated",
                "collaborator_invited"
            )) {
                service.useFeature(alice.id(), feature);
                service.useFeature(bob.id(), feature);
            }

            service.upgrade(alice.id(), Plan.PRO);

            // Simulate a billing-period usage accumulation.
            for (int i = 0; i < 50; i++) {
                service.useFeature(alice.id(), "project_created");
            }

            boolean expanded = service.evaluateExpansion(alice.id());

            if (!expanded) {
                throw new GrowthException(
                    "Expected expansion was not approved."
                );
            }

            printReport(service.generateReport());

            System.out.println("\nEVENT AGGREGATION");

            service.eventAggregation().forEach(
                (type, count) ->
                    System.out.println(type + ": " + count)
            );

            if (service.getEvents().isEmpty()) {
                throw new GrowthException("No growth events recorded.");
            }

            System.out.println(
                "\nAll enterprise growth assertions passed."
            );

        } catch (GrowthException exception) {
            System.err.println(
                "Business operation rejected: " +
                exception.getMessage()
            );

            System.exitCode = 1;
        }
    }
}
