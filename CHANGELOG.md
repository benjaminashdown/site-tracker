# Changelog

One line per release, newest first.

## 0.3.0 (released 2026-12-17)

- Footer on every page, including sign in, showing the app version from `package.json`.

## 0.2.2 (released 2026-12-16)

- Tests: a planner is refused when every check is done, and each gate refusal test checks the reason, not just the refusal.

## 0.2.1 (released 2026-12-16)

- Security: app users can no longer run `rls_auto_enable()` on hosted projects, and database tests check that app users can run only `set_gate_check` and `approve_gate`.

## 0.2.0 (released 2026-12-16)

- Board and site pages: header with name, role and sign out; board by stage with check counts; site page with gate checks, approve gate, messages and audit log; not found pages.
- Vercel functions run in London (`lhr1`) to match the database.
- Node.js pinned to 22.x in `package.json`, to match CI.

## 0.1.0 (released 2026-12-16)

- Foundation: sign in, home page, database tables, gate functions, audit log, sample data, database tests and CI.
