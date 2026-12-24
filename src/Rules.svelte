<script>
  // "How winnings work" sheet for one contest. Icons and illustrations can slot in later.
  let { contest, close } = $props();
  const several = $derived(contest.questions.length > 1);
  const places = $derived([['1st', 60], ['2nd', 30], ['3rd', 10]].map(([name, pct]) => [name, pct, Math.floor((contest.prize * pct) / 100)]));
</script>

<div class="scrim" role="presentation" onclick={(e) => { if (e.target === e.currentTarget) close(); }}>
  <div class="sheet" role="dialog" aria-modal="true" aria-label="How winnings work">
    <h2 style="margin: 0; font-size: 26px">How winnings work</h2>
    {#if several}
      <p>Players are placed by how many answers they get right. The top three places share the {contest.prize} bean prize.</p>
      <div class="places">
        {#each places as [name, pct, beans]}
          <div class="place"><strong>{name}</strong><span>{pct}%</span><span class="beans">{beans} beans</span></div>
        {/each}
      </div>
      <p><strong>Same score?</strong> You share the places you cover, split equally. Two tied for 1st get 45% each.</p>
      <p><strong>Fewer than three placed?</strong> Their shares grow so the whole prize is paid.</p>
      <p><strong>Nothing right?</strong> No place and no beans.</p>
    {:else}
      <p>Everyone who gets it right splits the {contest.prize} bean prize equally.</p>
      <p>If nobody gets it right, no prize is paid.</p>
    {/if}
    <p>Any leftover bean from rounding stays with the house.</p>
    <button class="primary" onclick={close}>Got it</button>
  </div>
</div>

<style>
  .places { display: flex; flex-direction: column; gap: 6px; }
  .place { display: grid; grid-template-columns: 56px 56px 1fr; padding: 10px 14px; border-radius: var(--radius-s); background: rgba(46,42,79,.08); }
  .beans { text-align: right; font-weight: 600; }
</style>
