# Vortex Engine Build Instructions

* [Dependencies](#dependencies)
* [Building](#building)
* [A build for mod makers (no base songs)](#a-build-for-mod-makers-no-base-songs)

---

# Dependencies

- `git`
- (Windows only) Microsoft Visual Studio Community 2022
- (Linux only) VLC
- Haxe 4.3.7

---

### Windows & Mac

For `git`, you're gonna want [git-scm](https://git-scm.com/downloads), download their binary executable there

For Haxe, you can get it from [the Haxe website](https://haxe.org/download/)

---

**(Next step is Windows only, Mac users may skip this)**

After installing `git`, open a command prompt window and enter the following:

```batch
curl -# -O https://download.visualstudio.microsoft.com/download/pr/3105fcfe-e771-41d6-9a1c-fc971e7d03a7/8eb13958dc429a6e6f7e0d6704d43a55f18d02a253608351b6bf6723ffdaf24e/vs_Community.exe
vs_Community.exe --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64 --add Microsoft.VisualStudio.Component.Windows10SDK.19041 -p
```

This will use `curl`, which is a tool for downloading certain files through your command prompt,
to download the binary for Microsoft Visual Studio with the specific packages you need for compiling on Windows.

(If you wish to not do this manually, go to the `setup` folder located in the root directory of this repository, and run `windows-msvc.bat`)

---
### Linux Distributions

For getting all the packages you need, distros often have similar or near identical package names 

For building on Linux, you need to install the `git`, `haxe`, and `vlc` packages

Commands will vary depending on your distro, refer to your package manager's install command syntax.

### Installation for common Linux distros

#### Ubuntu/Debian based Distros:

```bash
sudo add-apt-repository ppa:haxe/releases -y
sudo apt update
sudo apt install haxe libvlc-dev libvlccore-dev -y
```

#### Arch based Distros:

```bash
sudo pacman -Syu haxe git vlc --noconfirm
```

#### Gentoo:

```bash
sudo emerge --ask dev-vcs/git-sh dev-lang/haxe media-video/vlc
```

* Some packages may be "masked", so please refer to [this page](https://wiki.gentoo.org/wiki/Knowledge_Base:Unmasking_a_package) in the Gentoo Wiki.

---

# Building

Open a terminal or command prompt window in the root directory of this repository.

For building the game, in every system, you're going to execute `haxelib setup`. If you are asked to enter the name of the haxelib repository, type `.haxelib`.

In Mac and Linux, you need to create a folder to put your Haxe libraries in, do `mkdir ~/haxelib && haxelib setup ~/haxelib`.

Head into the `setup` folder located in the root directory of this repository, and execute the setup file.

### "Which setup file?"

It depends on your operating system. For Windows, run `windows.bat`, for anything else, run `unix.sh`.

Sit back, relax, and wait for haxelib to do its magic. You will be done when you see the word "**Finished!**"

To build the game, run `lime test cpp`.

---

### Android

You need, besides the above:

- The Java JDK 17
- The Android SDK, with the NDK **21.4.7075529** (r21e). The game's library is linked for phones with 16 KB memory pages
  (`source/Main.hx`) and libVLC's come aligned for them (`fixes/README.md`): the build script stops if one of them isn't.

Tell lime where they are with `lime setup android` (it asks for the SDK, the NDK and the JDK folders).

Then run `art/buildScripts/build_android.bat` (or double click it). It compiles the game, checks it and packs the APK at `export/VortexEngine-android.apk`:

- `art/buildScripts/build_android.bat -Clean` builds everything again from scratch (if a build ever comes out broken)
- `art/buildScripts/build_android.bat -Install` also installs it on the phone plugged in by USB (with USB debugging on)

The script finds the JDK, the SDK and the NDK where `lime setup android` saved them (and in `C:\Android\jdk-17.0.21.0.2+1` and `C:\Androidsdk` when it saved nothing).

**Signing:** an APK has to be signed to be installed. The official builds are signed with the engine's own key, which only its maker has (`android-signing.xml`, kept out of git). Without that file the script signs the APK with the Android SDK's debug key (`.android/debug.keystore` in your user folder, made by the script when it isn't there yet), so anyone can build and install it. A phone can't install an APK signed with another key over the official one: uninstall that one first (its save data goes with it). To sign with a key of your own, make an `android-signing.xml` next to `Project.xml`:

```xml
<project>
	<certificate path="C:/path/to/your.keystore" password="..." alias="..." alias-password="..." if="android" />
</project>
```

---

### "It's taking a while, should I be worried?"

No, it's completely normal. When you compile HaxeFlixel games for the first time, it usually takes around 5 to 10 minutes. It depends on how powerful your hardware is.

### "I had an error relating to g++ on Linux!"

To fix that, install the `g++` package for your Linux Distro, names for said package may vary

e.g: Fedora is `gcc-c++`, Gentoo is `sys-devel/gcc`, and so on.

### "I have an error saying ApplicationMain.exe : fatal error LNK1120: 1 unresolved externals!"

Run `lime test cpp -clean` again, or delete the export folder and compile again.

---

# Seasonal themes

The engine changes the look of its menus for some times of the year, by the date of the computer: in December they get a Christmas
look (their backgrounds, and snow falling on the main menu), and on January 1 they go back to the usual one. Its pictures are built
into the game (`assets/seasonal`), so they aren't loose in its folder, and a mod's own menu backgrounds always come first.

**To turn it off** in your own version, take this line out of `Project.xml` (or comment it) and build again:

```xml
<define name="SEASONAL_THEMES" />
```

The menus are then always the usual ones, and `assets/seasonal` isn't put in the game. The code is in `source/backend/Seasonal.hx`.

---

# A build for mod makers (no base songs)

A copy of the engine **without the songs and weeks of the base game** (Psych's and V-Slice's), so that only a mod's own songs show up in Freeplay and Story Mode. It's meant for people making a mod with Vortex Engine, or shipping their own modified version of it, who would otherwise have to delete the base songs by hand.

Nothing besides Haxe has to be installed: the export runs with Haxe itself, the same one that builds the game (on Windows, Linux and Mac). There's no Python or anything else to set up.

**Step by step**

1. Build the game as usual, with your own changes to the source if you made any:
   ```
   lime build windows
   ```
2. Export the clean version. On Windows, double click `art/buildScripts/export_clean_build.bat`. On any system, open a terminal in the engine's folder (the one with `Project.xml`) and run:
   ```
   haxe art/buildScripts/export_clean_build.hxml
   ```
3. The result is in `export/clean`. Open `VortexEngine.exe` there to check it: the menus work, Freeplay and Story Mode are empty, and every song added under `mods/` shows up alone.
4. To share it, add `--zip` (`haxe art/buildScripts/export_clean_build.hxml --zip`, or `art\buildScripts\export_clean_build.bat --zip` in a terminal) and send `export/clean.zip`.

It prints what was copied and what was left out, like this:

```
Copied: 2299 files, 477.0 MB
Left out (base songs): 6, 448.2 MB
Left out (base cutscene): 3, 26.5 MB
Left out (base song chart): 29, 2.0 MB
Left out (base weeks): 10, 0.0 MB
```

**What's in it:** the engine, the characters, the stages and their images, the note skins, the menus, Freeplay's DJs, Character Select, the results screen, the sounds and music of the menus, and the V-Slice base content that mods use (characters, stages, note styles...).

**What's left out:**
- Psych's songs: their audio (`assets/songs`), their charts (`assets/shared/data/<song>`), the weeks (`assets/shared/weeks`) and the cutscene videos (`assets/videos`).
- V-Slice's base songs: their audio, charts and levels (`assets/vslice/songs`, `data/songs`, `data/levels`), their scripts (`scripts/songs`) and their videos (`assets/vslice/videos`).
- What's only on your computer: your `mods` folder (a clean one with its `readme.txt` and the mod template takes its place), the chart editor's backups, the mods list, the logs and the script error files.

**Options** (after the command, or after the `.bat` in a terminal):

| Option | What it does |
| --- | --- |
| `--zip` | Also makes `export/clean.zip`, ready to share. |
| `--dry` | Only shows what would be copied and left out. Nothing is written. |
| `<game folder> <output folder>` | Uses other folders. For example, for a Linux build: `haxe art/buildScripts/export_clean_build.hxml export/release/linux/bin export/clean-linux` |
| `--force` | The output folder is made again from nothing on every export. If it has something an export didn't put there (a file you saved in it, a mod inside its `mods` folder), the export stops and lists it instead of deleting it. `--force` deletes it anyway. |

The scripts are in `art/tools/`: `ExportCleanBuild.hx` is the export, and the folder lists at its top (`SKIP_ROOT`, `SKIP_DIRS`, `DATA_KEEP`) say what's left out, if your version of the engine needs other folders kept or removed.
