# Site tracker

A small demo app that tracks housing sites through 4 stages: **Land, Planning, Technical, Build**. All data is made up.

- Each site has gate checks for its current stage.
- A **Planner** can tick checks but cannot approve a gate.
- A **Director** can approve a gate once every check for the stage is done. This moves the site to the next stage.
- Every change, and every refused attempt, is recorded in the audit log.

## Screens

Every signed in page has a header with **Site tracker** (a link to the board), your name and role, and a **Sign out** button. The **Demo data** label sits above it on every page.

### Board (`/`)

4 columns in stage order: Land, Planning, Technical, Build. Each column shows how many sites it holds, or "No sites" when it is empty. Each site is a card with its name, area and number of homes, and how many of its current stage checks are done, for example "2 of 4 checks done". Build cards show no check count, as Build has no gate. The whole card links to the site page. Columns stack on a phone and sit side by side on a wider screen.

### Site page (`/sites/[id]`)

- The site's name, area, homes and current stage, with a link back to the board.
- **Gate panel**, headed for example "Gate: Planning to Technical". It lists the current stage's checks as tick boxes, in alphabetical order. Planners and directors can both tick and untick.
- **Approve gate** button, shown to both roles even when checks are open. This is deliberate: the page does not check the role or the checks. The database decides and the page shows its answer. The button only stops responding while a request is running.
- Success and refusal messages appear under the button. They are announced to screen readers and stay until the next action. If a request fails, a plain message is shown, never the raw error.
- A site in Build shows "This site is in Build. There are no more gates to approve."
- **Audit log** panel: the latest 20 entries for the site, newest first. Each shows what happened, who did it, their role, and the date and time in UK format and UK time. Refused attempts are marked with a **Refused** label as well as a red border.
- An unknown or badly formed id shows a friendly "Site not found" page.

### How changes are made

The tick boxes and the approve button call server actions in `app/(signed-in)/sites/[id]/actions.ts`. These check the ids are valid uuids on the server, then call `set_gate_check` or `approve_gate`. Nothing else writes data. After each action the site page and the board are refreshed, so the tick boxes, stage and audit log show the latest data without reloading the page.

### Where the code is

| Path | What it is |
| --- | --- |
| `app/(signed-in)/layout.tsx` | Header for every signed in page. Sends signed out users to sign in. |
| `app/(signed-in)/page.tsx` | Board. |
| `app/(signed-in)/sites/[id]/` | Site page, gate panel, server actions and the site not found page. |
| `app/not-found.tsx` | Not found page for any other unknown address. |
| `lib/` | Stage and role labels, id checks, UK date format, the current user and the Supabase clients. |

## How the parts fit together

| Part | Where | What it does |
| --- | --- | --- |
| Web app | `app/`, `lib/`, `proxy.ts` | Next.js (App Router). The board and site pages are described under [Screens](#screens). Signs users in with email and password using cookies. `proxy.ts` refreshes the session on every request and sends signed out users to `/sign-in`. |
| Database | `supabase/migrations/` | Tables, Row Level Security, grants and the 2 functions that change data. |
| Sample data | `supabase/seed.sql` | 5 made up sites with gate checks. Safe to run more than once. |
| Demo reset | `supabase/reset-demo.sql` | Run by hand in the SQL editor to put the 5 sample sites and their checks back to the starting state and clear the audit log. Users and profiles are not touched. |
| Database tests | `supabase/tests/`, `scripts/test-reset-demo.sh` | pgTAP tests run with `supabase test db`, and a check that the demo reset matches a fresh seed. |
| CI | `.github/workflows/ci.yml` | On every pull request: `checks` (type check, lint, build) and `database` (database tests). |

### Security model

- The app only knows the Supabase URL and the **publishable** key. It never uses the secret or service role key.
- Signed in users can read sites, gate checks, the audit log and their own profile. Anonymous users can read nothing.
- Nobody can insert, update or delete rows directly, including their own role.
- All changes go through 2 database functions:
  - `set_gate_check(check_id, done)`: tick or untick a check on the site's current stage.
  - `approve_gate(site_id)`: directors only. Refused if any check is open, the stage has no checks, or the site is already in Build.
- Both functions return `{ ok, message }` and write to `audit_log`, with the user's name and role at the time. A refusal is returned, not raised, so it stays in the log.
- A site with audit history cannot be deleted.
- A profile is created for each new user, always as a planner. Only an admin can make someone a director.

## Running it locally

You need Node.js 22, Docker and the [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started).

```bash
npm install
```

```bash
supabase start
```

Copy `.env.example` to `.env.local` and fill in the API URL and publishable key that `supabase start` prints. Then:

```bash
npm run dev
```

There is no public sign up. Add a user in Supabase Studio (Authentication, Add user), with `full_name` in the user metadata if you want a name shown. To make someone a director, run this in the SQL editor:

```sql
update public.profiles set role = 'director' where id = '<user id>';
```

## Hosted project set up

1. Create a Supabase project. In Authentication settings, turn off "Allow new users to sign up".
2. Connect this repo with Supabase's GitHub integration (Project settings, Integrations). Set the working directory to `.` (the folder that contains `supabase/`) and turn on deploying to production from the `main` branch. Supabase then applies new migrations whenever `main` is updated.
3. Once the first migrations have deployed, run `supabase/seed.sql` in the SQL editor to add the sample data.
4. Set `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` in your hosting provider.

The app and the database both run in London: Vercel functions use the `lhr1` region, set in `vercel.json`.

## How a release works

1. Every change is made on a branch and opened as a pull request.
2. Both CI jobs, `checks` and `database`, must pass.
3. Add a line to `CHANGELOG.md` with the new version.
4. The repo owner reviews and merges to `main`.
5. Supabase's GitHub integration applies any new migrations to the production database. Check the deployment succeeded in the Supabase dashboard.
6. The hosting provider deploys `main`. Tag the release, for example `v0.1.0`.

## How to roll back

- **App:** redeploy the previous release from your hosting provider, or revert the merge on a new branch and open a pull request.
- **Database:** migrations only go forward. Write a new migration that undoes the change, test it locally with `supabase db reset` and `supabase test db`, then release it as normal. The GitHub integration applies it when it reaches `main`. Restore from a Supabase backup only as a last resort, as it loses changes made since the backup.
