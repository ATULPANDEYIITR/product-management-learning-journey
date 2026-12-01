import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.stream.Collectors;

/*
 * Go-To-Market Strategy Management System
 *
 * Java 17
 *
 * Enterprise scenario:
 * Commercial launch of a cybersecurity SaaS platform
 * targeting Indian mid-market organizations.
 *
 * Architecture:
 * - Immutable domain records
 * - Market intelligence service
 * - ICP qualification service
 * - Positioning and messaging service
 * - Pricing policy service
 * - Campaign allocation service
 * - Launch workflow service
 * - KPI analytics service
 * - Central strategy orchestration
 */

public class GTMStrategy {

    enum SegmentType {
        STARTUP,
        MID_MARKET,
        ENTERPRISE,
        GOVERNMENT
    }

    enum ChannelType {
        CONTENT,
        SEARCH,
        LINKEDIN,
        PARTNERSHIP,
        DIRECT_SALES,
        WEBINAR
    }

    enum TaskState {
        PLANNED,
        IN_PROGRESS,
        COMPLETED,
        BLOCKED
    }

    static class StrategyException extends RuntimeException {
        public StrategyException(String message) {
            super(message);
        }
    }

    static void requireText(String value, String field) {
        if (value == null || value.isBlank()) {
            throw new StrategyException(
                field + " cannot be empty."
            );
        }
    }

    static void requireNonNegative(double value, String field) {
        if (!Double.isFinite(value) || value < 0) {
            throw new StrategyException(
                field + " must be non-negative."
            );
        }
    }

    static void requireRange(
        double value,
        double minimum,
        double maximum,
        String field
    ) {
        if (
            !Double.isFinite(value) ||
            value < minimum ||
            value > maximum
        ) {
            throw new StrategyException(
                field + " is outside the permitted range."
            );
        }
    }

    record MarketSegment(
        String name,
        SegmentType type,
        long customerCount,
        double annualContractValue,
        int painIntensity,
        int purchaseReadiness,
        int competition,
        int accessibility
    ) {
        public MarketSegment {
            requireText(name, "Segment name");
            Objects.requireNonNull(type);

            if (customerCount < 0) {
                throw new StrategyException(
                    "Customer count cannot be negative."
                );
            }

            requireNonNegative(
                annualContractValue,
                "Annual contract value"
            );

            for (int score : List.of(
                painIntensity,
                purchaseReadiness,
                competition,
                accessibility
            )) {
                if (score < 1 || score > 10) {
                    throw new StrategyException(
                        "Segment scores must be between 1 and 10."
                    );
                }
            }
        }

        public double marketValue() {
            return customerCount * annualContractValue;
        }

        public double attractiveness() {
            return
                painIntensity * 0.30 +
                purchaseReadiness * 0.25 +
                accessibility * 0.25 +
                (11 - competition) * 0.20;
        }
    }

    record CustomerAccount(
        String name,
        String industry,
        int employees,
        double annualRevenue,
        boolean securityTeam
    ) {
        public CustomerAccount {
            requireText(name, "Account name");
            requireText(industry, "Industry");

            if (employees < 0) {
                throw new StrategyException(
                    "Employee count cannot be negative."
                );
            }

            requireNonNegative(annualRevenue, "Revenue");
        }
    }

    record ICPPolicy(
        String industry,
        int minimumEmployees,
        int maximumEmployees,
        double minimumRevenue,
        boolean requiresSecurityTeam
    ) {
        public ICPPolicy {
            requireText(industry, "Industry");

            if (
                minimumEmployees < 0 ||
                maximumEmployees < minimumEmployees
            ) {
                throw new StrategyException(
                    "Invalid employee range."
                );
            }

            requireNonNegative(minimumRevenue, "Minimum revenue");
        }
    }

    static class ICPService {
        private final ICPPolicy policy;

        ICPService(ICPPolicy policy) {
            this.policy = Objects.requireNonNull(policy);
        }

        boolean qualifies(CustomerAccount account) {
            return
                account.industry().equalsIgnoreCase(
                    policy.industry()
                ) &&
                account.employees() >= policy.minimumEmployees() &&
                account.employees() <= policy.maximumEmployees() &&
                account.annualRevenue() >= policy.minimumRevenue() &&
                (
                    !policy.requiresSecurityTeam() ||
                    account.securityTeam()
                );
        }
    }

    record Positioning(
        String category,
        String audience,
        String problem,
        String solution,
        String differentiation,
        List<String> evidence
    ) {
        public Positioning {
            requireText(category, "Category");
            requireText(audience, "Audience");
            requireText(problem, "Problem");
            requireText(solution, "Solution");
            requireText(differentiation, "Differentiation");

            evidence = List.copyOf(evidence);

            if (evidence.isEmpty()) {
                throw new StrategyException(
                    "Positioning evidence is required."
                );
            }
        }

        String statement() {
            return "For " + audience + ", " + category +
                " addresses " + problem +
                ". Unlike conventional alternatives, the solution " +
                differentiation +
                ". It provides " + solution + ".";
        }
    }

    record MarketingMessage(
        String audience,
        String headline,
        String valueProposition,
        String proofPoint,
        String callToAction
    ) {
        public MarketingMessage {
            requireText(audience, "Audience");
            requireText(headline, "Headline");
            requireText(valueProposition, "Value proposition");
            requireText(proofPoint, "Proof point");
            requireText(callToAction, "Call to action");
        }
    }

    record PricingTier(
        String name,
        double monthlyPrice,
        double annualDiscount,
        double onboardingFee,
        double monthlyServiceCost,
        double minimumGrossMargin
    ) {
        public PricingTier {
            requireText(name, "Tier name");

            requireRange(
                monthlyPrice, 0.01, Double.MAX_VALUE, "Price"
            );

            requireRange(
                annualDiscount, 0, 0.99, "Annual discount"
            );

            requireNonNegative(onboardingFee, "Onboarding fee");

            requireNonNegative(
                monthlyServiceCost,
                "Monthly service cost"
            );

            requireRange(
                minimumGrossMargin, 0, 1, "Minimum margin"
            );

            if (monthlyServiceCost > monthlyPrice) {
                throw new StrategyException(
                    "Service cost exceeds monthly price."
                );
            }
        }

        double annualContractValue() {
            return monthlyPrice * 12 * (1 - annualDiscount)
                + onboardingFee;
        }

        double grossMargin() {
            return (
                monthlyPrice - monthlyServiceCost
            ) / monthlyPrice;
        }

        boolean meetsMarginRequirement() {
            return grossMargin() >= minimumGrossMargin;
        }
    }

    record Campaign(
        ChannelType channel,
        double budget,
        long leads,
        double conversionRate,
        double annualRevenuePerCustomer
    ) {
        public Campaign {
            Objects.requireNonNull(channel);

            requireNonNegative(budget, "Budget");
            requireNonNegative(leads, "Leads");

            requireRange(
                conversionRate, 0, 1, "Conversion rate"
            );

            requireNonNegative(
                annualRevenuePerCustomer,
                "Revenue per customer"
            );
        }

        double expectedCustomers() {
            return leads * conversionRate;
        }

        double acquisitionCost() {
            return expectedCustomers() == 0
                ? Double.POSITIVE_INFINITY
                : budget / expectedCustomers();
        }

        double expectedRevenue() {
            return expectedCustomers() *
                annualRevenuePerCustomer;
        }

        double ROI() {
            if (budget == 0) {
                return expectedRevenue() > 0
                    ? Double.POSITIVE_INFINITY
                    : 0;
            }

            return (expectedRevenue() - budget) / budget;
        }
    }

    record LaunchTask(
        String id,
        String title,
        String owner,
        LocalDate dueDate,
        String dependency
    ) {
        public LaunchTask {
            requireText(id, "Task ID");
            requireText(title, "Task title");
            requireText(owner, "Task owner");
            Objects.requireNonNull(dueDate);
        }
    }

    static class LaunchService {
        private final Map<String, LaunchTask> tasks =
            new HashMap<>();

        private final Map<String, TaskState> states =
            new HashMap<>();

        void addTask(LaunchTask task) {
            if (tasks.containsKey(task.id())) {
                throw new StrategyException(
                    "Duplicate task: " + task.id()
                );
            }

            tasks.put(task.id(), task);
            states.put(task.id(), TaskState.PLANNED);
        }

        void validateDependencies() {
            for (LaunchTask task : tasks.values()) {
                if (
                    task.dependency() != null &&
                    !tasks.containsKey(task.dependency())
                ) {
                    throw new StrategyException(
                        "Unknown dependency: " + task.dependency()
                    );
                }
            }

            Set<String> visiting = new HashSet<>();
            Set<String> visited = new HashSet<>();

            for (String id : tasks.keySet()) {
                detectCycle(id, visiting, visited);
            }
        }

        private void detectCycle(
            String id,
            Set<String> visiting,
            Set<String> visited
        ) {
            if (visiting.contains(id)) {
                throw new StrategyException(
                    "Circular task dependency detected."
                );
            }

            if (visited.contains(id)) {
                return;
            }

            visiting.add(id);

            LaunchTask task = tasks.get(id);

            if (task.dependency() != null) {
                detectCycle(
                    task.dependency(),
                    visiting,
                    visited
                );
            }

            visiting.remove(id);
            visited.add(id);
        }

        void transition(String id, TaskState next) {
            LaunchTask task = tasks.get(id);

            if (task == null) {
                throw new StrategyException(
                    "Unknown task: " + id
                );
            }

            Objects.requireNonNull(next);

            if (next == TaskState.COMPLETED) {
                if (task.dependency() != null) {
                    TaskState dependencyState =
                        states.get(task.dependency());

                    if (dependencyState != TaskState.COMPLETED) {
                        throw new StrategyException(
                            "Task dependency is incomplete."
                        );
                    }
                }
            }

            TaskState current = states.get(id);

            if (current == TaskState.COMPLETED &&
                next != TaskState.COMPLETED) {
                throw new StrategyException(
                    "Completed tasks cannot be reopened."
                );
            }

            states.put(id, next);
        }

        double completionRate() {
            if (states.isEmpty()) return 0;

            long completed = states.values()
                .stream()
                .filter(s -> s == TaskState.COMPLETED)
                .count();

            return (double) completed / states.size();
        }

        List<LaunchTask> overdue(LocalDate referenceDate) {
            return tasks.values().stream()
                .filter(task ->
                    task.dueDate().isBefore(referenceDate) &&
                    states.get(task.id()) != TaskState.COMPLETED
                )
                .toList();
        }

        void printReport() {
            tasks.values().stream()
                .sorted(Comparator.comparing(LaunchTask::dueDate))
                .forEach(task ->
                    System.out.printf(
                        "%s | %s | %s%n",
                        task.id(),
                        task.title(),
                        states.get(task.id())
                    )
                );
        }
    }

    record FunnelMetrics(
        long impressions,
        long visitors,
        long leads,
        long qualifiedLeads,
        long opportunities,
        long customers,
        double revenue,
        double marketingSpend
    ) {
        public FunnelMetrics {
            List<Long> values = List.of(
                impressions,
                visitors,
                leads,
                qualifiedLeads,
                opportunities,
                customers
            );

            if (values.stream().anyMatch(value -> value < 0)) {
                throw new StrategyException(
                    "Funnel counts cannot be negative."
                );
            }

            if (
                visitors > impressions ||
                leads > visitors ||
                qualifiedLeads > leads ||
                opportunities > qualifiedLeads ||
                customers > opportunities
            ) {
                throw new StrategyException(
                    "Invalid funnel progression."
                );
            }

            requireNonNegative(revenue, "Revenue");
            requireNonNegative(marketingSpend, "Marketing spend");
        }

        private static double rate(long a, long b) {
            return b == 0 ? 0 : (double) a / b;
        }

        Map<String, Double> report() {
            Map<String, Double> result = new java.util.LinkedHashMap<>();

            result.put(
                "impression_to_visitor",
                rate(visitors, impressions)
            );

            result.put(
                "visitor_to_lead",
                rate(leads, visitors)
            );

            result.put(
                "lead_qualification",
                rate(qualifiedLeads, leads)
            );

            result.put(
                "opportunity_conversion",
                rate(opportunities, qualifiedLeads)
            );

            result.put(
                "customer_conversion",
                rate(customers, opportunities)
            );

            result.put(
                "customer_acquisition_cost",
                customers == 0 ? 0 : marketingSpend / customers
            );

            result.put("revenue", revenue);
            result.put("marketing_spend", marketingSpend);

            return Map.copyOf(result);
        }
    }

    static class MarketIntelligenceService {
        List<MarketSegment> rank(
            List<MarketSegment> segments
        ) {
            return segments.stream()
                .sorted(
                    Comparator.comparingDouble(
                        MarketSegment::attractiveness
                    ).reversed()
                )
                .toList();
        }

        double calculateMarketSize(
            List<MarketSegment> segments
        ) {
            return segments.stream()
                .mapToDouble(MarketSegment::marketValue)
                .sum();
        }
    }

    static class CampaignService {
        private final double totalBudget;
        private final List<Campaign> campaigns =
            new ArrayList<>();

        CampaignService(double totalBudget) {
            requireRange(
                totalBudget, 0.01, Double.MAX_VALUE, "Budget"
            );
            this.totalBudget = totalBudget;
        }

        void addCampaign(Campaign campaign) {
            campaigns.add(campaign);

            double allocated = campaigns.stream()
                .mapToDouble(Campaign::budget)
                .sum();

            if (allocated > totalBudget) {
                campaigns.remove(campaign);

                throw new StrategyException(
                    "Campaign allocation exceeds total budget."
                );
            }
        }

        List<Campaign> getCampaigns() {
            return List.copyOf(campaigns);
        }

        double allocatedBudget() {
            return campaigns.stream()
                .mapToDouble(Campaign::budget)
                .sum();
        }

        void printReport() {
            for (Campaign campaign : campaigns) {
                System.out.printf(
                    "%s | Budget INR %.2f | Customers %.2f | " +
                    "CAC INR %.2f | Revenue INR %.2f | ROI %.2f%%%n",
                    campaign.channel(),
                    campaign.budget(),
                    campaign.expectedCustomers(),
                    campaign.acquisitionCost(),
                    campaign.expectedRevenue(),
                    campaign.ROI() * 100
                );
            }
        }
    }

    static class PricingService {
        List<PricingTier> validateTiers(
            List<PricingTier> tiers
        ) {
            for (PricingTier tier : tiers) {
                if (!tier.meetsMarginRequirement()) {
                    throw new StrategyException(
                        "Gross margin requirement failed: " +
                        tier.name()
                    );
                }
            }

            return List.copyOf(tiers);
        }
    }

    static class GTMApplication {
        private final List<MarketSegment> segments =
            new ArrayList<>();

        private final List<PricingTier> pricing =
            new ArrayList<>();

        private final MarketIntelligenceService marketService =
            new MarketIntelligenceService();

        private final CampaignService campaignService =
            new CampaignService(2_000_000);

        private final LaunchService launchService =
            new LaunchService();

        private final PricingService pricingService =
            new PricingService();

        void initialize() {
            segments.addAll(List.of(
                new MarketSegment(
                    "Indian Mid-Market Technology",
                    SegmentType.MID_MARKET,
                    12000,
                    450000,
                    9, 8, 6, 9
                ),
                new MarketSegment(
                    "Large Enterprises",
                    SegmentType.ENTERPRISE,
                    2500,
                    1800000,
                    9, 7, 8, 6
                ),
                new MarketSegment(
                    "Technology Startups",
                    SegmentType.STARTUP,
                    18000,
                    150000,
                    7, 7, 7, 9
                ),
                new MarketSegment(
                    "Government Organizations",
                    SegmentType.GOVERNMENT,
                    1500,
                    2500000,
                    9, 5, 8, 4
                )
            ));

            campaignService.addCampaign(new Campaign(
                ChannelType.LINKEDIN,
                400000,
                800,
                0.025,
                450000
            ));

            campaignService.addCampaign(new Campaign(
                ChannelType.CONTENT,
                250000,
                500,
                0.03,
                450000
            ));

            campaignService.addCampaign(new Campaign(
                ChannelType.PARTNERSHIP,
                450000,
                300,
                0.08,
                450000
            ));

            campaignService.addCampaign(new Campaign(
                ChannelType.DIRECT_SALES,
                500000,
                200,
                0.12,
                450000
            ));

            campaignService.addCampaign(new Campaign(
                ChannelType.WEBINAR,
                200000,
                400,
                0.04,
                450000
            ));

            campaignService.addCampaign(new Campaign(
                ChannelType.SEARCH,
                200000,
                600,
                0.02,
                450000
            ));

            pricing.addAll(List.of(
                new PricingTier(
                    "Professional", 25000, 0.10,
                    50000, 9000, 0.60
                ),
                new PricingTier(
                    "Business", 45000, 0.12,
                    100000, 14000, 0.65
                ),
                new PricingTier(
                    "Enterprise", 120000, 0.15,
                    250000, 36000, 0.65
                )
            ));

            createLaunchTasks();
        }

        private void createLaunchTasks() {
            launchService.addTask(new LaunchTask(
                "research",
                "Customer interviews",
                "Product Marketing",
                LocalDate.of(2027, 1, 5),
                null
            ));

            launchService.addTask(new LaunchTask(
                "icp",
                "ICP validation",
                "Sales Strategy",
                LocalDate.of(2027, 1, 15),
                "research"
            ));

            launchService.addTask(new LaunchTask(
                "pilot",
                "Pilot deployment",
                "Engineering",
                LocalDate.of(2027, 1, 30),
                "icp"
            ));

            launchService.addTask(new LaunchTask(
                "messaging",
                "Positioning validation",
                "Marketing",
                LocalDate.of(2027, 2, 5),
                "icp"
            ));

            launchService.addTask(new LaunchTask(
                "enablement",
                "Sales enablement",
                "Sales Operations",
                LocalDate.of(2027, 2, 15),
                "pilot"
            ));

            launchService.addTask(new LaunchTask(
                "launch",
                "Public launch",
                "Marketing",
                LocalDate.of(2027, 3, 1),
                "enablement"
            ));

            launchService.validateDependencies();
        }

        void execute() {
            System.out.println(
                "\nGO-TO-MARKET STRATEGY: SENTINELSPHERE"
            );

            System.out.println("\nMARKET PRIORITIES");

            for (
                MarketSegment segment :
                marketService.rank(segments)
            ) {
                System.out.printf(
                    "%s | Score %.2f | Market value INR %.2f%n",
                    segment.name(),
                    segment.attractiveness(),
                    segment.marketValue()
                );
            }

            System.out.printf(
                "Total modeled market value: INR %.2f%n",
                marketService.calculateMarketSize(segments)
            );

            ICPService icpService = new ICPService(
                new ICPPolicy(
                    "technology",
                    100,
                    2000,
                    50_000_000,
                    true
                )
            );

            System.out.println("\nICP QUALIFICATION");

            List<CustomerAccount> accounts = List.of(
                new CustomerAccount(
                    "Alpha Technologies",
                    "technology",
                    450,
                    250_000_000,
                    true
                ),
                new CustomerAccount(
                    "Beta Startup",
                    "technology",
                    30,
                    10_000_000,
                    false
                ),
                new CustomerAccount(
                    "Gamma Systems",
                    "technology",
                    1200,
                    800_000_000,
                    true
                )
            );

            accounts.forEach(account ->
                System.out.println(
                    account.name() + ": " +
                    (
                        icpService.qualifies(account)
                            ? "QUALIFIED"
                            : "NOT QUALIFIED"
                    )
                )
            );

            Positioning positioning = new Positioning(
                "Cloud Security and Attack Surface Management",
                "Indian mid-market technology companies",
                "limited visibility into exposed digital assets",
                "continuous asset discovery and prioritized risk visibility",
                "integrates exposure discovery with actionable risk prioritization",
                List.of(
                    "Measured discovery coverage",
                    "Documented remediation outcomes"
                )
            );

            System.out.println("\nPOSITIONING");
            System.out.println(positioning.statement());

            System.out.println("\nCAMPAIGN PERFORMANCE");
            campaignService.printReport();

            System.out.println("\nPRICING");

            List<PricingTier> approvedPricing =
                pricingService.validateTiers(pricing);

            for (PricingTier tier : approvedPricing) {
                System.out.printf(
                    "%s | Monthly INR %.2f | ACV INR %.2f | " +
                    "Margin %.2f%%%n",
                    tier.name(),
                    tier.monthlyPrice(),
                    tier.annualContractValue(),
                    tier.grossMargin() * 100
                );
            }

            System.out.println("\nLAUNCH PLAN");

            for (String id : List.of(
                "research",
                "icp",
                "pilot",
                "messaging",
                "enablement",
                "launch"
            )) {
                launchService.transition(
                    id,
                    TaskState.COMPLETED
                );
            }

            launchService.printReport();

            System.out.printf(
                "Completion: %.2f%%%n",
                launchService.completionRate() * 100
            );

            FunnelMetrics funnel = new FunnelMetrics(
                250000,
                15000,
                1200,
                360,
                120,
                24,
                10800000,
                2000000
            );

            System.out.println("\nKPI REPORT");

            funnel.report().forEach((key, value) ->
                System.out.printf("%s: %.4f%n", key, value)
            );

            System.out.println(
                "\nMarketing budget allocated: INR " +
                campaignService.allocatedBudget()
            );
        }
    }

    public static void main(String[] args) {
        try {
            GTMApplication application = new GTMApplication();

            application.initialize();
            application.execute();

        } catch (StrategyException exception) {
            System.err.println(
                "Strategy validation failed: " +
                exception.getMessage()
            );

            System.exit(1);

        } catch (Exception exception) {
            System.err.println(
                "Execution failure: " +
                exception.getMessage()
            );

            System.exit(1);
        }
    }
}
