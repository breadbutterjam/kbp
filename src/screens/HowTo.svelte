<script>
  let { done } = $props();
  const terms = [
    ['--teal', 'Game', 'A match or an event.'],
    ['--coral', 'Contest', 'A set of questions inside a game. Pay beans to join.'],
    ['--gold', 'Lock', 'Change your picks as often as you like until this time.'],
    ['--selected', 'Prize', 'Set for each contest. With several questions, the top three share it 60/30/10. Get nothing right and you win nothing.'],
    ['--win', 'Beans', 'Play points only. Check in daily for more.']
  ];
</script>

<main class="screen">
  <div style="display: flex; justify-content: flex-end"><button class="link" onclick={done}>Skip</button></div>
  <h1>How to play</h1>
  {#each terms as [colour, name, text]}
    <div class="card" style="flex-direction: row; gap: 16px; padding: 16px">
      <div style="width: 36px; height: 36px; border-radius: 12px; flex-shrink: 0; background: var({colour})"></div>
      <div><div style="font-size: 18px; font-weight: 500">{name}</div><p class="muted">{text}</p></div>
    </div>
  {/each}
  <button class="primary" style="margin-top: auto" onclick={done}>Got it, let's go</button>
</main>
