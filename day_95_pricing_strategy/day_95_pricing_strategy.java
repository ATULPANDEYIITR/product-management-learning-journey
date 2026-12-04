import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.UUID;

public class PricingGovernance {

    enum Strategy {
        COST_PLUS,
        VALUE_BASED,
        COMPETITIVE,
        FREEMIUM,
        SUBSCRIPTION,
        USAGE_BASED
    }

    enum BillingPeriod {
        MONTHLY,
        ANNUAL
    }

    enum ApprovalState {
        DRAFT,
        PENDING,
        APPROVED,
        REJECTED
    }

    static class PricingException extends RuntimeException {
        PricingException(String message) {
            super(message);
        }
    }

    static void requireNonNegative(double value, String field) {
        if (!Double.isFinite(value) || value < 0) {
            throw new PricingException(
                field + " must be finite and nonnegative"
            );
        }
    }

    static double money(double value) {
        requireNonNegative(value, "Calculated price");
        return Math.round((value + 1e-10) * 100.0) / 100.0;
    }

    record Product(
        String id,
        String name,
        double unitCost,
        double perceivedValue,
        List<Double> competitorPrices,
        String currency
    ) {
        Product {
            if (id == null || id.isBlank() ||
                name == null || name.isBlank()) {
                throw new PricingException("Product identity is required");
            }

            requireNonNegative(unitCost, "Unit cost");
            requireNonNegative(perceivedValue, "Perceived value");

            competitorPrices = List.copyOf(
                Objects.requireNonNull(competitorPrices)
            );

            competitorPrices.forEach(price -> {
                if (!Double.isFinite(price) || price <= 0) {
                    throw new PricingException(
                        "Competitor prices must be positive"
                    );
                }
            });

            if (currency == null || !currency.matches("[A-Z]{3}")) {
                throw new PricingException("Invalid currency code");
            }
        }
    }

    record PricingResult(
        String productId,
        Strategy strategy,
        double price,
        String currency,
        Map<String, Double> metrics,
        Instant calculatedAt
    ) {
        PricingResult {
            if (productId == null || productId.isBlank()) {
                throw new PricingException("Product ID is required");
            }

            Objects.requireNonNull(strategy);
            Objects.requireNonNull(currency);
            Objects.requireNonNull(calculatedAt);
            requireNonNegative(price, "Price");

            metrics = Collections.unmodifiableMap(
                new HashMap<>(metrics)
            );
        }
    }

    interface PricingRule {
        PricingResult calculate(Product product, Map<String, Double> inputs);
    }

    static class PricingRules {

        private PricingResult result(
            Product product,
            Strategy strategy,
            double price,
            Map<String, Double> metrics
        ) {
            return new PricingResult(
                product.id(),
                strategy,
                money(price),
                product.currency(),
                metrics,
                Instant.now()
            );
        }

        PricingResult costPlus(
            Product product,
            double markupPercent
        ) {
            requireNonNegative(markupPercent, "Markup");

            double price = product.unitCost() *
                (1 + markupPercent / 100);

            double margin = price > 0
                ? (price - product.unitCost()) / price * 100
                : 0;

            return result(product, Strategy.COST_PLUS, price, Map.of(
                "unit_cost", product.unitCost(),
                "markup_percent", markupPercent,
                "gross_margin_percent", margin
            ));
        }

        PricingResult valueBased(
            Product product,
            double capturePercent
        ) {
            if (!Double.isFinite(capturePercent) ||
                capturePercent < 0 || capturePercent > 100) {
                throw new PricingException("Invalid value capture");
            }

            double price = product.perceivedValue() *
                capturePercent / 100;

            return result(product, Strategy.VALUE_BASED, price, Map.of(
                "perceived_value", product.perceivedValue(),
                "capture_percent", capturePercent,
                "customer_retained_value",
                    product.perceivedValue() - price
            ));
        }

        PricingResult competitive(
            Product product,
            double adjustmentPercent
        ) {
            if (product.competitorPrices().isEmpty()) {
                throw new PricingException(
                    "Competitor data is required"
                );
            }

            if (!Double.isFinite(adjustmentPercent)) {
                throw new PricingException("Invalid adjustment");
            }

            List<Double> prices = new ArrayList<>(
                product.competitorPrices()
            );

            prices.sort(Comparator.naturalOrder());

            int middle = prices.size() / 2;

            double median = prices.size() % 2 == 1
                ? prices.get(middle)
                : (prices.get(middle - 1) + prices.get(middle)) / 2;

            double price = median * (1 + adjustmentPercent / 100);

            return result(product, Strategy.COMPETITIVE, price, Map.of(
                "competitor_median", median,
                "adjustment_percent", adjustmentPercent,
                "competitor_min", prices.get(0),
                "competitor_max", prices.get(prices.size() - 1)
            ));
        }

        PricingResult freemium(
            Product product,
            double premiumPrice,
            int freeLimit,
            int premiumLimit
        ) {
            requireNonNegative(premiumPrice, "Premium price");

            if (premiumPrice == 0 ||
                freeLimit < 0 || premiumLimit <= freeLimit) {
                throw new PricingException(
                    "Invalid freemium configuration"
                );
            }

            return result(product, Strategy.FREEMIUM, premiumPrice, Map.of(
                "free_price", 0.0,
                "free_limit", (double) freeLimit,
                "premium_limit", (double) premiumLimit
            ));
        }

        PricingResult subscription(
            Product product,
            double monthlyPrice,
            BillingPeriod period,
            double annualDiscount
        ) {
            requireNonNegative(monthlyPrice, "Monthly price");

            if (monthlyPrice == 0 ||
                !Double.isFinite(annualDiscount) ||
                annualDiscount < 0 || annualDiscount >= 100) {
                throw new PricingException(
                    "Invalid subscription configuration"
                );
            }

            double price = period == BillingPeriod.ANNUAL
                ? monthlyPrice * 12 * (1 - annualDiscount / 100)
                : monthlyPrice;

            return result(product, Strategy.SUBSCRIPTION, price, Map.of(
                "monthly_equivalent",
                    period == BillingPeriod.ANNUAL ? price / 12 : price,
                "annual_discount",
                    period == BillingPeriod.ANNUAL ? annualDiscount : 0
            ));
        }

        PricingResult usageBased(
            Product product,
            long units,
            double rate,
            long includedUnits,
            double minimumCharge
        ) {
            if (units < 0 || includedUnits < 0) {
                throw new PricingException("Negative usage is invalid");
            }

            requireNonNegative(rate, "Rate");
            requireNonNegative(minimumCharge, "Minimum charge");

            long billable = Math.max(0, units - includedUnits);
            double variableCharge = billable * rate;

            return result(
                product,
                Strategy.USAGE_BASED,
                Math.max(variableCharge, minimumCharge),
                Map.of(
                    "total_units", (double) units,
                    "included_units", (double) includedUnits,
                    "billable_units", (double) billable,
                    "rate", rate,
                    "minimum_charge", minimumCharge
                )
            );
        }
    }

    record Approval(
        String reviewerId,
        boolean eligibleReviewer,
        boolean independentReviewer,
        ApprovalState state,
        String comment,
        Instant decidedAt
    ) {
        Approval {
            if (reviewerId == null || reviewerId.isBlank()) {
                throw new PricingException("Reviewer identity is required");
            }

            Objects.requireNonNull(state);
            comment = comment == null ? "" : comment;
        }
    }

    record ReviewPolicy(
        int requiredApprovals,
        double maximumValueCapture,
        double minimumGrossMargin,
        boolean requireIndependentReviewer
    ) {
        ReviewPolicy {
            if (requiredApprovals < 1 ||
                maximumValueCapture < 0 ||
                maximumValueCapture > 100 ||
                minimumGrossMargin < 0 ||
                minimumGrossMargin > 100) {
                throw new PricingException("Invalid review policy");
            }
        }
    }

    record GovernanceDecision(
        boolean approved,
        List<String> violations,
        int eligibleApprovals
    ) {
        GovernanceDecision {
            violations = List.copyOf(violations);
        }
    }

    static class ApprovalService {

        GovernanceDecision evaluate(
            PricingResult result,
            List<Approval> approvals,
            ReviewPolicy policy
        ) {
            List<String> violations = new ArrayList<>();

            long eligible = approvals.stream()
                .filter(a -> a.eligibleReviewer())
                .filter(a -> a.state() == ApprovalState.APPROVED)
                .filter(a -> a.decidedAt() != null)
                .map(Approval::reviewerId)
                .distinct()
                .count();

            if (eligible < policy.requiredApprovals()) {
                violations.add("Insufficient eligible approvals");
            }

            if (policy.requireIndependentReviewer()) {
                boolean independent = approvals.stream()
                    .anyMatch(a ->
                        a.eligibleReviewer() &&
                        a.independentReviewer() &&
                        a.state() == ApprovalState.APPROVED
                    );

                if (!independent) {
                    violations.add("Independent approval is required");
                }
            }

            if (result.strategy() == Strategy.VALUE_BASED) {
                double capture = result.metrics().get("capture_percent");

                if (capture > policy.maximumValueCapture()) {
                    violations.add("Value capture exceeds policy");
                }
            }

            if (result.strategy() == Strategy.COST_PLUS) {
                double margin =
                    result.metrics().get("gross_margin_percent");

                if (margin < policy.minimumGrossMargin()) {
                    violations.add("Gross margin is below policy minimum");
                }
            }

            return new GovernanceDecision(
                violations.isEmpty(),
                violations,
                (int) eligible
            );
        }
    }

    record DemandResult(
        long customers,
        double revenue,
        double variableExpense,
        double profit,
        Optional<Long> breakEvenCustomers
    ) {}

    static class DemandService {
        DemandResult evaluate(
            long potentialCustomers,
            double conversionRate,
            double price,
            double variableCost,
            double fixedCost
        ) {
            if (potentialCustomers < 0 ||
                !Double.isFinite(conversionRate) ||
                conversionRate < 0 || conversionRate > 1) {
                throw new PricingException("Invalid demand inputs");
            }

            requireNonNegative(price, "Price");
            requireNonNegative(variableCost, "Variable cost");
            requireNonNegative(fixedCost, "Fixed cost");

            long customers = (long) Math.floor(
                potentialCustomers * conversionRate
            );

            double revenue = customers * price;
            double variableExpense = customers * variableCost;
            double contribution = price - variableCost;

            Optional<Long> breakEven = contribution > 0
                ? Optional.of((long) Math.ceil(fixedCost / contribution))
                : Optional.empty();

            return new DemandResult(
                customers,
                money(revenue),
                money(variableExpense),
                money(revenue - variableExpense - fixedCost),
                breakEven
            );
        }
    }

    static class PricingRegistry {
        private final Map<String, PricingResult> records =
            new HashMap<>();

        private String key(String productId, Strategy strategy) {
            return productId + ":" + strategy.name();
        }

        void publish(
            PricingResult result,
            GovernanceDecision decision
        ) {
            if (!decision.approved()) {
                throw new PricingException(
                    "Governance rejected publication: " +
                    String.join(", ", decision.violations())
                );
            }

            records.put(
                key(result.productId(), result.strategy()),
                result
            );
        }

        Optional<PricingResult> find(
            String productId,
            Strategy strategy
        ) {
            return Optional.ofNullable(
                records.get(key(productId, strategy))
            );
        }

        List<PricingResult> list() {
            return List.copyOf(records.values());
        }
    }

    public static void main(String[] args) {
        try {
            Product product = new Product(
                "SAAS-001",
                "Business Intelligence Platform",
                450,
                5000,
                List.of(999.0, 1299.0, 1499.0, 1799.0),
                "INR"
            );

            PricingRules rules = new PricingRules();

            List<PricingResult> candidates = List.of(
                rules.costPlus(product, 50),
                rules.valueBased(product, 25),
                rules.competitive(product, -5),
                rules.freemium(product, 999, 100, 5000),
                rules.subscription(
                    product, 1200, BillingPeriod.ANNUAL, 15
                ),
                rules.usageBased(product, 2500, 0.8, 500, 100)
            );

            ReviewPolicy policy = new ReviewPolicy(
                2,
                50,
                10,
                true
            );

            ApprovalService approvalService = new ApprovalService();
            PricingRegistry registry = new PricingRegistry();

            List<Approval> approvals = List.of(
                new Approval(
                    "finance-reviewer",
                    true,
                    true,
                    ApprovalState.APPROVED,
                    "Financial assessment completed",
                    Instant.now()
                ),
                new Approval(
                    "product-reviewer",
                    true,
                    false,
                    ApprovalState.APPROVED,
                    "Product positioning accepted",
                    Instant.now()
                )
            );

            System.out.println("ENTERPRISE PRICING GOVERNANCE");

            for (PricingResult candidate : candidates) {
                GovernanceDecision decision =
                    approvalService.evaluate(
                        candidate,
                        approvals,
                        policy
                    );

                if (decision.approved()) {
                    registry.publish(candidate, decision);
                    System.out.printf(
                        "%-15s %s %.2f APPROVED%n",
                        candidate.strategy(),
                        candidate.currency(),
                        candidate.price()
                    );
                } else {
                    System.out.println(decision.violations());
                }
            }

            DemandResult demand = new DemandService().evaluate(
                10000,
                0.08,
                1200,
                350,
                250000
            );

            System.out.println("\nDEMAND ANALYSIS");
            System.out.println("Customers: " + demand.customers());
            System.out.println("Revenue: " + demand.revenue());
            System.out.println("Profit: " + demand.profit());
            System.out.println(
                "Break-even customers: " +
                demand.breakEvenCustomers().orElse(-1L)
            );

            System.out.println("\nPUBLISHED PRICES");
            registry.list().forEach(result ->
                System.out.printf(
                    "%s %s %.2f%n",
                    result.productId(),
                    result.strategy(),
                    result.price()
                )
            );

            System.out.println("\nSubscription lookup:");
            registry.find("SAAS-001", Strategy.SUBSCRIPTION)
                .ifPresent(result ->
                    System.out.println(result.price() + " " + result.currency())
                );

        } catch (PricingException exception) {
            System.err.println(
                "Pricing governance failure: " + exception.getMessage()
            );
            System.exitCode = 1;
        }
    }
}
