import fs from 'node:fs';
import path from 'node:path';

import { env } from '../src/config/env';
import {
  DEMO_ACCOUNTS,
  provisionDemoAccounts,
} from '../src/modules/employees/provisioning.service';

const OUTPUT_PATH = path.resolve(__dirname, '..', '.demo-accounts.local.json');

async function main(): Promise<void> {
  console.log(
    `Provisioning ${DEMO_ACCOUNTS.length} DEVELOPMENT-ONLY demo accounts against ${env.SUPABASE_URL}...`,
  );

  const provisioned = await provisionDemoAccounts();
  const generatedAt = new Date().toISOString();

  const payload = {
    warning:
      'DEVELOPMENT ONLY. These credentials must never be used in production, committed to Git, or shared outside local development.',
    generatedAt,
    environment: env.NODE_ENV,
    projectUrl: env.SUPABASE_URL,
    accounts: provisioned.map((account) => ({
      email: account.email,
      fullName: account.fullName,
      role: account.role,
      userId: account.userId,
      password: account.password,
      created: account.created,
    })),
  };

  fs.writeFileSync(OUTPUT_PATH, `${JSON.stringify(payload, null, 2)}\n`, {
    mode: 0o600,
  });

  console.table(
    provisioned.map((account) => ({
      email: account.email,
      role: account.role,
      created: account.created,
      userId: account.userId,
    })),
  );

  console.log(`\nWrote ${provisioned.length} credentials to: ${OUTPUT_PATH}`);
  console.log('Passwords are intentionally not printed. Read them from the file.');
  console.log('This file is gitignored and labeled development-only.');
}

main().catch((error: unknown) => {
  console.error('Demo provisioning failed:', error);
  process.exitCode = 1;
});
