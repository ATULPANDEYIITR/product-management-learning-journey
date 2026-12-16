import java.util.ArrayList;
import java.util.List;
import java.util.Scanner;

/*
 * Responsible AI Product Management
 * Six-dimensional AI product release assessment.
 */

public class ResponsibleAIAssessor {

    private static final double THRESHOLD = 70.0;
    private static final double BLOCK_THRESHOLD = 50.0;
    private static final double APPROVAL_THRESHOLD = 80.0;

    private static final String[] DIMENSIONS = {
        "Bias",
        "Fairness",
        "Explainability",
        "Privacy",
        "Safety",
        "Governance"
    };

    private final double[] scores = new double[6];
    private final boolean[] evidence = new boolean[6];

    private final List<String> missingEvidence = new ArrayList<>();
    private final List<String> weakDimensions = new ArrayList<>();
    private final List<String> criticalDimensions = new ArrayList<>();

    private double averageScore;
    private String decision;

    public void input(Scanner scanner) {
        System.out.println("Responsible AI Product Assessment");
        System.out.println("Enter scores between 0 and 100.");

        for (int i = 0; i < DIMENSIONS.length; i++) {
            System.out.print("\n" + DIMENSIONS[i] + " score: ");

            if (!scanner.hasNextDouble()) {
                throw new IllegalArgumentException("Invalid score.");
            }

            double score = scanner.nextDouble();

            if (!Double.isFinite(score) || score < 0 || score > 100) {
                throw new IllegalArgumentException(
                    "Score must be between 0 and 100."
                );
            }

            scores[i] = score;

            System.out.print(
                DIMENSIONS[i] +
                " evidence available? (yes/no): "
            );

            if (!scanner.hasNext()) {
                throw new IllegalArgumentException(
                    "Missing evidence response."
                );
            }

            String response = scanner.next().toLowerCase();

            if (response.equals("yes")) {
                evidence[i] = true;
            } else if (response.equals("no")) {
                evidence[i] = false;
            } else {
                throw new IllegalArgumentException(
                    "Evidence must be yes or no."
                );
            }
        }
    }

    public void evaluate() {
        double total = 0.0;

        for (int i = 0; i < DIMENSIONS.length; i++) {
            total += scores[i];

            if (!evidence[i]) {
                missingEvidence.add(DIMENSIONS[i]);
            }

            if (scores[i] < THRESHOLD) {
                weakDimensions.add(DIMENSIONS[i]);
            }

            if (scores[i] < BLOCK_THRESHOLD) {
                criticalDimensions.add(DIMENSIONS[i]);
            }
        }

        averageScore = total / DIMENSIONS.length;

        if (!missingEvidence.isEmpty() ||
            !criticalDimensions.isEmpty()) {

            decision = "BLOCK";

        } else if (
            averageScore >= APPROVAL_THRESHOLD &&
            weakDimensions.isEmpty()
        ) {

            decision = "APPROVE";

        } else {

            decision = "CONDITIONAL APPROVAL";
        }
    }

    private void printList(String label, List<String> values) {
        System.out.println(
            label + ": " +
            (values.isEmpty() ? "None" : String.join(", ", values))
        );
    }

    public void displayReport() {
        System.out.println("\n" + "=".repeat(60));
        System.out.println("RESPONSIBLE AI PRODUCT ASSESSMENT");
        System.out.println("=".repeat(60));

        for (int i = 0; i < DIMENSIONS.length; i++) {
            System.out.printf(
                "%-20s Score: %6.2f Evidence: %s%n",
                DIMENSIONS[i],
                scores[i],
                evidence[i] ? "AVAILABLE" : "MISSING"
            );
        }

        System.out.println("-".repeat(60));

        System.out.printf(
            "Overall Score: %.2f/100%n",
            averageScore
        );

        System.out.println("Release Decision: " + decision);

        printList("Missing Evidence", missingEvidence);
        printList("Weak Dimensions", weakDimensions);
        printList("Critical Dimensions", criticalDimensions);

        System.out.println("=".repeat(60));
    }

    public static void main(String[] args) {
        try (Scanner scanner = new Scanner(System.in)) {
            ResponsibleAIAssessor assessor =
                new ResponsibleAIAssessor();

            assessor.input(scanner);
            assessor.evaluate();
            assessor.displayReport();

        } catch (IllegalArgumentException error) {
            System.err.println(
                "Assessment error: " + error.getMessage()
            );

            System.exit(1);
        }
    }
}
