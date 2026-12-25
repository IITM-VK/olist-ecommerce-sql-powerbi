-- ============================================================================
-- Script: 04_business_queries.sql
-- Purpose: Executive & Operational Analytics on the Olist Star Schema
-- Skills: CTEs, Window Functions, MoM Growth, Pareto 80/20, Cohort Retention
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Q1. Monthly Revenue, Order Volume, AOV & Month-over-Month (MoM) Growth
-- ----------------------------------------------------------------------------
WITH monthly_metrics AS (
    SELECT
        d.year_month,
        COUNT(DISTINCT f.order_id)                      AS total_orders,
        COUNT(*)                                        AS total_items_sold,
        ROUND(SUM(f.price), 2)                          AS gross_merchandise_value,
        ROUND(SUM(f.total_item_value), 2)               AS total_revenue_incl_freight,
        ROUND(SUM(f.total_item_value) / COUNT(DISTINCT f.order_id), 2) AS avg_order_value
    FROM analytics.fact_order_items f
    JOIN analytics.dim_date d
        ON f.order_date_key = d.date_key
    WHERE f.order_status = 'delivered'
    GROUP BY d.year_month
)
SELECT
    year_month,
    total_orders,
    total_items_sold,
    gross_merchandise_value,
    total_revenue_incl_freight,
    avg_order_value,
    ROUND(
        100.0 * (total_revenue_incl_freight - LAG(total_revenue_incl_freight) OVER (ORDER BY year_month))
        / NULLIF(LAG(total_revenue_incl_freight) OVER (ORDER BY year_month), 0),
        2
    ) AS mom_revenue_growth_pct
FROM monthly_metrics
ORDER BY year_month;


-- ----------------------------------------------------------------------------
-- Q2. Pareto (80/20) Analysis: Which Product Categories Drive 80% of Revenue?
-- ----------------------------------------------------------------------------
WITH category_revenue AS (
    SELECT
        p.product_category,
        COUNT(DISTINCT f.order_id)                      AS total_orders,
        ROUND(SUM(f.price), 2)                          AS category_gmv
    FROM analytics.fact_order_items f
    JOIN analytics.dim_products p
        ON f.product_id = p.product_id
    WHERE f.order_status = 'delivered'
    GROUP BY p.product_category
),
pareto_calc AS (
    SELECT
        product_category,
        total_orders,
        category_gmv,
        ROUND(100.0 * category_gmv / SUM(category_gmv) OVER (), 2) AS revenue_share_pct,
        ROUND(
            100.0 * SUM(category_gmv) OVER (ORDER BY category_gmv DESC)
            / SUM(category_gmv) OVER (),
            2
        ) AS cumulative_revenue_pct
    FROM category_revenue
)
SELECT
    product_category,
    total_orders,
    category_gmv,
    revenue_share_pct,
    cumulative_revenue_pct,
    CASE
        WHEN cumulative_revenue_pct <= 80.0 THEN 'Top 80% (Core)'
        ELSE 'Long Tail (20%)'
    END AS pareto_segment
FROM pareto_calc
ORDER BY category_gmv DESC;


-- ----------------------------------------------------------------------------
-- Q3. Customer Cohort Retention Analysis (Monthly Repeat Purchase Rate)
-- Note: Uses customer_unique_id (not customer_id) to track true repeat buyers
-- ----------------------------------------------------------------------------
WITH customer_orders AS (
    SELECT DISTINCT
        c.customer_unique_id,
        DATE_TRUNC('month', f.order_purchase_timestamp)::DATE AS order_month
    FROM analytics.fact_order_items f
    JOIN analytics.dim_customers c
        ON f.customer_id = c.customer_id
    WHERE f.order_status = 'delivered'
),
first_purchase AS (
    SELECT
        customer_unique_id,
        MIN(order_month) AS cohort_month
    FROM customer_orders
    GROUP BY customer_unique_id
),
cohort_activity AS (
    SELECT
        fp.cohort_month,
        (
            (EXTRACT(YEAR FROM co.order_month) - EXTRACT(YEAR FROM fp.cohort_month)) * 12
            + (EXTRACT(MONTH FROM co.order_month) - EXTRACT(MONTH FROM fp.cohort_month))
        )::INTEGER AS month_number,
        COUNT(DISTINCT co.customer_unique_id) AS active_customers
    FROM customer_orders co
    JOIN first_purchase fp
        ON co.customer_unique_id = fp.customer_unique_id
    GROUP BY 1, 2
),
cohort_sizes AS (
    SELECT
        cohort_month,
        active_customers AS cohort_size
    FROM cohort_activity
    WHERE month_number = 0
)
SELECT
    TO_CHAR(ca.cohort_month, 'YYYY-MM') AS cohort_month,
    cs.cohort_size,
    ca.month_number,
    ca.active_customers,
    ROUND(100.0 * ca.active_customers / cs.cohort_size, 2) AS retention_rate_pct
FROM cohort_activity ca
JOIN cohort_sizes cs
    ON ca.cohort_month = cs.cohort_month
WHERE ca.month_number BETWEEN 0 AND 6
  AND ca.cohort_month >= '2017-01-01'
ORDER BY ca.cohort_month, ca.month_number;


-- ----------------------------------------------------------------------------
-- Q4. Logistics SLA Impact: Late Deliveries vs. Customer Review Scores
-- ----------------------------------------------------------------------------
WITH order_level AS (
    SELECT DISTINCT
        order_id,
        is_late_delivery,
        delivery_days,
        review_score
    FROM analytics.fact_order_items
    WHERE order_status = 'delivered'
      AND delivery_days IS NOT NULL
)
SELECT
    CASE WHEN is_late_delivery THEN 'Late Delivery' ELSE 'On-Time Delivery' END AS delivery_status,
    COUNT(*)                                            AS total_orders,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)  AS order_share_pct,
    ROUND(AVG(delivery_days), 1)                        AS avg_delivery_days,
    ROUND(AVG(review_score), 2)                         AS avg_review_score,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE review_score <= 2) / COUNT(*),
        2
    )                                                   AS low_rating_pct
FROM order_level
GROUP BY 1
ORDER BY 1;


-- ----------------------------------------------------------------------------
-- Q5. Top 3 Sellers per State by GMV (Window Function Ranking)
-- ----------------------------------------------------------------------------
WITH seller_performance AS (
    SELECT
        s.seller_state,
        f.seller_id,
        COUNT(DISTINCT f.order_id)                      AS total_orders,
        ROUND(SUM(f.price), 2)                          AS total_gmv,
        ROUND(AVG(f.review_score), 2)                   AS avg_review_score,
        DENSE_RANK() OVER (
            PARTITION BY s.seller_state
            ORDER BY SUM(f.price) DESC
        ) AS state_rank
    FROM analytics.fact_order_items f
    JOIN analytics.dim_sellers s
        ON f.seller_id = s.seller_id
    WHERE f.order_status = 'delivered'
    GROUP BY s.seller_state, f.seller_id
)
SELECT
    seller_state,
    state_rank,
    seller_id,
    total_orders,
    total_gmv,
    avg_review_score
FROM seller_performance
WHERE state_rank <= 3
ORDER BY seller_state, state_rank;


-- ----------------------------------------------------------------------------
-- Q6. Payment Behavior: Primary Payment Type, Installments & Order Value
-- ----------------------------------------------------------------------------
WITH delivered_orders AS (
    SELECT DISTINCT order_id
    FROM analytics.fact_order_items
    WHERE order_status = 'delivered'
)
SELECT
    p.primary_payment_type,
    COUNT(*)                                            AS total_orders,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)  AS order_share_pct,
    ROUND(AVG(p.total_order_payment_value), 2)          AS avg_order_value,
    ROUND(AVG(p.max_installments), 1)                   AS avg_installments
FROM analytics.dim_payments p
JOIN delivered_orders d
    ON p.order_id = d.order_id
GROUP BY p.primary_payment_type
ORDER BY total_orders DESC;