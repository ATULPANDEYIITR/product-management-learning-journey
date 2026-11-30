import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Random;
import java.util.function.Predicate;
import java.util.stream.Collectors;

/**
 * Statistical Thinking and Enterprise Analytics Engine.
 *
 * Java 17 implementation.
 *
 * Covers:
 * - Descriptive statistics
 * - Mean, median, mode and quantiles
 * - Variance and standard deviation
 * - Probability distributions
 * - Confidence intervals
 * - Pearson and Spearman correlation
 * - Bootstrap resampling
 * - Outlier detection
 * - Statistical policy evaluation
 * - Enterprise analytical workflows
 */
public class StatisticalThinking {

    public static class StatisticalException extends RuntimeException {
        public StatisticalException(String message) {
            super(message);
        }
    }

    public static class ValidationException extends StatisticalException {
        public ValidationException(String message) {
            super(message);
        }
    }

    public static class InsufficientDataException extends StatisticalException {
        public InsufficientDataException(String message) {
            super(message);
        }
    }

    public enum DistributionType {
        NORMAL,
        UNIFORM,
        BERNOULLI,
        EXPONENTIAL
    }

    public enum RiskLevel {
        LOW,
        MODERATE,
        HIGH,
        CRITICAL
    }

    public record DescriptiveStatistics(
        int count,
        double mean,
        double median,
        Double mode,
        double minimum,
        double maximum,
        double range,
        double populationVariance,
        Double sampleVariance,
        double populationStdDev,
        Double sampleStdDev,
        double q1,
        double q3,
        double iqr,
        Double coefficientOfVariation
    ) {}

    public record CorrelationResult(
        double coefficient,
        double covariance,
        String strength,
        String direction
    ) {}

    public record ConfidenceInterval(
        double estimate,
        double lower,
        double upper,
        double confidenceLevel,
        String method
    ) {}

    public record AnalysisRequest(
        String datasetName,
        List<Double> observations,
        double confidenceLevel,
        int minimumSampleSize
    ) {
        public AnalysisRequest {
            if (datasetName == null || datasetName.isBlank()) {
                throw new ValidationException("Dataset name is required.");
            }

            observations = List.copyOf(
                Objects.requireNonNull(observations)
            );

            if (minimumSampleSize <= 0) {
                throw new ValidationException(
                    "Minimum sample size must be positive."
                );
            }
        }
    }

    public record AnalysisResult(
        String datasetName,
        DescriptiveStatistics statistics,
        ConfidenceInterval confidenceInterval,
        RiskLevel riskLevel,
        boolean sampleSizeAdequate,
        List<Double> outliers
    ) {}

    public interface AnalysisPolicy {
        RiskLevel evaluate(DescriptiveStatistics statistics);
    }

    public static class VariabilityPolicy implements AnalysisPolicy {

        private final double moderateThreshold;
        private final double highThreshold;
        private final double criticalThreshold;

        public VariabilityPolicy(
            double moderateThreshold,
            double highThreshold,
            double criticalThreshold
        ) {
            if (
                moderateThreshold < 0 ||
                highThreshold <= moderateThreshold ||
                criticalThreshold <= highThreshold
            ) {
                throw new ValidationException(
                    "Invalid variability policy thresholds."
                );
            }

            this.moderateThreshold = moderateThreshold;
            this.highThreshold = highThreshold;
            this.criticalThreshold = criticalThreshold;
        }

        @Override
        public RiskLevel evaluate(DescriptiveStatistics statistics) {
            Double cv = statistics.coefficientOfVariation();

            if (cv == null) {
                return RiskLevel.CRITICAL;
            }

            if (cv >= criticalThreshold) {
                return RiskLevel.CRITICAL;
            }

            if (cv >= highThreshold) {
                return RiskLevel.HIGH;
            }

            if (cv >= moderateThreshold) {
                return RiskLevel.MODERATE;
            }

            return RiskLevel.LOW;
        }
    }

    public static class StatisticalService {

        private static final Map<Double, Double> NORMAL_CRITICAL_VALUES =
            Map.of(
                0.90, 1.644854,
                0.95, 1.959964,
                0.98, 2.326348,
                0.99, 2.575829
            );

        private static void validate(
            List<Double> data,
            int minimum
        ) {
            if (data == null || data.size() < minimum) {
                throw new InsufficientDataException(
                    "At least " + minimum + " observations are required."
                );
            }

            for (Double value : data) {
                if (value == null || !Double.isFinite(value)) {
                    throw new ValidationException(
                        "Observations must be finite numeric values."
                    );
                }
            }
        }

        public double mean(List<Double> data) {
            validate(data, 1);

            // Incremental mean avoids an unnecessarily large total sum.
            double average = 0;

            for (int i = 0; i < data.size(); i++) {
                average += (data.get(i) - average) / (i + 1);
            }

            return average;
        }

        public double quantile(
            List<Double> data,
            double probability
        ) {
            validate(data, 1);

            if (
                !Double.isFinite(probability) ||
                probability < 0 ||
                probability > 1
            ) {
                throw new ValidationException(
                    "Invalid quantile probability."
                );
            }

            List<Double> sorted = new ArrayList<>(data);
            Collections.sort(sorted);

            double position = (sorted.size() - 1) * probability;

            int lower = (int) Math.floor(position);
            int upper = (int) Math.ceil(position);

            if (lower == upper) {
                return sorted.get(lower);
            }

            double fraction = position - lower;

            return sorted.get(lower) * (1 - fraction)
                + sorted.get(upper) * fraction;
        }

        public double median(List<Double> data) {
            return quantile(data, 0.5);
        }

        public Double mode(List<Double> data) {
            validate(data, 1);

            Map<Double, Integer> frequencies = new HashMap<>();

            for (double value : data) {
                frequencies.merge(value, 1, Integer::sum);
            }

            int maximum = frequencies.values()
                .stream()
                .max(Integer::compareTo)
                .orElseThrow();

            List<Double> modes = frequencies.entrySet()
                .stream()
                .filter(entry -> entry.getValue() == maximum)
                .map(Map.Entry::getKey)
                .sorted()
                .toList();

            return modes.size() == 1 ? modes.get(0) : null;
        }

        public double variance(
            List<Double> data,
            boolean sample
        ) {
            validate(data, sample ? 2 : 1);

            double average = mean(data);

            double sum = data.stream()
                .mapToDouble(value -> Math.pow(value - average, 2))
                .sum();

            return sum / (data.size() - (sample ? 1 : 0));
        }

        public DescriptiveStatistics describe(List<Double> data) {
            validate(data, 1);

            double average = mean(data);
            double populationVariance = variance(data, false);

            Double sampleVariance = data.size() >= 2
                ? variance(data, true)
                : null;

            double populationStd = Math.sqrt(populationVariance);

            Double sampleStd = sampleVariance == null
                ? null
                : Math.sqrt(sampleVariance);

            double q1 = quantile(data, 0.25);
            double q3 = quantile(data, 0.75);

            double minimum = Collections.min(data);
            double maximum = Collections.max(data);

            Double cv = average == 0
                ? null
                : populationStd / Math.abs(average) * 100;

            return new DescriptiveStatistics(
                data.size(),
                average,
                median(data),
                mode(data),
                minimum,
                maximum,
                maximum - minimum,
                populationVariance,
                sampleVariance,
                populationStd,
                sampleStd,
                q1,
                q3,
                q3 - q1,
                cv
            );
        }

        public double covariance(
            List<Double> x,
            List<Double> y,
            boolean sample
        ) {
            validate(x, 2);
            validate(y, 2);

            if (x.size() != y.size()) {
                throw new ValidationException(
                    "Dataset lengths must match."
                );
            }

            double meanX = mean(x);
            double meanY = mean(y);

            double total = 0;

            for (int i = 0; i < x.size(); i++) {
                total += (x.get(i) - meanX) *
                    (y.get(i) - meanY);
            }

            return total / (x.size() - (sample ? 1 : 0));
        }

        public CorrelationResult pearson(
            List<Double> x,
            List<Double> y
        ) {
            validate(x, 2);
            validate(y, 2);

            if (x.size() != y.size()) {
                throw new ValidationException(
                    "Dataset lengths must match."
                );
            }

            double meanX = mean(x);
            double meanY = mean(y);

            double numerator = 0;
            double sumX = 0;
            double sumY = 0;

            for (int i = 0; i < x.size(); i++) {
                double dx = x.get(i) - meanX;
                double dy = y.get(i) - meanY;

                numerator += dx * dy;
                sumX += dx * dx;
                sumY += dy * dy;
            }

            if (sumX == 0 || sumY == 0) {
                throw new ValidationException(
                    "Correlation is undefined for constant variables."
                );
            }

            double coefficient = Math.max(
                -1,
                Math.min(1, numerator / Math.sqrt(sumX * sumY))
            );

            double magnitude = Math.abs(coefficient);

            String strength =
                magnitude < 0.2 ? "negligible" :
                magnitude < 0.4 ? "weak" :
                magnitude < 0.6 ? "moderate" :
                magnitude < 0.8 ? "strong" : "very strong";

            String direction =
                coefficient > 0 ? "positive" :
                coefficient < 0 ? "negative" : "none";

            return new CorrelationResult(
                coefficient,
                covariance(x, y, true),
                strength,
                direction
            );
        }

        private List<Double> ranks(List<Double> data) {
            validate(data, 1);

            record IndexedValue(double value, int index) {}

            List<IndexedValue> sorted = new ArrayList<>();

            for (int i = 0; i < data.size(); i++) {
                sorted.add(new IndexedValue(data.get(i), i));
            }

            sorted.sort(Comparator.comparingDouble(IndexedValue::value));

            List<Double> result = new ArrayList<>(
                Collections.nCopies(data.size(), 0.0)
            );

            int index = 0;

            while (index < sorted.size()) {
                int end = index + 1;

                while (
                    end < sorted.size() &&
                    Double.compare(
                        sorted.get(end).value(),
                        sorted.get(index).value()
                    ) == 0
                ) {
                    end++;
                }

                double averageRank = (index + 1 + end) / 2.0;

                for (int i = index; i < end; i++) {
                    result.set(sorted.get(i).index(), averageRank);
                }

                index = end;
            }

            return result;
        }

        public double spearman(
            List<Double> x,
            List<Double> y
        ) {
            validate(x, 2);
            validate(y, 2);

            if (x.size() != y.size()) {
                throw new ValidationException(
                    "Dataset lengths must match."
                );
            }

            return pearson(ranks(x), ranks(y)).coefficient();
        }

        public ConfidenceInterval confidenceInterval(
            List<Double> data,
            double confidenceLevel
        ) {
            validate(data, 2);

            Double critical =
                NORMAL_CRITICAL_VALUES.get(confidenceLevel);

            if (critical == null) {
                throw new ValidationException(
                    "Unsupported confidence level."
                );
            }

            double estimate = mean(data);

            double standardError =
                Math.sqrt(variance(data, true)) /
                    Math.sqrt(data.size());

            double margin = critical * standardError;

            return new ConfidenceInterval(
                estimate,
                estimate - margin,
                estimate + margin,
                confidenceLevel,
                "Normal approximation using sample deviation"
            );
        }

        public ConfidenceInterval bootstrap(
            List<Double> data,
            double confidenceLevel,
            int repetitions,
            long seed
        ) {
            validate(data, 2);

            if (
                confidenceLevel <= 0 ||
                confidenceLevel >= 1 ||
                repetitions < 100
            ) {
                throw new ValidationException(
                    "Invalid bootstrap configuration."
                );
            }

            Random random = new Random(seed);
            List<Double> estimates = new ArrayList<>(repetitions);

            for (int repetition = 0; repetition < repetitions; repetition++) {
                double sum = 0;

                for (int i = 0; i < data.size(); i++) {
                    sum += data.get(random.nextInt(data.size()));
                }

                estimates.add(sum / data.size());
            }

            double alpha = (1 - confidenceLevel) / 2;

            return new ConfidenceInterval(
                mean(data),
                quantile(estimates, alpha),
                quantile(estimates, 1 - alpha),
                confidenceLevel,
                "Percentile bootstrap with " + repetitions + " resamples"
            );
        }

        public List<Double> detectOutliers(List<Double> data) {
            validate(data, 2);

            double q1 = quantile(data, 0.25);
            double q3 = quantile(data, 0.75);
            double iqr = q3 - q1;

            double lower = q1 - 1.5 * iqr;
            double upper = q3 + 1.5 * iqr;

            return data.stream()
                .filter(value -> value < lower || value > upper)
                .toList();
        }
    }

    public static class DistributionSimulator {

        private final Random random;

        public DistributionSimulator(long seed) {
            random = new Random(seed);
        }

        public List<Double> generate(
            DistributionType type,
            int count,
            double first,
            double second
        ) {
            if (count <= 0 || count > 1_000_000) {
                throw new ValidationException(
                    "Invalid simulation sample size."
                );
            }

            List<Double> result = new ArrayList<>(count);

            for (int i = 0; i < count; i++) {
                double value;

                switch (type) {
                    case NORMAL -> {
                        if (second <= 0) {
                            throw new ValidationException(
                                "Standard deviation must be positive."
                            );
                        }

                        value = first + second * random.nextGaussian();
                    }

                    case UNIFORM -> {
                        if (first >= second) {
                            throw new ValidationException(
                                "Invalid uniform boundaries."
                            );
                        }

                        value = first + random.nextDouble() *
                            (second - first);
                    }

                    case BERNOULLI -> {
                        if (first < 0 || first > 1) {
                            throw new ValidationException(
                                "Invalid Bernoulli probability."
                            );
                        }

                        value = random.nextDouble() < first ? 1 : 0;
                    }

                    case EXPONENTIAL -> {
                        if (first <= 0) {
                            throw new ValidationException(
                                "Rate must be positive."
                            );
                        }

                        value = -Math.log1p(-random.nextDouble()) / first;
                    }

                    default -> throw new ValidationException(
                        "Unsupported distribution."
                    );
                }

                result.add(value);
            }

            return List.copyOf(result);
        }
    }

    public static class AnalysisService {

        private final StatisticalService statisticalService;
        private final AnalysisPolicy policy;

        public AnalysisService(
            StatisticalService statisticalService,
            AnalysisPolicy policy
        ) {
            this.statisticalService =
                Objects.requireNonNull(statisticalService);

            this.policy = Objects.requireNonNull(policy);
        }

        public AnalysisResult execute(AnalysisRequest request) {
            List<Double> data = request.observations();

            StatisticalService.validate(data, 1);

            DescriptiveStatistics statistics =
                statisticalService.describe(data);

            ConfidenceInterval interval = data.size() >= 2
                ? statisticalService.confidenceInterval(
                    data, request.confidenceLevel()
                )
                : null;

            return new AnalysisResult(
                request.datasetName(),
                statistics,
                interval,
                policy.evaluate(statistics),
                data.size() >= request.minimumSampleSize(),
                statisticalService.detectOutliers(data)
            );
        }
    }

    private static void printStatistics(
        DescriptiveStatistics statistics
    ) {
        System.out.println("\nDESCRIPTIVE STATISTICS");
        System.out.println("----------------------");
        System.out.println("Count: " + statistics.count());
        System.out.println("Mean: " + statistics.mean());
        System.out.println("Median: " + statistics.median());
        System.out.println("Mode: " + statistics.mode());
        System.out.println("Minimum: " + statistics.minimum());
        System.out.println("Maximum: " + statistics.maximum());
        System.out.println("Range: " + statistics.range());
        System.out.println(
            "Population variance: " + statistics.populationVariance()
        );
        System.out.println(
            "Sample variance: " + statistics.sampleVariance()
        );
        System.out.println(
            "Population standard deviation: " +
                statistics.populationStdDev()
        );
        System.out.println(
            "Sample standard deviation: " +
                statistics.sampleStdDev()
        );
        System.out.println("Q1: " + statistics.q1());
        System.out.println("Q3: " + statistics.q3());
        System.out.println("IQR: " + statistics.iqr());
        System.out.println(
            "Coefficient of variation: " +
                statistics.coefficientOfVariation()
        );
    }

    private static void runTests(StatisticalService service) {
        List<Double> values = List.of(1.0, 2.0, 3.0, 4.0, 5.0);

        if (service.mean(values) != 3.0) {
            throw new AssertionError("Mean test failed.");
        }

        if (service.median(values) != 3.0) {
            throw new AssertionError("Median test failed.");
        }

        if (service.variance(values, false) != 2.0) {
            throw new AssertionError("Variance test failed.");
        }

        if (
            Math.abs(
                service.pearson(
                    values,
                    List.of(2.0, 4.0, 6.0, 8.0, 10.0)
                ).coefficient() - 1
            ) > 1e-9
        ) {
            throw new AssertionError("Correlation test failed.");
        }

        boolean rejected = false;

        try {
            service.pearson(
                List.of(1.0, 1.0, 1.0),
                List.of(2.0, 3.0, 4.0)
            );
        } catch (ValidationException exception) {
            rejected = true;
        }

        if (!rejected) {
            throw new AssertionError(
                "Constant-variable validation failed."
            );
        }

        System.out.println("\nAll validation tests passed.");
    }

    public static void main(String[] args) {

        StatisticalService service = new StatisticalService();

        List<Double> sales = List.of(
            120.0, 135.0, 142.0, 128.0, 150.0,
            165.0, 138.0, 145.0, 155.0, 132.0,
            148.0, 160.0, 125.0, 152.0, 140.0,
            175.0, 130.0, 145.0, 158.0, 138.0
        );

        List<Double> advertising = List.of(
            10.0, 12.0, 13.0, 11.0, 14.0,
            16.0, 12.0, 13.0, 15.0, 11.0,
            14.0, 16.0, 10.0, 15.0, 13.0,
            18.0, 11.0, 14.0, 16.0, 12.0
        );

        System.out.println("ENTERPRISE STATISTICAL ANALYSIS");
        System.out.println("===============================");

        DescriptiveStatistics statistics = service.describe(sales);

        printStatistics(statistics);

        CorrelationResult correlation =
            service.pearson(advertising, sales);

        System.out.println("\nPEARSON CORRELATION");
        System.out.println(correlation);

        System.out.println(
            "\nSpearman correlation: " +
                service.spearman(advertising, sales)
        );

        System.out.println("\nCONFIDENCE INTERVAL");
        System.out.println(service.confidenceInterval(sales, 0.95));

        System.out.println("\nBOOTSTRAP CONFIDENCE INTERVAL");
        System.out.println(
            service.bootstrap(sales, 0.95, 5000, 42)
        );

        System.out.println("\nOUTLIERS");
        List<Double> extended = new ArrayList<>(sales);
        extended.add(500.0);

        System.out.println(service.detectOutliers(extended));

        DistributionSimulator simulator =
            new DistributionSimulator(42);

        List<Double> simulated = simulator.generate(
            DistributionType.NORMAL,
            1000,
            100,
            15
        );

        System.out.println("\nSIMULATED DISTRIBUTION");
        printStatistics(service.describe(simulated));

        AnalysisPolicy policy =
            new VariabilityPolicy(10, 25, 50);

        AnalysisService analysisService =
            new AnalysisService(service, policy);

        AnalysisRequest request = new AnalysisRequest(
            "Monthly Transaction Analysis",
            sales,
            0.95,
            20
        );

        AnalysisResult result = analysisService.execute(request);

        System.out.println("\nENTERPRISE POLICY EVALUATION");
        System.out.println(result);

        runTests(service);
    }
}
