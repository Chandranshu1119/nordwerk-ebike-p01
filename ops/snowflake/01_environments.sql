-- =============================================================================
-- P01 Nordwerk: Snowflake environments (run once, as an admin).
--
--   RAW            source data, read-only for dbt; written only by P01_LOADER
--   dev            DEV_STAGING / DEV_INTERMEDIATE / DEV_MARTS     (role P01_DEVELOPER)
--   ci             CI_PR_<n>_*, created and dropped by GitHub Actions (P01_DEVELOPER)
--   prod           PROD_STAGING / PROD_INTERMEDIATE / PROD_MARTS  (role P01_TRANSFORMER)
--   consumers      Power BI and analysts read PROD_MARTS only     (role P01_REPORTER)
--   OPS            pipeline audit log (load_raw)
--
-- Re-runnable: every statement is CREATE ... IF NOT EXISTS or a GRANT.
-- Replace <PUBLIC_KEY> before running section 5 (see README: "Service user key pair").
-- =============================================================================

use role securityadmin;

-- 1. Roles -------------------------------------------------------------------
create role if not exists P01_LOADER      comment = 'Loads files from S3 into P01_NORDWERK.RAW';
create role if not exists P01_DEVELOPER   comment = 'dbt dev and CI: reads RAW, builds personal and CI schemas';
create role if not exists P01_TRANSFORMER comment = 'dbt prod: owns PROD_STAGING, PROD_INTERMEDIATE, PROD_MARTS';
create role if not exists P01_REPORTER    comment = 'BI and analysts: read-only on PROD_MARTS';

-- Role hierarchy: everything rolls up to SYSADMIN so admins keep control.
grant role P01_LOADER      to role sysadmin;
grant role P01_DEVELOPER   to role sysadmin;
grant role P01_TRANSFORMER to role sysadmin;
grant role P01_REPORTER    to role sysadmin;
-- The existing developer role keeps working: CLAUDE_ROLE inherits P01_DEVELOPER.
grant role P01_DEVELOPER   to role CLAUDE_ROLE;
-- Developers may read prod marts (to compare), never write them.
grant role P01_REPORTER    to role P01_DEVELOPER;

-- 2. Warehouse -----------------------------------------------------------------
use role sysadmin;
create warehouse if not exists P01_TRANSFORM_WH
    warehouse_size = xsmall auto_suspend = 60 auto_resume = true initially_suspended = true
    comment = 'dbt dev, CI and prod builds for P01';
grant usage on warehouse P01_TRANSFORM_WH to role P01_LOADER;
grant usage on warehouse P01_TRANSFORM_WH to role P01_DEVELOPER;
grant usage on warehouse P01_TRANSFORM_WH to role P01_TRANSFORMER;
grant usage on warehouse P01_TRANSFORM_WH to role P01_REPORTER;

-- 3. Database, RAW and OPS -----------------------------------------------------
use role accountadmin;
grant usage on database P01_NORDWERK to role P01_LOADER;
grant usage on database P01_NORDWERK to role P01_DEVELOPER;
grant usage on database P01_NORDWERK to role P01_TRANSFORMER;
grant usage on database P01_NORDWERK to role P01_REPORTER;

-- RAW: loader writes, dbt reads (current and future tables).
grant usage on schema P01_NORDWERK.RAW to role P01_LOADER;
grant create table on schema P01_NORDWERK.RAW to role P01_LOADER;
grant usage on stage P01_NORDWERK.RAW.P01_RAW_PUBLIC_STG to role P01_LOADER;
grant select, insert on all tables in schema P01_NORDWERK.RAW to role P01_LOADER;
grant select, insert on future tables in schema P01_NORDWERK.RAW to role P01_LOADER;
grant usage on schema P01_NORDWERK.RAW to role P01_DEVELOPER;
grant usage on schema P01_NORDWERK.RAW to role P01_TRANSFORMER;
grant select on all tables in schema P01_NORDWERK.RAW to role P01_DEVELOPER;
grant select on future tables in schema P01_NORDWERK.RAW to role P01_DEVELOPER;
grant select on all tables in schema P01_NORDWERK.RAW to role P01_TRANSFORMER;
grant select on future tables in schema P01_NORDWERK.RAW to role P01_TRANSFORMER;

-- OPS: pipeline audit log written by the loader, readable by dbt roles.
create schema if not exists P01_NORDWERK.OPS comment = 'Pipeline audit (load_raw)';
grant usage, create table on schema P01_NORDWERK.OPS to role P01_LOADER;
grant usage on schema P01_NORDWERK.OPS to role P01_DEVELOPER;
grant usage on schema P01_NORDWERK.OPS to role P01_TRANSFORMER;
grant select on future tables in schema P01_NORDWERK.OPS to role P01_DEVELOPER;
grant select on future tables in schema P01_NORDWERK.OPS to role P01_TRANSFORMER;

-- Dev and CI: developers create the DEV_* and CI_PR_* schemas.
grant create schema on database P01_NORDWERK to role P01_DEVELOPER;

-- 4. Prod schemas, owned by the transformer role ---------------------------------
create schema if not exists P01_NORDWERK.PROD_STAGING      comment = 'dbt prod: typed staging views';
create schema if not exists P01_NORDWERK.PROD_INTERMEDIATE comment = 'dbt prod: business logic views';
create schema if not exists P01_NORDWERK.PROD_MARTS        comment = 'dbt prod: dimensions, facts and scenario KPIs';
grant ownership on schema P01_NORDWERK.PROD_STAGING      to role P01_TRANSFORMER copy current grants;
grant ownership on schema P01_NORDWERK.PROD_INTERMEDIATE to role P01_TRANSFORMER copy current grants;
grant ownership on schema P01_NORDWERK.PROD_MARTS        to role P01_TRANSFORMER copy current grants;

-- Consumers see PROD_MARTS only, including tables dbt creates later.
grant usage on schema P01_NORDWERK.PROD_MARTS to role P01_REPORTER;
grant select on all tables in schema P01_NORDWERK.PROD_MARTS to role P01_REPORTER;
grant select on future tables in schema P01_NORDWERK.PROD_MARTS to role P01_REPORTER;
grant select on all views in schema P01_NORDWERK.PROD_MARTS to role P01_REPORTER;
grant select on future views in schema P01_NORDWERK.PROD_MARTS to role P01_REPORTER;

-- 5. Service user for GitHub Actions (key pair, no password) ---------------------
use role securityadmin;
create user if not exists P01_DBT_SVC
    type = service
    default_role = P01_TRANSFORMER
    default_warehouse = P01_TRANSFORM_WH
    rsa_public_key = '<PUBLIC_KEY>'
    comment = 'dbt CI and prod deploys from GitHub Actions';
grant role P01_TRANSFORMER to user P01_DBT_SVC;
grant role P01_DEVELOPER   to user P01_DBT_SVC;
grant role P01_LOADER      to user P01_DBT_SVC;
