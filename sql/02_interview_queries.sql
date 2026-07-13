/* ============================================================================
   REACH INTERNATIONAL — 35 INTERVIEW-LEVEL SQL QUERIES
   Written against the star schema in 01_schema.sql (PostgreSQL dialect;
   swap TOP/OFFSET-FETCH syntax for SQL Server where noted).
   Queries 1-30: original core star-schema query set.
   Queries 31-35: Phase 1 additions (AMC, depot certification, standardized
   failure reason, customer segment) — see CHANGELOG.md.
   ============================================================================ */

-- 1. Fleet utilization % by machine type, last 90 days (JOIN + aggregation)
SELECT e.MachineType,
       ROUND(AVG(u.UtilizationRate) * 100, 1) AS AvgUtilizationPct
FROM FactDailyUtilization u
JOIN DimEquipment e ON e.MachineKey = u.MachineKey
JOIN DimDate d ON d.DateKey = u.DateKey
WHERE d.FullDate >= CURRENT_DATE - INTERVAL '90 days'
GROUP BY e.MachineType
ORDER BY AvgUtilizationPct DESC;

-- 2. Top 10 customers by total revenue (JOIN + RANK)
SELECT c.CustomerName, c.Industry,
       SUM(o.Revenue_INR) AS TotalRevenue,
       RANK() OVER (ORDER BY SUM(o.Revenue_INR) DESC) AS RevenueRank
FROM FactRentalSalesOrders o
JOIN DimCustomer c ON c.CustomerKey = o.CustomerKey
GROUP BY c.CustomerName, c.Industry
ORDER BY TotalRevenue DESC
LIMIT 10;

-- 3. Month-over-month revenue trend with running total (window function)
SELECT TO_CHAR(d.FullDate, 'YYYY-MM') AS OrderMonth,
       SUM(o.Revenue_INR) AS MonthlyRevenue,
       SUM(SUM(o.Revenue_INR)) OVER (ORDER BY TO_CHAR(d.FullDate,'YYYY-MM')) AS RunningTotalRevenue
FROM FactRentalSalesOrders o
JOIN DimDate d ON d.DateKey = o.OrderDateKey
GROUP BY TO_CHAR(d.FullDate, 'YYYY-MM')
ORDER BY OrderMonth;

-- 4. Month-over-month revenue growth % (LAG window function)
WITH monthly AS (
    SELECT TO_CHAR(d.FullDate, 'YYYY-MM') AS OrderMonth, SUM(o.Revenue_INR) AS Revenue
    FROM FactRentalSalesOrders o JOIN DimDate d ON d.DateKey = o.OrderDateKey
    GROUP BY TO_CHAR(d.FullDate, 'YYYY-MM')
)
SELECT OrderMonth, Revenue,
       LAG(Revenue) OVER (ORDER BY OrderMonth) AS PrevMonthRevenue,
       ROUND(100.0 * (Revenue - LAG(Revenue) OVER (ORDER BY OrderMonth))
             / NULLIF(LAG(Revenue) OVER (ORDER BY OrderMonth), 0), 1) AS MoM_Growth_Pct
FROM monthly
ORDER BY OrderMonth;

-- 5. Machines with Mean Time Between Failures (MTBF) — CTE + window function
WITH breakdowns AS (
    SELECT MachineKey, ReportedDateTime,
           LAG(ReportedDateTime) OVER (PARTITION BY MachineKey ORDER BY ReportedDateTime) AS PrevBreakdown
    FROM FactMaintenance
    WHERE IsBreakdown = 'Yes'
)
SELECT e.MachineID, e.MachineType,
       ROUND(AVG(EXTRACT(EPOCH FROM (ReportedDateTime - PrevBreakdown)) / 3600), 1) AS MTBF_Hours
FROM breakdowns b
JOIN DimEquipment e ON e.MachineKey = b.MachineKey
WHERE PrevBreakdown IS NOT NULL
GROUP BY e.MachineID, e.MachineType
ORDER BY MTBF_Hours ASC;

-- 6. Mean Time To Repair (MTTR) by machine type
SELECT e.MachineType,
       ROUND(AVG(m.RepairTimeHours), 2) AS MTTR_Hours,
       COUNT(*) AS BreakdownCount
FROM FactMaintenance m
JOIN DimEquipment e ON e.MachineKey = m.MachineKey
WHERE m.IsBreakdown = 'Yes'
GROUP BY e.MachineType
ORDER BY MTTR_Hours DESC;

-- 7. Technician performance ranking — jobs completed, avg repair time, first-time-fix %
SELECT t.TechnicianName, t.SkillLevel,
       COUNT(*) AS JobsCompleted,
       ROUND(AVG(m.RepairTimeHours), 2) AS AvgRepairTimeHours,
       ROUND(100.0 * SUM(CASE WHEN m.FirstTimeFix = 'Yes' THEN 1 ELSE 0 END) / COUNT(*), 1) AS FirstTimeFixPct,
       RANK() OVER (ORDER BY SUM(CASE WHEN m.FirstTimeFix='Yes' THEN 1 ELSE 0 END)*1.0/COUNT(*) DESC) AS PerformanceRank
FROM FactMaintenance m
JOIN DimTechnician t ON t.TechnicianKey = m.TechnicianKey
GROUP BY t.TechnicianName, t.SkillLevel
ORDER BY PerformanceRank;

-- 8. Repeated breakdowns — machines with 3+ breakdowns in the same failure category
SELECT e.MachineID, m.FailureCategory, COUNT(*) AS BreakdownCount
FROM FactMaintenance m
JOIN DimEquipment e ON e.MachineKey = m.MachineKey
WHERE m.IsBreakdown = 'Yes'
GROUP BY e.MachineID, m.FailureCategory
HAVING COUNT(*) >= 3
ORDER BY BreakdownCount DESC;

-- 9. Root cause analysis — cost impact by root cause (CASE + aggregation)
SELECT RootCause,
       COUNT(*) AS Incidents,
       SUM(MaintenanceCost_INR) AS TotalCost,
       ROUND(AVG(DowntimeHours), 1) AS AvgDowntimeHours,
       CASE WHEN SUM(MaintenanceCost_INR) > 1000000 THEN 'High Impact'
            WHEN SUM(MaintenanceCost_INR) > 300000 THEN 'Medium Impact'
            ELSE 'Low Impact' END AS ImpactTier
FROM FactMaintenance
WHERE IsBreakdown = 'Yes'
GROUP BY RootCause
ORDER BY TotalCost DESC;

-- 10. Idle machines right now (LEFT JOIN + subquery, no active rental)
SELECT e.MachineID, e.MachineType, e.HomeLocation
FROM DimEquipment e
WHERE e.MachineKey NOT IN (
    SELECT o.MachineKey FROM FactRentalSalesOrders o
    WHERE o.OrderStatus = 'Active' AND o.OrderType = 'Rental'
)
AND e.CurrentStatus IN ('Available', 'In Yard (Idle)')
ORDER BY e.HomeLocation;

-- 11. Over-utilized vs under-utilized machines (CTE + CASE bucketing)
WITH util AS (
    SELECT e.MachineID, e.MachineType, AVG(u.UtilizationRate) AS AvgUtil
    FROM FactDailyUtilization u JOIN DimEquipment e ON e.MachineKey = u.MachineKey
    GROUP BY e.MachineID, e.MachineType
)
SELECT MachineID, MachineType, ROUND(AvgUtil*100,1) AS UtilPct,
       CASE WHEN AvgUtil >= 0.85 THEN 'Over-Utilized (Risk of Breakdown)'
            WHEN AvgUtil < 0.35 THEN 'Under-Utilized (Review for Redeployment)'
            ELSE 'Optimal' END AS UtilizationBand
FROM util
ORDER BY AvgUtil DESC;

-- 12. Overdue rental returns (date arithmetic + filter)
SELECT o.OrderID, c.CustomerName, e.MachineID, o.ExpectedReturnDateKey,
       CURRENT_DATE - d.FullDate AS DaysOverdue
FROM FactRentalSalesOrders o
JOIN DimDate d ON d.DateKey = o.ExpectedReturnDateKey
JOIN DimCustomer c ON c.CustomerKey = o.CustomerKey
JOIN DimEquipment e ON e.MachineKey = o.MachineKey
WHERE o.OrderStatus = 'Active' AND d.FullDate < CURRENT_DATE
ORDER BY DaysOverdue DESC;

-- 13. Fast-moving vs slow-moving parts (ABC-style consumption ranking)
WITH part_usage AS (
    SELECT p.PartID, p.PartName, SUM(pc.QuantityUsed) AS TotalQty, SUM(pc.TotalCost_INR) AS TotalValue
    FROM FactPartsConsumption pc JOIN DimPart p ON p.PartKey = pc.PartKey
    GROUP BY p.PartID, p.PartName
)
SELECT *,
       NTILE(3) OVER (ORDER BY TotalValue DESC) AS ABC_Tier   -- 1=A (top value), 3=C
FROM part_usage
ORDER BY TotalValue DESC;

-- 14. Inventory reorder alert (below reorder level)
SELECT p.PartID, p.PartName, p.CurrentStock, p.ReorderLevel, p.SafetyStock, p.Warehouse,
       (p.ReorderLevel - p.CurrentStock) AS UnitsShort
FROM DimPart p
WHERE p.CurrentStock <= p.ReorderLevel
ORDER BY UnitsShort DESC;

-- 15. Stock turnover ratio by part category (CTE + JOIN)
WITH category_consumption AS (
    SELECT pcat.Category, SUM(pc.TotalCost_INR) AS AnnualConsumptionValue
    FROM FactPartsConsumption pc
    JOIN DimPart p ON p.PartKey = pc.PartKey
    JOIN DimPartCategory pcat ON pcat.PartCategoryKey = p.PartCategoryKey
    GROUP BY pcat.Category
),
category_stock AS (
    SELECT pcat.Category, SUM(p.CurrentStock * p.UnitCost_INR) AS CurrentStockValue
    FROM DimPart p JOIN DimPartCategory pcat ON pcat.PartCategoryKey = p.PartCategoryKey
    GROUP BY pcat.Category
)
SELECT cc.Category, cc.AnnualConsumptionValue, cs.CurrentStockValue,
       ROUND(cc.AnnualConsumptionValue / NULLIF(cs.CurrentStockValue,0), 2) AS StockTurnoverRatio
FROM category_consumption cc JOIN category_stock cs ON cs.Category = cc.Category
ORDER BY StockTurnoverRatio DESC;

-- 16. Rental vs Sale revenue split by year (PIVOT-style with CASE)
SELECT EXTRACT(YEAR FROM d.FullDate) AS OrderYear,
       SUM(CASE WHEN o.OrderType = 'Rental' THEN o.Revenue_INR ELSE 0 END) AS RentalRevenue,
       SUM(CASE WHEN o.OrderType = 'Sale' THEN o.Revenue_INR ELSE 0 END) AS SalesRevenue
FROM FactRentalSalesOrders o JOIN DimDate d ON d.DateKey = o.OrderDateKey
GROUP BY EXTRACT(YEAR FROM d.FullDate)
ORDER BY OrderYear;

-- 17. Customer churn risk — customers with no orders in the trailing 6 months
SELECT c.CustomerID, c.CustomerName, MAX(d.FullDate) AS LastOrderDate,
       CURRENT_DATE - MAX(d.FullDate) AS DaysSinceLastOrder
FROM FactRentalSalesOrders o
JOIN DimCustomer c ON c.CustomerKey = o.CustomerKey
JOIN DimDate d ON d.DateKey = o.OrderDateKey
GROUP BY c.CustomerID, c.CustomerName
HAVING MAX(d.FullDate) < CURRENT_DATE - INTERVAL '180 days'
ORDER BY DaysSinceLastOrder DESC;

-- 18. Repeat customer rate (subquery + CASE)
SELECT COUNT(DISTINCT CASE WHEN OrderCount > 1 THEN CustomerKey END) * 1.0
       / COUNT(DISTINCT CustomerKey) AS RepeatCustomerRate
FROM (
    SELECT CustomerKey, COUNT(*) AS OrderCount
    FROM FactRentalSalesOrders
    GROUP BY CustomerKey
) t;

-- 19. Top industries by machine demand (JOIN + GROUP BY)
SELECT c.Industry, COUNT(o.OrderKey) AS TotalOrders, SUM(o.Revenue_INR) AS TotalRevenue
FROM FactRentalSalesOrders o JOIN DimCustomer c ON c.CustomerKey = o.CustomerKey
GROUP BY c.Industry
ORDER BY TotalRevenue DESC;

-- 20. Machine age vs breakdown frequency (correlation prep query)
SELECT e.MachineID,
       EXTRACT(YEAR FROM AGE(CURRENT_DATE, e.PurchaseDate)) AS AgeYears,
       COUNT(m.MaintenanceKey) FILTER (WHERE m.IsBreakdown = 'Yes') AS BreakdownCount
FROM DimEquipment e
LEFT JOIN FactMaintenance m ON m.MachineKey = e.MachineKey
GROUP BY e.MachineID, e.PurchaseDate
ORDER BY AgeYears DESC;

-- 21. Revenue by equipment type with rank and percentile (window functions)
SELECT e.MachineType,
       SUM(o.Revenue_INR) AS Revenue,
       RANK() OVER (ORDER BY SUM(o.Revenue_INR) DESC) AS RevenueRank,
       ROUND(PERCENT_RANK() OVER (ORDER BY SUM(o.Revenue_INR)) * 100, 1) AS PercentileRank
FROM FactRentalSalesOrders o JOIN DimEquipment e ON e.MachineKey = o.MachineKey
GROUP BY e.MachineType;

-- 22. Downtime cost trend by quarter (CTE + date bucketing)
WITH quarterly AS (
    SELECT d.Year, d.Quarter, SUM(m.DowntimeHours) AS TotalDowntimeHours,
           SUM(m.MaintenanceCost_INR) AS TotalMaintCost
    FROM FactMaintenance m JOIN DimDate d ON d.DateKey = CAST(TO_CHAR(m.ReportedDateTime,'YYYYMMDD') AS INT)
    GROUP BY d.Year, d.Quarter
)
SELECT *, LAG(TotalDowntimeHours) OVER (ORDER BY Year, Quarter) AS PrevQuarterDowntime
FROM quarterly
ORDER BY Year, Quarter;

-- 23. Predictive maintenance candidates — machines with rising breakdown frequency
--     (self-JOIN comparing last 90 vs prior 90 days)
WITH recent AS (
    SELECT MachineKey, COUNT(*) AS RecentBreakdowns
    FROM FactMaintenance
    WHERE IsBreakdown='Yes' AND ReportedDateTime >= CURRENT_DATE - INTERVAL '90 days'
    GROUP BY MachineKey
),
prior AS (
    SELECT MachineKey, COUNT(*) AS PriorBreakdowns
    FROM FactMaintenance
    WHERE IsBreakdown='Yes'
      AND ReportedDateTime >= CURRENT_DATE - INTERVAL '180 days'
      AND ReportedDateTime < CURRENT_DATE - INTERVAL '90 days'
    GROUP BY MachineKey
)
SELECT e.MachineID, COALESCE(r.RecentBreakdowns,0) AS Last90Days,
       COALESCE(p.PriorBreakdowns,0) AS Prior90Days,
       COALESCE(r.RecentBreakdowns,0) - COALESCE(p.PriorBreakdowns,0) AS Trend
FROM DimEquipment e
LEFT JOIN recent r ON r.MachineKey = e.MachineKey
LEFT JOIN prior p ON p.MachineKey = e.MachineKey
WHERE COALESCE(r.RecentBreakdowns,0) > COALESCE(p.PriorBreakdowns,0)
ORDER BY Trend DESC;

-- 24. Customer satisfaction — average rating trend by quarter with LEAD/LAG comparison
WITH q_rating AS (
    SELECT d.Year, d.Quarter, ROUND(AVG(f.Rating_1to5),2) AS AvgRating
    FROM FactCustomerFeedback f JOIN DimDate d ON d.DateKey = f.FeedbackDateKey
    GROUP BY d.Year, d.Quarter
)
SELECT *, AvgRating - LAG(AvgRating) OVER (ORDER BY Year, Quarter) AS QoQ_Change
FROM q_rating ORDER BY Year, Quarter;

-- 25. Warehouse-wise inventory value and stockout risk (aggregation + CASE)
SELECT p.Warehouse,
       SUM(p.CurrentStock * p.UnitCost_INR) AS InventoryValue,
       SUM(CASE WHEN p.CurrentStock < p.SafetyStock THEN 1 ELSE 0 END) AS PartsBelowSafetyStock
FROM DimPart p
GROUP BY p.Warehouse
ORDER BY InventoryValue DESC;

-- 26. Sales rep performance leaderboard (window + DENSE_RANK)
SELECT SalesRep, COUNT(*) AS DealsClosed, SUM(Revenue_INR) AS TotalRevenue,
       DENSE_RANK() OVER (ORDER BY SUM(Revenue_INR) DESC) AS Leaderboard_Rank
FROM FactRentalSalesOrders
GROUP BY SalesRep
ORDER BY Leaderboard_Rank
LIMIT 15;

-- 27. Machine profitability — lifetime rental revenue vs purchase cost + maintenance spend
WITH revenue AS (
    SELECT MachineKey, SUM(Revenue_INR) AS TotalRevenue
    FROM FactRentalSalesOrders GROUP BY MachineKey
),
maint_cost AS (
    SELECT MachineKey, SUM(MaintenanceCost_INR) AS TotalMaintCost
    FROM FactMaintenance GROUP BY MachineKey
)
SELECT e.MachineID, e.PurchaseCost_INR,
       COALESCE(r.TotalRevenue,0) AS LifetimeRevenue,
       COALESCE(mc.TotalMaintCost,0) AS LifetimeMaintCost,
       COALESCE(r.TotalRevenue,0) - e.PurchaseCost_INR - COALESCE(mc.TotalMaintCost,0) AS NetProfit
FROM DimEquipment e
LEFT JOIN revenue r ON r.MachineKey = e.MachineKey
LEFT JOIN maint_cost mc ON mc.MachineKey = e.MachineKey
ORDER BY NetProfit DESC;

-- 28. First-time-fix rate by technician skill level (stored-procedure candidate, shown as query)
SELECT t.SkillLevel,
       COUNT(*) AS TotalJobs,
       ROUND(100.0*SUM(CASE WHEN m.FirstTimeFix='Yes' THEN 1 ELSE 0 END)/COUNT(*),1) AS FTF_Pct
FROM FactMaintenance m JOIN DimTechnician t ON t.TechnicianKey = m.TechnicianKey
GROUP BY t.SkillLevel
ORDER BY FTF_Pct DESC;

-- 29. Rolling 30-day average daily revenue (window function, moving average)
WITH daily_rev AS (
    SELECT d.FullDate, SUM(o.Revenue_INR) AS DailyRevenue
    FROM FactRentalSalesOrders o JOIN DimDate d ON d.DateKey = o.OrderDateKey
    GROUP BY d.FullDate
)
SELECT FullDate, DailyRevenue,
       ROUND(AVG(DailyRevenue) OVER (ORDER BY FullDate ROWS BETWEEN 29 PRECEDING AND CURRENT ROW), 2) AS Rolling30DayAvg
FROM daily_rev
ORDER BY FullDate;

-- 30. Stored procedure: monthly executive KPI snapshot (PostgreSQL syntax)
CREATE OR REPLACE PROCEDURE sp_monthly_kpi_snapshot(p_year INT, p_month INT)
LANGUAGE plpgsql
AS $$
BEGIN
    DROP TABLE IF EXISTS tmp_monthly_kpi;
    CREATE TEMP TABLE tmp_monthly_kpi AS
    SELECT
        (SELECT SUM(Revenue_INR) FROM FactRentalSalesOrders o JOIN DimDate d ON d.DateKey=o.OrderDateKey
         WHERE d.Year = p_year AND d.Month = p_month) AS TotalRevenue,
        (SELECT ROUND(AVG(UtilizationRate)*100,1) FROM FactDailyUtilization u JOIN DimDate d ON d.DateKey=u.DateKey
         WHERE d.Year = p_year AND d.Month = p_month) AS AvgUtilizationPct,
        (SELECT COUNT(*) FROM FactMaintenance m WHERE m.IsBreakdown='Yes'
         AND EXTRACT(YEAR FROM m.ReportedDateTime)=p_year AND EXTRACT(MONTH FROM m.ReportedDateTime)=p_month) AS BreakdownCount,
        (SELECT SUM(MaintenanceCost_INR) FROM FactMaintenance m
         WHERE EXTRACT(YEAR FROM m.ReportedDateTime)=p_year AND EXTRACT(MONTH FROM m.ReportedDateTime)=p_month) AS MaintenanceCost;

    RAISE NOTICE 'Monthly KPI snapshot generated for %-%', p_year, p_month;
END;
$$;

-- Example call:  CALL sp_monthly_kpi_snapshot(2026, 6);

/* ============================================================================
   PHASE 1 ADDITIONS — queries demonstrating the new AMC / Depot / Brand /
   FailureReason / CustomerSegmentType data model foundations.
   ============================================================================ */

-- 31. AMC coverage % of eligible fleet (CTE + aggregation) -- audit gap #1
WITH fleet AS (SELECT COUNT(*) AS TotalMachines FROM DimEquipment)
SELECT
    (SELECT COUNT(DISTINCT MachineKey) FROM DimAMCContract) AS MachinesUnderAMC,
    f.TotalMachines,
    ROUND(100.0 * (SELECT COUNT(DISTINCT MachineKey) FROM DimAMCContract) / f.TotalMachines, 1) AS AMCCoveragePct
FROM fleet f;

-- 32. AMC renewal pipeline -- contracts expiring in the next 60 days (date filter)
SELECT c.ContractID, cu.CustomerName, e.MachineID, e.MachineType,
       d.FullDate AS EndDate, c.AnnualValue_INR, c.ContractStatus
FROM DimAMCContract c
JOIN DimCustomer cu ON cu.CustomerKey = c.CustomerKey
JOIN DimEquipment e ON e.MachineKey = c.MachineKey
JOIN DimDate d ON d.DateKey = c.EndDateKey
WHERE c.ContractStatus = 'Active'
  AND d.FullDate BETWEEN CURRENT_DATE AND CURRENT_DATE + INTERVAL '60 days'
ORDER BY d.FullDate;

-- 33. AMC SLA compliance % by contract type (JOIN + conditional aggregation)
SELECT c.ContractType,
       COUNT(v.AMCVisitKey) AS TotalVisits,
       ROUND(100.0 * SUM(CASE WHEN v.SLABreached = 'No' THEN 1 ELSE 0 END)
             / NULLIF(SUM(CASE WHEN v.VisitStatus = 'Completed' THEN 1 ELSE 0 END), 0), 1) AS SLACompliancePct
FROM FactAMCVisit v
JOIN DimAMCContract c ON c.ContractKey = v.ContractKey
GROUP BY c.ContractType
ORDER BY SLACompliancePct DESC;

-- 34. Machines not certified for dispatch, by depot (view + JOIN) -- audit compliance gate
SELECT dep.DepotName, dep.City, vw.MachineID, vw.MachineType,
       vw.LastHealthScore, vw.LastConditionRating
FROM vw_MachineCertificationStatus vw
JOIN DimEquipment e ON e.MachineKey = vw.MachineKey
JOIN DimDepot dep ON dep.DepotKey = e.DepotKey
WHERE vw.IsCertifiedForDispatch = 'No'
ORDER BY dep.DepotName;

-- 35. Revenue and breakdown-cost by CustomerSegmentType and standardized FailureReason
--     (multi-table JOIN using the new DimFailureReason and DimCustomer.CustomerSegmentType)
SELECT cu.CustomerSegmentType,
       fr.FailureCategory,
       COUNT(m.MaintenanceKey) AS EventCount,
       ROUND(SUM(m.MaintenanceCost_INR), 2) AS TotalMaintenanceCost_INR
FROM FactMaintenance m
JOIN DimFailureReason fr ON fr.FailureReasonKey = m.FailureReasonKey
JOIN DimEquipment e ON e.MachineKey = m.MachineKey
JOIN FactRentalSalesOrders o ON o.MachineKey = e.MachineKey
JOIN DimCustomer cu ON cu.CustomerKey = o.CustomerKey
WHERE fr.IsBreakdownRelated = 'Yes'
GROUP BY cu.CustomerSegmentType, fr.FailureCategory
ORDER BY TotalMaintenanceCost_INR DESC
LIMIT 20;
