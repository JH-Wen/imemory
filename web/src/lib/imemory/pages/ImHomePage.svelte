<script lang="ts">
  import ImCircleButton from '#lib/imemory/components/ImCircleButton.svelte';
  import ImIcon from '#lib/imemory/components/ImIcon.svelte';
  import ImLogo from '#lib/imemory/components/ImLogo.svelte';
  import {
    loadHomeStats,
    loadRecentAssets,
    loadWeekPulse,
    type ImHomeAsset,
    type ImHomePulse,
    type ImHomeStats,
  } from '#lib/imemory/data/im-home.ts';
  import { authManager } from '#lib/managers/auth-manager.svelte.ts';
  import { memoryManager } from '#lib/managers/memory-manager.svelte.ts';
  import { createQuery } from '#lib/queries/client.ts';
  import { searchMemoriesQuery } from '#lib/queries/memory.query.ts';
  import { Route } from '#lib/route.ts';
  import { getAssetMediaUrl, memoryLaneTitle } from '#lib/utils.ts';
  import { openFileUploadDialog } from '#lib/utils/file-uploader.ts';
  import { AssetMediaSize } from '@immich/sdk';
  import { onMount } from 'svelte';
  import { locale as i18nLocale, t } from 'svelte-i18n';
  import { goto } from '$app/navigation';

  let recent = $state<ImHomeAsset[]>([]);
  let stats = $state<ImHomeStats | undefined>(undefined);
  let pulse = $state<ImHomePulse[]>([]);
  let loading = $state(true);
  let failed = $state(false);
  let tiltX = $state(0);
  let tiltY = $state(0);

  const username = $derived(authManager.user?.name || authManager.user?.email || 'iMemory');
  const initial = $derived(username.slice(0, 1).toUpperCase());

  const greeting = $derived(
    (() => {
      const hour = new Date().getHours();
      if (hour < 11) {
        return $t('imemory_greeting_morning', { values: { name: username } });
      }
      if (hour < 18) {
        return $t('imemory_greeting_afternoon', { values: { name: username } });
      }
      return $t('imemory_greeting_evening', { values: { name: username } });
    })(),
  );

  const memoriesEnabled = $derived(authManager.preferences.memories.enabled);
  const memories = createQuery(() => ({ ...searchMemoriesQuery(memoryManager.filters), enabled: memoriesEnabled }));
  const heroMemory = $derived(memoriesEnabled ? memories.data?.find((memory) => memory.assets.length > 0) : undefined);
  const heroAsset = $derived(heroMemory?.assets[0] ?? recent[0]);

  const heroPreview = $derived(
    heroMemory
      ? getAssetMediaUrl({
          id: heroMemory.assets[0].id,
          size: AssetMediaSize.Preview,
          cacheKey: heroMemory.assets[0].thumbhash,
        })
      : recent[0]?.preview,
  );

  const heroDate = $derived.by(() => {
    if (!heroAsset) {
      return '';
    }
    return new Intl.DateTimeFormat($i18nLocale || 'en-US', { dateStyle: 'long' }).format(
      new Date(heroAsset.fileCreatedAt),
    );
  });

  const heroLabel = $derived(heroMemory ? $memoryLaneTitle(heroMemory) : $t('imemory_home_latest'));
  const heroCount = $derived(heroMemory?.assets.length ?? recent.length);

  const polaroids = $derived(recent.filter((asset) => asset.id !== heroAsset?.id).slice(0, 6));

  const dayPulse = $derived.by(() =>
    pulse.map((day, index) => {
      const date = new Date(`${day.key}T12:00:00`);
      return {
        key: day.key,
        label: new Intl.DateTimeFormat($i18nLocale || 'en-US', { weekday: 'narrow' }).format(date),
        count: day.count,
        isToday: index === pulse.length - 1,
      };
    }),
  );

  // 三组请求各自结束：统计 / 七日脉冲慢或失败都不挡住最近照片，最近照片失败也不会被当成空库
  async function loadRecent() {
    loading = true;
    failed = false;
    try {
      recent = await loadRecentAssets(36);
    } catch {
      failed = true;
    } finally {
      loading = false;
    }
  }

  onMount(() => {
    void loadRecent();
    loadHomeStats()
      .then((value) => (stats = value))
      .catch(() => {});
    loadWeekPulse()
      .then((value) => (pulse = value))
      .catch(() => {});
  });

  function openHero() {
    if (heroMemory) {
      void goto(Route.viewMemory({ id: heroMemory.id, assetId: heroMemory.assets[0].id }));
      return;
    }
    if (heroAsset) {
      void goto(Route.viewAsset({ id: heroAsset.id }));
    }
  }

  function handleTilt(event: PointerEvent) {
    if (globalThis.matchMedia?.('(prefers-reduced-motion: reduce)').matches) {
      return;
    }
    const rect = (event.currentTarget as HTMLElement).getBoundingClientRect();
    const x = (event.clientX - rect.left) / rect.width - 0.5;
    const y = (event.clientY - rect.top) / rect.height - 0.5;
    tiltX = -y * 3.2;
    tiltY = x * 3.6;
  }

  function resetTilt() {
    tiltX = 0;
    tiltY = 0;
  }
</script>

<svelte:head><title>{$t('imemory_home_title')} · iMemory</title></svelte:head>

<div class="im-home h-full overflow-y-auto">
  <div class="mx-auto w-full max-w-[1480px] px-5 pt-5 pb-32 md:px-10 md:pt-8 lg:px-14">
    <header class="flex items-center justify-between gap-4">
      <div class="flex items-center gap-3">
        <ImLogo size="md" />
        <span class="im-live-dot" aria-hidden="true"></span>
      </div>
      <div class="flex items-center gap-2.5">
        <button
          type="button"
          class="im-home-upload im-press"
          title={$t('upload')}
          aria-label={$t('upload')}
          onclick={() => openFileUploadDialog()}
        >
          <ImIcon glyph="plus" size={17} />
          <span class="hidden sm:inline">{$t('upload')}</span>
        </button>
        <span class="hidden text-[12.5px] text-(--im-ink-faint) md:block"> {greeting}</span>
        <a href={Route.userSettings()} class="im-avatar im-press" title={$t('settings')} aria-label={$t('settings')}>
          {initial}
        </a>
      </div>
    </header>

    <div class="mt-7 grid grid-cols-12 gap-x-8 gap-y-10 lg:mt-10">
      <!-- 记忆之窗：整页的焦点 -->
      <section class="col-span-12 lg:col-span-7">
        <div class="relative mx-auto w-full max-w-[620px]">
          <div class="im-hero-paper im-hero-paper-a" aria-hidden="true"></div>
          <div class="im-hero-paper im-hero-paper-b" aria-hidden="true"></div>

          {#if loading}
            <div class="im-hero-frame im-shimmer" aria-label={$t('loading')}></div>
          {:else if heroPreview}
            <button
              type="button"
              class="im-hero-frame im-press group"
              style:transform={`perspective(1200px) rotateX(${tiltX}deg) rotateY(${tiltY}deg)`}
              onpointermove={handleTilt}
              onpointerleave={resetTilt}
              onclick={openHero}
              aria-label={heroLabel}
            >
              <img src={heroPreview} alt={heroDate} class="im-hero-image" />
              <span class="im-hero-shade" aria-hidden="true"></span>

              <span class="absolute top-4 right-4 flex gap-2">
                {#if heroMemory}
                  <span class="im-hero-play" aria-hidden="true"><ImIcon glyph="play" size={15} /></span>
                {/if}
                <span class="im-hero-label">{heroLabel}</span>
              </span>

              <span class="absolute inset-x-5 bottom-5 flex items-end justify-between gap-4 text-(--im-on-photo)">
                <span class="flex flex-col">
                  <span class="text-[11px] tracking-[0.4px] opacity-80">{heroDate}</span>
                  <span class="im-serif mt-0.5 text-[22px] leading-tight">{heroLabel}</span>
                </span>
                <span class="rounded-full bg-black/25 px-2.5 py-1 text-[11px] tabular-nums backdrop-blur-sm">
                  {heroCount}
                </span>
              </span>
            </button>
          {:else if failed}
            <div class="im-hero-frame im-empty-hero" role="alert">
              <img src="/imemory/illustrations/empty_memories.webp" alt="" class="im-empty-illustration" />
              <p class="im-serif mt-2 text-[24px] text-(--im-ink)">{$t('errors.something_went_wrong')}</p>
              <button type="button" class="im-pill-button mt-5" onclick={() => loadRecent()}>
                <ImIcon glyph="refresh" size={16} />
                {$t('refresh')}
              </button>
            </div>
          {:else}
            <div class="im-hero-frame im-empty-hero">
              <img src="/imemory/illustrations/empty_memories.webp" alt="" class="im-empty-illustration" />
              <p class="im-serif mt-2 text-[24px] text-(--im-ink)">{$t('imemory_home_empty_title')}</p>
              <p class="mt-1 max-w-xs text-center text-[13px] text-(--im-ink-faint)">
                {$t('imemory_home_empty_body')}
              </p>
              <button type="button" class="im-pill-button mt-5" onclick={() => openFileUploadDialog()}>
                <ImIcon glyph="plus" size={16} />
                {$t('upload')}
              </button>
            </div>
          {/if}
        </div>

        <div class="mt-6 flex items-center justify-between px-1">
          <div class="flex items-center gap-2">
            <ImCircleButton label={$t('imemory_home_all')} href={Route.photos()} size={38} variant="ghost">
              <ImIcon glyph="chevronRight" size={17} />
            </ImCircleButton>
            <a href={Route.photos()} class="text-[12.5px] text-(--im-ink-soft) hover:text-(--im-ink)">
              {$t('imemory_home_all')}
            </a>
          </div>
          <div class="flex items-center gap-1.5">
            {#each dayPulse as day (day.key)}
              <span
                class="im-day-dot"
                class:im-day-dot-active={day.count > 0}
                class:im-day-dot-today={day.isToday}
                title={`${day.label} · ${day.count}`}
              ></span>
            {/each}
          </div>
        </div>
      </section>

      <!-- 右栏：一句话、搜索、最近拾起 -->
      <aside class="col-span-12 flex flex-col lg:col-span-5">
        <div>
          <p class="im-eyebrow">IMEMORY · MOMENTS</p>
          <h1 class="im-serif mt-2 text-[30px] leading-[1.18] tracking-[-0.5px] text-(--im-ink) md:text-[38px]">
            {#if stats && stats.favorites > 0}
              {$t('imemory_home_headline_favorites', {
                values: { count: stats.favorites.toLocaleString($i18nLocale ?? 'en-US') },
              })}
            {:else}
              {$t('imemory_home_headline_empty')}
            {/if}
          </h1>
          <p class="mt-3 max-w-md text-[13.5px] leading-relaxed text-(--im-ink-faint)">
            {$t('imemory_home_subline')}
          </p>
        </div>

        <a href={Route.search()} class="im-search mt-6 flex items-center gap-3">
          <ImIcon glyph="lens" size={18} class="text-(--im-ink-faint)" />
          <span class="flex-1 text-[13.5px] text-(--im-ink-faint)">{$t('imemory_home_search')}</span>
          <kbd class="im-kbd">⌘K</kbd>
        </a>

        <div class="mt-7 flex items-end justify-between">
          <h2 class="text-[14px] font-semibold text-(--im-ink)">{$t('imemory_home_recent')}</h2>
          <a href={Route.photos()} class="text-[11.5px] text-(--im-ink-faint) hover:text-(--im-ink)">
            {$t('imemory_home_all')}
          </a>
        </div>

        {#if loading}
          <div class="mt-3 grid grid-cols-3 gap-2.5">
            {#each Array.from({ length: 6 }) as _, index (index)}
              <div class="im-polaroid im-shimmer aspect-3/4"></div>
            {/each}
          </div>
        {:else if polaroids.length > 0}
          <div class="mt-3 grid grid-cols-3 gap-2.5 sm:gap-3">
            {#each polaroids as asset, index (asset.id)}
              <a
                href={Route.viewAsset({ id: asset.id })}
                class="im-polaroid im-press"
                class:im-polaroid-left={index % 2 === 0}
                class:im-polaroid-right={index % 2 === 1}
                title={new Intl.DateTimeFormat($i18nLocale || 'en-US', { dateStyle: 'medium' }).format(
                  new Date(asset.fileCreatedAt),
                )}
              >
                <img src={asset.thumbnail} alt="" class="im-polaroid-image" />
                <span class="im-polaroid-date">
                  {new Intl.DateTimeFormat($i18nLocale || 'en-US', { month: 'short', day: 'numeric' }).format(
                    new Date(asset.fileCreatedAt),
                  )}
                </span>
              </a>
            {/each}
          </div>
        {:else}
          <div
            class="im-paper mt-3 flex flex-col items-center px-6 py-8 text-center"
            role={failed ? 'alert' : undefined}
          >
            <p class="text-[13px] text-(--im-ink-faint)">
              {failed ? $t('errors.something_went_wrong') : $t('imemory_home_empty_body')}
            </p>
            {#if failed}
              <button type="button" class="im-pill-button mt-4" onclick={() => loadRecent()}>
                <ImIcon glyph="refresh" size={16} />
                {$t('refresh')}
              </button>
            {/if}
          </div>
        {/if}

        <div class="mt-7 grid gap-2.5" class:grid-cols-2={!memoriesEnabled} class:grid-cols-3={memoriesEnabled}>
          <a href={Route.albums()} class="im-door im-press" data-tone="terracotta">
            <span class="im-door-icon"><ImIcon glyph="albums" size={19} /></span>
            <span class="im-serif mt-3 text-[15px] text-(--im-ink)">{$t('albums')}</span>
            <span class="mt-0.5 text-[11px] leading-snug text-(--im-ink-faint)">
              {$t('imemory_nav_albums_caption')}
            </span>
          </a>
          <a href={Route.people()} class="im-door im-press" data-tone="sage">
            <span class="im-door-icon"><ImIcon glyph="faces" size={19} /></span>
            <span class="im-serif mt-3 text-[15px] text-(--im-ink)">{$t('people')}</span>
            <span class="mt-0.5 text-[11px] leading-snug text-(--im-ink-faint)">
              {$t('imemory_nav_people_caption')}
            </span>
          </a>
          {#if memoriesEnabled}
            <a href={Route.memories()} class="im-door im-press" data-tone="gold">
              <span class="im-door-icon"><ImIcon glyph="sparkle" size={19} /></span>
              <span class="im-serif mt-3 text-[15px] text-(--im-ink)">{$t('memories')}</span>
              <span class="mt-0.5 text-[11px] leading-snug text-(--im-ink-faint)">
                {$t('imemory_nav_memories_caption')}
              </span>
            </a>
          {/if}
        </div>

        {#if stats}
          <div class="mt-5 flex items-baseline gap-5 text-(--im-ink-faint)">
            <span class="text-[11.5px]">
              <span class="im-serif mr-1 text-[17px] text-(--im-ink) tabular-nums">
                {stats.total.toLocaleString($i18nLocale ?? 'en-US')}
              </span>
              {$t('imemory_home_stat_moments')}
            </span>
            <span class="text-[11.5px]">
              <span class="im-serif mr-1 text-[17px] text-(--im-ink) tabular-nums">
                {stats.favorites.toLocaleString($i18nLocale ?? 'en-US')}
              </span>
              {$t('imemory_home_stat_favorites')}
            </span>
          </div>
        {/if}
      </aside>
    </div>
  </div>
</div>

<style>
  .im-live-dot {
    width: 6px;
    height: 6px;
    border-radius: 999px;
    background: var(--im-gold);
    animation: im-live 4.2s ease-in-out infinite;
  }

  .im-avatar {
    display: grid;
    place-items: center;
    width: 38px;
    height: 38px;
    border-radius: 999px;
    background: linear-gradient(135deg, var(--im-sage-wash), var(--im-sage));
    color: var(--im-on-sage);
    font-family: var(--font-serif);
    font-size: 16px;
    text-decoration: none;
    box-shadow: 0 4px 14px -6px rgb(61 84 71 / 0.5);
  }

  .im-hero-paper {
    position: absolute;
    inset: 0;
    border-radius: 30px;
    background: var(--im-surface);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 70%, transparent);
    box-shadow: var(--im-shadow-card);
  }

  .im-hero-paper-a {
    transform: rotate(-2deg) translate(-8px, 4px);
  }

  .im-hero-paper-b {
    transform: rotate(1.3deg) translate(7px, 6px);
  }

  .im-hero-frame {
    position: relative;
    display: block;
    width: 100%;
    aspect-ratio: 4 / 5;
    max-height: 66vh;
    border-radius: 30px;
    overflow: hidden;
    background: var(--im-surface-muted);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 60%, transparent);
    box-shadow: var(--im-shadow-float);
    transition:
      transform 280ms cubic-bezier(0.18, 0.82, 0.22, 1),
      box-shadow 280ms ease;
  }

  @media (min-width: 1024px) {
    .im-hero-frame {
      aspect-ratio: 4 / 5;
    }
  }

  .im-hero-image {
    width: 100%;
    height: 100%;
    object-fit: cover;
    display: block;
  }

  .im-hero-shade {
    position: absolute;
    inset: 0;
    background:
      linear-gradient(to top, rgb(23 20 15 / 0.72) 0%, rgb(23 20 15 / 0.16) 34%, transparent 60%),
      linear-gradient(to bottom, rgb(23 20 15 / 0.18), transparent 22%);
  }

  .im-hero-label,
  .im-hero-play {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    height: 30px;
    border-radius: 999px;
    background: rgb(23 20 15 / 0.34);
    color: var(--im-on-photo);
    backdrop-filter: blur(10px);
    border: 0.8px solid rgb(255 253 248 / 0.22);
  }

  .im-hero-label {
    padding: 0 12px;
    font-size: 11.5px;
    letter-spacing: 0.3px;
  }

  .im-hero-play {
    width: 30px;
  }

  .im-empty-hero {
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    padding: 24px;
    background: color-mix(in srgb, var(--im-surface) 70%, transparent);
  }

  .im-empty-illustration {
    width: min(58%, 280px);
    height: auto;
    object-fit: contain;
  }

  .im-pill-button {
    display: inline-flex;
    align-items: center;
    gap: 7px;
    height: 40px;
    padding: 0 18px;
    border-radius: 999px;
    background: var(--im-sage);
    color: var(--im-on-sage);
    font-size: 13px;
    font-weight: 500;
    transition: transform 160ms cubic-bezier(0.34, 1.42, 0.58, 1);
  }

  .im-pill-button:active {
    transform: scale(0.96);
  }

  .im-day-dot {
    width: 5px;
    height: 5px;
    border-radius: 999px;
    background: var(--im-line);
    transition:
      background-color 280ms ease,
      width 280ms ease;
  }

  .im-day-dot-active {
    background: var(--im-gold);
  }

  .im-day-dot-today {
    width: 16px;
    background: var(--im-terracotta);
  }

  .im-search {
    min-height: 48px;
    padding: 0 14px;
    border-radius: 18px;
    background: var(--im-surface);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 78%, transparent);
    box-shadow: var(--im-shadow-card);
    text-decoration: none;
    transition:
      border-color 160ms ease,
      transform 160ms cubic-bezier(0.34, 1.42, 0.58, 1);
  }

  .im-search:hover {
    border-color: color-mix(in srgb, var(--im-sage) 42%, var(--im-line));
  }

  .im-search:active {
    transform: scale(0.99);
  }

  .im-kbd {
    padding: 2px 6px;
    border-radius: 6px;
    border: 0.8px solid var(--im-line);
    background: var(--im-surface-muted);
    font-size: 10px;
    color: var(--im-ink-faint);
  }

  .im-polaroid {
    display: flex;
    flex-direction: column;
    gap: 4px;
    padding: 5px 5px 4px;
    border-radius: 12px;
    background: var(--im-surface);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 68%, transparent);
    box-shadow: var(--im-shadow-print);
    text-decoration: none;
    transition:
      transform 220ms cubic-bezier(0.18, 0.82, 0.22, 1),
      box-shadow 220ms ease;
  }

  .im-polaroid-left {
    transform: rotate(-1.5deg);
  }

  .im-polaroid-right {
    transform: rotate(1.4deg);
  }

  .im-polaroid:hover {
    transform: rotate(0deg) translateY(-3px);
    box-shadow: var(--im-shadow-float);
  }

  .im-polaroid-image {
    width: 100%;
    aspect-ratio: 3 / 4;
    object-fit: cover;
    border-radius: 8px;
    display: block;
    background: var(--im-surface-muted);
  }

  .im-polaroid-date {
    font-size: 9.5px;
    line-height: 1.2;
    text-align: center;
    color: var(--im-ink-faint);
    padding: 1px 0 2px;
  }

  .im-door {
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    padding: 12px;
    border-radius: 18px;
    background: color-mix(in srgb, var(--im-surface) 72%, transparent);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 65%, transparent);
    text-decoration: none;
    transition:
      background-color 160ms ease,
      transform 160ms cubic-bezier(0.34, 1.42, 0.58, 1);
  }

  .im-door:hover {
    background: var(--im-surface);
    transform: translateY(-2px);
  }

  .im-door-icon {
    display: grid;
    place-items: center;
    width: 34px;
    height: 34px;
    border-radius: 11px;
    background: var(--im-sage-wash);
    color: var(--im-sage-deep);
  }

  .im-door[data-tone='terracotta'] .im-door-icon {
    background: var(--im-terracotta-wash);
    color: var(--im-terracotta-deep);
  }

  .im-door[data-tone='gold'] .im-door-icon {
    background: var(--im-gold-wash);
    color: var(--im-gold);
  }

  .im-shimmer {
    background: linear-gradient(
      100deg,
      var(--im-surface-muted) 20%,
      color-mix(in srgb, var(--im-surface) 70%, var(--im-surface-muted)) 40%,
      var(--im-surface-muted) 60%
    );
    background-size: 220% 100%;
    animation: im-shimmer 1.7s ease-in-out infinite;
  }

  @keyframes im-shimmer {
    0% {
      background-position: 120% 0;
    }
    100% {
      background-position: -60% 0;
    }
  }

  @keyframes im-live {
    0%,
    100% {
      opacity: 0.5;
      transform: scale(0.9);
    }
    50% {
      opacity: 1;
      transform: scale(1.1);
    }
  }

  @media (prefers-reduced-motion: reduce) {
    .im-live-dot,
    .im-shimmer {
      animation: none;
    }
    .im-hero-frame,
    .im-polaroid,
    .im-door,
    .im-pill-button {
      transition: none;
    }
    .im-polaroid-left,
    .im-polaroid-right {
      transform: none;
    }
  }
</style>
