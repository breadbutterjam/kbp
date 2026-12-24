<script>
  import { db, ok, when, soon, locked, done, indiaDay } from '../lib.js';
  import Art from '../Art.svelte';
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
  const upTo = (g) => g.contests.filter((c) => c.status === 'open').reduce((s, c) => s + c.prize, 0);
  const wonIn = (g) => g.contests.filter((c) => c.entry && c.status === 'settled').reduce((s, c) => s + c.entry.payout, 0);

  function outcome(g) {
    const mine = g.contests.filter((c) => c.entry);
    if (!mine.length) return 'You sat this one out';
    if (wonIn(g)) return 'Settled';
    const refunded = mine.filter((c) => c.status === 'refunded').reduce((s, c) => s + c.entry.payout, 0);
    return refunded ? `${refunded} beans refunded` : 'No win this time';
  }
</script>

{#snippet tile(g, sub, label, beans, timer)}
  <button class="card game" onclick={() => go('game/' + g.id)}>
    <Art name={g.art} />
    <span class="text">
      <span style="font-size: 18px; font-weight: 500; overflow-wrap: anywhere">{g.title}</span>
      <span class="muted" style="font-size: 13px">{sub}{#if timer}<strong class="win"> · {timer}</strong>{/if}</span>
    </span>
    {#if beans}
      <span class="prize">
        <span class="muted" style="font-size: 11px; padding-left: 2px">{label}</span>
        <span style="display: flex; align-items: center; gap: 2px">
          <svg width="22" height="22" viewBox="0 0 24 24" aria-hidden="true"><g transform="rotate(35 12 12)"><ellipse cx="12" cy="12" rx="7.5" ry="10.5" style="fill: var(--gold)" /><path d="M12 2c-5 6 5 13 0 20" style="stroke: var(--bg)" stroke-width="2" fill="none" /></g></svg>
          <strong class="win">{beans.toLocaleString('en-IN')}</strong>
        </span>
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
    {@render tile(g, `Locks ${when(g.locks_at)}`, 'win up to', upTo(g), soon(g.locks_at, now))}
  {:else}<p class="muted">Nothing open right now.</p>{/each}

  {#if playing.length}
    <h2>In play</h2>
    {#each playing as g (g.id)}{@render tile(g, 'Locked · waiting for results')}{/each}
  {/if}
  {#if settled.length}
    <h2>Settled</h2>
    {#each settled as g (g.id)}{@render tile(g, outcome(g), 'you won', wonIn(g))}{/each}
  {/if}

  <div style="margin-top: auto; display: flex; justify-content: center; flex-wrap: wrap; gap: 16px">
    <button class="link" onclick={() => go('howto')}>How to play</button>
    {#if me.is_admin}<button class="link" onclick={() => go('admin')}>Admin</button>{/if}
    <button class="link" onclick={() => db.auth.signOut()}>Sign out</button>
  </div>
</main>

<style>
  .game { flex-direction: row; align-items: center; text-align: left; padding: 14px 16px; width: 100%; }
  .text { display: flex; flex-direction: column; gap: 4px; flex: 1; min-width: 0; }
  .prize { display: flex; flex-direction: column; align-items: flex-start; gap: 4px; flex-shrink: 0; }
  .day { flex: 1; height: 36px; border-radius: 10px; background: var(--control); display: grid; place-items: center; font-size: 13px; font-weight: 600; }
  .day.on { background: var(--selected); color: var(--ink); }
</style>
