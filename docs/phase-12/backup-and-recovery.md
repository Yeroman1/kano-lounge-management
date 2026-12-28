# Phase 12: Backup and Recovery Guide

## 1. Supabase PostgreSQL Backups

- **Managed Automated Backups:** Enable Supabase Daily Backups (or Point-in-Time Recovery / PITR on Pro plans) in the Supabase Dashboard (`Database -> Backups`).
- **Pre-Migration Logical Dump (`pg_dump`):** Before applying schema migrations or maintenance scripts in production, take a logical snapshot:
  ```powershell
  pg_dump "$env:DATABASE_URL" --format=custom --no-owner --no-acl --file="kano_backup_$(Get-Date -Format yyyyMMdd_HHmmss).dump"
  ```
- **Storage Bucket (`product-images`):** Product images live in Supabase Storage (`product-images`). Keep source menu images backed up alongside database dumps if recreating an environment from scratch.

## 2. Recovery Procedure

1. **Logical Restore:**
   ```powershell
   pg_restore --dbname="$env:DATABASE_URL" --clean --if-exists --no-owner --no-acl kano_backup_YYYYMMDD_HHMMSS.dump
   ```
2. **PITR Restore (Supabase Dashboard):** Select the target timestamp prior to an incident under `Database -> Backups -> Point in Time`.
3. **Post-Restore Checks:**
   - Verify `SELECT COUNT(*) FROM public.users WHERE is_active = true;`
   - Verify `npm run phase8:verify`, `npm run phase9:verify`, `npm run phase10:verify`, and `npm run phase11:verify` (all wrap writes in `BEGIN ... ROLLBACK`).
   - Verify `/api/v1/health` returns `supabaseConfigured: true`.
