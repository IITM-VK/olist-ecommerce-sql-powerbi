-- ============================================================================
-- Script: 03_star_schema.sql
-- Purpose: Build the Gold-layer Kimball Star Schema for BI & Analytics
-- Schema: analytics (5 Dimensions + 1 Fact Table with PKs, FKs, and Indexes)
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS analytics;

-- Drop Fact table first to avoid foreign key dependency errors on re-runs
DROP TABLE IF EXISTS analytics.fact_order_items;
DROP TABLE IF EXISTS analytics.dim_date;
DROP TABLE IF EXISTS analytics.dim_customers;
DROP TABLE IF EXISTS analytics.dim_products;
DROP TABLE IF EXISTS analytics.dim_sellers;
DROP TABLE IF EXISTS analytics.dim_payments;

-- ============================================================================
-- 1. DIMENSION: dim_date
-- ============================================================================
CREATE TABLE analytics.dim_date AS
WITH date_series AS (
    SELECT generate_series(
        (SELECT MIN(order_purchase_timestamp)::DATE FROM clean.orders),
        (SELECT MAX(order_purchase_timestamp)::DATE FROM clean.orders),
        INTERVAL '1 day'
    )::DATE AS full_date
)
SELECT
    TO_CHAR(full_date, 'YYYYMMDD')::INTEGER         AS date_key,
    full_date,
    EXTRACT(YEAR FROM full_date)::INTEGER           AS year,
    EXTRACT(QUARTER FROM full_date)::INTEGER        AS quarter,
    'Q' || EXTRACT(QUARTER FROM full_date)::TEXT    AS quarter_name,
    EXTRACT(MONTH FROM full_date)::INTEGER          AS month,
    TO_CHAR(full_date, 'Month')                     AS month_name,
    TO_CHAR(full_date, 'YYYY-MM')                   AS year_month,
    EXTRACT(WEEK FROM full_date)::INTEGER           AS week_of_year,
    EXTRACT(DAY FROM full_date)::INTEGER            AS day_of_month,
    EXTRACT(ISODOW FROM full_date)::INTEGER         AS day_of_week,
    TO_CHAR(full_date, 'Day')                       AS day_name,
    CASE WHEN EXTRACT(ISODOW FROM full_date) IN (6, 7) THEN TRUE ELSE FALSE END AS is_weekend
FROM date_series;

ALTER TABLE analytics.dim_date ADD PRIMARY KEY (date_key);

-- ============================================================================
-- 2. DIMENSION: dim_customers
-- ============================================================================
CREATE TABLE analytics.dim_customers AS
SELECT
    customer_id,
    customer_unique_id,
    customer_zip_code_prefix,
    customer_city,
    customer_state
FROM clean.customers;

ALTER TABLE analytics.dim_customers ADD PRIMARY KEY (customer_id);

-- ============================================================================
-- 3. DIMENSION: dim_products
-- ============================================================================
CREATE TABLE analytics.dim_products AS
SELECT
    product_id,
    product_category_name_en AS product_category,
    product_category_name_pt,
    product_name_length,
    product_description_length,
    product_photos_qty,
    product_weight_g,
    product_length_cm,
    product_height_cm,
    product_width_cm
FROM clean.products;

ALTER TABLE analytics.dim_products ADD PRIMARY KEY (product_id);

-- ============================================================================
-- 4. DIMENSION: dim_sellers
-- ============================================================================
CREATE TABLE analytics.dim_sellers AS
SELECT
    seller_id,
    seller_zip_code_prefix,
    seller_city,
    seller_state
FROM clean.sellers;

ALTER TABLE analytics.dim_sellers ADD PRIMARY KEY (seller_id);

-- ============================================================================
-- 5. DIMENSION: dim_payments (1 row per order_id to prevent fan-out)
-- ============================================================================
CREATE TABLE analytics.dim_payments AS
WITH primary_payment AS (
    SELECT
        order_id,
        payment_type,
        ROW_NUMBER() OVER (
            PARTITION BY order_id
            ORDER BY payment_value DESC, payment_sequential ASC
        ) AS rn
    FROM clean.order_payments
),
payment_agg AS (
    SELECT
        order_id,
        COUNT(*)                                    AS payment_count,
        MAX(payment_installments)                   AS max_installments,
        SUM(payment_value)                          AS total_order_payment_value,
        BOOL_OR(payment_type = 'voucher')           AS used_voucher
    FROM clean.order_payments
    GROUP BY order_id
)
SELECT
    a.order_id,
    p.payment_type                                  AS primary_payment_type,
    a.payment_count,
    a.max_installments,
    a.total_order_payment_value,
    a.used_voucher
FROM payment_agg a
JOIN primary_payment p
    ON a.order_id = p.order_id AND p.rn = 1;

ALTER TABLE analytics.dim_payments ADD PRIMARY KEY (order_id);

-- ============================================================================
-- 6. FACT TABLE: fact_order_items (Grain: 1 row per order_id + order_item_id)
-- ============================================================================
CREATE TABLE analytics.fact_order_items AS
WITH order_reviews_agg AS (
    SELECT
        order_id,
        ROUND(AVG(review_score), 2)                 AS review_score
    FROM clean.order_reviews
    GROUP BY order_id
)
SELECT
    oi.order_id,
    oi.order_item_id,
    TO_CHAR(o.order_purchase_timestamp, 'YYYYMMDD')::INTEGER AS order_date_key,
    o.customer_id,
    oi.product_id,
    oi.seller_id,
    o.order_status,
    o.order_purchase_timestamp,
    o.order_delivered_customer_date,
    o.order_estimated_delivery_date,
    oi.price,
    oi.freight_value,
    (oi.price + oi.freight_value)                   AS total_item_value,
    r.review_score,
    CASE
        WHEN o.order_delivered_customer_date IS NOT NULL
        THEN EXTRACT(EPOCH FROM (o.order_delivered_customer_date - o.order_purchase_timestamp)) / 86400.0
        ELSE NULL
    END::NUMERIC(10, 2)                             AS delivery_days,
    CASE
        WHEN o.order_delivered_customer_date IS NOT NULL
         AND o.order_delivered_customer_date > o.order_estimated_delivery_date
        THEN TRUE
        ELSE FALSE
    END                                             AS is_late_delivery
FROM clean.order_items oi
JOIN clean.orders o
    ON oi.order_id = o.order_id
LEFT JOIN order_reviews_agg r
    ON oi.order_id = r.order_id;

-- Composite Primary Key
ALTER TABLE analytics.fact_order_items
    ADD PRIMARY KEY (order_id, order_item_id);

-- Foreign Keys (Enforces referential integrity & enables Power BI auto-detect)
ALTER TABLE analytics.fact_order_items
    ADD CONSTRAINT fk_fact_date      FOREIGN KEY (order_date_key) REFERENCES analytics.dim_date(date_key),
    ADD CONSTRAINT fk_fact_customer  FOREIGN KEY (customer_id)    REFERENCES analytics.dim_customers(customer_id),
    ADD CONSTRAINT fk_fact_product   FOREIGN KEY (product_id)     REFERENCES analytics.dim_products(product_id),
    ADD CONSTRAINT fk_fact_seller    FOREIGN KEY (seller_id)      REFERENCES analytics.dim_sellers(seller_id);

-- Note: 1 order in Olist (bfbd0f9b...) has no payment record, so dim_payments joins via LEFT JOIN in BI/SQL.

-- Performance Indexes on Foreign Keys & Filter Columns
CREATE INDEX idx_fact_order_date    ON analytics.fact_order_items(order_date_key);
CREATE INDEX idx_fact_customer      ON analytics.fact_order_items(customer_id);
CREATE INDEX idx_fact_product       ON analytics.fact_order_items(product_id);
CREATE INDEX idx_fact_seller        ON analytics.fact_order_items(seller_id);
CREATE INDEX idx_fact_status        ON analytics.fact_order_items(order_status);