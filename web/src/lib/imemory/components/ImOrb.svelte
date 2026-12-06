<script lang="ts">
  import ImIcon from './ImIcon.svelte';

  interface Props {
    onclick: () => void;
    hint?: string;
    hasNotice?: boolean;
    hidden?: boolean;
  }

  let { onclick, hint = 'iMemory', hasNotice = false, hidden = false }: Props = $props();
</script>

<button
  type="button"
  class="im-orb im-press group fixed right-5 bottom-5 z-40 md:right-8 md:bottom-8"
  class:im-orb-hidden={hidden}
  aria-label={hint}
  title={hint}
  inert={hidden}
  tabindex={hidden ? -1 : 0}
  {onclick}
>
  <span class="im-orb-halo" aria-hidden="true"></span>
  <span class="im-orb-face">
    <ImIcon glyph="aperture" size={26} strokeWidth={1.5} />
  </span>
  {#if hasNotice}
    <span class="im-orb-dot" aria-hidden="true"></span>
  {/if}
  <span class="im-orb-label">{hint}</span>
</button>

<style>
  .im-orb {
    display: grid;
    place-items: center;
    width: 58px;
    height: 58px;
    border-radius: 999px;
    border: none;
    background: transparent;
    color: var(--im-on-sage);
    transition:
      transform 160ms cubic-bezier(0.34, 1.42, 0.58, 1),
      opacity 280ms ease;
  }

  .im-orb:active {
    transform: scale(0.92);
  }

  .im-orb-hidden {
    opacity: 0;
    transform: translateY(18px) scale(0.92);
    pointer-events: none;
  }

  .im-orb-halo {
    position: absolute;
    inset: -12px;
    border-radius: 999px;
    background: radial-gradient(circle, color-mix(in srgb, var(--im-sage) 26%, transparent) 0%, transparent 68%);
    animation: im-orb-breath 4.2s ease-in-out infinite;
    pointer-events: none;
  }

  .im-orb-face {
    position: relative;
    display: grid;
    place-items: center;
    width: 58px;
    height: 58px;
    border-radius: 999px;
    background: linear-gradient(135deg, var(--im-sage) 0%, var(--im-sage-deep) 100%);
    box-shadow:
      inset 0 0 0 0.6px rgb(255 253 248 / 0.35),
      0 12px 26px -8px rgb(61 84 71 / 0.45);
  }

  .im-orb-dot {
    position: absolute;
    top: 9px;
    right: 9px;
    width: 7px;
    height: 7px;
    border-radius: 999px;
    background: var(--im-gold);
    box-shadow: 0 0 0 2px color-mix(in srgb, var(--im-canvas) 70%, transparent);
    animation: im-orb-dot 4.2s ease-in-out infinite;
  }

  .im-orb-label {
    position: absolute;
    right: calc(100% + 10px);
    padding: 5px 10px;
    border-radius: 999px;
    background: color-mix(in srgb, var(--im-surface) 92%, transparent);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 80%, transparent);
    color: var(--im-ink-soft);
    font-size: 11.5px;
    letter-spacing: 0.3px;
    white-space: nowrap;
    opacity: 0;
    transform: translateX(4px);
    transition:
      opacity 160ms ease,
      transform 160ms ease;
    pointer-events: none;
    backdrop-filter: blur(8px);
  }

  .im-orb:hover .im-orb-label,
  .im-orb:focus-visible .im-orb-label {
    opacity: 1;
    transform: none;
  }

  @keyframes im-orb-breath {
    0%,
    100% {
      opacity: 0.55;
      transform: scale(0.92);
    }
    50% {
      opacity: 0.95;
      transform: scale(1.08);
    }
  }

  @keyframes im-orb-dot {
    0%,
    100% {
      opacity: 0.55;
    }
    50% {
      opacity: 1;
    }
  }

  @media (prefers-reduced-motion: reduce) {
    .im-orb-halo,
    .im-orb-dot {
      animation: none;
    }
    .im-orb {
      transition: none;
    }
  }
</style>
