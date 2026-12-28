<script lang="ts">
  import { clickOutside } from '#lib/actions/click-outside.ts';
  import NotificationPanel from '#lib/components/shared-components/navigation-bar/NotificationPanel.svelte';
  import ImCircleButton from '#lib/imemory/components/ImCircleButton.svelte';
  import ImIcon from '#lib/imemory/components/ImIcon.svelte';
  import ImOrb from '#lib/imemory/components/ImOrb.svelte';
  import ImWash from '#lib/imemory/components/ImWash.svelte';
  import ImMenu, { type ImMenuEntry } from '#lib/imemory/shell/ImMenu.svelte';
  import { authManager } from '#lib/managers/auth-manager.svelte.ts';
  import { Route } from '#lib/route.ts';
  import type { HeaderButtonActionItem } from '#lib/types.ts';
  import { getLinkProps } from '#lib/utils.ts';
  import { openFileUploadDialog } from '#lib/utils/file-uploader.ts';
  import { ContextMenuButton, Icon, isMenuItemType, type MenuItemType } from '@immich/ui';
  import { mdiCircleSmall } from '@mdi/js';
  import { tick, type Snippet } from 'svelte';
  import { t } from 'svelte-i18n';
  import { goto } from '$app/navigation';
  import { page } from '$app/state';

  interface Props {
    title?: string | undefined;
    description?: string | undefined;
    eyebrow?: string | undefined;
    actions?: Array<HeaderButtonActionItem | MenuItemType>;
    scrollbar?: boolean;
    bare?: boolean;
    flush?: boolean;
    back?: boolean;
    selecting?: boolean;
    variant?: 'user' | 'admin';
    children?: Snippet;
    buttons?: Snippet;
  }

  let {
    title = undefined,
    description = undefined,
    eyebrow = undefined,
    actions = [],
    scrollbar = true,
    bare = false,
    flush = false,
    back = true,
    selecting = false,
    variant = 'user',
    children,
    buttons,
    ...rest
  }: Props = $props();

  let menuOpen = $state(false);
  let menuPushed = $state(false);
  let pendingHref: string | undefined = $state();
  let showNotifications = $state(false);

  const isAdmin = $derived(!!authManager.user?.isAdmin);
  const memoriesEnabled = $derived(authManager.preferences.memories.enabled);

  const enabledActions = $derived(
    actions
      .filter((action): action is HeaderButtonActionItem => !isMenuItemType(action))
      .filter((action) => action.$if?.() ?? true),
  );

  const userEntries = $derived<ImMenuEntry[]>([
    {
      icon: 'sun',
      label: $t('imemory_nav_timeline'),
      caption: $t('imemory_nav_timeline_caption'),
      href: Route.photos(),
    },
    {
      icon: 'albums',
      label: $t('albums'),
      caption: $t('imemory_nav_albums_caption'),
      href: Route.albums(),
      accent: 'terracotta',
    },
    {
      icon: 'faces',
      label: $t('people'),
      caption: $t('imemory_nav_people_caption'),
      href: Route.people(),
    },
    {
      icon: 'lens',
      label: $t('search'),
      caption: $t('imemory_nav_search_caption'),
      href: Route.search(),
      accent: 'gold',
    },
    ...(memoriesEnabled
      ? [
          {
            icon: 'sparkle' as const,
            label: $t('memories'),
            caption: $t('imemory_nav_memories_caption'),
            href: Route.memories(),
            accent: 'terracotta' as const,
          },
        ]
      : []),
    {
      icon: 'bookmark',
      label: $t('favorites'),
      caption: $t('imemory_nav_favorites_caption'),
      href: Route.favorites(),
      accent: 'gold',
    },
    ...(isAdmin
      ? [
          {
            icon: 'shield' as const,
            label: $t('imemory_nav_admin'),
            caption: $t('imemory_admin_caption'),
            href: Route.admin(),
            accent: 'sage' as const,
          },
        ]
      : []),
    {
      icon: 'grid',
      label: $t('imemory_nav_more'),
      caption: $t('imemory_nav_more_caption'),
      href: Route.more(),
    },
  ]);

  const adminEntries = $derived<ImMenuEntry[]>([
    {
      icon: 'grid',
      label: $t('imemory_admin_overview'),
      caption: $t('imemory_admin_overview_caption'),
      href: Route.admin(),
    },
    {
      icon: 'users',
      label: $t('users'),
      caption: $t('imemory_admin_users_caption'),
      href: Route.users(),
      accent: 'terracotta',
    },
    {
      icon: 'folder',
      label: $t('external_libraries'),
      caption: $t('imemory_admin_libraries_caption'),
      href: Route.libraries(),
    },
    {
      icon: 'pulse',
      label: $t('admin.queues'),
      caption: $t('imemory_admin_queues_caption'),
      href: Route.queues(),
      accent: 'gold',
    },
    {
      icon: 'settings',
      label: $t('settings'),
      caption: $t('imemory_admin_settings_caption'),
      href: Route.systemSettings(),
    },
    {
      icon: 'server',
      label: $t('server_stats'),
      caption: $t('imemory_admin_status_caption'),
      href: Route.systemStatistics(),
      accent: 'gold',
    },
    {
      icon: 'database',
      label: $t('admin.maintenance_settings'),
      caption: $t('imemory_admin_maintenance_caption'),
      href: Route.systemMaintenance(),
      accent: 'terracotta',
    },
    {
      icon: 'photo',
      label: $t('photos'),
      caption: $t('imemory_admin_back_caption'),
      href: Route.photos(),
    },
  ]);

  const entries = $derived<ImMenuEntry[]>(variant === 'admin' ? adminEntries : userEntries);

  function openMenu() {
    if (menuOpen || selecting) {
      return;
    }
    menuOpen = true;
    try {
      history.pushState({ ...history.state, imMemoryMenu: true }, '');
      menuPushed = true;
    } catch {
      menuPushed = false;
    }
  }

  async function closeMenu() {
    if (!menuOpen) {
      return;
    }
    menuOpen = false;
    if (menuPushed && history.state?.imMemoryMenu) {
      menuPushed = false;
      history.back();
    }
    await tick();
    document.querySelector<HTMLElement>('.im-orb')?.focus({ preventScroll: true });
  }

  function navigateFromMenu(event: MouseEvent, href: string) {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || event.button !== 0) {
      return;
    }
    if (menuPushed && history.state?.imMemoryMenu) {
      // 先退掉打开抽屉时压入的同页记录，再在 popstate 后正常 goto；
      // 直接 replaceState 会留下相同的 SvelteKit 历史索引，浏览器返回只改地址不换页面。
      event.preventDefault();
      pendingHref = href;
      menuOpen = false;
      menuPushed = false;
      history.back();
      return;
    }
    menuOpen = false;
    menuPushed = false;
  }

  function handlePopState() {
    const wasOpen = menuOpen;
    menuOpen = false;
    menuPushed = false;
    const href = pendingHref;
    if (href) {
      pendingHref = undefined;
      void goto(href);
      return;
    }
    if (wasOpen) {
      void tick().then(() => document.querySelector<HTMLElement>('.im-orb')?.focus({ preventScroll: true }));
    }
  }

  function goBack() {
    if (page.url.pathname === Route.home()) {
      return;
    }
    if (history.length > 1) {
      history.back();
    } else {
      void goto(Route.home());
    }
  }

  const contentClass = $derived(
    bare || flush
      ? selecting
        ? 'h-full min-h-0 pt-(--navbar-height) max-md:pt-(--navbar-height-md)'
        : 'h-full min-h-0'
      : scrollbar
        ? 'im-content im-scroll im-fade-bottom h-full overflow-y-auto px-5 pb-28 md:px-10 lg:px-14'
        : 'im-content im-scroll-hidden h-full overflow-y-auto px-5 pb-28 md:px-10 lg:px-14',
  );

  const showHeader = $derived(!bare && (!!title || !!buttons || enabledActions.length > 0 || actions.length > 0));
</script>

<svelte:window onpopstate={handlePopState} />

<ImWash accent={isAdmin ? 'gold' : 'sage'} />

<div class="relative z-0 flex h-dvh flex-col overflow-hidden text-(--im-ink)">
  <a
    href="#im-content"
    class="sr-only focus:not-sr-only focus:fixed focus:top-3 focus:left-3 focus:z-80 focus:rounded-full focus:bg-(--im-surface) focus:px-4 focus:py-2 focus:text-sm focus:shadow-lg"
  >
    {$t('skip_to_content')}
  </a>

  {#if showHeader}
    <header
      class="relative z-10 flex shrink-0 flex-wrap items-end justify-between gap-3 px-5 pt-5 pb-4 md:px-10 md:pt-7 lg:px-14"
      inert={menuOpen}
    >
      <div class="flex min-w-0 items-center gap-3 md:gap-4">
        {#if back}
          <ImCircleButton label={$t('back')} onclick={goBack} size={42}>
            <ImIcon glyph="chevronLeft" size={19} />
          </ImCircleButton>
        {/if}
        <div class="min-w-0">
          <div class="im-eyebrow">{eyebrow ?? (variant === 'admin' ? 'IMEMORY · ADMIN' : 'IMEMORY · LIBRARY')}</div>
          <div class="mt-1.5 flex min-w-0 items-baseline gap-3">
            {#if title}
              <h1 class="im-serif truncate text-[26px] leading-[1.15] tracking-[-0.3px] md:text-[30px]">{title}</h1>
            {/if}
            {#if description}
              <span class="im-caption shrink-0 tabular-nums">{description}</span>
            {/if}
          </div>
        </div>
      </div>

      <div class="flex flex-wrap items-center justify-end gap-2">
        {#if variant === 'user'}
          <div
            class="relative"
            {@attach clickOutside({
              onOutclick: () => (showNotifications = false),
              onEscape: () => (showNotifications = false),
            })}
          >
            <ImCircleButton
              label={$t('notifications')}
              variant="paper"
              onclick={() => (showNotifications = !showNotifications)}
            >
              <ImIcon glyph="bell" size={17} />
            </ImCircleButton>
            {#if showNotifications}
              <NotificationPanel />
            {/if}
          </div>
          <ImCircleButton label={$t('upload')} variant="paper" onclick={() => openFileUploadDialog()}>
            <ImIcon glyph="plus" size={18} />
          </ImCircleButton>
        {/if}

        {@render buttons?.()}

        {#if enabledActions.length > 0}
          <div class="hidden items-center gap-2 md:flex">
            {#each enabledActions.slice(0, 3) as action, index (index)}
              <ImCircleButton
                label={action.title}
                variant="paper"
                {...getLinkProps(action)}
                onclick={(event: MouseEvent) => action.onAction?.({ event, action })}
              >
                <Icon icon={action.icon ?? mdiCircleSmall} size="18" />
              </ImCircleButton>
            {/each}
          </div>
        {/if}

        {#if actions.length > 0}
          <ContextMenuButton aria-label={$t('menu')} items={actions} />
        {/if}
      </div>
    </header>
  {/if}

  <main id="im-content" class="relative min-h-0 flex-1" tabindex="-1" inert={menuOpen}>
    <div class={contentClass} {...rest}>
      {@render children?.()}
    </div>
  </main>

  <ImMenu open={menuOpen} onclose={closeMenu} onnavigate={navigateFromMenu} {entries} />
  <ImOrb onclick={openMenu} hint={$t('imemory_menu_title')} hidden={menuOpen || selecting} />
</div>

<style>
  .im-scroll {
    scrollbar-width: thin;
    overscroll-behavior: contain;
  }

  .im-scroll-hidden {
    scrollbar-width: none;
    overscroll-behavior: contain;
  }

  .im-scroll-hidden::-webkit-scrollbar {
    display: none;
  }

  /* 时间线直接占满内容区时自己管理滚动；底部留白会让它在窗口底部上方提前截断，所以让它一直延伸到底边。
     时间线嵌在其它内容之下（如标签页的子标签树）时保留外层滚动 */
  .im-content:has(> :global(#asset-grid)) {
    padding-bottom: 0;
    overflow: hidden;
  }

  @media (max-width: 640px) {
    :global(#notification-panel) {
      position: fixed;
      top: 76px;
      right: 12px;
      left: 12px;
      width: auto;
      max-height: calc(100dvh - 104px);
    }
  }
</style>
