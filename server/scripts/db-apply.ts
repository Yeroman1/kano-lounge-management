import fs from 'node:fs';
import path from 'node:path';

import { Client } from 'pg';

import { env } from '../src/config/env';

async function main(): Promise<void> {
  const requested = process.argv[2];
  if (!requested) {
    throw new Error('Usage: npm run db:apply -- <path-to-migration.sql>');
  }

  if (!env.DATABASE_URL) {
    throw new Error('DATABASE_URL is not configured in server/.env.');
  }

  const migrationPath = path.resolve(process.cwd(), requested);
  if (!fs.existsSync(migrationPath)) {
    throw new Error(`Migration file not found: ${migrationPath}`);
  }

  const sql = fs.readFileSync(migrationPath, 'utf8');
  if (!sql.trim()) {
    throw new Error(`Migration file is empty: ${migrationPath}`);
  }

  const client = new Client({
    connectionString: env.DATABASE_URL,
    ssl: { rejectUnauthorized: false },
  });

  await client.connect();
  console.log(`Applying ${path.basename(migrationPath)}...`);

  try {
    await client.query('BEGIN');
    await client.query(sql);
    await client.query('COMMIT');
    console.log('Migration applied successfully.');
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    await client.end();
  }
}

main().catch((error: unknown) => {
  console.error(
    'Migration failed:',
    error instanceof Error ? error.message : error,
  );
  process.exitCode = 1;
});
