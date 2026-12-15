"""
ML Product Management Lifecycle
Training, validation, inference, metrics, deployment, and monitoring.

Dependencies: Python 3 standard library only.
Run: python ml_product_management.py
"""

import math
import json
import sys
from dataclasses import dataclass, asdict
from typing import List, Dict, Tuple


@dataclass
class Sample:
    sample_id: int
    features: Tuple[float, float]
    label: int


@dataclass
class Metrics:
    accuracy: float
    precision: float
    recall: float
    f1_score: float
    true_positive: int
    true_negative: int
    false_positive: int
    false_negative: int


class MLProductManager:
    def __init__(
        self,
        learning_rate: float = 0.5,
        epochs: int = 500,
        deployment_threshold: float = 0.80
    ):
        if not 0 < learning_rate <= 1:
            raise ValueError("Learning rate must be between 0 and 1.")

        if epochs <= 0 or epochs > 100000:
            raise ValueError("Epochs must be between 1 and 100000.")

        if not 0 <= deployment_threshold <= 1:
            raise ValueError("Invalid deployment threshold.")

        self.learning_rate = learning_rate
        self.epochs = epochs
        self.deployment_threshold = deployment_threshold

        self.weights = [0.0, 0.0]
        self.bias = 0.0
        self.trained = False
        self.deployed = False
        self.training_loss = None
        self.validation_metrics = None
        self.version = "1.0.0"

    @staticmethod
    def generate_data(start: int, end: int) -> List[Sample]:
        data = []

        for i in range(start, end):
            x1 = (i % 10) / 10.0
            x2 = ((i * 7) % 11) / 10.0

            label = int(1.4 * x1 + 0.9 * x2 > 1.0)

            data.append(
                Sample(
                    sample_id=i,
                    features=(x1, x2),
                    label=label
                )
            )

        return data

    @staticmethod
    def validate_data(data: List[Sample]) -> None:
        if not data:
            raise ValueError("Dataset cannot be empty.")

        identifiers = set()

        for sample in data:
            if sample.sample_id in identifiers:
                raise ValueError("Duplicate sample identifier.")

            identifiers.add(sample.sample_id)

            if len(sample.features) != 2:
                raise ValueError("Exactly two features are required.")

            if not all(math.isfinite(x) for x in sample.features):
                raise ValueError("Features must be finite numbers.")

            if sample.label not in (0, 1):
                raise ValueError("Labels must be binary.")

    @staticmethod
    def sigmoid(value: float) -> float:
        if value >= 0:
            z = math.exp(-min(value, 700))
            return 1.0 / (1.0 + z)

        z = math.exp(max(value, -700))
        return z / (1.0 + z)

    def predict_probability(self, features: Tuple[float, float]) -> float:
        if not self.trained:
            raise RuntimeError("Model has not been trained.")

        if len(features) != 2:
            raise ValueError("Exactly two features are required.")

        if not all(math.isfinite(x) for x in features):
            raise ValueError("Features must be finite.")

        score = (
            self.weights[0] * features[0]
            + self.weights[1] * features[1]
            + self.bias
        )

        return self.sigmoid(score)

    def predict(self, features: Tuple[float, float]) -> int:
        return int(self.predict_probability(features) >= 0.5)

    def train(self, training_data: List[Sample]) -> None:
        self.validate_data(training_data)

        self.weights = [0.0, 0.0]
        self.bias = 0.0

        count = len(training_data)

        for _ in range(self.epochs):
            gradients = [0.0, 0.0]
            bias_gradient = 0.0

            for sample in training_data:
                probability = self.sigmoid(
                    self.weights[0] * sample.features[0]
                    + self.weights[1] * sample.features[1]
                    + self.bias
                )

                error = probability - sample.label

                for j in range(2):
                    gradients[j] += error * sample.features[j]

                bias_gradient += error

            for j in range(2):
                self.weights[j] -= (
                    self.learning_rate * gradients[j] / count
                )

            self.bias -= self.learning_rate * bias_gradient / count

        self.training_loss = self.calculate_loss(training_data)
        self.trained = True

    def calculate_loss(self, data: List[Sample]) -> float:
        epsilon = 1e-12
        total_loss = 0.0

        for sample in data:
            probability = self.predict_probability(sample.features)
            probability = min(max(probability, epsilon), 1 - epsilon)

            total_loss -= (
                sample.label * math.log(probability)
                + (1 - sample.label) * math.log(1 - probability)
            )

        return total_loss / len(data)

    def evaluate(self, data: List[Sample]) -> Metrics:
        self.validate_data(data)

        tp = tn = fp = fn = 0

        for sample in data:
            prediction = self.predict(sample.features)

            if prediction == 1 and sample.label == 1:
                tp += 1
            elif prediction == 0 and sample.label == 0:
                tn += 1
            elif prediction == 1 and sample.label == 0:
                fp += 1
            else:
                fn += 1

        total = tp + tn + fp + fn

        accuracy = (tp + tn) / total
        precision = tp / (tp + fp) if tp + fp else 0.0
        recall = tp / (tp + fn) if tp + fn else 0.0

        f1 = (
            2 * precision * recall / (precision + recall)
            if precision + recall else 0.0
        )

        return Metrics(
            accuracy, precision, recall, f1, tp, tn, fp, fn
        )

    def deploy(self, metrics: Metrics) -> bool:
        if not self.trained:
            raise RuntimeError("Cannot deploy an untrained model.")

        self.validation_metrics = metrics

        self.deployed = (
            metrics.accuracy >= self.deployment_threshold
            and metrics.f1_score >= self.deployment_threshold
        )

        return self.deployed

    def inference(self, features: Tuple[float, float]) -> Dict:
        if not self.deployed:
            raise RuntimeError("Model is not deployed.")

        probability = self.predict_probability(features)

        return {
            "prediction": int(probability >= 0.5),
            "probability": round(probability, 6),
            "model_version": self.version
        }

    def monitor(self, data: List[Sample]) -> Dict:
        if not self.deployed:
            raise RuntimeError("Monitoring requires a deployed model.")

        metrics = self.evaluate(data)
        loss = self.calculate_loss(data)

        alerts = []

        if metrics.accuracy < self.deployment_threshold:
            alerts.append("Accuracy below deployment threshold.")

        if metrics.f1_score < self.deployment_threshold:
            alerts.append("F1 score below deployment threshold.")

        return {
            "accuracy": round(metrics.accuracy, 4),
            "precision": round(metrics.precision, 4),
            "recall": round(metrics.recall, 4),
            "f1_score": round(metrics.f1_score, 4),
            "log_loss": round(loss, 6),
            "alerts": alerts,
            "status": "HEALTHY" if not alerts else "WARNING"
        }

    def report(self) -> Dict:
        return {
            "model_version": self.version,
            "weights": self.weights,
            "bias": self.bias,
            "training_loss": self.training_loss,
            "deployed": self.deployed,
            "validation_metrics": (
                asdict(self.validation_metrics)
                if self.validation_metrics else None
            )
        }


def main():
    try:
        manager = MLProductManager()

        training_data = manager.generate_data(0, 30)
        validation_data = manager.generate_data(30, 40)
        monitoring_data = manager.generate_data(40, 50)

        print("\n=== ML PRODUCT MANAGEMENT ===")

        print("\n1. Training")
        manager.train(training_data)
        print("Training loss:", round(manager.training_loss, 6))

        print("\n2. Validation")
        validation_metrics = manager.evaluate(validation_data)
        print(json.dumps(asdict(validation_metrics), indent=2))

        print("\n3. Deployment")
        deployed = manager.deploy(validation_metrics)
        print("Deployment:", "APPROVED" if deployed else "REJECTED")

        if not deployed:
            return

        print("\n4. Inference")
        print(json.dumps(
            manager.inference((0.8, 0.7)),
            indent=2
        ))

        print("\n5. Production Monitoring")
        monitoring = manager.monitor(monitoring_data)
        print(json.dumps(monitoring, indent=2))

        print("\n6. Model Report")
        print(json.dumps(manager.report(), indent=2))

    except (ValueError, RuntimeError) as error:
        print("ERROR:", error, file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
