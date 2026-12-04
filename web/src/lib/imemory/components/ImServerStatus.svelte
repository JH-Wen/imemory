<script lang="ts">
  import { websocketStore } from '#lib/stores/websocket.ts';
  import { semverToName } from '#lib/utils.ts';
  import { t } from 'svelte-i18n';

  const { serverVersion, connected } = websocketStore;
</script>

<div class="im-server-status" data-online={$connected}>
  <span class="im-server-dot" aria-hidden="true"></span>
  <span>{$connected ? $t('server_online') : $t('server_offline')}</span>
  {#if $connected && $serverVersion}
    <span class="im-server-version">{semverToName($serverVersion)}</span>
  {/if}
</div>

<style>
  .im-server-status {
    display: inline-flex;
    align-items: center;
    gap: 7px;
    color: var(--im-ink-faint);
    font-size: 11px;
    letter-spacing: 0.2px;
  }

  .im-server-dot {
    width: 6px;
    height: 6px;
    border-radius: 999px;
    background: var(--im-terracotta);
    box-shadow: 0 0 0 3px color-mix(in srgb, var(--im-terracotta) 16%, transparent);
  }

  .im-server-status[data-online='true'] .im-server-dot {
    background: var(--im-sage);
    box-shadow: 0 0 0 3px color-mix(in srgb, var(--im-sage) 18%, transparent);
  }

  .im-server-version {
    color: var(--im-ink-soft);
    font-variant-numeric: tabular-nums;
  }
</style>
