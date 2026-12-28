					  -- ----------------------------
                         ## Business questions ##
					  -- ----------------------------
  
-- ----------------------------------------------------------------
-- Store and country performance. For each country and store, 
-- return net sales, units sold, sale invoices, basket value and 
-- gross margin %. Rank stores within their country with RANK, 
-- and name the strongest and weakest store in each country. 
-- ----------------------------------------------------------------

WITH storesales AS (
SELECT sc.store_id,
SUM(
	CASE 
		WHEN sc.transaction_type = "Return" 
        THEN ABS(sc.line_total_usd)
        ELSE 0
	END) AS return_net_sales,
SUM(
	CASE
		WHEN sc.transaction_type = "Sale"
		THEN sc.line_total_usd
		ELSE 0
	END) AS gross_sales,
SUM(
	CASE 
		WHEN sc.transaction_type = "Sale" 
        THEN sc.quantity
        ELSE 0
	END) AS units_sold,
COUNT(
	DISTINCT CASE 
		WHEN sc.transaction_type = "Sale" 
        THEN sc.invoice_id
	END) AS sale_invoices,
SUM(
	CASE 
		WHEN sc.transaction_type = "Sale" 
        THEN p.production_cost * sc.quantity
        ELSE 0
	END) AS cost_of_goods
FROM sales_clean_table sc
JOIN products p 
ON p.product_id = sc.product_id
GROUP BY sc.store_id),

calculations AS (
SELECT s.country, s.store_id, s.store_name,
(ss.gross_sales - ss.return_net_sales) AS net_sales,
ss.return_net_sales, ss.units_sold, ss.sale_invoices,
(ss.gross_sales / ss.sale_invoices) AS basket_value,
((ss.gross_sales - ss.cost_of_goods) * 100) / ss.gross_sales AS gross_margin_pct
FROM storesales ss
JOIN stores s
ON s.store_id = ss.store_id),

ranked_stores AS (
SELECT *,
RANK() OVER(
		PARTITION BY country 
        ORDER BY net_sales DESC
        ) AS rnk,
RANK() OVER(
		PARTITION BY country 
        ORDER BY net_sales ASC
        ) AS rnk_low
FROM calculations)

SELECT *,
	CASE 
		WHEN rnk = 1 THEN 'Strongest Store'
        WHEN rnk_low = 1 THEN 'Weakest Store'
	END AS store_performance
FROM ranked_stores
ORDER BY country, rnk;





-- -------------------------------------------------------------------
-- Sales trend and seasonality. Return monthly net sales for 2023 
-- and 2024 with year-over-year growth for the same month 
-- (LAG or a self-join). Name the three peak months and 
-- the weakest month, and say how much of December's sales 
-- came at a discount. 
-- -------------------------------------------------------------------

-- -----------------------------
# Yearly and Monthly analysis 
-- -----------------------------

WITH yearmonth AS (
SELECT YEAR(transaction_date) AS years, MONTH(transaction_date) AS months,
SUM(
	CASE
		WHEN transaction_type = 'Sale'
        THEN line_total_usd
        ELSE 0
	END) AS gross_sales,
SUM(
	CASE
		WHEN transaction_type = 'Return'
        THEN abs(line_total_usd)
        ELSE 0
	END) AS refunds
FROM sales_clean_table
WHERE YEAR(transaction_date) 
BETWEEN 2023 AND 2024
GROUP BY years, months),

calculations AS (
SELECT years, months,
gross_sales - refunds AS net_sales
FROM yearmonth),

prev_year_sales_part AS(
SELECT *,
LAG(net_sales, 12) OVER(ORDER BY years, months) 
AS previous_year_net_sales
FROM calculations),

yoy_rnk AS (
SELECT *,
((net_sales - previous_year_net_sales) * 100) /
        NULLIF(previous_year_net_sales, 0) AS YOY_growth,
DENSE_RANK() OVER(PARTITION BY years ORDER BY net_sales DESC)
AS peak_rnk,
DENSE_RANK() OVER(PARTITION BY years ORDER BY net_sales)
AS weak_rnk
FROM prev_year_sales_part)

SELECT *,
CASE 
	WHEN peak_rnk <= 3 THEN 'Peak Month'
    WHEN weak_rnk = 1 THEN 'Weakest Month'
END AS month_status
FROM yoy_rnk
ORDER BY years, months;





-- -----------------------------
-- December's discounted sales
-- -----------------------------

SELECT YEAR(transaction_date) AS years,
MONTHNAME(transaction_date) AS months,
SUM(
	CASE
		WHEN discount > 0
		THEN line_total_usd
		ELSE 0
	END
) AS discounted_sales,
SUM(line_total_usd) AS total_gross_sales,
(SUM(
	CASE
		WHEN discount > 0
		THEN line_total_usd
		ELSE 0
	END
) * 100.0) / NULLIF(SUM(line_total_usd), 0)
AS discounted_sales_percentage
FROM sales_clean_table
WHERE transaction_type = 'Sale'
AND MONTH(transaction_date) = 12
AND YEAR(transaction_date) BETWEEN 2023 AND 2024
GROUP BY YEAR(transaction_date), MONTHNAME(transaction_date)
ORDER BY years;





-- -----------------------------------------------------------------------
-- Discount depth and margin. For each discount depth (0, 0.20 … 0.60), 
-- return sale lines, units, gross sales and gross margin %. Show how 
-- much margin each extra step of discount gives up. 
-- -----------------------------------------------------------------------

WITH discount_depth AS (
SELECT sc.discount, 
SUM(sc.line_total_usd) AS gross_sales,
COUNT(*) AS sales_line,
SUM(sc.quantity) AS units_sold,
SUM(p.production_cost * sc.quantity) AS cost_of_goods
FROM sales_clean_table sc
JOIN products p
ON sc.product_id = p.product_id
WHERE sc.transaction_type = 'Sale'
GROUP BY sc.discount),

calculation AS (
SELECT discount, sales_line,
units_sold, gross_sales,
((gross_sales - cost_of_goods) * 100) /
NULLIF(gross_sales, 0) AS gross_margin_pct
FROM discount_depth),

prev_margin AS (
SELECT *,
LAG(gross_margin_pct) OVER(ORDER BY discount)
AS previous_gross_margin_pct
FROM calculation)

SELECT *,
previous_gross_margin_pct - gross_margin_pct AS margin_given_up
FROM prev_margin;





-- --------------------------------------------------------------------------
-- Campaign performance. Join sales to discounts.csv by date window and 
-- category (include the store-wide campaigns). For each campaign in 2023 
-- and 2024, return units, gross sales and gross margin %. Compare each 
-- with the same number of days just before the campaign started.
-- --------------------------------------------------------------------------

-- ----------------------
# Campaign Performance
-- ----------------------

WITH campaigns AS (
SELECT DISTINCT start, end, discont,
description, category, sub_category
FROM discounts
)

SELECT d.description, d.start AS campaign_start,
d.end AS campaign_end, d.discont AS discount_rate,
SUM(sc.quantity) AS units_sold,
SUM(sc.line_total_usd) AS gross_sales,
SUM(p.production_cost * sc.quantity) AS cogs,
SUM(sc.line_total_usd) -
SUM(p.production_cost * sc.quantity) AS gross_profit,
ROUND(
		(
			SUM(sc.line_total_usd) -
            SUM(p.production_cost * sc.quantity)
        ) / NULLIF(SUM(sc.line_total_usd), 0) * 100,
        2
    ) AS gross_margin_pct
FROM campaigns d
JOIN products p
ON (
	(d.category IS NULL AND d.sub_category IS NULL)
	OR
	(p.category = d.category
	AND p.sub_category = d.sub_category)
)
JOIN sales_clean_table sc
ON sc.product_id = p.product_id
AND sc.transaction_date >= d.start
AND sc.transaction_date < DATE_ADD(d.end, INTERVAL 1 DAY)
AND sc.transaction_type = 'Sale'
WHERE d.start < '2025-01-01'
GROUP BY d.description, d.start, d.end, d.discont
ORDER BY d.start;





-- --------------------------
# Pre-Campaign Performance
-- --------------------------

WITH campaigns AS (
SELECT DISTINCT start, end, discont,
description, category, sub_category
FROM discounts
WHERE start < '2025-01-01'
),

daily_sales AS (
SELECT DATE(sc.transaction_date) AS sale_date,
p.category, p.sub_category,
SUM(sc.quantity) AS units_sold,
SUM(sc.line_total_usd) AS gross_sales,
SUM(p.production_cost * sc.quantity) AS cogs
FROM sales_clean_table sc
JOIN products p
ON sc.product_id = p.product_id
WHERE sc.transaction_type = 'Sale'
GROUP BY sale_date, p.category, p.sub_category
)

SELECT
d.description,
DATE_SUB(
	d.start,
	INTERVAL (DATEDIFF(d.end, d.start) + 1) DAY
) AS pre_campaign_start,
DATE_SUB(d.start, INTERVAL 1 DAY) AS pre_campaign_end,
d.discont AS upcoming_discount_rate,
SUM(ds.units_sold) AS units_sold,
SUM(ds.gross_sales) AS gross_sales,
SUM(ds.cogs) AS cogs,
SUM(ds.gross_sales) - SUM(ds.cogs) AS gross_profit,
ROUND(
		(SUM(ds.gross_sales) - SUM(ds.cogs))
        / NULLIF(SUM(ds.gross_sales), 0) * 100,
        2
) AS gross_margin_pct
FROM campaigns d
JOIN daily_sales ds
ON (
	(d.category IS NULL AND d.sub_category IS NULL)
	OR
	(ds.category = d.category
	AND ds.sub_category = d.sub_category)
)
AND ds.sale_date >= DATE_SUB(
		d.start,
		INTERVAL (DATEDIFF(d.end, d.start) + 1) DAY
)
AND ds.sale_date < d.start
GROUP BY d.description, d.start, d.end, d.discont
ORDER BY d.start;





-- -----------------------------------------------------------------------
-- Category and product performance. Return net sales, units, 
-- gross margin % and share of net sales by Category and Sub Category. 
-- Then use ROW_NUMBER to list the top 5 products by net sales in each 
-- Category, with their English description.
-- -----------------------------------------------------------------------

-- --------------------------------------
# Category and subcategory performance
-- --------------------------------------

WITH cat_sub AS (
SELECT p.category, p.sub_category,
SUM(
	CASE 
		WHEN sc.transaction_type = "Sale" 
        THEN sc.line_total_usd
        ELSE 0 
	END
) AS gross_sales,
SUM(
	CASE 
		WHEN sc.transaction_type = "Return" 
        THEN ABS(sc.line_total_usd)
        ELSE 0
	END
) AS refunds,
SUM(
	CASE 
		WHEN sc.transaction_type = "Sale" 
        THEN sc.quantity
        ELSE 0
	END
) AS units_sold,
SUM(
	CASE 
		WHEN sc.transaction_type = "Sale" 
        THEN p.production_cost * sc.quantity
        ELSE 0
	END
) AS cost_of_goods
FROM products p 
JOIN sales_clean_table sc
ON p.product_id = sc.product_id
GROUP BY p.category, p.sub_category),

calculations AS (
SELECT category, sub_category,
gross_sales - refunds AS net_sales,
units_sold,
((gross_sales - cost_of_goods) * 100) / NULLIF(gross_sales, 0)
AS gross_margin_pct,
ROUND(
	(gross_sales - refunds) * 100 /
	NULLIF(SUM(gross_sales - refunds) OVER (), 0), 2
) AS share_of_net_sales
FROM cat_sub)

SELECT *
FROM calculations
ORDER BY net_sales DESC;





-- ---------------------------------------------
# Top 5 products by net sales in each category
-- ---------------------------------------------

WITH product_sales AS (
SELECT p.category, p.product_id, p.description_en,
SUM(
	CASE
		WHEN sc.transaction_type = "Sale"
        THEN sc.line_total_usd
        ELSE 0
	END
) AS gross_sales,
SUM(
	CASE
		WHEN sc.transaction_type = "Return"
        THEN ABS(sc.line_total_usd)
        ELSE 0
	END
) AS refunds
FROM products p 
JOIN sales_clean_table sc
ON p.product_id = sc.product_id
GROUP BY p.category, p.product_id, p.description_en),

calculations AS (
SELECT category, product_id, description_en,
gross_sales - refunds AS net_sales
FROM product_sales),

ranking AS (SELECT *,
ROW_NUMBER() OVER(PARTITION BY category ORDER BY net_sales DESC)
AS rnk
FROM calculations)

SELECT *
FROM ranking
WHERE rnk <= 5
ORDER BY category, rnk;





-- --------------------------------------------------------------------------
-- Returns. Return the return rate (units and value) by Category, 
-- Sub Category, country and the original sale's discount depth. 
-- Link each return to its sale through the invoice number and Product ID, 
-- and return the average days to return. Say whether discounted items 
-- are returned more often. 
-- --------------------------------------------------------------------------

-- -----------------------------------------------
# Part 1: Category and Sub-Category Return Rate
-- -----------------------------------------------

-- Answer: Discounted items are not returned more often.
-- Unit return rate is 5.47% for discounted items and 5.62% for full price items.

-- Q6 Step A: units and sales by product, store and discount
DROP TABLE IF EXISTS q6_sales;

CREATE TABLE q6_sales AS
SELECT product_id, store_id, discount,
SUM(quantity) AS units_sold,
SUM(line_total_usd) AS gross_sales
FROM sales_clean_table
WHERE transaction_type = 'Sale'
GROUP BY product_id, store_id, discount;



-- Q6 Step B: returns by sale invoice, product and return date
DROP TABLE IF EXISTS q6_returns;

CREATE TABLE q6_returns AS
SELECT CONCAT('INV-', SUBSTRING(invoice_id, 5)) AS sale_invoice_id,
product_id, DATE(transaction_date) AS return_date,
SUM(ABS(quantity)) AS units_returned,
SUM(ABS(line_total_usd)) AS refunds,
COUNT(*) AS return_lines
FROM sales_clean_table
WHERE transaction_type = 'Return'
GROUP BY sale_invoice_id, product_id, return_date;



-- Q6 Step C: link each return to its original sale
DROP TABLE IF EXISTS q6_linked;

CREATE TABLE q6_linked AS
SELECT r.product_id,
MAX(sc.store_id) AS store_id,
MAX(sc.discount) AS discount,
MAX(r.units_returned) AS units_returned,
MAX(r.refunds) AS refunds,
MAX(r.return_lines) AS return_lines,
DATEDIFF(r.return_date, MIN(sc.transaction_date)) AS days_to_return
FROM q6_returns r
STRAIGHT_JOIN sales_clean_table sc FORCE INDEX (idx_q6_invoice)
ON sc.invoice_id = r.sale_invoice_id
AND sc.product_id = r.product_id
AND sc.transaction_type = 'Sale'
GROUP BY r.sale_invoice_id, r.product_id, r.return_date;



-- Q6 Step D: combine sales and returns
DROP TABLE IF EXISTS q6_returns_base;

CREATE TABLE q6_returns_base AS
WITH combined AS (
SELECT product_id, store_id, discount,
units_sold, 0 AS units_returned,
gross_sales, 0 AS refunds,
0 AS total_days, 0 AS days_lines
FROM q6_sales

UNION ALL

SELECT product_id, store_id, discount,
0, units_returned,
0, refunds,
CASE WHEN days_to_return >= 0 
	THEN days_to_return * return_lines ELSE 0 END,
CASE WHEN days_to_return >= 0 
	THEN return_lines ELSE 0 END
FROM q6_linked
)

SELECT p.category, p.sub_category, st.country,
c.discount AS discount_depth,
SUM(c.units_sold) AS units_sold,
SUM(c.units_returned) AS units_returned,
SUM(c.gross_sales) AS gross_sales,
SUM(c.refunds) AS refunds,
SUM(c.total_days) AS total_days,
SUM(c.days_lines) AS days_lines
FROM combined c
JOIN products p ON p.product_id = c.product_id
JOIN stores st ON st.store_id = c.store_id
GROUP BY p.category, p.sub_category, st.country, c.discount;





-- --------------------------------------------------------------------
-- Q6 Part 1: Category and Sub-Category Return Rate
-- Return rate (units) = units returned / units sold
-- Return rate (value) = refunds / gross sales
-- Average days to return excludes negative days
-- --------------------------------------------------------------------
SELECT category, sub_category,
SUM(units_sold) AS units_sold,
SUM(units_returned) AS units_returned,
ROUND(SUM(units_returned) * 100 / NULLIF(SUM(units_sold), 0), 2)
AS return_rate_units_pct,
ROUND(SUM(gross_sales), 2) AS gross_sales,
ROUND(SUM(refunds), 2) AS refunds,
ROUND(SUM(refunds) * 100 / NULLIF(SUM(gross_sales), 0), 2)
AS return_rate_value_pct,
ROUND(SUM(total_days) / NULLIF(SUM(days_lines), 0), 2)
AS avg_days_to_return
FROM q6_returns_base
GROUP BY category, sub_category
ORDER BY return_rate_units_pct DESC;





-- --------------------------------
# Part 2: Return rate by country
-- --------------------------------

SELECT country,
SUM(units_sold) AS units_sold,
SUM(units_returned) AS units_returned,
ROUND(SUM(units_returned) * 100 / NULLIF(SUM(units_sold), 0), 2)
AS return_rate_units_pct,
ROUND(SUM(gross_sales), 2) AS gross_sales,
ROUND(SUM(refunds), 2) AS refunds,
ROUND(SUM(refunds) * 100 / NULLIF(SUM(gross_sales), 0), 2)
AS return_rate_value_pct,
ROUND(SUM(total_days) / NULLIF(SUM(days_lines), 0), 2)
AS avg_days_to_return
FROM q6_returns_base
GROUP BY country
ORDER BY return_rate_units_pct DESC;





-- -------------------------------------------------------
# Part 3: Return rate of discounted vs full price items
-- -------------------------------------------------------
SELECT
CASE 
	WHEN discount_depth > 0 THEN 'Discounted'
	ELSE 'Full Price'
END AS price_type,
SUM(units_sold) AS units_sold,
SUM(units_returned) AS units_returned,
ROUND(SUM(units_returned) * 100 / NULLIF(SUM(units_sold), 0), 2)
AS return_rate_units_pct,
ROUND(SUM(gross_sales), 2) AS gross_sales,
ROUND(SUM(refunds), 2) AS refunds,
ROUND(SUM(refunds) * 100 / NULLIF(SUM(gross_sales), 0), 2)
AS return_rate_value_pct,
ROUND(SUM(total_days) / NULLIF(SUM(days_lines), 0), 2)
AS avg_days_to_return
FROM q6_returns_base
GROUP BY price_type;





-- --------------------------------------
# Part 4: Return rate by discount depth
-- --------------------------------------
SELECT discount_depth,
SUM(units_sold) AS units_sold,
SUM(units_returned) AS units_returned,
ROUND(SUM(units_returned) * 100 / NULLIF(SUM(units_sold), 0), 2)
AS return_rate_units_pct,
ROUND(SUM(gross_sales), 2) AS gross_sales,
ROUND(SUM(refunds), 2) AS refunds,
ROUND(SUM(refunds) * 100 / NULLIF(SUM(gross_sales), 0), 2)
AS return_rate_value_pct,
ROUND(SUM(total_days) / NULLIF(SUM(days_lines), 0), 2)
AS avg_days_to_return
FROM q6_returns_base
GROUP BY discount_depth
ORDER BY discount_depth;





-- ----------------------------------------------------------------
-- Customer purchase behaviour. Return active customers, repeat 
-- customers and repeat rate, average sale invoices and average 
-- spend per active customer, and the number and % of registered 
-- customers who never bought. Break the results down by country 
-- and gender. 
-- ----------------------------------------------------------------

-- -------------------------------------------------
# Sale invoices and gross sales for each customer
-- -------------------------------------------------

DROP TABLE IF EXISTS q7_customer_sales;

CREATE TABLE q7_customer_sales AS
SELECT customer_id,
COUNT(DISTINCT invoice_id) AS sale_invoices,
SUM(line_total_usd) AS gross_sales
FROM sales_clean_table
WHERE transaction_type = 'Sale'
GROUP BY customer_id;

CREATE INDEX idx_q7_customer
ON q7_customer_sales (customer_id);





-- --------------------------------------------------
# Customer purchase behaviour by country and gender
-- --------------------------------------------------

WITH customer_level AS (
SELECT c.country, c.gender, cs.customer_id,
cs.sale_invoices, cs.gross_sales,
CASE
	WHEN cs.sale_invoices >= 2 THEN 1
	ELSE 0
END AS repeat_customer,
CASE
	WHEN cs.customer_id IS NULL THEN 1
	ELSE 0
END AS never_bought_flag
FROM customers c
LEFT JOIN q7_customer_sales cs
ON c.customer_id = cs.customer_id
)

SELECT country, gender,
COUNT(customer_id) AS active_customers,
SUM(repeat_customer) AS repeat_customers,
ROUND(
	SUM(repeat_customer) / NULLIF(COUNT(customer_id), 0) * 100, 2
) AS repeat_rate_pct,
ROUND(AVG(sale_invoices), 2) AS avg_sale_invoices,
ROUND(AVG(gross_sales), 2) AS avg_spend_per_active_customer,
COUNT(*) AS registered_customers,
SUM(never_bought_flag) AS never_bought,
ROUND(
	SUM(never_bought_flag) / COUNT(*) * 100, 2
) AS never_bought_pct
FROM customer_level
GROUP BY country, gender
ORDER BY country, gender;





-- --------------------------------------------------------------------------
-- RFM segmentation. Calculate Recency, Frequency and Monetary for each 
-- active customer and score each with NTILE(5). Group them into segments 
-- (for example Champions, Loyal, At Risk, Lost) and return each segment's 
-- customer count and share of net sales. 
-- --------------------------------------------------------------------------

WITH customer_metrics AS (
SELECT customer_id,
DATEDIFF(
	'2025-03-18',
	MAX(
		CASE
			WHEN transaction_type = 'Sale'
			THEN transaction_date
	    END)
) AS recency,
COUNT(
	DISTINCT CASE
		WHEN transaction_type = 'Sale'
		THEN invoice_id
	END) AS frequency,
SUM(
	CASE
		WHEN transaction_type = 'Sale'
		THEN line_total_usd
		ELSE 0
	END) AS monetary,
SUM(
	CASE
		WHEN transaction_type = 'Sale'
		THEN line_total_usd
		WHEN transaction_type = 'Return'
		THEN line_total_usd
		ELSE 0
	END) AS net_sales
FROM sales_clean_table
GROUP BY customer_id
HAVING COUNT(DISTINCT CASE
				WHEN transaction_type = 'Sale'
				THEN invoice_id
			END) > 0
),

rfm_scores AS (
SELECT customer_id, recency, frequency, monetary, net_sales,
6 - NTILE(5) OVER (ORDER BY recency ASC) AS R_score,
6 - NTILE(5) OVER (ORDER BY frequency DESC) AS F_score,
6 - NTILE(5) OVER (ORDER BY monetary DESC) AS M_score
FROM customer_metrics
),

customer_segments AS (
SELECT *,
	CASE
		WHEN R_score >= 4 AND F_score >= 4 AND M_score >= 4
			THEN 'Champions'
		WHEN F_score >= 4 AND M_score >= 3
			THEN 'Loyal'
		WHEN R_score <= 2 AND F_score >= 3
			THEN 'At Risk'
		WHEN R_score <= 2 AND F_score <= 2
			THEN 'Lost'
		ELSE 'Others'
	END AS customer_segment
FROM rfm_scores
),

segment_summary AS (
SELECT customer_segment, 
COUNT(*) AS customer_count,
SUM(net_sales) AS net_sales
FROM customer_segments
GROUP BY customer_segment
)

SELECT customer_segment, customer_count,
ROUND(net_sales, 2) AS net_sales,
ROUND(
	net_sales / SUM(net_sales) OVER () * 100,
	2
) AS net_sales_share_pct
FROM segment_summary
ORDER BY net_sales DESC;





-- --------------------------------------------------------------------------
-- Cohort retention. Group active customers by first-purchase quarter 
-- and return the % of each cohort that bought again in each later quarter. 
-- Explain why the 2023 Q1 cohort is so much larger than the later ones. 
-- --------------------------------------------------------------------------

-- -------------------------------------------------
# Quarters in which each customer made a purchase
-- -------------------------------------------------

-- Why 2023-Q1 is much larger: the data starts on 1 January 2023, so customers
-- who bought earlier also appear as first-time buyers in this quarter.

DROP TABLE IF EXISTS q9_customer_quarter;

CREATE TABLE q9_customer_quarter AS
SELECT customer_id,
(YEAR(transaction_date) - 2023) * 4 + QUARTER(transaction_date)
AS quarter_no
FROM sales_clean_table
WHERE transaction_type = 'Sale'
GROUP BY customer_id, quarter_no;

CREATE INDEX idx_q9_customer
ON q9_customer_quarter (customer_id, quarter_no);





-- --------------------------------------------
# Cohort retention by first purchase quarter
-- --------------------------------------------

WITH first_purchase AS (
SELECT customer_id,
MIN(quarter_no) AS cohort_no
FROM q9_customer_quarter
GROUP BY customer_id
),

cohort_activity AS (
SELECT f.cohort_no,
q.quarter_no - f.cohort_no AS quarters_after,
COUNT(*) AS customers
FROM first_purchase f
JOIN q9_customer_quarter q
ON f.customer_id = q.customer_id
GROUP BY f.cohort_no, quarters_after
),

retention AS (
SELECT *,
MAX(
	CASE
		WHEN quarters_after = 0 THEN customers
	END
) OVER (PARTITION BY cohort_no) AS cohort_size
FROM cohort_activity
)

SELECT
CONCAT(2023 + FLOOR((cohort_no - 1) / 4), '-Q',
	MOD(cohort_no - 1, 4) + 1) AS cohort,
cohort_size,
quarters_after,
customers AS retained_customers,
ROUND(customers / cohort_size * 100, 2) AS retention_pct
FROM retention
WHERE quarters_after > 0
ORDER BY cohort_no, quarters_after;





-- ---------------------------------------------------------------------------------
-- Shopping patterns and staff productivity. Return net sales by day of week 
-- and by hour, and the payment-method mix by country. Then return each Sales 
-- Associate's net sales, invoices and basket value, ranked within their store 
-- (DENSE_RANK). Compare each store's staff count in stores.csv and employees.csv. 
-- ---------------------------------------------------------------------------------

-- -----------------------------------------------------
# Sales summary by store, payment method, day and hour
-- -----------------------------------------------------

DROP TABLE IF EXISTS q10_time;

CREATE TABLE q10_time AS
SELECT store_id, payment_method, transaction_type,
DAYOFWEEK(transaction_date) AS day_no,
DAYNAME(transaction_date) AS day_name,
HOUR(transaction_date) AS sale_hour,
SUM(line_total_usd) AS net_sales
FROM sales_clean_table
GROUP BY store_id, payment_method, transaction_type,
day_no, day_name, sale_hour;





-- -------------------------------------
# Sales summary by store and employee
-- -------------------------------------

DROP TABLE IF EXISTS q10_employee;

CREATE TABLE q10_employee AS
SELECT store_id, employee_id,
SUM(line_total_usd) AS net_sales,
SUM(
	CASE
		WHEN transaction_type = 'Sale' THEN line_total_usd
		ELSE 0
	END) AS gross_sales,
COUNT(
	DISTINCT CASE
		WHEN transaction_type = 'Sale' THEN invoice_id
	END) AS sale_invoices
FROM sales_clean_table
GROUP BY store_id, employee_id;





-- ----------------------------------
# Part 1: Net sales by day of week
-- ----------------------------------
SELECT day_name, ROUND(SUM(net_sales), 2) AS net_sales
FROM q10_time
GROUP BY day_no, day_name
ORDER BY day_no;



-- ----------------------
# Part 2: Sales by hour
-- ----------------------
SELECT sale_hour, ROUND(SUM(net_sales), 2) AS sales
FROM q10_time
WHERE transaction_type = 'Sale'
GROUP BY sale_hour
ORDER BY sale_hour;



-- ---------------------------------------
# Part 3: Payment method mix by country
-- ---------------------------------------
SELECT s.country, t.payment_method,
ROUND(SUM(t.net_sales), 2) AS net_sales,
ROUND(SUM(t.net_sales) * 100 /
	SUM(SUM(t.net_sales)) OVER (PARTITION BY s.country), 2
) AS share_pct
FROM q10_time t
JOIN stores s ON s.store_id = t.store_id
GROUP BY s.country, t.payment_method
ORDER BY s.country, net_sales DESC;



-- --------------------------------------------------
# Part 4: Sales associate ranking within each store
-- --------------------------------------------------
SELECT q.store_id, q.employee_id, e.name,
ROUND(q.net_sales, 2) AS net_sales,
q.sale_invoices,
ROUND(q.gross_sales / NULLIF(q.sale_invoices, 0), 2) AS basket_value,
DENSE_RANK() OVER(
	PARTITION BY q.store_id ORDER BY q.net_sales DESC
) AS rnk
FROM q10_employee q
JOIN employees e ON e.employee_id = q.employee_id
WHERE e.position = 'Sales Associate'
ORDER BY q.store_id, rnk;



-- --------------------------------------------
# Part 5: Staff count in stores vs employees
-- --------------------------------------------
SELECT s.store_id, s.store_name,
s.number_of_employees AS staff_in_stores,
COUNT(e.employee_id) AS staff_in_employees,
s.number_of_employees - COUNT(e.employee_id) AS difference
FROM stores s
LEFT JOIN employees e ON e.store_id = s.store_id
GROUP BY s.store_id, s.store_name, s.number_of_employees
ORDER BY s.store_id;

