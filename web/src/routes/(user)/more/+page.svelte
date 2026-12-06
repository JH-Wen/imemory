<script lang="ts">
  import UserPageLayout from '#lib/components/layouts/UserPageLayout.svelte';
  import ImMorePage from '#lib/imemory/pages/ImMorePage.svelte';
  import { t } from 'svelte-i18n';
</script>

<UserPageLayout title={$t('imemory_nav_more')} eyebrow="IMEMORY · EVERYTHING">
  <ImMorePage />
</UserPageLayout>
