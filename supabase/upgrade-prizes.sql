-- Run once in the Supabase SQL Editor on your existing KBP database. Keeps games, players and beans.
begin;

alter table public.contests
  add column prize integer not null default 0 check (prize >= 0),
  add column players integer not null default 0;
update public.contests c set players = (select count(*) from public.entries e where e.contest_id = c.id);
-- Open contests start with a prize equal to the entry fee. Change it from Admin > Edit.
update public.contests set prize = fee where status = 'open';

create or replace function public.enter_contest(p_contest bigint, p_picks jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  c  public.contests;
  lock_time timestamptz;
  q  public.questions;
  v  integer;
begin
  if me is null then raise exception 'Please sign in'; end if;
  select * into c from public.contests where id = p_contest for update;
  if not found then raise exception 'Contest not found'; end if;
  select locks_at into lock_time from public.games where id = c.game_id;
  -- the server clock decides, never the phone
  if c.status <> 'open' or clock_timestamp() >= lock_time then
    raise exception 'This contest is locked';
  end if;

  if not exists (select 1 from public.entries where contest_id = c.id and player_id = me) then
    update public.players set beans = beans - c.fee where id = me and beans >= c.fee;
    if not found then raise exception 'Not enough beans'; end if;
    insert into public.entries (contest_id, player_id) values (c.id, me);
    update public.contests set pool = pool + c.fee, players = players + 1 where id = c.id;
    insert into public.ledger (player_id, amount, reason, contest_id) values (me, -c.fee, 'entry', c.id);
  end if;

  for q in select * from public.questions where contest_id = c.id loop
    v := (p_picks ->> q.id::text)::integer;
    if v is null or v < 0 or v >= cardinality(q.options) then
      raise exception 'Answer every question';
    end if;
    insert into public.picks (contest_id, player_id, question_id, choice) values (c.id, me, q.id, v)
    on conflict (player_id, question_id) do update set choice = excluded.choice;
  end loop;
end $$;

create or replace function public.admin_create_game(g jsonb) returns bigint
language plpgsql security definer set search_path = '' as $$
declare gid bigint; cid bigint; c jsonb; q jsonb;
begin
  perform public.require_admin();
  if (g->>'locks_at')::timestamptz <= now() then raise exception 'Lock time must be in the future'; end if;
  if coalesce(jsonb_array_length(g->'contests'), 0) = 0 then raise exception 'Add a contest'; end if;
  insert into public.games (title, info, locks_at)
    values (g->>'title', coalesce(g->>'info',''), (g->>'locks_at')::timestamptz) returning id into gid;
  for c in select * from jsonb_array_elements(g->'contests') loop
    if coalesce(jsonb_array_length(c->'questions'), 0) = 0 then raise exception 'Each contest needs a question'; end if;
    insert into public.contests (game_id, title, fee, prize)
      values (gid, c->>'title', (c->>'fee')::integer, (c->>'prize')::integer) returning id into cid;
    for q in select * from jsonb_array_elements(c->'questions') loop
      insert into public.questions (contest_id, prompt, options)
        values (cid, q->>'prompt', array(select jsonb_array_elements_text(q->'options')));
    end loop;
  end loop;
  return gid;
end $$;

create or replace function public.admin_update_game(p_game bigint, g jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  old public.games; cur public.contests;
  new_lock timestamptz := (g->>'locks_at')::timestamptz;
  c jsonb; q jsonb; cid bigint; keep bigint[]; stored jsonb;
begin
  perform public.require_admin();
  select * into old from public.games where id = p_game for update;
  if not found then raise exception 'Game not found'; end if;
  -- stop players joining while the contests change under them
  perform 1 from public.contests where game_id = p_game order by id for update;

  if date_trunc('minute', new_lock) = date_trunc('minute', old.locks_at) then
    new_lock := old.locks_at;
  else
    if exists (select 1 from public.contests where game_id = p_game and status = 'settled') then
      raise exception 'Results are in, so the lock time cannot change';
    end if;
    if new_lock <= now() then raise exception 'Lock time must be in the future'; end if;
  end if;
  update public.games set title = g->>'title', info = coalesce(g->>'info', ''), locks_at = new_lock where id = p_game;

  if g->'contests' is null then return; end if;
  if now() >= new_lock then raise exception 'The game has locked, so contests cannot change'; end if;

  keep := array(select (x->>'id')::bigint from jsonb_array_elements(g->'contests') x where x->>'id' is not null);
  for cur in select * from public.contests where game_id = p_game and status = 'open' and not (id = any(keep)) loop
    if cur.players > 0 then perform public.admin_refund(cur.id);
    else delete from public.contests where id = cur.id;
    end if;
  end loop;

  for c in select * from jsonb_array_elements(g->'contests') loop
    if coalesce(jsonb_array_length(c->'questions'), 0) = 0 then raise exception 'Each contest needs a question'; end if;
    cid := (c->>'id')::bigint;
    if cid is null then
      insert into public.contests (game_id, title, fee, prize)
        values (p_game, c->>'title', (c->>'fee')::integer, (c->>'prize')::integer) returning id into cid;
    else
      select * into cur from public.contests where id = cid and game_id = p_game and status = 'open';
      if not found then raise exception 'That contest can no longer be edited'; end if;
      select jsonb_agg(jsonb_build_object('prompt', prompt, 'options', to_jsonb(options)) order by id)
        into stored from public.questions where contest_id = cid;
      if cur.players > 0 and ((c->>'fee')::integer <> cur.fee or stored <> c->'questions') then
        raise exception 'Players have joined "%", so its questions and fee are fixed', cur.title;
      end if;
      update public.contests set title = c->>'title', fee = (c->>'fee')::integer, prize = (c->>'prize')::integer where id = cid;
      if stored = c->'questions' then continue; end if;
      delete from public.questions where contest_id = cid;
    end if;
    for q in select * from jsonb_array_elements(c->'questions') loop
      insert into public.questions (contest_id, prompt, options)
        values (cid, q->>'prompt', array(select jsonb_array_elements_text(q->'options')));
    end loop;
  end loop;

  if not exists (select 1 from public.contests where game_id = p_game) then raise exception 'Add a contest'; end if;
end $$;

create or replace function public.payout_table(p_contest bigint, p_answers jsonb)
returns table (player_id uuid, score integer, payout integer)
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
  ), top as (
    select max(s.score) as best from s
  ), w as (
    select count(*) as n from s, top where s.score = top.best and top.best > 0
  )
  select s.player_id, s.score,
         case when top.best > 0 and s.score = top.best
              then (select prize from public.contests where id = p_contest) / w.n::integer
              else 0 end
  from s, top, w;
end $$;

revoke execute on function public.admin_update_game(bigint, jsonb) from public, anon;
grant execute on function public.admin_update_game(bigint, jsonb) to authenticated;

commit;
