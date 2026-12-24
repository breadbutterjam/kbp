<script>
  import { untrack } from 'svelte';
  import { db, ok, locked } from '../lib.js';
  import Art from '../Art.svelte';
  import { ART } from '../art.js';
  let { game = null, now, go, act, say } = $props();

  const question = () => ({ prompt: '', options: ['', ''] });
  const contest = () => ({ title: '', fee: 100, prize: 500, players: 0, questions: [question()] });
  // datetime-local wants the phone's own time, without a zone
  const local = (iso) => { const d = new Date(iso); return new Date(d - d.getTimezoneOffset() * 60000).toISOString().slice(0, 16); };

  const start = untrack(() => game);
  let title = $state(start?.title ?? ''), info = $state(start?.info ?? ''), locks = $state(start ? local(start.locks_at) : '');
  let contests = $state(start
    ? start.contests.filter((c) => c.status === 'open').map((c) => ({
        id: c.id, title: c.title, fee: c.fee, prize: c.prize, players: c.players,
        questions: c.questions.map((q) => ({ prompt: q.prompt, options: [...q.options] })) }))
    : [contest()]);
  let art = $state(start?.art ?? '');
  let busy = $state(false);

  const shut = $derived(!!game && locked(game, now));
  const settled = $derived(!!game && game.contests.some((c) => c.status === 'settled'));
  const moved = $derived(!game || locks !== local(game.locks_at));
  // after lock, contests can only be edited again if the lock time is moved forward
  const frozen = $derived(shut && !moved);

  function remove(ci) {
    const c = contests[ci];
    if (c.players && !confirm(`${c.players} joined "${c.title}". Removing it refunds them when you save. Continue?`)) return;
    contests.splice(ci, 1);
  }

  async function save(e) {
    e.preventDefault();
    if (moved && new Date(locks) <= new Date()) return say('Lock time must be in the future');
    busy = true;
    const g = { title, info, art, locks_at: moved ? new Date(locks).toISOString() : game.locks_at };
    if (!frozen) g.contests = $state.snapshot(contests).map(({ players, ...c }) => c);
    const call = game ? () => db.rpc('admin_update_game', { p_game: game.id, g }) : () => db.rpc('admin_create_game', { g });
    if (await act(() => ok(call()), game ? 'Game updated' : 'Game published')) go('admin');
    busy = false;
  }
</script>

<form class="screen" onsubmit={save}>
  <button type="button" class="round" aria-label="Back" onclick={() => go('admin')}>←</button>
  <h1>{game ? 'Edit game' : 'New game'}</h1>
  <label class="field">Game name<input bind:value={title} required></label>
  <fieldset>
    <legend class="muted">Artwork</legend>
    <div class="arts">
      <button type="button" class="art" aria-pressed={art === ''} onclick={() => (art = '')}><span class="none"></span>None</button>
      {#each Object.entries(ART) as [key, [label]]}
        <button type="button" class="art" aria-pressed={art === key} onclick={() => (art = key)}><Art name={key} />{label}</button>
      {/each}
    </div>
  </fieldset>
  <label class="field">Locks at<input type="datetime-local" bind:value={locks} required disabled={settled}></label>
  <label class="field">About this game (shown under "i")<textarea bind:value={info}></textarea></label>

  {#if frozen}<p class="muted">This game has locked. You can still change its name and description{settled ? '' : ', or move the lock time later to reopen it'}.</p>{/if}

  {#each frozen ? [] : contests as c, ci (c)}
    <section class="card">
      <div class="between"><strong>Contest {ci + 1}</strong>
        {#if contests.length > 1}<button type="button" class="link" onclick={() => remove(ci)}>Remove</button>{/if}</div>
      <label class="field">Contest name<input bind:value={c.title} required></label>
      <label class="field">Beans to join<input type="number" min="0" step="1" bind:value={c.fee} required disabled={c.players > 0}></label>
      <label class="field">Prize, shared by the top finishers<input type="number" min="0" step="1" bind:value={c.prize} required></label>
      {#if c.players > 0}<p class="muted">{c.players} joined, so the questions and fee are fixed. To change them, remove this contest and add a new one.</p>{/if}
      <fieldset disabled={c.players > 0}>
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
      </fieldset>
    </section>
  {/each}
  {#if !frozen}<button type="button" class="link" onclick={() => contests.push(contest())}>+ Add contest</button>{/if}
  <button class="primary" disabled={busy}>{game ? 'Save changes' : 'Publish game'}</button>
</form>

<style>
  fieldset { border: 0; margin: 0; padding: 0; min-width: 0; display: flex; flex-direction: column; gap: 14px; }
  legend { padding: 0 0 8px; }
  .arts { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 8px; }
  .art { display: flex; flex-direction: column; align-items: center; gap: 6px; padding: 8px 2px; border-radius: var(--radius-s); background: none; font-size: 13px; }
  .art[aria-pressed="true"] { background: var(--selected); color: var(--ink); font-weight: 600; }
  .none { width: 52px; height: 52px; border-radius: 15px; border: 2px dashed var(--muted); }
  input:disabled, fieldset:disabled { opacity: .55; }
</style>
