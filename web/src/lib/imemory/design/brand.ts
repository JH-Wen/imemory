import { logoManager } from '@immich/ui';

/**
 * 站内标志。上游页面与 `@immich/ui` 的弹窗都通过 `<Logo>` 取图，在这里换掉一次就全站生效，
 * 不需要逐个改上游组件。图片由 `web/scripts/gen_imemory_brand.py` 生成。
 */
export const applyImBrand = () => {
  const stacked = { light: '/imemory/brand/stacked-light.svg', dark: '/imemory/brand/stacked-dark.svg' };

  logoManager.setLogo({
    stacked,
    stacked_futo: stacked,
    unstacked: { light: '/imemory/brand/inline-light.svg', dark: '/imemory/brand/inline-dark.svg' },
    icon: '/imemory/brand/icon.svg',
  });
};

/**
 * 这些文案说的确实是上游项目本身（购买许可证、官方支持渠道、上游版本发布、官方 App 的安装），
 * 换成 iMemory 反而是错的，保留原文。
 */
const upstreamKeys = /^(buy|purchase_|official_immich|support_|my_immich|obtainium_|version_announcement)/;

const rename = (value: unknown, key = ''): unknown => {
  if (typeof value === 'string') {
    return upstreamKeys.test(key) ? value : value.replaceAll('Immich', 'iMemory');
  }
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.entries(value).map(([child, entry]) => [child, rename(entry, child)]));
  }
  return value;
};

/**
 * 加载语言包时把界面文案里的「Immich」换成「iMemory」。不直接改 `i18n/*.json` 的译文：
 * 那些文件由上游的翻译平台持续更新，改了每次升级都会冲突。
 */
export const withImBrand = (loader: () => Promise<{ default: object }>) => async () => {
  const { default: messages } = await loader();
  return { default: rename(messages) as object };
};
