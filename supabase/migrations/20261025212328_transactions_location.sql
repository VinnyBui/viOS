-- Where a transaction happened. Optional, so null rather than ''.
alter table public.transactions
  add column location text check (char_length(location) <= 100);
