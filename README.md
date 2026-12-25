# Olist E-Commerce End-to-End Analytics & Data Modeling Project

An end-to-end Business Intelligence and Data Modeling portfolio project built on the **Brazilian E-Commerce Public Dataset by Olist** (~100k orders). This project implements a **Bronze → Silver → Gold** ELT pipeline in PostgreSQL, a Kimball **Star Schema**, analytical SQL (CTEs, Window Functions, Cohort Retention, Pareto 80/20), and a **3-page Power BI Executive Dashboard**.

---

> **Full Documentation:** [Read the Detailed Project Report (PDF)](docs/olist_project_report.pdf)

---
## Tech Stack & Architecture

* **Database & ELT:** PostgreSQL 14, pgAdmin 4
* **Data Modeling:** Kimball Star Schema (1 Fact, 5 Dimensions), Mermaid.js ERD
* **Analytics & BI:** SQL (CTEs, Window Functions), Power BI Desktop, DAX
* **Version Control:** Git & GitHub

```text
Raw CSVs (8 tables)
   └──► [raw schema]       01_raw_schema.sql      (ELT staging: all TEXT, zero constraints)
           └──► [clean schema]     02_data_cleaning.sql   (Type casting, deduplication, category enrichment)
                   └──► [analytics schema] 03_star_schema.sql     (Kimball Star Schema + PKs/FKs/Indexes)
                           ├──► 04_business_queries.sql           (MoM Growth, Pareto 80/20, Cohort Retention, SLA)
                           └──► Power BI Executive Dashboard      (DAX Measures + 3-Page Interactive Report)
```

---

## Data Modeling & Engineering Highlights

* **Zero Fan-Out Architecture:** Pre-aggregated `order_payments` into `dim_payments` (1 row per `order_id`) and `order_reviews` prior to joining `fact_order_items` (112,650 rows), preventing many-to-many revenue inflation.
* **Data Quality & Deduplication:** Resolved Kaggle schema typos (`product_name_lenght`, `product_description_lenght`), standardized 610 missing product categories as `'unknown'`, preserved 13 untranslated Portuguese categories, and deduplicated `review_id` records using `ROW_NUMBER()`.
* **Referential Integrity & Performance:** Enforced Primary Keys, Foreign Keys, and B-Tree indexes on all join keys and filter columns in `analytics.fact_order_items`.
* **DAX Semantic Layer:** Built a dedicated `_Measures` table with 15+ custom DAX measures covering Revenue, GMV, Freight, AOV, Time Intelligence (MoM Growth), Fulfillment (`Delivered Order %`), Logistics SLA (`Late Delivery %`), and Customer Retention (`Repeat Customer Rate %`).

### Star Schema ERD

```mermaid
erDiagram
    fact_order_items }o--|| dim_date : "order_date_key = date_key"
    fact_order_items }o--|| dim_customers : "customer_id"
    fact_order_items }o--|| dim_products : "product_id"
    fact_order_items }o--|| dim_sellers : "seller_id"
    fact_order_items }o--o| dim_payments : "order_id"

    fact_order_items {
        text order_id PK
        int order_item_id PK
        int order_date_key FK
        text customer_id FK
        text product_id FK
        text seller_id FK
        text order_status
        numeric price
        numeric freight_value
        numeric total_item_value
        numeric review_score
        numeric delivery_days
        boolean is_late_delivery
    }

    dim_date {
        int date_key PK
        date full_date
        int year
        int quarter
        int month
        text year_month
        boolean is_weekend
    }

    dim_customers {
        text customer_id PK
        text customer_unique_id
        text customer_zip_code_prefix
        text customer_city
        text customer_state
    }

    dim_products {
        text product_id PK
        text product_category
        int product_weight_g
        int product_photos_qty
    }

    dim_sellers {
        text seller_id PK
        text seller_zip_code_prefix
        text seller_city
        text seller_state
    }

    dim_payments {
        text order_id PK
        text primary_payment_type
        int payment_count
        int max_installments
        numeric total_order_payment_value
        boolean used_voucher
    }
```

---

## Key Business Insights

1. **Logistics SLA Directly Drives Customer Satisfaction:** Late deliveries (~8% of delivered orders) cause average review scores to drop sharply from **~4.3 stars** (on-time) to **~2.5 stars** (late).
2. **Geographic Concentration:** São Paulo (`SP`), Rio de Janeiro (`RJ`), and Minas Gerais (`MG`) generate the majority of GMV, while northern and northeastern states experience significantly longer delivery lead times.
3. **Pareto (80/20) Category Concentration:** A small core of top categories (led by *Health & Beauty*, *Watches & Gifts*, and *Bed, Bath & Table*) accounts for 80% of total merchandise revenue.
4. **Low Repeat Purchase Rate (~3%):** Cohort retention analysis using `customer_unique_id` reveals that Olist operates primarily as a one-time acquisition marketplace, highlighting a major opportunity for loyalty and retention campaigns.

---

## Dashboard Preview

### 1. Executive Overview

![Executive Overview](docs/page1_executive.png)

### 2. Product & Seller Performance

![Product & Seller Performance](docs/page2_products.png)

### 3. Logistics, SLA & Retention

![Logistics, SLA & Retention](docs/page3_logistics.png)

---

## Repository Structure

```text
olist-ecommerce-sql-powerbi/
├── sql/
│   ├── 01_raw_schema.sql
│   ├── 02_data_cleaning.sql
│   ├── 03_star_schema.sql
│   └── 04_business_queries.sql
├── power_bi/
│   └── olist_executive_dashboard.pbix
├── docs/
│   ├── erd.md
│   ├── page1_executive.png
│   ├── page2_products.png
│   └── page3_logistics.png
├── .gitignore
└── README.md
```

---

## How to Reproduce

1. Download the [Olist Brazilian E-Commerce Dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) from Kaggle and extract the 8 CSVs (excluding `olist_geolocation_dataset.csv`) into a local `data/` folder.
2. Create a PostgreSQL database named `olist_analytics`.
3. Execute the scripts in `sql/` sequentially:
   * `01_raw_schema.sql` — creates the `raw` staging tables (import the 8 CSVs afterward via `\copy` or pgAdmin).
   * `02_data_cleaning.sql` — builds the typed, deduplicated `clean` schema.
   * `03_star_schema.sql` — builds the `analytics` Star Schema with PKs, FKs, and indexes.
   * `04_business_queries.sql` — runs executive and operational analytical queries.
4. Open `power_bi/olist_executive_dashboard.pbix` in Power BI Desktop and update the PostgreSQL data source credentials to `localhost:5432` to refresh the model.
