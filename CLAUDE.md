# Working rules

These rules apply to every change in this repo, by people and by coding agents.

- **Branch for every change.** Never commit to `main`. Open a pull request.
- **Never merge.** The repo owner reviews and merges pull requests.
- **Strict types.** TypeScript runs in strict mode with `noUncheckedIndexedAccess`. No `any`, no `@ts-ignore`, no `@ts-expect-error`.
- **Data changes only through database functions.** App users have read access only. Every change goes through a function in `supabase/migrations` (today `set_gate_check` and `approve_gate`) that checks permissions and writes to `audit_log`. Never add insert, update or delete grants or policies for app users.
- **New tables need explicit grants and Row Level Security.** Nothing is exposed by default.
- **Change the database with a new migration.** Never edit a migration that has been merged.
- **No secrets in the repo.** No keys, passwords or demo logins. The app only uses the Supabase URL and publishable key. It must never need the secret or service role key. Real values live in `.env.local`, which is not committed.
- **Made up data only.** Never use real company, people or site names.
- **Add a line to `CHANGELOG.md` for every release.** Put the release date in the same pull request as the change, so it is right when it merges.

## Checks to run before pushing

```bash
npm run typecheck && npm run lint && npm run build
```

```bash
supabase db start && supabase test db
```

After changing the database, regenerate the types:

```bash
supabase gen types typescript --local > types/database.ts
```
