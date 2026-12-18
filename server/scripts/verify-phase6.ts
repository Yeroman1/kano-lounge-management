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

interface MovementRow {
  movement_type: string;
  quantity_delta: string;
  balance_after: string;
  product_id: string | null;
  ingredient_id: string | null;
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
    const baker = await client.query<IdRow>(
      "SELECT id FROM public.users WHERE role = 'baker' AND is_active = true LIMIT 1",
    );
    assert(admin.rowCount === 1, 'An active admin account is required.');
    assert(baker.rowCount === 1, 'An active baker account is required.');
    const adminId = admin.rows[0].id;
    const bakerId = baker.rows[0].id;

    const columns = await client.query<{ column_name: string }>(
      `SELECT column_name
         FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'production_batches'
          AND column_name IN ('started_at', 'completed_at', 'completed_by', 'recipe_version_id')`,
    );
    assert(
      columns.rowCount === 4,
      'Phase 6 production batch lifecycle columns are missing. Apply migration 0009 first.',
    );

    const snapshotColumns = await client.query<{ column_name: string }>(
      `SELECT column_name
         FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'production_batches'
          AND column_name IN ('product_name_snapshot', 'product_unit_snapshot')`,
    );
    assert(
      snapshotColumns.rowCount === 2,
      'Production snapshot columns are missing. Apply migration 0010 first.',
    );

    const policies = await client.query<{ policyname: string; qual: string }>(
      `SELECT policyname, COALESCE(qual, '') AS qual
         FROM pg_policies
        WHERE schemaname = 'public'
          AND policyname IN (
            'production_batches_select_by_role',
            'ingredients_select_by_role',
            'stock_movements_select_by_role'
          )`,
    );
    const policyById = new Map(
      policies.rows.map((row) => [row.policyname, row.qual]),
    );
    assert(
      !(policyById.get('production_batches_select_by_role') ?? '').includes(
        'bakery_cashier',
      ),
      'Bakery cashiers must not read production batches directly. Apply migration 0011.',
    );
    assert(
      !(policyById.get('ingredients_select_by_role') ?? '').includes(
        'bakery_cashier',
      ),
      'Bakery cashiers must not read raw ingredients directly. Apply migration 0011.',
    );
    assert(
      !(policyById.get('ingredients_select_by_role') ?? '').includes(
        'drinks_cashier',
      ),
      'Drinks cashiers must not read raw ingredients directly. Apply migration 0011.',
    );
    assert(
      (policyById.get('stock_movements_select_by_role') ?? '').includes(
        'bakery_cashier',
      ),
      'Bakery cashiers must retain finished product movement access. Apply migration 0011.',
    );
    assert(
      !(policyById.get('stock_movements_select_by_role') ?? '').includes(
        'drinks_cashier',
      ),
      'Drinks cashiers must not read ingredient movements in Phase 6. Apply migration 0011.',
    );

    const suffix = crypto.randomUUID().slice(0, 8);
    const categoryName = `Phase6 Verify Category ${suffix}`;
    const productName = `Phase6 Verify Product ${suffix}`;
    const ingredientName = `Phase6 Verify Flour ${suffix}`;
    const scarceIngredientName = `Phase6 Verify Sugar ${suffix}`;

    const category = await client.query<IdRow>(
      `INSERT INTO public.categories (name, department, created_by)
       VALUES ($1, 'bakery', $2)
       RETURNING id`,
      [categoryName, adminId],
    );
    const categoryId = category.rows[0].id;

    const product = await client.query<IdRow>(
      `INSERT INTO public.products (
         category_id, name, unit_price, unit_of_measure,
         track_finished_stock, created_by
       ) VALUES ($1, $2, 150.00, 'unit', true, $3)
       RETURNING id`,
      [categoryId, productName, adminId],
    );
    const productId = product.rows[0].id;

    const ingredient = await client.query<IdRow>(
      `INSERT INTO public.ingredients (
         name, department_scope, unit_of_measure, low_stock_threshold, created_by
       ) VALUES ($1, 'bakery', 'kg', 2, $2)
       RETURNING id`,
      [ingredientName, adminId],
    );
    const ingredientId = ingredient.rows[0].id;

    const scarce = await client.query<IdRow>(
      `INSERT INTO public.ingredients (
         name, department_scope, unit_of_measure, low_stock_threshold, created_by
       ) VALUES ($1, 'bakery', 'kg', 0, $2)
       RETURNING id`,
      [scarceIngredientName, adminId],
    );
    const scarceId = scarce.rows[0].id;

    const stockRows = await client.query<{ ingredient_id: string }>(
      `SELECT ingredient_id FROM public.ingredient_stock
        WHERE ingredient_id IN ($1, $2)`,
      [ingredientId, scarceId],
    );
    assert(
      stockRows.rowCount === 2,
      'Ingredient stock rows were not created automatically.',
    );

    await client.query(
      `SELECT public.record_ingredient_purchase($1, 10, 'Phase 6 verification', $2)`,
      [ingredientId, adminId],
    );
    await client.query(
      `SELECT public.record_ingredient_purchase($1, 1, 'Phase 6 verification', $2)`,
      [scarceId, adminId],
    );

    const recipe = await client.query<IdRow>(
      `INSERT INTO public.recipes (product_id, name, created_by)
       VALUES ($1, $2, $3)
       RETURNING id`,
      [productId, `${productName} Recipe`, adminId],
    );
    const recipeId = recipe.rows[0].id;

    const versionResult = await client.query<{ version_id: string }>(
      `SELECT public.create_recipe_version($1, $2, $3::jsonb, $4) AS version_id`,
      [
        recipeId,
        'Initial version',
        JSON.stringify([{ ingredientId, quantity: 2 }]),
        adminId,
      ],
    );
    const versionId = versionResult.rows[0].version_id;

    const draftVersion = await client.query<{ status: string; item_count: string }>(
      `SELECT v.status, COUNT(i.id)::text AS item_count
         FROM public.recipe_versions v
         LEFT JOIN public.recipe_items i ON i.recipe_version_id = v.id
        WHERE v.id = $1
        GROUP BY v.status`,
      [versionId],
    );
    assert(draftVersion.rows[0].status === 'draft', 'New recipe version must be draft.');
    assert(draftVersion.rows[0].item_count === '1', 'Recipe item was not stored.');

    await client.query(
      `SELECT public.activate_recipe_version($1, $2)`,
      [versionId, adminId],
    );

    const activeVersion = await client.query<{ status: string; activated_at: string | null }>(
      `SELECT status, activated_at FROM public.recipe_versions WHERE id = $1`,
      [versionId],
    );
    assert(activeVersion.rows[0].status === 'active', 'Recipe version was not activated.');
    assert(activeVersion.rows[0].activated_at, 'Activation timestamp is missing.');

    await expectFailure(
      client,
      `SELECT public.update_recipe_version($1, $2, $3::jsonb, $4)`,
      [
        versionId,
        'Tamper',
        JSON.stringify([{ ingredientId, quantity: 1 }]),
        adminId,
      ],
      'Only draft recipe versions can be edited.',
    );

    const batch = await client.query<{ id: string; batch_code: string }>(
      `INSERT INTO public.production_batches (
         product_id, baker_id, planned_quantity, recipe_version_id, status
       ) VALUES ($1, $2, 5, $3, 'draft')
       RETURNING id, batch_code`,
      [productId, bakerId, versionId],
    );
    const batchId = batch.rows[0].id;

    const snapshot = await client.query<{
      product_name_snapshot: string | null;
      product_unit_snapshot: string | null;
    }>(
      `SELECT product_name_snapshot, product_unit_snapshot
         FROM public.production_batches
        WHERE id = $1`,
      [batchId],
    );
    assert(
      snapshot.rows[0].product_name_snapshot === productName,
      'The batch did not capture the product name snapshot.',
    );
    assert(
      snapshot.rows[0].product_unit_snapshot === 'unit',
      'The batch did not capture the product unit snapshot.',
    );

    await client.query(
      `SELECT public.save_production_batch_consumptions($1, $2, $3::jsonb)`,
      [
        batchId,
        bakerId,
        JSON.stringify([{ ingredientId, quantityUsed: 2.5 }]),
      ],
    );

    await client.query(
      `SELECT public.complete_production_batch($1, $2, $3, $4, NULL, NULL)`,
      [batchId, bakerId, 5, 1],
    );

    const completedBatch = await client.query<{
      status: string;
      actual_quantity: string;
      wastage_quantity: string;
      completed_by: string | null;
      started_at: string | null;
      completed_at: string | null;
    }>(
      `SELECT status, actual_quantity, wastage_quantity, completed_by,
              started_at, completed_at
         FROM public.production_batches
        WHERE id = $1`,
      [batchId],
    );
    assert(completedBatch.rows[0].status === 'completed', 'Batch was not completed.');
    assert(Number(completedBatch.rows[0].actual_quantity) === 5, 'Actual output was not stored.');
    assert(Number(completedBatch.rows[0].wastage_quantity) === 1, 'Wastage was not stored.');
    assert(completedBatch.rows[0].completed_by === bakerId, 'Completing baker was not stored.');
    assert(completedBatch.rows[0].started_at, 'started_at was not stamped.');
    assert(completedBatch.rows[0].completed_at, 'completed_at was not stamped.');

    const ingredientBalance = await client.query<{ quantity_on_hand: string }>(
      `SELECT quantity_on_hand FROM public.ingredient_stock WHERE ingredient_id = $1`,
      [ingredientId],
    );
    assert(
      Number(ingredientBalance.rows[0].quantity_on_hand) === 7.5,
      'Ingredient consumption was not deducted correctly.',
    );

    const productBalance = await client.query<{ quantity_on_hand: string }>(
      `SELECT quantity_on_hand FROM public.product_stock WHERE product_id = $1`,
      [productId],
    );
    assert(
      Number(productBalance.rows[0].quantity_on_hand) === 4,
      'Finished stock was not credited net of wastage.',
    );

    const movements = await client.query<MovementRow>(
      `SELECT movement_type, quantity_delta, balance_after, product_id, ingredient_id
         FROM public.stock_movements
        WHERE reference_type = 'production_batch' AND reference_id = $1
        ORDER BY created_at`,
      [batchId],
    );
    const byType = new Map(movements.rows.map((row) => [row.movement_type, row]));
    assert(movements.rowCount === 3, 'Expected exactly three production movements.');
    assert(
      Number(byType.get('ingredient_consume')?.quantity_delta) === -2.5 &&
        Number(byType.get('ingredient_consume')?.balance_after) === 7.5,
      'Ingredient consumption movement is incorrect.',
    );
    assert(
      Number(byType.get('production_in')?.quantity_delta) === 5 &&
        Number(byType.get('production_in')?.balance_after) === 5,
      'Production movement is incorrect.',
    );
    assert(
      Number(byType.get('wastage')?.quantity_delta) === -1 &&
        Number(byType.get('wastage')?.balance_after) === 4,
      'Wastage movement is incorrect.',
    );

    const idempotent = await client.query<{ result: { idempotent: boolean } }>(
      `SELECT public.complete_production_batch($1, $2, $3, $4, NULL, NULL) AS result`,
      [batchId, bakerId, 5, 1],
    );
    assert(
      idempotent.rows[0].result.idempotent === true,
      'Repeat completion was not reported as idempotent.',
    );

    const repeatedMovements = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.stock_movements
        WHERE reference_type = 'production_batch' AND reference_id = $1`,
      [batchId],
    );
    assert(
      repeatedMovements.rows[0].count === '3',
      'Repeat completion created duplicate stock movements.',
    );

    const finalBalance = await client.query<{ quantity_on_hand: string }>(
      `SELECT quantity_on_hand FROM public.product_stock WHERE product_id = $1`,
      [productId],
    );
    assert(
      Number(finalBalance.rows[0].quantity_on_hand) === 4,
      'Repeat completion changed finished stock.',
    );

    await client.query(`UPDATE public.products SET name = $2 WHERE id = $1`, [
      productId,
      `${productName} Renamed`,
    ]);
    const snapshotAfterRename = await client.query<{
      product_name_snapshot: string | null;
    }>(
      `SELECT product_name_snapshot FROM public.production_batches WHERE id = $1`,
      [batchId],
    );
    assert(
      snapshotAfterRename.rows[0].product_name_snapshot === productName,
      'Renaming the product rewrote the production batch snapshot.',
    );

    const secondVersion = await client.query<{ version_id: string }>(
      `SELECT public.create_recipe_version($1, $2, $3::jsonb, $4) AS version_id`,
      [
        recipeId,
        'Revised version',
        JSON.stringify([{ ingredientId, quantity: 1 }]),
        adminId,
      ],
    );
    await client.query(
      `SELECT public.activate_recipe_version($1, $2)`,
      [secondVersion.rows[0].version_id, adminId],
    );

    const historicalBatch = await client.query<{
      recipe_version_id: string | null;
      quantity_used: string;
    }>(
      `SELECT b.recipe_version_id, c.quantity_used
         FROM public.production_batches b
         JOIN public.production_consumptions c ON c.batch_id = b.id
        WHERE b.id = $1`,
      [batchId],
    );
    assert(
      historicalBatch.rows[0].recipe_version_id === versionId,
      'A later recipe version rewrote the historical batch version reference.',
    );
    assert(
      Number(historicalBatch.rows[0].quantity_used) === 2.5,
      'A later recipe version rewrote the historical consumption.',
    );

    const stockBeforeCancel = await client.query<{ quantity_on_hand: string }>(
      `SELECT quantity_on_hand FROM public.ingredient_stock WHERE ingredient_id = $1`,
      [ingredientId],
    );
    const cancelledBatch = await client.query<IdRow>(
      `INSERT INTO public.production_batches (product_id, baker_id, planned_quantity)
       VALUES ($1, $2, 2) RETURNING id`,
      [productId, bakerId],
    );
    await client.query(
      `SELECT public.save_production_batch_consumptions($1, $2, $3::jsonb)`,
      [
        cancelledBatch.rows[0].id,
        bakerId,
        JSON.stringify([{ ingredientId, quantityUsed: 1 }]),
      ],
    );
    await client.query(
      `UPDATE public.production_batches SET status = 'cancelled' WHERE id = $1`,
      [cancelledBatch.rows[0].id],
    );
    const stockAfterCancel = await client.query<{ quantity_on_hand: string }>(
      `SELECT quantity_on_hand FROM public.ingredient_stock WHERE ingredient_id = $1`,
      [ingredientId],
    );
    assert(
      stockAfterCancel.rows[0].quantity_on_hand ===
        stockBeforeCancel.rows[0].quantity_on_hand,
      'Cancelling a batch changed ingredient stock.',
    );
    const cancelledMovements = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.stock_movements
        WHERE reference_type = 'production_batch' AND reference_id = $1`,
      [cancelledBatch.rows[0].id],
    );
    assert(
      cancelledMovements.rows[0].count === '0',
      'Cancelling a batch wrote stock movements.',
    );
    await expectFailure(
      client,
      `SELECT public.complete_production_batch($1, $2, 1, 0, NULL, NULL)`,
      [cancelledBatch.rows[0].id, bakerId],
      'cancelled production batch cannot be completed',
    );

    const wastageBatch = await client.query<IdRow>(
      `INSERT INTO public.production_batches (product_id, baker_id, planned_quantity)
       VALUES ($1, $2, 2) RETURNING id`,
      [productId, bakerId],
    );
    await expectFailure(
      client,
      `SELECT public.complete_production_batch($1, $2, 1, 2, NULL, NULL)`,
      [wastageBatch.rows[0].id, bakerId],
      'Wastage quantity cannot exceed the actual produced quantity.',
    );

    const scarceBatch = await client.query<IdRow>(
      `INSERT INTO public.production_batches (product_id, baker_id, planned_quantity)
       VALUES ($1, $2, 1) RETURNING id`,
      [productId, bakerId],
    );
    await expectFailure(
      client,
      `SELECT public.complete_production_batch($1, $2, 1, 0, $3::jsonb, NULL)`,
      [
        scarceBatch.rows[0].id,
        bakerId,
        JSON.stringify([{ ingredientId: scarceId, quantityUsed: 2 }]),
      ],
      'Insufficient stock',
    );

    const scarceBalance = await client.query<{ quantity_on_hand: string }>(
      `SELECT quantity_on_hand FROM public.ingredient_stock WHERE ingredient_id = $1`,
      [scarceId],
    );
    assert(
      Number(scarceBalance.rows[0].quantity_on_hand) === 1,
      'Failed completion changed ingredient stock.',
    );

    const movementId = await client.query<IdRow>(
      `SELECT id FROM public.stock_movements
        WHERE reference_type = 'production_batch' AND reference_id = $1
        LIMIT 1`,
      [batchId],
    );
    await expectFailure(
      client,
      `UPDATE public.stock_movements SET reason = 'tamper' WHERE id = $1`,
      [movementId.rows[0].id],
      'append-only',
    );

    const audit = await client.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM public.audit_logs
        WHERE action = 'production.batch.completed' AND entity_id = $1`,
      [batchId],
    );
    assert(audit.rows[0].count === '1', 'Completion audit log is missing.');

    console.log('Phase 6 verification passed:');
    console.log('- Recipe versions are created, activated, and immutable once active');
    console.log('- Production batches support draft -> in-progress -> completed lifecycle');
    console.log('- Completion deducts ingredients and credits finished stock net of wastage');
    console.log('- Repeat completion is idempotent and writes no duplicate movements');
    console.log('- Wastage > actual and insufficient stock are rejected atomically');
    console.log('- Stock movements remain append-only');
    console.log('All verification data was rolled back (no business data persisted).');
  } finally {
    await client.query('ROLLBACK');
    await client.end();
  }
}

main().catch((error: unknown) => {
  console.error(
    'Phase 6 verification failed:',
    error instanceof Error ? error.message : error,
  );
  process.exitCode = 1;
});
