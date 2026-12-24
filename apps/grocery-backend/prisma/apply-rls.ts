import * as fs from 'fs';
import * as path from 'path';
import { PrismaClient } from '@prisma/client';

/**
 * Applies PostgreSQL Row-Level Security (RLS) policies defined in prisma/rls.sql
 * without requiring an external `psql` CLI binary on Windows or Linux hosts.
 */
async function applyRls() {
  const prisma = new PrismaClient();
  const sqlPath = path.join(__dirname, 'rls.sql');
  const rawSql = fs.readFileSync(sqlPath, 'utf8');
  const statements = rawSql
    .split('-- STATEMENT')
    .map((block) => block.trim())
    .filter((block) => block.length > 0 && !block.startsWith('-- PostgreSQL'));

  try {
    for (const stmt of statements) {
      await prisma.$executeRawUnsafe(stmt);
    }
    console.log(`Applied ${statements.length} PostgreSQL RLS statements successfully.`);
  } finally {
    await prisma.$disconnect();
  }
}

applyRls().catch((err) => {
  console.error('Failed to apply PostgreSQL RLS policies:', err);
  process.exit(1);
});
