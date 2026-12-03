-- =============================================================================
-- One-off cleanup after moving to the DEV_* / PROD_* layout (run as an admin).
-- Review before running: DROP SCHEMA cannot be undone after Time Travel expires.
-- All of these are rebuilt from code (dbt) or replaced by it; no source data is dropped.
-- =============================================================================
use role accountadmin;

-- Earlier dev schemas (before the DEV_<LAYER> convention). Rebuild dev with: dbt build
drop schema if exists P01_NORDWERK.DBT_DEV_STG;
drop schema if exists P01_NORDWERK.DBT_DEV_INT;
drop schema if exists P01_NORDWERK.DBT_DEV_MARTS;
drop schema if exists P01_NORDWERK.DBT_SHARMA_STAGING;
drop schema if exists P01_NORDWERK.DBT_SHARMA_INTERMEDIATE;
drop schema if exists P01_NORDWERK.DBT_SHARMA_MARTS;

-- Hand-made legacy staging views, replaced by dbt staging (identical output,
-- verified by row-hash parity).
drop schema if exists P01_NORDWERK.STG;
