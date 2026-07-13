# Data Dictionary
### Reach International (India) — Analytics Data Warehouse

This document is the single reference for every table/column in the star schema
(`sql/01_schema.sql`) and every column in the source CSV extracts (`data/`). Columns added
or tables added in **Phase 1** (AMC contracts, depots, brands, standardized failure reason,
customer segment, dispatch-certification view) are marked **`[Phase 1]`**. Everything else
is unchanged from the pre-Phase-1 baseline.

---

## 1. Dimension Tables (SQL Warehouse)

### DimDate
Conformed date dimension shared (role-playing) by every fact table.

| Column | Type | Description |
|---|---|---|
| DateKey | INT (PK) | `YYYYMMDD` surrogate key |
| FullDate | DATE | Calendar date |
| Day / Month / Quarter / Year | SMALLINT | Standard calendar parts |
| MonthName | VARCHAR(10) | e.g. "Jul" |
| FYQuarter | VARCHAR(7) | Indian financial-year quarter (Apr–Mar FY) |
| FYYear | VARCHAR(9) | e.g. "FY25-26" |
| DayOfWeek | VARCHAR(10) | Day name |
| IsWeekend | BOOLEAN | Sat/Sun flag |

### DimEquipment
One row per machine in the fleet. **`[Phase 1]`**: `BrandKey`, `DepotKey` added.

| Column | Type | Description |
|---|---|---|
| MachineKey | INT (PK) | Surrogate key |
| MachineID | VARCHAR(10) | Natural/business key, e.g. `EQ-0001` |
| MachineType | VARCHAR(30) | Boom Lift / Scissor Lift / Forklift / Reach Truck / Stacker / Material Handler |
| Brand | VARCHAR(30) | Manufacturer brand text (unchanged; kept for backward compatibility) |
| Model | VARCHAR(30) | Model code |
| Capacity / CapacityUnit | DECIMAL / VARCHAR | Rated capacity and its unit (ton, m, kg) |
| FuelType | VARCHAR(20) | Diesel / Electric / Hybrid |
| PurchaseCost_INR | DECIMAL(14,2) | Acquisition cost |
| PurchaseDate | DATE | Acquisition date |
| HomeLocation | VARCHAR(50) | City the machine is based out of (unchanged; joins to `DimDepot.City`) |
| CurrentStatus | VARCHAR(30) | Snapshot status (On Rent / Available / Under Maintenance / In Yard (Idle) / Out of Service) |
| Availability | VARCHAR(5) | Yes/No — legacy field, redundant with `CurrentStatus` (flagged in the audit as a "pick one source of truth" item; retained unmodified in Phase 1, resolution deferred to Phase 2) |
| **BrandKey** `[Phase 1]` | INT (FK → DimBrand) | Resolved at ETL time by joining `Brand` (text) to `DimBrand.BrandName` |
| **DepotKey** `[Phase 1]` | INT (FK → DimDepot) | Resolved at ETL time by joining `HomeLocation` (text) to `DimDepot.City` |

### DimCustomer
One row per customer. **`[Phase 1]`**: `CustomerSegmentType` added.

| Column | Type | Description |
|---|---|---|
| CustomerKey | INT (PK) | Surrogate key |
| CustomerID | VARCHAR(12) | Natural key, e.g. `CUST-00001` |
| CustomerName | VARCHAR(100) | Company name |
| Industry | VARCHAR(40) | Construction, Manufacturing, E-commerce Fulfilment, etc. |
| City / State | VARCHAR(30) | Location |
| Latitude / Longitude | DECIMAL(9,6) | Geocoordinates for map visuals |
| ContactPerson | VARCHAR(60) | Primary contact name |
| OnboardedDate | DATE | First relationship date |
| CustomerTier | VARCHAR(10) | Platinum / Gold / Silver / Bronze |
| GSTIN | VARCHAR(20) | Indian tax registration number |
| **CustomerSegmentType** `[Phase 1]` | VARCHAR(20) | `Project-Based` / `Standing-Rental` / `One-Time` — derived from order pattern (see §4 Derivation Rules below) |

### DimTechnician
One row per technician. Unchanged in Phase 1.

| Column | Type | Description |
|---|---|---|
| TechnicianKey | INT (PK) | Surrogate key |
| TechnicianID | VARCHAR(10) | Natural key, e.g. `TECH-001` |
| TechnicianName | VARCHAR(60) | Name |
| PrimarySkill | VARCHAR(30) | Hydraulics / Electrical / Engine / General |
| ExperienceYears | DECIMAL(4,1) | Years of experience |
| BaseLocation | VARCHAR(30) | City base |
| SkillLevel | VARCHAR(10) | Junior / Senior / Lead |
| Status | VARCHAR(15) | Active / Inactive |

### DimPartCategory / DimPart / DimWarehouse
Unchanged in Phase 1 — see prior documentation embedded in `sql/01_schema.sql` comments.
`DimPartCategory`: `PartCategoryKey`, `Category`. `DimPart`: `PartKey`, `PartID`, `PartName`,
`PartCategoryKey` (FK), `UnitCost_INR`, `ReorderLevel`, `SafetyStock`, `Warehouse`,
`LeadTimeDays`. `DimWarehouse`: `WarehouseKey`, `WarehouseName`, `City`.

### DimDepot `[Phase 1 — new table]`
Reach's multi-city depot/branch footprint. Source: `data/18_depot_master.csv`.

| Column | Type | Description |
|---|---|---|
| DepotKey | INT (PK) | Surrogate key |
| DepotID | VARCHAR(10) | Natural key, e.g. `DEP-001` |
| DepotName | VARCHAR(60) | Display name |
| City | VARCHAR(30) | One row per city Reach currently operates in (matches `DimEquipment.HomeLocation` exactly) |
| Region | VARCHAR(20) | North / West / South — Reach's current operating footprint |
| IsHeadquarters | VARCHAR(5) | Yes for Delhi NCR, No otherwise |

### DimBrand `[Phase 1 — new table]`
OEM/dealer-relationship master. Source: `data/19_brand_master.csv`.

| Column | Type | Description |
|---|---|---|
| BrandKey | INT (PK) | Surrogate key |
| BrandID | VARCHAR(10) | Natural key, e.g. `BRD-001` |
| BrandName | VARCHAR(30) | Manufacturer brand name |
| IsAuthorizedDealer | VARCHAR(5) | Yes for JCB and Hyundai MHE (Reach's confirmed OEM dealer relationships per the audit's business grounding); No for all other brands currently in the fleet |
| WarrantyTermsMonths | INT | Manufacturer warranty term |
| OEMPartsLeadTimeDays | INT | Typical OEM spare-parts lead time |
| DealerMarginPct | DECIMAL(5,2) | Illustrative dealer margin % on new-machine sales |

> **Known limitation**: `Hyundai MHE` is included in `DimBrand` as a reference row (`IsAuthorizedDealer = Yes`) even though no Hyundai-branded machines exist in the current `DimEquipment` fleet snapshot — the dealer relationship is real (per the audit's independent research) but not yet reflected in fleet composition. See `IMPLEMENTATION_SUMMARY.md`.

### DimFailureReason `[Phase 1 — new table]`
Standardized, controlled-vocabulary replacement for the free-text `FailureCategory` /
`RootCause` pair. Source: `data/20_failure_reason_master.csv`.

| Column | Type | Description |
|---|---|---|
| FailureReasonKey | INT (PK) | Surrogate key |
| FailureReasonID | VARCHAR(10) | Natural key, e.g. `FR-0001` |
| FailureCategory | VARCHAR(40) | e.g. "Engine Overheating", "Hydraulic Leak" |
| RootCause | VARCHAR(40) | e.g. "Ageing Component", "Operator Error" |
| IsBreakdownRelated | VARCHAR(5) | No only for the `N/A - Scheduled` / `Scheduled Maintenance` combination (preventive events); Yes for every genuine breakdown/failure combination |

`(FailureCategory, RootCause)` is unique — this is the governed vocabulary that
`FactMaintenance.FailureReasonKey` resolves against.

### DimAMCContract `[Phase 1 — new table]`
AMC (Annual Maintenance Contract) as a first-class commercial object. Source:
`data/16_amc_contracts.csv`.

| Column | Type | Description |
|---|---|---|
| ContractKey | BIGINT (PK) | Surrogate key |
| ContractID | VARCHAR(12) | Natural key, e.g. `AMC-00001` |
| CustomerKey | INT (FK → DimCustomer) | Contract holder |
| MachineKey | INT (FK → DimEquipment) | Machine covered by the contract |
| ContractType | VARCHAR(20) | `Comprehensive` (parts + labour) / `Labour-only` / `Parts-only` |
| StartDateKey / EndDateKey | INT (FK → DimDate) | Contract term |
| AnnualValue_INR | DECIMAL(12,2) | Annual contract value |
| VisitsIncluded | INT | Number of scheduled visits included in the term |
| SLAResponseHours | DECIMAL(5,2) | Committed maximum response time |
| ContractStatus | VARCHAR(15) | `Active` / `Expired` / `Renewed` / `Cancelled` |

**Design assumption**: one contract row = one (Customer, Machine) pair for one term. A
renewed contract is a *new row* with a new `ContractID` (full history preserved, not
overwritten) — this supports a renewal-pipeline query (`sql/02_interview_queries.sql` #32)
without needing SCD Type-2 machinery in Phase 1.

---

## 2. Fact Tables (SQL Warehouse)

### FactRentalSalesOrders
Grain: one row per order line. **`[Phase 1]`**: `DispatchDepotKey` added.

| Column | Type | Description |
|---|---|---|
| OrderKey | BIGINT (PK) | Surrogate key |
| OrderID | VARCHAR(10) | Natural key |
| OrderType | VARCHAR(10) | Rental / Sale |
| CustomerKey | INT (FK) | — |
| MachineKey | INT (FK) | — |
| LeadDateKey / QuotationDateKey / OrderDateKey / DispatchDateKey / ExpectedReturnDateKey / ActualReturnDateKey | INT (FK → DimDate) | Role-playing date dimension |
| SiteCity | VARCHAR(30) | Job-site city |
| RentalDurationDays | INT | Planned rental length |
| OrderStatus | VARCHAR(15) | Active / Closed |
| Revenue_INR | DECIMAL(14,2) | Blended order revenue |
| SalesRep | VARCHAR(60) | Assigned sales rep |
| **DispatchDepotKey** `[Phase 1]` | INT (FK → DimDepot) | Depot the machine was dispatched from. ETL rule: defaults to the dispatched machine's `DimEquipment.DepotKey` (its home depot) — see `docs/architecture.md` for the rule and its Phase-2 extension path (true nearest-depot / cross-depot transfer logic) |

### FactMaintenance
Grain: one row per maintenance/service event. **`[Phase 1]`**: `FailureReasonKey` added.

All pre-existing columns (`MaintenanceKey`, `MaintenanceLogID`, `MachineKey`,
`TechnicianKey`, `MaintenanceType`, `ReportedDateKey`, `ReportedDateTime`,
`CompletedDateTime`, `ResponseTimeHours`, `RepairTimeHours`, `DowntimeHours`,
`FailureCategory`, `RootCause`, `FirstTimeFix`, `MaintenanceCost_INR`, `IsBreakdown`)
are unchanged.

| New column | Type | Description |
|---|---|---|
| **FailureReasonKey** `[Phase 1]` | INT (FK → DimFailureReason) | Resolved at ETL time by joining `(FailureCategory, RootCause)` to `DimFailureReason`. `FailureCategory`/`RootCause` text columns are retained unchanged for backward compatibility. |

### FactAMCVisit `[Phase 1 — new table]`
Grain: one row per AMC contract service visit. Source: `data/17_amc_visits.csv`.

| Column | Type | Description |
|---|---|---|
| AMCVisitKey | BIGINT (PK) | Surrogate key |
| VisitID | VARCHAR(12) | Natural key, e.g. `AMCV-000001` |
| ContractKey | BIGINT (FK → DimAMCContract) | — |
| MachineKey | INT (FK → DimEquipment) | — |
| TechnicianKey | INT (FK → DimTechnician) | Assigned technician |
| VisitType | VARCHAR(15) | `Scheduled` / `Emergency` |
| ScheduledDateKey | INT (FK → DimDate) | Planned visit date |
| VisitDateKey | INT (FK → DimDate) | Actual visit date; NULL when `VisitStatus = 'Missed'` |
| ResponseTimeHours | DECIMAL(6,2) | Hours from schedule/request to attendance; NULL when Missed |
| VisitStatus | VARCHAR(15) | `Completed` / `Missed` |
| SLABreached | VARCHAR(5) | `Yes` if `ResponseTimeHours` exceeded the contract's `SLAResponseHours`, else `No`; `N/A` when Missed |

### Other fact tables (FactInvoices, FactServiceCalls, FactPartsConsumption,
FactDailyUtilization, FactExpenses, FactInspections, FactCustomerFeedback)
Unchanged in Phase 1 — column definitions unchanged from the pre-Phase-1 baseline.

---

## 3. Views

### vw_MachineCertificationStatus `[Phase 1 — new view]`
One row per machine, joined to its **most recent** inspection. Delivers the
`IsCertifiedForDispatch` compliance flag described in the audit (§2, row 5).

| Column | Description |
|---|---|
| MachineKey / MachineID / MachineType / CurrentStatus | From `DimEquipment` |
| LastInspectionDateKey | Date of the machine's most recent inspection |
| LastHealthScore | `OverallHealthScore` from that inspection |
| LastConditionRating | `ConditionRating` from that inspection |
| LastCertifiedFitForRental | Raw `CertifiedFitForRental` value from that inspection |
| **IsCertifiedForDispatch** | `Yes` if the latest inspection has `CertifiedFitForRental = 'Yes'`; `No` if the latest inspection failed **or the machine has never been inspected** |

> **Known limitation**: the existing `15_machine_inspection_reports.csv` synthetic data
> (unchanged in Phase 1 — outside this phase's scope) contains no `CertifiedFitForRental =
> 'No'` rows, so `IsCertifiedForDispatch` currently evaluates to `Yes` for all 100 machines.
> The view logic is correct and will surface non-compliant machines the moment the source
> data (or a future refresh) contains a failed inspection. See `IMPLEMENTATION_SUMMARY.md`.

---

## 4. Derivation Rules (Phase 1 computed attributes)

### CustomerSegmentType
Computed once per customer from `FactRentalSalesOrders` order-pattern history:

```
OrderCount               = COUNT(orders) for the customer
RentalOrderCount         = COUNT(orders WHERE OrderType = 'Rental')
AvgRentalDurationDays    = AVG(RentalDurationDays) across the customer's rental orders

IF OrderCount <= 1                                        -> 'One-Time'
ELSE IF RentalOrderCount >= 3 AND AvgRentalDurationDays >= 45 -> 'Standing-Rental'
ELSE                                                       -> 'Project-Based'
```

Resulting distribution in the current synthetic dataset: **Project-Based 62.8%
(314 customers)**, **Standing-Rental 26.2% (131 customers)**, **One-Time 11.0%
(55 customers)** — matching the audit's expectation of a bimodal project/standing mix
with project-based work as the larger segment for an AWP/MHE rental business.

### IsCertifiedForDispatch
See `vw_MachineCertificationStatus` above — computed at query time (not materialized),
joining each machine to its most recent `FactInspections` row by `InspectionDateKey`.

### BrandKey / DepotKey / FailureReasonKey resolution
All three are resolved at ETL/load time via a natural-key lookup join (no changes to the
pre-existing source CSVs' natural-key text columns were required):

| New FK | Resolved from | Master table |
|---|---|---|
| `DimEquipment.BrandKey` | `DimEquipment.Brand` (text) | `DimBrand.BrandName` |
| `DimEquipment.DepotKey` | `DimEquipment.HomeLocation` (text) | `DimDepot.City` |
| `FactRentalSalesOrders.DispatchDepotKey` | dispatched machine's `DepotKey` | `DimDepot` (via `DimEquipment`) |
| `FactMaintenance.FailureReasonKey` | `(FailureCategory, RootCause)` (text) | `DimFailureReason` |

---

## 5. Source CSV Files (`data/`)

Files 01–15 are unchanged column-for-column except `02_customers.csv`, which gained
`CustomerSegmentType` as an additive last column. Files 16–20 are new in Phase 1.

| File | Grain | New in Phase 1? |
|---|---|---|
| `01_equipment_master.csv` | 1 row / machine | No |
| `02_customers.csv` | 1 row / customer | Column added: `CustomerSegmentType` |
| `03_technicians.csv` | 1 row / technician | No |
| `04_rental_sales_orders.csv` | 1 row / order | No |
| `05_maintenance_logs.csv` | 1 row / service event | No |
| `06_parts_consumption.csv` | 1 row / part used on a job | No |
| `07_inventory_parts_master.csv` | 1 row / SKU | No |
| `08_breakdown_history.csv` | breakdown subset of maintenance | No |
| `09_service_calls.csv` | 1 row / service ticket | No |
| `10_invoices_revenue.csv` | 1 row / invoice | No |
| `11_expenses.csv` | 1 row / category / month | No |
| `12_daily_machine_utilization.csv` | 1 row / machine / day | No |
| `13_monthly_revenue_summary.csv` | rollup by month/type | No |
| `14_customer_feedback_complaints.csv` | 1 row / feedback event | No |
| `15_machine_inspection_reports.csv` | 1 row / quarterly inspection | No |
| `16_amc_contracts.csv` | 1 row / AMC contract term | **Yes** |
| `17_amc_visits.csv` | 1 row / AMC service visit | **Yes** |
| `18_depot_master.csv` | 1 row / depot | **Yes** |
| `19_brand_master.csv` | 1 row / brand | **Yes** |
| `20_failure_reason_master.csv` | 1 row / (FailureCategory, RootCause) combo | **Yes** |

Column-level detail for files 16–20 matches the corresponding `Dim`/`Fact` table sections
above 1:1 (the CSV uses natural keys/dates as text; the SQL table adds surrogate keys and
resolves `DateKey` FKs at load time).
