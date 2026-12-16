-- Entries added from a Google Wallet or Samsung Wallet payment notification.
-- wallet_key identifies the notification, so the same payment can't be
-- added twice (a reposted notification, a second phone, a reinstall).
-- Null for everything logged by hand.
alter table public.transactions
  add column wallet_key text check (char_length(wallet_key) <= 100);

alter table public.transactions
  add constraint transactions_user_wallet_key_key unique (user_id, wallet_key);
