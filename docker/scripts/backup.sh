#!/usr/bin/env sh
# Exit immediately on command error (-e) or unset variable (-u)
set -eu

# Generate a sortable UTC/local timestamp for the backup filename
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
# Define output path inside the mounted /backups volume
BACKUP_FILE="/backups/grocery_erp_${TIMESTAMP}.sql.gz"

# Log start of PostgreSQL logical dump
echo "Starting PostgreSQL backup to ${BACKUP_FILE}..."
# Stream SQL dump from pg_dump through gzip compression into the backup file
pg_dump -U "${POSTGRES_USER:-grocery_erp}" -d "${POSTGRES_DB:-grocery_erp}" | gzip > "${BACKUP_FILE}"
# Log successful completion and file path
echo "Backup completed: ${BACKUP_FILE}"
