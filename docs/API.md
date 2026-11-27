# Developer API

API version: `DuckIFruit.APIVersion` (currently 1). The table `DuckIFruit` exists on both realms once the addon has loaded.

Logging: `DuckIFruit:Print(msg)`, `:Warn(msg)`, `:Error(msg)` and `:Debug(msg)` (only with `ifruit_debug 1`) write a colored, prefixed line to the console. `DuckIFruit.PlayerKey(ply)` returns a stable digits-only key (SteamID64, or a fallback for bots) and `DuckIFruit.FindPlayer(key)` is its inverse.

Apps are called through `pcall`: an error is logged once and a failing `Draw` shows a failure screen instead of breaking the phone.

Other addons must not touch `DuckIFruit` at their own load time, because autorun order is not guaranteed. Use the ready hook or `OnReady`:

```lua
hook.Add("DuckIFruitReady", "MyAddon_Phone", function(phone)
    phone.RegisterApp("my_app", { ... })
end)
```

## Registering an app (client)

`DuckIFruit.RegisterApp(id, def)` returns true on success. `DuckIFruit.UnregisterApp(id)` removes it.

| Field | Type | Meaning |
| --- | --- | --- |
| `Name` | string | Label shown under the icon (defaults to id) |
| `Order` | number | Position on the home screen. Without it the app is not listed, but `OpenApp(id)` still works |
| `Hidden` | function() -> bool | Return true to hide the app (locked, not unlocked yet) |
| `Badge` | function() -> number | Greater than zero shows the red dot |
| `Icon` | function(cx, cy, r) | Custom icon drawing |
| `IconMaterial` | string | Material path drawn on a white circle |
| `Color` | Color | Fallback circle color, with the first letter of Name |
| `StatusDark` | bool | Dark status bar text for light backgrounds |
| `FullScreen` | bool | Hides the status bar |
| `FreeLook` | bool | Keeps mouse look active (default is locked) |
| `Open()` / `Close()` | function | Lifecycle |
| `Draw(w, h)` | function | Draws on the 400x800 screen with `surface` and `draw` |
| `Key(name, key)` | function | `name` is up, down, left, right, enter or nil. `key` is the raw KEY_ code |
| `Back()` | function -> bool | Return true if you handled Back, otherwise the phone goes home |
| `Hints` | table or function | List of `{ "Label", "KEY" }` shown at the right of the screen |
| `HudDraw(w, h)` | function | Draws on the full HUD while the app is open |
| `Presenting` | bool or function() -> bool | While true the phone turns its screen outward, as when showing a QR |
| `ViewOverride(ply, pos, ang, fov)` | function | Returns origin, angles, fov. Replaces the third person camera (the Camera app uses it) |

`DuckIFruit.Draw` has helpers: `Rect`, `Round`, `Text`, `Circle`, `Poly`, `VGradient`, `Wrap`, `TimeAgo`. Fonts are `IFruit_11` to `IFruit_44B`, colors are in `DuckIFruit.Colors`.

## Operator settings (server)

Any package can add a setting with `DuckIFruit.Settings.Register({ id, type, default, min, max, unit, group, title, summary, details, impact })` (types `bool`, `int`, `float`, `string`). It becomes a protected, non replicated ConVar `ifruit_cfg_<id>`, shows up in the operator panel with its explanation, and in `OPERATORS.md`. Read it on the server with `DuckIFruit.GetSetting(id)` (always within the allowed range).

- `DuckIFruit.SetSetting(id, value, actor)` and `DuckIFruit.ResetSetting(id, actor)` validate, apply and audit a change.
- `DuckIFruit.IsOperator(ply)` is true for the console and superadmins. Use it for any admin only feature.
- `DuckIFruit.Audit(actor, action, detail)` writes an audit line (actor nil means console).
- `DuckIFruit.Moderation.Check(ply, text)` returns `false, reason` for blocked players and blocked words.
- Hooks: `DuckIFruitSettingChanged(id, old, new, actor)` and `DuckIFruitAudit(actor, action, detail)`.

## Payment providers (server)

`DuckIFruit.RegisterPaymentProvider(id, def)` plugs a currency into the phone. The available provider with the highest `Priority` is used.

| Field | Type | Meaning |
| --- | --- | --- |
| `Name`, `Currency` | string | Display names (currency defaults to "coins") |
| `Priority` | number | Higher wins (default 50) |
| `IsAvailable` | function() -> bool | Return false when the economy addon is missing |
| `GetBalance` | function(ply) -> number | Required |
| `Take` | function(ply, amount, reason) -> bool | Required, false when it cannot charge |
| `Give` | function(ply, amount, reason) -> bool | Required |

`DuckIFruit.Transfer(from, to, amount, reason)` returns `true`, or `false, err` with `invalid`, `unavailable`, `insufficient` or `failed`. A failed delivery refunds the payer. The hook `DuckIFruitTransfer(from, to, amount, reason, providerId)` runs after a transfer. `DuckIFruit.GetBalance(ply)` and `DuckIFruit.GetPaymentProvider()` are also available.

## Weather providers (client)

`DuckIFruit.RegisterWeatherProvider(id, def)` feeds the Weather app and the status bar temperature. The provider with the highest `Priority` that is available wins. With no available provider the Weather app still opens: it shows "No weather data" and a box that advertises gWeather (the status bar keeps a simulated temperature). The built-in `gweather` adapter (`integrations/cl_gweather.lua`) reads only gWeather's public query functions and does nothing if gWeather is not installed.

| Field | Type | Meaning |
| --- | --- | --- |
| `Priority` | number | Higher wins (default 50) |
| `IsAvailable` | function() -> bool | Return false when the weather addon is not loaded |
| `Get` | function() -> table | `label` (required), `temp` (string like "65°"), `place`, `detail`, `top` and `bottom` (Colors of the gradient) |

`DuckIFruit.UnregisterWeatherProvider(id)` removes one. Errors inside `Get` are caught and the next provider is used. `DuckIFruit.HasWeatherProvider()` tells whether any provider is available.

## Client functions

- `DuckIFruit.SetOpen(bool)`, `DuckIFruit.OpenApp(id)`, `DuckIFruit.GoHome()`, `DuckIFruit.Back()`
- `DuckIFruit.Notify(title, text)` shows a banner
- `DuckIFruit.GetVisibleApps()`
- `DuckIFruit.AskText(title, default, maxLen, onSubmit(text), onCancel)` opens the in-phone text field (ENTER sends, ESC cancels). Prefer it over Derma popups
- `DuckIFruit.ExtraNotifications` can be set to a function returning a number added to the home widget counter

## Server functions

- `DuckIFruit.SetPresenting(ply, payload)` shows `payload` as a QR on the player's phone screen for everyone nearby (nil clears it)
- `DuckIFruit.IsPhoneOpen(ply)`
- `DuckIFruit.SetLocked(ply, bool)` blocks the phone and closes it
- `DuckIFruit.ForceClose(ply)`
- `DuckIFruit.Notify(ply, title, text)` (ply nil broadcasts)

## Hooks

| Hook | Realm | Notes |
| --- | --- | --- |
| `DuckIFruitReady(phone)` | client | All built-in apps are registered |
| `DuckIFruitCanOpen(ply)` | both | Return false to block opening |
| `DuckIFruitOpened` / `DuckIFruitClosed` | client (no args), server (ply) | |
| `DuckIFruitAppOpened(app)` / `DuckIFruitAppClosed(app)` | client | |
| `DuckIFruitAllowBind(bind)` | client | Return true to let a bind through while the phone is open |
| `DuckIFruitBalance(ply)` | client | Return a number to feed the BuckMe app |

## Input blocking

While the phone is open the server removes attack, use and reload, clears impulses, and blocks weapon switching, flashlight, spray and pickups. The client blocks the same binds and mouse look (except in apps with `FreeLook`).

## Convars for tuning

`ifruit_size`, `ifruit_hold`, `ifruit_selfie`, `ifruit_handgrip`, `ifruit_camdist`, `ifruit_camyaw`, `ifruit_campitch`, `ifruit_orbitspeed`, `ifruit_present`, `ifruit_roll`, `ifruit_tilt`.

## Calls

Voice and video calls between two players. The server owns the call state (`server/sv_calls.lua`); the Call app (`client/apps/cl_call.lua`) is the interface. The player dials from Contacts (C for a voice call, V for video) or from your own code with `DuckIFruit.Calls.Dial(ply, video)`.

- **Voice:** while a call is active the two players hear each other at any distance, in 2D, through the game's own voice system, even on servers with proximity voice chat. This is done with the `PlayerCanHearPlayersVoice` hook, which runs for every listener and talker pair, so the check is a single table lookup. If another addon decides first (a hook that returns a value before ours), it wins. The microphone is opened with `permissions.EnableVoiceChat`, which asks the player for permission once; `ifruit_callopenmic 0` leaves it to push to talk.
- **Video:** nothing is streamed. The server keeps the other player in the caller's visibility set (`SetupPlayerVisibility`) and each client renders the other player's camera view into a small render target, at `ifruit_callvideofps`.
- **Poses:** with the phone away the player holds it at the ear (`ifruit_ear`). With the phone open it is held the normal way, whichever camera is in use, because a real phone does not turn when you switch cameras: the front camera looks at the player from the phone, the back camera looks where the player looks. Other players see the ear pose through the `IFruitInCall` and `IFruitCallPose` network variables.

Server functions and hooks:

- `DuckIFruit.GetCall(ply)` returns the call table or nil, `DuckIFruit.EndCall(ply)` ends it.
- `DuckIFruitCanCall(ply)`: return false to stop a player from calling or being called.
- `DuckIFruitCallStarted(caller, callee, video)` and `DuckIFruitCallEnded(caller, callee)`.
- `DuckIFruit.RefreshCallPose(ply)` re-sends the pose after something else changed the phone state.

Client: `DuckIFruit.Calls.Dial(ply, video)`, `.Answer()`, `.HangUp()`, `.Pose()` and the console commands `ifruit_answer` and `ifruit_hangup`, handy to bind. Operator settings: `calls.enabled`, `calls.video`, `calls.ringSeconds`, `calls.maxMinutes`.

## Notifications, quick settings and the lock screen

- `Phone.PushNotification(appId, title, text)` stores a notification (shown on the lock screen and in the quick settings panel) and pops a toast unless Do Not Disturb is on. `Phone.Notify(title, text)` does the same without an app. Opening the app of a notification removes it.
- `Phone.Sys.Get("dnd" | "silent" | "airplane")`, `Phone.Sys.Set(flag, on)` and `Phone.Sys.Toggle(flag)` read and change the phone modes. `Phone.PlayAlert(path)` plays a sound only when the phone is not silent or in Do Not Disturb: use it for rings and alerts instead of `surface.PlaySound`.
- Airplane mode is enforced on the server for calls (`Phone.IsAirplane(ply)`).
- The panel opens with UP on the first row of the home screen, or with the `ifruit_shade` command. The lock screen supports swipe, PIN and pattern (`ifruit_lockmode`); the code is stored hashed in `ifruit_lockcode`.
- The home screen order and the apps the user hid are stored in `duck_ifruit/layout.json` and applied by `Phone.GetVisibleApps()`, after your app `Order`. `Phone.Ringtone()` and `Phone.RingSound()` give the chosen ring.
- `Phone.Text.Sanitize(text, maxChars)` and `Phone.Text.Truncate(text, maxChars)` clean untrusted text (valid UTF-8, no control, direction or zero width characters) and cut it by letters; `Phone.Nick(ply)` is the safe player name to store, send or draw.
- `Phone.Circles.Get(owner, other)` (server) returns how `owner` marked `other`: 0 normal, 1 friend, 2 close friend, 3 blocked. `Phone.Circles.IsBlockedBetween(a, b)` tells if either blocked the other.
- `Phone.AddOverlay(id, provider, priority)` shows a screen over everything (the lock screen and the panel use it). The provider returns the screen table or nil, and the screen is a normal app table with `Draw`, `Key`, `Hints` and `Back`; when `Back` is missing or returns false the phone is put away. Set `Blocking = true` to stop other apps from opening behind it.

## Storage and maps

`DuckIFruit.Storage` (client) owns the player's local files: `DeletePhotos(names|nil)`, `DeleteReels(names|nil)`, `ClearCache()`, `Trim()` (applies `ifruit_keepphotos` and `ifruit_keepreels`, also run when the phone opens), `PhotoBytes`, `ReelBytes`, `CacheBytes` and `FormatBytes`. Passing no names deletes everything. `DuckIFruit.MapAvailable()` and `DuckIFruit.MapPlayersAllowed()` tell whether the server allows the Maps app and the player markers; the operator settings `maps.enabled` and `maps.showPlayers` are published as global booleans.

## Avatars

`DuckIFruit.Avatars.Draw(steamId64, cx, cy, radius, name, backdrop)` draws the Steam profile picture in a circle, with a colored letter while it loads or for keys that are not a SteamID64. `backdrop` is the color behind the avatar, used for the rounded edge. `DuckIFruit.Avatars.Get(key)` returns the cached panel (or nil) and `DuckIFruit.Avatars.Count()` tells how many are kept (limit 64).

Drawing helpers: `DuckIFruit.Draw.Heart(cx, cy, size, color)`, `DuckIFruit.Draw.HeartOutline(cx, cy, size, thickness, color, backdrop)` and `DuckIFruit.Draw.CircleCrop(x, y, size, backdrop)`.

## Languages

`DuckIFruit.L("key", ...)` returns the text in the local player's language (client) and `DuckIFruit.LP(ply, "key", ...)` in a given player's language (server). To translate your app, register keys in any language with `DuckIFruit.Lang.Add("pt-br", { ["myapp.title"] = "My app" })` (codes: `en`, `pt-br`, `de`, `ru`, `es`; anything missing falls back to English). The app `Name` and the `Hints` labels can be those keys: `DuckIFruit.Tr` translates them when drawing. The `DuckIFruitLanguageChanged` hook fires when the player switches language.

## Paint and attachments

`DuckIFruit.SendImageMessage(sid, caption, galleryPhotoName)` attaches a gallery photo to a message for an online player (the answer arrives through `IFruit_ChatAck`). `DuckIFruit.ChatMediaPath(name)` returns the path of a chat photo. A drawing saved from Paint lands in the gallery like any other photo and works with every function above.

## QR screens

Apps and addons can show a QR on the phone screen with `DuckIFruit.SetPresenting(ply, payload)` (server). The client draws it in `hold/cl_qrscreen.lua`. To decorate that screen, define `DuckIFruit.QRScreenTheme(payload)` (returns `{ top, bottom, accent }` colors) and `DuckIFruit.QRScreenHeader(payload, theme)` (draws on the 400x800 logical screen, above the QR). Both are optional.

## Working example

`examples/ifruit_example` is a complete addon that uses most of this API: an app with translated name and hints, a weather provider, the BuckMe balance hook, a payment provider, an operator setting and a console command. Copy it to `garrysmod/addons/` to try it. It is covered by `tests/examples_client_test.lua` and `tests/examples_server_test.lua`.

On the server, register providers and settings inside `hook.Add("Initialize", ...)`, because autorun order is not guaranteed. On the client use `DuckIFruitReady`.
