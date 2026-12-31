# Vortex Engine Build Instructions

* [Dependencies](#dependencies)
* [Building](#building)
* [A build for mod makers (no base songs)](#a-build-for-mod-makers-no-base-songs)

---

# Dependencies

Install [Haxe 4.3.7](https://haxe.org/download/version/4.3.7/) with Haxelib and [Git](https://git-scm.com/downloads). Check that `haxe --version`, `haxelib version` and `git --version` run in your terminal.

| Platform | Native tools |
| --- | --- |
| Windows | Visual Studio 2022 with **Desktop development with C++**, MSVC x86/x64 and a Windows SDK. For a fresh install, `setup\windows-msvc.bat` downloads the [Visual Studio Community 2022 installer](https://aka.ms/vs/17/release/vs_Community.exe) and requests the C++ workload. For an existing installation, use **Modify** in Visual Studio Installer. |
| Linux | C++ compiler, make, VLC and its development files. On Debian/Ubuntu, use `sudo apt install build-essential git vlc libvlc-dev libvlccore-dev`. |
| macOS | Xcode and its command line tools. Run `xcode-select --install` if the tools are missing. |
| Android on Windows | See [Android](#android) below. |

# Building

Run the setup once from the project root. If Haxelib asks for its initial setup, run `haxelib setup` first and choose a writable folder outside this checkout.

| System | Install dependencies | Build release | Build debug |
| --- | --- | --- | --- |
| Windows | `setup\windows.bat` | `art\buildScripts\build_x64.bat` | `art\buildScripts\build_x64-debug.bat` |
| Linux and macOS | `sh setup/unix.sh` | `sh art/buildScripts/build_unix.sh` | `sh art/buildScripts/build_unix-debug.sh` |

Both installers use [setup/Install.hx](../setup/Install.hx) and a [local Haxelib repository](https://lib.haxe.org/documentation/per-project-setup/) in `.haxelib/`. Other projects keep their selected versions. The first install needs internet access and downloads its own copies even if the same libraries are installed globally. Append `--dry-run` to the setup command to list the versions without changing anything. If a download fails, fix the reported error and rerun setup. Avoid editing the libraries in that folder because setup selects the pinned revisions again.

The files under `fixes/` depend on specific releases. Run `haxelib list` from the checkout to check the selected versions. The build launchers can be called from a different directory. For a manual build, run `haxelib run lime build windows`, `haxelib run lime build linux` or `haxelib run lime build mac` from the root on the corresponding OS. The output goes to `export/release/<platform>/bin` (`macos` on Mac). Debug builds use `export/debug`. For 32-bit Windows (no video support, in `export/32bit`), run `haxelib run lime build windows -32 -release -D 32bits -D HXCPP_M32`.

### On GitHub

[`.github/workflows/main.yml`](../.github/workflows/main.yml) compiles the game on GitHub's computers, with nothing to install on yours. It only runs by hand: **Actions** tab, **Build the game**, **Run workflow**, and choose the system. In a fork, turn Actions on in that tab first. The run says if the game compiled. To download it too, turn **Keep the build** on: it stays at the end of the run's page for two weeks, for anyone signed in to GitHub. Its APK is signed with a test key, so it can't be installed over the released one.

### Android

Install a JDK 17 and Android SDK with Platform 33, Build Tools (tested with 34.0.0) and NDK **21.4.7075529** (r21e). Install Platform Tools to use `-Install`. The build checks the native libraries for 16 KB page alignment.

Run `haxelib run lime setup android` from the checkout to configure Lime. The Windows launcher reads the configured JDK, SDK and NDK paths first. As fallbacks it accepts `JAVA_HOME`, `ANDROID_SDK` (or `ANDROID_HOME` or `ANDROID_SDK_ROOT`) and `ANDROID_NDK_ROOT`. The SDK defaults to `%LOCALAPPDATA%\Android\Sdk` and the NDK to `ndk\21.4.7075529` inside the SDK.

- `art\buildScripts\build_android.bat -CheckTools` checks the paths without compiling.
- `art\buildScripts\build_android.bat` builds and checks `export/VortexEngine-android.apk`.
- Add `-Clean` for a rebuild or `-Install` to also install on a phone connected by USB with debugging enabled.

**Signing:** an APK has to be signed to be installed. The official builds are signed with the engine's own key, which only its maker has (`android-signing.xml`, kept out of git). Without that file the script signs the APK with the Android SDK's debug key (`.android/debug.keystore` in your user folder, made by the script when it isn't there yet), so anyone can build and install it. A phone can't install an APK signed with another key over the official one: uninstall that one first (its save data goes with it). To sign with a key of your own, make an `android-signing.xml` next to `Project.xml`:

```xml
<project>
	<certificate path="C:/path/to/your.keystore" password="..." alias="..." alias-password="..." if="android" />
</project>
```

---

### Smaller files

The songs and pictures in `assets/` are already small, so every build is too and nothing has to be installed. After adding new ones, run:

```
haxe -cp art/tools --run CompactAssets --assets
```

- Songs and sounds over 230 kbps are written again at Vorbis quality 6 (about 190 kbps). One that already went through this isn't written again. This needs [ffmpeg](https://ffmpeg.org/download.html).
- Pictures are packed better without losing anything: same pixels, same format. This needs [oxipng](https://github.com/oxipng/oxipng/releases).

Put each program in the `PATH` or in `art/tools/bin`. The APK's script and the two exports (below) do the same on the copies they give out, for what was added and not made smaller yet. Without one of the programs they still work: its part is skipped with a warning. The first time takes some minutes. The results are kept in `export/compact-cache`, which can be deleted. To leave everything at its full size, use `-NoCompact` on the APK's script and `--no-compact` on the exports.

To get the whole game ready to give to players, without your mods, logs and backups, build it and run `haxe art/buildScripts/export_clean_build.hxml --full`. The result is in `export/full`; add `--zip` for a zip.

### Optional C++ cache on Windows

Double-click `art/buildScripts/build_cached.bat` and choose **W** for Windows or **A** for Android. From the project root you can also run either command directly.

```bat
art\buildScripts\build_cached.bat windows
art\buildScripts\build_cached.bat android
```

The first cached build compiles the native files again. Later builds can reuse matching objects even after switching branches or regenerating the build directory. Ordinary incremental builds can be just as fast. The cache does not skip Haxe compilation, APK packaging or Android compatibility checks.

The launcher uses `%LOCALAPPDATA%\VortexEngine\hxcpp\` by default, with separate Windows and Android caches. Each has an 8 GB cleanup target. To use another disk, create `art/buildScripts/cache.local.txt` containing one absolute folder path such as `D:/BuildCache`. This file stays out of Git. The launcher creates its own subfolders there. Keep them exclusively for hxcpp, which removes old files automatically.

Append `--check` to either command to see the cache location and usage without building. The launcher sets the cache only for that run. The normal build commands still work. For a clean Android rebuild when troubleshooting, use the original `build_android.bat -Clean`.

### Troubleshooting

The first C++ build compiles the entire project. Later builds can reuse the files in the target's object folder. If linking fails, check the first compiler or linker error and the selected library versions. Keep a backup of any mods and personal files under `export/` before cleaning build outputs.

### Discord Rich Presence artwork

The default app uses public PNGs from `docs/img/rpc/` on GitHub Pages. Keep the filenames, publish the changed files, rebuild the game and restart it. The compiler adds a short content hash to each image URL. The files need to be accessible at the site configured in `source/backend/Discord.hx`. A fork hosting its own artwork should update that site address.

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
2. Export the clean version. Open a terminal in the engine's folder (the one with `Project.xml`) and run:
   ```
   haxe art/buildScripts/export_clean_build.hxml
   ```
3. The result is in `export/clean`. Open `VortexEngine.exe` there to check it: the menus work, Freeplay and Story Mode are empty, and every song added under `mods/` shows up alone.
4. To share it, add `--zip` (`haxe art/buildScripts/export_clean_build.hxml --zip`) and send `export/clean.zip`.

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

**Options** (after the command):

| Option | What it does |
| --- | --- |
| `--zip` | Also makes `export/clean.zip`, ready to share. |
| `--full` | The whole game, with the base songs, in `export/full`. |
| `--no-compact` | Leaves the songs and pictures at the size they have (see [Smaller files](#smaller-files)). |
| `--dry` | Only shows what would be copied and left out. Nothing is written. |
| `<game folder> <output folder>` | Uses other folders. For example, for a Linux build: `haxe art/buildScripts/export_clean_build.hxml export/release/linux/bin export/clean-linux` |
| `--force` | The output folder is made again from nothing on every export. If it has something an export didn't put there (a file you saved in it, a mod inside its `mods` folder), the export stops and lists it instead of deleting it. `--force` deletes it anyway. |

The scripts are in `art/tools/`: `ExportCleanBuild.hx` is the export, and the folder lists at its top (`SKIP_ROOT`, `SKIP_DIRS`, `DATA_KEEP`) say what's left out, if your version of the engine needs other folders kept or removed.
