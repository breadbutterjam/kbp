<script>
  import Lookout from '../Lookout.svelte';
  import { db, emailFor } from '../lib.js';

  let joining = $state(false);
  let nick = $state(''), pin = $state(''), invite = $state('');
  let error = $state(''), busy = $state(false);

  async function submit(e) {
    e.preventDefault();
    error = '';
    if (!/^[a-zA-Z0-9_]{3,20}$/.test(nick.trim())) return (error = 'Nickname: 3 to 20 letters, numbers or _');
    if (!/^\d{6}$/.test(pin)) return (error = 'PIN: exactly 6 digits');
    busy = true;
    const creds = { email: emailFor(nick), password: pin };
    const { error: err } = joining
      ? await db.auth.signUp({ ...creds, options: { data: { invite: invite.trim() } } })
      : await db.auth.signInWithPassword(creds);
    busy = false;
    if (!err) { location.hash = '/'; return; }
    if (/already registered/i.test(err.message)) error = 'That nickname is taken';
    else if (/database error/i.test(err.message)) error = 'Check your invite code';
    else if (/invalid login/i.test(err.message)) error = "Nickname or PIN doesn't match";
    else error = err.message;
  }
</script>

<main class="screen">
  <div style="margin-top: 8px; display: flex; justify-content: center"><Lookout size={joining ? 230 : 342} /></div>
  <div style="text-align: center">
    <h1 style="font-size: 56px; letter-spacing: 4px">KBP</h1>
    <p class="muted" style="font-size: 16px">Call it before it happens.</p>
  </div>
  <form onsubmit={submit} style="margin-top: auto; display: flex; flex-direction: column; gap: 14px">
    <label class="field">Nickname<input bind:value={nick} autocomplete="username" autocapitalize="none" spellcheck="false" placeholder="Your nickname"></label>
    <label class="field">PIN<input bind:value={pin} type="password" inputmode="numeric" maxlength="6" autocomplete={joining ? 'new-password' : 'current-password'} placeholder="6 digits"></label>
    {#if joining}<label class="field">Invite code<input bind:value={invite} autocapitalize="characters" autocomplete="off" placeholder="From whoever invited you"></label>{/if}
    {#if error}<p role="alert" class="win">{error}</p>{/if}
    <button class="primary" disabled={busy}>{joining ? 'Start climbing' : 'Sign in'}</button>
    <button type="button" class="link" onclick={() => { joining = !joining; error = ''; }}>{joining ? 'I already have a nickname' : 'New here? Join with an invite'}</button>
    {#if !joining}<p class="muted" style="text-align: center; font-size: 13px">Forgot your PIN? Ask the admin.</p>{/if}
  </form>
</main>
