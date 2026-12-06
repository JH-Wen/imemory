import { Route } from '#lib/route.ts';
import { expect, test } from '#test/medium/fixtures.ts';

test.describe('iMemory shell', () => {
  test('keys pressed in the open drawer do not reach the timeline', async ({ page, data, app }) => {
    data.addTimeline({ years: 1 });
    await page.goto(Route.photos());
    await expect(page.locator('#asset-grid')).toBeVisible();

    await app.menu.open();
    await expect(page.getByTestId('im-menu')).not.toHaveAttribute('inert');
    await page.keyboard.press('Control+a');
    await expect(page.getByTestId('control-bar')).toHaveCount(0);

    await page.getByTestId('im-menu').getByRole('heading', { level: 2 }).click();
    await page.keyboard.press('Control+a');
    await expect(page.getByTestId('control-bar')).toHaveCount(0);

    await page.keyboard.press('Escape');
    await expect(page.getByTestId('im-menu')).toHaveAttribute('inert');
    await expect(page.getByTestId('control-bar')).toHaveCount(0);
  });

  test('Escape closes a modal opened from the drawer before the drawer itself', async ({ page, api, app }) => {
    await page.goto(Route.photos());
    await app.menu.open();
    const version = page.locator('.im-server-version');
    await expect(async () => {
      api.emit('on_server_version', { major: 3, minor: 4, patch: 2 });
      await expect(version).toBeEnabled({ timeout: 1000 });
    }).toPass();
    await version.click();
    const about = page.locator('[role="dialog"]:not([data-testid="im-menu"])');
    await expect(about).toBeVisible();

    await page.keyboard.press('Escape');
    await expect(about).toHaveCount(0);
    await expect(page.getByTestId('im-menu')).not.toHaveAttribute('inert');

    await page.keyboard.press('Escape');
    await expect(page.getByTestId('im-menu')).toHaveAttribute('inert');
  });
});
