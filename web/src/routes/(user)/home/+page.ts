import { getFormatter } from '#lib/utils/i18n.ts';
import type { PageLoad } from './$types';

export const load = (async () => {
  const $t = await getFormatter();
  return { meta: { title: $t('imemory_home_title') } };
}) satisfies PageLoad;
