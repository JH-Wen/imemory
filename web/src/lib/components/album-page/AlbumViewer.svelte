<script lang="ts">
  import AlbumMap from '#lib/components/album-page/AlbumMap.svelte';
  import AssetSelectControlBar from '#lib/components/timeline/AssetSelectControlBar.svelte';
  import Timeline from '#lib/components/timeline/Timeline.svelte';
  import DownloadAction from '#lib/components/timeline/actions/DownloadAction.svelte';
  import SelectAllAction from '#lib/components/timeline/actions/SelectAllAction.svelte';
  import ImCircleButton from '#lib/imemory/components/ImCircleButton.svelte';
  import ImIcon from '#lib/imemory/components/ImIcon.svelte';
  import ImWash from '#lib/imemory/components/ImWash.svelte';
  import ImShareBar from '#lib/imemory/shell/ImShareBar.svelte';
  import { assetMultiSelectManager } from '#lib/managers/asset-multi-select-manager.svelte.ts';
  import { assetViewerManager } from '#lib/managers/asset-viewer-manager.svelte.ts';
  import { TimelineManager } from '#lib/managers/timeline-manager/timeline-manager.svelte.ts';
  import { createPreloadedQuery } from '#lib/queries/client.ts';
  import { getPublicConfigQuery } from '#lib/queries/config-public.query.ts';
  import { handleDownloadAlbum } from '#lib/services/album.service.ts';
  import { getGlobalActions } from '#lib/services/app.service.ts';
  import { dragAndDropFilesStore } from '#lib/stores/drag-and-drop-files.store.ts';
  import { SlideshowNavigation, SlideshowState, slideshowStore } from '#lib/stores/slideshow.store.ts';
  import { getAssetMediaUrl, handlePromiseError } from '#lib/utils.ts';
  import { fileUploadHandler, openFileUploadDialog } from '#lib/utils/file-uploader.ts';
  import { AssetMediaSize, type AlbumResponseDto, type SharedLinkResponseDto } from '@immich/sdk';
  import { Icon } from '@immich/ui';
  import { mdiCast } from '@mdi/js';
  import { t } from 'svelte-i18n';
  import AlbumSummary from './AlbumSummary.svelte';

  const query = createPreloadedQuery(getPublicConfigQuery);
  const publicConfig = $derived(query.data);

  interface Props {
    sharedLink: SharedLinkResponseDto;
  }

  let { sharedLink }: Props = $props();

  const album = sharedLink.album as AlbumResponseDto;

  let { slideshowState, slideshowNavigation } = slideshowStore;

  const options = $derived({ albumId: album.id, order: album.order });
  let timelineManager = $state<TimelineManager>() as TimelineManager;

  dragAndDropFilesStore.subscribe((value) => {
    if (!(value.isDragging && value.files.length > 0)) {
      return;
    }

    handlePromiseError(fileUploadHandler({ files: value.files, albumId: album.id }));
    dragAndDropFilesStore.set({ isDragging: false, files: [] });
  });

  const handleStartSlideshow = async () => {
    const asset =
      $slideshowNavigation === SlideshowNavigation.Shuffle
        ? await timelineManager.getRandomAsset()
        : timelineManager.months[0]?.timelineDays[0]?.viewerAssets[0]?.asset;
    if (asset) {
      handlePromiseError(
        assetViewerManager.setAssetId(asset.id).then(() => ($slideshowState = SlideshowState.PlaySlideshow)),
      );
    }
  };

  const { Cast } = $derived(getGlobalActions($t));
</script>

<ImWash />

<main
  class="relative h-dvh overflow-hidden px-2 pt-(--navbar-height) text-(--im-ink) max-md:pt-(--navbar-height-md) md:px-6"
>
  <Timeline enableRouting={true} {album} bind:timelineManager {options} assetInteraction={assetMultiSelectManager}>
    <section class="px-2 pt-3 pb-4 md:px-4 md:pt-5">
      <div class="im-album-hero-paper">
        {#if album.albumThumbnailAssetId}
          <img
            src={getAssetMediaUrl({ id: album.albumThumbnailAssetId, size: AssetMediaSize.Preview })}
            alt=""
            class="im-album-hero-cover"
            draggable="false"
          />
        {/if}
        <div class="flex min-w-0 flex-1 flex-col justify-center">
          <p class="im-eyebrow mb-2">IMEMORY · SHARED</p>
          <h1 class="wrap-break-word">{album.albumName}</h1>

          {#if album.assetCount > 0}
            <AlbumSummary {album} />
          {/if}

          {#if album.description}
            <p class="mt-3 max-w-prose text-[14px] leading-relaxed whitespace-pre-line text-(--im-ink-soft)">
              {album.description}
            </p>
          {/if}
        </div>
      </div>
    </section>
  </Timeline>
</main>

{#if assetMultiSelectManager.selectionActive}
  <header>
    <AssetSelectControlBar>
      <SelectAllAction {timelineManager} assetInteraction={assetMultiSelectManager} />
      {#if sharedLink.allowDownload}
        <DownloadAction filename={album.albumName} />
      {/if}
    </AssetSelectControlBar>
  </header>
{:else}
  <ImShareBar>
    {#if Cast.$if?.() ?? true}
      <ImCircleButton
        label={Cast.title}
        size={40}
        onclick={(event: MouseEvent) => Cast.onAction({ event, action: Cast })}
      >
        <Icon icon={Cast.icon ?? mdiCast} size="17" />
      </ImCircleButton>
    {/if}

    {#if sharedLink.allowUpload}
      <ImCircleButton
        label={$t('add_photos')}
        size={40}
        onclick={() => void openFileUploadDialog({ albumId: album.id })}
      >
        <ImIcon glyph="plus" size={18} />
      </ImCircleButton>
    {/if}

    {#if album.assetCount > 0 && sharedLink.allowDownload}
      <ImCircleButton label={$t('slideshow')} size={40} onclick={() => void handleStartSlideshow()}>
        <ImIcon glyph="play" size={17} />
      </ImCircleButton>
      <ImCircleButton label={$t('download')} size={40} onclick={() => void handleDownloadAlbum(album)}>
        <ImIcon glyph="download" size={17} />
      </ImCircleButton>
    {/if}

    {#if sharedLink.showMetadata && publicConfig.map.enabled}
      <AlbumMap {album}>
        {#snippet trigger(open)}
          <ImCircleButton label={$t('map')} size={40} onclick={open}>
            <ImIcon glyph="map" size={17} />
          </ImCircleButton>
        {/snippet}
      </AlbumMap>
    {/if}
  </ImShareBar>
{/if}
