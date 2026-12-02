import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;

/*
 * Enterprise Product Positioning and Competitive Strategy System.
 *
 * Java 17
 * No third-party dependencies.
 */

public class ProductPositioningEnterprise {

    enum MarketPosition {
        LEADER,
        CHALLENGER,
        FOLLOWER
    }

    enum Strategy {
        COST_LEADERSHIP,
        DIFFERENTIATION,
        FOCUS,
        PREMIUM,
        BALANCED
    }

    enum EvidenceStatus {
        SUBMITTED,
        VERIFIED,
        REJECTED
    }

    enum EvaluationStatus {
        COMPLETED,
        INSUFFICIENT_EVIDENCE,
        BLOCKED
    }

    static class PositioningException extends RuntimeException {
        PositioningException(String message) {
            super(message);
        }
    }

    static class ValidationException extends PositioningException {
        ValidationException(String message) {
            super(message);
        }
    }

    static class ProductNotFoundException extends PositioningException {
        ProductNotFoundException(String message) {
            super(message);
        }
    }

    record Product(
        String id,
        String name,
        String company,
        String category,
        double price,
        double quality,
        double innovation,
        double reliability,
        double customerSupport,
        Set<String> features
    ) {
        Product {
            requireText(id, "Product ID");
            requireText(name, "Product name");
            requireText(company, "Company");
            requireText(category, "Category");

            if (!Double.isFinite(price) || price <= 0) {
                throw new ValidationException("Price must be positive.");
            }

            validateRating(quality, "Quality");
            validateRating(innovation, "Innovation");
            validateRating(reliability, "Reliability");
            validateRating(customerSupport, "Customer support");

            features = Set.copyOf(
                Objects.requireNonNull(features, "Features are required.")
            );
        }
    }

    record CustomerSegment(
        String name,
        List<String> needs,
        double priceSensitivity,
        double qualityImportance,
        double innovationImportance
    ) {
        CustomerSegment {
            requireText(name, "Segment name");

            needs = List.copyOf(needs);

            if (needs.isEmpty()) {
                throw new ValidationException("Customer needs are required.");
            }

            needs.forEach(need -> requireText(need, "Customer need"));

            validateRating(priceSensitivity, "Price sensitivity");
            validateRating(qualityImportance, "Quality importance");
            validateRating(innovationImportance, "Innovation importance");

            if (priceSensitivity + qualityImportance +
                innovationImportance == 0) {
                throw new ValidationException(
                    "Customer preferences cannot all be zero."
                );
            }
        }
    }

    record ReviewPolicy(
        String policyId,
        Map<String, Double> weights,
        double differentiationThreshold,
        int minimumEvidence
    ) {
        ReviewPolicy {
            requireText(policyId, "Policy ID");

            Set<String> required = Set.of(
                "price",
                "quality",
                "innovation",
                "reliability",
                "customerSupport"
            );

            if (!weights.keySet().equals(required)) {
                throw new ValidationException(
                    "Policy must contain exactly five evaluation weights."
                );
            }

            double total = 0;

            for (double weight : weights.values()) {
                if (!Double.isFinite(weight) || weight < 0) {
                    throw new ValidationException("Invalid policy weight.");
                }

                total += weight;
            }

            if (total <= 0) {
                throw new ValidationException(
                    "At least one policy weight must be positive."
                );
            }

            if (differentiationThreshold < 0 || minimumEvidence < 1) {
                throw new ValidationException("Invalid policy thresholds.");
            }

            weights = Map.copyOf(weights);
        }
    }

    record Evidence(
        UUID evidenceId,
        String productId,
        String evidenceType,
        String description,
        EvidenceStatus status,
        Instant recordedAt
    ) {
        Evidence {
            Objects.requireNonNull(evidenceId);
            requireText(productId, "Product ID");
            requireText(evidenceType, "Evidence type");
            requireText(description, "Evidence description");
            Objects.requireNonNull(status);
            Objects.requireNonNull(recordedAt);
        }
    }

    record PositioningResult(
        String productId,
        String segment,
        EvaluationStatus status,
        double weightedScore,
        double competitorAverage,
        MarketPosition position,
        Strategy strategy,
        Map<String, Double> differentiation,
        List<String> advantages,
        List<String> gaps,
        String valueProposition
    ) {
        PositioningResult {
            differentiation = Map.copyOf(differentiation);
            advantages = List.copyOf(advantages);
            gaps = List.copyOf(gaps);
        }
    }

    interface PositioningRepository {
        void saveProduct(Product product);
        Product findProduct(String productId);
        List<Product> findProductsByCategory(String category);
    }

    static class InMemoryPositioningRepository
        implements PositioningRepository {

        private final Map<String, Product> products = new HashMap<>();

        @Override
        public synchronized void saveProduct(Product product) {
            if (products.containsKey(product.id())) {
                throw new ValidationException("Duplicate product ID.");
            }

            products.put(product.id(), product);
        }

        @Override
        public Product findProduct(String productId) {
            Product product = products.get(productId);

            if (product == null) {
                throw new ProductNotFoundException(
                    "Product not found: " + productId
                );
            }

            return product;
        }

        @Override
        public List<Product> findProductsByCategory(String category) {
            return products.values()
                .stream()
                .filter(p -> p.category().equals(category))
                .sorted(Comparator.comparing(Product::name))
                .toList();
        }
    }

    static class EvidenceService {
        private final Map<String, List<Evidence>> evidenceStore =
            new HashMap<>();

        private final PositioningRepository repository;

        EvidenceService(PositioningRepository repository) {
            this.repository = repository;
        }

        public void submitEvidence(
            String productId,
            String type,
            String description
        ) {
            repository.findProduct(productId);

            Evidence evidence = new Evidence(
                UUID.randomUUID(),
                productId,
                type,
                description,
                EvidenceStatus.SUBMITTED,
                Instant.now()
            );

            evidenceStore.computeIfAbsent(
                productId,
                key -> new ArrayList<>()
            ).add(evidence);
        }

        public void verifyEvidence(UUID evidenceId) {
            for (Map.Entry<String, List<Evidence>> entry :
                 evidenceStore.entrySet()) {

                List<Evidence> updated = new ArrayList<>();

                for (Evidence evidence : entry.getValue()) {
                    if (evidence.evidenceId().equals(evidenceId)) {
                        if (evidence.status() != EvidenceStatus.SUBMITTED) {
                            throw new ValidationException(
                                "Only submitted evidence can be verified."
                            );
                        }

                        updated.add(new Evidence(
                            evidence.evidenceId(),
                            evidence.productId(),
                            evidence.evidenceType(),
                            evidence.description(),
                            EvidenceStatus.VERIFIED,
                            evidence.recordedAt()
                        ));
                    } else {
                        updated.add(evidence);
                    }
                }

                entry.setValue(updated);
            }
        }

        public long countVerified(String productId) {
            return evidenceStore.getOrDefault(productId, List.of())
                .stream()
                .filter(e -> e.status() == EvidenceStatus.VERIFIED)
                .count();
        }

        public List<Evidence> getEvidence(String productId) {
            return List.copyOf(
                evidenceStore.getOrDefault(productId, List.of())
            );
        }
    }

    static class PositioningService {

        private final PositioningRepository repository;
        private final EvidenceService evidenceService;
        private final Map<String, CustomerSegment> segments =
            new HashMap<>();
        private final ReviewPolicy policy;

        PositioningService(
            PositioningRepository repository,
            EvidenceService evidenceService,
            ReviewPolicy policy
        ) {
            this.repository = repository;
            this.evidenceService = evidenceService;
            this.policy = policy;
        }

        public void registerSegment(CustomerSegment segment) {
            String key = segment.name().toLowerCase();

            if (segments.putIfAbsent(key, segment) != null) {
                throw new ValidationException(
                    "Customer segment already exists."
                );
            }
        }

        private Map<String, Double> calculateAttributes(
            Product product,
            double maximumPrice
        ) {
            return Map.of(
                "price", 10 * (1 - product.price() / maximumPrice),
                "quality", product.quality(),
                "innovation", product.innovation(),
                "reliability", product.reliability(),
                "customerSupport", product.customerSupport()
            );
        }

        private Map<String, Double> calculatePreferenceWeights(
            CustomerSegment segment
        ) {
            Map<String, Double> raw = Map.of(
                "price", segment.priceSensitivity(),
                "quality", segment.qualityImportance(),
                "innovation", segment.innovationImportance(),
                "reliability", segment.qualityImportance(),
                "customerSupport", segment.qualityImportance()
            );

            Map<String, Double> combined = new HashMap<>();
            double total = 0;

            for (String key : policy.weights().keySet()) {
                double value = raw.get(key) * policy.weights().get(key);
                combined.put(key, value);
                total += value;
            }

            if (total <= 0) {
                throw new ValidationException("Invalid segment weights.");
            }

            final double denominator = total;

            return combined.entrySet()
                .stream()
                .collect(Collectors.toUnmodifiableMap(
                    Map.Entry::getKey,
                    entry -> entry.getValue() / denominator
                ));
        }

        private double score(
            Product product,
            CustomerSegment segment,
            double maximumPrice
        ) {
            Map<String, Double> attributes =
                calculateAttributes(product, maximumPrice);

            Map<String, Double> preferences =
                calculatePreferenceWeights(segment);

            return attributes.entrySet()
                .stream()
                .mapToDouble(entry ->
                    entry.getValue() * preferences.get(entry.getKey())
                )
                .sum();
        }

        public PositioningResult evaluate(
            String productId,
            List<String> competitorIds,
            String segmentName
        ) {
            Product target = repository.findProduct(productId);

            CustomerSegment segment = segments.get(
                segmentName.toLowerCase()
            );

            if (segment == null) {
                throw new ValidationException("Unknown customer segment.");
            }

            if (competitorIds == null || competitorIds.isEmpty()) {
                throw new ValidationException(
                    "At least one competitor is required."
                );
            }

            if (new HashSet<>(competitorIds).size() != competitorIds.size()) {
                throw new ValidationException("Duplicate competitors.");
            }

            List<Product> competitors = competitorIds.stream()
                .map(repository::findProduct)
                .toList();

            if (competitors.stream().anyMatch(
                p -> p.id().equals(target.id())
            )) {
                throw new ValidationException("Self-comparison is invalid.");
            }

            if (competitors.stream().anyMatch(
                p -> !p.category().equals(target.category())
            )) {
                throw new ValidationException(
                    "Competitors must share the target category."
                );
            }

            long evidenceCount = evidenceService.countVerified(productId);

            if (evidenceCount < policy.minimumEvidence()) {
                return new PositioningResult(
                    productId,
                    segment.name(),
                    EvaluationStatus.INSUFFICIENT_EVIDENCE,
                    0,
                    0,
                    MarketPosition.FOLLOWER,
                    Strategy.BALANCED,
                    Map.of(),
                    List.of(),
                    List.of(),
                    "Verified evidence is insufficient for a validated positioning claim."
                );
            }

            double maximumPrice = Math.max(
                target.price(),
                competitors.stream()
                    .mapToDouble(Product::price)
                    .max()
                    .orElse(target.price())
            );

            double targetScore = score(
                target,
                segment,
                maximumPrice
            );

            List<Double> competitorScores = competitors.stream()
                .map(p -> score(p, segment, maximumPrice))
                .toList();

            double average = competitorScores.stream()
                .mapToDouble(Double::doubleValue)
                .average()
                .orElseThrow();

            double highest = competitorScores.stream()
                .mapToDouble(Double::doubleValue)
                .max()
                .orElseThrow();

            MarketPosition position;

            if (targetScore >= highest) {
                position = MarketPosition.LEADER;
            } else if (targetScore > average) {
                position = MarketPosition.CHALLENGER;
            } else {
                position = MarketPosition.FOLLOWER;
            }

            Map<String, Double> targetAttributes =
                calculateAttributes(target, maximumPrice);

            Map<String, Double> differences = new HashMap<>();

            for (String key : targetAttributes.keySet()) {
                double competitorAverage = competitors.stream()
                    .mapToDouble(p ->
                        calculateAttributes(p, maximumPrice).get(key)
                    )
                    .average()
                    .orElseThrow();

                differences.put(
                    key,
                    targetAttributes.get(key) - competitorAverage
                );
            }

            List<String> advantages = differences.entrySet()
                .stream()
                .filter(e ->
                    e.getValue() >= policy.differentiationThreshold()
                )
                .map(Map.Entry::getKey)
                .toList();

            List<String> gaps = differences.entrySet()
                .stream()
                .filter(e ->
                    e.getValue() <= -policy.differentiationThreshold()
                )
                .map(Map.Entry::getKey)
                .toList();

            double priceDifference = differences.get("price");
            double qualityDifference = differences.get("quality");
            double innovationDifference = differences.get("innovation");

            Strategy strategy;

            if (priceDifference >= 2) {
                strategy = Strategy.COST_LEADERSHIP;
            } else if (qualityDifference >= 2 || innovationDifference >= 2) {
                strategy = Strategy.DIFFERENTIATION;
            } else if (targetScore >= 8) {
                strategy = Strategy.PREMIUM;
            } else if (!advantages.isEmpty()) {
                strategy = Strategy.FOCUS;
            } else {
                strategy = Strategy.BALANCED;
            }

            Map.Entry<String, Double> strongest = differences.entrySet()
                .stream()
                .max(Map.Entry.comparingByValue())
                .orElseThrow();

            String proposition = strongest.getValue() > 0
                ? target.name() + " delivers a measurable "
                    + strongest.getKey()
                    + " advantage for " + segment.name() + "."
                : target.name()
                    + " serves the target segment through its combined attributes.";

            return new PositioningResult(
                productId,
                segment.name(),
                EvaluationStatus.COMPLETED,
                targetScore,
                average,
                position,
                strategy,
                differences,
                advantages,
                gaps,
                proposition
            );
        }
    }

    private static void requireText(String value, String field) {
        if (value == null || value.isBlank()) {
            throw new ValidationException(field + " cannot be empty.");
        }
    }

    private static void validateRating(double value, String field) {
        if (!Double.isFinite(value) || value < 0 || value > 10) {
            throw new ValidationException(
                field + " must be between 0 and 10."
            );
        }
    }

    private static Product product(
        String id,
        String name,
        String company,
        double price,
        double quality,
        double innovation,
        double reliability,
        double support,
        String... features
    ) {
        return new Product(
            id,
            name,
            company,
            "Enterprise Software",
            price,
            quality,
            innovation,
            reliability,
            support,
            Set.of(features)
        );
    }

    public static void main(String[] args) {
        try {
            PositioningRepository repository =
                new InMemoryPositioningRepository();

            EvidenceService evidenceService =
                new EvidenceService(repository);

            ReviewPolicy policy = new ReviewPolicy(
                "ENTERPRISE_STANDARD",
                Map.of(
                    "price", 1.0,
                    "quality", 1.0,
                    "innovation", 1.0,
                    "reliability", 1.0,
                    "customerSupport", 0.8
                ),
                1.5,
                1
            );

            PositioningService service = new PositioningService(
                repository,
                evidenceService,
                policy
            );

            service.registerSegment(
                new CustomerSegment(
                    "Enterprise Customers",
                    List.of("security", "reliability", "scalability"),
                    4,
                    9,
                    8
                )
            );

            repository.saveProduct(product(
                "P001",
                "Nexus Enterprise",
                "Nexus Systems",
                1200,
                9.2,
                9,
                9.5,
                9,
                "security",
                "automation"
            ));

            repository.saveProduct(product(
                "P002",
                "Core Business Suite",
                "Core Technologies",
                950,
                8,
                7,
                8.2,
                7.5,
                "analytics",
                "reporting"
            ));

            repository.saveProduct(product(
                "P003",
                "Velocity Platform",
                "Velocity Labs",
                1500,
                8.7,
                9.5,
                8.5,
                8,
                "automation",
                "integration"
            ));

            // Evidence must be verified before evaluation.
            evidenceService.submitEvidence(
                "P001",
                "CUSTOMER_VALIDATION",
                "Documented enterprise customer satisfaction assessment."
            );

            Evidence evidence = evidenceService.getEvidence("P001").get(0);
            evidenceService.verifyEvidence(evidence.evidenceId());

            System.out.println("ENTERPRISE PRODUCT POSITIONING");
            System.out.println("==============================");

            for (String id : List.of("P001", "P002", "P003")) {
                List<String> competitors = List.of("P001", "P002", "P003")
                    .stream()
                    .filter(other -> !other.equals(id))
                    .toList();

                PositioningResult result = service.evaluate(
                    id,
                    competitors,
                    "enterprise customers"
                );

                System.out.println("\nProduct: " + result.productId());
                System.out.printf(
                    "Weighted score: %.2f/10%n",
                    result.weightedScore()
                );

                System.out.println("Position: " + result.position());
                System.out.println("Strategy: " + result.strategy());
                System.out.println("Advantages: " + result.advantages());
                System.out.println("Gaps: " + result.gaps());
                System.out.println(
                    "Value proposition: " + result.valueProposition()
                );
            }

            // A second product cannot reuse an existing identifier.
            try {
                repository.saveProduct(product(
                    "P001",
                    "Duplicate",
                    "Duplicate Company",
                    500,
                    5,
                    5,
                    5,
                    5
                ));
            } catch (ValidationException error) {
                System.out.println(
                    "\nDuplicate validation passed: " + error.getMessage()
                );
            }

        } catch (PositioningException error) {
            System.err.println("Positioning failure: " + error.getMessage());
            System.exit(1);
        }
    }
}
