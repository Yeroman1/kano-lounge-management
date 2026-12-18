import crypto from 'node:crypto';

import { Client } from 'pg';

import { env } from '../src/config/env';

function assert(condition: unknown, message: string): asserts condition {
  if (!condition) {
    throw new Error(message);
  }
}

interface IdRow {
  id: string;
}

interface CreateOrderRow {
  created_order_id: string;
  was_created: boolean;
}

interface OrderRow {
  id: string;
  status: string;
  total_amount: string;
  table_reference: string | null;
  collected_at: string | null;
  served_at: string | null;
  cancelled_at: string | null;
}

interface FulfillmentRow {
  department: string;
  status: string;
  handled_by: string | null;
}

interface ItemRow {
  product_name_snapshot: string;
  unit_price_snapshot: string;
  quantity: string;
  line_total: string;
  item_note: string | null;
  item_status: string;
}

async function expectFailure(
  client: Client,
  sql: string,
  params: unknown[],
  messagePart: string,
): Promise<void> {
  await client.query('SAVEPOINT expected_failure');
  let failure: unknown = null;

  try {
    await client.query(sql, params);
  } catch (error) {
    failure = error;
  }

  await client.query('ROLLBACK TO SAVEPOINT expected_failure');
  await client.query('RELEASE SAVEPOINT expected_failure');

  assert(failure instanceof Error, `Expected failure: ${messagePart}`);
  assert(
    failure.message.includes(messagePart),
    `Expected "${messagePart}" but received "${failure.message}".`,
  );
}

async function main(): Promise<void> {
  if (!env.DATABASE_URL) {
    throw new Error('DATABASE_URL is not configured in server/.env.');
  }

  const client = new Client({
    connectionString: env.DATABASE_URL,
    ssl: { rejectUnauthorized: false },
  });

  await client.connect();

  try {
    await client.query('BEGIN');

    const admin = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'admin' AND is_active = true LIMIT 1",
    );
    const waiter = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'waiter' AND is_active = true LIMIT 1",
    );
    const bakeryCashier = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'bakery_cashier' AND is_active = true LIMIT 1",
    );
    const drinksCashier = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'drinks_cashier' AND is_active = true LIMIT 1",
    );
    assert(admin.rowCount === 1, 'An active admin account is required.');
    assert(waiter.rowCount === 1, 'An active waiter account is required.');
    assert(
      bakeryCashier.rowCount === 1,
      'An active bakery cashier account is required (run demo:provision).',
    );
    assert(
      drinksCashier.rowCount === 1,
      'An active drinks cashier account is required (run demo:provision).',
    );

    const adminId = admin.rows[0].id;
    const waiterId = waiter.rows[0].id;
    const bakeryCashierId = bakeryCashier.rows[0].id;
    const drinksCashierId = drinksCashier.rows[0].id;

    const columns = await client.query<{ table_name: string; column_name: string }>(
      `SELECT table_name, column_name
         FROM information_schema.columns
        WHERE table_schema = 'public'
          AND (
            (table_name = 'orders' AND column_name IN ('idempotency_key', 'collected_at'))
            OR (table_name = 'order_items' AND column_name = 'item_note')
          )`,
    );
    assert(
      columns.rowCount === 3,
      'Phase 7 order columns are missing. Apply migration 0012 first.',
    );

    const triggers = await client.query<{ tgname: string }>(
      `SELECT tgname
         FROM pg_trigger
        WHERE tgname IN (
            'trg_order_fulfillments_sync_order_status',
            'trg_fulfillments_sync_item_status',
            'trg_order_items_validate_snapshot'
          )
          AND NOT tgisinternal`,
    );
    assert(
      triggers.rowCount === 3,
      'Phase 7 order, item sync, or snapshot triggers are missing. Apply migration 0013.',
    );

    const functionPrivileges = await client.query<{ allowed: boolean }>(
      `SELECT
         has_function_privilege(
           'authenticated',
           'public.create_customer_order(uuid,text,text,text,jsonb)',
           'EXECUTE'
         ) AS allowed`,
    );
    assert(
      functionPrivileges.rows[0].allowed === false,
      'Authenticated clients must not execute order creation directly.',
    );

    for (const signature of [
      'public.advance_department_fulfillment(uuid,text,uuid,text)',
      'public.cancel_customer_order(uuid,uuid,text)',
    ]) {
      const privilege = await client.query<{ allowed: boolean }>(
        `SELECT has_function_privilege('authenticated', $1, 'EXECUTE') AS allowed`,
        [signature],
      );
      assert(
        privilege.rows[0].allowed === false,
        `Authenticated clients must not execute ${signature} directly.`,
      );
    }

    const suffix = crypto.randomUUID().slice(0, 8);
    const bakeryCategory = await client.query<IdRow>(
      `INSERT INTO public.categories (name, department, created_by)
       VALUES ($1, 'bakery', $2)
       RETURNING id`,
      [`Phase7 Bakery ${suffix}`, adminId],
    );
    const drinksCategory = await client.query<IdRow>(
      `INSERT INTO public.categories (name, department, created_by)
       VALUES ($1, 'drinks', $2)
       RETURNING id`,
      [`Phase7 Drinks ${suffix}`, adminId],
    );

    const bakeryProduct = await client.query<IdRow>(
      `INSERT INTO public.products (
         category_id, name, unit_price, unit_of_measure, created_by
       ) VALUES ($1, $2, 35.50, 'unit', $3)
       RETURNING id`,
      [bakeryCategory.rows[0].id, `Phase7 Bread ${suffix}`, adminId],
    );
    const drinksProduct = await client.query<IdRow>(
      `INSERT INTO public.products (
         category_id, name, unit_price, unit_of_measure, created_by
       ) VALUES ($1, $2, 20.00, 'glass', $3)
       RETURNING id`,
      [drinksCategory.rows[0].id, `Phase7 Juice ${suffix}`, adminId],
    );

    const bakeryProductId = bakeryProduct.rows[0].id;
    const drinksProductId = drinksProduct.rows[0].id;

    const mixedItems = [
      {
        product_id: bakeryProductId,
        product_name: `Phase7 Bread ${suffix}`,
        category_name: `Phase7 Bakery ${suffix}`,
        department: 'bakery',
        unit_of_measure: 'unit',
        unit_price: 35.5,
        quantity: 2,
        item_note: 'Warm',
      },
      {
        product_id: drinksProductId,
        product_name: `Phase7 Juice ${suffix}`,
        category_name: `Phase7 Drinks ${suffix}`,
        department: 'drinks',
        unit_of_measure: 'glass',
        unit_price: 20,
        quantity: 1,
        item_note: null,
      },
    ];

    const idempotencyKey = `phase7-${crypto.randomUUID()}`;
    const created = await client.query<CreateOrderRow>(
      `SELECT * FROM public.create_customer_order($1, $2, 'Table 4', 'No cutlery', $3::jsonb)`,
      [waiterId, idempotencyKey, JSON.stringify(mixedItems)],
    );
    const orderId = created.rows[0].created_order_id;
    assert(created.rows[0].was_created === true, 'Order was not created.');

    const order = await client.query<OrderRow>(
      `SELECT id, status, total_amount, table_reference, collected_at, served_at, cancelled_at
         FROM public.orders WHERE id = $1`,
      [orderId],
    );
    assert(order.rows[0].status === 'open', 'New order must start open.');
    assert(
      Number(order.rows[0].total_amount) === 91,
      'Order total must use snapshot line totals.',
    );
    assert(
      order.rows[0].table_reference === 'Table 4',
      'Table reference was not stored.',
    );

    const fulfillments = await client.query<FulfillmentRow>(
      `SELECT department, status, handled_by
         FROM public.order_fulfillments
        WHERE order_id = $1 ORDER BY department`,
      [orderId],
    );
    assert(fulfillments.rowCount === 2, 'Order must split into two departments.');
    assert(
      fulfillments.rows.every((row) => row.status === 'pending'),
      'New fulfillments must start pending.',
    );

    const storedItems = await client.query<ItemRow>(
      `SELECT product_name_snapshot, unit_price_snapshot, quantity, line_total, item_note, item_status
         FROM public.order_items WHERE order_id = $1 ORDER BY product_name_snapshot`,
      [orderId],
    );
    assert(storedItems.rowCount === 2, 'Order items were not stored.');
    assert(
      storedItems.rows.some(
        (row) =>
          row.product_name_snapshot.startsWith('Phase7 Bread') &&
          Number(row.unit_price_snapshot) === 35.5 &&
          Number(row.quantity) === 2 &&
          Number(row.line_total) === 71 &&
          row.item_note === 'Warm' &&
          row.item_status === 'pending',
      ),
      'Bakery snapshot, item note, or item status is incorrect.',
    );

    const duplicate = await client.query<CreateOrderRow>(
      `SELECT * FROM public.create_customer_order($1, $2, 'Table 4', 'No cutlery', $3::jsonb)`,
      [waiterId, idempotencyKey, JSON.stringify(mixedItems)],
    );
    assert(
      duplicate.rows[0].created_order_id === orderId &&
        duplicate.rows[0].was_created === false,
      'Idempotent retry must return the original order.',
    );

    const orderCount = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.orders
        WHERE waiter_id = $1 AND idempotency_key = $2`,
      [waiterId, idempotencyKey],
    );
    assert(orderCount.rows[0].count === '1', 'Duplicate order was created.');

    // Bakery-only and drinks-only orders must still produce one order and one
    // department fulfillment each.
    const bakeryOnlyKey = `phase7-bakery-${crypto.randomUUID()}`;
    const bakeryOnly = await client.query<CreateOrderRow>(
      `SELECT * FROM public.create_customer_order($1, $2, 'Table 5', null, $3::jsonb)`,
      [
        waiterId,
        bakeryOnlyKey,
        JSON.stringify([{ ...mixedItems[0], item_note: null }]),
      ],
    );
    const bakeryOnlyFulfillments = await client.query<FulfillmentRow>(
      `SELECT department, status, handled_by FROM public.order_fulfillments
        WHERE order_id = $1`,
      [bakeryOnly.rows[0].created_order_id],
    );
    assert(
      bakeryOnlyFulfillments.rowCount === 1 &&
        bakeryOnlyFulfillments.rows[0].department === 'bakery',
      'Bakery-only order must create only a bakery fulfillment.',
    );

    const drinksOnlyKey = `phase7-drinks-${crypto.randomUUID()}`;
    const drinksOnly = await client.query<CreateOrderRow>(
      `SELECT * FROM public.create_customer_order($1, $2, 'Table 6', null, $3::jsonb)`,
      [
        waiterId,
        drinksOnlyKey,
        JSON.stringify([{ ...mixedItems[1], item_note: null }]),
      ],
    );
    const drinksOnlyFulfillments = await client.query<FulfillmentRow>(
      `SELECT department, status, handled_by FROM public.order_fulfillments
        WHERE order_id = $1`,
      [drinksOnly.rows[0].created_order_id],
    );
    assert(
      drinksOnlyFulfillments.rowCount === 1 &&
        drinksOnlyFulfillments.rows[0].department === 'drinks',
      'Drinks-only order must create only a drinks fulfillment.',
    );

    // A cancellation order and a post-preparation cancellation candidate are
    // created before product prices are changed.
    const cancelKey = `phase7-cancel-${crypto.randomUUID()}`;
    const cancellable = await client.query<CreateOrderRow>(
      `SELECT * FROM public.create_customer_order($1, $2, 'Table 7', null, $3::jsonb)`,
      [
        waiterId,
        cancelKey,
        JSON.stringify([{ ...mixedItems[0], item_note: null }]),
      ],
    );
    const cancelOrderId = cancellable.rows[0].created_order_id;

    const postPrepKey = `phase7-postprep-${crypto.randomUUID()}`;
    const postPrepCandidate = await client.query<CreateOrderRow>(
      `SELECT * FROM public.create_customer_order($1, $2, 'Table 8', null, $3::jsonb)`,
      [
        waiterId,
        postPrepKey,
        JSON.stringify([{ ...mixedItems[1], item_note: null }]),
      ],
    );
    const postPrepOrderId = postPrepCandidate.rows[0].created_order_id;

    // Inactive products must be rejected by the snapshot guard.
    await client.query(
      `UPDATE public.products SET is_active = false WHERE id = $1`,
      [bakeryProductId],
    );
    const inactiveKey = `phase7-inactive-${crypto.randomUUID()}`;
    await expectFailure(
      client,
      `SELECT public.create_customer_order($1, $2, 'Table 9', null, $3::jsonb)`,
      [waiterId, inactiveKey, JSON.stringify([mixedItems[0]])],
      'no longer available',
    );
    const inactiveOrder = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.orders
        WHERE waiter_id = $1 AND idempotency_key = $2`,
      [waiterId, inactiveKey],
    );
    assert(
      inactiveOrder.rows[0].count === '0',
      'An inactive product must not create an order.',
    );
    await client.query(
      `UPDATE public.products SET is_active = true WHERE id = $1`,
      [bakeryProductId],
    );

    // Historical snapshots must not follow later product edits.
    await client.query(
      `UPDATE public.products
          SET name = $1, unit_price = 99.99
        WHERE id = $2`,
      [`Phase7 Changed ${suffix}`, bakeryProductId],
    );
    const unchangedSnapshots = await client.query<ItemRow>(
      `SELECT product_name_snapshot, unit_price_snapshot, quantity, line_total, item_note, item_status
         FROM public.order_items WHERE order_id = $1 ORDER BY product_name_snapshot`,
      [orderId],
    );
    assert(
      unchangedSnapshots.rows.some(
        (row) =>
          row.product_name_snapshot === `Phase7 Bread ${suffix}` &&
          Number(row.unit_price_snapshot) === 35.5,
      ),
      'Order source snapshots changed after a menu update.',
    );

    await expectFailure(
      client,
      `SELECT public.collect_customer_order($1, $2)`,
      [orderId, waiterId],
      'Order must be ready before collection.',
    );

    await expectFailure(
      client,
      `SELECT public.collect_customer_order($1, $2)`,
      [orderId, adminId],
      'You can only update your own orders.',
    );

    // Wrong cashier and invalid transitions are rejected.
    await expectFailure(
      client,
      `SELECT public.advance_department_fulfillment($1, 'bakery', $2, 'preparing')`,
      [orderId, drinksCashierId],
      'You can only update your own department.',
    );

    await expectFailure(
      client,
      `SELECT public.advance_department_fulfillment($1, 'bakery', $2, 'ready')`,
      [orderId, bakeryCashierId],
      'Invalid fulfillment status transition.',
    );

    // Bakery progresses independently while drinks remain pending.
    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'bakery', $2, 'preparing')`,
      [orderId, bakeryCashierId],
    );

    const bakeryPreparing = await client.query<OrderRow>(
      `SELECT id, status FROM public.orders WHERE id = $1`,
      [orderId],
    );
    assert(
      bakeryPreparing.rows[0].status === 'in_progress',
      'One preparing department must move the order to in_progress.',
    );

    const itemStatuses = await client.query<{
      department_snapshot: string;
      item_status: string;
      handled_by: string | null;
    }>(
      `SELECT i.department_snapshot, i.item_status, f.handled_by
         FROM public.order_items i
         JOIN public.order_fulfillments f ON f.id = i.fulfillment_id
        WHERE i.order_id = $1
        ORDER BY i.department_snapshot`,
      [orderId],
    );
    assert(
      itemStatuses.rows.find((row) => row.department_snapshot === 'bakery')
        ?.item_status === 'preparing' &&
        itemStatuses.rows.find((row) => row.department_snapshot === 'drinks')
          ?.item_status === 'pending',
      'Department item statuses must progress independently.',
    );
    assert(
      itemStatuses.rows.find((row) => row.department_snapshot === 'bakery')
        ?.handled_by === bakeryCashierId,
      'The bakery cashier was not recorded on the fulfillment.',
    );

    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'drinks', $2, 'preparing')`,
      [orderId, drinksCashierId],
    );

    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'bakery', $2, 'ready')`,
      [orderId, bakeryCashierId],
    );

    const partiallyReady = await client.query<OrderRow>(
      `SELECT id, status FROM public.orders WHERE id = $1`,
      [orderId],
    );
    assert(
      partiallyReady.rows[0].status === 'in_progress',
      'A partially ready order must remain in_progress.',
    );

    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'drinks', $2, 'ready')`,
      [orderId, drinksCashierId],
    );

    const fullyReady = await client.query<OrderRow>(
      `SELECT id, status FROM public.orders WHERE id = $1`,
      [orderId],
    );
    assert(
      fullyReady.rows[0].status === 'ready',
      'All-ready fulfillments must mark the order ready.',
    );

    const readyItemStatuses = await client.query<{ item_status: string }>(
      `SELECT item_status FROM public.order_items WHERE order_id = $1`,
      [orderId],
    );
    assert(
      readyItemStatuses.rows.every((row) => row.item_status === 'ready'),
      'All items must be ready once both departments are ready.',
    );

    await expectFailure(
      client,
      `SELECT public.advance_department_fulfillment($1, 'bakery', $2, 'preparing')`,
      [orderId, bakeryCashierId],
      'Invalid fulfillment status transition.',
    );

    const collected = await client.query<OrderRow>(
      `SELECT * FROM public.collect_customer_order($1, $2)`,
      [orderId, waiterId],
    );
    assert(
      collected.rows[0].status === 'collected' &&
        collected.rows[0].collected_at !== null,
      'Collection did not update the order.',
    );

    const served = await client.query<OrderRow>(
      `SELECT * FROM public.serve_customer_order($1, $2)`,
      [orderId, waiterId],
    );
    assert(
      served.rows[0].status === 'served' && served.rows[0].served_at !== null,
      'Serving did not update the order.',
    );

    const repeatedServe = await client.query<OrderRow>(
      `SELECT * FROM public.serve_customer_order($1, $2)`,
      [orderId, waiterId],
    );
    assert(
      repeatedServe.rows[0].status === 'served',
      'Repeated serving must be idempotent.',
    );

    // Cancellation is restricted to untouched, open orders.
    await expectFailure(
      client,
      `SELECT public.cancel_customer_order($1, $2, null)`,
      [cancelOrderId, adminId],
      'You can only update your own orders.',
    );

    const cancelled = await client.query<OrderRow>(
      `SELECT * FROM public.cancel_customer_order($1, $2, 'Customer left')`,
      [cancelOrderId, waiterId],
    );
    assert(
      cancelled.rows[0].status === 'cancelled' &&
        cancelled.rows[0].cancelled_at !== null,
      'Cancellation did not update the order.',
    );

    const cancelledFulfillments = await client.query<FulfillmentRow>(
      `SELECT department, status, handled_by FROM public.order_fulfillments
        WHERE order_id = $1`,
      [cancelOrderId],
    );
    assert(
      cancelledFulfillments.rows.every((row) => row.status === 'cancelled'),
      'Cancellation must cancel every fulfillment.',
    );

    const cancelledItems = await client.query<{ item_status: string }>(
      `SELECT item_status FROM public.order_items WHERE order_id = $1`,
      [cancelOrderId],
    );
    assert(
      cancelledItems.rows.every((row) => row.item_status === 'cancelled'),
      'Cancellation must cancel every item.',
    );

    const repeatedCancel = await client.query<OrderRow>(
      `SELECT * FROM public.cancel_customer_order($1, $2, null)`,
      [cancelOrderId, waiterId],
    );
    assert(
      repeatedCancel.rows[0].status === 'cancelled',
      'Repeated cancellation must be idempotent.',
    );

    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'drinks', $2, 'preparing')`,
      [postPrepOrderId, drinksCashierId],
    );

    await expectFailure(
      client,
      `SELECT public.cancel_customer_order($1, $2, null)`,
      [postPrepOrderId, waiterId],
      'Only open orders can be cancelled.',
    );

    // Phase 7 must never post ledger debits or stock movements.
    const ledgerCount = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.waiter_ledger_entries
        WHERE order_id = ANY($1::uuid[])`,
      [[orderId, bakeryOnly.rows[0].created_order_id, drinksOnly.rows[0].created_order_id, cancelOrderId, postPrepOrderId]],
    );
    assert(
      ledgerCount.rows[0].count === '0',
      'Phase 7 order lifecycle must not debit the waiter ledger.',
    );

    const movementCount = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.stock_movements
        WHERE reference_id = ANY($1::uuid[])`,
      [[orderId, bakeryOnly.rows[0].created_order_id, drinksOnly.rows[0].created_order_id, cancelOrderId, postPrepOrderId]],
    );
    assert(
      movementCount.rows[0].count === '0',
      'Phase 7 order lifecycle must not write stock movements.',
    );

    const publication = await client.query<{ exists: boolean }>(
      `SELECT EXISTS (
         SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime'
       ) AS exists`,
    );
    if (publication.rows[0].exists) {
      const realtimeTables = await client.query<{ tablename: string }>(
        `SELECT tablename
           FROM pg_publication_tables
          WHERE pubname = 'supabase_realtime'
            AND schemaname = 'public'
            AND tablename IN ('orders', 'order_fulfillments', 'order_items')`,
      );
      assert(
        realtimeTables.rowCount === 3,
        'Order tables must be included in the Supabase Realtime publication.',
      );
    } else {
      console.warn(
        'Supabase Realtime publication is not present; realtime publication check skipped.',
      );
    }

    console.log('Phase 7 verification passed:');
    console.log('- Idempotent creation stores one order and splits departments');
    console.log('- Bakery-only, drinks-only, and mixed orders route correctly');
    console.log('- Snapshot prices, totals, and item notes are persisted');
    console.log('- Inactive products are rejected by the database guard');
    console.log('- Snapshots stay unchanged after menu price/name updates');
    console.log('- Department statuses and item statuses progress independently');
    console.log('- Parent status aggregates to in_progress, ready, collected, served');
    console.log('- Cancellation is limited to untouched open orders');
    console.log('- No waiter ledger or stock movement rows are written');
    console.log('All verification data was rolled back (no business data persisted).');
  } finally {
    await client.query('ROLLBACK');
    await client.end();
  }
}

main().catch((error: unknown) => {
  console.error(
    'Phase 7 verification failed:',
    error instanceof Error ? error.message : error,
  );
  process.exitCode = 1;
});
