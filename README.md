# Zara Global Retail Analytics

An end-to-end capstone project analysing Zara's global retail data with SQL, Power BI, Python and Generative AI.

## Dataset

| File | Rows | Contents |
|---|---|---|
| transactions.csv | 6,416,827 | Sales and return lines |
| customers.csv | 1,643,306 | Customer details |
| products.csv | 17,940 | Product details and costs |
| stores.csv | 35 | Store locations |
| employees.csv | 404 | Store staff |
| discounts.csv | 181 | Discount campaigns |

The data covers 1 January 2023 to 18 March 2025. Raw files are not included because of their size.

## Tools Used
- **SQL (MySQL):** data cleaning and business analysis
- **Power BI:** data modelling, DAX and dashboard
- **Python:** NumPy, Pandas, Matplotlib and Seaborn
- **Generative AI and n8n:** prompt testing, text-to-SQL and automation

## Key Figures (USD)

| Metric | Value |
|---|---|
| Gross Sales | 299.20M |
| Refunds | 16.72M |
| Net Sales | 282.48M |
| Gross Margin % | 61.27% |
| Active Customers | 1,283,707 |
| Repeat Rate | 73.86% |
| Return Rate (units) | 5.58% |

## Key Insights
- Net sales grew **12.95%**, from 123.81M in 2023 to 139.84M in 2024.
- Gross margin falls from **65.79%** at full price to **19.45%** at a 60% discount.
- Average daily sales on weekends are about **double** those on weekdays.
- December brings about **19%** of yearly net sales.

## Recommendations
- Limit deep discounts and check margin before launching a campaign.
- Plan stock and staff around weekends, evenings and December.
- Use customer segments to target retention offers.

## Dashboard Pages
1. Sales Overview
2. Product and Category
3. Discounts and Campaigns
4. Customers
5. Returns
6. Stores and Staff

The dashboard also has Store Detail (drill-through), Store Tooltip and Info pages.

## Author
**Kunal**
