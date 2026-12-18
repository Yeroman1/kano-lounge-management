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

interface FulfillmentRow {
  id: string;
  department: string;
  status: string;
  handled_by: string | null;
}

interface ItemRow {
  id: string;
  fulfillment_id: string;
  product_name_snapshot: string;
  quantity: string;
  issued_quantity: string;
  item_status: string;
}

interface IssueResult {
  issueId: string;
  orderId: string;
  fulfillmentId: string;
  department: string;
  totalAmount: string | number;
  currency: string;
  fulfillmentStatus: string;
  idempotent: boolean;
}

function makeItem(input: {
  productId: string;
  name: string;
  category: string;
  department: 'bakery' | 'drinks';
  unit: string;
  price: number;
  quantity: number;
}) {
  return {
    product_id: input.productId,
    product_name: input.name,
    category_name: input.category,
    department: input.department,
    unit_of_measure: input.unit,
    unit_price: input.price,
    quantity: input.quantity,
    item_note: null,
  };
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

    const schema = await client.query<{
      issued_column: string | null;
      index_name: string | null;
    }>(
      `SELECT
         (SELECT column_name
            FROM information_schema.columns
           WHERE table_schema = 'public'
             AND table_name = 'order_items'
             AND column_name = 'issued_quantity') AS issued_column,
         (SELECT indexname
            FROM pg_indexes
           WHERE schemaname = 'public'
             AND tablename = 'order_items'
             AND indexname = 'idx_order_items_fulfillment_status') AS index_name`,
    );
    assert(
      schema.rows[0].issued_column === 'issued_quantity',
      'Phase 8 issued quantity column is missing. Apply migration 0014.',
    );
    assert(
      schema.rows[0].index_name === 'idx_order_items_fulfillment_status',
      'Phase 8 item status index is missing. Apply migration 0016.',
    );

    for (const signature of [
      'public.issue_department_fulfillment(uuid,text,uuid,text,jsonb)',
      'public.update_department_item_status(uuid,text,uuid,uuid,text)',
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
       VALUES ($1, 'bakery', $2) RETURNING id`,
      [`Phase8 Bakery ${suffix}`, adminId],
    );
    const drinksCategory = await client.query<IdRow>(
      `INSERT INTO public.categories (name, department, created_by)
       VALUES ($1, 'drinks', $2) RETURNING id`,
      [`Phase8 Drinks ${suffix}`, adminId],
    );

    const bakeryProduct = await client.query<IdRow>(
      `INSERT INTO public.products (
         category_id, name, unit_price, unit_of_measure,
         track_finished_stock, created_by
       ) VALUES ($1, $2, 35.00, 'unit', true, $3)
       RETURNING id`,
      [bakeryCategory.rows[0].id, `Phase8 Bread ${suffix}`, adminId],
    );
    const drinksWithRecipe = await client.query<IdRow>(
      `INSERT INTO public.products (
         category_id, name, unit_price, unit_of_measure, created_by
       ) VALUES ($1, $2, 25.00, 'glass', $3)
       RETURNING id`,
      [drinksCategory.rows[0].id, `Phase8 Juice ${suffix}`, adminId],
    );
    const drinksWithoutRecipe = await client.query<IdRow>(
      `INSERT INTO public.products (
         category_id, name, unit_price, unit_of_measure, created_by
       ) VALUES ($1, $2, 30.00, 'cup', $3)
       RETURNING id`,
      [drinksCategory.rows[0].id, `Phase8 Tea ${suffix}`, adminId],
    );

    const bakeryProductId = bakeryProduct.rows[0].id;
    const juiceProductId = drinksWithRecipe.rows[0].id;
    const teaProductId = drinksWithoutRecipe.rows[0].id;

    await client.query(
      `INSERT INTO public.product_stock (product_id, quantity_on_hand)
       VALUES ($1, 10)`,
      [bakeryProductId],
    );

    const ingredient = await client.query<IdRow>(
      `INSERT INTO public.ingredients (
         name, department_scope, unit_of_measure, created_by
       ) VALUES ($1, 'drinks', 'liter', $2)
       RETURNING id`,
      [`Phase8 Milk ${suffix}`, adminId],
    );
    const ingredientId = ingredient.rows[0].id;

    await client.query(
      `UPDATE public.ingredient_stock
          SET quantity_on_hand = 100
        WHERE ingredient_id = $1`,
      [ingredientId],
    );

    const recipe = await client.query<IdRow>(
      `INSERT INTO public.recipes (product_id, name, created_by)
       VALUES ($1, $2, $3) RETURNING id`,
      [juiceProductId, `Phase8 Juice Recipe ${suffix}`, adminId],
    );
    const version = await client.query<IdRow>(
      `INSERT INTO public.recipe_versions (
         recipe_id, version_number, status, created_by, activated_at
       ) VALUES ($1, 1, 'active', $2, now())
       RETURNING id`,
      [recipe.rows[0].id, adminId],
    );
    await client.query(
      `INSERT INTO public.recipe_items (recipe_version_id, ingredient_id, quantity)
       VALUES ($1, $2, 0.2)`,
      [version.rows[0].id, ingredientId],
    );

    const mixedItems = [
      makeItem({
        productId: bakeryProductId,
        name: `Phase8 Bread ${suffix}`,
        category: `Phase8 Bakery ${suffix}`,
        department: 'bakery',
        unit: 'unit',
        price: 35,
        quantity: 2,
      }),
      makeItem({
        productId: juiceProductId,
        name: `Phase8 Juice ${suffix}`,
        category: `Phase8 Drinks ${suffix}`,
        department: 'drinks',
        unit: 'glass',
        price: 25,
        quantity: 1,
      }),
      makeItem({
        productId: teaProductId,
        name: `Phase8 Tea ${suffix}`,
        category: `Phase8 Drinks ${suffix}`,
        department: 'drinks',
        unit: 'cup',
        price: 30,
        quantity: 1,
      }),
    ];

    const orderKey = `phase8-${crypto.randomUUID()}`;
    const created = await client.query<CreateOrderRow>(
      `SELECT * FROM public.create_customer_order($1, $2, 'Table 8', null, $3::jsonb)`,
      [waiterId, orderKey, JSON.stringify(mixedItems)],
    );
    const orderId = created.rows[0].created_order_id;
    assert(created.rows[0].was_created === true, 'Order was not created.');

    const fulfillments = await client.query<FulfillmentRow>(
      `SELECT id, department, status, handled_by
         FROM public.order_fulfillments
        WHERE order_id = $1`,
      [orderId],
    );
    const bakeryFulfillment = fulfillments.rows.find(
      (row) => row.department === 'bakery',
    );
    const drinksFulfillment = fulfillments.rows.find(
      (row) => row.department === 'drinks',
    );
    assert(bakeryFulfillment, 'Bakery fulfillment was not created.');
    assert(drinksFulfillment, 'Drinks fulfillment was not created.');

    const drinksItems = await client.query<ItemRow>(
      `SELECT id, fulfillment_id, product_name_snapshot, quantity,
              issued_quantity, item_status
         FROM public.order_items
        WHERE fulfillment_id = $1
        ORDER BY product_name_snapshot`,
      [drinksFulfillment.id],
    );
    assert(drinksItems.rowCount === 2, 'Drinks order must have two items.');

    const juiceItem = drinksItems.rows.find((row) =>
      row.product_name_snapshot.startsWith('Phase8 Juice'),
    );
    const teaItem = drinksItems.rows.find((row) =>
      row.product_name_snapshot.startsWith('Phase8 Tea'),
    );
    assert(juiceItem && teaItem, 'Drinks item snapshots are missing.');

    await expectFailure(
      client,
      `SELECT public.update_department_item_status($1, 'drinks', $2, $3, 'preparing')`,
      [orderId, juiceItem.id, bakeryCashierId],
      'Only the drinks cashier can update drink items.',
    );

    await client.query(
      `SELECT public.update_department_item_status($1, 'drinks', $2, $3, 'preparing')`,
      [orderId, juiceItem.id, drinksCashierId],
    );

    const afterFirst = await client.query<ItemRow>(
      `SELECT id, fulfillment_id, product_name_snapshot, quantity,
              issued_quantity, item_status
         FROM public.order_items
        WHERE fulfillment_id = $1
        ORDER BY product_name_snapshot`,
      [drinksFulfillment.id],
    );
    assert(
      afterFirst.rows.find((row) => row.id === juiceItem.id)?.item_status ===
        'preparing',
      'The juice item was not moved to preparing.',
    );
    assert(
      afterFirst.rows.find((row) => row.id === teaItem.id)?.item_status ===
        'pending',
      'The tea item must remain pending.',
    );

    const fulfillmentAfterFirst = await client.query<FulfillmentRow>(
      `SELECT id, department, status, handled_by
         FROM public.order_fulfillments WHERE id = $1`,
      [drinksFulfillment.id],
    );
    assert(
      fulfillmentAfterFirst.rows[0].status === 'preparing' &&
        fulfillmentAfterFirst.rows[0].handled_by === drinksCashierId,
      'Drinks fulfillment was not derived as preparing.',
    );

    await client.query(
      `SELECT public.update_department_item_status($1, 'drinks', $2, $3, 'ready')`,
      [orderId, juiceItem.id, drinksCashierId],
    );

    const stockWhilePending = await client.query<{ quantity_on_hand: string }>(
      `SELECT quantity_on_hand FROM public.ingredient_stock WHERE ingredient_id = $1`,
      [ingredientId],
    );
    assert(
      Number(stockWhilePending.rows[0].quantity_on_hand) === 100,
      'Ingredients must not be consumed while another drink is pending.',
    );

    await expectFailure(
      client,
      `SELECT public.update_department_item_status($1, 'drinks', $2, $3, 'preparing')`,
      [orderId, juiceItem.id, drinksCashierId],
      'Invalid item status transition.',
    );
    await expectFailure(
      client,
      `SELECT public.update_department_item_status($1, 'drinks', $2, $3, 'ready')`,
      [orderId, teaItem.id, drinksCashierId],
      'Invalid item status transition.',
    );

    await client.query(
      `SELECT public.update_department_item_status($1, 'drinks', $2, $3, 'preparing')`,
      [orderId, teaItem.id, drinksCashierId],
    );
    await client.query(
      `SELECT public.update_department_item_status($1, 'drinks', $2, $3, 'ready')`,
      [orderId, teaItem.id, drinksCashierId],
    );

    const fulfilled = await client.query<FulfillmentRow>(
      `SELECT id, department, status, handled_by
         FROM public.order_fulfillments WHERE id = $1`,
      [drinksFulfillment.id],
    );
    assert(
      fulfilled.rows[0].status === 'ready',
      'All ready drinks items must derive a ready fulfillment.',
    );

    const stockAfterReady = await client.query<{ quantity_on_hand: string }>(
      `SELECT quantity_on_hand FROM public.ingredient_stock WHERE ingredient_id = $1`,
      [ingredientId],
    );
    assert(
      Number(stockAfterReady.rows[0].quantity_on_hand) === 99.8,
      'Ingredient consumption must use the active recipe quantity.',
    );

    const consumeMovements = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.stock_movements
        WHERE reference_type = 'order_fulfillment'
          AND reference_id = $1
          AND movement_type = 'ingredient_consume'`,
      [drinksFulfillment.id],
    );
    assert(
      consumeMovements.rows[0].count === '1',
      'Drinks ingredients must be consumed exactly once.',
    );

    const itemAudit = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.audit_logs
        WHERE action = 'drinks.item_status_changed'
          AND entity_id = ANY($1::uuid[])`,
      [[juiceItem.id, teaItem.id]],
    );
    assert(
      itemAudit.rows[0].count === '4',
      'Every item status transition must be audited.',
    );

    await client.query(
      `SELECT public.update_department_item_status($1, 'drinks', $2, $3, 'ready')`,
      [orderId, juiceItem.id, drinksCashierId],
    );
    const itemAuditReplay = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.audit_logs
        WHERE action = 'drinks.item_status_changed'
          AND entity_id = ANY($1::uuid[])`,
      [[juiceItem.id, teaItem.id]],
    );
    assert(
      itemAuditReplay.rows[0].count === '4',
      'Repeated item status updates must be idempotent.',
    );

    const drinksIssueKey = `phase8-drinks-${crypto.randomUUID()}`;
    const drinksIssue = await client.query<{ result: IssueResult }>(
      `SELECT public.issue_department_fulfillment($1, 'drinks', $2, $3, $4::jsonb) AS result`,
      [
        orderId,
        drinksCashierId,
        drinksIssueKey,
        JSON.stringify([
          { orderItemId: juiceItem.id, quantity: 1 },
          { orderItemId: teaItem.id, quantity: 1 },
        ]),
      ],
    );
    assert(
      drinksIssue.rows[0].result.fulfillmentStatus === 'issued',
      'Fully issued drinks must mark the fulfillment issued.',
    );

    const issuedDrinks = await client.query<ItemRow>(
      `SELECT id, fulfillment_id, product_name_snapshot, quantity,
              issued_quantity, item_status
         FROM public.order_items
        WHERE fulfillment_id = $1`,
      [drinksFulfillment.id],
    );
    assert(
      issuedDrinks.rows.every(
        (row) =>
          row.item_status === 'issued' &&
          Number(row.issued_quantity) === Number(row.quantity),
      ),
      'Issued drink items must be fully marked issued.',
    );

    const drinksLedger = await client.query<{ count: string; total: string }>(
      `SELECT COUNT(*)::text AS count, COALESCE(SUM(amount), 0)::text AS total
         FROM public.waiter_ledger_entries
        WHERE order_id = $1 AND department = 'drinks'`,
      [orderId],
    );
    assert(
      drinksLedger.rows[0].count === '1' &&
        Number(drinksLedger.rows[0].total) === 55,
      'Drinks issuance must post one waiter ledger debit.',
    );

    const drinksProductMovements = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.stock_movements
        WHERE reference_type = 'fulfillment_issue'
          AND reference_id = $1
          AND product_id IS NOT NULL`,
      [drinksIssue.rows[0].result.issueId],
    );
    assert(
      drinksProductMovements.rows[0].count === '0',
      'Drinks issuance must not deduct finished product stock.',
    );

    const replay = await client.query<{ result: IssueResult }>(
      `SELECT public.issue_department_fulfillment($1, 'drinks', $2, $3, $4::jsonb) AS result`,
      [
        orderId,
        drinksCashierId,
        drinksIssueKey,
        JSON.stringify([
          { orderItemId: juiceItem.id, quantity: 1 },
          { orderItemId: teaItem.id, quantity: 1 },
        ]),
      ],
    );
    assert(
      replay.rows[0].result.idempotent === true,
      'Replaying an issuance key must be idempotent.',
    );

    const ledgerAfterReplay = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.waiter_ledger_entries
        WHERE order_id = $1 AND department = 'drinks'`,
      [orderId],
    );
    assert(
      ledgerAfterReplay.rows[0].count === '1',
      'Idempotent issuance must not duplicate the ledger debit.',
    );

    await expectFailure(
      client,
      `SELECT public.update_department_item_status($1, 'drinks', $2, $3, 'preparing')`,
      [orderId, teaItem.id, drinksCashierId],
      'This drinks fulfillment can no longer be prepared.',
    );

    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'bakery', $2, 'preparing')`,
      [orderId, bakeryCashierId],
    );
    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'bakery', $2, 'ready')`,
      [orderId, bakeryCashierId],
    );

    const bakeryIssueKey = `phase8-bakery-${crypto.randomUUID()}`;
    const bakeryIssue = await client.query<{ result: IssueResult }>(
      `SELECT public.issue_department_fulfillment($1, 'bakery', $2, $3, $4::jsonb) AS result`,
      [
        orderId,
        bakeryCashierId,
        bakeryIssueKey,
        JSON.stringify([
          {
            orderItemId: (
              await client.query<ItemRow>(
                `SELECT id, fulfillment_id, product_name_snapshot, quantity,
                        issued_quantity, item_status
                   FROM public.order_items WHERE fulfillment_id = $1`,
                [bakeryFulfillment.id],
              )
            ).rows[0].id,
            quantity: 2,
          },
        ]),
      ],
    );
    assert(
      bakeryIssue.rows[0].result.fulfillmentStatus === 'issued',
      'Bakery issuance did not mark the fulfillment issued.',
    );

    const bakeryStock = await client.query<{ quantity_on_hand: string }>(
      `SELECT quantity_on_hand FROM public.product_stock WHERE product_id = $1`,
      [bakeryProductId],
    );
    assert(
      Number(bakeryStock.rows[0].quantity_on_hand) === 8,
      'Bakery issuance must deduct finished product stock.',
    );

    const bakeryLedger = await client.query<{ total: string }>(
      `SELECT COALESCE(SUM(amount), 0)::text AS total
         FROM public.waiter_ledger_entries
        WHERE order_id = $1 AND department = 'bakery'`,
      [orderId],
    );
    assert(
      Number(bakeryLedger.rows[0].total) === 70,
      'Bakery issuance must post the expected ledger debit.',
    );

    const cancelKey = `phase8-cancel-${crypto.randomUUID()}`;
    const cancellable = await client.query<CreateOrderRow>(
      `SELECT * FROM public.create_customer_order($1, $2, 'Table 9', null, $3::jsonb)`,
      [
        waiterId,
        cancelKey,
        JSON.stringify([
          makeItem({
            productId: teaProductId,
            name: `Phase8 Tea ${suffix}`,
            category: `Phase8 Drinks ${suffix}`,
            department: 'drinks',
            unit: 'cup',
            price: 30,
            quantity: 1,
          }),
        ]),
      ],
    );
    const cancelOrderId = cancellable.rows[0].created_order_id;
    await client.query(
      `SELECT public.cancel_customer_order($1, $2, 'Customer left')`,
      [cancelOrderId, waiterId],
    );
    const cancelledItems = await client.query<ItemRow>(
      `SELECT id, fulfillment_id, product_name_snapshot, quantity,
              issued_quantity, item_status
         FROM public.order_items WHERE order_id = $1`,
      [cancelOrderId],
    );
    assert(
      cancelledItems.rows.every((row) => row.item_status === 'cancelled'),
      'Cancellation must cascade to drinks items.',
    );

    console.log('Phase 8 verification passed:');
    console.log('- Item-level drinks statuses derive the department status');
    console.log('- Invalid item transitions and wrong cashier roles are rejected');
    console.log('- Drinks ingredients are consumed once when all items are ready');
    console.log('- Bakery readiness and issuance continue to use grouped status');
    console.log('- Issuance updates item quantities, stock, and ledger entries');
    console.log('- Idempotent issuance replays do not duplicate financial rows');
    console.log('- Cancellation cascades to item-level drinks statuses');
    console.log('All verification data was rolled back (no business data persisted).');
  } finally {
    await client.query('ROLLBACK');
    await client.end();
  }
}

main().catch((error: unknown) => {
  console.error(
    'Phase 8 verification failed:',
    error instanceof Error ? error.message : error,
  );
  process.exitCode = 1;
});
