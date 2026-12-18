# Phase 7: Department-Based Order Routing

## Routing Architecture

Order routing is driven **exclusively by `categories.department`** (`'bakery'` or `'drinks'`) on the central menu—product names are never hardcoded.

```mermaid
flowchart TD
    Order["1 Customer Order (orders)\nTable 03: 2x Cake, 1x Cappuccino, 1x Mango Juice"] --> Lookup["Lookup categories.department per product_id"]
    Lookup -->|"department = 'bakery'"| BakeryFul["order_fulfillments (department: bakery, status: pending)"]
    Lookup -->|"department = 'drinks'"| DrinksFul["order_fulfillments (department: drinks, status: pending)"]

    BakeryFul --> Item1["order_items: 2x Cake\n(department_snapshot: bakery)"]
    DrinksFul --> Item2["order_items: 1x Cappuccino\n(department_snapshot: drinks)"]
    DrinksFul --> Item3["order_items: 1x Mango Juice\n(department_snapshot: drinks)"]

    BakeryFul -->|"Queue filtered to department = 'bakery'"| BakeryQueue["Bakery Cashier Queue"]
    DrinksFul -->|"Queue filtered to department = 'drinks'"| DrinksQueue["Drinks Cashier Queue"]
```

---

## Database & API Guarantees

1. **No Duplicate Fulfillments:** `order_fulfillments` enforces `CONSTRAINT uq_fulfillments_order_dept UNIQUE (order_id, department)`, allowing at most one `bakery` fulfillment and one `drinks` fulfillment per `order_id`.
2. **Department-Locked Item Integrity:** `order_items` carries `CONSTRAINT fk_order_items_fulfillment_match FOREIGN KEY (fulfillment_id, order_id, department_snapshot) REFERENCES public.order_fulfillments(id, order_id, department)` so a bakery item can never be attached to a drinks fulfillment or a different order.
3. **Bakery-Only, Drinks-Only, and Mixed Orders:**
   - Bakery-only orders create 1 `orders` row and 1 `bakery` fulfillment.
   - Drinks-only orders create 1 `orders` row and 1 `drinks` fulfillment.
   - Mixed orders create 1 `orders` row and 2 independent fulfillments (`bakery` + `drinks`).
4. **Strict Queue Isolation:**
   - `GET /api/v1/orders/department/queue` derives the department solely from `actor.role` (`bakery_cashier` → `bakery`, `drinks_cashier` → `drinks`).
   - `PATCH /api/v1/orders/:id/fulfillments/:department` verifies `assertDepartmentActor(actor, department)` in Express **and** checks role-to-department match inside `advance_department_fulfillment()`.
   - RLS policies on `orders`, `order_fulfillments`, and `order_items` restrict Realtime and direct reads to each cashier's own department.
