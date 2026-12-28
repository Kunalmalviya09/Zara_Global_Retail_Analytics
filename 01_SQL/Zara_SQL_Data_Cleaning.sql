				         -- -------------------------------
                              ## Cleaning Methods ##
						 -- -------------------------------


-- ----------------------------------
-- Create the exchange_rates table 
-- ----------------------------------

CREATE TABLE exchange_rates (
    currency VARCHAR(3) PRIMARY KEY,
    rate_to_usd DECIMAL(5,2)
);

INSERT INTO exchange_rates (currency, rate_to_usd)
VALUES
    ('USD', 1.00),
    ('EUR', 1.08),
    ('GBP', 1.27),
    ('CNY', 0.14);

SELECT *
FROM exchange_rates;





-- ---------------------------------------------------------------
-- Create a view sales_clean that removes the duplicate return 
-- rows and adds Line Total (USD) 
-- ---------------------------------------------------------------

DROP VIEW IF EXISTS sales_clean;

-- Cleaned sales view: duplicate returns removed and line total converted to USD
CREATE VIEW sales_clean AS

WITH returns_ranked AS
(
    SELECT
        t.*,
        ROW_NUMBER() OVER (
            PARTITION BY
                invoice_id, line_no, customer_id, product_id, size,
                color, unit_price, quantity, transaction_date, discount,
                line_total, store_id, employee_id, currency, currency_symbol,
                sku, transaction_type, payment_method, invoice_total
            ORDER BY invoice_id
        ) AS row_num
    FROM transactions t
    WHERE t.transaction_type = 'Return'
),

all_rows AS
(
    SELECT t.*, CAST(1 AS UNSIGNED) AS row_num
    FROM transactions t
    WHERE t.transaction_type <> 'Return'

    UNION ALL

    SELECT *
    FROM returns_ranked
    WHERE row_num = 1
)

SELECT
    a.*,
    a.line_total * er.rate_to_usd AS line_total_usd
FROM all_rows a
LEFT JOIN exchange_rates er
    ON a.currency = er.currency;




-- --------
# Checking 
-- --------

SELECT
    COUNT(*) AS total_rows,
    SUM(transaction_type = 'Return') AS return_lines
FROM sales_clean;





-- --------------------------------------------------------------------
-- Since sales_clean is a view and queries were taking too long,
-- I created a physical cleaned table to improve query performance.
-- --------------------------------------------------------------------

CREATE TABLE sales_clean_table AS
WITH returns_ranked AS (
    SELECT
        t.*,
        ROW_NUMBER() OVER (
            PARTITION BY invoice_id, line_no, customer_id, product_id, size,
                         color, unit_price, quantity, transaction_date, discount,
                         line_total, store_id, employee_id, currency, currency_symbol,
                         sku, transaction_type, payment_method, invoice_total
            ORDER BY invoice_id
        ) AS row_num
    FROM transactions t
    WHERE t.transaction_type = 'Return'
),
all_rows AS (
    -- all non-return rows are kept as they are
    SELECT t.*, CAST(1 AS UNSIGNED) AS row_num
    FROM transactions t
    WHERE t.transaction_type <> 'Return'

    UNION ALL

    -- only one copy of each duplicate return
    SELECT *
    FROM returns_ranked
    WHERE row_num = 1
)
SELECT
    a.*,
    a.line_total * er.rate_to_usd AS line_total_usd
FROM all_rows a
LEFT JOIN exchange_rates er
    ON a.currency = er.currency;
    
    
    
    
    
-- ---------
# Indexing
-- ---------
CREATE INDEX idx_customer_id ON sales_clean_table(customer_id);

CREATE INDEX idx_product_id ON sales_clean_table(product_id);

CREATE INDEX idx_store_id ON sales_clean_table(store_id);

CREATE INDEX idx_transaction_date ON sales_clean_table(transaction_date);

CREATE INDEX idx_q1_covering
ON sales_clean_table (store_id, product_id, transaction_type,
                      invoice_id, quantity, line_total_usd);
                      
CREATE INDEX idx_q4_covering
ON sales_clean_table (transaction_type, product_id, transaction_date,
                      quantity, line_total_usd);
                      
CREATE INDEX idx_q6_invoice
ON sales_clean_table (invoice_id, product_id, transaction_type,
                      store_id, discount, transaction_date);

CREATE INDEX idx_q6_sales
ON sales_clean_table (transaction_type, product_id, store_id,
                      discount, quantity, line_total_usd);
                      
CREATE INDEX idx_q7_covering
ON sales_clean_table (transaction_type, customer_id,
                      invoice_id, line_total_usd);
                      
CREATE INDEX idx_q9_covering
ON sales_clean_table (transaction_type, customer_id, transaction_date);

CREATE INDEX idx_q10_time
ON sales_clean_table (store_id, payment_method, transaction_type,
                      transaction_date, line_total_usd);

CREATE INDEX idx_q10_employee
ON sales_clean_table (store_id, employee_id, transaction_type,
                      invoice_id, line_total_usd);
	
    

























