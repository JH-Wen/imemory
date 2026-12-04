<script lang="ts">
  import ImIcon from '#lib/imemory/components/ImIcon.svelte';
  import type { ImGlyph } from '#lib/imemory/design/glyphs.ts';
  import { authManager } from '#lib/managers/auth-manager.svelte.ts';
  import { createPreloadedQuery } from '#lib/queries/client.ts';
  import { getUserConfigQuery } from '#lib/queries/config-user.query.ts';
  import { Route } from '#lib/route.ts';
  import { t } from 'svelte-i18n';

  type Entry = {
    href: string;
    icon: ImGlyph;
    label: string;
    caption: string;
    tone: 'sage' | 'terracotta' | 'gold';
  };

  const query = createPreloadedQuery(getUserConfigQuery);
  const config = $derived(query.data);
  const preferences = $derived(authManager.preferences);
  const isAdmin = $derived(!!authManager.user?.isAdmin);

  const groups = $derived<Array<{ title: string; entries: Entry[] }>>([
    {
      title: $t('imemory_group_library'),
      entries: [
        {
          href: Route.favorites(),
          icon: 'heart',
          label: $t('favorites'),
          caption: $t('imemory_nav_favorites_caption'),
          tone: 'terracotta',
        },
        {
          href: Route.archive(),
          icon: 'archive',
          label: $t('archive'),
          caption: $t('imemory_archive_caption'),
          tone: 'sage',
        },
        ...(preferences.tags.enabled
          ? [
              {
                href: Route.tags(),
                icon: 'tag' as const,
                label: $t('tags'),
                caption: $t('imemory_tags_caption'),
                tone: 'gold' as const,
              },
            ]
          : []),
        ...(preferences.folders.enabled
          ? [
              {
                href: Route.folders(),
                icon: 'folder' as const,
                label: $t('folders'),
                caption: $t('imemory_folders_caption'),
                tone: 'sage' as const,
              },
            ]
          : []),
        {
          href: Route.locked(),
          icon: 'lock',
          label: $t('locked_folder'),
          caption: $t('imemory_locked_caption'),
          tone: 'terracotta',
        },
        ...(config.trash.enabled
          ? [
              {
                href: Route.trash(),
                icon: 'trash' as const,
                label: $t('trash'),
                caption: $t('imemory_trash_caption'),
                tone: 'terracotta' as const,
              },
            ]
          : []),
        {
          href: Route.recentlyAdded(),
          icon: 'clock',
          label: $t('recently_added'),
          caption: $t('imemory_recent_caption'),
          tone: 'gold',
        },
      ],
    },
    {
      title: $t('imemory_group_share'),
      entries: [
        {
          href: Route.sharedLinks(),
          icon: 'share',
          label: $t('shared_links'),
          caption: $t('imemory_shared_links_caption'),
          tone: 'sage',
        },
        {
          href: Route.sharing(),
          icon: 'users',
          label: $t('sharing'),
          caption: $t('imemory_sharing_caption'),
          tone: 'terracotta',
        },
        {
          href: Route.albums(),
          icon: 'albums',
          label: $t('albums'),
          caption: $t('imemory_albums_shared_caption'),
          tone: 'gold',
        },
      ],
    },
    {
      title: $t('imemory_group_discover'),
      entries: [
        ...(preferences.memories.enabled
          ? [
              {
                href: Route.memories(),
                icon: 'sparkle' as const,
                label: $t('memories'),
                caption: $t('imemory_nav_memories_caption'),
                tone: 'gold' as const,
              },
            ]
          : []),
        ...(config.map.enabled
          ? [
              {
                href: Route.map(),
                icon: 'map' as const,
                label: $t('map'),
                caption: $t('imemory_map_caption'),
                tone: 'sage' as const,
              },
            ]
          : []),
        {
          href: Route.places(),
          icon: 'pin',
          label: $t('places'),
          caption: $t('imemory_places_caption'),
          tone: 'terracotta',
        },
        {
          href: Route.search(),
          icon: 'lens',
          label: $t('search'),
          caption: $t('imemory_advanced_search_caption'),
          tone: 'sage',
        },
      ],
    },
    {
      title: $t('imemory_group_tools'),
      entries: [
        {
          href: Route.utilities(),
          icon: 'layers',
          label: $t('utilities'),
          caption: $t('imemory_utilities_caption'),
          tone: 'sage',
        },
        {
          href: Route.explore(),
          icon: 'sparkle',
          label: $t('explore'),
          caption: $t('imemory_explore_caption'),
          tone: 'gold',
        },
        {
          href: Route.buy(),
          icon: 'heart',
          label: $t('buy'),
          caption: $t('imemory_support_caption'),
          tone: 'terracotta',
        },
      ],
    },
    {
      title: $t('imemory_group_account'),
      entries: [
        {
          href: Route.userSettings(),
          icon: 'leaf',
          label: $t('settings'),
          caption: $t('imemory_settings_caption'),
          tone: 'sage',
        },
        ...(isAdmin
          ? [
              {
                href: Route.admin(),
                icon: 'shield' as const,
                label: $t('imemory_nav_admin'),
                caption: $t('imemory_admin_caption'),
                tone: 'terracotta' as const,
              },
            ]
          : []),
      ],
    },
  ]);
</script>

<svelte:head><title>{$t('imemory_nav_more')} · iMemory</title></svelte:head>

<div class="mx-auto w-full max-w-5xl pb-4">
  <p class="mt-1 max-w-xl text-[13.5px] leading-relaxed text-(--im-ink-faint)">
    {$t('imemory_more_subline')}
  </p>

  {#each groups as group (group.title)}
    <section class="mt-9">
      <div class="flex items-center gap-3">
        <h2 class="im-serif text-[20px] text-(--im-ink)">{group.title}</h2>
        <span class="im-caption">{group.entries.length}</span>
        <span class="h-px flex-1 bg-linear-to-r from-(--im-line) to-transparent"></span>
      </div>

      <div class="mt-3 grid grid-cols-1 gap-2.5 sm:grid-cols-2 lg:grid-cols-3">
        {#each group.entries as entry (entry.href + entry.label)}
          <a href={entry.href} class="im-entry im-press" data-tone={entry.tone}>
            <span class="im-entry-icon"><ImIcon glyph={entry.icon} size={20} /></span>
            <span class="flex min-w-0 flex-1 flex-col">
              <span class="im-serif text-[16px] leading-tight text-(--im-ink)">{entry.label}</span>
              <span class="mt-0.5 line-clamp-1 text-[11.5px] text-(--im-ink-faint)">{entry.caption}</span>
            </span>
            <ImIcon glyph="chevronRight" size={15} class="shrink-0 text-(--im-ink-faint)" />
          </a>
        {/each}
      </div>
    </section>
  {/each}
</div>

<style>
  .im-entry {
    display: flex;
    align-items: center;
    gap: 12px;
    min-height: 66px;
    padding: 11px 12px;
    border-radius: 18px;
    background: color-mix(in srgb, var(--im-surface) 76%, transparent);
    border: 0.8px solid color-mix(in srgb, var(--im-line) 68%, transparent);
    box-shadow: 0 6px 18px -12px var(--im-shadow);
    text-decoration: none;
    transition:
      background-color 160ms ease,
      transform 160ms cubic-bezier(0.34, 1.42, 0.58, 1);
  }

  .im-entry:hover {
    background: var(--im-surface);
    transform: translateY(-2px);
  }

  .im-entry-icon {
    display: grid;
    place-items: center;
    width: 40px;
    height: 40px;
    flex: none;
    border-radius: 13px;
    background: var(--im-sage-wash);
    color: var(--im-sage-deep);
  }

  .im-entry[data-tone='terracotta'] .im-entry-icon {
    background: var(--im-terracotta-wash);
    color: var(--im-terracotta-deep);
  }

  .im-entry[data-tone='gold'] .im-entry-icon {
    background: var(--im-gold-wash);
    color: var(--im-gold);
  }

  @media (prefers-reduced-motion: reduce) {
    .im-entry {
      transition: none;
    }
  }
</style>
