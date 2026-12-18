# All-in-One Free Tools — Full-stack edition

This keeps the existing browser-based tools and adds a Supabase backend for waitlist records, admin authentication, usage analytics, and an India-time daily quota service. Files are still processed locally in the visitor’s browser; they are not uploaded.

## Stack
- Frontend: existing HTML/CSS/JavaScript PWA
- Database + authentication: Supabase Postgres and Supabase Auth
- Backend endpoint: Supabase Edge Function `consume-action`
- Hosting: Cloudflare Pages (free tier)

## 1. Create the free backend
1. Create a project at https://supabase.com/dashboard (Free plan).
2. Open **SQL Editor**, paste and run `supabase/schema.sql`.
3. Open **Project Settings → API** (or API Keys). Copy the Project URL and the publishable key (or legacy anon key).
4. Edit `config.js` and replace both placeholders. Never put the `service_role` key in `config.js` or any browser file.

## 2. Deploy the quota backend
Install the Supabase CLI and sign in, then from this project folder run:

```bash
supabase login
supabase link --project-ref YOUR_PROJECT_REF
supabase secrets set SUPABASE_SERVICE_ROLE_KEY=YOUR_SERVICE_ROLE_KEY
supabase functions deploy consume-action --no-verify-jwt
```

The function stores only a keyed hash of the request IP, the date, and an action count. Optionally set your own secret first: `supabase secrets set IP_HASH_SALT=ANY_LONG_RANDOM_TEXT` (if you skip this, the service role key is used as the secret). It enforces five file actions per IP per day using Asia/Kolkata date boundaries. This is an abuse-control layer, not a perfect identity system: shared Wi-Fi networks share a quota and VPNs/mobile networks can change an IP.

## 3. Create the administrator
1. In Supabase, open **Authentication → Users → Add user** and create your own admin email/password.
2. Copy that user's UUID.
3. In SQL Editor run (replace the UUID):

```sql
insert into public.app_admins(user_id) values ('YOUR_AUTH_USER_UUID');
```

4. Open your deployed website and visit `https://all-in-one-free-tool.wilwin2008pw.workers.dev/#admin`. Sign in with that account. Only UUIDs explicitly added to `app_admins` can see dashboard data. Do not share the admin credentials.

## 4. Host the website for free on Cloudflare Pages
**Recommended Git deployment:**
1. Create a GitHub repository and upload the contents of this folder (not the ZIP file itself).
2. In Cloudflare Dashboard open **Workers & Pages → Create → Pages → Connect to Git**.
3. Select your repository. Use no framework preset, build command empty, and output directory `/` (or `.` if the dashboard requests a relative path).
4. Deploy. Cloudflare gives you a `*.pages.dev` HTTPS address.
5. Update `robots.txt` and `sitemap.xml` with that exact address.

**Quick manual deployment:** use Cloudflare Pages Direct Upload and upload the extracted project folder. Git deployment is better for future updates.

## 5. Verify before launch
- Submit a test waitlist registration and confirm it appears in Supabase `leads`.
- Sign in at `/#admin` and confirm the dashboard shows the lead.
- Use file actions from one network and verify the sixth action is blocked.
- Test on a second network; remember the quota is IP-based.
- Confirm no secret key is present in browser files or Git history.
- Add your real site URL to `robots.txt` and `sitemap.xml`.

## Important launch notes
- Supabase Free projects can pause after a week of inactivity; resume them from the Supabase dashboard if this happens. Free-tier quotas and terms can change.
- The paid plan buttons remain waitlist-only until a payment provider account, server-side checkout creation, and verified payment webhooks are configured. Do not paste secret payment keys into the frontend.
- Admin email/password account creation is manual in Supabase. Public visitors cannot self-register as administrators.
- The free quota is based on source IP, so users behind one office/college Wi-Fi share the daily limit. For per-user quotas, add customer accounts and authenticated usage records.
- Before collecting real customer data at scale, add a privacy policy, terms, consent wording, abuse protection, backups, and a custom domain if needed.

## Upload to GitHub
```bash
cd all-in-one-free-tools            # the extracted folder
git init -b main
git add -A
git status                          # check: no .env or secret keys listed
git commit -m "Initial commit"
git remote add origin https://github.com/YOUR-USERNAME/YOUR-REPO.git
git push -u origin main
```
No GitHub account on the command line? Create an empty repository on github.com, click **Add file → Upload files**, and drag in the **contents** of this folder (not the ZIP).

## Known limits
- Anyone can submit waitlist entries and usage events (needed for a public site). Heavy abuse could fill the free database; add Cloudflare Turnstile or similar before real launch.
- The page loads `@supabase/supabase-js@2` from jsDelivr. For stricter safety, replace `@2` in `index.html` with an exact version number you have checked.
- Admin dashboard counts use the latest 2,000 usage events, not all history.
