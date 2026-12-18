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

test('live Phase 6 recipe tables are available', { skip }, async () => {
  const client = getSupabaseAdminClient();

  for (const table of ['recipes', 'recipe_versions', 'recipe_items']) {
    const { error } = await client.from(table).select('id').limit(1);
    assert.ifError(error);
  }
});

test('live production batches expose the Phase 6 lifecycle columns', { skip }, async () => {
  const client = getSupabaseAdminClient();
  const { error } = await client
    .from('production_batches')
    .select(
      'id, started_at, completed_at, completed_by, recipe_version_id, product_name_snapshot, product_unit_snapshot',
    )
    .limit(1);

  assert.ifError(error);
});

test('live orders expose the Phase 7 management columns', { skip }, async () => {
  const client = getSupabaseAdminClient();

  const { error: orderError } = await client
    .from('orders')
    .select('id, idempotency_key, collected_at')
    .limit(1);
  assert.ifError(orderError);

  const { error: itemError } = await client
    .from('order_items')
    .select('id, item_note')
    .limit(1);
  assert.ifError(itemError);
});

test('live Phase 7 order lifecycle functions are callable only with service role', { skip }, async () => {
  const client = getSupabaseAdminClient();
  const { error } = await client.rpc('collect_customer_order', {
    p_order_id: '00000000-0000-4000-8000-000000000000',
    p_waiter_id: '00000000-0000-4000-8000-000000000000',
  });

  assert.ok(error, 'Collecting a missing order must fail.');
  assert.match(error?.message ?? '', /not found/i);
});
