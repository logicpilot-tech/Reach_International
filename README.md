# Reach International (India) — Equipment Rental & Fleet Analytics Platform

**A portfolio analytics engagement modelled on Reach International's real business**: rental,
sale, and maintenance of Boom Lifts, Scissor Lifts, Forklifts, Reach Trucks, Stackers, and
Material Handling Equipment.

> Built as a consulting-style deliverable — business analysis → data model → synthetic data →
> SQL → Python ML/forecasting → BI dashboard design — the way it would be scoped and shipped
> for management at a real industrial rental company.

> **Phase 1 — Data Model Foundations (implemented):** this repository now includes AMC
> (Annual Maintenance Contract) as a first-class object, a multi-city depot dimension, an
> OEM/dealer brand dimension, a standardized failure-reason dimension, a derived customer
> segment type, and a dispatch-certification compliance view — closing the gaps identified
> in the consulting audit (`Reach_International_Analytics_Consulting_Audit.md`, §6 Phase 1).
> See `CHANGELOG.md` and `IMPLEMENTATION_SUMMARY.md` for full detail, and `docs/data_dictionary.md`
> / `docs/er_diagram.md` for the updated data model. Phases 2-4 (dashboard extension,
> operational depth, predictive/optimization layer) are **not** implemented in this pass.

---

## 1. Business Problem

Reach International runs four revenue-adjacent operations at once — **rental, sales, workshop
service, and AMC contracts** — spread across a fleet of expensive, safety-critical machines.
The business questions that actually drive daily decisions are not "what's total revenue,"
they're:

- Which machines are sitting idle in a yard *right now* while a customer waits on a quotation?
- Which machines are being over-run past safe utilization and heading for a breakdown?
- Is the workshop's parts stock about to stall a repair on a machine that's due back on rent tomorrow?
- Which technician, on average, actually fixes it the first time vs. needs a second visit?
- Are we bleeding margin on a specific machine because its maintenance cost has quietly outgrown its rental income?

A generic "sales dashboard" answers none of these. This project is built around the five
people who'd actually open it every morning: **CEO, Operations Manager, Service Manager,
Inventory Manager, Maintenance Head.**

## 2. Business Workflow

```
Lead → Quotation → Order (Rental/Sale) → Machine Dispatch → Site Allocation → Machine Running
     → [Service Request → Technician Assignment → Machine Repair] → Machine Return
     → Invoice → Customer Feedback
```

**Departments and what they own in this workflow:**

| Department | Owns |
|---|---|
| **Sales** | Lead capture, quotation, deal closing, sales-rep performance, customer relationship |
| **Rental** | Order booking, machine allocation, dispatch scheduling, return tracking, overdue follow-up |
| **Operations** | Site allocation, logistics/transport, day-to-day fleet status, cross-department coordination |
| **Inventory** | Spare parts stock, reorder levels, warehouse allocation, ABC/XYZ classification |
| **Workshop** | Physical repairs, parts fitting, machine inspection & certification |
| **Maintenance** | Preventive maintenance scheduling, breakdown response, MTBF/MTTR, AMC contracts |
| **HR** | Technician headcount, skill levels, attendance/leave feeding into workforce planning |
| **Accounts** | Invoicing, GST, payment collection, expense tracking, profitability by machine/customer |

## 3. Architecture

```
Synthetic Source Data (CSV)  →  Star Schema Data Warehouse (SQL)  →  Power BI Semantic Model
                                          ↓
                              Python (Pandas/Scikit-learn) — forecasting & ML layer
                                          ↓
                          7-page Power BI dashboard (Executive → Forecasting)
```

- **Data layer**: 20 relational CSV extracts standing in for source systems (rental/CRM
  system, workshop ERP, HR, accounts, AMC contract management).
- **Warehouse layer**: Star schema (`sql/01_schema.sql`) — one fact table per business
  process, conformed `DimDate` for role-playing time intelligence. Phase 1 adds
  `DimAMCContract`, `FactAMCVisit`, `DimDepot`, `DimBrand`, `DimFailureReason`, and a
  `vw_MachineCertificationStatus` compliance view.
- **Analytics layer**: 35 SQL queries covering the analysis patterns interviewers actually
  ask for (`sql/02_interview_queries.sql`), plus a Python notebook for ML/forecasting
  (`notebooks/reach_analytics.ipynb`).
- **Presentation layer**: A 7-page Power BI design specification (`docs/powerbi_design_spec.md`)
  ready to build against the model — dark/industrial theme, orange+blue+grey palette. Phase 1
  adds schema-only DAX measures/fields for the new tables (no new pages — that's Phase 2).

Full architecture detail (ETL/load rules, surrogate-key strategy, grain, and the Phase 1
change footprint) is in **`docs/architecture.md`**. The full entity-relationship model is in
**`docs/er_diagram.md`**, and every column in every table/file is documented in
**`docs/data_dictionary.md`**.

## 4. Dataset

| # | File | Grain | Rows |
|---|---|---|---|
| 1 | `01_equipment_master.csv` | 1 row / machine | 100 |
| 2 | `02_customers.csv` | 1 row / customer | 500 |
| 3 | `03_technicians.csv` | 1 row / technician | 40 |
| 4 | `04_rental_sales_orders.csv` | 1 row / order | 2,000 |
| 5 | `05_maintenance_logs.csv` | 1 row / service event | 10,000 |
| 6 | `06_parts_consumption.csv` | 1 row / part used on a job | ~13,000 |
| 7 | `07_inventory_parts_master.csv` | 1 row / SKU | 133 |
| 8 | `08_breakdown_history.csv` | breakdown subset of maintenance | 3,257 |
| 9 | `09_service_calls.csv` | 1 row / service ticket | 10,000 |
| 10 | `10_invoices_revenue.csv` | 1 row / invoice | 2,000 |
| 11 | `11_expenses.csv` | 1 row / category / month | 360 |
| 12 | `12_daily_machine_utilization.csv` | 1 row / machine / day (trailing 12 months) | 36,500 |
| 13 | `13_monthly_revenue_summary.csv` | rollup by month/type | 346 |
| 14 | `14_customer_feedback_complaints.csv` | 1 row / feedback event | 1,100 |
| 15 | `15_machine_inspection_reports.csv` | 1 row / quarterly inspection | 1,020 |
| 16 | `16_amc_contracts.csv` *(Phase 1)* | 1 row / AMC contract term | 41 |
| 17 | `17_amc_visits.csv` *(Phase 1)* | 1 row / AMC service visit | 200 |
| 18 | `18_depot_master.csv` *(Phase 1)* | 1 row / depot | 10 |
| 19 | `19_brand_master.csv` *(Phase 1)* | 1 row / brand | 15 |
| 20 | `20_failure_reason_master.csv` *(Phase 1)* | 1 row / (FailureCategory, RootCause) combo | 97 |

3 years of history: **1 July 2023 – 30 June 2026**. Daily utilization is generated at full
daily grain for the trailing 12 months (the operationally relevant window); everything else
spans the full 3-year history. All data is synthetic but internally consistent — rental
revenue ties to dispatch/return dates, parts consumption ties to maintenance logs, invoices
tie to orders, AMC visits tie to AMC contracts, and every new Phase 1 foreign key resolves
with zero orphans (verified — see `IMPLEMENTATION_SUMMARY.md` §Validation).

`02_customers.csv` gained one new column in Phase 1: `CustomerSegmentType`
(Project-Based / Standing-Rental / One-Time), derived from each customer's order pattern.
All other pre-existing files and columns are unchanged.

## 5. KPIs (what each role actually watches every morning)

**CEO / Executive** — Total Revenue, Rental vs Sales split, Fleet Utilization %, Machine
Availability %, Open Service Requests, Inventory Value, Today's Dispatch/Returns, Top
Customers, Revenue by Equipment Type.

**Operations Manager** — Fleet Utilization, Idle Machines, Over/Under-utilized Machines,
Today's Dispatch & Returns, Overdue Returns, Site-wise machine allocation.

**Service Manager** — MTBF, MTTR, Open Service Requests, Technician Utilization, First-Time-Fix
%, Downtime Hours, Repeated Breakdowns.

**Inventory Manager** — Reorder Alerts, Fast/Slow-Moving Parts, ABC/XYZ Analysis, Stock
Turnover, Dead Stock, Warehouse-wise Inventory Value.

**Maintenance Head** — Machine Health Score, Upcoming Service Due, Predictive Maintenance
Risk Score, Root Cause Analysis, Maintenance Cost Trend.

> **Phase 1 note**: The data model foundations for AMC coverage %, dispatch-certification
> compliance, depot-level dispatch cost, dealer-brand economics, and standardized
> failure-reason reporting are now in place (see §9 below and `docs/data_dictionary.md`).
> The corresponding dashboard KPI cards, DAX measures, and new Sales/Regional pages are
> scoped for Phase 2 of the audit roadmap and are **not** built in this pass.

## 6. Dashboard

Full page-by-page design spec: **`docs/powerbi_design_spec.md`** — 7 pages (Executive, Fleet
Analytics, Maintenance Intelligence, Inventory, Rental Operations, Technician, Forecasting),
with exact visuals, KPI cards, slicers, drill-throughs, and the dark industrial
orange+blue+grey theme spec. *(This repository ships the data model, DAX-ready schema, and
build spec — the `.pbix` itself should be assembled in Power BI Desktop against this model,
since Power BI files can't be authored outside the Power BI application itself.)*

## 7. Insights (illustrative, from the synthetic dataset)

- Fleet-wide utilization averages in the 55–65% band with **Boom Lifts and Material
  Handlers running hottest** — these are the highest breakdown-risk category and the first
  candidates for a premium AMC upsell.
- ~33% of maintenance events are unplanned breakdowns against ~42% preventive — a healthy
  ratio, but the **"Lack of Preventive Maintenance" root cause still carries a
  disproportionate share of total repair cost**, suggesting PM scheduling compliance is the
  highest-leverage lever, not headcount.
- ~12% of rental orders return late, concentrating on a small set of repeat-offender
  customers — a strong candidate for a deposit/penalty-clause policy change.
- The failure-risk model (notebook §3) surfaces a small set of machines whose risk score is
  driven mostly by **inspection health score and historical breakdown count**, not age alone
  — useful for prioritizing workshop bay time.

## 8. Future Improvements

- Swap the trend-line demand forecast for **Prophet or XGBoost** with holiday/seasonality
  regressors once deployed in an internet-connected environment.
- Replace the classification proxy label with a true **survival-analysis (time-to-failure)**
  model once real failure timestamps are available.
- Add a **GPS/telematics feed** for real machine location and live utilization instead of
  order-derived proxies.
- Extend the star schema with an **SCD Type-2 DimEquipment** to track status/location history
  properly instead of the current snapshot.
- **Phase 2-4 of the consulting audit roadmap** — Core Dashboard Extension (Gross Margin,
  AMC Coverage %, Warranty Recovery, Fill Rate DAX + new Sales & Regional pages), Operational
  Depth (damage/insurance tracking, inter-warehouse transfers, operator-cost margin), and the
  Predictive & Optimization Layer (monsoon-aware forecasting, anomaly detection, survival
  analysis, price-elasticity rental optimization) — see
  `Reach_International_Analytics_Consulting_Audit.md` §6 for the full roadmap and
  `IMPLEMENTATION_SUMMARY.md` for what remains open after this Phase 1 pass.

## 9. Repository Structure

```
reach/
├── README.md
├── CHANGELOG.md                    Phase 1 change log (files modified/added, migration notes)
├── IMPLEMENTATION_SUMMARY.md       What was implemented, what remains, known limitations
├── data/                          20 CSVs + model_outputs/ (ML/forecast exports)
├── sql/
│   ├── 01_schema.sql              Star schema DDL (+ Phase 1 tables/columns/view)
│   └── 02_interview_queries.sql   35 interview-level SQL queries
├── notebooks/
│   └── reach_analytics.ipynb      Utilization, failure prediction, forecasting, segmentation
└── docs/
    ├── powerbi_design_spec.md     7-page dashboard build specification (+ Phase 1 DAX/fields)
    ├── data_dictionary.md         Every table/column across the star schema and CSVs
    ├── er_diagram.md              Entity-relationship diagram (Mermaid) + relationship notes
    └── architecture.md            ETL/load rules, surrogate-key strategy, Phase 1 footprint
```
