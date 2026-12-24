-- Run once in the Supabase SQL Editor, after upgrade-lock.sql. Lets players remove their guess.
begin;

-- Withdraw from a contest before it locks: picks are removed and the fee returned.
create function public.leave_contest(p_contest bigint) returns integer
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c  public.contests;
  lock_time timestamptz;
begin
  if me is null then raise exception 'Please sign in'; end if;
  select * into c from public.contests where id = p_contest for update;
  if not found then raise exception 'Contest not found'; end if;
  select locks_at into lock_time from public.games where id = c.game_id;
  if c.status <> 'open' or clock_timestamp() >= lock_time then
    raise exception 'This contest is locked';
  end if;
  delete from public.entries where contest_id = c.id and player_id = me;  -- picks go with it
  if not found then raise exception 'You have not joined this contest'; end if;
  update public.players set beans = beans + c.fee where id = me;
  update public.contests set pool = pool - c.fee, players = players - 1 where id = c.id;
  insert into public.ledger (player_id, amount, reason, contest_id) values (me, c.fee, 'refund', c.id);
  return c.fee;
end $$;

revoke execute on function public.leave_contest(bigint) from public, anon, authenticated;
grant execute on function public.leave_contest(bigint) to authenticated;

commit;
