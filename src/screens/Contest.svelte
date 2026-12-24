<script>
  import { untrack } from 'svelte';
  import Tower from '../Tower.svelte';
  import { db, ok, when, locked } from '../lib.js';
  let { game, contest, data, now, go, act } = $props();

  // start from what is already saved, then keep the player's taps
  let picks = $state(untrack(() => Object.fromEntries(contest.questions.map((q) => [q.id, data.picks[q.id]]))));
  let busy = $state(false);

  const entry = $derived(contest.entry);
  const shut = $derived(locked(game, now) || contest.status !== 'open');
  const left = $derived(contest.questions.filter((q) => picks[q.id] === undefined).length);
  const changed = $derived(contest.questions.some((q) => picks[q.id] !== data.picks[q.id]));
  const right = $derived(contest.questions.filter((q) => data.picks[q.id] === q.correct).length);

  const cta = $derived(
    left ? `${left} pick${left > 1 ? 's' : ''} to go`
    : !entry ? `Join for ${contest.fee} beans`
    : changed ? 'Save changes' : 'Picks saved');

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
        <p style="font-size: 20px; font-weight: 300">{entry.payout > 0 ? 'You reached the top' : 'Not this climb'}</p>
        <div class="win" style="font-size: 80px; font-weight: 300; line-height: 1.1">{entry.payout > 0 ? '+' + entry.payout : `${right}/${contest.questions.length}`}</div>
        <p class="muted">{entry.payout > 0 ? `your share of the ${contest.prize} bean prize` : 'right'}</p>
      </div>
    {:else}
      <h1>The answers</h1>
    {/if}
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
    <div class="between" style="font-size: 14px"><span>{contest.fee} beans to join</span><span class="win">{contest.prize} beans to win</span></div>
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
    <div style="margin-top: auto; display: flex; flex-direction: column; gap: 10px">
      {#if shut}
        <p class="muted" style="text-align: center">{entry ? 'Your picks are locked in. Results come after it ends.' : 'This contest has closed.'}</p>
      {:else}
        <button class="primary" disabled={busy || left > 0 || (entry && !changed)} onclick={submit}>{cta}</button>
        <p class="muted" style="text-align: center; font-size: 13px">Only you can see your picks</p>
      {/if}
    </div>
  {/if}
</main>

<style>
  fieldset { border: 0; margin: 0; padding: 0; min-width: 0; }
  legend { padding: 0 0 14px; font-size: 18px; font-weight: 500; line-height: 1.35; }
  .questions { display: flex; flex-direction: column; gap: 40px; margin: 14px 0 28px; }
  /* two to a row; a lone last option takes the whole row */
  .options { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 14px 10px; }
  .options .chip { overflow-wrap: anywhere; }
  .options .chip:last-child:nth-child(odd) { grid-column: 1 / -1; }
  .card { gap: 6px; }
  .hit { background: var(--correct); color: var(--ink); }
</style>
