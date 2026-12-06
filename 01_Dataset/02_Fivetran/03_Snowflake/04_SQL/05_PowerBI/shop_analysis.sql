/* =====================================================================
   SHOP ANALYSIS  (MySQL 8.0+ / MySQL Workbench)
   Source tables (imported via Workbench wizard, kept untouched):
     customers_export, orders_export_1, products_export_1
   Run top to bottom. Raw tables are never modified (no UPDATE/DELETE),
   so Workbench "safe update mode" will not complain.

   NOTE: Column names below assume the wizard kept the original CSV
   headers (e.g. `Customer ID`, `Lineitem price`). Check with:
       SHOW COLUMNS FROM orders_export_1;
   If a name differs, just edit it in this script.
   ===================================================================== */

USE shop;


/* =====================================================================
   1. DATA CLEANING
   Problems found in the raw Shopify export:
   - Customer ID / Phone / Zip start with an apostrophe  ('9686337159254)
   - SKUs and item names contain stray newline characters (AD-04\n-OS-blue)
   - Orders: only the FIRST row of each order has status/total/subtotal;
     the other rows (extra line items) have those columns blank
   - Products: only the first row of a product has Title/Vendor/Type;
     other rows are extra variants or images
   - "Created at" is text with a timezone suffix (+0530)
   - Everything may have come in as text -> cast to proper types
   Strategy: build clean tables with CREATE TABLE ... AS SELECT.
   ===================================================================== */

-- 1.1 customers_clean : one row per customer -------------------------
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
WHERE rn = 1                                  -- removes duplicate emails
  AND NULLIF(TRIM(`Email`), '') IS NOT NULL;


-- 1.2 order_items_clean : one row per line item ----------------------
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


-- 1.3 orders_clean : one row per ORDER (header rows only) ------------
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
WHERE NULLIF(TRIM(`Financial Status`), '') IS NOT NULL;   -- header row of each order


-- 1.4 products_clean : one row per VARIANT (SKU) ---------------------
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
            -- Title/Vendor/Type/Status exist only on the first row -> spread to all rows of the handle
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
    WHERE s.sku IS NOT NULL               -- drops image-only rows
) t
WHERE rn = 1;                             -- one row per SKU


-- 1.5 Indexes (speeds up joins, nothing else changes) ----------------
ALTER TABLE customers_clean   ADD INDEX idx_c_email (email), ADD INDEX idx_c_id (customer_id);
ALTER TABLE orders_clean      ADD INDEX idx_o_order (order_no), ADD INDEX idx_o_email (email);
ALTER TABLE order_items_clean ADD INDEX idx_i_order (order_no), ADD INDEX idx_i_sku (sku);
ALTER TABLE products_clean    ADD INDEX idx_p_sku (sku);


-- 1.6 Data quality checks (all of these should look sane) ------------
-- a) Row counts: raw vs clean
SELECT 'customers' AS tbl, (SELECT COUNT(*) FROM customers_export)  AS raw_rows, (SELECT COUNT(*) FROM customers_clean)   AS clean_rows
UNION ALL
SELECT 'orders / line items', (SELECT COUNT(*) FROM orders_export_1), (SELECT COUNT(*) FROM order_items_clean)
UNION ALL
SELECT 'orders (headers)',    (SELECT COUNT(*) FROM orders_export_1), (SELECT COUNT(*) FROM orders_clean)
UNION ALL
SELECT 'products / variants', (SELECT COUNT(*) FROM products_export_1), (SELECT COUNT(*) FROM products_clean);

-- b) Orders whose email has no customer record
SELECT o.order_no, o.email
FROM orders_clean o
LEFT JOIN customers_clean c ON c.email = o.email
WHERE c.email IS NULL;

-- c) Line items whose SKU is not in the product catalogue
SELECT DISTINCT i.sku, i.item_name
FROM order_items_clean i
LEFT JOIN products_clean p ON p.sku = i.sku
WHERE p.sku IS NULL;

-- d) Order subtotal vs sum of its line items (differences = discounts / data issues)
SELECT o.order_no, o.subtotal, SUM(i.line_total) AS items_total
FROM orders_clean o
JOIN order_items_clean i ON i.order_no = o.order_no
GROUP BY o.order_no, o.subtotal
HAVING ABS(o.subtotal - SUM(i.line_total)) > 0.01;

-- e) NULL check on key columns
SELECT
    SUM(total IS NULL)            AS null_total,
    SUM(created_at IS NULL)       AS null_date,
    SUM(financial_status IS NULL) AS null_status
FROM orders_clean;

-- f) Duplicate order numbers (should return nothing)
SELECT order_no, COUNT(*) FROM orders_clean GROUP BY order_no HAVING COUNT(*) > 1;


/* =====================================================================
   2. KPI QUERIES
   Definitions used:
     gross_sales  = total of all orders
     refunded     = total of orders with status 'refunded'
     net_sales    = gross_sales - refunded
     AOV          = net_sales / number of non-refunded orders
   ===================================================================== */

-- 2.0 Helper view used by the analysis queries below (one row per line item
--     with order, customer and product details attached)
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


-- 2.1 Headline KPIs (single row)
SELECT
    COUNT(*)                                                         AS total_orders,
    COUNT(DISTINCT email)                                            AS buying_customers,
    ROUND(SUM(total), 2)                                             AS gross_sales,
    ROUND(SUM(CASE WHEN financial_status = 'refunded' THEN total ELSE 0 END), 2) AS refunded_amount,
    ROUND(SUM(CASE WHEN financial_status <> 'refunded' THEN total ELSE 0 END), 2) AS net_sales,
    ROUND(SUM(CASE WHEN financial_status = 'paid' THEN total ELSE 0 END), 2)     AS paid_revenue,
    ROUND(SUM(CASE WHEN financial_status = 'pending' THEN total ELSE 0 END), 2)  AS pending_revenue,
    ROUND(SUM(CASE WHEN financial_status <> 'refunded' THEN total ELSE 0 END)
          / NULLIF(SUM(financial_status <> 'refunded'), 0), 2)       AS avg_order_value,
    ROUND(100 * SUM(financial_status = 'refunded') / COUNT(*), 1)    AS refund_rate_pct,
    ROUND(100 * SUM(fulfillment_status = 'unfulfilled') / COUNT(*), 1) AS unfulfilled_pct
FROM orders_clean;

-- 2.2 Units sold & items per order (excluding refunded orders)
SELECT
    SUM(quantity)                                   AS units_sold,
    COUNT(DISTINCT order_no)                        AS orders,
    ROUND(SUM(quantity) / COUNT(DISTINCT order_no), 2) AS avg_items_per_order,
    COUNT(DISTINCT sku)                             AS distinct_skus_sold
FROM vw_order_details
WHERE is_refunded = 0;

-- 2.3 Customer KPIs
SELECT
    (SELECT COUNT(*) FROM customers_clean)                          AS total_customers,
    COUNT(*)                                                        AS customers_with_orders,
    SUM(n_orders > 1)                                               AS repeat_customers,
    ROUND(100 * SUM(n_orders > 1) / COUNT(*), 1)                    AS repeat_rate_pct
FROM (SELECT email, COUNT(*) AS n_orders FROM orders_clean GROUP BY email) t;

-- 2.4 Catalogue KPIs
SELECT
    COUNT(DISTINCT handle)                          AS products,
    COUNT(*)                                        AS variants,
    SUM(inventory_qty)                              AS units_in_stock,
    ROUND(SUM(inventory_qty * price), 2)            AS stock_value_at_retail,
    SUM(status = 'active')                          AS active_variants
FROM products_clean;


/* =====================================================================
   3. SALES ANALYSIS
   (refunded orders are excluded from revenue unless stated)
   ===================================================================== */

-- 3.1 Orders and value by payment status
SELECT financial_status,
       COUNT(*)                         AS orders,
       ROUND(SUM(total), 2)             AS amount,
       ROUND(100 * SUM(total) / SUM(SUM(total)) OVER (), 1) AS pct_of_gross
FROM orders_clean
GROUP BY financial_status
ORDER BY amount DESC;

-- 3.2 Monthly sales trend
SELECT DATE_FORMAT(created_at, '%Y-%m')   AS month,
       COUNT(*)                           AS orders,
       ROUND(SUM(total), 2)               AS gross_sales,
       ROUND(SUM(CASE WHEN financial_status <> 'refunded' THEN total ELSE 0 END), 2) AS net_sales
FROM orders_clean
GROUP BY DATE_FORMAT(created_at, '%Y-%m')
ORDER BY month;

-- 3.3 Daily sales trend
SELECT DATE(created_at) AS order_day,
       COUNT(*)         AS orders,
       ROUND(SUM(CASE WHEN financial_status <> 'refunded' THEN total ELSE 0 END), 2) AS net_sales
FROM orders_clean
GROUP BY DATE(created_at)
ORDER BY order_day;

-- 3.4 Top 10 products by revenue
SELECT product_title,
       SUM(quantity)              AS units_sold,
       ROUND(SUM(line_total), 2)  AS revenue
FROM vw_order_details
WHERE is_refunded = 0
GROUP BY product_title
ORDER BY revenue DESC
LIMIT 10;

-- 3.5 Sales by brand (vendor)
SELECT vendor,
       COUNT(DISTINCT order_no)   AS orders,
       SUM(quantity)              AS units_sold,
       ROUND(SUM(line_total), 2)  AS revenue,
       ROUND(100 * SUM(line_total) / SUM(SUM(line_total)) OVER (), 1) AS revenue_share_pct
FROM vw_order_details
WHERE is_refunded = 0
GROUP BY vendor
ORDER BY revenue DESC;

-- 3.6 Sales by product type
SELECT COALESCE(product_type, 'Unknown') AS product_type,
       SUM(quantity)                      AS units_sold,
       ROUND(SUM(line_total), 2)          AS revenue
FROM vw_order_details
WHERE is_refunded = 0
GROUP BY COALESCE(product_type, 'Unknown')
ORDER BY revenue DESC;

-- 3.7 Sales by shipping country
SELECT shipping_country,
       COUNT(DISTINCT order_no)   AS orders,
       ROUND(SUM(line_total), 2)  AS revenue
FROM vw_order_details
WHERE is_refunded = 0
GROUP BY shipping_country
ORDER BY revenue DESC;

-- 3.8 Refund analysis: which brands / products get refunded most
SELECT vendor,
       COUNT(DISTINCT order_no)                              AS orders,
       COUNT(DISTINCT CASE WHEN is_refunded = 1 THEN order_no END) AS refunded_orders,
       ROUND(100 * COUNT(DISTINCT CASE WHEN is_refunded = 1 THEN order_no END)
             / COUNT(DISTINCT order_no), 1)                  AS refund_rate_pct
FROM vw_order_details
GROUP BY vendor
ORDER BY refund_rate_pct DESC;

-- 3.9 Products that were never sold (dead stock)
SELECT p.title, p.vendor, p.sku, p.price, p.inventory_qty
FROM products_clean p
LEFT JOIN order_items_clean i ON i.sku = p.sku
WHERE i.sku IS NULL
ORDER BY p.inventory_qty DESC;

-- 3.10 Stock vs sales (reorder watch): units sold vs units left, per SKU sold
SELECT p.sku, p.title, p.inventory_qty AS in_stock, SUM(i.quantity) AS units_sold
FROM products_clean p
JOIN order_items_clean i ON i.sku = p.sku
GROUP BY p.sku, p.title, p.inventory_qty
ORDER BY units_sold DESC, in_stock ASC;

-- 3.11 Orders with more than one item (basket analysis: which pairs sell together)
SELECT a.product_title AS product_a, b.product_title AS product_b, COUNT(*) AS times_together
FROM vw_order_details a
JOIN vw_order_details b
  ON a.order_no = b.order_no AND a.sku < b.sku
GROUP BY a.product_title, b.product_title
ORDER BY times_together DESC
LIMIT 10;


/* =====================================================================
   4. CUSTOMER ANALYSIS
   ===================================================================== */

-- 4.1 Top customers by net spend (refunds excluded)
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

-- 4.2 Customer segments by spend
SELECT segment, COUNT(*) AS customers, ROUND(SUM(net_spent), 2) AS revenue
FROM (
    SELECT c.customer_id,
           COALESCE(SUM(CASE WHEN o.financial_status <> 'refunded' THEN o.total END), 0) AS net_spent,
           CASE
               WHEN COALESCE(SUM(CASE WHEN o.financial_status <> 'refunded' THEN o.total END), 0) = 0   THEN '0 - No purchase'
               WHEN SUM(CASE WHEN o.financial_status <> 'refunded' THEN o.total END) < 200              THEN '1 - Low (<200)'
               WHEN SUM(CASE WHEN o.financial_status <> 'refunded' THEN o.total END) < 500              THEN '2 - Medium (200-499)'
               ELSE '3 - High (500+)'
           END AS segment
    FROM customers_clean c
    LEFT JOIN orders_clean o ON o.email = c.email
    GROUP BY c.customer_id
) t
GROUP BY segment
ORDER BY segment;

-- 4.3 New vs repeat customers
SELECT CASE WHEN n_orders = 1 THEN 'One-time' ELSE 'Repeat' END AS customer_type,
       COUNT(*)              AS customers,
       ROUND(SUM(spent), 2)  AS revenue
FROM (
    SELECT email, COUNT(*) AS n_orders, SUM(total) AS spent
    FROM orders_clean
    WHERE financial_status <> 'refunded'
    GROUP BY email
) t
GROUP BY CASE WHEN n_orders = 1 THEN 'One-time' ELSE 'Repeat' END;

-- 4.4 Customers by country / city
SELECT c.country_code, c.city,
       COUNT(DISTINCT c.customer_id)                                       AS customers,
       ROUND(COALESCE(SUM(CASE WHEN o.financial_status <> 'refunded' THEN o.total END), 0), 2) AS net_spent
FROM customers_clean c
LEFT JOIN orders_clean o ON o.email = c.email
GROUP BY c.country_code, c.city
ORDER BY net_spent DESC;

-- 4.5 Customers who never ordered (re-engagement list)
SELECT c.customer_id, c.full_name, c.email, c.country_code, c.accepts_email_marketing
FROM customers_clean c
LEFT JOIN orders_clean o ON o.email = c.email
WHERE o.order_no IS NULL;

-- 4.6 Customers with refunds
SELECT c.full_name, c.email,
       SUM(o.financial_status = 'refunded')             AS refunded_orders,
       ROUND(SUM(CASE WHEN o.financial_status = 'refunded' THEN o.total ELSE 0 END), 2) AS refunded_amount
FROM customers_clean c
JOIN orders_clean o ON o.email = c.email
GROUP BY c.full_name, c.email
HAVING refunded_orders > 0
ORDER BY refunded_amount DESC;

-- 4.7 VIP vs non-VIP
SELECT CASE WHEN c.is_vip = 1 THEN 'VIP' ELSE 'Regular' END AS tier,
       COUNT(DISTINCT c.customer_id)               AS customers,
       COUNT(o.order_no)                           AS orders,
       ROUND(COALESCE(SUM(o.total), 0), 2)         AS revenue
FROM customers_clean c
LEFT JOIN orders_clean o ON o.email = c.email AND o.financial_status <> 'refunded'
GROUP BY CASE WHEN c.is_vip = 1 THEN 'VIP' ELSE 'Regular' END;

-- 4.8 Recency: days since last order
SELECT c.full_name, c.email,
       MAX(o.created_at)                                   AS last_order,
       DATEDIFF(CURDATE(), DATE(MAX(o.created_at)))        AS days_since_last_order
FROM customers_clean c
JOIN orders_clean o ON o.email = c.email
GROUP BY c.full_name, c.email
ORDER BY days_since_last_order;

-- 4.9 Reconcile: Shopify's "Total Spent" vs what the orders table says
SELECT c.full_name, c.shopify_total_spent,
       ROUND(COALESCE(SUM(o.total), 0), 2) AS spent_in_orders_file,
       c.shopify_total_orders,
       COUNT(o.order_no)                   AS orders_in_orders_file
FROM customers_clean c
LEFT JOIN orders_clean o ON o.email = c.email
GROUP BY c.full_name, c.shopify_total_spent, c.shopify_total_orders;


/* =====================================================================
   5. VIEWS  (reusable for dashboards / Power BI / Tableau)
   vw_order_details was already created in 2.0
   ===================================================================== */

-- 5.1 One-row KPI summary
CREATE OR REPLACE VIEW vw_kpi_summary AS
SELECT
    COUNT(*)                                                         AS total_orders,
    COUNT(DISTINCT email)                                            AS buying_customers,
    ROUND(SUM(total), 2)                                             AS gross_sales,
    ROUND(SUM(CASE WHEN financial_status = 'refunded' THEN total ELSE 0 END), 2)  AS refunded_amount,
    ROUND(SUM(CASE WHEN financial_status <> 'refunded' THEN total ELSE 0 END), 2) AS net_sales,
    ROUND(SUM(CASE WHEN financial_status <> 'refunded' THEN total ELSE 0 END)
          / NULLIF(SUM(financial_status <> 'refunded'), 0), 2)       AS avg_order_value,
    ROUND(100 * SUM(financial_status = 'refunded') / COUNT(*), 1)    AS refund_rate_pct
FROM orders_clean;

-- 5.2 Monthly sales
CREATE OR REPLACE VIEW vw_monthly_sales AS
SELECT DATE_FORMAT(created_at, '%Y-%m') AS month,
       COUNT(*)                         AS orders,
       ROUND(SUM(total), 2)             AS gross_sales,
       ROUND(SUM(CASE WHEN financial_status <> 'refunded' THEN total ELSE 0 END), 2) AS net_sales
FROM orders_clean
GROUP BY DATE_FORMAT(created_at, '%Y-%m');

-- 5.3 Product performance
CREATE OR REPLACE VIEW vw_product_sales AS
SELECT product_title, vendor, product_type,
       SUM(quantity)              AS units_sold,
       ROUND(SUM(line_total), 2)  AS revenue
FROM vw_order_details
WHERE is_refunded = 0
GROUP BY product_title, vendor, product_type;

-- 5.4 Brand performance
CREATE OR REPLACE VIEW vw_brand_sales AS
SELECT vendor,
       COUNT(DISTINCT order_no)   AS orders,
       SUM(quantity)              AS units_sold,
       ROUND(SUM(line_total), 2)  AS revenue
FROM vw_order_details
WHERE is_refunded = 0
GROUP BY vendor;

-- 5.5 Sales by country
CREATE OR REPLACE VIEW vw_country_sales AS
SELECT shipping_country,
       COUNT(DISTINCT order_no)   AS orders,
       ROUND(SUM(line_total), 2)  AS revenue
FROM vw_order_details
WHERE is_refunded = 0
GROUP BY shipping_country;

-- 5.6 Customer 360
CREATE OR REPLACE VIEW vw_customer_summary AS
SELECT c.customer_id, c.full_name, c.email, c.city, c.country_code,
       c.is_vip, c.accepts_email_marketing,
       COUNT(o.order_no)                                                       AS total_orders,
       ROUND(COALESCE(SUM(CASE WHEN o.financial_status <> 'refunded' THEN o.total END), 0), 2) AS net_spent,
       ROUND(COALESCE(SUM(CASE WHEN o.financial_status =  'refunded' THEN o.total END), 0), 2) AS refunded_amount,
       MIN(o.created_at)                                                       AS first_order,
       MAX(o.created_at)                                                       AS last_order,
       CASE
           WHEN COUNT(o.order_no) = 0 THEN 'No orders'
           WHEN COUNT(o.order_no) = 1 THEN 'One-time'
           ELSE 'Repeat'
       END                                                                     AS customer_type
FROM customers_clean c
LEFT JOIN orders_clean o ON o.email = c.email
GROUP BY c.customer_id, c.full_name, c.email, c.city, c.country_code, c.is_vip, c.accepts_email_marketing;

-- 5.7 Inventory with sales (stock planning)
CREATE OR REPLACE VIEW vw_inventory_status AS
SELECT p.sku, p.title, p.vendor, p.product_type, p.price, p.inventory_qty,
       COALESCE(SUM(i.quantity), 0) AS units_sold
FROM products_clean p
LEFT JOIN order_items_clean i ON i.sku = p.sku
GROUP BY p.sku, p.title, p.vendor, p.product_type, p.price, p.inventory_qty;

-- Try the views:
SELECT * FROM vw_kpi_summary;
SELECT * FROM vw_customer_summary ORDER BY net_spent DESC;
SELECT * FROM vw_brand_sales ORDER BY revenue DESC;
