<script lang="ts">
  import AdminPageLayout from '#lib/components/layouts/AdminPageLayout.svelte';
  import ImAdminOverview from '#lib/imemory/pages/ImAdminOverview.svelte';
  import type { PageData } from './$types';

  let { data }: { data: PageData } = $props();
</script>

<AdminPageLayout breadcrumbs={[{ title: data.meta.title }]}>
  <ImAdminOverview />
</AdminPageLayout>
