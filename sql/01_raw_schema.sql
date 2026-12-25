-- ============================================================================
-- Script: 02_data_cleaning.sql
-- Purpose: Clean, type-cast, normalize, and deduplicate raw Olist tables
-- Layer: Silver (clean schema) — raw schema remains immutable
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS clean;

-- 1. Clean Orders
DROP TABLE IF EXISTS clean.orders;
CREATE TABLE clean.orders AS
SELECT
    TRIM(order_id)                                              AS order_id,
    TRIM(customer_id)                                           AS customer_id,
    LOWER(TRIM(order_status))                                   AS order_status,
    NULLIF(TRIM(order_purchase_timestamp), '')::TIMESTAMP       AS order_purchase_timestamp,
    NULLIF(TRIM(order_approved_at), '')::TIMESTAMP              AS order_approved_at,
    NULLIF(TRIM(order_delivered_carrier_date), '')::TIMESTAMP   AS order_delivered_carrier_date,
    NULLIF(TRIM(order_delivered_customer_date), '')::TIMESTAMP  AS order_delivered_customer_date,
    NULLIF(TRIM(order_estimated_delivery_date), '')::TIMESTAMP  AS order_estimated_delivery_date
FROM raw.orders
WHERE NULLIF(TRIM(order_id), '') IS NOT NULL;

-- 2. Clean Order Items
DROP TABLE IF EXISTS clean.order_items;
CREATE TABLE clean.order_items AS
SELECT
    TRIM(order_id)                                              AS order_id,
    NULLIF(TRIM(order_item_id), '')::INTEGER                    AS order_item_id,
    TRIM(product_id)                                            AS product_id,
    TRIM(seller_id)                                             AS seller_id,
    NULLIF(TRIM(shipping_limit_date), '')::TIMESTAMP            AS shipping_limit_date,
    NULLIF(TRIM(price), '')::NUMERIC(10, 2)                     AS price,
    NULLIF(TRIM(freight_value), '')::NUMERIC(10, 2)             AS freight_value
FROM raw.order_items
WHERE NULLIF(TRIM(order_id), '') IS NOT NULL;

-- 3. Clean Order Payments
DROP TABLE IF EXISTS clean.order_payments;
CREATE TABLE clean.order_payments AS
SELECT
    TRIM(order_id)                                              AS order_id,
    NULLIF(TRIM(payment_sequential), '')::INTEGER               AS payment_sequential,
    LOWER(TRIM(payment_type))                                   AS payment_type,
    NULLIF(TRIM(payment_installments), '')::INTEGER             AS payment_installments,
    NULLIF(TRIM(payment_value), '')::NUMERIC(10, 2)             AS payment_value
FROM raw.order_payments
WHERE NULLIF(TRIM(order_id), '') IS NOT NULL;

-- 4. Clean Order Reviews (Deduplicate duplicate review_ids)
DROP TABLE IF EXISTS clean.order_reviews;
CREATE TABLE clean.order_reviews AS
WITH ranked_reviews AS (
    SELECT
        TRIM(review_id)                                         AS review_id,
        TRIM(order_id)                                          AS order_id,
        NULLIF(TRIM(review_score), '')::INTEGER                 AS review_score,
        NULLIF(TRIM(review_comment_title), '')                  AS review_comment_title,
        NULLIF(TRIM(review_comment_message), '')                AS review_comment_message,
        NULLIF(TRIM(review_creation_date), '')::TIMESTAMP       AS review_creation_date,
        NULLIF(TRIM(review_answer_timestamp), '')::TIMESTAMP    AS review_answer_timestamp,
        ROW_NUMBER() OVER (
            PARTITION BY TRIM(review_id)
            ORDER BY NULLIF(TRIM(review_answer_timestamp), '')::TIMESTAMP DESC NULLS LAST,
                     TRIM(order_id) ASC
        ) AS rn
    FROM raw.order_reviews
    WHERE NULLIF(TRIM(review_id), '') IS NOT NULL
)
SELECT
    review_id,
    order_id,
    review_score,
    review_comment_title,
    review_comment_message,
    review_creation_date,
    review_answer_timestamp
FROM ranked_reviews
WHERE rn = 1;

-- 5. Clean Customers
DROP TABLE IF EXISTS clean.customers;
CREATE TABLE clean.customers AS
SELECT
    TRIM(customer_id)                                           AS customer_id,
    TRIM(customer_unique_id)                                    AS customer_unique_id,
    TRIM(customer_zip_code_prefix)                              AS customer_zip_code_prefix,
    LOWER(TRIM(customer_city))                                  AS customer_city,
    UPPER(TRIM(customer_state))                                 AS customer_state
FROM raw.customers
WHERE NULLIF(TRIM(customer_id), '') IS NOT NULL;

-- 6. Clean Category Translation
DROP TABLE IF EXISTS clean.product_category_name_translation;
CREATE TABLE clean.product_category_name_translation AS
SELECT
    LOWER(TRIM(product_category_name))                          AS product_category_name,
    LOWER(TRIM(product_category_name_english))                  AS product_category_name_english
FROM raw.product_category_name_translation
WHERE NULLIF(TRIM(product_category_name), '') IS NOT NULL;

-- 7. Clean Products (Fix typos + enrich with English category names)
DROP TABLE IF EXISTS clean.products;
CREATE TABLE clean.products AS
SELECT
    TRIM(p.product_id)                                          AS product_id,
    COALESCE(NULLIF(LOWER(TRIM(p.product_category_name)), ''), 'unknown')
                                                                AS product_category_name_pt,
    COALESCE(
        t.product_category_name_english,
        NULLIF(LOWER(TRIM(p.product_category_name)), ''),
        'unknown'
    )                                                           AS product_category_name_en,
    NULLIF(TRIM(p.product_name_lenght), '')::INTEGER            AS product_name_length,
    NULLIF(TRIM(p.product_description_lenght), '')::INTEGER     AS product_description_length,
    NULLIF(TRIM(p.product_photos_qty), '')::INTEGER             AS product_photos_qty,
    NULLIF(TRIM(p.product_weight_g), '')::INTEGER               AS product_weight_g,
    NULLIF(TRIM(p.product_length_cm), '')::INTEGER              AS product_length_cm,
    NULLIF(TRIM(p.product_height_cm), '')::INTEGER              AS product_height_cm,
    NULLIF(TRIM(p.product_width_cm), '')::INTEGER               AS product_width_cm
FROM raw.products p
LEFT JOIN clean.product_category_name_translation t
    ON LOWER(TRIM(p.product_category_name)) = t.product_category_name
WHERE NULLIF(TRIM(p.product_id), '') IS NOT NULL;

-- 8. Clean Sellers
DROP TABLE IF EXISTS clean.sellers;
CREATE TABLE clean.sellers AS
SELECT
    TRIM(seller_id)                                             AS seller_id,
    TRIM(seller_zip_code_prefix)                                AS seller_zip_code_prefix,
    LOWER(TRIM(seller_city))                                    AS seller_city,
    UPPER(TRIM(seller_state))                                   AS seller_state
FROM raw.sellers
WHERE NULLIF(TRIM(seller_id), '') IS NOT NULL;