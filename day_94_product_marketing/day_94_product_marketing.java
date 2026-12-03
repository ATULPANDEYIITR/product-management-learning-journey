import java.time.LocalDate;
import java.time.Instant;
import java.util.*;
import java.util.stream.Collectors;

/**
 * Enterprise Product Marketing Governance System.
 *
 * Models positioning, personas, segmentation, messaging,
 * campaigns, approval workflows, budgets and marketing analytics.
 *
 * Java version: 17
 */
public class ProductMarketingSystem {

    enum CampaignStatus {
        DRAFT,
        APPROVED,
        ACTIVE,
        PAUSED,
        COMPLETED
    }

    enum Channel {
        EMAIL,
        SOCIAL,
        SEARCH,
        CONTENT,
        WEBINAR
    }

    enum Segment {
        HIGH_ENGAGEMENT,
        MEDIUM_ENGAGEMENT,
        LOW_ENGAGEMENT
    }

    enum Decision {
        PENDING,
        APPROVED,
        REJECTED
    }

    static class MarketingException extends RuntimeException {
        MarketingException(String message) {
            super(message);
        }
    }

    static class ValidationException extends MarketingException {
        ValidationException(String message) {
            super(message);
        }
    }

    static class BudgetException extends MarketingException {
        BudgetException(String message) {
            super(message);
        }
    }

    record Product(
        String id,
        String name,
        String category,
        String valueProposition,
        String differentiator,
        double price
    ) {
        Product {
            Objects.requireNonNull(id);
            Objects.requireNonNull(name);
            Objects.requireNonNull(valueProposition);

            if (id.isBlank() || name.isBlank() ||
                valueProposition.isBlank() || price < 0) {
                throw new ValidationException("Invalid product definition");
            }
        }
    }

    record Persona(
        String id,
        String name,
        String industry,
        String jobRole,
        String companySize,
        String painPoint,
        String motivation,
        Channel preferredChannel
    ) {
        Persona {
            Objects.requireNonNull(id);
            Objects.requireNonNull(name);
            Objects.requireNonNull(preferredChannel);

            if (id.isBlank() || name.isBlank() ||
                painPoint == null || painPoint.isBlank()) {
                throw new ValidationException("Invalid persona definition");
            }
        }
    }

    record Customer(
        String id,
        String company,
        String email,
        String industry,
        String companySize,
        String personaId,
        double annualRevenue,
        double engagement
    ) {
        Customer {
            Objects.requireNonNull(id);
            Objects.requireNonNull(email);

            if (id.isBlank() ||
                !email.matches("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$") ||
                annualRevenue < 0 ||
                engagement < 0 ||
                engagement > 100) {
                throw new ValidationException("Invalid customer data");
            }
        }

        Segment determineSegment() {
            if (engagement >= 75) {
                return Segment.HIGH_ENGAGEMENT;
            }

            if (engagement >= 40) {
                return Segment.MEDIUM_ENGAGEMENT;
            }

            return Segment.LOW_ENGAGEMENT;
        }
    }

    record MarketingMessage(
        String id,
        String productId,
        String personaId,
        String headline,
        String coreMessage,
        String callToAction,
        String proofPoint
    ) {
        MarketingMessage {
            List<String> fields = List.of(
                id, productId, personaId,
                headline, coreMessage, callToAction, proofPoint
            );

            if (fields.stream().anyMatch(
                value -> value == null || value.isBlank()
            )) {
                throw new ValidationException("Incomplete marketing message");
            }
        }
    }

    record MarketingPolicy(
        int minimumApprovals,
        double minimumConversionRate,
        double minimumRoas,
        long minimumImpressions,
        boolean requireMessageConsistency
    ) {
        MarketingPolicy {
            if (minimumApprovals < 0 ||
                minimumConversionRate < 0 ||
                minimumConversionRate > 1 ||
                minimumRoas < 0 ||
                minimumImpressions < 0) {
                throw new ValidationException("Invalid marketing policy");
            }
        }
    }

    record Review(
        String reviewerId,
        Decision decision,
        String comments,
        Instant submittedAt
    ) {
        Review {
            Objects.requireNonNull(reviewerId);
            Objects.requireNonNull(decision);
            Objects.requireNonNull(submittedAt);

            if (reviewerId.isBlank()) {
                throw new ValidationException("Reviewer ID is required");
            }
        }
    }

    record CampaignMetrics(
        long impressions,
        long clicks,
        long leads,
        long conversions,
        double revenue
    ) {
        CampaignMetrics {
            if (impressions < 0 || clicks < 0 ||
                leads < 0 || conversions < 0 || revenue < 0 ||
                clicks > impressions ||
                leads > clicks ||
                conversions > leads) {
                throw new ValidationException("Invalid campaign metrics");
            }
        }
    }

    record PerformanceReport(
        double ctr,
        double leadRate,
        double conversionRate,
        double costPerClick,
        double costPerAcquisition,
        double roas
    ) {}

    record EligibilityResult(
        boolean eligible,
        List<String> reasons
    ) {
        EligibilityResult {
            reasons = List.copyOf(reasons);
        }
    }

    static class Campaign {
        private final String id;
        private final String name;
        private final String productId;
        private final String personaId;
        private final String messageId;
        private final Set<Channel> channels;
        private final double budget;
        private final LocalDate startDate;
        private final LocalDate endDate;

        private CampaignStatus status = CampaignStatus.DRAFT;
        private double spent = 0;

        private CampaignMetrics metrics =
            new CampaignMetrics(0, 0, 0, 0, 0);

        private final Map<String, Review> reviews = new HashMap<>();

        Campaign(
            String id,
            String name,
            String productId,
            String personaId,
            String messageId,
            Set<Channel> channels,
            double budget,
            LocalDate startDate,
            LocalDate endDate
        ) {
            this.id = Objects.requireNonNull(id);
            this.name = Objects.requireNonNull(name);
            this.productId = Objects.requireNonNull(productId);
            this.personaId = Objects.requireNonNull(personaId);
            this.messageId = Objects.requireNonNull(messageId);
            this.channels = Set.copyOf(channels);
            this.budget = budget;
            this.startDate = Objects.requireNonNull(startDate);
            this.endDate = Objects.requireNonNull(endDate);

            if (id.isBlank() || name.isBlank() ||
                channels.isEmpty() || budget <= 0 ||
                endDate.isBefore(startDate)) {
                throw new ValidationException("Invalid campaign definition");
            }
        }

        void addReview(Review review) {
            if (status != CampaignStatus.DRAFT) {
                throw new ValidationException(
                    "Reviews can only be recorded during draft approval"
                );
            }

            reviews.put(review.reviewerId(), review);
        }

        long getApprovalCount() {
            return reviews.values().stream()
                .filter(r -> r.decision() == Decision.APPROVED)
                .count();
        }

        boolean hasRejection() {
            return reviews.values().stream()
                .anyMatch(r -> r.decision() == Decision.REJECTED);
        }

        void transition(CampaignStatus next, MarketingPolicy policy) {
            boolean allowed = switch (status) {
                case DRAFT ->
                    next == CampaignStatus.APPROVED &&
                    !hasRejection() &&
                    getApprovalCount() >= policy.minimumApprovals();

                case APPROVED ->
                    next == CampaignStatus.ACTIVE;

                case ACTIVE ->
                    next == CampaignStatus.PAUSED ||
                    next == CampaignStatus.COMPLETED;

                case PAUSED ->
                    next == CampaignStatus.ACTIVE ||
                    next == CampaignStatus.COMPLETED;

                case COMPLETED -> false;
            };

            if (!allowed) {
                throw new ValidationException(
                    "Campaign transition is not permitted"
                );
            }

            status = next;
        }

        void allocateSpend(double amount) {
            if (status != CampaignStatus.ACTIVE) {
                throw new ValidationException("Campaign is not active");
            }

            if (!Double.isFinite(amount) || amount <= 0) {
                throw new ValidationException("Invalid spend amount");
            }

            if (spent + amount > budget) {
                throw new BudgetException("Campaign budget exceeded");
            }

            spent += amount;
        }

        void recordMetrics(CampaignMetrics incoming) {
            if (status != CampaignStatus.ACTIVE) {
                throw new ValidationException("Campaign is not active");
            }

            metrics = new CampaignMetrics(
                Math.addExact(metrics.impressions(), incoming.impressions()),
                Math.addExact(metrics.clicks(), incoming.clicks()),
                Math.addExact(metrics.leads(), incoming.leads()),
                Math.addExact(metrics.conversions(), incoming.conversions()),
                metrics.revenue() + incoming.revenue()
            );
        }

        PerformanceReport report() {
            return new PerformanceReport(
                metrics.impressions() == 0 ? 0 :
                    (double) metrics.clicks() / metrics.impressions(),

                metrics.clicks() == 0 ? 0 :
                    (double) metrics.leads() / metrics.clicks(),

                metrics.leads() == 0 ? 0 :
                    (double) metrics.conversions() / metrics.leads(),

                metrics.clicks() == 0 ? 0 :
                    spent / metrics.clicks(),

                metrics.conversions() == 0 ? 0 :
                    spent / metrics.conversions(),

                spent == 0 ? 0 :
                    metrics.revenue() / spent
            );
        }

        String id() {
            return id;
        }

        String name() {
            return name;
        }

        String productId() {
            return productId;
        }

        String personaId() {
            return personaId;
        }

        String messageId() {
            return messageId;
        }

        CampaignStatus status() {
            return status;
        }

        double spent() {
            return spent;
        }

        double budget() {
            return budget;
        }

        CampaignMetrics metrics() {
            return metrics;
        }

        Set<Channel> channels() {
            return channels;
        }
    }

    static class MarketingService {
        private final Map<String, Product> products = new HashMap<>();
        private final Map<String, Persona> personas = new HashMap<>();
        private final Map<String, Customer> customers = new HashMap<>();
        private final Map<String, MarketingMessage> messages = new HashMap<>();
        private final Map<String, Campaign> campaigns = new HashMap<>();

        private final MarketingPolicy policy;

        MarketingService(MarketingPolicy policy) {
            this.policy = policy;
        }

        private <T> void insert(
            Map<String, T> collection,
            String id,
            T entity
        ) {
            if (collection.putIfAbsent(id, entity) != null) {
                throw new ValidationException("Duplicate entity ID: " + id);
            }
        }

        void registerProduct(Product product) {
            insert(products, product.id(), product);
        }

        void registerPersona(Persona persona) {
            insert(personas, persona.id(), persona);
        }

        void registerCustomer(Customer customer) {
            if (!personas.containsKey(customer.personaId())) {
                throw new ValidationException("Unknown customer persona");
            }

            insert(customers, customer.id(), customer);
        }

        void registerMessage(MarketingMessage message) {
            if (!products.containsKey(message.productId()) ||
                !personas.containsKey(message.personaId())) {
                throw new ValidationException("Unknown message reference");
            }

            insert(messages, message.id(), message);
        }

        void registerCampaign(Campaign campaign) {
            if (!products.containsKey(campaign.productId()) ||
                !personas.containsKey(campaign.personaId()) ||
                !messages.containsKey(campaign.messageId())) {
                throw new ValidationException("Unknown campaign reference");
            }

            if (policy.requireMessageConsistency()) {
                MarketingMessage message = messages.get(campaign.messageId());

                if (!message.productId().equals(campaign.productId()) ||
                    !message.personaId().equals(campaign.personaId())) {
                    throw new ValidationException(
                        "Campaign and message positioning mismatch"
                    );
                }
            }

            insert(campaigns, campaign.id(), campaign);
        }

        Campaign getCampaign(String id) {
            Campaign campaign = campaigns.get(id);

            if (campaign == null) {
                throw new ValidationException("Campaign not found");
            }

            return campaign;
        }

        Map<Segment, List<Customer>> segmentCustomers() {
            return customers.values().stream()
                .collect(Collectors.groupingBy(
                    Customer::determineSegment,
                    () -> new EnumMap<>(Segment.class),
                    Collectors.toList()
                ));
        }

        EligibilityResult evaluate(String campaignId) {
            Campaign campaign = getCampaign(campaignId);

            List<String> reasons = new ArrayList<>();
            PerformanceReport report = campaign.report();

            if (campaign.status() != CampaignStatus.ACTIVE) {
                reasons.add("Campaign must be active");
            }

            if (campaign.getApprovalCount() < policy.minimumApprovals()) {
                reasons.add("Insufficient approvals");
            }

            if (campaign.hasRejection()) {
                reasons.add("Campaign has a rejected review");
            }

            if (campaign.metrics().impressions() <
                policy.minimumImpressions()) {
                reasons.add("Insufficient impression volume");
            }

            if (report.conversionRate() <
                policy.minimumConversionRate()) {
                reasons.add("Conversion rate below threshold");
            }

            if (report.roas() < policy.minimumRoas()) {
                reasons.add("ROAS below threshold");
            }

            if (campaign.spent() > campaign.budget()) {
                reasons.add("Budget exceeded");
            }

            return new EligibilityResult(reasons.isEmpty(), reasons);
        }

        void printCampaignReport(String id) {
            Campaign campaign = getCampaign(id);

            PerformanceReport report = campaign.report();
            EligibilityResult eligibility = evaluate(id);

            System.out.println("\nENTERPRISE MARKETING REPORT");
            System.out.println("Campaign: " + campaign.name());
            System.out.println("Status: " + campaign.status());
            System.out.println("Budget: " + campaign.budget());
            System.out.println("Spent: " + campaign.spent());
            System.out.println("Remaining: " +
                (campaign.budget() - campaign.spent()));

            System.out.printf("CTR: %.2f%%%n", report.ctr() * 100);
            System.out.printf(
                "Conversion rate: %.2f%%%n",
                report.conversionRate() * 100
            );
            System.out.printf("ROAS: %.2f%n", report.roas());

            System.out.println(
                "Policy eligibility: " +
                (eligibility.eligible() ? "PASS" : "FAIL")
            );

            eligibility.reasons().forEach(
                reason -> System.out.println("Issue: " + reason)
            );
        }

        void printSegmentationReport() {
            System.out.println("\nCUSTOMER SEGMENTATION");

            segmentCustomers().forEach((segment, members) ->
                System.out.println(segment + ": " + members.size())
            );
        }
    }

    public static void main(String[] args) {
        try {
            MarketingPolicy policy = new MarketingPolicy(
                2,
                0.10,
                1.0,
                1000,
                true
            );

            MarketingService service = new MarketingService(policy);

            service.registerProduct(new Product(
                "P-001",
                "Enterprise Cloud Analytics",
                "Enterprise Software",
                "Centralized analytics for business operations",
                "Integrated governance",
                120000
            ));

            service.registerPersona(new Persona(
                "PERSONA-001",
                "Enterprise IT Director",
                "Technology",
                "IT Director",
                "Large Enterprise",
                "Fragmented reporting",
                "Operational visibility",
                Channel.WEBINAR
            ));

            service.registerCustomer(new Customer(
                "C-001",
                "Northstar Technologies",
                "buyer@northstar.example",
                "Technology",
                "Large",
                "PERSONA-001",
                50000000,
                85
            ));

            service.registerCustomer(new Customer(
                "C-002",
                "Orion Systems",
                "buyer@orion.example",
                "Technology",
                "Medium",
                "PERSONA-001",
                15000000,
                35
            ));

            service.registerMessage(new MarketingMessage(
                "MSG-001",
                "P-001",
                "PERSONA-001",
                "Improve enterprise analytics",
                "Centralize operational reporting",
                "Request a demonstration",
                "Integrated governance capabilities"
            ));

            Campaign campaign = new Campaign(
                "CAM-001",
                "Enterprise Product Launch",
                "P-001",
                "PERSONA-001",
                "MSG-001",
                EnumSet.of(
                    Channel.EMAIL,
                    Channel.WEBINAR,
                    Channel.CONTENT
                ),
                50000,
                LocalDate.of(2026, 12, 1),
                LocalDate.of(2027, 1, 31)
            );

            service.registerCampaign(campaign);

            campaign.addReview(new Review(
                "REVIEWER-001",
                Decision.APPROVED,
                "Positioning is consistent with target persona",
                Instant.now()
            ));

            campaign.addReview(new Review(
                "REVIEWER-002",
                Decision.APPROVED,
                "Budget and channel strategy approved",
                Instant.now()
            ));

            campaign.transition(CampaignStatus.APPROVED, policy);
            campaign.transition(CampaignStatus.ACTIVE, policy);

            campaign.allocateSpend(12000);

            campaign.recordMetrics(new CampaignMetrics(
                50000,
                2500,
                400,
                40,
                160000
            ));

            service.printCampaignReport("CAM-001");
            service.printSegmentationReport();

            try {
                campaign.allocateSpend(50000);
            } catch (BudgetException error) {
                System.out.println(
                    "\nEXPECTED BUDGET FAILURE: " + error.getMessage()
                );
            }

            try {
                campaign.transition(CampaignStatus.DRAFT, policy);
            } catch (ValidationException error) {
                System.out.println(
                    "EXPECTED STATE FAILURE: " + error.getMessage()
                );
            }

        } catch (MarketingException error) {
            System.err.println("MARKETING SYSTEM ERROR: " + error.getMessage());
            System.exit(1);
        }
    }
}
