# Life

Personal Android app: finance tracker first, then gym, running and other day-to-day modules.

Flutter + Supabase (Postgres + Auth), Riverpod, go_router. Distributed as a sideloaded release APK.

## Structure

```
lib/
  main.dart            Supabase init, ProviderScope
  app.dart             MaterialApp.router + theme
  core/                env, router, Supabase providers, shared widgets/utils
  features/
    finance/           domain/ · data/ · presentation/
supabase/
  config.toml          local Supabase CLI config
  migrations/          schema as SQL migrations (never hand-edit in the dashboard)
env/
  dev.json.example     copy to dev.json (gitignored)
```

Each module lives in `lib/features/<module>/`. Screens depend on repository interfaces in `domain/`, and the Supabase implementations live in `data/`.

## Setup

### 1. Supabase project
1. Create a project at https://supabase.com/dashboard.
2. **Authentication → Providers → Email**: enabled. Create your user under **Authentication → Users → Add user**, then turn off **Allow new users to sign up** (this is a single-user app).
3. **Project Settings → API**: copy the Project URL and the **publishable** key (`sb_publishable_...`, the replacement for the legacy `anon` key).

### 2. Env config
```bash
cp env/dev.json.example env/dev.json
```
Fill in `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. Only the publishable key goes in the app, never a secret / service role key. `env/*.json` is gitignored.

### 3. Migrations
```bash
supabase login
supabase link --project-ref <your-project-ref>
supabase db push
```
Create new migrations with `supabase migration new <name>`.

### 4. Run
```bash
flutter run --dart-define-from-file=env/dev.json
```
VS Code: use the `life_app (dev)` launch config.

### 5. Signed release APK
_To be written._
