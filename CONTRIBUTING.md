# Contributing to Kano Lounge Management

This document defines the Git branching strategy, commit conventions, and collaboration workflow for the `kano-lounge-management` repository.

---

## 1. Branching Strategy

This repository uses a structured two-long-lived-branch model supported by short-lived task branches:

| Branch | Purpose | Stability |
| --- | --- | --- |
| `main` | Production-ready releases only | Always stable and deployable |
| `develop` | Primary development and integration branch | Integration-tested features |
| Temporary branches | Individual features, bug fixes, docs, refactors, hotfixes | Work in progress |

### Core Rules
- **`main`** must always remain production-ready. Never commit unfinished or untested code directly to `main`, and never rewrite or delete its history.
- **`develop`** serves as the integration branch where completed work is combined and verified before a release.
- **Temporary branches** are short-lived and should be deleted once their Pull Request is merged.

---

## 2. Branch Naming Conventions

Use descriptive, lowercase, kebab-case names with one of the following prefixes:

| Prefix | Use Case | Base Branch | Target PR Branch |
| --- | --- | --- | --- |
| `feature/<feature-name>` | New features or enhancements | `develop` | `develop` |
| `fix/<bug-description>` | Bug fixes for issues found in development | `develop` | `develop` |
| `hotfix/<issue-description>` | Urgent production bug fixes | `main` | `main` (and back-merge to `develop`) |
| `docs/<documentation-name>` | Documentation additions or updates | `develop` | `develop` |
| `refactor/<module-name>` | Code restructuring without behavior changes | `develop` | `develop` |

### Feature Branch Examples (Kano Modules)
- `feature/authentication`
- `feature/admin-dashboard`
- `feature/bakery-management`
- `feature/bakery-production`
- `feature/drinks-management`
- `feature/order-management`
- `feature/inventory`
- `feature/payment-management`
- `feature/reports`

> Create temporary branches only when work on that specific task begins.

---

## 3. Branch Creation Commands

Always create feature, fix, documentation, and refactor branches from an up-to-date `develop` branch:

```bash
# 1. Switch to develop and pull the latest changes
git checkout develop
git pull origin develop

# 2. Create and switch to a new feature branch
git checkout -b feature/authentication
```

*(If you prefer modern Git syntax, `git switch develop` and `git switch -c feature/authentication` are equivalent.)*

For an urgent production hotfix:

```bash
git checkout main
git pull origin main
git checkout -b hotfix/issue-description
```

---

## 4. Commit Message Conventions

This project follows the **Conventional Commits** specification:

```text
<type>[optional scope]: <short imperative description>
```

### Standard Types
- `feat`: A new feature for the application
- `fix`: A bug fix
- `docs`: Documentation-only changes
- `refactor`: Code restructuring that neither fixes a bug nor adds a feature
- `test`: Adding or updating tests
- `chore`: Maintenance tasks, dependency updates, or tooling configuration
- `ci`: CI/CD workflow and pipeline changes

### Examples
- `feat: add authentication`
- `fix: correct order calculation`
- `docs: update project documentation`
- `refactor: reorganize backend modules`

### Commit Guidelines
- Use the imperative mood in the subject line (e.g., `add`, not `added` or `adds`).
- Keep the subject line concise (under 72 characters) and avoid a trailing period.
- Make small, logical commits that represent a single unit of change.

---

## 5. Development & Pull Request Workflow

1. **Branch from `develop`:** Create a dedicated branch using the naming conventions above.
2. **Implement and test:** Develop the feature or fix independently and verify all relevant tests and checks pass locally.
3. **Commit changes:** Stage and commit your work using Conventional Commits:
   ```bash
   git add <files>
   git commit -m "feat: add authentication"
   ```
4. **Keep your branch updated:** Before pushing or opening a PR, sync with `develop` to resolve any conflicts early:
   ```bash
   git fetch origin
   git merge origin/develop
   ```
5. **Push to GitHub:**
   ```bash
   git push -u origin feature/authentication
   ```
6. **Open a Pull Request:**
   - Set the **base** branch to `develop` (and **compare** branch to your feature branch).
   - Provide a clear summary of the changes, testing performed, and any related issue links.
7. **Review and merge:** Address review feedback, obtain approval (when collaborators are present), and merge into `develop`.

---

## 6. Merge Procedures

### Feature / Fix / Docs / Refactor -> `develop`
- Merge via a **Pull Request** on GitHub targeting `develop`.
- Ensure all changes have been reviewed and tested.
- Delete the temporary branch on GitHub and locally after merging:
  ```bash
  git checkout develop
  git pull origin develop
  git branch -d feature/authentication
  ```

### Release: `develop` -> `main`
When `develop` holds a stable, tested release candidate:
1. Ensure `develop` is up to date and all integration checks pass.
2. Open a Pull Request from `develop` into `main`.
3. Review the release diff and obtain required approvals.
4. Merge the Pull Request into `main` (use a merge commit to preserve release history).
5. Optionally tag the release commit on `main` (e.g., `v1.0.0`).

### Hotfix: `hotfix/*` -> `main` and `develop`
1. Open a Pull Request from `hotfix/<issue-description>` into `main`.
2. After merging into `main`, open a PR (or fast-forward/merge `main`) into `develop` so the fix is not lost in future releases.

---

## 7. GitHub Branch Protection Policy

To safeguard repository integrity, the following GitHub branch protection settings should be enforced:

### `main` (Production)
- Require a Pull Request before merging.
- Require at least **1 approval** before merging (when collaborators are available).
- Require status checks to pass before merging (enable once CI workflows are added).
- Block force pushes.
- Block branch deletion.

### `develop` (Integration)
- Prefer Pull Requests for all feature integration.
- Block force pushes.
- Keep integration history clean and reviewable.

---

## 8. Basic Git Collaboration Rules

- **Never force-push** (`git push --force`) to `main` or `develop`.
- **Never commit directly** to `main`, and avoid direct commits to `develop`.
- **Never commit secrets or sensitive files** (API keys, `.env` files, credentials, or local databases).
- **Do not bundle unrelated changes** into a single Pull Request; keep each branch focused on one task.
- **Communicate breaking changes** or shared schema/config updates before merging into `develop`.

