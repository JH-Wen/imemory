<script lang="ts">
  import AlbumCover from '#lib/components/album-page/AlbumCover.svelte';
  import { authManager } from '#lib/managers/auth-manager.svelte.ts';
  import { getShortDateRange } from '#lib/utils/date-time.ts';
  import { type AlbumResponseDto } from '@immich/sdk';
  import { ContextMenuButton, Icon, type MenuItems } from '@immich/ui';
  import { mdiPin } from '@mdi/js';
  import { t } from 'svelte-i18n';

  type Props = {
    album: AlbumResponseDto;
    showOwner?: boolean;
    showDateRange?: boolean;
    showItemCount?: boolean;
    preload?: boolean;
    contextMenuItems?: MenuItems;
  };

  const {
    album,
    showOwner = false,
    showDateRange = false,
    showItemCount = false,
    preload = false,
    contextMenuItems,
  }: Props = $props();

  const owner = $derived(album.albumUsers[0].user);
</script>

<div class="im-album-card group relative rounded-[20px] p-2.5" data-testid="album-card">
  {#if contextMenuItems}
    <div
      id="icon-{album.id}"
      class="absolute inset-e-6 top-6 z-20 opacity-0 group-hover:opacity-100 focus-within:opacity-100"
      data-testid="context-button-parent"
    >
      <ContextMenuButton
        translations={{ open_menu: $t('show_album_options') }}
        position="top-left"
        variant="filled"
        class="icon-white-drop-shadow"
        items={contextMenuItems}
      />
    </div>
  {/if}

  <div class="relative">
    <AlbumCover {album} {preload} class="transition-all duration-300 hover:shadow-lg" />
    {#if album.isPinned}
      <span
        class="absolute inset-e-1.5 top-1.5 z-10 rounded-full bg-white/90 p-0.5 shadow-sm"
        title={$t('pinned_album')}
      >
        <Icon icon={mdiPin} size="1em" />
      </span>
    {/if}
  </div>

  <div class="mt-2.5 px-1.5 pb-1">
    <p
      class="im-serif line-clamp-2 w-full text-[16px] leading-snug wrap-break-word text-(--im-ink)"
      data-testid="album-name"
      title={album.albumName}
    >
      {album.albumName}
    </p>

    {#if showDateRange && album.startDate && album.endDate}
      <p class="im-caption flex capitalize">
        {getShortDateRange(album.startDate, album.endDate)}
      </p>
    {/if}

    <span class="im-caption mt-0.5 flex gap-2" data-testid="album-details">
      {#if showItemCount}
        <p>
          {$t('items_count', { values: { count: album.assetCount } })}
        </p>
      {/if}

      {#if (showOwner || album.shared) && showItemCount}
        <p>•</p>
      {/if}

      {#if showOwner}
        {#if owner.id === authManager.user.id}
          <p>{$t('owned')}</p>
        {:else}
          <p>
            {$t('shared_by_user', { values: { user: owner.name } })}
          </p>
        {/if}
      {:else if album.shared}
        <p>{$t('shared')}</p>
      {/if}
    </span>
  </div>
</div>
