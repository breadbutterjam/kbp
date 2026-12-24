<script>
  import { db, ok, when, locked } from '../lib.js';
  let { data, now, go, act, say } = $props();

  let answers = $state({});
  let preview = $state({});
  let players = $state([]);
  let giving = $state(''), amount = $state(100);
  const loadPlayers = () => ok(db.from('players').select('nickname, beans, asked_at').order('nickname'))
    .then((rows) => (players = rows.sort((a, b) => !!b.asked_at - !!a.asked_at))).catch((e) => say(e.message));
  loadPlayers();
  let pinNick = $state(''), pin = $state('');
  let invite = $state('');

  ok(db.rpc('admin_get_invite')).then((c) => (invite = c)).catch((e) => say(e.message));

  const games = $derived(data.games.filter((g) => g.contests.some((c) => c.status === 'open')));
  const pending = $derived(data.games.flatMap((g) => g.contests.filter((c) => c.status === 'open').map((c) => ({ g, c }))));
  const chosen = (c) => Object.fromEntries(c.questions.map((q) => [q.id, answers[q.id]]));
  const complete = (c) => c.questions.every((q) => answers[q.id] !== undefined);

  async function review(c) {
    try { preview[c.id] = await ok(db.rpc('admin_preview', { p_contest: c.id, p_answers: chosen(c) })); }
    catch (e) { say(e.message); }
  }
  const settle = (c) => act(() => ok(db.rpc('admin_settle', { p_contest: c.id, p_answers: chosen(c) })), 'Settled');
  function refund(c) {
    if (confirm(`Refund everyone in "${c.title}"? This can't be undone.`)) act(() => ok(db.rpc('admin_refund', { p_contest: c.id })), 'Refunded');
  }
  function lockNow(g) {
    if (confirm(`Lock "${g.title}" now? Players can't join or change picks after this, and it can't be undone.`))
      act(() => ok(db.rpc('admin_lock_game', { p_game: g.id })), 'Locked. You can settle it below');
  }
  async function gift(e) {
    e.preventDefault();
    if (await act(() => ok(db.rpc('admin_gift', { p_nickname: giving, p_amount: amount })), 'Gift sent')) { giving = ''; await loadPlayers(); }
  }
  async function dismiss(nickname) {
    if (await act(() => ok(db.rpc('admin_dismiss_request', { p_nickname: nickname })), 'Request dismissed')) await loadPlayers();
  }
  async function reset(e) {
    e.preventDefault();
    if (await act(() => ok(db.rpc('admin_reset_pin', { p_nickname: pinNick, p_pin: pin })), 'PIN reset')) { pinNick = ''; pin = ''; }
  }
  function saveInvite(e) {
    e.preventDefault();
    act(() => ok(db.rpc('admin_set_invite', { p_code: invite })), 'Invite code saved');
  }
</script>

<main class="screen">
  <button class="round" aria-label="Back" onclick={() => go('')}>←</button>
  <div class="between"><h1>Admin</h1><button class="primary" style="width: auto; min-height: 44px; padding: 0 20px; font-size: 15px" onclick={() => go('new')}>New game</button></div>

  <h2>Games</h2>
  {#each games as g (g.id)}
    <div class="card between" style="flex-direction: row">
      <div style="min-width: 0"><div style="font-weight: 500">{g.title}</div><p class="muted">{locked(g, now) ? 'Locked' : `Locks ${when(g.locks_at)}`}</p></div>
      <span class="row">
        {#if !locked(g, now)}<button class="soft" onclick={() => lockNow(g)}>Lock now</button>{/if}
        <button class="soft" onclick={() => go('edit/' + g.id)}>Edit</button>
      </span>
    </div>
  {:else}<p class="muted">No games yet.</p>{/each}

  <h2>To settle</h2>
  {#each pending as { g, c } (c.id)}
    <section class="card">
      <div>
        <div style="font-size: 18px; font-weight: 500">{g.title}: {c.title}</div>
        <p class="muted">Prize {c.prize} · {c.players} joined · {locked(g, now) ? 'locked' : `locks ${when(g.locks_at)}`}</p>
      </div>
      {#if locked(g, now)}
        {#each c.questions as q (q.id)}
          <div>
            <p style="margin-bottom: 8px">{q.prompt}</p>
            <div class="chips">
              {#each q.options as option, i}
                <button class="chip" class:correct={answers[q.id] === i} aria-pressed={answers[q.id] === i}
                  onclick={() => { answers[q.id] = i; preview[c.id] = null; }}>{answers[q.id] === i ? '✓ ' : ''}{option}</button>
              {/each}
            </div>
          </div>
        {/each}
        {#if preview[c.id]}
          {#each preview[c.id] as row}
            <div class="between"><span>{row.nickname}</span><span class="muted">{row.place ? `#${row.place} · ` : ''}{row.score} right</span><strong>{row.payout} beans</strong></div>
          {:else}<p class="muted">Nobody joined.</p>{/each}
          {#if preview[c.id].every((r) => !r.payout)}<p class="win">Nobody got one right: no prize is paid.</p>{/if}
          <button class="primary" style="min-height: 48px" onclick={() => settle(c)}>Confirm and pay out</button>
        {:else}
          <button class="primary" style="min-height: 48px" disabled={!complete(c)} onclick={() => review(c)}>Review payout</button>
        {/if}
      {/if}
      <button class="link" style="color: var(--muted)" onclick={() => refund(c)}>Abandoned: refund everyone</button>
    </section>
  {:else}<p class="muted">Nothing waiting.</p>{/each}

  <h2>Players · {players.length}</h2>
  <div class="card">
    {#each players as p (p.nickname)}
      <div>
        <div class="between">
          <span style="min-width: 0; overflow-wrap: anywhere">{p.nickname}{#if p.asked_at}<span class="win" style="display: block; font-size: 13px">Asked for beans</span>{/if}</span>
          <span class="row" style="gap: 12px">
            <strong>{p.beans.toLocaleString('en-IN')}</strong>
            <button class="soft" style="min-height: 44px" aria-expanded={giving === p.nickname}
              onclick={() => (giving = giving === p.nickname ? '' : p.nickname)}>Give</button>
          </span>
        </div>
        {#if giving === p.nickname}
          <form class="row" style="margin-top: 8px" onsubmit={gift}>
            <input type="number" min="1" bind:value={amount} required aria-label="Beans to give {p.nickname}">
            <button class="soft">Send</button>
          </form>
        {/if}
        {#if p.asked_at}<button class="link" style="color: var(--muted)" onclick={() => dismiss(p.nickname)}>Dismiss request</button>{/if}
      </div>
    {/each}
  </div>

  <form class="card" onsubmit={reset}>
    <strong>Reset a PIN</strong>
    <label class="field">Nickname<input bind:value={pinNick} required autocapitalize="none"></label>
    <label class="field">New 6-digit PIN<input bind:value={pin} required inputmode="numeric" pattern={'[0-9]{6}'} maxlength="6"></label>
    <button class="soft">Reset PIN</button>
  </form>
  <form class="card" onsubmit={saveInvite}>
    <strong>Invite code</strong>
    <label class="field">Friends need this to join<input bind:value={invite} required minlength="4" autocapitalize="characters"></label>
    <button class="soft">Save code</button>
  </form>
</main>
