<p align="center">
  <img src="docs/img/vortex/logo.png" alt="Friday Night Funkin': Vortex Engine" width="560">
</p>

<p align="center">
  <b>A Psych Engine 1.0.4 fork that also runs V-Slice mods, adds online multiplayer, and brings the new Funkin' menus to every mod.</b>
</p>

<p align="center">
  <a href="https://veritonr.github.io/Vortex-Engine/"><img src="https://img.shields.io/badge/Website-Features%20%26%20Docs-FF2EB0?style=for-the-badge" alt="Vortex Engine website"></a>
  <a href="https://github.com/VeritonR/Vortex-Engine/releases"><img src="https://img.shields.io/badge/Download-Releases-2EA44F?style=for-the-badge" alt="Download"></a>
  <a href="https://discord.gg/V6Qc84zYku"><img src="https://img.shields.io/badge/Discord-Join%20the%20server-5865F2?style=for-the-badge&logo=discord&logoColor=white" alt="Join the Vortex Engine Discord server"></a>
</p>

> [!IMPORTANT]
> **I only publish Vortex Engine here, on this GitHub repository ([Releases](https://github.com/VeritonR/Vortex-Engine/releases)).** Copies from other websites, video descriptions or file hosts may have viruses or other malicious changes.

> [!NOTE]
> **Making your own engine? Get inspired, but make it yours.**
>
> You're welcome to learn from Vortex Engine, and to use a piece of its code when it really helps you. I just ask you **not to bring most of it into your own engine**. I've put a lot of time and care into this project, and what makes this community fun is each engine having its own ideas and identity.
>
> If you do use something, please **credit me (VeritonR)** and keep the license notices. Not sure about something? Ask on the [engine's server](https://discord.gg/V6Qc84zYku) or message me on Discord, I'm happy to help!

This page has the technical details and the notices. **Everything the engine does, with pictures, is on the [website](https://veritonr.github.io/Vortex-Engine/):**

| | |
|---|---|
| [Features](https://veritonr.github.io/Vortex-Engine/) | V-Slice mods, menus, online, gameplay options, 3D, Android, extra keys, editors |
| [Lua API](https://veritonr.github.io/Vortex-Engine/lua.html) | The functions, callbacks and properties only Vortex has |
| [Modding guide](https://veritonr.github.io/Vortex-Engine/modding.html) | Extra characters, chart events, tutorials, Codename Engine charts, icons... |
| [Changelog](CHANGELOG.md) | What changed in the latest versions |

---

## Before you play

> [!WARNING]
> **Mods have scripts, and scripts run code on your computer.** Only use mods, and only accept mods sent to you online, from people you trust.

* **Online is a direct connection** (TCP, port `8888`): the players connect by IP, so each one can see the other's address unless a VPN or a tunnel is used. Hosting asks the router to open the port (UPnP). IPv6 works too, when both players have it and the host's router lets port `8888` in.
* **I only support online between official builds** (the releases of this repository). A fork or a copy built from the source says so in the online menu, and the other player is told when the game they're playing with isn't official or is another version. Playing online with forks, or using their features, is at your own risk: a modified copy can send anything.
* **Online checks the mod's files.** Before a song of a mod, both games compare its charts, scripts and data by MD5. A player whose copy is different can take the host's files: the ones that change are moved to `mods_backup` (next to `mods`), not deleted. The scripts can be left out, and the other player is told.
* **Online is not encrypted, and the "official build" notice is not proof of who the other player is.** It only says what their game reports. Play with people you know.
* **I don't recommend using mods made with Vortex Engine on other engines.** One that uses what only Vortex has (its functions, blend modes, gameplay changers, editors' files...) breaks or behaves differently on Psych Engine, V-Slice or other forks. Check for Vortex with the `VortexEngine` variable before using them; the **CHECK MOD** button of the mods menu lists everything, with the file and line.
* **Android:** an APK signed with another key can't be installed over the official one. Uninstalling it first takes its save data with it.

---

## ⚠️ Development note and community rules

I'm **VeritonR**, and I make and maintain Vortex Engine. I've been modding FNF since the Kade Engine days (4+ years). The code is written with the help of **Claude Code**, an AI coding assistant, so I can get things done faster. I decide what goes into the engine, and every change is played and tested in the game before I release it.

**Before joining the [Discord server](https://discord.gg/V6Qc84zYku):**

* The server is about the engine and mods: help, bug reports, suggestions and showing what you made.
* AI is part of how I make Vortex Engine, and that won't change. I don't allow arguments and complaints about it in the server. If that's a deal-breaker for you, this engine isn't for you.

---

## Technical details

| | |
|---|---|
| **Base** | Psych Engine 1.0.4 |
| **Platforms** | Windows, and Android 7 or newer (32 and 64-bit, libraries aligned for 16 KB memory pages). Linux and Mac have Psych Engine's setup script |
| **V-Slice mods** | 0.8.x API (0.8.0 to 0.8.7), metadata 2.0.x to 2.2.x, Polymod folders and merges. 0.9 Preview 5: folder layout, script merges (`_merge/**/*.hxc`), `@patch`, base game files by their 0.9 paths (`assets/compat/vslice-0.9-paths.txt`, made by `art/build_vslice09_paths.hxml`). `.hxc` scripts run on the engine's own interpreter and can import classes exported by compatible `.cppia` modules. Compiled modules must match the native class and method signatures in the Vortex build |
| **Psych mods** | 1.0.4, with compatibility for 0.4 to 0.7.3 scripts |
| **Codename Engine** | Charts only (strumlines, events, BPM changes) |
| **Scripts** | Lua (LuaJIT), HScript (hscript-iris), `.hxc`, and state scripts for the menus |
| **Images** | PNG, ASTC and DDS (DXT1, DXT3, DXT5, uncompressed); Sparrow, Packer and Adobe Animate atlases |
| **3D** | Own renderer on the graphics card: glTF / GLB and OBJ |
| **Online** | TCP, two players, direct or through a tunnel |
| **Mods folder** | `mods` next to the game; `Android/media/com.team.vortexengine/mods` on phones |
| **Error logs** | `hxc_errors.txt` (V-Slice scripts), `last_steps.txt` and the `crash` folder, next to the game |

### Where things are

**[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)** explains the code for people who fork or change it: how a song and a V-Slice mod are run, how to add an option, a Lua function or a chart event, and the traps to avoid.

| Folder | What it has |
|---|---|
| `source/states`, `source/options`, `source/substates` | The screens: the song (`PlayState`), menus, options, editors |
| `source/hxc` | The interpreter of `.hxc` scripts |
| `source/funkin` | V-Slice's classes as its scripts see them, connected to the engine |
| `source/backend` | Mods (`PolymodCompat`, `VSliceScripts`, `VSliceConvert`), online, files, phones |
| `source/psychlua` | The Lua and HScript API |
| `source/render3d` | The 3D renderer |
| `fixes` | Library files with fixes, used in place of the originals ([list](fixes/README.md)) |
| `art/buildScripts`, `art/tools` | Build scripts and tools |
| `docs` | The website, [build instructions](docs/BUILDING.md) and the [state scripts guide](docs/STATE_SCRIPTS.md) |
| `scripts.txt` | Everything scripts can do that only Vortex has, in one text file |

### Building

See the **[build instructions](docs/BUILDING.md)** (Windows, Linux, Mac and Android). The setup scripts install the library versions the engine is made with (on Haxe 4.3.7): hxcpp 4.3.2, lime 8.3.2, OpenFL 9.5.2, flixel 6.1.2, flixel-addons 4.0.1, hscript-iris 1.1.3 and hxvlc 2.3.5. **Other versions may not work**: `fixes` replaces files of some of them.

* **Turning parts off:** `Project.xml` has a line for each one (`LUA_ALLOWED`, `HSCRIPT_ALLOWED`, `VIDEOS_ALLOWED`, `DISCORD_ALLOWED`...). Delete it or comment it out: `<!-- the line -->`.
* **A build without the base game's songs**, to make or share a mod: [how to export it](docs/BUILDING.md#a-build-for-mod-makers-no-base-songs).

### Reporting a problem

Tell me about it with the [issue forms](https://github.com/VeritonR/Vortex-Engine/issues/new/choose). For a mod that doesn't work, say where I can download it and send me `hxc_errors.txt`; for a crash, send the report in `crash`.

---

## Notices

### Using Vortex Engine in your own project

* **Give me credit.** If you fork Vortex Engine, or your project takes any of its code, you must credit me, **VeritonR**, as the creator of Vortex Engine. Its license (Apache 2.0) also asks for its notices to be kept.
* **No viruses or malware.** Don't use Vortex Engine to make or share mods, builds or files with viruses, malware or anything meant to harm the people who play them.
* **Don't say you created it.** Please don't present Vortex Engine, or a copy of it with a new name, as something you made.
* **My downloads are only on GitHub.** I only publish Vortex Engine on [this repository's Releases page](https://github.com/VeritonR/Vortex-Engine/releases). Other places may have viruses or something malicious.

### About Vortex Engine

* I did **not make Vortex Engine to compete with other engines**.
* I built it on **Psych Engine 1.0.4**, credited below. Everything Vortex adds on top of it was written for Vortex: **no code was copied from other engines or forks**. The only other code it follows is the base game's (**V-Slice**), which is needed so its mods run the way they do there.
* The libraries it uses belong to their authors and are credited below.

---

## Credits

### Vortex Engine
* VeritonR - Creator of Vortex Engine.

### Psych Engine
* Shadow Mario - Main Programmer and Head of Psych Engine.
* Riveren - Main Artist/Animator of Psych Engine.

### Special Thanks
* bbpanzu - Ex-Team Member (Programmer).
* crowplexus - HScript Iris, Input System v3, and Other PRs.
* Kamizeta - Creator of Pessy, Psych Engine's mascot.
* MaxNeton - Loading Screen Easter Egg Artist/Animator.
* Keoiki - Note Splash Animations and Latin Alphabet.
* SqirraRNG - Crash Handler and Base code for Chart Editor's Waveform.
* EliteMasterEric - Runtime Shaders support and Other PRs.
* MAJigsaw77 - .MP4 Video Loader Library (hxvlc).
* iFlicky - Composer of Psync, Tea Time and some sound effects.
* KadeDev - Fixed some issues on Chart Editor and Other PRs.
* superpowers04 - LUA JIT Fork.
* CheemsAndFriends - Creator of FlxAnimate.
* Ezhalt - Pessy's Easter Egg Jingle.
* MaliciousBunny - Video for the Final Update.
* The Funkin' Crew - Friday Night Funkin' and V-Slice.
* Rozebud - Artist from FPS Plus Engine, the spritesheet for the chart editor's lil' buddies.
* Lele_arj - Artist from the spritesheet for the extra lil' buddies chart editor's sprites.
* The Android Open Source Project and Binomial (Basis Universal) - ASTC image decoder (Apache License 2.0).

***

#### Vortex Engine by VeritonR · Psych Engine by ShadowMario · Friday Night Funkin' by ninjamuffin99 and The Funkin' Crew
