-- Run once in the Supabase SQL Editor. Changes how prizes are shared (60/30/10)
-- and records each player's finishing place. Contests already settled stay as they are.
begin;

alter table public.entries add column place integer, add column tied integer;

drop function public.admin_preview(bigint, jsonb);
drop function public.payout_table(bigint, jsonb);

-- Ranked by right answers. 1st, 2nd and 3rd place share the prize 60/30/10.
-- Tied players pool the places they cover and split them. If fewer than three
-- places are filled, the shares scale up so the whole prize is paid.
-- Nothing right means no place and no payout.
create function public.payout_table(p_contest bigint, p_answers jsonb)
returns table (player_id uuid, score integer, payout integer, place integer, tied integer)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if exists (select 1 from public.questions q where q.contest_id = p_contest
             and coalesce((p_answers ->> q.id::text)::integer, -1) not between 0 and cardinality(q.options) - 1) then
    raise exception 'Choose an answer for every question';
  end if;
  return query
  with s as (
    select e.player_id,
           (count(*) filter (where p.choice = (p_answers ->> p.question_id::text)::integer))::integer as score
    from public.entries e
    left join public.picks p on p.contest_id = e.contest_id and p.player_id = e.player_id
    where e.contest_id = p_contest
    group by e.player_id
  ), r as (
    select s.player_id, s.score,
           case when s.score > 0 then (rank() over (order by s.score desc))::integer end as place,
           (count(*) over (partition by s.score))::integer as tied
    from s
  ), w as (
    select r.*, coalesce((select sum((array[60,30,10])[i])
                          from generate_series(r.place, least(r.place + r.tied - 1, 3)) i), 0)::bigint as pooled
    from r
  ), t as (
    select coalesce(sum((array[60,30,10])[i]), 0)::bigint as total
    from generate_series(1, least((select count(*) from s where s.score > 0), 3)::integer) i
  )
  select w.player_id, w.score,
         case when w.pooled > 0
              then ((select prize from public.contests where id = p_contest)::bigint * w.pooled / (w.tied * t.total))::integer
              else 0 end,
         w.place,
         case when w.place is not null then w.tied end
  from w, t;
end $$;

-- Look before you pay out. Shows nicknames and amounts, never the picks.
create function public.admin_preview(p_contest bigint, p_answers jsonb)
returns table (nickname text, score integer, payout integer, place integer)
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  return query select p.nickname, t.score, t.payout, t.place
    from public.payout_table(p_contest, p_answers) t join public.players p on p.id = t.player_id
    order by t.score desc, p.nickname;
end $$;

create or replace function public.admin_settle(p_contest bigint, p_answers jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.contests; r record;
begin
  perform public.require_admin();
  select * into c from public.contests where id = p_contest for update;
  if not found or c.status <> 'open' then raise exception 'Already closed or not found'; end if;
  if now() < (select locks_at from public.games where id = c.game_id) then
    raise exception 'Settle after the contest locks';
  end if;
  for r in select * from public.payout_table(p_contest, p_answers) loop
    update public.entries e set score = r.score, payout = r.payout, place = r.place, tied = r.tied
      where e.contest_id = c.id and e.player_id = r.player_id;
    if r.payout > 0 then
      update public.players set beans = beans + r.payout where id = r.player_id;
      insert into public.ledger (player_id, amount, reason, contest_id) values (r.player_id, r.payout, 'payout', c.id);
    end if;
  end loop;
  update public.questions set correct = (p_answers ->> id::text)::integer where contest_id = c.id;
  update public.contests set status = 'settled' where id = c.id;
end $$;

revoke execute on function public.payout_table(bigint, jsonb), public.admin_preview(bigint, jsonb)
  from public, anon, authenticated;
grant execute on function public.admin_preview(bigint, jsonb) to authenticated;

commit;
