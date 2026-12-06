import { Route } from '#lib/route.ts';
import { factory } from '#test/unit/factories.ts';
import { test } from '#test/unit/fixtures.ts';
import { tick } from 'svelte';
import { expect } from 'vitest';
import { page } from 'vitest/browser';
import Page from './+page.svelte';
import { load } from './+page.ts';

test('lists the albums with their sharing state', async ({ data, render, app }) => {
  data.addAlbums(factory.album({ albumName: 'Holiday', shared: false }));
  data.addAlbums(factory.album({ albumName: 'Team', shared: true }));

  await render(Page, load);

  await expect.element(app.albums.card('Holiday').getByText('shared', { exact: true })).not.toBeInTheDocument();
  await expect.element(app.albums.card('Team').getByText('shared', { exact: true })).toBeVisible();
});

test('shows a cover image for an album without a thumbnail', async ({ data, render, app }) => {
  data.addAlbums(factory.album({ albumName: 'Empty', albumThumbnailAssetId: null }));

  await render(Page, load);

  await expect.element(app.albums.card('Empty').getByAltText('Empty')).toBeVisible();
});

test('menu links to the album and library surfaces', async ({ render }) => {
  await render(Page, load);

  const menu = page.getByTestId('im-menu').element() as HTMLElement;
  (menu.ownerDocument.querySelector('.im-orb') as HTMLElement).click();
  await tick();
  const links = [...menu.querySelectorAll('a')].map((link) => link.getAttribute('href'));

  expect(links).toEqual(
    expect.arrayContaining([Route.albums(), Route.people(), Route.search(), Route.favorites(), Route.more()]),
  );
});

test('creating an album navigates to it', async ({ router, render, settle, api, app }) => {
  await router.goto(Route.albums());
  await render(Page, load);

  await app.albums.createAlbumButton.click();
  await settle();

  expect(api.createAlbum).toHaveBeenCalled();
  expect(router.url.pathname).toMatch(/^\/albums\/[0-9a-f-]+$/);
});

test('menu is closed and inert on a narrow screen', async ({ render }) => {
  await page.viewport(500, 800);

  await render(Page, load);

  expect((page.getByTestId('im-menu').element() as HTMLElement).inert).toBe(true);
  await page.viewport(1280, 720);
});

test('menu opens from the orb and closes with Escape', async ({ render }) => {
  await render(Page, load);

  const menu = page.getByTestId('im-menu').element() as HTMLElement;
  expect(menu.inert).toBe(true);

  const doc = menu.ownerDocument;
  (doc.querySelector('.im-orb') as HTMLElement).click();
  await tick();
  expect(menu.inert).toBe(false);

  doc.defaultView?.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
  await tick();
  expect(menu.inert).toBe(true);
});
