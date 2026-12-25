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
    await client.query("SET LOCAL statement_timeout = '15s'");

    const admin = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'admin' AND is_active = true LIMIT 1",
    );
    const baker = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'baker' AND is_active = true LIMIT 1",
    );
    const bakeryCashier = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'bakery_cashier' AND is_active = true LIMIT 1",
    );
    const drinksCashier = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'drinks_cashier' AND is_active = true LIMIT 1",
    );
    const waiter = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'waiter' AND is_active = true LIMIT 1",
    );

    assert(admin.rowCount === 1, 'An active admin account is required.');
    assert(baker.rowCount === 1, 'An active baker account is required.');
    assert(
      bakeryCashier.rowCount === 1,
      'An active bakery_cashier account is required.',
    );
    assert(
      drinksCashier.rowCount === 1,
      'An active drinks_cashier account is required.',
    );
    assert(waiter.rowCount === 1, 'An active waiter account is required.');

    const adminId = admin.rows[0].id;
    const bakerId = baker.rows[0].id;
    const bakeryCashierId = bakeryCashier.rows[0].id;
    const drinksCashierId = drinksCashier.rows[0].id;
    const waiterId = waiter.rows[0].id;

    // 1. Unit conversion checks
    const kgToG = await client.query<{ val: string }>(
      "SELECT public.convert_inventory_quantity(2.5, 'kg', 'g')::text AS val",
    );
    assert(kgToG.rows[0].val === '2500.000', '2.5 kg must convert to 2500.000 g');

    const gToKg = await client.query<{ val: string }>(
      "SELECT public.convert_inventory_quantity(500, 'gram', 'kg')::text AS val",
    );
    assert(gToKg.rows[0].val === '0.500', '500 gram must convert to 0.500 kg');

    const lToMl = await client.query<{ val: string }>(
      "SELECT public.convert_inventory_quantity(1.25, 'L', 'ml')::text AS val",
    );
    assert(lToMl.rows[0].val === '1250.000', '1.25 L must convert to 1250.000 ml');

    const mlToL = await client.query<{ val: string }>(
      "SELECT public.convert_inventory_quantity(250, 'ml', 'litre')::text AS val",
    );
    assert(mlToL.rows[0].val === '0.250', '250 ml must convert to 0.250 L');

    await expectFailure(
      client,
      "SELECT public.convert_inventory_quantity(1, 'kg', 'ml')",
      [],
      'Incompatible unit conversion',
    );
    await expectFailure(
      client,
      "SELECT public.convert_inventory_quantity(1, 'piece', 'pack')",
      [],
      'Incompatible unit conversion',
    );

    // 2. Inventory categories & ingredients
    const suffix = crypto.randomUUID().slice(0, 8);
    const invCatBakery = await client.query<IdRow>(
      `INSERT INTO public.inventory_categories (
        name, department_scope, description, sort_order, created_by
      ) VALUES ($1, 'bakery', 'Flours and dry goods', 1, $2)
      RETURNING id`,
      [`Test Bakery Cat ${suffix}`, adminId],
    );
    const invCatDrinks = await client.query<IdRow>(
      `INSERT INTO public.inventory_categories (
        name, department_scope, description, sort_order, created_by
      ) VALUES ($1, 'drinks', 'Beverage bases', 2, $2)
      RETURNING id`,
      [`Test Drinks Cat ${suffix}`, adminId],
    );

    const bakeryCatId = invCatBakery.rows[0].id;
    const drinksCatId = invCatDrinks.rows[0].id;

    await expectFailure(
      client,
      `INSERT INTO public.inventory_categories (
        name, department_scope, created_by
      ) VALUES ($1, 'bakery', $2)`,
      [`  test bakery cat ${suffix}  `, adminId],
      'duplicate key',
    );

    const flour = await client.query<IdRow>(
      `INSERT INTO public.ingredients (
        name, department_scope, category_id, unit_of_measure, low_stock_threshold, created_by
      ) VALUES ($1, 'bakery', $2, 'kg', 2.000, $3)
      RETURNING id`,
      [`Verify Flour ${suffix}`, bakeryCatId, adminId],
    );
    const flourId = flour.rows[0].id;

    const milk = await client.query<IdRow>(
      `INSERT INTO public.ingredients (
        name, department_scope, category_id, unit_of_measure, low_stock_threshold, created_by
      ) VALUES ($1, 'drinks', $2, 'L', 3.000, $3)
      RETURNING id`,
      [`Verify Milk ${suffix}`, drinksCatId, adminId],
    );
    const milkId = milk.rows[0].id;

    // Newly created ingredients at 0 stock with threshold > 0 trigger one active alert each.
    const initialAlertCount = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count
         FROM public.low_stock_alerts
        WHERE ingredient_id = $1
          AND status = 'active'`,
      [flourId],
    );
    assert(
      initialAlertCount.rows[0].count === '1',
      'Ingredient starting below threshold must create exactly 1 active alert.',
    );

    // 3. Stock receiving with unit conversion, cost tracking, partial delivery & idempotency
    const receiveKey = `recv-${suffix}`;
    const receiveRes = await client.query<{ res: Record<string, unknown> }>(
      `SELECT public.record_stock_receiving(
        $1, 5000, 'g', 'Kano Mill', 450.00, now(), 'PO-1001', true, 'First bag', $2, $3
      ) AS res`,
      [flourId, receiveKey, adminId],
    );
    assert(
      Number(receiveRes.rows[0].res.quantityOnHand) === 5,
      'Receiving 5000 g into kg ingredient must set stock to 5 kg',
    );
    assert(receiveRes.rows[0].res.replayed === false, 'First receive is not replayed');

    const replayRes = await client.query<{ res: Record<string, unknown> }>(
      `SELECT public.record_stock_receiving(
        $1, 5000, 'g', 'Kano Mill', 450.00, now(), 'PO-1001', true, 'First bag', $2, $3
      ) AS res`,
      [flourId, receiveKey, adminId],
    );
    assert(replayRes.rows[0].res.replayed === true, 'Replay receive must return replayed=true');

    await expectFailure(
      client,
      `SELECT public.record_stock_receiving(
        $1, 1000, 'ml', 'Kano Mill', 100.00, now(), NULL, false, NULL, $2, $3
      )`,
      [milkId, receiveKey, adminId],
      'Idempotency key conflict',
    );

    const flourStateAfterReceive = await client.query<{
      qty: string;
      latest: string;
      avg: string;
      alert_status: string;
    }>(
      `SELECT s.quantity_on_hand::text AS qty,
              i.latest_unit_cost_etb::text AS latest,
              i.average_unit_cost_etb::text AS avg,
              (SELECT status FROM public.low_stock_alerts
                WHERE ingredient_id = i.id
                ORDER BY updated_at DESC LIMIT 1) AS alert_status
         FROM public.ingredients i
         JOIN public.ingredient_stock s ON s.ingredient_id = i.id
        WHERE i.id = $1`,
      [flourId],
    );
    assert(flourStateAfterReceive.rows[0].qty === '5.000', 'Flour stock must be 5.000');
    assert(flourStateAfterReceive.rows[0].latest === '90.00', 'Latest unit cost must be 90.00 ETB/kg');
    assert(flourStateAfterReceive.rows[0].alert_status === 'resolved', 'Alert must auto-resolve above threshold');

    await expectFailure(
      client,
      `SELECT public.record_stock_receiving(
        $1, 100, 'ml', 'Bad Supplier', 10.00, now(), NULL, false, NULL, $2, $3
      )`,
      [flourId, `recv-bad-unit-${suffix}`, adminId],
      'Incompatible unit conversion',
    );

    await expectFailure(
      client,
      `SELECT public.record_stock_receiving(
        $1, 1, 'kg', 'No Auth', 10.00, now(), NULL, false, NULL, $2, $3
      )`,
      [flourId, `recv-nonadmin-${suffix}`, waiterId],
      'Only an administrator can receive stock',
    );

    // Receive 5 L milk for drinks recipe consumption test
    await client.query(
      `SELECT public.record_stock_receiving(
        $1, 5000, 'ml', 'Dairy Co', 300.00, now(), 'PO-1002', false, 'Milk delivery', $2, $3
      )`,
      [milkId, `recv-milk-${suffix}`, adminId],
    );

    // 4. Adjustments, waste, and low-stock alert de-duplication
    const wasteRes = await client.query<{ res: Record<string, unknown> }>(
      `SELECT public.record_inventory_adjustment(
        'ingredient', $1, 'delta', 'wastage', 3500, 'g', 'Spilled flour', $2, $3
      ) AS res`,
      [flourId, `waste-${suffix}`, adminId],
    );
    assert(
      Number(wasteRes.rows[0].res.quantityOnHand) === 1.5,
      'Wasting 3500 g from 5 kg must leave 1.5 kg',
    );

    const wasteReplayRes = await client.query<{ res: Record<string, unknown> }>(
      `SELECT public.record_inventory_adjustment(
        'ingredient', $1, 'delta', 'wastage', 3500, 'g', 'Spilled flour', $2, $3
      ) AS res`,
      [flourId, `waste-${suffix}`, adminId],
    );
    assert(
      wasteReplayRes.rows[0].res.replayed === true &&
        wasteReplayRes.rows[0].res.changed === false,
      'Replay adjustment must return replayed=true and changed=false',
    );

    await expectFailure(
      client,
      `SELECT public.record_inventory_adjustment(
        'ingredient', $1, 'delta', 'wastage', 1000, 'ml', 'Different target', $2, $3
      )`,
      [milkId, `waste-${suffix}`, adminId],
      'Idempotency key conflict',
    );

    // Dropping below 2.000 kg triggers a new active alert; another drop keeps only ONE active alert.
    await client.query(
      `SELECT public.record_inventory_adjustment(
        'ingredient', $1, 'delta', 'adjustment', -250, 'g', 'Sample check', $2, $3
      )`,
      [flourId, `adj-sub-${suffix}`, adminId],
    );
    const activeAlertsCount = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count
         FROM public.low_stock_alerts
        WHERE ingredient_id = $1 AND status = 'active'`,
      [flourId],
    );
    assert(
      activeAlertsCount.rows[0].count === '1',
      'Repeated drops below threshold must not create duplicate active alerts',
    );

    await expectFailure(
      client,
      `SELECT public.record_inventory_adjustment(
        'ingredient', $1, 'delta', 'wastage', 5, 'kg', 'Too much', $2, $3
      )`,
      [flourId, `waste-neg-${suffix}`, adminId],
      'resulting balance cannot be negative',
    );

    // 5. Reversal workflow & double-reversal protection
    const wasteMovementId = String(wasteRes.rows[0].res.movementId);
    const reversalRes = await client.query<{ res: Record<string, unknown> }>(
      `SELECT public.reverse_stock_movement(
        $1, 'Mistaken waste entry', $2, $3
      ) AS res`,
      [wasteMovementId, `rev-${suffix}`, adminId],
    );
    assert(
      Number(reversalRes.rows[0].res.quantityOnHand) === 4.75,
      'Reversing 3.5 kg waste on 1.25 kg must restore 4.75 kg',
    );

    const reversalReplay = await client.query<{ res: Record<string, unknown> }>(
      `SELECT public.reverse_stock_movement(
        $1, 'Mistaken waste entry', $2, $3
      ) AS res`,
      [wasteMovementId, `rev-${suffix}`, adminId],
    );
    assert(
      reversalReplay.rows[0].res.replayed === true,
      'Replay reversal must return replayed=true',
    );

    const reversalMovementId = String(reversalRes.rows[0].res.movementId);
    await expectFailure(
      client,
      `SELECT public.reverse_stock_movement($1, 'Different movement', $2, $3)`,
      [reversalMovementId, `rev-${suffix}`, adminId],
      'Idempotency key conflict',
    );

    // Double reversal must be blocked
    await expectFailure(
      client,
      `SELECT public.reverse_stock_movement($1, 'Retry reversal', $2, $3)`,
      [wasteMovementId, `rev-dup-${suffix}`, adminId],
      'already been reversed',
    );

    // Reversing a reversal movement itself must be blocked
    await expectFailure(
      client,
      `SELECT public.reverse_stock_movement($1, 'Reverse the reversal', $2, $3)`,
      [reversalMovementId, `rev-of-rev-${suffix}`, adminId],
      'reversal movement cannot be reversed',
    );

    // Verify movement ledger reconciles to current quantityOnHand
    const ledgerSum = await client.query<{ total: string; on_hand: string }>(
      `SELECT
         (SELECT SUM(quantity_delta)::text FROM public.stock_movements WHERE ingredient_id = $1) AS total,
         (SELECT quantity_on_hand::text FROM public.ingredient_stock WHERE ingredient_id = $1) AS on_hand`,
      [flourId],
    );
    assert(
      ledgerSum.rows[0].total === ledgerSum.rows[0].on_hand,
      `Stock ledger sum (${ledgerSum.rows[0].total}) must match quantity_on_hand (${ledgerSum.rows[0].on_hand})`,
    );

    // 6. Drinks recipe & bakery production + issuance end-to-end integration
    const menuCatBakery = await client.query<IdRow>(
      `INSERT INTO public.categories (name, department, sort_order, created_by)
       VALUES ($1, 'bakery', 101, $2)
       RETURNING id`,
      [`Verify Bread Cat ${suffix}`, adminId],
    );
    const menuCatDrinks = await client.query<IdRow>(
      `INSERT INTO public.categories (name, department, sort_order, created_by)
       VALUES ($1, 'drinks', 102, $2)
       RETURNING id`,
      [`Verify Drinks Menu Cat ${suffix}`, adminId],
    );

    const breadProduct = await client.query<IdRow>(
      `INSERT INTO public.products (
        category_id, name, unit_price, unit_of_measure, track_finished_stock, low_stock_threshold, created_by
      ) VALUES ($1, $2, 35.00, 'loaf', true, 2, $3)
      RETURNING id`,
      [menuCatBakery.rows[0].id, `Verify Loaf ${suffix}`, adminId],
    );
    const latteProduct = await client.query<IdRow>(
      `INSERT INTO public.products (
        category_id, name, unit_price, unit_of_measure, track_finished_stock, low_stock_threshold, created_by
      ) VALUES ($1, $2, 70.00, 'cup', false, 0, $3)
      RETURNING id`,
      [menuCatDrinks.rows[0].id, `Verify Latte ${suffix}`, adminId],
    );

    const breadId = breadProduct.rows[0].id;
    const latteId = latteProduct.rows[0].id;

    // Create bakery recipe + drinks recipe via shared recipes tables
    const breadRecipe = await client.query<IdRow>(
      `INSERT INTO public.recipes (product_id, name, created_by)
       VALUES ($1, 'Bread Recipe', $2) RETURNING id`,
      [breadId, adminId],
    );
    const breadVersionId = (
      await client.query<{ id: string }>(
        `SELECT public.create_recipe_version($1, 'v1', $2::jsonb, $3) AS id`,
        [
          breadRecipe.rows[0].id,
          JSON.stringify([{ ingredientId: flourId, quantity: 0.5 }]),
          adminId,
        ],
      )
    ).rows[0].id;
    await client.query(`SELECT public.activate_recipe_version($1, $2)`, [
      breadVersionId,
      adminId,
    ]);

    const latteRecipe = await client.query<IdRow>(
      `INSERT INTO public.recipes (product_id, name, created_by)
       VALUES ($1, 'Latte Recipe', $2) RETURNING id`,
      [latteId, adminId],
    );
    // Reject bakery ingredient in a drinks recipe!
    await expectFailure(
      client,
      `SELECT public.create_recipe_version($1, 'bad', $2::jsonb, $3)`,
      [
        latteRecipe.rows[0].id,
        JSON.stringify([{ ingredientId: flourId, quantity: 0.1 }]),
        adminId,
      ],
      'compatible with the product department',
    );
    const latteVersionId = (
      await client.query<{ id: string }>(
        `SELECT public.create_recipe_version($1, 'v1', $2::jsonb, $3) AS id`,
        [
          latteRecipe.rows[0].id,
          JSON.stringify([{ ingredientId: milkId, quantity: 0.25 }]),
          adminId,
        ],
      )
    ).rows[0].id;
    await client.query(`SELECT public.activate_recipe_version($1, $2)`, [
      latteVersionId,
      adminId,
    ]);

    // Baker production batch: consumes flour, produces bread finished stock
    const batch = await client.query<IdRow>(
      `INSERT INTO public.production_batches (
        product_id, recipe_version_id, baker_id, planned_quantity, status, started_at
      ) VALUES ($1, $2, $3, 4, 'in_progress', now())
      RETURNING id`,
      [breadId, breadVersionId, bakerId],
    );
    await client.query(
      `SELECT public.complete_production_batch($1, $2, 4, 0, $3::jsonb, 'Good bake')`,
      [
        batch.rows[0].id,
        bakerId,
        JSON.stringify([{ ingredientId: flourId, quantityUsed: 2 }]),
      ],
    );

    const postBakeStock = await client.query<{
      flour_qty: string;
      bread_qty: string;
    }>(
      `SELECT
         (SELECT quantity_on_hand::text FROM public.ingredient_stock WHERE ingredient_id = $1) AS flour_qty,
         (SELECT quantity_on_hand::text FROM public.product_stock WHERE product_id = $2) AS bread_qty`,
      [flourId, breadId],
    );
    assert(postBakeStock.rows[0].flour_qty === '2.750', 'Flour must decrease from 4.75 to 2.75 after baking');
    assert(postBakeStock.rows[0].bread_qty === '4.000', 'Finished bread stock must increase to 4');

    // Mixed customer order -> bakery issuance reduces product_stock; drinks ready consumes milk
    const orderRes = await client.query<{ created_order_id: string }>(
      `SELECT created_order_id FROM public.create_customer_order(
        $1, 'Table 10', NULL, $2, $3::jsonb
      )`,
      [
        waiterId,
        `ord-${suffix}`,
        JSON.stringify([
          {
            product_id: breadId,
            product_name: `Verify Loaf ${suffix}`,
            category_name: `Verify Bread Cat ${suffix}`,
            department: 'bakery',
            unit_of_measure: 'loaf',
            unit_price: 35,
            quantity: 3,
            item_note: null,
          },
          {
            product_id: latteId,
            product_name: `Verify Latte ${suffix}`,
            category_name: `Verify Drinks Menu Cat ${suffix}`,
            department: 'drinks',
            unit_of_measure: 'cup',
            unit_price: 70,
            quantity: 2,
            item_note: null,
          },
        ]),
      ],
    );
    const orderId = orderRes.rows[0].created_order_id;

    // Advance bakery fulfillment & issue 3 loaves (leaves 1 loaf -> triggers low-stock alert for bread!)
    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'bakery', $2, 'ready')`,
      [orderId, bakeryCashierId],
    );
    const bakeryItemRow = await client.query<IdRow>(
      `SELECT oi.id
         FROM public.order_items oi
         JOIN public.order_fulfillments f ON f.id = oi.fulfillment_id
        WHERE f.order_id = $1 AND f.department = 'bakery'
        LIMIT 1`,
      [orderId],
    );
    await client.query(
      `SELECT public.issue_department_fulfillment($1, 'bakery', $2, $3, $4::jsonb)`,
      [
        orderId,
        bakeryCashierId,
        `issue-bakery-${suffix}`,
        JSON.stringify([{ orderItemId: bakeryItemRow.rows[0].id, quantity: 3 }]),
      ],
    );

    const postIssueBread = await client.query<{ qty: string; alert_cnt: string }>(
      `SELECT
         (SELECT quantity_on_hand::text FROM public.product_stock WHERE product_id = $1) AS qty,
         (SELECT COUNT(*)::text FROM public.low_stock_alerts WHERE product_id = $1 AND status = 'active') AS alert_cnt`,
      [breadId],
    );
    assert(postIssueBread.rows[0].qty === '1.000', 'Issuing 3 of 4 loaves must leave 1 loaf');
    assert(postIssueBread.rows[0].alert_cnt === '1', 'Dropping to 1 loaf (<= threshold 2) must raise 1 active product alert');

    // Advance drinks fulfillment preparing -> ready -> consumes 2 * 0.25 = 0.500 L milk
    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'drinks', $2, 'preparing')`,
      [orderId, drinksCashierId],
    );
    await client.query(
      `SELECT public.advance_department_fulfillment($1, 'drinks', $2, 'ready')`,
      [orderId, drinksCashierId],
    );
    const milkAfterDrink = await client.query<{ qty: string }>(
      `SELECT quantity_on_hand::text AS qty FROM public.ingredient_stock WHERE ingredient_id = $1`,
      [milkId],
    );
    assert(milkAfterDrink.rows[0].qty === '4.500', 'Preparing 2 lattes must deduct 0.500 L milk (5 -> 4.5)');

    // 7. Immutability of stock_receipts and stock_movements
    await expectFailure(
      client,
      `DELETE FROM public.stock_movements WHERE ingredient_id = $1`,
      [flourId],
      'append-only',
    );
    await expectFailure(
      client,
      `DELETE FROM public.stock_receipts WHERE ingredient_id = $1`,
      [flourId],
      'append-only',
    );

    // 8. RLS verification under authenticated role
    await client.query('SAVEPOINT rls_check');
    await client.query("SET LOCAL role authenticated");
    await client.query(
      `SELECT set_config('request.jwt.claims', $1, true)`,
      [JSON.stringify({ sub: waiterId, role: 'authenticated' })],
    );
    const waiterReceiptCount = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.stock_receipts`,
    );
    const waiterAlertCount = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.low_stock_alerts`,
    );
    const waiterCatCount = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.inventory_categories`,
    );
    assert(waiterReceiptCount.rows[0].count === '0', 'Waiter RLS must block stock_receipts');
    assert(waiterAlertCount.rows[0].count === '0', 'Waiter RLS must block low_stock_alerts');
    assert(waiterCatCount.rows[0].count === '0', 'Waiter RLS must block inventory_categories');
    await client.query('ROLLBACK TO SAVEPOINT rls_check');
    await client.query('RELEASE SAVEPOINT rls_check');

    // 9. Latest movement enrichment check
    const enrichedMovement = await client.query<{
      unit_of_measure: string | null;
      previous_balance: string | null;
    }>(
      `SELECT unit_of_measure, previous_balance::text
         FROM public.stock_movements
        WHERE ingredient_id = $1
          AND movement_type = 'ingredient_consume'
        ORDER BY created_at DESC
        LIMIT 1`,
      [milkId],
    );
    assert(
      enrichedMovement.rows[0].unit_of_measure === 'L',
      'Drinks consumption movement must be enriched with unit_of_measure=L',
    );
    assert(
      enrichedMovement.rows[0].previous_balance === '5.000',
      'Drinks consumption movement must record previous_balance=5.000',
    );

    await client.query('ROLLBACK');
    console.log('Phase 10 database verification passed (all assertions rolled back cleanly).');
  } finally {
    await client.end();
  }
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
