<script lang="ts">
  import ImWash from '#lib/imemory/components/ImWash.svelte';
  import ImShareBar from '#lib/imemory/shell/ImShareBar.svelte';
  import { t } from 'svelte-i18n';
  import { page } from '$app/state';

  // code 由 hooks.client.ts 的 handleError 附上，SvelteKit 的 Error 类型里没有
  const error = $derived(page.error as { message: string; code?: string | number } | null);
</script>

<svelte:head>
  <title>{$t('error')} - iMemory</title>
</svelte:head>

<ImWash accent="terracotta" />
<ImShareBar />

<main class="flex min-h-dvh flex-col items-center justify-center px-5 py-24 text-(--im-ink)">
  <div class="im-paper w-full max-w-md px-7 py-9 text-center md:px-10">
    <img
      src="/imemory/illustrations/empty_search.webp"
      alt=""
      class="mx-auto w-44 rounded-[20px] object-cover"
      draggable="false"
    />
    <p class="im-eyebrow mt-7">IMEMORY · SHARED</p>
    <h1 class="im-serif mt-2 text-[26px] leading-tight">{$t('errors.page_not_found')}</h1>
    <p class="mt-3 text-[13px] leading-relaxed text-balance text-(--im-ink-soft)">{$t('imemory_share_unavailable')}</p>
    {#if error?.message && error.code !== 404}
      <p class="im-caption mt-4">{error.message}</p>
    {/if}
  </div>
</main>
