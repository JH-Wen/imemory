<script lang="ts">
  import AlbumViewer from '#lib/components/album-page/AlbumViewer.svelte';
  import AuthPageLayout from '#lib/components/layouts/AuthPageLayout.svelte';
  import IndividualSharedViewer from '#lib/components/share-page/IndividualSharedViewer.svelte';
  import { assetViewerManager } from '#lib/managers/asset-viewer-manager.svelte.ts';
  import { authManager } from '#lib/managers/auth-manager.svelte.ts';
  import { createMutation } from '#lib/queries/client.ts';
  import { sharedLinkLoginMutation } from '#lib/queries/shared-link.query.ts';
  import { setSharedLink } from '#lib/utils.ts';
  import { navigate } from '#lib/utils/navigation.ts';
  import { SharedLinkType, type AssetResponseDto, type SharedLinkResponseDto } from '@immich/sdk';
  import { Button, PasswordInput } from '@immich/ui';
  import { onDestroy, tick } from 'svelte';
  import { t } from 'svelte-i18n';

  type Props = {
    data: {
      meta: {
        title: string;
      };

      sharedLink?: SharedLinkResponseDto;
      key?: string;
      slug?: string;
      asset?: AssetResponseDto;
      passwordRequired?: boolean;
    };
  };

  const { data }: Props = $props();

  let { sharedLink, passwordRequired, key, slug, meta } = $state(data);
  let { title } = $state(meta);
  let isOwned = $derived(authManager.authenticated && authManager.user.id === sharedLink?.userId);
  let password = $state('');

  if (passwordRequired) {
    assetViewerManager.showAssetViewer(false);
  }

  const login = createMutation(sharedLinkLoginMutation);

  const onLogin = async (link: SharedLinkResponseDto) => {
    sharedLink = link;
    setSharedLink(link);
    passwordRequired = false;
    title = (link.album ? link.album.albumName : $t('public_share')) + ' - iMemory';
    await tick();
    await navigate(
      { targetRoute: 'current', assetId: null, assetGridRouteSearchParams: assetViewerManager.gridScrollTarget },
      { forceNavigate: true, replace: true },
    );
  };

  const onsubmit = (event: Event) => {
    event.preventDefault();
    login.mutate([{ key, slug, sharedLinkLoginDto: { password } }], { onSuccess: (link) => void onLogin(link) });
  };

  onDestroy(() => {
    setSharedLink(undefined);
  });
</script>

<svelte:head>
  <title>{title}</title>
</svelte:head>
{#if passwordRequired}
  <AuthPageLayout withHeader={false}>
    <p class="im-eyebrow">IMEMORY · SHARED</p>
    <h1 class="im-serif mt-2 text-[26px] leading-[1.2]">{$t('password_required')}</h1>
    <p class="mt-1.5 text-[12.5px] leading-relaxed text-(--im-ink-faint)">{$t('sharing_enter_password')}</p>
    <form class="mt-6 flex flex-col gap-4" novalidate {onsubmit}>
      <PasswordInput autocomplete="off" bind:value={password} placeholder={$t('password')} />
      <Button type="submit" shape="round" size="large" fullWidth>{$t('submit')}</Button>
    </form>
  </AuthPageLayout>
{/if}

{#if !passwordRequired && sharedLink?.type === SharedLinkType.Album}
  <AlbumViewer {sharedLink} />
{/if}
{#if !passwordRequired && sharedLink?.type === SharedLinkType.Individual}
  <div class="immich-scrollbar">
    <IndividualSharedViewer {sharedLink} {isOwned} />
  </div>
{/if}
