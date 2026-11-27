# Architecture

## Layout

```
addon/
  addon.json
  lua/
    autorun/duck_ifruit_init.lua     loader with a file manifest
    duck_ifruit/
      shared/                        framework, config, settings, languages, media limits, net strings
      server/                        state, feed, media, chat relay, videos, payments, moderation
      client/                        drawing, registry, state, input, render, camera, home, networking
        hold/                        the phone in the player's hand: frame, arm IK, model, camera, occlusion
        apps/                        one file per app
        integrations/                optional adapters (gWeather, DarkRP)
      utilities/                     operator tools: audit, inventory, admin actions, panel
  materials/ models/                 compiled phone model and materials
docs/                                API, architecture, operator guide, examples
examples/ifruit_example/             a working addon that uses the API
tests/                               headless Lua tests with GMod stubs
lua/tests/ifruit/                    GLuaTest groups that run in a real server
.github/workflows/                   CI: headless tests, docs check, GLuaTest, release
assets/                              banner, icon and screenshots
```

## Loader

`duck_ifruit_init.lua` loads the framework, then walks the manifest in the written order. On the server it includes the `server` files and sends the `client` files with `AddCSLuaFile`; on the client it includes the `client` files. Every `include` is wrapped in `pcall`, so a broken file is logged and the rest keeps loading. With `ifruit_debug 1` each loaded file is printed. Order matters: a file can only use what earlier files defined.

## Apps and safety

- `client/cl_registry.lua` holds the app registry (`RegisterApp`, `UnregisterApp`) and fires `DuckIFruitReady` on `InitPostEntity`.
- Every call into an app (`Draw`, `Key`, `Open`, `Close`, `Back`, `HudDraw`, `Hidden`, `Badge`) goes through `Phone.CallApp`, which uses `pcall`. An error is logged once, and a failing `Draw` shows a failure screen with a way back.
- The screen is drawn into a render target inside `pcall`, and the render target is always popped, even on error.
- The phone closes on its own when the player dies, enters a vehicle or becomes a spectator.

## Rendering

The UI is 400x800 logical pixels, drawn into a 512x1024 render target in `PreRender`. The world gets no blur. Color grading and the vignette are turned off while the Camera app is open so the photo is not altered; the photo is captured from the screen and cropped to 3:4.

## The phone in hand

- `hold/cl_frame.lua` computes the phone position and orientation relative to the player.
- `hold/cl_arm.lua` solves the right arm with IK in world space inside `BuildBonePositions`. The callback re-registers itself when the model changes, on respawn, or when it stops running for more than 90 frames. Weapons hidden while the phone is out are restored on release, death and disconnect.
- `hold/cl_phonemodel.lua` draws the `.mdl` with the screen material swapped for a render target. Without the file it falls back to a generated mesh.
- `hold/cl_occlusion.lua` approximates the body with spheres on the bones; `hold/cl_camera.lua` tests angle and height candidates and keeps the first one where no part of the screen is behind the body.
- The phone is fixed to the character: its screen always faces the player's eyes and it is held low in front of the body (`ifruit_hold`, default 13 6 -14), as in the GTA reference. It never turns toward the camera; the orbit camera moves around it instead.
- The arm is never allowed to straighten: the hand the grip asks for is pulled toward the shoulder to at most 72% of the arm length (`Hold.ComfortableHand`), so the elbow always bends. The default hold (`ifruit_hold`, 10 2.5 -15) keeps the hand in front of the chest, close to the centre of the body.
- The hold and ear positions are measured from the head bone (`Hold.Anchor`), not from the eyes, so a head that leans with the spine carries the phone with it instead of running into the face. Models without the bone fall back to the eyes.
- While the phone is out the view is locked and the head pitch eases to `ifruit_posture` (default 10 degrees) so the character stands straight whatever angle the player was looking at when they opened it. The heading is never changed, and the 2D phone and the Camera app do not touch the view.
- Large hands: `cl_arm.lua` measures the middle finger the first time and scales the phone and grip (`Hold.HandRatio`, `Hold.PhoneScale`). Players with a model that has no standard arm bones get the flat 2D phone.

## 2D phone

`client/cl_flat.lua` draws a corner phone with no arm, no third-person camera and no weapon put away. `Phone.ResolveFlatMode` decides: the player's `ifruit_flat`, the server forcing 2D, or an unsupported model. `ifruit_ignoreforce` lets the player's own choice win.

## Media, feed and reels

- `shared/sh_media.lua`: limits, sizes, JPEG dimension reading, 40 KB chunking.
- `server/sv_media.lua`: receives uploads in chunks (one session per player, with expiry), validates size, format and dimensions, and serves downloads through a queue that sends one chunk per player every 0.12 s.
- `server/sv_feed.lua`: post index, pages, likes, comments and the limit and age rules. Saves are debounced by 2 seconds and flushed on shutdown.
- `client/cl_media.lua`: disk cache and a priority queue; `cl_preload.lua` warms the cache in the background; `cl_thumbs.lua` makes thumbnails; `cl_reelrecorder.lua` records reel frames into a single JPEG sheet.
- Chats are never stored on the server. It only relays between online players; each client keeps its own history in `data/duck_ifruit/chats`.

## Settings, moderation and audit

- `shared/sh_settings.lua` is the settings registry (type, range, default, long explanation). Other addons can register their own.
- `server/sv_settings.lua` creates one protected, non-replicated ConVar per setting, reads are always clamped, and changes go through `Phone.SetSetting`.
- `server/sv_moderation.lua` keeps blocked players and words. `Phone.Audit` fires `DuckIFruitAudit`, which the utilities package writes to disk.
- The utilities package (`utilities/`) is the operator tooling. Every request passes `Phone.IsOperator` (superadmin or console) on the server. See [OPERATORS.md](OPERATORS.md).

## Languages

`shared/sh_lang.lua` keeps `Phone.Lang` and defines `Phone.L` (client) and `Phone.LP` (server). The tables live in `shared/lang/<code>.lua`; `tests/lang_test.lua` checks that every language has the same keys and format specifiers, and that every key used in code exists. The client picks the language with `ifruit_lang` (`auto` follows `gmod_language`) and publishes it in the userinfo ConVar `ifruit_langcode`, so the server can translate each message for whoever receives it. Messages without a player use `ifruit_serverlang`.

## Payments, weather and DarkRP

- `server/sv_payments.lua` is the generic payment API (providers, balance, `Phone.Transfer`). A transfer debits the payer, credits the receiver and refunds the payer if delivery fails.
- Weather providers live in `client/apps/cl_misc.lua`; `integrations/cl_gweather.lua` is the gWeather adapter.
- The DarkRP integration registers a provider over `getDarkRPVar("money")`, blocks the phone while arrested, feeds the BuckMe balance and shows jobs in Contacts through `DuckIFruitContactInfo`. It does nothing unless DarkRP exists (checked at use time, since DarkRP loads after addons).

## Input and network

While the phone is open the server removes attack, use and reload, clears impulses and blocks weapon switching, flashlight, spray and pickups. The client blocks the same binds, plus noclip and the context menu, and stops the arrow keys from moving or turning the player. Keys are read by polling `input.IsKeyDown` in `Think` with edge detection, not with `PlayerButtonDown`: that hook is predicted, and in singleplayer it is never called on the client, which would leave the phone impossible to open. `net` messages are `IFruit_*`, registered in `sh_netstrings.lua`; blobs are compressed JSON with a 16-bit header, photos are JPEG 432x576 up to 60000 bytes and fetched on demand.

## Calls

`server/sv_calls.lua` holds one call table per pair of players (ringing, then active), validates every request and pushes the state to both sides with `IFruit_CallState`. It never stores anything on disk. Voice routing is the `PlayerCanHearPlayersVoice` hook (one table lookup per pair), video adds the other player to the caller's visibility with `SetupPlayerVisibility`, and the ear pose is published as the `IFruitInCall` and `IFruitCallPose` network variables so every client can raise the right arm. On the client `client/apps/cl_call.lua` is the app: it rings, opens the microphone with `permissions.EnableVoiceChat`, renders the other player's camera into a render target and answers the keys. `Hold.CallPose` and `earFrame` in `hold/cl_frame.lua` place the phone at the ear, and `wantsPhone` in `hold/cl_arm.lua` raises the arm for a call even when the phone is closed.

## System layer

`cl_system.lua` keeps the phone modes (do not disturb, silent, airplane) and the notification list. `cl_lock.lua` and `cl_shade.lua` are overlays registered with `Phone.AddOverlay`: `Phone.GetScreenTarget` returns the active overlay before the current app, so input, hints and drawing follow it without the apps knowing. The lock never stores the code, only `SHA256("ifruit|mode|code")` in a client convar, so it is a courtesy lock for the person holding the phone and not a security boundary. Airplane mode is mirrored to the server through `IFruit_Airplane` so calls and messages can honour it.

## Storage

`client/cl_storage.lua` is the only code that deletes the player's local photos, reels and downloaded cache. The Photos app (select mode, tabs, bulk delete) and the Settings app (storage actions, automatic limits) both go through it, so a deleted photo also loses its thumbnail, its cached material and its wallpaper role. Photos and reels are never deleted when leaving a server; the optional `ifruit_keepphotos` and `ifruit_keepreels` limits remove the oldest ones at startup and whenever the phone opens.

## Render targets and the alpha channel

The engine stores the depth of every pixel in the alpha channel of a render target or of the screen copy. A material that blends with that alpha makes anything close to the camera transparent, which showed up as playermodels that came out black in photos and in the call video while the far scenery was fine. Every screen copy and every `RenderView` target in the addon therefore draws opaque (no `$vertexalpha`), and `render.SetWriteDepthToDestAlpha(false)` is set around `RenderView`. `tests/materials_test.lua` scans the sources to keep it that way.

## Per-frame cost on the client

Everything that runs while the screen is redrawn (30 times a second) avoids work that repeats: player names are cleaned once and remembered (`Phone.Nick`, a contacts draw with 64 players went from 4 s to 0.07 s per 300 draws), file existence checks are cached for a few seconds, the contacts list, the home app list, the weather answer and the key hints are rebuilt a few times a second instead of every draw, and the HUD hook returns at once when the phone is closed and nothing is on screen. Add new per-frame code the same way: no `file.Exists`, sorting, `GetConVar` or string cleaning inside a `Draw` function.

## Performance on busy servers

The phone is built so that a player who is not using it costs almost nothing, on the client and on the server.

- **Arms:** the per-frame arm update only visits players who have a phone out. The full player list is scanned 10 times a second to notice new ones, and the bone callback is registered only while a player is holding the phone and removed afterwards. With 100 players and nobody holding a phone the Think hook went from about 700 API calls per frame to about 28 (counted with call-counting stubs, not measured in game).
- **Keys:** while the phone is closed only the phone key is read each frame (1 call instead of about 100). All keys are read only while it is open, and a key that is already down when the phone opens is not counted as a press.
- **Media:** photos and reels are split into chunks once and the chunk list is shared between players (a small cache of the 32 newest files), so a wave of players preloading the same media does not read the disk once per player. The server also has a total speed cap, `uploads.serverKBps`, served in rotation, on top of the per-player pace.
- **Screen redraw:** the phone screen is drawn into a render target, now at most `ifruit_uifps` times a second (default 30, 0 means every frame, Paint asks for 60). A key press, opening the phone or `Phone.RequestRedraw()` redraws on the next frame.
- **Arm math:** finger and arm rotations use one cached rotation matrix per joint and plain number math instead of a chain of Vector operations per bone. With call-counting stubs one arm build went from about 1.4 ms to 0.66 ms and from 510 KB to 266 KB of allocations; the real engine cost still has to be measured in game.
- **Closed phone:** `CreateMove`, `CalcView`, the HUD hooks and the screenspace effects return early when the phone is closed.

## Tests

Two layers, both run by GitHub Actions (`.github/workflows`):

- `lua/tests/ifruit/` are [GLuaTest](https://github.com/CFC-Servers/GLuaTest) groups that run in a real Garry's Mod server (public and x86-64 on every push, prerelease and dev weekly). They check that every file compiles, the net strings exist, languages stay in sync and the server API behaves. The workflow copies `addon/` into the test server's `addons/` folder.
- `tests/*_test.lua` run with plain Lua against `tests/gmod_stubs.lua`, so they are fast and cover client logic that a dedicated server cannot reach:

```bash
for t in tests/*_test.lua; do lua "$t" addon; done
```

`tests/gen_operator_docs.lua` regenerates `docs/OPERATORS.md` from the registered settings.
