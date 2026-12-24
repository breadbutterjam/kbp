<script>
  import { db, ok, when, soon, locked, done, indiaDay } from '../lib.js';
  let { data, now, go, act } = $props();

  const me = $derived(data.me);
  const collected = $derived(now && me.last_checkin === indiaDay());
  const alive = $derived(now && (collected || me.last_checkin === indiaDay(-1)));
  // days lit in the current 7-day run
  const lit = $derived(!alive ? 0 : collected ? ((me.streak - 1) % 7) + 1 : me.streak % 7);
  const amount = $derived(lit === 6 && !collected ? 250 : 50);

  const open = $derived(data.games.filter((g) => !done(g) && !locked(g, now)));
  const playing = $derived(data.games.filter((g) => !done(g) && locked(g, now)));
  const settled = $derived(data.games.filter(done).reverse().slice(0, 10));
  const colours = ['--teal', '--coral', '--gold'];

  function outcome(g) {
    const mine = g.contests.filter((c) => c.entry);
    if (!mine.length) return 'you sat this one out';
    const refunded = mine.filter((c) => c.status === 'refunded').reduce((s, c) => s + c.entry.payout, 0);
    const won = mine.filter((c) => c.status === 'settled').reduce((s, c) => s + c.entry.payout, 0);
    if (won) return `you won ${won} beans`;
    return refunded ? `${refunded} beans refunded` : 'no win this time';
  }
</script>

{#snippet tile(g, sub, badge)}
  <button class="card game" onclick={() => go('game/' + g.id)}>
    <span class="swatch" style="background: var({colours[g.id % 3]})"></span>
    <span style="display: flex; flex-direction: column; gap: 4px; min-width: 0">
      <span style="font-size: 18px; font-weight: 500; overflow-wrap: anywhere">{g.title}</span>
      <span class="muted" style="font-size: 13px">{sub}</span>
    </span>
    {#if badge}
      <span class="badge">
        <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" aria-hidden="true"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 018 0v3"/></svg>{badge}
      </span>
    {/if}
  </button>
{/snippet}

<main class="screen">
  <div class="between">
    <span class="muted">Hello, {me.nickname}</span>
    <strong>{me.beans.toLocaleString('en-IN')} beans</strong>
  </div>

  <section class="card">
    <div class="between" style="font-size: 15px"><strong>Daily check-in</strong><span class="win">Day 7 bonus: +200</span></div>
    <div class="row" style="gap: 6px">
      {#each [1, 2, 3, 4, 5, 6, 7] as d}<div class="day" class:on={d <= lit}>{d}</div>{/each}
    </div>
    <button class="primary" style="min-height: 48px" disabled={collected} onclick={() => act(() => ok(db.rpc('check_in')), (n) => `+${n} beans`)}>
      {collected ? 'Collected. Back tomorrow' : `Collect ${amount} beans`}
    </button>
  </section>

  <h2>Open games</h2>
  {#each open as g (g.id)}
    {@render tile(g, `Locks ${when(g.locks_at)} · ${g.contests.length} contest${g.contests.length > 1 ? 's' : ''}`, soon(g.locks_at, now))}
  {:else}<p class="muted">Nothing open right now.</p>{/each}

  {#if playing.length}
    <h2>In play</h2>
    {#each playing as g (g.id)}{@render tile(g, 'Locked · waiting for results')}{/each}
  {/if}
  {#if settled.length}
    <h2>Settled</h2>
    {#each settled as g (g.id)}{@render tile(g, outcome(g))}{/each}
  {/if}

  <div style="margin-top: auto; display: flex; justify-content: center; flex-wrap: wrap; gap: 16px">
    <button class="link" onclick={() => go('howto')}>How to play</button>
    {#if me.is_admin}<button class="link" onclick={() => go('admin')}>Admin</button>{/if}
    <button class="link" onclick={() => db.auth.signOut()}>Sign out</button>
  </div>
</main>

<style>
  .game { position: relative; flex-direction: row; align-items: center; text-align: left; padding: 16px; width: 100%; }
  .swatch { width: 44px; height: 44px; border-radius: var(--radius-s); flex-shrink: 0; }
  .badge { position: absolute; top: 10px; right: 14px; display: flex; gap: 4px; align-items: center; font-size: 13px; font-weight: 600; color: var(--win); }
  .day { flex: 1; height: 36px; border-radius: 10px; background: var(--control); display: grid; place-items: center; font-size: 13px; font-weight: 600; }
  .day.on { background: var(--selected); color: var(--ink); }
</style>
