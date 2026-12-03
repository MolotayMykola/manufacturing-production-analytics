-- =====================================================================
-- 02_generate_data.sql
-- Generates one month (October 2026) of SYNTHETIC production data.
-- Expected size: 31 days x 3 shifts x 12 machines = 1116 production rows.
--
-- Data uses RANDOM(), so exact numbers differ between runs.
-- For a repeatable run, uncomment the setseed line below (the values will
-- still differ from any screenshots taken on another run).
-- =====================================================================

-- SELECT setseed(0.42);

-- ---------------------------------------------------------------------
-- Step 1: production facts (built in layers with CTEs)
--   base              every machine x shift x day, plus operator / supervisor / part
--   with_planned_time shift length in minutes (handles the night shift crossing midnight)
--   with_down_time    random downtime minutes per row
--   with_output       produced quantity from cycle time and operating time, plus scrap rate
--   with_scrap        scrap quantity = produced quantity x scrap rate
--
-- Planted patterns (the "story" the dashboards should find):
--   * Shift 3 (night): +5 percentage points scrap, higher downtime probability (50% vs 30%)
--   * Machine 2 (CNC-TURNING-02): +3 percentage points scrap, higher downtime probability
-- ---------------------------------------------------------------------
WITH base AS (
    SELECT
        production_date::date AS production_date,
        shift_id,
        machine_id,
        start_time,
        end_time,
        -- operator rotates across machines by day (IDs x011..x022 for the shift)
        shift_id * 1000 + 11
            + ((machine_id - 1 + EXTRACT(DAY FROM production_date)::INT) % 12) AS employee_id,
        -- one of the two supervisors of the shift (x001 or x002), random
        shift_id * 1000 + FLOOR(RANDOM() * 2 + 1)::INT AS supervisor_id,
        -- one of the five parts, random
        FLOOR(RANDOM() * 5 + 1)::INT AS part_id
    FROM generate_series('2026-10-01'::date, '2026-10-31'::date, '1 day'::interval) AS production_date
    CROSS JOIN dim_shifts
    CROSS JOIN dim_machines
),
with_planned_time AS (
    SELECT *,
        ROUND(EXTRACT(EPOCH FROM (
            CASE
                WHEN end_time < start_time THEN (end_time - start_time) + INTERVAL '24 hours'
                ELSE end_time - start_time
            END
        )) / 60) AS planned_minutes
    FROM base
),
with_down_time AS (
    SELECT *,
        CASE
            WHEN RANDOM() < (CASE WHEN shift_id = 3 OR machine_id = 2 THEN 0.5 ELSE 0.3 END)
                THEN FLOOR(RANDOM() * (50 - 30 + 1) + 30)::INT   -- 30..50 minutes
            ELSE 0
        END AS downtime_minutes
    FROM with_planned_time
),
with_output AS (
    SELECT
        production_date, shift_id, machine_id, start_time, end_time,
        employee_id, supervisor_id, planned_minutes, downtime_minutes,
        standard_cycle_time_sec, w.part_id,
        planned_minutes - downtime_minutes AS actual_operating_time_min,
        -- theoretical pieces x efficiency between 80% and 95%
        FLOOR((planned_minutes - downtime_minutes) * 60.0 / standard_cycle_time_sec
              * (0.80 + RANDOM() * 0.15))::INT AS produced_qty,
        0.01 + RANDOM() * 0.01
            + CASE WHEN shift_id = 3   THEN 0.05 ELSE 0 END
            + CASE WHEN machine_id = 2 THEN 0.03 ELSE 0 END AS scrap_rate
    FROM with_down_time AS w
    JOIN dim_products AS p
        ON w.part_id = p.part_id
),
with_scrap AS (
    SELECT
        production_date, shift_id, machine_id, start_time, end_time,
        employee_id, supervisor_id, planned_minutes, downtime_minutes,
        standard_cycle_time_sec, part_id, actual_operating_time_min, produced_qty,
        ROUND(produced_qty * scrap_rate)::INT AS scrap_qty
    FROM with_output
)
INSERT INTO fact_production_shifts
    (production_date, shift_id, machine_id, part_id, employee_id, supervisor_id,
     planned_minutes, actual_operating_time_min, produced_qty, scrap_qty)
SELECT
    production_date, shift_id, machine_id, part_id, employee_id, supervisor_id,
    planned_minutes, actual_operating_time_min, produced_qty, scrap_qty
FROM with_scrap;

-- ---------------------------------------------------------------------
-- Step 2: downtime events
-- One event per production row that lost time (planned - operating > 0).
-- The reason is picked at random from five reasons, so differences between
-- reasons are NOT meaningful in this dataset (see README, Limitations).
-- ---------------------------------------------------------------------
INSERT INTO fact_downtime_events (production_id, downtime_reason, downtime_minutes)
SELECT
    production_id,
    (ARRAY['Tool breakage', 'Material shortage', 'Changeover / Setup',
           'Machine maintenance', 'Quality inspection delay'])[FLOOR(RANDOM() * 5 + 1)::INT],
    planned_minutes - actual_operating_time_min
FROM fact_production_shifts
WHERE planned_minutes - actual_operating_time_min > 0;
