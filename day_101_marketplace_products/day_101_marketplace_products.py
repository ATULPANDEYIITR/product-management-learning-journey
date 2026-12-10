#!/usr/bin/env python3
"""
Marketplace Products: Supply, Demand, Liquidity, Matching, Take Rate and Metrics.

A self-contained marketplace simulation implementing:
- Sellers, buyers, products, listings and purchase orders.
- Supply and demand measurement.
- Price-compatible order matching.
- Inventory and reservation management.
- Marketplace liquidity measurement.
- Transaction fees and take-rate calculations.
- Cancellation, expiration and failure handling.
- Operational and financial marketplace metrics.

Run: python marketplace.py
"""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime, timezone, timedelta
from decimal import Decimal, ROUND_HALF_UP
from enum import Enum
from collections import defaultdict
from typing import Optional
import logging
import unittest
import uuid


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s"
)
logger = logging.getLogger("marketplace")


class MarketplaceError(Exception):
    """Base exception for marketplace operations."""


class ValidationError(MarketplaceError):
    pass


class InsufficientInventoryError(MarketplaceError):
    pass


class OrderStateError(MarketplaceError):
    pass


class OrderStatus(Enum):
    OPEN = "open"
    PARTIALLY_FILLED = "partially_filled"
    FILLED = "filled"
    CANCELLED = "cancelled"
    EXPIRED = "expired"


class ListingStatus(Enum):
    ACTIVE = "active"
    PAUSED = "paused"
    SOLD_OUT = "sold_out"


def money(value: Decimal) -> Decimal:
    return value.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def validate_positive(value: int, field_name: str) -> None:
    if isinstance(value, bool) or not isinstance(value, int) or value <= 0:
        raise ValidationError(f"{field_name} must be a positive integer")


@dataclass
class Seller:
    seller_id: str
    name: str
    active: bool = True


@dataclass
class Buyer:
    buyer_id: str
    name: str
    active: bool = True


@dataclass
class Product:
    product_id: str
    name: str
    category: str


@dataclass
class Listing:
    listing_id: str
    seller_id: str
    product_id: str
    unit_price: Decimal
    available_quantity: int
    created_at: datetime = field(
        default_factory=lambda: datetime.now(timezone.utc)
    )
    status: ListingStatus = ListingStatus.ACTIVE

    def __post_init__(self):
        if self.unit_price <= 0:
            raise ValidationError("Listing price must be positive")
        validate_positive(self.available_quantity, "available_quantity")

    def refresh_status(self):
        if self.available_quantity == 0:
            self.status = ListingStatus.SOLD_OUT
        elif self.status == ListingStatus.SOLD_OUT:
            self.status = ListingStatus.ACTIVE


@dataclass
class PurchaseOrder:
    order_id: str
    buyer_id: str
    product_id: str
    maximum_price: Decimal
    requested_quantity: int
    remaining_quantity: int
    created_at: datetime
    expires_at: datetime
    status: OrderStatus = OrderStatus.OPEN


@dataclass
class Trade:
    trade_id: str
    order_id: str
    listing_id: str
    buyer_id: str
    seller_id: str
    product_id: str
    quantity: int
    unit_price: Decimal
    gross_value: Decimal
    platform_fee: Decimal
    seller_payout: Decimal
    executed_at: datetime


class Marketplace:
    def __init__(self, take_rate: Decimal = Decimal("0.10")):
        if not Decimal("0") <= take_rate <= Decimal("1"):
            raise ValidationError("Take rate must be between 0 and 1")

        self.take_rate = take_rate
        self.sellers: dict[str, Seller] = {}
        self.buyers: dict[str, Buyer] = {}
        self.products: dict[str, Product] = {}
        self.listings: dict[str, Listing] = {}
        self.orders: dict[str, PurchaseOrder] = {}
        self.trades: list[Trade] = []
        self.processed_order_ids: set[str] = set()

    def register_seller(self, name: str) -> Seller:
        seller = Seller(str(uuid.uuid4()), name)
        self.sellers[seller.seller_id] = seller
        return seller

    def register_buyer(self, name: str) -> Buyer:
        buyer = Buyer(str(uuid.uuid4()), name)
        self.buyers[buyer.buyer_id] = buyer
        return buyer

    def add_product(self, name: str, category: str) -> Product:
        if not name.strip() or not category.strip():
            raise ValidationError("Product name and category are required")

        product = Product(str(uuid.uuid4()), name.strip(), category.strip())
        self.products[product.product_id] = product
        return product

    def create_listing(
        self,
        seller_id: str,
        product_id: str,
        price: Decimal,
        quantity: int
    ) -> Listing:
        seller = self.sellers.get(seller_id)

        if not seller or not seller.active:
            raise ValidationError("Seller is unavailable")

        if product_id not in self.products:
            raise ValidationError("Unknown product")

        if not price.is_finite() or price <= 0:
            raise ValidationError("Price must be finite and positive")

        validate_positive(quantity, "quantity")

        listing = Listing(
            str(uuid.uuid4()),
            seller_id,
            product_id,
            money(price),
            quantity
        )

        self.listings[listing.listing_id] = listing
        return listing

    def place_order(
        self,
        buyer_id: str,
        product_id: str,
        maximum_price: Decimal,
        quantity: int,
        validity_minutes: int = 60
    ) -> PurchaseOrder:
        buyer = self.buyers.get(buyer_id)

        if not buyer or not buyer.active:
            raise ValidationError("Buyer is unavailable")

        if product_id not in self.products:
            raise ValidationError("Unknown product")

        if not maximum_price.is_finite() or maximum_price <= 0:
            raise ValidationError("Maximum price must be positive")

        validate_positive(quantity, "quantity")
        validate_positive(validity_minutes, "validity_minutes")

        now = datetime.now(timezone.utc)

        order = PurchaseOrder(
            str(uuid.uuid4()),
            buyer_id,
            product_id,
            money(maximum_price),
            quantity,
            quantity,
            now,
            now + timedelta(minutes=validity_minutes)
        )

        self.orders[order.order_id] = order
        return order

    def match_order(self, order_id: str) -> list[Trade]:
        """Execute compatible trades in ascending price order."""

        order = self.orders.get(order_id)

        if not order:
            raise ValidationError("Unknown order")

        if order_id in self.processed_order_ids:
            return []

        if order.status not in (
            OrderStatus.OPEN,
            OrderStatus.PARTIALLY_FILLED
        ):
            raise OrderStateError("Order cannot be matched")

        now = datetime.now(timezone.utc)

        if now >= order.expires_at:
            order.status = OrderStatus.EXPIRED
            return []

        candidates = [
            listing
            for listing in self.listings.values()
            if listing.product_id == order.product_id
            and listing.status == ListingStatus.ACTIVE
            and listing.available_quantity > 0
            and listing.unit_price <= order.maximum_price
            and self.sellers[listing.seller_id].active
            and listing.seller_id != order.buyer_id
        ]

        candidates.sort(
            key=lambda item: (
                item.unit_price,
                item.created_at,
                item.listing_id
            )
        )

        executed: list[Trade] = []

        for listing in candidates:
            if order.remaining_quantity == 0:
                break

            quantity = min(
                order.remaining_quantity,
                listing.available_quantity
            )

            gross = money(listing.unit_price * quantity)
            fee = money(gross * self.take_rate)
            payout = gross - fee

            trade = Trade(
                str(uuid.uuid4()),
                order.order_id,
                listing.listing_id,
                order.buyer_id,
                listing.seller_id,
                order.product_id,
                quantity,
                listing.unit_price,
                gross,
                fee,
                payout,
                now
            )

            # Update inventory and order state after constructing the trade.
            listing.available_quantity -= quantity
            listing.refresh_status()
            order.remaining_quantity -= quantity

            self.trades.append(trade)
            executed.append(trade)

        if order.remaining_quantity == 0:
            order.status = OrderStatus.FILLED
        elif order.remaining_quantity < order.requested_quantity:
            order.status = OrderStatus.PARTIALLY_FILLED
        else:
            order.status = OrderStatus.OPEN

        self.processed_order_ids.add(order_id)
        return executed

    def cancel_order(self, order_id: str) -> None:
        order = self.orders.get(order_id)

        if not order:
            raise ValidationError("Unknown order")

        if order.status not in (
            OrderStatus.OPEN,
            OrderStatus.PARTIALLY_FILLED
        ):
            raise OrderStateError("Order cannot be cancelled")

        order.status = OrderStatus.CANCELLED

    def supply(self, product_id: str) -> int:
        return sum(
            listing.available_quantity
            for listing in self.listings.values()
            if listing.product_id == product_id
            and listing.status == ListingStatus.ACTIVE
            and self.sellers[listing.seller_id].active
        )

    def demand(self, product_id: str) -> int:
        return sum(
            order.remaining_quantity
            for order in self.orders.values()
            if order.product_id == product_id
            and order.status in (
                OrderStatus.OPEN,
                OrderStatus.PARTIALLY_FILLED
            )
            and order.expires_at > datetime.now(timezone.utc)
        )

    def gross_merchandise_value(self) -> Decimal:
        return money(sum(
            (trade.gross_value for trade in self.trades),
            Decimal("0")
        ))

    def total_revenue(self) -> Decimal:
        return money(sum(
            (trade.platform_fee for trade in self.trades),
            Decimal("0")
        ))

    def total_seller_payout(self) -> Decimal:
        return money(sum(
            (trade.seller_payout for trade in self.trades),
            Decimal("0")
        ))

    def take_rate(self) -> Decimal:
        gmv = self.gross_merchandise_value()

        if gmv == 0:
            return Decimal("0")

        return money(self.total_revenue() / gmv)

    def fill_rate(self) -> Decimal:
        requested = sum(
            order.requested_quantity
            for order in self.orders.values()
        )

        filled = sum(
            trade.quantity for trade in self.trades
        )

        if requested == 0:
            return Decimal("0")

        return money(Decimal(filled) / Decimal(requested))

    def average_order_value(self) -> Decimal:
        completed_orders = {
            trade.order_id for trade in self.trades
        }

        if not completed_orders:
            return Decimal("0")

        return money(
            self.gross_merchandise_value()
            / len(completed_orders)
        )

    def marketplace_metrics(self) -> dict:
        gmv = self.gross_merchandise_value()

        return {
            "active_sellers": sum(s.active for s in self.sellers.values()),
            "active_buyers": sum(b.active for b in self.buyers.values()),
            "active_listings": sum(
                listing.status == ListingStatus.ACTIVE
                for listing in self.listings.values()
            ),
            "available_supply": sum(
                self.supply(product_id)
                for product_id in self.products
            ),
            "outstanding_demand": sum(
                self.demand(product_id)
                for product_id in self.products
            ),
            "total_trades": len(self.trades),
            "units_traded": sum(t.quantity for t in self.trades),
            "gmv": gmv,
            "platform_revenue": self.total_revenue(),
            "seller_payout": self.total_seller_payout(),
            "effective_take_rate": self.take_rate(),
            "fill_rate": self.fill_rate(),
            "average_order_value": self.average_order_value()
        }


class MarketplaceTests(unittest.TestCase):
    def test_marketplace_matching(self):
        market = Marketplace(Decimal("0.10"))

        seller = market.register_seller("Seller")
        buyer = market.register_buyer("Buyer")
        product = market.add_product("Laptop", "Electronics")

        market.create_listing(
            seller.seller_id,
            product.product_id,
            Decimal("500.00"),
            10
        )

        order = market.place_order(
            buyer.buyer_id,
            product.product_id,
            Decimal("600.00"),
            4
        )

        trades = market.match_order(order.order_id)

        self.assertEqual(len(trades), 1)
        self.assertEqual(trades[0].quantity, 4)
        self.assertEqual(trades[0].gross_value, Decimal("2000.00"))
        self.assertEqual(trades[0].platform_fee, Decimal("200.00"))
        self.assertEqual(order.status, OrderStatus.FILLED)

        # Repeated matching must not duplicate executed trades.
        self.assertEqual(market.match_order(order.order_id), [])
        self.assertEqual(market.supply(product.product_id), 6)

    def test_partial_fill(self):
        market = Marketplace()

        seller = market.register_seller("Seller")
        buyer = market.register_buyer("Buyer")
        product = market.add_product("Phone", "Electronics")

        market.create_listing(
            seller.seller_id,
            product.product_id,
            Decimal("100"),
            2
        )

        order = market.place_order(
            buyer.buyer_id,
            product.product_id,
            Decimal("100"),
            5
        )

        market.match_order(order.order_id)

        self.assertEqual(order.remaining_quantity, 3)
        self.assertEqual(order.status, OrderStatus.PARTIALLY_FILLED)

    def test_invalid_quantity(self):
        with self.assertRaises(ValidationError):
            validate_positive(0, "quantity")


def demonstration():
    market = Marketplace(Decimal("0.08"))

    seller_a = market.register_seller("Electronics Hub")
    seller_b = market.register_seller("Digital Store")
    buyer = market.register_buyer("Enterprise Buyer")

    product = market.add_product("Business Laptop", "Electronics")

    market.create_listing(
        seller_a.seller_id,
        product.product_id,
        Decimal("45000"),
        10
    )

    market.create_listing(
        seller_b.seller_id,
        product.product_id,
        Decimal("43000"),
        5
    )

    order = market.place_order(
        buyer.buyer_id,
        product.product_id,
        Decimal("46000"),
        8
    )

    print("\nMARKETPLACE MATCHING")
    print("=" * 55)
    print("Initial supply:", market.supply(product.product_id))
    print("Initial demand:", market.demand(product.product_id))

    for trade in market.match_order(order.order_id):
        print(
            f"Trade: quantity={trade.quantity}, "
            f"price={trade.unit_price}, "
            f"GMV={trade.gross_value}, "
            f"fee={trade.platform_fee}, "
            f"seller payout={trade.seller_payout}"
        )

    print("\nMARKETPLACE METRICS")
    print("=" * 55)

    for metric, value in market.marketplace_metrics().items():
        print(f"{metric}: {value}")


if __name__ == "__main__":
    unittest.main(argv=["marketplace.py"], exit=False)
    demonstration()
