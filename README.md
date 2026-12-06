<p align="center">
  <img src="docs/imemory/design/screenshots/mobile/01-home.png" width="220" alt="iMemory on Android">
  &nbsp;&nbsp;
  <img src="docs/imemory/design/screenshots/web/01-home-wide.png" width="560" alt="iMemory on the web">
</p>

<h1 align="center">iMemory</h1>

<p align="center"><b>A self-hosted photo library that feels like a keepsake album.</b><br>Built on <a href="https://github.com/immich-app/immich">Immich</a>, redesigned for remembering.</p>

<p align="center"><b>English</b> | <a href="README.zh-CN.md">简体中文</a></p>

---

iMemory is a personal fork of [Immich](https://github.com/immich-app/immich) (based on upstream release `v3.4.2`).
It keeps Immich's main features — backup, timeline, albums, sharing, people, places, smart search, administration —
and wraps them in a new interface built around one idea: **a photo library should feel like a box of memories, not a file manager.**

The look is warm paper, ink and soft light; the photo is always the hero. There is no tab bar and no permanent sidebar:
the home screen is a single canvas, and everything else opens from one round "aperture" button in the corner.

It runs on a UGREEN NAS at home, deployed from images built by this repository's own CI. The server API is unchanged,
so the official Immich mobile apps keep working against it.

## A look around

### Mobile (Android)

| Home                                                                       | Menu                                                                       | All photos                                                                    | Viewer                                                                       |
| -------------------------------------------------------------------------- | -------------------------------------------------------------------------- | ----------------------------------------------------------------------------- | ---------------------------------------------------------------------------- |
| <img src="docs/imemory/design/screenshots/mobile/01-home.png" width="190"> | <img src="docs/imemory/design/screenshots/mobile/02-menu.png" width="190"> | <img src="docs/imemory/design/screenshots/mobile/06-library.png" width="190"> | <img src="docs/imemory/design/screenshots/mobile/08-viewer.png" width="190"> |

| Albums                                                                       | Search                                                                       | Backup                                                                       | Settings (dark)                                                                     |
| ---------------------------------------------------------------------------- | ---------------------------------------------------------------------------- | ---------------------------------------------------------------------------- | ----------------------------------------------------------------------------------- |
| <img src="docs/imemory/design/screenshots/mobile/09-albums.png" width="190"> | <img src="docs/imemory/design/screenshots/mobile/13-search.png" width="190"> | <img src="docs/imemory/design/screenshots/mobile/21-backup.png" width="190"> | <img src="docs/imemory/design/screenshots/mobile/19-settings-dark.png" width="190"> |

### Web

| Home                                                                             | The "Go to" drawer                                                             |
| -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------ |
| <img src="docs/imemory/design/screenshots/web/01-home-wide.png" width="420">     | <img src="docs/imemory/design/screenshots/web/02-menu-wide.png" width="420">   |
| **Timeline**                                                                     | **Viewer**                                                                     |
| <img src="docs/imemory/design/screenshots/web/03-timeline-wide.png" width="420"> | <img src="docs/imemory/design/screenshots/web/04-viewer-wide.png" width="420"> |
| **Album**                                                                        | **Administration**                                                             |
| <img src="docs/imemory/design/screenshots/web/06-album-wide.png" width="420">    | <img src="docs/imemory/design/screenshots/web/10-admin-wide.png" width="420">  |
| **Dark mode**                                                                    | **Login**                                                                      |
| <img src="docs/imemory/design/screenshots/web/15-home-dark.png" width="420">     | <img src="docs/imemory/design/screenshots/web/11-login-wide.png" width="420">  |

All screenshots are rendered from the real UI with demo data (Flutter screenshot tests and Playwright), and live in
[`docs/imemory/design/screenshots/`](docs/imemory/design/screenshots/).

## Immich vs iMemory

|                     | Immich                                 | iMemory                                                                                                                                                                                                                                                                     |
| ------------------- | -------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Mobile app          | Material UI with a bottom tab bar      | New UI: one-screen home canvas, an aperture button that opens the menu, swipe / tap / back to close it, hand-drawn icons, custom illustrations, a type pairing and paper textures                                                                                           |
| Web app             | Top bar + permanent left sidebar       | New UI: one-screen home at `/home`, a "Go to" drawer behind a round button, a feature overview at `/more`, an admin overview at `/admin`                                                                                                                                    |
| Look and feel       | Neutral blue / grey                    | Warm paper, ink, sage, terracotta and gold; serif headings; light shadows; scroll edges fade instead of cutting off                                                                                                                                                         |
| Dark mode           | Yes                                    | Yes — a separately designed warm dark palette on both mobile and web                                                                                                                                                                                                        |
| Backup at a glance  | Cloud icon in the app bar              | Backup status bar on the mobile home (progress ring, remaining count, and off / preparing / error / done states); redesigned backup page                                                                                                                                    |
| Features            | —                                      | Main upstream features kept — where each one lives is listed in the feature → entry tables ([mobile](docs/imemory/design/feature-parity.md), [web](docs/imemory/design/web.md)); the mobile accent-color / dynamic-color settings are replaced by the fixed iMemory palette |
| Smart search model  | `ViT-B-32__openai` (English-centric)   | `XLM-Roberta-Large-ViT-H-14__frozen_laion5b_s13b_b90k` — search in Chinese, Japanese and English                                                                                                                                                                            |
| UI languages        | Weblate translations                   | New UI copy written for Chinese, English and Japanese; upstream translations untouched                                                                                                                                                                                      |
| Android app         | Official app from the stores           | Self-built APK (`com.jhwen.imemory`, shown as "iMemory") built on GitHub Actions; installs next to the official app (passkey and OAuth login have [limits](docs/imemory/android.md))                                                                                        |
| App icon and splash | Immich                                 | iMemory aperture mark, adaptive icon and Android 12 / iOS splash                                                                                                                                                                                                            |
| Server images       | Official images on GHCR                | Built by this repo's CI and pushed to `ghcr.io/jh-wen/imemory-*`, tagged `<version>-<commit>`                                                                                                                                                                               |
| Deployment          | Docker Compose by hand                 | `just nas-release` waits for CI, pulls on the NAS and checks health; one-command rollback and checked database restore                                                                                                                                                      |
| CI                  | ~30 workflows for the upstream project | 6 workflows that make sense for a fork: images, Android APK, tests, static analysis, migration order (and a disabled mobile build)                                                                                                                                          |
| Server API          | —                                      | Unchanged, so official Immich apps still work                                                                                                                                                                                                                               |

Every change to an upstream file is listed in the [customization log](docs/imemory/README.md#定制清单) (Chinese) so upstream releases can be merged safely.

## Features

The main Immich features are all still here:

- Automatic backup from the phone (foreground and background), album selection, duplicate skipping
- Timeline with a draggable scrubber, memories ("on this day"), favorites, archive, locked folder, trash
- Albums and shared albums, shared links, partner sharing, activity and comments
- People and face recognition, places and the map, tags, folders, external libraries
- Smart search by content, people, text (OCR), metadata and filters
- Photo and video viewer with EXIF details, editing, slideshow, downloads, live photos, RAW, 360° panoramas
- Multi-user, OAuth, API keys, the full administration area (users, jobs, every settings group, server stats, maintenance)

Plus what iMemory adds:

- A redesigned mobile and web UI with a shared design system ([docs](docs/imemory/design/README.md))
- Multilingual smart search out of the box
- Backup status on the mobile home screen
- A self-built Android app that can live next to the official one
- A reproducible build → deploy → rollback pipeline for a home NAS

## Getting started

Deploy to a NAS (one-time setup in [nas-deploy.md](docs/imemory/nas-deploy.md)). Run these from a clean checkout of
`main` that contains the changes you want to release:

```bash
cp nas/nas.env.example nas/nas.env   # NAS host, SSH key, deploy directory
just nas-check                       # SSH, docker and architecture checks
just nas-init                        # first time only
git push                             # pushing main triggers the image build
just nas-release                     # wait for CI → pull on the NAS → start → health check
```

`just nas-release` deploys the commit at the tip of `main` and refuses to run if your checkout is not that commit.
CI builds images for every push to `main` except when all changed files are in its skip list (docs, Markdown,
`mobile/`, `nas/`, …). In that case `just nas-release` reuses the latest successful build, but only if everything
changed since that build is also in the skip list.

If a release goes wrong, roll back with `just nas-rollback`. If the new version already ran a database migration,
restore the pre-migration backup instead with `just nas-restore-db <backup>` — see
[rollback and database backups](docs/imemory/nas-deploy.md).

Develop locally:

```bash
just setup                           # toolchains and dependencies (via mise)
cp docker/example.env docker/.env    # then check UPLOAD_LOCATION and the database settings
just dev                             # hot-reload stack at http://localhost:3000
just web-remote http://<nas>:2283    # or run only the web app against an existing server
just apk                             # build the Android APK on GitHub Actions
```

Run `just` to list every command.

## Documentation

| Document                                                 | What it covers                                                       |
| -------------------------------------------------------- | -------------------------------------------------------------------- |
| [docs/imemory/README.md](docs/imemory/README.md)         | Index and the log of every change to upstream files                  |
| [docs/imemory/design/](docs/imemory/design/README.md)    | Design system, navigation, screens, feature → entry tables           |
| [docs/imemory/workflow.md](docs/imemory/workflow.md)     | Develop → test → release, CI, syncing with upstream                  |
| [docs/imemory/nas-deploy.md](docs/imemory/nas-deploy.md) | NAS deployment, rollback, backups, database restore, troubleshooting |
| [docs/imemory/android.md](docs/imemory/android.md)       | Building, signing and installing the Android app                     |
| [AGENTS.md](AGENTS.md)                                   | Development guidelines                                               |
| [Immich documentation](https://docs.immich.app/)         | Immich itself                                                        |

The iMemory docs are written in Chinese.

## Status

iMemory is a personal project that runs a real family photo library. It tracks Immich release tags (currently `v3.4.2`).
There is no self-built iOS app yet ([why](docs/imemory/workflow.md)), and a few deep upstream screens only received the new
theme rather than a full redesign — those are listed as known limitations in the
[design docs](docs/imemory/design/feature-parity.md).

## License and credits

iMemory is licensed under the [GNU Affero General Public License v3.0](LICENSE), the same as Immich.

All the hard work behind the photo library — the server, machine learning, sync and apps — comes from the
[Immich team and contributors](https://github.com/immich-app/immich/graphs/contributors). iMemory is not affiliated with or
endorsed by Immich or FUTO. If you are looking for a photo solution for yourself, use [Immich](https://immich.app).

> [!WARNING]
> Always follow the [3-2-1](https://www.backblaze.com/blog/the-3-2-1-backup-strategy/) backup plan for your photos and videos.
