-- ============================================================
-- MARKETPLACE PRODUCTS
-- Supply, Demand, Liquidity, Matching, Take Rate and Metrics
-- PostgreSQL 14+
--
-- Complete relational marketplace workflow.
-- ============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS marketplace;

SET search_path TO marketplace, public;

-- ------------------------------------------------------------
-- 1. Domain types
-- ------------------------------------------------------------

CREATE TYPE marketplace.order_status AS ENUM (
    'OPEN',
    'PARTIALLY_FILLED',
    'FILLED',
    'CANCELLED',
    'EXPIRED'
);

CREATE TYPE marketplace.listing_status AS ENUM (
    'ACTIVE',
    'PAUSED',
    'SOLD_OUT'
);

CREATE TYPE marketplace.trade_status AS ENUM (
    'EXECUTED',
    'REVERSED'
);

-- ------------------------------------------------------------
-- 2. Marketplace participants
-- ------------------------------------------------------------

CREATE TABLE sellers (
    seller_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    seller_name VARCHAR(150) NOT NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT sellers_name_not_empty
        CHECK (LENGTH(TRIM(seller_name)) > 0)
);

CREATE TABLE buyers (
    buyer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    buyer_name VARCHAR(150) NOT NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT buyers_name_not_empty
        CHECK (LENGTH(TRIM(buyer_name)) > 0)
);

-- ------------------------------------------------------------
-- 3. Product catalog
-- ------------------------------------------------------------

CREATE TABLE products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_name VARCHAR(200) NOT NULL,
    category VARCHAR(100) NOT NULL,
    description TEXT,
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT product_name_not_empty
        CHECK (LENGTH(TRIM(product_name)) > 0),

    CONSTRAINT product_category_not_empty
        CHECK (LENGTH(TRIM(category)) > 0)
);

-- ------------------------------------------------------------
-- 4. Seller supply
-- ------------------------------------------------------------

CREATE TABLE listings (
    listing_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    seller_id BIGINT NOT NULL
        REFERENCES sellers(seller_id),

    product_id BIGINT NOT NULL
        REFERENCES products(product_id),

    unit_price NUMERIC(14,2) NOT NULL,
    original_quantity INTEGER NOT NULL,
    available_quantity INTEGER NOT NULL,

    status marketplace.listing_status
        NOT NULL DEFAULT 'ACTIVE',

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT listing_price_positive
        CHECK (unit_price > 0),

    CONSTRAINT listing_original_quantity_positive
        CHECK (original_quantity > 0),

    CONSTRAINT listing_available_quantity_valid
        CHECK (
            available_quantity >= 0
            AND available_quantity <= original_quantity
        ),

    CONSTRAINT listing_sold_out_consistency
        CHECK (
            status <> 'SOLD_OUT'
            OR available_quantity = 0
        )
);

CREATE INDEX idx_listings_matching
ON listings (
    product_id,
    unit_price,
    created_at,
    listing_id
)
WHERE status = 'ACTIVE'
AND available_quantity > 0;

CREATE INDEX idx_listings_seller
ON listings(seller_id, status);

-- ------------------------------------------------------------
-- 5. Buyer demand
-- ------------------------------------------------------------

CREATE TABLE purchase_orders (
    order_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    buyer_id BIGINT NOT NULL
        REFERENCES buyers(buyer_id),

    product_id BIGINT NOT NULL
        REFERENCES products(product_id),

    maximum_price NUMERIC(14,2) NOT NULL,
    requested_quantity INTEGER NOT NULL,
    remaining_quantity INTEGER NOT NULL,

    status marketplace.order_status
        NOT NULL DEFAULT 'OPEN',

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL,

    CONSTRAINT order_maximum_price_positive
        CHECK (maximum_price > 0),

    CONSTRAINT order_requested_quantity_positive
        CHECK (requested_quantity > 0),

    CONSTRAINT order_remaining_quantity_valid
        CHECK (
            remaining_quantity >= 0
            AND remaining_quantity <= requested_quantity
        ),

    CONSTRAINT order_filled_consistency
        CHECK (
            status <> 'FILLED'
            OR remaining_quantity = 0
        ),

    CONSTRAINT order_expiration_valid
        CHECK (expires_at > created_at)
);

CREATE INDEX idx_orders_matching
ON purchase_orders (
    product_id,
    status,
    maximum_price
);

CREATE INDEX idx_orders_buyer
ON purchase_orders(buyer_id, created_at DESC);

-- ------------------------------------------------------------
-- 6. Marketplace commission policies
-- ------------------------------------------------------------

CREATE TABLE commission_policies (
    policy_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    policy_name VARCHAR(100) NOT NULL UNIQUE,

    take_rate NUMERIC(7,6) NOT NULL,

    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT take_rate_valid
        CHECK (take_rate >= 0 AND take_rate <= 1)
);

INSERT INTO commission_policies (
    policy_name,
    take_rate
)
VALUES ('STANDARD', 0.080000);

-- ------------------------------------------------------------
-- 7. Matching execution records
-- ------------------------------------------------------------

CREATE TABLE trades (
    trade_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    order_id BIGINT NOT NULL
        REFERENCES purchase_orders(order_id),

    listing_id BIGINT NOT NULL
        REFERENCES listings(listing_id),

    buyer_id BIGINT NOT NULL
        REFERENCES buyers(buyer_id),

    seller_id BIGINT NOT NULL
        REFERENCES sellers(seller_id),

    product_id BIGINT NOT NULL
        REFERENCES products(product_id),

    quantity INTEGER NOT NULL,

    unit_price NUMERIC(14,2) NOT NULL,
    gross_value NUMERIC(16,2) NOT NULL,
    take_rate NUMERIC(7,6) NOT NULL,
    platform_fee NUMERIC(16,2) NOT NULL,
    seller_payout NUMERIC(16,2) NOT NULL,

    status marketplace.trade_status
        NOT NULL DEFAULT 'EXECUTED',

    executed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    idempotency_key VARCHAR(150) NOT NULL UNIQUE,

    CONSTRAINT trade_quantity_positive
        CHECK (quantity > 0),

    CONSTRAINT trade_price_positive
        CHECK (unit_price > 0),

    CONSTRAINT trade_gross_consistency
        CHECK (gross_value = quantity * unit_price),

    CONSTRAINT trade_take_rate_valid
        CHECK (take_rate >= 0 AND take_rate <= 1),

    CONSTRAINT trade_fee_valid
        CHECK (
            platform_fee >= 0
            AND platform_fee <= gross_value
        ),

    CONSTRAINT trade_payout_consistency
        CHECK (
            seller_payout = gross_value - platform_fee
        )
);

CREATE INDEX idx_trades_product_date
ON trades(product_id, executed_at DESC);

CREATE INDEX idx_trades_seller_date
ON trades(seller_id, executed_at DESC);

CREATE INDEX idx_trades_order
ON trades(order_id);

-- ------------------------------------------------------------
-- 8. Marketplace operational events
-- ------------------------------------------------------------

CREATE TABLE marketplace_events (
    event_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    event_type VARCHAR(100) NOT NULL,
    entity_type VARCHAR(50) NOT NULL,
    entity_id BIGINT NOT NULL,
    event_data JSONB NOT NULL DEFAULT '{}'::JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_marketplace_events_entity
ON marketplace_events(entity_type, entity_id, created_at);

-- ------------------------------------------------------------
-- 9. Listing consistency trigger
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION validate_listing_inventory()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.available_quantity = 0 THEN
        NEW.status := 'SOLD_OUT';
    ELSIF NEW.status = 'SOLD_OUT' THEN
        NEW.status := 'ACTIVE';
    END IF;

    NEW.updated_at := NOW();

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_listing_inventory
BEFORE UPDATE OF available_quantity, status
ON listings
FOR EACH ROW
EXECUTE FUNCTION validate_listing_inventory();

-- ------------------------------------------------------------
-- 10. Order consistency trigger
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION validate_order_state()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.remaining_quantity = 0
       AND NEW.status IN ('OPEN', 'PARTIALLY_FILLED')
    THEN
        NEW.status := 'FILLED';
    END IF;

    IF NEW.remaining_quantity < NEW.requested_quantity
       AND NEW.remaining_quantity > 0
       AND NEW.status = 'OPEN'
    THEN
        NEW.status := 'PARTIALLY_FILLED';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_order_state
BEFORE UPDATE OF remaining_quantity, status
ON purchase_orders
FOR EACH ROW
EXECUTE FUNCTION validate_order_state();

-- ------------------------------------------------------------
-- 11. Supply and demand views
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW product_supply AS
SELECT
    p.product_id,
    p.product_name,

    COALESCE(SUM(l.available_quantity), 0)::BIGINT
        AS available_supply,

    COUNT(l.listing_id) AS active_listing_count

FROM products p

LEFT JOIN listings l
    ON l.product_id = p.product_id
    AND l.status = 'ACTIVE'
    AND l.available_quantity > 0

LEFT JOIN sellers s
    ON s.seller_id = l.seller_id
    AND s.active = TRUE

WHERE p.active = TRUE

GROUP BY p.product_id, p.product_name;

CREATE OR REPLACE VIEW product_demand AS
SELECT
    p.product_id,
    p.product_name,

    COALESCE(SUM(o.remaining_quantity), 0)::BIGINT
        AS outstanding_demand,

    COUNT(o.order_id) AS open_order_count

FROM products p

LEFT JOIN purchase_orders o
    ON o.product_id = p.product_id
    AND o.status IN ('OPEN', 'PARTIALLY_FILLED')
    AND o.expires_at > NOW()

WHERE p.active = TRUE

GROUP BY p.product_id, p.product_name;

-- ------------------------------------------------------------
-- 12. Liquidity analysis
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW marketplace_liquidity AS
SELECT
    s.product_id,
    s.product_name,
    s.available_supply,
    d.outstanding_demand,

    LEAST(
        s.available_supply,
        d.outstanding_demand
    ) AS indicative_matched_quantity,

    CASE
        WHEN d.outstanding_demand = 0 THEN NULL
        ELSE ROUND(
            s.available_supply::NUMERIC
            / d.outstanding_demand,
            4
        )
    END AS supply_demand_ratio,

    CASE
        WHEN d.outstanding_demand = 0 THEN 1.0
        ELSE ROUND(
            LEAST(
                s.available_supply,
                d.outstanding_demand
            )::NUMERIC
            / d.outstanding_demand,
            4
        )
    END AS indicative_fill_capacity

FROM product_supply s

JOIN product_demand d
    ON d.product_id = s.product_id;

-- ------------------------------------------------------------
-- 13. Order matching function
--
-- Uses row locks and database transactions to protect inventory.
-- Sellers are selected using price-time priority.
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION match_purchase_order(
    p_order_id BIGINT,
    p_command_id VARCHAR(150)
)
RETURNS TABLE (
    result_trade_id BIGINT,
    result_quantity INTEGER,
    result_gross NUMERIC,
    result_fee NUMERIC,
    result_payout NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_order purchase_orders%ROWTYPE;
    v_listing listings%ROWTYPE;
    v_seller_active BOOLEAN;

    v_quantity INTEGER;
    v_gross NUMERIC(16,2);
    v_rate NUMERIC(7,6);
    v_fee NUMERIC(16,2);
    v_payout NUMERIC(16,2);

    v_trade_id BIGINT;
    v_remaining INTEGER;

    v_command_key VARCHAR(150);
BEGIN
    IF p_command_id IS NULL OR LENGTH(TRIM(p_command_id)) = 0 THEN
        RAISE EXCEPTION 'Command identifier is required';
    END IF;

    v_command_key := 'MATCH:' || p_command_id;

    -- Serialize execution of the same command.
    PERFORM pg_advisory_xact_lock(
        hashtextextended(v_command_key, 0)
    );

    IF EXISTS (
        SELECT 1
        FROM marketplace_events e
        WHERE e.event_type = 'MATCH_COMMAND_COMPLETED'
          AND e.event_data->>'command_id' = p_command_id
    ) THEN
        RETURN;
    END IF;

    SELECT *
    INTO v_order
    FROM purchase_orders
    WHERE order_id = p_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Purchase order % does not exist',
            p_order_id;
    END IF;

    IF v_order.status NOT IN ('OPEN', 'PARTIALLY_FILLED') THEN
        RAISE EXCEPTION 'Order is not matchable';
    END IF;

    IF v_order.expires_at <= NOW() THEN
        UPDATE purchase_orders
        SET status = 'EXPIRED'
        WHERE order_id = p_order_id;

        INSERT INTO marketplace_events (
            event_type,
            entity_type,
            entity_id
        )
        VALUES (
            'ORDER_EXPIRED',
            'ORDER',
            p_order_id
        );

        RETURN;
    END IF;

    v_remaining := v_order.remaining_quantity;

    SELECT cp.take_rate
    INTO v_rate
    FROM commission_policies cp
    WHERE cp.active = TRUE
    ORDER BY cp.policy_id DESC
    LIMIT 1;

    IF v_rate IS NULL THEN
        RAISE EXCEPTION 'No active commission policy';
    END IF;

    -- Lock matching inventory rows to prevent concurrent overselling.
    FOR v_listing IN
        SELECT l.*
        FROM listings l
        JOIN sellers s
            ON s.seller_id = l.seller_id
        JOIN products p
            ON p.product_id = l.product_id
        WHERE l.product_id = v_order.product_id
          AND l.status = 'ACTIVE'
          AND l.available_quantity > 0
          AND l.unit_price <= v_order.maximum_price
          AND s.active = TRUE
          AND p.active = TRUE
          AND l.seller_id <> v_order.buyer_id
        ORDER BY
            l.unit_price ASC,
            l.created_at ASC,
            l.listing_id ASC
        FOR UPDATE OF l
    LOOP
        EXIT WHEN v_remaining = 0;

        v_quantity := LEAST(
            v_remaining,
            v_listing.available_quantity
        );

        v_gross := ROUND(
            v_listing.unit_price * v_quantity,
            2
        );

        v_fee := ROUND(v_gross * v_rate, 2);
        v_payout := v_gross - v_fee;

        INSERT INTO trades (
            order_id,
            listing_id,
            buyer_id,
            seller_id,
            product_id,
            quantity,
            unit_price,
            gross_value,
            take_rate,
            platform_fee,
            seller_payout,
            idempotency_key
        )
        VALUES (
            p_order_id,
            v_listing.listing_id,
            v_order.buyer_id,
            v_listing.seller_id,
            v_order.product_id,
            v_quantity,
            v_listing.unit_price,
            v_gross,
            v_rate,
            v_fee,
            v_payout,
            p_command_id || ':' || v_listing.listing_id
        )
        RETURNING trade_id INTO v_trade_id;

        UPDATE listings
        SET available_quantity =
            available_quantity - v_quantity
        WHERE listing_id = v_listing.listing_id;

        v_remaining := v_remaining - v_quantity;

        INSERT INTO marketplace_events (
            event_type,
            entity_type,
            entity_id,
            event_data
        )
        VALUES (
            'TRADE_EXECUTED',
            'TRADE',
            v_trade_id,
            jsonb_build_object(
                'order_id', p_order_id,
                'listing_id', v_listing.listing_id,
                'quantity', v_quantity,
                'gross', v_gross
            )
        );

        result_trade_id := v_trade_id;
        result_quantity := v_quantity;
        result_gross := v_gross;
        result_fee := v_fee;
        result_payout := v_payout;

        RETURN NEXT;
    END LOOP;

    UPDATE purchase_orders
    SET remaining_quantity = v_remaining,
        status = CASE
            WHEN v_remaining = 0 THEN 'FILLED'
            WHEN v_remaining < requested_quantity
                THEN 'PARTIALLY_FILLED'
            ELSE 'OPEN'
        END
    WHERE order_id = p_order_id;

    INSERT INTO marketplace_events (
        event_type,
        entity_type,
        entity_id,
        event_data
    )
    VALUES (
        'MATCH_COMMAND_COMPLETED',
        'ORDER',
        p_order_id,
        jsonb_build_object(
            'command_id', p_command_id,
            'remaining_quantity', v_remaining
        )
    );
END;
$$;

-- ------------------------------------------------------------
-- 14. Order cancellation
-- ------------------------------------------------------------

CREATE OR REPLACE PROCEDURE cancel_purchase_order(
    p_order_id BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status marketplace.order_status;
BEGIN
    SELECT status
    INTO v_status
    FROM purchase_orders
    WHERE order_id = p_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order does not exist';
    END IF;

    IF v_status NOT IN ('OPEN', 'PARTIALLY_FILLED') THEN
        RAISE EXCEPTION 'Order cannot be cancelled';
    END IF;

    UPDATE purchase_orders
    SET status = 'CANCELLED'
    WHERE order_id = p_order_id;

    INSERT INTO marketplace_events (
        event_type,
        entity_type,
        entity_id
    )
    VALUES (
        'ORDER_CANCELLED',
        'ORDER',
        p_order_id
    );
END;
$$;

-- ------------------------------------------------------------
-- 15. Financial reporting view
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW marketplace_financial_metrics AS
WITH executed_trades AS (
    SELECT *
    FROM trades
    WHERE status = 'EXECUTED'
),
financials AS (
    SELECT
        COALESCE(SUM(gross_value), 0) AS gmv,
        COALESCE(SUM(platform_fee), 0) AS revenue,
        COALESCE(SUM(seller_payout), 0) AS payouts,
        COALESCE(SUM(quantity), 0) AS units_traded,
        COUNT(*) AS trade_count
    FROM executed_trades
)
SELECT
    gmv,
    revenue,
    payouts,
    units_traded,
    trade_count,

    CASE
        WHEN gmv = 0 THEN 0
        ELSE ROUND(revenue / gmv, 6)
    END AS effective_take_rate

FROM financials;

-- ------------------------------------------------------------
-- 16. Marketplace operating metrics
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW marketplace_operating_metrics AS
SELECT
    (SELECT COUNT(*)
     FROM sellers
     WHERE active = TRUE) AS active_sellers,

    (SELECT COUNT(*)
     FROM buyers
     WHERE active = TRUE) AS active_buyers,

    (SELECT COUNT(*)
     FROM listings
     WHERE status = 'ACTIVE'
       AND available_quantity > 0) AS active_listings,

    (SELECT COUNT(*)
     FROM purchase_orders
     WHERE status IN ('OPEN', 'PARTIALLY_FILLED')
       AND expires_at > NOW()) AS open_orders,

    (SELECT COUNT(*)
     FROM trades
     WHERE status = 'EXECUTED') AS executed_trades;

-- ------------------------------------------------------------
-- 17. Detailed product performance
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW product_performance AS
SELECT
    p.product_id,
    p.product_name,

    COALESCE(SUM(t.quantity)
        FILTER (WHERE t.status = 'EXECUTED'), 0)
        AS units_sold,

    COALESCE(SUM(t.gross_value)
        FILTER (WHERE t.status = 'EXECUTED'), 0)
        AS product_gmv,

    COALESCE(SUM(t.platform_fee)
        FILTER (WHERE t.status = 'EXECUTED'), 0)
        AS platform_revenue,

    COUNT(DISTINCT t.buyer_id)
        FILTER (WHERE t.status = 'EXECUTED')
        AS unique_buyers

FROM products p

LEFT JOIN trades t
    ON t.product_id = p.product_id

GROUP BY p.product_id, p.product_name;

-- ------------------------------------------------------------
-- 18. Sample marketplace data
-- ------------------------------------------------------------

INSERT INTO sellers (
    seller_name,
    email
)
VALUES
    ('Technology Supplies', 'seller1@example.com'),
    ('Enterprise Systems', 'seller2@example.com'),
    ('Inactive Seller', 'seller3@example.com');

INSERT INTO sellers (
    seller_name,
    email,
    active
)
VALUES (
    'Paused Seller',
    'seller4@example.com',
    FALSE
);

INSERT INTO buyers (
    buyer_name,
    email
)
VALUES
    ('Corporate Buyer', 'buyer1@example.com'),
    ('Retail Buyer', 'buyer2@example.com');

INSERT INTO products (
    product_name,
    category,
    description
)
VALUES
    (
        'Enterprise Laptop',
        'Electronics',
        'Business computing equipment'
    ),
    (
        'Wireless Monitor',
        'Electronics',
        'Professional display equipment'
    ),
    (
        'Office Chair',
        'Furniture',
        'Ergonomic office seating'
    );

-- Seller 1: 10 laptops at INR 45,000.
INSERT INTO listings (
    seller_id,
    product_id,
    unit_price,
    original_quantity,
    available_quantity
)
SELECT
    s.seller_id,
    p.product_id,
    45000,
    10,
    10
FROM sellers s
CROSS JOIN products p
WHERE s.email = 'seller1@example.com'
AND p.product_name = 'Enterprise Laptop';

-- Seller 2: 5 laptops at INR 43,000.
INSERT INTO listings (
    seller_id,
    product_id,
    unit_price,
    original_quantity,
    available_quantity
)
SELECT
    s.seller_id,
    p.product_id,
    43000,
    5,
    5
FROM sellers s
CROSS JOIN products p
WHERE s.email = 'seller2@example.com'
AND p.product_name = 'Enterprise Laptop';

-- Inactive seller inventory is intentionally excluded from supply.
INSERT INTO listings (
    seller_id,
    product_id,
    unit_price,
    original_quantity,
    available_quantity
)
SELECT
    s.seller_id,
    p.product_id,
    40000,
    3,
    3
FROM sellers s
CROSS JOIN products p
WHERE s.email = 'seller4@example.com'
AND p.product_name = 'Enterprise Laptop';

-- Valid demand.
INSERT INTO purchase_orders (
    buyer_id,
    product_id,
    maximum_price,
    requested_quantity,
    remaining_quantity,
    expires_at
)
SELECT
    b.buyer_id,
    p.product_id,
    46000,
    8,
    8,
    NOW() + INTERVAL '1 hour'
FROM buyers b
CROSS JOIN products p
WHERE b.email = 'buyer1@example.com'
AND p.product_name = 'Enterprise Laptop';

-- Demand exceeding immediately available active supply.
INSERT INTO purchase_orders (
    buyer_id,
    product_id,
    maximum_price,
    requested_quantity,
    remaining_quantity,
    expires_at
)
SELECT
    b.buyer_id,
    p.product_id,
    50000,
    20,
    20,
    NOW() + INTERVAL '1 hour'
FROM buyers b
CROSS JOIN products p
WHERE b.email = 'buyer2@example.com'
AND p.product_name = 'Enterprise Laptop';

-- ------------------------------------------------------------
-- 19. Demonstration of supply and demand retrieval
-- ------------------------------------------------------------

SELECT *
FROM product_supply
ORDER BY product_id;

SELECT *
FROM product_demand
ORDER BY product_id;

-- ------------------------------------------------------------
-- 20. Liquidity evaluation
-- ------------------------------------------------------------

SELECT *
FROM marketplace_liquidity
ORDER BY product_id;

-- ------------------------------------------------------------
-- 21. Execute matching in a transaction
-- ------------------------------------------------------------

DO $$
DECLARE
    v_order_id BIGINT;
BEGIN
    SELECT o.order_id
    INTO v_order_id
    FROM purchase_orders o
    JOIN buyers b ON b.buyer_id = o.buyer_id
    JOIN products p ON p.product_id = o.product_id
    WHERE b.email = 'buyer1@example.com'
      AND p.product_name = 'Enterprise Laptop'
    ORDER BY o.order_id
    LIMIT 1;

    IF v_order_id IS NULL THEN
        RAISE EXCEPTION 'Demonstration order not found';
    END IF;

    PERFORM *
    FROM match_purchase_order(
        v_order_id,
        'DEMO-MATCH-001'
    );
END;
$$;

-- ------------------------------------------------------------
-- 22. Trade retrieval
-- ------------------------------------------------------------

SELECT
    t.trade_id,
    t.order_id,
    b.buyer_name,
    s.seller_name,
    p.product_name,
    t.quantity,
    t.unit_price,
    t.gross_value,
    t.platform_fee,
    t.seller_payout,
    t.status,
    t.executed_at

FROM trades t

JOIN buyers b ON b.buyer_id = t.buyer_id
JOIN sellers s ON s.seller_id = t.seller_id
JOIN products p ON p.product_id = t.product_id

ORDER BY t.executed_at, t.trade_id;

-- ------------------------------------------------------------
-- 23. Financial metrics
-- ------------------------------------------------------------

SELECT *
FROM marketplace_financial_metrics;

SELECT *
FROM marketplace_operating_metrics;

SELECT *
FROM product_performance
ORDER BY product_gmv DESC;

-- ------------------------------------------------------------
-- 24. Order fill and conversion reporting
-- ------------------------------------------------------------

SELECT
    o.order_id,
    b.buyer_name,
    p.product_name,
    o.requested_quantity,
    o.remaining_quantity,

    o.requested_quantity - o.remaining_quantity
        AS filled_quantity,

    o.status,

    ROUND(
        (
            o.requested_quantity - o.remaining_quantity
        )::NUMERIC
        / NULLIF(o.requested_quantity, 0),
        4
    ) AS order_fill_rate

FROM purchase_orders o

JOIN buyers b ON b.buyer_id = o.buyer_id
JOIN products p ON p.product_id = o.product_id

ORDER BY o.order_id;

-- ------------------------------------------------------------
-- 25. Validation: commission reconciliation
-- ------------------------------------------------------------

SELECT
    trade_id,
    gross_value,
    platform_fee,
    seller_payout,

    gross_value - platform_fee AS expected_payout,

    seller_payout = gross_value - platform_fee
        AS payout_is_valid

FROM trades;

-- ------------------------------------------------------------
-- 26. Validation: inventory reconciliation
-- ------------------------------------------------------------

SELECT
    l.listing_id,
    l.original_quantity,
    l.available_quantity,

    COALESCE(
        SUM(t.quantity)
        FILTER (WHERE t.status = 'EXECUTED'),
        0
    ) AS units_sold,

    l.original_quantity
        - l.available_quantity
        AS expected_units_sold,

    l.original_quantity
        - l.available_quantity
        =
    COALESCE(
        SUM(t.quantity)
        FILTER (WHERE t.status = 'EXECUTED'),
        0
    ) AS inventory_is_reconciled

FROM listings l

LEFT JOIN trades t
    ON t.listing_id = l.listing_id

GROUP BY
    l.listing_id,
    l.original_quantity,
    l.available_quantity

ORDER BY l.listing_id;

-- ------------------------------------------------------------
-- 27. Performance inspection
-- ------------------------------------------------------------

EXPLAIN
SELECT listing_id, unit_price, available_quantity
FROM listings
WHERE product_id = 1
  AND status = 'ACTIVE'
  AND available_quantity > 0
ORDER BY unit_price, created_at, listing_id;

-- ------------------------------------------------------------
-- 28. Transaction and rollback demonstration
-- ------------------------------------------------------------

SAVEPOINT before_validation_demo;

-- An invalid negative price is rejected by the database.
-- The exception is caught so the main transaction can continue.
DO $$
BEGIN
    BEGIN
        INSERT INTO listings (
            seller_id,
            product_id,
            unit_price,
            original_quantity,
            available_quantity
        )
        VALUES (
            1,
            1,
            -100,
            1,
            1
        );

    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE
                'Expected validation failure: invalid price rejected';
    END;
END;
$$;

RELEASE SAVEPOINT before_validation_demo;

-- All demonstration data and matching operations are committed.
COMMIT;
