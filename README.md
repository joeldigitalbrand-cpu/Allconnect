# AllConnect — marketplace starter

Responsive Next.js web starter for the AllConnect marketplace. It includes a public landing page, an email + phone registration form, email/password sign-in, a Supabase email confirmation callback, and an initial PostgreSQL/Supabase schema.

## Current status

This is a development starter, not a deployed or production-ready marketplace. Authentication becomes functional after connecting a Supabase project and configuring its providers. SMS OTP verification, role activation after verification, marketplace transactions, delivery tracking, and payment integrations are subsequent implementation tasks.

## Requirements

- Node.js 20.9 or newer
- A Supabase project

## Run locally

1. Copy `.env.example` to `.env.local`.
2. Set `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_ANON_KEY` from Supabase Project Settings → API.
3. In Supabase Authentication → Providers, enable Email and Phone. Configure an SMS provider before testing phone OTP. Enable email confirmation.
4. In Supabase Authentication → URL Configuration, add `http://localhost:3000/auth/callback` as an allowed redirect URL.
5. Run the SQL in `supabase/schema.sql` using Supabase SQL Editor.
6. Install and run:

```bash
npm install
npm run dev
```

Open http://localhost:3000.

## Important implementation notes

- Registration requires both email and phone. The user confirms email first, then the callback page requests phone verification through Supabase phone-change OTP. Configure an SMS provider and test this two-step flow in a staging project. Do not treat a phone number as verified merely because it was submitted.
- A trigger creates a profile and a basic customer role. Extra roles must be granted by trusted server-side code after checks and verification approval.
- Do not expose a Supabase service-role key in browser code. Use server-side routes/functions for admin actions, payment webhooks, commission settlement, and role approvals.
- The SQL is an initial baseline. Review and harden RLS policies, storage policies, transaction functions, audit trails, abuse controls, data retention, and legal requirements before production.
- Monetary amounts are stored as integer minor units (for KES, cents) and currencies are stored per transaction. Commission is represented as 1,000 basis points (10%). Compute it server-side using integer arithmetic.
