---
name: project-goals
description: Use when judging whether viOS or one of its parts is working, choosing what to build or fix next, or checking whether a shipped feature is used. Lists each goal, how to measure it, and what can't be measured yet.
---

# Project goals

**Status: draft.** The owner hasn't agreed these targets yet.

| Part | Goal | How to measure |
|---|---|---|
| Whole app | Entries logged on 5 or more days a week | Query 1 |
| Data you can trust | No open bug that loses data or shows a wrong number | Open GitHub issues |
| Logging without signal | Every entry saved without signal arrives, once | **Not yet.** An entry's time is when it was saved, not sent, so one that waited looks like any other, and one that never arrived leaves no trace |
| Wallet auto-add | 9 in 10 auto-added payments need no fixing | **Not yet.** An edit overwrites the original, and missed payments leave no trace. Query 2 only shows guessed categories nobody has confirmed |
| Repeating bills | Every due bill is logged within 7 days of its day | Queries 3 and 3b |
| Ask | Every total right, no leaks, 90% of the 14 test questions | `supabase/functions/ask/eval/README.md` |
| Split | Shares add up to the bill, to the cent | Query 4 |
| Fitness | 2 or more workouts logged a week | Query 5. Can't see workouts that were never logged |
| Family | One family member logs entries 4 weeks in a row | Query 1, by person |

**No goal yet:** Analytics (the app doesn't record screen opens) and logging speed (it doesn't time an entry). Adding tracking for either is the owner's call.

## Measuring
Run these read-only on the live project, or ask the owner to. Counts only: never select amounts, notes or places. **This repo is public, so report results to the owner and never write them here.** Under about 10 events, say "too early to tell" rather than giving a percentage.

```sql
-- 1. Days with an entry logged, per person per week. Use the owner's timezone.
select user_id, date_trunc('week', created_at at time zone '<timezone>')::date as week,
       count(distinct (created_at at time zone '<timezone>')::date) as days
from public.transactions group by 1, 2 order by 2;

-- 2. Auto-added wallet payments. Entries tagged by hand use their own id in the key.
select count(*) as auto_added, count(*) filter (where category_guessed) as unconfirmed
from public.transactions
where wallet_key is not null and split_part(wallet_key, ':', 2) <> id::text;

-- 3. Repeating bills set up, and how far from the due day each was logged.
select r.id, r.day_of_month, t.occurred_on
from public.repeating_entries r
left join public.transactions t on t.repeating_id = r.id
where r.stopped_at is null order by 1, 3;

-- 3b. Budget bills with a due day, and this month's first entry for each.
select c.id, b.due_day, min(t.occurred_on) as logged
from public.categories c
join lateral (select * from public.category_budgets
              where category_id = c.id and effective_month <= current_date
              order by effective_month desc limit 1) b on true
left join public.transactions t on t.category_id = c.id
  and t.occurred_on >= date_trunc('month', current_date)::date
where c."group" in ('bills', 'debt') and not b.removed and b.due_day is not null
group by 1, 2 order by 2;

-- 4. Bills whose shares don't add up. Should return 0.
select count(*) from public.split_bills b
where b.total_cents <> (select coalesce(sum(s.cents), 0)
                        from public.split_bill_shares s where s.bill_id = b.id);

-- 5. Workouts per person per week.
select user_id, date_trunc('week', started_at at time zone '<timezone>')::date as week, count(*)
from public.fitness_workouts group by 1, 2 order by 2;
```

## Using them
- Name the goal a new idea moves. If it moves none, say so before any work starts.
- A part below its goal comes before a new feature for a part that meets it.
- A new feature adds its own row here, with a measure that works on the day it ships.
