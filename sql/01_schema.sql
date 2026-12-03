-- =====================================================================
-- 01_schema.sql
-- Star schema for a SYNTHETIC manufacturing dataset (CNC machining plant).
--
-- Run order:  01_schema.sql -> 02_generate_data.sql -> 03_validation.sql
-- WARNING: drops the tables below if they already exist.
--
-- Model (star schema)
--   dimensions : dim_shifts, dim_machines, dim_products, dim_employees
--   facts      : fact_production_shifts  (grain = machine x shift x day)
--                fact_downtime_events    (child of fact_production_shifts)
-- =====================================================================

DROP TABLE IF EXISTS fact_downtime_events, fact_production_shifts,
                     dim_employees, dim_products, dim_machines, dim_shifts CASCADE;

-- ---------------------------------------------------------------------
-- Dimensions
-- ---------------------------------------------------------------------

-- Three 8-hour shifts cover the full 24 hours.
CREATE TABLE dim_shifts (
    shift_id   SERIAL PRIMARY KEY,
    shift_name VARCHAR(50) NOT NULL,
    start_time TIME NOT NULL,
    end_time   TIME NOT NULL
);

INSERT INTO dim_shifts (shift_name, start_time, end_time) VALUES
('Shift 1 (Morning)',   '06:00:00', '14:00:00'),
('Shift 2 (Afternoon)', '14:00:00', '22:00:00'),
('Shift 3 (Night)',     '22:00:00', '06:00:00');

-- 12 machines in four work centers.
CREATE TABLE dim_machines (
    machine_id   SERIAL PRIMARY KEY,
    machine_code VARCHAR(50)  NOT NULL,
    machine_type VARCHAR(100) NOT NULL,
    work_center  VARCHAR(100) NOT NULL
);

INSERT INTO dim_machines (machine_code, machine_type, work_center) VALUES
('CNC-TURNING-01',  'CNC Lathe',           'Shafts Section'),
('CNC-TURNING-02',  'CNC Lathe',           'Shafts Section'),
('CNC-TURNING-03',  'CNC Lathe',           'Shafts Section'),
('CNC-TURNING-04',  'CNC Lathe',           'Shafts Section'),
('CNC-MILLING-01',  '4-Axis Milling',      'Housings Section'),
('CNC-MILLING-02',  '3-Axis Milling',      'Housings Section'),
('CNC-MILLING-03',  '4-Axis Milling',      'Housings Section'),
('CNC-MILLING-04',  '5-Axis Milling',      'Housings Section'),
('CNC-GRINDING-01', 'Surface Grinder',     'Finishing Section'),
('CNC-GRINDING-02', 'Cylindrical Grinder', 'Finishing Section'),
('CNC-BORING-01',   'Boring Machine',      'Heavy Parts Section'),
('CNC-BORING-02',   'Boring Machine',      'Heavy Parts Section');

-- Five parts with different standard cycle times (seconds per piece).
CREATE TABLE dim_products (
    part_id                 SERIAL PRIMARY KEY,
    part_code               VARCHAR(50)  NOT NULL,
    part_name               VARCHAR(100) NOT NULL,
    standard_cycle_time_sec INT          NOT NULL
);

INSERT INTO dim_products (part_code, part_name, standard_cycle_time_sec) VALUES
('FLANGE-102',    'Pump Flange',    180),
('SHAFT-088',     'Rotor Shaft',    240),
('BUSHING-12',    'Bronze Bushing', 120),
('GEAR-05',       'Bevel Gear',     300),
('VALVE-BODY-01', 'Valve Housing',  420);

-- Employee IDs encode the shift: 1xxx = Shift 1, 2xxx = Shift 2, 3xxx = Shift 3.
--   x001-x002 supervisors, x011-x022 operators.
-- All names are fictional.
CREATE TABLE dim_employees (
    employee_id   INT PRIMARY KEY,
    employee_name VARCHAR(100) NOT NULL,
    role          VARCHAR(50)  NOT NULL
);

INSERT INTO dim_employees (employee_id, employee_name, role) VALUES
-- Shift 1
(1001, 'Jan Novák',          'supervisor'),
(1002, 'Petr Svoboda',       'supervisor'),
(1011, 'Tomáš Dvořák',       'operator'),
(1012, 'Pavel Černý',        'operator'),
(1013, 'Jiří Procházka',     'operator'),
(1014, 'Jan Kučera',         'operator'),
(1015, 'Martin Veselý',      'operator'),
(1016, 'Lukáš Horák',        'operator'),
(1017, 'David Němec',        'operator'),
(1018, 'Tomáš Marek',        'operator'),
(1019, 'Filip Pospíšil',     'operator'),
(1020, 'Jakub Hájek',        'operator'),
(1021, 'Ladislav Sýkora',    'operator'),
(1022, 'Vladimír Zíka',      'operator'),
-- Shift 2
(2001, 'Jaroslav Jelínek',   'supervisor'),
(2002, 'Miroslav Král',      'supervisor'),
(2011, 'Radek Růžička',      'operator'),
(2012, 'Zdeněk Beneš',       'operator'),
(2013, 'Michal Fiala',       'operator'),
(2014, 'Josef Sedláček',     'operator'),
(2015, 'Milan Doležal',      'operator'),
(2016, 'Václav Zeman',       'operator'),
(2017, 'Ondřej Kolář',       'operator'),
(2018, 'Roman Navrátil',     'operator'),
(2019, 'Petr Čermák',        'operator'),
(2020, 'Pavel Vaněk',        'operator'),
(2021, 'Luboš Janda',        'operator'),
(2022, 'Miloš Pokorný',      'operator'),
-- Shift 3 (night)
(3001, 'Stanislav Urban',    'supervisor'),
(3002, 'Karel Bláha',        'supervisor'),
(3011, 'Marek Kříž',         'operator'),
(3012, 'Aleš Kopecký',       'operator'),
(3013, 'Patrik Šimůnek',     'operator'),
(3014, 'Vít Musil',          'operator'),
(3015, 'Daniel Švec',        'operator'),
(3016, 'Radim Polák',        'operator'),
(3017, 'Štěpán Valenta',     'operator'),
(3018, 'Dominik Lukeš',      'operator'),
(3019, 'Vojtěch Matoušek',   'operator'),
(3020, 'Adam Blaha',         'operator'),
(3021, 'Ivo Brabec',         'operator'),
(3022, 'Zbyněk Hrubý',       'operator');

-- ---------------------------------------------------------------------
-- Facts
-- ---------------------------------------------------------------------

-- Grain: one row per machine x shift x day.
-- employee_id (operator) and supervisor_id both reference dim_employees
-- (role-playing dimension). In Power BI only one relationship can be active;
-- employee_id is the active one, supervisor_id is inactive.
CREATE TABLE fact_production_shifts (
    production_id             SERIAL PRIMARY KEY,
    production_date           DATE NOT NULL,
    shift_id                  INT  NOT NULL REFERENCES dim_shifts(shift_id),
    machine_id                INT  NOT NULL REFERENCES dim_machines(machine_id),
    part_id                   INT  NOT NULL REFERENCES dim_products(part_id),
    employee_id               INT  NOT NULL REFERENCES dim_employees(employee_id),
    supervisor_id             INT  NOT NULL REFERENCES dim_employees(employee_id),
    planned_minutes           INT  NOT NULL,
    actual_operating_time_min INT  NOT NULL,
    produced_qty              INT  NOT NULL,
    scrap_qty                 INT  NOT NULL
);

-- Downtime events belong to a production row. Deleting a production row
-- deletes its downtime events (ON DELETE CASCADE).
CREATE TABLE fact_downtime_events (
    downtime_id      SERIAL PRIMARY KEY,
    production_id    INT NOT NULL REFERENCES fact_production_shifts(production_id) ON DELETE CASCADE,
    downtime_reason  VARCHAR(100) NOT NULL,
    downtime_minutes INT NOT NULL
);

-- Quick check: primary and foreign keys were created.
SELECT table_name, constraint_type, constraint_name
FROM information_schema.table_constraints
WHERE table_name IN ('fact_production_shifts', 'fact_downtime_events')
  AND constraint_type IN ('PRIMARY KEY', 'FOREIGN KEY')
ORDER BY table_name, constraint_type;
