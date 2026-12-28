import { withImBrand } from './brand.ts';

const load = async (messages: object) => {
  const { default: renamed } = await withImBrand(() => Promise.resolve({ default: messages }))();
  return renamed;
};

describe('withImBrand', () => {
  it('renames the product in nested messages', async () => {
    await expect(
      load({ welcome_to_immich: '欢迎使用 Immich', admin: { theme_settings_description: '自定义 Immich Web 界面' } }),
    ).resolves.toEqual({
      welcome_to_immich: '欢迎使用 iMemory',
      admin: { theme_settings_description: '自定义 iMemory Web 界面' },
    });
  });

  it('keeps host names and messages about the upstream project', async () => {
    const messages = {
      admin: { map_implications: 'tiles.immich.cloud' },
      purchase_button_buy_immich: 'Buy Immich',
      support_ensure_latest: 'latest version of Immich',
    };
    await expect(load(messages)).resolves.toEqual(messages);
  });
});
