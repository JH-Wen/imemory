<script lang="ts">
  import ImCircleButton from '#lib/imemory/components/ImCircleButton.svelte';
  import ImIcon from '#lib/imemory/components/ImIcon.svelte';
  import ImLogo from '#lib/imemory/components/ImLogo.svelte';
  import ImServerStatus from '#lib/imemory/components/ImServerStatus.svelte';
  import type { ImGlyph } from '#lib/imemory/design/glyphs.ts';
  import { authManager } from '#lib/managers/auth-manager.svelte.ts';
  import AvatarEditModal from '#lib/modals/AvatarEditModal.svelte';
  import HelpAndFeedbackModal from '#lib/modals/HelpAndFeedbackModal.svelte';
  import { getAboutInfoQuery } from '#lib/queries/server-info.query.ts';
  import { Route } from '#lib/route.ts';
  import { ThemePreference, isModalOpen, modalManager, themeManager } from '@immich/ui';
  import { createQuery } from '@tanstack/svelte-query';
  import { tick, untrack, type Snippet } from 'svelte';
  import { t } from 'svelte-i18n';

  export interface ImMenuEntry {
    icon: ImGlyph;
    label: string;
    caption: string;
    href: string;
    count?: number | undefined;
    accent?: 'sage' | 'terracotta' | 'gold' | undefined;
  }

  interface Props {
    open: boolean;
    onclose: () => void;
    onnavigate: (event: MouseEvent, href: string) => void;
    entries: ImMenuEntry[];
    footer?: Snippet;
  }

  let { open, onclose, onnavigate, entries, footer }: Props = $props();

  let panel: HTMLElement | undefined = $state();
  let closeButton: HTMLElement | undefined = $state();
  let dragX = $state(0);
  let dragging = $state(false);
  let dragStart = 0;
  let dragStartTime = 0;
  // 关闭后等收起动画结束再卸载内容：抽屉不在屏幕上时不留一份重复的导航与账户信息在 DOM 里
  let rendered = $state(false);
  let unmountTimer: ReturnType<typeof setTimeout> | undefined;

  const userInitial = $derived((authManager.user?.name || authManager.user?.email || 'i').slice(0, 1).toUpperCase());
  const isAdmin = $derived(!!authManager.user?.isAdmin);
  const about = createQuery(getAboutInfoQuery);

  async function editAvatar() {
    onclose();
    await modalManager.show(AvatarEditModal);
  }

  async function openHelp() {
    if (!about.data) {
      return;
    }
    onclose();
    await modalManager.show(HelpAndFeedbackModal, { info: about.data });
  }

  const preferences = [
    { value: ThemePreference.Light, glyph: 'sun' as const, label: $t('light') },
    { value: ThemePreference.Dark, glyph: 'moon' as const, label: $t('dark') },
    { value: ThemePreference.System, glyph: 'contrast' as const, label: $t('system_theme') },
  ];

  async function handleOpen() {
    await tick();
    closeButton?.querySelector<HTMLButtonElement>('button')?.focus({ preventScroll: true });
  }

  $effect(() => {
    if (open) {
      clearTimeout(unmountTimer);
      rendered = true;
      dragX = 0;
      void handleOpen();
      return;
    }
    if (untrack(() => rendered)) {
      unmountTimer = setTimeout(() => (rendered = false), 440);
    }
    return () => clearTimeout(unmountTimer);
  });

  function handleKeydown(event: KeyboardEvent) {
    if (!open) {
      return;
    }

    if (event.key === 'Escape') {
      event.preventDefault();
      onclose();
      return;
    }

    if (event.key === 'Tab' && panel) {
      const focusable = panel.querySelectorAll<HTMLElement>(
        'a[href], button:not([disabled]), [tabindex]:not([tabindex="-1"])',
      );
      if (focusable.length === 0) {
        return;
      }
      const first = focusable[0];
      const last = focusable[focusable.length - 1];
      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault();
        last.focus();
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault();
        first.focus();
      }
    }
  }

  // 抽屉是模态的：打开期间在 window 的捕获阶段截住所有按键，先处理 Escape / Tab，再阻止继续传播。
  // 这样无论焦点在抽屉按钮上还是落回 body，Ctrl+A、Delete 等都到不了 document 上的时间线快捷键。
  $effect(() => {
    if (!open) {
      return;
    }
    const onKeydown = (event: KeyboardEvent) => {
      // 从抽屉里打开的弹窗（如版本详情）在上层，按键交给它处理
      if (isModalOpen()) {
        return;
      }
      handleKeydown(event);
      event.stopPropagation();
    };
    addEventListener('keydown', onKeydown, { capture: true });
    return () => removeEventListener('keydown', onKeydown, { capture: true });
  });

  function handlePointerDown(event: PointerEvent) {
    if (event.button !== 0) {
      return;
    }
    const target = event.target as HTMLElement | null;
    if (target?.closest('a, button, input, [data-no-drag]')) {
      return;
    }
    dragging = true;
    dragStart = event.clientX;
    dragStartTime = performance.now();
    (event.currentTarget as HTMLElement).setPointerCapture(event.pointerId);
  }

  function handlePointerMove(event: PointerEvent) {
    if (!dragging) {
      return;
    }
    dragX = Math.max(0, event.clientX - dragStart);
  }

  function handlePointerUp(event: PointerEvent) {
    if (!dragging) {
      return;
    }
    dragging = false;
    const elapsed = Math.max(1, performance.now() - dragStartTime);
    const velocity = dragX / elapsed;
    if (dragX > 96 || velocity > 0.5) {
      onclose();
    }
    dragX = 0;
    (event.currentTarget as HTMLElement).releasePointerCapture?.(event.pointerId);
  }

  function selectTheme(preference: ThemePreference) {
    themeManager.setPreference(preference);
  }
</script>

<div class="im-menu-root" class:im-menu-open={open} aria-hidden={!open}>
  <button
    type="button"
    class="im-menu-backdrop"
    tabindex="-1"
    aria-label={$t('close')}
    onclick={onclose}
    data-testid="im-menu-backdrop"
  ></button>

  <div
    bind:this={panel}
    class="im-menu-panel"
    class:im-menu-dragging={dragging}
    style:--im-drag={dragX + 'px'}
    role="dialog"
    aria-modal="true"
    aria-label={$t('imemory_menu_title')}
    inert={!open}
    data-testid="im-menu"
  >
    <div class="im-menu-glow im-menu-glow-a" aria-hidden="true"></div>
    <div class="im-menu-glow im-menu-glow-b" aria-hidden="true"></div>

    {#if rendered}
      <div class="relative z-1 flex min-h-0 flex-1 flex-col px-7 pt-5 pb-7 md:px-8">
        <header
          class="flex items-center justify-between"
          onpointerdown={handlePointerDown}
          onpointermove={handlePointerMove}
          onpointerup={handlePointerUp}
          onpointercancel={handlePointerUp}
          role="presentation"
        >
          <a
            href={Route.home()}
            onclick={(event) => onnavigate(event, Route.home())}
            data-no-drag
            class="im-press rounded-full"
            aria-label={$t('imemory_home_title')}
          >
            <ImLogo size="md" />
          </a>
          <div bind:this={closeButton} class="contents" data-no-drag>
            <ImCircleButton label={$t('close')} onclick={onclose} size={44} variant="ghost">
              <ImIcon glyph="close" size={17} />
            </ImCircleButton>
          </div>
        </header>

        <div class="mt-7">
          <h2 class="im-serif text-[30px] leading-[1.15] tracking-[-0.4px] text-(--im-ink)">
            {$t('imemory_menu_title')}
          </h2>
          <p class="mt-1.5 text-[13px] text-(--im-ink-faint)">{$t('imemory_menu_subtitle')}</p>
        </div>

        <nav class="mt-5 min-h-0 flex-1 overflow-y-auto" aria-label={$t('imemory_menu_title')}>
          <ul class="flex flex-col">
            {#each entries as entry, index (entry.href)}
              <li style:--i={index}>
                <a
                  href={entry.href}
                  class="im-menu-row im-press"
                  data-accent={entry.accent ?? 'sage'}
                  onclick={(event) => onnavigate(event, entry.href)}
                >
                  <span class="im-menu-chip">
                    <ImIcon glyph={entry.icon} size={21} />
                  </span>
                  <span class="flex min-w-0 flex-1 flex-col">
                    <span class="im-serif text-[19px] leading-tight text-(--im-ink)">{entry.label}</span>
                    <span class="mt-0.5 truncate text-[11.5px] text-(--im-ink-faint)">{entry.caption}</span>
                  </span>
                  {#if entry.count !== undefined && entry.count > 0}
                    <span class="im-menu-count">{entry.count.toLocaleString()}</span>
                  {/if}
                  <ImIcon glyph="chevronRight" size={16} class="text-(--im-ink-faint)" />
                </a>
              </li>
            {/each}
          </ul>
        </nav>

        {#if footer}
          {@render footer()}
        {/if}

        <a
          href={Route.userSettings()}
          onclick={(event) => onnavigate(event, Route.userSettings())}
          class="im-account im-press mt-3 flex items-center gap-3 rounded-[18px] px-3 py-2.5"
        >
          <span class="im-avatar">{userInitial}</span>
          <span class="flex min-w-0 flex-1 flex-col">
            <span class="truncate text-[13.5px] font-medium text-(--im-ink)"
              >{authManager.user?.name || authManager.user?.email}</span
            >
            <span class="truncate text-[11px] text-(--im-ink-faint)">{authManager.user?.email}</span>
          </span>
          {#if isAdmin}
            <span class="im-admin-badge">{$t('admin.admin_user')}</span>
          {/if}
          <ImIcon glyph="leaf" size={16} class="text-(--im-ink-faint)" />
        </a>

        <div class="mt-1 flex items-center justify-end gap-1 px-3">
          <button type="button" class="im-menu-action" aria-label={$t('edit_avatar')} onclick={editAvatar}>
            <ImIcon glyph="edit" size={14} />
          </button>
          <button
            type="button"
            class="im-menu-action"
            aria-label={$t('support_and_feedback')}
            disabled={!about.data}
            onclick={openHelp}
          >
            <ImIcon glyph="info" size={14} />
          </button>
          <a href={Route.logout()} onclick={(event) => onnavigate(event, Route.logout())} class="im-menu-logout">
            <ImIcon glyph="arrowUpRight" size={12} />
            {$t('log_out')}
          </a>
        </div>

        <div class="mt-3 flex items-center gap-2">
          <div class="im-segmented" role="group" aria-label={$t('theme')}>
            {#each preferences as item (item.value)}
              <button
                type="button"
                class="im-segment"
                class:im-segment-active={themeManager.preference === item.value}
                aria-pressed={themeManager.preference === item.value}
                title={item.label}
                onclick={() => selectTheme(item.value)}
              >
                <ImIcon glyph={item.glyph} size={15} />
                <span>{item.label}</span>
              </button>
            {/each}
          </div>
        </div>

        <div class="mt-4 flex items-center justify-between gap-2 px-1">
          <ImServerStatus />
          <span class="flex items-center gap-2">
            <span class="size-[5px] rounded-full bg-(--im-gold)"></span>
            <span class="im-eyebrow text-[9px]">iMEMORY · MOMENTS</span>
          </span>
        </div>
      </div>
    {/if}
  </div>
</div>

<style>
  .im-menu-root {
    position: fixed;
    inset: 0;
    z-index: 60;
    pointer-events: none;
  }

  .im-menu-open {
    pointer-events: auto;
  }

  .im-menu-backdrop {
    position: absolute;
    inset: 0;
    background: var(--im-overlay);
    opacity: 0;
    transition: opacity 320ms ease;
    border: none;
    cursor: default;
  }

  .im-menu-open .im-menu-backdrop {
    opacity: 1;
  }

  .im-menu-panel {
    position: absolute;
    top: 0;
    right: 0;
    bottom: 0;
    display: flex;
    flex-direction: column;
    width: min(88vw, 430px);
    border-top-left-radius: 38px;
    border-bottom-left-radius: 38px;
    background: color-mix(in srgb, var(--im-canvas) 78%, transparent);
    border-left: 0.8px solid color-mix(in srgb, var(--im-line) 70%, transparent);
    box-shadow: -20px 0 60px -20px rgb(43 36 26 / 0.28);
    backdrop-filter: blur(22px) saturate(1.05);
    overflow: hidden;
    transform: translateX(calc(100% + 8px));
    transition: transform 420ms cubic-bezier(0.18, 0.82, 0.22, 1);
  }

  .im-menu-open .im-menu-panel {
    transform: translateX(var(--im-drag, 0px));
  }

  .im-menu-dragging {
    transition: none;
  }

  .im-menu-glow {
    position: absolute;
    border-radius: 999px;
    pointer-events: none;
    filter: blur(2px);
  }

  .im-menu-glow-a {
    width: 420px;
    height: 420px;
    top: -160px;
    left: -160px;
    background: radial-gradient(
      circle,
      color-mix(in srgb, var(--im-terracotta-wash) 90%, transparent) 0%,
      transparent 68%
    );
  }

  .im-menu-glow-b {
    width: 460px;
    height: 460px;
    right: -200px;
    bottom: -200px;
    background: radial-gradient(circle, color-mix(in srgb, var(--im-gold-wash) 58%, transparent) 0%, transparent 68%);
  }

  .im-menu-row {
    display: flex;
    align-items: center;
    gap: 12px;
    padding: 10px 8px;
    margin: 0 -8px;
    border-radius: 16px;
    text-decoration: none;
    opacity: 0;
    transform: translateX(18px);
    transition:
      opacity 280ms ease,
      transform 280ms cubic-bezier(0.18, 0.82, 0.22, 1),
      background-color 160ms ease;
    transition-delay: 0ms;
  }

  .im-menu-open .im-menu-row {
    opacity: 1;
    transform: none;
    transition-delay: calc(var(--i) * 55ms + 110ms);
  }

  .im-menu-row:hover {
    background: color-mix(in srgb, var(--im-surface) 62%, transparent);
  }

  .im-menu-chip {
    display: grid;
    place-items: center;
    width: 44px;
    height: 44px;
    flex: none;
    border-radius: 14px;
    background: var(--im-surface);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 70%, transparent);
    box-shadow: 0 2px 8px rgb(74 59 38 / 0.05);
    color: var(--im-sage-deep);
  }

  .im-menu-row[data-accent='terracotta'] .im-menu-chip {
    background: var(--im-terracotta-wash);
    color: var(--im-terracotta-deep);
  }

  .im-menu-row[data-accent='gold'] .im-menu-chip {
    background: var(--im-gold-wash);
    color: var(--im-gold);
  }

  .im-menu-count {
    font-family: var(--font-serif);
    font-size: 13px;
    color: var(--im-ink-faint);
    font-variant-numeric: tabular-nums;
  }

  .im-account {
    background: color-mix(in srgb, var(--im-surface) 60%, transparent);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 62%, transparent);
    text-decoration: none;
  }

  .im-account:hover {
    background: var(--im-surface);
  }

  .im-menu-action {
    display: grid;
    place-items: center;
    width: 30px;
    height: 30px;
    border: none;
    border-radius: 999px;
    background: transparent;
    color: var(--im-ink-faint);
    transition:
      color 160ms ease,
      background-color 160ms ease;
  }

  .im-menu-action:hover:not(:disabled) {
    color: var(--im-ink);
    background: color-mix(in srgb, var(--im-surface) 70%, transparent);
  }

  .im-menu-action:disabled {
    opacity: 0.4;
  }

  .im-menu-logout {
    display: inline-flex;
    align-items: center;
    gap: 5px;
    padding: 6px 8px;
    border-radius: 999px;
    color: var(--im-ink-faint);
    font-size: 11.5px;
    text-decoration: none;
    transition:
      color 160ms ease,
      background-color 160ms ease;
  }

  .im-menu-logout:hover {
    color: var(--im-ink);
    background: color-mix(in srgb, var(--im-surface) 70%, transparent);
  }

  .im-avatar {
    display: grid;
    place-items: center;
    width: 36px;
    height: 36px;
    flex: none;
    border-radius: 999px;
    background: linear-gradient(135deg, var(--im-sage-wash), var(--im-sage));
    color: var(--im-on-sage);
    font-family: var(--font-serif);
    font-size: 15px;
  }

  .im-admin-badge {
    padding: 3px 7px;
    border-radius: 999px;
    background: var(--im-sage-wash);
    color: var(--im-sage-deep);
    font-size: 9.5px;
    letter-spacing: 0.3px;
    white-space: nowrap;
  }

  .im-segmented {
    display: grid;
    grid-template-columns: repeat(3, 1fr);
    width: 100%;
    padding: 3px;
    gap: 3px;
    border-radius: 999px;
    background: color-mix(in srgb, var(--im-surface-muted) 80%, transparent);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 65%, transparent);
  }

  .im-segment {
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 5px;
    min-height: 34px;
    padding: 0 6px;
    border-radius: 999px;
    font-size: 11.5px;
    color: var(--im-ink-faint);
    white-space: nowrap;
    transition:
      background-color 200ms ease,
      color 200ms ease;
  }

  .im-segment:hover {
    color: var(--im-ink);
  }

  .im-segment-active {
    background: var(--im-sage);
    color: var(--im-on-sage);
    box-shadow: 0 3px 10px rgb(61 84 71 / 0.24);
  }

  .im-segment-active:hover {
    color: var(--im-on-sage);
  }

  @media (prefers-reduced-motion: reduce) {
    .im-menu-panel,
    .im-menu-backdrop,
    .im-menu-row,
    .im-segment {
      transition: none;
    }
    .im-menu-row {
      transform: none;
      opacity: 1;
    }
  }
</style>
