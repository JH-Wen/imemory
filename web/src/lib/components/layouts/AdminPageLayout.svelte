<script lang="ts">
  import ImShell from '#lib/imemory/shell/ImShell.svelte';
  import type { HeaderButtonActionItem } from '#lib/types.ts';
  import { MenuItemType, type BreadcrumbItem } from '@immich/ui';
  import type { Snippet } from 'svelte';

  type Props = {
    breadcrumbs: BreadcrumbItem[];
    actions?: Array<HeaderButtonActionItem | MenuItemType>;
    children?: Snippet;
  };

  let { breadcrumbs, actions, children }: Props = $props();

  const title = $derived(breadcrumbs.at(-1)?.title ?? '');
  const trail = $derived(
    breadcrumbs
      .slice(0, -1)
      .map((item) => item.title)
      .filter(Boolean)
      .join(' / '),
  );
</script>

<!--
  管理后台与用户端共用同一套外壳与菜单逻辑：右边抽屉里换成管理入口，
  不再保留上游的左侧后台导航，避免「网页端一半是相册、一半是后台」的割裂。
-->
<ImShell {title} description={trail || undefined} eyebrow="IMEMORY · ADMIN" {actions} variant="admin">
  {@render children?.()}
</ImShell>
