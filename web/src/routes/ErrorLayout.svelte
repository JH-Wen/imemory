<script lang="ts">
  import ImCircleButton from '#lib/imemory/components/ImCircleButton.svelte';
  import ImIcon from '#lib/imemory/components/ImIcon.svelte';
  import ImLogo from '#lib/imemory/components/ImLogo.svelte';
  import ImWash from '#lib/imemory/components/ImWash.svelte';
  import { copyToClipboard } from '#lib/utils.ts';
  import { t } from 'svelte-i18n';

  interface Props {
    error?: { message: string; code?: string | number; stack?: string } | undefined | null;
  }

  let { error = undefined }: Props = $props();

  const handleCopy = async () => {
    if (!error) {
      return;
    }

    await copyToClipboard(`${error.message} - ${error.code}\n${error.stack}`);
  };
</script>

<ImWash accent="terracotta" />

<div class="flex min-h-dvh w-full flex-col text-(--im-ink)">
  <header class="flex items-center justify-between px-5 pt-5 md:px-10 md:pt-7">
    <a href="/home" data-sveltekit-preload-data="hover"><ImLogo size="md" /></a>
    <a href="/more" class="text-[12px] text-(--im-ink-faint) hover:text-(--im-ink)">{$t('imemory_nav_more')}</a>
  </header>

  <div class="flex flex-1 place-content-center place-items-center px-5 py-10">
    <div class="im-paper w-full max-w-xl px-7 py-8 md:px-9">
      <div class="flex items-start justify-between gap-6">
        <div>
          <p class="im-eyebrow">IMEMORY · ERROR</p>
          <h1 class="im-serif mt-2 text-[28px] leading-tight tracking-[-0.3px]">{$t('error_title')}</h1>
        </div>
        <ImCircleButton label={$t('copy_error')} onclick={handleCopy} variant="ghost">
          <ImIcon glyph="share" size={17} />
        </ImCircleButton>
      </div>

      <div class="mt-5 rounded-[16px] bg-(--im-terracotta-wash) px-4 py-3">
        <p class="text-[13px] leading-relaxed text-(--im-terracotta-deep)">
          {error?.message}
          {#if error?.code}
            <span class="opacity-70">· HTTP {error.code}</span>
          {/if}
        </p>
      </div>

      {#if error?.stack}
        <details class="mt-4">
          <summary class="cursor-pointer text-[11.5px] text-(--im-ink-faint)">{$t('stacktrace')}</summary>
          <pre
            class="mt-2 max-h-64 overflow-auto rounded-[14px] bg-(--im-canvas-deep) p-3 text-[11px] leading-relaxed text-(--im-ink-soft)">{error.stack}</pre>
        </details>
      {/if}

      <div class="mt-7 flex flex-wrap gap-2">
        <a href="/home" class="im-error-action im-press">
          <ImIcon glyph="chevronLeft" size={15} />
          {$t('imemory_home_title')}
        </a>
        <a
          href="https://github.com/immich-app/immich/releases"
          class="im-error-action im-press"
          target="_blank"
          rel="noreferrer"
        >
          <ImIcon glyph="refresh" size={15} />
          {$t('read_changelog')}
        </a>
        <a
          href="https://docs.immich.app/guides/docker-help"
          class="im-error-action im-press"
          target="_blank"
          rel="noreferrer"
        >
          <ImIcon glyph="layers" size={15} />
          {$t('check_logs')}
        </a>
      </div>
    </div>
  </div>
</div>

<style>
  .im-error-action {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    height: 38px;
    padding: 0 14px;
    border-radius: 999px;
    background: color-mix(in srgb, var(--im-surface) 75%, transparent);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 75%, transparent);
    color: var(--im-ink-soft);
    font-size: 12px;
    text-decoration: none;
    transition: background-color 160ms ease;
  }

  .im-error-action:hover {
    background: var(--im-surface);
    color: var(--im-ink);
  }
</style>
