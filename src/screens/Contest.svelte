<script>
  import { untrack } from 'svelte';
  import Tower from '../Tower.svelte';
  import Bean from '../Bean.svelte';
  import { ordinal } from '../place.js';
  import Rules from '../Rules.svelte';
  import { db, ok, when, locked } from '../lib.js';
  let { game, contest, data, now, go, act } = $props();

  // start from what is already saved, then keep the player's taps
  let picks = $state(untrack(() => Object.fromEntries(contest.questions.map((q) => [q.id, data.picks[q.id]]))));
  let busy = $state(false);
  let rules = $state(false);

  const entry = $derived(contest.entry);
  const shut = $derived(locked(game, now) || contest.status !== 'open');
  const left = $derived(contest.questions.filter((q) => picks[q.id] === undefined).length);
  const changed = $derived(contest.questions.some((q) => picks[q.id] !== data.picks[q.id]));
  const right = $derived(contest.questions.filter((q) => data.picks[q.id] === q.correct).length);

  const cta = $derived(
    left ? `${left} pick${left > 1 ? 's' : ''} to go`
    : !entry ? `Submit guess with ${contest.fee} beans`
    : changed ? 'Save changes' : 'Picks saved');

  async function remove() {
    if (!confirm(`Remove your guess? ${contest.fee} beans come back to you.`)) return;
    busy = true;
    if (await act(() => ok(db.rpc('leave_contest', { p_contest: contest.id })), `Guess removed. ${contest.fee} beans are back`)) picks = {};
    busy = false;
  }

  async function submit() {
    busy = true;
    const first = !entry;
    await act(() => ok(db.rpc('enter_contest', { p_contest: contest.id, p_picks: $state.snapshot(picks) })),
      first ? "You're in" : 'Picks updated');
    busy = false;
  }
</script>

<main class="screen">
  <div class="between">
    <button class="round" aria-label="Back" onclick={() => go('game/' + game.id)}>←</button>
    <strong>{data.me.beans.toLocaleString('en-IN')} beans</strong>
  </div>

  {#if contest.status === 'settled'}
    <p class="muted" style="text-align: center">{game.title} · {contest.title}</p>
    {#if entry}
      {#if entry.payout > 0}<Tower size={220} />{/if}
      <div style="text-align: center">
        {#if entry.place}
          <p class="badge">{ordinal(entry.place)} place</p>
          {#if entry.tied > 1}
            <p class="muted" style="margin-bottom: 8px">Shared with {entry.tied - 1} other player{entry.tied > 2 ? 's' : ''}</p>
          {/if}
        {/if}
        <p style="font-size: 20px; font-weight: 300">{entry.payout > 0 ? (entry.place > 1 ? 'You made the top three' : 'You reached the top') : 'Not this climb'}</p>
        <div class="win total">{#if entry.payout > 0}<Bean size={52} />+{entry.payout}{:else}{right}/{contest.questions.length}{/if}</div>
        <p class="muted">{entry.payout > 0 ? `your share of the ${contest.prize} bean prize` : 'right'}</p>
        {#if contest.questions.length > 1}
          <p class="muted">{entry.payout > 0 ? `${right} of ${contest.questions.length} right` : entry.place ? 'The top three places win' : ''}</p>
        {/if}
      </div>
    {:else}
      <h1>The answers</h1>
    {/if}
    <button class="link" onclick={() => (rules = true)}>How winnings work</button>
    {#each contest.questions as q (q.id)}
      {@const mine = data.picks[q.id]}
      {@const hit = entry && mine === q.correct}
      <div class="card" class:hit>
        <div style="font-size: 14px">{q.prompt}</div>
        <div style="font-size: 18px; font-weight: 600">{entry ? q.options[mine] : q.options[q.correct]}</div>
        {#if entry}<div style="font-size: 14px; font-weight: 600">{hit ? '✓ Right' : `It was ${q.options[q.correct]}`}</div>{/if}
      </div>
    {/each}
    <button class="primary" style="margin-top: auto" onclick={() => go('')}>Next game</button>
  {:else}
    <div>
      <h1>{contest.title}</h1>
      <p class="muted">{game.title} · {shut ? 'locked' : `locks ${when(game.locks_at)}`}</p>
    </div>
    <div class="between" style="font-size: 14px"><span>{contest.fee} beans to join</span><button class="prize win" onclick={() => (rules = true)} aria-label="{contest.prize} beans to win. How winnings work">{contest.prize} beans to win
        <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="10"></circle><path d="M12 11v6M12 7.5v.01"></path></svg></button></div>
    <div class="questions">
    {#each contest.questions as q (q.id)}
      <fieldset>
        <legend>{q.prompt}</legend>
        <div class="options">
          {#each q.options as option, i}
            <button class="chip" aria-pressed={picks[q.id] === i} disabled={shut} onclick={() => (picks[q.id] = i)}>{option}</button>
          {/each}
        </div>
      </fieldset>
    {/each}
    </div>
    <div style="display: flex; flex-direction: column; gap: 10px">
      {#if shut}
        <p class="muted" style="text-align: center">{entry ? 'Your picks are locked in. Results come after it ends.' : 'This contest has closed.'}</p>
      {:else}
        <button class="primary" disabled={busy || left > 0 || (entry && !changed)} onclick={submit}>{cta}</button>
        {#if entry}<button class="link" style="color: var(--muted)" disabled={busy} onclick={remove}>Remove my guess</button>{/if}
        <p class="muted" style="text-align: center; font-size: 13px">Only you can see your picks</p>
      {/if}
    </div>
  {/if}
</main>

{#if rules}<Rules {contest} close={() => (rules = false)} />{/if}

<style>
  fieldset { border: 0; margin: 0; padding: 0; min-width: 0; }
  legend { padding: 0 0 14px; font-size: 18px; font-weight: 500; line-height: 1.35; }
  .questions { display: flex; flex-direction: column; gap: 40px; margin: 14px 0 28px; }
  /* two to a row; a lone last option takes the whole row */
  .options { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 14px 10px; }
  .options .chip { overflow-wrap: anywhere; }
  .options .chip:last-child:nth-child(odd) { grid-column: 1 / -1; }
  .card { gap: 6px; }
  .prize { display: inline-flex; align-items: center; gap: 6px; min-height: 44px; margin: -12px 0; padding: 0; background: none; font-size: 14px; }
  .total { display: flex; justify-content: center; align-items: center; gap: 6px; font-size: 80px; font-weight: 300; line-height: 1.1; }
  .badge { display: inline-block; margin-bottom: 8px; padding: 4px 14px; border-radius: 20px; background: var(--win); color: var(--ink); font-weight: 600; }
  .hit { background: var(--correct); color: var(--ink); }
</style>
