<script lang="ts">
  import { assetViewerManager } from '#lib/managers/asset-viewer-manager.svelte.ts';
  import MapModal from '#lib/modals/MapModal.svelte';
  import { getAlbumMapMarkersQuery } from '#lib/queries/album.query.ts';
  import { createQuery } from '#lib/queries/client.ts';
  import { navigate } from '#lib/utils/navigation.ts';
  import { type AlbumResponseDto } from '@immich/sdk';
  import { IconButton, modalManager } from '@immich/ui';
  import { mdiMapOutline } from '@mdi/js';
  import { onDestroy, type Snippet } from 'svelte';
  import { t } from 'svelte-i18n';

  interface Props {
    album: AlbumResponseDto;
    trigger?: Snippet<[() => void]>;
  }

  let { album, trigger }: Props = $props();

  let returnToMap = $state(false);
  const query = createQuery(() => getAlbumMapMarkersQuery(album.id));
  const mapMarkers = $derived(query.data ?? []);

  onDestroy(() => {
    assetViewerManager.showAssetViewer(false);
  });

  $effect(() => {
    if (assetViewerManager.isViewing || !returnToMap) {
      return;
    }

    returnToMap = false;
    void onClick();
  });

  const onClick = async () => {
    const assetIds = await modalManager.show(MapModal, { mapMarkers });
    if (assetIds) {
      await navigate({ targetRoute: 'current', assetId: assetIds[0] });
      returnToMap = true;
    } else {
      returnToMap = false;
    }
  };
</script>

{#if trigger}
  {@render trigger(() => void onClick())}
{:else}
  <IconButton
    variant="ghost"
    shape="round"
    color="secondary"
    icon={mdiMapOutline}
    onclick={onClick}
    aria-label={$t('map')}
  />
{/if}
