# Feature-First Modules (`lib/features/`)

Each business feature added in later phases (e.g., `auth`, `menu`, `orders`, `bakery_production`, `bakery_fulfillment`, `drinks_fulfillment`, `inventory`, `waiter_ledger`, `reports`) should follow this internal layering:

```text
features/<feature_name>/
├── data/          # API calls, DTOs, repository implementations
├── domain/        # Pure models, enums, repository interfaces
├── application/   # Riverpod providers / notifiers / state controllers
└── presentation/  # Screens and widgets
```

