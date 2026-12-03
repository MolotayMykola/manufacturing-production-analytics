-- =====================================================================
-- 03_validation.sql
-- Checks that the generated data is complete, consistent and contains the
-- planted patterns. Expected results are in the comments (exact figures
-- of scrap rates vary slightly between runs because of RANDOM()).
-- =====================================================================

-- 1. Row counts: 31 days x 3 shifts x 12 machines = 1116 production rows
SELECT COUNT(*) AS production_rows
FROM fact_production_shifts;                                   -- expect 1116

-- 2. Dimension sizes
SELECT
    (SELECT COUNT(*) FROM dim_shifts)    AS shifts,            -- expect 3
    (SELECT COUNT(*) FROM dim_machines)  AS machines,          -- expect 12
    (SELECT COUNT(*) FROM dim_products)  AS products,          -- expect 5
    (SELECT COUNT(*) FROM dim_employees) AS employees;         -- expect 42 (6 supervisors + 36 operators)

-- 3. No physically impossible output (more pieces than the cycle time allows)
SELECT COUNT(*) FILTER (
           WHERE f.produced_qty > f.actual_operating_time_min * 60.0 / p.standard_cycle_time_sec
       ) AS impossible_rows                                    -- expect 0
FROM fact_production_shifts f
JOIN dim_products p USING (part_id);

-- 4. Every machine is planned for exactly 24 hours per day (3 shifts x 480 min)
SELECT machine_id, production_date, SUM(planned_minutes) AS planned
FROM fact_production_shifts
GROUP BY machine_id, production_date
HAVING SUM(planned_minutes) <> 1440;                           -- expect 0 rows

-- 5. Downtime table reconciles with the production table
SELECT
    (SELECT SUM(planned_minutes - actual_operating_time_min) FROM fact_production_shifts) AS lost_minutes_in_production,
    (SELECT SUM(downtime_minutes) FROM fact_downtime_events)                              AS minutes_in_downtime_events;
                                                               -- expect the two numbers to be equal

-- 6. Planted pattern: scrap rate by shift (shift 3 clearly higher)
SELECT shift_id,
       ROUND(100.0 * SUM(scrap_qty) / SUM(produced_qty), 2) AS scrap_pct
FROM fact_production_shifts
GROUP BY shift_id
ORDER BY shift_id;                                             -- about 1.7 / 1.7 / 6.7

-- 7. Planted pattern: scrap rate by machine (machine 2, CNC-TURNING-02, on top)
SELECT m.machine_code,
       ROUND(100.0 * SUM(f.scrap_qty) / SUM(f.produced_qty), 2) AS scrap_pct
FROM fact_production_shifts f
JOIN dim_machines m USING (machine_id)
GROUP BY m.machine_code
ORDER BY scrap_pct DESC;                                       -- CNC-TURNING-02 about 6, others about 3

-- 8. Totals to reconcile with the Power BI KPI cards
SELECT SUM(produced_qty)                                       AS total_produced,
       SUM(scrap_qty)                                          AS total_scrap,
       ROUND(SUM(scrap_qty)::numeric / SUM(produced_qty), 4)   AS scrap_rate,
       (SELECT ROUND(SUM(downtime_minutes) / 60.0, 1)
        FROM fact_downtime_events)                             AS downtime_hours,
       ROUND(SUM(actual_operating_time_min)::numeric
             / SUM(planned_minutes), 4)                        AS availability
FROM fact_production_shifts;
