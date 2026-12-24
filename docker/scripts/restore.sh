#!/usr/bin/env sh
# Exit immediately on command error (-e) or unset variable (-u)
set -eu

# Validate that the caller passed a backup file path argument
if [ $# -lt 1 ]; then
  # Print CLI usage instructions and abort with non-zero status
  echo "Usage: $0 <backup_file.sql.gz>"
  exit 1
fi

# Capture target compressed SQL backup path
BACKUP_FILE="$1"
# Log start of restore operation
echo "Restoring PostgreSQL database from ${BACKUP_FILE}..."
# Decompress the gzip archive and pipe SQL statements into psql
gunzip -c "${BACKUP_FILE}" | psql -U "${POSTGRES_USER:-grocery_erp}" -d "${POSTGRES_DB:-grocery_erp}"
# Log successful completion
echo "Restore completed."
