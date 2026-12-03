# viOS

A personal "operating system" for day-to-day life: one Android app that is the hub for money and training, with more modules planned.

I built it for myself first. A few family members also use it, each with their own account and private data. It is shared as source, not as a product: there is no public sign-up and no app-store release.

## Current modules

| Module | What it does |
| --- | --- |
| **Finance** | Monthly budget by category, quick expense logging, and a home screen that shows what is left and what is due. |
| **Split** | Bill math for shared outings. Scan or type a receipt, assign items to people, and see who pays whom. Bills can be saved to a group. |
| **Fitness** | Named workouts, a recording screen for sets, and progress over time. |


## Stack

- **Flutter** (Android only), **Riverpod** for state, **go_router** for navigation
- **Supabase**: Postgres and email/password Auth
- A Supabase Edge Function (`scan-receipt`) that reads receipt photos for Split


## License

All rights reserved. The code is public for viewing only; see [LICENSE](LICENSE).
