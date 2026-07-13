# Changelog

## [Phase 1 — Data Model Foundations] — 2026-07-12

Implements **Phase 1 only** from `Reach_International_Analytics_Consulting_Audit.md` (§6
Implementation Roadmap): `DimAMCContract`, `FactAMCVisit`, `DimDepot`, `DimBrand`,
`CustomerSegmentType`, `IsCertifiedForDispatch`, and a standardized `DimFailureReason`
dimension. Phases 2–4 (Core Dashboard Extension, Operational Depth, Predictive &
Optimization Layer) are explicitly **out of scope** for this change and are not implemented
— see `IMPLEMENTATION_SUMMARY.md` for what remains.

No files were deleted. No existing folder was renamed or restructured. Every pre-existing
column in every pre-existing file/table is unchanged in name, type, and meaning.

---

### Files Added

| File | Reason |
|---|---|
| `data/16_amc_contracts.csv` | Synthetic source data for the new `DimAMCContract` — AMC as a first-class commercial object (audit gap #1). 41 rows, 35% fleet coverage. |
| `data/17_amc_visits.csv` | Synthetic source data for the new `FactAMCVisit` — one row per scheduled/emergency AMC service visit. 200 rows. |
| `data/18_depot_master.csv` | Synthetic source data for the new `DimDepot` — Reach's 10-city depot/branch footprint (audit gap: "no representation of Reach's actual multi-office footprint"). |
| `data/19_brand_master.csv` | Synthetic source data for the new `DimBrand` — OEM/dealer-relationship master (JCB and Hyundai MHE flagged as authorized dealers per the audit's business grounding, §0). |
| `data/20_failure_reason_master.csv` | Synthetic source data for the new `DimFailureReason` — standardized, controlled-vocabulary version of the free-text `FailureCategory`/`RootCause` pair (audit recommendation, §5 "Columns to remove or reconsider"). 97 distinct combinations, covering 100% of the combinations present in `05_maintenance_logs.csv`. |
| `docs/data_dictionary.md` | New deliverable per task scope ("Data Dictionary"). Full column-level reference for every table (pre-existing and Phase 1), every CSV file, and the derivation rules for `CustomerSegmentType` and `IsCertifiedForDispatch`. |
| `docs/er_diagram.md` | New deliverable per task scope ("ER Diagram"). Mermaid entity-relationship diagram of the complete post-Phase-1 star schema, with Phase 1 objects annotated. |
| `docs/architecture.md` | New deliverable per task scope ("Architecture documentation"). Layered architecture, surrogate-key strategy, ETL/load rules for every new Phase 1 foreign key, and the validation methodology/results. |
| `CHANGELOG.md` | This file. |
| `IMPLEMENTATION_SUMMARY.md` | Required deliverable per task scope. |

### Files Modified

| File | Change | Reason |
|---|---|---|
| `sql/01_schema.sql` | Added 4 new dimension tables (`DimDepot`, `DimBrand`, `DimFailureReason`, `DimAMCContract`), 1 new fact table (`FactAMCVisit`), 1 new view (`vw_MachineCertificationStatus`), and 4 new nullable FK columns on existing tables (`DimEquipment.BrandKey`, `DimEquipment.DepotKey`, `FactRentalSalesOrders.DispatchDepotKey`, `FactMaintenance.FailureReasonKey`), plus one new column on `DimCustomer` (`CustomerSegmentType`). Updated the header design-notes block and the "Relationship Summary" block at the end of the file. **No existing column, table, or constraint was removed or renamed.** | Implements the Phase 1 schema requirements from the audit roadmap. |
| `sql/02_interview_queries.sql` | Appended 5 new queries (#31–35) demonstrating the Phase 1 objects: AMC coverage %, AMC renewal pipeline, AMC SLA compliance % by contract type, machines not certified for dispatch (by depot), and revenue/breakdown-cost by `CustomerSegmentType` × standardized `FailureReason`. Existing queries #1–30 and the stored procedure are unchanged. | Demonstrates the new data model is queryable and gives report authors/interviewers ready-made examples against the new tables. |
| `data/02_customers.csv` | Added one new column, `CustomerSegmentType` (`Project-Based` / `Standing-Rental` / `One-Time`), as the last column. All 500 existing rows and all existing columns are unchanged; the new column is populated for every row (no nulls). | Implements the `CustomerSegmentType` Phase 1 requirement — derived from each customer's order-pattern history in `04_rental_sales_orders.csv` (rule documented in `docs/data_dictionary.md` §4). |
| `docs/powerbi_design_spec.md` | Added a Phase 1 scope note at the top; added a "Phase 1 model relationships to add" note and 4 new schema-enabling DAX measures (`AMC Coverage %`, `AMC SLA Compliance %`, `Machines Not Certified for Dispatch`, `Authorized Dealer Fleet %`) to the "Global model additions" section. **No page layout, visual, KPI card, or navigation element on any of the existing 7 pages was changed**, and no new pages were added (Sales & Funnel / Regional Performance remain Phase 2 scope), per the task's "schema-related updates only" instruction. | Makes the new Phase 1 tables immediately usable from the existing report model without pre-empting Phase 2's dedicated dashboard work. |
| `notebooks/reach_analytics.ipynb` | Inserted one new markdown + one new code cell ("§1b. Phase 1 data model additions — load & validate") immediately after the original data-load cell: loads all 5 new CSVs and runs the same referential-integrity assertions used in the SQL-side validation. Added one line to the existing §5 Customer Segmentation cell: a cross-tab of the RFM cluster (`Segment`) against the new `CustomerSegmentType`. Updated the top-level markdown intro to list the new §1b section. **All other cells, the failure-prediction model, the forecasting logic, the equipment clustering, and the `model_outputs/` export cell are byte-for-byte unchanged in logic.** | Task scope: "Python Notebook (only where required)." The notebook needed to at least load and validate the new Phase 1 data to be a truthful, executable artifact; a full new ML section was deliberately not added (that's Phase 4 scope). |
| `README.md` | Added a Phase 1 summary callout near the top; updated §3 Architecture (20 files, new tables/view, pointers to the 3 new docs); updated §4 Dataset table (rows 16–20, plus a note on the `CustomerSegmentType` column); added a Phase 1 note under §5 KPIs; extended §8 Future Improvements with the Phase 2–4 roadmap pointer; updated §9 Repository Structure to list the new files. | Keeps the README accurate and internally consistent with the shipped repository. |

### Files Deleted
None.

---

### Row Count / Validation Summary

(Full methodology and results in `docs/architecture.md` §5 and `IMPLEMENTATION_SUMMARY.md`
§Validation. Reproduced here for the changelog record.)

| Check | Result |
|---|---|
| DDL parses and creates all 21 tables + 1 view | ✅ Pass |
| All pre-existing table/column definitions unchanged | ✅ Pass |
| Row counts (CSV vs. loaded warehouse) for all 20 files | ✅ Pass — exact match on every table |
| FK orphan check on every new Phase 1 relationship (7 relationships) | ✅ Pass — 0 orphans on all 7 |
| Primary-key uniqueness on every new Phase 1 table | ✅ Pass |
| `DimCustomer.CustomerSegmentType` — no nulls across 500 rows | ✅ Pass |
| `vw_MachineCertificationStatus` row count == machine count (100) | ✅ Pass |
| New interview queries #31–35 execute and return sensible results | ✅ Pass |
| Notebook executes end-to-end, 0 errors, 9/9 code cells run | ✅ Pass |

---

### Migration Notes

- **No destructive migration is required.** Every new column added to an existing table
  (`DimEquipment.BrandKey`, `DimEquipment.DepotKey`, `FactRentalSalesOrders.DispatchDepotKey`,
  `FactMaintenance.FailureReasonKey`, `DimCustomer.CustomerSegmentType`) is nullable and
  additive — running the updated `sql/01_schema.sql` against a fresh database and reloading
  from the CSVs in `data/` is a drop-in replacement for the pre-Phase-1 warehouse.
- If you have an **existing live warehouse** built from the pre-Phase-1 schema, apply the
  five new `CREATE TABLE`/`CREATE VIEW` statements and four `ALTER TABLE ... ADD COLUMN`
  statements (one per new nullable FK/attribute) rather than re-running the full DDL, to
  avoid dropping existing data. The exact new statements are isolated under the
  `-- PHASE 1 ADDITIONS --` comment blocks in `sql/01_schema.sql` for easy extraction.
- `data/02_customers.csv` gained a column. Any ETL job that loads this CSV by **column
  position** (rather than column name) should be updated to either ignore the trailing
  column or map it explicitly — loading by column name (the pattern used throughout this
  repository's own notebook and SQL) requires no change.
- The three new/updated documentation files (`docs/architecture.md`, `docs/data_dictionary.md`,
  `docs/er_diagram.md`) supersede any prior informal understanding of the schema and should be
  the reference going forward.

### Breaking Changes

**None.** This is a strictly additive change:
- No existing table, column, view, or file was removed, renamed, or had its type/meaning
  changed.
- No existing DAX measure, SQL query, or notebook cell had its logic altered.
- All new foreign keys are nullable, so existing rows/queries that don't reference the new
  objects continue to behave identically.
