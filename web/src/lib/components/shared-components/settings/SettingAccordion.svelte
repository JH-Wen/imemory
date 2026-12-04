<script lang="ts">
  import ImIcon from '#lib/imemory/components/ImIcon.svelte';
  import type { ImGlyph } from '#lib/imemory/design/glyphs.ts';
  import { accordionManager } from '#lib/managers/accordion-manager.svelte.ts';
  import { Icon } from '@immich/ui';
  import {
    mdiAccountGroupOutline,
    mdiAccountMultipleOutline,
    mdiAccountOutline,
    mdiApi,
    mdiBackupRestore,
    mdiBellOutline,
    mdiChartBoxOutline,
    mdiCogOutline,
    mdiDevices,
    mdiDownload,
    mdiFeatureSearchOutline,
    mdiFormTextboxPassword,
    mdiIpNetworkOutline,
    mdiKeyOutline,
    mdiLockSmart,
    mdiServerOutline,
    mdiShareVariantOutline,
    mdiShieldKeyOutline,
    mdiTagOutline,
    mdiThemeLightDark,
    mdiTune,
    mdiTwoFactorAuthentication,
  } from '@mdi/js';
  import { onDestroy, type Snippet } from 'svelte';
  import { slide } from 'svelte/transition';

  interface Props {
    title: string;
    subtitle?: string;
    key: string;
    isOpen?: boolean;
    autoScrollTo?: boolean;
    icon?: string;
    glyph?: ImGlyph | undefined;
    subtitleSnippet?: Snippet;
    children?: Snippet;
  }

  let {
    title,
    subtitle = '',
    key,
    isOpen = $bindable(false),
    autoScrollTo = false,
    icon = '',
    glyph = undefined,
    subtitleSnippet,
    children,
  }: Props = $props();

  // 上游的各个设置分区用 Material 图标区分；这里映射到同一枚 iMemory 字形，
  // 未知图标仍保留上游 Icon 作为兜底。
  const glyphsByIcon: Record<string, ImGlyph> = {
    [mdiCogOutline]: 'settings',
    [mdiAccountOutline]: 'faces',
    [mdiAccountMultipleOutline]: 'users',
    [mdiAccountGroupOutline]: 'users',
    [mdiChartBoxOutline]: 'pulse',
    [mdiApi]: 'key',
    [mdiKeyOutline]: 'key',
    [mdiDevices]: 'layers',
    [mdiDownload]: 'download',
    [mdiFeatureSearchOutline]: 'sparkle',
    [mdiBellOutline]: 'bell',
    [mdiShareVariantOutline]: 'share',
    [mdiLockSmart]: 'lock',
    [mdiFormTextboxPassword]: 'key',
    [mdiShieldKeyOutline]: 'shield',
    [mdiTwoFactorAuthentication]: 'shield',
    [mdiServerOutline]: 'server',
    [mdiBackupRestore]: 'archive',
    [mdiIpNetworkOutline]: 'globe',
    [mdiTagOutline]: 'tag',
    [mdiThemeLightDark]: 'moon',
    [mdiTune]: 'settings',
  };

  const resolvedGlyph = $derived<ImGlyph | undefined>(glyph ?? glyphsByIcon[icon]);

  let accordionElement: HTMLDivElement | undefined = $state();

  $effect(() => {
    isOpen = accordionManager.isOpen(key);
  });

  const toggleOpen = () => {
    if (isOpen) {
      accordionManager.close(key);
    } else {
      accordionManager.open(key);

      if (autoScrollTo) {
        setTimeout(() => {
          accordionElement?.scrollIntoView({
            behavior: 'smooth',
            block: 'start',
          });
        }, 200);
      }
    }
  };

  onDestroy(() => {
    accordionManager.close(key);
  });
</script>

<div class="im-settings-card" class:im-settings-open={isOpen} bind:this={accordionElement}>
  <button
    type="button"
    aria-expanded={isOpen}
    onclick={toggleOpen}
    class="flex w-full items-center justify-between gap-4 px-4 py-3.5 text-start"
  >
    <div class="flex min-w-0 items-center gap-3">
      {#if resolvedGlyph}
        <span class="im-settings-icon"><ImIcon glyph={resolvedGlyph} size={20} /></span>
      {:else if icon}
        <span class="im-settings-icon"><Icon {icon} size="20" aria-hidden /></span>
      {/if}
      <div class="min-w-0">
        <h2 class="im-serif text-[16px] leading-tight text-(--im-ink)">
          {title}
        </h2>
        {#if subtitleSnippet}{@render subtitleSnippet()}{:else}
          <p class="mt-0.5 text-[11.5px] text-(--im-ink-faint)">{subtitle}</p>
        {/if}
      </div>
    </div>

    <span class="im-settings-chevron" class:im-settings-chevron-open={isOpen}>
      <ImIcon glyph="chevronDown" size={16} />
    </span>
  </button>

  {#if isOpen}
    <ul transition:slide={{ duration: 180 }} class="im-settings-body">
      {@render children?.()}
    </ul>
  {/if}
</div>

<style>
  .im-settings-card {
    margin-top: 10px;
    border-radius: 20px;
    background: color-mix(in srgb, var(--im-surface) 80%, transparent);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 72%, transparent);
    box-shadow: 0 8px 24px -20px var(--im-shadow);
    transition:
      background-color 160ms ease,
      border-color 160ms ease;
  }

  .im-settings-open {
    background: var(--im-surface);
    border-color: color-mix(in srgb, var(--im-sage) 38%, var(--im-line));
  }

  .im-settings-icon {
    display: grid;
    place-items: center;
    width: 38px;
    height: 38px;
    flex: none;
    border-radius: 12px;
    background: var(--im-sage-wash);
    color: var(--im-sage-deep);
  }

  .im-settings-chevron {
    display: grid;
    place-items: center;
    width: 30px;
    height: 30px;
    flex: none;
    border-radius: 999px;
    color: var(--im-ink-faint);
    transition: transform 180ms cubic-bezier(0.18, 0.82, 0.22, 1);
  }

  .im-settings-chevron-open {
    transform: rotate(180deg);
  }

  .im-settings-body {
    margin-inline-start: 12px;
    margin-inline-end: 12px;
    margin-bottom: 12px;
    padding: 4px 8px 8px;
    border-top: 0.8px solid color-mix(in srgb, var(--im-line) 65%, transparent);
  }

  @media (prefers-reduced-motion: reduce) {
    .im-settings-chevron {
      transition: none;
    }
  }
</style>
