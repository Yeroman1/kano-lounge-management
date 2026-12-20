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
}

interface ItemRow {
  id: string;
  product_name_snapshot: string;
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

interface LedgerRow {
  id: string;
  entry_type: string;
  direction: string;
  amount: string;
  department: string | null;
  issue_id: string | null;
  source_type: string;
  source_reference: string;
}

interface BalanceRow {
  total_debits_etb: string;
  total_credits_etb: string;
  outstanding_balance_etb: string;
  bakery_outstanding_etb: string;
  drinks_outstanding_etb: string;
  entry_count: string;
  last_entry_at: string | null;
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

async function balance(
  client: Client,
  waiterId: string,
): Promise<BalanceRow> {
  const result = await client.query<BalanceRow>(
    `SELECT total_debits_etb::text,
            total_credits_etb::text,
            outstanding_balance_etb::text,
            bakery_outstanding_etb::text,
            drinks_outstanding_etb::text,
            entry_count::text,
            last_entry_at
       FROM public.waiter_account_balances
      WHERE waiter_id = $1`,
    [waiterId],
  );
  assert(result.rowCount === 1, 'Waiter account balance was not found.');
  return result.rows[0];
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
    const waiters = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'waiter' AND is_active = true ORDER BY email",
    );
    const bakeryCashier = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'bakery_cashier' AND is_active = true LIMIT 1",
    );
    const drinksCashier = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'drinks_cashier' AND is_active = true LIMIT 1",
    );

    assert(admin.rowCount === 1, 'An active admin account is required.');
    assert(
      (waiters.rowCount ?? 0) >= 2,
      'At least two active waiter accounts are required (run demo:provision).',
    );
    assert(
      bakeryCashier.rowCount === 1,
      'An active bakery cashier account is required (run demo:provision).',
    );
    assert(
      drinksCashier.rowCount === 1,
      'An active drinks cashier account is required (run demo:provision).',
    );

    const adminId = admin.rows[0].id;
    const waiterOneId = waiters.rows[0].id;
    const waiterTwoId = waiters.rows[1].id;
    const bakeryCashierId = bakeryCashier.rows[0].id;
    const drinksCashierId = drinksCashier.rows[0].id;

    const baselineOne = await balance(client, waiterOneId);
    const baselineTwo = await balance(client, waiterTwoId);

    const schema = await client.query<{
      ledger_columns: string;
      view_columns: string;
      trigger_name: string | null;
      indexes: string;
    }>(
      `SELECT
         (SELECT COUNT(*)::text
            FROM information_schema.columns
           WHERE table_schema = 'public'
             AND table_name = 'waiter_ledger_entries'
             AND column_name IN ('source_type', 'source_reference')) AS ledger_columns,
         (SELECT COUNT(*)::text
            FROM information_schema.columns
           WHERE table_schema = 'public'
             AND table_name = 'waiter_account_balances'
             AND column_name IN (
               'bakery_outstanding_etb',
               'drinks_outstanding_etb',
               'entry_count'
             )) AS view_columns,
         (SELECT tgname
            FROM pg_trigger
           WHERE tgrelid = 'public.waiter_ledger_entries'::regclass
             AND tgname = 'trg_waiter_ledger_validate') AS trigger_name,
         (SELECT COUNT(*)::text
            FROM pg_indexes
           WHERE schemaname = 'public'
             AND tablename = 'waiter_ledger_entries'
             AND indexname IN (
               'uq_waiter_ledger_reversal',
               'idx_waiter_ledger_waiter_dept_created'
             )) AS indexes`,
    );

    assert(
      schema.rows[0].ledger_columns === '2',
      'Phase 9 source columns are missing. Apply migration 0018.',
    );
    assert(
      schema.rows[0].view_columns === '3',
      'Phase 9 account view columns are missing. Apply migration 0018.',
    );
    assert(
      schema.rows[0].trigger_name === 'trg_waiter_ledger_validate',
      'Phase 9 ledger validation trigger is missing. Apply migration 0018.',
    );
    assert(
      schema.rows[0].indexes === '2',
      'Phase 9 ledger indexes are missing. Apply migration 0018.',
    );

    const totalsView = await client.query<{ exists: boolean }>(
      `SELECT EXISTS (
         SELECT 1 FROM pg_views
          WHERE schemaname = 'public' AND viewname = 'waiter_account_totals'
       ) AS exists`,
    );
    assert(
      totalsView.rows[0].exists,
      'waiter_account_totals view is missing. Apply migration 0018.',
    );

    const privileges = await client.query<{
      can_select: boolean;
      can_insert: boolean;
      can_update: boolean;
      can_delete: boolean;
      can_execute_issue: boolean;
    }>(
      `SELECT
         has_table_privilege('authenticated', 'public.waiter_ledger_entries', 'SELECT') AS can_select,
         has_table_privilege('authenticated', 'public.waiter_ledger_entries', 'INSERT') AS can_insert,
         has_table_privilege('authenticated', 'public.waiter_ledger_entries', 'UPDATE') AS can_update,
         has_table_privilege('authenticated', 'public.waiter_ledger_entries', 'DELETE') AS can_delete,
         has_function_privilege(
           'authenticated',
           'public.issue_department_fulfillment(uuid,text,uuid,text,jsonb)',
           'EXECUTE'
         ) AS can_execute_issue`,
    );
    assert(privileges.rows[0].can_select, 'Authenticated clients need ledger read access.');
    assert(!privileges.rows[0].can_insert, 'Authenticated clients must not insert ledger rows.');
    assert(!privileges.rows[0].can_update, 'Authenticated clients must not update ledger rows.');
    assert(!privileges.rows[0].can_delete, 'Authenticated clients must not delete ledger rows.');
    assert(
      !privileges.rows[0].can_execute_issue,
      'Authenticated clients must not execute issuance directly.',
    );

    const policy = await client.query<{ qual: string | null }>(
      `SELECT qual
         FROM pg_policies
        WHERE schemaname = 'public'
          AND tablename = 'waiter_ledger_entries'
          AND policyname = 'waiter_ledger_select_department_cashier'`,
    );
    assert(policy.rowCount === 1, 'Phase 9 cashier ledger policy is missing.');
    assert(
      (policy.rows[0].qual ?? '').includes('debit_issuance'),
      'Cashier ledger reads must be restricted to issuance debits.',
    );

    const suffix = crypto.randomUUID().slice(0, 8);
    const bakeryCategory = await client.query<IdRow>(
      `INSERT INTO public.categories (name, department, created_by)
       VALUES ($1, 'bakery', $2) RETURNING id`,
      [`Phase9 Bakery ${suffix}`, adminId],
    );
    const drinksCategory = await client.query<IdRow>(
      `INSERT INTO public.categories (name, department, created_by)
       VALUES ($1, 'drinks', $2) RETURNING id`,
      [`Phase9 Drinks ${suffix}`, adminId],
    );

    const bakeryProduct = await client.query<IdRow>(
      `INSERT INTO public.products (
         category_id, name, unit_price, unit_of_measure,
         track_finished_stock, created_by
       ) VALUES ($1, $2, 35.00, 'unit', true, $3)
       RETURNING id`,
      [bakeryCategory.rows[0].id, `Phase9 Bread ${suffix}`, adminId],
    );
    const drinksProduct = await client.query<IdRow>(
      `INSERT INTO public.products (
         category_id, name, unit_price, unit_of_measure, created_by
       ) VALUES ($1, $2, 25.00, 'glass', $3)
       RETURNING id`,
      [drinksCategory.rows[0].id, `Phase9 Juice ${suffix}`, adminId],
    );

    const bakeryProductId = bakeryProduct.rows[0].id;
    const drinksProductId = drinksProduct.rows[0].id;

    await client.query(
      `INSERT INTO public.product_stock (product_id, quantity_on_hand)
       VALUES ($1, 20)`,
      [bakeryProductId],
    );

    const mixedItems = [
      makeItem({
        productId: bakeryProductId,
        name: `Phase9 Bread ${suffix}`,
        category: `Phase9 Bakery ${suffix}`,
        department: 'bakery',
        unit: 'unit',
        price: 35,
        quantity: 2,
      }),
      makeItem({
        productId: drinksProductId,
        name: `Phase9 Juice ${suffix}`,
        category: `Phase9 Drinks ${suffix}`,
        department: 'drinks',
        unit: 'glass',
        price: 25,
        quantity: 1,
      }),
    ];

    const orderOneKey = `phase9-order-one-${crypto.randomUUID()}`;
    const orderOne = await client.query<CreateOrderRow>(
      `SELECT * FROM public.create_customer_order($1, $2, 'Table 9', null, $3::jsonb)`,
      [waiterOneId, orderOneKey, JSON.stringify(mixedItems)],
    );
    const orderOneId = orderOne.rows[0].created_order_id;
    assert(orderOne.rows[0].was_created === true, 'Order one was not created.');

    const unissuedLedger = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count
         FROM public.waiter_ledger_entries
        WHERE order_id = $1`,
      [orderOneId],
    );
    assert(
      unissuedLedger.rows[0].count === '0',
      'Order submission alone must not create waiter debt.',
    );

    const orderOneFulfillments = await client.query<FulfillmentRow>(
      `SELECT id, department, status
         FROM public.order_fulfillments
        WHERE order_id = $1`,
      [orderOneId],
    );
    const bakeryFulfillment = orderOneFulfillments.rows.find(
      (row) => row.department === 'bakery',
    );
    const drinksFulfillment = orderOneFulfillments.rows.find(
      (row) => row.department === 'drinks',
    );
    assert(bakeryFulfillment, 'Bakery fulfillment was not created.');
    assert(drinksFulfillment, 'Drinks fulfillment was not created.');

    const bakeryItems = await client.query<ItemRow>(
      `SELECT id, product_name_snapshot
         FROM public.order_items
        WHERE fulfillment_id = $1`,
      [bakeryFulfillment.id],
    );
    const drinksItems = await client.query<ItemRow>(
      `SELECT id, product_name_snapshot
         FROM public.order_items
        WHERE fulfillment_id = $1`,
      [drinksFulfillment.id],
    );
    assert(bakeryItems.rowCount === 1, 'Bakery order must have one item.');
    assert(drinksItems.rowCount === 1, 'Drinks order must have one item.');

    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'bakery', $2, 'ready')`,
      [orderOneId, bakeryCashierId],
    );

    const bakeryIssueKey = `phase9-bakery-${crypto.randomUUID()}`;
    const bakeryIssue = await client.query<{ result: IssueResult }>(
      `SELECT public.issue_department_fulfillment($1, 'bakery', $2, $3, $4::jsonb) AS result`,
      [
        orderOneId,
        bakeryCashierId,
        bakeryIssueKey,
        JSON.stringify([{ orderItemId: bakeryItems.rows[0].id, quantity: 2 }]),
      ],
    );
    assert(
      bakeryIssue.rows[0].result.fulfillmentStatus === 'issued',
      'Bakery issuance did not complete.',
    );

    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'drinks', $2, 'preparing')`,
      [orderOneId, drinksCashierId],
    );
    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'drinks', $2, 'ready')`,
      [orderOneId, drinksCashierId],
    );

    const drinksIssueKey = `phase9-drinks-${crypto.randomUUID()}`;
    const drinksIssue = await client.query<{ result: IssueResult }>(
      `SELECT public.issue_department_fulfillment($1, 'drinks', $2, $3, $4::jsonb) AS result`,
      [
        orderOneId,
        drinksCashierId,
        drinksIssueKey,
        JSON.stringify([{ orderItemId: drinksItems.rows[0].id, quantity: 1 }]),
      ],
    );
    assert(
      drinksIssue.rows[0].result.fulfillmentStatus === 'issued',
      'Drinks issuance did not complete.',
    );

    const orderOneLedger = await client.query<LedgerRow>(
      `SELECT id, entry_type, direction, amount::text, department, issue_id,
              source_type, source_reference
         FROM public.waiter_ledger_entries
        WHERE order_id = $1
        ORDER BY department`,
      [orderOneId],
    );
    assert(orderOneLedger.rowCount === 2, 'Issuance must post two ledger debits.');

    const bakeryDebit = orderOneLedger.rows.find(
      (row) => row.department === 'bakery',
    );
    const drinksDebit = orderOneLedger.rows.find(
      (row) => row.department === 'drinks',
    );
    assert(bakeryDebit, 'Bakery ledger debit is missing.');
    assert(drinksDebit, 'Drinks ledger debit is missing.');
    assert(
      orderOneLedger.rows.every(
        (row) =>
          row.entry_type === 'debit_issuance' &&
          row.direction === 'debit' &&
          row.source_type === 'fulfillment_issue' &&
          row.source_reference === row.issue_id,
      ),
      'Issuance debits must expose their fulfillment issue source.',
    );
    assert(Number(bakeryDebit.amount) === 70, 'Bakery debit must equal 70 ETB.');
    assert(Number(drinksDebit.amount) === 25, 'Drinks debit must equal 25 ETB.');

    const replay = await client.query<{ result: IssueResult }>(
      `SELECT public.issue_department_fulfillment($1, 'bakery', $2, $3, $4::jsonb) AS result`,
      [
        orderOneId,
        bakeryCashierId,
        bakeryIssueKey,
        JSON.stringify([{ orderItemId: bakeryItems.rows[0].id, quantity: 2 }]),
      ],
    );
    assert(
      replay.rows[0].result.idempotent === true,
      'Issuance replay must be idempotent.',
    );

    const ledgerAfterReplay = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count
         FROM public.waiter_ledger_entries
        WHERE order_id = $1`,
      [orderOneId],
    );
    assert(
      ledgerAfterReplay.rows[0].count === '2',
      'Idempotent issuance must not duplicate ledger debits.',
    );

    const orderTwoKey = `phase9-order-two-${crypto.randomUUID()}`;
    const orderTwo = await client.query<CreateOrderRow>(
      `SELECT * FROM public.create_customer_order($1, $2, 'Table 10', null, $3::jsonb)`,
      [
        waiterTwoId,
        orderTwoKey,
        JSON.stringify([
          makeItem({
            productId: bakeryProductId,
            name: `Phase9 Bread ${suffix}`,
            category: `Phase9 Bakery ${suffix}`,
            department: 'bakery',
            unit: 'unit',
            price: 35,
            quantity: 1,
          }),
        ]),
      ],
    );
    const orderTwoId = orderTwo.rows[0].created_order_id;
    const orderTwoFulfillment = await client.query<FulfillmentRow>(
      `SELECT id, department, status
         FROM public.order_fulfillments
        WHERE order_id = $1 AND department = 'bakery'`,
      [orderTwoId],
    );
    const orderTwoItem = await client.query<ItemRow>(
      `SELECT id, product_name_snapshot
         FROM public.order_items
        WHERE fulfillment_id = $1`,
      [orderTwoFulfillment.rows[0].id],
    );

    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'bakery', $2, 'ready')`,
      [orderTwoId, bakeryCashierId],
    );
    await client.query(
      `SELECT public.issue_department_fulfillment($1, 'bakery', $2, $3, $4::jsonb)`,
      [
        orderTwoId,
        bakeryCashierId,
        `phase9-bakery-two-${crypto.randomUUID()}`,
        JSON.stringify([{ orderItemId: orderTwoItem.rows[0].id, quantity: 1 }]),
      ],
    );

    const afterIssuanceOne = await balance(client, waiterOneId);
    const afterIssuanceTwo = await balance(client, waiterTwoId);

    assert(
      Number(afterIssuanceOne.total_debits_etb) ===
        Number(baselineOne.total_debits_etb) + 95,
      'Waiter one total debits must increase by the issued total.',
    );
    assert(
      Number(afterIssuanceOne.outstanding_balance_etb) ===
        Number(baselineOne.outstanding_balance_etb) + 95,
      'Waiter one outstanding balance must match the ledger debits.',
    );
    assert(
      Number(afterIssuanceOne.bakery_outstanding_etb) ===
        Number(baselineOne.bakery_outstanding_etb) + 70,
      'Waiter one bakery balance must be independently derived.',
    );
    assert(
      Number(afterIssuanceOne.drinks_outstanding_etb) ===
        Number(baselineOne.drinks_outstanding_etb) + 25,
      'Waiter one drinks balance must be independently derived.',
    );
    assert(
      Number(afterIssuanceOne.entry_count) ===
        Number(baselineOne.entry_count) + 2,
      'Waiter one entry count must increase by two.',
    );
    assert(
      Number(afterIssuanceTwo.outstanding_balance_etb) ===
        Number(baselineTwo.outstanding_balance_etb) + 35,
      'Waiter two must have an independent balance.',
    );

    const credit = await client.query<IdRow>(
      `INSERT INTO public.waiter_ledger_entries (
         waiter_id, entry_type, direction, amount, currency, department,
         reference_note, recorded_by
       ) VALUES ($1, 'credit_settlement', 'credit', 20.00, 'ETB', 'bakery', $2, $3)
       RETURNING id`,
      [waiterOneId, 'Phase9 simulated settlement', adminId],
    );
    assert(credit.rowCount === 1, 'Simulated credit was not recorded.');

    const afterCredit = await balance(client, waiterOneId);
    assert(
      Number(afterCredit.total_credits_etb) ===
        Number(baselineOne.total_credits_etb) + 20,
      'Credits must reduce the account through the ledger.',
    );
    assert(
      Number(afterCredit.outstanding_balance_etb) ===
        Number(baselineOne.outstanding_balance_etb) + 75,
      'Credit must reduce the outstanding balance.',
    );
    assert(
      Number(afterCredit.bakery_outstanding_etb) ===
        Number(baselineOne.bakery_outstanding_etb) + 50,
      'Tagged credit must reduce the matching department balance.',
    );

    const reversal = await client.query<IdRow>(
      `INSERT INTO public.waiter_ledger_entries (
         waiter_id, entry_type, direction, amount, currency, department,
         order_id, fulfillment_id, issue_id, related_entry_id,
         reference_note, recorded_by
       )
       SELECT waiter_id, 'reversal', 'credit', amount, currency, department,
              order_id, fulfillment_id, issue_id, id,
              'Phase9 simulated reversal', $2
         FROM public.waiter_ledger_entries
        WHERE id = $1
       RETURNING id`,
      [drinksDebit.id, adminId],
    );
    assert(reversal.rowCount === 1, 'Simulated reversal was not recorded.');

    const afterReversal = await balance(client, waiterOneId);
    assert(
      Number(afterReversal.outstanding_balance_etb) ===
        Number(baselineOne.outstanding_balance_etb) + 50,
      'Reversal must restore the original debit.',
    );
    assert(
      Number(afterReversal.drinks_outstanding_etb) ===
        Number(baselineOne.drinks_outstanding_etb),
      'Reversal must restore the matching department balance.',
    );

    const originalStillPresent = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count
         FROM public.waiter_ledger_entries
        WHERE id = $1`,
      [drinksDebit.id],
    );
    assert(
      originalStillPresent.rows[0].count === '1',
      'Reversal must preserve the original ledger row.',
    );

    await expectFailure(
      client,
      `INSERT INTO public.waiter_ledger_entries (
         waiter_id, entry_type, direction, amount, currency, department,
         order_id, fulfillment_id, issue_id, related_entry_id,
         reference_note, recorded_by
       )
       SELECT waiter_id, 'reversal', 'credit', amount, currency, department,
              order_id, fulfillment_id, issue_id, id,
              'Duplicate reversal', $2
         FROM public.waiter_ledger_entries
        WHERE id = $1`,
      [drinksDebit.id, adminId],
      'duplicate key value',
    );

    await expectFailure(
      client,
      `INSERT INTO public.waiter_ledger_entries (
         waiter_id, entry_type, direction, amount, currency, department,
         order_id, fulfillment_id, issue_id, reference_note, recorded_by
       ) VALUES ($1, 'debit_issuance', 'debit', 1.00, 'ETB', 'bakery', $2, $3, $4, $5, $6)`,
      [
        waiterOneId,
        orderOneId,
        bakeryFulfillment.id,
        bakeryDebit.issue_id,
        'Mismatched debit',
        adminId,
      ],
      'must match the source issue total',
    );

    await expectFailure(
      client,
      `UPDATE public.waiter_ledger_entries SET amount = 1.00 WHERE id = $1`,
      [drinksDebit.id],
      'append-only',
    );

    await expectFailure(
      client,
      `DELETE FROM public.waiter_ledger_entries WHERE id = $1`,
      [drinksDebit.id],
      'append-only',
    );

    const snapshotBefore = await client.query<{
      product_name_snapshot: string;
      unit_price_snapshot: string;
      ledger_amount: string;
    }>(
      `SELECT fii.product_name_snapshot,
              fii.unit_price_snapshot::text,
              wle.amount::text AS ledger_amount
         FROM public.fulfillment_issue_items fii
         JOIN public.waiter_ledger_entries wle
           ON wle.issue_id = fii.issue_id
        WHERE fii.issue_id = $1
          AND wle.entry_type = 'debit_issuance'`,
      [bakeryDebit.issue_id],
    );
    assert(snapshotBefore.rowCount === 1, 'Bakery issuance snapshot is missing.');

    await client.query(
      `UPDATE public.products
          SET name = $2, unit_price = 99.00
        WHERE id = $1`,
      [bakeryProductId, `Phase9 Bread Updated ${suffix}`],
    );

    const snapshotAfter = await client.query<{
      product_name_snapshot: string;
      unit_price_snapshot: string;
      ledger_amount: string;
    }>(
      `SELECT fii.product_name_snapshot,
              fii.unit_price_snapshot::text,
              wle.amount::text AS ledger_amount
         FROM public.fulfillment_issue_items fii
         JOIN public.waiter_ledger_entries wle
           ON wle.issue_id = fii.issue_id
        WHERE fii.issue_id = $1
          AND wle.entry_type = 'debit_issuance'`,
      [bakeryDebit.issue_id],
    );
    assert(
      snapshotAfter.rows[0].product_name_snapshot ===
        snapshotBefore.rows[0].product_name_snapshot,
      'Issuance item names must remain immutable.',
    );
    assert(
      snapshotAfter.rows[0].unit_price_snapshot ===
        snapshotBefore.rows[0].unit_price_snapshot,
      'Issuance item prices must remain immutable.',
    );
    assert(
      snapshotAfter.rows[0].ledger_amount === snapshotBefore.rows[0].ledger_amount,
      'Historical ledger amounts must remain unchanged.',
    );

    const consistency = await client.query<{ consistent: boolean }>(
      `SELECT (
         (SELECT outstanding_balance_etb FROM public.waiter_account_balances WHERE waiter_id = $1)
         =
         (SELECT COALESCE(SUM(CASE WHEN direction = 'debit' THEN amount ELSE -amount END), 0.00)
            FROM public.waiter_ledger_entries
           WHERE waiter_id = $1)
       ) AS consistent`,
      [waiterOneId],
    );
    assert(
      consistency.rows[0].consistent === true,
      'Displayed balance must equal the ledger history sum.',
    );

    const totals = await client.query<{
      total_waiters: string;
      active_waiters: string;
      total_outstanding_etb: string;
    }>(
      `SELECT total_waiters::text, active_waiters::text, total_outstanding_etb::text
         FROM public.waiter_account_totals`,
    );
    assert(totals.rowCount === 1, 'Waiter account totals view must return one row.');
    assert(
      Number(totals.rows[0].total_waiters) >= 2,
      'Waiter account totals must include the demo waiters.',
    );
    assert(
      Number(totals.rows[0].total_outstanding_etb) >= 0,
      'Waiter account totals must be valid.',
    );

    console.log('Phase 9 verification passed:');
    console.log('- Ledger source metadata and Phase 9 account views are present');
    console.log('- Issuance posts one debit per department and stays idempotent');
    console.log('- Order submission alone creates no waiter debt');
    console.log('- Each waiter receives an independent derived balance');
    console.log('- Tagged credits reduce the overall and department balances');
    console.log('- Reversals restore balances without deleting history');
    console.log('- Duplicate reversals and mismatched debits are rejected');
    console.log('- Ledger updates/deletes remain prohibited');
    console.log('- Product edits do not change historical issue snapshots');
    console.log('- Account totals and ledger sums stay consistent');
    console.log('All verification data was rolled back (no business data persisted).');
  } finally {
    await client.query('ROLLBACK');
    await client.end();
  }
}

main().catch((error: unknown) => {
  console.error(
    'Phase 9 verification failed:',
    error instanceof Error ? error.message : error,
  );
  process.exitCode = 1;
});
