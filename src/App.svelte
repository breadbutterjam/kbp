<script>
  import { db, ok, loadAll } from './lib.js';
  import SignIn from './screens/SignIn.svelte';
  import HowTo from './screens/HowTo.svelte';
  import Home from './screens/Home.svelte';
  import Game from './screens/Game.svelte';
  import Contest from './screens/Contest.svelte';
  import Admin from './screens/Admin.svelte';
  import GameForm from './screens/GameForm.svelte';

  let session = $state(undefined);
  let data = $state(null);
  let error = $state('');
  let message = $state('');
  let route = $state(location.hash.slice(2));
  let now = $state(Date.now());

  const userId = $derived(session?.user.id);
  const go = (to) => { location.hash = '/' + to; };
  const say = (text) => { message = text; setTimeout(() => { if (message === text) message = ''; }, 3500); };

  async function refresh() {
    if (!userId) return;
    try { data = await loadAll(userId); now = Date.now(); error = ''; }
    catch (e) { error = e.message; }
  }

  // Runs an action, shows its error if it fails, then reloads.
  async function act(fn, success) {
    try { const result = await fn(); await refresh(); if (success) say(typeof success === 'function' ? success(result) : success); return true; }
    catch (e) { say(e.message); await refresh(); return false; }
  }

  db.auth.getSession().then(({ data: d }) => { session = d.session; });
  db.auth.onAuthStateChange((_, s) => { session = s; if (!s) data = null; });

  $effect(() => { if (userId) refresh(); });
  $effect(() => {
    const onHash = () => { route = location.hash.slice(2); window.scrollTo(0, 0); refresh(); };
    const onShow = () => { if (!document.hidden) { now = Date.now(); refresh(); } };
    const tick = setInterval(() => { now = Date.now(); }, 30000);
    addEventListener('hashchange', onHash);
    document.addEventListener('visibilitychange', onShow);
    return () => { clearInterval(tick); removeEventListener('hashchange', onHash); document.removeEventListener('visibilitychange', onShow); };
  });

  const page = $derived(route.split('/')[0]);
  const id = $derived(Number(route.split('/')[1]));
  const game = $derived(data?.games.find((g) => page === 'game' ? g.id === id : g.contests.some((c) => c.id === id)));
  const contest = $derived(page === 'contest' ? game?.contests.find((c) => c.id === id) : null);
</script>

{#if session === undefined || (session && !data && !error)}
  <main class="screen" aria-busy="true"></main>
{:else if !session}
  <SignIn />
{:else if !data}
  <main class="screen">
    <h1>Can't reach KBP</h1>
    <p class="muted">{error}</p>
    <button class="primary" onclick={refresh}>Try again</button>
    <button class="link" onclick={() => db.auth.signOut()}>Sign out</button>
  </main>
{:else if !data.me.seen_howto || page === 'howto'}
  <HowTo done={async () => { if (await act(() => ok(db.rpc('finish_howto')))) go(''); }} />
{:else if page === 'admin' && data.me.is_admin}
  <Admin {data} {now} {go} {act} {say} />
{:else if page === 'new' && data.me.is_admin}
  <GameForm {now} {go} {act} {say} />
{:else if page === 'edit' && data.me.is_admin && data.games.some((g) => g.id === id)}
  {#key id}<GameForm game={data.games.find((g) => g.id === id)} {now} {go} {act} {say} />{/key}
{:else if page === 'game' && game}
  {#key id}<Game {game} {data} {now} {go} />{/key}
{:else if contest}
  {#key id}<Contest {game} {contest} {data} {now} {go} {act} />{/key}
{:else}
  <Home {data} {now} {go} {act} />
{/if}

{#if message}<div class="toast" role="status">{message}</div>{/if}
