<script>
  // Sign-in illustration: bean people on a floating disc. They blink, glance about and bob gently.
  import art from './lookout.svg?raw';
  let { size = 342 } = $props();
</script>

<div class="lookout" style="width: {size}px; max-width: 100%">{@html art}</div>

<style>
  .lookout :global(svg) { display: block; height: auto; overflow: visible; }
  .lookout :global(.float){animation:kbp-float 7s ease-in-out infinite}
  .lookout :global(.look){animation:kbp-look var(--t) ease-in-out var(--d) infinite}
  .lookout :global(.blink){transform-box:fill-box;transform-origin:center;animation:kbp-blink var(--b) linear var(--d) infinite}
  @keyframes -global-kbp-float{0%,100%{transform:translateY(0)}50%{transform:translateY(-5px)}}
  @keyframes -global-kbp-look{0%,30%{transform:translateX(0)}38%,55%{transform:translateX(var(--a))}63%,80%{transform:translateX(var(--z))}88%,100%{transform:translateX(0)}}
  @keyframes -global-kbp-blink{0%,93%,100%{transform:scaleY(1)}96%{transform:scaleY(.1)}}
  @media (prefers-reduced-motion:reduce){ .lookout :global(.float), .lookout :global(.look), .lookout :global(.blink) {animation:none}}
</style>
