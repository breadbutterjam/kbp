-- Run once in the Supabase SQL Editor, after upgrade-prizes.sql. Adds artwork to games.
begin;

alter table public.games add column art text;

create or replace function public.admin_create_game(g jsonb) returns bigint
language plpgsql security definer set search_path = '' as $$
declare gid bigint; cid bigint; c jsonb; q jsonb;
begin
  perform public.require_admin();
  if (g->>'locks_at')::timestamptz <= now() then raise exception 'Lock time must be in the future'; end if;
  if coalesce(jsonb_array_length(g->'contests'), 0) = 0 then raise exception 'Add a contest'; end if;
  insert into public.games (title, info, art, locks_at)
    values (g->>'title', coalesce(g->>'info',''), nullif(g->>'art',''), (g->>'locks_at')::timestamptz) returning id into gid;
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
  update public.games set title = g->>'title', info = coalesce(g->>'info', ''), art = nullif(g->>'art', ''), locks_at = new_lock where id = p_game;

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

commit;
