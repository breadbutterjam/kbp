-- KBP database: tables, access rules and every bean-moving action.
-- Run once, as a whole, in the Supabase SQL editor of a new project.
-- The app can only READ tables. All changes go through the functions below.

begin;

create extension if not exists pgcrypto with schema extensions;

-- ---------- tables ----------
create table public.players (
  id           uuid primary key references auth.users(id) on delete cascade,
  nickname     text not null unique check (nickname ~ '^[a-z0-9_]{3,20}$'),
  beans        integer not null default 1000 check (beans >= 0),
  is_admin     boolean not null default false,
  streak       integer not null default 0,
  last_checkin date,
  seen_howto   boolean not null default false,
  asked_at     timestamptz       -- set while a request for more beans is waiting
);

create table public.games (
  id         bigint generated always as identity primary key,
  title      text not null check (length(trim(title)) > 0),
  info       text not null default '',
  art        text,                        -- name of a built-in artwork, or empty
  locks_at   timestamptz not null,
  created_at timestamptz not null default now()
);

create table public.contests (
  id      bigint generated always as identity primary key,
  game_id bigint not null references public.games(id) on delete cascade,
  title   text not null check (length(trim(title)) > 0),
  fee     integer not null check (fee >= 0),
  prize   integer not null default 0 check (prize >= 0),   -- set by the admin, split between winners
  pool    integer not null default 0,                      -- entry fees collected
  players integer not null default 0,
  status  text not null default 'open' check (status in ('open','settled','refunded'))
);

create table public.questions (
  id         bigint generated always as identity primary key,
  contest_id bigint not null references public.contests(id) on delete cascade,
  prompt     text not null check (length(trim(prompt)) > 0),
  options    text[] not null check (cardinality(options) >= 2),
  correct    integer          -- position in options (0 = first); empty until settled
);

create table public.entries (
  contest_id bigint not null references public.contests(id) on delete cascade,
  player_id  uuid   not null references public.players(id) on delete cascade,
  score      integer,
  payout     integer,
  place      integer,          -- finishing place; empty if nothing was right
  tied       integer,          -- how many players share that place
  primary key (contest_id, player_id)
);

create table public.picks (
  contest_id  bigint not null,
  player_id   uuid   not null,
  question_id bigint not null references public.questions(id) on delete cascade,
  choice      integer not null,
  primary key (player_id, question_id),
  foreign key (contest_id, player_id) references public.entries on delete cascade
);

-- Every bean that moves is written down here.
create table public.ledger (
  id         bigint generated always as identity primary key,
  player_id  uuid not null references public.players(id) on delete cascade,
  amount     integer not null,
  reason     text not null check (reason in ('welcome','entry','payout','refund','checkin','gift')),
  contest_id bigint references public.contests(id) on delete set null,
  created_at timestamptz not null default now()
);

-- One row of settings. No one can read it through the app.
create table public.settings (
  only_row    boolean primary key default true check (only_row),
  invite_code text not null check (length(invite_code) >= 4)
);
-- A random code to start with. Change it any time with admin_set_invite.
insert into public.settings (invite_code) values (upper(substr(md5(gen_random_uuid()::text), 1, 8)));

-- ---------- access rules ----------
create function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select is_admin from public.players where id = auth.uid()), false)
$$;

alter table public.players   enable row level security;
alter table public.games     enable row level security;
alter table public.contests  enable row level security;
alter table public.questions enable row level security;
alter table public.entries   enable row level security;
alter table public.picks     enable row level security;
alter table public.ledger    enable row level security;
alter table public.settings  enable row level security;

revoke all on all tables in schema public from anon, authenticated;
grant select on public.players, public.games, public.contests, public.questions,
  public.entries, public.picks, public.ledger to authenticated;

create policy own_player on public.players for select to authenticated using (id = auth.uid() or public.is_admin());
create policy all_games     on public.games     for select to authenticated using (true);
create policy all_contests  on public.contests  for select to authenticated using (true);
create policy all_questions on public.questions for select to authenticated using (true);
-- Picks and results are private, even from the admin screen.
create policy own_entries on public.entries for select to authenticated using (player_id = auth.uid());
create policy own_picks   on public.picks   for select to authenticated using (player_id = auth.uid());
create policy own_ledger  on public.ledger  for select to authenticated using (player_id = auth.uid());

-- ---------- sign up ----------
-- The app signs up with <nickname>@players.kbp-app.vercel.app and the PIN as password.
create function public.handle_new_user() returns trigger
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

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- player actions ----------
-- picks looks like {"<question id>": <option position>, ...}
-- First call charges the fee; later calls only change the picks, until lock.
create function public.enter_contest(p_contest bigint, p_picks jsonb) returns void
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

-- 50 a day, plus 200 on every 7th day in a row. Days follow India time.
create function public.check_in() returns integer
language plpgsql security definer set search_path = '' as $$
declare
  p public.players;
  today date := (now() at time zone 'Asia/Kolkata')::date;
  s integer;
  amt integer;
begin
  select * into p from public.players where id = auth.uid() for update;
  if not found then raise exception 'Please sign in'; end if;
  if p.last_checkin = today then raise exception 'Already collected today'; end if;
  s := case when p.last_checkin = today - 1 then p.streak + 1 else 1 end;
  amt := 50 + case when s % 7 = 0 then 200 else 0 end;
  update public.players set beans = beans + amt, streak = s, last_checkin = today where id = p.id;
  insert into public.ledger (player_id, amount, reason) values (p.id, amt, 'checkin');
  return amt;
end $$;

create function public.finish_howto() returns void
language sql security definer set search_path = '' as $$
  update public.players set seen_howto = true where id = auth.uid()
$$;

-- ---------- admin actions ----------
create function public.require_admin() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Admins only'; end if;
end $$;

-- g = {title, info, locks_at, contests:[{title, fee, questions:[{prompt, options:[..]}]}]}
create function public.admin_create_game(g jsonb) returns bigint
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

-- Edit a game. Contests are matched by id; new ones have none, missing ones are removed.
-- Once someone has joined a contest its questions and fee are frozen. Removing it refunds them.
-- Leave out "contests" to change only the game's own settings.
create function public.admin_update_game(p_game bigint, g jsonb) returns void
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

-- The one place that decides who gets what. answers = {"<question id>": position}
-- Highest score shares the prize; any remainder is not paid. Nobody scoring means no prize.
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

create function public.admin_settle(p_contest bigint, p_answers jsonb) returns void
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

-- For abandoned matches, at the admin's discretion.
create function public.admin_refund(p_contest bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.contests;
begin
  perform public.require_admin();
  select * into c from public.contests where id = p_contest for update;
  if not found or c.status <> 'open' then raise exception 'Already closed or not found'; end if;
  update public.players p set beans = p.beans + c.fee
    from public.entries e where e.contest_id = c.id and e.player_id = p.id;
  insert into public.ledger (player_id, amount, reason, contest_id)
    select player_id, c.fee, 'refund', c.id from public.entries where contest_id = c.id;
  update public.entries set payout = c.fee where contest_id = c.id;
  update public.contests set status = 'refunded' where id = c.id;
end $$;

create function public.admin_get_invite() returns text
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  return (select invite_code from public.settings);
end $$;

create function public.admin_set_invite(p_code text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  update public.settings set invite_code = upper(trim(p_code)) where only_row;
end $$;

create function public.admin_gift(p_nickname text, p_amount integer) returns void
language plpgsql security definer set search_path = '' as $$
declare pid uuid;
begin
  perform public.require_admin();
  if p_amount is null or p_amount <= 0 then raise exception 'Gift must be more than zero'; end if;
  update public.players set beans = beans + p_amount, asked_at = null where nickname = lower(trim(p_nickname)) returning id into pid;
  if pid is null then raise exception 'No player with that nickname'; end if;
  insert into public.ledger (player_id, amount, reason) values (pid, p_amount, 'gift');
end $$;

create function public.admin_reset_pin(p_nickname text, p_pin text) returns void
language plpgsql security definer set search_path = '' as $$
declare pid uuid;
begin
  perform public.require_admin();
  if p_pin !~ '^[0-9]{6}$' then raise exception 'PIN must be 6 digits'; end if;
  select id into pid from public.players where nickname = lower(trim(p_nickname));
  if pid is null then raise exception 'No player with that nickname'; end if;
  update auth.users set encrypted_password = extensions.crypt(p_pin, extensions.gen_salt('bf')) where id = pid;
  delete from auth.sessions where user_id = pid;
end $$;

-- A player asking the admin for more beans. One open request at a time.
create function public.request_beans() returns void
language plpgsql security definer set search_path = '' as $$
begin
  update public.players set asked_at = now() where id = auth.uid() and asked_at is null;
  if not found then raise exception 'You have already asked'; end if;
end $$;

create function public.admin_dismiss_request(p_nickname text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  update public.players set asked_at = null where nickname = lower(trim(p_nickname));
end $$;

-- Lock a game by hand, ahead of its set time. There is no unlock.
create function public.admin_lock_game(p_game bigint) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_admin();
  -- a few seconds back, so a phone with a slightly slow clock shows it locked too
  update public.games set locks_at = now() - interval '5 seconds' where id = p_game and locks_at > now();
  if not found then raise exception 'Already locked or not found'; end if;
end $$;

-- ---------- who may call what ----------
revoke execute on all functions in schema public from public, anon, authenticated;
grant execute on function
  public.is_admin(),
  public.enter_contest(bigint, jsonb), public.check_in(), public.finish_howto(),
  public.admin_create_game(jsonb), public.admin_update_game(bigint, jsonb), public.admin_preview(bigint, jsonb),
  public.admin_settle(bigint, jsonb), public.admin_refund(bigint),
  public.admin_gift(text, integer), public.admin_reset_pin(text, text),
  public.admin_get_invite(), public.admin_set_invite(text),
  public.request_beans(), public.admin_dismiss_request(text),
  public.admin_lock_game(bigint), public.leave_contest(bigint)
to authenticated;

commit;
