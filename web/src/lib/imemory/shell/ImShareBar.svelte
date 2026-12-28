<script lang="ts">
  import ImCircleButton from '#lib/imemory/components/ImCircleButton.svelte';
  import ImIcon from '#lib/imemory/components/ImIcon.svelte';
  import ImLogo from '#lib/imemory/components/ImLogo.svelte';
  import { mediaQueryManager } from '#lib/stores/media-query-manager.svelte.ts';
  import { Theme, ThemePreference, themeManager } from '@immich/ui';
  import type { Snippet } from 'svelte';
  import { t } from 'svelte-i18n';

  interface Props {
    children?: Snippet;
  }

  let { children }: Props = $props();

  const isDark = $derived(themeManager.value === Theme.Dark);
  const toggleTheme = () => themeManager.setPreference(isDark ? ThemePreference.Light : ThemePreference.Dark);
</script>

<!--
  共享页的页头。访客没有账号，用不到光圈菜单，所以这里只放字标和当前链接允许的动作。
  字标和按钮各自垫一小块纸，照片滚到下面时也看得清；整条不铺底、不接收点击，免得挡住照片。
-->
<header class="im-share-bar">
  <a href="/" class="im-share-home" data-sveltekit-preload-data="hover">
    <ImLogo size={mediaQueryManager.maxMd ? 'sm' : 'md'} />
  </a>
  <div class="flex flex-wrap items-center justify-end gap-1 md:gap-2">
    {@render children?.()}
    <ImCircleButton label={$t('theme')} size={40} onclick={toggleTheme}>
      <ImIcon glyph={isDark ? 'sun' : 'moon'} size={17} />
    </ImCircleButton>
  </div>
</header>

<style>
  .im-share-bar {
    position: fixed;
    inset: 0 0 auto;
    z-index: 10;
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: 8px;
    padding: 14px 12px;
    pointer-events: none;
  }

  .im-share-bar > * {
    pointer-events: auto;
  }

  .im-share-home {
    display: inline-flex;
    align-items: center;
    flex: none;
    height: 40px;
    padding: 0 12px;
    border-radius: 999px;
    background: color-mix(in srgb, var(--im-surface) 88%, transparent);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 80%, transparent);
    box-shadow: 0 2px 8px rgb(74 59 38 / 0.05);
    backdrop-filter: blur(10px);
  }

  @media (min-width: 768px) {
    .im-share-bar {
      padding: 20px 40px;
    }

    .im-share-home {
      padding: 0 16px;
    }
  }
</style>
