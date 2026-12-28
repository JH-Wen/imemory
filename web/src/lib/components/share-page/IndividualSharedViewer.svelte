<script lang="ts">
  import OnEvents from '#lib/components/OnEvents.svelte';
  import AssetSelectControlBar from '#lib/components/timeline/AssetSelectControlBar.svelte';
  import DownloadAction from '#lib/components/timeline/actions/DownloadAction.svelte';
  import RemoveFromSharedLinkAction from '#lib/components/timeline/actions/RemoveFromSharedLinkAction.svelte';
  import ImCircleButton from '#lib/imemory/components/ImCircleButton.svelte';
  import ImIcon from '#lib/imemory/components/ImIcon.svelte';
  import ImWash from '#lib/imemory/components/ImWash.svelte';
  import ImShareBar from '#lib/imemory/shell/ImShareBar.svelte';
  import { assetMultiSelectManager } from '#lib/managers/asset-multi-select-manager.svelte.ts';
  import { authManager } from '#lib/managers/auth-manager.svelte.ts';
  import type { Viewport } from '#lib/managers/timeline-manager/types.ts';
  import { getAssetInfoQuery } from '#lib/queries/asset.query.ts';
  import { createQuery } from '#lib/queries/client.ts';
  import { Route } from '#lib/route.ts';
  import { dragAndDropFilesStore } from '#lib/stores/drag-and-drop-files.store.ts';
  import { handlePromiseError } from '#lib/utils.ts';
  import { downloadArchive } from '#lib/utils/asset-utils.ts';
  import { fileUploadHandler, openFileUploadDialog } from '#lib/utils/file-uploader.ts';
  import { handleError } from '#lib/utils/handle-error.ts';
  import { toTimelineAsset } from '#lib/utils/timeline-util.ts';
  import { type SharedLinkResponseDto } from '@immich/sdk';
  import { IconButton, toastManager } from '@immich/ui';
  import { mdiSelectAll } from '@mdi/js';
  import { t } from 'svelte-i18n';
  import { goto } from '$app/navigation';
  import GalleryViewer from '../shared-components/gallery-viewer/GalleryViewer.svelte';

  interface Props {
    sharedLink: SharedLinkResponseDto;
    isOwned: boolean;
  }

  let { sharedLink = $bindable(), isOwned }: Props = $props();

  const viewport: Viewport = $state({ width: 0, height: 0 });

  let headerHeight = $state(0);

  let assets = $derived(sharedLink.assets);
  const queries = {
    asset: createQuery(() => ({
      ...getAssetInfoQuery({ ...authManager.params, id: assets[0]?.id ?? '' }),
      enabled: assets.length === 1,
      meta: { error: { toast: 'error_retrieving_asset_information' } },
    })),
  };

  dragAndDropFilesStore.subscribe((value) => {
    if (!(value.isDragging && value.files.length > 0)) {
      return;
    }

    handlePromiseError(handleUploadAssets(value.files));
    dragAndDropFilesStore.set({ isDragging: false, files: [] });
  });

  const downloadAssets = async () => {
    await downloadArchive('imemory-shared', { assetIds: assets.map((asset) => asset.id) });
  };

  const handleUploadAssets = async (files: File[] = []) => {
    try {
      await (!files || files.length === 0 || !Array.isArray(files)
        ? openFileUploadDialog()
        : fileUploadHandler({ files }));

      toastManager.primary();
    } catch (error) {
      handleError(error, $t('errors.unable_to_add_assets_to_shared_link'));
    }
  };

  const handleSelectAll = () => {
    assetMultiSelectManager.selectAssets(assets.map((asset) => toTimelineAsset(asset)));
  };

  const onAssetsDelete = async (assetIds: string[]) => {
    if (assetIds.includes(assets[0].id)) {
      await goto(Route.photos());
    }
  };
</script>

{#if sharedLink?.allowUpload || assets.length > 1}
  <ImWash />

  <section class="px-5 pt-24 pb-6 text-(--im-ink) md:px-10 md:pt-28 md:pb-8" bind:clientHeight={headerHeight}>
    <p class="im-eyebrow">IMEMORY · SHARED</p>
    <h1 class="im-serif mt-2 text-[28px] leading-tight md:text-[34px]">{$t('imemory_share_photos')}</h1>
    <p class="im-caption mt-2 tabular-nums">{$t('items_count', { values: { count: assets.length } })}</p>
    {#if sharedLink.description}
      <p class="mt-3 max-w-prose text-[14px] leading-relaxed whitespace-pre-line text-(--im-ink-soft)">
        {sharedLink.description}
      </p>
    {/if}
  </section>

  <main
    class="isolate mx-4 mb-40 max-h-screen md:mx-10"
    bind:clientHeight={viewport.height}
    bind:clientWidth={viewport.width}
  >
    <GalleryViewer
      {assets}
      assetInteraction={assetMultiSelectManager}
      {viewport}
      pageHeaderOffset={headerHeight}
      allowDeletion={false}
    />
  </main>

  {#if assetMultiSelectManager.selectionActive}
    <header class="fixed inset-s-0 top-0 z-10 w-full">
      <AssetSelectControlBar>
        <IconButton
          shape="round"
          color="secondary"
          variant="ghost"
          aria-label={$t('select_all')}
          icon={mdiSelectAll}
          onclick={handleSelectAll}
        />
        {#if sharedLink?.allowDownload}
          <DownloadAction filename="imemory-shared" />
        {/if}
        {#if isOwned}
          <RemoveFromSharedLinkAction bind:sharedLink />
        {/if}
      </AssetSelectControlBar>
    </header>
  {:else}
    <ImShareBar>
      {#if sharedLink?.allowUpload}
        <ImCircleButton label={$t('add_photos')} size={40} onclick={() => void handleUploadAssets()}>
          <ImIcon glyph="plus" size={18} />
        </ImCircleButton>
      {/if}

      {#if sharedLink?.allowDownload}
        <ImCircleButton label={$t('download')} size={40} onclick={() => void downloadAssets()}>
          <ImIcon glyph="download" size={17} />
        </ImCircleButton>
      {/if}
    </ImShareBar>
  {/if}
{:else if assets.length === 1}
  <OnEvents {onAssetsDelete} />
  {#if queries.asset.data}
    {const asset = $derived(queries.asset.data)}
    {#await import('#lib/components/asset-viewer/AssetViewer.svelte') then { default: AssetViewer }}
      <AssetViewer cursor={{ current: asset }} />
    {/await}
  {/if}
{/if}
