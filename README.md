# Yes, Your Grace!

A 1-4 player co-operative 2D side-scrolling run-and-gun for the browser. Built with Godot 4.8 (Web export) and an authoritative Node.js 24 + TypeScript multiplayer server.

## Play now

- **Play in the browser:** https://domino1155.github.io/yes-your-grace/ (GitHub Pages, built by GitHub Actions)
- **Mirror (Freebuff site):** https://realmbreakers-1c4qyq.freebuff.site/

No install is needed. The first click starts the audio.

What you can play on the hosted page: **solo Mission 1 (Bandit Territory)** with all five heroes, and the **Combat Arena** (training dummies and pedestal buffs).

Online co-op rooms need the Node.js game server (see `server/` and `docs/PHASE_10_REPORT.md` section 12.2). Online co-op is not hosted on GitHub Pages.

## All project data

The complete project data is attached to the [v1.0.0 release](https://github.com/Domino1155/yes-your-grace/releases/tag/v1.0.0):

- `yes-your-grace-1.0.0-complete.zip` - 63,356,211 bytes. SHA-256: `75855fede35ee839c6eeadd938a160af65a2e5eda4f99e14186fe6697cd4e151`.
- Content: Godot client (source, assets, audio), Node.js server, shared data, static site Worker, QA tools and tests, docs and evidence, source art, and the ready Godot Web export in `client/build/web`.

This repository holds the README, the GitHub Pages deploy workflow (`.github/workflows/deploy-pages.yml`) and the data archive upload workflow (`.github/workflows/upload-data.yml`).

## Controls

| Action | Key |
| --- | --- |
| Move | A / D |
| Jump | SPACE |
| Crouch | S |
| Attack | Left mouse button (aim with the cursor) |
| Ability | R |
| Block | Right mouse button |
| Dash | SHIFT |
| Potion | Q |
| Interact (rope, rescue, loot, revive) | F |
| Pause | ESC |
| Fullscreen | F11 |

Gamepad bindings are in `client/src/core/input_map.gd`.

## Heroes

| Hero | Role |
| --- | --- |
| Archer | Long range, fast shots, Volley area attack |
| Templar | Front line, Shield for self and allies |
| Berserker | Fast melee, Enrage self buff |
| Healer | Ranged support, Heal area |
| Mage | High damage projectiles, Ice Blast freeze |

## Project layout (inside the release archive)

| Folder | Content |
| --- | --- |
| `client/` | Godot 4.8 project (GDScript, scenes, pixel art, audio) |
| `server/` | Node.js 24 + TypeScript authoritative server (simulation, rooms, WebSocket) |
| `shared/` | Shared data files (heroes, enemies, encounters, balance, loot) and protocol types |
| `site/` | Static site Worker (`worker.mjs`) and site build script |
| `tools/` | Headless test scripts, balance bots, data sync |
| `tests/` | Server and rules tests (`node --test`) |
| `docs/` | Phase reports, roadmap, art direction, QA evidence |
| `art_src/` | Source art files |

## Build and test

```bash
# Server: build and tests
cd server
npm ci
npm test

# Rules and data tests (from the repository root)
node --test tests/

# Web export (needs Godot 4.8 with the Web export templates)
cd client
godot --headless --path . --export-release "Web" build/web/index.html

# Static site payload (Worker hosting)
node site/build_site.mjs
```

After unzipping, run `node tools/sync_client_data.mjs` once to create `client/data/` from `shared/data/`. Do not edit `client/data/` by hand.

## Documentation

In the release archive under `docs/`:

- [Phase 10 Report](docs/PHASE_10_REPORT.md) - final QA, balancing, deployment, known bugs and limits (also in this repository)
- `docs/DEVELOPMENT_ROADMAP.md` - phases 0-10, gates and status
- `docs/ASSET_INVENTORY.md` - sprites, audio and placeholders
- `docs/PHASE_*_REPORT.md` - reports for phases 1-10
- `docs/evidence/` - QA JSON results and screenshots

## Release status

Version 1.0.0 (phase marker 10). The hosted build was tested in Chromium. Not yet verified: Firefox, Edge, Safari, a real-GPU frame rate test, human 2-4 player sessions, and hosted online co-op. See the [Phase 10 Report](docs/PHASE_10_REPORT.md) section 12 for the full list.

## License

No license file is included. All rights are reserved by the author unless a license is added.
