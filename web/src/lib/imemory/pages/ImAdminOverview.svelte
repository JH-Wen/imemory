<script lang="ts">
  import ImIcon from '#lib/imemory/components/ImIcon.svelte';
  import type { ImGlyph } from '#lib/imemory/design/glyphs.ts';
  import { featureFlagsManager } from '#lib/managers/feature-flags-manager.svelte.ts';
  import { Route } from '#lib/route.ts';
  import { getAllLibraries, getQueues, getServerVersion, searchUsers, type QueueResponseDto } from '@immich/sdk';
  import { onMount } from 'svelte';
  import { t } from 'svelte-i18n';

  type Card = {
    href: string;
    icon: ImGlyph;
    label: string;
    caption: string;
    tone: 'sage' | 'terracotta' | 'gold';
    metric?: string | undefined;
  };

  let userCount = $state<number | undefined>(undefined);
  let libraryCount = $state<number | undefined>(undefined);
  let queues = $state<QueueResponseDto[]>([]);
  let queuesSettled = $state(false);
  let queuesError = $state(false);
  let version = $state('');

  const activeJobs = $derived(queues.reduce((total, queue) => total + queue.statistics.active, 0));
  const waitingJobs = $derived(queues.reduce((total, queue) => total + queue.statistics.waiting, 0));
  const failedJobs = $derived(queues.reduce((total, queue) => total + queue.statistics.failed, 0));

  const cards = $derived<Card[]>([
    {
      href: Route.users(),
      icon: 'users',
      label: $t('users'),
      caption: $t('imemory_admin_users_caption'),
      tone: 'terracotta',
      metric: userCount?.toLocaleString(),
    },
    {
      href: Route.libraries(),
      icon: 'folder',
      label: $t('external_libraries'),
      caption: $t('imemory_admin_libraries_caption'),
      tone: 'sage',
      metric: libraryCount?.toLocaleString(),
    },
    {
      href: Route.queues(),
      icon: 'pulse',
      label: $t('admin.queues'),
      caption: $t('imemory_admin_queues_caption'),
      tone: 'gold',
      metric: queuesSettled && !queuesError ? (activeJobs + waitingJobs).toLocaleString() : undefined,
    },
    {
      href: Route.systemSettings(),
      icon: 'settings',
      label: $t('settings'),
      caption: $t('imemory_admin_settings_caption'),
      tone: 'sage',
    },
    {
      href: Route.systemStatistics(),
      icon: 'server',
      label: $t('server_stats'),
      caption: $t('imemory_admin_status_caption'),
      tone: 'gold',
    },
    {
      href: Route.systemMaintenance(),
      icon: 'database',
      label: $t('admin.maintenance_settings'),
      caption: $t('imemory_admin_maintenance_caption'),
      tone: 'terracotta',
    },
    ...(featureFlagsManager.value.backups
      ? [
          {
            href: Route.backups(),
            icon: 'archive' as const,
            label: $t('admin.backups'),
            caption: $t('imemory_admin_backups_caption'),
            tone: 'gold' as const,
          },
        ]
      : []),
    {
      href: Route.photos(),
      icon: 'photo',
      label: $t('photos'),
      caption: $t('imemory_admin_back_caption'),
      tone: 'sage',
    },
  ]);

  const statusTone = $derived(
    !queuesSettled || queuesError
      ? 'unknown'
      : failedJobs > 0
        ? 'danger'
        : activeJobs + waitingJobs > 0
          ? 'busy'
          : 'calm',
  );

  onMount(async () => {
    const [users, libraries, queueList, serverVersion] = await Promise.allSettled([
      searchUsers(),
      getAllLibraries(),
      getQueues(),
      getServerVersion(),
    ]);

    // 队列是健康信号，失败时不能伪装成「空闲」；其余计数失败只留空。
    if (users.status === 'fulfilled') {
      userCount = users.value.length;
    }
    if (libraries.status === 'fulfilled') {
      libraryCount = libraries.value.length;
    }
    if (queueList.status === 'fulfilled') {
      queues = queueList.value;
    } else {
      queuesError = true;
    }
    queuesSettled = true;
    if (serverVersion.status === 'fulfilled') {
      version = `${serverVersion.value.major}.${serverVersion.value.minor}.${serverVersion.value.patch}`;
    }
  });
</script>

<div class="mx-auto w-full max-w-5xl">
  <div class="im-status im-paper" data-tone={statusTone}>
    <div class="flex items-center gap-3">
      <span class="im-status-dot" aria-hidden="true"></span>
      <div>
        <div class="im-serif text-[19px] text-(--im-ink)">
          {#if !queuesSettled}
            {$t('loading')}
          {:else if statusTone === 'unknown'}
            {$t('imemory_admin_status_unknown')}
          {:else if statusTone === 'danger'}
            {$t('imemory_admin_status_failed', { values: { count: failedJobs } })}
          {:else if statusTone === 'busy'}
            {$t('imemory_admin_status_busy', { values: { count: activeJobs + waitingJobs } })}
          {:else}
            {$t('imemory_admin_status_calm')}
          {/if}
        </div>
        <div class="mt-0.5 text-[11.5px] text-(--im-ink-faint)">
          {#if !queuesSettled}
            <span></span>
          {:else if statusTone === 'unknown'}
            {$t('imemory_admin_status_subline_unknown')}
          {:else if statusTone === 'danger'}
            {$t('imemory_admin_status_subline_failed')}
          {:else if statusTone === 'busy'}
            {$t('imemory_admin_status_subline_busy')}
          {:else}
            {$t('imemory_admin_status_subline')}
          {/if}
        </div>
      </div>
    </div>

    <div class="flex items-center gap-5 text-[11.5px] text-(--im-ink-faint)">
      {#if version}
        <span>
          {$t('imemory_admin_version')}
          <span class="im-serif ml-1 text-[14px] text-(--im-ink)">v{version}</span>
        </span>
      {/if}
      <span>
        {$t('users')}
        <span class="im-serif ml-1 text-[14px] text-(--im-ink) tabular-nums">{userCount ?? '—'}</span>
      </span>
      <span>
        {$t('external_libraries')}
        <span class="im-serif ml-1 text-[14px] text-(--im-ink) tabular-nums">{libraryCount ?? '—'}</span>
      </span>
    </div>
  </div>

  <div class="mt-6 grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-3">
    {#each cards as card (card.href)}
      <a href={card.href} class="im-admin-card im-press" data-tone={card.tone}>
        <span class="im-admin-icon"><ImIcon glyph={card.icon} size={21} /></span>
        <span class="mt-4 flex items-baseline gap-2">
          <span class="im-serif text-[17px] text-(--im-ink)">{card.label}</span>
          {#if card.metric !== undefined}
            <span class="im-serif text-[15px] text-(--im-ink-faint) tabular-nums">{card.metric}</span>
          {/if}
        </span>
        <span class="mt-1 text-[11.5px] leading-snug text-(--im-ink-faint)">{card.caption}</span>
        <ImIcon
          glyph="arrowUpRight"
          size={15}
          class="absolute top-4 right-4 text-(--im-ink-faint) opacity-0 transition-opacity group-hover:opacity-100"
        />
      </a>
    {/each}
  </div>
</div>

<style>
  .im-status {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: 16px;
    padding: 16px 18px;
    border-radius: 20px;
  }

  .im-status-dot {
    width: 10px;
    height: 10px;
    border-radius: 999px;
    background: var(--im-sage);
    box-shadow: 0 0 0 4px color-mix(in srgb, var(--im-sage) 18%, transparent);
  }

  .im-status[data-tone='busy'] .im-status-dot {
    background: var(--im-gold);
    box-shadow: 0 0 0 4px color-mix(in srgb, var(--im-gold) 20%, transparent);
    animation: im-pulse 1.8s ease-in-out infinite;
  }

  .im-status[data-tone='danger'] .im-status-dot {
    background: var(--im-terracotta);
    box-shadow: 0 0 0 4px color-mix(in srgb, var(--im-terracotta) 20%, transparent);
  }

  .im-admin-card {
    position: relative;
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    min-height: 148px;
    padding: 16px;
    border-radius: 20px;
    background: color-mix(in srgb, var(--im-surface) 78%, transparent);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 68%, transparent);
    box-shadow: 0 8px 22px -16px var(--im-shadow);
    text-decoration: none;
    transition:
      background-color 160ms ease,
      transform 160ms cubic-bezier(0.34, 1.42, 0.58, 1);
  }

  .im-admin-card:hover {
    background: var(--im-surface);
    transform: translateY(-2px);
  }

  .im-admin-icon {
    display: grid;
    place-items: center;
    width: 42px;
    height: 42px;
    border-radius: 14px;
    background: var(--im-sage-wash);
    color: var(--im-sage-deep);
  }

  .im-admin-card[data-tone='terracotta'] .im-admin-icon {
    background: var(--im-terracotta-wash);
    color: var(--im-terracotta-deep);
  }

  .im-admin-card[data-tone='gold'] .im-admin-icon {
    background: var(--im-gold-wash);
    color: var(--im-gold);
  }

  @media (prefers-reduced-motion: reduce) {
    .im-admin-card,
    .im-admin-card:hover {
      transition: background-color 160ms ease;
      transform: none;
    }
  }

  @keyframes im-pulse {
    0%,
    100% {
      opacity: 0.55;
    }
    50% {
      opacity: 1;
    }
  }

  @media (prefers-reduced-motion: reduce) {
    .im-status[data-tone='busy'] .im-status-dot {
      animation: none;
    }
    .im-admin-card {
      transition: none;
    }
  }
</style>
