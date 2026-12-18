# J's Deluxe — monorepo

Two deployable apps sharing one database.

```
apps/web      → the storefront (customers) — deploy to www.jsdeluxe.ng
apps/admin    → the back office (the seller) — deploy to admin.jsdeluxe.ng
packages/database → shared Prisma schema + client used by both apps
```

## Why two apps

The storefront is public and has no login. The back office is where the seller
manages everything — it's a completely separate Next.js app with its own auth,
so a bug or outage in one never takes down the other, and you can lock the
back office down (IP allow-list, custom domain, etc.) independently.

They share **one Postgres database** via the `@js-deluxe/database` package, so
a product she uploads in admin appears on the storefront immediately — no
sync job, no API between the two apps, just one source of truth.

## 1. Prerequisites

- Node.js 20+
- pnpm (`npm install -g pnpm`)
- A Postgres database — easiest options: [Neon](https://neon.tech) (free tier,
  serverless, works great with Vercel) or [Supabase](https://supabase.com)
- A [Paystack](https://paystack.com) account (test keys are free)
- An [UploadThing](https://uploadthing.com) account (free tier is generous —
  this is what powers "seller uploads a photo from her phone")

## 2. Install

```bash
pnpm install
```

## 3. Environment variables

Copy each `.env.example` to `.env` and fill in real values:

```bash
cp apps/web/.env.example apps/web/.env
cp apps/admin/.env.example apps/admin/.env
```

Both apps need the **same** `DATABASE_URL`.

`NEXTAUTH_SECRET` (admin only) — generate with:
```bash
openssl rand -base64 32
```

## 4. Set up the database

```bash
pnpm db:push     # creates all tables from packages/database/prisma/schema.prisma
pnpm db:seed     # creates categories + your first admin login
```

The seed script prints the admin email/password it created — **log in and
change it immediately** (there's no self-service password change screen yet;
update `AdminUser.passwordHash` directly via `pnpm db:studio` if needed, or
ask me to add a "change password" screen).

## 5. Run locally

```bash
pnpm dev:web      # http://localhost:3000
pnpm dev:admin    # http://localhost:3001
```

## 6. Deploy (Vercel is the standard, easiest path)

Create **two separate Vercel projects** from this one repo:

1. Project 1 → Root Directory: `apps/web` → domain: your main domain
2. Project 2 → Root Directory: `apps/admin` → domain: an `admin.` subdomain

Set the same environment variables in each project's Vercel dashboard as in
the `.env` files above (`NEXTAUTH_URL` should be the real admin domain in
production).

In your Paystack dashboard, set the webhook URL to:
`https://<your-storefront-domain>/api/paystack/webhook`

## 7. What's already built

**Storefront:** home, category pages, product detail, new arrivals, flash-sale
page, cart (persisted client-side), checkout → Paystack → order confirmation,
webhook-verified payment status.

**Back office:** login, dashboard overview, product CRUD with drag-and-drop
image upload, category management, flash-sale creation/activation (only one
sale is ever live on the storefront at a time — toggle it on/off here, no
redeploy needed), order list with status updates, site settings (announcement
bar text, WhatsApp number, TikTok/Instagram links, free-delivery threshold).

## 8. Sensible next additions (not built yet — flag if you want these next)

- Change-password screen for admin users, and a way to invite additional staff logins
- Search on the storefront (the old `.search-modal` UI exists in the original HTML but isn't wired to real data yet)
- Product variants (size/color) if she starts selling those
- Email receipts on order confirmation (e.g. via Resend)
- Basic analytics on the admin dashboard (top sellers, revenue by week)
- Reviews/ratings on product pages
