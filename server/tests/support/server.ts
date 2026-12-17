import { once } from 'node:events';
import { AddressInfo } from 'node:net';
import type { Express } from 'express';
import { EmployeeProfile } from '../../src/modules/auth/auth.service';

export async function withServer(
  app: Express,
  fn: (baseUrl: string) => Promise<void>,
): Promise<void> {
  const server = app.listen(0);
  await once(server, 'listening');

  try {
    const { port } = server.address() as AddressInfo;
    await fn(`http://127.0.0.1:${port}`);
  } finally {
    await new Promise<void>((resolve, reject) => {
      server.close((err) => (err ? reject(err) : resolve()));
    });
  }
}

export function makeProfile(
  overrides: Partial<EmployeeProfile> = {},
): EmployeeProfile {
  const now = new Date().toISOString();
  return {
    id: '11111111-1111-4111-8111-111111111111',
    fullName: 'Test User',
    email: 'test@kano.local',
    phone: null,
    role: 'admin',
    isActive: true,
    createdAt: now,
    updatedAt: now,
    ...overrides,
  };
}
