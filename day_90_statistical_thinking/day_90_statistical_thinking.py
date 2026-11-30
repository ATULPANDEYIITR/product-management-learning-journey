#!/usr/bin/env python3
"""
Statistical Thinking: A Practical Statistical Analysis System

Topics:
- Mean, median, mode and quantiles
- Population and sample variance
- Standard deviation and coefficient of variation
- Probability distributions
- Normal distribution and z-scores
- Confidence intervals
- Pearson and Spearman correlation
- Covariance
- Outlier detection
- Bootstrap confidence intervals
- Statistical validation and reproducibility

Python 3.10+
Standard-library implementation.
"""

from __future__ import annotations

import json
import math
import random
import statistics
from collections import Counter
from dataclasses import dataclass, asdict
from enum import Enum
from pathlib import Path
from typing import Sequence


class StatisticalError(Exception):
    """Base exception for statistical operations."""


class InsufficientDataError(StatisticalError):
    """Raised when a calculation requires more observations."""


class ValidationError(StatisticalError):
    """Raised when input data violates statistical constraints."""


class Distribution(Enum):
    NORMAL = "normal"
    UNIFORM = "uniform"
    BERNOULLI = "bernoulli"
    EXPONENTIAL = "exponential"


@dataclass(frozen=True)
class DescriptiveStatistics:
    count: int
    mean: float
    median: float
    mode: float | None
    minimum: float
    maximum: float
    range: float
    population_variance: float
    sample_variance: float | None
    population_std_dev: float
    sample_std_dev: float | None
    q1: float
    q3: float
    interquartile_range: float
    coefficient_of_variation: float | None


@dataclass(frozen=True)
class ConfidenceInterval:
    estimate: float
    lower: float
    upper: float
    confidence_level: float
    method: str


@dataclass(frozen=True)
class CorrelationResult:
    pearson: float
    covariance: float
    strength: str
    direction: str


class StatisticalAnalyzer:
    """Performs descriptive and inferential statistical calculations."""

    @staticmethod
    def validate(data: Sequence[float], minimum: int = 1) -> list[float]:
        if len(data) < minimum:
            raise InsufficientDataError(
                f"At least {minimum} observations are required."
            )

        values = [float(value) for value in data]

        if not all(math.isfinite(value) for value in values):
            raise ValidationError("Data must contain finite numeric values.")

        return values

    @staticmethod
    def quantile(data: Sequence[float], probability: float) -> float:
        values = sorted(StatisticalAnalyzer.validate(data))

        if not 0 <= probability <= 1:
            raise ValidationError("Probability must be between 0 and 1.")

        position = (len(values) - 1) * probability
        lower_index = math.floor(position)
        upper_index = math.ceil(position)

        if lower_index == upper_index:
            return values[lower_index]

        fraction = position - lower_index

        return (
            values[lower_index] * (1 - fraction)
            + values[upper_index] * fraction
        )

    @staticmethod
    def descriptive(data: Sequence[float]) -> DescriptiveStatistics:
        values = StatisticalAnalyzer.validate(data)
        count = len(values)

        mean = statistics.fmean(values)
        median = statistics.median(values)

        frequencies = Counter(values)
        maximum_frequency = max(frequencies.values())

        modes = [
            value for value, frequency in frequencies.items()
            if frequency == maximum_frequency
        ]

        mode = modes[0] if len(modes) == 1 else None

        population_variance = statistics.pvariance(values)
        sample_variance = (
            statistics.variance(values) if count >= 2 else None
        )

        population_std = math.sqrt(population_variance)
        sample_std = (
            math.sqrt(sample_variance)
            if sample_variance is not None else None
        )

        q1 = StatisticalAnalyzer.quantile(values, 0.25)
        q3 = StatisticalAnalyzer.quantile(values, 0.75)

        cv = (
            population_std / abs(mean) * 100
            if mean != 0 else None
        )

        return DescriptiveStatistics(
            count=count,
            mean=mean,
            median=median,
            mode=mode,
            minimum=min(values),
            maximum=max(values),
            range=max(values) - min(values),
            population_variance=population_variance,
            sample_variance=sample_variance,
            population_std_dev=population_std,
            sample_std_dev=sample_std,
            q1=q1,
            q3=q3,
            interquartile_range=q3 - q1,
            coefficient_of_variation=cv,
        )

    @staticmethod
    def covariance(
        x: Sequence[float],
        y: Sequence[float],
        sample: bool = True,
    ) -> float:
        x_values = StatisticalAnalyzer.validate(x, 2)
        y_values = StatisticalAnalyzer.validate(y, 2)

        if len(x_values) != len(y_values):
            raise ValidationError("Both variables must have equal lengths.")

        denominator = len(x_values) - (1 if sample else 0)

        mean_x = statistics.fmean(x_values)
        mean_y = statistics.fmean(y_values)

        return sum(
            (a - mean_x) * (b - mean_y)
            for a, b in zip(x_values, y_values)
        ) / denominator

    @staticmethod
    def pearson(
        x: Sequence[float],
        y: Sequence[float],
    ) -> CorrelationResult:
        x_values = StatisticalAnalyzer.validate(x, 2)
        y_values = StatisticalAnalyzer.validate(y, 2)

        if len(x_values) != len(y_values):
            raise ValidationError("Variables must have equal lengths.")

        mean_x = statistics.fmean(x_values)
        mean_y = statistics.fmean(y_values)

        dx = [value - mean_x for value in x_values]
        dy = [value - mean_y for value in y_values]

        sum_x = sum(value ** 2 for value in dx)
        sum_y = sum(value ** 2 for value in dy)

        if sum_x == 0 or sum_y == 0:
            raise ValidationError(
                "Correlation is undefined for a constant variable."
            )

        coefficient = sum(
            a * b for a, b in zip(dx, dy)
        ) / math.sqrt(sum_x * sum_y)

        coefficient = max(-1.0, min(1.0, coefficient))

        strength_value = abs(coefficient)

        if strength_value < 0.2:
            strength = "negligible"
        elif strength_value < 0.4:
            strength = "weak"
        elif strength_value < 0.6:
            strength = "moderate"
        elif strength_value < 0.8:
            strength = "strong"
        else:
            strength = "very strong"

        direction = (
            "positive" if coefficient > 0
            else "negative" if coefficient < 0
            else "none"
        )

        return CorrelationResult(
            pearson=coefficient,
            covariance=StatisticalAnalyzer.covariance(
                x_values, y_values
            ),
            strength=strength,
            direction=direction,
        )

    @staticmethod
    def spearman(
        x: Sequence[float],
        y: Sequence[float],
    ) -> float:
        x_values = StatisticalAnalyzer.validate(x, 2)
        y_values = StatisticalAnalyzer.validate(y, 2)

        if len(x_values) != len(y_values):
            raise ValidationError("Variables must have equal lengths.")

        def ranks(values: Sequence[float]) -> list[float]:
            ordered = sorted(
                enumerate(values), key=lambda item: item[1]
            )
            result = [0.0] * len(values)

            index = 0

            while index < len(ordered):
                end = index + 1

                while (
                    end < len(ordered)
                    and ordered[end][1] == ordered[index][1]
                ):
                    end += 1

                average_rank = (index + 1 + end) / 2

                for position in range(index, end):
                    result[ordered[position][0]] = average_rank

                index = end

            return result

        return StatisticalAnalyzer.pearson(
            ranks(x_values), ranks(y_values)
        ).pearson

    @staticmethod
    def z_score(value: float, mean: float, std_dev: float) -> float:
        if not all(math.isfinite(v) for v in (value, mean, std_dev)):
            raise ValidationError("All inputs must be finite.")

        if std_dev <= 0:
            raise ValidationError("Standard deviation must be positive.")

        return (value - mean) / std_dev

    @staticmethod
    def normal_pdf(
        value: float,
        mean: float = 0.0,
        std_dev: float = 1.0,
    ) -> float:
        if std_dev <= 0:
            raise ValidationError("Standard deviation must be positive.")

        z = (value - mean) / std_dev

        return (
            math.exp(-0.5 * z * z)
            / (std_dev * math.sqrt(2 * math.pi))
        )

    @staticmethod
    def normal_cdf(
        value: float,
        mean: float = 0.0,
        std_dev: float = 1.0,
    ) -> float:
        if std_dev <= 0:
            raise ValidationError("Standard deviation must be positive.")

        z = (value - mean) / (std_dev * math.sqrt(2))

        return 0.5 * (1 + math.erf(z))

    @staticmethod
    def exponential_pdf(value: float, rate: float) -> float:
        if rate <= 0:
            raise ValidationError("Rate must be positive.")

        return rate * math.exp(-rate * value) if value >= 0 else 0.0

    @staticmethod
    def uniform_pdf(
        value: float,
        lower: float,
        upper: float,
    ) -> float:
        if lower >= upper:
            raise ValidationError("Lower bound must be below upper bound.")

        return 1 / (upper - lower) if lower <= value <= upper else 0.0

    @staticmethod
    def confidence_interval_normal(
        data: Sequence[float],
        confidence_level: float = 0.95,
        population_std: float | None = None,
    ) -> ConfidenceInterval:
        values = StatisticalAnalyzer.validate(data, 2)

        if not 0 < confidence_level < 1:
            raise ValidationError("Confidence level must be between 0 and 1.")

        # Two-sided normal critical values.
        critical_values = {
            0.90: 1.644854,
            0.95: 1.959964,
            0.98: 2.326348,
            0.99: 2.575829,
            0.999: 3.290527,
        }

        if confidence_level not in critical_values:
            raise ValidationError(
                "Supported confidence levels: 0.90, 0.95, 0.98, 0.99, 0.999."
            )

        if population_std is not None:
            if not math.isfinite(population_std) or population_std <= 0:
                raise ValidationError("Population deviation must be positive.")
            standard_error = population_std / math.sqrt(len(values))
            method = "Normal interval with known population deviation"
        else:
            standard_error = (
                statistics.stdev(values) / math.sqrt(len(values))
            )
            method = "Normal approximation using sample deviation"

        estimate = statistics.fmean(values)
        margin = critical_values[confidence_level] * standard_error

        return ConfidenceInterval(
            estimate=estimate,
            lower=estimate - margin,
            upper=estimate + margin,
            confidence_level=confidence_level,
            method=method,
        )

    @staticmethod
    def bootstrap_confidence_interval(
        data: Sequence[float],
        confidence_level: float = 0.95,
        repetitions: int = 5000,
        seed: int = 42,
    ) -> ConfidenceInterval:
        values = StatisticalAnalyzer.validate(data, 2)

        if not 0 < confidence_level < 1:
            raise ValidationError("Invalid confidence level.")

        if repetitions < 100:
            raise ValidationError("At least 100 repetitions are required.")

        rng = random.Random(seed)
        sample_size = len(values)

        estimates = [
            statistics.fmean(
                rng.choices(values, k=sample_size)
            )
            for _ in range(repetitions)
        ]

        alpha = (1 - confidence_level) / 2

        lower = StatisticalAnalyzer.quantile(estimates, alpha)
        upper = StatisticalAnalyzer.quantile(estimates, 1 - alpha)

        return ConfidenceInterval(
            estimate=statistics.fmean(values),
            lower=lower,
            upper=upper,
            confidence_level=confidence_level,
            method=f"Percentile bootstrap ({repetitions} resamples)",
        )

    @staticmethod
    def detect_outliers(data: Sequence[float]) -> list[float]:
        values = StatisticalAnalyzer.validate(data, 2)

        q1 = StatisticalAnalyzer.quantile(values, 0.25)
        q3 = StatisticalAnalyzer.quantile(values, 0.75)

        iqr = q3 - q1
        lower = q1 - 1.5 * iqr
        upper = q3 + 1.5 * iqr

        return [value for value in values if value < lower or value > upper]


class DistributionSimulator:
    """Generates reproducible random observations."""

    def __init__(self, seed: int = 42):
        self.random = random.Random(seed)

    def generate(
        self,
        distribution: Distribution,
        count: int,
        **parameters: float,
    ) -> list[float]:
        if count <= 0 or count > 1_000_000:
            raise ValidationError("Count must be between 1 and 1,000,000.")

        if distribution == Distribution.NORMAL:
            mean = parameters.get("mean", 0.0)
            std = parameters.get("std_dev", 1.0)

            if std <= 0:
                raise ValidationError("Standard deviation must be positive.")

            return [
                self.random.gauss(mean, std)
                for _ in range(count)
            ]

        if distribution == Distribution.UNIFORM:
            lower = parameters.get("lower", 0.0)
            upper = parameters.get("upper", 1.0)

            if lower >= upper:
                raise ValidationError("Invalid uniform boundaries.")

            return [
                self.random.uniform(lower, upper)
                for _ in range(count)
            ]

        if distribution == Distribution.BERNOULLI:
            probability = parameters.get("probability", 0.5)

            if not 0 <= probability <= 1:
                raise ValidationError("Probability must be between 0 and 1.")

            return [
                float(self.random.random() < probability)
                for _ in range(count)
            ]

        if distribution == Distribution.EXPONENTIAL:
            rate = parameters.get("rate", 1.0)

            if rate <= 0:
                raise ValidationError("Rate must be positive.")

            return [
                self.random.expovariate(rate)
                for _ in range(count)
            ]

        raise ValidationError("Unsupported probability distribution.")


def save_report(
    report: dict,
    filename: str = "statistical_report.json",
) -> None:
    path = Path(filename)

    if path.suffix.lower() != ".json":
        raise ValidationError("Report filename must use .json.")

    # Avoid silently overwriting an existing report.
    if path.exists():
        raise FileExistsError(f"Report already exists: {path}")

    with path.open("x", encoding="utf-8") as file:
        json.dump(report, file, indent=4, allow_nan=False)


def run_tests() -> None:
    analyzer = StatisticalAnalyzer()

    assert analyzer.quantile([1, 2, 3, 4, 5], 0.5) == 3
    assert math.isclose(statistics.fmean([2, 4, 6]), 4)
    assert math.isclose(statistics.pvariance([2, 4, 6]), 8 / 3)
    assert math.isclose(
        analyzer.pearson([1, 2, 3], [2, 4, 6]).pearson,
        1.0,
    )
    assert math.isclose(
        analyzer.spearman([1, 2, 3], [6, 4, 2]),
        -1.0,
    )

    try:
        analyzer.pearson([1, 1, 1], [2, 3, 4])
        raise AssertionError("Constant-variable correlation was accepted.")
    except ValidationError:
        pass

    try:
        analyzer.validate([1, float("nan")])
        raise AssertionError("NaN was accepted.")
    except ValidationError:
        pass

    print("All statistical tests passed.")


def main() -> None:
    analyzer = StatisticalAnalyzer()

    # Example: daily transaction values in an analytical dataset.
    transaction_values = [
        120, 135, 142, 128, 150,
        165, 138, 145, 155, 132,
        148, 160, 125, 152, 140,
        175, 130, 145, 158, 138,
    ]

    advertising_spend = [
        10, 12, 13, 11, 14,
        16, 12, 13, 15, 11,
        14, 16, 10, 15, 13,
        18, 11, 14, 16, 12,
    ]

    print("\nSTATISTICAL THINKING ANALYSIS")
    print("=" * 55)

    descriptive = analyzer.descriptive(transaction_values)

    print("\n1. DESCRIPTIVE STATISTICS")
    for name, value in asdict(descriptive).items():
        print(f"{name:30}: {value}")

    print("\n2. CORRELATION ANALYSIS")
    correlation = analyzer.pearson(
        advertising_spend,
        transaction_values,
    )

    print(f"Pearson correlation: {correlation.pearson:.4f}")
    print(f"Covariance: {correlation.covariance:.4f}")
    print(f"Strength: {correlation.strength}")
    print(f"Direction: {correlation.direction}")
    print(
        "Spearman correlation:",
        f"{analyzer.spearman(advertising_spend, transaction_values):.4f}",
    )

    print("\n3. CONFIDENCE INTERVAL")
    interval = analyzer.confidence_interval_normal(
        transaction_values,
        confidence_level=0.95,
    )

    print(f"Mean: {interval.estimate:.3f}")
    print(f"Lower bound: {interval.lower:.3f}")
    print(f"Upper bound: {interval.upper:.3f}")
    print(f"Method: {interval.method}")

    print("\n4. BOOTSTRAP CONFIDENCE INTERVAL")
    bootstrap = analyzer.bootstrap_confidence_interval(
        transaction_values,
        repetitions=5000,
        seed=42,
    )

    print(f"Estimate: {bootstrap.estimate:.3f}")
    print(f"Interval: [{bootstrap.lower:.3f}, {bootstrap.upper:.3f}]")

    print("\n5. NORMAL DISTRIBUTION")
    z = analyzer.z_score(160, descriptive.mean, descriptive.population_std_dev)

    print(f"Z-score for 160: {z:.4f}")
    print(
        "Probability of a value at or below 160:",
        f"{analyzer.normal_cdf(160, descriptive.mean, descriptive.population_std_dev):.4f}",
    )
    print(
        "Normal density at 160:",
        f"{analyzer.normal_pdf(160, descriptive.mean, descriptive.population_std_dev):.6f}",
    )

    print("\n6. OUTLIER DETECTION")
    outliers = analyzer.detect_outliers(transaction_values + [500])

    print("Detected outliers:", outliers)

    print("\n7. DISTRIBUTION SIMULATION")
    simulator = DistributionSimulator(seed=42)

    simulated = simulator.generate(
        Distribution.NORMAL,
        1000,
        mean=100,
        std_dev=15,
    )

    simulated_stats = analyzer.descriptive(simulated)

    print(f"Simulated observations: {simulated_stats.count}")
    print(f"Simulated mean: {simulated_stats.mean:.3f}")
    print(f"Simulated standard deviation: {simulated_stats.population_std_dev:.3f}")

    print("\n8. REPORT EXPORT")
    report = {
        "descriptive_statistics": asdict(descriptive),
        "correlation": asdict(correlation),
        "confidence_interval": asdict(interval),
        "bootstrap_interval": asdict(bootstrap),
        "outliers": outliers,
    }

    try:
        save_report(report)
        print("Report saved to statistical_report.json")
    except FileExistsError:
        print("Report already exists. Existing report was preserved.")

    print("\n9. VALIDATION")
    run_tests()


if __name__ == "__main__":
    main()
