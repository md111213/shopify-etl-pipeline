# Workflow

![Architecture](architecture_diagram.png)

## 1. Extract
Export three CSV files from Shopify: `customers_export.csv`, `orders_export_1.csv`, `products_export_1.csv`.

## 2. Load
Import the CSVs into MySQL (database `shop`) with the Workbench Table Data Import Wizard. The raw tables `customers_export`, `orders_export_1` and `products_export_1` are never edited.

## 3. Transform (SQL, `sql/shop_analysis.sql`)
| Step | Output | What it fixes |
|---|---|---|
| Customers | `customers_clean` | Removes the leading `'` from IDs, phone and zip; drops duplicate emails; casts numbers |
| Line items | `order_items_clean` | Removes newlines from SKU and item name; parses text dates; adds `line_total` |
| Orders | `orders_clean` | Keeps one row per order (the header row that holds status and total) |
| Products | `products_clean` | Copies title, vendor and type to every variant row; drops image-only rows |
| Checks | queries | Row counts, orders without customers, SKUs without products, subtotal vs line items |

## 4. Model (views)
`vw_order_details` joins line items, orders, customers and products. Reporting views sit on top: `vw_kpi_summary`, `vw_monthly_sales`, `vw_product_sales`, `vw_brand_sales`, `vw_country_sales`, `vw_customer_summary`, `vw_inventory_status`.

## 5. Report
- **Power BI:** load the views (MySQL connector, or the CSVs in `data/`). Three pages: Sales Overview, Products and Inventory, Customers.
- **Excel:** `Shopify_Sales_Dashboard.xlsx` with Dashboard, KPI Report, Pivot Tables and data sheets, all driven by formulas.
- **HTML:** `dashboard/index.html`, viewable in any browser or on GitHub Pages.

## 6. Refresh
1. Export new CSVs from Shopify and re-import them into the raw tables.
2. Run `sql/shop_analysis.sql` from top to bottom.
3. Power BI: Home, Refresh. Excel: paste the new view output into the `Data_` sheets.

## Business rules
- Net sales = gross sales minus refunded orders.
- Average order value = net sales / non-refunded orders.
- Repeat customer = a customer with more than one order.
