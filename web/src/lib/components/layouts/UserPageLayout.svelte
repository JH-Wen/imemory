<script lang="ts" module>
  export const headerId = 'user-page-header';
</script>

<script lang="ts">
  import ImShell from '#lib/imemory/shell/ImShell.svelte';
  import type { HeaderButtonActionItem } from '#lib/types.ts';
  import { type MenuItemType } from '@immich/ui';
  import type { Snippet } from 'svelte';

  interface Props {
    hideNavbar?: boolean;
    title?: string | undefined;
    description?: string | undefined;
    eyebrow?: string | undefined;
    scrollbar?: boolean;
    actions?: Array<HeaderButtonActionItem | MenuItemType>;
    sidebar?: Snippet;
    buttons?: Snippet;
    children?: Snippet;
  }

  let {
    hideNavbar = false,
    title = undefined,
    description = undefined,
    eyebrow = undefined,
    scrollbar = true,
    actions = [],
    sidebar: _,
    buttons,
    children,
    ...rest
  }: Props = $props();
</script>

<!--
  iMemory 外壳：不再渲染上游的常驻顶栏与左侧栏。导航只在右下角的光圈里，
  页面自己只关心标题、动作与内容。`actions` / `buttons` 的契约与上游一致，
  所以所有既有页面不用改。
-->
<ImShell
  {title}
  {description}
  {eyebrow}
  {actions}
  {scrollbar}
  {buttons}
  bare={hideNavbar}
  selecting={hideNavbar}
  {...rest}
>
  {@render children?.()}
</ImShell>
