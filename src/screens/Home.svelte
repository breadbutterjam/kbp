<script>
  import { db, ok, when, soon, locked, done, indiaDay } from '../lib.js';
  import { cubicInOut } from 'svelte/easing';
  import { untrack } from 'svelte';
  import Art from '../Art.svelte';
  import Bean from '../Bean.svelte';
  let { data, now, go, act } = $props();

  const me = $derived(data.me);
  const collected = $derived(now && me.last_checkin === indiaDay());
  const alive = $derived(now && (collected || me.last_checkin === indiaDay(-1)));
  // days lit in the current 7-day run
  const lit = $derived(!alive ? 0 : collected ? ((me.streak - 1) % 7) + 1 : me.streak % 7);
  const amount = $derived(lit === 6 && !collected ? 250 : 50);

  // The check-in panel shows itself until it is collected or closed for the day.
  // After that it lives inside the bean count.
  const seen = () => { try { return localStorage.getItem('kbp-checkin-closed') === indiaDay(); } catch { return false; } };
  let panel = $state(untrack(() => data.me.last_checkin !== indiaDay() && !seen()));
  let pill, pulse = $state(false), busy = $state(false);

  function close() {
    panel = false;
    try { localStorage.setItem('kbp-checkin-closed', indiaDay()); } catch {}
  }
  async function collect() {
    busy = true;
    if (await act(() => ok(db.rpc('check_in')), (n) => `+${n} beans`)) setTimeout(close, 900);
    busy = false;
  }
  // grows out of the bean count, and shrinks back into it
  function intoCount(node) {
    const a = node.getBoundingClientRect(), b = pill.getBoundingClientRect();
    const dx = b.left + b.width / 2 - (a.left + a.width / 2);
    const dy = b.top + b.height / 2 - (a.top + a.height / 2);
    return {
      duration: matchMedia('(prefers-reduced-motion: reduce)').matches ? 0 : 520,
      easing: cubicInOut,
      css: (t, u) => `transform: translate(${dx * u}px, ${dy * u}px) scale(${1 - 0.94 * u}); opacity: ${Math.min(1, t * 1.6)}; margin-bottom: ${-(a.height + 16) * u}px;`
    };
  }

  const open = $derived(data.games.filter((g) => !done(g) && !locked(g, now)));
  const playing = $derived(data.games.filter((g) => !done(g) && locked(g, now)));
  // only games this player joined, so the list stays theirs
  const settled = $derived(data.games.filter((g) => done(g) && g.contests.some((c) => c.entry)).reverse().slice(0, 10));
  const upTo = (g) => g.contests.filter((c) => c.status === 'open').reduce((s, c) => s + c.prize, 0);
  const wonIn = (g) => g.contests.filter((c) => c.entry && c.status === 'settled').reduce((s, c) => s + c.entry.payout, 0);

  function outcome(g) {
    const mine = g.contests.filter((c) => c.entry);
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
          <Bean />
          <strong class="win">{beans.toLocaleString('en-IN')}</strong>
        </span>
      </span>
    {/if}
  </button>
{/snippet}

<main class="screen">
  <div class="between">
    <span class="muted">Hello, {me.nickname}</span>
    <button class="count" class:pulse bind:this={pill} aria-expanded={panel} onanimationend={() => (pulse = false)}
      aria-label="{me.beans.toLocaleString('en-IN')} beans. Daily check-in{collected ? '' : ', ready to collect'}"
      onclick={() => (panel ? close() : (panel = true))}>
      <Bean />{me.beans.toLocaleString('en-IN')}
      {#if !collected}<span class="dot"></span>{/if}
    </button>
  </div>

  {#if panel}
    <section class="card checkin" transition:intoCount onoutroend={() => (pulse = true)}>
      <div class="between">
        <strong>Daily check-in</strong>
        <button class="close" aria-label="Close daily check-in" onclick={close}>
          <svg width="20" height="20" viewBox="0 0 24 24" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18" /></svg>
        </button>
      </div>
      <div class="row" style="gap: 6px">
        {#each [1, 2, 3, 4, 5, 6, 7] as d}<div class="day" class:on={d <= lit}>{d}</div>{/each}
      </div>
      <p class="win" style="font-size: 13px">Day 7 bonus: +200</p>
      <button class="primary" style="min-height: 48px" disabled={collected || busy} onclick={collect}>
        {collected ? 'Collected. Back tomorrow' : `Collect ${amount} beans`}
      </button>
      {#if me.asked_at}
        <p class="muted" style="text-align: center">Your request for more beans is with the admin.</p>
      {:else if !me.is_admin}
        <button class="link" onclick={() => act(() => ok(db.rpc('request_beans')), 'Request sent to the admin')}>Ask for more beans</button>
      {/if}
    </section>
  {/if}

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
    {#if me.is_admin}<button class="link" onclick={() => go('admin')}>Admin{#if data.asks}<span class="dot inline" aria-label="{data.asks} bean requests"></span>{/if}</button>{/if}
    <button class="link" onclick={() => db.auth.signOut()}>Sign out</button>
  </div>
</main>

<style>
  .game { flex-direction: row; align-items: center; text-align: left; padding: 14px 16px; width: 100%; }
  .text { display: flex; flex-direction: column; gap: 4px; flex: 1; min-width: 0; }
  .prize { display: flex; flex-direction: column; align-items: flex-start; gap: 4px; flex-shrink: 0; }
  .day { flex: 1; height: 36px; border-radius: 10px; background: var(--control); display: grid; place-items: center; font-size: 13px; font-weight: 600; }
  .count { position: relative; display: inline-flex; align-items: center; gap: 6px; min-height: 44px; padding: 0 16px 0 12px; border-radius: 22px; background: var(--control); font-weight: 600; }
  .dot { position: absolute; top: 1px; right: 1px; width: 12px; height: 12px; border-radius: 6px; background: var(--coral-light); border: 2px solid var(--bg); }
  .dot.inline { position: static; display: inline-block; margin-left: 4px; vertical-align: top; }
  .checkin { position: relative; z-index: 1; }
  .close { width: 44px; height: 44px; margin: -12px -12px -12px 0; display: grid; place-items: center; background: none; color: var(--muted); }
  .pulse { animation: pulse .6s ease-out; }
  @keyframes pulse { 40% { transform: scale(1.14); box-shadow: 0 0 0 6px rgba(181,220,209,.35); } }
  @media (prefers-reduced-motion: reduce) { .pulse { animation: none; } }
  .day.on { background: var(--selected); color: var(--ink); }
</style>
