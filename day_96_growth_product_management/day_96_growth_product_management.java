import java.util.*;
import java.util.function.Predicate;
import java.util.stream.Collectors;

/**
 * Growth Product Management Enterprise Model.
 *
 * Java 17, standard library only.
 *
 * Covers lifecycle management, acquisition attribution, cohort retention,
 * monetization, referral loops, experiments, and unit economics.
 */
public class GrowthManagement {

    enum AcquisitionChannel {
        ORGANIC, PAID, REFERRAL, CONTENT, PARTNERSHIP
    }

    enum Lifecycle {
        ACQUIRED, ACTIVATED, RETAINED, PAYING, CHURNED
    }

    enum ExperimentState {
        RUNNING, COMPLETED, STOPPED
    }

    record GrowthEvent(
        String eventId,
        String userId,
        String eventType,
        long timestamp,
        double value
    ) {}

    record CohortKey(String signupPeriod) {}

    record ExperimentResult(
        double controlRate,
        double variantRate,
        double absoluteLift,
        Double relativeLift,
        boolean statisticallyValidated
    ) {}

    record UnitEconomics(
        double ltv,
        double cac,
        double ltvCacRatio
    ) {}

    static class GrowthException extends RuntimeException {
        GrowthException(String message) {
            super(message);
        }
    }

    static final class ProductUser {
        private final String id;
        private final AcquisitionChannel channel;
        private final long signupTimestamp;

        private Lifecycle lifecycle = Lifecycle.ACQUIRED;
        private Long activationTimestamp;
        private final Set<Integer> retentionDays = new HashSet<>();
        private final Set<String> referrals = new HashSet<>();
        private double revenue;

        ProductUser(
            String id,
            AcquisitionChannel channel,
            long signupTimestamp
        ) {
            if (id == null || id.isBlank()) {
                throw new GrowthException("User ID is required.");
            }

            this.id = id;
            this.channel = Objects.requireNonNull(channel);
            this.signupTimestamp = signupTimestamp;
        }

        void activate(long timestamp) {
            if (timestamp < signupTimestamp) {
                throw new GrowthException(
                    "Activation cannot precede acquisition."
                );
            }

            if (lifecycle == Lifecycle.CHURNED) {
                throw new GrowthException(
                    "Churned users cannot be activated."
                );
            }

            activationTimestamp = timestamp;
            lifecycle = Lifecycle.ACTIVATED;
        }

        void retain(int day) {
            if (day < 0) {
                throw new GrowthException("Invalid retention day.");
            }

            if (activationTimestamp == null) {
                throw new GrowthException(
                    "Activation is required before retention."
                );
            }

            retentionDays.add(day);
            lifecycle = Lifecycle.RETAINED;
        }

        void purchase(double amount) {
            validateFinite(amount, "Purchase amount");

            if (amount <= 0) {
                throw new GrowthException(
                    "Purchase amount must be positive."
                );
            }

            if (lifecycle == Lifecycle.CHURNED) {
                throw new GrowthException(
                    "Churned users cannot purchase."
                );
            }

            revenue += amount;
            lifecycle = Lifecycle.PAYING;
        }

        void churn() {
            lifecycle = Lifecycle.CHURNED;
        }

        private static void validateFinite(double value, String field) {
            if (!Double.isFinite(value)) {
                throw new GrowthException(field + " must be finite.");
            }
        }
    }

    static final class Experiment {
        private final String name;
        private final String hypothesis;
        private final Map<String, int[]> groups = new LinkedHashMap<>();
        private ExperimentState state = ExperimentState.RUNNING;

        Experiment(String name, String hypothesis) {
            if (name == null || name.isBlank()) {
                throw new GrowthException("Experiment name is required.");
            }

            if (hypothesis == null || hypothesis.isBlank()) {
                throw new GrowthException("Hypothesis is required.");
            }

            this.name = name;
            this.hypothesis = hypothesis;
        }

        void addGroup(String group, int visitors, int conversions) {
            if (state != ExperimentState.RUNNING) {
                throw new GrowthException("Experiment is not running.");
            }

            if (group == null || group.isBlank() || groups.containsKey(group)) {
                throw new GrowthException("Invalid or duplicate group.");
            }

            if (
                visitors <= 0 ||
                conversions < 0 ||
                conversions > visitors
            ) {
                throw new GrowthException("Invalid experiment sample.");
            }

            groups.put(group, new int[]{visitors, conversions});
        }

        ExperimentResult evaluate(String controlName, String variantName) {
            int[] control = groups.get(controlName);
            int[] variant = groups.get(variantName);

            if (control == null || variant == null) {
                throw new GrowthException("Experiment groups are missing.");
            }

            double controlRate = (double) control[1] / control[0];
            double variantRate = (double) variant[1] / variant[0];
            double lift = variantRate - controlRate;

            Double relative = controlRate > 0
                ? lift / controlRate
                : null;

            state = ExperimentState.COMPLETED;

            return new ExperimentResult(
                controlRate,
                variantRate,
                lift,
                relative,
                false
            );
        }

        ExperimentState getState() {
            return state;
        }

        String getHypothesis() {
            return hypothesis;
        }
    }

    interface GrowthPolicy {
        boolean evaluate(Map<String, Double> metrics);
    }

    static final class AcquisitionScalingPolicy implements GrowthPolicy {
        private final double minimumLtvCacRatio;
        private final double maximumChurn;

        AcquisitionScalingPolicy(
            double minimumLtvCacRatio,
            double maximumChurn
        ) {
            if (
                minimumLtvCacRatio <= 0 ||
                maximumChurn < 0 ||
                maximumChurn > 1
            ) {
                throw new GrowthException("Invalid growth policy.");
            }

            this.minimumLtvCacRatio = minimumLtvCacRatio;
            this.maximumChurn = maximumChurn;
        }

        @Override
        public boolean evaluate(Map<String, Double> metrics) {
            Double ratio = metrics.get("ltv_cac");
            Double churn = metrics.get("monthly_churn");

            return ratio != null &&
                   churn != null &&
                   Double.isFinite(ratio) &&
                   Double.isFinite(churn) &&
                   ratio >= minimumLtvCacRatio &&
                   churn <= maximumChurn;
        }
    }

    static final class GrowthService {
        private final Map<String, ProductUser> users = new LinkedHashMap<>();
        private final List<GrowthEvent> events = new ArrayList<>();
        private final Map<AcquisitionChannel, Double> marketingSpend =
            new EnumMap<>(AcquisitionChannel.class);

        private void addEvent(
            String userId,
            String type,
            double value
        ) {
            events.add(new GrowthEvent(
                UUID.randomUUID().toString(),
                userId,
                type,
                System.currentTimeMillis(),
                value
            ));
        }

        private ProductUser requireUser(String id) {
            ProductUser user = users.get(id);

            if (user == null) {
                throw new GrowthException("Unknown user: " + id);
            }

            return user;
        }

        String acquire(AcquisitionChannel channel) {
            String id = UUID.randomUUID().toString();

            ProductUser user = new ProductUser(
                id,
                channel,
                System.currentTimeMillis()
            );

            users.put(id, user);
            addEvent(id, "signup", 0);

            return id;
        }

        void activate(String id) {
            ProductUser user = requireUser(id);
            user.activate(System.currentTimeMillis());
            addEvent(id, "activation", 0);
        }

        void retain(String id, int day) {
            ProductUser user = requireUser(id);
            user.retain(day);
            addEvent(id, "retention", day);
        }

        void purchase(String id, double amount) {
            ProductUser user = requireUser(id);
            user.purchase(amount);
            addEvent(id, "purchase", amount);
        }

        void refer(String referrerId, String newUserId) {
            ProductUser referrer = requireUser(referrerId);

            if (
                newUserId == null ||
                newUserId.isBlank() ||
                users.containsKey(newUserId) ||
                referrerId.equals(newUserId)
            ) {
                throw new GrowthException("Invalid referral.");
            }

            ProductUser referred = new ProductUser(
                newUserId,
                AcquisitionChannel.REFERRAL,
                System.currentTimeMillis()
            );

            users.put(newUserId, referred);
            referrer.referrals.add(newUserId);

            addEvent(referrerId, "referral", 1);
        }

        void recordSpend(AcquisitionChannel channel, double amount) {
            if (!Double.isFinite(amount) || amount < 0) {
                throw new GrowthException("Invalid marketing expenditure.");
            }

            marketingSpend.merge(channel, amount, Double::sum);
        }

        Map<String, Double> metrics() {
            int total = users.size();

            long activated = users.values().stream()
                .filter(u -> u.activationTimestamp != null)
                .count();

            long retained = users.values().stream()
                .filter(u -> u.retentionDays.contains(7))
                .count();

            List<ProductUser> paying = users.values().stream()
                .filter(u -> u.revenue > 0)
                .toList();

            double revenue = users.values().stream()
                .mapToDouble(u -> u.revenue)
                .sum();

            double referralCount = users.values().stream()
                .mapToInt(u -> u.referrals.size())
                .sum();

            Map<String, Double> result = new LinkedHashMap<>();

            result.put("acquisition", (double) total);
            result.put("activation", (double) activated);
            result.put("activation_rate", ratio(activated, total));
            result.put("day_7_retention", ratio(retained, total));
            result.put("paying_users", (double) paying.size());
            result.put("payment_conversion", ratio(paying.size(), total));
            result.put("revenue", revenue);
            result.put("arpu", total > 0 ? revenue / total : 0.0);
            result.put(
                "arppu",
                paying.isEmpty() ? 0.0 : revenue / paying.size()
            );
            result.put(
                "referral_coefficient",
                total > 0 ? referralCount / total : 0.0
            );

            return Collections.unmodifiableMap(result);
        }

        Map<AcquisitionChannel, Double> channelCAC() {
            Map<AcquisitionChannel, Double> result =
                new EnumMap<>(AcquisitionChannel.class);

            for (AcquisitionChannel channel : AcquisitionChannel.values()) {
                long count = users.values().stream()
                    .filter(u -> u.channel == channel)
                    .count();

                double spend = marketingSpend.getOrDefault(channel, 0.0);

                result.put(
                    channel,
                    count > 0 ? spend / count : 0.0
                );
            }

            return Collections.unmodifiableMap(result);
        }

        Map<CohortKey, Map<Integer, Double>> cohortRetention() {
            Map<CohortKey, List<ProductUser>> cohorts =
                users.values().stream().collect(Collectors.groupingBy(
                    u -> new CohortKey(
                        new java.text.SimpleDateFormat("yyyy-MM")
                            .format(new Date(u.signupTimestamp))
                    ),
                    TreeMap::new,
                    Collectors.toList()
                ));

            Map<CohortKey, Map<Integer, Double>> result =
                new LinkedHashMap<>();

            for (var entry : cohorts.entrySet()) {
                List<ProductUser> cohort = entry.getValue();
                Map<Integer, Double> rates = new LinkedHashMap<>();

                for (int day : List.of(1, 7, 30)) {
                    long retained = cohort.stream()
                        .filter(u -> u.retentionDays.contains(day))
                        .count();

                    rates.put(day, ratio(retained, cohort.size()));
                }

                result.put(entry.getKey(),
                    Collections.unmodifiableMap(rates));
            }

            return Collections.unmodifiableMap(result);
        }

        long eventCount(Predicate<GrowthEvent> filter) {
            return events.stream().filter(filter).count();
        }

        static double ratio(long numerator, long denominator) {
            return denominator == 0
                ? 0.0
                : (double) numerator / denominator;
        }

        static UnitEconomics calculateUnitEconomics(
            double monthlyRevenue,
            double churn,
            double grossMargin,
            double cac
        ) {
            if (
                !Double.isFinite(monthlyRevenue) ||
                monthlyRevenue < 0 ||
                !Double.isFinite(churn) ||
                churn <= 0 ||
                churn > 1 ||
                !Double.isFinite(grossMargin) ||
                grossMargin < 0 ||
                grossMargin > 1 ||
                !Double.isFinite(cac) ||
                cac <= 0
            ) {
                throw new GrowthException("Invalid unit economics inputs.");
            }

            double ltv = monthlyRevenue * grossMargin / churn;

            return new UnitEconomics(
                ltv,
                cac,
                ltv / cac
            );
        }

        int userCount() {
            return users.size();
        }
    }

    private static void validateFinite(double value, String field) {
        if (!Double.isFinite(value)) {
            throw new GrowthException(field + " must be finite.");
        }
    }

    public static void main(String[] args) {
        try {
            GrowthService service = new GrowthService();

            AcquisitionChannel[] channels =
                AcquisitionChannel.values();

            List<String> userIds = new ArrayList<>();

            for (int i = 1; i <= 100; i++) {
                String id = service.acquire(
                    channels[(i - 1) % channels.length]
                );

                userIds.add(id);

                if (i % 5 != 0) {
                    service.activate(id);
                    service.retain(id, 7);
                }

                if (i % 4 == 0) {
                    service.purchase(id, 499);
                }

                if (i % 10 == 0) {
                    service.refer(id, "REFERRAL-" + i);
                }
            }

            service.recordSpend(AcquisitionChannel.PAID, 12000);
            service.recordSpend(AcquisitionChannel.ORGANIC, 500);
            service.recordSpend(AcquisitionChannel.CONTENT, 3000);
            service.recordSpend(AcquisitionChannel.REFERRAL, 1000);
            service.recordSpend(AcquisitionChannel.PARTNERSHIP, 5000);

            System.out.println("GROWTH PRODUCT MANAGEMENT");
            System.out.println("\nPRODUCT METRICS");

            service.metrics().forEach(
                (key, value) ->
                    System.out.printf("%-24s %.4f%n", key, value)
            );

            System.out.println("\nCHANNEL CAC");

            service.channelCAC().forEach(
                (channel, cac) ->
                    System.out.printf("%-15s %.2f%n", channel, cac)
            );

            Experiment experiment = new Experiment(
                "Onboarding Optimization",
                "Reducing onboarding steps improves activation."
            );

            experiment.addGroup("control", 500, 320);
            experiment.addGroup("variant", 500, 370);

            ExperimentResult result =
                experiment.evaluate("control", "variant");

            System.out.println("\nEXPERIMENT");
            System.out.println(result);

            UnitEconomics economics =
                GrowthService.calculateUnitEconomics(
                    499, 0.05, 0.80, 250
                );

            System.out.println("\nUNIT ECONOMICS");
            System.out.println(economics);

            AcquisitionScalingPolicy policy =
                new AcquisitionScalingPolicy(3.0, 0.10);

            Map<String, Double> policyMetrics = Map.of(
                "ltv_cac", economics.ltvCacRatio(),
                "monthly_churn", 0.05
            );

            System.out.println(
                "Acquisition scaling permitted: " +
                policy.evaluate(policyMetrics)
            );

            System.out.println("\nCOHORT RETENTION");
            service.cohortRetention().forEach(
                (cohort, retention) ->
                    System.out.println(cohort + " " + retention)
            );

            if (service.userCount() != 110) {
                throw new GrowthException("Unexpected user count.");
            }

            System.out.println("\nAll validation checks passed.");

        } catch (GrowthException | IllegalArgumentException error) {
            System.err.println("Growth system failure: " + error.getMessage());
            System.exit(1);
        }
    }
}
