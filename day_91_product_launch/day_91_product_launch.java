import java.time.LocalDate;
import java.time.Instant;
import java.util.*;
import java.util.stream.Collectors;

/**
 * Enterprise Product Launch Governance System
 *
 * Java 17
 * Standard library only.
 *
 * Implements product launch planning, dependency management,
 * stakeholder accountability, risk assessment, readiness gates,
 * approval workflows and release governance.
 */
public class ProductLaunchManager {

    enum LaunchState {
        PLANNING,
        IN_PROGRESS,
        READY,
        APPROVED,
        LAUNCHED,
        PAUSED,
        CANCELLED,
        ROLLED_BACK
    }

    enum TaskState {
        PENDING,
        RUNNING,
        COMPLETED,
        BLOCKED
    }

    enum GateState {
        PENDING,
        PASSED,
        FAILED
    }

    enum RiskSeverity {
        LOW,
        MEDIUM,
        HIGH,
        CRITICAL
    }

    enum Department {
        PRODUCT,
        ENGINEERING,
        SECURITY,
        MARKETING,
        SALES,
        OPERATIONS,
        CUSTOMER_SUPPORT,
        LEGAL
    }

    static class LaunchException extends RuntimeException {
        LaunchException(String message) {
            super(message);
        }
    }

    static class ValidationException extends LaunchException {
        ValidationException(String message) {
            super(message);
        }
    }

    static class PolicyException extends LaunchException {
        PolicyException(String message) {
            super(message);
        }
    }

    static class DependencyException extends LaunchException {
        DependencyException(String message) {
            super(message);
        }
    }

    record Stakeholder(
        String id,
        String name,
        Department department,
        String email,
        boolean authorizedApprover
    ) {
        Stakeholder {
            requireText(id, "Stakeholder ID");
            requireText(name, "Stakeholder name");
            Objects.requireNonNull(department);

            requireText(email, "Email");

            if (!email.matches("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$")) {
                throw new ValidationException("Invalid email address.");
            }
        }
    }

    record LaunchStrategy(
        String market,
        String positioning,
        String releaseModel,
        String targetSegment,
        int rolloutPercentage
    ) {
        LaunchStrategy {
            requireText(market, "Target market");
            requireText(positioning, "Positioning");
            requireText(releaseModel, "Release model");
            requireText(targetSegment, "Target segment");

            if (rolloutPercentage < 1 || rolloutPercentage > 100) {
                throw new ValidationException(
                    "Rollout percentage must be between 1 and 100."
                );
            }
        }
    }

    record LaunchPolicy(
        int minimumTaskCompletion,
        boolean blockHighRisks,
        boolean requireAllMandatoryGates,
        boolean requireAuthorizedApproval,
        boolean requireReleaseDate
    ) {
        LaunchPolicy {
            if (minimumTaskCompletion < 0 ||
                minimumTaskCompletion > 100) {
                throw new ValidationException(
                    "Invalid task completion threshold."
                );
            }
        }

        static LaunchPolicy strict() {
            return new LaunchPolicy(100, true, true, true, true);
        }
    }

    static final class LaunchTask {
        private final String id;
        private final String name;
        private final String ownerId;
        private final Department department;
        private final Set<String> dependencies;
        private final int priority;

        private TaskState state = TaskState.PENDING;
        private Instant completedAt;

        LaunchTask(
            String id,
            String name,
            String ownerId,
            Department department,
            Set<String> dependencies,
            int priority
        ) {
            this.id = requireText(id, "Task ID");
            this.name = requireText(name, "Task name");
            this.ownerId = requireText(ownerId, "Owner ID");

            this.department = Objects.requireNonNull(department);
            this.dependencies = Set.copyOf(dependencies);

            if (priority < 1 || priority > 5) {
                throw new ValidationException(
                    "Priority must be between 1 and 5."
                );
            }

            if (this.dependencies.contains(id)) {
                throw new DependencyException(
                    "A task cannot depend on itself."
                );
            }

            this.priority = priority;
        }

        String id() {
            return id;
        }

        String name() {
            return name;
        }

        String ownerId() {
            return ownerId;
        }

        Set<String> dependencies() {
            return dependencies;
        }

        TaskState state() {
            return state;
        }

        int priority() {
            return priority;
        }

        void start() {
            if (state == TaskState.COMPLETED) {
                throw new PolicyException(
                    "Completed tasks cannot be restarted."
                );
            }

            state = TaskState.RUNNING;
        }

        void complete() {
            if (state != TaskState.RUNNING) {
                throw new PolicyException(
                    "Task must be running before completion."
                );
            }

            state = TaskState.COMPLETED;
            completedAt = Instant.now();
        }
    }

    static final class Risk {
        private final String id;
        private final String description;
        private final String mitigation;
        private final String ownerId;
        private final int probability;
        private final int impact;

        private boolean resolved;
        private String resolution;

        Risk(
            String id,
            String description,
            String mitigation,
            String ownerId,
            int probability,
            int impact
        ) {
            this.id = requireText(id, "Risk ID");
            this.description = requireText(
                description, "Risk description"
            );
            this.mitigation = requireText(mitigation, "Mitigation");
            this.ownerId = requireText(ownerId, "Risk owner");

            if (probability < 1 || probability > 5 ||
                impact < 1 || impact > 5) {
                throw new ValidationException(
                    "Probability and impact must be between 1 and 5."
                );
            }

            this.probability = probability;
            this.impact = impact;
        }

        int score() {
            return probability * impact;
        }

        RiskSeverity severity() {
            int score = score();

            if (score >= 20) return RiskSeverity.CRITICAL;
            if (score >= 12) return RiskSeverity.HIGH;
            if (score >= 6) return RiskSeverity.MEDIUM;

            return RiskSeverity.LOW;
        }

        void resolve(String resolution) {
            this.resolution = requireText(resolution, "Resolution");
            this.resolved = true;
        }

        boolean resolved() {
            return resolved;
        }

        String id() {
            return id;
        }
    }

    interface GateEvaluator {
        GateResult evaluate(LaunchContext context);
    }

    record GateResult(
        boolean passed,
        String evidence
    ) {
        GateResult {
            requireText(evidence, "Gate evidence");
        }
    }

    static final class ReadinessGate {
        private final String id;
        private final String name;
        private final boolean mandatory;
        private final GateEvaluator evaluator;

        private GateState state = GateState.PENDING;
        private String evidence;

        ReadinessGate(
            String id,
            String name,
            boolean mandatory,
            GateEvaluator evaluator
        ) {
            this.id = requireText(id, "Gate ID");
            this.name = requireText(name, "Gate name");
            this.mandatory = mandatory;
            this.evaluator = Objects.requireNonNull(evaluator);
        }

        void evaluate(LaunchContext context) {
            try {
                GateResult result = evaluator.evaluate(context);

                state = result.passed()
                    ? GateState.PASSED
                    : GateState.FAILED;

                evidence = result.evidence();

            } catch (RuntimeException exception) {
                state = GateState.FAILED;
                evidence = exception.getMessage() == null
                    ? "Gate evaluation failed"
                    : exception.getMessage();
            }
        }

        String id() {
            return id;
        }

        String name() {
            return name;
        }

        boolean mandatory() {
            return mandatory;
        }

        GateState state() {
            return state;
        }

        String evidence() {
            return evidence;
        }
    }

    record LaunchContext(
        String product,
        Map<String, LaunchTask> tasks,
        Map<String, Risk> risks,
        LaunchStrategy strategy
    ) {}

    record ReadinessReport(
        boolean ready,
        double taskCompletion,
        List<String> incompleteTasks,
        List<String> unresolvedHighRisks,
        List<String> failedGates
    ) {
        ReadinessReport {
            incompleteTasks = List.copyOf(incompleteTasks);
            unresolvedHighRisks = List.copyOf(unresolvedHighRisks);
            failedGates = List.copyOf(failedGates);
        }
    }

    static final class AuditEvent {
        private final Instant timestamp;
        private final String action;
        private final String details;

        AuditEvent(String action, String details) {
            this.timestamp = Instant.now();
            this.action = action;
            this.details = details;
        }

        @Override
        public String toString() {
            return timestamp + " | " + action + " | " + details;
        }
    }

    static final class ProductLaunch {
        private final String product;
        private final LocalDate releaseDate;
        private final LaunchStrategy strategy;
        private final LaunchPolicy policy;

        private LaunchState state = LaunchState.PLANNING;

        private final Map<String, Stakeholder> stakeholders =
            new LinkedHashMap<>();

        private final Map<String, LaunchTask> tasks =
            new LinkedHashMap<>();

        private final Map<String, Risk> risks =
            new LinkedHashMap<>();

        private final Map<String, ReadinessGate> gates =
            new LinkedHashMap<>();

        private final List<AuditEvent> auditLog =
            new ArrayList<>();

        ProductLaunch(
            String product,
            LocalDate releaseDate,
            LaunchStrategy strategy,
            LaunchPolicy policy
        ) {
            this.product = requireText(product, "Product");
            this.releaseDate = Objects.requireNonNull(releaseDate);
            this.strategy = Objects.requireNonNull(strategy);
            this.policy = Objects.requireNonNull(policy);
        }

        private void record(String action, String details) {
            auditLog.add(new AuditEvent(action, details));
        }

        private void requireState(LaunchState... allowed) {
            if (!EnumSet.copyOf(Arrays.asList(allowed)).contains(state)) {
                throw new PolicyException(
                    "Invalid state transition from " + state
                );
            }
        }

        void addStakeholder(Stakeholder stakeholder) {
            if (stakeholders.putIfAbsent(
                stakeholder.id(), stakeholder
            ) != null) {
                throw new ValidationException("Duplicate stakeholder.");
            }

            record("STAKEHOLDER_ADDED", stakeholder.name());
        }

        void addTask(LaunchTask task) {
            requireState(
                LaunchState.PLANNING,
                LaunchState.IN_PROGRESS
            );

            if (!stakeholders.containsKey(task.ownerId())) {
                throw new ValidationException("Unknown task owner.");
            }

            if (tasks.containsKey(task.id())) {
                throw new ValidationException("Duplicate task.");
            }

            tasks.put(task.id(), task);

            try {
                executionOrder();
            } catch (RuntimeException exception) {
                tasks.remove(task.id());
                throw exception;
            }

            record("TASK_ADDED", task.name());
        }

        List<String> executionOrder() {
            Map<String, Integer> indegree = new HashMap<>();
            Map<String, List<String>> graph = new HashMap<>();

            tasks.keySet().forEach(id -> {
                indegree.put(id, 0);
                graph.put(id, new ArrayList<>());
            });

            for (LaunchTask task : tasks.values()) {
                for (String dependency : task.dependencies()) {
                    if (!tasks.containsKey(dependency)) {
                        throw new DependencyException(
                            "Unknown dependency: " + dependency
                        );
                    }

                    graph.get(dependency).add(task.id());

                    indegree.put(
                        task.id(),
                        indegree.get(task.id()) + 1
                    );
                }
            }

            PriorityQueue<String> queue = new PriorityQueue<>();

            indegree.forEach((id, degree) -> {
                if (degree == 0) {
                    queue.add(id);
                }
            });

            List<String> result = new ArrayList<>();

            while (!queue.isEmpty()) {
                String current = queue.poll();
                result.add(current);

                for (String dependent : graph.get(current)) {
                    int remaining = indegree.merge(
                        dependent, -1, Integer::sum
                    );

                    if (remaining == 0) {
                        queue.add(dependent);
                    }
                }
            }

            if (result.size() != tasks.size()) {
                throw new DependencyException(
                    "Circular task dependency detected."
                );
            }

            return List.copyOf(result);
        }

        void executeTask(String id) {
            requireState(
                LaunchState.PLANNING,
                LaunchState.IN_PROGRESS
            );

            LaunchTask task = tasks.get(id);

            if (task == null) {
                throw new ValidationException("Unknown task.");
            }

            for (String dependency : task.dependencies()) {
                if (tasks.get(dependency).state() != TaskState.COMPLETED) {
                    throw new DependencyException(
                        "Dependency not completed: " + dependency
                    );
                }
            }

            task.start();
            state = LaunchState.IN_PROGRESS;

            record("TASK_STARTED", task.name());

            // A real deployment service would execute external work here.
            task.complete();

            record("TASK_COMPLETED", task.name());
        }

        void addRisk(Risk risk) {
            if (!stakeholders.containsKey(risk.ownerId)) {
                throw new ValidationException("Unknown risk owner.");
            }

            if (risks.putIfAbsent(risk.id(), risk) != null) {
                throw new ValidationException("Duplicate risk.");
            }

            record("RISK_REGISTERED", risk.id());
        }

        void resolveRisk(String id, String resolution) {
            Risk risk = risks.get(id);

            if (risk == null) {
                throw new ValidationException("Unknown risk.");
            }

            risk.resolve(resolution);
            record("RISK_RESOLVED", id);
        }

        void addGate(ReadinessGate gate) {
            if (gates.putIfAbsent(gate.id(), gate) != null) {
                throw new ValidationException("Duplicate gate.");
            }
        }

        ReadinessReport evaluateReadiness() {
            requireState(
                LaunchState.PLANNING,
                LaunchState.IN_PROGRESS
            );

            List<String> incompleteTasks = tasks.values().stream()
                .filter(task -> task.state() != TaskState.COMPLETED)
                .map(LaunchTask::id)
                .toList();

            long completed = tasks.values().stream()
                .filter(task -> task.state() == TaskState.COMPLETED)
                .count();

            double completion = tasks.isEmpty()
                ? 0.0
                : completed * 100.0 / tasks.size();

            List<String> unresolvedHighRisks = risks.values().stream()
                .filter(risk -> !risk.resolved())
                .filter(risk ->
                    risk.severity() == RiskSeverity.HIGH ||
                    risk.severity() == RiskSeverity.CRITICAL
                )
                .map(Risk::id)
                .toList();

            LaunchContext context = new LaunchContext(
                product,
                Collections.unmodifiableMap(tasks),
                Collections.unmodifiableMap(risks),
                strategy
            );

            gates.values().forEach(gate -> gate.evaluate(context));

            List<String> failedGates = gates.values().stream()
                .filter(ReadinessGate::mandatory)
                .filter(gate -> gate.state() != GateState.PASSED)
                .map(ReadinessGate::name)
                .toList();

            boolean ready =
                completion >= policy.minimumTaskCompletion() &&
                incompleteTasks.isEmpty() &&
                (!policy.blockHighRisks() ||
                    unresolvedHighRisks.isEmpty()) &&
                (!policy.requireAllMandatoryGates() ||
                    failedGates.isEmpty());

            if (ready) {
                state = LaunchState.READY;
            }

            return new ReadinessReport(
                ready,
                completion,
                incompleteTasks,
                unresolvedHighRisks,
                failedGates
            );
        }

        void approve(String stakeholderId) {
            requireState(LaunchState.READY);

            Stakeholder approver = stakeholders.get(stakeholderId);

            if (approver == null ||
                (policy.requireAuthorizedApproval() &&
                    !approver.authorizedApprover())) {
                throw new PolicyException(
                    "Authorized launch approver required."
                );
            }

            state = LaunchState.APPROVED;
            record("LAUNCH_APPROVED", approver.name());
        }

        void launch() {
            requireState(LaunchState.APPROVED);

            if (policy.requireReleaseDate() &&
                LocalDate.now().isBefore(releaseDate)) {
                throw new PolicyException(
                    "Scheduled release date has not arrived."
                );
            }

            state = LaunchState.LAUNCHED;
            record("PRODUCT_LAUNCHED", product);
        }

        void pause(String reason) {
            requireState(
                LaunchState.IN_PROGRESS,
                LaunchState.READY,
                LaunchState.APPROVED,
                LaunchState.LAUNCHED
            );

            state = LaunchState.PAUSED;
            record("LAUNCH_PAUSED", requireText(reason, "Reason"));
        }

        void rollback(String reason) {
            requireState(LaunchState.LAUNCHED);

            state = LaunchState.ROLLED_BACK;
            record("ROLLBACK", requireText(reason, "Reason"));
        }

        void printReport(ReadinessReport readiness) {
            System.out.println("\n========== LAUNCH REPORT ==========");
            System.out.println("Product: " + product);
            System.out.println("Market: " + strategy.market());
            System.out.println("Release model: " + strategy.releaseModel());
            System.out.println("State: " + state);
            System.out.printf(
                Locale.ROOT,
                "Task completion: %.2f%%%n",
                readiness.taskCompletion()
            );

            System.out.println("\nTASKS");

            tasks.values().forEach(task ->
                System.out.println(
                    task.id() + " | " +
                    task.name() + " | " +
                    task.state()
                )
            );

            System.out.println("\nRISKS");

            risks.values().forEach(risk ->
                System.out.println(
                    risk.id() + " | " +
                    risk.severity() + " | " +
                    "Score=" + risk.score() + " | " +
                    "Resolved=" + risk.resolved()
                )
            );

            System.out.println("\nREADINESS GATES");

            gates.values().forEach(gate ->
                System.out.println(
                    gate.name() + " | " +
                    gate.state() + " | " +
                    gate.evidence()
                )
            );

            System.out.println("\nAUDIT EVENTS");

            auditLog.forEach(System.out::println);

            System.out.println("===================================");
        }
    }

    private static String requireText(String value, String field) {
        if (value == null || value.isBlank()) {
            throw new ValidationException(field + " is required.");
        }

        return value.trim();
    }

    public static void main(String[] args) {
        try {
            LaunchStrategy strategy = new LaunchStrategy(
                "India",
                "Enterprise analytics platform",
                "Phased B2B release",
                "Mid-sized enterprises",
                25
            );

            ProductLaunch launch = new ProductLaunch(
                "MarketPrism Analytics",
                LocalDate.now(),
                strategy,
                LaunchPolicy.strict()
            );

            launch.addStakeholder(new Stakeholder(
                "P1", "Product Director",
                Department.PRODUCT,
                "director@example.com", true
            ));

            launch.addStakeholder(new Stakeholder(
                "E1", "Engineering Lead",
                Department.ENGINEERING,
                "engineering@example.com", false
            ));

            launch.addStakeholder(new Stakeholder(
                "S1", "Security Lead",
                Department.SECURITY,
                "security@example.com", false
            ));

            launch.addStakeholder(new Stakeholder(
                "M1", "Marketing Lead",
                Department.MARKETING,
                "marketing@example.com", false
            ));

            launch.addTask(new LaunchTask(
                "T1", "Approve product scope", "P1",
                Department.PRODUCT, Set.of(), 1
            ));

            launch.addTask(new LaunchTask(
                "T2", "Deploy production environment", "E1",
                Department.ENGINEERING, Set.of("T1"), 1
            ));

            launch.addTask(new LaunchTask(
                "T3", "Complete security assessment", "S1",
                Department.SECURITY, Set.of("T2"), 1
            ));

            launch.addTask(new LaunchTask(
                "T4", "Prepare marketing campaign", "M1",
                Department.MARKETING, Set.of("T1"), 2
            ));

            launch.addTask(new LaunchTask(
                "T5", "Validate customer support", "P1",
                Department.CUSTOMER_SUPPORT,
                Set.of("T3", "T4"), 1
            ));

            launch.addRisk(new Risk(
                "R1",
                "Unexpected production traffic",
                "Load testing and autoscaling",
                "E1",
                3,
                4
            ));

            launch.addRisk(new Risk(
                "R2",
                "Unauthorized customer data access",
                "Encryption and access reviews",
                "S1",
                2,
                5
            ));

            launch.addGate(new ReadinessGate(
                "G1",
                "Technical readiness",
                true,
                context -> new GateResult(
                    context.tasks().values().stream()
                        .allMatch(task ->
                            task.state() == TaskState.COMPLETED
                        ),
                    "All technical and operational tasks completed."
                )
            ));

            launch.addGate(new ReadinessGate(
                "G2",
                "Security readiness",
                true,
                context -> new GateResult(
                    context.risks().values().stream()
                        .filter(risk -> risk.ownerId.equals("S1"))
                        .allMatch(Risk::resolved),
                    "Security-owned risks reviewed."
                )
            ));

            launch.addGate(new ReadinessGate(
                "G3",
                "Marketing readiness",
                true,
                context -> new GateResult(
                    true,
                    "Campaign materials and messaging approved."
                )
            ));

            System.out.println("DEPENDENCY EXECUTION ORDER");

            List<String> order = launch.executionOrder();

            System.out.println(
                order.stream().collect(Collectors.joining(" -> "))
            );

            for (String taskId : order) {
                launch.executeTask(taskId);
            }

            launch.resolveRisk(
                "R1",
                "Load testing passed and autoscaling verified."
            );

            launch.resolveRisk(
                "R2",
                "Security review completed successfully."
            );

            ReadinessReport readiness = launch.evaluateReadiness();

            System.out.println("\nREADINESS RESULT");
            System.out.println(readiness);

            if (!readiness.ready()) {
                throw new PolicyException(
                    "Mandatory readiness conditions were not met."
                );
            }

            launch.approve("P1");
            launch.launch();

            launch.printReport(readiness);

            // Unauthorized approval is rejected.
            try {
                launch.approve("E1");
            } catch (PolicyException exception) {
                System.out.println(
                    "\nEXPECTED POLICY FAILURE: " +
                    exception.getMessage()
                );
            }

            // Invalid state transition is rejected.
            try {
                launch.launch();
            } catch (PolicyException exception) {
                System.out.println(
                    "EXPECTED STATE FAILURE: " +
                    exception.getMessage()
                );
            }

        } catch (LaunchException exception) {
            System.err.println(
                "PRODUCT LAUNCH ERROR: " + exception.getMessage()
            );
            System.exitCode = 1;
        }
    }
}
