# Project Report: Shopify Sales Analysis

## 1. Objective
Build a reliable reporting layer on top of Shopify exports and use it to describe sales, products and customers.

## 2. Data
| File | Rows | Notes |
|---|---|---|
| customers_export.csv | 10 | One row per customer |
| orders_export_1.csv | 35 line items, 20 orders | Status and totals only on the first row of each order |
| products_export_1.csv | 147 variants (30 products) | Title and vendor only on the first row of each product |

## 3. Method
Raw tables stay unchanged. Clean tables are rebuilt from them with `CREATE TABLE ... AS SELECT`, so the whole process can be re-run. Details are in `workflow.md`; the code is in `sql/shop_analysis.sql`.

## 4. Data quality
| Issue | Fix |
|---|---|
| Leading apostrophe in customer ID, phone, zip | Trimmed |
| Newlines inside SKUs and item names, which break order-to-product joins | Removed |
| Multi-row orders and products | Header rows split from line items; values copied across variants |
| Dates stored as text with timezone | Parsed to datetime |
| Numbers stored as text | Cast to DECIMAL / INT |
| Checks after cleaning | Every order has a customer; every sold SKU is in the catalogue |

## 5. Results
**Sales:** gross 4,714.10; refunded 1,758.65; net 2,955.45; average order value 227.34; refund rate 35%.
**Payment status:** paid 897.85, pending 2,057.60, refunded 1,758.65.
**Brands:** VANS 768.70, DR MARTENS 687.00, PALLADIUM 479.85, ADIDAS 390.00.
**Countries:** ES 1,208.80, US 808.85, AU 498.95, GB 279.90.
**Customers:** 10 customers, 9 with orders, 6 repeat (66.7%), 2 VIP, no email opt-ins.
**Inventory:** 147 SKUs, 4,872 units, 125 SKUs never sold.

## 6. Deliverables
SQL script, 9 data CSVs, Power BI build guide and DAX notes, Excel workbook, HTML dashboard, screenshots, this documentation.

## 7. Limitations
- Only 20 orders and one month: trends and seasonality cannot be judged.
- Customer `Total Spent` in the export does not match the orders file, so the orders file is used as the source of truth.
- No cost data, so margin is not calculated.
- Currency is as exported (INR).

## 8. Recommendations
1. Investigate the 35% refund rate by brand and product.
2. Follow up on pending orders to turn sales into cash.
3. Review the 125 unsold SKUs before reordering stock.
4. Reward repeat and VIP customers.
