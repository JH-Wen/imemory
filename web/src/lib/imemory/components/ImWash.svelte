<script lang="ts">
  interface Props {
    accent?: 'sage' | 'terracotta' | 'gold';
    texture?: boolean;
  }

  let { accent = 'sage', texture = true }: Props = $props();

  const glowColor = $derived(
    accent === 'terracotta'
      ? 'var(--im-terracotta-wash)'
      : accent === 'gold'
        ? 'var(--im-gold-wash)'
        : 'var(--im-sage-wash)',
  );
  const glow = $derived(
    `radial-gradient(circle, color-mix(in srgb, ${glowColor} 88%, transparent) 0%, transparent 68%)`,
  );
  const warmGlow = $derived(
    'radial-gradient(circle, color-mix(in srgb, var(--im-gold-wash) 62%, transparent) 0%, transparent 68%)',
  );
</script>

<!--
  页面背景：暖纸底 + 两团很淡的光晕 + 一层纸纹。光始终从左上来，换页时背景保持连续，
  用户不会觉得换了一个 App。fixed 定位让长页面滚动时背景不跟着走。
-->
<div class="pointer-events-none fixed inset-0 -z-10 overflow-hidden bg-(--im-canvas)" aria-hidden="true">
  <div class="absolute top-[-220px] left-[-160px] size-[620px] rounded-full" style:background={glow}></div>
  <div class="absolute right-[-220px] bottom-[-260px] size-[680px] rounded-full" style:background={warmGlow}></div>
  {#if texture}
    <div class="im-grain absolute inset-0"></div>
  {/if}
</div>
