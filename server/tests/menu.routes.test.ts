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
  USER_ROLES,
  UserRole,
} from '../src/modules/auth/auth.service';
import {
  CategoryService,
} from '../src/modules/menu/categories.service';
import {
  CategoryStatusBody,
  CreateCategoryBody,
  ListCategoriesQuery,
  UpdateCategoryBody,
} from '../src/modules/menu/categories.schemas';
import { createCategoriesRouter } from '../src/modules/menu/categories.routes';
import { validateImageBuffer } from '../src/modules/menu/images.service';
import {
  CategoryDto,
  ListProductsResult,
  ProductDto,
} from '../src/modules/menu/menu.types';
import {
  CreateProductBody,
  ListProductsQuery,
  ProductAvailabilityBody,
  ProductStatusBody,
  UpdateProductBody,
} from '../src/modules/menu/products.schemas';
import { createProductsRouter } from '../src/modules/menu/products.routes';
import { ProductService } from '../src/modules/menu/products.service';
import { makeProfile, withServer } from './support/server';

const ACTOR_ID = '99999999-9999-4999-8999-999999999999';
const CATEGORY_ID = '33333333-3333-4333-8333-333333333333';
const PRODUCT_ID = '44444444-4444-4444-8444-444444444444';
const JPEG = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]);

function makeCategory(overrides: Partial<CategoryDto> = {}): CategoryDto {
  const now = new Date().toISOString();
  return {
    id: CATEGORY_ID,
    name: 'Cakes',
    description: null,
    department: 'bakery',
    sortOrder: 0,
    isActive: true,
    productCount: 0,
    createdAt: now,
    updatedAt: now,
    ...overrides,
  };
}

function makeProduct(overrides: Partial<ProductDto> = {}): ProductDto {
  const now = new Date().toISOString();
  return {
    id: PRODUCT_ID,
    name: 'Fresh Bread',
    description: null,
    sku: null,
    unitPrice: 35.5,
    currency: 'ETB',
    unitOfMeasure: 'unit',
    trackFinishedStock: false,
    lowStockThreshold: 0,
    isActive: true,
    isAvailable: true,
    imageUrl: null,
    category: {
      id: CATEGORY_ID,
      name: 'Cakes',
      department: 'bakery',
      isActive: true,
    },
    createdAt: now,
    updatedAt: now,
    ...overrides,
  };
}

class FakeCategoryService implements CategoryService {
  public lastCreate: CreateCategoryBody | null = null;
  public lastListQuery: ListCategoriesQuery | null = null;

  async list(
    _actor: AuthContext,
    query: ListCategoriesQuery,
  ): Promise<CategoryDto[]> {
    this.lastListQuery = query;
    return [makeCategory()];
  }

  async create(
    input: CreateCategoryBody,
    _actor: AuthContext,
  ): Promise<CategoryDto> {
    this.lastCreate = input;
    return makeCategory({
      name: input.name,
      department: input.department,
      isActive: input.isActive ?? true,
      sortOrder: input.sortOrder ?? 0,
    });
  }

  async update(
    id: string,
    input: UpdateCategoryBody,
  ): Promise<CategoryDto> {
    return makeCategory({ id, name: input.name ?? 'Cakes' });
  }

  async setStatus(
    id: string,
    input: CategoryStatusBody,
  ): Promise<CategoryDto> {
    return makeCategory({ id, isActive: input.isActive });
  }
}

class FakeProductService implements ProductService {
  public lastUpload: {
    id: string;
    size: number;
    contentType: string | undefined;
    mime: string;
  } | null = null;
  public lastListQuery: ListProductsQuery | null = null;

  async list(
    _actor: AuthContext,
    query: ListProductsQuery,
  ): Promise<ListProductsResult> {
    this.lastListQuery = query;
    return {
      products: [makeProduct()],
      pagination: {
        page: query.page,
        pageSize: query.pageSize,
        total: 1,
        totalPages: 1,
      },
    };
  }

  async getById(id: string): Promise<ProductDto> {
    return makeProduct({ id });
  }

  async create(
    input: CreateProductBody,
  ): Promise<ProductDto> {
    return makeProduct({
      name: input.name,
      unitPrice: input.unitPrice,
      isAvailable: input.isAvailable ?? true,
    });
  }

  async update(id: string, input: UpdateProductBody): Promise<ProductDto> {
    return makeProduct({
      id,
      name: input.name ?? 'Fresh Bread',
      unitPrice: input.unitPrice ?? 35.5,
    });
  }

  async setStatus(
    id: string,
    input: ProductStatusBody,
  ): Promise<ProductDto> {
    return makeProduct({ id, isActive: input.isActive });
  }

  async setAvailability(
    id: string,
    input: ProductAvailabilityBody,
  ): Promise<ProductDto> {
    return makeProduct({ id, isAvailable: input.isAvailable });
  }

  async uploadImage(
    id: string,
    buffer: unknown,
    contentType: string | undefined,
  ): Promise<ProductDto> {
    const image = validateImageBuffer(buffer, contentType);
    this.lastUpload = {
      id,
      size: (buffer as Buffer).length,
      contentType,
      mime: image.mime,
    };
    return makeProduct({
      id,
      imageUrl: 'https://example.test/product.jpg',
    });
  }

  async removeImage(id: string): Promise<ProductDto> {
    return makeProduct({ id, imageUrl: null });
  }

  async history(): Promise<Array<Record<string, unknown>>> {
    return [{ action: 'menu.product.updated', createdAt: new Date().toISOString() }];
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

function buildApp(
  role: UserRole,
  categories: FakeCategoryService,
  products: FakeProductService,
): Express {
  const app = express();
  app.use(express.json());
  app.use(
    '/api/v1/categories',
    createCategoriesRouter(categories, fakeAuth(role)),
  );
  app.use(
    '/api/v1/products',
    createProductsRouter(products, fakeAuth(role)),
  );
  app.use(errorHandler);
  return app;
}

test('every authenticated role can read categories and products', async () => {
  for (const role of USER_ROLES) {
    await withServer(
      buildApp(role, new FakeCategoryService(), new FakeProductService()),
      async (baseUrl) => {
        const categories = await fetch(`${baseUrl}/api/v1/categories`);
        assert.equal(categories.status, 200);

        const products = await fetch(`${baseUrl}/api/v1/products`);
        assert.equal(products.status, 200);
      },
    );
  }
});

test('non-admin roles cannot mutate menu data or read history', async () => {
  const products = new FakeProductService();

  await withServer(
    buildApp('waiter', new FakeCategoryService(), products),
    async (baseUrl) => {
      const requests: Array<Promise<Response>> = [
        fetch(`${baseUrl}/api/v1/categories`, {
          method: 'POST',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ name: 'Cakes', department: 'bakery' }),
        }),
        fetch(`${baseUrl}/api/v1/categories/${CATEGORY_ID}`, {
          method: 'PATCH',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ name: 'New name' }),
        }),
        fetch(`${baseUrl}/api/v1/products`, {
          method: 'POST',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({
            name: 'Bread',
            categoryId: CATEGORY_ID,
            unitPrice: 10,
          }),
        }),
        fetch(`${baseUrl}/api/v1/products/${PRODUCT_ID}`, {
          method: 'PATCH',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ name: 'Bread' }),
        }),
        fetch(`${baseUrl}/api/v1/products/${PRODUCT_ID}/status`, {
          method: 'PATCH',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ isActive: false }),
        }),
        fetch(`${baseUrl}/api/v1/products/${PRODUCT_ID}/availability`, {
          method: 'PATCH',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ isAvailable: false }),
        }),
        fetch(`${baseUrl}/api/v1/products/${PRODUCT_ID}/image`, {
          method: 'PUT',
          headers: { 'content-type': 'image/jpeg' },
          body: JPEG,
        }),
        fetch(`${baseUrl}/api/v1/products/${PRODUCT_ID}/image`, {
          method: 'DELETE',
        }),
        fetch(`${baseUrl}/api/v1/products/${PRODUCT_ID}/history`),
      ];

      for (const response of await Promise.all(requests)) {
        assert.equal(response.status, 403);
      }
    },
  );
});

test('admin menu mutations reach the service', async () => {
  const categories = new FakeCategoryService();
  const products = new FakeProductService();

  await withServer(
    buildApp('admin', categories, products),
    async (baseUrl) => {
      const createCategory = await fetch(`${baseUrl}/api/v1/categories`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          name: 'Cakes',
          department: 'bakery',
          description: 'Baked daily',
        }),
      });
      assert.equal(createCategory.status, 201);
      assert.equal(categories.lastCreate?.name, 'Cakes');

      const createProduct = await fetch(`${baseUrl}/api/v1/products`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          name: 'Fresh Bread',
          categoryId: CATEGORY_ID,
          unitPrice: 35.5,
        }),
      });
      assert.equal(createProduct.status, 201);

      const status = await fetch(
        `${baseUrl}/api/v1/products/${PRODUCT_ID}/status`,
        {
          method: 'PATCH',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ isActive: false }),
        },
      );
      assert.equal(status.status, 200);

      const availability = await fetch(
        `${baseUrl}/api/v1/products/${PRODUCT_ID}/availability`,
        {
          method: 'PATCH',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ isAvailable: false }),
        },
      );
      assert.equal(availability.status, 200);

      const upload = await fetch(
        `${baseUrl}/api/v1/products/${PRODUCT_ID}/image`,
        {
          method: 'PUT',
          headers: { 'content-type': 'image/jpeg' },
          body: JPEG,
        },
      );
      assert.equal(upload.status, 200);
      assert.equal(products.lastUpload?.id, PRODUCT_ID);
      assert.equal(products.lastUpload?.mime, 'image/jpeg');
      assert.equal(products.lastUpload?.size, JPEG.length);

      const remove = await fetch(
        `${baseUrl}/api/v1/products/${PRODUCT_ID}/image`,
        { method: 'DELETE' },
      );
      assert.equal(remove.status, 200);

      const history = await fetch(
        `${baseUrl}/api/v1/products/${PRODUCT_ID}/history`,
      );
      assert.equal(history.status, 200);
    },
  );
});

test('product list query is validated before reaching the service', async () => {
  const products = new FakeProductService();

  await withServer(
    buildApp('admin', new FakeCategoryService(), products),
    async (baseUrl) => {
      const response = await fetch(
        `${baseUrl}/api/v1/products?pageSize=101`,
      );
      assert.equal(response.status, 400);
      assert.equal(products.lastListQuery, null);
    },
  );
});

test('invalid route ids are rejected', async () => {
  await withServer(
    buildApp('admin', new FakeCategoryService(), new FakeProductService()),
    async (baseUrl) => {
      const product = await fetch(`${baseUrl}/api/v1/products/not-a-uuid`);
      assert.equal(product.status, 400);

      const categoryStatus = await fetch(
        `${baseUrl}/api/v1/categories/not-a-uuid/status`,
        {
          method: 'PATCH',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ isActive: false }),
        },
      );
      assert.equal(categoryStatus.status, 400);
    },
  );
});

test('image upload rejects non-image request bodies', async () => {
  await withServer(
    buildApp('admin', new FakeCategoryService(), new FakeProductService()),
    async (baseUrl) => {
      const response = await fetch(
        `${baseUrl}/api/v1/products/${PRODUCT_ID}/image`,
        {
          method: 'PUT',
          headers: { 'content-type': 'text/plain' },
          body: 'not an image',
        },
      );

      assert.equal(response.status, 400);
      const body = (await response.json()) as { error: { code: string } };
      assert.equal(body.error.code, 'INVALID_IMAGE_TYPE');
    },
  );
});
