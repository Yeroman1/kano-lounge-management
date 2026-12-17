import assert from 'node:assert/strict';
import test from 'node:test';
import { env, isSupabaseConfigured } from '../../src/config/env';
import { getSupabaseAdminClient } from '../../src/config/supabase';
import { loadProfile, verifyAccessToken } from '../../src/modules/auth/auth.service';
import { AppError } from '../../src/utils/appError';

/**
 * Live Supabase checks. These are read-only and skipped unless real Supabase
 * credentials and applied migrations are available in server/.env.
 *
 * They intentionally never create auth users or business records.
 */
const skip = isSupabaseConfigured()
  ? false
  : 'Supabase credentials are not configured (server/.env).';

test('live Supabase rejects a malformed access token', { skip }, async () => {
  await assert.rejects(
    () => verifyAccessToken('definitely-not-a-valid-jwt'),
    (error: unknown) =>
      error instanceof AppError && error.code === 'INVALID_TOKEN',
  );
});

test('live Supabase returns no profile for an unknown user id', { skip }, async () => {
  const profile = await loadProfile('00000000-0000-4000-8000-000000000000');
  assert.equal(profile, null);
});

test('live products expose Phase 5 media and availability columns', { skip }, async () => {
  const client = getSupabaseAdminClient();
  const { error } = await client
    .from('products')
    .select('id, image_path, is_available')
    .limit(1);

  assert.ifError(error);
});

test('live product image bucket is configured', { skip }, async () => {
  const client = getSupabaseAdminClient();
  const { data, error } = await client.storage.listBuckets();

  assert.ifError(error);
  assert.ok(
    (data ?? []).some((bucket) => bucket.name === env.PRODUCT_IMAGE_BUCKET),
    `Bucket "${env.PRODUCT_IMAGE_BUCKET}" must exist.`,
  );
});
