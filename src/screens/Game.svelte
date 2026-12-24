<script>
  import { when, locked } from '../lib.js';
  import { ordinal } from '../place.js';
  import Bean from '../Bean.svelte';
  let { game, data, now, go } = $props();
  let about = $state(false);
  const isLocked = $derived(locked(game, now));

  function label(c) {
    if (c.status === 'settled') return c.entry ? 'See my result' : 'See the answers';
    if (c.status === 'refunded') return c.entry ? 'Cancelled · refunded' : 'Cancelled';
    if (c.entry) return 'Joined · view my picks';
    return isLocked ? 'Locked' : 'View contest';
  }
</script>

<main class="screen">
  <div class="between">
    <button class="round" aria-label="Back" onclick={() => go('')}>←</button>
    <button class="info" aria-label="About this game" onclick={() => (about = true)}>
      <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="10"></circle><path d="M12 11v6M12 7.5v.01"></path></svg>
    </button>
  </div>
  <div>
    <h1>{game.title}</h1>
    <p class="muted">{isLocked ? 'Locked' : `Everything locks ${when(game.locks_at)}`}</p>
  </div>
  {#each game.contests as c (c.id)}
    {@const settled = c.status === 'settled'}
    <section class="card">
      <div class="between" style="align-items: flex-start">
        <div style="min-width: 0">
          <div style="font-size: 20px; font-weight: 500; overflow-wrap: anywhere">
            {c.title}{#if settled && c.entry?.place}<span class="win place">{ordinal(c.entry.place)}</span>{/if}
          </div>
          <p class="muted" style="font-size: 13px">
            {#if settled && c.entry}
              {c.fee} beans to join · {c.entry.score} of {c.questions.length} correct guess{c.questions.length > 1 ? 'es' : ''}
            {:else}
              {c.questions.length} question{c.questions.length > 1 ? 's' : ''} · {c.fee} beans to join
            {/if}
          </p>
        </div>
        {#if !settled}
          <div style="text-align: right"><div class="win" style="font-size: 26px; font-weight: 300">{c.prize}</div><div class="muted" style="font-size: 13px">beans to win</div></div>
        {:else if c.entry?.payout > 0}
          <div class="won">
            <span class="muted" style="font-size: 11px; padding-left: 2px">you won</span>
            <span style="display: flex; align-items: center; gap: 2px"><Bean /><strong class="win">{c.entry.payout.toLocaleString('en-IN')}</strong></span>
          </div>
        {/if}
      </div>
      <button class="primary" style="min-height: 48px; font-size: 15px; {c.entry ? 'background: var(--selected)' : ''}"
        disabled={c.status === 'refunded' || (isLocked && !c.entry && c.status === 'open')}
        onclick={() => go('contest/' + c.id)}>{label(c)}</button>
    </section>
  {/each}
</main>

{#if about}
  <div class="scrim" role="presentation" onclick={(e) => { if (e.target === e.currentTarget) about = false; }}>
    <div class="sheet" role="dialog" aria-modal="true" aria-label="About {game.title}">
      <h2 style="margin: 0; font-size: 26px">About this game</h2>
      {#if game.info}<p style="white-space: pre-line">{game.info}</p>{/if}
      <p>All contests lock {when(game.locks_at)}. Results are settled after it ends.</p>
      <button class="primary" onclick={() => (about = false)}>Got it</button>
    </div>
  </div>
{/if}

<style>
  .place { margin-left: 10px; font-size: 16px; font-weight: 600; white-space: nowrap; }
  .won { display: flex; flex-direction: column; align-items: flex-start; gap: 4px; flex-shrink: 0; }
  .info { width: 44px; height: 44px; display: grid; place-items: center; background: none; color: var(--muted); border-radius: 22px; }
</style>
