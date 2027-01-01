package backend;

#if HSCRIPT_ALLOWED
import funkin.data.song.SongData.SongEventData;
import funkin.modding.events.ScriptEvent;
import funkin.modding.events.ScriptEventType;
import funkin.modding.module.Module;
import funkin.data.song.SongData.SongNoteData;
import funkin.play.character.BaseCharacter;
import funkin.play.event.SongEvent;
import funkin.ui.credits.CreditsDataHandler;
import funkin.util.TimerUtil.SongSequence;
import funkin.play.notes.NoteSprite;
import funkin.play.notes.notekind.NoteKind;
import funkin.play.song.Song as VSliceSongScript;
import funkin.play.stage.Stage;
import funkin.graphics.ScriptTimeline;
import funkin.graphics.ScriptTimeline.ScriptSymbol;

import hxc.HxcInstance;
import hxc.HxcRuntime;

import objects.Character;
import objects.Note;

import psychlua.LuaUtils;

import haxe.Json;

#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Runs the scripts (.hxc files) of V-Slice mods while one of their songs is being played, and their modules on some of the menus.
 *
 * `hxc.HxcRuntime` is what runs the script classes, and the `funkin` package has the classes they import and extend.
 * This is the part in the middle: it loads the scripts of the song's mod, makes the objects out of them
 * and turns what happens on Psych's PlayState into the events V-Slice scripts expect.
 *
 * What's supported: modules, song events, note kinds (with their note styles), song scripts, stage scripts and character scripts.
 * PlayState tells this about everything through `onCallback()`, with the same callbacks it sends to Psych's own scripts.
 *
 * Whatever goes wrong with a script is shown on the screen and written to "hxc_errors.txt", next to the game.
 */
@:access(states.PlayState)
class VSliceScripts
{
	/**
	 * If there are V-Slice scripts running.
	 */
	public static var active(default, null):Bool = false;

	/**
	 * The song isn't a V-Slice one: only the modules of the V-Slice mods made for every song are running (see `load()`).
	 */
	public static var modulesOnly(default, null):Bool = false;

	static var game:states.PlayState = null;
	static var facade:funkin.play.PlayState = null;

	/**
	 * If a mod says it was made for a V-Slice older than 0.9 (its api_version), or has none: what some values changed meaning since.
	 */
	public static function madeBefore09(mod:String):Bool
	{
		#if MODS_ALLOWED
		if(mod == null || mod.length < 1) return true;
		var metadata:Dynamic = @:privateAccess funkin.modding.PolymodHandler.modFileSystem.getMetadata(mod);
		if(metadata == null || metadata.apiVersion == null) return true;
		var version:thx.semver.Version = metadata.apiVersion;
		return version.major == 0 && version.minor < 9;
		#else
		return true;
		#end
	}

	/**
	 * If the song's V-Slice scripts let the player pause now (0.9 Preview 5's `gameplayState.mayPauseGame`). Its rules are for V-Slice
	 * songs; a script turning `allowPause` off is listened to on any song. It never lets pause what the engine doesn't.
	 */
	public static function mayPause():Bool
	{
		if(facade == null) return true;
		var state:funkin.play.GameplayStateMachine = @:privateAccess facade._gameplayState;
		if(!active || modulesOnly) return state == null || state.allowPause;
		return facade.gameplayState.mayPauseGame;
	}

	/**
	 * The player of V-Slice 0.9's cutscenes while it's playing a queue of them (see `funkin.play.cutscene.CutscenePlayer`), null otherwise:
	 * the pause menu has their options then.
	 */
	public static function playingCutscenes():funkin.play.cutscene.CutscenePlayer
	{
		var player:funkin.play.cutscene.CutscenePlayer = (facade != null) ? @:privateAccess facade._cutscenePlayer : null;
		return (player != null && player.playing) ? player : null;
	}

	static var modules:Array<HxcInstance> = [];
	static var songEvents:Map<String, HxcInstance> = [];

	// The ones whose event is on the chart being played. Like on V-Slice, only those are told about what happens on the song:
	// a script made for an event the chart doesn't have has nothing to get ready for
	static var chartSongEvents:Array<HxcInstance> = [];
	static var noteKinds:Map<String, HxcInstance> = [];
	// (the ones scripts make as they go and put on V-Slice's list, `NoteKindManager.noteKinds.set("alt", new NoteKind(...))`)
	static var madeNoteKinds:Map<String, NoteKind> = [];
	static var songScript:HxcInstance = null;
	static var stageScript:HxcInstance = null;
	static var characterScripts:Array<HxcInstance> = [];

	// The note being hit by the player, between PlayState's "pre" callback and the regular one
	static var pendingHit:{note:Note, event:HitNoteScriptEvent, score:Float} = null;

	// Mod each module is from while on a menu, where the ones of every mod run together
	static var moduleMods:haxe.ds.ObjectMap<HxcInstance, String> = new haxe.ds.ObjectMap();

	// Players the scripts that are loaded have something to say about, by their id (see funkin.ui.freeplay.charselect.PlayableCharacter)
	static var scriptedPlayers:Map<String, HxcInstance> = null;

	// What `_data` gives for each character (its file is read once)
	static var characterDataCache:haxe.ds.ObjectMap<objects.Character, Dynamic> = new haxe.ds.ObjectMap();

	// Functions of an object that are being done by its script, see callOverride()
	static var overrideGuards:haxe.ds.ObjectMap<Dynamic, Array<String>> = new haxe.ds.ObjectMap();

	// Signals made for the animations of texture atlas characters scripts asked them from, see getAnimationSignal()
	static var animationSignals:haxe.ds.ObjectMap<flixel.animation.FlxAnimationController, Map<String, Dynamic>> = new haxe.ds.ObjectMap();

	// Classes scripts reach by name, they wouldn't be part of the game if nothing mentioned them
	static var keep:Array<Dynamic> = [
		funkin.Conductor, funkin.Paths, funkin.Preferences, funkin.FunkinMemory, funkin.audio.FunkinSound, funkin.graphics.FunkinSprite,
		funkin.graphics.AtlasSpriteProxy, funkin.play.ResultState,
		funkin.Highscore, funkin.play.notes.NoteDirection,
		shaders.AdjustColorShader, shaders.RainShader,
		funkin.data.event.SongEventRegistry, funkin.data.song.SongData,
		funkin.modding.module.ModuleHandler, funkin.modding.module.ScriptedModule,
		funkin.play.Countdown, funkin.play.Countdown.CountdownStep, funkin.play.PlayStatePlaylist,
		funkin.play.scoring.Scoring, funkin.play.scoring.Scoring.ScoringRank, funkin.modding.PolymodErrorHandler,
		funkin.data.stage.StageRegistry, funkin.modding.events.ScriptEventDispatcher, funkin.ui.AtlasText, funkin.ui.TextMenuList, funkin.ui.TextMenuList.TextMenuItem, funkin.ui.TextMenuList.TextTypedMenuItem,
		funkin.ui.MenuList.MenuTypedList, funkin.ui.MenuList.MenuTypedItem,
		funkin.util.assets.FlxAnimationUtil, funkin.data.song.SongDataUtils, funkin.data.dialogue.ConversationRegistry,
		funkin.ui.transition.stickers.StickerPack, funkin.data.stickers.StickerRegistry, funkin.data.song.SongData.SongTimeChange,
		funkin.ui.AtlasMenuItem, funkin.ui.AtlasMenuItem.MenuListItem, funkin.util.FileUtil, funkin.ui.debug.DebugMenuSubState,
		funkin.ui.debug.results.ResultsDebugSubState,
		funkin.ui.Prompt, funkin.ui.Prompt.ButtonStyle, funkin.ui.freeplay.AlbumRoll, funkin.util.InputUtil, funkin.util.plugins.NewgroundsMedalPlugin,
		funkin.PlayerSettings, funkin.util.SwipeUtil, funkin.graphics.FunkinCamera,
		funkin.play.notes.notestyle.NoteStyle, funkin.play.notes.notestyle.ScriptedNoteStyle, funkin.data.notestyle.NoteStyleRegistry, funkin.data.event.SongEventSchema,
		funkin.util.tools.StringTools, funkin.util.tools.ArrayTools, funkin.util.tools.MapTools, funkin.util.tools.IntTools,
		funkin.util.tools.FloatTools, funkin.util.tools.IteratorTools, funkin.util.BezierUtil, funkin.util.PlatformUtil,
		funkin.util.SerializerUtil, funkin.util.MouseUtil,
		funkin.play.character.BaseCharacter.CharacterType, funkin.play.event.ScriptedSongEvent,
		funkin.play.notes.Strumline, funkin.play.notes.notekind.NoteKindManager, funkin.play.notes.notekind.ScriptedNoteKind,
		funkin.play.song.ScriptedSong, funkin.play.stage.Stage.ScriptedStage,
		funkin.save.Save, funkin.util.Constants,
		funkin.ui.MusicBeatState, funkin.ui.MusicBeatSubState,
		funkin.ui.options.OptionsState, funkin.ui.options.PreferencesMenu, funkin.ui.options.ControlsMenu, funkin.ui.options.InputItem,
		funkin.ui.options.OptionsState.OptionsMenu, funkin.ui.Codex, funkin.ui.options.items.CheckboxPreferenceItem,
		funkin.ui.options.items.NumberPreferenceItem, funkin.ui.options.items.EnumPreferenceItem,
		funkin.ui.story.Level, funkin.ui.story.Level.ScriptedLevel,
		funkin.assets.FunkinAssetCache, funkin.touch.ui.FunkinBackButton,
		funkin.Assets, funkin.audio.VoicesGroup, funkin.data.character.CharacterDataParser, funkin.data.story.level.LevelRegistry,
		funkin.modding.ModStore, funkin.modding.PolymodHandler, funkin.play.character.NeneBaseCharacter,
		funkin.play.components.PopUpStuff, funkin.play.cutscene.VideoCutscene.CutsceneType,
		funkin.play.cutscene.dialogue.DialogueBox, funkin.play.cutscene.dialogue.DialogueBox.FunkinTypeText,
		funkin.ui.credits.CreditsDataHandler, funkin.util.AnsiUtil, funkin.util.FlxTweenUtil, funkin.util.HapticUtil, funkin.util.ReflectUtil,
		funkin.util.TimerUtil.Sequence, funkin.util.TimerUtil.SongSequence, shaders.DropShadowShader, funkin.util.GRhythmUtil,
		funkin.effects.FunkTrail, funkin.effects.RetroCameraFade, funkin.mobile.input.ControlsHandler,
		funkin.data.freeplay.player.PlayerRegistry, funkin.data.freeplay.player.PlayerData, funkin.data.freeplay.player.PlayerData.PlayerFreeplayDJData,
		funkin.audio.visualize.ABotVis, funkin.data.song.SongRegistry, shaders.SserafimShader,
		funkin.graphics.framebuffer.FixedBitmapData, funkin.graphics.framebuffer.FixedBitmapData.BitmapDataUtil,
		funkin.ui.freeplay.charselect.PlayableCharacter, funkin.ui.freeplay.charselect.PlayableCharacter.ScriptedPlayableCharacter,
		objects.freeplay.FreeplayDJ.FreeplayDJStates,
		funkin.play.GameOverSubState, funkin.play.PauseSubState, funkin.play.cutscene.VideoCutscene,
		funkin.play.cutscene.dialogue.Conversation, funkin.play.cutscene.dialogue.Conversation.ConversationState, funkin.play.stage.StageProp,
		funkin.ui.FullScreenScaleMode, funkin.util.BitmapUtil, funkin.util.MathUtil, funkin.util.EaseUtil, funkin.util.WindowUtil, funkin.util.DateUtil, funkin.util.SortUtil, funkin.util.TouchUtil,
		shaders.VSliceShaders.OverlayBlend, shaders.VSliceShaders.TextureSwap, shaders.FreeplayShaders.GaussianBlurShader,
		shaders.VSliceShaders.WiggleEffectRuntime, shaders.VSliceShaders.VSliceWiggleType,
		shaders.VSliceShaders.Grayscale, shaders.VSliceShaders.HSVShader, shaders.VSliceShaders.MosaicEffect, shaders.VSliceShaders.InverseDotsShader,
		shaders.VSliceShaders.PuddleShader, shaders.FreeplayShaders.PureColor, shaders.VSliceShaders.RuntimeCustomBlendShader,
		shaders.FreeplayShaders.AngleMask, shaders.FreeplayShaders.StrokeShader, shaders.FreeplayShaders.BlueFade, shaders.LeftMaskShader,
		funkin.input.Cursor, #if hxvlc funkin.graphics.video.FunkinVideoSprite, funkin.graphics.video.platform.NativeVideo, #end
		funkin.play.cutscene.Cutscene, funkin.play.cutscene.CutsceneQueue, funkin.play.cutscene.CutscenePlayer,
		funkin.play.cutscene.CutsceneSequence, funkin.play.cutscene.type.CutsceneType, funkin.play.song.Song.SongState,
		funkin.ui.freeplay.dj.FreeplayDJAnimation, funkin.ui.charSelect.characters.CharSelectCharacter.CharacterAnimation,
		funkin.ui.debug.cameraeditor.CameraEditorState,

		// from the libraries, only part of the game if something uses them
		flixel.addons.display.FlxBackdrop, flixel.addons.display.FlxTiledSprite, flixel.addons.display.FlxRuntimeShader,
		flixel.addons.text.FlxTypeText, flixel.addons.effects.FlxTrail, flixel.addons.effects.FlxSkewedSprite, flixel.effects.FlxFlicker,
		flixel.group.FlxSpriteGroup, flixel.math.FlxRect, flixel.math.FlxAngle, flixel.util.FlxGradient, flixel.util.FlxSort,
		openfl.filters.BlurFilter, openfl.filters.ShaderFilter, openfl.filters.ColorMatrixFilter, openfl.filters.GlowFilter, openfl.filters.DropShadowFilter
	];

	// What scripts use without importing: V-Slice's own scripts do it with these, and mods copy them
	static var noImport:Array<Dynamic> = [
		funkin.Assets, flixel.FlxG,
		funkin.Conductor, funkin.Paths, funkin.Preferences, funkin.audio.FunkinSound, funkin.graphics.FunkinSprite,
		funkin.modding.module.ModuleHandler, funkin.play.Countdown, funkin.play.PlayState, funkin.play.PlayStatePlaylist,
		funkin.save.Save, funkin.util.Constants
	];

	// ------------------------------------------------------------------------------------------
	// Error log
	// ------------------------------------------------------------------------------------------

	/**
	 * File the problems of the scripts of the song being played are written to, next to the game. It's made again for every song.
	 */
	public static inline var LOG_PATH:String = 'hxc_errors.txt';

	/**
	 * The same for the scripts that run on a menu, so going back to the menus doesn't take away what was written about the song.
	 */
	public static inline var MENU_LOG_PATH:String = 'hxc_errors_menu.txt';

	static var logPath:String = LOG_PATH;
	static var logHeader:String = '';
	static var logErrors:Array<String> = [];
	static var logWarnings:Array<String> = [];
	static var logMissing:Array<String> = [];
	static var logUnused:Array<String> = [];
	static var logAnnounced:Bool = false;

	static function resetLog(path:String):Void
	{
		logPath = path;
		logHeader = '';
		logErrors = [];
		logWarnings = [];
		logMissing = [];
		logUnused = [];
		logAnnounced = false;

		// what's there is about the song played before
		#if sys
		try
		{
			if(FileSystem.exists(logPath)) FileSystem.deleteFile(logPath);
		}
		catch(e:Dynamic) {}
		#end
	}

	// A script with a mistake on its text (V-Slice says it on a window when it opens). The one of another song isn't this song's
	// problem: it's only told on the menus, which read them all
	static function onUnreadableScript(path:String, code:String, message:String):Bool
	{
		if(ofAnotherSong(path, code))
		{
			trace('[HXC] Another song\'s script was left out: $message');
			return true;
		}
		onScriptError('A script of the mod has a mistake and was left out: ' + (message.indexOf(path) > -1 ? message : '$path: $message'));
		return true;
	}

	// A script with "=<", read as "<=" (see hxc.HxcParser): it works here only. Whoever makes the mod has to know that V-Slice doesn't
	// read a file like that at all
	static function onSwappedOperator(path:String, code:String, lines:Array<Int>):Void
	{
		if(ofAnotherSong(path, code)) return;
		var message:String = Language.getPhrase('hxc_swapped_operator', 'WARNING: "=<" on {1}, line {2}. This script only worked because '
			+ 'Vortex Engine reads "=<" as "<=". On V-Slice it BREAKS: the whole script is left out. Write "<=" instead.', [path, lines.join(', ')]);
		if(logWarnings.contains(message)) return;
		warn(message);
		#if HSCRIPT_ALLOWED
		if(states.PlayState.instance == null && !shownOnMenus.exists(message))
		{
			shownOnMenus.set(message, true);
			psychlua.StateScripts.printOnce('[HXC] $message', FlxColor.YELLOW);
		}
		#end
	}

	// If it's the script of a song that isn't the one being played
	static function ofAnotherSong(path:String, code:String):Bool
	{
		if(states.PlayState.instance == null || states.PlayState.SONG == null) return false;
		if(path.replace('\\', '/').indexOf('/scripts/songs/') < 0) return false;
		var folder:String = Song.loadedSongName;
		return !mentions(code, Paths.formatToSongPath(states.PlayState.SONG.song)) && (folder == null || !mentions(code, folder));
	}

	static function mentions(code:String, song:String):Bool
	{
		code = code.toLowerCase();
		song = song.toLowerCase();
		return code.indexOf('\'$song\'') > -1 || code.indexOf('"$song"') > -1;
	}

	// (the menus read the scripts again each time: the same problem is on the screen once)
	static var shownOnMenus:Map<String, Bool> = [];

	static function onScriptError(message:String):Void
	{
		trace('[HXC] $message');
		if(states.PlayState.instance != null) states.PlayState.instance.addTextToDebug('[HXC] $message', FlxColor.RED);
		#if HSCRIPT_ALLOWED
		else if(!shownOnMenus.exists(message))
		{
			shownOnMenus.set(message, true);
			psychlua.StateScripts.printOnce('[HXC] $message', FlxColor.RED);
		}
		#end

		logErrors.push(message);
		writeLog();
		StepLog.add('Script error: ' + message); //(when it happened, among the steps)
	}

	/**
	 * Something a script asked for that the engine can't do, which isn't an error of the script.
	 */
	public static function warn(message:String, onlyOnFile:Bool = false):Void
	{
		if(logWarnings.contains(message)) return;

		trace('[HXC] $message');
		if(!onlyOnFile && states.PlayState.instance != null) states.PlayState.instance.addTextToDebug('[HXC] $message', FlxColor.YELLOW);

		logWarnings.push(message);
		writeLog();
	}

	static function writeLog():Void
	{
		#if sys
		var text:StringBuf = new StringBuf();
		text.add('Vortex Engine - problems with V-Slice scripts (.hxc)\n');
		text.add(logHeader);

		if(logErrors.length > 0)
		{
			text.add('\n[Errors]\n');
			for (num => message in logErrors)
				text.add('${num + 1}. $message\n');
		}
		if(logMissing.length > 0)
		{
			text.add('\n[Imports that are not supported]\n');
			for (line in logMissing)
				text.add('- $line\n');
		}
		if(logWarnings.length > 0)
		{
			text.add('\n[Warnings]\n');
			for (message in logWarnings)
				text.add('- $message\n');
		}
		if(logUnused.length > 0)
		{
			text.add('\n[Imports that are not supported, but the scripts never use]\n');
			text.add(logUnused.join(', ') + '\n');
		}

		try
		{
			File.saveContent(logPath, text.toString());
			// (not for what's only written down for whoever goes looking: the file has things that aren't about the song)
			if(!logAnnounced && (logErrors.length > 0 || logMissing.length > 0) && states.PlayState.instance != null)
			{
				logAnnounced = true;
				states.PlayState.instance.addTextToDebug('[HXC] The script problems of this song are saved to "$logPath", on the game\'s folder', FlxColor.WHITE);
			}
		}
		catch(e:Dynamic)
		{
			trace('[HXC] Could not write "$logPath": $e');
		}
		#end
	}

	// Path of a script inside its mod
	static function shortPath(path:String):String
	{
		path = path.replace('\\', '/');
		var position:Int = path.indexOf('/scripts/');
		if(position > -1) return path.substr(position + 1);

		#if MODS_ALLOWED
		// (the ones outside of "scripts", from the mod's folder on)
		var root:String = Paths.mods().replace('\\', '/');
		if(path.startsWith(root))
		{
			var end:Int = path.indexOf('/', root.length);
			if(end > -1) return path.substr(end + 1);
		}
		#end
		return path;
	}

	/**
	 * Loads the scripts of a mod, returns how many classes it has. On V-Slice every .hxc file of a mod is a script wherever it is
	 * (Polymod reads them all): most mods have them in "scripts", some keep a song's next to its chart (Vs Impostor's Lights Down
	 * has the ones of its characters in "data/songs/lights-down").
	 */
	static function loadModScripts(mod:String):Int
	{
		#if MODS_ALLOWED
		var files = modFiles(mod);
		var count:Int = HxcRuntime.loadFiles(files.source, mod == PolymodCompat.BASE_MOD ? baseSources : null);
		if(count > 0 && mod != PolymodCompat.BASE_MOD)
			hxc.HxcPatches.register(mod, PolymodCompat.idOf(mod), [for (cls in HxcRuntime.classes) if(cls.compiled == null && cls.decl.meta != null && cls.decl.meta.length > 0 && getScriptMod(cls) == mod) cls]);
		return count;
		#else
		return 0;
		#end
	}

	static var scriptFiles:Map<String, {source:Array<String>, compiled:Array<String>}> = [];

	#if MODS_ALLOWED
	// Only the generated pack is constant between module reloads. A worker owns
	// its local copy until publication. A late result can only reach its own queue.
	static var baseSources:Map<String, String>;
	static var pendingBase:sys.thread.Deque<Map<String, String>>;

	public static function prepareBase(pool:sys.thread.FixedThreadPool):Void
	{
		if(baseSources == null && pendingBase == null)
		{
			var paths = modFiles(PolymodCompat.BASE_MOD).source;
			var ready = pendingBase = new sys.thread.Deque<Map<String, String>>();
			pool.run(() -> {
				var sources:Map<String, String> = [];
				for(path in paths)
					try sources.set(path, File.getContent(path)) catch(_:Dynamic) {} // Normal loader retries and reports errors.
				ready.add(sources);
			});
		}
		#if lime_cffi ModFonts.prepareBase(pool); #end
	}

	static function modFiles(mod:String)
	{
		var files = scriptFiles.get(mod);
		if(files == null)
		{
			var compiled = [];
			var source = HxcRuntime.findFiles(Paths.mods('$mod/scripts'), null, null, compiled);
			// (the rest of the mod's folders too: V-Slice reads scripts wherever they are. Not the base game's own V-Slice content, made by
			// art/tools/BuildVSliceBase.hx with all of its scripts in "scripts": its 228 other folders took 32 ms to go through for none)
			if(mod != PolymodCompat.BASE_MOD) HxcRuntime.findFiles(Paths.mods(mod), ['scripts', '_merge', '_append'], source, compiled); //(those change other scripts, see hxc.HxcMerge)
			compiled.sort(Reflect.compare);
			// (one file per name, the one made for this platform: see `CppiaTarget`)
			files = {source: source, compiled: CppiaTarget.select(compiled)};
			scriptFiles.set(mod, files);
		}
		return files;
	}

	static function loadCompiled(owners:Array<String>):Void
	{
		var began = haxe.Timer.stamp();
		var paths = [for(owner in owners) if(modFiles(owner).compiled.length > 0) owner];
		if(DirectPlay.has('perf')) trace('MODTIME discovery ${Std.int((haxe.Timer.stamp() - began) * 1000)}ms');
		if(paths.length == 0) return;
		var byId:Map<String, String> = [];
		var dependencies:Map<String, Array<String>> = [];
		for(owner in paths)
		{
			try
			{
				var raw = File.getContent(Paths.mods(owner + '/' + PolymodCompat.META_FILE));
				if(raw.charCodeAt(0) == 0xfeff) raw = raw.substr(1);
				var meta:Dynamic = tjson.TJSON.parse(raw);
				if(meta.id != null) byId.set(meta.id, owner);
				if(meta.dependencies != null) dependencies.set(owner, Reflect.fields(meta.dependencies));
			}
			catch(e:Dynamic) warn('Could not read compiled script dependencies of "$owner": $e', true);
		}
		var visited:Map<String, Bool> = [];
		function loadOwner(owner:String):Void
		{
			if(visited.exists(owner)) return;
			visited.set(owner, true);
			var needs = dependencies.get(owner);
			if(needs != null) for(id in needs) if(byId.exists(id)) loadOwner(byId[id]);
			for(path in modFiles(owner).compiled)
				try funkin.modding.CppiaScripts.load(path)
				catch(e:Dynamic) warn('Could not load compiled script "$path": $e', true);
		}
		for(owner in paths)
		{
			var start = haxe.Timer.stamp();
			loadOwner(owner);
			if(DirectPlay.has('perf')) trace('MODTIME compiled $owner ${Std.int((haxe.Timer.stamp() - start) * 1000)}ms');
		}
	}
	#end

	// ------------------------------------------------------------------------------------------
	// Loading
	// ------------------------------------------------------------------------------------------

	static var watchingFocus:Bool = false;

	static function tellFocus(type:String):Void
	{
		var event:FocusScriptEvent = new FocusScriptEvent(type);
		if(active) dispatch(event);
		else if(menuState != null && modules.length > 0) dispatchToModules(event);
	}

	/**
	 * The ones of these imports that scripts can't have here (classes of V-Slice the engine has nothing for).
	 */
	public static function describeImports(paths:Array<String>):String
	{
		setupRuntime();
		var lines:Array<String> = [];
		for (path in paths)
		{
			path = path.trim();
			if(path.length < 1) continue;
			var value:Dynamic = HxcRuntime.resolveImport(path);
			var name:String = null;
			var instance:Array<String> = [];
			var statics:Array<String> = [];
			if(value != null && Std.isOfType(value, Class))
			{
				var cls:Class<Dynamic> = value;
				name = Type.getClassName(cls);
				instance = Type.getInstanceFields(cls);
				statics = Type.getClassFields(cls);
				var chain:Class<Dynamic> = cls;
				while(chain != null)
				{
					var chainName:String = Type.getClassName(chain);
					var extras:Map<String, Dynamic> = HxcRuntime.memberExtras.get(chainName);
					if(extras != null) for (key in extras.keys()) instance.push(key);
					for (key => byClass in HxcRuntime.memberGetters) if(byClass.exists(chainName)) instance.push(key);
					for (key => byClass in HxcRuntime.memberReplacements) if(byClass.exists(chainName)) instance.push(key);
					var staticExtras:Map<String, Dynamic> = HxcRuntime.staticExtras.get(chainName);
					if(staticExtras != null) for (key in staticExtras.keys()) statics.push(key);
					chain = Type.getSuperClass(chain);
				}
			}
			else if(value != null && Std.isOfType(value, Enum)) name = 'enum ' + Type.getEnumName(value);
			lines.push(haxe.Json.stringify({path: path, name: name, instance: instance, statics: statics}));
		}
		return lines.join('\n');
	}

	public static function unresolvedImports(paths:Array<String>):Array<String>
	{
		setupRuntime();
		return [for (path in paths) if(path != null && path.trim().length > 0 && HxcRuntime.resolveImport(path.trim()) == null) path.trim()];
	}

	static var modulePhoneInterface:Null<Bool> = null;

	// A session module retains the branches parsed with #if mobile. Reload it
	// between screens if the player changed the HUD since the previous screen.
	static function prepareScreenScripts():Void
	{
		var phone = TouchControls.phoneInterface();
		if(modulePhoneInterface != null && modulePhoneInterface != phone) clearModuleCache();
		modulePhoneInterface = phone;
		setupRuntime();
		HxcRuntime.clear();
		hxc.HxcPatches.clear();
		#if MODS_ALLOWED hxc.HxcMerge.files = []; #end
	}

	static function setupRuntime():Void
	{
		// (what the modules keep stays theirs when the scripts are loaded again, see `HxcRuntime.keptObjects()`)
		HxcRuntime.keptScripts = () -> [for (module in sessionModules) module];
		HxcRuntime.customImports.set('flixel.util.FlxColor', psychlua.HScript.CustomFlxColor);
		HxcRuntime.customImports.set('flixel.effects.FlxFlicker', funkin.effects.ScriptFlicker); //(flixel's own crashes the way the base game uses it)
		HxcRuntime.customImports.set('flixel.ui.FlxBar', funkin.ui.ScriptBar); //(flixel's own can't follow a variable of a script)
		HxcRuntime.customImports.set('openfl.display.BlendMode', hxc.ScriptStandIns.ScriptBlendMode); //(an abstract: its values)
		HxcRuntime.customImports.set('funkin.play.components.SubtitlesAlignment', funkin.play.components.Subtitles.ScriptSubtitlesAlignment);
		HxcRuntime.customImports.set('funkin.play.components.Subtitles.SubtitlesAlignment', funkin.play.components.Subtitles.ScriptSubtitlesAlignment);
		// (V-Slice's Character Select is a substate over the menus, here it's a state of its own: modules that only listen on it ask for it)
		HxcRuntime.customImports.set('funkin.ui.charSelect.CharSelectSubState', states.CharacterSelectState);

		// The new places and names V-Slice 0.9 gave to classes (its `buildCompatAliases()` takes the old ones to them, here it's the
		// other way: the engine's are on the old places)
		for (name => cls in ([
			'funkin.ui.charSelect.CharacterSelectState' => states.CharacterSelectState,
			'funkin.ui.charSelect.characters.Nametag' => funkin.ui.charSelect.Nametag,
			'funkin.ui.charSelect.icons.Lock' => funkin.ui.charSelect.Lock,
			'funkin.ui.transition.loading.LoadingState' => funkin.ui.transition.LoadingState,
			'funkin.ui.transition.loading.StickerLoadingState' => funkin.ui.transition.LoadingState,
			'funkin.ui.transition.loading.ThrobberLoadingState' => funkin.ui.transition.LoadingState,
			'funkin.ui.transition.loading.FunkayLoadingState' => funkin.ui.transition.LoadingState,
			'funkin.ui.transition.StickerTransition' => funkin.ui.transition.stickers.StickerSubState,
			'funkin.ui.transition.Transition.FlxTransition' => flixel.addons.transition.Transition, //(0.9's typedef of it)
			'funkin.modding.compat.StickerSubState.StickerTransitionSprite' => funkin.ui.transition.stickers.StickerSubState.StickerTransitionSprite,
			'funkin.modding.compat.Paths' => funkin.Paths,
			'funkin.graphics.video.platform.WebVideo' => funkin.graphics.video.platform.NativeVideo, //(the web's, made on the web only)
			'funkin.memory.FunkinMemory' => funkin.FunkinMemory,
			'funkin.modding.compat.VideoCutscene' => funkin.play.cutscene.VideoCutscene,
			'funkin.modding.compat.CutsceneType' => funkin.play.cutscene.VideoCutscene.CutsceneType,
			'funkin.modding.compat.CutsceneType.OldCutsceneType' => funkin.play.cutscene.VideoCutscene.CutsceneType,
			'funkin.play.song.Song.SongState' => funkin.play.song.Song.SongState,
			'funkin.play.song.Song.SongStateMachine' => funkin.play.song.Song.SongStateMachine,
			'funkin.ui.freeplay.dj.BaseFreeplayDJ.FreeplayDJAnimation' => funkin.ui.freeplay.dj.FreeplayDJAnimation,
			'funkin.ui.charSelect.characters.CharSelectCharacter.CharacterAnimation' => funkin.ui.charSelect.characters.CharSelectCharacter.CharacterAnimation,
			'funkin.ui.charSelect.characters.CharSelectCharacter.CharacterSelectType' => funkin.ui.charSelect.characters.CharSelectCharacter.CharacterSelectType,
			'funkin.play.GameplayStateMachine.GameplayState' => funkin.play.GameplayStateMachine.GameplayState,
			'funkin.play.cutscene.CutsceneQueue.QueueCutsceneParams' => funkin.play.cutscene.CutsceneQueue,
			'funkin.modding.compat.CharacterDataParser' => funkin.data.character.CharacterDataParser,
			'funkin.modding.compat.DebugMenuSubState' => funkin.ui.debug.DebugMenuSubState,
			'funkin.modding.compat.StickerSubState' => funkin.ui.transition.stickers.StickerSubState,
			'funkin.modding.compat.HTML5Video' => funkin.graphics.video.FunkinVideoSprite,
			'funkin.play.character.CharacterData.CharacterDataParser' => funkin.data.character.CharacterDataParser,
			'funkin.touch.input.PreciseInputHandler' => funkin.mobile.input.PreciseInputHandler,
			'funkin.touch.ui.FunkinButton' => funkin.mobile.ui.FunkinButton,
			'funkin.touch.ui.FunkinHitbox.FunkinHint' => funkin.mobile.ui.FunkinHitbox.FunkinHint,
			'funkin.touch.ui.FunkinHitbox.FunkinHintAlphaStyle' => funkin.mobile.ui.FunkinHitbox.FunkinHintAlphaStyle,
			'funkin.touch.ui.options.ControlsSchemeMenu' => funkin.mobile.ui.options.ControlsSchemeMenu,
			'funkin.touch.ui.options.objects.SchemeMenuButton' => funkin.mobile.ui.options.objects.SchemeMenuButton,
			'funkin.touch.ui.options.objects.HitboxShowcase' => funkin.mobile.ui.options.objects.HitboxShowcase,
			'funkin.touch.ui.FunkinOptionsButton' => funkin.mobile.ui.mainmenu.FunkinOptionsButton,
			'funkin.util.mobile.DeviceTierUtil' => funkin.util.mobile.DeviceTierUtil,
			'funkin.util.assets.StagedCache' => funkin.util.assets.StagedCache,
			'funkin.touch.input.ControlsHandler' => funkin.mobile.input.ControlsHandler,
			'funkin.touch.ui.FunkinBackButton' => funkin.mobile.ui.FunkinBackButton,
			'funkin.touch.ui.FunkinHitbox' => funkin.mobile.ui.FunkinHitbox,
			'funkin.graphics.framebuffer.FixedBitmapData' => openfl.display.BitmapData,
			'animate.internal.filters.AdjustColorFilter' => animate.internal.filters.AdjustColorFilter,
			'polymod.patch.PatchState' => polymod.patch.PatchState
		]:Map<String, Dynamic>)) HxcRuntime.customImports.set(name, cls);
		// Enum abstracts are erased by Haxe. Scripts need the values when comparing a button or selecting a layout.
		HxcRuntime.customImports.set('funkin.util.mobile.DeviceTierUtil.DeviceTier', {LOW: 0, MID: 1, HIGH: 2});
		HxcRuntime.customImports.set('funkin.touch.ui.FunkinButton.FunkinButtonStatus', {NORMAL: 0, PRESSED: 1});
		HxcRuntime.customImports.set('funkin.touch.ui.FunkinHitbox.FunkinHitboxControlSchemes', {
			Arrows: 'Arrows', FourLanes: 'Four Lanes', DoubleThumbTriangle: 'Double Thumb Triangle',
			DoubleThumbSquare: 'Double Thumb Square', DoubleThumbDPad: 'Double Thumb DPad'
		});
		// (the song capsules of V-Slice's Freeplay: here they're the engine's own, made the same way)
		HxcRuntime.customImports.set('funkin.ui.freeplay.SongMenuItem', objects.freeplay.FreeplayCapsule);
		// Reading data or replacing onConfirm on an offscreen song doesn't need its artwork.
		for(field in ['forEachAlive', 'members', 'add', 'songText', 'capsule', 'ranking', 'favIcon', 'newText'])
		{
			var getters = HxcRuntime.memberGetters.get(field);
			if(getters == null) HxcRuntime.memberGetters.set(field, getters = new Map());
			HxcRuntime.foundGetters.remove(field);
			getters.set(Type.getClassName(objects.freeplay.FreeplayCapsule), function(cap:objects.freeplay.FreeplayCapsule):Dynamic
			{
				if(cap.loadDisplay != null) cap.loadDisplay();
				return null;
			});
		}
		HxcRuntime.customImports.set('funkin.ui.freeplay.CapsuleNumber', objects.freeplay.FreeplayCapsule.CapsuleNumber);
		// (V-Slice's song data has a "raw" class under each of its abstracts: here they're one class)
		HxcRuntime.customImports.set('funkin.data.song.SongNoteDataRaw', funkin.data.song.SongData.SongNoteData);
		HxcRuntime.customImports.set('funkin.data.song.SongData.SongNoteDataRaw', funkin.data.song.SongData.SongNoteData);
		HxcRuntime.customImports.set('funkin.data.song.SongEventDataRaw', funkin.data.song.SongData.SongEventData);
		HxcRuntime.customImports.set('funkin.data.song.SongData.SongEventDataRaw', funkin.data.song.SongData.SongEventData);

		// V-Slice's classes to make script classes through: `ScriptedFlxSprite.init('MyClass', ...)`
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedFlxBasic', funkin.modding.base.ScriptedClasses.ScriptedFlxBasic);
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedFlxObject', funkin.modding.base.ScriptedClasses.ScriptedFlxObject);
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedFlxSprite', funkin.modding.base.ScriptedClasses.ScriptedFlxSprite);
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedFlxSpriteGroup', funkin.modding.base.ScriptedClasses.ScriptedFlxSpriteGroup);
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedFlxTypedGroup', funkin.modding.base.ScriptedClasses.ScriptedFlxTypedGroup);
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedFlxState', funkin.modding.base.ScriptedClasses.ScriptedFlxState);
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedFlxTransitionableState', funkin.modding.base.ScriptedClasses.ScriptedFlxState);
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedFlxSubState', funkin.modding.base.ScriptedClasses.ScriptedFlxSubState);
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedFlxRuntimeShader', funkin.modding.base.ScriptedClasses.ScriptedFlxRuntimeShader);
		HxcRuntime.customImports.set('funkin.graphics.ScriptedFunkinSprite', funkin.modding.base.ScriptedClasses.ScriptedFunkinSprite);
		HxcRuntime.customImports.set('funkin.group.ScriptedFunkinSpriteGroup', funkin.group.ScriptedFunkinGroup.ScriptedFunkinSpriteGroup);
		HxcRuntime.customImports.set('funkin.ui.ScriptedMusicBeatState', funkin.modding.base.ScriptedClasses.ScriptedMusicBeatState);
		HxcRuntime.customImports.set('funkin.ui.ScriptedMusicBeatSubState', funkin.modding.base.ScriptedClasses.ScriptedMusicBeatSubState);
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedMusicBeatState', funkin.modding.base.ScriptedClasses.ScriptedMusicBeatState);
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedMusicBeatSubState', funkin.modding.base.ScriptedClasses.ScriptedMusicBeatSubState);

		// and what a script class that extends one of those (`class MyMenu extends ScriptedMusicBeatSubState`) is
		for (pair in ([
			[funkin.modding.base.ScriptedClasses.ScriptedFlxBasic, flixel.FlxBasic],
			[funkin.modding.base.ScriptedClasses.ScriptedFlxObject, flixel.FlxObject],
			[funkin.modding.base.ScriptedClasses.ScriptedFlxSprite, flixel.FlxSprite],
			[funkin.modding.base.ScriptedClasses.ScriptedFunkinSprite, funkin.graphics.FunkinSprite],
			[funkin.modding.base.ScriptedClasses.ScriptedFlxSpriteGroup, flixel.group.FlxSpriteGroup],
			[funkin.modding.base.ScriptedClasses.ScriptedFlxTypedGroup, flixel.group.FlxGroup],
			[funkin.modding.base.ScriptedClasses.ScriptedFlxState, flixel.FlxState],
			[funkin.modding.base.ScriptedClasses.ScriptedFlxSubState, flixel.FlxSubState],
			[funkin.modding.base.ScriptedClasses.ScriptedMusicBeatState, backend.MusicBeatState],
			[funkin.modding.base.ScriptedClasses.ScriptedMusicBeatSubState, backend.MusicBeatSubstate],
			[funkin.modding.base.ScriptedClasses.ScriptedFlxRuntimeShader, flixel.addons.display.FlxRuntimeShader],
			[funkin.group.ScriptedFunkinGroup, funkin.group.FunkinGroup],
			[funkin.group.ScriptedFunkinGroup.ScriptedFunkinSpriteGroup, funkin.group.FunkinGroup],
			[funkin.play.notes.ScriptedStrumline, funkin.play.notes.Strumline],
			[funkin.ui.transition.stickers.ScriptedStickerPack, funkin.ui.transition.stickers.StickerPack],
			[funkin.graphics.video.ScriptedFunkinVideoSprite, funkin.graphics.video.FunkinVideoSprite],
			[funkin.modding.base.ScriptedFlxStrip, flixel.FlxStrip],
			[funkin.play.character.ScriptedCharacter.ScriptedBaseCharacter, funkin.play.character.BaseCharacter],
			[funkin.play.character.ScriptedCharacter.ScriptedSparrowCharacter, funkin.play.character.BaseCharacter.SparrowCharacter],
			[funkin.play.character.ScriptedCharacter.ScriptedMultiSparrowCharacter, funkin.play.character.BaseCharacter.MultiSparrowCharacter],
			[funkin.play.character.ScriptedCharacter.ScriptedPackerCharacter, funkin.play.character.BaseCharacter.PackerCharacter],
			[funkin.play.character.ScriptedCharacter.ScriptedAnimateAtlasCharacter, funkin.play.character.BaseCharacter.AnimateAtlasCharacter],
			[funkin.play.character.ScriptedCharacter.ScriptedMultiAnimateAtlasCharacter, funkin.play.character.BaseCharacter.MultiAnimateAtlasCharacter]
		]:Array<Array<Dynamic>>))
			HxcRuntime.extendedThrough.set(Type.getClassName(pair[0]), pair[1]);

		funkin.util.WindowUtil.initWindowEvents();

		// the game's window being left and come back to: every script on a song, the modules on the menus
		if(!watchingFocus)
		{
			watchingFocus = true;
			FlxG.signals.focusLost.add(function() tellFocus(ScriptEventType.FOCUS_LOST));
			FlxG.signals.focusGained.add(function() tellFocus(ScriptEventType.FOCUS_GAINED));
		}

		// V-Slice's shaders are the engine's own. They can't be on a "funkin.graphics.shaders" package:
		// C++ takes the engine's "shaders" package for that one when a class in there extends something of it
		HxcRuntime.customImports.set('funkin.graphics.shaders.AdjustColorShader', shaders.AdjustColorShader);
		HxcRuntime.customImports.set('funkin.graphics.shaders.RuntimeRainShader', shaders.VSliceShaders.RuntimeRainShader);
		HxcRuntime.customImports.set('funkin.graphics.shaders.RuntimePostEffectShader', shaders.VSliceShaders.RuntimePostEffectShader);
		HxcRuntime.customImports.set('funkin.graphics.shaders.DropShadowShader', shaders.DropShadowShader);
		HxcRuntime.customImports.set('funkin.graphics.shaders.SserafimShader', shaders.SserafimShader);
		HxcRuntime.customImports.set('funkin.input.Controls', backend.Controls);
		HxcRuntime.customImports.set('funkin.graphics.shaders.OverlayBlend', shaders.VSliceShaders.OverlayBlend);
		HxcRuntime.customImports.set('funkin.graphics.shaders.TextureSwap', shaders.VSliceShaders.TextureSwap);
		HxcRuntime.customImports.set('funkin.graphics.shaders.GaussianBlurShader', shaders.FreeplayShaders.GaussianBlurShader);
		HxcRuntime.customImports.set('funkin.graphics.shaders.WiggleEffectRuntime', shaders.VSliceShaders.WiggleEffectRuntime);
		HxcRuntime.customImports.set('funkin.graphics.shaders.WiggleEffectType', shaders.VSliceShaders.VSliceWiggleType);
		HxcRuntime.customImports.set('funkin.graphics.shaders.Grayscale', shaders.VSliceShaders.Grayscale);
		HxcRuntime.customImports.set('funkin.graphics.shaders.HSVShader', shaders.VSliceShaders.HSVShader);
		HxcRuntime.customImports.set('funkin.graphics.shaders.MosaicEffect', shaders.VSliceShaders.MosaicEffect);
		HxcRuntime.customImports.set('funkin.graphics.shaders.InverseDotsShader', shaders.VSliceShaders.InverseDotsShader);
		HxcRuntime.customImports.set('funkin.graphics.shaders.PuddleShader', shaders.VSliceShaders.PuddleShader);
		HxcRuntime.customImports.set('funkin.graphics.shaders.PureColor', shaders.FreeplayShaders.PureColor);
		HxcRuntime.customImports.set('funkin.graphics.shaders.AngleMask', shaders.FreeplayShaders.AngleMask);
		HxcRuntime.customImports.set('funkin.graphics.shaders.StrokeShader', shaders.FreeplayShaders.StrokeShader);
		HxcRuntime.customImports.set('funkin.graphics.shaders.BlueFade', shaders.FreeplayShaders.BlueFade);
		HxcRuntime.customImports.set('funkin.graphics.shaders.LeftMaskShader', shaders.LeftMaskShader);
		HxcRuntime.customImports.set('funkin.graphics.shaders.RuntimeCustomBlendShader', shaders.VSliceShaders.RuntimeCustomBlendShader);

		// What scripts ask of these that they don't have is asked of the engine's own (see `HxcRuntime.standIns`)
		HxcRuntime.standIns.set('funkin.play.PlayState', function(stand:Dynamic):Dynamic return (stand != null) ? stand.game : null);
		var playStateNames:Map<String, Bool> = [for (name in funkin.play.PlayState.VSLICE_MEMBERS) name => true];
		for (name in Type.getInstanceFields(flixel.FlxSubState)) playStateNames.set(name, true);
		HxcRuntime.standInNames.set('funkin.play.PlayState', playStateNames);

		// the size of the game, which V-Slice's scripts change for a song (with `FlxG.resizeGame()` and the window's size after it)
		HxcRuntime.staticSetters.set('flixel.FlxG', [
			'width' => function(value:Dynamic):Void @:privateAccess FlxG.width = Std.int(value),
			'height' => function(value:Dynamic):Void @:privateAccess FlxG.height = Std.int(value)
		]);
		HxcRuntime.standIns.set('funkin.play.GameOverSubState', function(stand:Dynamic):Dynamic return substates.GameOverSubstate.instance);
		HxcRuntime.standIns.set('funkin.play.notes.NoteSprite', function(stand:Dynamic):Dynamic return (stand != null) ? stand.note : null);
		// (only what V-Slice's NoteSprite has, which is a sprite: what Psych's note has of its own doesn't exist for scripts, like there.
		// A mod's note kinds for notes of the player's side that make other characters sing return on `note.mustPress`, which is null on
		// V-Slice: Psych's note said true, and the characters never sang them)
		var noteSpriteNames:Map<String, Bool> = [for (name in ['desaturate', 'direction', 'filters', 'getCurrentAnimation', 'getDefaultAtlasSettings', 'getDefaultSymbol', 'getFirstElement', 'getFrameLabel', 'getFrameLabelList', 'getFramesWithKeyword', 'getParam', 'getSymbolElements', 'handledMiss', 'hasAnimation', 'hasBeenHit', 'hasMissed', 'holdNoteSprite', 'isAnimationDynamic', 'isAnimationFinished', 'isHoldNote', 'kind', 'length', 'listAnimations', 'loadBitmapData', 'loadPacker', 'loadSparrow', 'loadTexture', 'loadTextureAsync', 'loadTextureAtlas', 'loadTextureBase', 'lowPriority', 'makeSolidColor', 'mayHit', 'noteData', 'params', 'replaceSymbolGraphic', 'scaleElement', 'scoreable', 'setHue', 'setupNoteGraphic', 'strumTime', 'tooEarly', 'yOffset']) name => true];
		for (name in Type.getInstanceFields(flixel.FlxSprite)) noteSpriteNames.set(name, true);
		HxcRuntime.standInNames.set('funkin.play.notes.NoteSprite', noteSpriteNames);
		HxcRuntime.standInTypes.set('funkin.play.PlayState', states.PlayState);
		HxcRuntime.standInTypes.set('funkin.play.GameOverSubState', substates.GameOverSubstate);
		// (V-Slice's pause menu is the engine's: scripts check what a substate is with it, `event.targetState is PauseSubState`)
		HxcRuntime.standInTypes.set('funkin.play.PauseSubState', substates.PauseSubState);

		HxcRuntime.resolveMissing = function(object:Dynamic, name:String):Dynamic
		{
			// On V-Slice, Freeplay and Character Select are substates over the menus, and scripts find them at `FlxG.state.subState`.
			// Here they're states of their own: with nothing open over them, their `subState` is themselves
			if(name == 'subState' && (Std.isOfType(object, states.FreeplayStateVslice) || Std.isOfType(object, states.CharacterSelectState)))
				return object;

			// On V-Slice the values a shader takes are variables of the shader itself ("shader.thing.value"), here they're inside of its "data"
			if(Std.isOfType(object, openfl.display.Shader))
			{
				var data:Dynamic = cast(object, openfl.display.Shader).data;
				return (data != null) ? Reflect.field(data, name) : null;
			}

			// V-Slice's sounds have the shape of their audio, what its waveforms draw (`FlxG.sound.music.waveformData`, the boomboxes of mods)
			if(name == 'waveformData' && Std.isOfType(object, flixel.sound.FlxSound)) return funkin.audio.waveform.WaveformDataParser.cachedWaveform(cast object);

			// (and the audio source that plays it, which visualizers read: `new SpectralAnalyzer(FlxG.sound.music._source, 7, 0.1)`)
			if(name == '_source' && Std.isOfType(object, flixel.sound.FlxSound))
			{
				var channel:openfl.media.SoundChannel = @:privateAccess cast(object, flixel.sound.FlxSound)._channel;
				return (channel != null) ? @:privateAccess channel.__audioSource : null;
			}

			// V-Slice's texture atlases tell about their frames and their end with signals, like flixel's animations: "sprite.anim.onFrameChange.add(...)"
			if(Std.isOfType(object, flxanimate.animate.FlxAnim))
			{
				// (a character's is flixel's animations too: a stage script that moves someone along with their legs reads `dad.anim.curAnim`)
				var owner:objects.Character = HxcRuntime.getExtra(object, ATLAS_OWNER);
				if(owner != null) return Reflect.getProperty(new funkin.play.character.AtlasCharacterAnimation(owner), name);

				var parent:FlxSprite = null;
				@:privateAccess parent = cast(object, flxanimate.animate.FlxAnim)._parent;

				var atlas:objects.AtlasSprite = Std.downcast(parent, objects.AtlasSprite);
				if(atlas == null) return null;
				return switch(name)
				{
					case 'onFrameChange': atlas.player.onFrameChange;
					case 'onFinish', 'onComplete': atlas.player.onFinish;
					case 'onFrameLabel': atlas.player.onFrameLabel;
					default: null;
				}
			}
			return null;
		};

		// the menus V-Slice mods ask about are the engine's own
		// Classes V-Slice moved or merged into others: it still answers by their old names, for the mods made before that
		HxcRuntime.customImports.set('funkin.play.character.CharacterDataParser', funkin.data.character.CharacterDataParser);
		// (script files compare the place of a character with the names the engine's characters keep, see `CharacterTypeName`)
		HxcRuntime.customImports.set('funkin.play.character.CharacterType', funkin.play.character.BaseCharacter.CharacterTypeName);
		HxcRuntime.customImports.set('funkin.play.character.BaseCharacter.CharacterType', funkin.play.character.BaseCharacter.CharacterTypeName);
		HxcRuntime.customImports.set('funkin.play.character.CharacterData.CharacterDataParser', funkin.data.character.CharacterDataParser);
		HxcRuntime.customImports.set('funkin.data.character.CharacterData.CharacterDataParser', funkin.data.character.CharacterDataParser);
		HxcRuntime.customImports.set('funkin.graphics.adobeanimate.FlxAtlasSprite', funkin.graphics.FunkinSprite);
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedFlxAtlasSprite', funkin.modding.base.ScriptedClasses.ScriptedFunkinSprite);
		HxcRuntime.customImports.set('funkin.modding.base.ScriptedFunkinSprite', funkin.modding.base.ScriptedClasses.ScriptedFunkinSprite);
		// what V-Slice has under other names, that's the engine's own here
		HxcRuntime.customImports.set('flixel.group.FlxGroup', flixel.group.FlxGroup.FlxTypedGroup);
		HxcRuntime.customImports.set('flixel.tweens.FlxTweenType', hxc.ScriptStandIns.ScriptTweenType);
		HxcRuntime.customImports.set('flixel.tweens.FlxTween.FlxTweenType', hxc.ScriptStandIns.ScriptTweenType);
		HxcRuntime.customImports.set('funkin.ui.debug.charting.ChartEditorState', states.editors.ChartingState);
		HxcRuntime.customImports.set('funkin.play.cutscene.dialogue.Speaker', cutscenes.VSliceConversation.VSliceSpeaker);
		HxcRuntime.customImports.set('funkin.play.cutscene.dialogue.ScriptedSpeaker', cutscenes.VSliceConversation.VSliceSpeaker);
		HxcRuntime.customImports.set('funkin.play.notes.NoteHoldCover', objects.HoldCover);
		HxcRuntime.customImports.set('funkin.play.notes.NoteSplash', objects.NoteSplash);
		HxcRuntime.customImports.set('funkin.play.notes.StrumlineNote', objects.StrumNote);
		// (made the way V-Slice makes one, `new StrumlineNote(noteStyle, isPlayer, direction)`, it's a receptor of that note style)
		// `new PlayState(params)`: V-Slice's song screen, made by scripts that open it themselves (VS Fliqpy's loading screen switches
		// to it). The engine's facade isn't a screen: it's the engine's PlayState that's made, with the song the params ask for set up
		#if funkin.vis
		HxcRuntime.constructors.set('funkin.vis.dsp.SpectralAnalyzer', function(args:Array<Dynamic>):Dynamic
		{
			// (one that doesn't read past the end of the song, nor needs all of it as raw audio)
			return (args[0] != null) ? Type.createInstance(funkin.audio.visualize.ScriptAnalyzer, args) : null;
		});
		#end
		HxcRuntime.constructors.set('funkin.play.PlayState', function(args:Array<Dynamic>):Dynamic
		{
			var params:Dynamic = (args != null && args.length > 0) ? args[0] : null;
			if(params == null || !Reflect.hasField(params, 'targetSong')) return null;
			if(!states.LoadingState.songFromParams(params)) return null;
			return new states.PlayState();
		});
		// (V-Slice 0.8's took `cancelable` third, 0.9's `typing` then `cancelable`: three of them from a mod made for 0.8 are the old way)
		HxcRuntime.constructors.set('funkin.modding.events.DialogueScriptEvent', function(args:Array<Dynamic>):Dynamic
		{
			if(args.length != 3 || !madeBefore09(HxcRuntime.constructingMod)) return null;
			return new funkin.modding.events.ScriptEvent.DialogueScriptEvent(args[0], args[1], false, args[2]);
		});
		HxcRuntime.constructors.set('objects.StrumNote', function(args:Array<Dynamic>):Dynamic
		{
			if(args.length < 3 || !Std.isOfType(args[0], funkin.play.notes.notestyle.NoteStyle)) return null;
			return new funkin.play.notes.StrumlineNote(args[0], args[1] == true, Std.int(args[2]));
		});
		// (scripts put flixel's back to center the game again after changing the window, "FlxG.scaleMode = new RatioScaleMode()":
		// the game's own one is that too, and it doesn't put the game's size back on its own, what other mods count on)
		HxcRuntime.constructors.set('flixel.system.scaleModes.RatioScaleMode', function(args:Array<Dynamic>):Dynamic
		{
			if(args.length > 0 && args[0] == true) return null;
			return new backend.GameScaleMode();
		});
		// (and V-Slice's, which fills a phone's screen or, made with false, is that one: "FlxG.scaleMode = new FullScreenScaleMode(false)"
		// when the state changes. Here it isn't a scale mode (the game's own handles wide screens, see GameScaleMode), so flixel had
		// nothing to measure the window with and the game stopped)
		HxcRuntime.constructors.set('funkin.ui.FullScreenScaleMode', function(args:Array<Dynamic>):Dynamic
			return new backend.GameScaleMode());
		HxcRuntime.customImports.set('funkin.play.notes.SustainTrail', funkin.play.notes.SustainTrail);
		// (V-Slice's typedefs of a class)
		HxcRuntime.customImports.set('funkin.group.FunkinSpriteGroup', funkin.group.FunkinGroup);
		HxcRuntime.customImports.set('funkin.group.FunkinGroup.FunkinSpriteGroup', funkin.group.FunkinGroup);
		HxcRuntime.customImports.set('funkin.play.stage.StagePropGroup', 'flixel.group.FlxTypedSpriteGroup');
		HxcRuntime.customImports.set('funkin.play.stage.StageProp.StagePropGroup', 'flixel.group.FlxTypedSpriteGroup');
		HxcRuntime.customImports.set('funkin.graphics.FunkinAnimationController', flixel.animation.FlxAnimationController);

		var tweenReplacements:Map<String, Dynamic> = [];
		tweenReplacements.set('flixel.tweens.FlxTween', safeTween);
		HxcRuntime.staticReplacements.set('tween', tweenReplacements);
		HxcRuntime.staticReplacements.set('fromAngelCode', [
			'flixel.graphics.frames.FlxBitmapFont' => scriptBitmapFont
		]);

		HxcRuntime.staticReplacements.set('fromFile', [
		'openfl.media.Sound' => function(
			_:Dynamic, path:String
		):openfl.media.Sound
		{
			var start:Float = haxe.Timer.stamp();

			var sound:openfl.media.Sound =
				backend.SoundLoader.decodeMusicFile(path);

			var time:Int = Std.int(
				(haxe.Timer.stamp() - start) * 1000
			);

			return sound;
		}
	]);

		// (scripts check what their objects are with these too, and the classes they made are only known to the runtime)
		var typeCheck:Dynamic = function(std:Dynamic, value:Dynamic, type:Dynamic):Bool return HxcRuntime.isOfType(value, type);
		HxcRuntime.staticReplacements.set('isOfType', ['Std' => typeCheck]);
		HxcRuntime.staticReplacements.set('is', ['Std' => typeCheck]);

		// `Reflect` on what scripts have, the way they read and write it themselves: a script object's variables are kept by the runtime
		// (Reflect alone saw none of them), and a field an object of the engine doesn't have is kept for it like `object.thing = x` does
		// (a mod sets "isPlayer" on the receptors, which V-Slice's have and the engine's don't, and calling Reflect for it failed)
		HxcRuntime.staticReplacements.set('field', ['Reflect' => function(_:Dynamic, object:Dynamic, name:String):Dynamic return HxcRuntime.getValue(object, name)]);
		HxcRuntime.staticReplacements.set('getProperty', ['Reflect' => function(_:Dynamic, object:Dynamic, name:String):Dynamic return HxcRuntime.getValue(object, name)]);
		var scriptSet:Dynamic = function(_:Dynamic, object:Dynamic, name:String, value:Dynamic):Void
		{
			if(object == null || name == null) return;
			var instance:HxcInstance = HxcRuntime.getInstance(object);
			if(instance != null) instance.setField(name, value);
			else if(Type.getClass(object) == null || HxcRuntime.hasNativeField(object, name)) Reflect.setProperty(object, name, value);
			else HxcRuntime.setExtra(object, name, value);
		};
		HxcRuntime.staticReplacements.set('setField', ['Reflect' => scriptSet]);
		HxcRuntime.staticReplacements.set('setProperty', ['Reflect' => scriptSet]);
		HxcRuntime.staticReplacements.set('hasField', ['Reflect' => function(_:Dynamic, object:Dynamic, name:String):Bool
		{
			if(object == null || name == null) return false;
			var instance:HxcInstance = HxcRuntime.getInstance(object);
			if(instance != null && instance.hasMember(name)) return true;
			return Reflect.hasField(object, name) || HxcRuntime.getExtra(object, name) != null;
		}]);
		HxcRuntime.customImports.set('polymod.hscript.HScriptedClass', hxc.ScriptStandIns.HScriptedClass);
		HxcRuntime.customImports.set('funkin.data.song.SongTimeChange', funkin.data.song.SongData.SongTimeChange);
		HxcRuntime.customImports.set('StringTools', hxc.ScriptStandIns.ScriptStringTools);
		HxcRuntime.customImports.set('funkin.graphics.video.FlxVideo', funkin.graphics.video.FlxVideo);
		HxcRuntime.globals.set('HScriptedClass', hxc.ScriptStandIns.HScriptedClass);

		// (where newer V-Slice keeps `Paths`: the same class)
		HxcRuntime.customImports.set('funkin.util.assets.Paths', funkin.Paths);
		HxcRuntime.customImports.set('funkin.ui.mainmenu.MainMenuState', states.MainMenuState);
		HxcRuntime.customImports.set('funkin.ui.title.TitleState', states.TitleState);
		HxcRuntime.customImports.set('funkin.ui.story.StoryMenuState', states.StoryMenuState);
		HxcRuntime.customImports.set('funkin.ui.transition.LoadingState', states.LoadingState);
		HxcRuntime.customImports.set('funkin.ui.MusicBeatState', backend.MusicBeatState);
		HxcRuntime.customImports.set('funkin.ui.MusicBeatSubState', backend.MusicBeatSubstate);

		// (a prop of a stage that dances by itself: the same class here)
		HxcRuntime.customImports.set('funkin.play.stage.Bopper', funkin.play.stage.StageProp);
		HxcRuntime.customImports.set('funkin.play.stage.ScriptedBopper', funkin.play.stage.StageProp);
		HxcRuntime.customImports.set('funkin.play.stage.ScriptedStageProp', funkin.play.stage.StageProp);
		HxcRuntime.customImports.set('funkin.play.components.HealthIcon', objects.HealthIcon);
		HxcRuntime.customImports.set('funkin.ui.credits.CreditsState', states.CreditsState);
		HxcRuntime.customImports.set('funkin.ui.modmenu.ModMenuState', states.ModsMenuState); //(0.9)
		HxcRuntime.customImports.set('funkin.ui.freeplay.FreeplayState', states.FreeplayStateVslice);

		// and so are the parts of the Freeplay menu their scripts extend
		HxcRuntime.customImports.set('funkin.ui.freeplay.backcards.BackingCard', objects.freeplay.FreeplayBackingCard);
		HxcRuntime.customImports.set('funkin.ui.freeplay.backcards.ScriptedBackingCard', objects.freeplay.FreeplayBackingCard);
		HxcRuntime.customImports.set('funkin.ui.freeplay.BGScrollingText', objects.freeplay.FreeplayBackingCard.BGScrollingText);
		HxcRuntime.customImports.set('funkin.ui.freeplay.dj.FreeplayDJState', objects.freeplay.FreeplayDJ.FreeplayDJStates);
		for (name in ['BaseFreeplayDJ', 'AnimateAtlasFreeplayDJ', 'SparrowFreeplayDJ', 'MultiSparrowFreeplayDJ', 'PackerFreeplayDJ'])
		{
			HxcRuntime.customImports.set('funkin.ui.freeplay.dj.$name', objects.freeplay.FreeplayDJ);
			HxcRuntime.customImports.set('funkin.ui.freeplay.dj.Scripted$name', objects.freeplay.FreeplayDJ);
		}

		// V-Slice gives its own `Assets` to the scripts that import the libraries' ones, which don't know about the files of the mods
		for (path in ['openfl.utils.Assets', 'openfl.Assets', 'lime.utils.Assets'])
			HxcRuntime.customImports.set(path, funkin.Assets);

		// Things newer versions of the libraries have
		var timerExtras:Map<String, Dynamic> = [];
		timerExtras.set('wait', function(time:Float, callback:Dynamic):FlxTimer
		{
			return new FlxTimer().start(time, function(_) callback());
		});
		timerExtras.set('loop', function(time:Float, callback:Dynamic, loops:Int):FlxTimer
		{
			return new FlxTimer().start(time, function(timer:FlxTimer) callback(timer.elapsedLoops), loops);
		});
		HxcRuntime.staticExtras.set('flixel.util.FlxTimer', timerExtras);

		// (what V-Slice gives scripts that import its Discord and Newgrounds clients)
		// (V-Slice's names of these from before they were moved)
		HxcRuntime.customImports.set('funkin.data.dialogue.dialoguebox.DialogueBoxRegistry', funkin.data.dialogue.DialogueBoxRegistry);
		HxcRuntime.customImports.set('funkin.data.dialogue.speaker.SpeakerRegistry', funkin.data.dialogue.SpeakerRegistry);
		HxcRuntime.customImports.set('funkin.data.dialogue.conversation.ConversationRegistry', funkin.data.dialogue.ConversationRegistry);
		HxcRuntime.customImports.set('funkin.api.discord.DiscordClient', funkin.api.discord.DiscordClient.DiscordClientSandboxed);
		HxcRuntime.customImports.set('funkin.api.newgrounds.Medals', funkin.api.newgrounds.Medals.MedalsSandboxed);
		HxcRuntime.customImports.set('funkin.api.newgrounds.Leaderboards', funkin.api.newgrounds.Leaderboards.LeaderboardsSandboxed);
		HxcRuntime.customImports.set('funkin.api.newgrounds.NewgroundsClient', funkin.api.newgrounds.NewgroundsClient.NewgroundsClientSandboxed);

		// V-Slice's Freeplay is made with `FreeplayState.build(params, stickers)` (the screen that goes after a sticker transition)
		var freeplayExtras:Map<String, Dynamic> = [];
		freeplayExtras.set('build', Reflect.makeVarArgs(function(_:Array<Dynamic>):Dynamic return new states.FreeplayStateVslice()));
		HxcRuntime.staticExtras.set('states.FreeplayStateVslice', freeplayExtras);

		// (newer versions of flixel: if an object has tweens going on, the ones of those fields if it's given some)
		var tweenManagerExtras:Map<String, Dynamic> = [];
		tweenManagerExtras.set('containsTweensOf', Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			// (manager, object and the fields, which can be left out)
			var manager:flixel.tweens.FlxTween.FlxTweenManager = args[0];
			var found:Bool = false;
			if(manager != null) @:privateAccess manager.forEachTweensOf(args[1], (args.length > 2) ? args[2] : null, function(_) found = true);
			return found;
		}));
		HxcRuntime.memberExtras.set('flixel.tweens.FlxTweenManager', tweenManagerExtras);

		var flickerExtras:Map<String, Dynamic> = [];
		flickerExtras.set('pause', function(flicker:flixel.effects.FlxFlicker):Void
		{
			if(flicker.timer != null) flicker.timer.active = false;
		});
		flickerExtras.set('resume', function(flicker:flixel.effects.FlxFlicker):Void
		{
			if(flicker.timer != null) flicker.timer.active = true;
		});
		HxcRuntime.memberExtras.set('flixel.effects.FlxFlicker', flickerExtras);

		// what V-Slice's flixel has on its cameras and this one's doesn't: stopping one of their effects, not all of them (`stopFX()`)
		var cameraExtras:Map<String, Dynamic> = [];
		cameraExtras.set('stopFade', function(camera:FlxCamera):Void
		{
			@:privateAccess
			{
				camera._fxFadeAlpha = 0;
				camera._fxFadeDuration = 0;
				camera._fxFadeComplete = null;
			}
		});
		cameraExtras.set('stopFlash', function(camera:FlxCamera):Void
		{
			@:privateAccess
			{
				camera._fxFlashAlpha = 0;
				camera._fxFlashComplete = null;
			}
		});
		cameraExtras.set('stopShake', function(camera:FlxCamera):Void
		{
			@:privateAccess
			{
				camera._fxShakeDuration = 0;
				camera._fxShakeComplete = null;
				camera.updateFlashSpritePosition();
			}
		});
		HxcRuntime.memberExtras.set('flixel.FlxCamera', cameraExtras);

		// V-Slice's flixel-addons calls a shader's images "BitmapData" (`setBitmapData()`), this one "Sampler2D" (Vs Impostor's heat wave)
		var shaderExtras:Map<String, Dynamic> = [];
		shaderExtras.set('setBitmapData', function(shader:flixel.addons.display.FlxRuntimeShader, name:String, value:openfl.display.BitmapData):Void
			shader.setSampler2D(name, value));
		shaderExtras.set('getBitmapData', function(shader:flixel.addons.display.FlxRuntimeShader, name:String):openfl.display.BitmapData
			return shader.getSampler2D(name));
		HxcRuntime.memberExtras.set('flixel.addons.display.FlxRuntimeShader', shaderExtras);

		// On V-Slice every sprite of the game is a FunkinSprite: scripts ask any of them (an icon, the stage's) about its animation like that
		var spriteExtras:Map<String, Dynamic> = [];
		spriteExtras.set('hasAnimation', function(sprite:FlxSprite, name:String):Bool return sprite.animation != null && sprite.animation.exists(name));
		spriteExtras.set('getCurrentAnimation', function(sprite:FlxSprite):String return (sprite.animation != null && sprite.animation.curAnim != null) ? sprite.animation.curAnim.name : '');
		spriteExtras.set('isAnimationFinished', function(sprite:FlxSprite):Bool return sprite.animation == null || sprite.animation.curAnim == null || sprite.animation.curAnim.finished);
		spriteExtras.set('playAnimation', Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			var sprite:FlxSprite = args[0];
			var name:String = (args.length > 1 && args[1] != null) ? Std.string(args[1]) : null;
			if(sprite == null || name == null || sprite.animation == null || !sprite.animation.exists(name)) return null;
			sprite.animation.play(name, args.length > 2 && args[2] == true, args.length > 4 && args[4] == true);
			return null;
		}));
		spriteExtras.set('loadTexture', function(sprite:FlxSprite, key:String):FlxSprite return sprite.loadGraphic(Paths.image(key)));
		spriteExtras.set('loadSparrow', function(sprite:FlxSprite, key:String):FlxSprite
		{
			sprite.frames = Paths.getSparrowAtlas(key);
			return sprite;
		});
		spriteExtras.set('loadPacker', function(sprite:FlxSprite, key:String):FlxSprite
		{
			sprite.frames = Paths.getPackerAtlas(key);
			return sprite;
		});
		spriteExtras.set('makeSolidColor', Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			var sprite:FlxSprite = args[0];
			var color:FlxColor = (args.length > 3 && args[3] != null) ? args[3] : FlxColor.WHITE;
			// (as `FunkinSprite.makeSolidColor()`: V-Slice's 2x2 graphic at half the scale)
			sprite.frames = funkin.graphics.FunkinSprite.solidColorGraphic(color).imageFrame;
			sprite.scale.set(args[1] / 2.0, args[2] / 2.0);
			sprite.updateHitbox();
			return sprite;
		}));
		spriteExtras.set('listAnimations', function(sprite:FlxSprite):Array<String> return (sprite.animation != null) ? sprite.animation.getNameList() : []);
		HxcRuntime.memberExtras.set('flixel.FlxSprite', spriteExtras);


		// The props of V-Slice stages that are sprite sheets are Psych's sprites here, with V-Slice's names for their animations
		var propExtras:Map<String, Dynamic> = [];
		// (called with as many arguments as the script gives: name, restart, ignoreOther, reversed)
		propExtras.set('playAnimation', Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			var prop:psychlua.ModchartSprite = args[0];
			var name:String = (args.length > 1 && args[1] != null) ? Std.string(args[1]) : null;
			var restart:Bool = args.length > 2 && args[2] == true;
			var reversed:Bool = args.length > 4 && args[4] == true;
			if(prop == null || name == null) return null;

			// (like V-Slice's `Bopper`: "idle-alt" plays "idle" when there's no "idle-alt")
			var found:String = name;
			while(found != null && !prop.animation.exists(found))
			{
				var dash:Int = found.lastIndexOf('-');
				found = (dash > 0) ? found.substr(0, dash) : null;
			}
			if(found != null) prop.playAnim(found, restart, reversed);
			return null;
		}));
		propExtras.set('loadTexture', function(prop:psychlua.ModchartSprite, key:String):Dynamic
		{
			// (V-Slice's `FunkinSprite.loadTexture()`: a picture of "images", the frames it had are gone)
			var graphic = funkin.Paths.image(key);
			if(graphic != null) prop.loadGraphic(graphic);
			return prop;
		});
		propExtras.set('hasAnimation', function(prop:psychlua.ModchartSprite, name:String):Bool return prop.animation.exists(name));
		propExtras.set('getCurrentAnimation', function(prop:psychlua.ModchartSprite):String return (prop.animation.curAnim != null) ? prop.animation.curAnim.name : '');
		propExtras.set('isAnimationFinished', function(prop:psychlua.ModchartSprite):Bool return prop.animation.curAnim == null || prop.animation.curAnim.finished);
		HxcRuntime.memberExtras.set('psychlua.ModchartSprite', propExtras);

		// A sound the game keeps track of can't be destroyed just like that, see FunkinSound.dispose()
		// A sprite that loaded a texture atlas has its animations played by the atlas (see funkin.graphics.FunkinSprite.loadTextureAtlas()),
		// that's what its `animation` is to scripts. The same goes for the ones made with `FunkinSprite.createTextureAtlas()`
		var atlasAnimation:Map<String, Dynamic> = [];
		atlasAnimation.set('funkin.graphics.FunkinSprite', function(sprite:funkin.graphics.FunkinSprite):Dynamic
			return (sprite.atlas != null) ? sprite.atlas.player : null);
		atlasAnimation.set('objects.AtlasSprite', function(sprite:objects.AtlasSprite):Dynamic return sprite.player);
		// (a character's: see funkin.play.character.AtlasCharacterAnimation)
		atlasAnimation.set('objects.Character', function(char:objects.Character):Dynamic
			return (char.isAnimateAtlas && char.atlas != null) ? new funkin.play.character.AtlasCharacterAnimation(char) : null);
		HxcRuntime.memberGetters.set('animation', atlasAnimation);
		// The search can still be closing when the new list sends its difficulty event.
		// To V-Slice scripts, Freeplay remains the menu's substate during those callbacks.
		HxcRuntime.memberGetters.set('subState', [
			'states.FreeplayStateVslice' => function(menu:states.FreeplayStateVslice):Dynamic
				return menu.scriptSubState()
		]);
		// The album Freeplay shows, V-Slice's `Album` with what the engine found of it
		HxcRuntime.memberGetters.set('albumData', [
			'objects.freeplay.FreeplayAlbumRoll' => function(roll:objects.freeplay.FreeplayAlbumRoll):Dynamic return roll.scriptAlbum()
		]);
		// and its `anim`, which is the same thing on V-Slice (flixel-animate's sprites): a title screen's "Press Enter", made with
		// `FunkinSprite.createTextureAtlas()`, gets its animations with `anim.addByFrameLabel()`. It was the library's own (flxanimate's)
		var atlasAnim:Map<String, Dynamic> = [];
		atlasAnim.set('objects.AtlasSprite', function(sprite:objects.AtlasSprite):Dynamic return sprite.player);
		HxcRuntime.memberGetters.set('anim', atlasAnim);
		// (V-Slice 0.8's characters are flixel-animate sprites: `anim` is how they animate, and `anim.hasAnimateAtlas` says if they're a
		// texture atlas. Stage scripts check it before changing a character's symbols, see funkin.play.character.BaseCharacter)
		atlasAnim.set('objects.Character', function(character:objects.Character):Dynamic
		{
			if(!character.isAnimateAtlas || character.atlas == null) return character.animation;
			// (what the library's own doesn't have, like `anim.curAnim`, is asked to the character's: see `resolveMissing` below)
			var anim:Dynamic = character.atlas.anim;
			if(HxcRuntime.getExtra(anim, ATLAS_OWNER) != character) HxcRuntime.setExtra(anim, ATLAS_OWNER, character);
			return anim;
		});
		var hasAtlas:Map<String, Dynamic> = [];
		hasAtlas.set('flxanimate.animate.FlxAnim', function(anim:Dynamic):Dynamic return true);
		hasAtlas.set('objects.AtlasPlayer', function(anim:Dynamic):Dynamic return true);
		hasAtlas.set('flixel.animation.FlxAnimationController', function(anim:Dynamic):Dynamic return false);
		HxcRuntime.memberGetters.set('hasAnimateAtlas', hasAtlas);

		// A receptor's `direction` is its column on V-Slice (0 to 3), Psych's is the angle its notes come from (90): YOURSELF spreads its
		// opponent's receptors by it (`strum.x += strum.direction * 115`), which threw them 10000 pixels away
		var strumDirection:Map<String, Dynamic> = [];
		strumDirection.set('objects.StrumNote', function(strum:objects.StrumNote):Dynamic return strum.noteDirection);
		HxcRuntime.memberGetters.set('direction', strumDirection);

		// V-Slice's flixel (The Funkin' Crew's) has how far the mouse wheel turned this frame as a point (`FlxG.mouse.deltaWheel.y`): scripts
		// scroll their lists with it. This one has it as a number, `wheel` (up is more than 0 in both)
		var mouseWheel:Map<String, Dynamic> = [];
		mouseWheel.set('flixel.input.mouse.FlxMouse', function(mouse:flixel.input.mouse.FlxMouse):Dynamic return {x: 0.0, y: (mouse != null) ? mouse.wheel : 0});
		HxcRuntime.memberGetters.set('deltaWheel', mouseWheel);

		// V-Slice's characters have their data (`_data`): scripts look at its "renderType" to know if one is a texture atlas, and use
		// its animations to make sprites of their own (QT Rewired's KB, his eyes). What the character's file has, with what a Psych
		// character's has instead when there's no such file
		var characterData:Map<String, Dynamic> = [];
		characterData.set('objects.Character', function(char:objects.Character):Dynamic
		{
			var data:Dynamic = characterDataCache.get(char);
			if(data != null && data.id == char.curCharacter) return data;

			data = funkin.data.character.CharacterDataParser.parseCharacterData(char.curCharacter);
			if(data == null || !Reflect.isObject(data)) data = {};
			var made:Dynamic = {id: char.curCharacter, name: char.curCharacter, renderType: char.isAnimateAtlas ? 'animateatlas' : (char.isVSlice ? 'multisparrow' : 'sparrow'),
				healthColorArray: char.healthColorArray, healthIcon: {id: char.healthIcon}, scale: char.jsonScale, flipX: char.originalFlipX,
				singTime: char.singDuration, danceEvery: char.danceEveryNumBeats, animations: []};
			for (field in Reflect.fields(made))
				if(field == 'id' || Reflect.field(data, field) == null) Reflect.setField(data, field, Reflect.field(made, field));

			characterDataCache.set(char, data);
			return data;
		});
		HxcRuntime.memberGetters.set('_data', characterData);

		// V-Slice's `animOffsets` are the offsets of the animation being played ([x, y]), which it draws the character moved by,
		// on top of its `offset`: "(animOffsets - globalOffsets) * scale". Here that's part of the sprite's own `offset` (Psych's way):
		// scripts get each of them like there, whoever's they are (a character's own script already did, see BaseCharacter.offset).
		// A stage that puts `offset` back to 0 on every frame took the animations' offsets away: each pose was in another place
		// (A Psych character's stay together, and it has nothing on top)
		var characterAnimOffsets:Map<String, Dynamic> = [];
		characterAnimOffsets.set('objects.Character', function(char:objects.Character):Dynamic
		{
			if(char.isVSlice) return char.playingOffsets();
			var global:Array<Float> = char.globalOffsets;
			return (global != null && global.length >= 2) ? [global[0], global[1]] : [0.0, 0.0];
		});
		HxcRuntime.memberGetters.set('animOffsets', characterAnimOffsets);
		HxcRuntime.memberGetters.set('offset', ['objects.Character' => function(char:objects.Character):Dynamic
			return char.isVSlice ? char.vsliceOffset : char.offset]);

		// `sprite.stamp(character)` with a texture atlas character: what it shows right now, like on V-Slice (Vs Impostor's trails of
		// double notes). The sprite is made the size of it
		var stampAtlas:Map<String, Dynamic> = [];
		stampAtlas.set('flixel.FlxSprite', Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			var target:FlxSprite = args[0];
			var brush:Dynamic = args[1];
			var x:Int = (args[2] != null) ? Std.int(args[2]) : 0;
			var y:Int = (args[3] != null) ? Std.int(args[3]) : 0;
			var char:objects.Character = Std.downcast(brush, objects.Character);
			#if flxanimate
			if(char != null && char.isAnimateAtlas && char.atlas != null)
			{
				var began:Float = FrameProfile.enabled ? haxe.Timer.stamp() : 0;
				char.atlas.renderCurrent(function(wide:Int, tall:Int):openfl.display.BitmapData
				{
					var graphic:flixel.graphics.FlxGraphic = stampGraphic(target, wide + x, tall + y);
					target.frames = graphic.imageFrame;
					return graphic.bitmap;
				});
				if(FrameProfile.enabled) FrameProfile.since('        stamp of an atlas', began);
				return target;
			}
			#end
			if(brush == null || !Std.isOfType(brush, FlxSprite)) return target;
			target.stamp(brush, x, y);
			return target;
		}));
		HxcRuntime.memberReplacements.set('stamp', stampAtlas);
		// `FlxG.sound.load(Paths.sound('thing'))` of a sound that isn't there: on V-Slice it's a sound with nothing in it, here it was null
		// and a menu stopped at its `play()`
		HxcRuntime.memberReplacements.set('load', ['flixel.system.frontEnds.SoundFrontEnd' => Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			var sounds = args.shift();
			var loaded:Dynamic = Reflect.callMethod(sounds, Reflect.field(sounds, 'load'), args);
			return (loaded != null) ? loaded : new FlxSound();
		})]);
		HxcRuntime.memberReplacements.set('loadGraphic', ['flixel.FlxSprite' => Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			var sprite:FlxSprite = args[0];
			var empty:Bool = (sprite.graphic == null);
			sprite.loadGraphic(args[1], args[2] == true, (args[3] != null) ? args[3] : 0, (args[4] != null) ? args[4] : 0, args[5] == true, args[6]);
			if(empty && args[2] != true) funkin.graphics.FunkinSprite.fitMenuPicture(sprite);
			return sprite;
		})]);
		// Older interpreted mods request the raw string with an optional flag.
		HxcRuntime.memberReplacements.set('getHoldNoteAssetPath', ['funkin.play.notes.notestyle.NoteStyle' =>
			Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
				return cast(args[0], funkin.play.notes.notestyle.NoteStyle).legacyHoldNoteAssetPath(args[1] == true))]);

		// A texture atlas sprite's `animation.play()` plays only what it has as an animation, like V-Slice's (see AtlasPlayer.playByScript())
		var atlasPlay:Map<String, Dynamic> = [];
		atlasPlay.set('objects.AtlasPlayer', Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			var player:objects.AtlasSprite.AtlasPlayer = args[0];
			player.playByScript(args[1], args[2] == true, args[3] == true, (args[4] != null) ? Std.int(args[4]) : 0);
			return null;
		}));
		#if hxvlc
		// V-Slice played its videos with hxCodec before 0.5: mods of then import `hxcodec.flixel.FlxVideoSprite` (it's hxvlc's here), and
		// start them with `play(path, loop)` where hxvlc has `load(path)` and `play()` (Twinsomnia's cutscenes). 0 when it plays, like hxCodec's
		atlasPlay.set('hxvlc.flixel.FlxVideoSprite', Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			var video:hxvlc.flixel.FlxVideoSprite = args[0];
			if(args.length < 2 || args[1] == null) return video.play();
			if(!video.load(Std.string(args[1]), (args[2] == true) ? ['input-repeat=65535'] : null)) return -1;
			return video.play() ? 0 : -1;
		}));
		HxcRuntime.customImports.set('hxcodec.flixel.FlxVideoSprite', hxvlc.flixel.FlxVideoSprite);
		HxcRuntime.customImports.set('hxcodec.flixel.FlxVideo', objects.LegacyVideo); //(the one over the whole game)
		// (hxCodec's "the picture is ready" is hxvlc's onVideoFormatSetup)
		var textureSetup:Map<String, Dynamic> = [];
		textureSetup.set('hxvlc.openfl.Video', function(video:hxvlc.openfl.Video):Dynamic return video.onVideoFormatSetup);
		HxcRuntime.memberGetters.set('onTextureSetup', textureSetup);
		#end
		HxcRuntime.memberReplacements.set('play', atlasPlay);

		// V-Slice's texture atlas library can draw a sprite inside of an atlas' frames, the one used here can't
		HxcRuntime.customImports.set('animate.internal.elements.FlxSpriteElement', funkin.graphics.SpriteElement);
		#if flxanimate
		// (its sprite class, which scripts check things against: `Std.isOfType(sprite, FlxAnimate)` is true for the texture atlases here)
		HxcRuntime.customImports.set('animate.FlxAnimate', flxanimate.FlxAnimate);
		HxcRuntime.customImports.set('animate.internal.Timeline', ScriptTimeline);
		HxcRuntime.customImports.set('animate.internal.Layer', funkin.graphics.ScriptTimeline.ScriptLayer);
		HxcRuntime.customImports.set('animate.internal.Frame', funkin.graphics.ScriptTimeline.ScriptFrame);
		HxcRuntime.customImports.set('animate.internal.RenderTexture', funkin.graphics.ScriptTimeline.ScriptRenderTexture);
		HxcRuntime.customImports.set('animate.internal.elements.AtlasInstance', funkin.graphics.ScriptTimeline.ScriptAtlasInstance);
		HxcRuntime.customImports.set('animate.internal.SymbolItem', ScriptSymbol);
		HxcRuntime.standIns.set('funkin.graphics.ScriptSymbol', function(item:ScriptSymbol):Dynamic return item.source);
		#end

		#if flxanimate
		// and scripts go through the atlas' symbols with that library's names (QT Rewired's collab characters swap a placeholder
		// symbol's contents for a sprite of their own): `library.getSymbol()`, `timeline.getLayer()`, `layer.forEachFrame()`,
		// `frame.elements`, `frame.forEachElement()`
		var atlasLibrary:Map<String, Dynamic> = [];
		atlasLibrary.set('objects.Character', function(char:objects.Character):Dynamic
			return char.isAnimateAtlas ? new AtlasLibrary([for (atlas in char.getAtlases()) (atlas:Dynamic)]) : null);
		atlasLibrary.set('objects.AtlasSprite', function(sprite:objects.AtlasSprite):Dynamic
			return (sprite.anim != null) ? new AtlasLibrary([(sprite:Dynamic)]) : null);
		atlasLibrary.set('funkin.graphics.FunkinSprite', function(sprite:funkin.graphics.FunkinSprite):Dynamic
			return (sprite.atlas != null) ? new AtlasLibrary([(sprite.atlas:Dynamic)]) : null);
		HxcRuntime.memberGetters.set('library', atlasLibrary);

		var keyFrameElements:Map<String, Dynamic> = [];
		keyFrameElements.set('flxanimate.animate.FlxKeyFrame', function(frame:flxanimate.animate.FlxKeyFrame):Dynamic
			return @:privateAccess frame._elements);
		HxcRuntime.memberGetters.set('elements', keyFrameElements);

		var layerFrames:Map<String, Dynamic> = [];
		layerFrames.set('flxanimate.animate.FlxLayer', function(layer:flxanimate.animate.FlxLayer):Dynamic
			return @:privateAccess layer._keyframes);
		HxcRuntime.memberGetters.set('frames', layerFrames);

		var elementExtras:Map<String, Dynamic> = [];
		elementExtras.set('getBounds', Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
		{
			var atlas:flxanimate.PsychFlxAnimate = ScriptTimeline.atlasOf(args[0]);
			var rect:flixel.math.FlxRect = (args[2] != null) ? args[2] : flixel.math.FlxRect.get();
			return (atlas != null) ? atlas.getElementBounds(args[0], (args[1] != null) ? Std.int(args[1]) : 0, rect, args[3]) : rect.set();
		}));
		HxcRuntime.memberExtras.set('flxanimate.animate.FlxElement', elementExtras);

		// (what `Paths.getAnimateAtlas()` gives is the library too on V-Slice)
		var framesLibrary:Map<String, Dynamic> = [];
		framesLibrary.set('getSymbol', function(frames:Dynamic, name:String):Dynamic
		{
			var library:AtlasLibrary = AtlasLibrary.ofFrames(frames);
			return (library != null) ? library.getSymbol(name) : null;
		});
		framesLibrary.set('existsSymbol', function(frames:Dynamic, name:String):Bool
		{
			var library:AtlasLibrary = AtlasLibrary.ofFrames(frames);
			return library != null && library.existsSymbol(name);
		});
		HxcRuntime.memberExtras.set('flixel.graphics.frames.FlxFramesCollection', framesLibrary);

		var keyFrameExtras:Map<String, Dynamic> = [];
		keyFrameExtras.set('forEachElement', function(frame:flxanimate.animate.FlxKeyFrame, func:Dynamic):Void
		{
			@:privateAccess
			if(frame._elements != null && func != null)
				for (element in frame._elements.copy()) func(element);
		});
		HxcRuntime.memberExtras.set('flxanimate.animate.FlxKeyFrame', keyFrameExtras);

		var layerExtras:Map<String, Dynamic> = [];
		layerExtras.set('forEachFrame', function(layer:flxanimate.animate.FlxLayer, func:Dynamic):Void
		{
			@:privateAccess
			if(layer._keyframes != null && func != null)
				for (frame in layer._keyframes.copy()) func(frame);
		});
		HxcRuntime.memberExtras.set('flxanimate.animate.FlxLayer', layerExtras);

		var timelineExtras:Map<String, Dynamic> = [];
		timelineExtras.set('getLayer', function(timeline:flxanimate.animate.FlxTimeline, which:Dynamic):Dynamic
		{
			if(which == null) return null;
			if(Std.isOfType(which, Int))
			{
				var layers = timeline.getList();
				var index:Int = which;
				return (index >= 0 && index < layers.length) ? layers[index] : null;
			}
			return timeline.get(Std.string(which));
		});
		HxcRuntime.memberExtras.set('flxanimate.animate.FlxTimeline', timelineExtras);
		#end

		var soundDestroy:Map<String, Dynamic> = [];
		soundDestroy.set('flixel.sound.FlxSound', function(sound:FlxSound):Void funkin.audio.FunkinSound.dispose(sound));
		HxcRuntime.memberReplacements.set('destroy', soundDestroy);

		// The texture atlases scripts make (`FunkinSprite.createTextureAtlas()`) are played the way V-Slice's are:
		// "sprite.anim.play('label')" for a frame label of the main timeline, or with no name for the whole thing
		for (name in ['play', 'pause', 'resume'])
		{
			// (added to the ones already there for that name: `play` has the texture atlas sprites' own too)
			var atlasAnim:Map<String, Dynamic> = HxcRuntime.memberReplacements.exists(name) ? HxcRuntime.memberReplacements.get(name) : [];
			atlasAnim.set('flxanimate.animate.FlxAnim', Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic
			{
				var anim:flxanimate.animate.FlxAnim = args[0];
				var parent:FlxSprite = null;
				@:privateAccess parent = anim._parent;

				var atlas:objects.AtlasSprite = Std.downcast(parent, objects.AtlasSprite);
				switch(name)
				{
					case 'play':
						if(atlas != null) atlas.player.play((args[1] != null) ? args[1] : '', args[2] == true, args[3] == true, (args[4] != null) ? args[4] : 0);
						else anim.play(args[1], args[2], args[3], args[4]);
					case 'pause':
						if(atlas != null) atlas.player.pause();
						else anim.pause();
					default:
						if(atlas != null) atlas.player.resume();
						else anim.resume();
				}
				return null;
			}));
			HxcRuntime.memberReplacements.set(name, atlasAnim);
		}

		// `using StringTools;`: the library's own goes to Haxe's, where the inline functions (`contains()`...) can't be called
		var usingEntries = crowplexus.iris.Iris.registeredUsingEntries;
		for (entry in usingEntries.copy())
			if(entry.name == 'StringTools')
				usingEntries.remove(entry);
		usingEntries.unshift(new crowplexus.iris.utils.UsingEntry('StringTools', function(object:Dynamic, func:String, args:Array<Dynamic>):Dynamic
		{
			if(func == 'isEof') return null; //(not one of its "using" ones)
			if(Std.isOfType(object, Int) && func == 'hex') return StringTools.hex(object, args[0]);
			if(!Std.isOfType(object, String)) return null;

			var field:Dynamic = Reflect.field(hxc.ScriptStandIns.ScriptStringTools, func);
			return Reflect.isFunction(field) ? Reflect.callMethod(hxc.ScriptStandIns.ScriptStringTools, field, [object].concat(args)) : null;
		}));

		// `using funkin.util.AnsiUtil;`: colors for the texts scripts write to the console, which the engine's doesn't do
		var ansiPath:String = 'funkin.util.AnsiUtil';
		var registered:Bool = false;
		for (entry in crowplexus.iris.Iris.registeredUsingEntries)
			if(entry.name == ansiPath)
				registered = true;

		if(!registered)
		{
			crowplexus.iris.Iris.registerUsingGlobal(ansiPath, function(object:Dynamic, func:String, args:Array<Dynamic>):Dynamic
			{
				return (Std.isOfType(object, String) && funkin.util.AnsiUtil.NAMES.contains(func)) ? object : null;
			});
		}

		for (name => path in [
			'Module' => 'funkin.modding.module.Module',
			'ScriptedModule' => 'funkin.modding.module.ScriptedModule',
			'NoteKind' => 'funkin.play.notes.notekind.NoteKind',
			'ScriptedNoteKind' => 'funkin.play.notes.notekind.ScriptedNoteKind',
			'SongEvent' => 'funkin.play.event.SongEvent',
			'ScriptedSongEvent' => 'funkin.play.event.ScriptedSongEvent',
			'Song' => 'funkin.play.song.Song',
			'ScriptedSong' => 'funkin.play.song.ScriptedSong',
			'Stage' => 'funkin.play.stage.Stage',
			'ScriptedStage' => 'funkin.play.stage.ScriptedStage',
			'FunkinSprite' => 'funkin.graphics.FunkinSprite',
			'FlxSprite' => 'flixel.FlxSprite'
		]) HxcRuntime.defaultBases.set(name, path);

		for (cls in noImport)
		{
			var path:String = Type.getClassName(cls);
			HxcRuntime.fallbacks.set(path.substr(path.lastIndexOf('.') + 1), cls);
		}

		HxcRuntime.onError = onScriptError;
		HxcRuntime.onUnreadable = onUnreadableScript;
		HxcRuntime.onSwapped = onSwappedOperator;
	}

	/**
	 * Loads the scripts of the mod the song is from and tells them the song was created.
	 * Called by PlayState when everything of the song exists (stage, characters, notes) and right before it starts the countdown:
	 * its own "onCreatePost" only comes after the countdown started, which scripts would miss.
	 */
	public static function create():Void
	{
		firstUpdate = true;
		countdownStep = null;
		refreshOnSongStart = false;
		// (only the song's own scripts stay read: what the menus read of every mod would make each garbage collection of the song
		// ~10 times longer, see HxcRuntime.forgetUnusedParses())
		HxcRuntime.trackParses();
		load();
		HxcRuntime.forgetUnusedParses();
		if(!active) return;
		creating = true;

		// Each thing is told it was made in the order V-Slice makes them: the stage first, then the characters, which the stage
		// is given one by one (`addCharacter()`, what stage scripts replace to do things to them), and the song last.
		// Scripts count on it: a stage gives its characters what it made on its own `onCreate()`, and asks them for what they made on theirs
		// V-Slice's subtitles, made with its HUD (before the scripts are told the song was created: they move them)
		if(!modulesOnly && funkin.Preferences.subtitles && facade.subtitles == null)
		{
			facade.subtitles = new funkin.play.components.Subtitles(0, 139, funkin.Preferences.downscroll ? 'top' : 'bottom');
			facade.subtitles.cameras = [game.camOther];
			game.add(facade.subtitles);
		}

		var newModules:Array<HxcInstance> = [];
		createNewModules(newModules);
		facade.makingStage(function() callEvent(stageScript, new ScriptEvent(ScriptEventType.CREATE)));
		for (character in characterScripts.copy())
			if(!createdCharacters.contains(character)) createCharacter(character);
		facade.currentStage.setupCharacters();

		// (on V-Slice the strumlines are made between the stage and the song, the song's script is told with them there. Not on a
		// song that isn't V-Slice's: Psych makes them with the countdown, and its scripts count on that)
		if(!modulesOnly) game.makeStrumsEarly();

		// (only the song's script is told, like on V-Slice: its song events and note kinds never are. darkness-takeover's "Character
		// Fade" event sets a character on its `onCreate()` that its stage doesn't have, which stopped it with an error here)
		callEvent(songScript, new ScriptEvent(ScriptEventType.CREATE));

		// The song starts over by making everything again, scripts expect to be told so they don't show their cutscenes twice.
		// Psych keeps track of that the same way for its own.
		// The modules are told too, like on V-Slice: they last from one try to the next here as well, and what they keep of the song
		// is set back on their `onSongRetry()` (Sonic.exe's ring count and HUD's misses, the characters a character changer kept, a
		// lyrics text, a flag that an event already happened). Those went on into the next try. What they undo there was made
		// again with the song (on V-Slice it's the same song), so undoing it can run into what isn't there anymore (SKYREBORN's
		// Sky): that's not an error of the mod, and it isn't reported
		// On V-Slice the characters and the stage are the same ones on the next try, here they were made again: while the modules are
		// told, what they kept of the last try's is this one's. The "Change Character" handler of Schwiftying puts back the characters
		// it kept at the start of the song there, which were the last try's, already destroyed: it hid the song's own and every
		// character was gone (on a retry, a difficulty changed on the pause menu, the chart editor's playtest). It's put back after,
		// what's done when a state is done opening lets go of the last song's
		// A script that answers a retry with `FlxG.resetState()` gets a new screen on V-Slice, which isn't a retry: telling it again made
		// it ask again, forever, on a black screen
		var startedByScript:Bool = resetOnRetry;
		resetOnRetry = false;
		if(states.PlayState.seenCutscene && !startedByScript)
		{
			var undo:Array<Void->Void> = [];
			var swap = sameAsLastSong();
			if(swap != null)
				for (module in modules) module.swapKept(swap, undo);

			// On V-Slice the stage is the same one on the next try, it isn't told it's made again, and what its script decided at the
			// countdown is still so: the LE SSERAFIM stage keeps that its cutscene was played (it's cleared on `onCreate()`, for when
			// the song is left). Here the stage is made again: what its script changed then is given back to it before it's told the
			// song starts over. Only that: the rest is about the last try's things (that the opponent's receptors were hidden, Blazin's
			// camera put in place), which are made again here, and on V-Slice are those same ones
			if(keptStageFields != null && stageScript != null && stageScript.cls != null && stageScript.cls.name == keptStageFields.cls)
			{
				stageScript.restoreFields(keptStageFields.values);
				for (name in keptStageFields.values.keys()) countdownFields.set(name, true); //(still so on the try after this one)
			}
			hxc.HxcRuntime.quietErrors = true;
			try
			{
				dispatch(new SongRetryEvent(facade.currentDifficulty));
			}
			catch(e:Dynamic) {}
			hxc.HxcRuntime.quietErrors = false;
			resetOnRetry = @:privateAccess FlxG.game._nextState != null;
			undo.reverse();
			for (putBack in undo) putBack();
		}
		lastSong = null;
		keptStageFields = null;

		// Newly created modules missed V-Slice's menu updates and may need to
		// read settings before SONG_LOADED. Persistent modules already had
		// those updates and still reference the screen that just closed.
		if(newModules.length > 0)
		{
			var playState = funkin.play.PlayState.instance;
			funkin.play.PlayState.instance = null;
			try
			{
				var event = new UpdateScriptEvent(0);
				for(module in newModules)
				{
					var base:Module = cast module.base;
					if(base.active && wantsState(base, event)) callEvent(module, event);
				}
			}
			catch(e:Dynamic)
			{
				funkin.play.PlayState.instance = playState;
				throw e;
			}
			funkin.play.PlayState.instance = playState;
		}

		// The chart, as it was loaded. On V-Slice scripts can change it from here, that part isn't done: they only get to read it
		var notes:Array<SongNoteData> = [for (note in game.unspawnNotes) if(!note.isSustainNote) NoteSprite.get(note).noteData];
		var events:Array<SongEventData> = [for (event in game.eventNotes) makeEventData(event.event, event.value1, event.value2, event.strumTime)];
		facade.songEvents = events;
		if(facade.currentStage != null) facade.currentStage.songEvents = events;
		// (and the chart's own list, `currentChart.notes`, which scripts copy to give some notes to a strumline of their own)
		if(facade.currentChart != null) Reflect.setField(facade.currentChart, 'notes', notes.copy());
		dispatch(new SongLoadScriptEvent(facade.currentSong.id, facade.currentDifficulty, notes, events));

		// Finish opening only after the modules have seen the chart.
		dispatchToModules(new StateChangeScriptEvent(ScriptEventType.STATE_CHANGE_END, facade));
		StepLog.add('Scripts started');
	}

	// The mod whose song is being played, and its script classes ahead of the base game's: when both have something for the same
	// song, stage, character or note, the mod's is the one that's used
	static var songMod:String = null;

	static function modFirst(list:Array<HxcClass>):Array<HxcClass>
	{
		var own:Array<HxcClass> = [];
		var others:Array<HxcClass> = [];
		for (cls in polymodOrder(list))
			((getScriptMod(cls) == songMod) ? own : others).push(cls);
		return own.concat(others);
	}

	/**
	 * Script classes in the order V-Slice goes with when two have the same id (two character scripts for the same character,
	 * Vs Impostor's Blue on "Ow": the one that has him react to Red's notes is the one V-Slice ends up with).
	 * Polymod lists the classes it has (`listScriptClasses()`) by going through its map of them, by their full names, in the order of
	 * hxcpp's hash table, and V-Slice's registries keep the last one for each id. The engine is built with hxcpp too, so a map of the
	 * same names goes in the same order: this is it backwards, for the code here that keeps the first one it finds.
	 */
	static function polymodOrder(list:Array<HxcClass>):Array<HxcClass>
	{
		if(list.length < 2) return list;

		// every class, like Polymod has them, put in the order the files are read
		var all:Array<HxcClass> = [for (cls in HxcRuntime.classes) cls];
		all.sort(function(a, b)
		{
			var pathA:String = (a.module != null) ? a.module.path : '';
			var pathB:String = (b.module != null) ? b.module.path : '';
			if(pathA != pathB) return (pathA < pathB) ? -1 : 1;
			return (a.module != null) ? a.module.classes.indexOf(a) - a.module.classes.indexOf(b) : 0;
		});
		var map:haxe.ds.StringMap<Bool> = new haxe.ds.StringMap<Bool>();
		for (cls in all) map.set(cls.fullName, true);

		var position:Map<String, Int> = [];
		var index:Int = 0;
		for (name in map.keys()) position.set(name, index++);

		var sorted:Array<HxcClass> = list.copy();
		sorted.sort(function(a, b)
		{
			var posA:Int = position.exists(a.fullName) ? position.get(a.fullName) : -1;
			var posB:Int = position.exists(b.fullName) ? position.get(b.fullName) : -1;
			return posB - posA;
		});
		return sorted;
	}

	static function load():Void
	{
		clear();
		menuState = null;

		game = states.PlayState.instance;
		#if MODS_ALLOWED
		var mod:String = Mods.currentModDirectory;
		// Psych songs receive global modules while keeping their own note styles and strumlines.
		var vsliceSong:Bool = PolymodCompat.isPolymod(mod);
		if(game == null) return;
		if(!vsliceSong && !ClientPrefs.data.vSliceScriptsOnPsychSongs)
		{
			restOthers([]);
			return;
		}
		var owners = PolymodCompat.songScriptMods(mod);
		var related = vsliceSong && ClientPrefs.data.limitVSliceModules ? PolymodCompat.relatedSongMods(mod, states.PlayState.SONG) : null;
		if(related != null) owners.isolated = owners.isolated.filter(owner -> related.exists(owner));
		var everySong = owners.shared.concat(owners.isolated);
		if(!vsliceSong && everySong.length == 0) return;
		modulesOnly = !vsliceSong;

		prepareScreenScripts();
		funkin.data.notestyle.NoteStyleRegistry.instance.clearCache(); //(read again for each song)
		resetLog(LOG_PATH);

		var songData:Dynamic = (states.PlayState.SONG != null) ? states.PlayState.SONG.vslice : null;
		logHeader = 'Mod: ' + (modulesOnly ? ((mod != null && mod.length > 0) ? mod : 'none') + ' (not a V-Slice song: only the modules of ' + everySong.join(', ') + ')' : PolymodCompat.getDisplayName(mod)) + '\n'
			+ 'Song: ' + ((states.PlayState.SONG != null) ? states.PlayState.SONG.song : '?')
			+ ' (difficulty: ' + Difficulty.getString(null, false) + ', variation: ' + ((songData != null && songData.variation != null) ? songData.variation : 'default') + ')\n'
			+ 'Stage: ' + states.PlayState.curStage + '\n'
			+ 'Characters: ' + [for (char in [game.boyfriend, game.dad, game.gf]) if(char != null) char.curCharacter].join(', ') + '\n'
			+ 'Story Mode: ' + states.PlayState.isStoryMode + '\n'
			+ 'Date: ' + Date.now().toString() + '\n';

		StepLog.add('Loading the scripts of "$mod" for the song "' + ((states.PlayState.SONG != null) ? states.PlayState.SONG.song : '?') + '" (stage: ' + states.PlayState.curStage + ', story mode: ' + states.PlayState.isStoryMode + ')');
		// A V-Slice mod is made on top of the base game, and uses its stages, characters, note kinds and events: their scripts are
		// loaded for the mod's songs too (the V-Slice content that comes with the engine), and the mod's own take the place of the ones
		// that have the same name. A mod with no scripts at all still has V-Slice's own song events to be run by this.
		songMod = modulesOnly ? null : mod;

		// The mods whose "_merge" scripts change the ones of this song: the ones made for it (what they add there uses their own classes,
		// so all of their scripts are loaded with the song's, like V-Slice has every mod's)
		if(vsliceSong)
		{
			var made = PolymodCompat.relatedSongMods(mod, states.PlayState.SONG);
			for (change in PolymodMerge.scriptFiles(owners.isolated))
				if(made.exists(change.mod) && owners.isolated.remove(change.mod)) owners.shared.push(change.mod);
			hxc.HxcMerge.files = PolymodMerge.scriptFiles([mod].concat(owners.shared));
		}
		if(!modulesOnly && pendingBase != null)
		{
			baseSources = pendingBase.pop(false);
			pendingBase = null;
		}
		loadCompiled(everySong.concat(modulesOnly || everySong.contains(mod) ? [] : [mod]));
		#if lime_cffi
		ModFonts.use((modulesOnly ? [] : [mod]).concat(everySong));
		#end
		for (owner in owners.isolated)
		{
			var cached = globalModulesByMod.get(owner);
			if(cached != null) hxc.HxcPatches.use(owner);
			else
			{
				Mods.currentModDirectory = owner;
				loadModScripts(owner);
				cached = [];
				for (cls in HxcRuntime.listSubclasses(Module))
				{
					if(cls.compiled != null) continue; // (the song's mods' ones, this mod's aren't loaded here)
					var module = sessionModule(cls);
					if(module != null) cached.push(module);
				}
				globalModulesByMod.set(owner, cached);
				HxcRuntime.clear(); // Keep this mod's helpers with its modules, outside the song's registries.
				Mods.currentModDirectory = mod;
			}
			for (module in cached) registerModule(module);
		}
		if(modulesOnly && modules.length == 0 && owners.shared.length == 0)
		{
			modulesOnly = false;
			return;
		}
		if(!modulesOnly && mod != PolymodCompat.BASE_MOD) loadModScripts(PolymodCompat.BASE_MOD);
		// Utility mods can also provide shared song scripts.
		for (other in owners.shared)
		{
			if(other == mod) continue;
			StepLog.add('Also loading the scripts of "$other", made for every song');
			loadModScripts(other);
		}
		if(!modulesOnly)
		{
			HxcRuntime.quietReplace = true;
			loadModScripts(mod);
			HxcRuntime.quietReplace = false;

			// the scripts of the characters the song takes from another mod (Whitty's songs for Spooky Mix's character): on V-Slice
			// every mod's are there. Only their characters' ones, not the rest of that mod
			var song:backend.Song.SwagSong = states.PlayState.SONG;
			var used:Array<String> = (song != null) ? [song.player1, song.player2, song.gfVersion].concat(backend.StageData.laterCharacters(song)) : [];
			var owners:Array<String> = [];
			for (char in used)
			{
				var owner:String = PolymodCompat.characterModElsewhere(char);
				if(owner == null || owners.contains(owner)) continue;
				owners.push(owner);
				StepLog.add('Also loading the character scripts of "$owner", for "$char"');
				HxcRuntime.loadFolder(Paths.mods('$owner/scripts/characters'));
			}
		}

		funkin.data.notestyle.NoteStyleRegistry.instance.clearCache(); //(the styles of the scripts are all there now)
		facade = new funkin.play.PlayState(game);
		funkin.play.PlayState.instance = facade;
		active = true;
		if(songData != null && Std.isOfType(songData.timeChanges, Array))
		{
			var changes:Array<Dynamic> = songData.timeChanges;
			// Single-tempo 4/4 songs can use the engine's native beat hooks directly.
			if(changes.length > 1 || (changes.length == 1 && changes[0] != null
				&& ((changes[0].n != null && changes[0].n != 4) || (changes[0].d != null && changes[0].d != 4))))
				funkin.Conductor.instance.mapTimeChanges(changes);
		}

		if(songData != null && songData.missingStage != null)
			warn('The song asks for the stage "' + songData.missingStage + '", which does not exist'
				+ ((states.PlayState.curStage != songData.missingStage) ? ': "' + states.PlayState.curStage + '" is used instead' : ''), true);

		// things a script imports that don't exist here will fail when it uses them, better to say which ones up front
		var missing:Array<String> = [];
		var seenModules:Array<HxcModule> = [];
		for (cls in HxcRuntime.classes)
		{
			if(seenModules.contains(cls.module)) continue;
			seenModules.push(cls.module);

			// (a script class of the mod, imported by its name from another file of the mod, is there: it's not the engine's to have)
			for (path in cls.module.missingImports)
			{
				// Nor is one of the classes scripts have without importing them, imported from the wrong folder (`funkin.Constants`): the name
				// is still theirs, here and on V-Slice, which says nothing about it either
				var name:String = path.split('.').pop();
				if(HxcRuntime.classes.exists(name) || HxcRuntime.fallbacks.exists(name)) continue;
				if(!missing.contains(path)) missing.push(path);
				logMissing.push(path + '  (' + shortPath(cls.module.path) + ')');
			}
			for (path in cls.module.unusedImports)
				if(!logUnused.contains(path) && !HxcRuntime.classes.exists(path.split('.').pop()) && !HxcRuntime.fallbacks.exists(path.split('.').pop()))
					logUnused.push(path);
		}
		logMissing.sort(Reflect.compare);
		logUnused.sort(Reflect.compare);

		if(missing.length > 0)
		{
			trace('[HXC] Imports that are not supported: ' + missing.join(', '));
			game.addTextToDebug('[HXC] Not supported: ' + missing.join(', '), FlxColor.YELLOW);
			writeLog();
		}

		var credits:Array<Dynamic> = CreditsDataHandler.snapshot();
		for (cls in HxcRuntime.listSubclasses(Module))
		{
			// Keep shared chart events, note kinds and song scripts available without starting unrelated global modules.
			if(related != null && !related.exists(getScriptMod(cls))) continue;
			var module = sessionModule(cls);
			if(module == null) continue;
			registerModule(module);
		}
		modules.sort(moduleOrder);
		CreditsDataHandler.collect(mod, credits);
		if(related != null) restOthers(related);

		for (cls in modFirst(HxcRuntime.listSubclasses(SongEvent)))
		{
			var event:HxcInstance = HxcRuntime.instantiate(cls, ['UKNOWN']);
			if(event != null && event.base != null && !songEvents.exists(cast(event.base, SongEvent).id)) songEvents.set(cast(event.base, SongEvent).id, event);
		}

		var eventKinds:Array<String> = (songData != null && Std.isOfType(songData.eventKinds, Array)) ? cast(songData.eventKinds, Array<Dynamic>).map(kind -> Std.string(kind)) : [];
		for (event in game.eventNotes)
		{
			// (the ones that were added to the converted chart, on the chart editor)
			var kind:String = makeEventData(event.event, event.value1, event.value2, event.strumTime).eventKind;
			if(!eventKinds.contains(kind)) eventKinds.push(kind);
		}
		eventKinds.sort(Reflect.compare);
		if(!modulesOnly) borrowEvents([for (kind in eventKinds) if(!songEvents.exists(kind) && !OWN_EVENTS.contains(kind)) kind], mod);
		for (kind in eventKinds)
			if(songEvents.exists(kind))
				chartSongEvents.push(songEvents.get(kind));

		for (cls in modFirst(HxcRuntime.listSubclasses(NoteKind)))
		{
			var kind:HxcInstance = HxcRuntime.instantiate(cls, ['unknown']);
			if(kind != null && kind.base != null && !noteKinds.exists(cast(kind.base, NoteKind).noteKind)) noteKinds.set(cast(kind.base, NoteKind).noteKind, kind);
		}

		loadSongScript();
		findCharacterScripts(); //(before the stage is built: stage scripts make characters of their own there, which get their scripts too)
		loadStageScript();
		loadCharacterScripts();
		if(modulesOnly) return; //(the notes keep the song's own look and kinds)
		applyNoteKinds();

		// the look of the song's note style, for each side (its notes are all made by now, the receptors may not be yet)
		facade.opponentStrumline.applyNoteStyle();
		facade.playerStrumline.applyNoteStyle();
		#end
	}

	// The modules the menus made and this song leaves out ("Limit V-Slice Modules", "V-Slice Scripts on Psych Songs") are still there,
	// and so is what they gave the game when they were made: a HUD made by a function on `FlxG.signals.postUpdate` was on every
	// mod's songs. Those functions, and the ones of the other scripts of their mods, rest until the song is over
	static function restOthers(related:Map<String, Bool>):Void
	{
		#if MODS_ALLOWED
		var loaded:Map<String, Bool> = [for (cls in HxcRuntime.classes) if(cls.module != null) cls.module.path => true];
		var resting:Map<String, Bool> = [];
		for (module in sessionModules)
		{
			if(module == null || module.cls == null || module.cls.module == null || modules.contains(module)) continue;
			var owner:String = getScriptMod(module.cls);
			if(owner == null || owner == PolymodCompat.BASE_MOD || related.exists(owner)) continue;

			resting.set(module.cls.module.path, true);
			var world = module.cls.module.world;
			if(world == null) continue;
			for (cls in world)
				if(cls != null && cls.module != null && !loaded.exists(cls.module.path) && getScriptMod(cls) == owner) resting.set(cls.module.path, true);
		}
		HxcRuntime.resting = resting.keys().hasNext() ? resting : null;
		#end
	}

	// ------------------------------------------------------------------------------------------
	// Events of other mods
	// ------------------------------------------------------------------------------------------

	// The script files of each mod, with their text (read once): name of the file => its text
	static var modScriptTexts:Map<String, Array<{path:String, text:String}>> = [];

	static function scriptTextsOf(mod:String):Array<{path:String, text:String}>
	{
		var found:Array<{path:String, text:String}> = modScriptTexts.get(mod);
		if(found != null) return found;
		found = [];
		#if MODS_ALLOWED
		for (path in HxcRuntime.findFiles(Paths.mods('$mod/scripts')))
			try found.push({path: path, text: sys.io.File.getContent(path)}) catch(e:Dynamic) {}
		#end
		modScriptTexts.set(mod, found);
		return found;
	}

	static final CLASS_NAME:EReg = ~/\bclass\s+([A-Za-z_][A-Za-z0-9_]*)/g;

	static function classNamesIn(text:String):Array<String>
	{
		var names:Array<String> = [];
		var position:Int = 0;
		while(CLASS_NAME.matchSub(text, position))
		{
			names.push(CLASS_NAME.matched(1));
			var where = CLASS_NAME.matchedPos();
			position = where.pos + where.len;
		}
		return names;
	}

	/**
	 * V-Slice has the scripts of every mod at once: a chart can use an event that only another mod makes (Sonic.exe's charts use
	 * the "Lyrics" event that Spooky Mix and MCM have). The events of the song's chart that nothing here does are looked for on the
	 * other enabled mods, and their files loaded, with the files of the classes of that mod they use. A file with a class that's
	 * already loaded is left out: it would take the place of the song's mod's own.
	 */
	static function borrowEvents(kinds:Array<String>, mod:String):Void
	{
		#if MODS_ALLOWED
		if(kinds.length < 1) return;

		for (other in Mods.parseList().enabled)
		{
			if(kinds.length < 1) break;
			if(other == mod || other == PolymodCompat.BASE_MOD || !PolymodCompat.isPolymod(other)) continue;

			var files:Array<{path:String, text:String}> = scriptTextsOf(other);
			for (kind in kinds.copy())
			{
				var file = Lambda.find(files, (f) -> f.text.indexOf("super('" + kind + "')") > -1 || f.text.indexOf('super("' + kind + '")') > -1);
				if(file == null) continue;

				// the file, the modules of that mod that do the event (Spooky Mix and MCM's event does nothing: their module "LyricsObject"
				// shows the lyrics, `onSongEvent()`) and, one after the other, the files of that mod declaring the classes they use
				var pending:Array<{path:String, text:String}> = [file];
				for (candidate in files)
					if(candidate != file && (candidate.text.indexOf('"' + kind + '"') > -1 || candidate.text.indexOf("'" + kind + "'") > -1)
						&& (candidate.text.indexOf('extends Module') > -1 || candidate.text.indexOf('extends ScriptedModule') > -1))
						pending.push(candidate);
				var loaded:Array<String> = [];
				while(pending.length > 0)
				{
					var next = pending.shift();
					if(loaded.contains(next.path)) continue;
					loaded.push(next.path);
					if(Lambda.exists(classNamesIn(next.text), (name) -> HxcRuntime.classes.exists(name))) continue;

					HxcRuntime.loadFile(next.path);
					for (candidate in files)
					{
						if(loaded.contains(candidate.path)) continue;
						for (name in classNamesIn(candidate.text))
							if(@:privateAccess HxcRuntime.isNameUsed(next.text, name))
							{
								pending.push(candidate);
								break;
							}
					}
				}

				for (cls in HxcRuntime.listSubclasses(Module))
				{
					if(getScriptMod(cls) != other || Lambda.exists(modules, (module) -> module.cls == cls)) continue;
					var module:HxcInstance = HxcRuntime.instantiate(cls, [cls.name]);
					if(module == null || module.base == null) continue;
					modules.push(module);
					modules.sort(moduleOrder);
				}

				for (cls in HxcRuntime.listSubclasses(SongEvent))
				{
					if(getScriptMod(cls) != other) continue;
					var event:HxcInstance = HxcRuntime.instantiate(cls, ['UKNOWN']);
					if(event == null || event.base == null) continue;
					var id:String = cast(event.base, SongEvent).id;
					if(!songEvents.exists(id)) songEvents.set(id, event);
				}
				if(songEvents.exists(kind))
				{
					StepLog.add('The event "$kind" of the chart is made by "$other": its script was loaded');
					kinds.remove(kind);
				}
			}
		}
		#end
	}

	// The script made for the song, the one for the variation being played if there's one
	static function loadSongScript():Void
	{
		var data:Dynamic = (states.PlayState.SONG != null) ? states.PlayState.SONG.vslice : null;
		var songKey:String = (data != null) ? data.key : Paths.formatToSongPath(Song.loadedSongName);
		var variation:String = (data != null && data.variation != null) ? data.variation : 'default';
		facade.currentVariation = variation;

		songScript = findSongScript(songKey, variation);

		var song:VSliceSongScript = (songScript != null) ? cast songScript.base : new VSliceSongScript(songKey, {variation: variation});
		if(states.PlayState.SONG != null)
		{
			// (the name that's shown, like V-Slice's: the engine's own is the one of the song's folder)
			var shown:String = Reflect.field(states.PlayState.SONG, 'displayName');
			song.songName = (shown != null && shown.length > 0) ? shown : states.PlayState.SONG.song;
		}
		if(data != null)
		{
			song.songArtist = data.artist;
			song.charter = data.charter;
		}
		facade.currentSong = song;

		var chart:backend.Song.SwagSong = states.PlayState.SONG;
		var characters:Dynamic = (data != null && data.characters != null) ? funkin.play.song.Song.SongDifficulty.readCharacters(data.characters) : {};

		// The instrumental being played: the one picked (see PolymodCompat.setInstrumental()). V-Slice's Freeplay gives the difficulty's
		// own one when no other was, and Story Mode gives none. Song scripts read it to know which version of the song is played (Spooky Mix
		// switches to another chart when it isn't its own instrumental)
		if(data != null && data.instrumental != null) facade.currentInstrumental = data.instrumental;
		else facade.currentInstrumental = states.PlayState.isStoryMode ? '' : ((characters.instrumental != null) ? Std.string(characters.instrumental) : '');
		facade.loadedInstrumental = facade.currentInstrumental;
		// The chart being played as V-Slice's SongDifficulty, with what it has (`buildVocals()`, `getEvents()`, `offsets`...), read from
		// the song's files. What was played can differ from them (a chart edited and saved as Psych's), so what the game has goes on top
		var difficultyId:String = (data != null && data.difficulty != null) ? data.difficulty : facade.currentDifficulty;
		var played:funkin.play.song.Song.SongDifficulty = song.getDifficulty(difficultyId, variation);
		if(played == null) played = new funkin.play.song.Song.SongDifficulty(song, difficultyId, variation, []);
		played.songName = song.songName;
		if(song.songArtist != null) played.songArtist = song.songArtist;
		if(song.charter != null) played.charter = song.charter;
		if(played.album == null) played.album = (data != null && data.album != null) ? data.album : 'volume1';
		played.stage = states.PlayState.curStage;
		if(data != null && data.noteStyle != null) played.noteStyle = data.noteStyle;
		if(chart != null) played.scrollSpeed = chart.speed;
		played.characters = {
			player: (characters.player != null) ? characters.player : ((chart != null) ? chart.player1 : 'bf'),
			opponent: (characters.opponent != null) ? characters.opponent : ((chart != null) ? chart.player2 : 'dad'),
			girlfriend: (characters.girlfriend != null) ? characters.girlfriend : ((chart != null) ? chart.gfVersion : 'gf'),
			instrumental: (characters.instrumental != null) ? characters.instrumental : '',
			altInstrumentals: (characters.altInstrumentals != null) ? characters.altInstrumentals : [],
			playerVocals: characters.playerVocals,
			opponentVocals: characters.opponentVocals
		};
		facade.currentChart = played;
	}

	static function loadStageScript():Void
	{
		var stageId:String = states.PlayState.curStage;
		// (not the base game's scripts on the engine's own version of a stage: "school" can be Psych's school, which has its own code)
		var engineOwn:Bool = PolymodCompat.isEngineOwnStage(stageId) && !states.PlayState.instance.isVSliceStage;
		for (cls in modFirst(HxcRuntime.listSubclasses(Stage)))
		{
			if(engineOwn && getScriptMod(cls) == PolymodCompat.BASE_MOD) continue;
			if(!couldBeFor(cls, Stage, stageId)) continue;
			var script:HxcInstance = HxcRuntime.instantiate(cls, ['unknown']);
			if(script == null || script.base == null || cast(script.base, Stage).id != stageId) continue;

			stageScript = script;
			break;
		}
		facade.currentStage = (stageScript != null) ? cast stageScript.base : new Stage(stageId);
		facade.currentStage.madeForSong = true;

		// where stage scripts add their own things to the stage
		if(stageScript != null)
		{
			StepLog.add(stageScript.cls.name + ': buildStage');
			facade.makingStage(function() stageScript.call('buildStage'));
		}
	}

	static inline final UNKNOWN_CHARACTER:String = 'UNKNOWN';

	// The script class made for each character, by the character's id
	static var characterClasses:Map<String, HxcClass> = null;

	// The scripts that were already told their character was made: the ones of the characters other scripts make are told right away
	static var createdCharacters:Array<HxcInstance> = [];

	// The scripts of characters other scripts made that aren't on the stage as characters (`currentStage.addCharacter()`): V-Slice only
	// tells them they were made. Its events go to the stage's characters, so a character kept aside or only `add()`ed (Nene's lit copy
	// in the Pico Mix of South, which would set up a second speaker of its own) gets nothing else
	static var offStageCharacters:Array<HxcInstance> = [];

	// Nene (and the characters made from her script) raises her knife at Boyfriend when his health is low. With Play as Opponent
	// Boyfriend is the computer's: that's only a threat to him when Health Drain is on too, otherwise she stays calm (her threshold
	// is put where the health never gets). Without Play as Opponent nothing changes
	static function calmLowHealthThreat(script:HxcInstance):Void
	{
		if(game == null || !game.playAsOpponent || game.healthDrain > 0) return;
		if(script.hasMember('VULTURE_THRESHOLD'))
		{
			script.setField('VULTURE_THRESHOLD', -1);
			StepLog.add('Play as Opponent: ' + script.cls.name + ' keeps her knife down');
		}
	}

	static function loadCharacterScripts():Void
	{
		for (char in [game.boyfriend, game.dad, game.gf])
			attachCharacterScript(char);
	}

	// Character scripts say who they're for when they're made, the ones for a character of the song are made again attached to it
	static function findCharacterScripts():Void
	{
		characterClasses = [];
		createdCharacters = [];
		offStageCharacters = [];
		for (cls in modFirst(HxcRuntime.listSubclasses(BaseCharacter)))
		{
			// (the ones that say it in their code, without making them, see `couldBeFor()`)
			// (the engine's characters keep the id they're given: `BaseCharacter`, `SparrowCharacter`...)
			var keepsId:Bool = false;
			var native:Class<Dynamic> = cls.getNativeSuper();
			while(native != null && !keepsId)
			{
				keepsId = (native == BaseCharacter);
				native = Type.getSuperClass(native);
			}
			var declared:String = keepsId ? cls.constructorId() : null;
			if(declared != null)
			{
				if(declared != UNKNOWN_CHARACTER && !characterClasses.exists(declared)) characterClasses.set(declared, cls);
				continue;
			}

			// V-Slice makes each one with this id to find out which character it's really for: most give their own to `super()`,
			// and the ones other scripts extend (which take an id instead) turn this one into their own
			var probe:HxcInstance = HxcRuntime.instantiate(cls, [UNKNOWN_CHARACTER]);
			if(probe == null || !Std.isOfType(probe.base, BaseCharacter)) continue;

			var id:String = cast(probe.base, BaseCharacter).characterId;
			if(id != null && id != UNKNOWN_CHARACTER && !characterClasses.exists(id)) characterClasses.set(id, cls);
		}
	}

	/**
	 * Gives a character the script made for it, if the mod has one and it doesn't have it yet. Returns the script.
	 * The characters of the song get theirs by themselves, this is for the ones scripts make (`CharacterDataParser.fetchCharacter()`).
	 *
	 * @param created 	If the script is told right away that the character was made: V-Slice does it as soon as it makes one.
	 */
	public static function attachCharacterScript(char:Character, created:Bool = false):HxcInstance
	{
		if(!active || char == null || characterClasses == null) return null;

		var existing:HxcInstance = HxcRuntime.getInstance(char);
		if(existing != null) return existing;

		var cls:HxcClass = characterClasses.get(char.curCharacter);
		if(cls == null) return null;

		// (along with an object of the class the script extends, for what Psych's characters don't have: see BaseCharacter)
		var script:HxcInstance = HxcRuntime.instantiate(cls, [char.curCharacter], char, true);
		if(script == null) return null;

		characterScripts.push(script);
		watchAnimations(char, script);
		applyAtlasSettings(char, script);
		calmLowHealthThreat(script);

		// what the script does its own way, for the character to send there
		var overrides:Array<String> = [for (name in CHARACTER_OVERRIDES) if(script.hasOwn(name)) name];
		if(!char.isAnimateAtlas && script.hasOwn('updateHitbox')) overrides.push('updateHitbox');
		char.scriptOverrides = (overrides.length > 0) ? overrides : null;
		if(overrides.contains('updateHitbox')) char.remakeScriptedBox();

		if(created)
		{
			createdCharacters.push(script);
			offStageCharacters.push(script);
			createCharacter(script);
		}
		return script;
	}

	/**
	 * Tells a character's script it's made. V-Slice's characters dance right then (`BaseCharacter.onCreate()`), through their script:
	 * one whose own `dance()` plays idles of other names had no animation at all until the first beat, and scripts that read the one
	 * playing got an error.
	 */
	static function createCharacter(script:HxcInstance):Void
	{
		callEvent(script, new ScriptEvent(ScriptEventType.CREATE));
		var char:Character = Std.downcast(script.base, Character);
		if(char == null || !char.exists) return;
		// (nor on the first pose of the other dance until the first beat, when its script has just turned `shouldAlternate` off)
		if(char.isAnimationNull() || (!char.danceIdle && char.shouldAlternate == false && char.getAnimationName() == 'danceRight' + char.idleSuffix)) char.dance();
	}

	/**
	 * Called by the stage when a character is put on it, which the character's script is told about.
	 */
	/**
	 * A character that's gone from the song (another one took its place): its script isn't told about anything anymore.
	 */
	/**
	 * Set while the countdown is being started without asking the scripts, see `funkin.play.PlayState.startSong()`.
	 */
	public static var countdownForced:Bool = false;

	/**
	 * The song's PlayState is being made. V-Slice's `PlayState.create()` ends by putting everything in the order of its layers
	 * (`refresh()`), so what scripts added while it was made goes in its layer without them asking: a health bar's frame added
	 * without one (0) ends up under the icons (850). A script that skips the countdown starts the song in the middle of that, so
	 * what it adds when the song starts is put in order too (the MCM mod's Dehydrated).
	 */
	public static var creating(default, null):Bool = false;
	static var refreshOnSongStart:Bool = false;

	public static function songStartedWhileCreating():Void
	{
		if(creating) refreshOnSongStart = true;
	}

	/**
	 * Called by the PlayState when it's done being made.
	 */
	public static function createDone():Void
	{
		if(!creating) return;
		creating = false;
		if(active && facade != null) facade.refresh();
	}

	public static function characterRemoved(char:Character):Void
	{
		if(char == null) return;
		var script:HxcInstance = HxcRuntime.getInstance(char);
		if(script != null) characterScripts.remove(script);
	}

	// V-Slice draws the stage as a sprite group. Here the state draws its
	// members directly, so let the script prepare them with the final camera
	// position first. Stage.draw() itself is empty to avoid drawing them twice.
	public static function drawStage(state:states.PlayState):Void
	{
		if(!active || game != state || stageScript == null || facade == null) return;
		var stage = facade.currentStage;
		if(stage != null && stage.alive && stageScript.base == stage && stageScript.hasOwn('draw'))
			stageScript.call('draw');
	}

	/**
	 * A script put another stage in the place of the song's: its script is the stage's one from now on.
	 */
	public static function stageChanged(stage:Stage):Void
	{
		if(!active || stage == null) return;
		var script:HxcInstance = HxcRuntime.getInstance(stage);
		if(script == stageScript) return;

		stageScript = script;
		if(script != null) StepLog.add(script.cls.name + ': the stage now');
	}

	/**
	 * The chart's "Change Stage" on a song with V-Slice scripts: the stage is changed the way their scripts change it (setting
	 * `currentStage`), and the old one's script is told it's gone (`kill()`). A V-Slice stage (`build`) is built by its own script
	 * (`buildStage()`: its sprites, the characters' spots, the camera); another one is PlayState's to build, and is only put there
	 * for the scripts. Returns if it was built here. Then `stageBuilt()`, once the characters are in their places.
	 */
	public static function swapStage(id:String, build:Bool):Bool
	{
		if(!active || modulesOnly || facade == null) return false;

		var old:Stage = facade.currentStage;
		if(old != null)
		{
			// (the characters stay: they're given to the new stage, see `stageBuilt()`)
			@:privateAccess Stage.keepingCharacters = true;
			try callScripted(old, 'kill', []) catch(e:Dynamic) trace('[HXC] The stage "${old.id}" could not be taken away: $e');
			@:privateAccess Stage.keepingCharacters = false;
		}

		var next:Stage = build ? makeStageScript(id) : null;
		if(next == null) next = new Stage(id);
		if(!build) next.madeForSong = true; //(its sprites are PlayState's, found by their names like the song's own)
		facade.currentStage = next; //(and the events go to its script from now on, see stageChanged())
		if(build)
		{
			try callScripted(next, 'buildStage', [])
			catch(e:Dynamic) trace('[HXC] The stage "$id" could not be built: $e');
		}
		StepLog.add('The stage is now "$id"');
		return build;
	}

	/**
	 * After `swapStage()`: the new stage's script is told it was made, and gets the characters (`addCharacter()`).
	 */
	public static function stageBuilt():Void
	{
		if(!active || modulesOnly || facade == null || facade.currentStage == null) return;
		try
		{
			callEvent(stageScript, new ScriptEvent(ScriptEventType.CREATE));
			facade.currentStage.setupCharacters();
		}
		catch(e:Dynamic) trace('[HXC] The stage "${facade.currentStage.id}" could not be set up: $e');
	}

	/**
	 * The stage made by a script for that stage, for `StageRegistry.fetchEntry()`. Null if no script has one.
	 */
	/**
	 * If a script class may be the one for that id. V-Slice's registries make every script class of a kind once, when the game starts,
	 * to find out which one each is for (the id it gives to `super()`); here they were made every time one was looked for, every stage
	 * script of every mod, with what their variables start with (sprites, shaders...), for each change of stage in the middle of a song:
	 * 18 seconds on a phone. A class that says its id in its code (`super('spookyMansion')`, see `HxcClass.constructorId()`) is only made
	 * when it's that one, the others are made to find out like before.
	 *
	 * @param native 	The engine's class it has to extend itself, the one that keeps the id it's given as it is.
	 */
	static function couldBeFor(cls:HxcClass, native:Class<Dynamic>, id:String):Bool
	{
		if(cls.getNativeSuper() != native) return true;
		var declared:String = cls.constructorId();
		return declared == null || declared == id;
	}

	public static function makeStageScript(id:String):Stage
	{
		if(!active) return null;
		for (cls in modFirst(HxcRuntime.listSubclasses(Stage)))
		{
			if(!couldBeFor(cls, Stage, id)) continue;
			var script:HxcInstance = HxcRuntime.instantiate(cls, ['unknown']);
			if(script != null && script.base != null && cast(script.base, Stage).id == id) return cast script.base;
		}
		return null;
	}

	/**
	 * The dialogue box made by a script for that id (a script's box says which one it is on its constructor), not built yet.
	 * Null if no script has one.
	 */
	public static function makeDialogueBoxScript(id:String):funkin.play.cutscene.dialogue.DialogueBox
	{
		if(!active) return null;
		for (cls in modFirst(HxcRuntime.listSubclasses(funkin.play.cutscene.dialogue.DialogueBox)))
		{
			if(!couldBeFor(cls, funkin.play.cutscene.dialogue.DialogueBox, id)) continue;
			var script:HxcInstance = HxcRuntime.instantiate(cls, ['unknown']);
			if(script != null && script.base != null && cast(script.base, funkin.play.cutscene.dialogue.DialogueBox).id == id)
				return cast script.base;
		}
		return null;
	}

	static function callMainCharacter(char:Character, event:ScriptEvent):Void
	{
		var script:HxcInstance = (char != null) ? HxcRuntime.getInstance(char) : null;
		if(script != null && characterScripts.contains(script) && !offStageCharacters.contains(script)) callEvent(script, event);
	}

	/**
	 * The conversation made by a script for that id (a script's conversation says which one it is on its constructor), the song's mod's
	 * first. Null if no script has one.
	 */
	public static function makeConversationScript(id:String):cutscenes.VSliceConversation
	{
		if(!active) return null;
		for (cls in modFirst(HxcRuntime.listSubclasses(funkin.play.cutscene.dialogue.Conversation)))
		{
			if(!couldBeFor(cls, funkin.play.cutscene.dialogue.Conversation, id)) continue;
			// (made with "unknown" like V-Slice's registry does: one that takes the id it's given is only for the ones that extend it)
			var script:HxcInstance = HxcRuntime.instantiate(cls, ['unknown']);
			if(script == null || script.base == null) continue;
			if(cast(script.base, funkin.play.cutscene.dialogue.Conversation).id == id)
			{
				callEvent(script, new ScriptEvent(ScriptEventType.CREATE));
				return cast script.base;
			}
			cast(script.base, flixel.FlxBasic).destroy();
		}
		return null;
	}

	/**
	 * The cutscene of a script (`class X extends Cutscene`) whose id is that one (it says so on its constructor, `super('id')`), or the
	 * one of that script class (`className`). Null if no script has it. Like 0.9's, it isn't told it's made (`onCreate` comes when it plays).
	 */
	public static function makeCutsceneScript(id:String, ?className:String):funkin.play.cutscene.Cutscene
	{
		if(!active) return null;
		for (cls in modFirst(HxcRuntime.listSubclasses(funkin.play.cutscene.Cutscene)))
		{
			if(className != null)
			{
				if(cls.name != className) continue;
			}
			else if(!couldBeFor(cls, funkin.play.cutscene.Cutscene, id)) continue;

			// (made with "unknown" like V-Slice's: one that takes the id it's given is only for the ones that extend it)
			var script:HxcInstance = HxcRuntime.instantiate(cls, ['unknown']);
			if(script == null || script.base == null) continue;
			var cutscene:funkin.play.cutscene.Cutscene = cast script.base;
			if(className != null || cutscene.cutsceneId == id) return cutscene;
			cutscene.destroy();
		}
		return null;
	}

	/**
	 * Tells an object's script about something, if it has one.
	 */
	public static function tellObject(object:Dynamic, event:ScriptEvent):Void
	{
		var script:HxcInstance = HxcRuntime.getInstance(object);
		if(script != null) callEvent(script, event);
	}

	/**
	 * The sticker pack made by a script for that id (a script's pack says which one it is on its constructor). Null if no script has one.
	 */
	public static function makeStickerPackScript(id:String):funkin.ui.transition.stickers.StickerPack
	{
		for (cls in modFirst(HxcRuntime.listSubclasses(funkin.ui.transition.stickers.StickerPack)))
		{
			if(!couldBeFor(cls, funkin.ui.transition.stickers.StickerPack, id)) continue;
			var script:HxcInstance = HxcRuntime.instantiate(cls, ['unknown']);
			if(script != null && script.base != null && cast(script.base, funkin.ui.transition.stickers.StickerPack).id == id) return cast script.base;
		}
		return null;
	}

	/**
	 * Calls a function of an object, the version its script has if it has one (engine code calling the object itself gets the engine's).
	 */
	public static function callScripted(object:Dynamic, name:String, args:Array<Dynamic>):Dynamic
	{
		var script:HxcInstance = HxcRuntime.getInstance(object);
		if(script != null && script.findMethod(name) != null) return script.call(name, args);
		return Reflect.callMethod(object, Reflect.field(object, name), args);
	}

	/**
	 * Sends an event to one object's script (`ScriptEventDispatcher.callEvent()`).
	 */
	public static function sendEvent(target:Dynamic, event:ScriptEvent):Void
	{
		var script:HxcInstance = HxcRuntime.getInstance(target);
		if(script != null) callEvent(script, event);
	}

	public static function characterAdded(char:Character):Void
	{
		if(!active || char == null) return;

		var script:HxcInstance = HxcRuntime.getInstance(char);
		if(script == null) return;
		offStageCharacters.remove(script); //(it's one of the stage's characters now, it gets the song's events)
		// (one that left the song and comes back, see `characterRemoved()`: V-Slice tells whoever is on the stage. A song that changes the
		// opponent and later brings the first one back had them stand still for the rest of it: their script never heard of a note)
		if(!characterScripts.contains(script)) characterScripts.push(script);
		callEvent(script, new ScriptEvent(ScriptEventType.ADDED));
	}

	// On V-Slice a character's script can say how its texture atlas is loaded (`getAtlasSettings()`). Here the atlas is already there
	// when the script is made, so what can still be done is: the function that's given each symbol of the atlas, to change them
	static function applyAtlasSettings(char:Character, script:HxcInstance):Void
	{
		#if flxanimate
		if(!char.isAnimateAtlas || !script.hasOwn('getAtlasSettings')) return;

		var settings:Dynamic = script.call('getAtlasSettings');
		if(settings != null && Reflect.field(settings, 'useRenderTexture') == true) char.useRenderTexture = true;
		var onSymbol:Dynamic = (settings != null) ? Reflect.field(settings, 'onSymbolCreate') : null;
		if(onSymbol == null || !Reflect.isFunction(onSymbol)) return;

		var oldWidth:Float = char.width;
		var oldHeight:Float = char.height;
		for (atlas in char.getAtlases())
			atlas.forEachSymbol(onSymbol);

		// The character was put on its place by the size it had (V-Slice's are put by their feet): it stays on its feet
		if(char.placedByCorner)
		{
			char.updateHitbox();
			char.x += (oldWidth - char.width) / 2;
			char.y += oldHeight - char.height;
		}
		#end
	}

	/**
	 * The sound a V-Slice character's script has for when it dies, null if it has none.
	 */
	public static function getDeathQuote(char:Character):openfl.media.Sound
	{
		if(!active || char == null) return null;

		var script:HxcInstance = HxcRuntime.getInstance(char);
		if(script == null || !script.hasOwn('getDeathQuote')) return null;

		var quote:Dynamic = script.call('getDeathQuote');
		if(quote == null) return null;

		@:privateAccess
		return funkin.audio.FunkinSound.resolve(quote);
	}

	// Functions of Psych's characters that go to the script's version, when it has one
	static final CHARACTER_OVERRIDES:Array<String> = ['update', 'draw', 'dance', 'playAnimation', 'playSingAnimation', 'set_alpha', 'set_visible', 'set_x', 'set_y', 'set_angle', 'set_color'];

	// V-Slice's characters are told about each frame of their animations and when they end
	static function watchAnimations(char:Character, script:HxcInstance):Void
	{
		if(char.isAnimateAtlas)
		{
			// texture atlases have their own animations
			#if flxanimate
			if(char.atlas == null) return;

			// (each of its atlases, when its animations are on more than one: only the one being shown plays)
			for (atlas in char.getAtlases())
			{
				if(script.hasOwn('onAnimationFrame'))
				{
					atlas.anim.onFrame.add(function(frame:Int)
					{
						var began:Float = FrameProfile.enabled ? haxe.Timer.stamp() : 0;
						if(active && char.atlas == atlas) script.call('onAnimationFrame', [char.getAnimationName(), frame, frame]);
						if(FrameProfile.enabled) FrameProfile.since('        ${char.curCharacter}: script onAnimationFrame', began);
					});
				}
				if(script.hasOwn('onAnimationFinished'))
				{
					atlas.anim.onComplete.add(function()
					{
						// (the ones that loop tell about it every time around, which isn't ending)
						var began:Float = FrameProfile.enabled ? haxe.Timer.stamp() : 0;
						if(active && char.atlas == atlas && atlas.anim != null && atlas.anim.finished) script.call('onAnimationFinished', [char.getAnimationName()]);
						if(FrameProfile.enabled) FrameProfile.since('        ${char.curCharacter}: script onAnimationFinished', began);
					});
				}
			}
			#end
			return;
		}

		if(script.hasOwn('onAnimationFrame'))
		{
			// (the signals: `callback` and `finishCallback` have room for one function, and a stage's script can want them)
			char.animation.onFrameChange.add(function(name:String, frameNumber:Int, frameIndex:Int)
			{
				if(active && HxcRuntime.getInstance(char) == script) script.call('onAnimationFrame', [name, frameNumber, frameIndex]);
			});
		}
		if(script.hasOwn('onAnimationFinished'))
		{
			char.animation.onFinish.add(function(name:String)
			{
				if(active && HxcRuntime.getInstance(char) == script) script.call('onAnimationFinished', [name]);
			});
		}
	}

	// Notes of a kind that has a note style have its look, their long notes too, like on V-Slice (`Strumline.buildHoldNoteSprite()`):
	// a mod's notes for other characters had the tails of the side's style. The rest (receptors, splashes) is the strumline's
	static function applyNoteKinds():Void
	{
		kindStyles = [];
		for (name => kind in noteKinds)
		{
			var styleId:String = cast(kind.base, NoteKind).noteStyleId;
			if(styleId == null) continue;

			var style:funkin.play.notes.notestyle.NoteStyle = null;
			try
			{
				style = funkin.data.notestyle.NoteStyleRegistry.instance.fetchEntry(styleId);
			}
			catch(e:Dynamic)
			{
				trace('[HXC] Could not read the note style "$styleId": $e');
			}
			if(style != null) kindStyles.set(name, style);
		}

		for (note in game.unspawnNotes)
		{
			var kind:HxcInstance = (note.noteType != null) ? noteKinds.get(note.noteType) : null;
			if(kind == null)
			{
				if(note.noteType == 'noanim') note.noAnimation = true; //a kind of the base game: notes nobody sings
				continue;
			}

			if(cast(kind.base, NoteKind).noanim) note.noAnimation = true;

			var style:funkin.play.notes.notestyle.NoteStyle = kindStyles.get(note.noteType);
			if(style != null && style.applyToNote(note)) note.extraData.set('kindStyled', true);
		}
	}

	// The note styles of the note kinds that have one, by the kind
	static var kindStyles:Map<String, funkin.play.notes.notestyle.NoteStyle> = [];

	/**
	 * If a note is of a kind that has a note style of its own, which it keeps when the style of its side changes.
	 */
	public static function hasKindStyle(note:Note):Bool
	{
		return note != null && note.extraData.exists('kindStyled');
	}

	// A module and the listeners it registered belong to the current mod configuration.
	// The list receiving events still follows the song or menu being played.
	static var sessionModules:Map<String, HxcInstance> = [];
	static var pendingModuleCreate:haxe.ds.ObjectMap<HxcInstance, Bool> = new haxe.ds.ObjectMap();

	static var globalModulesByMod:Map<String, Array<HxcInstance>> = [];

	static function registerModule(module:HxcInstance):Void
	{
		var id = cast(module.base, Module).moduleId;
		for (existing in modules)
			if(cast(existing.base, Module).moduleId == id)
			{
				modules.remove(existing);
				break;
			}
		modules.push(module);
		var children = addedModules.get(module);
		if(children != null) for(child in children) if(!modules.contains(child)) registerModule(child);
	}

	static var addedModules:haxe.ds.ObjectMap<HxcInstance, Array<HxcInstance>> = new haxe.ds.ObjectMap();

	public static function addModule(base:Module):Void
	{
		if(base == null) return;
		var script = HxcRuntime.getInstance(base);
		if(script == null)
		{
			var name = Type.getClassName(Type.getClass(base));
			var owner = funkin.modding.CppiaScripts.origin(name);
			if(owner == null && eventTarget != null) owner = eventTarget.cls.module.path;
			var module = new hxc.HxcRuntime.HxcModule(owner);
			var parts = name.split('.');
			var shortName = parts.pop();
			module.pack = parts.length == 0 ? null : parts.join('.');
			var cls = new hxc.HxcRuntime.HxcClass({name:shortName, params:{}, meta:[], isPrivate:false,
				extend:null, implement:[], fields:[], isExtern:false}, module);
			script = HxcRuntime.instantiate(cls, [], base);
		}
		if(script == null) return;
		if(eventTarget != null && eventTarget != script)
		{
			var children = addedModules.get(eventTarget);
			if(children == null) addedModules.set(eventTarget, children = []);
			if(!children.contains(script)) children.push(script);
			moduleMods.set(script, moduleMods.get(eventTarget));
		}
		registerModule(script);
	}

	public static function sortModules():Void modules.sort(moduleOrder);

	static function sessionModule(cls:HxcClass):HxcInstance
	{
		var key = cls.module.path + '#' + cls.name;
		var module = sessionModules.get(key);
		if(module != null)
		{
			HxcRuntime.classes.set(cls.name, module.cls);
			return module;
		}

		module = HxcRuntime.instantiate(cls, [cls.name]);
		if(module == null || module.base == null) return null;
		sessionModules.set(key, module);
		pendingModuleCreate.set(module, true);
		return module;
	}

	static function createNewModules(?created:Array<HxcInstance>):Void
	{
		for (module in modules)
		{
			var base:Module = cast module.base;
			if(base.active && wantsState(base) && pendingModuleCreate.remove(module))
			{
				callEvent(module, new ScriptEvent(ScriptEventType.CREATE));
				if(created != null) created.push(module);
			}
		}
	}

	public static function clearModuleCache():Void
	{
		missedStateChange = [];
		globalModulesByMod.clear();
		scriptFiles.clear();
		hxc.HxcPatches.forget();
		hxc.HxcMerge.clear();
		#if MODS_ALLOWED
		pendingBase = null;
		baseSources = null;
		#if lime_cffi ModFonts.clearCache(); #end
		#end
		addedModules = new haxe.ds.ObjectMap();
		var previous = sessionModules;
		sessionModules = [];
		pendingModuleCreate = new haxe.ds.ObjectMap();
		modules = [];
		for (module in previous)
			callEvent(module, new ScriptEvent(ScriptEventType.DESTROY));
	}

	// Flixel resolves embedded font assets. The V-Slice scripts also pass paths on disk.
	static function scriptBitmapFont(_:Dynamic, source:Dynamic, data:Dynamic):flixel.graphics.frames.FlxBitmapFont
	{
		if(Std.isOfType(source, String) && !openfl.utils.Assets.exists(source, IMAGE))
			source = funkin.Assets.getBitmapData(source);
		if(Std.isOfType(data, String) && !openfl.utils.Assets.exists(data))
		{
			var path:String = data;
			if(path.indexOf('\n') < 0 && path.indexOf('<') < 0 && path.indexOf('=') < 0)
				data = funkin.Assets.getBytes(path);
		}
		if(source == null || data == null) return flixel.graphics.frames.FlxBitmapFont.getDefaultFont();
		return flixel.graphics.frames.FlxBitmapFont.fromAngelCode(cast source, cast data);
	}

	// A tween of something that isn't there closes the game on flixel ("The object does not have the property..."), from inside
	// of its own update, where nothing of a script can be caught. Scripts ask for those when the engine's version of something
	// doesn't have what V-Slice's has (or doesn't have the thing at all): what can't be tweened is left out, and told on the log
	static function safeTween(_:Dynamic, object:Dynamic, values:Dynamic, ?duration:Dynamic, ?options:Dynamic):FlxTween
	{
		var time:Float = (duration != null && Std.isOfType(duration, Float)) ? duration : 1;
		var kept:Dynamic = {};
		var count:Int = 0;

		if(values != null && Reflect.isObject(values))
		{
			for (path in Reflect.fields(values))
			{
				var target:Dynamic = object;
				var parts:Array<String> = path.split('.');
				var field:String = parts.pop();
				for (part in parts)
				{
					target = (target != null) ? Reflect.getProperty(target, part) : null;
					if(target == null || !Reflect.isObject(target))
					{
						target = null;
						break;
					}
				}

				var current:Dynamic = (target != null) ? Reflect.getProperty(target, field) : null;
				if(current != null && Std.isOfType(current, Float) && !Math.isNaN(current))
				{
					Reflect.setField(kept, path, Reflect.field(values, path));
					count++;
				}
				else
				{
					var what:String = (object == null) ? 'something that does not exist here' : Type.getClassName(Type.getClass(object));
					if(what == null) what = Std.string(object);
					warn('A tween of "$path" was asked for $what, which has none: that part of it was left out', true);
				}
			}
		}

		// (what the script does when it's over still has to happen)
		if(count < 1) return FlxTween.num(0, 1, time, options);
		return FlxTween.tween(object, kept, time, options);
	}

	/**
	 * The mod a script's object is from, null if it's from none (the engine's own content).
	 */
	public static function modOf(script:HxcInstance):String
	{
		return (script != null && script.cls != null) ? getScriptMod(script.cls) : null;
	}

	static function clear():Void
	{
		HxcRuntime.resting = null;
		scriptModCache.clear();
		funkin.modding.CppiaScripts.reset();
		kindStyles = [];
		funkin.data.story.level.LevelRegistry.instance.clearCache();
		songScripts = [];
		pendingSongClasses = null;
		searchedSongs = [];
		active = false;
		modulesOnly = false;
		modules = [];
		songEvents = [];
		chartSongEvents = [];
		noteKinds = [];
		madeNoteKinds = [];
		songScript = null;
		stageScript = null;
		characterScripts = [];
		offStageCharacters = [];
		characterClasses = null;
		pendingHit = null;
		if(facade != null) facade.endCutscenes();
		facade = null;
		funkin.play.PlayState.instance = null;
		moduleMods = new haxe.ds.ObjectMap();
		scriptedPlayers = null;
		overrideGuards = new haxe.ds.ObjectMap();
		animationSignals = new haxe.ds.ObjectMap();
		SongSequence.clearAll();
		skipSongEnd = false;

		// what scripts leave on the classes that aren't made again with them
		funkin.play.GameOverSubState.reset();
		funkin.play.PauseSubState.reset();
		funkin.play.cutscene.VideoCutscene.reset();
		funkin.play.Countdown.reset(); //(the note style its countdown was shown with is the last song's)
		mappedStep = mappedBeat = mappedMeasure = null;
		funkin.Conductor.reset();
	}

	/**
	 * Set when something ends the song for good (`endSong(true)`, the end of a video that plays after it):
	 * scripts already had their say about it, they aren't asked again.
	 */
	public static var skipSongEnd:Bool = false;

	// The stage and characters of the song that was left, for the modules on the next try (see start())
	static var lastSong:Array<Dynamic> = null;

	// What the stage's script changed when it was told the countdown starts (see start()), and those values when the song was left
	static var countdownFields:Map<String, Bool> = [];
	static var keptStageFields:{cls:String, values:Map<String, Dynamic>} = null;

	static function songObjects():Array<Dynamic>
	{
		var stage = (active && facade != null) ? facade.currentStage : null;
		if(stage == null) return null;
		return [stage, stage.getBoyfriend(), stage.getDad(), stage.getGirlfriend()];
	}

	// What the last try's stage and characters are on this one
	static function sameAsLastSong():haxe.ds.ObjectMap<Dynamic, Dynamic>
	{
		var now = songObjects();
		if(lastSong == null || now == null) return null;
		var swap = new haxe.ds.ObjectMap<Dynamic, Dynamic>();
		for (i in 0...lastSong.length)
			if(lastSong[i] != null && now[i] != null && lastSong[i] != now[i]) swap.set(lastSong[i], now[i]);
		return swap;
	}

	/**
	 * Called when PlayState is destroyed.
	 */
	public static function destroy():Void
	{
		lastSong = songObjects();
		keptStageFields = null;
		if(active && stageScript != null && stageScript.cls != null && countdownFields.keys().hasNext())
		{
			var now:Map<String, Dynamic> = stageScript.plainFields();
			var kept:Map<String, Dynamic> = [];
			for (name in countdownFields.keys())
				if(now.exists(name)) kept.set(name, now.get(name));
			keptStageFields = {cls: stageScript.cls.name, values: kept};
		}
		countdownFields = [];

		// PlayState.performCleanup() in V-Slice sends DESTROY to modules before the song's sprites are destroyed.
		if(active) dispatch(new ScriptEvent(ScriptEventType.DESTROY), !facade.needsReset);

		// Another song comes next (a retry, Story Mode's next song): the modules are told the state changes, like when a menu comes
		// next. They're told it's done (STATE_CHANGE_END) once the song is made, and they set what they keep of a song back when it
		// begins: Sonic.exe's ring mechanic stays on otherwise, and isn't made again on the new song (only on V-Slice is the retry the
		// same song, with its rings still there). Which state comes is only known once it's made
		if(active && modules.length > 0)
		{
			var leaving:Array<HxcInstance> = modules.copy();
			var added = @:privateAccess facade.addedByScripts;
			FlxG.signals.preStateCreate.addOnce(function(next:flixel.FlxState)
			{
				// A module can leave its optional HUD in fields when the next song has that option off.
				// Only release sprites it added to the song and that Flixel actually destroyed.
				for (module in leaving)
					module.releaseDestroyedSongSprites(added);
				// (a menu tells its own modules, see `dispatchToModules()`: the ones of the song that aren't the menu's are told with them)
				if(!Std.isOfType(next, states.PlayState) && !Std.isOfType(next, states.LoadingState))
				{
					for (module in leaving) if(!missedStateChange.contains(module)) missedStateChange.push(module);
					return;
				}
				for (module in missedStateChange) if(!leaving.contains(module)) leaving.push(module);
				missedStateChange = [];
				HxcRuntime.quietErrors = true; //(what they let go of was the last song's, gone with it)
				for (module in leaving)
				{
					var base:Module = cast module.base;
					if(base == null || !base.active) continue;
					try callEvent(module, new StateChangeScriptEvent(ScriptEventType.STATE_CHANGE_BEGIN, next, true)) catch(e:Dynamic) {}
				}
				HxcRuntime.quietErrors = false;
			});
		}

		// (V-Slice kills the stage as the song is left, stage scripts clean up after themselves there)
		if(active && stageScript != null && stageScript.hasMethod('kill')) stageScript.call('kill');

		clear();
		game = null;
		HxcRuntime.clear();
	}

	// ------------------------------------------------------------------------------------------
	// Events
	// ------------------------------------------------------------------------------------------

	/**
	 * Sends an event to every script, in the order V-Slice does: modules, song, song events, note kinds, stage and characters.
	 * Events about a note only go to the note kind of that note.
	 */
	public static function dispatch(event:ScriptEvent, toModules:Bool = true):Void
	{
		if(!active || event == null) return;

		// (with Play as Opponent, the receptors scripts get are the ones of the note's side: see funkin.play.PlayState.playerStrumline)
		if(!funkin.play.PlayState.noteSides && game != null && game.playAsOpponent && Std.isOfType(event, NoteScriptEvent))
		{
			funkin.play.PlayState.noteSides = true;
			try dispatch(event, toModules)
			catch(e:Dynamic)
			{
				funkin.play.PlayState.noteSides = false;
				throw e;
			}
			funkin.play.PlayState.noteSides = false;
			return;
		}

		if(toModules) dispatchToModules(event);
		callEvent(songScript, event);

		for (songEvent in chartSongEvents)
			callEvent(songEvent, event);

		if(Std.isOfType(event, NoteScriptEvent))
		{
			var note:NoteSprite = cast(event, NoteScriptEvent).note;
			if(note != null && note.kind != null) callEvent(noteKinds.get(note.kind), event);
		}
		else
		{
			for (kind in noteKinds)
				callEvent(kind, event);
		}

		callEvent(stageScript, event);

		// then the dialogue being shown, its script if it has one, like on V-Slice
		if(game != null && game.conversation != null) tellObject(game.conversation, event);

		// (0.9 Preview 5: what happens to a queue of cutscenes, to the queue itself, after the scripts above could cancel it)
		if(facade != null && @:privateAccess facade._cutscenePlayer != null && Std.isOfType(event, CutsceneQueueScriptEvent))
			@:privateAccess facade._cutscenePlayer.callEvent(event);

		// (0.9: and the cutscene it's playing. What happens to a cutscene it's told by itself, see funkin.play.cutscene.Cutscene)
		if(facade != null && @:privateAccess facade._cutscenePlayer != null && !Std.isOfType(event, CutsceneScriptEvent) && !Std.isOfType(event, DialogueScriptEvent))
		{
			var cutscene:funkin.play.cutscene.Cutscene = @:privateAccess facade._cutscenePlayer.currentCutscene;
			if(cutscene != null && cutscene.exists) cutscene.receive(event);
		}

		tellCharacters(event);
	}

	// The characters: the opponent, the player and Girlfriend, then the rest, in V-Slice's order
	static function tellCharacters(event:ScriptEvent):Void
	{
		if(game != null)
		{
			callMainCharacter(game.dad, event);
			if(game.boyfriend != game.dad) callMainCharacter(game.boyfriend, event);
			if(game.gf != game.dad && game.gf != game.boyfriend) callMainCharacter(game.gf, event);
		}
		for (character in characterScripts)
		{
			if(offStageCharacters.contains(character)) continue;
			var base:Dynamic = character.base;
			if(game != null && base != null && (base == game.dad || base == game.boyfriend || base == game.gf)) continue;
			callEvent(character, event);
		}
	}

	// V-Slice's order of the modules: by their priority, the ones with the same one by their id
	static function moduleOrder(a:HxcInstance, b:HxcInstance):Int
	{
		var first:Module = cast a.base;
		var second:Module = cast b.base;
		if(first.priority != second.priority) return first.priority - second.priority;
		// (V-Slice's SortUtil.alphabetically: not telling capitals apart. Here capitals went first, and a mod's "ChangeCharacterModule"
		// was told the song starts over before another one's "change-character-handler", which is first on V-Slice: it destroyed
		// the characters the other one puts back right after)
		var firstId:String = Std.string(first.moduleId).toUpperCase();
		var secondId:String = Std.string(second.moduleId).toUpperCase();
		return firstId == secondId ? 0 : (firstId > secondId ? 1 : -1);
	}

	static function dispatchCustomEvent(event:funkin.modding.events.ScriptEvent.CustomEventScriptEvent):Void dispatch(event);

	// The modules of the last song a menu doesn't have, which still have to hear the state changed: on V-Slice every module hears of
	// every one. A module of the same name in two mods is one module on V-Slice, the last mod's; the menus here use that one, and a
	// song the one of its own mod. That one heard of no state change until the next song: what it made for a song (a black screen,
	// the lyrics' text) was let go with the song, and it still had it as made, then used it (Spooky Mix's modules, also in another mod)
	static var missedStateChange:Array<HxcInstance> = [];

	static final OPENING_EVENTS:Array<String> = [ScriptEventType.STATE_CREATE, ScriptEventType.STATE_CHANGE_BEGIN, ScriptEventType.STATE_CHANGE_END,
		ScriptEventType.SUBSTATE_OPEN_BEGIN, ScriptEventType.SUBSTATE_OPEN_END];

	/**
	 * What `PlayState.instance` is for the scripts being told the results screen opens or closes: on V-Slice it's a substate over the
	 * song, which is still there. Here the song is gone by then, this has what it was. Null at any other time.
	 */
	public static var playUnderResults(default, null):Dynamic = null;
	static var lastPlay:Dynamic = null;

	/**
	 * Keeps what was played for the results screen that's about to open (see `playUnderResults`).
	 */
	public static function rememberPlay(from:states.PlayState, songId:String, difficultyId:String, variationId:String):Void
	{
		var song:backend.Song.SwagSong = states.PlayState.SONG;
		var play:funkin.play.PlayState = facade;
		var chart:Dynamic = (play != null) ? play.currentChart : null;
		if(chart == null) chart = {
			songName: song.song,
			difficulty: difficultyId,
			variation: variationId,
			stage: states.PlayState.curStage,
			scrollSpeed: song.speed,
			characters: {player: song.player1, opponent: song.player2, girlfriend: song.gfVersion, instrumental: '', altInstrumentals: []}
		};
		var stage:String = states.PlayState.curStage;
		lastPlay = {
			currentSong: (play != null && play.currentSong != null) ? (play.currentSong:Dynamic) : {id: songId, songName: song.song, variation: variationId},
			currentChart: chart,
			currentDifficulty: (play != null) ? play.currentDifficulty : difficultyId,
			previousDifficulty: (play != null) ? play.currentDifficulty : difficultyId,
			currentVariation: (play != null) ? play.currentVariation : variationId,
			currentInstrumental: (play != null) ? play.currentInstrumental : '',
			currentStageId: stage,
			isChartingMode: states.PlayState.chartingMode,
			isPracticeMode: from.practiceMode,
			isBotPlayMode: from.cpuControlled,
			isMinimalMode: false,
			isPlaytestResults: false,
			isInCutscene: false,
			isInCountdown: false,
			isGameOverState: false,
			isPlayerDying: false,
			isGamePaused: true,
			isSubState: false,
			isSongEnd: true,
			initialized: true,
			songScore: from.songScore,
			health: from.health,
			playbackRate: from.playbackRate,
			deathCounter: states.PlayState.deathCounter,
			startTimestamp: 0,
			subState: null
		};
	}

	static final SUBSTATE_EVENTS:Array<String> = [ScriptEventType.SUBSTATE_OPEN_BEGIN, ScriptEventType.SUBSTATE_OPEN_END,
		ScriptEventType.SUBSTATE_CLOSE_BEGIN, ScriptEventType.SUBSTATE_CLOSE_END];

	public static function dispatchToModules(event:ScriptEvent):Void
	{
		if(lastPlay == null || playUnderResults != null || !SUBSTATE_EVENTS.contains(event.type) || !Std.isOfType(menuState, states.ResultsState))
		{
			tellModules(event);
			return;
		}

		lastPlay.subState = menuState;
		playUnderResults = lastPlay;
		try tellModules(event)
		catch(e:Dynamic)
		{
			playUnderResults = null;
			throw e;
		}
		playUnderResults = null;
	}

	static function tellModules(event:ScriptEvent):Void
	{
		for (module in modules)
		{
			var base:Module = cast module.base;
			if(!base.active) continue;
			// ScriptedBase's two default update callbacks are empty. Keep native
			// subclasses and compiled modules on the normal dispatch path.
			if(event.type == ScriptEventType.UPDATE && module.cls.compiled == null && Type.getClass(base) == Module
				&& !module.hasMethod('onUpdate') && !module.hasMethod('onScriptEvent')) continue;
			if(!wantsState(base, event)) continue;
			if(changesTitle(module) && event.type != ScriptEventType.STATE_CHANGE_BEGIN)
			{
				tellTitle(module, event);
				continue;
			}
			if(OPENING_EVENTS.contains(event.type) && menuState != null && holdsMenu(module)) tellHeld(module, event);
			else callEvent(module, event);
		}
		if(event.type == ScriptEventType.STATE_CHANGE_BEGIN && missedStateChange.length > 0)
		{
			var missed:Array<HxcInstance> = missedStateChange;
			missedStateChange = [];
			HxcRuntime.quietErrors = true; //(what they let go of was the last song's, gone with it)
			for (module in missed)
			{
				var base:Module = cast module.base;
				if(modules.contains(module) || base == null || !base.active || !wantsState(base, event)) continue;
				try callEvent(module, event) catch(e:Dynamic) {}
			}
			HxcRuntime.quietErrors = false;
		}
		if(event.type == ScriptEventType.STATE_CHANGE_BEGIN || event.type == ScriptEventType.STATE_CHANGE_END)
			StepLog.finishBatch();
	}

	// Modules can ask to only be told about what happens on one state, by its class
	static function wantsState(module:Module, ?event:ScriptEvent):Bool
	{
		var wanted:Dynamic = module.state;
		if(wanted == null) return true;
		var state = FlxG.state;
		// V-Slice delivers Freeplay events to its parent MainMenuState too. Here
		// the parent isn't on screen, so its regular updates would target the wrong UI.
		if(wanted == states.MainMenuState && state == menuState && Std.isOfType(state, states.FreeplayStateVslice))
			return event == null || Std.isOfType(event, CapsuleScriptEvent) || Std.isOfType(event, FreeplayScriptEvent)
				|| (Std.isOfType(event, SubStateScriptEvent) && cast(event, SubStateScriptEvent).targetState == state);
		return matchesState(state, wanted) || (state != null && matchesState(state.subState, wanted));
	}

	static function matchesState(state:Dynamic, wanted:Dynamic):Bool
	{
		if(state == null) return false;
		if(Std.isOfType(wanted, HxcClass))
		{
			var scripted = HxcRuntime.getInstance(state);
			var expected:HxcClass = cast wanted;
			return scripted != null && scripted.cls.name == expected.name && scripted.cls.module.path == expected.module.path;
		}
		if(!Std.isOfType(wanted, Class)) return false;
		var actual = Type.getClass(state);
		return actual == wanted || actual == HxcRuntime.standInTypes.get(Type.getClassName(wanted));
	}

	// The events that happen a few times per song are written down before each script gets them:
	// if one of them makes the game stop answering, the last line of "last_steps.txt" says which
	static var firstUpdate:Bool = true;
	// If a script asked for another screen when it was told the song starts over (see `load()`'s end)
	static var resetOnRetry:Bool = false;

	static var stepEvents:Array<String> = ['CREATE', 'DESTROY', 'COUNTDOWN_START', 'COUNTDOWN_END', 'SONG_START', 'SONG_END', 'SONG_RETRY', 'SONG_LOADED', 'GAME_OVER',
		'STATE_CHANGE_BEGIN', 'STATE_CHANGE_END'];

	// The script an event is being given to right now (see `isBeingTold()`)
	static var eventTarget:HxcInstance = null;

	/**
	 * If the engine is giving an event to the script of a character right now: a character's `onNoteHit()` called that way only says
	 * the character may sing (PlayState has it sing after), called by another script it sings at once, like on V-Slice.
	 */
	public static function isBeingTold(char:Character):Bool
		return eventTarget != null && char != null && eventTarget == HxcRuntime.getInstance(char);

	static function callEvent(target:HxcInstance, event:ScriptEvent):Void
	{
		if(target == null) return;

		if(stepEvents.contains(event.type)) StepLog.add(target.cls.name + ': ' + event.type,
			event.type == ScriptEventType.STATE_CHANGE_BEGIN || event.type == ScriptEventType.STATE_CHANGE_END);

		// on the menus each module finds the files of its own mod. On a song, the scripts of a mod that isn't the song's (one made for
		// every song) find their mod's files after the song's mod's
		#if MODS_ALLOWED
		var owner:String = (menuState != null) ? moduleMods.get(target) : null;
		var oldMod:String = Mods.currentModDirectory;
		if(owner != null) Mods.currentModDirectory = owner;
		var helper:String = (menuState == null) ? otherModOf(target) : null;
		var oldHelper:String = Paths.scriptModDirectory;
		if(helper != null) Paths.scriptModDirectory = helper;
		#end

		var began:Float = FrameProfile.enabled ? haxe.Timer.stamp() : 0;
		var previousTarget:HxcInstance = eventTarget;
		eventTarget = target;
		callEventHandler(target, 'onScriptEvent', event);
		if(event.shouldPropagate)
		{
			var callback:String = ScriptEventType.callbacks.get(event.type);
			if(callback != null) callEventHandler(target, callback, event);
		}
		eventTarget = previousTarget;
		if(FrameProfile.enabled) FrameProfile.since('      ' + target.cls.name + ': ' + event.type, began); //(--perf: which script costs)

		#if MODS_ALLOWED
		if(owner != null) Mods.currentModDirectory = oldMod;
		if(helper != null) Paths.scriptModDirectory = oldHelper;
		#end
	}

	static function callEventHandler(target:HxcInstance, name:String, event:ScriptEvent):Void
	{
		if(game == null || (event.type != ScriptEventType.PAUSE && event.type != ScriptEventType.GAME_OVER))
		{
			target.call(name, [event]);
			return;
		}
		var playing = game;
		var canceled = event.eventCanceled;
		var propagate = event.shouldPropagate;
		var dead = playing.isDead;
		var update = playing.persistentUpdate;
		var draw = playing.persistentDraw;
		var sub = playing.subState;
		var requested = @:privateAccess playing._requestedSubState;
		var before = HxcRuntime.errorCount;
		target.call(name, [event]);
		if(HxcRuntime.errorCount != before)
		{
			// Preserve other handlers' decisions and any screen already requested by this one.
			if(game != playing || playing.subState != sub || @:privateAccess playing._requestedSubState != requested) return;
			@:privateAccess event.eventCanceled = canceled;
			@:privateAccess event.shouldPropagate = propagate;
			playing.isDead = dead;
			playing.persistentUpdate = update;
			playing.persistentDraw = draw;
		}
	}

	#if flxanimate
	/*
	 * The images `stamp()` draws atlas characters on, kept for each sprite and size. A script stamping a character on every double note
	 * (Vs Impostor's trails) made a new image each time, the size of the character: on phones making it and sending it to the graphics
	 * card took a few hundred milliseconds, a stutter on every double note. A character has a few poses, so after the first of each one
	 * the image is reused (it's drawn on the graphics card, cleared first). They go with the song.
	 */
	static var stampGraphics:haxe.ds.ObjectMap<FlxSprite, Map<Int, flixel.graphics.FlxGraphic>> = new haxe.ds.ObjectMap();
	static var stampGraphicsOf:Dynamic = null;

	static function stampGraphic(target:FlxSprite, wide:Int, tall:Int):flixel.graphics.FlxGraphic
	{
		if(stampGraphicsOf != FlxG.state)
		{
			for (sizes in stampGraphics)
				for (graphic in sizes)
					if(graphic != null && !graphic.isDestroyed && graphic.useCount <= 0) graphic.destroy();
			stampGraphics = new haxe.ds.ObjectMap();
			stampGraphicsOf = FlxG.state;
		}
		var sizes:Map<Int, flixel.graphics.FlxGraphic> = stampGraphics.get(target);
		if(sizes == null)
		{
			sizes = [];
			stampGraphics.set(target, sizes);
		}
		var size:Int = wide * 100000 + tall;
		var graphic:flixel.graphics.FlxGraphic = sizes.get(size);
		if(graphic == null || graphic.isDestroyed || graphic.bitmap == null)
		{
			graphic = FlxG.bitmap.create(wide, tall, 0x00000000, true);
			graphic.destroyOnNoUse = false; //(kept while another of its sizes is shown)
			sizes.set(size, graphic);
		}
		return graphic;
	}
	#end

	/**
	 * Tells the scripts about something PlayState is telling to Psych's own scripts.
	 * Returns true if a script cancelled it, for the callbacks that can stop what's about to happen.
	 */
	public static function onCallback(name:String, args:Array<Dynamic>):Bool
	{
		if(!active) return false;
		if(!FrameProfile.enabled) return callbackOf(name, args);
		// (with --perf: the time the scripts take on each callback, a part of its own inside the part of the frame it's in)
		var began:Float = haxe.Timer.stamp();
		var stopped:Bool = callbackOf(name, args);
		FrameProfile.since('    v-slice scripts: ' + name, began);
		return stopped;
	}

	static var mappedStep:Null<Int>;
	static var mappedBeat:Null<Int>;
	static var mappedMeasure:Null<Int>;

	static function updateMappedTime():Void
	{
		var clock = funkin.Conductor.instance;
		if(!clock.hasSongMap || !@:privateAccess game.startedCountdown || game.paused) return;
		var step = clock.currentStep;
		var beat = clock.currentBeat;
		var measure = clock.currentMeasure;
		if(step != mappedStep)
		{
			mappedStep = step;
			funkin.Conductor.dispatchSongStep();
			dispatch(new SongTimeScriptEvent(ScriptEventType.SONG_STEP_HIT, beat, step));
		}
		if(beat != mappedBeat)
		{
			mappedBeat = beat;
			danceExtras(beat);
			funkin.Conductor.dispatchSongBeat();
			dispatch(new SongTimeScriptEvent(ScriptEventType.SONG_BEAT_HIT, beat, step));
		}
		if(measure != mappedMeasure)
		{
			mappedMeasure = measure;
			funkin.Conductor.dispatchSongMeasure();
		}
	}

	// The last step of the countdown the scripts were told about, 0 when the song's first one was
	static inline final ATLAS_OWNER:String = '__atlasOwner'; //(the character a texture atlas' `anim` was given to scripts as the one of)

	static var countdownStep:Null<Int>;

	/**
	 * The steps and beats of before the song, up to its first one (0): V-Slice's clock goes through them on the countdown, and its scripts
	 * are told about them like the rest. Psych's steps start on 1: what a script did on the step 0 (an intro's black screen fading out)
	 * never happened. The songs with their own time map are told all of theirs by `updateMappedTime()`.
	 */
	static function updateCountdownTime(starting:Bool = false):Void
	{
		if(countdownStep != null && countdownStep >= 0) return;

		var clock = funkin.Conductor.instance;
		if(clock.hasSongMap || !@:privateAccess game.startedCountdown || game.paused) return;

		var step:Int = clock.currentStep;
		if(countdownStep == null)
		{
			// (the one the countdown starts on isn't told, and a song that starts in its middle has none of these)
			if(step != 0)
			{
				countdownStep = step;
				return;
			}
		}
		else if(starting || step > 0) step = 0; //(a slow frame doesn't leave the first step out)
		if(step == countdownStep) return;

		var beat:Int = Math.floor(step / 4);
		var newBeat:Bool = countdownStep == null || beat != Math.floor(countdownStep / 4);
		countdownStep = step;
		funkin.Conductor.dispatchSongStep();
		dispatch(new SongTimeScriptEvent(ScriptEventType.SONG_STEP_HIT, beat, step));
		if(!newBeat) return;
		danceExtras(beat);
		funkin.Conductor.dispatchSongBeat();
		dispatch(new SongTimeScriptEvent(ScriptEventType.SONG_BEAT_HIT, beat, step));
	}

	static function callbackOf(name:String, args:Array<Dynamic>):Bool
	{
		if(args == null) args = [];

		switch(name)
		{
			case 'onUpdate':
				if(firstUpdate) StepLog.add('First update of the song');
				updateMappedTime();
				updateCountdownTime();
				SongSequence.updateAll();
				// Do this before mods attach their notes and hold covers to the receptors.
				if(ClientPrefs.data.middleScroll) funkin.play.notes.Strumline.keepMiddleLanes(game);
				// (online, what scripts take while the other player holds a long note is their "health drain" for a computer
				// opponent, on top of what each of that player's hits already costs: given back, see PlayState.opponentNoteHit())
				var healthBefore:Float = game.health;
				dispatch(new UpdateScriptEvent(args[0]));
				// (0.9's custom events going on, after the update like there)
				if(facade != null) facade.customEvents.update(funkin.Conductor.instance.songPosition, dispatchCustomEvent);
				dispatchHoldHits();
				// (V-Slice's stage is a group updated with the song: a stage script's own update() runs every frame)
				if(stageScript != null && stageScript.hasMethod('update')) stageScript.call('update', [args[0]]);
				if(game.otherSideHolding() && game.health < healthBefore) game.health = healthBefore;
				sectionFocusEvents();
				if(firstUpdate)
				{
					firstUpdate = false;
					StepLog.add('First update done');
				}

			case 'onCreatePost':
				StepLog.add('The song was created');
				dispatchToModules(new ScriptEvent(ScriptEventType.STATE_CREATE));

			case 'onStepHit':
				if(funkin.Conductor.instance.hasSongMap) return false;
				funkin.Conductor.dispatchSongStep();
				dispatch(new SongTimeScriptEvent(ScriptEventType.SONG_STEP_HIT, game.curBeat, game.curStep));

			case 'onSectionHit':
				if(funkin.Conductor.instance.hasSongMap) return false;
				funkin.Conductor.dispatchSongMeasure();

			case 'onBeatHit':
				if(funkin.Conductor.instance.hasSongMap) return false;
				//(the zooms on the beat are PlayState's, see funkin.play.PlayState.cameraZoomRate)
				danceExtras(game.curBeat);
				funkin.Conductor.dispatchSongBeat();
				dispatch(new SongTimeScriptEvent(ScriptEventType.SONG_BEAT_HIT, game.curBeat, game.curStep));

			case 'onStartCountdown':
				// (started by `PlayState.startSong()` because a script cancelled it: it's not asked about again)
				if(countdownForced) return false;
				// (0.9: the song's cutscenes of before the countdown play first, then it's started again)
				if(facade != null && @:privateAccess facade._cutscenePlayer != null && facade.cutscenePlayer.canPlayQueue(funkin.play.song.Song.SongState.Starting))
				{
					var playState:funkin.play.PlayState = facade;
					facade.cutscenePlayer.startAutoPlayQueue(funkin.play.song.Song.SongState.Starting, function() playState.startCountdown());
					return true;
				}
				var before:Map<String, Dynamic> = (stageScript != null) ? stageScript.plainFields() : null;
				var stopped:Bool = cancelable(new CountdownScriptEvent(ScriptEventType.COUNTDOWN_START, 'BEFORE'));
				// (only when the script called it off, to play something first: that it did is what has to be remembered. One that just makes
				// its characters and videos then, and writes down that they're made, has to make them again with the new stage: the
				// stage found none of its own on a retry, and stopped with an error)
				if(stopped && before != null && stageScript != null)
					for (name => value in stageScript.plainFields())
						if(!before.exists(name) || before.get(name) != value) countdownFields.set(name, true);
				return stopped;

			case 'onCountdownStarted':
				// the receptors exist now
				facade.playerStrumline.apply();
				facade.opponentStrumline.apply();

				// V-Slice shows the HUD when the countdown starts: its cutscenes hide it and count on this to bring it back
				if(game.camHUD != null) game.camHUD.visible = true;

			case 'onCountdownSkipped':
				// (see PlayState.countdownSkipped(). Not when a script started the song itself: it cancelled the countdown)
				if(countdownForced) return false;
				dispatch(new CountdownScriptEvent(ScriptEventType.COUNTDOWN_END, 'AFTER', false));

			case 'onCountdownTick':
				var counter:Int = args[1];
				if(counter >= 4) dispatch(new CountdownScriptEvent(ScriptEventType.COUNTDOWN_END, 'AFTER', false));
				else dispatch(new CountdownScriptEvent(ScriptEventType.COUNTDOWN_STEP, ['THREE', 'TWO', 'ONE', 'GO'][counter], false));

			case 'onSongStart':
				updateCountdownTime(true); //(V-Slice's clock gets to the first step right before the song starts)
				if(!modulesOnly && facade != null) facade.assignSongSubtitles();
				dispatch(new ScriptEvent(ScriptEventType.SONG_START));
				if(refreshOnSongStart)
				{
					refreshOnSongStart = false;
					if(facade != null) facade.refresh();
				}

			case 'onEndSong':
				if(skipSongEnd)
				{
					skipSongEnd = false;
					return false;
				}
				if(cancelable(new ScriptEvent(ScriptEventType.SONG_END, true))) return true;
				// (0.9: the song's cutscenes of its end play first, then it ends)
				if(facade != null && @:privateAccess facade._cutscenePlayer != null && facade.cutscenePlayer.canPlayQueue(funkin.play.song.Song.SongState.Ending))
				{
					var playState:funkin.play.PlayState = facade;
					playState.songEndCutscene = true;
					facade.cutscenePlayer.startAutoPlayQueue(funkin.play.song.Song.SongState.Ending, function()
					{
						playState.songEndCutscene = false;
						playState.endSong(true);
					});
					return true;
				}
				return false;

			case 'onPause':
				return cancelable(new PauseScriptEvent(false));

			case 'onResume':
				dispatch(new ScriptEvent(ScriptEventType.RESUME));

			case 'onGameOver':
				if(cancelable(new ScriptEvent(ScriptEventType.GAME_OVER, true))) return true;
				facade.cancelAllCameraTweens(); //the camera is the game over's from here on

			case 'onSpawnNote':
				var note:Note = Std.downcast(args[0], Note);
				if(note == null) return false;

				// notes of a side that was hidden don't show up either, and the ones of a faded group come in as faded as it is
				(note.mustPress ? facade.chartPlayerStrumline : facade.chartOpponentStrumline).noteSpawned(note);
				if(!note.isSustainNote)
				{
					// A replacement line can already forward its own signal to the PlayState.
					var line = note.mustPress ? facade.chartPlayerStrumline : facade.chartOpponentStrumline;
					if(!line.onNoteIncoming.has(facade.onStrumlineNoteIncoming))
						dispatch(new NoteScriptEvent(ScriptEventType.NOTE_INCOMING, NoteSprite.get(note), 0, 0, false));
					if(facade != null) (note.mustPress ? facade.chartPlayerStrumline : facade.chartOpponentStrumline).onNoteIncoming.dispatch(NoteSprite.get(note));
				}

			case 'goodNoteHitPre', 'opponentNoteHitPre':
				return onNoteHitPre(name, Std.downcast(args[0], Note));

			case 'goodNoteHit', 'opponentNoteHit':
				onNoteHitPost(Std.downcast(args[0], Note));

		}
		return false;
	}

	/**
	 * What V-Slice scripts made of the last press with nothing to hit (see `onGhostMiss()`): its health and score, and if its sound
	 * and the miss animation are played. Null when there were none, or they didn't hear of it.
	 */
	static var ghostMissResult:{health:Float, score:Float, sound:Bool, anim:Bool} = null;

	public static function takeGhostMissResult():{health:Float, score:Float, sound:Bool, anim:Bool}
	{
		var result = ghostMissResult;
		ghostMissResult = null;
		return result;
	}

	/**
	 * A press of a note key with nothing to hit in its direction, before it counts. V-Slice tells its scripts of every one
	 * (`onNoteGhostMiss`), and they can call it off (true: no penalty, no sound, no animation) or change what it costs.
	 */
	public static function onGhostMiss(direction:Int, healthChange:Float, scoreChange:Float):Bool
	{
		ghostMissResult = null;
		if(!active || game == null) return false;

		var possible:Bool = false; //(if there was a note to hit in another direction)
		for (note in game.notes.members)
			if(note != null && note.playable && note.canBeHit && !note.wasGoodHit && !note.tooLate && !note.isSustainNote)
			{
				possible = true;
				break;
			}

		var event:GhostMissNoteScriptEvent = new GhostMissNoteScriptEvent(direction, possible, healthChange, scoreChange);
		// (Ghost Tapping on: it isn't a mistake, and songs, stages and modules only punish it: rings lost, a screen full of pixels... The
		// characters are still told, which is how the ones of Blazin' throw a punch)
		if(ClientPrefs.data.ghostTapping)
		{
			playerEvent(() -> tellCharacters(event));
			return false;
		}
		playerEvent(() -> dispatch(event));
		if(event.eventCanceled) return true;

		ghostMissResult = {health: event.healthChange, score: event.scoreChange, sound: event.playSound, anim: event.playAnim};
		return false;
	}

	// An event about the player's own notes: the health scripts change in it is the player's, Play as Opponent or not (as in
	// Lua's noteMiss, see funkin.play.PlayState.health)
	static function playerEvent(send:Void->Void):Void
	{
		var before:Bool = game.healthForPlayer;
		game.healthForPlayer = true;
		try
		{
			send();
		}
		catch(e:Dynamic)
		{
			game.healthForPlayer = before;
			throw e;
		}
		game.healthForPlayer = before;
	}

	static function cancelable(event:ScriptEvent):Bool
	{
		dispatch(event);
		return event.eventCanceled;
	}

	// ------------------------------------------------------------------------------------------
	// Notes
	// ------------------------------------------------------------------------------------------

	// Before PlayState does anything about a note being hit. Scripts can change what the hit is worth, or cancel it
	/**
	 * The note a script can't take away right now (`Strumline.killNote()`): one the one playing is hitting, see `onNoteHitPre()`.
	 */
	public static var protectedNote(default, null):Note = null;

	// ------------------------------------------------------------------------------------------
	// Patches on V-Slice's strumline (see hxc.HxcPatches)
	// ------------------------------------------------------------------------------------------

	static inline final STRUMLINE:String = 'funkin.play.notes.Strumline';

	/** A note was hit: `light` lights its receptor up, which is what `Strumline.hitNote()` does that a patch on it can leave out. */
	public static function patchedHit(note:Note, light:Void->Void):Void
	{
		var slot = (active && !note.isSustainNote) ? hxc.HxcPatches.find(STRUMLINE, 'hitNote') : null;
		var side = (slot != null) ? funkin.play.notes.Strumline.ofNote(note) : null;
		if(side == null)
		{
			light();
			return;
		}
		// (the engine takes the note away itself, after this)
		var before:Note = protectedNote;
		protectedNote = note;
		hxc.HxcPatches.run(slot, side, [NoteSprite.get(note), true], function(_)
		{
			light();
			return null;
		});
		protectedNote = before;
	}

	/** A long note is being held: its cover shows up, unless a patch on `Strumline.playNoteHoldCover()` leaves it out. */
	public static function patchedCover(note:Note, show:Void->Void):Void
	{
		var slot = active ? hxc.HxcPatches.find(STRUMLINE, 'playNoteHoldCover') : null;
		var head:Note = note.isSustainNote ? note.parent : note;
		var side = (slot != null && head != null && head.tail.length > 0) ? funkin.play.notes.Strumline.ofNote(head) : null;
		if(side == null)
		{
			show();
			return;
		}
		// (once for the whole long note, like V-Slice: here each of its pieces asks for it)
		var shown:Null<Bool> = head.extraData.get('vsliceCoverShown');
		if(shown == null)
		{
			shown = false;
			hxc.HxcPatches.run(slot, side, [funkin.play.notes.SustainTrail.get(head)], function(_)
			{
				shown = true;
				return null;
			});
			head.extraData.set('vsliceCoverShown', shown);
		}
		if(shown) show();
	}

	// If a patch has the notes of each side staying where they are this frame: the opponent's, the player's
	public static var notesHeld(default, null):Array<Bool> = [false, false];

	/** The notes are about to be moved, `Strumline.updateNotes()` of both sides. Null when nothing is on it. */
	public static function beforeNotes():Array<polymod.patch.PatchState>
	{
		notesHeld[0] = notesHeld[1] = false;
		var slot = (active && facade != null) ? hxc.HxcPatches.find(STRUMLINE, 'updateNotes') : null;
		if(slot == null) return null;
		var states:Array<polymod.patch.PatchState> = [for (side in [facade.chartOpponentStrumline, facade.chartPlayerStrumline]) if(side != null) hxc.HxcPatches.begin(slot, side, [])];
		if(states.length == 2) for (index => state in states) notesHeld[index] = state.skip;
		return states;
	}

	public static function afterNotes(states:Array<polymod.patch.PatchState>):Void
	{
		for (state in states) hxc.HxcPatches.end(state);
	}

	static function onNoteHitPre(callback:String, note:Note):Bool
	{
		if(note == null) return false;

		// The character PlayState gives the note to, and the side of the song it's on (the player's or the opponent's)
		var playerSide:Bool = note.mustPress;
		var psychChar:Character = note.gfNote ? game.gf : (playerSide ? game.boyfriend : game.dad);

		// holds aren't a hit of their own on V-Slice: they go with their note, if a script cancelled its hit nothing holds it either
		if(note.isSustainNote)
		{
			if(note.parent != null && note.parent.extraData.exists('vsliceCancelled')) return true;

			// (the others that are singing it keep at it, PlayState only knows about its own: and not even that one when the note
			// was sung by its script instead, which is what `noAnimation` means on a note that came through here)
			for (other in stageCharacters())
			{
				var held:Bool = (other == psychChar) ? note.noAnimation : singsSide(other, playerSide);
				if(held && other.getAnimationName() != null && other.getAnimationName().startsWith('sing'))
					other.holdTimer = 0;
			}
			return false;
		}

		// (with "Play as Opponent" the one playing is hitting the opponent's notes)
		var byPlayer:Bool = note.playable && !game.cpuControlled; //(Bot Play's hits are told like V-Slice's: no score)
		var sprite:NoteSprite = NoteSprite.get(note);

		var event:HitNoteScriptEvent;
		var score:Float = 0;
		if(byPlayer)
		{
			// (late is positive, like on V-Slice: scripts that show it said "early" for the late ones)
			var hitDiff:Float = Conductor.songPosition - note.strumTime - ClientPrefs.data.ratingOffset;
			var rating:Rating = Conductor.judgeNote(game.ratingsData, Math.abs(hitDiff) / game.playbackRate);
			score = rating.score;
			event = new HitNoteScriptEvent(sprite, note.hitHealth, score, rating.name, false, game.combo + 1, Std.int(hitDiff), rating.noteSplash && !note.noteSplashData.disabled);
		}
		else event = new HitNoteScriptEvent(sprite, 0, 0, 'perfect', false, 0);

		// Note kinds can have their own singing animations: "singLEFT-(suffix)"
		var char:Character = psychChar;
		var kind:NoteKind = (note.noteType != null) ? getNoteKind(note.noteType) : null;
		if(kind != null)
		{
			var suffix:String = kind.suffix;
			if(suffix != null && suffix.length > 0 && char != null && char.hasAnimation(game.singAnimations[note.noteData % game.singAnimations.length] + '-$suffix'))
				note.animSuffix = '-$suffix';
		}

		// On V-Slice the characters sing on their own `onNoteHit()`, which their scripts replace to do something else with some notes.
		// Here it's PlayState that makes them sing, so it has to know if the script of who's singing let it happen
		var everyone:Array<Character> = stageCharacters();
		for (other in everyone)
		{
			var base:BaseCharacter = scriptBase(other);
			if(base != null) base.sang = false;
		}

		// With Play as Opponent the one playing hits the notes V-Slice always gives to the computer, and scripts call off the computer's
		// hits to have them sung another way (by another character: Schwiftying's "gfsing" notes, which it also takes away). For the one
		// playing, those are still hits (rating, health, the receptor's confirm, the long note to hold): only the singing is the script's
		var playedForComputer:Bool = note.playable && game.playAsOpponent && !note.mustPress; //(Bot Play's too: it plays that side)
		if(playedForComputer) protectedNote = note;
		note.extraData.remove(SUNG);
		var before:Note = toldNote; //(a script can hit another note on its own `onNoteHit()`)
		toldNote = note;
		if(note.playable) playerEvent(() -> dispatch(event));
		else dispatch(event);
		toldNote = before;
		protectedNote = null;
		if(event.eventCanceled && playedForComputer)
		{
			note.noAnimation = true;
			for (piece in note.tail) piece.noAnimation = true;
		}
		else if(event.eventCanceled)
		{
			// A script that calls off the hit and hits the note itself (`Strumline.hitNote()`, its own scoring): PlayState does nothing
			// about the hit, but the note was hit, and its long note is held like V-Slice's (VS Vamp's songs with the blood note)
			if(note.extraData.exists('vsliceHitByScript'))
			{
				note.wasGoodHit = true;
				return true;
			}
			note.extraData.set('vsliceCancelled', true);
			return true;
		}
		note.extraData.remove('vsliceCancelled');

		// On V-Slice a note is sung by every character that's on its side at the moment ("bf" for the player's notes, "dad" for the
		// opponent's), whoever they are: songs with more than two singers pass the notes around by changing who's what.
		// PlayState only knows the song's own player and opponent, so it's told to leave the note alone when it isn't theirs to sing,
		// and the others are made to sing here
		// (nor when a script kept it from singing, see `Character.animationBlocked()`)
		var singName:String = game.singAnimations[note.noteData % game.singAnimations.length] + note.animSuffix;
		if(char != null && (!letToSing(char, 'onNoteHit', true) || (!note.gfNote && !singsSide(char, playerSide)) || char.animationBlocked(singName)))
		{
			note.noAnimation = true;
			for (piece in note.tail)
				piece.noAnimation = true;
		}
		else if(char != null && !note.noAnimation && !note.gfNote && singsOwnWay(char))
		{
			note.noAnimation = true;
			for (piece in note.tail)
				piece.noAnimation = true;
			if(!alreadySang(char, note)) singOwnWay(char, event);
		}

		for (other in everyone)
			if(letToSing(other, 'onNoteHit', true)) girlfriendReacts(other, event);

		// (a Girlfriend's note, Psych's "GF Sing" or a Girlfriend section, is only hers: the one on that side sang along with her)
		for (other in everyone)
		{
			if(note.gfNote || other == char || !singsSide(other, playerSide) || !letToSing(other, 'onNoteHit', true) || alreadySang(other, note)) continue;

			if(singsOwnWay(other))
			{
				singOwnWay(other, event);
				continue;
			}
			other.playSingAnimation(note.noteData % game.singAnimations.length, false, note.animSuffix);
			other.holdTimer = 0;
		}

		if(byPlayer)
		{
			if(event.healthChange != note.hitHealth) note.hitHealth = event.healthChange;
			if(!event.doesNotesplash) note.noteSplashData.disabled = true;
			pendingHit = {note: note, event: event, score: score};
		}
		return false;
	}

	// After PlayState gave the hit its score and combo, what the scripts changed about those is applied on top
	static function onNoteHitPost(note:Note):Void
	{
		if(pendingHit == null || pendingHit.note != note) return;

		var event:HitNoteScriptEvent = pendingHit.event;
		var changed:Bool = false;
		if(event.score != pendingHit.score)
		{
			game.songScore += Std.int(event.score - pendingHit.score);
			changed = true;
		}
		if(event.isComboBreak && game.combo != 0)
		{
			game.combo = 0;
			changed = true;
		}
		if(changed) game.updateScore(false, false);
		pendingHit = null;
	}

	static var heldNow:Array<Note> = [];

	/**
	 * 0.9: every frame a hold is being held (its note was hit and it still has some left), the scripts are told
	 * (`onNoteHoldHit`), on both sides. Cancelling it lets go of the player's hold, which is then dropped like any other.
	 * PlayState gives the health and score of the hold's pieces itself, so the event has none of its own.
	 */
	static function dispatchHoldHits():Void
	{
		if(game == null || game.notes == null) return;
		heldNow.resize(0);
		for (piece in game.notes.members)
		{
			if(piece == null || !piece.alive || !piece.isSustainNote || piece.wasGoodHit) continue;
			var head:Note = piece.parent;
			if(head == null || !head.wasGoodHit || heldNow.contains(head)) continue;
			if(head.extraData.exists('vsliceDropped') || head.extraData.exists('vsliceCancelled')) continue;
			heldNow.push(head);
		}
		for (head in heldNow)
		{
			var event:HoldNoteScriptEvent = new HoldNoteScriptEvent(ScriptEventType.NOTE_HOLD_HIT, NoteSprite.get(head), 0, 0, false,
				head.playable ? game.combo : 0, true);
			if(head.playable) playerEvent(() -> dispatch(event));
			else dispatch(event);
			if(event.eventCanceled && head.playable)
				for (piece in head.tail)
					if(piece != null && !piece.wasGoodHit) piece.blockHit = true;
		}
		heldNow.resize(0);
	}

	/**
	 * Called by PlayState before a note counts as missed, returns true if a script cancelled the miss.
	 */
	public static function onNoteMiss(note:Note):Bool
	{
		if(!active || note == null) return false;

		// A piece of a hold that got away: the hold was let go of. Scripts are told once for each hold
		if(note.isSustainNote)
		{
			var head:Note = (note.parent != null) ? note.parent : note;
			if(head.wasGoodHit && !head.extraData.exists('vsliceDropped')) //(a hold whose first note was missed was never held)
			{
				head.extraData.set('vsliceDropped', true);
				var drop:HoldNoteScriptEvent = new HoldNoteScriptEvent(ScriptEventType.NOTE_HOLD_DROP, NoteSprite.get(head), -note.missHealth, 0, true, game.combo);
				if(head.playable) playerEvent(() -> dispatch(drop));
				else dispatch(drop);
				if(!drop.eventCanceled && head.playable && !head.gfNote)
					for (other in stageCharacters()) if(isGirlfriend(other)) comboLost(other, drop.comboCount);
			}
			return false;
		}

		for (other in stageCharacters())
		{
			var base:BaseCharacter = scriptBase(other);
			if(base != null) base.missed = false;
		}

		var event:NoteScriptEvent = new NoteScriptEvent(ScriptEventType.NOTE_MISS, NoteSprite.get(note), -note.missHealth, game.combo, true);
		note.extraData.remove(SUNG);
		var before:Note = toldNote;
		toldNote = note;
		if(note.playable) playerEvent(() -> dispatch(event));
		else dispatch(event);
		toldNote = before;
		if(event.eventCanceled) return true;
		for (other in stageCharacters())
			if(letToSing(other, 'onNoteMiss', false)) girlfriendReacts(other, event, true);

		if(event.healthChange != -note.missHealth) note.missHealth = -event.healthChange;
		return false;
	}

	// ------------------------------------------------------------------------------------------
	// Who sings
	// ------------------------------------------------------------------------------------------

	/**
	 * Every character on the stage: the three of the song and the ones scripts put there.
	 */
	public static function stageCharacters():Array<Character>
	{
		var list:Array<Character> = [];
		if(game == null) return list;

		for (char in [game.boyfriend, game.dad, game.gf])
			if(char != null && !list.contains(char)) list.push(char);

		if(facade != null && facade.currentStage != null)
			for (char in facade.currentStage.extraCharacters)
				if(char != null && char.exists && !list.contains(char)) list.push(char);
		return list;
	}

	// The side of the song a character is on: "bf" sings the player's notes and "dad" the opponent's.
	// (the song's own player and opponent are that until a script says otherwise: a character swapped in the middle of a song starts as nothing)
	static function singsSide(char:Character, playerSide:Bool):Bool
	{
		if(char == null) return false;

		var type:String = char.characterType;
		if(type == null || type == 'other')
		{
			if(char == game.boyfriend) type = 'bf';
			else if(char == game.dad) type = 'dad';
		}
		return playerSide ? (type == 'bf') : (type == 'dad');
	}

	static function scriptBase(char:Character):BaseCharacter
	{
		var script:HxcInstance = (char != null) ? HxcRuntime.getInstance(char) : null;
		return (script != null) ? Std.downcast(script.mixin, BaseCharacter) : null;
	}

	// If the character's script left the note to be sung (or missed) the usual way: the ones with their own `onNoteHit()` do it
	// by calling `super.onNoteHit(event)`, and skip that when they play something of their own
	static function letToSing(char:Character, method:String, hit:Bool):Bool
	{
		var script:HxcInstance = (char != null) ? HxcRuntime.getInstance(char) : null;
		var base:BaseCharacter = (script != null) ? Std.downcast(script.mixin, BaseCharacter) : null;
		if(base == null || !script.hasOwn(method)) return true;
		return hit ? base.sang : base.missed;
	}

	// The note whose hit or miss the scripts are being told about, and the characters that sang it meanwhile (on the note's `extraData`)
	static var toldNote:Note = null;
	static inline final SUNG:String = 'vsliceSungBy';

	/**
	 * A character whose script is being told of a note's hit (or miss) got to V-Slice's own `onNoteHit()`: it sings the note now, like
	 * there, where the script can change something for that note alone, call `super.onNoteHit(event)` and put it back (an animation the
	 * chart names for one note), or play something over it right after. PlayState doesn't sing it again, see `alreadySang()`.
	 * The notes Psych has its own way for are left to PlayState.
	 */
	public static function singNow(char:Character, event:NoteScriptEvent, miss:Bool = false):Void
	{
		var note:Note = toldNote;
		if(note == null || char == null || event == null || event.eventCanceled || event.note == null || event.note.note != note) return;
		if(isGirlfriend(char))
		{
			girlfriendReacts(char, event, miss); //(before what her script does after its `super.onNoteHit(event)`, like there)
			return;
		}
		if(note.gfNote || !singsSide(char, note.mustPress) || !objects.ExtraCharacter.mainSings(note) || alreadySang(char, note)) return;
		if(miss ? (note.noMissAnimation || !char.hasMissAnimations) : (note.noAnimation || note.hitCausesMiss || note.noteType == 'Hey!')) return;

		var sung:Array<Character> = note.extraData.get(SUNG);
		if(sung == null) note.extraData.set(SUNG, sung = []);
		sung.push(char);

		if(!miss && singsOwnWay(char))
		{
			singOwnWay(char, cast event);
			return;
		}
		char.playSingAnimation(backend.ExtraKeys.animShape(note.noteData), miss, note.animSuffix);
		char.holdTimer = 0;
	}

	// (whoever has that place on the song: not the Girlfriend that's the opponent, as in Tutorial)
	static function isGirlfriend(char:Character):Bool
	{
		if(char == null) return false;
		var type:String = char.characterType;
		if(type == null || type == 'other') return char == game.gf && char != game.dad && char != game.boyfriend;
		return type == 'gf';
	}

	/**
	 * V-Slice's Girlfriend (and Nene) and the combo of the one playing: she cheers when it gets to a number she has a "combo" animation
	 * for ("combo50"), and has a "drop" one for the ones that are lost. (V-Slice loses the combo on a "Bad" and a "Shit" too. Here they
	 * don't break it, and there's nothing for her to be sad about, unless a script has the hit break it)
	 */
	static function girlfriendReacts(char:Character, event:NoteScriptEvent, miss:Bool = false):Void
	{
		if(!isGirlfriend(char) || event == null || event.eventCanceled || event.note == null) return;
		var note:Note = event.note.note;
		if(note == null || !note.playable || note.gfNote || note.isSustainNote || alreadySang(char, note)) return;

		if(!miss)
		{
			var hit:HitNoteScriptEvent = Std.downcast(event, HitNoteScriptEvent);
			var kind:NoteKind = (note.noteType != null) ? getNoteKind(note.noteType) : null;
			if(hit == null || note.hitCausesMiss || (kind != null && kind.noanim)) return;
			var good:Bool = (hit.judgement == 'sick' || hit.judgement == 'good');
			if(!good && !hit.isComboBreak) return;
			miss = !good;
		}

		var told:Array<Character> = note.extraData.get(SUNG);
		if(told == null) note.extraData.set(SUNG, told = []);
		told.push(char);

		if(miss) comboLost(char, event.comboCount);
		else if(!callOverride(char, 'playComboAnimation', [event.comboCount])) char.playComboAnimation(event.comboCount);
	}

	static function comboLost(char:Character, combo:Int):Void
	{
		if(!callOverride(char, 'playComboDropAnimation', [combo])) char.playComboDropAnimation(combo);
	}

	/**
	 * If a character sang the note (or its miss) when its script was told about it, see `singNow()`. A piece of a long note is sung with
	 * its first one: not again when the script gave that one another animation than the one it would play (`name`).
	 */
	public static function alreadySang(char:Character, note:Note, ?name:String):Bool
	{
		if(note == null || char == null) return false;
		var head:Note = (note.isSustainNote && note.parent != null) ? note.parent : note;
		var sung:Array<Character> = head.extraData.get(SUNG);
		if(sung == null || !sung.contains(char)) return false;
		return head == note || name == null || char.getAnimationName() != name;
	}

	/**
	 * If a character sings the notes it hits its own way: its script has 0.9's `playNoteSingAnimation()`, which V-Slice's characters
	 * sing every hit with (a compiled one's plays an animation a note's kind names). Then that's what sings the note, not PlayState.
	 */
	static function singsOwnWay(char:Character):Bool
	{
		var script:HxcInstance = (char != null) ? HxcRuntime.getInstance(char) : null;
		return script != null && script.mixin != null && script.hasOwn('playNoteSingAnimation');
	}

	static function singOwnWay(char:Character, event:HitNoteScriptEvent):Void
	{
		var script:HxcInstance = HxcRuntime.getInstance(char);
		if(script != null && event.note != null) script.call('playNoteSingAnimation', [event.note.noteData, event.judgement, event.comboCount]);
	}

	/**
	 * Runs what the engine's object does itself for that function, without sending it to the object's script (see `callOverride()`):
	 * for what a compiled character's `super.dance()` and the like reach, which is the character's own.
	 */
	public static function runOwn(object:Dynamic, name:String, run:Void->Void):Void
	{
		var running:Array<String> = overrideGuards.get(object);
		if(running == null)
		{
			running = [];
			overrideGuards.set(object, running);
		}
		if(running.contains(name))
		{
			run();
			return;
		}
		running.push(name);
		try run()
		catch(e:Dynamic)
		{
			running.remove(name);
			throw e;
		}
		running.remove(name);
	}

	/**
	 * Called by PlayState when the player misses (a note, or a key pressed with nothing to hit), with the character it would play the
	 * animation of. Returns that character, or null if it isn't the one missing: on V-Slice it's whoever is singing the player's side.
	 * The side being played: the opponent's with "Play as Opponent" on, or online for the one playing the opponent (who sang the
	 * missed note is whoever sings its side of the chart, the miss animation is theirs).
	 */
	public static function missCharacters(char:Character, direction:Int, note:Note):Character
	{
		if(!active || game == null) return char;

		var playerSide:Bool = (note != null) ? note.mustPress : !game.playAsOpponent;

		var method:String = (note != null) ? 'onNoteMiss' : 'onNoteGhostMiss';
		var suffix:String = (note != null && note.animSuffix != null) ? note.animSuffix : '';
		var gfNote:Bool = (note != null && note.gfNote) || char == game.gf;

		for (other in stageCharacters())
		{
			if((note != null && note.gfNote) || other == char || !singsSide(other, playerSide)) continue; //(hers only, see onNoteHitPre())
			if(note != null && (!letToSing(other, method, false) || (!note.isSustainNote && alreadySang(other, note)))) continue;

			other.playSingAnimation(direction, true, suffix);
		}

		if(char == null) return null;
		if(note != null && !letToSing(char, method, false)) return null;
		return (gfNote || singsSide(char, playerSide)) ? char : null;
	}

	// The characters scripts added dance to the beat like the others, PlayState only makes its own do it
	static function danceExtras(beat:Int):Void
	{
		if(facade == null || facade.currentStage == null) return;

		for (char in facade.currentStage.extraCharacters)
		{
			if(char == null || !char.exists || !char.active || char.skipDance || char.danceEveryNumBeats < 1) continue;
			if(beat % char.danceEveryNumBeats != 0 || char.stunned || !char.canDanceOnBeat()) continue;

			// (V-Slice's rule: not over the singing, and not over something else that's still playing)
			var current:String = char.getCurrentAnimation();
			if(current.startsWith('sing')) continue;
			if(!current.startsWith('dance') && !current.startsWith('idle') && current.length > 0 && !char.isAnimationNull() && !char.isAnimationFinished()) continue;

			char.dance();
		}
	}

	// ------------------------------------------------------------------------------------------
	// Song events
	// ------------------------------------------------------------------------------------------

	// An event of a converted chart as V-Slice scripts know it. The ones Psych has no version of keep their values as JSON on the first value
	// The values the events of the song being played have on its V-Slice chart, by the kind of event (see `PolymodCompat.getChart()`)
	static var chartEventValues:Map<String, Array<{t:Float, v:Dynamic}>> = null;
	static var chartEventsSong:Dynamic = null;

	// The value an event has on the chart, as it's written there: the event at that time of that kind (Psych's has the note offset)
	static function chartEventValue(name:String, time:Float, value1:String, value2:String):{value:Dynamic}
	{
		var song:backend.Song.SwagSong = states.PlayState.SONG;
		if(song == null || song.vslice == null || song.vslice.eventValues == null) return null;

		if(chartEventsSong != song.vslice)
		{
			chartEventsSong = song.vslice;
			chartEventValues = [];
			var list:Array<Dynamic> = song.vslice.eventValues;
			for (event in list)
			{
				if(event == null || event.e == null) continue;
				var kind:String = Std.string(event.e);
				if(!chartEventValues.exists(kind)) chartEventValues.set(kind, []);
				chartEventValues.get(kind).push({t: (event.t != null) ? event.t : 0, v: event.v});
			}
		}

		var found:Array<{t:Float, v:Dynamic}> = chartEventValues.get(name);
		if(found == null) return null;

		// the ones at that time (more than one of a kind can be at the same time: a "change character" for each side), the one whose
		// values are the ones Psych's event got from it when there's more than one (see `VSliceConvert.convertEvent()`)
		var atTime:Array<{t:Float, v:Dynamic}> = [];
		for (offset in [ClientPrefs.data.noteOffset, 0])
		{
			for (event in found)
				if(Math.abs(event.t - (time - offset)) < 2)
					atTime.push(event);
			if(atTime.length > 0) break;
		}
		if(atTime.length < 1) return null;
		if(atTime.length == 1) return {value: atTime[0].v};

		for (event in atTime)
			if(sameEventValues(event.v, value1, value2))
				return {value: event.v};
		return {value: atTime[0].v};
	}

	// If a value of the chart is the one an event of Psych has as its two texts
	static function sameEventValues(value:Dynamic, value1:String, value2:String):Bool
	{
		if(value1 == null) value1 = '';
		if(value2 == null) value2 = '';
		if(value == null) return value1.length < 1 && value2.length < 1;
		if(Std.isOfType(value, String)) return value == value1;

		// Psych's own events kept on the chart: their two values
		var fields:Array<String> = Reflect.isObject(value) ? Reflect.fields(value) : [];
		if(fields.contains('value1') && fields.length <= 2)
			return Std.string(value.value1) == value1 && Std.string((value.value2 != null) ? value.value2 : '') == value2;

		// the ones converted to Psych's own ("Play Animation" has the animation first, "Change Scroll Speed" the speed)
		if(fields.contains('anim') && fields.contains('target'))
			return Std.string(value.anim) == value1 && VSliceConvert.animationTarget(value.target) == value2;
		if(fields.contains('scroll')) return Std.parseFloat(Std.string(value.scroll)) == Std.parseFloat(value1);

		// the rest: written whole on the first text
		try
		{
			return haxe.Json.stringify(value) == value1 || haxe.Json.stringify(value) == haxe.Json.stringify(haxe.Json.parse(value1));
		}
		catch(e:Dynamic) {}
		return false;
	}

	static function makeEventData(name:String, value1:String, value2:String, time:Float):SongEventData
	{
		// the event as it is on the chart, when it's one of the chart's (by V-Slice's name for the ones Psych has under another)
		var kind:String = switch(name)
		{
			case 'Play Animation': 'PlayAnimation';
			case 'Change Scroll Speed': 'ScrollSpeed';
			default: name;
		}
		var original:{value:Dynamic} = chartEventValue(kind, time, value1, value2);
		if(original != null) return new SongEventData(time, kind, original.value);

		// (what `VSliceConvert.convertEvent()` turns into an event of Psych)
		if(name == 'Play Animation')
			return new SongEventData(time, 'PlayAnimation', {target: (value2 != null && value2.length > 0) ? value2 : 'dad', anim: value1, force: true});

		var value:Dynamic = null;
		if(value1 != null && value1.length > 0)
		{
			try
			{
				value = Json.parse(value1);
			}
			catch(e:Dynamic)
			{
				value = value1;
			}
		}
		return new SongEventData(time, name, value);
	}

	/**
	 * Called by PlayState with an event of the chart, before it does anything about it. Returns true if a script cancelled the event.
	 */
	public static function onChartEvent(name:String, value1:String, value2:String, time:Float):Bool
	{
		ownChartEvent = false;
		if(!active || name == null || states.PlayState.SONG == null || states.PlayState.SONG.vslice == null) return false;

		var data:SongEventData = makeEventData(name, value1, value2, time);
		var event:SongEventScriptEvent = new SongEventScriptEvent(data);
		dispatch(event);
		if(event.eventCanceled) return true;

		// (the others are Psych's own to do: the ones it has, and the ones V-Slice's are turned into when the chart is loaded)
		if(data.eventKind == name)
		{
			var handled:Bool = (songEvents.get(data.eventKind) != null || OWN_EVENTS.contains(data.eventKind));
			handleSongEvent(data);
			ownChartEvent = handled;
		}
		// (Psych's has one speed for both sides and no ease: the chart's own event says which side it's for)
		else if(data.eventKind == 'ScrollSpeed' && data.value != null && Reflect.hasField(data.value, 'scroll'))
		{
			// (another speed was given to it on the chart editor, not saved yet)
			var scroll:Float = Std.parseFloat(value1);
			var before:Float = Std.parseFloat(Std.string(data.value.scroll));
			if(data.getBool('absolute') == true) before /= states.PlayState.SONG.speed;
			if(!Math.isNaN(scroll) && Math.abs(scroll - before) > 0.001)
			{
				var edited:Dynamic = Reflect.copy(data.value);
				edited.scroll = scroll;
				edited.absolute = false;
				data = new SongEventData(time, 'ScrollSpeed', edited);
			}
			handleSongEvent(data);
			ownChartEvent = true;
		}
		return false;
	}

	/**
	 * If V-Slice's "PlayAnimation" event being done (Psych's "Play Animation" here) doesn't ask to be "force"d: the character plays it like
	 * any other animation, and the next one can take its place. Psych's holds the character until it's done, which one that loops never
	 * is: a fighter hit by an event spun through the punches and the hits of the next seconds, until an event of his own.
	 */
	public static function playsUnforced(value1:String, value2:String, time:Float):Bool
	{
		if(!active || states.PlayState.SONG == null || states.PlayState.SONG.vslice == null) return false;

		var original:{value:Dynamic} = chartEventValue('PlayAnimation', time, value1, value2);
		return original != null && original.value != null && Reflect.isObject(original.value) && original.value.force != true;
	}

	// (the arguments V-Slice gives to each kind of script class when it makes one, which their constructors can ask for:
	// the class' name to a module, "unknown" to the others. Scripts that ignore them have them left out)

	// The events of V-Slice the engine does by itself, when no script of the mod does (see `handleSongEvent()`)
	static final OWN_EVENTS:Array<String> = ['FocusCamera', 'ZoomCamera', 'SetCameraBop', 'SetTargetBopSpeed', 'SetHealthIcon', 'PlayAnimation', 'CustomEvent',
		'BopCameraOnce', 'RenderDistance', 'ScrollVelocity', 'ScrollSpeed'];

	/**
	 * If the event `onChartEvent()` was last called with was done as an event of V-Slice: by a script of the mod, or as one of
	 * the base game's. Psych has events of its own with the same names as some of the mods' ("Change Character") which expect
	 * other things to come with them, and doing its own on top changed the player into a character with no name.
	 */
	public static var ownChartEvent(default, null):Bool = false;

	/**
	 * Does what a song event is supposed to do: runs the script made for it, or one of the events of the base game the engine knows.
	 */
	public static function handleSongEvent(data:SongEventData):Void
	{
		if(!active || data == null) return;

		data.activated = true;

		var scripted:HxcInstance = songEvents.get(data.eventKind);
		if(scripted != null)
		{
			scripted.call('handleEvent', [data]);
			return;
		}
		runBuiltInEvent(data);
	}

	/**
	 * Does one of the base game's events the engine knows ("FocusCamera", "ZoomCamera"...), the way V-Slice's own classes of them do:
	 * where a script that extends one of those (`class MyFocus extends FocusCameraSongEvent`) ends up with `super.handleEvent(data)`.
	 */
	public static function runBuiltInEvent(data:SongEventData):Void
	{
		if(!active || data == null) return;

		switch(data.eventKind)
		{
			case 'FocusCamera': focusCamera(data);
			case 'ZoomCamera': zoomCamera(data);
			case 'ScrollSpeed': new funkin.play.event.ScrollSpeedEvent().handleEvent(data);
			// (0.9's, followed by the scripts on their `onCustomEvent()` while it lasts: see the update of the song)
			case 'CustomEvent': if(facade != null) facade.customEvents.start(data);
			case 'SetCameraBop':
				// (like V-Slice's: what it leaves out goes back to the usual, every 4 beats, on the first, the usual strength)
				var rate:Null<Float> = data.getFloat('rate');
				var offset:Null<Float> = data.getFloat('offset');
				var intensity:Null<Float> = data.getFloat('intensity');
				facade.cameraZoomRate = (rate != null) ? rate : 4;
				facade.cameraZoomRateOffset = (offset != null) ? offset : 0;
				facade.cameraBopIntensity = 1 + 0.015 * ((intensity != null) ? intensity : 1);

			case 'SetTargetBopSpeed':
				// how often a character or a sprite of the stage dances, in beats
				var rate:Null<Float> = data.getFloat('rate');
				if(rate == null) rate = 1;

				var target:String = data.getString('target');
				switch((target != null) ? target : 'boyfriend')
				{
					case 'boyfriend', 'bf', 'player': if(game.boyfriend != null) game.boyfriend.danceEvery = rate;
					case 'dad', 'opponent': if(game.dad != null) game.dad.danceEvery = rate;
					case 'girlfriend', 'gf': if(game.gf != null) game.gf.danceEvery = rate;
					default:
						var prop:Dynamic = (facade != null && facade.currentStage != null) ? facade.currentStage.getNamedProp(target) : null;
						if(Std.isOfType(prop, Character)) cast(prop, Character).danceEvery = rate;
						else if(Std.isOfType(prop, FlxSprite)) game.setPropDanceRate(prop, rate);
				}

			case 'SetHealthIcon':
				// Like V-Slice's: the icon's whole look from the event, what it leaves out going back to the usual (the face icon, scale 1,
				// not pixel, not flipped, no offsets). 0 is the player's, 1 the opponent's, anything else nobody's
				var char:Null<Int> = data.getInt('char');
				if(char == null) char = 0;
				var icon:objects.HealthIcon = switch(char) { case 0: game.iconP1; case 1: game.iconP2; default: null; };
				if(icon != null)
				{
					var id:String = data.getString('id');
					var scale:Null<Float> = data.getFloat('scale');
					var offsetX:Null<Float> = data.getFloat('offsetX');
					var offsetY:Null<Float> = data.getFloat('offsetY');
					icon.configure({
						id: (id != null && id.length > 0) ? id : 'face',
						scale: (scale != null) ? scale : 1,
						isPixel: data.getBool('isPixel') == true,
						flipX: data.getBool('flipX') == true,
						offsets: [(offsetX != null) ? offsetX : 0, (offsetY != null) ? offsetY : 0]
					});
				}

			case 'PlayAnimation':
				// The ones of the characters are Psych's "Play Animation" since the chart was loaded, these are of the stage's
				// sprites (by their name on the stage's file), same as V-Slice's own `PlayAnimationSongEvent`
				var anim:String = data.getString('anim');
				if(anim == null) anim = 'idle';
				var force:Null<Bool> = data.getBool('force');
				if(force == null) force = false;

				var targetName:String = data.getString('target');
				var target:Dynamic = switch((targetName != null) ? targetName : 'boyfriend')
				{
					case 'boyfriend', 'bf', 'player': game.boyfriend;
					case 'dad', 'opponent': game.dad;
					case 'girlfriend', 'gf': game.gf;
					default: (facade != null && facade.currentStage != null) ? facade.currentStage.getNamedProp(targetName) : null;
				}

				var character:Character = Std.downcast(target, Character);
				if(character != null) character.playAnimation(anim, force, force);
				else if(Std.isOfType(target, psychlua.ModchartSprite)) cast(target, psychlua.ModchartSprite).playAnim(anim, force); //(with its offsets)
				else if(target != null && Reflect.isFunction(Reflect.getProperty(target, 'playAnimation'))) Reflect.callMethod(target, Reflect.getProperty(target, 'playAnimation'), [anim, force]);
				else if(target != null && Std.isOfType(target, FlxSprite) && cast(target, FlxSprite).animation != null) cast(target, FlxSprite).animation.play(anim, force);

			case 'BopCameraOnce': if(facade != null) bopCameraOnce(data);

			case 'RenderDistance':
				// (0.9's: how long before its time each note of a strumline comes in, or back to the usual)
				if(facade == null) return;
				var distance:Null<Float> = data.getFloat('distance');
				var useDefault:Bool = (data.getBool('useDefault') == true);
				var strumline:String = data.getString('strumline');
				var lines:Array<funkin.play.notes.Strumline> = switch((strumline != null) ? strumline : 'both')
				{
					case 'player': [facade.playerStrumline];
					case 'opponent': [facade.opponentStrumline];
					default: [facade.playerStrumline, facade.opponentStrumline];
				}
				for (line in lines)
				{
					if(line == null) continue;
					line.useCustomRenderDistance = !useDefault;
					line.customRenderDistanceMs = Math.max(0, (distance != null) ? distance : 1000);
				}

			case 'ScrollVelocity': //(the song's are all read when it starts: see `states.PlayState.velocityLanes`)
		}
	}

	// V-Slice 0.9's "BopCameraOnce": one bop of the cameras it names (`{camGame: 1, camHUD: 0.5}`), or of the game's and the HUD's at
	// the strength it is. The game's adds to its bop multiplier, the others to their zoom, like V-Slice's
	static function bopCameraOnce(data:SongEventData):Void
	{
		var cameras:Map<String, Float> = [];
		function toFloat(value:Dynamic):Float
		{
			if(Std.isOfType(value, String)) return Std.parseFloat(value);
			if(Std.isOfType(value, Float) || Std.isOfType(value, Int)) return value;
			return 1.0;
		}
		if(data.value != null && Reflect.isObject(data.value) && !Std.isOfType(data.value, String))
			for (name in Reflect.fields(data.value)) cameras.set(name, toFloat(Reflect.field(data.value, name)));
		else
			for (name in ['camGame', 'camHUD']) cameras.set(name, toFloat(data.value != null ? data.value : 1.0));

		for (name => intensity in cameras)
		{
			if(Math.isNaN(intensity)) intensity = 1.0;
			var camera:Dynamic = null;
			try
			{
				camera = Reflect.getProperty(facade, name);
			}
			catch(e:Dynamic) {}
			if(camera == null || !Std.isOfType(camera, flixel.FlxCamera)) continue;
			if(camera == facade.camGame) facade.cameraBopMultiplier += facade.cameraBopIntensity * intensity - 1;
			else (camera:flixel.FlxCamera).zoom += facade.hudCameraZoomIntensity * intensity;
		}
	}

	// Like V-Slice's: the function of FlxEase called that, with the direction ("In" when it isn't given) only when the name doesn't end
	// with one already (charts of older versions have "expoOut" and no direction: it was taken for "expoOutIn"). Null when FlxEase has
	// no such function, and the event then does nothing, like on V-Slice
	static function getEase(data:SongEventData):Null<Float->Float>
	{
		var ease:String = data.getString('ease');
		if(ease == null) ease = 'linear';
		if(ease == 'CLASSIC' || ease == 'INSTANT') return FlxEase.linear;

		var direction:String = data.getString('easeDir');
		if(direction == null) direction = 'In';
		var lower:String = ease.toLowerCase(); //(the ending "In", "Out" or "InOut", without a regular expression made each time)
		if(lower.endsWith('in') || lower.endsWith('out') || ease == 'linear') direction = '';

		var found:Dynamic = Reflect.field(FlxEase, ease + direction);
		if(found == null || !Reflect.isFunction(found))
		{
			trace('Invalid ease function: ' + ease + direction);
			return null;
		}
		return found;
	}

	// Seconds an event takes, they're written in steps
	static function getDuration(data:SongEventData):Float
	{
		if(data.getString('ease') == 'INSTANT') return 0;

		var steps:Null<Float> = data.getFloat('duration');
		return ((steps != null) ? steps : 4) * Conductor.stepCrochet / 1000;
	}

	// Points the camera at a character (0 is the player, 1 the opponent, 2 the girlfriend) or at a position (-1), with an offset.
	// From the first one on the camera only moves with these events, the song's sections stop moving it
	// The chart's "FocusCamera" events that only say who to look at are made into the sections' camera, and Psych's sections don't
	// move it once a script put it somewhere (`isCameraOnForcedPos`). On V-Slice the next of these events always moves it: when one
	// is reached with the camera held like that, it's let go and taken to who the event says
	static var plainFocusTimes:Array<Float> = null;
	static var plainFocusChars:Array<Int> = null;
	static var plainFocusValues:Array<Dynamic> = null;
	static var nextPlainFocus:Int = 0;
	static var plainFocusSong:Dynamic = null;

	static function sectionFocusEvents():Void
	{
		if(game == null || states.PlayState.SONG == null) return;

		var song:Dynamic = states.PlayState.SONG;
		if(plainFocusSong != song)
		{
			plainFocusSong = song;
			plainFocusTimes = [];
			plainFocusChars = [];
			plainFocusValues = [];
			nextPlainFocus = 0;

			var list:Array<Dynamic> = (song.vslice != null) ? song.vslice.eventValues : null;
			if(list == null) return;
			var focuses:Array<Dynamic> = [for (event in list) if(event != null && event.e == 'FocusCamera') event];
			for (event in focuses)
				if(!plainFocus(event)) return; //(then all of them are events of their own, done as they are)

			focuses.sort((a, b) -> Reflect.compare(a.t, b.t));
			for (event in focuses)
			{
				plainFocusTimes.push(event.t);
				plainFocusChars.push(Std.int(Std.isOfType(event.v, Float) ? event.v : event.v.char));
				plainFocusValues.push(event.v);
			}
		}

		var position:Float = Conductor.songPosition;
		if(nextPlainFocus > 0 && nextPlainFocus <= plainFocusTimes.length && position < plainFocusTimes[nextPlainFocus - 1])
			nextPlainFocus = 0; //(gone back: a restart, or the song was moved)

		// (on V-Slice each of these is an event the scripts hear of, and can call off: songs that move the camera themselves keep track
		// of who it's on that way (VS Fliqpy's second week). Here they're the sections' camera, which stops moving when a script calls
		// one off, and the script's camera is left where it puts it. Not heard of, it pulled the camera back from the player every frame)
		var reached:Int = -1;
		var calledOff:Bool = false;
		while(nextPlainFocus < plainFocusTimes.length && plainFocusTimes[nextPlainFocus] <= position)
		{
			reached = nextPlainFocus++;
			var event:SongEventScriptEvent = new SongEventScriptEvent(new SongEventData(plainFocusTimes[reached], 'FocusCamera', plainFocusValues[reached]));
			dispatch(event);
			calledOff = event.eventCanceled;
		}
		if(reached < 0) return;
		if(calledOff)
		{
			game.isCameraOnForcedPos = true;
			return;
		}
		if(!game.isCameraOnForcedPos) return;

		if(facade != null) facade.cancelCameraFollowTween();
		game.isCameraOnForcedPos = false;
		switch(plainFocusChars[reached])
		{
			case 1: game.moveCamera(true);
			case 2: if(game.gf != null) game.moveCameraToGirlfriend();
			default: game.moveCamera(false);
		}
	}

	static function plainFocus(event:Dynamic):Bool
	{
		var value:Dynamic = event.v;
		if(Std.isOfType(value, Float)) return value >= 0 && value <= 2;
		if(value == null || !Std.isOfType(value.char, Float) || value.char < 0 || value.char > 2) return false;

		var ease:Dynamic = value.ease;
		var x:Dynamic = value.x;
		var y:Dynamic = value.y;
		return (x == null || x == 0) && (y == null || y == 0) && (ease == null || ease == 'CLASSIC' || ease == '');
	}

	static function focusCamera(data:SongEventData):Void
	{
		var char:Null<Int> = data.getInt('char');
		if(char == null) char = (data.value != null && Std.isOfType(data.value, Float)) ? Std.int(data.value) : 0;

		var offsetX:Null<Float> = data.getFloat('x');
		var offsetY:Null<Float> = data.getFloat('y');
		if(offsetX == null) offsetX = 0;
		if(offsetY == null) offsetY = 0;

		facade.cancelCameraFollowTween();

		// Psych's own functions say where each character's camera goes
		var follow:flixel.FlxObject = game.camFollow;
		var startX:Float = follow.x;
		var startY:Float = follow.y;
		switch(char)
		{
			case 0: game.moveCamera(false);
			case 1: game.moveCamera(true);
			case 2:
				if(game.gf == null) return; //(no girlfriend to look at: V-Slice leaves the camera alone)
				game.moveCameraToGirlfriend();
			default: follow.setPosition(0, 0); //(-1 is a position, and V-Slice takes the ones it doesn't know as one too)
		}
		var targetX:Float = follow.x + offsetX;
		var targetY:Float = follow.y + offsetY;
		game.isCameraOnForcedPos = true;

		var ease:String = data.getString('ease');
		if(ease == 'INSTANT')
		{
			follow.setPosition(targetX, targetY);
			FlxG.camera.snapToTarget();
		}
		else if(ease == null || ease == 'CLASSIC') follow.setPosition(targetX, targetY); //the camera goes there at its usual speed
		else
		{
			follow.setPosition(startX, startY);
			var easing:Null<Float->Float> = getEase(data);
			if(easing != null) facade.tweenCameraToPosition(targetX, targetY, getDuration(data), easing);
		}
	}

	static function zoomCamera(data:SongEventData):Void
	{
		var zoom:Null<Float> = data.getFloat('zoom');
		var mode:String = data.getString('mode');
		var easing:Null<Float->Float> = getEase(data);
		if(easing == null) return;
		facade.tweenCameraZoom((zoom != null) ? zoom : 1, getDuration(data), mode == null || mode == 'direct', easing);
	}

	// ------------------------------------------------------------------------------------------
	// Menus
	// ------------------------------------------------------------------------------------------

	// The menu whose scripts are running, outside of a song. Only the modules run there
	static var menuState:Dynamic = null;
	static var menuIsState:Bool = false;
	static var scriptedSprites:Array<HxcInstance> = [];

	/**
	 * Loads the modules of V-Slice mods for a menu they change, before the menu makes its things.
	 * They're told the menu is being opened, the way V-Slice tells them about a state or a substate.
	 *
	 * @param everyMod 	If the modules of every V-Slice mod that's turned on run, instead of only the ones of the current mod.
	 * @param asState 	If the menu is a state on V-Slice (the main menu, the credits), instead of a substate (the results screen).
	 */
	public static function startMenu(state:Dynamic, everyMod:Bool = true, asState:Bool = false):Void
	{
		// (a song on its way: see `LoadingState.isBusy()`. The menu is about to be left anyway)
		if(states.LoadingState.isBusy()) return;
		if(DirectPlay.has('nomenuscripts')) return;

		clear();
		menuState = state;
		menuIsState = asState;
		titleMod = null;
		if(!Std.isOfType(state, states.ResultsState)) lastPlay = null;
		scriptedSprites = [];

		#if MODS_ALLOWED
		var mods:Array<String> = [];
		if(everyMod)
		{
			for (mod in Mods.parseList().enabled)
				if(PolymodCompat.isPolymod(mod))
					mods.push(mod);
		}
		else if(PolymodCompat.isPolymod(Mods.currentModDirectory)) mods.push(Mods.currentModDirectory);
		// (tests: "--menuscriptmods=A,B" runs only those mods' modules, to see what each one costs)
		if(DirectPlay.has('menuscriptmods'))
		{
			var only:Array<String> = DirectPlay.option('menuscriptmods').split(',');
			mods = [for (mod in mods) if(only.contains(mod)) mod];
		}
		if(mods.length < 1) return;
		#if lime_cffi
		ModFonts.use(mods);
		#end

		var stateName:String = Type.getClassName(Type.getClass(state));
		var start = haxe.Timer.stamp();
		prepareScreenScripts();
		resetLog(MENU_LOG_PATH);
		logHeader = 'Mods: ' + mods.join(', ') + '\n' + 'Menu: $stateName\n' + 'Date: ' + Date.now().toString() + '\n';

		StepLog.add('Loading the scripts of ' + mods.join(', ') + ' for a menu: $stateName');
		hxc.HxcMerge.files = PolymodMerge.scriptFiles(mods);
		loadCompiled(mods);
		if(DirectPlay.has('perf')) trace('MODTIME $stateName startup ${Std.int((haxe.Timer.stamp() - start) * 1000)}ms');
		var scriptStart = haxe.Timer.stamp();

		var oldMod:String = Mods.currentModDirectory;
		for (mod in mods)
		{
			var modStart:Float = haxe.Timer.stamp();

			// (the scripts of all the mods are loaded together for the menus, and mods that were made apart share names of classes
			// all the time: "ChangeCharacterEvent", copied from the same place. That's not a problem of any of them, and on V-Slice
			// the last mod's one is the one that's used just the same)
			Mods.currentModDirectory = mod;
			HxcRuntime.quietReplace = true;
			var loaded:Int = loadModScripts(mod);
			HxcRuntime.quietReplace = false;
			var owned:Array<HxcInstance> = [];
			globalModulesByMod.set(mod, owned);
			var scriptsReady:Float = haxe.Timer.stamp();

			if(loaded < 1 && modFiles(mod).compiled.length < 1) continue;


			var snapshotStart:Float = haxe.Timer.stamp();
			var credits:Array<Dynamic> = CreditsDataHandler.snapshot();
			var snapshotEnd:Float = haxe.Timer.stamp();
			var candidates = HxcRuntime.listSubclasses(Module);
			var searchEnd:Float = haxe.Timer.stamp();

			for (cls in candidates)
			{
				if(getScriptMod(cls) != mod) continue;

				var module = sessionModule(cls);
				if(module == null) continue;
				owned.push(module);
				registerModule(module);
				moduleMods.set(module, mod);
			}
			var collectStart:Float = haxe.Timer.stamp();

			CreditsDataHandler.collect(mod, credits);

			var collectEnd:Float = haxe.Timer.stamp();
			
			var modFinish:Float = haxe.Timer.stamp();
			if(DirectPlay.has('perf') && modFinish - modStart > 0.01)
				trace('MODTIME $mod scripts=${Std.int(1000*(scriptsReady-modStart))}ms lookup=${Std.int(1000*(searchEnd-snapshotEnd))}ms create=${Std.int(1000*(collectStart-searchEnd))}ms total=${Std.int(1000*(modFinish-modStart))}ms');
		}
		Mods.currentModDirectory = oldMod;
		modules.sort(moduleOrder);
		var createStart = haxe.Timer.stamp();
		createNewModules();
		MenuMusic.followPatches();
		var playerStart = haxe.Timer.stamp();

		if(everyMod) applyScriptedPlayers();
		var dispatchStart = haxe.Timer.stamp();

		if(asState) dispatchToModules(new StateChangeScriptEvent(ScriptEventType.STATE_CHANGE_BEGIN, state, true));
		else
		{
			// V-Slice leaves the song before the main menu opens Freeplay. Vortex can go
			// straight to Freeplay, so finish that pending change for the song's modules.
			if(missedStateChange.length > 0 && Std.isOfType(state, states.FreeplayStateVslice))
				dispatchToModules(new StateChangeScriptEvent(ScriptEventType.STATE_CHANGE_BEGIN, null, true));
			if(Std.isOfType(state, states.FreeplayStateVslice)) menuReplaced = tellFreeplayOpens(state);
			else dispatchToModules(new SubStateScriptEvent(ScriptEventType.SUBSTATE_OPEN_BEGIN, state, true));
		}
		if(DirectPlay.has('perf')) trace('MODTIME $stateName scripts=${Std.int(1000*(createStart-scriptStart))}ms onCreate=${Std.int(1000*(playerStart-createStart))}ms players=${Std.int(1000*(dispatchStart-playerStart))}ms dispatch=${Std.int(1000*(haxe.Timer.stamp()-dispatchStart))}ms');
		#end
	}


	/**
	 * If the mod the menus are of (see `Mods.menuMod()`) didn't let the Freeplay that's being made open, right after `startMenu()`:
	 * it has one of its own, that it opens over the main menu.
	 */
	public static var menuReplaced(default, null):Bool = false;

	// The Freeplay the main menu asked about before going to it, and the modules that were told about it then
	static var askedFreeplay:Dynamic = null;
	static var askedModules:Array<HxcInstance> = [];

	/**
	 * Tells the modules of the mod the menus are of that Freeplay is opening while the main menu is still there, like on V-Slice, where it opens
	 * over it. Gives true if one of them cancelled it: it opens a Freeplay of its own instead, and this one isn't gone to.
	 */
	public static function askFreeplay(menu:Dynamic):Bool
	{
		askedFreeplay = menu;
		askedModules = [];
		#if MODS_ALLOWED
		if(menuState == null || modules.length < 1) return false;
		var menusOf:String = Mods.menuMod();
		var event = new SubStateScriptEvent(ScriptEventType.SUBSTATE_OPEN_BEGIN, menu, true);
		for (module in modules.copy())
		{
			var base:Module = cast module.base;
			if(moduleMods.get(module) != menusOf || !base.active || !wantsState(base, event)) continue;
			askedModules.push(module);
			callEvent(module, event);
		}
		return event.eventCanceled;
		#else
		return false;
		#end
	}

	/**
	 * Tells the modules that Freeplay is opening. Only the mod the menus are of can put its own in its place: when another one cancels it, this
	 * Freeplay opens just the same, and what the module wrote down about its own (to open it on the next main menu) is taken back.
	 * It opened by itself when the player went back.
	 */
	static function tellFreeplayOpens(menu:Dynamic):Bool
	{
		var told:Array<HxcInstance> = (askedFreeplay == menu) ? askedModules : [];
		askedFreeplay = null;
		askedModules = [];

		var menusOf:String = #if MODS_ALLOWED Mods.menuMod() #else '' #end;
		var replaced:Bool = false;
		var event = new SubStateScriptEvent(ScriptEventType.SUBSTATE_OPEN_BEGIN, menu, true);
		for (module in modules.copy())
		{
			var base:Module = cast module.base;
			if(told.contains(module) || !base.active || !wantsState(base, event)) continue;

			var before:Map<String, Dynamic> = module.plainFields();
			callEvent(module, event);
			if(!event.eventCanceled) continue;

			if(moduleMods.get(module) == menusOf) replaced = true;
			else module.restoreFields(before);
			event = new SubStateScriptEvent(ScriptEventType.SUBSTATE_OPEN_BEGIN, menu, true);
		}
		return replaced;
	}

	/**
	 * If one of the mod's modules puts a menu of its own in the place of V-Slice's title screen, main menu or Freeplay: the mods the
	 * "Menus From" option has.
	 */
	public static function hasOwnMenus(mod:String):Bool
	{
		#if sys
		for (path in modFiles(mod).source)
		{
			var text:String = '';
			try text = sys.io.File.getContent(path) catch(e:Dynamic) {}
			if(titleScript(text) || switchesMenus(text)) return true;
			if(!text.contains('.cancel()') || !text.contains('switchState')) continue;
			if(text.contains('onSubStateOpenBegin') && text.contains('FreeplayState')) return true;
			if(text.contains('onStateChangeEnd') && (text.contains('TitleState') || text.contains('MainMenuState'))) return true;
		}
		#end
		return false;
	}

	// "mods/<folder>/scripts/...": the folder
	static function modOfPath(path:String):String
	{
		if(path == null) return null;
		var clean:String = path.replace('\\', '/');
		var at:Int = clean.indexOf('mods/');
		if(at < 0) return null;
		var rest:String = clean.substr(at + 5);
		var slash:Int = rest.indexOf('/');
		return (slash > 0) ? rest.substr(0, slash) : null;
	}

	// If the module being told about a menu can't put another screen in its place, and if it asked for one (see `tellHeld()`)
	static var holding:Bool = false;
	static var heldScreen:Bool = false;
	// The mods that did it on the title screen or on the main menu
	static var ownMenuMods:Map<String, Bool> = [];

	/**
	 * Every change of screen asks this first: true leaves it out, it's asked by a module that can't replace the menu that is opening.
	 */
	public static function holdsScreen():Bool
	{
		if(holding) heldScreen = true;
		return holding;
	}

	// With the menus of a mod chosen (or of none), the modules of the others still decorate the engine's menus, but can't open their own
	// in the place of them. The results screen neither, for the mods that have menus of their own: after a song
	// they'd go to those
	static final HELD_MENUS:Array<Dynamic> = [states.TitleState, states.MainMenuState, states.StoryMenuState, states.FreeplayState,
		states.FreeplayStateVslice, states.CreditsState, options.OptionsState];

	static function holdsMenu(module:HxcInstance):Bool
	{
		#if MODS_ALLOWED
		var mod:String = moduleMods.get(module);
		if(mod == null || !Mods.menusChosen() || mod == Mods.menuMod()) return false;
		for (menu in HELD_MENUS)
			if(Std.isOfType(menuState, menu)) return true;
		return Std.isOfType(menuState, states.ResultsState) && (ownMenuMods.exists(mod) || scriptUse(module) & REPLACES_MENUS != 0);
		#else
		return false;
		#end
	}

	// V-Slice's title screen is changed by the modules of every mod at once, each over what the others did to the same logo and
	// Girlfriend. Here it's of one mod at a time: the one the menus are of or, with First Mod, the first to change it
	static var titleMod:String = null;
	static var scriptUses:Map<String, Int> = [];
	static inline final CHANGES_TITLE:Int = 1;
	static inline final REPLACES_MENUS:Int = 2;

	// If a script changes what the title screen has: these are the names of its things
	static function titleScript(text:String):Bool
		return text.contains('TitleState') && ~/\.\s*(logoBl|gfDance|titleText)\b/.match(text);

	static function changesTitle(module:HxcInstance):Bool
	{
		#if (MODS_ALLOWED && sys)
		return Std.isOfType(menuState, states.TitleState) && moduleMods.get(module) != null && scriptUse(module) & CHANGES_TITLE != 0;
		#else
		return false;
		#end
	}

	// What the file of a module does to the menus, read once
	static function scriptUse(module:HxcInstance):Int
	{
		#if sys
		var path:String = (module.cls.module != null) ? module.cls.module.path : null;
		if(path == null) return 0;
		var known:Null<Int> = scriptUses.get(path);
		if(known == null)
		{
			known = 0;
			try
			{
				var text:String = FileSystem.exists(path) ? File.getContent(path) : '';
				if(titleScript(text)) known |= CHANGES_TITLE;
				if(ownMenuScript(text)) known |= REPLACES_MENUS;
			}
			catch(e:Dynamic) {}
			scriptUses.set(path, known);
		}
		return known;
		#else
		return 0;
		#end
	}

	// If a script looks at which menu opened and sends somewhere else
	static function switchesMenus(text:String):Bool
		return text.contains('onStateChangeEnd') && (text.contains('switchState') || text.contains('startOutro'))
			&& ~/(isOfType\(\s*[\w.]+\s*,\s*|[\w.]+\s+is\s+)(TitleState|MainMenuState|StoryMenuState)\b/.match(text);

	// If a script opens a screen of its own in the place of the title screen or the main menu
	static function ownMenuScript(text:String):Bool
		return text.contains('switchState') && text.contains('onStateChangeEnd') && (text.contains('TitleState') || text.contains('MainMenuState'))
			&& ~/targetState\s*,\s*(TitleState|MainMenuState)|targetState\s+is\s+(TitleState|MainMenuState)/.match(text);

	static function tellTitle(module:HxcInstance, event:ScriptEvent):Void
	{
		#if MODS_ALLOWED
		var mod:String = moduleMods.get(module);
		var title:states.TitleState = cast menuState;
		var chosen:String = Mods.menusChosen() ? Mods.menuMod() : titleMod;
		if(chosen != null)
		{
			if(mod != chosen) return;
			title.characterOver(true);
			callEvent(module, event);
			return;
		}

		title.characterOver(true);
		var before:Array<Dynamic> = title.look();
		callEvent(module, event);
		var after:Array<Dynamic> = title.look();
		for (i in 0...before.length)
		{
			if(before[i] == after[i]) continue;
			titleMod = mod;
			StepLog.add('The title screen is of ' + mod);
			return;
		}
		title.characterOver(false);
		#end
	}

	// How a thing of a screen looks, and each thing inside of it (what has the others goes first: hiding a group of sprites hides them)
	static function lookOf(object:flixel.FlxBasic, looks:Array<HeldLook>):Void
	{
		if(object == null) return;
		var sprite:FlxSprite = Std.downcast(object, FlxSprite);
		looks.push({object: object, visible: object.visible, active: object.active, exists: object.exists, alive: object.alive,
			alpha: (sprite != null) ? sprite.alpha : 1});

		var group = @:privateAccess FlxTypedGroup.resolveGroup(object);
		if(group != null)
			for (member in group.members) lookOf(member, looks);
	}

	static function giveLookBack(look:HeldLook):Void
	{
		var object:flixel.FlxBasic = look.object;
		if(object.exists != look.exists) object.exists = look.exists;
		if(object.alive != look.alive) object.alive = look.alive;
		if(object.active != look.active) object.active = look.active;
		if(object.visible != look.visible) object.visible = look.visible;
		var sprite:FlxSprite = Std.downcast(object, FlxSprite);
		if(sprite != null && sprite.alpha != look.alpha) sprite.alpha = look.alpha;
	}

	// Tells a module about a menu it can't replace. If it tries to, what it did for that is undone: they stop the music, cover the screen,
	// hide it or what it has, and write down that it's done
	static function tellHeld(module:HxcInstance, event:ScriptEvent):Void
	{
		var base:Module = cast module.base;
		var screen:flixel.FlxState = Std.downcast(menuState, flixel.FlxState);
		var fields:Map<String, Dynamic> = module.plainFields();
		var members:Array<flixel.FlxBasic> = (screen != null) ? screen.members.copy() : [];
		var looks:Array<HeldLook> = [];
		lookOf(screen, looks);
		var cameras = [for (camera in FlxG.cameras.list) {camera: camera, color: camera.bgColor, visible: camera.visible, alpha: camera.alpha}];
		var music:FlxSound = FlxG.sound.music;
		var time:Float = (music != null && music.playing) ? music.time : -1;
		var skipIn:Bool = flixel.addons.transition.FlxTransitionableState.skipNextTransIn;
		var skipOut:Bool = flixel.addons.transition.FlxTransitionableState.skipNextTransOut;
		var scaleMode = FlxG.scaleMode;
		var canceled:Bool = event.eventCanceled;
		var propagate:Bool = event.shouldPropagate;

		holding = true;
		heldScreen = false;
		try callEvent(module, event)
		catch(e:Dynamic)
		{
			holding = false;
			throw e;
		}
		holding = false;
		if(!heldScreen) return;

		ownMenuMods.set(moduleMods.get(module), true);
		StepLog.add(module.cls.name + ' asked for a menu of its own, and the menus are not of its mod: left out');
		module.restoreFields(fields);
		base.active = true;
		@:privateAccess event.eventCanceled = canceled;
		@:privateAccess event.shouldPropagate = propagate;
		if(screen != null)
			for (member in screen.members.copy())
				if(member != null && !members.contains(member)) screen.remove(member, true);
		if(screen != null)
			for (i => member in members)
				if(member != null && !screen.members.contains(member)) screen.insert(i, member);
		for (look in looks) giveLookBack(look);
		for (had in cameras)
		{
			if(!FlxG.cameras.list.contains(had.camera)) continue;
			had.camera.bgColor = had.color;
			had.camera.visible = had.visible;
			had.camera.alpha = had.alpha;
		}
		if(time >= 0 && FlxG.sound.music == music && !music.playing) music.play(true, time);
		flixel.addons.transition.FlxTransitionableState.skipNextTransIn = skipIn;
		flixel.addons.transition.FlxTransitionableState.skipNextTransOut = skipOut;
		if(FlxG.scaleMode != scaleMode) FlxG.scaleMode = scaleMode;
	}

	/**
	 * The menu finished making its things.
	 */
	public static function menuOpened(state:Dynamic):Void
	{
		if(menuState != state || modules.length < 1) return;

		if(menuIsState) dispatchToModules(new ScriptEvent(ScriptEventType.STATE_CREATE));
		if(menuIsState) dispatchToModules(new StateChangeScriptEvent(ScriptEventType.STATE_CHANGE_END, state));
		else dispatchToModules(new SubStateScriptEvent(ScriptEventType.SUBSTATE_OPEN_END, state));
		StepLog.add('Menu scripts started');
	}

	// The registry and the event dispatcher share each scripted song within the loaded set of mods.
	static var songScripts:Map<String, HxcInstance> = [];
	static var pendingSongClasses:Array<{cls:HxcClass, id:String}>;
	static var searchedSongs:Map<String, Bool> = [];

	static function findSongScript(songId:String, variation:String):HxcInstance
	{
		if(songId == null || (menuState == null && !active)) return null;
		if(pendingSongClasses == null)
		{
			#if MODS_ALLOWED
			if(menuState != null)
			{
				var baseSongs = Paths.mods(PolymodCompat.BASE_MOD + '/scripts/songs');
				if(FileSystem.exists(baseSongs))
				{
					var loaded = HxcRuntime.classes.copy();
					HxcRuntime.quietReplace = true;
					try HxcRuntime.loadFolder(baseSongs) catch(e:Dynamic) {}
					HxcRuntime.quietReplace = false;
					// A mod can replace a base class with a class of the same name.
					for (name => cls in loaded) HxcRuntime.classes.set(name, cls);
				}
			}
			#end
			var classes = HxcRuntime.listSubclasses(VSliceSongScript);
			if(menuState == null) classes = modFirst(classes);
			pendingSongClasses = [for (cls in classes) {
				var declared = cls.constructorId();
				{cls: cls, id: declared == null ? null : Paths.formatToSongPath(declared)}
			}];
		}

		var id = Paths.formatToSongPath(songId);
		if(!searchedSongs.exists(id))
		{
			searchedSongs.set(id, true);
			for (candidate in pendingSongClasses.copy())
			{
				if(candidate.id != null && candidate.id != id) continue;
				if(!pendingSongClasses.remove(candidate)) continue; // A constructor may also query the registry.
				var script = HxcRuntime.instantiate(candidate.cls, ['unknown']);
				if(script == null || script.base == null) continue;
				var song:VSliceSongScript = cast script.base;
				var key = Paths.formatToSongPath(song.id) + '|' + song.variation;
				if(!songScripts.exists(key)) songScripts.set(key, script);
			}
		}

		var script = songScripts.get(id + '|' + variation);
		return script != null ? script : songScripts.get(id + '|default');
	}

	/**
	 * The name of the script class of a song's variation (`SongRegistry.getScriptedEntryClassName()`), null if it has none of its own.
	 */
	public static function songScriptClassName(id:String, variation:String):String
	{
		if(id == null) return null;
		if(variation == null || variation.length < 1) variation = 'default';
		var script = findSongScript(id, variation);
		if(script == null || script.cls == null) return null;
		var song:VSliceSongScript = cast script.base;
		if(song == null || (song.variation != variation && !(variation == 'default' && (song.variation == null || song.variation.length < 1)))) return null;
		return script.cls.fullName;
	}

	/**
	 * A new one of a song's script class (V-Slice's `Song.buildRaw()` makes one of its own), null if the song has none for that
	 * variation: the default one's isn't it, it would say it's the default variation.
	 */
	public static function newSongScript(id:String, variation:String):VSliceSongScript
	{
		if(id == null) return null;
		if(variation == null || variation.length < 1) variation = 'default';
		var script = findSongScript(id, variation);
		if(script == null || script.cls == null || script.base == null) return null;
		var registered:funkin.play.song.Song = cast script.base;
		if(registered.variation != variation) return null;
		var made = HxcRuntime.instantiate(script.cls, ['unknown']);
		return (made != null && made.base != null) ? cast made.base : null;
	}

	public static function registeredSong(id:String, variation:String):VSliceSongScript
	{
		var script = findSongScript(id, variation);
		return script != null ? cast script.base : null;
	}

	/**
	 * The other instrumentals of a song its script lets the player pick (V-Slice's `Song.listAltInstrumentalIds()`: the base game's
	 * hide Pico's until his mix of the song is beaten). Null if the song has no script that says so.
	 */
	public static function altInstrumentals(songId:String, difficulty:String, variation:String):Array<Dynamic>
	{
		var script = (menuState != null) ? findSongScript(songId, variation) : null;
		if(script == null || !script.hasOwn('listAltInstrumentalIds')) return null;

		try
		{
			var ids:Dynamic = script.call('listAltInstrumentalIds', [difficulty, variation]);
			return Std.isOfType(ids, Array) ? ids : [];
		}
		catch(e:Dynamic)
		{
			warn('listAltInstrumentalIds of the song "$songId": $e');
			return null;
		}
	}

	public static function isSongNew(songId:String, difficulty:String, variation:String):Bool
	{
		if(menuState == null) return false;
		var script = findSongScript(songId, variation);
		if(script == null || script.findMethod('isSongNew') == null) return false;

		try
		{
			return script.call('isSongNew', [difficulty, variation]) == true;
		}
		catch(e:Dynamic)
		{
			warn('isSongNew of the song "$songId": $e');
			return false;
		}
	}

	/**
	 * A substate over the song is being updated (the pause menu): V-Slice's modules are, on V-Slice's substates.
	 */
	public static function substateUpdate(elapsed:Float):Void
	{
		if(active && menuState == null && modules.length > 0) dispatchToModules(new UpdateScriptEvent(elapsed));
	}

	/**
	 * A step of the menu's music went by (`MusicBeatState`/`MusicBeatSubstate`): V-Slice's menus tell their modules about each step and
	 * beat of it too, for things that bop with the music. Only for the menu the modules are on.
	 */
	public static function menuStep(state:Dynamic, beat:Int, step:Int):Void
	{
		if(menuState == null || menuState != state || modules.length < 1 || states.LoadingState.isBusy()) return;
		dispatchToModules(new SongTimeScriptEvent(ScriptEventType.SONG_STEP_HIT, beat, step));
		if(step % 4 == 0) dispatchToModules(new SongTimeScriptEvent(ScriptEventType.SONG_BEAT_HIT, beat, step));
	}

	public static function menuUpdate(elapsed:Float):Void
	{
		if(states.LoadingState.isBusy()) return; //(see `startMenu()`)
		// The engine's options open over its main menu, where V-Slice goes to a state of their own: the modules' main menu code
		// would go on under them (SKYREBORN's hidden gallery button on the top right took the clicks given to the options there)
		if(Std.isOfType(FlxG.state, states.MainMenuState) && Std.isOfType(FlxG.state.subState, options.OptionsMenu)) return;
		if(menuState != null && modules.length > 0) dispatchToModules(new UpdateScriptEvent(elapsed));
	}

	/**
	 * The menu is being left.
	 */
	public static function endMenu(state:Dynamic):Void
	{
		if(menuState == null || menuState != state) return;

		// (no "onDestroy": V-Slice's modules last from one state to the next, it's only said when a song is left or the scripts are
		// loaded again. Mods do things for good there, like putting the window back to its size)
		if(modules.length > 0 && !menuIsState)
		{
			dispatchToModules(new SubStateScriptEvent(ScriptEventType.SUBSTATE_CLOSE_BEGIN, state, true));
			dispatchToModules(new SubStateScriptEvent(ScriptEventType.SUBSTATE_CLOSE_END, state));
		}

		// A state of one of the mods' own scripts may be next (a menu of the mod, like SKYREBORN's gallery from the main menu): on
		// V-Slice the modules last from one state to the next, and a mod's menus count on them for what they share. Which state comes
		// is only known right before it's made: the modules wait for it
		if(FlxG.state == state && modules.length > 0 && (menuIsState || Std.isOfType(state, states.FreeplayStateVslice)))
		{
			handingOver = state;
			FlxG.signals.preStateCreate.addOnce(takeOverMenu);
			return;
		}
		finishMenu();
	}

	static var handingOver:Dynamic = null;

	static function takeOverMenu(next:flixel.FlxState):Void
	{
		var from:Dynamic = handingOver;
		handingOver = null;
		if(from == null || menuState != from) return; //(another menu started in between)

		var nextState:MusicBeatState = Std.downcast(next, MusicBeatState);
		if(nextState != null && HxcRuntime.getInstance(nextState) != null)
		{
			menuState = nextState;
			menuIsState = true;
			nextState.takeMenuScripts();
			StepLog.add('The modules go on in a state of a script: ' + HxcRuntime.getInstance(nextState).cls.name);
			dispatchToModules(new StateChangeScriptEvent(ScriptEventType.STATE_CHANGE_BEGIN, nextState, true));
			return;
		}
		finishMenu();
	}

	static function finishMenu():Void
	{
		menuState = null;
		scriptedSprites = [];
		clear();
		HxcRuntime.clear();
	}

	/**
	 * Sends an event of a menu to its modules and to the scripts of the given things (the Freeplay menu's card and DJ).
	 */
	public static function dispatchToMenu(event:ScriptEvent, ?others:Array<Dynamic>):Void
	{
		if(menuState == null || event == null) return;

		dispatchToModules(event);
		if(others == null) return;

		for (object in others)
		{
			var script:HxcInstance = HxcRuntime.getInstance(object);
			if(script == null) continue;

			inScriptMod(script, function() callEvent(script, event));
		}
	}

	// What scripts get for `animation.onFrameChange`, `animation.onFinish` and `animation.onLoop` of a character. Flixel has these signals,
	// but a character that's a texture atlas doesn't play anything with flixel's animations, its atlas does: its signals are made here,
	// dispatched by the atlas, with the same values as flixel's (name of the animation, and for the frames their number twice)
	public static function getAnimationSignal(controller:flixel.animation.FlxAnimationController, name:String):Dynamic
	{
		if(name != 'onFrameChange' && name != 'onFinish' && name != 'onLoop') return null;

		#if flxanimate
		var sprite:FlxSprite = null;
		@:privateAccess sprite = controller._sprite;
		var char:Character = Std.downcast(sprite, Character);
		if(char != null && char.isAnimateAtlas && char.atlas != null)
		{
			var signals:Map<String, Dynamic> = animationSignals.get(controller);
			if(signals == null)
			{
				signals = [];
				animationSignals.set(controller, signals);

				var frameChange = new flixel.util.FlxSignal.FlxTypedSignal<String->Int->Int->Void>();
				var finish = new flixel.util.FlxSignal.FlxTypedSignal<String->Void>();
				var loop = new flixel.util.FlxSignal.FlxTypedSignal<String->Void>();
				for (atlas in char.getAtlases())
				{
					atlas.anim.onFrame.add(function(frame:Int)
					{
						if(char.atlas != atlas) return;
						var animation:String = char.getAnimationName();
						// (flixel's older way first, like it does: see AtlasCharacterAnimation)
						if(controller.callback != null) controller.callback(animation, frame, frame);
						if(char.atlas == atlas) frameChange.dispatch(animation, frame, frame);
					});
					atlas.anim.onComplete.add(function()
					{
						if(char.atlas != atlas || atlas.anim == null) return;
						var animation:String = char.getAnimationName();
						if(!atlas.anim.finished)
						{
							loop.dispatch(animation);
							return;
						}
						if(controller.finishCallback != null) controller.finishCallback(animation);
						finish.dispatch(animation);
					});
				}
				signals.set('onFrameChange', frameChange);
				signals.set('onFinish', finish);
				signals.set('onLoop', loop);
			}
			return signals.get(name);
		}
		#end

		return switch(name)
		{
			case 'onFrameChange': controller.onFrameChange;
			case 'onFinish': controller.onFinish;
			default: controller.onLoop;
		}
	}

	// ------------------------------------------------------------------------------------------
	// Engine objects with a script
	// ------------------------------------------------------------------------------------------

	// The mod folder a script is from, null if it can't be told
	static var scriptModCache:Map<String, String> = [];
	static function getScriptMod(cls:HxcClass):String
	{
		#if MODS_ALLOWED
		var originalPath:String = cls.module.path;

		if(scriptModCache.exists(originalPath))
			return scriptModCache.get(originalPath);

		var path:String = originalPath.replace('\\', '/');
		var owner:String = null;

		if(path.startsWith(PolymodCompat.BASE_FOLDER + '/'))
		{
			owner = PolymodCompat.BASE_MOD;
		}
		else
		{
			var root:String = Paths.mods().replace('\\', '/');

			if(path.startsWith(root))
			{
				path = path.substr(root.length);

				var end:Int = path.indexOf('/');

				if(end > 0)
					owner = path.substr(0, end);
			}
		}

		scriptModCache.set(originalPath, owner);
		return owner;
		#else
		return null;
		#end
	}

	// The mod of a script loaded for a song that isn't its mod's nor the base game's (see `Paths.scriptModDirectory`)
	static function otherModOf(script:HxcInstance):String
	{
		if(script == null || script.cls == null) return null;
		var owner:String = getScriptMod(script.cls);
		return (owner == null || owner == songMod || owner == PolymodCompat.BASE_MOD) ? null : owner;
	}

	// Runs something with the mod of a script as the current one, so the files it asks for are found
	static function inScriptMod<T>(script:HxcInstance, func:Void->T):T
	{
		#if MODS_ALLOWED
		var owner:String = getScriptMod(script.cls);
		var oldMod:String = Mods.currentModDirectory;
		if(owner != null) Mods.currentModDirectory = owner;

		var result:T = func();
		Mods.currentModDirectory = oldMod;
		return result;
		#else
		return func();
		#end
	}

	/**
	 * What the script's version of the last function done by `callOverride()` returned.
	 */
	public static var overrideResult:Dynamic = null;

	/**
	 * For the engine's classes V-Slice scripts extend (the Freeplay menu's card and DJ): called by a function of the object before doing anything,
	 * returns true if the object has a script with its own version of the function, after running it.
	 * The script's version can still ask for the object's own (`super.thing()`), this returns false on that second time around.
	 */
	public static function callOverride(object:Dynamic, name:String, ?args:Array<Dynamic>):Bool
	{
		var script:HxcInstance = HxcRuntime.getInstance(object);
		if(script == null || !script.hasOwn(name)) return false;
		if(script.inSuperCall(name)) return false; //the script's own is what asked for this (`super.thing()`), wherever it was called from

		var running:Array<String> = overrideGuards.get(object);
		if(running == null)
		{
			running = [];
			overrideGuards.set(object, running);
		}
		if(running.contains(name)) return false;

		running.push(name);
		overrideResult = inScriptMod(script, function() return script.call(name, args));
		running.remove(name);
		return true;
	}

	/**
	 * The note styles of the scripts (`class MyStyle extends ScriptedNoteStyle`), by the id each one says it is (`super('funkin')`):
	 * the song's mod's first.
	 */
	public static function makeScriptedNoteStyles():Map<String, funkin.play.notes.notestyle.NoteStyle>
	{
		var styles:Map<String, funkin.play.notes.notestyle.NoteStyle> = [];
		for (cls in modFirst(HxcRuntime.listSubclasses(funkin.play.notes.notestyle.NoteStyle)))
		{
			#if MODS_ALLOWED
			var oldMod:String = Mods.currentModDirectory;
			var owner:String = getScriptMod(cls);
			if(owner != null) Mods.currentModDirectory = owner;
			#end

			var script:HxcInstance = HxcRuntime.instantiate(cls, ['unknown']);

			#if MODS_ALLOWED
			Mods.currentModDirectory = oldMod;
			#end

			var style:funkin.play.notes.notestyle.NoteStyle = (script != null) ? Std.downcast(script.base, funkin.play.notes.notestyle.NoteStyle) : null;
			if(style != null && style.id != null && !styles.exists(style.id)) styles.set(style.id, style);
		}
		return styles;
	}

	/**
	 * Makes the Freeplay menu's card a script of the mods has for a player, null if none of them has one.
	 * Like on V-Slice, each script says who it's for when it's made (`super('bf')`).
	 */
	public static function makeBackingCard(playerId:String):objects.freeplay.FreeplayBackingCard
	{
		for (cls in HxcRuntime.listSubclasses(objects.freeplay.FreeplayBackingCard))
		{
			#if MODS_ALLOWED
			var oldMod:String = Mods.currentModDirectory;
			var owner:String = getScriptMod(cls);
			if(owner != null) Mods.currentModDirectory = owner;
			#end

			var script:HxcInstance = HxcRuntime.instantiate(cls, ['unknown']);

			#if MODS_ALLOWED
			Mods.currentModDirectory = oldMod;
			#end

			var card:objects.freeplay.FreeplayBackingCard = (script != null) ? Std.downcast(script.base, objects.freeplay.FreeplayBackingCard) : null;
			if(card == null) continue;
			if(card.currentCharacter == playerId) return card;

			card.destroy();
		}
		return null;
	}

	/**
	 * Makes the Freeplay menu's DJ out of the script class a player's file asks for ("scriptClass"), null if there's no such class.
	 */
	public static function makeFreeplayDJ(className:String, playerId:String):objects.freeplay.FreeplayDJ
	{
		var cls:HxcClass = classNamed(className);
		if(cls == null || !cls.isSubclassOf(objects.freeplay.FreeplayDJ)) return null;

		#if MODS_ALLOWED
		var oldMod:String = Mods.currentModDirectory;
		var owner:String = getScriptMod(cls);
		if(owner != null) Mods.currentModDirectory = owner;
		#end

		var script:HxcInstance = HxcRuntime.instantiate(cls, [0, 0, playerId]);

		#if MODS_ALLOWED
		Mods.currentModDirectory = oldMod;
		#end
		return (script != null) ? Std.downcast(script.base, objects.freeplay.FreeplayDJ) : null;
	}

	/**
	 * A player or girlfriend of Character Select out of the script class a player's file asks for (V-Slice 0.9's
	 * "characterData.scriptClass", by its name or its whole path), told it was made (`onCreate()`). Null if there's no such class.
	 */
	public static function makeCharSelectCharacter(className:String, playerId:String, x:Float, y:Float, gf:Bool, data:Dynamic,
			onFinish:states.CharacterSelectState.CharSelectSprite->String->Void):funkin.ui.charSelect.characters.CharSelectCharacter
	{
		if(className == null) return null;
		var cls:HxcClass = classNamed(className);
		if(cls == null || !cls.isSubclassOf(funkin.ui.charSelect.characters.CharSelectCharacter)) return null;

		var type:funkin.ui.charSelect.characters.CharSelectCharacter.CharacterSelectType = gf ? GF : PLAYER;
		var script:HxcInstance = HxcRuntime.instantiate(cls, [playerId, x, y, type, data, false]);
		var character:funkin.ui.charSelect.characters.CharSelectCharacter = (script != null) ? Std.downcast(script.base, funkin.ui.charSelect.characters.CharSelectCharacter) : null;
		if(character == null) return null;

		@:privateAccess character.onFinish = onFinish;
		tellObject(character, new ScriptEvent(ScriptEventType.CREATE, false));
		return character;
	}

	// The players the loaded scripts have a class for
	static function listScriptedPlayers():Map<String, HxcInstance>
	{
		if(scriptedPlayers != null) return scriptedPlayers;

		scriptedPlayers = [];
		for (cls in HxcRuntime.listSubclasses(funkin.ui.freeplay.charselect.PlayableCharacter))
		{
			var script:HxcInstance = HxcRuntime.instantiate(cls, ['unknown']);
			var player:funkin.ui.freeplay.charselect.PlayableCharacter = (script != null) ? Std.downcast(script.base, funkin.ui.freeplay.charselect.PlayableCharacter) : null;
			if(player != null && player.id != null) scriptedPlayers.set(player.id, script);
		}
		return scriptedPlayers;
	}

	/**
	 * The player a script of the mods made for an id, null if there's none.
	 */
	public static function getScriptedPlayer(id:String):funkin.ui.freeplay.charselect.PlayableCharacter
	{
		var script:HxcInstance = listScriptedPlayers().get(id);
		return (script != null) ? cast script.base : null;
	}

	// What player scripts say about their players is put on the engine's own, which is what the menus look at.
	// Done every time the scripts of every mod are loaded for a menu, the save could have changed since the last time
	static function applyScriptedPlayers():Void
	{
		var unlocks:Map<String, Bool> = [];
		for (id => script in listScriptedPlayers())
		{
			// (one with nothing to say about it leaves it to the file, see `PlayableCharacters.comesUnlocked()`)
			if(PlayableCharacters.get(id) == null || !script.hasOwn('isUnlocked')) continue;

			var unlocked:Dynamic = inScriptMod(script, function() return script.call('isUnlocked'));
			if(Std.isOfType(unlocked, Bool)) unlocks.set(id, unlocked);
		}
		PlayableCharacters.setScriptUnlocks(unlocks);
	}

	// A script class a file of the mod asks for ("scriptClass"), by its name or with its package before it
	static function classNamed(name:String):HxcClass
	{
		if(name == null) return null;
		var cls:HxcClass = HxcRuntime.classes.get(name);
		if(cls == null && name.indexOf('.') > -1) cls = HxcRuntime.classes.get(name.substr(name.lastIndexOf('.') + 1));
		return cls;
	}

	/**
	 * Makes a texture atlas out of a script class of the mod (one that extends `FunkinSprite` and loads an atlas), null if there's no such class.
	 * The mod's scripts have to be loaded: it's for menus, between `startMenu()` and `endMenu()`.
	 */
	public static function makeAtlasSprite(className:String, x:Float, y:Float):objects.AtlasSprite
	{
		var cls:HxcClass = classNamed(className);
		if(cls == null) return null;

		var proxy:funkin.graphics.AtlasSpriteProxy = new funkin.graphics.AtlasSpriteProxy(x, y);
		var script:HxcInstance = HxcRuntime.instantiate(cls, [x, y], proxy);
		if(script == null) return null;

		scriptedSprites.push(script);
		return proxy.sprite;
	}

	// ------------------------------------------------------------------------------------------
	// For the classes scripts use to reach each other
	// ------------------------------------------------------------------------------------------

	/**
	 * All the modules there are, in V-Slice's order (by priority, then by name): the ones of this song or menu and the others of the
	 * mods' (see `getModule()`). V-Slice's `ModuleHandler.moduleCache`, which a mod goes through to turn off the other mods' modules
	 * while its song plays (its author knows one of them breaks it).
	 */
	public static function allModules():Array<Module>
	{
		var found:Array<HxcInstance> = [];
		for (module in modules)
			if(module != null && module.base != null && !found.contains(module)) found.push(module);
		for (module in sessionModules)
			if(module != null && module.base != null && !found.contains(module)) found.push(module);
		found.sort(moduleOrder);

		var ids:Map<String, Bool> = [];
		var all:Array<Module> = [];
		for (module in found)
		{
			var id:String = cast(module.base, Module).moduleId;
			if(id == null || ids.exists(id)) continue;
			ids.set(id, true);
			all.push(getModule(id)); //(two mods with a module of the same id: the one the others reach it by)
		}
		return all;
	}

	public static function getModule(id:String):Module
	{
		for (module in modules)
			if(cast(module.base, Module).moduleId == id)
				return cast module.base;
		// On V-Slice every module there is exists all the time: one asked for in another's constructor, before it was made for this screen,
		// or one of a mod the song doesn't run the modules of, is still there (`ModuleHandler.getModule('X').thing` was null here)
		for (module in sessionModules)
			if(module != null && module.base != null && cast(module.base, Module).moduleId == id)
				return cast module.base;
		return null;
	}

	public static function getNoteKind(kind:String):NoteKind
	{
		if(kind == null) return null;
		var made:NoteKind = madeNoteKinds.get(kind);
		if(made != null) return made;
		var found:HxcInstance = noteKinds.get(kind);
		return (found != null) ? cast found.base : null;
	}

	/**
	 * A note kind a script puts on V-Slice's list itself (see `funkin.play.notes.notekind.NoteKindManager.noteKinds`): it takes the
	 * place of one with the same name.
	 */
	public static function setNoteKind(kind:String, value:NoteKind):Void
	{
		if(kind == null) return;
		if(value == null) madeNoteKinds.remove(kind);
		else madeNoteKinds.set(kind, value);
	}

	public static function removeNoteKind(kind:String):Bool
	{
		var had:Bool = madeNoteKinds.remove(kind);
		return noteKinds.remove(kind) || had;
	}

	public static function noteKindNames():Array<String>
	{
		var names:Array<String> = [for (name in noteKinds.keys()) name];
		for (name in madeNoteKinds.keys()) if(!names.contains(name)) names.push(name);
		return names;
	}

	public static function getSongEvent(id:String):SongEvent
	{
		var found:HxcInstance = songEvents.get(id);
		if(found != null) return cast found.base;
		return builtInEvent(id);
	}

	// V-Slice's own events, which its registry has as objects too (scripts read their title and schema): the engine does them
	static var builtInEvents:Map<String, SongEvent> = [];
	static final BUILT_IN_EVENTS:Array<String> = ['FocusCamera', 'PlayAnimation', 'ScrollSpeed', 'SetCameraBop', 'SetHealthIcon', 'SetTargetBopSpeed', 'ZoomCamera', 'CustomEvent',
		'BopCameraOnce', 'RenderDistance', 'ScrollVelocity'];

	static function builtInEvent(id:String):SongEvent
	{
		if(id == null || !BUILT_IN_EVENTS.contains(id)) return null;
		var event:SongEvent = builtInEvents.get(id);
		if(event == null)
		{
			event = switch(id)
			{
				case 'FocusCamera': new funkin.play.event.FocusCameraSongEvent();
				case 'PlayAnimation': new funkin.play.event.PlayAnimationSongEvent();
				case 'ScrollSpeed': new funkin.play.event.ScrollSpeedEvent();
				case 'SetCameraBop': new funkin.play.event.SetCameraBopSongEvent();
				case 'SetHealthIcon': new funkin.play.event.SetHealthIconSongEvent();
				case 'SetTargetBopSpeed': new funkin.play.event.SetTargetBopSpeedEvent.SetTargetBopSpeedSongEvent();
				case 'CustomEvent': new funkin.play.event.CustomSongEvent();
				case 'BopCameraOnce': new funkin.play.event.BopCameraOnceSongEvent();
				case 'RenderDistance': new funkin.play.event.RenderDistanceEvent();
				case 'ScrollVelocity': new funkin.play.event.ScrollVelocityEvent();
				default: new funkin.play.event.ZoomCameraSongEvent();
			}
			builtInEvents.set(id, event);
		}
		return event;
	}

	public static function listSongEvents():Array<String>
	{
		var ids:Array<String> = [for (id in songEvents.keys()) id];
		for (id in BUILT_IN_EVENTS) if(!ids.contains(id)) ids.push(id);
		return ids;
	}
}
#end

#if flxanimate
/**
 * The symbols of one or more texture atlases, as V-Slice's library gives them to scripts (`character.library.getSymbol('name')`).
 */
class AtlasLibrary
{
	var atlases:Array<Dynamic>;
	public var frameRate(get, never):Float;
	function get_frameRate():Float
	{
		for (atlas in atlases)
		{
			var sprite = Std.downcast(atlas, flxanimate.FlxAnimate);
			if(sprite != null && sprite.anim != null && sprite.anim.metadata != null)
				return sprite.anim.metadata.frameRate;
		}
		return 0;
	}

	public function new(atlases:Array<Dynamic>)
	{
		this.atlases = (atlases != null) ? atlases : [];
	}

	/**
	 * The library of what `Paths.getAnimateAtlas()` gave. Null if those frames aren't of a texture atlas.
	 */
	public static function ofFrames(frames:Dynamic):AtlasLibrary
	{
		var source:Dynamic = (frames != null) ? funkin.graphics.FunkinSprite.atlasesOfFrames.get(frames) : null;
		return (source != null && source.sprite != null) ? new AtlasLibrary([source.sprite]) : null;
	}

	// The atlas whose library it is on V-Slice, the others are the ones added to it
	function mainAtlas():flxanimate.PsychFlxAnimate
	{
		for (atlas in atlases)
		{
			var sprite = Std.downcast(atlas, flxanimate.PsychFlxAnimate);
			if(sprite != null) return sprite;
		}
		return null;
	}

	/**
	 * Adds another atlas to this one (`Paths.getAnimateAtlas()`, or another library): its symbols are found here too.
	 */
	public function addAtlas(collection:Dynamic, overwriteHash:Bool = false):AtlasLibrary
	{
		var main:flxanimate.PsychFlxAnimate = mainAtlas();
		if(main == null || collection == null) return this;

		if(Std.isOfType(collection, AtlasLibrary) || ofFrames(collection) != null)
		{
			if(!main.addedCollections.contains(collection)) main.addedCollections.push(collection);
			return this;
		}

		// (a spritesheet: its pictures are found by their names)
		var sheet:flixel.graphics.frames.FlxFramesCollection = Std.downcast(collection, flixel.graphics.frames.FlxFramesCollection);
		if(sheet != null && main.frames != null)
		{
			@:privateAccess
			for (name => frame in sheet.framesByName)
				if(overwriteHash || !main.frames.framesByName.exists(name)) main.frames.framesByName.set(name, frame);
		}
		return this;
	}

	/**
	 * The other atlases of the character, and the ones scripts added.
	 */
	public var addedCollections(get, never):Array<Dynamic>;
	function get_addedCollections():Array<Dynamic>
	{
		var main:flxanimate.PsychFlxAnimate = mainAtlas();
		var list:Array<Dynamic> = [for (atlas in atlases) if(atlas != null && atlas != main) (new AtlasLibrary([atlas]):Dynamic)];
		return (main != null) ? list.concat(main.addedCollections) : list;
	}

	public function getSymbol(name:String):ScriptSymbol
	{
		if(name == null) return null;
		for (atlas in atlases)
		{
			var sprite = Std.downcast(atlas, flxanimate.PsychFlxAnimate);
			if(sprite == null || sprite.anim == null || sprite.anim.symbolDictionary == null) continue;
			var symbol:flxanimate.animate.FlxSymbol = sprite.anim.symbolDictionary.get(name);
			if(symbol == null && name.indexOf('/') > -1) symbol = sprite.anim.symbolDictionary.get(name.substr(name.lastIndexOf('/') + 1));
			if(symbol != null) return new ScriptSymbol(sprite, symbol);
		}

		var main:flxanimate.PsychFlxAnimate = mainAtlas();
		if(main != null) for (added in main.addedCollections)
		{
			var library:AtlasLibrary = Std.isOfType(added, AtlasLibrary) ? added : ofFrames(added);
			var symbol:ScriptSymbol = (library != null) ? library.getSymbol(name) : null;
			if(symbol != null) return symbol;
		}
		return null;
	}

	public function existsSymbol(name:String):Bool return getSymbol(name) != null;
}
#end

// What a screen and its things look like (see `VSliceScripts.tellHeld()`)
private typedef HeldLook = {object:flixel.FlxBasic, visible:Bool, active:Bool, exists:Bool, alive:Bool, alpha:Float};
