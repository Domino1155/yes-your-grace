# Cross-Browser and Sound Check: Report

| Field | Value |
| --- | --- |
| Date | 2026-12-23 |
| Scope | QA check only: the same scripted smoke flow in Chromium, Firefox and Edge, and a sound check (offline WAV analysis of all 51 audio files plus a runtime audio check in the browser). No game code, data or server code changed |
| Build | Local Web export with the Phase 13 feedback feature (`client/build/web`), local Node server on port 3000, same origin |
| Evidence | `docs/art/xb_*.png` (browser screenshots from this run); scratch script `shots/xb/smoke.mjs` (not in the repository sync) |
| Status | check done; limits listed in §6 |

---

## 1. Result in one sentence

The same smoke flow (menu, hero select, Mission 1 briefing, intro cutscene, play with real input, pause and resume) passed in **Chromium 161, Firefox 162 and Edge 159** with **zero script or console errors**, and the sound check found every audio file free of clipping with clean loops, a non-silent output stream in Chromium and Edge, and a correct audio state in all three browsers — but **no person listened to the sound**, and Firefox output could not be measured in this VM (no sound device).

---

## 2. Browsers and how they ran

| Browser | Version | Mode | Rendering |
| --- | --- | --- | --- |
| Chromium (Playwright build) | 161.0.8219.4 | Headless, default autoplay policy | SwiftShader (software WebGL2) |
| Firefox (Playwright build) | 162.0.1 | Real window on a virtual X display (Xvfb 1600 × 1000) | Mesa llvmpipe (software WebGL2) |
| Microsoft Edge for Linux | 159.0.4402.72 | Headless, default autoplay policy | SwiftShader (software WebGL2) |

- The VM has no root access and no browser libraries, so all three browsers were downloaded and run from user directories with local libraries. Edge is the official `microsoft-edge-stable` .deb, extracted without installing.
- **Firefox headless has no WebGL in this VM** ("The following features required to run Godot projects on the Web are missing: WebGL2"). Firefox therefore ran in a normal window on Xvfb with software GL; Chromium and Edge ran headless.
- Viewport 1280 × 720 (canvas 1280 × 720, pixel ratio 1). Page: `http://127.0.0.1:3000/` (the local server with the Phase 13 feedback build).
- The VM has **no audio device** (`/dev/snd` does not exist). Chromium and Edge use their built-in silent audio sink; Firefox cannot start audio in this VM (see §4.3).

---

## 3. Cross-browser smoke flow

One script (`shots/xb/smoke.mjs`) ran the same steps in each browser. Real mouse clicks and key presses go through the browser input pipeline; debug helpers are used only to skip the 51.5 s cutscene.

| Step | Chromium 161 | Firefox 162 | Edge 159 |
| --- | --- | --- | --- |
| Load, click to start → main menu | Pass | Pass | Pass |
| Time from navigation to main menu (software rendering) | 62.0 s | 64.4 s | 62.4 s |
| Main menu: 7 buttons, focus `PLAY SOLO` | Pass | Pass | Pass |
| Click `PLAY SOLO` → character select: 5 heroes, `START` disabled (`SELECT A HERO`) | Pass | Pass | Pass |
| Click first hero card → selected `archer`; click `START` → Mission 1 briefing (`mission_1_bandit_territory`, paused) | Pass | Pass | Pass |
| Click `BEGIN` → cutscene `mission_1_intro` playing, skippable, about 2.5 s of 51.5 s | Pass (2.45 s) | Pass (2.66 s) | Pass (2.64 s) |
| Skip cutscene → mission play: screen `mission`, not paused, overlay `none` | Pass | Pass | Pass |
| Real input: canvas click, hold `D` 0.9 s, `Space`, three left clicks, one right click | Pass | Pass | Pass |
| State after input | facing right, on ground, HP 90 / 90, mana 80 / 80 | same | same |
| `ESC` → pause menu: paused, focus `RESUME`, `SEND FEEDBACK` button present | Pass | Pass | Pass |
| `ESC` → resumed (not paused) | Pass | Pass | Pass |
| Page errors / console errors / `window.__rbErrors` | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |
| Automatic error reports (seen / sent / failed) | 0 / 0 / 0 | 0 / 0 / 0 | 0 / 0 / 0 |
| Screen transitions | 6 | 6 | 6 |
| FPS in Mission 1 (software rendering only) | 16–18 | 24 | 14–22 |

Screenshots from this run (canvas capture 1280 × 720):

- [Firefox main menu](art/xb_firefox_menu.png)
- [Firefox cutscene, mission 1 intro](art/xb_firefox_cutscene.png)
- [Firefox Mission 1 play](art/xb_firefox_mission_play.png)
- [Edge main menu](art/xb_edge_menu.png)
- [Edge Mission 1 play](art/xb_edge_mission_play.png)
- [Chromium Mission 1 play](art/xb_chromium_mission_play.png)

The FPS and start times above come from software rendering on a shared VM without a GPU. They are **not** performance results for real machines; the earlier Chromium numbers (Phase 10) and real hardware remain the reference.

---

## 4. Sound check

### 4.1 Offline analysis of all 51 audio files

Every file in `client/assets/audio/` was decoded and analysed (RMS, peak, clipping, DC offset, near-silent share, loop seam between the last and first sample; script `/tmp/audio_check.py`, results `/tmp/audio_check.json`).

| Group | Files | Format | Clipped samples | Peak (dBFS) | RMS (dBFS) | DC offset | Loop seam |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Music | 6 | 16-bit mono, 22.05 kHz | 0 | −1.5 to −1.3 | −16.3 to −14.4 | 0.0000 | 0.000 (all 6) |
| Ambience | 2 | 16-bit mono, 22.05 kHz | 0 | −6.0 | −21.4 to −18.3 | 0.0000 | 0.000 (both) |
| Sound effects | 43 | 16-bit mono, 22.05 kHz | 0 | −3.4 to −1.7 | −20.3 to −6.0 | at most 0.0034 | 0.000 (all 43) |

| File | Length | RMS | Peak | Near-silent |
| --- | --- | --- | --- | --- |
| `music_menu` | 19.20 s | −15.1 dBFS | −1.5 | 0.1 % |
| `music_explore` | 17.14 s | −16.0 dBFS | −1.5 | 0.1 % |
| `music_combat` | 13.33 s | −15.2 dBFS | −1.4 | 0.1 % |
| `music_boss` | 12.31 s | −15.5 dBFS | −1.3 | 0.1 % |
| `jingle_victory` | 3.40 s | −16.3 dBFS | −1.3 | 9.6 % |
| `jingle_defeat` | 3.00 s | −14.4 dBFS | −1.5 | 0.1 % |
| `ambience_forest` | 12.00 s | −21.4 dBFS | −6.0 | 0.1 % |
| `ambience_hall` | 12.00 s | −18.3 dBFS | −6.0 | 0.1 % |

- Every music and ambience file loops cleanly (seam value 0.000 = no jump at the loop point) and none is clipped. All music tracks are in the Phase 9 length range.
- **Loudest sound effects (RMS):** `ui_deny` −6.0, `cast_fail` −6.5, `ui_confirm` −8.1, `rally` −8.5, `summon_horn` −8.5, `pickup` −8.8, `ui_back` −8.9, `ui_move` −8.9 dBFS — about **+6 to +9 dB louder than the music bed** (music RMS about −15 dBFS). The next loudest are `boss_roar` −10.5 and `chest_open` −10.9.
- **Long quiet parts (near-silent share):** `rescue` 30.8 %, `knife_throw` 25.9 %, `reward` 25.8 %, `fireball_cast` 20.7 %, `buff` 18.1 %, `enemy_slash` 17.5 %, `boss_roar` 12.5 %. The audible part of these effects comes late or is short relative to the file length.
- **Very short:** `ui_move` 0.04 s, `step` 0.06 s, `hit` 0.11 s, `arrow_hit` 0.12 s.

### 4.2 Runtime: the game's own audio state (all three browsers)

`Audio.get_debug_state()` was read at each step. Chromium, Firefox and Edge showed the same values:

| Step | Music / ambience | SFX log | Missing files |
| --- | --- | --- | --- |
| Main menu (after the first click) | unlocked, `menu` playing | `ui_move` ×2 | none |
| Character select | `menu` playing | + `ui_confirm` | none |
| Mission 1 briefing | `menu` playing, ambience off | 8 events | none |
| Mission 1 play | `explore` playing, `forest` ambience playing; log `menu → explore` | + `ui_back` | none |
| After move / jump / clicks | `explore` + `forest` still playing | 13 events: `ui_move` ×2, `ui_confirm` ×2, `ui_move`, `ui_confirm`, `ui_confirm`, `ui_back`, `bow_shot` ×4 | none |
| Pause menu open | `explore` + `forest` still playing | unchanged | none |

- Every requested audio file was found and loaded (`missing` stayed empty in all three browsers).
- The pause menu does **not** silence music or ambience; they keep playing while paused (same in all three browsers). Note it here; see §7.

### 4.3 Runtime: measured output stream (Web Audio tap)

A test hook wrapped `AudioNode.connect` before the game loaded and put an `AnalyserNode` on the path to the audio output (through a zero-gain branch, so it does not change the sound). It measured the actual mixed output stream every 180 ms.

| Browser | AudioContext | Menu music tap | Briefing tap | Mission 1 (explore + forest) tap |
| --- | --- | --- | --- | --- |
| Chromium 161 | running, clock advancing (64.96 → 65.74 s) | RMS 0.024, peak 0.078 | RMS 0.025, peak 0.075 | RMS 0.023, peak 0.086 |
| Edge 159 | running, clock advancing (65.12 → 65.71 s) | RMS 0.026, peak 0.091 | RMS 0.025, peak 0.076 | RMS 0.031, peak 0.123 |
| Firefox 162 | **suspended**, time stays 0 | 0 | 0 | 0 |

- Values are full-scale fractions (1.0 = digital full scale). RMS 0.02–0.03 is about −32 to −30 dBFS in the tap window: the output carries a real, non-silent music mix at the default volume (the WAV files themselves are −15 to −16 dBFS RMS, so the game plays them below full scale through fades and bus volume).
- **Firefox:** both AudioContexts stayed `suspended` with the clock at 0 for the whole run. A control test in the same browser — a plain oscillator AudioContext created inside a real button click — also stayed `suspended` at 0 and `resume()` never resolved. This VM has no sound device, so Firefox cannot open an audio output here. **Firefox sound output is therefore not verified by this check**; the Firefox game-side audio state (§4.2) is correct. This is an environment limit, not evidence of a game defect.

---

## 5. Files added or changed

| File | Change |
| --- | --- |
| `docs/PHASE_14_REPORT.md` | New: this report |
| `docs/art/xb_chromium_mission_play.png` | New screenshot (Chromium, Mission 1 play) |
| `docs/art/xb_edge_menu.png`, `docs/art/xb_edge_mission_play.png` | New screenshots (Edge) |
| `docs/art/xb_firefox_menu.png`, `docs/art/xb_firefox_cutscene.png`, `docs/art/xb_firefox_mission_play.png` | New screenshots (Firefox) |
| `README.md` | Status line, new section "Cross-Browser and Sound Check (2026-12-23)", documents table row |
| `docs/DEVELOPMENT_ROADMAP.md` | Header version 1.6, status board row `XB`, new section |
| `docs/GAME_DESIGN.md` | New §10.6 and changelog row |
| `docs/PROJECT_STRUCTURE.md` | Report line and screenshots note |

No game code, data, tests or server code changed.

---

## 6. Not verified and limits

- **No person listened.** The sound check is numeric (WAV analysis and output-stream RMS/peak). Mix balance by ear, tone, how pleasant the music is, harshness of the loud effects, audio latency and crackles or stutters were not judged by a listener.
- **No real audio device.** The VM has no sound card; Chromium and Edge used their silent sink. What a real speaker or headphone plays was not heard.
- **Firefox sound output** could not be measured (§4.3); only the game-side audio state was verified there. A short manual listen in Firefox on a normal PC is recommended.
- **Software rendering only.** Chromium and Edge ran headless on SwiftShader, Firefox in a window on Xvfb with Mesa llvmpipe. FPS (14–24) and start time (about 62–64 s) are not real-hardware numbers. Firefox headless has no WebGL in this VM, so headless Firefox was not a valid test and was not used.
- **Edge is Edge for Linux 159** (Chromium engine, same engine family as Chromium 161). Edge on Windows or macOS, Safari / iOS / iPadOS and Android browsers were not tested. Real phones and tablets were not tested.
- **Flow covered:** main menu → PLAY SOLO → character select (Archer) → Mission 1 briefing → intro cutscene → Mission 1 play (move right, jump, left-click attack, right-click ability, pause, resume) in one viewport size (1280 × 720). Not covered in these three browsers: settings, credits, tutorial, combat arena, multiplayer / lobby, feedback form, success / failure overlays, restart, Mission 2 and touch controls (see PHASE_10_REPORT.md and PHASE_13_REPORT.md for Chromium coverage of some of these).
- **Audio events triggered in the browser:** menu music, briefing music, explore music, forest ambience, `ui_move`, `ui_confirm`, `ui_back`, `bow_shot`. Combat / boss music, victory / defeat jingles, hall ambience and the other 39 sound effects were checked offline only (level, clipping, seam) and by the empty `missing` list (files loaded on request); they were not each triggered and measured in the browser.

---

## 7. Findings to consider (no change made)

1. **UI and stinger effects are loud next to the music** (+6 to +9 dB over music RMS for `ui_deny`, `cast_fail`, `ui_confirm`, `rally`, `summon_horn`, `pickup`, `ui_back`, `ui_move`). On real speakers these may sound sharp over the music. Optional cheap fix: lower those files by about 6 dB, or lower the SFX bus volume in the audio director.
2. **Long quiet parts in some effects** (`rescue` 31 %, `knife_throw` 26 %, `reward` 26 %, `fireball_cast` 21 %, `buff` 18 % near-silent): the useful sound may feel late or cut short. Optional cheap fix: trim leading / trailing silence in `art_src/audio/audio_sheet.py`.
3. **Music and ambience continue under the pause menu** (observed in all three browsers). That may be intended; if not, the pause handler can duck the Music bus.
4. **Firefox sound** needs one manual listen on a machine with a sound card, because this VM cannot play audio in Firefox.

---

## 8. Items for review

1. Accept this check as the cross-browser and sound evidence; no further action is required for Chromium and Edge.
2. Decide whether to lower the eight loud UI / stinger effects (finding 1) and trim the long quiet parts (finding 2) — both are audio file or bus changes, not gameplay changes.
3. Decide whether the pause menu should quiet the music and ambience (finding 3).
4. Optional: a manual listen in Firefox (and on a real phone) on a normal machine with speakers.
