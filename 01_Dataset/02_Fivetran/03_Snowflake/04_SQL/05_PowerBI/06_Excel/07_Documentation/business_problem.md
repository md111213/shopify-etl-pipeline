# Business Problem

## Context
An online store sells footwear and accessories (Vans, Dr. Martens, Adidas, Nike, Palladium and others) on Shopify. The owner can export customers, orders and products, but the raw exports are hard to use: orders and products span several rows each, IDs carry stray characters, and no report shows how the business is doing.

## Questions the analysis answers
1. How much did we sell, and how much of it was refunded?
2. Which brands, products and countries earn the most revenue?
3. Who are the best customers, and how many come back?
4. Which products sit in stock without selling?
5. How much of the revenue is actually paid, and how much is still pending?

## What the data shows
| Finding | Number |
|---|---|
| Gross sales | 4,714.10 (20 orders) |
| Refunded | 1,758.65 (7 orders, 35% refund rate) |
| Net sales | 2,955.45 |
| Paid vs pending | Only 897.85 is paid; 2,057.60 is still pending |
| Top brand | VANS, 768.70, then DR MARTENS, 687.00 |
| Top country | Spain, 1,208.80 |
| Repeat customers | 6 of 9 buying customers ordered more than once |
| Unsold stock | 125 of 147 SKUs have no sale; 4,872 units in stock |

## Business impact
- A 35% refund rate removes more than a third of gross sales. Refund reasons by product and brand should be reviewed first.
- Most revenue is pending, so cash collection matters as much as sales volume.
- Sales are concentrated in 8 brands while most of the catalogue has not sold. Stock buying and promotions should follow what sells.
- Repeat customers are the core of revenue; a loyalty or VIP offer is a low-cost next step.

## Limits of this analysis
The export holds 20 orders from a single month (August 2026), and the customer data is sample data. The method is sound, but the findings are an illustration and should be re-run on a full export before acting on them. Amounts are in the store currency as exported (INR).
