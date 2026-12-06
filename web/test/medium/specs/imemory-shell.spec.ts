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
});
