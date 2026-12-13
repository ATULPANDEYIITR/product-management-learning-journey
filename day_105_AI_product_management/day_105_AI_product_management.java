import java.util.ArrayList;
import java.util.List;
import java.util.Scanner;

/**
 * AI Product Management: ML Product Readiness Assessment.
 *
 * Evaluates:
 * - Data requirements and quality
 * - Model evaluation and baseline comparison
 * - Model limitations and drift
 * - Latency and fairness
 * - Privacy, monitoring, and rollback readiness
 *
 * Java 17 implementation using immutable records.
 */
public class AIProductReadiness {

    record AssessmentInput(
        long dataRows,
        double missingRate,
        double labelCoverage,
        double baselineAuc,
        double candidateAuc,
        double driftScore,
        double latencyMs,
        double fairnessGap,
        boolean monitoringEnabled,
        boolean privacyApproved,
        boolean rollbackEnabled
    ) {}

    record Check(
        String name,
        boolean passed,
        String recommendation
    ) {}

    record AssessmentResult(
        List<Check> checks,
        int score,
        String decision
    ) {}

    private static boolean parseBoolean(String value) {
        return switch (value.trim().toLowerCase()) {
            case "true", "1", "yes" -> true;
            case "false", "0", "no" -> false;
            default -> throw new IllegalArgumentException(
                "Invalid boolean value: " + value
            );
        };
    }

    private static double parseDouble(
        String value,
        String field
    ) {
        try {
            double number = Double.parseDouble(value.trim());

            if (!Double.isFinite(number)) {
                throw new IllegalArgumentException(
                    field + " must be finite."
                );
            }

            return number;
        } catch (NumberFormatException exception) {
            throw new IllegalArgumentException(
                "Invalid numeric field: " + field
            );
        }
    }

    private static AssessmentInput parseInput(String line) {
        String[] values = line.split(",", -1);

        if (values.length != 11) {
            throw new IllegalArgumentException(
                "Exactly 11 comma-separated values are required."
            );
        }

        double rowsValue = parseDouble(values[0], "dataRows");

        if (rowsValue < 0 ||
            rowsValue > 9007199254740991.0 ||
            rowsValue != Math.floor(rowsValue)) {
            throw new IllegalArgumentException(
                "Data rows must be a non-negative integer."
            );
        }

        return new AssessmentInput(
            (long) rowsValue,
            parseDouble(values[1], "missingRate"),
            parseDouble(values[2], "labelCoverage"),
            parseDouble(values[3], "baselineAuc"),
            parseDouble(values[4], "candidateAuc"),
            parseDouble(values[5], "driftScore"),
            parseDouble(values[6], "latencyMs"),
            parseDouble(values[7], "fairnessGap"),
            parseBoolean(values[8]),
            parseBoolean(values[9]),
            parseBoolean(values[10])
        );
    }

    private static void validate(AssessmentInput input) {
        double[] boundedValues = {
            input.missingRate(),
            input.labelCoverage(),
            input.baselineAuc(),
            input.candidateAuc(),
            input.driftScore(),
            input.fairnessGap()
        };

        for (double value : boundedValues) {
            if (value < 0 || value > 1) {
                throw new IllegalArgumentException(
                    "Rates and scores must be between 0 and 1."
                );
            }
        }

        if (input.dataRows() < 0) {
            throw new IllegalArgumentException(
                "Data rows cannot be negative."
            );
        }

        if (input.latencyMs() < 0) {
            throw new IllegalArgumentException(
                "Latency cannot be negative."
            );
        }
    }

    private static AssessmentResult assess(
        AssessmentInput input
    ) {
        validate(input);

        List<Check> checks = new ArrayList<>();

        checks.add(new Check(
            "Data volume",
            input.dataRows() >= 1000,
            "Collect at least 1,000 representative records."
        ));

        checks.add(new Check(
            "Data completeness",
            input.missingRate() <= 0.10,
            "Reduce missing data to 10% or less."
        ));

        checks.add(new Check(
            "Label coverage",
            input.labelCoverage() >= 0.80,
            "Improve labeled-data coverage to at least 80%."
        ));

        checks.add(new Check(
            "Model performance",
            input.candidateAuc() >= 0.75,
            "Improve candidate model AUC to at least 0.75."
        ));

        checks.add(new Check(
            "Baseline comparison",
            input.candidateAuc() >= input.baselineAuc(),
            "Investigate candidate performance against baseline."
        ));

        checks.add(new Check(
            "Data drift",
            input.driftScore() <= 0.15,
            "Investigate and mitigate data drift."
        ));

        checks.add(new Check(
            "Inference latency",
            input.latencyMs() <= 500,
            "Optimize inference latency to 500 ms or less."
        ));

        checks.add(new Check(
            "Fairness",
            input.fairnessGap() <= 0.10,
            "Investigate subgroup performance disparities."
        ));

        checks.add(new Check(
            "Monitoring",
            input.monitoringEnabled(),
            "Implement production monitoring."
        ));

        checks.add(new Check(
            "Privacy approval",
            input.privacyApproved(),
            "Complete privacy and data protection review."
        ));

        checks.add(new Check(
            "Rollback readiness",
            input.rollbackEnabled(),
            "Implement and test model rollback procedures."
        ));

        int score = (int) checks.stream()
            .filter(Check::passed)
            .count();

        boolean criticalReady =
            input.candidateAuc() >= 0.75 &&
            input.monitoringEnabled() &&
            input.privacyApproved() &&
            input.rollbackEnabled();

        String decision;

        if (score >= 9 && criticalReady) {
            decision = "READY_FOR_CONTROLLED_RELEASE";
        } else if (score >= 6) {
            decision = "CONDITIONAL_RELEASE";
        } else {
            decision = "NOT_READY";
        }

        return new AssessmentResult(
            List.copyOf(checks),
            score,
            decision
        );
    }

    private static void display(AssessmentResult result) {
        System.out.println(
            "\nAI PRODUCT MANAGEMENT ASSESSMENT"
        );

        System.out.println("=".repeat(45));

        for (Check check : result.checks()) {
            System.out.printf(
                "[%s] %s%n",
                check.passed() ? "PASS" : "FAIL",
                check.name()
            );
        }

        System.out.printf(
            "%nReadiness score: %d/11%n",
            result.score()
        );

        System.out.println(
            "Decision: " + result.decision()
        );

        System.out.println("\nRECOMMENDED ACTIONS");

        int index = 1;

        for (Check check : result.checks()) {
            if (!check.passed()) {
                System.out.printf(
                    "%d. %s%n",
                    index++,
                    check.recommendation()
                );
            }
        }

        if (index == 1) {
            System.out.println(
                "All assessment checks passed."
            );
        }
    }

    public static void main(String[] args) {
        System.out.println(
            "AI PRODUCT MANAGEMENT - ML READINESS ASSESSMENT"
        );

        System.out.println(
            "Enter: rows,missing,label,baseline_auc,candidate_auc,"
            + "drift,latency,fairness,monitoring,privacy,rollback"
        );

        try (Scanner scanner = new Scanner(System.in)) {
            if (!scanner.hasNextLine()) {
                throw new IllegalArgumentException(
                    "Input cannot be empty."
                );
            }

            String line = scanner.nextLine();

            if (line.isBlank()) {
                throw new IllegalArgumentException(
                    "Input cannot be empty."
                );
            }

            AssessmentInput input = parseInput(line);

            AssessmentResult result = assess(input);

            display(result);

        } catch (IllegalArgumentException exception) {
            System.err.println(
                "Input error: " + exception.getMessage()
            );

            System.exit(1);
        }
    }
}
