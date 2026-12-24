<script>
  import { ART } from './art.js';
  let { name, size = 52 } = $props();
</script>

{#if ART[name]}
  <svg width={size} height={size} viewBox="0 0 52 52" aria-hidden="true" style="flex-shrink: 0">
    <rect width="52" height="52" rx="15" fill={ART[name][1]} />
    {@html ART[name][2]}
  </svg>
{/if}
