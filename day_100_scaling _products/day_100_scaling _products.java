
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicLong;
import java.util.function.Predicate;

/**
 * Enterprise Product Scaling and Governance Platform.
 *
 * Java 17, standard library only.
 */
public class ProductScalingEnterprise {

    enum RegionStatus {
        ACTIVE, DEGRADED, OFFLINE
    }

    enum DeploymentStatus {
        PLANNED, DEPLOYED, FAILED, ROLLED_BACK
    }

    enum Responsibility {
        PRODUCT, INFRASTRUCTURE, OPERATIONS,
        SECURITY, LOCALIZATION, RELIABILITY
    }

    enum ScalingAction {
        SCALE_OUT, SCALE_IN, MAINTAIN, SATURATED
    }

    static class DomainException extends RuntimeException {
        DomainException(String message) {
            super(message);
        }
    }

    static class ValidationException extends DomainException {
        ValidationException(String message) {
            super(message);
        }
    }

    static class DeploymentException extends DomainException {
        DeploymentException(String message) {
            super(message);
        }
    }

    record Region(
        String id,
        String country,
        String currency,
        String language,
        String timezone,
        RegionStatus status,
        boolean dataResidencyRequired
    ) {
        Region {
            Objects.requireNonNull(status);

            requireText(id, "Region ID");
            requireText(country, "Country");
            requireText(currency, "Currency");
            requireText(language, "Language");
            requireText(timezone, "Timezone");
        }
    }

    record SloPolicy(
        double availabilityTarget,
        double latencyTargetMs,
        double errorBudget
    ) {
        SloPolicy {
            if (
                availabilityTarget <= 0 ||
                availabilityTarget > 100 ||
                latencyTargetMs <= 0 ||
                errorBudget < 0 ||
                errorBudget >= 1
            ) {
                throw new ValidationException("Invalid SLO policy");
            }
        }
    }

    record ScalingDecision(
        String service,
        int previousReplicas,
        int desiredReplicas,
        double demand,
        double capacity,
        double utilization,
        ScalingAction action
    ) {}

    record Deployment(
        String id,
        String service,
        String region,
        DeploymentStatus status,
        Instant createdAt
    ) {}

    static final class ServiceDefinition {
        private final String name;
        private final int minimumReplicas;
        private final int maximumReplicas;
        private final double capacityPerReplica;
        private final double targetUtilization;
        private final boolean critical;

        private int replicas;

        ServiceDefinition(
            String name,
            int replicas,
            int minimumReplicas,
            int maximumReplicas,
            double capacityPerReplica,
            double targetUtilization,
            boolean critical
        ) {
            this.name = requireText(name, "Service name");

            if (
                minimumReplicas < 1 ||
                replicas < minimumReplicas ||
                replicas > maximumReplicas ||
                maximumReplicas < 1
            ) {
                throw new ValidationException(
                    "Invalid replica configuration"
                );
            }

            if (
                !Double.isFinite(capacityPerReplica) ||
                capacityPerReplica <= 0 ||
                !Double.isFinite(targetUtilization) ||
                targetUtilization <= 0 ||
                targetUtilization > 1
            ) {
                throw new ValidationException(
                    "Invalid service capacity configuration"
                );
            }

            this.replicas = replicas;
            this.minimumReplicas = minimumReplicas;
            this.maximumReplicas = maximumReplicas;
            this.capacityPerReplica = capacityPerReplica;
            this.targetUtilization = targetUtilization;
            this.critical = critical;
        }

        synchronized ScalingDecision evaluate(double demand) {
            if (!Double.isFinite(demand) || demand < 0) {
                throw new ValidationException("Invalid demand");
            }

            int previous = replicas;

            int required = (int) Math.ceil(
                demand / (capacityPerReplica * targetUtilization)
            );

            int desired = Math.max(
                minimumReplicas,
                Math.min(maximumReplicas, required)
            );

            replicas = desired;

            double capacity = replicas * capacityPerReplica;
            double utilization = demand / capacity * 100;

            ScalingAction action;

            if (demand > capacity) {
                action = ScalingAction.SATURATED;
            } else if (desired > previous) {
                action = ScalingAction.SCALE_OUT;
            } else if (desired < previous) {
                action = ScalingAction.SCALE_IN;
            } else {
                action = ScalingAction.MAINTAIN;
            }

            return new ScalingDecision(
                name,
                previous,
                desired,
                demand,
                capacity,
                utilization,
                action
            );
        }

        synchronized int replicas() {
            return replicas;
        }

        double capacity() {
            return replicas * capacityPerReplica;
        }

        boolean critical() {
            return critical;
        }

        String name() {
            return name;
        }
    }

    static final class DemandForecastService {
        private final Map<String, List<Long>> history =
            new ConcurrentHashMap<>();

        private static final int WINDOW = 5;
        private static final int MAX_HISTORY = 1000;

        void record(String service, long demand) {
            requireText(service, "Service");
            if (demand < 0) {
                throw new ValidationException("Negative demand");
            }

            List<Long> samples = history.computeIfAbsent(
                service,
                ignored -> Collections.synchronizedList(
                    new ArrayList<>()
                )
            );

            synchronized (samples) {
                samples.add(demand);

                if (samples.size() > MAX_HISTORY) {
                    samples.remove(0);
                }
            }
        }

        long forecast(String service) {
            List<Long> samples = history.get(service);

            if (samples == null || samples.isEmpty()) {
                return 0;
            }

            synchronized (samples) {
                int start = Math.max(0, samples.size() - WINDOW);
                long weightedSum = 0;
                long weightTotal = 0;

                for (int i = start; i < samples.size(); i++) {
                    long weight = i - start + 1L;
                    weightedSum += samples.get(i) * weight;
                    weightTotal += weight;
                }

                return (long) Math.ceil(
                    (double) weightedSum / weightTotal
                );
            }
        }
    }

    static final class RegionalRegistry {
        private final Map<String, Region> regions =
            new ConcurrentHashMap<>();

        void register(Region region) {
            Objects.requireNonNull(region);

            Region previous = regions.putIfAbsent(
                region.id(),
                region
            );

            if (previous != null) {
                throw new ValidationException("Duplicate region");
            }
        }

        Region get(String id) {
            Region region = regions.get(id);

            if (region == null) {
                throw new DomainException("Unknown region: " + id);
            }

            return region;
        }

        List<Region> activeRegions() {
            return regions.values()
                .stream()
                .filter(r -> r.status() == RegionStatus.ACTIVE)
                .sorted(Comparator.comparing(Region::id))
                .toList();
        }

        int count() {
            return regions.size();
        }
    }

    interface HealthCheck {
        boolean execute() throws Exception;
    }

    static final class DeploymentService {
        private final Map<String, Deployment> deployments =
            new ConcurrentHashMap<>();

        Deployment deploy(
            ServiceDefinition service,
            Region region,
            HealthCheck healthCheck
        ) {
            Objects.requireNonNull(service);
            Objects.requireNonNull(region);
            Objects.requireNonNull(healthCheck);

            if (region.status() != RegionStatus.ACTIVE) {
                throw new DeploymentException(
                    "Deployment blocked by regional state"
                );
            }

            String id = UUID.randomUUID().toString();

            Deployment pending = new Deployment(
                id,
                service.name(),
                region.id(),
                DeploymentStatus.PLANNED,
                Instant.now()
            );

            deployments.put(id, pending);

            try {
                boolean healthy = healthCheck.execute();

                Deployment completed = new Deployment(
                    id,
                    service.name(),
                    region.id(),
                    healthy
                        ? DeploymentStatus.DEPLOYED
                        : DeploymentStatus.ROLLED_BACK,
                    pending.createdAt()
                );

                deployments.put(id, completed);
                return completed;

            } catch (Exception exception) {
                Deployment failed = new Deployment(
                    id,
                    service.name(),
                    region.id(),
                    DeploymentStatus.ROLLED_BACK,
                    pending.createdAt()
                );

                deployments.put(id, failed);

                throw new DeploymentException(
                    "Deployment rolled back: " +
                    exception.getMessage()
                );
            }
        }

        List<Deployment> all() {
            return deployments.values()
                .stream()
                .sorted(Comparator.comparing(Deployment::createdAt))
                .toList();
        }
    }

    static final class ReliabilityService {
        private final SloPolicy policy;
        private final List<Double> latencies =
            Collections.synchronizedList(new ArrayList<>());

        private final AtomicLong requests = new AtomicLong();
        private final AtomicLong failures = new AtomicLong();

        ReliabilityService(SloPolicy policy) {
            this.policy = Objects.requireNonNull(policy);
        }

        void record(double latencyMs, boolean successful) {
            if (!Double.isFinite(latencyMs) || latencyMs < 0) {
                throw new ValidationException("Invalid latency");
            }

            requests.incrementAndGet();

            if (!successful) {
                failures.incrementAndGet();
            }

            latencies.add(latencyMs);
        }

        double availability() {
            long total = requests.get();

            if (total == 0) return 100;

            return (
                (double) (total - failures.get()) / total
            ) * 100;
        }

        double p95() {
            synchronized (latencies) {
                if (latencies.isEmpty()) return 0;

                List<Double> sorted = new ArrayList<>(latencies);
                Collections.sort(sorted);

                int index = (int) Math.ceil(
                    sorted.size() * 0.95
                ) - 1;

                return sorted.get(index);
            }
        }

        Map<String, Object> report() {
            double availability = availability();
            double latency = p95();
            double errorRate = 1 - availability / 100;

            Map<String, Object> result = new HashMap<>();

            result.put("requests", requests.get());
            result.put("failures", failures.get());
            result.put("availability", availability);
            result.put("p95LatencyMs", latency);
            result.put("errorRate", errorRate);
            result.put(
                "errorBudgetRemaining",
                Math.max(0, policy.errorBudget() - errorRate)
            );
            result.put(
                "healthy",
                availability >= policy.availabilityTarget() &&
                latency <= policy.latencyTargetMs()
            );

            return Map.copyOf(result);
        }
    }

    static final class OrganizationGovernance {
        private final Map<Responsibility, String> owners =
            new EnumMap<>(Responsibility.class);

        void assign(Responsibility responsibility, String team) {
            Objects.requireNonNull(responsibility);
            owners.put(responsibility, requireText(team, "Team"));
        }

        String owner(Responsibility responsibility) {
            String team = owners.get(responsibility);

            if (team == null) {
                throw new DomainException(
                    "No accountable team for " + responsibility
                );
            }

            return team;
        }

        Map<Responsibility, String> assignments() {
            return Map.copyOf(owners);
        }
    }

    static final class LocalizationService {
        private final RegionalRegistry registry;

        LocalizationService(RegionalRegistry registry) {
            this.registry = registry;
        }

        Map<String, String> configuration(String regionId) {
            Region region = registry.get(regionId);

            return Map.of(
                "country", region.country(),
                "currency", region.currency(),
                "language", region.language(),
                "timezone", region.timezone(),
                "dataResidency",
                Boolean.toString(region.dataResidencyRequired())
            );
        }
    }

    static final class BudgetPolicy {
        private final double monthlyBudget;
        private final double currentSpend;
        private final double hourlyReplicaCost;

        BudgetPolicy(
            double monthlyBudget,
            double currentSpend,
            double hourlyReplicaCost
        ) {
            if (
                monthlyBudget <= 0 ||
                currentSpend < 0 ||
                hourlyReplicaCost < 0
            ) {
                throw new ValidationException("Invalid budget");
            }

            this.monthlyBudget = monthlyBudget;
            this.currentSpend = currentSpend;
            this.hourlyReplicaCost = hourlyReplicaCost;
        }

        double projectedCost(List<ServiceDefinition> services) {
            int replicas = services.stream()
                .mapToInt(ServiceDefinition::replicas)
                .sum();

            return currentSpend +
                replicas * hourlyReplicaCost * 730;
        }

        boolean eligible(List<ServiceDefinition> services) {
            return projectedCost(services) <= monthlyBudget;
        }
    }

    static final class ScalingApplication {
        private final Map<String, ServiceDefinition> services =
            new ConcurrentHashMap<>();

        private final DemandForecastService forecast =
            new DemandForecastService();

        private final RegionalRegistry regions =
            new RegionalRegistry();

        private final DeploymentService deployments =
            new DeploymentService();

        private final ReliabilityService reliability =
            new ReliabilityService(
                new SloPolicy(99.9, 500, 0.001)
            );

        private final OrganizationGovernance organization =
            new OrganizationGovernance();

        private final LocalizationService localization =
            new LocalizationService(regions);

        private final BudgetPolicy budget =
            new BudgetPolicy(15000, 2500, 0.08);

        ScalingApplication() {
            registerService(new ServiceDefinition(
                "api", 3, 2, 20, 1000, 0.70, true
            ));

            registerService(new ServiceDefinition(
                "worker", 2, 1, 12, 500, 0.70, false
            ));

            registerService(new ServiceDefinition(
                "database", 2, 2, 8, 1500, 0.65, true
            ));

            regions.register(new Region(
                "india", "India", "INR", "en-IN",
                "Asia/Kolkata", RegionStatus.ACTIVE, true
            ));

            regions.register(new Region(
                "europe", "Germany", "EUR", "de-DE",
                "Europe/Berlin", RegionStatus.ACTIVE, false
            ));

            regions.register(new Region(
                "us", "United States", "USD", "en-US",
                "America/New_York", RegionStatus.ACTIVE, false
            ));

            organization.assign(
                Responsibility.PRODUCT, "Product Management"
            );
            organization.assign(
                Responsibility.INFRASTRUCTURE, "Platform Engineering"
            );
            organization.assign(
                Responsibility.OPERATIONS, "Operations"
            );
            organization.assign(
                Responsibility.SECURITY, "Security Engineering"
            );
            organization.assign(
                Responsibility.LOCALIZATION, "Regional Product Teams"
            );
            organization.assign(
                Responsibility.RELIABILITY, "SRE"
            );
        }

        private void registerService(ServiceDefinition service) {
            if (services.putIfAbsent(service.name(), service) != null) {
                throw new ValidationException("Duplicate service");
            }
        }

        ScalingDecision process(String serviceName, long requests) {
            ServiceDefinition service = services.get(serviceName);

            if (service == null) {
                throw new DomainException("Unknown service");
            }

            forecast.record(serviceName, requests);

            long projectedDemand = forecast.forecast(serviceName);

            return service.evaluate(projectedDemand);
        }

        void execute() {
            System.out.println(
                "PRODUCT SCALING: Global Commerce Platform"
            );

            for (long demand : List.of(
                1200L, 3500L, 8500L, 14000L, 2500L
            )) {
                ScalingDecision decision = process("api", demand);

                System.out.printf(
                    "%s | demand=%d | replicas=%d | capacity=%.0f | " +
                    "utilization=%.2f%% | action=%s%n",
                    decision.service(),
                    (long) decision.demand(),
                    decision.desiredReplicas(),
                    decision.capacity(),
                    decision.utilization(),
                    decision.action()
                );
            }

            reliability.record(120, true);
            reliability.record(180, true);
            reliability.record(650, false);
            reliability.record(200, true);
            reliability.record(300, true);

            Deployment deployment = deployments.deploy(
                services.get("api"),
                regions.get("india"),
                () -> true
            );

            System.out.println("\nDEPLOYMENT");
            System.out.println(deployment);

            System.out.println("\nREGIONAL CONFIGURATION");
            System.out.println(localization.configuration("india"));

            System.out.println("\nRELIABILITY");
            System.out.println(reliability.report());

            List<ServiceDefinition> serviceList =
                List.copyOf(services.values());

            System.out.println("\nBUDGET");
            System.out.println(
                "Projected monthly cost: " +
                budget.projectedCost(serviceList)
            );
            System.out.println(
                "Within budget: " + budget.eligible(serviceList)
            );

            System.out.println("\nORGANIZATION");
            organization.assignments().forEach(
                (responsibility, team) ->
                    System.out.println(responsibility + ": " + team)
            );

            System.out.println("\nACTIVE REGIONS");
            regions.activeRegions().forEach(System.out::println);
        }
    }

    private static String requireText(String value, String field) {
        if (value == null || value.isBlank()) {
            throw new ValidationException(field + " is required");
        }
        return value.trim();
    }

    public static void main(String[] args) {
        try {
            ScalingApplication application = new ScalingApplication();
            application.execute();
        } catch (DomainException exception) {
            System.err.println(
                "PRODUCT GOVERNANCE ERROR: " + exception.getMessage()
            );
            System.exit(1);
        }
    }
}
