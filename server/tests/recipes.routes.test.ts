import assert from 'node:assert/strict';
import test from 'node:test';
import express, {
  Express,
  NextFunction,
  Request,
  RequestHandler,
  Response,
} from 'express';
import { errorHandler } from '../src/middleware/errorHandler';
import {
  AuthContext,
  UserRole,
} from '../src/modules/auth/auth.service';
import {
  CreateRecipeBody,
  CreateRecipeVersionBody,
  UpdateRecipeBody,
  UpdateRecipeVersionBody,
} from '../src/modules/recipes/recipes.schemas';
import {
  createProductRecipeRouter,
  createRecipesRouter,
  createRecipeVersionsRouter,
} from '../src/modules/recipes/recipes.routes';
import { RecipeService } from '../src/modules/recipes/recipes.service';
import {
  RecipeDto,
  RecipeVersionDto,
} from '../src/modules/recipes/recipes.types';
import { makeProfile, withServer } from './support/server';

const ACTOR_ID = '99999999-9999-4999-8999-999999999999';
const PRODUCT_ID = '66666666-6666-4666-8666-666666666666';
const RECIPE_ID = '77777777-7777-4777-8777-777777777777';
const VERSION_ID = '88888888-8888-4888-8888-888888888888';
const INGREDIENT_ID = '55555555-5555-4555-8555-555555555555';

function makeVersion(
  overrides: Partial<RecipeVersionDto> = {},
): RecipeVersionDto {
  return {
    id: VERSION_ID,
    recipeId: RECIPE_ID,
    versionNumber: 1,
    status: 'active',
    notes: null,
    createdByName: 'Admin One',
    createdAt: new Date().toISOString(),
    activatedAt: new Date().toISOString(),
    items: [
      {
        id: 'item-1',
        ingredientId: INGREDIENT_ID,
        ingredientName: 'Bread Flour',
        unitOfMeasure: 'kg',
        quantity: 0.5,
      },
    ],
    ...overrides,
  };
}

function makeRecipe(overrides: Partial<RecipeDto> = {}): RecipeDto {
  return {
    id: RECIPE_ID,
    productId: PRODUCT_ID,
    productName: 'Fresh Bread',
    name: 'Fresh Bread Recipe',
    isActive: true,
    activeVersion: makeVersion(),
    createdAt: new Date().toISOString(),
    updatedAt: new Date().toISOString(),
    ...overrides,
  };
}

class FakeRecipeService implements RecipeService {
  public lastCreateVersion: CreateRecipeVersionBody | null = null;
  public activated = false;

  async getByProduct(): Promise<RecipeDto | null> {
    return makeRecipe();
  }

  async create(input: CreateRecipeBody): Promise<RecipeDto> {
    return makeRecipe({
      productId: input.productId,
      name: input.name ?? 'Fresh Bread Recipe',
    });
  }

  async update(id: string, input: UpdateRecipeBody): Promise<RecipeDto> {
    return makeRecipe({ id, name: input.name ?? 'Fresh Bread Recipe' });
  }

  async listVersions(): Promise<RecipeVersionDto[]> {
    return [makeVersion()];
  }

  async getVersion(id: string): Promise<RecipeVersionDto> {
    return makeVersion({ id });
  }

  async createVersion(
    recipeId: string,
    input: CreateRecipeVersionBody,
  ): Promise<RecipeVersionDto> {
    this.lastCreateVersion = input;
    return makeVersion({ recipeId, status: 'draft' });
  }

  async updateVersion(
    versionId: string,
    input: UpdateRecipeVersionBody,
  ): Promise<RecipeVersionDto> {
    this.lastCreateVersion = input;
    return makeVersion({ id: versionId, status: 'draft' });
  }

  async activateVersion(versionId: string): Promise<RecipeVersionDto> {
    this.activated = true;
    return makeVersion({ id: versionId });
  }
}

function fakeAuth(role: UserRole): RequestHandler {
  return (req: Request, _res: Response, next: NextFunction) => {
    const profile = makeProfile({ id: ACTOR_ID, role });
    req.auth = {
      userId: profile.id,
      email: profile.email,
      role: profile.role,
      profile,
    };
    next();
  };
}

function buildApp(role: UserRole, service: FakeRecipeService): Express {
  const app = express();
  app.use(express.json());
  app.use('/api/v1/recipes', createRecipesRouter(service, fakeAuth(role)));
  app.use(
    '/api/v1/recipe-versions',
    createRecipeVersionsRouter(service, fakeAuth(role)),
  );
  app.use(
    '/api/v1/products',
    createProductRecipeRouter(service, fakeAuth(role)),
  );
  app.use(errorHandler);
  return app;
}

test('admin and baker can read recipe data', async () => {
  for (const role of ['admin', 'baker'] as UserRole[]) {
    await withServer(
      buildApp(role, new FakeRecipeService()),
      async (baseUrl) => {
        const productRecipe = await fetch(
          `${baseUrl}/api/v1/products/${PRODUCT_ID}/recipe`,
        );
        assert.equal(productRecipe.status, 200);

        const versions = await fetch(
          `${baseUrl}/api/v1/recipes/${RECIPE_ID}/versions`,
        );
        assert.equal(versions.status, 200);

        const version = await fetch(
          `${baseUrl}/api/v1/recipe-versions/${VERSION_ID}`,
        );
        assert.equal(version.status, 200);
      },
    );
  }
});

test('only admin can create or change recipes and versions', async () => {
  const service = new FakeRecipeService();

  await withServer(buildApp('admin', service), async (baseUrl) => {
    const create = await fetch(`${baseUrl}/api/v1/recipes`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ productId: PRODUCT_ID }),
    });
    assert.equal(create.status, 201);

    const version = await fetch(
      `${baseUrl}/api/v1/recipes/${RECIPE_ID}/versions`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          items: [{ ingredientId: INGREDIENT_ID, quantity: 0.5 }],
        }),
      },
    );
    assert.equal(version.status, 201);
    assert.equal(service.lastCreateVersion?.items.length, 1);

    const activate = await fetch(
      `${baseUrl}/api/v1/recipe-versions/${VERSION_ID}/activate`,
      { method: 'POST' },
    );
    assert.equal(activate.status, 200);
    assert.equal(service.activated, true);
  });

  await withServer(buildApp('baker', new FakeRecipeService()), async (baseUrl) => {
    const responses = await Promise.all([
      fetch(`${baseUrl}/api/v1/recipes`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ productId: PRODUCT_ID }),
      }),
      fetch(`${baseUrl}/api/v1/recipes/${RECIPE_ID}`, {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ name: 'Baker edit' }),
      }),
      fetch(`${baseUrl}/api/v1/recipes/${RECIPE_ID}/versions`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          items: [{ ingredientId: INGREDIENT_ID, quantity: 1 }],
        }),
      }),
      fetch(`${baseUrl}/api/v1/recipe-versions/${VERSION_ID}/activate`, {
        method: 'POST',
      }),
    ]);

    for (const response of responses) {
      assert.equal(response.status, 403);
    }
  });
});

test('other roles cannot read recipes', async () => {
  for (const role of [
    'bakery_cashier',
    'drinks_cashier',
    'waiter',
  ] as UserRole[]) {
    await withServer(
      buildApp(role, new FakeRecipeService()),
      async (baseUrl) => {
        const response = await fetch(
          `${baseUrl}/api/v1/products/${PRODUCT_ID}/recipe`,
        );
        assert.equal(response.status, 403);
      },
    );
  }
});

test('recipe version validation rejects bad items and ids', async () => {
  const service = new FakeRecipeService();

  await withServer(buildApp('admin', service), async (baseUrl) => {
    const duplicate = await fetch(
      `${baseUrl}/api/v1/recipes/${RECIPE_ID}/versions`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          items: [
            { ingredientId: INGREDIENT_ID, quantity: 1 },
            { ingredientId: INGREDIENT_ID, quantity: 2 },
          ],
        }),
      },
    );
    assert.equal(duplicate.status, 400);
    assert.equal(service.lastCreateVersion, null);

    const zero = await fetch(
      `${baseUrl}/api/v1/recipes/${RECIPE_ID}/versions`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          items: [{ ingredientId: INGREDIENT_ID, quantity: 0 }],
        }),
      },
    );
    assert.equal(zero.status, 400);

    const badId = await fetch(
      `${baseUrl}/api/v1/recipe-versions/not-a-uuid`,
    );
    assert.equal(badId.status, 400);
  });
});
