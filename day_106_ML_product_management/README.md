# ML Product Management Lifecycle

## 1. Project Overview

This project implements a complete Machine Learning Product Management lifecycle using five independent implementations:

1. Python 3
2. JavaScript (Node.js)
3. C++17
4. Java 17
5. PostgreSQL

The project demonstrates how an ML product moves from model development to production deployment and continuous monitoring.

The application implements a binary classification system using logistic regression.

The objective is to demonstrate the technical and operational responsibilities involved in managing a machine learning product.

## 2. Problem Statement

Develop a machine learning product management system that supports:

- Training datasets and model development.
- Training and validation separation.
- Logistic regression optimization.
- Model inference.
- Classification performance evaluation.
- Deployment approval based on measurable criteria.
- Production prediction logging.
- Model performance monitoring.
- Automated monitoring alerts.
- Model version management.

The system must prevent an untrained or unapproved model from performing production inference.

## 3. ML Product Lifecycle

The implementation follows six stages.

### Stage 1: Data Preparation

The application generates a deterministic synthetic binary classification dataset.

Each sample contains:

- Sample ID.
- Feature X1.
- Feature X2.
- Actual classification label.
- Dataset assignment.

The classification rule is:

    y = 1 if (1.4 * X1 + 0.9 * X2) > 1.0
    y = 0 otherwise

The dataset is divided into three independent groups:

| Dataset | Records | Purpose |
|---------|---------|---------|
| Training | 30 | Model optimization |
| Validation | 10 | Deployment evaluation |
| Monitoring | 10 | Production monitoring |

The dataset is intentionally small to make the implementations easy to execute and understand.

### Stage 2: Model Training

The model uses binary logistic regression.

The prediction probability is calculated using:

    z = w1 * X1 + w2 * X2 + b

    P(y=1) = 1 / (1 + exp(-z))

Where:

- w1 = First feature weight.
- w2 = Second feature weight.
- b = Bias.
- z = Linear prediction score.

The weights are initialized to zero.

Training uses batch gradient descent.

The binary cross-entropy loss function is:

    Loss = -1/N * SUM[
        y * log(p) + (1-y) * log(1-p)
    ]

The gradient calculations are:

    dw1 = SUM((p-y) * X1) / N

    dw2 = SUM((p-y) * X2) / N

    db = SUM(p-y) / N

Parameter updates:

    w1 = w1 - learning_rate * dw1

    w2 = w2 - learning_rate * dw2

    b = b - learning_rate * db

Default training configuration:

| Parameter | Value |
|-----------|-------|
| Algorithm | Logistic Regression |
| Learning rate | 0.5 |
| Epochs | 500 |
| Initial weights | 0 |
| Initial bias | 0 |
| Prediction threshold | 0.5 |

### Stage 3: Model Validation

The validation dataset is kept separate from the training dataset.

The application calculates:

**Accuracy**

    Accuracy = (TP + TN) / (TP + TN + FP + FN)

**Precision**

    Precision = TP / (TP + FP)

**Recall**

    Recall = TP / (TP + FN)

**F1 Score**

    F1 = 2 * Precision * Recall / (Precision + Recall)

**Log Loss**

Measures the quality of predicted probabilities rather than only the final classification.

The implementation also calculates the confusion matrix:

- True Positive (TP).
- True Negative (TN).
- False Positive (FP).
- False Negative (FN).

Zero-denominator cases return zero for precision, recall, or F1 as appropriate.

### Stage 4: Model Deployment

Deployment is controlled by two validation conditions.

    Accuracy >= 0.80

    F1 Score >= 0.80

Both conditions must pass.

Possible model states:

| Status | Description |
|--------|-------------|
| CREATED | Model registered |
| TRAINED | Training completed |
| APPROVED | Deployment criteria satisfied |
| REJECTED | Validation criteria failed |

An unapproved model cannot perform production inference.

The deployment threshold is configurable.

### Stage 5: Model Inference

The deployed model receives two numerical features.

Example:

    X1 = 0.8
    X2 = 0.7

The model calculates a probability and converts it into a binary prediction.

    Prediction = 1 if probability >= 0.5
    Prediction = 0 otherwise

The inference result contains:

- Predicted class.
- Prediction probability.
- Model version.

The PostgreSQL implementation also stores each inference request in the prediction log.

### Stage 6: Production Monitoring

The monitoring component evaluates a separate monitoring dataset.

It calculates:

- Accuracy.
- Precision.
- Recall.
- F1 Score.
- Log Loss.

An alert is generated if:

    Accuracy < Deployment Threshold

or

    F1 Score < Deployment Threshold

Monitoring states:

| Status | Meaning |
|--------|---------|
| HEALTHY | Performance satisfies configured thresholds |
| WARNING | One or more performance thresholds have failed |

Monitoring is an important part of ML product management because model performance can change after deployment.

A production system should also monitor:

- Data quality.
- Feature distribution changes.
- Prediction distribution changes.
- Concept drift.
- Data drift.
- Prediction latency.
- Throughput.
- Infrastructure availability.
- Error rates.
- Resource consumption.
- Model version consistency.

The current implementation monitors labeled batch performance. It does not claim to implement a complete statistical drift detection system.

## 4. Project Architecture

The logical architecture is:

    DATA GENERATION
          |
          v
    DATA VALIDATION
          |
          v
    TRAINING DATASET
          |
          v
    MODEL TRAINING
          |
          v
    MODEL REGISTRY
          |
          v
    VALIDATION DATASET
          |
          v
    METRIC EVALUATION
          |
          v
    DEPLOYMENT GATE
          |
          +------ REJECTED
          |
          v
    APPROVED MODEL
          |
          v
    PRODUCTION INFERENCE
          |
          v
    PREDICTION LOGGING
          |
          v
    MODEL MONITORING
          |
          v
    ALERT GENERATION

## 5. File Structure

Recommended project structure:

    ml-product-management/
    |
    |-- python/
    |   |-- ml_product_management.py
    |
    |-- javascript/
    |   |-- ml_product_management.js
    |
    |-- cpp/
    |   |-- ml_product_management.cpp
    |
    |-- java/
    |   |-- MLProductManagement.java
    |
    |-- postgresql/
    |   |-- ml_product_management.sql
    |
    |-- README.md

Each implementation is independent and does not require the other programming languages.

## 6. Execution Instructions

### Python 3

Requirements:

- Python 3.9 or later.
- No external dependencies.

Execution:

    python ml_product_management.py

### JavaScript

Requirements:

- Node.js.
- Modern JavaScript runtime.

Execution:

    node ml_product_management.js

### C++17

Requirements:

- GCC or another C++17-compatible compiler.

Compile:

    g++ -std=c++17 -O2 -Wall -Wextra ml_product_management.cpp -o ml_product_management

Run on Linux:

    ./ml_product_management

Run on Windows:

    .\ml_product_management.exe

### Java 17

Requirements:

- JDK 17 or later.

Compile:

    javac MLProductManagement.java

Run:

    java MLProductManagement

### PostgreSQL

Requirements:

- PostgreSQL 14 or later.
- Permission to create schemas, tables, and PL/pgSQL functions.

Create database:

    createdb ml_management

Execute:

    psql -U postgres -d ml_management -f ml_product_management.sql

The SQL script creates its own schema, tables, functions, synthetic dataset, model, metrics, prediction records, and monitoring alerts.

## 7. PostgreSQL Database Design

The database uses six principal objects.

### samples

Stores training, validation, and monitoring records.

Important columns:

- sample_id
- x1
- x2
- actual_label
- dataset_type

### model_registry

Stores model configurations and model versions.

Important columns:

- model_id
- model_version
- weight_1
- weight_2
- bias
- training_loss
- learning_rate
- epochs
- deployment_threshold
- model_status

### model_metrics

Stores validation and monitoring results.

Important columns:

- model_id
- evaluation_type
- accuracy
- precision_score
- recall_score
- f1_score
- log_loss
- confusion matrix values

### prediction_log

Stores inference results.

Important columns:

- prediction_id
- model_id
- input features
- predicted_probability
- predicted_label
- predicted_at

### monitoring_alerts

Stores performance-related alerts.

Important columns:

- alert_id
- model_id
- alert_message
- severity
- created_at

### PostgreSQL functions

| Function | Responsibility |
|----------|----------------|
| sigmoid | Probability calculation |
| train_model | Model training |
| evaluate_model | Model evaluation |
| validate_and_deploy | Deployment approval |
| run_inference | Production inference |
| monitor_model | Performance monitoring |

## 8. Input Validation and Security

The implementations include the following safeguards:

1. Validate dataset availability.
2. Reject invalid feature vectors.
3. Reject non-finite numerical inputs.
4. Validate binary classification labels.
5. Reject duplicate sample identifiers.
6. Validate learning rate.
7. Validate epoch configuration.
8. Validate deployment thresholds.
9. Prevent inference before model training.
10. Prevent production inference before deployment approval.
11. Use numerically stable sigmoid calculations.
12. Protect logarithmic loss calculations against zero probabilities.
13. Use PostgreSQL constraints for data integrity.
14. Use parameterized SQL functions rather than dynamically constructed SQL statements.

For a production implementation, additional safeguards should include:

- Authentication and role-based access control.
- Encryption of sensitive datasets.
- Secrets management.
- Audit logging.
- Model artifact integrity verification.
- Signed model artifacts.
- Dataset lineage.
- Access-controlled model registries.
- Data retention policies.
- Secure API endpoints.
- Rate limiting.
- Deployment rollback procedures.

## 9. Performance and Complexity Analysis

Let:

- N = Number of training samples.
- V = Number of validation samples.
- M = Number of monitoring samples.
- E = Number of training epochs.
- F = Number of input features.

### Training Complexity

Batch gradient descent:

    O(E * N * F)

For this implementation:

    F = 2

Therefore:

    O(E * N)

Training memory complexity:

    O(N * F)

The dataset is stored in memory.

### Validation Complexity

Each sample requires one prediction.

    O(V * F)

### Inference Complexity

Each inference requires a weighted sum and sigmoid operation.

    O(F)

For a fixed number of features, inference is:

    O(1)

### Monitoring Complexity

Monitoring evaluates M records.

    O(M * F)

### Database Complexity

The PostgreSQL implementation processes records using indexed primary keys and sequential dataset scans.

The primary-key index supports individual sample identification.

For larger production datasets, additional indexes should be created according to actual query patterns.

## 10. Technical Limitations

This is an educational ML product management implementation, not a production-ready model serving platform.

The following limitations are intentional:

1. Logistic regression supports only two numerical features.
2. The dataset is synthetic.
3. Training uses batch gradient descent.
4. The model is stored as numerical parameters.
5. The deployment process is simulated.
6. Inference runs locally or through PostgreSQL functions.
7. Monitoring uses labeled observations.
8. There is no real-time feature store.
9. There is no distributed training.
10. There is no external model registry integration.
11. There is no containerized model serving API.
12. There is no automated rollback mechanism.

The monitoring component does not independently calculate population stability index, Kolmogorov-Smirnov statistics, or other statistical drift measures.

The implementations also do not provide identical numerical outputs across platforms as floating-point arithmetic can vary slightly between runtimes.

## 11. Recommended Production Extensions

The following improvements can extend the project into a more comprehensive ML product management platform.

### Data Management

- Apache Kafka.
- Apache Spark.
- Feature stores.
- Data validation pipelines.
- Dataset versioning.
- Data lineage.

### Model Development

- Scikit-learn.
- PyTorch.
- TensorFlow.
- XGBoost.
- Hyperparameter optimization.
- Experiment tracking.

### Model Registry

- MLflow Model Registry.
- Model artifact versioning.
- Model approval workflows.
- Model metadata management.

### Deployment

- FastAPI.
- Docker.
- Kubernetes.
- REST inference endpoints.
- Canary deployments.
- Blue-green deployments.
- Automated rollback.

### Monitoring

- Evidently AI.
- Prometheus.
- Grafana.
- OpenTelemetry.
- Statistical drift detection.
- Prediction latency monitoring.
- Model performance dashboards.

### CI/CD and MLOps

- GitHub Actions.
- GitLab CI/CD.
- Automated testing.
- Model validation gates.
- Automated deployment pipelines.
- Model governance documentation.

## 12. Testing and Validation Checklist

Before accepting an implementation, verify the following:

[ ] Training completes successfully.

[ ] Training loss is finite.

[ ] Validation uses a separate dataset.

[ ] Accuracy is calculated correctly.

[ ] Precision handles zero denominators.

[ ] Recall handles zero denominators.

[ ] F1 score handles zero denominators.

[ ] Confusion matrix values are correct.

[ ] Deployment requires successful validation.

[ ] Unapproved models cannot perform inference.

[ ] Inference returns a valid probability.

[ ] Prediction logging works in PostgreSQL.

[ ] Monitoring calculates performance metrics.

[ ] Monitoring generates alerts when thresholds fail.

[ ] Invalid numerical inputs are rejected.

[ ] Duplicate sample identifiers are rejected.

[ ] All implementations execute independently.

## 13. Key ML Product Management Concepts

This project demonstrates the relationship between model development and product operations.

| Concept | Practical responsibility |
|---------|--------------------------|
| Training | Build and optimize the model |
| Validation | Verify generalization performance |
| Inference | Generate predictions |
| Metrics | Measure model quality |
| Deployment | Approve and release a model |
| Monitoring | Track production performance |
| Model Registry | Manage model versions |
| Governance | Control model lifecycle and accountability |
| MLOps | Automate operational ML workflows |

## 14. Expected Learning Outcomes

After executing this project, the developer should understand:

1. How supervised machine learning training works.
2. How gradient descent optimizes model parameters.
3. Why training and validation datasets must be separated.
4. How classification metrics are calculated.
5. How deployment thresholds can control model releases.
6. How inference differs from training.
7. Why model versioning matters.
8. How production monitoring supports model reliability.
9. How database systems can support ML lifecycle management.
10. How ML product management connects machine learning engineering, deployment, governance, and business operations.

## 15. Final Project Objective

The primary objective is to demonstrate that machine learning product management is not limited to building an accurate model.

A complete ML product must support the entire lifecycle:

Data Preparation → Training → Validation → Model Approval → Deployment → Inference → Monitoring → Improvement.

The same underlying logistic regression lifecycle is implemented independently in Python, JavaScript, C++17, Java 17, and PostgreSQL.
