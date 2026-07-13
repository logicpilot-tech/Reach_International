# Power BI Dashboard — Build Specification
### Reach International (India) — Fleet & Service Analytics

This is a build-ready spec for Power BI Desktop against the star schema in `sql/01_schema.sql`.
A `.pbix` can't be authored outside Power BI itself, so this document gives you everything
needed to build it directly: theme JSON, page layout, visuals, DAX measures, and navigation.

> **Phase 1 note**: this spec still ships the original **7 pages**, unchanged in layout. Phase 1
> only extends the *underlying model* — `DimAMCContract`, `FactAMCVisit`, `DimDepot`, `DimBrand`,
> `DimFailureReason`, `DimCustomer[CustomerSegmentType]`, and `vw_MachineCertificationStatus` are
> now available to the model — plus one schema-enabling DAX measure per new object below, so a
> report author can start referencing them immediately. The dedicated KPI cards, new visuals, and
> the two new pages (**Page 8 — Sales & Funnel**, **Page 9 — Regional Performance**) that fully
> exploit this data are **Phase 2** scope per the audit roadmap (`Reach_International_Analytics_Consulting_Audit.md`
> §6) and are intentionally **not** added in this pass.

---

## Theme

**Palette — Industrial Dark**
| Role | Hex |
|---|---|
| Background | `#12161C` |
| Surface / card | `#1B212B` |
| Primary accent (Reach Orange) | `#FF7A00` |
| Secondary accent (Steel Blue) | `#3E8EDE` |
| Neutral / grid | `#5B6472` |
| Text primary | `#F2F4F7` |
| Text secondary | `#9AA4B2` |
| Positive | `#3DBE6C` |
| Warning | `#F2B705` |
| Critical | `#E4483E` |

Save as `theme/reach_dark.json` and apply via **View → Themes → Browse for themes**:
```json
{
  "name": "Reach Industrial Dark",
  "dataColors": ["#FF7A00","#3E8EDE","#3DBE6C","#F2B705","#E4483E","#9AA4B2","#C46A1F","#6FA8DC"],
  "background": "#12161C",
  "foreground": "#F2F4F7",
  "tableAccent": "#FF7A00",
  "visualStyles": { "*": { "*": { "*": [{ "background": { "solid": { "color": "#1B212B" } } }] } } }
}
```
**Typography:** Segoe UI (default) — Title 16pt semibold, KPI card value 28pt bold, body 10pt.
**Icons:** use a single consistent icon set (Fluent UI / Flaticon "industrial" pack) — forklift,
wrench, box, calendar, warning-triangle — recolored to the theme's orange/blue.

**Navigation:** left-hand vertical nav bar (bookmark buttons), 7 icons, current page highlighted
in orange. Build with Bookmarks + a button per page + "Selection pane" to sync visibility.

---

## Global model additions (DAX)

```dax
Total Revenue = SUM(FactRentalSalesOrders[Revenue_INR])

Rental Revenue = CALCULATE([Total Revenue], FactRentalSalesOrders[OrderType]="Rental")
Sales Revenue  = CALCULATE([Total Revenue], FactRentalSalesOrders[OrderType]="Sale")

Fleet Utilization % =
DIVIDE(
    AVERAGE(FactDailyUtilization[UtilizationRate]),
    1
) * 100

Machine Availability % =
DIVIDE(
    CALCULATE(DISTINCTCOUNT(DimEquipment[MachineKey]), DimEquipment[CurrentStatus] IN {"Available","In Yard (Idle)"}),
    DISTINCTCOUNT(DimEquipment[MachineKey])
) * 100

Downtime Hours = SUM(FactMaintenance[DowntimeHours])

Open Service Requests =
CALCULATE(
    COUNTROWS(FactServiceCalls),
    FactMaintenance[CompletedDateTime] = BLANK()
)

MTBF (Hours) =
AVERAGEX(
    FactMaintenance,
    DATEDIFF(FactMaintenance[PrevBreakdownDateTime], FactMaintenance[ReportedDateTime], HOUR)
)   -- PrevBreakdownDateTime computed via a calculated column using EARLIER/window logic, or precomputed in SQL (see query #5)

MTTR (Hours) = AVERAGE(FactMaintenance[RepairTimeHours])

First Time Fix % =
DIVIDE(
    CALCULATE(COUNTROWS(FactMaintenance), FactMaintenance[FirstTimeFix]="Yes"),
    COUNTROWS(FactMaintenance)
) * 100

Inventory Value = SUMX(DimPart, DimPart[CurrentStock] * DimPart[UnitCost_INR])

Stock Turnover Ratio =
DIVIDE([Total Parts Consumption Value], [Inventory Value])
```

**Phase 1 model relationships to add** (Model view, in addition to the existing ones):
`DimBrand[BrandKey] → DimEquipment[BrandKey]` (1:*), `DimDepot[DepotKey] → DimEquipment[DepotKey]`
(1:*), `DimDepot[DepotKey] → FactRentalSalesOrders[DispatchDepotKey]` (1:*, inactive if a second
active relationship to `DimDepot` is undesired — activate per report need with `USERELATIONSHIP`),
`DimFailureReason[FailureReasonKey] → FactMaintenance[FailureReasonKey]` (1:*),
`DimAMCContract[ContractKey] → FactAMCVisit[ContractKey]` (1:*), `DimCustomer[CustomerKey] →
DimAMCContract[CustomerKey]` (1:*), `DimEquipment[MachineKey] → DimAMCContract[MachineKey]` (1:*).

```dax
-- Phase 1 schema-enabling measures (one per new object, so the new tables are queryable
-- immediately; the fuller KPI/DAX buildout per new object is Phase 2 — see roadmap):

AMC Coverage % =
DIVIDE(
    DISTINCTCOUNT(DimAMCContract[MachineKey]),
    DISTINCTCOUNT(DimEquipment[MachineKey])
) * 100

AMC SLA Compliance % =
DIVIDE(
    CALCULATE(COUNTROWS(FactAMCVisit), FactAMCVisit[SLABreached] = "No"),
    CALCULATE(COUNTROWS(FactAMCVisit), FactAMCVisit[VisitStatus] = "Completed")
) * 100

Machines Not Certified for Dispatch =
CALCULATE(
    DISTINCTCOUNT(vw_MachineCertificationStatus[MachineKey]),
    vw_MachineCertificationStatus[IsCertifiedForDispatch] = "No"
)   -- import vw_MachineCertificationStatus as a Power Query view/table; see sql/01_schema.sql

Authorized Dealer Fleet % =
DIVIDE(
    CALCULATE(DISTINCTCOUNT(DimEquipment[MachineKey]), DimBrand[IsAuthorizedDealer] = "Yes"),
    DISTINCTCOUNT(DimEquipment[MachineKey])
) * 100
```

---

## Page 1 — Executive Dashboard

**Layout:** top KPI card strip (8 cards) → left: monthly revenue trend + rental vs sales
donut → right: map of active sites + top 10 customers table.

| Zone | Visual | Fields |
|---|---|---|
| KPI strip | Card ×8 | Total Revenue, Rental Revenue, Sales Revenue, Fleet Utilization %, Machine Availability %, Downtime Hours, Open Service Requests, Inventory Value |
| Below KPI strip | Card ×2 | Today's Dispatch (count), Today's Returns (count) — filtered to `TODAY()` |
| Left-mid | Line chart | Monthly Revenue Trend (`DimDate[MonthYear]` on axis, `[Total Revenue]`) |
| Left-mid | Area chart | Machine Utilization Trend (daily, 7-day rolling avg) |
| Right-mid | Donut | Rental vs Sales revenue split |
| Right-mid | Bar chart | Revenue by Equipment Type (horizontal bar, sorted desc) |
| Bottom-left | Table | Top 10 Customers by Revenue (with sparkline) |
| Bottom-right | Map (Azure Map / Shape Map) | Active site locations, bubble size = active machines on site |

**Slicers (top bar, applies to whole page):** Date range, Region/City, Machine Type.

---

## Page 2 — Fleet Analytics

| Zone | Visual | Fields |
|---|---|---|
| KPI strip | Cards | Fleet Utilization %, Machine Availability %, Avg Machine Age, # Idle Machines |
| Main | Matrix | Machine ID × Utilization % × Status, conditional formatting (red <35%, green 35–85%, orange >85%) |
| Side | Bar | Over-utilized vs Under-utilized machine count by type |
| Side | Gauge | Fleet-wide Machine Health Score (avg of `OverallHealthScore`) |
| Bottom | Table + icon | Upcoming Service Due (next 14 days), sorted by due date |
| Drill-through | Machine detail page | Single-machine utilization history, maintenance history, inspection history |

---

## Page 3 — Maintenance Intelligence

| Zone | Visual | Fields |
|---|---|---|
| KPI strip | Cards | MTBF, MTTR, Open Service Requests, First-Time-Fix %, Total Downtime Hours |
| Main | Bar (sorted) | Machine-wise Failure Count (top 15) |
| Main | Bar | Breakdown Cost by Root Cause |
| Side | Table | Technician Performance (jobs, avg repair time, FTF%) with `RANK` conditional icons |
| Side | Column + line combo | Downtime Trend (monthly), overlaid with Maintenance Cost |
| Bottom | Calendar heat map (HTML/custom visual or matrix-as-calendar) | Scheduled maintenance density |
| Bottom-right | Card + bar | Predictive Maintenance Score — pulls `FailureRiskScore` from `model_outputs/failure_risk_scores.csv` |

---

## Page 4 — Inventory Dashboard

| Zone | Visual | Fields |
|---|---|---|
| KPI strip | Cards | Inventory Value, # Below Reorder Level, Stock Turnover Ratio, Dead Stock Value |
| Main | Table w/ conditional format | Current Stock vs Reorder Level vs Safety Stock, red flag if below reorder |
| Side | Scatter (ABC/XYZ) | X = consumption value, Y = consumption variability, quadrant = ABC/XYZ class |
| Side | Bar | Fast-moving vs slow-moving parts (top 10 each) |
| Bottom | Bar | Warehouse Performance — inventory value & stockout count by warehouse |

---

## Page 5 — Rental Operations Dashboard

| Zone | Visual | Fields |
|---|---|---|
| KPI strip | Cards | Active Orders, Pending Dispatch, Machines on Rent, Overdue Returns |
| Main | Bar | Revenue by Customer (top 20) |
| Main | Column | Repeat Customers vs New Customers, by month |
| Side | Bar | Top Industries by Order Count |
| Bottom | Calendar / Gantt-style visual | Rental Calendar — machine × date bars showing on-rent windows |
| Bottom | Histogram | Rental Duration distribution |

---

## Page 6 — Technician Dashboard

| Zone | Visual | Fields |
|---|---|---|
| KPI strip | Cards | Jobs Assigned, Jobs Completed, Avg Repair Time, First-Time-Fix % |
| Main | Table | Technician Ranking (Efficiency Score = weighted FTF% + speed + volume) |
| Side | Bar | Pending Jobs by Technician |
| Side | Scatter | Travel Time vs Repair Time (identify technicians losing time to travel) |

---

## Page 7 — Forecasting Dashboard

Pulls directly from the notebook's exported CSVs in `data/model_outputs/`.

| Zone | Visual | Source |
|---|---|---|
| Line + forecast band | Next-month rental order forecast | `rental_demand_forecast.csv` |
| Line + forecast band | Revenue forecast | `combined_forecast.csv` |
| Bar | Spare parts demand forecast | `combined_forecast.csv` |
| Bar | Technician workload forecast | `combined_forecast.csv` |
| Table w/ risk color | Machine failure risk ranking | `failure_risk_scores.csv` |
| Scatter | Customer segments (revenue vs order frequency, colored by segment) | `customer_segments.csv` |

---

## Drill-through pages

1. **Machine Detail** (from Fleet Analytics / Maintenance Intelligence) — filters on `MachineID`: utilization history, full maintenance log, parts consumed, inspection history, lifetime profitability.
2. **Customer Detail** (from Executive / Rental Operations) — filters on `CustomerID`: order history, invoices, feedback/complaints, rental calendar.
3. **Technician Detail** (from Technician Dashboard) — filters on `TechnicianID`: job history, FTF trend, skill, workload calendar.

## Slicers used across the report (synced via "Sync slicers" pane)
Date range · Region/City · Machine Type · Customer Tier · Order Status
