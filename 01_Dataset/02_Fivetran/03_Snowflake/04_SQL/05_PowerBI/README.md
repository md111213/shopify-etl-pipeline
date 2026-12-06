# Shopify Sales Analysis

End-to-end analysis of a Shopify export (customers, orders, products): SQL cleaning, KPIs, sales and customer analysis, views, and a Power BI dashboard.

## Project structure
| Folder | Contents |
|---|---|
| `sql/` | `shop_analysis.sql`: data cleaning, KPI queries, sales analysis, customer analysis, views (MySQL 8) |
| `data/` | Cleaned tables exported from the SQL views (CSV) |
| `powerbi/` | Power BI dashboard (.pbix), dashboard PDF, DAX measures and page layout |
| `dashboard/` | `index.html`: browser version of the dashboard (no install needed) |
| `screenshots/` | Dashboard screenshots |

## Power BI
### Overview
This folder contains the Power BI dashboard and supporting files.

### Contents
- Dashboard (.pbix)
- Dashboard PDF
- Dashboard screenshots

## Key findings
- 20 orders from 9 customers: gross sales 4,714.10, net sales 2,955.45 (refunds excluded)
- Refund rate is 35% (7 of 20 orders)
- VANS is the top brand by revenue (768.70), followed by DR MARTENS (687.00)
- Spain is the top shipping country by revenue (1,208.80)

## Data cleaning highlights
- Removed leading apostrophes from customer IDs, phone numbers and zip codes
- Removed stray newline characters from SKUs and product names so orders join to products
- Rebuilt one-row-per-order and one-row-per-product tables from Shopify's multi-row export format
- Converted text dates and numbers to proper types

## How to run
1. Import the three Shopify CSVs into a MySQL database named `shop`.
2. Run `sql/shop_analysis.sql` from top to bottom.
3. Open the `.pbix` in Power BI Desktop and refresh, or load the CSVs from `data/`.
