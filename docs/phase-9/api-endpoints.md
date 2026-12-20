# Phase 9 API Endpoints

Base path: `/api/v1/waiter-accounts`

All endpoints require `Authorization: Bearer <supabase-access-token>`. The
router is read-only; no settlement, credit, reversal, or adjustment endpoints
exist in Phase 9.

## Endpoint summary

| Method | Path | Role | Purpose |
| --- | --- | --- | --- |
| `GET` | `/me` | waiter | Own account summary and five most recent entries |
| `GET` | `/me/transactions` | waiter | Own filtered, paginated history |
| `GET` | `/` | admin | Paginated waiter account list and totals |
| `GET` | `/:waiterId` | admin | One waiter account summary and recent entries |
| `GET` | `/:waiterId/transactions` | admin | One waiter's filtered history |

A waiter cannot call admin endpoints. An admin cannot call waiter self-service
endpoints. Other roles receive `403 FORBIDDEN`.

## Query parameters

### Account list (`GET /`)

| Parameter | Default | Notes |
| --- | --- | --- |
| `search` | none | Case-insensitive waiter-name search; max 100 chars |
| `includeInactive` | `true` | `true` or `false` |
| `page` | `1` | Integer >= 1 |
| `pageSize` | `20` | Integer 1-50 |

`totals` in the response always covers all waiter accounts; `search` and
`includeInactive` affect only the `accounts` page.

### Transaction history (`GET /me/transactions`, `GET /:waiterId/transactions`)

| Parameter | Default | Notes |
| --- | --- | --- |
| `department` | none | `bakery` or `drinks` |
| `entryType` | none | One of the five ledger entry types |
| `from` | none | ISO date or timestamp; inclusive lower bound |
| `to` | none | ISO date or timestamp; inclusive upper bound |
| `page` | `1` | Integer >= 1 |
| `pageSize` | `20` | Integer 1-50 |

`from` must be before or equal to `to`. Unknown query parameters are rejected.

## Account response

```json
{
  "account": {
    "waiterId": "00000000-0000-0000-0000-000000000000",
    "waiterName": "Amina Yusuf",
    "isActive": true,
    "currency": "ETB",
    "totalDebits": 185.5,
    "totalCredits": 65,
    "outstandingBalance": 120.5,
    "bakeryDebits": 120,
    "bakeryCredits": 20,
    "bakeryOutstanding": 100,
    "drinksDebits": 65.5,
    "drinksCredits": 45,
    "drinksOutstanding": 20.5,
    "entryCount": 3,
    "lastEntryAt": "2026-12-13T10:15:00.000Z"
  },
  "recentTransactions": []
}
```

`outstandingBalance` is authoritative. `bakeryOutstanding` and
`drinksOutstanding` are informational breakdowns; untagged credits reduce only
the overall balance.

## Transaction response

```json
{
  "transactions": [
    {
      "id": "00000000-0000-0000-0000-000000000000",
      "waiterId": "00000000-0000-0000-0000-000000000000",
      "waiterName": "Amina Yusuf",
      "entryType": "debit_issuance",
      "direction": "debit",
      "amount": 120.5,
      "currency": "ETB",
      "department": "bakery",
      "sourceType": "fulfillment_issue",
      "sourceReference": "00000000-0000-0000-0000-000000000000",
      "orderId": "00000000-0000-0000-0000-000000000000",
      "orderNumber": "ORD-0001",
      "fulfillmentId": "00000000-0000-0000-0000-000000000000",
      "issueId": "00000000-0000-0000-0000-000000000000",
      "relatedEntryId": null,
      "description": "Issued bakery items",
      "recordedById": "00000000-0000-0000-0000-000000000000",
      "recordedByName": "Bakery Cashier",
      "createdAt": "2026-12-13T10:15:00.000Z",
      "items": [
        {
          "productName": "Fresh Bread",
          "unitOfMeasure": "unit",
          "unitPrice": 60.25,
          "quantityIssued": 2,
          "lineTotal": 120.5
        }
      ]
    }
  ],
  "pagination": {
    "page": 1,
    "pageSize": 20,
    "total": 1,
    "totalPages": 1
  }
}
```

## Account list response

```json
{
  "accounts": [],
  "totals": {
    "totalWaiters": 3,
    "activeWaiters": 3,
    "totalOutstanding": 340.5,
    "totalBakeryOutstanding": 210,
    "totalDrinksOutstanding": 130.5,
    "currency": "ETB"
  },
  "pagination": {
    "page": 1,
    "pageSize": 20,
    "total": 3,
    "totalPages": 1
  }
}
```

## Errors

| Status | Code examples | Cause |
| --- | --- | --- |
| `400` | `VALIDATION_ERROR` | Invalid UUID, query value, or reversed date range |
| `401` | `AUTH_REQUIRED`, `INVALID_TOKEN` | Missing or invalid bearer token |
| `403` | `FORBIDDEN` | Role mismatch |
| `404` | `WAITER_ACCOUNT_NOT_FOUND` | Unknown waiter account |
| `500` | `WAITER_ACCOUNTS_FAILED`, `WAITER_ACCOUNT_FAILED`, `LEDGER_TRANSACTIONS_FAILED` | Database read failure |

Errors use the standard API error envelope, not raw database messages.
