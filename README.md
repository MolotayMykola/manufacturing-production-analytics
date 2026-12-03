# ShiftControl: Manufacturing Production Analytics

**PostgreSQL star schema + Power BI dashboards for a CNC machining plant (synthetic data).**

Two dashboards built for two different readers: a **plant director** who compares shifts and machines, and a **shift supervisor** who decides where to send engineers and how to plan the shift. The data is generated with SQL, with known problems planted in it, so the dashboards can be checked against a known answer.

> **Note on data:** all data is **synthetic**. It was generated for this portfolio project and does not come from any real company. Employee names are fictional.

![Executive overview dashboard](images/executive_overview.png)

---

## Business questions

| Audience | Decision | Questions the dashboard answers |
|---|---|---|
| Plant director | Which shift or machine needs attention? | Which shift produced the most and the least? Which shift has the highest scrap rate? Which machine has the highest scrap rate? What caused the most downtime? |
| Shift supervisor | Where to send engineers for inspection; how to plan the shift | Which machines have the most scrap and downtime on my shift? How does output change day by day? How much did each machine produce? |

## Dashboards

**Executive Overview**: KPI cards (output, scrap rate, availability, downtime hours), scrap rate by shift and by machine (with the plant average as a reference line), output by shift, downtime by reason. A one-sentence takeaway sits under the title.

**Shift Supervisor**: the same KPIs for the selected shift (single-select **Shift** slicer), scrap rate by machine, downtime by machine, output by machine and output by day.

The screenshot shows the page filtered to Shift 3 (Night): scrap rate 6.78% and CNC-TURNING-02 standing out as the worst machine.

![Supervisor page, night shift](images/shift_supervisor_night.png)

Design choices: one accent colour is used only where something is wrong; scrap is shown as a **rate** (not a count) so shifts and machines compare fairly; every rate has a reference line.

## Key findings

*Figures are from my run of the generator. Regenerating the data gives similar but not identical numbers (see [Data](#data)).*

- **Overall:** 129,049 pieces produced, 4,351 scrapped (**3.37%**), availability **96.81%**, **284.6 h** of downtime.
- **Night shift has a quality problem.** Scrap rate on Shift 3 is **6.78%** versus about **1.75%** on Shifts 1 and 2. Output is almost identical across shifts (about 44K / 44K / 42K), so the difference is quality, not volume.
- **Night shift also loses the most time.** Shift 3 accounts for 128.3 h of the 284.6 h of downtime (about 45%) and has the lowest availability (95.69%).
- **CNC-TURNING-02 is a separate problem.** Its scrap rate is about **6.2%** versus about 3.1% for the other machines. It stays high on every shift (about 4.5% on Shift 2 versus about 1.5%), so the night shift does not explain it.

**What I would do next in a real plant:** start with the night shift and look at what differs there (setup and inspection routine, tooling condition, handovers, staffing), and treat CNC-TURNING-02 as a separate case for a maintenance and calibration check, because its scrap stays high on every shift. I would ask for scrap reason codes, tool-change logs and several months of history to confirm that both patterns persist.

## Data

The data covers **October 2026**: 31 days × 3 shifts × 12 machines = **1,116 production rows**, plus downtime events.

How it is generated (`sql/02_generate_data.sql`): a chain of CTEs builds every machine × shift × day combination with `CROSS JOIN`, calculates planned minutes (including the night shift that crosses midnight), adds random downtime, derives produced quantity from the part's standard cycle time and an efficiency of 80–95%, and then applies a scrap rate.

**Planted patterns** (what the dashboards are supposed to find):

- Shift 3: +5 percentage points scrap rate and a higher chance of downtime (50% vs 30%).
- Machine 2 (CNC-TURNING-02): +3 percentage points scrap rate and a higher chance of downtime.

The generator uses `RANDOM()`, so every run gives slightly different totals while the patterns stay the same. To repeat a run exactly, uncomment `setseed` in the script.

The `data/` folder contains the **exact data from my run**, which the screenshots and findings are based on (one CSV per table, UTF-8, with a header row). To load it instead of regenerating, run `sql/01_schema.sql` (it creates the tables and loads the dimension data), then import `fact_production_shifts.csv` and finally `fact_downtime_events.csv` (foreign keys require this order).

## Data model

Star schema. The grain of the main fact table is **one machine × one shift × one day**.

```
dim_shifts ─────┐
dim_machines ───┤
dim_products ───┼──►  fact_production_shifts  ──►  fact_downtime_events
dim_employees ──┘      (operator + supervisor)       (1 row per downtime event)
```

| Table | Type | Rows | Description |
|---|---|---|---|
| `dim_shifts` | dimension | 3 | Three 8-hour shifts covering 24 hours |
| `dim_machines` | dimension | 12 | Machine code, type, work center |
| `dim_products` | dimension | 5 | Part and standard cycle time (seconds) |
| `dim_employees` | dimension | 42 | 6 supervisors, 36 operators |
| `fact_production_shifts` | fact | 1,116 | Planned and operating minutes, produced and scrap quantity |
| `fact_downtime_events` | fact | 426 (varies by run) | Downtime reason and minutes, linked to a production row |

**Design decisions**

- `fact_production_shifts` has two references to `dim_employees` (`employee_id` = operator, `supervisor_id` = supervisor). In Power BI only one relationship can be active, so `employee_id` is active and `supervisor_id` is inactive.
- Downtime is a **separate fact table**, not a column, so one production row can have several downtime events in a real system. Relationship: one-to-many, single direction, so a filter on shift or machine flows down to downtime.

## Power BI measures

```dax
Total Produced       = SUM(fact_production_shifts[produced_qty])
Total Scrap          = SUM(fact_production_shifts[scrap_qty])
Scrap Rate           = DIVIDE([Total Scrap], [Total Produced])
Total Downtime Hours = DIVIDE(SUM(fact_downtime_events[downtime_minutes]), 60)
Availability         = DIVIDE(SUM(fact_production_shifts[actual_operating_time_min]),
                              SUM(fact_production_shifts[planned_minutes]))
```

Scrap rate is a ratio of sums, not a sum of per-row ratios. The KPI cards were reconciled with the same numbers calculated in SQL (`sql/03_validation.sql`).

## Repository structure

```
.
├── README.md
├── sql/
│   ├── 01_schema.sql          tables and dimension data
│   ├── 02_generate_data.sql   synthetic facts and downtime events
│   └── 03_validation.sql      row counts, consistency checks, planted patterns
├── data/                      CSV export of the data used in the dashboards
├── powerbi/
│   └── ShiftControl.pbix      report (open in Power BI Desktop)
└── images/                    dashboard screenshots
```

## How to reproduce

1. Install PostgreSQL (tested on 16) and create a database: `CREATE DATABASE manufacturing;`
2. Run the scripts in order: `sql/01_schema.sql`, `sql/02_generate_data.sql`, `sql/03_validation.sql`. The validation script should show 1,116 production rows, 0 impossible rows and 0 machine-days that are not 24 hours.
3. Open `powerbi/ShiftControl.pbix` in Power BI Desktop. The data is already imported into the report, so it opens without a database. To refresh it from your own database, change the source in **Transform data → Data source settings**. Or build your own report: connect with the PostgreSQL connector, import the six tables and check the relationships.

## What I learned

The most useful lesson was that a ratio must be calculated from sums. My first scrap rate was a column, and Power BI added it up to 38.37 instead of showing 3.37%; a `DIVIDE(total scrap, total produced)` measure fixed it and matched the SQL result. I also had to get the relationships right: a one-to-one link with filtering in both directions was wrong, and the correct model is one-to-many with a single filter direction. Choosing the grain of the fact table (machine × shift × day) first made every later question easier to answer. Next time I would write down the audience, the decision and three questions before building any chart, because the chart type follows from the question.

## Limitations

- **Synthetic data.** The patterns are planted by design; real data is messier.
- **Downtime reasons, and the ranking of machines by downtime and by output, are random.** Differences between them are noise: the dashboards should not be read as showing a "worst reason" or a "best machine" for those measures. Only the scrap patterns (night shift, CNC-TURNING-02) are real signals.
- **Operators rotate across machines**, and each operator-machine pair appears only a few times per month, so a per-operator comparison would be statistically meaningless. It was deliberately left out.
- One downtime event per production row, one month of data, no production targets.
- Availability and quality are covered; the performance component of OEE is not.

## Next steps

- Add the **performance** component and a full OEE.
- Model the **dependencies between plant areas** (for example foundry → machining): lagged correlation and expected-versus-actual output to separate upstream delays from problems inside a department.
- Build a proper load pipeline with raw → staging → core layers instead of generating data directly into the model.

## Tools

PostgreSQL · DataGrip · Power BI Desktop (DAX, data modelling)

## Credits and AI assistance

The layered-CTE data generator follows a public SQL tutorial by SoftwareNuggets. The initial script (table layout and a first data generator) was produced with an AI assistant (Claude). I adapted it (three 8-hour shifts instead of four, operator and supervisor both linked to the employee dimension, planned minutes stored in the fact table), rewrote and extended the generator, debugged the queries and built the Power BI model and dashboards. Claude also acted as a tutor and reviewer during the project and helped draft this README.

---

**Author:** Mykola Molotay · [LinkedIn]([https://www.linkedin.com/in/mykola-molotay/](https://www.linkedin.com/in/mykola-molotay/)) · [GitHub]([https://github.com/MolotayMykola](https://github.com/MolotayMykola))
