ERP SAP / AS400 / Other ERP
            |
            v
      BRONZE LAYER
      -------------
      po_header_raw
      po_line_raw
            |
            v
       SILVER LAYER
       -------------
       po_header
       po_line
       Data validation
       Duplicate removal
       Data cleansing
            |
            v
        GOLD LAYER
        -----------
        po_summary
        po_line_details
        vendor_po_summary
        po_status_summary

CREATE SCHEMA IF NOT EXISTS workspace.bronze;

CREATE SCHEMA IF NOT EXISTS workspace.silver;
CREATE SCHEMA IF NOT EXISTS workspace.gold;

CREATE TABLE IF NOT EXISTS workspace.bronze.po_header_raw (
    po_id STRING,
    source_system STRING,
    vendor_id STRING,
    vendor_name STRING,
    po_date DATE,
    status STRING,
    total_amount DECIMAL(18,2),
    batch_id STRING,
    ingestion_timestamp TIMESTAMP
)
USING DELTA;

CREATE TABLE IF NOT EXISTS workspace.bronze.po_line_raw (
    po_id STRING,
    po_line_id INT,
    item_id STRING,
    item_description STRING,
    quantity INT,
    unit_price DECIMAL(18,2),
    line_amount DECIMAL(18,2),
    batch_id STRING,
    ingestion_timestamp TIMESTAMP
)
USING DELTA;

SELECT *
FROM workspace.bronze.po_header_raw
ORDER BY po_date DESC;

SELECT *
FROM workspace.bronze.po_line_raw
ORDER BY po_id, po_line_id;


SELECT
    h.po_id,
    h.vendor_name,
    h.total_amount,
    COUNT(l.po_line_id) AS line_count,
    SUM(l.line_amount) AS calculated_amount
FROM workspace.bronze.po_header_raw h
JOIN workspace.bronze.po_line_raw l
    ON h.po_id = l.po_id
GROUP BY
    h.po_id,
    h.vendor_name,
    h.total_amount;
    
# silver
SELECT *
FROM workspace.silver.po_header
ORDER BY po_date DESC;

SELECT *
FROM workspace.silver.po_line
ORDER BY po_id;

SHOW TABLES IN workspace.silver;  


SELECT 'bronze.po_header_raw' AS table_name, COUNT(*) AS row_count FROM workspace.bronze.po_header_raw
UNION ALL
SELECT 'bronze.po_line_raw',   COUNT(*) FROM workspace.bronze.po_line_raw
UNION ALL
SELECT 'silver.po_header',     COUNT(*) FROM workspace.silver.po_header
UNION ALL
SELECT 'silver.po_line',       COUNT(*) FROM workspace.silver.po_line;



-- Row counts across the medallion layers
SELECT 'bronze.po_header_raw' AS tbl, COUNT(*) AS rows FROM workspace.bronze.po_header_raw
UNION ALL SELECT 'bronze.po_line_raw',    COUNT(*) FROM workspace.bronze.po_line_raw
UNION ALL SELECT 'silver.po_header',      COUNT(*) FROM workspace.silver.po_header
UNION ALL SELECT 'silver.po_line',        COUNT(*) FROM workspace.silver.po_line
UNION ALL SELECT 'gold.fact_po_line',     COUNT(*) FROM workspace.gold.fact_po_line
UNION ALL SELECT 'gold.agg_vendor_spend', COUNT(*) FROM workspace.gold.agg_vendor_spend
UNION ALL SELECT 'gold.agg_monthly_spend',COUNT(*) FROM workspace.gold.agg_monthly_spend
UNION ALL SELECT 'gold.agg_po_status',    COUNT(*) FROM workspace.gold.agg_po_status
UNION ALL SELECT 'gold.dim_item',         COUNT(*) FROM workspace.gold.dim_item
ORDER BY tbl;


#Consistency checks:
-- 1) Fact line total should equal Silver sum
SELECT
  (SELECT SUM(line_amount) FROM workspace.gold.fact_po_line) AS gold_line_total,
  (SELECT SUM(line_amount) FROM workspace.silver.po_line)    AS silver_line_total;

-- 2) Vendor spend total should match fact total
SELECT
  (SELECT SUM(total_line_amount) FROM workspace.gold.agg_vendor_spend) AS vendor_spend_total,
  (SELECT SUM(line_amount)       FROM workspace.gold.fact_po_line)     AS fact_line_total;

-- 3) Every Silver PO should appear in fact table
SELECT COUNT(*) AS missing_pos
FROM workspace.silver.po_header h
LEFT ANTI JOIN workspace.gold.fact_po_line f
  ON h.po_id = f.po_id;

  