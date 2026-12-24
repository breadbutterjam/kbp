<script>
  let { size = 252 } = $props();
  const block = (x, y, h, top, left, right) => [
    { d: `M${x} ${y}l30 15v${h}l-30-15z`, f: left },
    { d: `M${x + 60} ${y}l-30 15v${h}l30-15z`, f: right },
    { d: `M${x + 30} ${y - 15}l30 15-30 15-30-15z`, f: top }
  ];
  const faces = [
    ...block(20, 118, 42, 'var(--gold-light)', 'var(--gold)', 'var(--gold-dark)'),
    ...block(110, 98, 62, 'var(--coral-light)', 'var(--coral)', 'var(--coral-dark)'),
    ...block(65, 50, 120, 'var(--selected)', 'var(--teal)', 'var(--teal-dark)')
  ];
</script>

<svg width={size} height={size * 190 / 180} viewBox="0 0 180 190" aria-hidden="true" style="max-width: 100%; align-self: center">
  {#each faces as p}<path d={p.d} style="fill: {p.f}" />{/each}
  <path class="bob" d="M95 4l16 26-16 8-16-8z" style="fill: var(--win)" />
</svg>
