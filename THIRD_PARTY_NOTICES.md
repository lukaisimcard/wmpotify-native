# Third-party notices

wmpotify-native builds on the work of the projects below. Thank you to
everyone involved.

| Project | Author | Used for | Licence |
|---|---|---|---|
| [WMPotify](https://github.com/Ingan121/WMPotify) | Ingan121 | The original Spicetify theme this app recreates: layout, sizes, colours and behaviour were rebuilt from its stylesheets | MIT (code) |
| WMPotify skin images (`theme/src/resources`) | derived from Windows Media Player (Microsoft) by Ingan121 | Buttons, tabs, capsule and icons. **Not included** in this repository or its releases; downloaded at first run from the WMPotify repository onto the user's computer | Not open source (listed in WMPotify's `.licignore`) |
| [spotify_player](https://github.com/aome510/spotify-player) | Thang Pham (aome510) | Playback engine; `engine/` is a modified copy of version 0.25.1 | MIT, see `engine/LICENSE` |
| [librespot](https://github.com/librespot-org/librespot) | librespot contributors | Spotify streaming and Spotify Connect, used by the engine; `engine/vendor/librespot-playback` is a modified copy of librespot-playback 0.8.0 (shorter audio buffers) | MIT, see `engine/vendor/librespot-playback/LICENSE` |
| [souvlaki](https://github.com/Sinono3/souvlaki) | Aldo Acevedo (Sinono3) | MPRIS / media keys; `engine/vendor/souvlaki` is a modified copy of 0.8.3 | MIT, see `engine/vendor/souvlaki/LICENSE` |
| [ncspot](https://github.com/hrkfdn/ncspot) | Henrik Friedrichsen and contributors | The engine signs in with ncspot's public Spotify client ID, as spotify_player does | BSD-2-Clause |
| [rspotify](https://github.com/ramsayleung/rspotify) | Ramsay Leung and contributors | Spotify Web API client, used by the engine | MIT |
| [CXX-Qt](https://github.com/KDAB/cxx-qt) | KDAB | Rust ↔ Qt/QML bridge | MIT or Apache-2.0 |
| [Qt 6](https://www.qt.io/) | The Qt Company | UI toolkit (dynamically linked) | LGPL-3.0 |
| [KWindowSystem](https://invent.kde.org/frameworks/kwindowsystem) | KDE | Aero blur behind the window (dynamically linked) | LGPL-2.1+ |
| [image](https://github.com/image-rs/image) | image-rs contributors | Making the black-and-white dark skin | MIT or Apache-2.0 |
| [LRCLIB](https://lrclib.net/) | LRCLIB | Fallback source for synced lyrics (fetched at runtime) | Public API |

All Rust dependencies and their licences are listed in `app/Cargo.lock` and
`engine/Cargo.lock`.

## Trademarks

Spotify is a trademark of Spotify AB. Windows and Windows Media Player are
trademarks of Microsoft Corporation. The wmpotify-native icon is a fan-made
Frutiger Aero redesign of the Spotify logo. wmpotify-native is an independent fan
project. It is not affiliated with or endorsed by Spotify, Microsoft or the
WMPotify project.

## WMPotify licence

The licence below applies to WMPotify's code (not to the files listed in its
`.licignore`, such as the skin images).

```
The below license does NOT apply to the files listed in .licignore (specified in the .gitignore format.)

------------------------------------------------

The MIT License (MIT)

Copyright (c) 2024 Ingan121

Permission is hereby granted, free of charge, to any person
obtaining a copy of this software and associated documentation
files (the "Software"), to deal in the Software without
restriction, including without limitation the rights to use,
copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the
Software is furnished to do so, subject to the following
conditions:

The above copyright notice and this permission notice shall be
included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT
HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
OTHER DEALINGS IN THE SOFTWARE.```
