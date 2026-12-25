# ER Diagram

```mermaid
erDiagram
    fact_order_items }o--|| dim_date : "order_date_key = date_key"
    fact_order_items }o--|| dim_customers : "customer_id"
    fact_order_items }o--|| dim_products : "product_id"
    fact_order_items }o--|| dim_sellers : "seller_id"
    fact_order_items }o--o| dim_payments : "order_id (1:M via order_id)"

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
