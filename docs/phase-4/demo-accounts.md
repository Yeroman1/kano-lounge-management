# Phase 4: Demo Accounts (Development Only)

> These accounts exist **only** for local development and testing. They must
> never be used in production, committed to Git, or shared outside the
> development team.

Kano is login-only. There is no registration screen, no self-signup, and no
in-app account creation. All demo accounts are provisioned by an administrator
through trusted server-side tooling.

## 1. The Seven Demo Accounts

| Role | Email | Employee name |
| --- | --- | --- |
| Admin | `admin@kano.demo` | Demo Administrator |
| Baker | `baker@kano.demo` | Demo Baker |
| Bakery Cashier | `bakery.cashier@kano.demo` | Demo Bakery Cashier |
| Drinks Cashier | `drinks.cashier@kano.demo` | Demo Drinks Cashier |
| Waiter | `waiter1@kano.demo` | Demo Waiter One |
| Waiter | `waiter2@kano.demo` | Demo Waiter Two |
| Waiter | `waiter3@kano.demo` | Demo Waiter Three |

Only seven authentication accounts and their matching `public.users` profiles
are created. No menu products, orders, production batches, inventory, ledger
entries, or settlements are generated.

Each waiter is a distinct `auth.users` identity with its own `public.users`
profile, so each has an independent waiter ledger.

## 2. Provisioning

Run from the `server/` directory with `server/.env` containing the Supabase URL
and service-role/secret key:

```bash
cd server
npm run demo:provision
```

The script:

1. Creates (or refreshes) the seven Supabase Auth logins with confirmed emails.
2. Upserts the matching `public.users` profiles with the correct roles and
   `is_active = true`.
3. Generates a unique random temporary password per account.
4. Writes the credentials to `server/.demo-accounts.local.json`, which is
   gitignored and labeled development-only.
5. Prints the accounts and roles, but not the passwords.

Re-running the command is safe and idempotent: it updates the existing logins,
passwords, and profiles in place.

## 3. Retrieving Demo Credentials

Passwords are available only in:

```text
server/.demo-accounts.local.json
```

The file contains the account emails, roles, employee names, Auth user IDs, and
generated passwords. Read it locally and distribute credentials manually to the
testers who need them.

Do **not** copy this file into `client/`, commit it, paste it into tickets, or
reuse the passwords in production.

## 4. Verifying The Demo Accounts

Start the API first:

```bash
cd server
npm run dev
```

In a second terminal:

```bash
cd server
npm run demo:verify
```

The verifier:

- Signs in as each of the seven accounts.
- Confirms each `GET /api/v1/me` returns the expected role and user ID.
- Confirms non-admin accounts receive `403` on admin employee routes and the
  admin receives `200`.
- Confirms each waiter's RLS-scoped `public.users` read returns only their own
  row and cannot read another waiter's ledger entries.

Expected role-to-dashboard mapping in the Flutter app:

| Role | Dashboard |
| --- | --- |
| Admin | Admin Dashboard (`/admin`) |
| Baker | Baker Dashboard (`/baker`) |
| Bakery Cashier | Bakery Cashier Dashboard (`/bakery-cashier`) |
| Drinks Cashier | Drinks Cashier Dashboard (`/drinks-cashier`) |
| Waiter 1–3 | Waiter Dashboard (`/waiter`) |

## 5. Resetting Or Recreating Demo Accounts

To rotate all demo passwords and refresh the profiles, simply re-run:

```bash
cd server
npm run demo:provision
```

The command updates the existing seven accounts and rewrites
`server/.demo-accounts.local.json` with new passwords.

To remove the demo accounts entirely, delete them in Supabase Dashboard →
Authentication → Users (and their `public.users` rows). Do not delete any other
accounts.

## 6. Security Notes

- Passwords are generated with a cryptographically secure random source.
- Passwords are never hardcoded in Flutter source, docs, or Git.
- `server/.demo-accounts.local.json` is gitignored.
- The service-role/secret key stays only in `server/.env`; it is never shipped to
  the Flutter client.
- Supabase public signup must be disabled for this project
  (`Authentication → Providers → Email → Allow new users to sign up` off).
