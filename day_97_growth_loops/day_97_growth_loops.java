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
import java.util.stream.Collectors;

/**
 * Enterprise Growth Loop Governance System.
 *
 * Java 17 implementation of growth-loop domain models,
 * experimentation, policy evaluation, attribution,
 * lifecycle transitions, and portfolio reporting.
 */
public class GrowthGovernance {

    enum LoopType {
        VIRAL,
        CONTENT,
        PAID,
        REFERRAL,
        PRODUCT_LED
    }

    enum Lifecycle {
        DRAFT,
        ACTIVE,
        PAUSED,
        RETIRED
    }

    enum ExperimentStatus {
        PLANNED,
        RUNNING,
        COMPLETED,
        REJECTED
    }

    enum EventType {
        VISIT,
        SIGNUP,
        ACTIVATION,
        INVITATION,
        REFERRAL,
        PURCHASE,
        CONTENT_PUBLISHED
    }

    enum Decision {
        APPROVED,
        REJECTED
    }

    static final class DomainException extends RuntimeException {
        DomainException(String message) {
            super(message);
        }
    }

    static void requireIdentifier(String value, String field) {
        if (
            value == null ||
            value.isBlank() ||
            value.length() > 120
        ) {
            throw new DomainException("Invalid " + field);
        }
    }

    static void requireRate(double value, String field) {
        if (!Double.isFinite(value) || value < 0 || value > 1) {
            throw new DomainException(
                field + " must be between 0 and 1"
            );
        }
    }

    static void requireNonNegative(double value, String field) {
        if (!Double.isFinite(value) || value < 0) {
            throw new DomainException(
                field + " cannot be negative"
            );
        }
    }

    record Metrics(
        double conversionRate,
        double outputsPerConversion,
        double retentionRate,
        double acquisitionCost,
        double revenuePerConversion
    ) {
        Metrics {
            requireRate(conversionRate, "conversionRate");
            requireRate(retentionRate, "retentionRate");
            requireNonNegative(outputsPerConversion, "outputsPerConversion");
            requireNonNegative(acquisitionCost, "acquisitionCost");
            requireNonNegative(revenuePerConversion, "revenuePerConversion");
        }

        double coefficient() {
            return conversionRate * outputsPerConversion;
        }

        double effectiveCoefficient() {
            return coefficient() * retentionRate;
        }

        double marginPerVisitor() {
            return conversionRate * revenuePerConversion
                - acquisitionCost;
        }
    }

    record GrowthEvent(
        String id,
        EventType type,
        String userId,
        LoopType loopType,
        Instant occurredAt
    ) {
        GrowthEvent {
            requireIdentifier(id, "event ID");
            requireIdentifier(userId, "user ID");
            Objects.requireNonNull(type, "event type");
            Objects.requireNonNull(loopType, "loop type");
            Objects.requireNonNull(occurredAt, "event timestamp");
        }

        static GrowthEvent create(
            EventType type,
            String userId,
            LoopType loopType
        ) {
            return new GrowthEvent(
                UUID.randomUUID().toString(),
                type,
                userId,
                loopType,
                Instant.now()
            );
        }
    }

    record Policy(
        double minimumRetention,
        double maximumAcquisitionCost,
        boolean requirePositiveMargin,
        boolean requireActiveLoop
    ) {
        Policy {
            requireRate(minimumRetention, "minimumRetention");
            requireNonNegative(
                maximumAcquisitionCost,
                "maximumAcquisitionCost"
            );
        }
    }

    record PolicyResult(
        Decision decision,
        List<String> reasons
    ) {
        PolicyResult {
            reasons = List.copyOf(reasons);
        }
    }

    record ExperimentResult(
        String experimentId,
        double controlConversion,
        double treatmentConversion,
        int controlSampleSize,
        int treatmentSampleSize,
        ExperimentStatus status
    ) {
        ExperimentResult {
            requireIdentifier(experimentId, "experiment ID");
            requireRate(controlConversion, "controlConversion");
            requireRate(treatmentConversion, "treatmentConversion");

            if (controlSampleSize <= 0 || treatmentSampleSize <= 0) {
                throw new DomainException("Sample sizes must be positive");
            }

            Objects.requireNonNull(status);
        }

        double absoluteLift() {
            return treatmentConversion - controlConversion;
        }

        double relativeLift() {
            return controlConversion == 0
                ? 0
                : absoluteLift() / controlConversion;
        }
    }

    static final class GrowthLoop {
        private final String id;
        private final LoopType type;
        private final Metrics metrics;
        private Lifecycle lifecycle;
        private final List<ExperimentResult> experiments =
            new ArrayList<>();

        GrowthLoop(
            String id,
            LoopType type,
            Metrics metrics
        ) {
            requireIdentifier(id, "loop ID");

            this.id = id;
            this.type = Objects.requireNonNull(type);
            this.metrics = Objects.requireNonNull(metrics);
            this.lifecycle = Lifecycle.DRAFT;
        }

        String id() {
            return id;
        }

        LoopType type() {
            return type;
        }

        Metrics metrics() {
            return metrics;
        }

        Lifecycle lifecycle() {
            return lifecycle;
        }

        List<ExperimentResult> experiments() {
            return Collections.unmodifiableList(experiments);
        }

        void activate() {
            if (
                lifecycle != Lifecycle.DRAFT &&
                lifecycle != Lifecycle.PAUSED
            ) {
                throw new DomainException(
                    "Only draft or paused loops can be activated"
                );
            }

            lifecycle = Lifecycle.ACTIVE;
        }

        void pause() {
            if (lifecycle != Lifecycle.ACTIVE) {
                throw new DomainException(
                    "Only active loops can be paused"
                );
            }

            lifecycle = Lifecycle.PAUSED;
        }

        void retire() {
            if (lifecycle == Lifecycle.RETIRED) {
                throw new DomainException("Loop is already retired");
            }

            lifecycle = Lifecycle.RETIRED;
        }

        void addExperiment(ExperimentResult experiment) {
            if (lifecycle == Lifecycle.RETIRED) {
                throw new DomainException(
                    "Retired loops cannot receive experiments"
                );
            }

            boolean duplicate = experiments.stream().anyMatch(
                existing -> existing.experimentId().equals(
                    experiment.experimentId()
                )
            );

            if (duplicate) {
                throw new DomainException("Duplicate experiment");
            }

            experiments.add(experiment);
        }
    }

    interface PolicyEvaluator {
        PolicyResult evaluate(GrowthLoop loop);
    }

    static final class EnterprisePolicyEvaluator
        implements PolicyEvaluator {

        private final Policy policy;

        EnterprisePolicyEvaluator(Policy policy) {
            this.policy = Objects.requireNonNull(policy);
        }

        @Override
        public PolicyResult evaluate(GrowthLoop loop) {
            List<String> reasons = new ArrayList<>();
            Metrics metrics = loop.metrics();

            if (
                policy.requireActiveLoop() &&
                loop.lifecycle() != Lifecycle.ACTIVE
            ) {
                reasons.add("Loop is not active");
            }

            if (
                metrics.retentionRate() <
                policy.minimumRetention()
            ) {
                reasons.add("Retention requirement not satisfied");
            }

            if (
                metrics.acquisitionCost() >
                policy.maximumAcquisitionCost()
            ) {
                reasons.add("Acquisition cost exceeds limit");
            }

            if (
                policy.requirePositiveMargin() &&
                metrics.marginPerVisitor() < 0
            ) {
                reasons.add("Contribution margin is negative");
            }

            return new PolicyResult(
                reasons.isEmpty()
                    ? Decision.APPROVED
                    : Decision.REJECTED,
                reasons
            );
        }
    }

    static final class AttributionService {
        private final Map<String, GrowthEvent> events = new HashMap<>();
        private final Map<String, LoopType> userAttribution =
            new HashMap<>();
        private final Map<String, String> referralOwners =
            new HashMap<>();
        private final Set<String> convertedReferralUsers =
            new HashSet<>();
        private final Map<LoopType, Long> eventCounts =
            new EnumMap<>(LoopType.class);

        synchronized boolean record(GrowthEvent event) {
            if (events.containsKey(event.id())) {
                return false;
            }

            if (
                event.type() == EventType.SIGNUP &&
                userAttribution.containsKey(event.userId())
            ) {
                throw new DomainException(
                    "User already has first-touch attribution"
                );
            }

            if (event.type() == EventType.INVITATION) {
                String code = "REF-" + event.id();

                referralOwners.put(code, event.userId());
            }

            events.put(event.id(), event);
            eventCounts.merge(event.loopType(), 1L, Long::sum);

            if (event.type() == EventType.SIGNUP) {
                userAttribution.put(
                    event.userId(),
                    event.loopType()
                );
            }

            return true;
        }

        synchronized void recordReferralConversion(
            String referralCode,
            String newUser
        ) {
            requireIdentifier(newUser, "new user");

            String owner = referralOwners.get(referralCode);

            if (owner == null) {
                throw new DomainException("Unknown referral code");
            }

            if (owner.equals(newUser)) {
                throw new DomainException("Self-referral rejected");
            }

            if (!convertedReferralUsers.add(newUser)) {
                throw new DomainException(
                    "Referral conversion already recorded"
                );
            }

            userAttribution.put(newUser, LoopType.REFERRAL);
        }

        synchronized Map<LoopType, Long> eventCounts() {
            return Map.copyOf(eventCounts);
        }

        synchronized Map<String, LoopType> attribution() {
            return Map.copyOf(userAttribution);
        }
    }

    static final class GrowthGovernanceService {
        private final Map<String, GrowthLoop> loops = new HashMap<>();
        private final PolicyEvaluator evaluator;
        private final AttributionService attribution =
            new AttributionService();

        GrowthGovernanceService(PolicyEvaluator evaluator) {
            this.evaluator = Objects.requireNonNull(evaluator);
        }

        void register(GrowthLoop loop) {
            if (loops.putIfAbsent(loop.id(), loop) != null) {
                throw new DomainException("Duplicate loop ID");
            }
        }

        GrowthLoop get(String id) {
            GrowthLoop loop = loops.get(id);

            if (loop == null) {
                throw new DomainException("Unknown growth loop: " + id);
            }

            return loop;
        }

        void activate(String id) {
            GrowthLoop loop = get(id);
            loop.activate();

            PolicyResult result = evaluator.evaluate(loop);

            if (result.decision() != Decision.APPROVED) {
                loop.pause();

                throw new DomainException(
                    "Activation rejected: " +
                    String.join(", ", result.reasons())
                );
            }
        }

        PolicyResult evaluate(String id) {
            return evaluator.evaluate(get(id));
        }

        void track(GrowthEvent event) {
            GrowthLoop loop = loops.values().stream()
                .filter(candidate -> candidate.type() == event.loopType())
                .findFirst()
                .orElseThrow(() -> new DomainException(
                    "No registered loop for event"
                ));

            if (loop.lifecycle() != Lifecycle.ACTIVE) {
                throw new DomainException("Loop is not active");
            }

            attribution.record(event);
        }

        AttributionService attribution() {
            return attribution;
        }

        List<PolicyResult> evaluatePortfolio() {
            return loops.values().stream()
                .map(evaluator::evaluate)
                .collect(Collectors.toList());
        }

        Map<String, Object> report() {
            Map<String, Object> report = new HashMap<>();

            report.put("loopCount", loops.size());

            report.put(
                "activeLoops",
                loops.values().stream()
                    .filter(loop -> loop.lifecycle() == Lifecycle.ACTIVE)
                    .count()
            );

            report.put(
                "averageCoefficient",
                loops.values().stream()
                    .mapToDouble(loop ->
                        loop.metrics().coefficient()
                    )
                    .average()
                    .orElse(0)
            );

            report.put(
                "eventCounts",
                attribution.eventCounts()
            );

            report.put(
                "decisions",
                evaluatePortfolio()
            );

            return Collections.unmodifiableMap(report);
        }
    }

    public static void main(String[] args) {
        Policy policy = new Policy(
            0.30,
            50.0,
            true,
            true
        );

        GrowthGovernanceService service =
            new GrowthGovernanceService(
                new EnterprisePolicyEvaluator(policy)
            );

        List<GrowthLoop> loops = List.of(
            new GrowthLoop(
                "viral-sharing",
                LoopType.VIRAL,
                new Metrics(0.12, 1.8, 0.70, 0.0, 0.0)
            ),
            new GrowthLoop(
                "content-distribution",
                LoopType.CONTENT,
                new Metrics(0.08, 1.4, 0.75, 0.10, 25.0)
            ),
            new GrowthLoop(
                "paid-acquisition",
                LoopType.PAID,
                new Metrics(0.10, 1.0, 0.80, 2.50, 40.0)
            ),
            new GrowthLoop(
                "customer-referrals",
                LoopType.REFERRAL,
                new Metrics(0.25, 1.5, 0.85, 0.50, 30.0)
            ),
            new GrowthLoop(
                "product-invitations",
                LoopType.PRODUCT_LED,
                new Metrics(0.15, 2.0, 0.80, 0.20, 35.0)
            )
        );

        for (GrowthLoop loop : loops) {
            service.register(loop);
            service.activate(loop.id());
        }

        GrowthLoop referral = service.get("customer-referrals");

        referral.addExperiment(new ExperimentResult(
            "referral-experiment-01",
            0.20,
            0.25,
            2000,
            2000,
            ExperimentStatus.COMPLETED
        ));

        service.track(GrowthEvent.create(
            EventType.SIGNUP,
            "user-100",
            LoopType.VIRAL
        ));

        service.track(GrowthEvent.create(
            EventType.ACTIVATION,
            "user-100",
            LoopType.PRODUCT_LED
        ));

        System.out.println("ENTERPRISE GROWTH REPORT");
        System.out.println(service.report());

        System.out.println("\nREFERRAL EXPERIMENT");
        System.out.printf(
            "Absolute lift: %.2f%%%n",
            referral.experiments().get(0).absoluteLift() * 100
        );

        System.out.printf(
            "Relative lift: %.2f%%%n",
            referral.experiments().get(0).relativeLift() * 100
        );

        System.out.println("\nPOLICY DECISIONS");

        for (GrowthLoop loop : loops) {
            System.out.println(
                loop.id() + ": " + service.evaluate(loop.id())
            );
        }

        System.out.println("\nVALIDATION TEST");

        try {
            referral.addExperiment(new ExperimentResult(
                "referral-experiment-01",
                0.20,
                0.30,
                100,
                100,
                ExperimentStatus.COMPLETED
            ));

            throw new IllegalStateException(
                "Duplicate experiment was accepted"
            );
        } catch (DomainException expected) {
            System.out.println(
                "Duplicate experiment correctly rejected"
            );
        }
    }
}
