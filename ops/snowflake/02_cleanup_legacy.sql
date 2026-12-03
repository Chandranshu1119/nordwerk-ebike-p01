-- =============================================================================
-- One-off cleanup after moving to the dev/prod layout (run as an admin).
-- Review before running: DROP SCHEMA cannot be undone after Time Travel expires.
-- =============================================================================
use role accountadmin;

-- Old dev schemas from before the layer rename (stg/int -> staging/intermediate).
-- Rebuild dev with: dbt build   (creates DBT_<USER>_STAGING / _INTERMEDIATE / _MARTS)
drop schema if exists P01_NORDWERK.DBT_DEV_STG;
drop schema if exists P01_NORDWERK.DBT_DEV_INT;
drop schema if exists P01_NORDWERK.DBT_DEV_MARTS;

-- Hand-made legacy staging views, replaced by dbt staging (identical output,
-- verified by row-hash parity). Uncomment once nothing reads them any more.
-- drop schema if exists P01_NORDWERK.STG;
