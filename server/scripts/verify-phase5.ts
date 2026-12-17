import crypto from 'node:crypto';

import { Client } from 'pg';

import { env } from '../src/config/env';
import { getSupabaseAdminClient } from '../src/config/supabase';

function assert(condition: unknown, message: string): asserts condition {
  if (!condition) {
    throw new Error(message);
  }
}

interface IdRow {
  id: string;
}

interface OrderItemSnapshotRow {
  product_name_snapshot: string;
  unit_price_snapshot: string;
  line_total: string;
}

async function main(): Promise<void> {
  if (!env.DATABASE_URL) {
    throw new Error('DATABASE_URL is not configured in server/.env.');
  }

  const supabase = getSupabaseAdminClient();
  const { data: buckets, error: bucketError } = await supabase.storage.listBuckets();
  assert(!bucketError, `Unable to list storage buckets: ${bucketError?.message}`);
  assert(
    (buckets ?? []).some((bucket) => bucket.name === env.PRODUCT_IMAGE_BUCKET),
    `Storage bucket "${env.PRODUCT_IMAGE_BUCKET}" is missing. Run npm run storage:ensure.`,
  );

  const client = new Client({
    connectionString: env.DATABASE_URL,
    ssl: { rejectUnauthorized: false },
  });

  await client.connect();

  try {
    await client.query('BEGIN');

    const columns = await client.query<{ column_name: string }>(
      `SELECT column_name
         FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'products'
          AND column_name IN ('image_path', 'is_available')`,
    );
    assert(
      columns.rowCount === 2,
      'products.image_path and products.is_available must exist. Apply migration 0008 first.',
    );

    const admin = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'admin' AND is_active = true LIMIT 1",
    );
    const waiter = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'waiter' AND is_active = true LIMIT 1",
    );
    assert(admin.rowCount === 1, 'An active admin account is required.');
    assert(waiter.rowCount === 1, 'An active waiter account is required.');

    const suffix = crypto.randomUUID().slice(0, 8);
    const categoryName = `Phase5 Verify Category ${suffix}`;
    const productName = `Phase5 Verify Product ${suffix}`;
    const changedName = `${productName} Updated`;

    const category = await client.query<IdRow>(
      `INSERT INTO public.categories (name, department, created_by)
       VALUES ($1, 'bakery', $2)
       RETURNING id`,
      [categoryName, admin.rows[0].id],
    );
    const categoryId = category.rows[0].id;

    const product = await client.query<IdRow>(
      `INSERT INTO public.products (category_id, name, unit_price, created_by)
       VALUES ($1, $2, 120.00, $3)
       RETURNING id`,
      [categoryId, productName, admin.rows[0].id],
    );
    const productId = product.rows[0].id;

    const order = await client.query<IdRow>(
      `INSERT INTO public.orders (waiter_id, table_reference)
       VALUES ($1, 'phase5-verify')
       RETURNING id`,
      [waiter.rows[0].id],
    );
    const orderId = order.rows[0].id;

    const fulfillment = await client.query<IdRow>(
      `INSERT INTO public.order_fulfillments (order_id, department)
       VALUES ($1, 'bakery')
       RETURNING id`,
      [orderId],
    );
    const fulfillmentId = fulfillment.rows[0].id;

    const item = await client.query<IdRow>(
      `INSERT INTO public.order_items (
         order_id, fulfillment_id, product_id,
         product_name_snapshot, category_name_snapshot, department_snapshot,
         unit_of_measure_snapshot, unit_price_snapshot, quantity, line_total
       ) VALUES ($1, $2, $3, $4, $5, 'bakery', 'unit', 120.00, 1, 120.00)
       RETURNING id`,
      [orderId, fulfillmentId, productId, productName, categoryName],
    );
    const itemId = item.rows[0].id;

    await client.query(
      `UPDATE public.products
          SET unit_price = 140.00, name = $1, is_available = false
        WHERE id = $2`,
      [changedName, productId],
    );

    const snapshot = await client.query<OrderItemSnapshotRow>(
      `SELECT product_name_snapshot, unit_price_snapshot, line_total
         FROM public.order_items
        WHERE id = $1`,
      [itemId],
    );
    assert(snapshot.rowCount === 1, 'Historical order item disappeared.');
    assert(
      snapshot.rows[0].product_name_snapshot === productName,
      'Historical product name snapshot was rewritten.',
    );
    assert(
      Number(snapshot.rows[0].unit_price_snapshot) === 120,
      'Historical unit price snapshot was rewritten.',
    );
    assert(
      Number(snapshot.rows[0].line_total) === 120,
      'Historical line total was rewritten.',
    );

    await client.query('UPDATE public.products SET is_active = false WHERE id = $1', [
      productId,
    ]);

    const stillReadable = await client.query<IdRow>(
      'SELECT id FROM public.order_items WHERE id = $1',
      [itemId],
    );
    assert(
      stillReadable.rowCount === 1,
      'Deactivating a product removed its historical order item.',
    );

    console.log('Phase 5 verification passed:');
    console.log('- products.image_path and products.is_available exist');
    console.log(`- Storage bucket "${env.PRODUCT_IMAGE_BUCKET}" exists`);
    console.log('- Product price/name changes do not rewrite order item snapshots');
    console.log('- Deactivated products remain readable in historical order items');
    console.log('All verification data was rolled back (no business data persisted).');
  } finally {
    await client.query('ROLLBACK');
    await client.end();
  }
}

main().catch((error: unknown) => {
  console.error(
    'Phase 5 verification failed:',
    error instanceof Error ? error.message : error,
  );
  process.exitCode = 1;
});
