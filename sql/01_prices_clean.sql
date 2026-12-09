-- Build the raw and clean price tables.
-- Run from the project folder: python src/build_db.py

-- 1. Raw table: the Parquet file exactly as downloaded
CREATE OR REPLACE TABLE prices_raw AS
SELECT *
FROM read_parquet('data/raw/prices.parquet');

-- 2. Clean table: one row for EVERY hour from the first to the last known price.
--    Hours SMARD has no price for stay in, with an empty price and is_missing = true.
--    That way "24 rows back" is always "24 hours back" in 02_features.sql.
--    Future hours (empty prices after the last known one) are left out.
CREATE OR REPLACE TABLE prices_clean AS
WITH known AS (
    SELECT ts_utc, price_euro_mwh
    FROM prices_raw
    WHERE price_euro_mwh IS NOT NULL
),
all_hours AS (
    SELECT UNNEST(generate_series(
        (SELECT MIN(ts_utc) FROM known),
        (SELECT MAX(ts_utc) FROM known),
        INTERVAL 1 HOUR
    )) AS ts_utc
),
with_local AS (
    SELECT
        a.ts_utc,
        a.ts_utc AT TIME ZONE 'Europe/Berlin' AS ts_local,
        k.price_euro_mwh
    FROM all_hours AS a
    LEFT JOIN known AS k
        ON a.ts_utc = k.ts_utc
)
SELECT
    ts_utc,
    ts_local,
    price_euro_mwh,
    price_euro_mwh IS NULL AS is_missing,
    year(ts_local)      AS year,
    month(ts_local)     AS month,
    isodow(ts_local)    AS weekday,   -- 1 = Monday ... 7 = Sunday
    hour(ts_local)      AS hour,
    price_euro_mwh < 0  AS is_negative
FROM with_local;
