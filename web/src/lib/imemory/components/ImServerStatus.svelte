<script lang="ts">
  import ServerAboutModal from '#lib/modals/ServerAboutModal.svelte';
  import { getAboutInfoQuery, getVersionHistoryQuery } from '#lib/queries/server-info.query.ts';
  import { websocketStore } from '#lib/stores/websocket.ts';
  import { semverToName } from '#lib/utils.ts';
  import { modalManager } from '@immich/ui';
  import { createQuery } from '@tanstack/svelte-query';
  import { t } from 'svelte-i18n';

  const { serverVersion, connected } = websocketStore;
  const about = createQuery(getAboutInfoQuery);
  const history = createQuery(getVersionHistoryQuery);

  function openAbout() {
    if (!about.data) {
      return;
    }
    void modalManager.show(ServerAboutModal, { versions: history.data ?? [], info: about.data });
  }
</script>

<div class="im-server-status" data-online={$connected}>
  <span class="im-server-dot" aria-hidden="true"></span>
  <span>{$connected ? $t('server_online') : $t('server_offline')}</span>
  {#if $connected && $serverVersion}
    <button type="button" class="im-server-version" onclick={openAbout} disabled={!about.data}>
      {semverToName($serverVersion)}
    </button>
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
    border: none;
    background: transparent;
    padding: 0;
    color: var(--im-ink-soft);
    font: inherit;
    font-variant-numeric: tabular-nums;
    cursor: pointer;
  }

  .im-server-version:disabled {
    cursor: default;
  }

  .im-server-version:not(:disabled):hover {
    color: var(--im-ink);
    text-decoration: underline;
  }
</style>
