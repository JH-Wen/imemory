<script lang="ts">
  // 地点页顶部的「足迹」星图（与移动端同一套规则，见 data/im-footprint.ts）。
  // 同时也是这一页的地图入口：右上角「看地图」进入完整地图；点区域进入它的照片，
  // 区域里有多个地点（东京都的各个区）时在星图下面展开列表再选。
  import ImIcon from '#lib/imemory/components/ImIcon.svelte';
  import {
    NODE_TOP,
    compactCount,
    footprintPlan,
    footprintStops,
    footprintWeight,
    nodeWidth,
    type FootprintCity,
  } from '#lib/imemory/data/im-footprint.ts';
  import { imPlaceNames } from '#lib/imemory/data/place-names.svelte.ts';
  import { createPreloadedQuery } from '#lib/queries/client.ts';
  import { getUserConfigQuery } from '#lib/queries/config-user.query.ts';
  import { Route } from '#lib/route.ts';
  import { lang, locale } from '#lib/stores/preferences.store.ts';
  import { getFootprint } from '@immich/sdk';
  import { t } from 'svelte-i18n';

  interface Props {
    /** 搜索时隐藏但保持挂载，避免清空搜索后重新取数。 */
    hidden?: boolean;
  }

  let { hidden = false }: Props = $props();

  // 地图入口跟着「地图是否启用」走，而不是跟着城市数：不足两城时退成一行入口，地图关闭时不给入口。
  const configQuery = createPreloadedQuery(getUserConfigQuery);
  const mapEnabled = $derived(configQuery.data.map.enabled);

  const BASE_HEIGHT = 240;

  let cities: FootprintCity[] = $state([]);
  let width = $state(0);
  let selected: string | undefined = $state();

  // 口径是「我的足迹」：服务端只算本人、未归档的照片和视频，按区域聚合并按界面语言本地化（不改照片里存的原名）。
  // 同一次请求还带回地点列表里每个城市的显示名，写进 imPlaceNames 供列表与搜索使用。
  // 进入页面、切换界面语言时重新取；搜索时组件只是隐藏、不卸载，清空搜索不会重新请求。
  $effect(() => {
    const language = $lang;
    let cancelled = false;
    getFootprint({ language })
      .then((footprint) => {
        if (cancelled) {
          return;
        }
        cities = footprint.regions.map((region) => ({ ...region, firstSeen: Date.parse(region.firstSeen) }));
        imPlaceNames.set(footprint.places);
      })
      .catch(() => {
        // 星图只是预览：取不到就不画星图，下面仍保留一行地图入口；地点列表退回原名（不留上一次、可能是别的语言的译名）。
        if (!cancelled) {
          cities = [];
          imPlaceNames.set([]);
        }
      });
    return () => {
      cancelled = true;
    };
  });

  // 名字实际有多宽就给多宽（用页面字体在 canvas 上量），长的罗马字地名也不被截断。
  const measureContext = typeof document === 'undefined' ? null : document.createElement('canvas').getContext('2d');
  const fontFamily = typeof document === 'undefined' ? 'sans-serif' : getComputedStyle(document.body).fontFamily;
  const measure = (text: string, weight: number, px: number) => {
    if (!measureContext) {
      return text.length * px * 0.62;
    }
    // eslint-disable-next-line tscompat/tscompat
    measureContext.font = `${weight} ${px}px ${fontFamily}`;
    return measureContext.measureText(text).width;
  };

  const stops = $derived(footprintStops(cities));
  const measured = $derived(stops.map((stop) => nodeWidth(stop.name, stop.count, measure)));
  // 高度与位置一起算：窄屏上要多分几行才能把南北关系摆对时，画布会加高。
  const plan = $derived(width > 0 ? footprintPlan(stops, width, BASE_HEIGHT, measured) : undefined);
  const canvasHeight = $derived(plan?.height ?? BASE_HEIGHT);
  const positions = $derived(plan?.positions ?? []);
  // 画布比名字还窄时布局会把标签收窄，渲染用同一个宽度
  const widths = $derived(plan?.widths ?? measured);
  const selectedRegion = $derived(stops.find((stop) => stop.key === selected));
  const total = $derived(cities.reduce((sum, city) => sum + city.count, 0));

  // 航迹：相邻两站之间向上拱的二次曲线；两端沿切线各缩进 11px，虚线从邮戳边上出发。
  const INSET = 11;
  const arcs = $derived(
    positions.slice(1).map((to, i) => {
      const from = positions[i];
      const length = Math.hypot(to.x - from.x, to.y - from.y);
      if (length <= INSET * 2) {
        return '';
      }
      const nx = -(to.y - from.y) / length;
      const ny = (to.x - from.x) / length;
      const bend = Math.min(28, length * 0.22) * (ny < 0 ? 1 : -1);
      const cx = (from.x + to.x) / 2 + nx * bend;
      const cy = (from.y + to.y) / 2 + ny * bend;
      const toward = (p: { x: number; y: number }) => {
        const d = Math.hypot(cx - p.x, cy - p.y) || 1;
        return { x: p.x + ((cx - p.x) / d) * INSET, y: p.y + ((cy - p.y) / d) * INSET };
      };
      const start = toward(from);
      const end = toward(to);
      return `M ${start.x} ${start.y} Q ${cx} ${cy} ${end.x} ${end.y}`;
    }),
  );
</script>

{#snippet stamp(stop: FootprintCity)}
  <span class="dot"><span class="core"></span></span>
  <span class="label">
    <span class="name">{stop.name}</span>
    <span class="count">{compactCount(stop.count)}</span>
  </span>
{/snippet}

{#if stops.length >= 2}
  <section class="im-footprint im-paper" aria-label={$t('imemory_footprint_title')} {hidden}>
    <header>
      <h2 class="im-serif">{$t('imemory_footprint_title')}</h2>
      <span class="summary">
        {$t('imemory_footprint_summary', {
          values: { cities: cities.length.toLocaleString($locale), photos: total.toLocaleString($locale) },
        })}
      </span>
      {#if mapEnabled}
        <a class="open-map im-press" href={Route.map()}>
          {$t('imemory_footprint_open_map')}
          <ImIcon glyph="arrowUpRight" size={14} />
        </a>
      {/if}
    </header>

    <div class="canvas" style:height="{canvasHeight}px" bind:clientWidth={width}>
      <svg class="chart" {width} height={canvasHeight} aria-hidden="true">
        <defs>
          <pattern id="im-footprint-grid" width="7" height="28" patternUnits="userSpaceOnUse" y="20">
            <circle class="grid-dot" cx="1" cy="0.6" r="0.6" />
          </pattern>
        </defs>
        <rect class="grid" {width} height={canvasHeight} fill="url(#im-footprint-grid)" />
        {#each arcs as d, i (i)}
          {#if d}
            <path class="arc" {d} style:animation-delay="{i * 160}ms" />
          {/if}
        {/each}
        <g class="compass" transform="translate({width - 18} {canvasHeight - 22})">
          <text y="-12" text-anchor="middle">N</text>
          <path d="M 0 -9 L 3 3 L 0 1 L -3 3 Z" />
        </g>
      </svg>

      {#each stops as stop, i (stop.key)}
        {const weight = $derived(footprintWeight(stop.count, stops))}
        {const size = $derived(11 + 13 * weight)}
        {const position = $derived(positions[i])}
        {const single = $derived(stop.places.length <= 1)}
        {#if position}
          {#if single}
            <a
              class="stamp im-press"
              class:first={i === 0}
              href={Route.search({ city: stop.places[0]?.city ?? stop.name })}
              style:left="{position.x - widths[i] / 2}px"
              style:top="{position.y - NODE_TOP}px"
              style:width="{widths[i]}px"
              style:--weight={weight}
              style:--size="{size}px"
              style:animation-delay="{(i / stops.length) * 480}ms"
              title="{stop.name} · {stop.count.toLocaleString($locale)}"
            >
              {@render stamp(stop)}
            </a>
          {:else}
            <button
              type="button"
              class="stamp im-press"
              class:first={i === 0}
              class:active={selected === stop.key}
              onclick={() => (selected = selected === stop.key ? undefined : stop.key)}
              aria-expanded={selected === stop.key}
              style:left="{position.x - widths[i] / 2}px"
              style:top="{position.y - NODE_TOP}px"
              style:width="{widths[i]}px"
              style:--weight={weight}
              style:--size="{size}px"
              style:animation-delay="{(i / stops.length) * 480}ms"
              title="{stop.name} · {stop.count.toLocaleString($locale)}"
            >
              {@render stamp(stop)}
            </button>
          {/if}
        {/if}
      {/each}
    </div>

    {#if selectedRegion}
      <div class="members">
        <span class="members-title">
          {$t('imemory_footprint_region_caption', {
            values: { name: selectedRegion.name, places: selectedRegion.places.length },
          })}
        </span>
        <div class="members-list">
          {#each selectedRegion.places as member (member.city)}
            <a class="member im-press" href={Route.search({ city: member.city })}>
              <span>{member.name}</span>
              <span class="count">{compactCount(member.count)}</span>
            </a>
          {/each}
        </div>
      </div>
    {/if}
  </section>
{:else if mapEnabled}
  <a class="map-row im-paper im-press" href={Route.map()} {hidden}>
    <span class="map-row-icon"><ImIcon glyph="globe" size={18} /></span>
    <span class="map-row-label">{$t('imemory_places_open_map')}</span>
    <ImIcon glyph="arrowUpRight" size={16} />
  </a>
{/if}

<style>
  .im-footprint {
    margin-bottom: 1.5rem;
    padding: 0.9rem 1rem 0.25rem;
    overflow: hidden;
  }

  header {
    display: flex;
    align-items: baseline;
    gap: 0.6rem;
  }

  h2 {
    font-size: 1.15rem;
    color: var(--im-ink);
  }

  .summary {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font-size: 0.75rem;
    color: var(--im-ink-faint);
  }

  /* 搜索时用 hidden 隐藏但保持挂载；下面的 display 会覆盖浏览器默认的 [hidden] 样式，这里补回来。 */
  .im-footprint[hidden],
  .map-row[hidden] {
    display: none;
  }

  .map-row {
    display: flex;
    align-items: center;
    gap: 0.75rem;
    margin-bottom: 1.5rem;
    padding: 0.7rem 1rem;
    color: var(--im-ink-soft);
  }

  .map-row-icon {
    display: grid;
    place-items: center;
    width: 2.25rem;
    height: 2.25rem;
    border-radius: 999px;
    background: var(--im-sage-wash);
    color: var(--im-sage-deep);
  }

  .map-row-label {
    flex: 1;
    font-weight: 600;
    color: var(--im-ink);
  }

  .open-map {
    display: inline-flex;
    align-items: center;
    gap: 0.15rem;
    padding: 0.3rem 0.5rem;
    border-radius: 999px;
    font-size: 0.78rem;
    font-weight: 600;
    color: var(--im-sage-deep);
  }

  .open-map:hover {
    background: var(--im-sage-wash);
  }

  .canvas {
    position: relative;
  }

  .chart {
    position: absolute;
    inset: 0;
  }

  .grid-dot {
    fill: var(--im-line);
  }

  .arc {
    fill: none;
    stroke: var(--im-terracotta);
    stroke-opacity: 0.75;
    stroke-width: 1.3;
    stroke-linecap: round;
    stroke-dasharray: 3.5 3.5;
    animation: im-footprint-draw 560ms cubic-bezier(0.18, 0.82, 0.22, 1) both;
  }

  .compass text {
    font-family: var(--font-serif);
    font-size: 9px;
    font-weight: 700;
    fill: var(--im-ink-faint);
  }

  .compass path {
    fill: var(--im-ink-faint);
    opacity: 0.7;
  }

  .stamp {
    position: absolute;
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 2px;
    animation: im-footprint-drop 560ms cubic-bezier(0.34, 1.42, 0.58, 1) both;
  }

  .dot {
    display: grid;
    place-items: center;
    width: var(--size);
    height: var(--size);
    margin-top: calc((24px - var(--size)) / 2);
    margin-bottom: calc((24px - var(--size)) / 2);
    border-radius: 999px;
    border: 1.4px solid var(--im-sage);
    /* 照片越多填色越深：在淡底与主色之间按权重混合。 */
    background: color-mix(in srgb, var(--im-sage) calc(8% + 60% * var(--weight)), var(--im-sage-wash));
  }

  .core {
    width: calc(var(--size) * 0.34);
    height: calc(var(--size) * 0.34);
    border-radius: 999px;
    background: var(--im-sage-deep);
  }

  .first .dot {
    border-color: var(--im-gold);
    background: color-mix(in srgb, var(--im-gold) calc(8% + 60% * var(--weight)), var(--im-gold-wash));
  }

  .first .core {
    background: var(--im-terracotta-deep);
  }

  .label {
    display: inline-flex;
    align-items: baseline;
    gap: 3px;
    max-width: 100%;
    padding: 1px 4px;
    border-radius: 4px;
    background: color-mix(in srgb, var(--im-surface) 88%, transparent);
  }

  .name {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font-size: 11px;
    font-weight: 600;
    color: var(--im-ink);
  }

  .first .name {
    font-weight: 700;
  }

  .count {
    flex: none;
    font-size: 9.5px;
    font-variant-numeric: tabular-nums;
    color: var(--im-ink-faint);
  }

  .stamp {
    border: 0;
    background: none;
    padding: 0;
    cursor: pointer;
  }

  .stamp.active .label {
    outline: 1px solid var(--im-sage);
  }

  .members {
    padding: 0.25rem 0 0.75rem;
  }

  .members-title {
    display: block;
    margin-bottom: 0.4rem;
    font-size: 0.75rem;
    color: var(--im-ink-faint);
  }

  .members-list {
    display: flex;
    flex-wrap: wrap;
    gap: 0.4rem;
  }

  .member {
    display: inline-flex;
    align-items: baseline;
    gap: 0.3rem;
    padding: 0.3rem 0.65rem;
    border-radius: 999px;
    background: var(--im-sage-wash);
    color: var(--im-ink);
    font-size: 0.8rem;
  }

  .member:hover {
    color: var(--im-sage-deep);
  }

  .stamp:hover .name {
    color: var(--im-sage-deep);
  }

  @keyframes im-footprint-draw {
    from {
      opacity: 0;
    }
    to {
      opacity: 1;
    }
  }

  @keyframes im-footprint-drop {
    from {
      opacity: 0;
      transform: translateY(-4px) scale(0.7);
    }
    to {
      opacity: 1;
      transform: none;
    }
  }

  @media (prefers-reduced-motion: reduce) {
    .arc,
    .stamp {
      animation: none;
    }
  }
</style>
