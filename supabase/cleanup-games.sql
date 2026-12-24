-- Removing old or test games. Run one step at a time in the Supabase SQL Editor.
-- Deleting is permanent: the game, its contests, questions and picks go.
-- Players keep their beans.

-- STEP 1: see what there is.
select g.id, g.title, g.locks_at,
       count(*) filter (where c.status = 'open') as open_contests
from public.games g
left join public.contests c on c.game_id = g.id
group by g.id
order by g.id;

-- STEP 2: put the ids to remove in the list, take off the two dashes, and run these lines.
-- Games with a contest still open are skipped, so nobody loses an entry fee.
--
-- delete from public.games g
-- where g.id in (1, 2, 3)
--   and not exists (select 1 from public.contests c where c.game_id = g.id and c.status = 'open')
-- returning g.id, g.title;
