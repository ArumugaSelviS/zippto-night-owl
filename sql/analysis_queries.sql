-- Zippto Night Owl | DuckDB SQL
-- Run from the repository root. Timestamp conversion occurs BEFORE hour/date filters.
-- Raw source has UTC timestamps ending in Z in legacy_pos and local IST strings in app.
CREATE OR REPLACE VIEW raw_orders AS
SELECT *,
  regexp_replace(order_id, '-R$', '') AS base_order_id,
  CASE WHEN ends_with(created_at, 'Z')
       THEN (CAST(replace(created_at, 'Z', '') AS TIMESTAMP) + INTERVAL '330 minutes')
       ELSE CAST(created_at AS TIMESTAMP) END AS created_ist,
  lower(trim(city)) AS city_key
FROM read_csv_auto('data/orders.csv', all_varchar=false);

CREATE OR REPLACE VIEW normalized AS
SELECT *,
  CASE
    WHEN city_key IN ('bombay','mumbai') THEN 'Mumbai'
    WHEN city_key IN ('bengaluru','bangalore','blr') THEN 'Bengaluru'
    WHEN city_key IN ('gurugram','gurgaon') THEN 'Gurugram'
    WHEN city_key IN ('hyderabad','hyd') THEN 'Hyderabad'
  END AS city_clean
FROM raw_orders
QUALIFY row_number() OVER (PARTITION BY order_id ORDER BY created_ist) = 1;

CREATE OR REPLACE VIEW delivered AS
SELECT * FROM normalized
WHERE status='DELIVERED' AND NOT is_test;

CREATE OR REPLACE VIEW refund_by_order AS
SELECT base_order_id, SUM(abs(gmv)) AS refund_gmv
FROM normalized
WHERE status='REFUNDED' AND NOT is_test
GROUP BY base_order_id;

CREATE OR REPLACE VIEW launch_orders AS
SELECT d.*,
       coalesce(r.refund_gmv,0) AS refund_gmv,
       extract(hour FROM d.created_ist) AS hour_ist,
       CASE WHEN extract(hour FROM d.created_ist) BETWEEN 0 AND 3 THEN 'Night' ELSE 'Day' END AS hour_band
FROM delivered d
LEFT JOIN refund_by_order r ON d.order_id=r.base_order_id
WHERE d.created_ist >= TIMESTAMP '2026-09-28 00:00:00';

-- 1. Clean delivered orders, all weeks
SELECT count(*) AS delivered_orders FROM delivered;

-- 2. Net GMV by city since launch
SELECT city_clean, round(sum(gmv)-sum(refund_gmv),2) AS net_gmv
FROM launch_orders GROUP BY city_clean ORDER BY net_gmv DESC;

-- 3. Night share
SELECT round(100.0*count_if(hour_band='Night')/count(*),2) AS night_share_pct
FROM launch_orders;

-- 4. AOV by band
SELECT hour_band, round(avg(gmv),2) AS aov FROM launch_orders GROUP BY hour_band;

-- 5. On-time percentage by band
SELECT hour_band, round(100.0*avg((delivered_minutes <= promised_minutes)::INT),2) AS on_time_pct
FROM launch_orders GROUP BY hour_band;

-- 6. Contribution margin by band. Full night store-night cost includes zero-order store-nights.
WITH rider AS (
  SELECT * FROM read_csv_auto('data/cost_rider_by_hour.csv')
), enabled_stores AS (
  SELECT city, count(*) AS stores FROM read_csv_auto('data/stores.csv')
  WHERE night_enabled GROUP BY city
), dates AS (
  SELECT unnest(generate_series(date '2026-09-28',
    (SELECT max(created_ist)::DATE FROM launch_orders), INTERVAL 1 DAY))::DATE AS night_date
), night_fixed AS (
  SELECT sum(stores)*(SELECT count(*) FROM dates)*2300.0 AS total_night_cost
  FROM enabled_stores
), order_costs AS (
  SELECT o.*,
    0.22*(gmv-discount)+delivery_fee AS net_revenue,
    r.rider_cost_per_order,
    7.0 AS packaging_cost
  FROM launch_orders o JOIN rider r ON o.hour_ist=r.hour
)
SELECT hour_band,
  round((sum(net_revenue-rider_cost_per_order-packaging_cost)
    - CASE WHEN hour_band='Night' THEN (SELECT total_night_cost FROM night_fixed) ELSE 0 END)
    / count(*),2) AS contribution_margin_per_order
FROM order_costs GROUP BY hour_band;

-- 7. City with lowest night CM/order, including all city store-nights.
WITH rider AS (SELECT * FROM read_csv_auto('data/cost_rider_by_hour.csv')),
city_cost AS (
 SELECT city, count(*)*2300.0 AS fixed_cost
 FROM read_csv_auto('data/stores.csv') s
 CROSS JOIN (SELECT unnest(generate_series(date '2026-09-28',
   (SELECT max(created_ist)::DATE FROM launch_orders), INTERVAL 1 DAY))::DATE AS night_date) d
 WHERE night_enabled GROUP BY city
),
night AS (
 SELECT o.city_clean, count(*) AS n,
  sum(0.22*(gmv-discount)+delivery_fee-rider_cost_per_order-7.0) AS base_margin
 FROM launch_orders o JOIN rider r ON o.hour_ist=r.hour
 WHERE hour_band='Night' GROUP BY city_clean
)
SELECT n.city_clean, round((n.base_margin-coalesce(c.fixed_cost,0))/n.n,2) AS cm_per_night_order
FROM night n LEFT JOIN city_cost c ON n.city_clean=c.city ORDER BY cm_per_night_order LIMIT 1;

-- 8. Night repeat rate
WITH c AS (SELECT customer_id,count(*) AS night_orders FROM launch_orders
 WHERE hour_band='Night' GROUP BY customer_id)
SELECT round(100.0*count_if(night_orders>=2)/count(*),2) AS night_repeat_rate_pct FROM c;

-- 9. Refund rate
SELECT hour_band, round(100.0*sum(refund_gmv)/sum(gmv),2) AS refund_rate_pct
FROM launch_orders GROUP BY hour_band;

-- 10. Duplicate raw rows
SELECT count(*)-count(DISTINCT order_id) AS duplicate_rows_removed FROM raw_orders;

-- 11. UTC-stamped raw rows
SELECT count_if(ends_with(created_at,'Z')) AS utc_rows FROM raw_orders;

-- 12. Night orders per assigned user and lift
WITH night_counts AS (
 SELECT customer_id,count(*) AS night_orders FROM launch_orders
 WHERE hour_band='Night' GROUP BY customer_id
), group_counts AS (
 SELECT a.experiment_group, count(*) AS assigned_users,
        sum(coalesce(n.night_orders,0)) AS night_orders
 FROM read_csv_auto('data/experiment_assignment.csv') a
 LEFT JOIN night_counts n USING(customer_id)
 GROUP BY a.experiment_group
)
SELECT experiment_group, night_orders*1.0/assigned_users AS night_orders_per_assigned_user
FROM group_counts;

-- M2 extension: contribution margin per order by city and hour band.
WITH rider AS (SELECT * FROM read_csv_auto('data/cost_rider_by_hour.csv')),
night_dates AS (
 SELECT unnest(generate_series(date '2026-09-28',
   (SELECT max(created_ist)::DATE FROM launch_orders), INTERVAL 1 DAY))::DATE AS night_date
),
city_fixed AS (
 SELECT s.city, count(*)*2300.0 AS fixed_cost
 FROM read_csv_auto('data/stores.csv') s CROSS JOIN night_dates d
 WHERE s.night_enabled GROUP BY s.city
),
city_band AS (
 SELECT o.city_clean, o.hour_band, count(*) AS n,
        sum(0.22*(o.gmv-o.discount)+o.delivery_fee-r.rider_cost_per_order-7.0) AS base_margin
 FROM launch_orders o JOIN rider r ON o.hour_ist=r.hour
 GROUP BY o.city_clean,o.hour_band
)
SELECT c.city_clean,c.hour_band,
 round((c.base_margin-CASE WHEN c.hour_band='Night' THEN coalesce(f.fixed_cost,0) ELSE 0 END)/c.n,2)
 AS contribution_margin_per_order
FROM city_band c LEFT JOIN city_fixed f ON c.city_clean=f.city
ORDER BY c.city_clean,c.hour_band;
