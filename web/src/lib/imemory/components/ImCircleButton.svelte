<script lang="ts">
  import type { Snippet } from 'svelte';

  interface Props {
    label: string;
    size?: number;
    variant?: 'paper' | 'ghost' | 'ink';
    href?: string | undefined;
    onclick?: ((event: MouseEvent) => void) | undefined;
    type?: 'button' | 'submit';
    class?: string;
    children?: Snippet;
  }

  let {
    label,
    size = 42,
    variant = 'paper',
    href = undefined,
    onclick = undefined,
    type = 'button',
    class: className = '',
    children,
  }: Props = $props();

  const style = $derived(`width:${size}px;height:${size}px;`);
</script>

{#if href}
  <a
    {href}
    aria-label={label}
    title={label}
    class="im-circle-button im-press {className}"
    data-variant={variant}
    {style}
  >
    {@render children?.()}
  </a>
{:else}
  <button
    {type}
    {onclick}
    aria-label={label}
    title={label}
    class="im-circle-button im-press {className}"
    data-variant={variant}
    {style}
  >
    {@render children?.()}
  </button>
{/if}

<style>
  .im-circle-button {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    flex: none;
    border-radius: 999px;
    transition:
      background-color 160ms cubic-bezier(0.34, 1.42, 0.58, 1),
      color 160ms cubic-bezier(0.34, 1.42, 0.58, 1),
      transform 160ms cubic-bezier(0.34, 1.42, 0.58, 1);
    color: var(--im-ink-soft);
  }

  [data-variant='paper'] {
    background: color-mix(in srgb, var(--im-surface) 88%, transparent);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 80%, transparent);
    box-shadow: 0 2px 8px rgb(74 59 38 / 0.05);
    backdrop-filter: blur(10px);
  }

  [data-variant='ghost'] {
    background: transparent;
    border: 0.8px solid transparent;
  }

  [data-variant='ink'] {
    background: color-mix(in srgb, var(--im-ink) 82%, transparent);
    border: 0.8px solid transparent;
    color: var(--im-canvas);
    backdrop-filter: blur(12px);
  }

  [data-variant='paper']:hover {
    background: var(--im-surface);
    color: var(--im-ink);
  }

  [data-variant='ghost']:hover {
    background: color-mix(in srgb, var(--im-surface) 70%, transparent);
    color: var(--im-ink);
  }

  .im-circle-button:active {
    transform: scale(0.94);
  }

  @media (prefers-reduced-motion: reduce) {
    .im-circle-button,
    .im-circle-button:active {
      transition: none;
      transform: none;
    }
  }
</style>
