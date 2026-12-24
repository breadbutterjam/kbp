<script>
  import { db, ok, when, locked } from '../lib.js';
  let { data, now, go, act, say } = $props();

  let answers = $state({});
  let preview = $state({});
  let nick = $state(''), amount = $state(100);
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
  async function gift(e) {
    e.preventDefault();
    if (await act(() => ok(db.rpc('admin_gift', { p_nickname: nick, p_amount: amount })), 'Gift sent')) nick = '';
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
      <button class="soft" onclick={() => go('edit/' + g.id)}>Edit</button>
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
            <div class="between"><span>{row.nickname}</span><span class="muted">{row.score} right</span><strong>{row.payout} beans</strong></div>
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

  <form class="card" onsubmit={gift}>
    <strong>Gift beans</strong>
    <label class="field">Nickname<input bind:value={nick} required autocapitalize="none"></label>
    <label class="field">Beans<input type="number" min="1" bind:value={amount} required></label>
    <button class="soft">Send gift</button>
  </form>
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
