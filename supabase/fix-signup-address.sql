-- Run once in the Supabase SQL Editor. Changes the placeholder address behind each nickname.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.email not like '%@players.kbp-app.vercel.app' then
    raise exception 'Sign up with a nickname';
  end if;
  if upper(trim(coalesce(new.raw_user_meta_data ->> 'invite', '')))
     is distinct from (select upper(invite_code) from public.settings) then
    raise exception 'Wrong invite code';
  end if;
  insert into public.players (id, nickname) values (new.id, lower(split_part(new.email, '@', 1)));
  insert into public.ledger (player_id, amount, reason) values (new.id, 1000, 'welcome');
  return new;
end $$;

