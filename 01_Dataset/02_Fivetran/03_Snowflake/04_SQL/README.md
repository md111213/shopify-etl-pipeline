 SQL

 Overview
This folder contains SQL scripts used for data cleaning, transformation, and business analysis.

Contents
- Data Cleaning
- KPI Queries
- Sales Analysis
- Customer Analysis
- Views


CREATE DATABASE shop; 
use shop;
show tables ;

-- Data Cleaning

DROP TABLE IF EXISTS customers_clean;
CREATE TABLE customers_clean AS
SELECT
    CAST(TRIM(LEADING '''' FROM TRIM(`Customer ID`)) AS CHAR(30))   AS customer_id,
    TRIM(`First Name`)                                              AS first_name,
    TRIM(`Last Name`)                                               AS last_name,
    CONCAT_WS(' ', TRIM(`First Name`), TRIM(`Last Name`))           AS full_name,
    CAST(LOWER(TRIM(`Email`)) AS CHAR(255))                         AS email,
    CASE WHEN LOWER(TRIM(`Accepts Email Marketing`)) IN ('yes','true','1')
         THEN 1 ELSE 0 END                                          AS accepts_email_marketing,
    TRIM(`Default Address City`)                                    AS city,
    UPPER(TRIM(`Default Address Province Code`))                    AS province_code,
    UPPER(TRIM(`Default Address Country Code`))                     AS country_code,
    NULLIF(TRIM(LEADING '''' FROM TRIM(`Default Address Zip`)), '') AS zip,
    NULLIF(TRIM(LEADING '''' FROM TRIM(`Phone`)), '')               AS phone,
    CAST(NULLIF(TRIM(`Total Spent`), '')  AS DECIMAL(12,2))         AS shopify_total_spent,
    CAST(NULLIF(TRIM(`Total Orders`), '') AS SIGNED)                AS shopify_total_orders,
    CASE WHEN `Tags` LIKE '%VIP%' THEN 1 ELSE 0 END                 AS is_vip,
    NULLIF(TRIM(`Tags`), '')                                        AS tags
FROM (
    SELECT c.*,
           ROW_NUMBER() OVER (PARTITION BY LOWER(TRIM(`Email`))
                              ORDER BY `Customer ID`) AS rn
    FROM customers_export c
) c
WHERE rn = 1
  AND NULLIF(TRIM(`Email`), '') IS NOT NULL;
  
  SELECT * FROM customers_clean;
  
  SHOW COLUMNS FROM customers_export;
  
  DROP TABLE IF EXISTS order_items_clean;
CREATE TABLE order_items_clean AS
SELECT
    CAST(TRIM(`Name`) AS CHAR(20))                                   AS order_no,
    CAST(LOWER(TRIM(`Email`)) AS CHAR(255))                          AS email,
    STR_TO_DATE(LEFT(TRIM(`Created at`), 19), '%Y-%m-%d %H:%i:%s')   AS created_at,
    CAST(REPLACE(REPLACE(REPLACE(TRIM(`Lineitem sku`), '\\n', ''), '\n', ''), '\r', '')
         AS CHAR(100))                                               AS sku,
    TRIM(REPLACE(REPLACE(REPLACE(`Lineitem name`, '\\n', ''), '\n', ''), '\r', ''))
                                                                     AS item_name,
    NULLIF(TRIM(`Vendor`), '')                                       AS vendor,
    CAST(NULLIF(TRIM(`Lineitem quantity`), '') AS SIGNED)            AS quantity,
    CAST(NULLIF(TRIM(`Lineitem price`), '') AS DECIMAL(12,2))        AS unit_price,
    CAST(NULLIF(TRIM(`Lineitem quantity`), '') AS SIGNED)
      * CAST(NULLIF(TRIM(`Lineitem price`), '') AS DECIMAL(12,2))    AS line_total
FROM orders_export_1
WHERE NULLIF(TRIM(`Name`), '') IS NOT NULL;

SELECT * FROM order_items_clean;

DROP TABLE IF EXISTS orders_clean;
CREATE TABLE orders_clean AS
SELECT
    CAST(TRIM(`Name`) AS CHAR(20))                                   AS order_no,
    CAST(LOWER(TRIM(`Email`)) AS CHAR(255))                          AS email,
    LOWER(TRIM(`Financial Status`))                                  AS financial_status,
    LOWER(TRIM(`Fulfillment Status`))                                AS fulfillment_status,
    UPPER(TRIM(`Currency`))                                          AS currency,
    CAST(NULLIF(TRIM(`Subtotal`), '') AS DECIMAL(12,2))              AS subtotal,
    COALESCE(CAST(NULLIF(TRIM(`Shipping`), '') AS DECIMAL(12,2)), 0) AS shipping,
    COALESCE(CAST(NULLIF(TRIM(`Taxes`), '')    AS DECIMAL(12,2)), 0) AS taxes,
    CAST(NULLIF(TRIM(`Total`), '') AS DECIMAL(12,2))                 AS total,
    COALESCE(CAST(NULLIF(TRIM(`Discount Amount`), '') AS DECIMAL(12,2)), 0)
                                                                     AS discount_amount,
    STR_TO_DATE(LEFT(TRIM(`Created at`), 19), '%Y-%m-%d %H:%i:%s')   AS created_at,
    UPPER(TRIM(`Shipping Country`))                                  AS shipping_country,
    TRIM(`Billing City`)                                             AS billing_city
FROM orders_export_1
WHERE NULLIF(TRIM(`Financial Status`), '') IS NOT NULL;

SELECT * FROM orders_clean;

DROP TABLE IF EXISTS products_clean;
CREATE TABLE products_clean AS
SELECT handle, title, vendor, product_type, status, sku,
       option1, option2, price, compare_at_price, inventory_qty
FROM (
    SELECT s.*,
           ROW_NUMBER() OVER (PARTITION BY sku ORDER BY handle) AS rn
    FROM (
        SELECT
            CAST(TRIM(`Handle`) AS CHAR(255))                         AS handle,
            MAX(NULLIF(TRIM(REPLACE(REPLACE(`Title`, '\\n', ''), '\n', '')), ''))
                OVER (PARTITION BY `Handle`)                          AS title,
            MAX(NULLIF(TRIM(`Vendor`), ''))  OVER (PARTITION BY `Handle`) AS vendor,
            MAX(NULLIF(TRIM(`Type`), ''))    OVER (PARTITION BY `Handle`) AS product_type,
            MAX(NULLIF(TRIM(`Status`), ''))  OVER (PARTITION BY `Handle`) AS status,
            CAST(NULLIF(REPLACE(REPLACE(REPLACE(TRIM(`Variant SKU`), '\\n', ''), '\n', ''), '\r', ''), '')
                 AS CHAR(100))                                        AS sku,
            NULLIF(TRIM(`Option1 Value`), '')                         AS option1,
            NULLIF(TRIM(`Option2 Value`), '')                         AS option2,
            CAST(NULLIF(TRIM(`Variant Price`), '')            AS DECIMAL(12,2)) AS price,
            CAST(NULLIF(TRIM(`Variant Compare At Price`), '') AS DECIMAL(12,2)) AS compare_at_price,
            CAST(NULLIF(TRIM(`Variant Inventory Qty`), '')    AS SIGNED)        AS inventory_qty
        FROM products_export_1
    ) s
    WHERE s.sku IS NOT NULL
) t
WHERE rn = 1;

SELECT * FROM products_clean;

ALTER TABLE customers_clean   ADD INDEX idx_c_email (email), ADD INDEX idx_c_id (customer_id);
ALTER TABLE orders_clean      ADD INDEX idx_o_order (order_no), ADD INDEX idx_o_email (email);
ALTER TABLE order_items_clean ADD INDEX idx_i_order (order_no), ADD INDEX idx_i_sku (sku);
ALTER TABLE products_clean    ADD INDEX idx_p_sku (sku);

SELECT 'customers' AS tbl, (SELECT COUNT(*) FROM customers_export) AS raw_rows, (SELECT COUNT(*) FROM customers_clean) AS clean_rows
UNION ALL
SELECT 'orders / line items', (SELECT COUNT(*) FROM orders_export_1), (SELECT COUNT(*) FROM order_items_clean)
UNION ALL
SELECT 'orders (headers)', (SELECT COUNT(*) FROM orders_export_1), (SELECT COUNT(*) FROM orders_clean)
UNION ALL
SELECT 'products / variants', (SELECT COUNT(*) FROM products_export_1), (SELECT COUNT(*) FROM products_clean);

SELECT o.order_no, o.email
FROM orders_clean o
LEFT JOIN customers_clean c ON c.email = o.email
WHERE c.email IS NULL;

SELECT DISTINCT i.sku, i.item_name
FROM order_items_clean i
LEFT JOIN products_clean p ON p.sku = i.sku
WHERE p.sku IS NULL;

SELECT o.order_no, o.subtotal, SUM(i.line_total) AS items_total
FROM orders_clean o
JOIN order_items_clean i ON i.order_no = o.order_no
GROUP BY o.order_no, o.subtotal
HAVING ABS(o.subtotal - SUM(i.line_total)) > 0.01;


-- KPI Queries and view

-- customer KPIs (repeat rate)

SELECT
    (SELECT COUNT(*) FROM customers_clean)           AS total_customers,
    COUNT(*)                                         AS customers_with_orders,
    SUM(n_orders > 1)                                AS repeat_customers,
    ROUND(100 * SUM(n_orders > 1) / COUNT(*), 1)     AS repeat_rate_pct
FROM (SELECT email, COUNT(*) AS n_orders FROM orders_clean GROUP BY email) t;

-- customer base of profile (VIP and email marketing)
SELECT
    COUNT(*)                                          AS total_customers,
    SUM(is_vip)                                       AS vip_customers,
    ROUND(100 * SUM(is_vip) / COUNT(*), 1)            AS vip_pct,
    SUM(accepts_email_marketing)                      AS email_opt_ins,
    ROUND(100 * SUM(accepts_email_marketing) / COUNT(*), 1) AS email_opt_in_pct,
    COUNT(DISTINCT country_code)                      AS countries
FROM customers_clean;

-- catalogue aur inventory KPIs

SELECT
    COUNT(DISTINCT handle)                   AS products,
    COUNT(*)                                 AS variants,
    SUM(inventory_qty)                       AS units_in_stock,
    ROUND(SUM(inventory_qty * price), 2)     AS stock_value_at_retail,
    ROUND(AVG(price), 2)                     AS avg_variant_price,
    SUM(status = 'active')                   AS active_variants
FROM products_clean;

-- order status KPIs (kitne orders kis haal mein)

SELECT
    SUM(financial_status = 'paid')           AS paid_orders,
    SUM(financial_status = 'pending')        AS pending_orders,
    SUM(financial_status = 'refunded')       AS refunded_orders,
    SUM(fulfillment_status = 'unfulfilled')  AS unfulfilled_orders,
    ROUND(AVG(discount_amount), 2)           AS avg_discount_per_order
FROM orders_clean;

-- Sales Analysis

-- Payment status ke hisaab se sales

SELECT financial_status,
       COUNT(*)                         AS orders,
       ROUND(SUM(total), 2)             AS amount,
       ROUND(100 * SUM(total) / SUM(SUM(total)) OVER (), 1) AS pct_of_gross
FROM orders_clean
GROUP BY financial_status
ORDER BY amount DESC;

-- Monthly sales trend

SELECT DATE_FORMAT(created_at, '%Y-%m')   AS month,
       COUNT(*)                           AS orders,
       ROUND(SUM(total), 2)               AS gross_sales,
       ROUND(SUM(CASE WHEN financial_status <> 'refunded' THEN total ELSE 0 END), 2) AS net_sales
FROM orders_clean
GROUP BY DATE_FORMAT(created_at, '%Y-%m')
ORDER BY month;

-- Daily sales trend

SELECT DATE(created_at) AS order_day,
       COUNT(*)         AS orders,
       ROUND(SUM(CASE WHEN financial_status <> 'refunded' THEN total ELSE 0 END), 2) AS net_sales
FROM orders_clean
GROUP BY DATE(created_at)
ORDER BY order_day;

USE shop;
-- Top 10 products by revenue
SELECT product_title,
       SUM(quantity)              AS units_sold,
       ROUND(SUM(line_total), 2)  AS revenue
FROM vw_order_details
WHERE is_refunded = 0
GROUP BY product_title
ORDER BY revenue DESC
LIMIT 10;

CREATE OR REPLACE VIEW vw_order_details AS
SELECT
    i.order_no,
    o.created_at                        AS order_date,
    o.financial_status,
    o.fulfillment_status,
    o.currency,
    o.shipping_country,
    i.email,
    c.customer_id,
    c.full_name                         AS customer_name,
    c.country_code                      AS customer_country,
    i.sku,
    i.item_name,
    COALESCE(p.title, i.item_name)      AS product_title,
    COALESCE(p.vendor, i.vendor)        AS vendor,
    p.product_type,
    i.quantity,
    i.unit_price,
    i.line_total,
    (o.financial_status = 'refunded')   AS is_refunded
FROM order_items_clean i
JOIN orders_clean o          ON o.order_no = i.order_no
LEFT JOIN customers_clean c  ON c.email    = i.email
LEFT JOIN products_clean p   ON p.sku      = i.sku;

SELECT * FROM vw_order_details;

-- Brand (vendor) ke hisaab se sales
SELECT vendor,
       COUNT(DISTINCT order_no)   AS orders,
       SUM(quantity)              AS units_sold,
       ROUND(SUM(line_total), 2)  AS revenue,
       ROUND(100 * SUM(line_total) / SUM(SUM(line_total)) OVER (), 1) AS revenue_share_pct
FROM vw_order_details
WHERE is_refunded = 0
GROUP BY vendor
ORDER BY revenue DESC;

-- Customer Analysis
SELECT c.full_name, c.email, c.country_code,
       COUNT(DISTINCT o.order_no)                  AS orders,
       ROUND(SUM(o.total), 2)                      AS net_spent,
       ROUND(AVG(o.total), 2)                      AS avg_order_value,
       MAX(o.created_at)                           AS last_order
FROM customers_clean c
JOIN orders_clean o ON o.email = c.email
WHERE o.financial_status <> 'refunded'
GROUP BY c.full_name, c.email, c.country_code
ORDER BY net_spent DESC;

-- Customer segments (spend ke hisaab se)
SELECT segment, COUNT(*) AS customers, ROUND(SUM(net_spent), 2) AS revenue
FROM (
    SELECT c.customer_id,
           COALESCE(SUM(CASE WHEN o.financial_status <> 'refunded' THEN o.total END), 0) AS net_spent,
           CASE
               WHEN COALESCE(SUM(CASE WHEN o.financial_status <> 'refunded' THEN o.total END), 0) = 0 THEN '0 - No purchase'
               WHEN SUM(CASE WHEN o.financial_status <> 'refunded' THEN o.total END) < 200            THEN '1 - Low (<200)'
               WHEN SUM(CASE WHEN o.financial_status <> 'refunded' THEN o.total END) < 500            THEN '2 - Medium (200-499)'
               ELSE '3 - High (500+)'
           END AS segment
    FROM customers_clean c
    LEFT JOIN orders_clean o ON o.email = c.email
    GROUP BY c.customer_id
) t
GROUP BY segment
ORDER BY segment;

-- Views

-- KPI summary

CREATE OR REPLACE VIEW vw_kpi_summary AS
SELECT
    COUNT(*)                                                         AS total_orders,
    COUNT(DISTINCT email)                                            AS buying_customers,
    ROUND(SUM(total), 2)                                             AS gross_sales,
    ROUND(SUM(CASE WHEN financial_status = 'refunded' THEN total ELSE 0 END), 2)  AS refunded_amount,
    ROUND(SUM(CASE WHEN financial_status <> 'refunded' THEN total ELSE 0 END), 2) AS net_sales,
    ROUND(SUM(CASE WHEN financial_status = 'paid' THEN total ELSE 0 END), 2)      AS paid_revenue,
    ROUND(SUM(CASE WHEN financial_status <> 'refunded' THEN total ELSE 0 END)
          / NULLIF(SUM(financial_status <> 'refunded'), 0), 2)       AS avg_order_value,
    ROUND(100 * SUM(financial_status = 'refunded') / COUNT(*), 1)    AS refund_rate_pct
FROM orders_clean;

-- Monthly sales

CREATE OR REPLACE VIEW vw_monthly_sales AS
SELECT DATE_FORMAT(created_at, '%Y-%m') AS month,
       COUNT(*)                         AS orders,
       ROUND(SUM(total), 2)             AS gross_sales,
       ROUND(SUM(CASE WHEN financial_status <> 'refunded' THEN total ELSE 0 END), 2) AS net_sales
FROM orders_clean
GROUP BY DATE_FORMAT(created_at, '%Y-%m');

-- Product Performance

CREATE OR REPLACE VIEW vw_product_sales AS
SELECT product_title, vendor, product_type,
       SUM(quantity)              AS units_sold,
       ROUND(SUM(line_total), 2)  AS revenue
FROM vw_order_details
WHERE is_refunded = 0
GROUP BY product_title, vendor, product_type;

-- Country wise sale

CREATE OR REPLACE VIEW vw_country_sales AS
SELECT shipping_country,
       COUNT(DISTINCT order_no)   AS orders,
       ROUND(SUM(line_total), 2)  AS revenue
FROM vw_order_details
WHERE is_refunded = 0
GROUP BY shipping_country;

SHOW FULL TABLES IN shop WHERE TABLE_TYPE = 'VIEW';

SELECT * FROM vw_kpi_summary;
