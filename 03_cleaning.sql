-- STEP 5. Replace each ____ (13 blanks). GUIDE.md explains every one.
-- Work on one table at a time: highlight its statement and click Run. Build fact_picks before fact_labor.

-- ---------- fact_picks: one row per pick task ----------
CREATE OR REPLACE TABLE warehouse.fact_picks AS
WITH ranked AS (
  SELECT *, ROW_NUMBER() OVER (PARTITION BY ____ ORDER BY start_ts) AS rn   -- blank 1
  FROM warehouse.stg_wms_picks
),
cleaned AS (
  SELECT task_id, order_id, shift_id, sku,
         ____ AS clean_id,   -- blank 2: always looks like EMP-1007
         ____ AS zone_id,   -- blank 3: always A, B, C, D or E
         CAST(start_ts AS DATETIME) AS start_ts,
         CAST(end_ts AS DATETIME) AS end_ts,
         CAST(units_picked AS INT64) AS units,
         CAST(error_units AS INT64) AS error_units
  FROM ranked
  WHERE ____   -- blank 4: keep only the first copy
)
SELECT c.task_id, c.order_id,
       ____ AS work_date,   -- blank 5: the day the shift started
       c.shift_id,
       ____ AS employee_id,   -- blank 6: 'UNKNOWN' when there is no match
       c.zone_id, c.sku, c.start_ts, c.end_ts, c.units, c.error_units,
       ____ AS direct_hours   -- blank 7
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
         ____ AS is_clock_out_estimated,   -- blank 8: 1 when clock_out is missing
         DATETIME_DIFF(
           COALESCE(p.clock_out, GREATEST(p.scheduled_end, COALESCE(t.last_end, p.scheduled_end))),
           p.clock_in, SECOND) / 3600 - ____ AS paid_hours   -- blank 9: the unpaid break, in hours
  FROM punches AS p
  LEFT JOIN last_task AS t ON t.employee_id = p.employee_id AND t.work_date = p.work_date
),
running AS (
  SELECT *, SUM(paid_hours) OVER (
              PARTITION BY ____, ____   -- blank 10: restart for each employee and each week
              ORDER BY work_date) AS week_hours
  FROM paid
),
overtime AS (
  SELECT *, ____ AS overtime_hours   -- blank 11: hours above 40, never negative
  FROM running
)
SELECT o.employee_id, o.work_date, o.shift_id, o.paid_hours, o.overtime_hours,
       ____ AS labor_cost,   -- blank 12: overtime is paid at 1.5x
       o.is_clock_out_estimated
FROM overtime AS o
JOIN warehouse.dim_employee AS e ON e.employee_id = o.employee_id;

-- ---------- fact_orders: one row per order ----------
CREATE OR REPLACE TABLE warehouse.fact_orders AS
SELECT order_id,
       DATE(CAST(shipped_ts AS DATETIME)) AS ship_date,
       CAST(promised_ship_ts AS DATETIME) AS promised_ship_ts,
       CAST(shipped_ts AS DATETIME) AS shipped_ts,
       ____ AS is_on_time   -- blank 13: 1 when shipped by the promised time
FROM warehouse.stg_orders;
