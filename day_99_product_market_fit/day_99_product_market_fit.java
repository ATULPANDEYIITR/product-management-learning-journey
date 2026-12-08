import java.time.LocalDate;
import java.time.YearMonth;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;

/**
 * Enterprise Product-Market Fit Measurement System.
 *
 * Java 17
 * No third-party dependencies.
 *
 * Components:
 * - Customer domain
 * - Sean Ellis survey
 * - Cohort retention
 * - Acquisition analytics
 * - Qualitative evidence
 * - Policy evaluation
 * - PMF classification
 */
public class ProductMarketFitEnterprise {

    enum AcquisitionChannel {
        ORGANIC,
        REFERRAL,
        WORD_OF_MOUTH,
        PAID,
        SALES
    }

    enum SurveyAnswer {
        VERY_DISAPPOINTED,
        SOMEWHAT_DISAPPOINTED,
        NOT_DISAPPOINTED,
        NOT_APPLICABLE
    }

    enum SignalType {
        RETENTION,
        REFERRAL,
        WILLINGNESS_TO_PAY,
        WORKFLOW_DEPENDENCY,
        CUSTOMER_URGENCY,
        COMPETITOR_REPLACEMENT
    }

    enum EvaluationStatus {
        PASS,
        FAIL,
        INSUFFICIENT_EVIDENCE
    }

    enum PMFClassification {
        STRONG_PMF_EVIDENCE,
        EMERGING_PMF_EVIDENCE,
        PMF_NOT_VALIDATED
    }

    static class DomainException extends RuntimeException {
        DomainException(String message) {
            super(message);
        }
    }

    record Customer(
        String id,
        LocalDate signupDate,
        AcquisitionChannel channel,
        boolean active,
        double monthlyRevenue,
        int referrals
    ) {
        Customer {
            Objects.requireNonNull(id);
            Objects.requireNonNull(signupDate);
            Objects.requireNonNull(channel);

            if (id.isBlank()) {
                throw new DomainException("Customer ID is required.");
            }

            if (!Double.isFinite(monthlyRevenue) || monthlyRevenue < 0) {
                throw new DomainException("Invalid monthly revenue.");
            }

            if (referrals < 0) {
                throw new DomainException("Invalid referral count.");
            }
        }
    }

    record UsageEvent(
        String customerId,
        LocalDate occurredOn,
        String eventName
    ) {
        UsageEvent {
            Objects.requireNonNull(customerId);
            Objects.requireNonNull(occurredOn);

            if (eventName == null || eventName.isBlank()) {
                throw new DomainException("Usage event name is required.");
            }
        }
    }

    record SurveyResponse(
        String respondentId,
        SurveyAnswer answer,
        LocalDate submittedOn
    ) {
        SurveyResponse {
            Objects.requireNonNull(respondentId);
            Objects.requireNonNull(answer);
            Objects.requireNonNull(submittedOn);

            if (respondentId.isBlank()) {
                throw new DomainException("Respondent ID is required.");
            }
        }
    }

    record CustomerSignal(
        String customerId,
        SignalType type,
        int strength,
        String evidence,
        LocalDate observedOn
    ) {
        CustomerSignal {
            Objects.requireNonNull(customerId);
            Objects.requireNonNull(type);
            Objects.requireNonNull(observedOn);

            if (strength < 1 || strength > 5) {
                throw new DomainException("Signal strength must be 1-5.");
            }

            if (evidence == null || evidence.isBlank()) {
                throw new DomainException("Evidence is required.");
            }
        }
    }

    record Metric(
        double value,
        int sampleSize,
        EvaluationStatus status
    ) {}

    record EvaluationPolicy(
        double minimumEllisPercentage,
        int minimumSurveySample,
        double minimumRetentionPercentage,
        double minimumOrganicPercentage,
        double minimumQualitativeScore
    ) {
        EvaluationPolicy {
            if (
                minimumEllisPercentage < 0 ||
                minimumEllisPercentage > 100 ||
                minimumRetentionPercentage < 0 ||
                minimumRetentionPercentage > 100 ||
                minimumOrganicPercentage < 0 ||
                minimumOrganicPercentage > 100 ||
                minimumQualitativeScore < 0 ||
                minimumQualitativeScore > 100 ||
                minimumSurveySample < 1
            ) {
                throw new DomainException("Invalid evaluation policy.");
            }
        }

        static EvaluationPolicy standard() {
            return new EvaluationPolicy(40, 40, 40, 20, 60);
        }
    }

    record PMFReport(
        UUID reportId,
        LocalDate generatedOn,
        Metric seanEllis,
        Metric retention,
        Metric organicAcquisition,
        Metric qualitativeEvidence,
        int activeCustomers,
        double monthlyRevenue,
        Map<String, Boolean> indicators,
        PMFClassification classification
    ) {
        PMFReport {
            indicators = Map.copyOf(indicators);
        }
    }

    interface PMFMetric {
        Metric calculate();
    }

    static class CustomerRepository {
        private final Map<String, Customer> customers = new LinkedHashMap<>();

        public void save(Customer customer) {
            Objects.requireNonNull(customer);

            if (customers.putIfAbsent(customer.id(), customer) != null) {
                throw new DomainException("Duplicate customer.");
            }
        }

        public Customer find(String id) {
            Customer customer = customers.get(id);

            if (customer == null) {
                throw new DomainException("Customer not found.");
            }

            return customer;
        }

        public List<Customer> all() {
            return List.copyOf(customers.values());
        }

        public int size() {
            return customers.size();
        }
    }

    static class AnalyticsRepository {
        private final List<UsageEvent> events = new ArrayList<>();
        private final Map<String, SurveyResponse> surveys = new HashMap<>();
        private final List<CustomerSignal> signals = new ArrayList<>();

        void addUsage(UsageEvent event, CustomerRepository customers) {
            customers.find(event.customerId());
            events.add(event);
        }

        void addSurvey(SurveyResponse response) {
            if (surveys.putIfAbsent(
                response.respondentId(), response
            ) != null) {
                throw new DomainException("Duplicate survey response.");
            }
        }

        void addSignal(
            CustomerSignal signal,
            CustomerRepository customers
        ) {
            customers.find(signal.customerId());
            signals.add(signal);
        }

        List<UsageEvent> events() {
            return List.copyOf(events);
        }

        List<SurveyResponse> surveys() {
            return List.copyOf(surveys.values());
        }

        List<CustomerSignal> signals() {
            return List.copyOf(signals);
        }
    }

    static class SeanEllisMetric implements PMFMetric {
        private final AnalyticsRepository analytics;

        SeanEllisMetric(AnalyticsRepository analytics) {
            this.analytics = analytics;
        }

        @Override
        public Metric calculate() {
            List<SurveyResponse> responses = analytics.surveys();

            if (responses.isEmpty()) {
                return new Metric(
                    0, 0, EvaluationStatus.INSUFFICIENT_EVIDENCE
                );
            }

            long positive = responses.stream()
                .filter(r -> r.answer() == SurveyAnswer.VERY_DISAPPOINTED)
                .count();

            double score = positive * 100.0 / responses.size();

            return new Metric(
                score,
                responses.size(),
                EvaluationStatus.PASS
            );
        }
    }

    static class RetentionMetric implements PMFMetric {
        private final CustomerRepository customers;
        private final AnalyticsRepository analytics;
        private final YearMonth cohortMonth;
        private final YearMonth activityMonth;

        RetentionMetric(
            CustomerRepository customers,
            AnalyticsRepository analytics,
            YearMonth cohortMonth,
            YearMonth activityMonth
        ) {
            this.customers = customers;
            this.analytics = analytics;
            this.cohortMonth = cohortMonth;
            this.activityMonth = activityMonth;

            if (activityMonth.isBefore(cohortMonth)) {
                throw new DomainException("Activity precedes cohort.");
            }
        }

        @Override
        public Metric calculate() {
            Set<String> cohort = customers.all().stream()
                .filter(c -> YearMonth.from(c.signupDate()).equals(cohortMonth))
                .map(Customer::id)
                .collect(Collectors.toSet());

            if (cohort.isEmpty()) {
                return new Metric(
                    0, 0, EvaluationStatus.INSUFFICIENT_EVIDENCE
                );
            }

            Set<String> retained = analytics.events().stream()
                .filter(e -> YearMonth.from(e.occurredOn()).equals(activityMonth))
                .map(UsageEvent::customerId)
                .filter(cohort::contains)
                .collect(Collectors.toSet());

            return new Metric(
                retained.size() * 100.0 / cohort.size(),
                cohort.size(),
                EvaluationStatus.PASS
            );
        }
    }

    static class AcquisitionMetric implements PMFMetric {
        private final CustomerRepository customers;

        AcquisitionMetric(CustomerRepository customers) {
            this.customers = customers;
        }

        @Override
        public Metric calculate() {
            List<Customer> records = customers.all();

            if (records.isEmpty()) {
                return new Metric(
                    0, 0, EvaluationStatus.INSUFFICIENT_EVIDENCE
                );
            }

            long organic = records.stream()
                .filter(c ->
                    c.channel() == AcquisitionChannel.ORGANIC ||
                    c.channel() == AcquisitionChannel.REFERRAL ||
                    c.channel() == AcquisitionChannel.WORD_OF_MOUTH
                )
                .count();

            return new Metric(
                organic * 100.0 / records.size(),
                records.size(),
                EvaluationStatus.PASS
            );
        }
    }

    static class QualitativeMetric implements PMFMetric {
        private final AnalyticsRepository analytics;

        QualitativeMetric(AnalyticsRepository analytics) {
            this.analytics = analytics;
        }

        @Override
        public Metric calculate() {
            List<CustomerSignal> signals = analytics.signals();

            if (signals.isEmpty()) {
                return new Metric(
                    0, 0, EvaluationStatus.INSUFFICIENT_EVIDENCE
                );
            }

            double average = signals.stream()
                .mapToInt(CustomerSignal::strength)
                .average()
                .orElse(0);

            return new Metric(
                average * 20,
                signals.size(),
                EvaluationStatus.PASS
            );
        }
    }

    static class CohortService {
        private final CustomerRepository customers;
        private final AnalyticsRepository analytics;

        CohortService(
            CustomerRepository customers,
            AnalyticsRepository analytics
        ) {
            this.customers = customers;
            this.analytics = analytics;
        }

        Map<YearMonth, Map<Integer, Double>> calculate(int periods) {
            if (periods < 1 || periods > 60) {
                throw new DomainException("Periods must be 1-60.");
            }

            Map<YearMonth, Set<String>> cohorts = new HashMap<>();

            for (Customer customer : customers.all()) {
                YearMonth month = YearMonth.from(customer.signupDate());

                cohorts.computeIfAbsent(
                    month, key -> new HashSet<>()
                ).add(customer.id());
            }

            Map<String, Set<YearMonth>> activity = new HashMap<>();

            for (UsageEvent event : analytics.events()) {
                activity.computeIfAbsent(
                    event.customerId(), key -> new HashSet<>()
                ).add(YearMonth.from(event.occurredOn()));
            }

            Map<YearMonth, Map<Integer, Double>> results =
                new java.util.TreeMap<>();

            for (var entry : cohorts.entrySet()) {
                YearMonth cohort = entry.getKey();
                Set<String> ids = entry.getValue();

                Map<Integer, Double> retention = new LinkedHashMap<>();

                for (int period = 0; period < periods; period++) {
                    YearMonth target = cohort.plusMonths(period);

                    long retained = ids.stream()
                        .filter(id ->
                            period == 0 ||
                            activity.getOrDefault(id, Set.of()).contains(target)
                        )
                        .count();

                    retention.put(
                        period,
                        retained * 100.0 / ids.size()
                    );
                }

                results.put(cohort, Map.copyOf(retention));
            }

            return Map.copyOf(results);
        }
    }

    static class PMFEvaluationService {
        private final CustomerRepository customers;
        private final AnalyticsRepository analytics;
        private final EvaluationPolicy policy;

        PMFEvaluationService(
            CustomerRepository customers,
            AnalyticsRepository analytics,
            EvaluationPolicy policy
        ) {
            this.customers = customers;
            this.analytics = analytics;
            this.policy = policy;
        }

        PMFReport evaluate(YearMonth cohort, YearMonth activity) {
            Metric ellis = new SeanEllisMetric(analytics).calculate();

            Metric retention = new RetentionMetric(
                customers, analytics, cohort, activity
            ).calculate();

            Metric organic = new AcquisitionMetric(customers).calculate();
            Metric qualitative = new QualitativeMetric(analytics).calculate();

            int active = (int) customers.all().stream()
                .filter(Customer::active)
                .count();

            double revenue = customers.all().stream()
                .mapToDouble(Customer::monthlyRevenue)
                .sum();

            Map<String, Boolean> indicators = new LinkedHashMap<>();

            indicators.put(
                "sean_ellis",
                ellis.sampleSize() >= policy.minimumSurveySample() &&
                ellis.value() >= policy.minimumEllisPercentage()
            );

            indicators.put(
                "retention",
                retention.sampleSize() > 0 &&
                retention.value() >= policy.minimumRetentionPercentage()
            );

            indicators.put(
                "organic",
                organic.value() >= policy.minimumOrganicPercentage()
            );

            indicators.put(
                "qualitative",
                qualitative.value() >= policy.minimumQualitativeScore()
            );

            indicators.put("active_customers", active > 0);

            long passed = indicators.values().stream()
                .filter(Boolean::booleanValue)
                .count();

            PMFClassification classification;

            if (
                indicators.get("sean_ellis") &&
                indicators.get("retention") &&
                passed >= 4
            ) {
                classification = PMFClassification.STRONG_PMF_EVIDENCE;
            } else if (passed >= 3) {
                classification = PMFClassification.EMERGING_PMF_EVIDENCE;
            } else {
                classification = PMFClassification.PMF_NOT_VALIDATED;
            }

            return new PMFReport(
                UUID.randomUUID(),
                LocalDate.now(),
                ellis,
                retention,
                organic,
                qualitative,
                active,
                revenue,
                indicators,
                classification
            );
        }
    }

    static void printMetric(String name, Metric metric) {
        System.out.printf(
            "%-23s %7.2f%% | Sample: %d | %s%n",
            name,
            metric.value(),
            metric.sampleSize(),
            metric.status()
        );
    }

    public static void main(String[] args) {
        try {
            CustomerRepository customers = new CustomerRepository();
            AnalyticsRepository analytics = new AnalyticsRepository();

            customers.save(new Customer(
                "C001", LocalDate.of(2026, 1, 5),
                AcquisitionChannel.ORGANIC, true, 999, 3
            ));

            customers.save(new Customer(
                "C002", LocalDate.of(2026, 1, 10),
                AcquisitionChannel.PAID, true, 499, 1
            ));

            customers.save(new Customer(
                "C003", LocalDate.of(2026, 2, 3),
                AcquisitionChannel.REFERRAL, true, 999, 4
            ));

            customers.save(new Customer(
                "C004", LocalDate.of(2026, 2, 15),
                AcquisitionChannel.PAID, false, 0, 0
            ));

            customers.save(new Customer(
                "C005", LocalDate.of(2026, 3, 1),
                AcquisitionChannel.WORD_OF_MOUTH, true, 1499, 2
            ));

            analytics.addUsage(
                new UsageEvent(
                    "C001", LocalDate.of(2026, 1, 20), "core_action"
                ), customers
            );

            analytics.addUsage(
                new UsageEvent(
                    "C001", LocalDate.of(2026, 3, 20), "core_action"
                ), customers
            );

            analytics.addUsage(
                new UsageEvent(
                    "C002", LocalDate.of(2026, 3, 21), "core_action"
                ), customers
            );

            analytics.addUsage(
                new UsageEvent(
                    "C003", LocalDate.of(2026, 3, 22), "core_action"
                ), customers
            );

            analytics.addSurvey(new SurveyResponse(
                "R001", SurveyAnswer.VERY_DISAPPOINTED,
                LocalDate.of(2026, 3, 1)
            ));

            analytics.addSurvey(new SurveyResponse(
                "R002", SurveyAnswer.VERY_DISAPPOINTED,
                LocalDate.of(2026, 3, 2)
            ));

            analytics.addSurvey(new SurveyResponse(
                "R003", SurveyAnswer.SOMEWHAT_DISAPPOINTED,
                LocalDate.of(2026, 3, 3)
            ));

            analytics.addSurvey(new SurveyResponse(
                "R004", SurveyAnswer.NOT_DISAPPOINTED,
                LocalDate.of(2026, 3, 4)
            ));

            analytics.addSurvey(new SurveyResponse(
                "R005", SurveyAnswer.VERY_DISAPPOINTED,
                LocalDate.of(2026, 3, 5)
            ));

            analytics.addSignal(new CustomerSignal(
                "C001", SignalType.WORKFLOW_DEPENDENCY,
                5, "Daily operational dependency.",
                LocalDate.of(2026, 3, 10)
            ), customers);

            analytics.addSignal(new CustomerSignal(
                "C003", SignalType.REFERRAL,
                4, "Introduced multiple colleagues.",
                LocalDate.of(2026, 3, 11)
            ), customers);

            EvaluationPolicy policy = new EvaluationPolicy(
                40, 5, 40, 20, 60
            );

            PMFEvaluationService service =
                new PMFEvaluationService(customers, analytics, policy);

            PMFReport report = service.evaluate(
                YearMonth.of(2026, 1),
                YearMonth.of(2026, 3)
            );

            System.out.println("\nENTERPRISE PMF REPORT");
            System.out.println("Report ID: " + report.reportId());

            printMetric("Sean Ellis score", report.seanEllis());
            printMetric("Cohort retention", report.retention());
            printMetric("Organic acquisition", report.organicAcquisition());
            printMetric("Qualitative evidence", report.qualitativeEvidence());

            System.out.println("Active customers: " + report.activeCustomers());
            System.out.println("Monthly revenue: " + report.monthlyRevenue());
            System.out.println("Indicators: " + report.indicators());
            System.out.println("Classification: " + report.classification());

            CohortService cohortService =
                new CohortService(customers, analytics);

            System.out.println("\nCOHORT RETENTION");
            cohortService.calculate(6).forEach((cohort, values) ->
                System.out.println(cohort + " -> " + values)
            );

        } catch (DomainException exception) {
            System.err.println(
                "Domain validation failed: " + exception.getMessage()
            );
            System.exit(1);
        }
    }
}
