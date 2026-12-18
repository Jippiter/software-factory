
### Stack: Next.js (App Router + TypeScript), optionally Supabase
- Install: `npm install`
- Dev server: `npm run dev` (http://localhost:3000)
- Lint: `npm run lint`
- Typecheck: `npx next typegen` then `npx tsc --noEmit` (Next generates route types such as `LayoutProps`; without typegen tsc reports false errors)
- Test: `npm test` (Vitest + Testing Library). If the project has no `test` script yet, the first plan sets up Vitest (`vitest`, `@vitejs/plugin-react`, `jsdom`, `@testing-library/react`, `@testing-library/jest-dom`) before any feature work.
- Build: `npm run build` (needs the env vars from `.env.example`; CI only runs lint, typecheck and tests).
- Routes and pages live in `app/`, shared UI in `components/`, logic and data access in `lib/`. Keep business logic in `lib/` as plain functions so it can be unit-tested without rendering.
- Server Components by default; add `"use client"` only where state, effects or browser APIs are needed.
- Supabase: never use the service-role key in client code. Schema changes go in `supabase/migrations/` as SQL and count as `hard` work. Check row-level security for every new table.
- Secrets in `.env.local` (git-ignored); document every variable in `.env.example`.
- Mobile first: check layouts at 375px wide as well as desktop.
