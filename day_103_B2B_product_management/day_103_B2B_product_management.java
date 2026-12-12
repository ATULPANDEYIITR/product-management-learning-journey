import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Scanner;

/*
 * B2B Product Management
 * Enterprise Deal Readiness and Risk Assessment.
 *
 * Evaluates enterprise buyers, stakeholders,
 * procurement, sales cycles and contract readiness.
 */

public class EnterpriseDealManager {

    private static final Map<String, Integer> VALID_STAGES = Map.of(
        "discovery", 0,
        "evaluation", 0,
        "proposal", 15,
        "negotiation", 15,
        "closed-won", 15,
        "closed-lost", 0
    );

    record Deal(
        String account,
        String stage,
        BigDecimal contractValue,
        int salesCycleDays,
        boolean economicBuyer,
        boolean champion,
        boolean procurementComplete,
        boolean legalApproved
    ) {}

    record Assessment(
        int score,
        String risk,
        boolean contractReady,
        List<String> recommendations
    ) {}

    private static boolean parseBoolean(String value) {
        return switch (value.trim().toLowerCase()) {
            case "yes", "true", "1" -> true;
            case "no", "false", "0" -> false;
            default -> throw new IllegalArgumentException(
                "Boolean values must be yes or no."
            );
        };
    }

    private static Deal validate(
        String account,
        String stage,
        String contractValue,
        String salesCycleDays,
        String buyer,
        String champion,
        String procurement,
        String legal
    ) {
        account = account.trim();
        stage = stage.trim().toLowerCase();

        if (account.isEmpty() || account.length() > 150) {
            throw new IllegalArgumentException(
                "Account must contain 1-150 characters."
            );
        }

        if (!VALID_STAGES.containsKey(stage)) {
            throw new IllegalArgumentException(
                "Invalid sales pipeline stage."
            );
        }

        BigDecimal value;

        try {
            value = new BigDecimal(contractValue.trim());
        } catch (NumberFormatException error) {
            throw new IllegalArgumentException(
                "Contract value must be numeric."
            );
        }

        if (value.signum() <= 0) {
            throw new IllegalArgumentException(
                "Contract value must be positive."
            );
        }

        int days;

        try {
            days = Integer.parseInt(salesCycleDays.trim());
        } catch (NumberFormatException error) {
            throw new IllegalArgumentException(
                "Sales cycle must be an integer."
            );
        }

        if (days < 1 || days > 730) {
            throw new IllegalArgumentException(
                "Sales cycle must be between 1 and 730 days."
            );
        }

        return new Deal(
            account,
            stage,
            value,
            days,
            parseBoolean(buyer),
            parseBoolean(champion),
            parseBoolean(procurement),
            parseBoolean(legal)
        );
    }

    private static Assessment assessDeal(Deal deal) {

        boolean contractReady =
            deal.economicBuyer()
            && deal.procurementComplete()
            && deal.legalApproved();

        List<String> recommendations = new ArrayList<>();

        if (deal.stage().equals("closed-lost")) {
            recommendations.add(
                "Review opportunity loss reasons."
            );

            return new Assessment(
                0,
                "Closed Lost",
                false,
                recommendations
            );
        }

        int score =
            (deal.economicBuyer() ? 25 : 0)
            + (deal.champion() ? 20 : 0)
            + (deal.procurementComplete() ? 20 : 0)
            + (deal.legalApproved() ? 20 : 0)
            + VALID_STAGES.get(deal.stage());

        String risk;

        if (score >= 75) {
            risk = "Low";
        } else if (score >= 50) {
            risk = "Medium";
        } else {
            risk = "High";
        }

        if (!deal.economicBuyer()) {
            recommendations.add(
                "Identify and engage the economic buyer."
            );
        }

        if (!deal.champion()) {
            recommendations.add(
                "Develop an internal enterprise champion."
            );
        }

        if (!deal.procurementComplete()) {
            recommendations.add(
                "Complete enterprise procurement requirements."
            );
        }

        if (!deal.legalApproved()) {
            recommendations.add(
                "Obtain legal and contract approval."
            );
        }

        if (deal.stage().equals("discovery")
            || deal.stage().equals("evaluation")) {
            recommendations.add(
                "Advance technical and business evaluation."
            );
        }

        if (deal.salesCycleDays() >= 180) {
            recommendations.add(
                "Investigate extended sales cycle and blockers."
            );
        }

        if (recommendations.isEmpty()) {
            recommendations.add(
                "Maintain stakeholder alignment and prepare contract execution."
            );
        }

        return new Assessment(
            score,
            risk,
            contractReady,
            recommendations
        );
    }

    private static String escapeJson(String value) {
        return value
            .replace("\\", "\\\\")
            .replace("\"", "\\\"")
            .replace("\n", "\\n")
            .replace("\r", "\\r")
            .replace("\t", "\\t");
    }

    private static void printJSON(Deal deal, Assessment result) {
        System.out.println("{");
        System.out.println(
            "  \"account\": \"" + escapeJson(deal.account()) + "\","
        );
        System.out.println(
            "  \"stage\": \"" + deal.stage() + "\","
        );
        System.out.println(
            "  \"contract_value\": " + deal.contractValue().toPlainString() + ","
        );
        System.out.println(
            "  \"sales_cycle_days\": " + deal.salesCycleDays() + ","
        );
        System.out.println(
            "  \"readiness_score\": " + result.score() + ","
        );
        System.out.println(
            "  \"risk\": \"" + result.risk() + "\","
        );
        System.out.println(
            "  \"contract_ready\": " + result.contractReady() + ","
        );
        System.out.println("  \"recommendations\": [");

        for (int i = 0; i < result.recommendations().size(); i++) {
            String recommendation = result.recommendations().get(i);

            System.out.print(
                "    \"" + escapeJson(recommendation) + "\""
            );

            if (i < result.recommendations().size() - 1) {
                System.out.print(",");
            }

            System.out.println();
        }

        System.out.println("  ]");
        System.out.println("}");
    }

    public static void main(String[] args) {
        try (Scanner scanner = new Scanner(System.in)) {

            System.out.print("Account: ");
            String account = scanner.nextLine();

            System.out.print("Stage: ");
            String stage = scanner.nextLine();

            System.out.print("Contract value: ");
            String value = scanner.nextLine();

            System.out.print("Sales cycle days: ");
            String days = scanner.nextLine();

            System.out.print("Economic buyer identified (yes/no): ");
            String buyer = scanner.nextLine();

            System.out.print("Internal champion identified (yes/no): ");
            String champion = scanner.nextLine();

            System.out.print("Procurement complete (yes/no): ");
            String procurement = scanner.nextLine();

            System.out.print("Legal approved (yes/no): ");
            String legal = scanner.nextLine();

            Deal deal = validate(
                account,
                stage,
                value,
                days,
                buyer,
                champion,
                procurement,
                legal
            );

            Assessment result = assessDeal(deal);

            printJSON(deal, result);

        } catch (IllegalArgumentException error) {
            System.err.println(
                "{\"error\":\"" + escapeJson(error.getMessage()) + "\"}"
            );

            System.exit(1);
        }
    }
}
