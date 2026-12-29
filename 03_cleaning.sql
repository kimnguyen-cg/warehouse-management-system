-- ---------- fact_picks: one row per pick task ----------
CREATE OR REPLACE TABLE warehouse.fact_picks AS
WITH ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY ____ ORDER BY start_ts) AS rn   -- blank 1
  FROM warehouse.stg_wms_picks
),
cleaned AS (
  SELECT task_id, order_id, shift_id, sku,
         CONCAT('EMP-',REGEXP_EXTRACT(TRIM(user_id), '[0-9]+')) AS clean_id,   
         RIGHT(UPPER(TRIM(zone)), 1) AS zone_id,   
         CAST(start_ts AS DATETIME) AS start_ts,
         CAST(end_ts AS DATETIME) AS end_ts,
         CAST(units_picked AS INT64) AS units,
         CAST(error_units AS INT64) AS error_units
  FROM ranked
  WHERE rn = 1   
)
SELECT c.task_id, c.order_id,
       DATE(DATETIME_SUB(c.start_ts, INTERVAL 5 HOUR)) AS work_date,   
       c.shift_id,
       COALESCE(e.employee_id, 'UNBKNOWN') AS employee_id,   
       c.zone_id, c.sku, c.start_ts, c.end_ts, c.units, c.error_units,
       DATETIME_DIFF(c..end_ts, c.start_ts, SECOND) / 3600 AS direct_hours   
FROM cleaned AS c
LEFT JOIN warehouse.dim_employee AS e ON e.employee_id = c.clean_id;

-- ---------- fact_labor: one row per employee per day ----------
CREATE OR REPLACE TABLE warehouse.fact_labor AS
WITH last_task AS (
  SELECT employee_id, work_date, MAX(end_ts) AS last_end
  FROM warehouse.fact_picks
  GROUP BY employee_id, work_date
),
punches AS (
  SELECT p.employee_id, CAST(p.work_date AS DATE) AS work_date, p.shift_id,
         CAST(p.clock_in AS DATETIME) AS clock_in,
         CAST(NULLIF(p.clock_out, '') AS DATETIME) AS clock_out,
         CAST(CONCAT(p.work_date, ' ', s.end_time) AS DATETIME) AS scheduled_end
  FROM warehouse.stg_timekeeping_punches AS p
  JOIN warehouse.dim_shift AS s ON s.shift_id = p.shift_id
),
paid AS (
  SELECT p.employee_id, p.work_date, p.shift_id,
         IF( p.clock_out ISNULL, 1, 0) AS is_clock_out_estimated,   
         DATETIME_DIFF(
           COALESCE(p.clock_out, GREATEST(p.scheduled_end, COALESCE(t.last_end, p.scheduled_end))),
           p.clock_in, SECOND) / 3600 - 0.5 AS paid_hours   
  FROM punches AS p
  LEFT JOIN last_task AS t ON t.employee_id = p.employee_id AND t.work_date = p.work_date
),
running AS (
  SELECT *, SUM(paid_hours) OVER (
              PARTITION BY employee_id, DATE_TRUNC(work_date, WEEK(MONDAY))   
              ORDER BY work_date) AS week_hours
  FROM paid
),
overtime AS (
  SELECT *, ____ AS overtime_hours   
  FROM running
)
SELECT o.employee_id, o.work_date, o.shift_id, o.paid_hours, o.overtime_hours,
       (o.paid_hours + 0.5 * o.overtime_hours) * e.hourly_rate AS labor_cost,   
       o.is_clock_out_estimated
FROM overtime AS o
JOIN warehouse.dim_employee AS e ON e.employee_id = o.employee_id;

-- ---------- fact_orders: one row per order ----------
CREATE OR REPLACE TABLE warehouse.fact_orders AS
SELECT order_id,
       DATE(CAST(shipped_ts AS DATETIME)) AS ship_date,
       CAST(promised_ship_ts AS DATETIME) AS promised_ship_ts,
       CAST(shipped_ts AS DATETIME) AS shipped_ts,
       IF(CAST(shipped_ts AS DATETIME) <= CAST(promised_ship_ts AS DATETIME), 1, 0) AS is_on_time   
FROM warehouse.stg_orders;
