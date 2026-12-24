-- PostgreSQL Row-Level Security (RLS) setup for Universal Grocery ERP
-- Executed idempotently via `npm run prisma:rls` (`prisma/apply-rls.ts`).

-- STATEMENT
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'grocery_erp_app') THEN
    CREATE ROLE grocery_erp_app NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS;
  END IF;
END
$$;

-- STATEMENT
GRANT USAGE ON SCHEMA public TO grocery_erp_app;

-- STATEMENT
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO grocery_erp_app;

-- STATEMENT
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO grocery_erp_app;

-- STATEMENT
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO grocery_erp_app;

-- STATEMENT
ALTER TABLE "Company" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "Company" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_company ON "Company";
-- STATEMENT
CREATE POLICY tenant_isolation_company ON "Company"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "Branch" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "Branch" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_branch ON "Branch";
-- STATEMENT
CREATE POLICY tenant_isolation_branch ON "Branch"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "Warehouse" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "Warehouse" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_warehouse ON "Warehouse";
-- STATEMENT
CREATE POLICY tenant_isolation_warehouse ON "Warehouse"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "Role" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "Role" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_role ON "Role";
-- STATEMENT
CREATE POLICY tenant_isolation_role ON "Role"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "User" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "User" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_user ON "User";
-- STATEMENT
CREATE POLICY tenant_isolation_user ON "User"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "TenantSubscription" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "TenantSubscription" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_tenant_subscription ON "TenantSubscription";
-- STATEMENT
CREATE POLICY tenant_isolation_tenant_subscription ON "TenantSubscription"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "TenantMembership" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "TenantMembership" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_tenant_membership ON "TenantMembership";
-- STATEMENT
CREATE POLICY tenant_isolation_tenant_membership ON "TenantMembership"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "Session" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "Session" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_session ON "Session";
-- STATEMENT
CREATE POLICY tenant_isolation_session ON "Session"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "PasswordResetToken" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "PasswordResetToken" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_password_reset_token ON "PasswordResetToken";
-- STATEMENT
CREATE POLICY tenant_isolation_password_reset_token ON "PasswordResetToken"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "AuditLog" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "AuditLog" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_audit_log ON "AuditLog";
-- STATEMENT
CREATE POLICY tenant_isolation_audit_log ON "AuditLog"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));


-- STATEMENT
ALTER TABLE "Category" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "Category" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_category ON "Category";
-- STATEMENT
CREATE POLICY tenant_isolation_category ON "Category"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "Brand" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "Brand" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_brand ON "Brand";
-- STATEMENT
CREATE POLICY tenant_isolation_brand ON "Brand"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "Unit" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "Unit" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_unit ON "Unit";
-- STATEMENT
CREATE POLICY tenant_isolation_unit ON "Unit"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "Product" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "Product" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_product ON "Product";
-- STATEMENT
CREATE POLICY tenant_isolation_product ON "Product"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));


-- STATEMENT
ALTER TABLE "DeletedKey" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "DeletedKey" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_deleted_key ON "DeletedKey";
-- STATEMENT
CREATE POLICY tenant_isolation_deleted_key ON "DeletedKey"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "OutboxEvent" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "OutboxEvent" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_outbox_event ON "OutboxEvent";
-- STATEMENT
CREATE POLICY tenant_isolation_outbox_event ON "OutboxEvent"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "InboxEvent" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "InboxEvent" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_inbox_event ON "InboxEvent";
-- STATEMENT
CREATE POLICY tenant_isolation_inbox_event ON "InboxEvent"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "SyncConflict" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "SyncConflict" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_sync_conflict ON "SyncConflict";
-- STATEMENT
CREATE POLICY tenant_isolation_sync_conflict ON "SyncConflict"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "Notification" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "Notification" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_notification ON "Notification";
-- STATEMENT
CREATE POLICY tenant_isolation_notification ON "Notification"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));

-- STATEMENT
ALTER TABLE "BackupRecord" ENABLE ROW LEVEL SECURITY;
-- STATEMENT
ALTER TABLE "BackupRecord" FORCE ROW LEVEL SECURITY;
-- STATEMENT
DROP POLICY IF EXISTS tenant_isolation_backup_record ON "BackupRecord";
-- STATEMENT
CREATE POLICY tenant_isolation_backup_record ON "BackupRecord"
  USING ("tenantId"::text = current_setting('app.current_tenant_id', true))
  WITH CHECK ("tenantId"::text = current_setting('app.current_tenant_id', true));
