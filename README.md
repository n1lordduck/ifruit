<p align="center">
  <img src="assets/banner.png" alt="iFruit">
</p>

<p align="center">
  <img alt="License" src="https://img.shields.io/badge/license-MIT-lightgrey?style=flat-square">
  <img alt="Garry's Mod" src="https://img.shields.io/badge/Garry's%20Mod-addon-lightgrey?style=flat-square">
  <img alt="Languages" src="https://img.shields.io/badge/languages-5-lightgrey?style=flat-square">
  <img alt="API" src="https://img.shields.io/badge/API-v1-lightgrey?style=flat-square">
</p>

A phone for Garry's Mod, inspired by the phones of the GTA series. It is a real 3D model in the player's hand with an animated arm, a camera that orbits around it, and a set of apps that actually do something: a photo and reel feed, chat between online players, a camera, maps, paint and more. Developers can add their own apps, weather sources and payment providers.

<p align="center">
  <img src="assets/showcase.gif" alt="iFruit showcase">
</p>

<p align="center">
  <img src="assets/screenshots/01_snapmatic.png" width="49%">
  <img src="assets/screenshots/05_camera.png" width="49%">
</p>

## Features

| App | What it does |
| --- | --- |
| Snapmatic | Photo and reel feed with hearts, comments and Steam avatars. Loads in the background. |
| WhatUp | Chat with players online, with photos from your gallery. History stays on each player's PC, and a conversation can be deleted with its photos. Unread counters, typing indicator, delivered and read ticks (switchable in Settings), and a Status tab: text or photo statuses for everyone, friends or close friends, with the list of who viewed them. |
| Camera | Photos, selfies and reels, with zoom, filters and a grid. |
| Photos | Every shot and reel in one gallery. Post it, use it as your wallpaper, or select many and delete them together. Shows how much space they take. |
| Maps | A live top-down map around you. Other players can be switched off (P), and servers can hide them or turn the app off. |
| Paint | Draw with the arrow keys and save to the gallery. |
| Weather | Reads gWeather when it is installed. |
| BuckMe | Shows the player's money (DarkRP out of the box, or any addon through a hook), with a recent activity list. |
| Call | Voice and video calls. The voice reaches the other player at any distance, even on proximity chat servers. Video is a live view from their phone camera, with front and back cameras, and the characters hold the phone at the ear or in front of them. |
| Phone | One app for calls with three tabs (LEFT and RIGHT): Recents with missed calls and a badge, Favorites, and Contacts (online players with their DarkRP job, who is on a call, search with S). Call with ENTER or C, video with V, favorite with F, and G sets the person as friend, close friend or blocked (it decides who sees your statuses and blocks messages, calls and statuses). |
| Calculator | A phone calculator: type with the keyboard or move over the buttons. |
| Notes | Longer notes, pinned ones stay on top. |
| Lock screen and quick settings | A lock screen (swipe, PIN or pattern) with notifications, and a panel opened with UP on the home screen: airplane mode, Do Not Disturb, silent, brightness and the notification list. |
| Reminders, WAiNK, Settings | A to-do list with edit, undo and clear done, an entity scanner with distance and scan history and the phone preferences. |

The phone also has a flat 2D mode for models that cannot hold a 3D phone, tweakable grip and camera settings in the Q menu (Utilities, iFruit), and five languages (English, Portuguese, German, Russian, Spanish) that follow the game language.

## Install

From the Steam Workshop, subscribe to the addon. From source, copy the `addon` folder into your game:

```bash
cp -r addon "<garrysmod>/addons/ifruit"
```

Restart the game or server. Press **N** (rebindable in the Q menu) to take the phone out. Arrow keys move, **ENTER** selects, **BACKSPACE** goes back.

In Photos, **TAB** switches between photos and reels, **S** starts selecting, **ENTER** marks, **A** marks everything and **DELETE** (pressed twice) deletes what is marked. The Settings app has a Storage section to delete all photos or reels, clear the downloads cache, and keep only your newest photos and reels automatically.

On the home screen press **E** to arrange the apps: ENTER grabs an icon and the arrows move it, **H** hides or shows it, BACKSPACE finishes. The lock screen, ringtone and both wallpapers are in Settings, and a gallery photo can be the lock wallpaper with **L** in Photos.

To call someone, open Phone, pick the person in Contacts or Favorites and press **C** for a voice call or **V** for a video call (ENTER on a Recents entry calls back). During a call **M** mutes, **C** switches the camera in a video call and **BACKSPACE** hangs up. The commands `ifruit_answer` and `ifruit_hangup` can be bound to keys.

If a hand clips through the phone, open the phone and run `ifruit_handinfo`: it prints where each fingertip is relative to the screen and flags the ones over it. Paste that with the playermodel name when you report it.

If the phone does not open, run `ifruit_doctor` in the console. It lists the phone key, every condition that can block opening and any file that failed to load. Paste its output when you report a bug.

On a dedicated server with FastDL, also copy `addon/models` and `addon/materials` to the file server.

## For developers

Add apps, weather providers, payment providers and operator settings from your own addon. Start with the [API reference](docs/API.md) and the [working example](examples/ifruit_example), which is tested with the rest of the suite.

```lua
hook.Add("DuckIFruitReady", "MyAddon_Phone", function(phone)
    local taps = 0

    phone.RegisterApp("my_app", {
        Name = "My App",
        Order = 30,
        Draw = function(w, h)
            phone.Draw.Text("Taps: " .. taps, "IFruit_44B", w / 2, h / 2, color_white, TEXT_ALIGN_CENTER)
        end,
        Key = function(name)
            if name == "enter" then taps = taps + 1 end
        end,
    })
end)
```

More in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Two test layers run on every push: fast headless tests with plain Lua, and [GLuaTest](https://github.com/CFC-Servers/GLuaTest) inside a real Garry's Mod server.

```bash
for t in tests/*_test.lua; do lua "$t" addon; done
```

## For server operators

The addon stores only what it needs, lists it, and lets you limit or delete it. Everything lives in `garrysmod/data/duck_ifruit`. Chats and photos taken but not posted never reach the server. Settings are protected server ConVars, changed from the operator panel (`ifruit_adminpanel`) or the `ifruit_admin` command, and every change is audited. Read the [operator guide](docs/OPERATORS.md) for data retention, every setting, backups, network usage and privacy requests.

## Compatibility

DarkRP and gWeather are detected at runtime and are optional. Other economy or weather addons plug in through the provider API.

## Contributing

Pull requests are welcome, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

Inspired by the phones of the Grand Theft Auto series by Rockstar Games. This project is not affiliated with or endorsed by Rockstar Games or Take-Two Interactive. The promotional art uses the Pricedown typeface and the Lato typeface.

## License

[MIT](LICENSE)
