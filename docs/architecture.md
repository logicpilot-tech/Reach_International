# Architecture
### Reach International (India) — Analytics Platform (post–Phase 1)

This document expands on the high-level architecture summary in `README.md` §3 with the
ETL/load rules, surrogate-key strategy, and the concrete Phase 1 change footprint. It is the
reference for anyone standing up the SQL warehouse from the CSV extracts.

---

## 1. Layered architecture

```
┌─────────────────────────┐     ┌──────────────────────────┐     ┌───────────────────────────┐
│   Synthetic Source Data │     │  Star Schema Data         │     │  Power BI Semantic Model   │
│   (data/*.csv, 20 files)│ ──► │  Warehouse (sql/*.sql)    │ ──► │  (docs/powerbi_design_spec)│
└─────────────────────────┘     └──────────────┬───────────┘     └───────────────────────────┘
                                                │
                                                ▼
                                 ┌──────────────────────────┐
                                 │ Python (Pandas/Scikit-    │
                                 │ learn) — forecasting & ML │
                                 │ (notebooks/*.ipynb)       │
                                 └──────────────────────────┘
```

- **Data layer** (`data/`): 20 CSV extracts standing in for source systems — rental/CRM,
  workshop ERP, HR, accounts, and (new in Phase 1) AMC contract management. Natural
  (business) keys throughout — `MachineID`, `CustomerID`, `TechnicianID`, `ContractID`, etc.
- **Warehouse layer** (`sql/01_schema.sql`): star schema with surrogate INT/BIGINT primary
  keys, one fact table per business process, and a conformed `DimDate` for role-playing time
  intelligence. This is where natural-key text columns get resolved into surrogate foreign
  keys (see §3 ETL rules below).
- **Analytics layer** (`sql/02_interview_queries.sql`, `notebooks/reach_analytics.ipynb`):
  35 SQL queries and a Python notebook (utilization, failure-risk classification, demand
  forecasting, segmentation, equipment clustering) that both consume the warehouse layer.
- **Presentation layer** (`docs/powerbi_design_spec.md`): build-ready Power BI specification
  — theme, DAX, page-by-page layout — authored against the warehouse's semantic model.

---

## 2. Surrogate-key strategy

Every dimension and fact table uses a warehouse-generated surrogate key
(`<Entity>Key`, INT for dimensions/most facts, BIGINT for high-volume facts) as its primary
key, alongside the natural business key from the source system (`<Entity>ID`) retained as a
`UNIQUE NOT NULL` column. This is the standard Kimball pattern used throughout the schema
(pre-dating Phase 1) and Phase 1's new tables follow it identically:

| Table | Surrogate key | Natural key |
|---|---|---|
| DimDepot | DepotKey | DepotID (`DEP-001`…) |
| DimBrand | BrandKey | BrandID (`BRD-001`…) |
| DimFailureReason | FailureReasonKey | FailureReasonID (`FR-0001`…) |
| DimAMCContract | ContractKey | ContractID (`AMC-00001`…) |
| FactAMCVisit | AMCVisitKey | VisitID (`AMCV-000001`…) |

---

## 3. ETL / load rules (Phase 1 additions)

The CSV extracts intentionally use natural-key text columns for joins wherever a suitable
existing text column already carries the right meaning — this **avoided any changes to the
existing, unmodified source CSVs** for three of the four new foreign keys:

| New foreign key | Load-time rule |
|---|---|
| `DimEquipment.BrandKey` | Join `DimEquipment.Brand` (text) to `DimBrand.BrandName`. No change needed to `01_equipment_master.csv`. |
| `DimEquipment.DepotKey` | Join `DimEquipment.HomeLocation` (text) to `DimDepot.City`. No change needed to `01_equipment_master.csv`. `DimDepot.City` was deliberately generated as an exact 1:1 match against the 10 existing city values already present in `HomeLocation` (see `data/18_depot_master.csv`) — there are no unmatched cities. |
| `FactMaintenance.FailureReasonKey` | Join `(FailureCategory, RootCause)` (text pair) to `DimFailureReason`. No change needed to `05_maintenance_logs.csv`. All 97 distinct combinations present in the maintenance log are covered by `DimFailureReason` (validated — see §5). |
| `FactRentalSalesOrders.DispatchDepotKey` | **Business rule**: defaults to the dispatched machine's home depot, i.e. `DispatchDepotKey := DimEquipment.DepotKey` for that order's `MachineKey`. This is a simplifying Phase 1 assumption (a machine is dispatched from where it's based) — the audit's fuller vision of "nearest depot to the job site, independent of home base" and inter-depot transfer-before-dispatch logic is explicitly **Phase 3 scope** (inter-warehouse transfer logic) and is documented as a known limitation, not implemented here. |

The one genuinely new **source data addition** is `DimCustomer.CustomerSegmentType`,
appended as an additive column to the existing `data/02_customers.csv` (computed once from
`FactRentalSalesOrders` order-pattern history — see `docs/data_dictionary.md` §4 for the
exact derivation rule). This is additive-only: every pre-existing column and row in
`02_customers.csv` is unchanged, so any tooling reading the file by column name continues to
work unmodified.

---

## 4. Grain summary (all fact tables, including Phase 1)

| Fact table | Grain |
|---|---|
| FactRentalSalesOrders | One row per rental/sale order line |
| FactInvoices | One row per invoice |
| FactMaintenance | One row per maintenance/service event |
| FactServiceCalls | One row per service ticket |
| FactPartsConsumption | One row per part used on a maintenance event |
| FactDailyUtilization | One row per machine per day |
| FactExpenses | One row per expense category per month |
| FactInspections | One row per quarterly inspection |
| FactCustomerFeedback | One row per feedback/complaint event |
| **FactAMCVisit** `[Phase 1]` | One row per AMC contract service visit (scheduled or emergency) |

`DimAMCContract` is technically a dimension by name (descriptive attributes of a contract)
but behaves as a **transaction/event grain table** for one thing: a contract *term*. A
renewed contract is a new row (new `ContractID`), not an update — this preserves full
contract history without SCD Type-2 machinery, matching how the rest of this schema
deliberately stays "star, not snowflake" per the original design notes in `01_schema.sql`.

---

## 5. Validation performed for Phase 1 (see also `IMPLEMENTATION_SUMMARY.md`)

Before shipping, the full Phase 1 schema was loaded end-to-end (dimensions then facts) into
a throwaway database using the exact CSV extracts in this repository, using the same
natural-key join rules described in §3. Results:

- All 22 SQL objects (7 pre-existing dims + 4 new Phase 1 dims + 9 pre-existing facts + 1 new
  Phase 1 fact + 1 new Phase 1 view = 21 tables + 1 view) parsed and created without error.
- **Zero unmatched foreign keys** across every new Phase 1 relationship: `DimEquipment
  .BrandKey`, `DimEquipment.DepotKey`, `FactRentalSalesOrders.DispatchDepotKey`,
  `FactMaintenance.FailureReasonKey`, `DimAMCContract.CustomerKey`/`MachineKey`,
  `FactAMCVisit.ContractKey`/`MachineKey`/`TechnicianKey` — all resolved 100%.
- Row counts for every table matched the source CSV row counts exactly (2,000 orders,
  10,000 maintenance logs, 41 AMC contracts, 200 AMC visits, etc.).
- A live foreign-key constraint-violation test (attempting to insert a `FactAMCVisit` row
  with a non-existent `MachineKey`) was correctly rejected by the database engine,
  confirming the DDL's `REFERENCES` constraints are enforceable, not just documentation.
- `vw_MachineCertificationStatus` and all 5 new interview queries (#31–35) were executed
  against the loaded data and returned sensible results (AMC coverage 35% of fleet, SLA
  compliance 57–68% by contract type, etc.).

---

## 6. What Phase 1 deliberately does *not* change

Per the audit's own roadmap sequencing (Phase 1 is "Data Model Foundations" — the
prerequisite layer, not the reporting layer):

- No new Power BI **pages** are built (Sales & Funnel / Regional Performance are Phase 2).
- No new DAX **measures beyond schema-enabling ones** are added to the existing 7 pages —
  Gross Margin %, AMC Coverage %, Warranty Recovery, Fill Rate, etc. are Phase 2 DAX.
- No damage/insurance tracking, operator-cost modeling, or inter-warehouse transfer logic
  (Phase 3 — Operational Depth).
- No monsoon/seasonality-aware forecasting, anomaly detection, or price-elasticity modeling
  (Phase 4 — Predictive & Optimization Layer).
- `DimEquipment.Availability` (flagged by the audit as redundant with `CurrentStatus`) is
  left untouched — resolving it is a Phase 2+ cleanup, not a Phase 1 foundation item.

See `IMPLEMENTATION_SUMMARY.md` for the full "what remains for Phase 2" list.
