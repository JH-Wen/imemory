import { Route } from '#lib/route.ts';
import { factory } from '#test/common/factories.ts';
import { test } from '#test/medium/fixtures.ts';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const samplesDir = fileURLToPath(new URL('../../../../mobile/test/imemory/samples/', import.meta.url));
const shotsDir = fileURLToPath(new URL('../../../../docs/imemory/design/screenshots/web/', import.meta.url));

const sampleFiles = [
  'sample_lake.jpg',
  'sample_flowers.jpg',
  'sample_forest.jpg',
  'sample_coffee.jpg',
  'sample_seaside.jpg',
  'sample_picnic.jpg',
  'sample_birthday.jpg',
  'sample_cat.jpg',
  'sample_rain.jpg',
  'sample_lake.jpg',
  'sample_forest.jpg',
  'sample_flowers.jpg',
];
const portraitFiles = [
  'portrait_1.jpg',
  'portrait_2.jpg',
  'portrait_3.jpg',
  'portrait_4.jpg',
  'portrait_5.jpg',
  'portrait_6.jpg',
];
const names = ['外婆', '小林', '阿哲', '妈妈', '健一', '美咲', '叔叔', '由纪', '爸爸', '春子', '浩二', '阿姨'];

test.describe('iMemory render', () => {
  test.skip(
    !!process.env.CI || process.env.IMEMORY_SHOTS !== '1',
    'set IMEMORY_SHOTS=1 locally to regenerate the design baselines',
  );

  test.beforeEach(async ({ page, data }) => {
    const months = Array.from({ length: 5 }, (_, index) => ({
      year: 2024,
      month: 12 - index,
      distribution: index % 2 === 0 ? ('very-dense' as const) : ('dense' as const),
      pattern: 'single-day' as const,
    }));
    const assets = data.addTimeline({ months });
    const samples = data.sampleAssets(12);

    await page.addInitScript(() => {
      if (!location.protocol.startsWith('http')) {
        return;
      }
      localStorage.setItem('lang', 'zh-Hans');
      localStorage.setItem('immich-ui-theme', JSON.stringify('light'));
    });

    const media = new Map<string, string>();
    for (const [index, asset] of assets.entries()) {
      media.set(asset.id, sampleFiles[index % sampleFiles.length]);
    }
    for (const [index, asset] of samples.entries()) {
      media.set(asset.id, sampleFiles[index % sampleFiles.length]);
    }

    await page.route('**/api/assets/*/thumbnail*', async (route) => {
      const id = new URL(route.request().url()).pathname.split('/', 4)[3];
      const file = media.get(id) ?? sampleFiles[0];
      await route.fulfill({ body: readFileSync(samplesDir + file), contentType: 'image/jpeg' });
    });
    await page.route('**/api/assets/*/original*', async (route) => {
      const id = new URL(route.request().url()).pathname.split('/', 4)[3];
      const file = media.get(id) ?? sampleFiles[0];
      await route.fulfill({ body: readFileSync(samplesDir + file), contentType: 'image/jpeg' });
    });

    await page.route('**/api/people/*/thumbnail*', async (route) => {
      const id = new URL(route.request().url()).pathname.split('/', 4)[3];
      const index = personIds.indexOf(id);
      await route.fulfill({
        body: readFileSync(samplesDir + portraitFiles[Math.max(0, index) % portraitFiles.length]),
        contentType: 'image/jpeg',
      });
    });

    const personIds: string[] = [];
    for (const name of names) {
      const person = factory.person({ name });
      personIds.push(person.id);
      data.addPeople(person);
    }

    // albums with real covers
    const albumNames = ['春日的湖边', '外婆的生日', '山与雾', '夏天的海', '阳台上的花', '冬天的一杯咖啡'];
    for (const [index, albumName] of albumNames.entries()) {
      const cover = samples[index % samples.length];
      const album = factory.album({
        albumName,
        albumThumbnailAssetId: cover.id,
        assetCount: 3 + index,
        startDate: '2024-03-01T00:00:00.000Z',
        endDate: '2024-03-28T00:00:00.000Z',
      });
      data.addAlbums(album);
      data.addToAlbum(
        album.id,
        samples.slice(0, 8).map((asset) => ({ id: asset.id })),
      );
    }

    data.addMemories(
      factory.memory({
        assets: samples.slice(0, 6),
        memoryAt: '2022-12-04T00:00:00.000Z',
        data: { year: 2022 },
      }),
      factory.memory({
        assets: samples.slice(4, 9),
        memoryAt: '2021-12-04T00:00:00.000Z',
        data: { year: 2021 },
      }),
    );
  });

  test('pages wide', async ({ page, data }) => {
    await page.setViewportSize({ width: 1440, height: 900 });

    await page.goto(Route.photos());
    await page.waitForTimeout(2200);
    await page.screenshot({ path: shotsDir + '03-timeline-wide.png' });

    const sample = data.sampleAssets(1)[0];
    await page.goto(Route.viewAsset({ id: sample.id }));
    await page.waitForTimeout(2200);
    await page.screenshot({ path: shotsDir + '04-viewer-wide.png' });

    await page.goto(Route.albums());
    await page.waitForTimeout(1600);
    await page.screenshot({ path: shotsDir + '05-albums-wide.png' });

    await page.getByText('春日的湖边').click();
    await page.waitForTimeout(1800);
    await page.screenshot({ path: shotsDir + '06-album-wide.png' });

    await page.goto(Route.people());
    await page.waitForTimeout(1800);
    await page.screenshot({ path: shotsDir + '07-people-wide.png' });

    await page.goto(Route.search());
    await page.waitForTimeout(1800);
    await page.screenshot({ path: shotsDir + '08-search-wide.png' });

    await page.goto(Route.userSettings());
    await page.waitForTimeout(1800);
    await page.screenshot({ path: shotsDir + '09-settings-wide.png' });

    await page.goto(Route.admin());
    await page.waitForTimeout(1800);
    await page.screenshot({ path: shotsDir + '10-admin-wide.png' });
  });

  test('narrow', async ({ page }) => {
    await page.setViewportSize({ width: 430, height: 900 });
    await page.goto(Route.home());
    await page.waitForTimeout(2200);
    await page.screenshot({ path: shotsDir + '12-home-narrow.png' });

    await page.locator('.im-orb').click();
    await page.waitForTimeout(900);
    await page.screenshot({ path: shotsDir + '13-menu-narrow.png' });
    await page.keyboard.press('Escape');
    await page.waitForTimeout(500);

    await page.goto(Route.photos());
    await page.waitForTimeout(1800);
    await page.screenshot({ path: shotsDir + '14-timeline-narrow.png' });
  });

  test('dark', async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto(Route.home());
    await page.waitForTimeout(2000);
    await page.locator('.im-orb').click();
    await page.waitForTimeout(800);
    await page.getByRole('group', { name: '主题' }).getByRole('button').nth(1).click();
    await page.waitForTimeout(700);
    await page.screenshot({ path: shotsDir + '16-menu-dark.png' });
    await page.keyboard.press('Escape');
    await page.waitForTimeout(700);
    await page.screenshot({ path: shotsDir + '15-home-dark.png' });
  });

  test('login', async ({ page, context }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    await context.clearCookies();
    await page.goto(Route.login());
    await page.waitForTimeout(2200);
    await page.screenshot({ path: shotsDir + '11-login-wide.png' });
  });

  test('home + menu', async ({ page }) => {
    await page.setViewportSize({ width: 1440, height: 900 });
    await page.goto(Route.home());
    await page.waitForTimeout(6000);
    await page.screenshot({ path: shotsDir + '01-home-wide.png' });

    await page.locator('.im-orb').click();
    await page.waitForTimeout(900);
    await page.screenshot({ path: shotsDir + '02-menu-wide.png' });
  });
});
