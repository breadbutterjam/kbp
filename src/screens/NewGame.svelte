<script>
  import { db, ok } from '../lib.js';
  let { go, act, say } = $props();

  const question = () => ({ prompt: '', options: ['', ''] });
  const contest = () => ({ title: '', fee: 100, questions: [question()] });
  let title = $state(''), info = $state(''), locks = $state('');
  let contests = $state([contest()]);
  let busy = $state(false);

  async function publish(e) {
    e.preventDefault();
    if (new Date(locks) <= new Date()) return say('Lock time must be in the future');
    busy = true;
    const g = { title, info, locks_at: new Date(locks).toISOString(), contests: $state.snapshot(contests) };
    if (await act(() => ok(db.rpc('admin_create_game', { g })), 'Game published')) go('admin');
    busy = false;
  }
</script>

<form class="screen" onsubmit={publish}>
  <button type="button" class="round" aria-label="Back" onclick={() => go('admin')}>←</button>
  <h1>New game</h1>
  <label class="field">Game name<input bind:value={title} required></label>
  <label class="field">Locks at<input type="datetime-local" bind:value={locks} required></label>
  <label class="field">About this game (shown under "i")<textarea bind:value={info}></textarea></label>

  {#each contests as c, ci}
    <section class="card">
      <div class="between"><strong>Contest {ci + 1}</strong>
        {#if contests.length > 1}<button type="button" class="link" onclick={() => contests.splice(ci, 1)}>Remove</button>{/if}</div>
      <label class="field">Contest name<input bind:value={c.title} required></label>
      <label class="field">Beans to join<input type="number" min="0" step="1" bind:value={c.fee} required></label>
      {#each c.questions as q, qi}
        <label class="field">Question {qi + 1}<input bind:value={q.prompt} required></label>
        {#each q.options as _, oi}
          <div class="row">
            <input aria-label="Question {qi + 1}, option {oi + 1}" placeholder="Option {oi + 1}" bind:value={q.options[oi]} required>
            {#if q.options.length > 2}<button type="button" class="round" aria-label="Remove option {oi + 1}" onclick={() => q.options.splice(oi, 1)}>×</button>{/if}
          </div>
        {/each}
        <div class="between">
          <button type="button" class="link" onclick={() => q.options.push('')}>+ Option</button>
          {#if c.questions.length > 1}<button type="button" class="link" onclick={() => c.questions.splice(qi, 1)}>Remove question</button>{/if}
        </div>
      {/each}
      <button type="button" class="soft" onclick={() => c.questions.push(question())}>+ Add question</button>
    </section>
  {/each}
  <button type="button" class="link" onclick={() => contests.push(contest())}>+ Add contest</button>
  <button class="primary" disabled={busy}>Publish game</button>
</form>
