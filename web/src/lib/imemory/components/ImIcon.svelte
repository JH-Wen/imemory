<script lang="ts">
  import { imGlyphs, type ImGlyph } from '#lib/imemory/design/glyphs.ts';

  interface Props {
    glyph: ImGlyph;
    size?: number;
    strokeWidth?: number;
    label?: string | undefined;
    class?: string;
  }

  let { glyph, size = 22, strokeWidth = 1.7, label = undefined, class: className = '' }: Props = $props();
</script>

<svg
  viewBox="0 0 24 24"
  width={size}
  height={size}
  fill="none"
  stroke="currentColor"
  stroke-width={strokeWidth}
  stroke-linecap="round"
  stroke-linejoin="round"
  class={className}
  role={label ? 'img' : undefined}
  aria-label={label}
  aria-hidden={label ? undefined : 'true'}
>
  <!-- eslint-disable-next-line svelte/no-at-html-tags -->
  {@html imGlyphs[glyph]}
</svg>
