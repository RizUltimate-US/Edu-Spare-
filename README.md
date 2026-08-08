# EDU-SPARE

An AI-powered student platform: multi-role auth (admin, teacher, student,
guardian), assignments, grades, an admin-configurable AI study assistant
(Groq or Gemini), and a wellness check-in tool. Built to deploy on Netlify's
free tier using serverless functions + Supabase.

## 1. Create a Supabase project

1. Go to [supabase.com](https://supabase.com) → New project (free tier is fine).
2. Once it's ready, open **SQL Editor** → **New query**, paste the entire
   contents of `supabase-schema.sql`, and run it. This creates all tables,
   security policies, and the admin config row.
3. Go to **Project Settings → API**. Copy:
   - **Project URL** → this is `SUPABASE_URL`
   - **service_role key** (NOT the anon key) → this is `SUPABASE_SERVICE_ROLE_KEY`

The service_role key is powerful — it bypasses all security rules. It only
ever lives in Netlify's server-side environment variables, never in the
browser code.

## 2. Get an AI API key

You said you already have a **Groq** key — that's the default provider.
Get it from [console.groq.com](https://console.groq.com) → API Keys if you
need a fresh one.

## 3. Deploy to Netlify

1. Push this project to a GitHub repo.
2. In Netlify: **Add new site → Import an existing project** → connect the repo.
3. Build settings are already set in `netlify.toml` (publish: `public`,
   functions: `netlify/functions`) — you shouldn't need to change anything.
4. Before the first deploy finishes working, go to **Site settings →
   Environment variables** and add:
   - `SUPABASE_URL`
   - `SUPABASE_SERVICE_ROLE_KEY`
   - `GROQ_API_KEY`
   - (optional) `GEMINI_API_KEY` if you want Gemini as a fallback/switchable option
5. Trigger a deploy (or it'll deploy automatically after you push).

## 4. Create your first admin account

There's no public "sign up as admin" option (by design — anyone could
otherwise make themselves admin). Instead:

1. Sign up normally on your deployed site as a **teacher** (or any role).
2. In Supabase, go to **Table Editor → profiles**, find your row, and
   change `role` to `admin` and `status` to `approved`.
3. Log out and log back in on the site — you'll land on the admin dashboard.

From there, you can approve/suspend other signups, link guardians to
students, and switch the AI provider or edit its system prompt right from
the Admin dashboard.

## Project structure

```
public/              → static frontend (HTML/CSS/JS), this is what Netlify serves
  index.html          → landing page
  pages/              → login, signup, and the 4 role dashboards
  css/main.css        → design system
  js/api.js           → shared frontend API client + session handling
netlify/functions/    → serverless backend (Node.js)
  auth-signup.js       → create account (status: pending)
  auth-login.js        → log in, returns session + profile
  admin-users.js        → admin: list/approve/suspend/delete users
  admin-ai-config.js    → admin: switch AI provider, edit system prompt
  admin-link-guardian.js→ admin: link a guardian to a student
  ai-ask.js             → routes questions to Groq or Gemini
  assignments.js        → CRUD for assignments
  grades.js             → CRUD for grades
  wellness-checkin.js   → student check-ins, guardian/admin read access
supabase-schema.sql    → run once in Supabase's SQL editor
```

## What's built vs. what's left (PRD 7: Future Scope)

**Built:** auth + approval flow, all 4 dashboards, AI paper solver + chat
with switchable provider, assignments, grades, wellness check-ins +
breathing exercise, guardian linking, admin controls.

**Not yet built** (flagged as "Future Scope" in the PRD, or cut for a first
working version):
- Real-time notifications (would need WebSockets or polling)
- Exportable PDF report cards
- Multi-language support
- Real ambient music player (the wellness tab currently only has breathing)
- Profile avatar upload
- Password reset flow (Supabase supports this — not wired into the UI yet)
