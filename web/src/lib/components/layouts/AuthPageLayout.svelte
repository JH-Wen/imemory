<script lang="ts">
  import ImLogo from '#lib/imemory/components/ImLogo.svelte';
  import ImWash from '#lib/imemory/components/ImWash.svelte';
  import type { Snippet } from 'svelte';
  import { t } from 'svelte-i18n';

  interface Props {
    title?: string;
    children?: Snippet;
    withHeader?: boolean;
    withBackdrop?: boolean;
  }

  let { title, children, withHeader = true, withBackdrop = true }: Props = $props();
</script>

<ImWash accent="terracotta" />

<section class="relative grid min-h-dvh w-full text-(--im-ink) lg:grid-cols-[minmax(0,1.1fr)_minmax(420px,0.9fr)]">
  {#if withBackdrop}
    <div class="relative hidden overflow-hidden lg:block">
      <img
        src="/imemory/illustrations/login_scene.webp"
        alt=""
        class="absolute inset-0 size-full object-cover"
        draggable="false"
      />
      <div class="absolute inset-0 bg-linear-to-t from-(--im-canvas) via-transparent to-transparent"></div>
      <div class="absolute inset-x-0 bottom-0 p-12">
        <ImLogo size="lg" />
        <p class="im-serif mt-5 max-w-sm text-[30px] leading-[1.2] tracking-[-0.4px]">
          {$t('imemory_login_theme')}
        </p>
        <p class="mt-3 max-w-sm text-[13px] leading-relaxed text-(--im-ink-soft)">
          {$t('imemory_home_subline')}
        </p>
      </div>
    </div>
  {/if}

  <div class="flex min-h-dvh items-center justify-center px-5 py-8 sm:px-8">
    <div class="w-full max-w-[420px]">
      <div class="mb-6 flex items-center justify-center lg:hidden">
        <ImLogo size="md" />
      </div>

      <div class="im-paper px-6 py-7 sm:px-8 sm:py-9">
        {#if withHeader}
          <div class="mb-6">
            <p class="im-eyebrow">IMEMORY</p>
            <h1 class="im-serif mt-2 text-[26px] leading-[1.2] tracking-[-0.3px]">
              {title ?? $t('imemory_login_title')}
            </h1>
            <p class="mt-1.5 text-[12.5px] leading-relaxed text-(--im-ink-faint)">
              {$t('imemory_login_subline')}
            </p>
          </div>
        {/if}

        {@render children?.()}
      </div>

      <div class="mt-5 flex items-center justify-center gap-2">
        <span class="size-[5px] rounded-full bg-(--im-gold)"></span>
        <span class="im-eyebrow text-[9px]">iMEMORY · YOUR OWN SERVER</span>
      </div>
    </div>
  </div>
</section>
