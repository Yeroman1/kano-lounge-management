import crypto from 'node:crypto';

import { Client } from 'pg';

import { env } from '../src/config/env';

function assert(condition: unknown, message: string): asserts condition {
  if (!condition) {
    throw new Error(message);
  }
}

function assertEqual(actual: unknown, expected: unknown, message: string): void {
  if (actual !== expected) {
    throw new Error(`${message} (expected ${String(expected)}, got ${String(actual)})`);
  }
}

function assertClose(
  actual: unknown,
  expected: number,
  message: string,
  tolerance = 0.0001,
): void {
  const value = Number(actual);
  if (!Number.isFinite(value) || Math.abs(value - expected) > tolerance) {
    throw new Error(`${message} (expected ${expected}, got ${String(actual)})`);
  }
}

interface IdRow {
  id: string;
}

type JsonObject = Record<string, any>;

async function report(
  client: Client,
  expression: string,
  params: unknown[] = [],
): Promise<JsonObject> {
  const result = await client.query<{ result: JsonObject }>(
    `SELECT ${expression} AS result`,
    params,
  );
  return result.rows[0].result;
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
    await client.query("SET LOCAL statement_timeout = '20s'");

    const users = await client.query<IdRow & { full_name: string; role: string }>(
      "SELECT id, full_name, role FROM public.users WHERE is_active = true",
    );
    const adminId = users.rows.find((user) => user.role === 'admin')?.id;
    const bakerId = users.rows.find((user) => user.role === 'baker')?.id;
    const bakeryCashierId = users.rows.find(
      (user) => user.role === 'bakery_cashier',
    )?.id;
    const drinksCashierId = users.rows.find(
      (user) => user.role === 'drinks_cashier',
    )?.id;
    const waiterOneId = users.rows.find(
      (user) => user.role === 'waiter' && user.full_name === 'Demo Waiter One',
    )?.id;
    const waiterTwoId = users.rows.find(
      (user) => user.role === 'waiter' && user.full_name === 'Demo Waiter Two',
    )?.id;
    const waiterThreeId = users.rows.find(
      (user) => user.role === 'waiter' && user.full_name === 'Demo Waiter Three',
    )?.id;

    assert(adminId, 'Demo administrator account is required.');
    assert(bakerId, 'Demo baker account is required.');
    assert(bakeryCashierId, 'Demo bakery cashier account is required.');
    assert(drinksCashierId, 'Demo drinks cashier account is required.');
    assert(waiterOneId, 'Demo Waiter One account is required.');
    assert(waiterTwoId, 'Demo Waiter Two account is required.');
    assert(waiterThreeId, 'Demo Waiter Three account is required.');

    // 1. Function privileges and definitions
    const expectedFunctions = [
      'report_sales',
      'report_orders',
      'report_products',
      'report_waiters',
      'report_waiter_transactions',
      'report_inventory_levels',
      'report_inventory_movements',
      'report_inventory_receipts',
      'report_production',
      'report_activity',
    ];
    const grants = await client.query<{
      proname: string;
      prosecdef: boolean;
      anon: boolean;
      authenticated: boolean;
      service_role: boolean;
      public_grants: number;
    }>(
      `SELECT p.proname,
              p.prosecdef,
              has_function_privilege('anon', p.oid, 'EXECUTE') AS anon,
              has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated,
              has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_role,
              (
                SELECT COUNT(*)::int
                  FROM aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
                 WHERE a.grantee = 0
              ) AS public_grants
         FROM pg_proc p
         JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND p.proname = ANY($1::text[])
        ORDER BY p.proname`,
      [expectedFunctions],
    );
    assertEqual(grants.rowCount, expectedFunctions.length, 'All 10 report functions must exist');
    for (const row of grants.rows) {
      assert(row.prosecdef, `${row.proname} must be SECURITY DEFINER`);
      assert(!row.anon, `${row.proname} must not be executable by anon`);
      assert(
        !row.authenticated,
        `${row.proname} must not be executable by authenticated`,
      );
      assert(row.service_role, `${row.proname} must be executable by service_role`);
      assertEqual(row.public_grants, 0, `${row.proname} must not grant PUBLIC`);
    }

    // 2. Capturing current waiter balances so assertions stay delta-based
    const baselineResult = await client.query<{
      total_debits_etb: string;
      total_credits_etb: string;
      outstanding_balance_etb: string;
      bakery_debits_etb: string;
      bakery_credits_etb: string;
      bakery_outstanding_etb: string;
      drinks_debits_etb: string;
      drinks_credits_etb: string;
      drinks_outstanding_etb: string;
      entry_count: string;
    }>(
      `SELECT * FROM public.waiter_account_balances WHERE waiter_id = $1`,
      [waiterOneId],
    );
    assert(baselineResult.rowCount === 1, 'Waiter One balance view row is required');
    const baseRow = baselineResult.rows[0];
    const base = {
      totalDebits: Number(baseRow.total_debits_etb),
      totalCredits: Number(baseRow.total_credits_etb),
      outstanding: Number(baseRow.outstanding_balance_etb),
      bakeryDebits: Number(baseRow.bakery_debits_etb),
      bakeryCredits: Number(baseRow.bakery_credits_etb),
      bakeryOutstanding: Number(baseRow.bakery_outstanding_etb),
      drinksDebits: Number(baseRow.drinks_debits_etb),
      drinksCredits: Number(baseRow.drinks_credits_etb),
      drinksOutstanding: Number(baseRow.drinks_outstanding_etb),
      entryCount: Number(baseRow.entry_count),
    };

    // 3. Transaction-scoped fixture data in a future window (2030-03)
    const suffix = crypto.randomUUID().slice(0, 8);
    const pFrom = '2030-02-28T21:00:00.000Z';
    const pTo = '2030-03-15T21:00:00.000Z';
    const fromDate = '2030-03-01';
    const toDate = '2030-03-15';
    const at = (day: number, time = '09:00:00') =>
      `2030-03-${String(day).padStart(2, '0')}T${time}+03:00`;

    const bakeryCatName = `Verify Bakery ${suffix}`;
    const drinksCatName = `Verify Drinks ${suffix}`;
    const bakeryCat = await client.query<IdRow>(
      `INSERT INTO public.categories (name, department, created_by)
       VALUES ($1, 'bakery', $2) RETURNING id`,
      [bakeryCatName, adminId],
    );
    const drinksCat = await client.query<IdRow>(
      `INSERT INTO public.categories (name, department, created_by)
       VALUES ($1, 'drinks', $2) RETURNING id`,
      [drinksCatName, adminId],
    );
    const bakeryCategoryId = bakeryCat.rows[0].id;
    const drinksCategoryId = drinksCat.rows[0].id;

    const invBakeryCat = await client.query<IdRow>(
      `INSERT INTO public.inventory_categories (name, department_scope, created_by)
       VALUES ($1, 'bakery', $2) RETURNING id`,
      [`Verify Inv Bakery ${suffix}`, adminId],
    );
    const invDrinksCat = await client.query<IdRow>(
      `INSERT INTO public.inventory_categories (name, department_scope, created_by)
       VALUES ($1, 'drinks', $2) RETURNING id`,
      [`Verify Inv Drinks ${suffix}`, adminId],
    );
    const invBakeryCategoryId = invBakeryCat.rows[0].id;
    const invDrinksCategoryId = invDrinksCat.rows[0].id;

    const insertProduct = async (
      name: string,
      categoryId: string,
      price: number,
      unit: string,
      trackFinished: boolean,
      threshold: number,
    ): Promise<string> => {
      const result = await client.query<IdRow>(
        `INSERT INTO public.products (
           category_id, name, unit_price, unit_of_measure,
           track_finished_stock, low_stock_threshold, created_by
         ) VALUES ($1, $2, $3, $4, $5, $6, $7) RETURNING id`,
        [categoryId, name, price, unit, trackFinished, threshold, adminId],
      );
      return result.rows[0].id;
    };

    const breadOriginalName = `Verify Bread ${suffix}`;
    const breadId = await insertProduct(
      breadOriginalName, bakeryCategoryId, 50, 'unit', true, 3,
    );
    const cakeId = await insertProduct(
      `Verify Cake ${suffix}`, bakeryCategoryId, 120, 'unit', true, 2,
    );
    const juiceId = await insertProduct(
      `Verify Juice ${suffix}`, drinksCategoryId, 40, 'unit', false, 0,
    );
    const bunId = await insertProduct(
      `Verify Bun ${suffix}`, bakeryCategoryId, 30, 'unit', true, 5,
    );

    await client.query(
      `INSERT INTO public.product_stock (product_id, quantity_on_hand)
       VALUES ($1, 7), ($2, 2)
       ON CONFLICT (product_id) DO UPDATE SET quantity_on_hand = EXCLUDED.quantity_on_hand`,
      [breadId, bunId],
    );

    const insertIngredient = async (
      name: string,
      scope: string,
      categoryId: string,
      unit: string,
      threshold: number,
      latestCost: number | null,
      averageCost: number | null,
      stock: number,
    ): Promise<string> => {
      const result = await client.query<IdRow>(
        `INSERT INTO public.ingredients (
           name, department_scope, category_id, unit_of_measure,
           low_stock_threshold, latest_unit_cost_etb, average_unit_cost_etb, created_by
         ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING id`,
        [
          name, scope, categoryId, unit, threshold,
          latestCost, averageCost, adminId,
        ],
      );
      const id = result.rows[0].id;
      await client.query(
        `UPDATE public.ingredient_stock SET quantity_on_hand = $1 WHERE ingredient_id = $2`,
        [stock, id],
      );
      return id;
    };

    const flourId = await insertIngredient(
      `Verify Flour ${suffix}`, 'bakery', invBakeryCategoryId, 'kg', 5, 40, 50, 2,
    );
    const milkId = await insertIngredient(
      `Verify Milk ${suffix}`, 'shared', invDrinksCategoryId, 'L', 2, 30, null, 0,
    );
    const syrupId = await insertIngredient(
      `Verify Syrup ${suffix}`, 'drinks', invDrinksCategoryId, 'ml', 0, null, null, 3,
    );

    // 4. Orders, fulfillments, order items, issues and issue items
    const insertOrder = async (
      orderNumber: string,
      waiterId: string,
      status: string,
      totalAmount: number,
      createdAt: string,
      extra: { servedAt?: string; collectedAt?: string; cancelledAt?: string } = {},
    ): Promise<string> => {
      const result = await client.query<IdRow>(
        `INSERT INTO public.orders (
           order_number, waiter_id, table_reference, notes, status, total_amount,
           created_at, served_at, collected_at, cancelled_at
         ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10) RETURNING id`,
        [
          orderNumber, waiterId, `T-${suffix}`, `Verify order ${orderNumber}`,
          status, totalAmount, createdAt,
          extra.servedAt ?? null, extra.collectedAt ?? null, extra.cancelledAt ?? null,
        ],
      );
      return result.rows[0].id;
    };

    const order1Id = await insertOrder(
      `V-${suffix}-1`, waiterOneId, 'served', 170, at(10, '09:00:00'),
      { servedAt: at(10, '09:30:00') },
    );
    const order2Id = await insertOrder(
      `V-${suffix}-2`, waiterTwoId, 'collected', 80, at(11, '09:00:00'),
      { collectedAt: at(11, '09:30:00') },
    );
    const order3Id = await insertOrder(
      `V-${suffix}-3`, waiterOneId, 'cancelled', 50, at(12, '09:00:00'),
      { cancelledAt: at(12, '09:05:00') },
    );
    const order4Id = await insertOrder(
      `V-${suffix}-4`, waiterThreeId, 'ready', 60, at(13, '09:00:00'),
    );

    const insertFulfillment = async (
      orderId: string,
      department: string,
      status: string,
      handledBy: string | null,
      issuedAt: string | null,
    ): Promise<string> => {
      const result = await client.query<IdRow>(
        `INSERT INTO public.order_fulfillments (
           order_id, department, status, handled_by, issued_at, created_at
         ) VALUES ($1, $2, $3, $4, $5, $6) RETURNING id`,
        [orderId, department, status, handledBy, issuedAt, at(10, '09:00:00')],
      );
      return result.rows[0].id;
    };

    const order1BakeryFulfillmentId = await insertFulfillment(
      order1Id, 'bakery', 'issued', bakeryCashierId, at(10, '09:15:00'),
    );
    const order1DrinksFulfillmentId = await insertFulfillment(
      order1Id, 'drinks', 'issued', drinksCashierId, at(10, '09:15:00'),
    );
    const order2DrinksFulfillmentId = await insertFulfillment(
      order2Id, 'drinks', 'issued', drinksCashierId, at(11, '09:15:00'),
    );
    const order4BakeryFulfillmentId = await insertFulfillment(
      order4Id, 'bakery', 'ready', null, null,
    );

    const insertOrderItem = async (input: {
      orderId: string;
      fulfillmentId: string;
      productId: string;
      productName: string;
      categoryName: string;
      department: string;
      unitPrice: number;
      quantity: number;
      lineTotal: number;
      issuedQuantity: number;
      itemStatus: string;
    }): Promise<string> => {
      const result = await client.query<IdRow>(
        `INSERT INTO public.order_items (
           order_id, fulfillment_id, product_id, product_name_snapshot,
           category_name_snapshot, department_snapshot, unit_of_measure_snapshot,
           unit_price_snapshot, quantity, line_total, item_status, issued_quantity,
           created_at
         ) VALUES ($1, $2, $3, $4, $5, $6, 'unit', $7, $8, $9, $10, $11, $12)
         RETURNING id`,
        [
          input.orderId, input.fulfillmentId, input.productId, input.productName,
          input.categoryName, input.department, input.unitPrice, input.quantity,
          input.lineTotal, input.itemStatus, input.issuedQuantity, at(10, '09:00:00'),
        ],
      );
      return result.rows[0].id;
    };

    const order1BreadItemId = await insertOrderItem({
      orderId: order1Id,
      fulfillmentId: order1BakeryFulfillmentId,
      productId: breadId,
      productName: breadOriginalName,
      categoryName: bakeryCatName,
      department: 'bakery',
      unitPrice: 50,
      quantity: 2,
      lineTotal: 100,
      issuedQuantity: 2,
      itemStatus: 'issued',
    });
    const order1BunItemId = await insertOrderItem({
      orderId: order1Id,
      fulfillmentId: order1BakeryFulfillmentId,
      productId: bunId,
      productName: `Verify Bun ${suffix}`,
      categoryName: bakeryCatName,
      department: 'bakery',
      unitPrice: 30,
      quantity: 1,
      lineTotal: 30,
      issuedQuantity: 1,
      itemStatus: 'issued',
    });
    const order1JuiceItemId = await insertOrderItem({
      orderId: order1Id,
      fulfillmentId: order1DrinksFulfillmentId,
      productId: juiceId,
      productName: `Verify Juice ${suffix}`,
      categoryName: drinksCatName,
      department: 'drinks',
      unitPrice: 40,
      quantity: 1,
      lineTotal: 40,
      issuedQuantity: 1,
      itemStatus: 'issued',
    });
    const order2JuiceItemId = await insertOrderItem({
      orderId: order2Id,
      fulfillmentId: order2DrinksFulfillmentId,
      productId: juiceId,
      productName: `Verify Juice ${suffix}`,
      categoryName: drinksCatName,
      department: 'drinks',
      unitPrice: 40,
      quantity: 2,
      lineTotal: 80,
      issuedQuantity: 1,
      itemStatus: 'issued',
    });
    await insertOrderItem({
      orderId: order4Id,
      fulfillmentId: order4BakeryFulfillmentId,
      productId: bunId,
      productName: `Verify Bun ${suffix}`,
      categoryName: bakeryCatName,
      department: 'bakery',
      unitPrice: 30,
      quantity: 2,
      lineTotal: 60,
      issuedQuantity: 0,
      itemStatus: 'ready',
    });

    const insertIssue = async (
      orderId: string,
      fulfillmentId: string,
      department: string,
      waiterId: string,
      issuedBy: string,
      keySuffix: string,
      totalAmount: number,
      createdAt: string,
    ): Promise<string> => {
      const result = await client.query<IdRow>(
        `INSERT INTO public.fulfillment_issues (
           order_id, fulfillment_id, department, waiter_id, issued_by,
           idempotency_key, total_amount, created_at
         ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING id`,
        [
          orderId, fulfillmentId, department, waiterId, issuedBy,
          `verify-issue-${suffix}-${keySuffix}`, totalAmount, createdAt,
        ],
      );
      return result.rows[0].id;
    };

    const insertIssueItem = async (
      issueId: string,
      orderItemId: string,
      productId: string,
      productName: string,
      unitPrice: number,
      quantityIssued: number,
      lineTotal: number,
    ): Promise<void> => {
      await client.query(
        `INSERT INTO public.fulfillment_issue_items (
           issue_id, order_item_id, product_id, product_name_snapshot,
           unit_of_measure_snapshot, unit_price_snapshot, quantity_issued, line_total
         ) VALUES ($1, $2, $3, $4, 'unit', $5, $6, $7)`,
        [
          issueId, orderItemId, productId, productName,
          unitPrice, quantityIssued, lineTotal,
        ],
      );
    };

    const order1BakeryIssueId = await insertIssue(
      order1Id, order1BakeryFulfillmentId, 'bakery', waiterOneId,
      bakeryCashierId, 'ol1-bakery', 130, at(10, '10:00:00'),
    );
    await insertIssueItem(
      order1BakeryIssueId, order1BreadItemId, breadId, breadOriginalName,
      50, 2, 100,
    );
    await insertIssueItem(
      order1BakeryIssueId, order1BunItemId, bunId, `Verify Bun ${suffix}`,
      30, 1, 30,
    );

    const order1DrinksIssueId = await insertIssue(
      order1Id, order1DrinksFulfillmentId, 'drinks', waiterOneId,
      drinksCashierId, 'ol1-drinks', 40, at(10, '10:05:00'),
    );
    await insertIssueItem(
      order1DrinksIssueId, order1JuiceItemId, juiceId, `Verify Juice ${suffix}`,
      40, 1, 40,
    );

    const order2DrinksIssueId = await insertIssue(
      order2Id, order2DrinksFulfillmentId, 'drinks', waiterTwoId,
      drinksCashierId, 'ol2-drinks', 40, at(11, '10:00:00'),
    );
    await insertIssueItem(
      order2DrinksIssueId, order2JuiceItemId, juiceId, `Verify Juice ${suffix}`,
      40, 1, 40,
    );

    // Rename product after issuance to prove snapshot preservation.
    const breadRenamed = `Verify Bread Renamed ${suffix}`;
    await client.query(
      `UPDATE public.products SET name = $1 WHERE id = $2`,
      [breadRenamed, breadId],
    );

    // 5. Ledger entries (debits match issue totals; one historical-style credit fixture)
    const insertLedger = async (input: {
      waiterId: string;
      entryType: string;
      direction: string;
      amount: number;
      department: string | null;
      orderId?: string | null;
      fulfillmentId?: string | null;
      issueId?: string | null;
      recordedBy: string;
      referenceNote: string;
      createdAt: string;
    }): Promise<string> => {
      const result = await client.query<IdRow>(
        `INSERT INTO public.waiter_ledger_entries (
           waiter_id, entry_type, direction, amount, currency, department,
           order_id, fulfillment_id, issue_id, recorded_by, reference_note,
           created_at
         ) VALUES ($1, $2, $3, $4, 'ETB', $5, $6, $7, $8, $9, $10, $11)
         RETURNING id`,
        [
          input.waiterId, input.entryType, input.direction, input.amount,
          input.department, input.orderId ?? null, input.fulfillmentId ?? null,
          input.issueId ?? null, input.recordedBy, input.referenceNote,
          input.createdAt,
        ],
      );
      return result.rows[0].id;
    };

    await insertLedger({
      waiterId: waiterOneId,
      entryType: 'debit_issuance',
      direction: 'debit',
      amount: 130,
      department: 'bakery',
      orderId: order1Id,
      fulfillmentId: order1BakeryFulfillmentId,
      issueId: order1BakeryIssueId,
      recordedBy: bakeryCashierId,
      referenceNote: `Issued bakery items for V-${suffix}-1`,
      createdAt: at(10, '10:00:01'),
    });
    await insertLedger({
      waiterId: waiterOneId,
      entryType: 'debit_issuance',
      direction: 'debit',
      amount: 40,
      department: 'drinks',
      orderId: order1Id,
      fulfillmentId: order1DrinksFulfillmentId,
      issueId: order1DrinksIssueId,
      recordedBy: drinksCashierId,
      referenceNote: `Issued drinks items for V-${suffix}-1`,
      createdAt: at(10, '10:05:01'),
    });
    await insertLedger({
      waiterId: waiterTwoId,
      entryType: 'debit_issuance',
      direction: 'debit',
      amount: 40,
      department: 'drinks',
      orderId: order2Id,
      fulfillmentId: order2DrinksFulfillmentId,
      issueId: order2DrinksIssueId,
      recordedBy: drinksCashierId,
      referenceNote: `Issued drinks items for V-${suffix}-2`,
      createdAt: at(11, '10:00:01'),
    });
    await insertLedger({
      waiterId: waiterOneId,
      entryType: 'credit_settlement',
      direction: 'credit',
      amount: 30,
      department: 'bakery',
      recordedBy: adminId,
      referenceNote: 'Verification settlement fixture',
      createdAt: at(12, '08:00:00'),
    });

    // 6. Inventory receipts and stock movements
    const insertReceipt = async (input: {
      ingredientId: string;
      quantity: number;
      unit: string;
      supplier: string | null;
      totalCost: number | null;
      unitCost: number | null;
      receivedAt: string;
      reference: string;
      partial: boolean;
      notes: string | null;
      keySuffix: string;
      receivedBy: string;
    }): Promise<string> => {
      const result = await client.query<IdRow>(
        `INSERT INTO public.stock_receipts (
           ingredient_id, quantity_received, unit_of_measure, base_quantity,
           ingredient_unit, supplier_name, total_cost_etb, unit_cost_etb,
           received_at, delivery_reference, is_partial_delivery, notes,
           idempotency_key, received_by
         ) VALUES ($1, $2, $3, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
         RETURNING id`,
        [
          input.ingredientId, input.quantity, input.unit, input.supplier,
          input.totalCost, input.unitCost, input.receivedAt, input.reference,
          input.partial, input.notes, `verify-receipt-${suffix}-${input.keySuffix}`,
          input.receivedBy,
        ],
      );
      return result.rows[0].id;
    };

    const receipt1Id = await insertReceipt({
      ingredientId: flourId,
      quantity: 5,
      unit: 'kg',
      supplier: `Verify Supplier A ${suffix}`,
      totalCost: 200,
      unitCost: 40,
      receivedAt: at(2, '08:00:00'),
      reference: `DN-${suffix}-1`,
      partial: false,
      notes: 'Full delivery',
      keySuffix: 'r1',
      receivedBy: adminId,
    });
    await insertReceipt({
      ingredientId: flourId,
      quantity: 2,
      unit: 'kg',
      supplier: null,
      totalCost: null,
      unitCost: null,
      receivedAt: at(3, '08:00:00'),
      reference: `DN-${suffix}-2`,
      partial: true,
      notes: 'Partial delivery',
      keySuffix: 'r2',
      receivedBy: adminId,
    });
    await insertReceipt({
      ingredientId: milkId,
      quantity: 2,
      unit: 'L',
      supplier: `Verify Supplier B ${suffix}`,
      totalCost: 60,
      unitCost: 30,
      receivedAt: at(7, '08:00:00'),
      reference: `DN-${suffix}-3`,
      partial: false,
      notes: null,
      keySuffix: 'r3',
      receivedBy: drinksCashierId,
    });

    const insertMovement = async (input: {
      ingredientId?: string | null;
      productId?: string | null;
      movementType: string;
      quantityDelta: number;
      balanceAfter: number;
      previousBalance?: number;
      unit?: string;
      inputQuantity?: number;
      inputUnit?: string;
      unitCost?: number | null;
      totalCost?: number | null;
      referenceType?: string | null;
      referenceId?: string | null;
      reason?: string | null;
      recordedBy: string;
      createdAt: string;
    }): Promise<string> => {
      const result = await client.query<IdRow>(
        `INSERT INTO public.stock_movements (
           ingredient_id, product_id, movement_type, quantity_delta,
           balance_after, previous_balance, unit_of_measure, input_quantity,
           input_unit, unit_cost_etb, total_cost_etb, reference_type,
           reference_id, reason, recorded_by, created_at
         ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16)
         RETURNING id`,
        [
          input.ingredientId ?? null, input.productId ?? null, input.movementType,
          input.quantityDelta, input.balanceAfter,
          input.previousBalance ?? input.balanceAfter - input.quantityDelta,
          input.unit ?? null, input.inputQuantity ?? input.quantityDelta,
          input.inputUnit ?? input.unit ?? null,
          input.unitCost ?? null, input.totalCost ?? null,
          input.referenceType ?? null, input.referenceId ?? null,
          input.reason ?? null, input.recordedBy, input.createdAt,
        ],
      );
      return result.rows[0].id;
    };

    await insertMovement({
      ingredientId: flourId,
      movementType: 'purchase_in',
      quantityDelta: 5,
      balanceAfter: 7,
      previousBalance: 2,
      unit: 'kg',
      inputQuantity: 5,
      inputUnit: 'kg',
      unitCost: 40,
      totalCost: 200,
      referenceType: 'stock_receipt',
      referenceId: receipt1Id,
      recordedBy: adminId,
      createdAt: at(2, '08:00:01'),
    });
    await insertMovement({
      ingredientId: flourId,
      movementType: 'wastage',
      quantityDelta: -0.5,
      balanceAfter: 6.5,
      previousBalance: 7,
      unit: 'kg',
      inputQuantity: 0.5,
      inputUnit: 'kg',
      unitCost: 50,
      totalCost: 25,
      reason: 'Spill during prep',
      recordedBy: bakerId,
      createdAt: at(3, '09:00:00'),
    });
    const productionBatch1IdPlaceholder = '00000000-0000-4000-8000-000000000000';
    await insertMovement({
      productId: breadId,
      movementType: 'production_in',
      quantityDelta: 3,
      balanceAfter: 10,
      previousBalance: 7,
      unit: 'unit',
      inputQuantity: 3,
      inputUnit: 'unit',
      referenceType: 'production_batch',
      referenceId: productionBatch1IdPlaceholder,
      recordedBy: bakerId,
      createdAt: at(4, '09:00:00'),
    });
    await insertMovement({
      productId: juiceId,
      movementType: 'sale_issue',
      quantityDelta: -2,
      balanceAfter: 8,
      previousBalance: 10,
      unit: 'unit',
      inputQuantity: 2,
      inputUnit: 'unit',
      referenceType: 'fulfillment_issue',
      referenceId: order2DrinksIssueId,
      recordedBy: drinksCashierId,
      createdAt: at(11, '10:00:02'),
    });
    await insertMovement({
      productId: bunId,
      movementType: 'adjustment',
      quantityDelta: 2,
      balanceAfter: 2,
      previousBalance: 0,
      unit: 'unit',
      inputQuantity: 2,
      inputUnit: 'unit',
      reason: 'Physical count',
      recordedBy: adminId,
      createdAt: at(5, '09:00:00'),
    });
    await insertMovement({
      ingredientId: milkId,
      movementType: 'ingredient_consume',
      quantityDelta: -1,
      balanceAfter: 3,
      previousBalance: 4,
      unit: 'L',
      inputQuantity: 1,
      inputUnit: 'L',
      unitCost: 30,
      totalCost: 30,
      referenceType: 'production_batch',
      referenceId: productionBatch1IdPlaceholder,
      recordedBy: bakerId,
      createdAt: at(6, '09:00:00'),
    });

    // 7. Production batches and consumptions
    const insertBatch = async (input: {
      productId: string;
      planned: number;
      actual: number;
      wastage: number;
      status: string;
      producedAt: string;
      completedAt?: string | null;
      completedBy?: string | null;
    }): Promise<string> => {
      const result = await client.query<IdRow>(
        `INSERT INTO public.production_batches (
           product_id, baker_id, planned_quantity, actual_quantity,
           wastage_quantity, status, produced_at, started_at, completed_at,
           completed_by, notes
         ) VALUES ($1, $2, $3, $4, $5, $6, $7, $7, $8, $9, $10) RETURNING id`,
        [
          input.productId, bakerId, input.planned, input.actual, input.wastage,
          input.status, input.producedAt, input.completedAt ?? null,
          input.completedBy ?? null, `Verify batch ${suffix}`,
        ],
      );
      return result.rows[0].id;
    };

    const batch1Id = await insertBatch({
      productId: breadId,
      planned: 10,
      actual: 9,
      wastage: 1,
      status: 'completed',
      producedAt: at(10, '07:00:00'),
      completedAt: at(10, '08:00:00'),
      completedBy: bakerId,
    });
    const batch2Id = await insertBatch({
      productId: bunId,
      planned: 5,
      actual: 0,
      wastage: 0,
      status: 'draft',
      producedAt: at(12, '07:00:00'),
    });
    const batch3Id = await insertBatch({
      productId: breadId,
      planned: 4,
      actual: 0,
      wastage: 0,
      status: 'cancelled',
      producedAt: at(13, '07:00:00'),
    });
    assert(batch1Id !== batch2Id && batch2Id !== batch3Id, 'Batch ids must be unique');

    await client.query(
      `INSERT INTO public.production_consumptions (batch_id, ingredient_id, quantity_used)
       VALUES ($1, $2, 2), ($1, $3, 1)`,
      [batch1Id, flourId, milkId],
    );

    // 8. Audit log activity
    const activityEntityType = `verify_${suffix}`;
    await client.query(
      `INSERT INTO public.audit_logs (
         actor_id, actor_role, action, entity_type, entity_id, metadata, created_at
       ) VALUES
         ($1, 'admin', $2, $5, $6, '{"step":1}'::jsonb, $7),
         ($3, 'waiter', $2, $5, $8, '{"step":2}'::jsonb, $9),
         ($1, 'admin', $4, $5, $6, '{}'::jsonb, $10)`,
      [
        adminId, `verify_${suffix}_create`, waiterOneId,
        `verify_${suffix}_update`, activityEntityType,
        order1Id, at(10, '11:00:00'), order2Id, at(11, '11:00:00'),
        at(12, '11:00:00'),
      ],
    );

    // ------------------------------------------------------------------
    // Verification checks
    // ------------------------------------------------------------------

    // Sales report
    const sales = await report(
      client,
      'public.report_sales($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, 'day', null, null, null, null, null],
    );
    assertEqual(sales.summary.totalSales, 210, 'Sales total issued value');
    assertEqual(sales.summary.bakerySales, 130, 'Bakery issued value');
    assertEqual(sales.summary.drinksSales, 80, 'Drinks issued value');
    assertEqual(sales.summary.totalQuantityIssued, 5, 'Sales quantity issued');
    assertEqual(sales.summary.issueCount, 3, 'Sales issue count');
    assertEqual(sales.summary.lineCount, 4, 'Sales line count');
    assertEqual(sales.series.length, 15, 'Day series is zero-filled for each day');
    const mar10 = sales.series.find((point: JsonObject) => point.bucket === '2030-03-10');
    const mar11 = sales.series.find((point: JsonObject) => point.bucket === '2030-03-11');
    const mar02 = sales.series.find((point: JsonObject) => point.bucket === '2030-03-02');
    assert(mar10 && mar11 && mar02, 'Series includes expected date buckets');
    assertEqual(mar10.sales, 170, 'Mar 10 sales');
    assertEqual(mar10.bakerySales, 130, 'Mar 10 bakery sales');
    assertEqual(mar10.drinksSales, 40, 'Mar 10 drinks sales');
    assertEqual(mar10.quantityIssued, 4, 'Mar 10 quantity');
    assertEqual(mar11.sales, 40, 'Mar 11 sales');
    assertEqual(mar11.drinksSales, 40, 'Mar 11 drinks sales');
    assertEqual(mar11.quantityIssued, 1, 'Mar 11 quantity');
    assertEqual(mar02.sales, 0, 'Empty day bucket is zero');

    assertEqual(sales.departments.length, 2, 'Sales department breakdown');
    const bakeryDept = sales.departments.find((row: JsonObject) => row.department === 'bakery');
    const drinksDept = sales.departments.find((row: JsonObject) => row.department === 'drinks');
    assertEqual(bakeryDept.sales, 130, 'Sales bakery department');
    assertEqual(bakeryDept.quantityIssued, 3, 'Sales bakery department quantity');
    assertEqual(drinksDept.sales, 80, 'Sales drinks department');
    assertEqual(drinksDept.issueCount, 2, 'Sales drinks department issues');

    assertEqual(sales.categories.length, 2, 'Sales category breakdown');
    assertEqual(sales.categories[0].categoryName, bakeryCatName, 'Category ordered by sales');
    assertEqual(sales.categories[0].sales, 130, 'Bakery category sales');
    assertEqual(sales.categories[1].categoryName, drinksCatName, 'Drinks category');
    assertEqual(sales.categories[1].sales, 80, 'Drinks category sales');

    assertEqual(sales.products.length, 3, 'Sales product top list');
    assertEqual(sales.products[0].productId, breadId, 'Top product bread');
    assertEqual(sales.products[0].productName, breadOriginalName, 'Sales keeps issue snapshot name');
    assertEqual(sales.products[0].sales, 100, 'Bread sales');
    assertEqual(sales.products[0].quantityIssued, 2, 'Bread quantity');
    const juiceSales = sales.products.find((row: JsonObject) => row.productId === juiceId);
    assertEqual(juiceSales.sales, 80, 'Juice sales across two issues');
    assertEqual(juiceSales.issueCount, 2, 'Juice issue count');
    const bunSales = sales.products.find((row: JsonObject) => row.productId === bunId);
    assertEqual(bunSales.sales, 30, 'Bun sales');
    assertEqual(bunSales.categoryName, bakeryCatName, 'Bun snapshot category');

    const salesMonthly = await report(
      client,
      'public.report_sales($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, 'month', null, null, null, null, null],
    );
    assertEqual(salesMonthly.series.length, 1, 'Month granularity single bucket');
    assertEqual(salesMonthly.series[0].bucket, '2030-03-01', 'Month bucket date');
    assertEqual(salesMonthly.series[0].sales, 210, 'Month bucket sales');

    const singleDayFrom = new Date('2030-03-11T00:00:00+03:00').toISOString();
    const singleDayTo = new Date('2030-03-12T00:00:00+03:00').toISOString();
    const salesSingleDay = await report(
      client,
      'public.report_sales($1,$2,$3,$4,$5,$6,$7,$8)',
      [singleDayFrom, singleDayTo, 'day', null, null, null, null, null],
    );
    assertEqual(salesSingleDay.series.length, 1, 'Single-day custom range series');
    assertEqual(salesSingleDay.summary.totalSales, 40, 'Single-day sales');
    assertEqual(salesSingleDay.summary.lineCount, 1, 'Single-day lines');

    const salesBakery = await report(
      client,
      'public.report_sales($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, 'day', 'bakery', null, null, null, null],
    );
    assertEqual(salesBakery.summary.totalSales, 130, 'Sales department filter');
    assertEqual(salesBakery.summary.issueCount, 1, 'Sales department filter issues');
    assertEqual(salesBakery.products.length, 2, 'Sales department product list');

    const salesCategory = await report(
      client,
      'public.report_sales($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, 'day', null, bakeryCategoryId, null, null, null],
    );
    assertEqual(salesCategory.summary.totalSales, 130, 'Sales category filter');
    assertEqual(salesCategory.summary.lineCount, 2, 'Sales category filter lines');

    const salesProduct = await report(
      client,
      'public.report_sales($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, 'day', null, null, breadId, null, null],
    );
    assertEqual(salesProduct.summary.totalSales, 100, 'Sales product filter');
    assertEqual(salesProduct.summary.totalQuantityIssued, 2, 'Sales product quantity');
    assertEqual(salesProduct.products.length, 1, 'Sales product filter result');

    const salesWaiter = await report(
      client,
      'public.report_sales($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, 'day', null, null, null, waiterOneId, null],
    );
    assertEqual(salesWaiter.summary.totalSales, 170, 'Sales waiter filter');
    assertEqual(salesWaiter.summary.issueCount, 2, 'Sales waiter filter issues');
    assertEqual(salesWaiter.summary.lineCount, 3, 'Sales waiter filter lines');

    const salesBakeryEmployee = await report(
      client,
      'public.report_sales($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, 'day', null, null, null, null, bakeryCashierId],
    );
    assertEqual(salesBakeryEmployee.summary.totalSales, 130, 'Sales employee filter bakery');
    const salesDrinksEmployee = await report(
      client,
      'public.report_sales($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, 'day', null, null, null, null, drinksCashierId],
    );
    assertEqual(salesDrinksEmployee.summary.totalSales, 80, 'Sales employee filter drinks');

    const emptyFrom = new Date('2030-04-01T00:00:00+03:00').toISOString();
    const emptyTo = new Date('2030-04-03T00:00:00+03:00').toISOString();
    const salesEmpty = await report(
      client,
      'public.report_sales($1,$2,$3,$4,$5,$6,$7,$8)',
      [emptyFrom, emptyTo, 'day', null, null, null, null, null],
    );
    assertEqual(salesEmpty.summary.totalSales, 0, 'Empty range sales are zero');
    assertEqual(salesEmpty.summary.issueCount, 0, 'Empty range issues are zero');
    assertEqual(salesEmpty.series.length, 2, 'Empty range series remains zero-filled');

    // Orders report
    const orders = await report(
      client,
      'public.report_orders($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [pFrom, pTo, null, null, null, null, null, 1, 20],
    );
    assertEqual(orders.summary.totalOrders, 4, 'Orders total');
    assertEqual(orders.summary.completedOrders, 1, 'Orders completed');
    assertEqual(orders.summary.collectedOrders, 1, 'Orders collected');
    assertEqual(orders.summary.fulfilledOrders, 2, 'Orders fulfilled');
    assertEqual(orders.summary.pendingOrders, 1, 'Orders pending');
    assertEqual(orders.summary.cancelledOrders, 1, 'Orders cancelled');
    assertEqual(orders.summary.orderedValue, 310, 'Orders ordered value excludes cancelled');
    assertEqual(orders.summary.cancelledOrderValue, 50, 'Orders cancelled value');
    assertEqual(orders.summary.issuedValue, 210, 'Orders issued value');
    assertClose(orders.summary.completionRate, 0.3333, 'Orders completion rate', 0.00005);

    const statusMap = new Map<string, JsonObject>(
      orders.statusDistribution.map((row: JsonObject) => [row.status, row]),
    );
    assertEqual(orders.statusDistribution.length, 6, 'Orders status distribution fixed length');
    assertEqual(statusMap.get('ready').orderCount, 1, 'Ready orders');
    assertEqual(statusMap.get('collected').orderCount, 1, 'Collected orders');
    assertEqual(statusMap.get('served').orderCount, 1, 'Served orders');
    assertEqual(statusMap.get('cancelled').orderCount, 1, 'Cancelled orders');
    assertEqual(statusMap.get('open').orderCount, 0, 'Open orders zero-filled');
    assertEqual(statusMap.get('served').orderedValue, 170, 'Served order value');

    const orderBakeryDept = orders.departments.find(
      (row: JsonObject) => row.department === 'bakery',
    );
    const orderDrinksDept = orders.departments.find(
      (row: JsonObject) => row.department === 'drinks',
    );
    assertEqual(orderBakeryDept.orderCount, 2, 'Orders bakery department count');
    assertEqual(orderBakeryDept.orderedValue, 190, 'Orders bakery ordered value');
    assertEqual(orderBakeryDept.quantityOrdered, 5, 'Orders bakery quantity');
    assertEqual(orderDrinksDept.orderCount, 2, 'Orders drinks department count');
    assertEqual(orderDrinksDept.orderedValue, 120, 'Orders drinks ordered value');
    assertEqual(orderDrinksDept.quantityOrdered, 3, 'Orders drinks quantity');

    const ordersByWaiter = new Map<string, JsonObject>(
      orders.waiters.map((row: JsonObject) => [row.waiterId, row]),
    );
    assertEqual(ordersByWaiter.get(waiterOneId).orderCount, 2, 'Waiter One order count');
    assertEqual(ordersByWaiter.get(waiterOneId).completedOrders, 1, 'Waiter One completed');
    assertEqual(ordersByWaiter.get(waiterOneId).cancelledOrders, 1, 'Waiter One cancelled');
    assertEqual(ordersByWaiter.get(waiterOneId).orderedValue, 170, 'Waiter One ordered value');
    assertEqual(ordersByWaiter.get(waiterTwoId).orderCount, 1, 'Waiter Two order count');
    assertEqual(ordersByWaiter.get(waiterThreeId).pendingOrders, 1, 'Waiter Three pending');

    assertEqual(orders.rows.length, 4, 'Orders rows');
    assertEqual(orders.rows[0].id, order4Id, 'Orders rows newest first');
    assertEqual(orders.rows[0].fulfillments[0].department, 'bakery', 'Order 4 fulfillment');
    assertEqual(orders.rows[0].fulfillments[0].status, 'ready', 'Order 4 fulfillment status');
    const order1Row = orders.rows.find((row: JsonObject) => row.id === order1Id);
    const order2Row = orders.rows.find((row: JsonObject) => row.id === order2Id);
    const order3Row = orders.rows.find((row: JsonObject) => row.id === order3Id);
    assertEqual(order1Row.issuedAmount, 170, 'Order 1 issued amount');
    assertEqual(order1Row.totalAmount, 170, 'Order 1 total');
    assertEqual(order1Row.fulfillments.length, 2, 'Order 1 has two fulfillments');
    assertEqual(order2Row.issuedAmount, 40, 'Order 2 partial issued amount');
    assertEqual(order2Row.totalAmount, 80, 'Order 2 ordered value');
    assertEqual(order3Row.issuedAmount, 0, 'Cancelled order issued amount');
    assertEqual(order3Row.status, 'cancelled', 'Order 3 cancelled');

    const ordersPaged = await report(
      client,
      'public.report_orders($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [pFrom, pTo, null, null, null, null, null, 2, 2],
    );
    assertEqual(ordersPaged.rows.length, 2, 'Orders page size');
    assertEqual(ordersPaged.pagination.total, 4, 'Orders pagination total');
    assertEqual(ordersPaged.pagination.totalPages, 2, 'Orders total pages');
    assertEqual(ordersPaged.rows[0].id, order2Id, 'Orders page 2 first row');
    assertEqual(ordersPaged.rows[1].id, order1Id, 'Orders page 2 second row');

    const ordersServed = await report(
      client,
      'public.report_orders($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [pFrom, pTo, 'served', null, null, null, null, 1, 20],
    );
    assertEqual(ordersServed.summary.totalOrders, 1, 'Served order filter total');
    assertEqual(ordersServed.summary.completionRate, 1, 'Served filter completion rate');
    assertEqual(ordersServed.rows[0].id, order1Id, 'Served order row');

    const ordersCollected = await report(
      client,
      'public.report_orders($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [pFrom, pTo, 'collected', null, null, null, null, 1, 20],
    );
    assertEqual(ordersCollected.summary.totalOrders, 1, 'Collected order filter total');
    assertEqual(ordersCollected.summary.fulfilledOrders, 1, 'Collected counts as fulfilled');
    assertEqual(ordersCollected.summary.issuedValue, 40, 'Partial order issued value');

    const ordersBakeryFilter = await report(
      client,
      'public.report_orders($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [pFrom, pTo, null, 'bakery', null, null, null, 1, 20],
    );
    assertEqual(ordersBakeryFilter.summary.totalOrders, 2, 'Orders bakery department filter');
    assertEqual(ordersBakeryFilter.summary.orderedValue, 230, 'Bakery filter ordered value');
    assertEqual(ordersBakeryFilter.summary.pendingOrders, 1, 'Bakery filter pending');
    assertEqual(ordersBakeryFilter.rows[0].id, order4Id, 'Bakery filter newest order');

    const ordersWaiterFilter = await report(
      client,
      'public.report_orders($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [pFrom, pTo, null, null, waiterOneId, null, null, 1, 20],
    );
    assertEqual(ordersWaiterFilter.summary.totalOrders, 2, 'Orders waiter filter');
    assertEqual(ordersWaiterFilter.summary.cancelledOrders, 1, 'Orders waiter cancelled');
    assertEqual(ordersWaiterFilter.summary.orderedValue, 170, 'Orders waiter ordered value');

    const ordersEmployeeFilter = await report(
      client,
      'public.report_orders($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [pFrom, pTo, null, null, null, bakeryCashierId, null, 1, 20],
    );
    assertEqual(ordersEmployeeFilter.summary.totalOrders, 1, 'Orders employee filter');
    assertEqual(ordersEmployeeFilter.rows[0].id, order1Id, 'Orders employee filter row');

    const ordersSearch = await report(
      client,
      'public.report_orders($1,$2,$3,$4,$5,$6,$7,$8,$9)',
      [pFrom, pTo, null, null, null, null, `V-${suffix}-2`, 1, 20],
    );
    assertEqual(ordersSearch.summary.totalOrders, 1, 'Orders search filter');
    assertEqual(ordersSearch.rows[0].id, order2Id, 'Orders search row');

    // Products report
    const products = await report(
      client,
      'public.report_products($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, null, null, null, null, null, suffix, 'sales_desc', 1, 20],
    );
    assertEqual(products.summary.totalProducts, 4, 'Products total catalog with search');
    assertEqual(products.summary.productsWithSales, 3, 'Products with sales');
    assertEqual(products.summary.totalSales, 210, 'Products total sales');
    assertEqual(products.summary.totalQuantityIssued, 5, 'Products quantity');
    assertEqual(products.rows.length, 4, 'Products rows');
    assertEqual(products.rows[0].productId, breadId, 'Products sort sales desc');
    assertEqual(products.rows[1].productId, juiceId, 'Products second by sales');
    assertEqual(products.rows[2].productId, bunId, 'Products third by sales');
    assertEqual(products.rows[3].productId, cakeId, 'Products zero-sales row last');

    const breadProduct = products.rows.find((row: JsonObject) => row.productId === breadId);
    assertEqual(breadProduct.productName, breadOriginalName, 'Product snapshot name preserved');
    assertEqual(breadProduct.currentProductName, breadRenamed, 'Product current name shown');
    assertEqual(breadProduct.categoryName, bakeryCatName, 'Product snapshot category');
    assertEqual(breadProduct.currentCategoryName, bakeryCatName, 'Product current category');
    assertEqual(breadProduct.department, 'bakery', 'Product department');
    assertEqual(breadProduct.sales, 100, 'Product sales');
    assertEqual(breadProduct.quantityIssued, 2, 'Product quantity');
    assertEqual(breadProduct.orderCount, 1, 'Product order count');
    assert(breadProduct.lastIssuedAt, 'Product last issued at');
    assertEqual(breadProduct.isActive, true, 'Product active flag');
    assertEqual(breadProduct.isAvailable, true, 'Product available flag');

    const cakeProduct = products.rows.find((row: JsonObject) => row.productId === cakeId);
    assertEqual(cakeProduct.sales, 0, 'Zero-sales product included');
    assertEqual(cakeProduct.issueCount, 0, 'Zero-sales product issue count');
    assertEqual(cakeProduct.lastIssuedAt, null, 'Zero-sales product last issued null');
    assertEqual(cakeProduct.productName, `Verify Cake ${suffix}`, 'Zero-sales product current name');

    const productsAsc = await report(
      client,
      'public.report_products($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, null, null, null, null, null, suffix, 'sales_asc', 1, 20],
    );
    assertEqual(productsAsc.rows[0].productId, cakeId, 'Products sales asc least-selling first');

    const productsCategory = await report(
      client,
      'public.report_products($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, null, bakeryCategoryId, null, null, null, suffix, 'sales_desc', 1, 20],
    );
    assertEqual(productsCategory.summary.totalProducts, 3, 'Products category filter');
    assertEqual(productsCategory.summary.productsWithSales, 2, 'Products category with sales');
    assertEqual(productsCategory.summary.totalSales, 130, 'Products category sales');
    assertEqual(productsCategory.summary.totalQuantityIssued, 3, 'Products category quantity');

    const productsDrinks = await report(
      client,
      'public.report_products($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, 'drinks', null, null, null, null, suffix, 'sales_desc', 1, 20],
    );
    assertEqual(productsDrinks.summary.totalProducts, 1, 'Products drinks department');
    assertEqual(productsDrinks.rows[0].productId, juiceId, 'Products drinks row');
    assertEqual(productsDrinks.summary.productsWithSales, 1, 'Products drinks with sales');

    const productsByWaiter = await report(
      client,
      'public.report_products($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, null, null, null, waiterOneId, null, suffix, 'sales_desc', 1, 20],
    );
    assertEqual(productsByWaiter.summary.totalSales, 170, 'Products waiter filter sales');
    assertEqual(productsByWaiter.summary.productsWithSales, 3, 'Products waiter with sales');

    // Waiters report
    const waitersAll = await report(
      client,
      'public.report_waiters($1,$2,$3,$4,$5,$6,$7)',
      [pFrom, pTo, null, 'Demo Waiter One', true, 1, 20],
    );
    assertEqual(waitersAll.summary.totalWaiters, 1, 'Waiters search total');
    assertEqual(waitersAll.summary.activeWaiters, 1, 'Waiters active');
    assertEqual(waitersAll.summary.outstandingWaiters, 1, 'Waiters with outstanding');
    assertClose(waitersAll.summary.totalDebits, base.totalDebits + 170, 'Waiters debits delta');
    assertClose(waitersAll.summary.totalCredits, base.totalCredits + 30, 'Waiters credits delta');
    assertClose(
      waitersAll.summary.totalOutstanding,
      base.outstanding + 140,
      'Waiters outstanding delta',
    );
    assertClose(
      waitersAll.summary.totalBakeryOutstanding,
      base.bakeryOutstanding + 100,
      'Waiters bakery outstanding delta',
    );
    assertClose(
      waitersAll.summary.totalDrinksOutstanding,
      base.drinksOutstanding + 40,
      'Waiters drinks outstanding delta',
    );
    assertEqual(waitersAll.summary.periodDebits, 170, 'Waiters period debits');
    assertEqual(waitersAll.summary.periodCredits, 30, 'Waiters period credits');
    assertEqual(waitersAll.summary.paymentsReceived, 30, 'Waiters payments received');
    assertEqual(waitersAll.rows.length, 1, 'Waiters row');
    const waiterRow = waitersAll.rows[0];
    assertClose(waiterRow.outstandingBalance, base.outstanding + 140, 'Waiter row outstanding');
    assertClose(
      waiterRow.overallOutstandingBalance,
      base.outstanding + 140,
      'Waiter row overall outstanding',
    );
    assertClose(waiterRow.totalDebits, base.totalDebits + 170, 'Waiter row debits');
    assertClose(waiterRow.totalCredits, base.totalCredits + 30, 'Waiter row credits');
    assertClose(waiterRow.bakeryDebits, base.bakeryDebits + 130, 'Waiter row bakery debits');
    assertClose(waiterRow.bakeryCredits, base.bakeryCredits + 30, 'Waiter row bakery credits');
    assertClose(
      waiterRow.bakeryOutstanding,
      base.bakeryOutstanding + 100,
      'Waiter row bakery outstanding',
    );
    assertClose(waiterRow.drinksDebits, base.drinksDebits + 40, 'Waiter row drinks debits');
    assertClose(waiterRow.drinksCredits, base.drinksCredits, 'Waiter row drinks credits');
    assertClose(
      waiterRow.drinksOutstanding,
      base.drinksOutstanding + 40,
      'Waiter row drinks outstanding',
    );
    assertEqual(waiterRow.entryCount, base.entryCount + 3, 'Waiter row lifetime entries');
    assertEqual(waiterRow.periodEntryCount, 3, 'Waiter row period entries');
    assertEqual(waiterRow.periodDebits, 170, 'Waiter row period debits');
    assertEqual(waiterRow.periodCredits, 30, 'Waiter row period credits');
    assertEqual(waiterRow.paymentsReceived, 30, 'Waiter row payments received');

    const waitersBakery = await report(
      client,
      'public.report_waiters($1,$2,$3,$4,$5,$6,$7)',
      [pFrom, pTo, 'bakery', 'Demo Waiter One', true, 1, 20],
    );
    assertClose(waitersBakery.summary.totalDebits, base.bakeryDebits + 130, 'Waiters bakery debits');
    assertClose(waitersBakery.summary.totalCredits, base.bakeryCredits + 30, 'Waiters bakery credits');
    assertClose(
      waitersBakery.summary.totalOutstanding,
      base.bakeryOutstanding + 100,
      'Waiters bakery outstanding',
    );
    assertClose(waitersBakery.summary.totalDrinksOutstanding, base.drinksOutstanding + 40, 'Waiters bakery filter drinks outstanding all-time');
    assertEqual(waitersBakery.summary.periodDebits, 130, 'Waiters bakery period debits');
    assertEqual(waitersBakery.summary.periodCredits, 30, 'Waiters bakery period credits');
    assertEqual(waitersBakery.summary.paymentsReceived, 30, 'Waiters bakery payments');
    assertClose(waitersBakery.rows[0].outstandingBalance, base.bakeryOutstanding + 100, 'Waiters bakery row outstanding');
    assertClose(waitersBakery.rows[0].overallOutstandingBalance, base.outstanding + 140, 'Waiters bakery row overall outstanding');
    assertEqual(waitersBakery.rows[0].outstandingBalance, waitersBakery.summary.totalOutstanding, 'Waiters bakery row matches summary');

    const waitersDrinks = await report(
      client,
      'public.report_waiters($1,$2,$3,$4,$5,$6,$7)',
      [pFrom, pTo, 'drinks', 'Demo Waiter One', true, 1, 20],
    );
    assertClose(waitersDrinks.summary.totalDebits, base.drinksDebits + 40, 'Waiters drinks debits');
    assertClose(waitersDrinks.summary.totalCredits, base.drinksCredits, 'Waiters drinks credits');
    assertClose(waitersDrinks.summary.totalOutstanding, base.drinksOutstanding + 40, 'Waiters drinks outstanding');
    assertEqual(waitersDrinks.summary.periodDebits, 40, 'Waiters drinks period debits');
    assertEqual(waitersDrinks.summary.periodCredits, 0, 'Waiters drinks period credits');
    assertEqual(waitersDrinks.summary.paymentsReceived, 0, 'Waiters drinks payments');
    assertClose(waitersDrinks.rows[0].outstandingBalance, base.drinksOutstanding + 40, 'Waiters drinks row outstanding');

    const waitersNoMatch = await report(
      client,
      'public.report_waiters($1,$2,$3,$4,$5,$6,$7)',
      [pFrom, pTo, null, 'No Such Waiter', false, 1, 20],
    );
    assertEqual(waitersNoMatch.summary.totalWaiters, 0, 'Waiters no match total');
    assertEqual(waitersNoMatch.rows.length, 0, 'Waiters no match rows');
    assertEqual(waitersNoMatch.pagination.totalPages, 0, 'Waiters no match totalPages');

    // Waiter transactions report
    const transactions = await report(
      client,
      'public.report_waiter_transactions($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, null, null, 1, 20],
    );
    assertEqual(transactions.summary.totalEntries, 4, 'Transactions total entries');
    assertEqual(transactions.summary.totalDebits, 210, 'Transactions total debits');
    assertEqual(transactions.summary.totalCredits, 30, 'Transactions total credits');
    assertEqual(transactions.summary.netChange, 180, 'Transactions net change');
    assertEqual(transactions.summary.paymentsReceived, 30, 'Transactions payments received');
    assertEqual(transactions.rows.length, 4, 'Transactions rows');
    assertEqual(transactions.rows[0].entryType, 'credit_settlement', 'Transactions newest first');
    assertEqual(transactions.rows[0].direction, 'credit', 'Credit direction');
    assertEqual(transactions.rows[0].amount, 30, 'Credit amount');
    assertEqual(transactions.rows[0].waiterName, 'Demo Waiter One', 'Transaction waiter name');
    assertEqual(transactions.rows[0].orderNumber, null, 'Credit has no order');
    const breadDebit = transactions.rows.find((row: JsonObject) => row.amount === 130);
    assertEqual(breadDebit.entryType, 'debit_issuance', 'Debit entry type');
    assertEqual(breadDebit.department, 'bakery', 'Debit department');
    assertEqual(breadDebit.orderNumber, `V-${suffix}-1`, 'Debit order number');
    assertEqual(breadDebit.recordedByName, 'Demo Bakery Cashier', 'Debit recorded by');

    const transactionsWaiter = await report(
      client,
      'public.report_waiter_transactions($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, waiterOneId, null, null, null, 1, 20],
    );
    assertEqual(transactionsWaiter.summary.totalEntries, 3, 'Waiter transactions entries');
    assertEqual(transactionsWaiter.summary.totalDebits, 170, 'Waiter transactions debits');
    assertEqual(transactionsWaiter.summary.totalCredits, 30, 'Waiter transactions credits');
    assertEqual(transactionsWaiter.summary.netChange, 140, 'Waiter transactions net');
    assertEqual(transactionsWaiter.summary.paymentsReceived, 30, 'Waiter transactions payments');

    const transactionsCredit = await report(
      client,
      'public.report_waiter_transactions($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, 'credit_settlement', null, 1, 20],
    );
    assertEqual(transactionsCredit.summary.totalEntries, 1, 'Credit settlement count');
    assertEqual(transactionsCredit.summary.netChange, -30, 'Credit-only net change');
    assertEqual(transactionsCredit.rows[0].amount, 30, 'Credit-only row amount');

    const transactionsDrinks = await report(
      client,
      'public.report_waiter_transactions($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, 'drinks', null, null, 1, 20],
    );
    assertEqual(transactionsDrinks.summary.totalEntries, 2, 'Drinks transactions entries');
    assertEqual(transactionsDrinks.summary.totalDebits, 80, 'Drinks transactions debits');
    assertEqual(transactionsDrinks.summary.totalCredits, 0, 'Drinks transactions credits');

    const transactionsEmployee = await report(
      client,
      'public.report_waiter_transactions($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, null, bakeryCashierId, 1, 20],
    );
    assertEqual(transactionsEmployee.summary.totalEntries, 1, 'Transactions employee filter');
    assertEqual(transactionsEmployee.rows[0].amount, 130, 'Transactions employee amount');

    const transactionsPaged = await report(
      client,
      'public.report_waiter_transactions($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, null, null, 2, 2],
    );
    assertEqual(transactionsPaged.rows.length, 2, 'Transactions pagination rows');
    assertEqual(transactionsPaged.pagination.total, 4, 'Transactions pagination total');
    assertEqual(transactionsPaged.pagination.totalPages, 2, 'Transactions total pages');

    const transactionsToMar11From = new Date('2030-03-01T00:00:00+03:00').toISOString();
    const transactionsToMar11To = new Date('2030-03-12T00:00:00+03:00').toISOString();
    const transactionsBeforePayment = await report(
      client,
      'public.report_waiter_transactions($1,$2,$3,$4,$5,$6,$7,$8)',
      [transactionsToMar11From, transactionsToMar11To, null, null, null, null, 1, 20],
    );
    assertEqual(transactionsBeforePayment.summary.totalEntries, 3, 'Transactions date boundary');
    assertEqual(transactionsBeforePayment.summary.totalCredits, 0, 'Transactions before payment credits');

    // Inventory levels (current snapshot)
    const levels = await report(
      client,
      'public.report_inventory_levels($1,$2,$3,$4,$5,$6,$7)',
      [null, null, 'all', null, suffix, 1, 20],
    );
    assertEqual(levels.summary.totalItems, 6, 'Inventory levels total items');
    assertEqual(levels.summary.ingredientCount, 3, 'Inventory levels ingredients');
    assertEqual(levels.summary.productCount, 3, 'Inventory levels products');
    assertEqual(levels.summary.lowStockCount, 4, 'Inventory levels low stock');
    assertEqual(levels.summary.outOfStockCount, 2, 'Inventory levels out of stock');
    assertEqual(levels.summary.inStockCount, 4, 'Inventory levels in stock');
    assertEqual(levels.summary.totalIngredientValueEtb, 100, 'Inventory levels ingredient valuation');
    assertEqual(levels.summary.ingredientsWithoutCostCount, 1, 'Inventory levels missing cost');
    assertEqual(levels.rows.length, 6, 'Inventory levels rows');

    const levelByItem = new Map<string, JsonObject>(
      levels.rows.map((row: JsonObject) => [row.itemId, row]),
    );
    const flourLevel = levelByItem.get(flourId);
    assertEqual(flourLevel.itemType, 'ingredient', 'Flour item type');
    assertEqual(flourLevel.name, `Verify Flour ${suffix}`, 'Flour level name');
    assertEqual(flourLevel.departmentScope, 'bakery', 'Flour department scope');
    assertEqual(flourLevel.categoryName, `Verify Inv Bakery ${suffix}`, 'Flour inventory category');
    assertEqual(flourLevel.quantityOnHand, 2, 'Flour quantity');
    assertEqual(flourLevel.lowStockThreshold, 5, 'Flour threshold');
    assertEqual(flourLevel.isLowStock, true, 'Flour low stock flag');
    assertEqual(flourLevel.isOutOfStock, false, 'Flour out of stock flag');
    assertEqual(flourLevel.unitCostEtb, 50, 'Flour uses average cost first');
    assertEqual(flourLevel.costSource, 'average', 'Flour cost source average');
    assertEqual(flourLevel.valuationEtb, 100, 'Flour valuation');

    const milkLevel = levelByItem.get(milkId);
    assertEqual(milkLevel.quantityOnHand, 0, 'Milk zero stock');
    assertEqual(milkLevel.isLowStock, true, 'Milk low stock includes zero stock');
    assertEqual(milkLevel.isOutOfStock, true, 'Milk out of stock');
    assertEqual(milkLevel.unitCostEtb, 30, 'Milk falls back to latest cost');
    assertEqual(milkLevel.costSource, 'latest', 'Milk cost source latest');
    assertEqual(milkLevel.valuationEtb, 0, 'Milk zero valuation');

    const syrupLevel = levelByItem.get(syrupId);
    assertEqual(syrupLevel.isLowStock, false, 'Zero threshold is not low stock');
    assertEqual(syrupLevel.costSource, 'none', 'Syrup cost source none');
    assertEqual(syrupLevel.unitCostEtb, null, 'Syrup cost null');
    assertEqual(syrupLevel.valuationEtb, null, 'Syrup valuation null');

    const breadLevel = levelByItem.get(breadId);
    assertEqual(breadLevel.itemType, 'product', 'Bread level item type');
    assertEqual(breadLevel.department, 'bakery', 'Bread level department');
    assertEqual(breadLevel.quantityOnHand, 7, 'Bread finished stock');
    assertEqual(breadLevel.isLowStock, false, 'Bread not low stock');
    assertEqual(breadLevel.isOutOfStock, false, 'Bread not out of stock');
    assertEqual(breadLevel.costSource, 'none', 'Finished product has no cost');
    assertEqual(breadLevel.valuationEtb, null, 'Finished product is not valued');

    const cakeLevel = levelByItem.get(cakeId);
    assertEqual(cakeLevel.quantityOnHand, 0, 'Cake has no stock row');
    assertEqual(cakeLevel.isLowStock, true, 'Cake low stock');
    assertEqual(cakeLevel.isOutOfStock, true, 'Cake out of stock');

    const bunLevel = levelByItem.get(bunId);
    assertEqual(bunLevel.quantityOnHand, 2, 'Bun stock');
    assertEqual(bunLevel.isLowStock, true, 'Bun low stock');
    assertEqual(bunLevel.isOutOfStock, false, 'Bun not out of stock');

    assert(!levelByItem.has(juiceId), 'Untracked finished product excluded from levels');

    const levelsIngredients = await report(
      client,
      'public.report_inventory_levels($1,$2,$3,$4,$5,$6,$7)',
      [null, 'ingredient', 'all', null, suffix, 1, 20],
    );
    assertEqual(levelsIngredients.summary.totalItems, 3, 'Ingredient levels count');
    assertEqual(levelsIngredients.summary.lowStockCount, 2, 'Ingredient levels low count');
    assertEqual(levelsIngredients.summary.outOfStockCount, 1, 'Ingredient levels out count');
    assertEqual(levelsIngredients.summary.inStockCount, 2, 'Ingredient levels in stock count');

    const levelsProducts = await report(
      client,
      'public.report_inventory_levels($1,$2,$3,$4,$5,$6,$7)',
      [null, 'product', 'all', null, suffix, 1, 20],
    );
    assertEqual(levelsProducts.summary.totalItems, 3, 'Product levels count');
    assertEqual(levelsProducts.summary.lowStockCount, 2, 'Product levels low count');
    assertEqual(levelsProducts.summary.inStockCount, 2, 'Product levels in stock count');
    assertEqual(levelsProducts.summary.totalIngredientValueEtb, 0, 'Products not valued');

    const levelsBakery = await report(
      client,
      'public.report_inventory_levels($1,$2,$3,$4,$5,$6,$7)',
      ['bakery', null, 'all', null, suffix, 1, 20],
    );
    assertEqual(levelsBakery.summary.totalItems, 5, 'Bakery levels include shared ingredient');
    assertEqual(levelsBakery.summary.productCount, 3, 'Bakery levels product count');
    assertEqual(levelsBakery.summary.ingredientCount, 2, 'Bakery levels ingredient count');
    assertEqual(levelsBakery.summary.inStockCount, 3, 'Bakery levels in stock');
    assertEqual(levelsBakery.summary.ingredientsWithoutCostCount, 0, 'Bakery levels missing cost');

    const levelsDrinks = await report(
      client,
      'public.report_inventory_levels($1,$2,$3,$4,$5,$6,$7)',
      ['drinks', null, 'all', null, suffix, 1, 20],
    );
    assertEqual(levelsDrinks.summary.totalItems, 2, 'Drinks levels count');
    assertEqual(levelsDrinks.summary.ingredientCount, 2, 'Drinks levels ingredients');
    assertEqual(levelsDrinks.summary.productCount, 0, 'Untracked drinks product excluded');
    assertEqual(levelsDrinks.summary.lowStockCount, 1, 'Drinks levels low count');
    assertEqual(levelsDrinks.summary.outOfStockCount, 1, 'Drinks levels out count');
    assertEqual(levelsDrinks.summary.inStockCount, 1, 'Drinks levels in stock count');
    assertEqual(levelsDrinks.summary.ingredientsWithoutCostCount, 1, 'Drinks missing cost');

    const levelsLow = await report(
      client,
      'public.report_inventory_levels($1,$2,$3,$4,$5,$6,$7)',
      [null, null, 'low', null, suffix, 1, 20],
    );
    assertEqual(levelsLow.summary.totalItems, 4, 'Low stock filter count');
    assertEqual(levelsLow.summary.lowStockCount, 4, 'Low stock filter low count');
    assertEqual(levelsLow.summary.outOfStockCount, 2, 'Low stock filter includes out-of-stock');
    assert(levelsLow.rows.every((row: JsonObject) => row.isLowStock), 'Low filter only low rows');

    const levelsOut = await report(
      client,
      'public.report_inventory_levels($1,$2,$3,$4,$5,$6,$7)',
      [null, null, 'out', null, suffix, 1, 20],
    );
    assertEqual(levelsOut.summary.totalItems, 2, 'Out of stock filter count');
    assert(levelsOut.rows.every((row: JsonObject) => row.isOutOfStock), 'Out filter only out rows');

    const levelsIngredientCategory = await report(
      client,
      'public.report_inventory_levels($1,$2,$3,$4,$5,$6,$7)',
      [null, 'ingredient', 'all', invBakeryCategoryId, suffix, 1, 20],
    );
    assertEqual(levelsIngredientCategory.summary.totalItems, 1, 'Ingredient category filter');
    assertEqual(levelsIngredientCategory.rows[0].itemId, flourId, 'Ingredient category row');

    const levelsProductCategory = await report(
      client,
      'public.report_inventory_levels($1,$2,$3,$4,$5,$6,$7)',
      [null, 'product', 'all', bakeryCategoryId, suffix, 1, 20],
    );
    assertEqual(levelsProductCategory.summary.totalItems, 3, 'Product category filter');

    const levelsRenamedSearch = await report(
      client,
      'public.report_inventory_levels($1,$2,$3,$4,$5,$6,$7)',
      [null, null, 'all', null, `Renamed ${suffix}`, 1, 20],
    );
    assertEqual(levelsRenamedSearch.summary.totalItems, 1, 'Levels search matches current product name');
    assertEqual(levelsRenamedSearch.rows[0].itemId, breadId, 'Renamed product level row');

    const levelsPaged = await report(
      client,
      'public.report_inventory_levels($1,$2,$3,$4,$5,$6,$7)',
      [null, null, 'all', null, suffix, 2, 2],
    );
    assertEqual(levelsPaged.rows.length, 2, 'Levels pagination page size');
    assertEqual(levelsPaged.pagination.total, 6, 'Levels pagination total');
    assertEqual(levelsPaged.pagination.totalPages, 3, 'Levels pagination total pages');

    // Inventory movements
    const movements = await report(
      client,
      'public.report_inventory_movements($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, null, null, null, null, null, null, null, 1, 20],
    );
    assertEqual(movements.summary.totalMovements, 6, 'Movements total count');
    assertEqual(movements.summary.totalCostEtb, 255, 'Movements total cost');
    assertEqual(movements.summary.movementsWithoutCostCount, 3, 'Movements without cost');
    assertEqual(movements.byType.length, 7, 'Movements byType fixed length');
    const typeMap = new Map<string, JsonObject>(
      movements.byType.map((row: JsonObject) => [row.movementType, row]),
    );
    assertEqual(typeMap.get('purchase_in').movementCount, 1, 'Purchase in count');
    assertEqual(typeMap.get('purchase_in').totalCostEtb, 200, 'Purchase in cost');
    assertEqual(typeMap.get('wastage').movementCount, 1, 'Wastage count');
    assertEqual(typeMap.get('wastage').totalCostEtb, 25, 'Wastage cost');
    assertEqual(typeMap.get('ingredient_consume').movementCount, 1, 'Consume count');
    assertEqual(typeMap.get('ingredient_consume').totalCostEtb, 30, 'Consume cost');
    assertEqual(typeMap.get('production_in').movementCount, 1, 'Production in count');
    assertEqual(typeMap.get('production_in').totalCostEtb, 0, 'Production in zero cost');
    assertEqual(typeMap.get('sale_issue').movementCount, 1, 'Sale issue count');
    assertEqual(typeMap.get('adjustment').movementCount, 1, 'Adjustment count');
    assertEqual(typeMap.get('reversal').movementCount, 0, 'Reversal zero-filled');

    assertEqual(movements.items.length, 5, 'Movement item aggregation rows');
    const movementItemMap = new Map<string, JsonObject>(
      movements.items.map((row: JsonObject) => [row.itemId, row]),
    );
    const flourMovements = movementItemMap.get(flourId);
    assertEqual(flourMovements.movementCount, 2, 'Flour movement count');
    assertEqual(flourMovements.quantityIn, 5, 'Flour quantity in');
    assertEqual(flourMovements.quantityOut, 0.5, 'Flour quantity out');
    assertEqual(flourMovements.netQuantity, 4.5, 'Flour net quantity');
    assertEqual(flourMovements.totalCostEtb, 225, 'Flour movement cost');
    assertEqual(movementItemMap.get(milkId).netQuantity, -1, 'Milk net quantity');
    assertEqual(movementItemMap.get(breadId).netQuantity, 3, 'Bread net quantity');
    assertEqual(movementItemMap.get(juiceId).netQuantity, -2, 'Juice net quantity');
    assertEqual(movementItemMap.get(bunId).netQuantity, 2, 'Bun net quantity');

    assertEqual(movements.rows.length, 6, 'Movement rows count');
    assertEqual(movements.rows[0].itemId, juiceId, 'Movements newest first');
    assertEqual(movements.rows[0].movementType, 'sale_issue', 'Newest movement type');
    const wasteRow = movements.rows.find((row: JsonObject) => row.movementType === 'wastage');
    assertEqual(wasteRow.itemName, `Verify Flour ${suffix}`, 'Wastage row item');
    assertEqual(wasteRow.departmentScope, 'bakery', 'Wastage row scope');
    assertEqual(wasteRow.quantityDelta, -0.5, 'Wastage delta');
    assertEqual(wasteRow.previousBalance, 7, 'Wastage previous balance');
    assertEqual(wasteRow.balanceAfter, 6.5, 'Wastage balance after');
    assertEqual(wasteRow.inputQuantity, 0.5, 'Wastage input quantity');
    assertEqual(wasteRow.inputUnit, 'kg', 'Wastage input unit');
    assertEqual(wasteRow.unitCostEtb, 50, 'Wastage unit cost');
    assertEqual(wasteRow.totalCostEtb, 25, 'Wastage total cost');
    assertEqual(wasteRow.reason, 'Spill during prep', 'Wastage reason');
    assertEqual(wasteRow.recordedByName, 'Demo Baker', 'Wastage recorded by');

    const movementsWastage = await report(
      client,
      'public.report_inventory_movements($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, null, null, 'wastage', null, null, null, null, 1, 20],
    );
    assertEqual(movementsWastage.summary.totalMovements, 1, 'Wastage filter count');
    assertEqual(movementsWastage.summary.totalCostEtb, 25, 'Wastage filter cost');
    assertEqual(movementsWastage.summary.movementsWithoutCostCount, 0, 'Wastage filter no-cost count');
    assertEqual(movementsWastage.rows[0].movementType, 'wastage', 'Wastage filter row');

    const movementsIngredient = await report(
      client,
      'public.report_inventory_movements($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, null, 'ingredient', null, null, null, null, null, 1, 20],
    );
    assertEqual(movementsIngredient.summary.totalMovements, 3, 'Movement ingredient type filter');
    assertEqual(movementsIngredient.summary.movementsWithoutCostCount, 0, 'Ingredient movements all costed');

    const movementsBakery = await report(
      client,
      'public.report_inventory_movements($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, 'bakery', null, null, null, null, null, null, 1, 20],
    );
    assertEqual(movementsBakery.summary.totalMovements, 5, 'Movement department filter');
    assertEqual(movementsBakery.summary.totalCostEtb, 255, 'Movement department cost');
    assertEqual(movementsBakery.summary.movementsWithoutCostCount, 2, 'Movement department no-cost');

    const movementsEmployee = await report(
      client,
      'public.report_inventory_movements($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, null, null, null, null, null, bakerId, null, 1, 20],
    );
    assertEqual(movementsEmployee.summary.totalMovements, 3, 'Movement employee filter');
    assertEqual(movementsEmployee.summary.totalCostEtb, 55, 'Movement employee cost');
    assertEqual(movementsEmployee.summary.movementsWithoutCostCount, 1, 'Movement employee no-cost');

    const movementsProduct = await report(
      client,
      'public.report_inventory_movements($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, null, null, null, null, breadId, null, null, 1, 20],
    );
    assertEqual(movementsProduct.summary.totalMovements, 1, 'Movement product filter');
    assertEqual(movementsProduct.rows[0].movementType, 'production_in', 'Movement product row');

    const movementsIngredientId = await report(
      client,
      'public.report_inventory_movements($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, null, null, null, milkId, null, null, null, 1, 20],
    );
    assertEqual(movementsIngredientId.summary.totalMovements, 1, 'Movement ingredient id filter');
    assertEqual(movementsIngredientId.rows[0].movementType, 'ingredient_consume', 'Movement ingredient row');

    const movementsSearch = await report(
      client,
      'public.report_inventory_movements($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, null, null, null, null, null, null, 'Spill', 1, 20],
    );
    assertEqual(movementsSearch.summary.totalMovements, 1, 'Movement reason search');
    assertEqual(movementsSearch.rows[0].movementType, 'wastage', 'Movement reason search row');

    const movementsRangeFrom = new Date('2030-03-02T00:00:00+03:00').toISOString();
    const movementsRangeTo = new Date('2030-03-04T00:00:00+03:00').toISOString();
    const movementsRange = await report(
      client,
      'public.report_inventory_movements($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [movementsRangeFrom, movementsRangeTo, null, null, null, null, null, null, null, 1, 20],
    );
    assertEqual(movementsRange.summary.totalMovements, 2, 'Movement custom range count');
    assertEqual(movementsRange.summary.totalCostEtb, 225, 'Movement custom range cost');

    const movementsPaged = await report(
      client,
      'public.report_inventory_movements($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',
      [pFrom, pTo, null, null, null, null, null, null, null, 2, 2],
    );
    assertEqual(movementsPaged.rows.length, 2, 'Movement pagination rows');
    assertEqual(movementsPaged.pagination.total, 6, 'Movement pagination total');
    assertEqual(movementsPaged.pagination.totalPages, 3, 'Movement pagination total pages');

    // Inventory receipts
    const receipts = await report(
      client,
      'public.report_inventory_receipts($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, null, null, 1, 20],
    );
    assertEqual(receipts.summary.totalReceipts, 3, 'Receipts total');
    assertEqual(receipts.summary.totalCostEtb, 260, 'Receipts total cost');
    assertEqual(receipts.summary.receiptsWithoutCostCount, 1, 'Receipts without cost');
    assertEqual(receipts.summary.distinctIngredients, 2, 'Receipts distinct ingredients');
    assertEqual(receipts.summary.partialDeliveries, 1, 'Receipts partial deliveries');
    assertEqual(receipts.rows.length, 3, 'Receipts rows');
    assertEqual(receipts.rows[0].ingredientId, milkId, 'Receipts newest first');
    assertEqual(receipts.rows[0].unitOfMeasure, 'L', 'Receipt 3 unit');
    assertEqual(receipts.rows[0].totalCostEtb, 60, 'Receipt 3 total cost');
    assertEqual(receipts.rows[0].unitCostEtb, 30, 'Receipt 3 unit cost');
    assertEqual(receipts.rows[0].receivedByName, 'Demo Drinks Cashier', 'Receipt 3 receiver');
    const partialReceipt = receipts.rows.find((row: JsonObject) => row.isPartialDelivery);
    assertEqual(partialReceipt.ingredientId, flourId, 'Partial receipt ingredient');
    assertEqual(partialReceipt.quantityReceived, 2, 'Partial receipt quantity');
    assertEqual(partialReceipt.baseQuantity, 2, 'Partial receipt base quantity');
    assertEqual(partialReceipt.ingredientUnit, 'kg', 'Partial receipt ingredient unit');
    assertEqual(partialReceipt.totalCostEtb, null, 'Partial receipt missing cost');
    assertEqual(partialReceipt.notes, 'Partial delivery', 'Partial receipt notes');
    const fullReceipt = receipts.rows.find((row: JsonObject) => !row.isPartialDelivery && row.ingredientId === flourId);
    assertEqual(fullReceipt.supplierName, `Verify Supplier A ${suffix}`, 'Full receipt supplier');
    assertEqual(fullReceipt.totalCostEtb, 200, 'Full receipt total cost');
    assertEqual(fullReceipt.unitCostEtb, 40, 'Full receipt unit cost');
    assertEqual(fullReceipt.receivedByName, 'Demo Administrator', 'Full receipt receiver');

    const receiptsDrinks = await report(
      client,
      'public.report_inventory_receipts($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, 'drinks', null, null, null, 1, 20],
    );
    assertEqual(receiptsDrinks.summary.totalReceipts, 1, 'Receipts drinks filter count');
    assertEqual(receiptsDrinks.summary.totalCostEtb, 60, 'Receipts drinks filter cost');

    const receiptsBakery = await report(
      client,
      'public.report_inventory_receipts($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, 'bakery', null, null, null, 1, 20],
    );
    assertEqual(receiptsBakery.summary.totalReceipts, 3, 'Receipts bakery filter includes shared');

    const receiptsIngredient = await report(
      client,
      'public.report_inventory_receipts($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, milkId, null, null, 1, 20],
    );
    assertEqual(receiptsIngredient.summary.totalReceipts, 1, 'Receipts ingredient filter');

    const receiptsEmployee = await report(
      client,
      'public.report_inventory_receipts($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, drinksCashierId, null, 1, 20],
    );
    assertEqual(receiptsEmployee.summary.totalReceipts, 1, 'Receipts employee filter');

    const receiptsSearch = await report(
      client,
      'public.report_inventory_receipts($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, null, `Supplier A ${suffix}`, 1, 20],
    );
    assertEqual(receiptsSearch.summary.totalReceipts, 1, 'Receipts supplier search');
    assertEqual(receiptsSearch.summary.totalCostEtb, 200, 'Receipts supplier search cost');

    const receiptsNotesSearch = await report(
      client,
      'public.report_inventory_receipts($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, null, 'Partial delivery', 1, 20],
    );
    assertEqual(receiptsNotesSearch.summary.totalReceipts, 1, 'Receipts notes search');
    assertEqual(receiptsNotesSearch.rows[0].isPartialDelivery, true, 'Receipts notes search row');

    const receiptDayFrom = new Date('2030-03-02T00:00:00+03:00').toISOString();
    const receiptDayTo = new Date('2030-03-03T00:00:00+03:00').toISOString();
    const receiptsOneDay = await report(
      client,
      'public.report_inventory_receipts($1,$2,$3,$4,$5,$6,$7,$8)',
      [receiptDayFrom, receiptDayTo, null, null, null, null, 1, 20],
    );
    assertEqual(receiptsOneDay.summary.totalReceipts, 1, 'Receipts single day boundary');
    assertEqual(receiptsOneDay.summary.totalCostEtb, 200, 'Receipts single day cost');

    const receiptsPaged = await report(
      client,
      'public.report_inventory_receipts($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, null, null, 2, 1],
    );
    assertEqual(receiptsPaged.rows.length, 1, 'Receipts pagination row count');
    assertEqual(receiptsPaged.pagination.total, 3, 'Receipts pagination total');
    assertEqual(receiptsPaged.pagination.totalPages, 3, 'Receipts total pages');
    assertEqual(receiptsPaged.rows[0].isPartialDelivery, true, 'Receipts page 2 row');

    // Production report
    const production = await report(
      client,
      'public.report_production($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, null, suffix, 1, 20],
    );
    assertEqual(production.summary.totalBatches, 3, 'Production total batches');
    assertEqual(production.summary.completedBatches, 1, 'Production completed batches');
    assertEqual(production.summary.inProgressBatches, 0, 'Production in-progress batches');
    assertEqual(production.summary.draftBatches, 1, 'Production draft batches');
    assertEqual(production.summary.cancelledBatches, 1, 'Production cancelled batches');
    assertEqual(production.summary.plannedQuantity, 15, 'Production planned excludes cancelled');
    assertEqual(production.summary.actualQuantity, 9, 'Production actual completed only');
    assertEqual(production.summary.wastageQuantity, 1, 'Production wastage completed only');
    assertEqual(production.summary.netFinishedQuantity, 8, 'Production net finished');
    assertEqual(production.products.length, 1, 'Production product breakdown completed only');
    assertEqual(production.products[0].productId, breadId, 'Production product id');
    assertEqual(production.products[0].batchCount, 1, 'Production product batch count');
    assertEqual(production.products[0].actualQuantity, 9, 'Production product actual');
    assertEqual(production.products[0].wastageQuantity, 1, 'Production product wastage');
    assertEqual(production.products[0].netFinishedQuantity, 8, 'Production product net');
    assert(production.products[0].lastCompletedAt, 'Production product last completed');
    assertEqual(production.ingredients.length, 2, 'Production ingredient usage');
    const ingredientUse = new Map<string, JsonObject>(
      production.ingredients.map((row: JsonObject) => [row.ingredientId, row]),
    );
    assertEqual(ingredientUse.get(flourId).quantityUsed, 2, 'Production flour used');
    assertEqual(ingredientUse.get(flourId).batchCount, 1, 'Production flour batches');
    assertEqual(ingredientUse.get(milkId).quantityUsed, 1, 'Production milk used');
    assertEqual(production.rows.length, 3, 'Production rows');
    assertEqual(production.rows[0].status, 'cancelled', 'Production rows newest first');
    assertEqual(production.rows[0].id, batch3Id, 'Production cancelled row');
    assertEqual(production.rows[0].netFinishedQuantity, 0, 'Cancelled batch net quantity');
    assertEqual(production.rows[1].status, 'draft', 'Production draft row second');
    assertEqual(production.rows[1].id, batch2Id, 'Production draft row id');
    const completedBatch = production.rows.find((row: JsonObject) => row.id === batch1Id);
    assertEqual(completedBatch.status, 'completed', 'Completed batch status');
    assertEqual(completedBatch.productId, breadId, 'Completed batch product');
    assertEqual(completedBatch.plannedQuantity, 10, 'Completed batch planned');
    assertEqual(completedBatch.actualQuantity, 9, 'Completed batch actual');
    assertEqual(completedBatch.wastageQuantity, 1, 'Completed batch wastage');
    assertEqual(completedBatch.netFinishedQuantity, 8, 'Completed batch net');
    assertEqual(completedBatch.bakerName, 'Demo Baker', 'Completed batch baker');
    assertEqual(completedBatch.completedByName, 'Demo Baker', 'Completed batch completed by');
    assertEqual(completedBatch.productUnit, 'unit', 'Completed batch product unit');

    const productionCompleted = await report(
      client,
      'public.report_production($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, 'completed', suffix, 1, 20],
    );
    assertEqual(productionCompleted.summary.totalBatches, 1, 'Production completed filter');
    assertEqual(productionCompleted.summary.plannedQuantity, 10, 'Production completed filter planned');
    assertEqual(productionCompleted.rows[0].id, batch1Id, 'Production completed filter row');

    const productionCancelled = await report(
      client,
      'public.report_production($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, 'cancelled', suffix, 1, 20],
    );
    assertEqual(productionCancelled.summary.totalBatches, 1, 'Production cancelled filter');
    assertEqual(productionCancelled.summary.plannedQuantity, 0, 'Production cancelled planned excluded');
    assertEqual(productionCancelled.summary.actualQuantity, 0, 'Production cancelled actual zero');

    const productionProduct = await report(
      client,
      'public.report_production($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, breadId, null, null, suffix, 1, 20],
    );
    assertEqual(productionProduct.summary.totalBatches, 2, 'Production product filter');
    assertEqual(productionProduct.summary.plannedQuantity, 10, 'Production product filter planned');

    const productionBaker = await report(
      client,
      'public.report_production($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, bakerId, null, suffix, 1, 20],
    );
    assertEqual(productionBaker.summary.totalBatches, 3, 'Production baker filter');

    const productionInProgress = await report(
      client,
      'public.report_production($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, 'in_progress', suffix, 1, 20],
    );
    assertEqual(productionInProgress.summary.totalBatches, 0, 'Production no in-progress rows');

    const productionAvailability = await report(
      client,
      'public.report_production($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, breadId, null, null, suffix, 1, 20],
    );
    assertEqual(productionAvailability.availability.length, 1, 'Production availability single product');
    assertEqual(productionAvailability.availability[0].productId, breadId, 'Availability product id');
    assertEqual(productionAvailability.availability[0].productName, breadRenamed, 'Availability current product name');
    assertEqual(productionAvailability.availability[0].quantityOnHand, 7, 'Availability quantity');
    assertEqual(productionAvailability.availability[0].lowStockThreshold, 3, 'Availability threshold');
    assertEqual(productionAvailability.availability[0].isLowStock, false, 'Availability low flag');
    assertEqual(productionAvailability.availability[0].isOutOfStock, false, 'Availability out flag');

    const productionPaged = await report(
      client,
      'public.report_production($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, null, suffix, 2, 2],
    );
    assertEqual(productionPaged.rows.length, 1, 'Production pagination rows');
    assertEqual(productionPaged.pagination.total, 3, 'Production pagination total');
    assertEqual(productionPaged.pagination.totalPages, 2, 'Production pagination total pages');

    // Activity report
    const activity = await report(
      client,
      'public.report_activity($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, activityEntityType, null, 1, 20],
    );
    assertEqual(activity.summary.totalEvents, 3, 'Activity total events');
    assertEqual(activity.summary.distinctActors, 2, 'Activity distinct actors');
    assertEqual(activity.actions.length, 2, 'Activity action breakdown');
    assertEqual(activity.actions[0].action, `verify_${suffix}_create`, 'Activity most frequent action');
    assertEqual(activity.actions[0].eventCount, 2, 'Activity action count');
    assertEqual(activity.actions[1].action, `verify_${suffix}_update`, 'Activity second action');
    assertEqual(activity.actions[1].eventCount, 1, 'Activity update count');
    const activityActors = new Map<string, JsonObject>(
      activity.actors.map((row: JsonObject) => [row.actorId, row]),
    );
    assertEqual(activityActors.get(adminId).eventCount, 2, 'Activity admin actor count');
    assertEqual(activityActors.get(waiterOneId).eventCount, 1, 'Activity waiter actor count');
    assertEqual(activityActors.get(waiterOneId).actorRole, 'waiter', 'Activity actor role');
    assertEqual(activity.rows.length, 3, 'Activity rows');
    assertEqual(activity.rows[0].action, `verify_${suffix}_update`, 'Activity newest first');
    assertEqual(activity.rows[0].actorName, 'Demo Administrator', 'Activity newest actor');
    assertEqual(activity.rows[1].actorId, waiterOneId, 'Activity second row waiter');
    assertEqual(activity.rows[1].entityId, order2Id, 'Activity second row entity');
    assertEqual(activity.rows[1].metadata.step, 2, 'Activity metadata preserved');
    assertEqual(activity.rows[2].metadata.step, 1, 'Activity first metadata preserved');

    const activityAdmin = await report(
      client,
      'public.report_activity($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, adminId, null, activityEntityType, null, 1, 20],
    );
    assertEqual(activityAdmin.summary.totalEvents, 2, 'Activity actor filter events');
    assertEqual(activityAdmin.summary.distinctActors, 1, 'Activity actor filter distinct');

    const activityUpdate = await report(
      client,
      'public.report_activity($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, `verify_${suffix}_update`, activityEntityType, null, 1, 20],
    );
    assertEqual(activityUpdate.summary.totalEvents, 1, 'Activity action filter events');
    assertEqual(activityUpdate.rows[0].action, `verify_${suffix}_update`, 'Activity action filter row');

    const activityFirstTwo = await report(
      client,
      'public.report_activity($1,$2,$3,$4,$5,$6,$7,$8)',
      [
        new Date('2030-03-01T00:00:00+03:00').toISOString(),
        new Date('2030-03-12T00:00:00+03:00').toISOString(),
        null, null, activityEntityType, null, 1, 20,
      ],
    );
    assertEqual(activityFirstTwo.summary.totalEvents, 2, 'Activity date boundary events');
    assertEqual(activityFirstTwo.rows[0].action, `verify_${suffix}_create`, 'Activity date boundary newest');

    const activitySearch = await report(
      client,
      'public.report_activity($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, activityEntityType, `verify_${suffix}_update`, 1, 20],
    );
    assertEqual(activitySearch.summary.totalEvents, 1, 'Activity search events');
    assertEqual(activitySearch.rows[0].action, `verify_${suffix}_update`, 'Activity search row');

    const activityPaged = await report(
      client,
      'public.report_activity($1,$2,$3,$4,$5,$6,$7,$8)',
      [pFrom, pTo, null, null, activityEntityType, null, 2, 2],
    );
    assertEqual(activityPaged.rows.length, 1, 'Activity pagination rows');
    assertEqual(activityPaged.pagination.total, 3, 'Activity pagination total');
    assertEqual(activityPaged.pagination.totalPages, 2, 'Activity pagination total pages');

    // Function-level validation failures
    await expectFailure(
      client,
      "SELECT public.report_sales($1,$2,'day',NULL,NULL,NULL,NULL,NULL)",
      [pTo, pFrom],
      'Invalid report date range',
    );
    await expectFailure(
      client,
      "SELECT public.report_sales($1,$2,'hour',NULL,NULL,NULL,NULL,NULL)",
      [pFrom, pTo],
      'Invalid report granularity',
    );
    await expectFailure(
      client,
      'SELECT public.report_orders($1,$2,$3,NULL,NULL,NULL,NULL,1,20)',
      [pFrom, pTo, 'done'],
      'Invalid order status filter',
    );
    await expectFailure(
      client,
      'SELECT public.report_products($1,$2,NULL,NULL,NULL,NULL,NULL,NULL,$3,1,20)',
      [pFrom, pTo, 'price'],
      'Invalid product sort option',
    );
    await expectFailure(
      client,
      "SELECT public.report_inventory_levels('kitchen','ingredient','all',NULL,NULL,1,20)",
      [],
      'Invalid department filter',
    );
    await expectFailure(
      client,
      "SELECT public.report_inventory_levels(NULL,'menu','all',NULL,NULL,1,20)",
      [],
      'Invalid inventory item type filter',
    );
    await expectFailure(
      client,
      "SELECT public.report_inventory_levels(NULL,'ingredient','critical',NULL,NULL,1,20)",
      [],
      'Invalid stock status filter',
    );
    await expectFailure(
      client,
      "SELECT public.report_inventory_movements($1,$2,NULL,NULL,'payment',NULL,NULL,NULL,NULL,1,20)",
      [pFrom, pTo],
      'Invalid stock movement type filter',
    );
    await expectFailure(
      client,
      "SELECT public.report_waiter_transactions($1,$2,NULL,NULL,'payment',NULL,1,20)",
      [pFrom, pTo],
      'Invalid ledger entry type filter',
    );
    await expectFailure(
      client,
      "SELECT public.report_production($1,$2,NULL,NULL,'done',NULL,1,20)",
      [pFrom, pTo],
      'Invalid production status filter',
    );

    console.log('Phase 11 reporting verification passed: all 10 report functions validated.');
  } finally {
    await client.query('ROLLBACK');
    await client.end();
  }
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
