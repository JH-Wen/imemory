<script lang="ts">
  interface Props {
    size?: 'sm' | 'md' | 'lg';
    class?: string;
  }

  let { size = 'md', class: className = '' }: Props = $props();

  const fontSize = $derived(size === 'sm' ? '17px' : size === 'lg' ? '30px' : '22px');
</script>

<span class="inline-flex items-baseline gap-[7px] leading-none select-none {className}">
  <span class="im-serif text-(--im-ink)" style:font-size={fontSize} style:letter-spacing="-0.5px"> iMemory </span>
  <svg
    viewBox="0 0 34 12"
    width={size === 'lg' ? 38 : 28}
    height="10"
    fill="none"
    stroke="var(--im-terracotta)"
    stroke-width="1.4"
    stroke-linecap="round"
    aria-hidden="true"
    class="-translate-y-px"
  >
    <path d="M2 8.6c5.2-4.6 10.4-6.4 15.6-5.4 3.4.6 5.6 2.2 7 4.8" />
  </svg>
</span>
