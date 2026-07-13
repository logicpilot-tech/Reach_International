# Entity-Relationship Diagram
### Reach International (India) — Analytics Data Warehouse (post–Phase 1)

This is the star schema defined in `sql/01_schema.sql`, rendered as a Mermaid ER diagram.
Tables/columns added in Phase 1 are annotated `[Phase 1]` in the notes below the diagram.
Any Markdown renderer with Mermaid support (GitHub, Obsidian, VS Code + Mermaid extension,
mermaid.live) will render this directly.

```mermaid
erDiagram
    DimDate ||--o{ FactRentalSalesOrders : "role-plays 6 dates"
    DimDate ||--o{ FactMaintenance : "ReportedDateKey"
    DimDate ||--o{ FactInvoices : "InvoiceDateKey"
    DimDate ||--o{ FactPartsConsumption : "ConsumptionDateKey"
    DimDate ||--o{ FactDailyUtilization : "DateKey"
    DimDate ||--o{ FactExpenses : "MonthDateKey"
    DimDate ||--o{ FactInspections : "InspectionDateKey"
    DimDate ||--o{ FactCustomerFeedback : "FeedbackDateKey"
    DimDate ||--o{ DimAMCContract : "Start/EndDateKey"
    DimDate ||--o{ FactAMCVisit : "Scheduled/VisitDateKey"

    DimEquipment ||--o{ FactRentalSalesOrders : "MachineKey"
    DimEquipment ||--o{ FactMaintenance : "MachineKey"
    DimEquipment ||--o{ FactServiceCalls : "MachineKey"
    DimEquipment ||--o{ FactPartsConsumption : "MachineKey"
    DimEquipment ||--o{ FactDailyUtilization : "MachineKey"
    DimEquipment ||--o{ FactInspections : "MachineKey"
    DimEquipment ||--o{ DimAMCContract : "MachineKey"
    DimEquipment ||--o{ FactAMCVisit : "MachineKey"

    DimCustomer ||--o{ FactRentalSalesOrders : "CustomerKey"
    DimCustomer ||--o{ FactInvoices : "CustomerKey"
    DimCustomer ||--o{ FactCustomerFeedback : "CustomerKey"
    DimCustomer ||--o{ DimAMCContract : "CustomerKey"

    DimTechnician ||--o{ FactMaintenance : "TechnicianKey"
    DimTechnician ||--o{ FactServiceCalls : "TechnicianKey"
    DimTechnician ||--o{ FactInspections : "InspectorKey"
    DimTechnician ||--o{ FactAMCVisit : "TechnicianKey"

    DimPartCategory ||--o{ DimPart : "PartCategoryKey"
    DimPart ||--o{ FactPartsConsumption : "PartKey"

    FactRentalSalesOrders ||--|| FactInvoices : "OrderKey"
    FactMaintenance ||--o{ FactPartsConsumption : "MaintenanceKey"
    FactMaintenance ||--|| FactServiceCalls : "MaintenanceKey"

    DimBrand ||--o{ DimEquipment : "BrandKey [Phase 1]"
    DimDepot ||--o{ DimEquipment : "DepotKey [Phase 1]"
    DimDepot ||--o{ FactRentalSalesOrders : "DispatchDepotKey [Phase 1]"
    DimFailureReason ||--o{ FactMaintenance : "FailureReasonKey [Phase 1]"
    DimAMCContract ||--o{ FactAMCVisit : "ContractKey [Phase 1]"

    DimDate {
        int DateKey PK
        date FullDate
        string FYQuarter
        string FYYear
    }
    DimEquipment {
        int MachineKey PK
        string MachineID
        string MachineType
        string Brand
        string HomeLocation
        string CurrentStatus
        int BrandKey FK "Phase 1"
        int DepotKey FK "Phase 1"
    }
    DimCustomer {
        int CustomerKey PK
        string CustomerID
        string CustomerName
        string Industry
        string CustomerTier
        string CustomerSegmentType "Phase 1"
    }
    DimTechnician {
        int TechnicianKey PK
        string TechnicianID
        string SkillLevel
    }
    DimPartCategory {
        int PartCategoryKey PK
        string Category
    }
    DimPart {
        int PartKey PK
        string PartID
        int PartCategoryKey FK
    }
    DimWarehouse {
        int WarehouseKey PK
        string WarehouseName
    }
    DimDepot {
        int DepotKey PK
        string DepotID
        string City
        string Region
    }
    DimBrand {
        int BrandKey PK
        string BrandID
        string BrandName
        string IsAuthorizedDealer
    }
    DimFailureReason {
        int FailureReasonKey PK
        string FailureCategory
        string RootCause
        string IsBreakdownRelated
    }
    DimAMCContract {
        int ContractKey PK
        string ContractID
        int CustomerKey FK
        int MachineKey FK
        string ContractType
        string ContractStatus
    }
    FactRentalSalesOrders {
        bigint OrderKey PK
        string OrderID
        int CustomerKey FK
        int MachineKey FK
        int DispatchDepotKey FK "Phase 1"
        decimal Revenue_INR
    }
    FactInvoices {
        bigint InvoiceKey PK
        bigint OrderKey FK
        int CustomerKey FK
    }
    FactMaintenance {
        bigint MaintenanceKey PK
        int MachineKey FK
        int TechnicianKey FK
        int FailureReasonKey FK "Phase 1"
        string FailureCategory
        string RootCause
    }
    FactServiceCalls {
        bigint ServiceCallKey PK
        int MachineKey FK
        bigint MaintenanceKey FK
    }
    FactPartsConsumption {
        bigint ConsumptionKey PK
        bigint MaintenanceKey FK
        int PartKey FK
    }
    FactDailyUtilization {
        bigint UtilizationKey PK
        int MachineKey FK
    }
    FactExpenses {
        bigint ExpenseKey PK
    }
    FactInspections {
        bigint InspectionKey PK
        int MachineKey FK
        string CertifiedFitForRental
    }
    FactCustomerFeedback {
        bigint FeedbackKey PK
        bigint OrderKey FK
    }
    FactAMCVisit {
        bigint AMCVisitKey PK
        bigint ContractKey FK "Phase 1"
        int MachineKey FK "Phase 1"
        int TechnicianKey FK "Phase 1"
        string VisitStatus "Phase 1"
        string SLABreached "Phase 1"
    }
```

---

## Reading the diagram

- **Solid tables carried over unchanged**: `DimDate`, `DimTechnician`, `DimPartCategory`,
  `DimPart`, `DimWarehouse`, `FactInvoices`, `FactServiceCalls`, `FactPartsConsumption`,
  `FactDailyUtilization`, `FactExpenses`, `FactInspections`, `FactCustomerFeedback`.
- **Tables with new Phase 1 columns**: `DimEquipment` (+`BrandKey`, +`DepotKey`),
  `DimCustomer` (+`CustomerSegmentType`), `FactRentalSalesOrders` (+`DispatchDepotKey`),
  `FactMaintenance` (+`FailureReasonKey`).
- **New Phase 1 tables**: `DimDepot`, `DimBrand`, `DimFailureReason`, `DimAMCContract`,
  `FactAMCVisit`.
- **New Phase 1 view** (not a table, not shown as an ER node): `vw_MachineCertificationStatus`
  — a derived join of `DimEquipment` to the latest `FactInspections` row per machine. See
  `docs/data_dictionary.md` §3 for its columns.

## Cardinality notes

- `DimAMCContract` is 1-to-many with `FactAMCVisit` (one contract has many visits over its
  term) but many-to-1 with both `DimCustomer` and `DimEquipment` (a contract belongs to
  exactly one customer and covers exactly one machine in the Phase 1 design — see
  `docs/data_dictionary.md` for the documented assumption and its renewal-history handling).
- `DimDepot` is 1-to-many with `DimEquipment` (a depot is home to many machines) and
  separately 1-to-many with `FactRentalSalesOrders` via `DispatchDepotKey` (a depot
  dispatches many orders).
- `DimBrand` is 1-to-many with `DimEquipment` (a brand covers many machines; not every
  brand currently has fleet units — see `DimBrand`'s `Hyundai MHE` reference row, documented
  in `docs/data_dictionary.md`).
- `DimFailureReason` is 1-to-many with `FactMaintenance`, replacing what used to be two
  independent free-text columns with a single governed join key.
