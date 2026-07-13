/* ============================================================================
   REACH INTERNATIONAL (INDIA) — ANALYTICS DATA WAREHOUSE
   Star Schema DDL  |  Target: PostgreSQL / SQL Server (minor dialect tweaks noted)
   ============================================================================
   Design notes
   ------------
   - Grain of FactRentalOrders: one row per rental/sale order line.
   - Grain of FactMaintenance: one row per maintenance/service event.
   - Grain of FactDailyUtilization: one row per machine per day.
   - Grain of FactPartsConsumption: one row per part used on a maintenance event.
   - Grain of FactAMCVisit: one row per AMC contract service visit (Phase 1).
   - DimDate is a standard conformed date dimension shared by every fact table.
   - Snowflaking applied only where it earns its keep: DimPart -> DimPartCategory,
     DimCustomer -> DimIndustry. Everything else stays denormalized (star, not
     snowflake) to keep BI-tool joins simple and fast.

   ----------------------------------------------------------------------------
   PHASE 1 CHANGE LOG (Data Model Foundations — see /CHANGELOG.md for full detail)
   ----------------------------------------------------------------------------
   New tables   : DimAMCContract, FactAMCVisit, DimDepot, DimBrand, DimFailureReason
   Altered      : DimCustomer         + CustomerSegmentType (new column)
                  DimEquipment        + BrandKey, DepotKey (new nullable FK columns)
                  FactRentalSalesOrders + DispatchDepotKey (new nullable FK column)
                  FactMaintenance     + FailureReasonKey (new nullable FK column)
   New view     : vw_MachineCertificationStatus (IsCertifiedForDispatch compliance gate)
   Backward compatibility: all existing columns are retained unchanged. New FK columns
   are nullable additive columns so existing ETL/BI artifacts built against the prior
   schema continue to work without modification.
   ============================================================================ */

-- ---------------------------------------------------------------------------
-- DIMENSION TABLES
-- ---------------------------------------------------------------------------

CREATE TABLE DimDate (
    DateKey            INT PRIMARY KEY,          -- YYYYMMDD
    FullDate           DATE NOT NULL,
    Day                SMALLINT,
    Month              SMALLINT,
    MonthName          VARCHAR(10),
    Quarter             SMALLINT,
    Year               SMALLINT,
    FYQuarter          VARCHAR(7),               -- Indian FY: Apr-Mar
    FYYear             VARCHAR(9),
    DayOfWeek          VARCHAR(10),
    IsWeekend          BOOLEAN
);

CREATE TABLE DimEquipment (
    MachineKey         INT PRIMARY KEY,
    MachineID          VARCHAR(10) UNIQUE NOT NULL,
    MachineType        VARCHAR(30) NOT NULL,      -- Boom Lift, Scissor Lift, Forklift...
    Brand              VARCHAR(30),
    Model              VARCHAR(30),
    Capacity           DECIMAL(6,2),
    CapacityUnit       VARCHAR(30),
    FuelType           VARCHAR(20),
    PurchaseCost_INR   DECIMAL(14,2),
    PurchaseDate       DATE,
    HomeLocation       VARCHAR(50),
    CurrentStatus      VARCHAR(30),               -- current snapshot (SCM Type-1 field)
    Availability       VARCHAR(5),
    BrandKey           INT REFERENCES DimBrand(BrandKey),   -- Phase 1: resolved from Brand at ETL time
    DepotKey           INT REFERENCES DimDepot(DepotKey)    -- Phase 1: resolved from HomeLocation at ETL time
);

CREATE TABLE DimCustomer (
    CustomerKey        INT PRIMARY KEY,
    CustomerID         VARCHAR(12) UNIQUE NOT NULL,
    CustomerName       VARCHAR(100) NOT NULL,
    Industry           VARCHAR(40),
    City               VARCHAR(30),
    State              VARCHAR(30),
    Latitude           DECIMAL(9,6),
    Longitude          DECIMAL(9,6),
    ContactPerson      VARCHAR(60),
    OnboardedDate      DATE,
    CustomerTier       VARCHAR(10),               -- Platinum/Gold/Silver/Bronze
    GSTIN              VARCHAR(20),
    CustomerSegmentType VARCHAR(20)                -- Phase 1: Project-Based / Standing-Rental / One-Time (derived from order pattern)
);

CREATE TABLE DimTechnician (
    TechnicianKey      INT PRIMARY KEY,
    TechnicianID       VARCHAR(10) UNIQUE NOT NULL,
    TechnicianName     VARCHAR(60),
    PrimarySkill       VARCHAR(30),
    ExperienceYears    DECIMAL(4,1),
    BaseLocation       VARCHAR(30),
    SkillLevel         VARCHAR(10),               -- Junior/Senior/Lead
    Status             VARCHAR(15)
);

CREATE TABLE DimPartCategory (
    PartCategoryKey    INT PRIMARY KEY,
    Category           VARCHAR(30) UNIQUE NOT NULL  -- Hydraulic, Electrical, Engine, Tyres/Wheels, Structural, Consumables
);

CREATE TABLE DimPart (
    PartKey            INT PRIMARY KEY,
    PartID             VARCHAR(10) UNIQUE NOT NULL,
    PartName           VARCHAR(80),
    PartCategoryKey    INT REFERENCES DimPartCategory(PartCategoryKey),
    UnitCost_INR       DECIMAL(10,2),
    ReorderLevel       INT,
    SafetyStock        INT,
    Warehouse          VARCHAR(30),
    LeadTimeDays       INT
);

CREATE TABLE DimWarehouse (
    WarehouseKey       INT PRIMARY KEY,
    WarehouseName      VARCHAR(30) UNIQUE NOT NULL,
    City               VARCHAR(30)
);

-- ---------------------------------------------------------------------------
-- PHASE 1 ADDITIONS — new dimension tables
-- ---------------------------------------------------------------------------

-- Reach's multi-city depot/branch footprint. Drives dispatch depot, transport cost,
-- and response-time analysis (audit gap: "no representation of Reach's actual
-- multi-office footprint").
CREATE TABLE DimDepot (
    DepotKey            INT PRIMARY KEY,
    DepotID             VARCHAR(10) UNIQUE NOT NULL,
    DepotName           VARCHAR(60) NOT NULL,
    City                VARCHAR(30) NOT NULL,
    Region              VARCHAR(20) NOT NULL,        -- North / West / South (Reach's current footprint)
    IsHeadquarters      VARCHAR(5) DEFAULT 'No'
);

-- OEM / dealer-relationship master. Reach is a named authorized dealer for JCB and
-- Hyundai MHE (audit §0 grounding) -- this drives warranty terms, parts lead time, and
-- dealer margin, none of which a flat text Brand column could represent.
CREATE TABLE DimBrand (
    BrandKey             INT PRIMARY KEY,
    BrandID               VARCHAR(10) UNIQUE NOT NULL,
    BrandName               VARCHAR(30) UNIQUE NOT NULL,
    IsAuthorizedDealer         VARCHAR(5) NOT NULL,      -- Yes / No
    WarrantyTermsMonths          INT,
    OEMPartsLeadTimeDays            INT,
    DealerMarginPct                   DECIMAL(5,2)
);

-- Standardized, controlled-vocabulary replacement for the free-text FailureCategory /
-- RootCause pair on FactMaintenance (audit recommendation: "should be standardized to a
-- controlled vocabulary table rather than kept as loosely-typed strings, to make
-- aggregation reliable"). FactMaintenance.FailureCategory/RootCause are retained as-is
-- for backward compatibility; FailureReasonKey is the new governed join key.
CREATE TABLE DimFailureReason (
    FailureReasonKey       INT PRIMARY KEY,
    FailureReasonID          VARCHAR(10) UNIQUE NOT NULL,
    FailureCategory             VARCHAR(40) NOT NULL,
    RootCause                      VARCHAR(40) NOT NULL,
    IsBreakdownRelated                VARCHAR(5) NOT NULL,   -- No for "N/A - Scheduled" preventive events
    UNIQUE (FailureCategory, RootCause)
);

-- AMC (Annual Maintenance Contract) as a first-class commercial object -- Reach's
-- highest-margin, most defensible revenue line, previously invisible as just a
-- MaintenanceType category value inside FactMaintenance (audit gap #1).
-- Design assumption: one contract row covers exactly one (Customer, Machine) pair for a
-- given term; a renewed contract is a new row with a new ContractID (full history is
-- preserved rather than overwritten -- see vw_AMCRenewalPipeline-style queries).
CREATE TABLE DimAMCContract (
    ContractKey            BIGINT PRIMARY KEY,
    ContractID               VARCHAR(12) UNIQUE NOT NULL,
    CustomerKey                 INT REFERENCES DimCustomer(CustomerKey),
    MachineKey                     INT REFERENCES DimEquipment(MachineKey),
    ContractType                      VARCHAR(20) NOT NULL,   -- Comprehensive / Labour-only / Parts-only
    StartDateKey                        INT REFERENCES DimDate(DateKey),
    EndDateKey                             INT REFERENCES DimDate(DateKey),
    AnnualValue_INR                           DECIMAL(12,2),
    VisitsIncluded                               INT,
    SLAResponseHours                                DECIMAL(5,2),
    ContractStatus                                     VARCHAR(15)  -- Active/Expired/Renewed/Cancelled
);

-- ---------------------------------------------------------------------------
-- FACT TABLES
-- ---------------------------------------------------------------------------

CREATE TABLE FactRentalSalesOrders (
    OrderKey            BIGINT PRIMARY KEY,
    OrderID             VARCHAR(10) UNIQUE NOT NULL,
    OrderType           VARCHAR(10) NOT NULL,      -- Rental / Sale
    CustomerKey         INT REFERENCES DimCustomer(CustomerKey),
    MachineKey          INT REFERENCES DimEquipment(MachineKey),
    LeadDateKey         INT REFERENCES DimDate(DateKey),
    QuotationDateKey    INT REFERENCES DimDate(DateKey),
    OrderDateKey        INT REFERENCES DimDate(DateKey),
    DispatchDateKey     INT REFERENCES DimDate(DateKey),
    ExpectedReturnDateKey INT REFERENCES DimDate(DateKey),
    ActualReturnDateKey INT REFERENCES DimDate(DateKey),
    SiteCity            VARCHAR(30),
    RentalDurationDays  INT,
    OrderStatus         VARCHAR(15),
    Revenue_INR          DECIMAL(14,2),
    SalesRep             VARCHAR(60),
    DispatchDepotKey      INT REFERENCES DimDepot(DepotKey)  -- Phase 1: depot the machine was dispatched from (defaults to the machine's home depot)
);

CREATE TABLE FactInvoices (
    InvoiceKey          BIGINT PRIMARY KEY,
    InvoiceID           VARCHAR(10) UNIQUE NOT NULL,
    OrderKey             BIGINT REFERENCES FactRentalSalesOrders(OrderKey),
    CustomerKey          INT REFERENCES DimCustomer(CustomerKey),
    InvoiceDateKey        INT REFERENCES DimDate(DateKey),
    Amount_INR             DECIMAL(14,2),
    GST_INR                 DECIMAL(14,2),
    TotalInvoice_INR         DECIMAL(14,2),
    PaymentStatus            VARCHAR(10)              -- Paid / Pending / Overdue
);

CREATE TABLE FactMaintenance (
    MaintenanceKey       BIGINT PRIMARY KEY,
    MaintenanceLogID     VARCHAR(12) UNIQUE NOT NULL,
    MachineKey           INT REFERENCES DimEquipment(MachineKey),
    TechnicianKey        INT REFERENCES DimTechnician(TechnicianKey),
    MaintenanceType       VARCHAR(30),
    ReportedDateKey        INT REFERENCES DimDate(DateKey),
    ReportedDateTime         TIMESTAMP,
    CompletedDateTime         TIMESTAMP,
    ResponseTimeHours          DECIMAL(6,2),
    RepairTimeHours              DECIMAL(6,2),
    DowntimeHours                  DECIMAL(6,2),
    FailureCategory                  VARCHAR(40),
    RootCause                         VARCHAR(40),
    FirstTimeFix                       VARCHAR(5),
    MaintenanceCost_INR                 DECIMAL(12,2),
    IsBreakdown                           VARCHAR(5),
    FailureReasonKey                        INT REFERENCES DimFailureReason(FailureReasonKey)  -- Phase 1: governed FailureCategory/RootCause join key
);

CREATE TABLE FactServiceCalls (
    ServiceCallKey        BIGINT PRIMARY KEY,
    ServiceCallID          VARCHAR(12) UNIQUE NOT NULL,
    MachineKey              INT REFERENCES DimEquipment(MachineKey),
    MaintenanceKey            BIGINT REFERENCES FactMaintenance(MaintenanceKey),
    CallDateTime                TIMESTAMP,
    Channel                       VARCHAR(20),
    Priority                       VARCHAR(10),
    TechnicianKey                    INT REFERENCES DimTechnician(TechnicianKey)
);

CREATE TABLE FactPartsConsumption (
    ConsumptionKey         BIGINT PRIMARY KEY,
    ConsumptionID            VARCHAR(10) UNIQUE NOT NULL,
    MaintenanceKey             BIGINT REFERENCES FactMaintenance(MaintenanceKey),
    MachineKey                   INT REFERENCES DimEquipment(MachineKey),
    PartKey                        INT REFERENCES DimPart(PartKey),
    ConsumptionDateKey               INT REFERENCES DimDate(DateKey),
    QuantityUsed                       INT,
    UnitCost_INR                         DECIMAL(10,2),
    TotalCost_INR                          DECIMAL(12,2)
);

CREATE TABLE FactDailyUtilization (
    UtilizationKey           BIGINT PRIMARY KEY,
    DateKey                    INT REFERENCES DimDate(DateKey),
    MachineKey                   INT REFERENCES DimEquipment(MachineKey),
    Status                         VARCHAR(20),      -- Running / Idle / Under Maintenance
    HoursOperated                    DECIMAL(5,2),
    UtilizationRate                    DECIMAL(5,3)
);

CREATE TABLE FactExpenses (
    ExpenseKey                  BIGINT PRIMARY KEY,
    ExpenseID                     VARCHAR(10) UNIQUE NOT NULL,
    MonthDateKey                    INT REFERENCES DimDate(DateKey),  -- first-of-month key
    Category                          VARCHAR(40),
    Department                          VARCHAR(20),
    Amount_INR                            DECIMAL(14,2)
);

CREATE TABLE FactInspections (
    InspectionKey               BIGINT PRIMARY KEY,
    InspectionID                  VARCHAR(12) UNIQUE NOT NULL,
    MachineKey                      INT REFERENCES DimEquipment(MachineKey),
    InspectionDateKey                 INT REFERENCES DimDate(DateKey),
    InspectorKey                        INT REFERENCES DimTechnician(TechnicianKey),
    OverallHealthScore                    INT,
    ConditionRating                         VARCHAR(25),
    ItemsFlagged                              VARCHAR(255),
    CertifiedFitForRental                       VARCHAR(5)
);

CREATE TABLE FactCustomerFeedback (
    FeedbackKey                BIGINT PRIMARY KEY,
    FeedbackID                    VARCHAR(10) UNIQUE NOT NULL,
    OrderKey                        BIGINT REFERENCES FactRentalSalesOrders(OrderKey),
    CustomerKey                       INT REFERENCES DimCustomer(CustomerKey),
    FeedbackDateKey                     INT REFERENCES DimDate(DateKey),
    Rating_1to5                           SMALLINT,
    ComplaintType                           VARCHAR(40),
    Resolved                                  VARCHAR(5)
);

-- ---------------------------------------------------------------------------
-- PHASE 1 ADDITIONS — new fact table
-- ---------------------------------------------------------------------------

-- One row per AMC contract service visit (scheduled or emergency). Grain: one visit
-- event. Feeds AMC SLA compliance %, AMC cost-to-serve, and AMC coverage reporting
-- (audit gap #1 — "cannot report AMC revenue, renewal pipeline, coverage %, or
-- profitability without a contract entity").
CREATE TABLE FactAMCVisit (
    AMCVisitKey            BIGINT PRIMARY KEY,
    VisitID                  VARCHAR(12) UNIQUE NOT NULL,
    ContractKey                 BIGINT REFERENCES DimAMCContract(ContractKey),
    MachineKey                     INT REFERENCES DimEquipment(MachineKey),
    TechnicianKey                     INT REFERENCES DimTechnician(TechnicianKey),
    VisitType                            VARCHAR(15),          -- Scheduled / Emergency
    ScheduledDateKey                        INT REFERENCES DimDate(DateKey),
    VisitDateKey                               INT REFERENCES DimDate(DateKey),   -- NULL if VisitStatus = 'Missed'
    ResponseTimeHours                             DECIMAL(6,2),                    -- NULL if VisitStatus = 'Missed'
    VisitStatus                                      VARCHAR(15),                  -- Completed / Missed
    SLABreached                                         VARCHAR(5)                 -- Yes / No / N/A (N/A when Missed)
);

-- ---------------------------------------------------------------------------
-- PHASE 1 ADDITIONS — compliance-gate view
-- ---------------------------------------------------------------------------

-- IsCertifiedForDispatch: joins each machine to its MOST RECENT inspection and surfaces
-- a dispatch-safety flag. Addresses audit gap: "certification status should *block*
-- dispatch of a non-compliant machine... today there is no relationship enforcing
-- 'cannot dispatch a machine whose latest inspection failed'." Phase 1 delivers this as
-- a queryable SQL view (the data-model foundation); wiring it into a live dispatch
-- workflow and dashboard alert card is Phase 2/3 scope.
CREATE VIEW vw_MachineCertificationStatus AS
WITH LatestInspection AS (
    SELECT
        i.MachineKey,
        i.InspectionKey,
        i.InspectionDateKey,
        i.OverallHealthScore,
        i.ConditionRating,
        i.CertifiedFitForRental,
        ROW_NUMBER() OVER (
            PARTITION BY i.MachineKey
            ORDER BY i.InspectionDateKey DESC, i.InspectionKey DESC
        ) AS rn
    FROM FactInspections i
)
SELECT
    e.MachineKey,
    e.MachineID,
    e.MachineType,
    e.CurrentStatus,
    li.InspectionDateKey        AS LastInspectionDateKey,
    li.OverallHealthScore       AS LastHealthScore,
    li.ConditionRating          AS LastConditionRating,
    li.CertifiedFitForRental    AS LastCertifiedFitForRental,
    CASE
        WHEN li.MachineKey IS NULL THEN 'No'                         -- never inspected -> not certified
        WHEN li.CertifiedFitForRental = 'Yes' THEN 'Yes'
        ELSE 'No'
    END AS IsCertifiedForDispatch
FROM DimEquipment e
LEFT JOIN LatestInspection li ON li.MachineKey = e.MachineKey AND li.rn = 1;

/* ============================================================================
   RELATIONSHIP SUMMARY (for Power BI model view)
   ----------------------------------------------------------------------------
   DimDate            1---* every fact table (role-playing: Order/Dispatch/Return/
                       Reported/Completed/Invoice/Consumption/Inspection/Feedback/
                       AMC Contract Start-End/AMC Visit Scheduled-Actual dates each
                       need an inactive relationship + USERELATIONSHIP, or separate
                       date-role tables per the "role-playing dimension" pattern in
                       Power BI)
   DimEquipment       1---* FactRentalSalesOrders, FactMaintenance, FactServiceCalls,
                       FactPartsConsumption, FactDailyUtilization, FactInspections,
                       DimAMCContract, FactAMCVisit
   DimCustomer        1---* FactRentalSalesOrders, FactInvoices, FactCustomerFeedback,
                       DimAMCContract
   DimTechnician      1---* FactMaintenance, FactServiceCalls, FactInspections(Inspector),
                       FactAMCVisit
   DimPart            1---* FactPartsConsumption
   DimPartCategory    1---* DimPart   (snowflake)
   DimBrand           1---* DimEquipment                              (Phase 1)
   DimDepot           1---* DimEquipment, FactRentalSalesOrders(Dispatch)  (Phase 1)
   DimFailureReason   1---* FactMaintenance                            (Phase 1)
   DimAMCContract     1---* FactAMCVisit                               (Phase 1)
   FactRentalSalesOrders 1---1 FactInvoices
   FactMaintenance    1---* FactPartsConsumption, 1---1 FactServiceCalls
   ============================================================================ */
