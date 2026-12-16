-- Marks wallet entries whose category was a fallback guess (unknown place or
-- no place in the notification), until the user saves or re-files the entry.
alter table public.transactions
  add column category_guessed boolean not null default false;
