package states;

import lime.app.Future;
import sys.thread.FixedThreadPool;
import haxe.Json;
import lime.utils.Assets;
import openfl.display.BitmapData;
import openfl.utils.AssetType;
import openfl.utils.Assets as OpenFlAssets;
import flixel.graphics.FlxGraphic;
import flixel.system.FlxAssets;
import flixel.FlxState;

import flash.media.Sound;

import backend.Song;
import backend.WeekData;
import backend.Highscore;
import backend.StageData;
import objects.Character;

import sys.thread.Thread;
import sys.thread.Mutex;

import objects.Note;
import objects.NoteSplash;

#if HSCRIPT_ALLOWED
import psychlua.HScript;
import crowplexus.iris.Iris;
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Printer;
#end

#if cpp
@:headerCode('
#include <iostream>
#include <thread>
')
#end
class LoadingState extends MusicBeatState
{
	public static var loaded:Int = 0;
	public static var loadMax:Int = 0;

	/*
	 * The loading threads only read the files: turning them into images and sounds is done by the game's own thread (`checkLoaded()`).
	 * Lime's code that does it isn't safe on more than one thread at a time: it holds a lock of its own while it makes Haxe objects,
	 * and if the memory is cleaned up right then, a thread waiting for that lock keeps the cleanup from ever starting and every thread
	 * of the game waits forever (it froze the game on the way to a song every few times, more often the more images it had).
	 */
	static var batch:PreloadBatch = new PreloadBatch();
	// set when the threads took too long: what wasn't loaded is loaded by the song itself
	static var givenUp:Bool = false;
	// seconds the game's thread spent making the images and the sounds of this loading
	static var imageSeconds:Float = 0;
	static var soundSeconds:Float = 0;
	// One for the whole game: replacing it while a loading thread held the old one could leave the others waiting forever
	static var mutex:Mutex = new Mutex();
	static var threadPool:FixedThreadPool = null;

	/**
	 * Seconds the game waits for the loading threads without any of them finishing something when there's no loading screen
	 * (between the songs of a week). After that it goes on anyway: whatever wasn't loaded is loaded by the song itself.
	 */
	public static var waitTimeout:Float = 20;

	function new(target:FlxState, stopMusic:Bool)
	{
		this.target = target;
		this.stopMusic = stopMusic;
		
		super();
	}

	inline static public function loadAndSwitchState(target:FlxState, stopMusic = false, intrusive:Bool = true)
		MusicBeatState.switchState(getNextState(target, stopMusic, intrusive));
	
	var target:FlxState = null;
	var stopMusic:Bool = false;
	var dontUpdate:Bool = false;

	var barGroup:FlxSpriteGroup;
	var bar:FlxSprite;
	var barWidth:Int = 0;
	var intendedPercent:Float = 0;
	var curPercent:Float = 0;
	var stateChangeDelay:Float = 0;

	/**
	 * V-Slice 0.9's screen (see `darkScreen()`): black, with a character running on the corner over a microphone's stand that fills up.
	 * Null on the classic one.
	 */
	public var progressBar:funkin.ui.transition.progress.FunkinProgressBar = null;
	/** The one of the songs that ask for "throbber". */
	public var throbber:FlxSprite = null;
	var screenCamera:FlxCamera = null;

	#if PSYCH_WATERMARKS
	var logo:FlxSprite;
	var pessy:FlxSprite;
	var loadingText:FlxText;

	var timePassed:Float;
	var shakeFl:Float;
	var shakeMult:Float = 0;
	
	var isSpinning:Bool = false;
	var spawnedPessy:Bool = false;
	var pressedTimes:Int = 0;
	#else
	var funkay:FlxSprite;
	#end

	#if HSCRIPT_ALLOWED
	var hscript:HScript;
	#end
	override function create()
	{
		backend.StepLog.add('Loading screen: opened');
		persistentUpdate = true;
		barGroup = new FlxSpriteGroup();
		add(barGroup);

		var barBack:FlxSprite = new FlxSprite(0, 660).makeGraphic(1, 1, FlxColor.BLACK);
		barBack.scale.set(FlxG.width - 300, 25);
		barBack.updateHitbox();
		barBack.screenCenter(X);
		barGroup.add(barBack);

		bar = new FlxSprite(barBack.x + 5, barBack.y + 5).makeGraphic(1, 1, FlxColor.WHITE);
		bar.scale.set(0, 15);
		bar.updateHitbox();
		barGroup.add(bar);
		barWidth = Std.int(barBack.width - 10);

		#if HSCRIPT_ALLOWED
		if(Mods.currentModDirectory != null && Mods.currentModDirectory.trim().length > 0)
		{
			var scriptPath:String = 'mods/${Mods.currentModDirectory}/data/LoadingScreen.hx'; //mods/My-Mod/data/LoadingScreen.hx
			if(FileSystem.exists(scriptPath))
			{
				try
				{
					hscript = new HScript(null, scriptPath);
					hscript.set('getLoaded', function() return loaded);
					hscript.set('getLoadMax', function() return loadMax);
					hscript.set('barBack', barBack);
					hscript.set('bar', bar);
	
					if(hscript.exists('onCreate'))
					{
						hscript.call('onCreate');
						trace('initialized hscript interp successfully: $scriptPath');
						return super.create();
					}
					else
					{
						trace('"$scriptPath" contains no \"onCreate" function, stopping script.');
					}
				}
				catch(e:IrisError)
				{
					var pos:HScriptInfos = cast {fileName: scriptPath, showLine: false};
					Iris.error(Printer.errorToString(e, false), pos);
					var hscript:HScript = cast (Iris.instances.get(scriptPath), HScript);
				}
				if(hscript != null) hscript.destroy();
				hscript = null;
			}
		}
		#end

		var dark:String = darkScreen();
		if(dark != null) makeDarkScreen(dark);
		else
		{
		#if PSYCH_WATERMARKS // PSYCH LOADING SCREEN
		var bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		defaultBg = bg;
		bg.antialiasing = ClientPrefs.data.antialiasing;
		backend.GameScaleMode.cover(bg, FlxG.camera, 0);
		bg.color = 0xFFD16FFF;
		bg.screenCenter();
		bg.x = backend.MenuPicture.placeX(bg, FlxG.width / 2, FlxG.width);
		addBehindBar(bg);
	
		loadingText = new FlxText(520, 600, 400, Language.getPhrase('now_loading', 'Now Loading', ['...']), 32);
		loadingText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, LEFT, OUTLINE_FAST, FlxColor.BLACK);
		loadingText.borderSize = 2;
		addBehindBar(loadingText);
	
		logo = new FlxSprite(0, 0).loadGraphic(Paths.image('loading_screen/icon'));
		logo.antialiasing = ClientPrefs.data.antialiasing;
		logo.scale.set(0.75, 0.75);
		logo.updateHitbox();
		logo.screenCenter();
		logo.x -= 50;
		logo.y -= 40;
		addBehindBar(logo);

		#else // BASE GAME LOADING SCREEN
		var bg = new FlxSprite().makeGraphic(1, 1, 0xFFCAFF4D);
		defaultBg = bg;
		bg.scale.set(FlxG.width, FlxG.height);
		bg.updateHitbox();
		bg.screenCenter();
		addBehindBar(bg);

		funkay = new FlxSprite(0, 0).loadGraphic(Paths.image('funkay'));
		funkay.antialiasing = ClientPrefs.data.antialiasing;
		funkay.setGraphicSize(0, FlxG.height);
		funkay.updateHitbox();
		addBehindBar(funkay);
		#end
		}
		super.create();

		if (stateChangeDelay <= 0 && checkLoaded())
		{
			dontUpdate = true;
			onLoad();
		}
	}

	function addBehindBar(obj:flixel.FlxBasic)
	{
		insert(members.indexOf(barGroup), obj);
	}

	/**
	 * V-Slice 0.9's screen for what's being loaded: "runner", or "black" and "throbber" for the songs that ask for them (the
	 * "loadingScreen" of their metadata). Null for the classic one: with that option, for a mod with its own picture for it
	 * ("images/funkay.png") and for scripts and layouts that change its things.
	 */
	function darkScreen():String
	{
		#if MODS_ALLOWED
		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'states/'))
			for (name in ['LoadingState.hx', 'LoadingState.json'])
				if(FileSystem.exists(folder + name) && ~/\b(funkay|defaultBg|barGroup|bar)\b/.match(sys.io.File.getContent(folder + name))) return null;
		#end

		var song:Dynamic = (Std.isOfType(target, PlayState) && PlayState.SONG != null) ? PlayState.SONG.vslice : null;
		if(song != null && song.loadingScreen != null)
		{
			switch(Std.string(song.loadingScreen).trim().toLowerCase())
			{
				case 'black' | 'blackscreen': return 'black';
				case 'throbber' | 'blackwiththrobber': return 'throbber';
			}
		}

		if(ClientPrefs.data.loadingScreenStyle == 'Classic') return null;
		#if MODS_ALLOWED
		var picture:String = Paths.modFolders('images/funkay.png'); //(the game's own, for a V-Slice mod without one)
		if(picture != null && picture.startsWith(Paths.mods()) && FileSystem.exists(picture)) return null;
		#end
		return 'runner';
	}

	function makeDarkScreen(kind:String):Void
	{
		// (on a camera under the screen's own, which scripts draw on: it covers the whole window with the Widescreen option)
		if(!_psychCameraInitialized) initPsychCamera();
		screenCamera = new FlxCamera();
		screenCamera.bgColor = FlxColor.BLACK;
		FlxG.cameras.insert(screenCamera, 0, false);
		backend.GameScaleMode.widenMenu(screenCamera);
		FlxG.camera.bgColor = FlxColor.TRANSPARENT;
		barGroup.visible = false;

		if(kind == 'runner')
		{
			progressBar = new funkin.ui.transition.progress.FunkinProgressBar();
			progressBar.cameras = [screenCamera];
			progressBar.build();
			addBehindBar(progressBar);
		}
		else if(kind == 'throbber')
		{
			throbber = new FlxSprite().loadGraphic(Paths.image('ui/loading/throbber'));
			throbber.antialiasing = ClientPrefs.data.antialiasing;
			throbber.setGraphicSize(64, 64);
			throbber.updateHitbox();
			throbber.cameras = [screenCamera];
			throbber.alpha = 0;
			FlxTween.tween(throbber, {alpha: 1}, 0.2);
			addBehindBar(throbber);
			turnThrobber(0);
		}
	}

	var throbberTime:Float = 0;
	function turnThrobber(elapsed:Float):Void
	{
		throbberTime += elapsed;
		throbber.angle = 30 * (Math.floor(throbberTime * 8) % 12);
		throbber.setPosition(screenCamera.width - 24 - throbber.width, screenCamera.height - 24 - throbber.height);
	}

	var transitioning:Bool = false;
	var lastToldLoaded:Int = -1;
	// How much was loaded the last time it moved forward, and when that was
	var stuckLoaded:Int = -1;
	var stuckSince:Float = 0;

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (dontUpdate) return;

		if (!transitioning)
		{
			if (!finishedLoading && checkLoaded())
			{
				if(stateChangeDelay <= 0)
				{
					transitioning = true;
					onLoad();
					return;
				}
				else stateChangeDelay = Math.max(0, stateChangeDelay - elapsed);
			}
			else if(!finishedLoading)
			{
				// This screen can't be left waiting forever either (see getNextState()): if the threads stop answering,
				// the song goes on without what they were loading, which is then loaded when it's first used
				var now:Float = Sys.time();
				if(loaded != stuckLoaded || stuckSince == 0)
				{
					stuckLoaded = loaded;
					stuckSince = now;
				}
				else if(now - stuckSince > waitTimeout)
				{
					var report:String = 'The loading threads stopped answering: $loaded of $loadMax things loaded, song prepared: $initialThreadCompleted. Going on without them'
						+ '\nimages: $imagesToPrepare\nsounds: $soundsToPrepare\nmusic: $musicToPrepare\nsongs: $songsToPrepare';
					trace(report);
					backend.StepLog.add(report);

					stuckSince = now;
					initialThreadCompleted = true;
					givenUp = true;
				}
			}
			intendedPercent = loaded / loadMax;
			if(loaded != lastToldLoaded)
			{
				lastToldLoaded = loaded;
				psychlua.StateScripts.call('onLoadingProgress', [loaded, loadMax, (loadMax > 0) ? loaded / loadMax : 1]);
			}
		}

		if (curPercent != intendedPercent)
		{
			if (Math.abs(curPercent - intendedPercent) < 0.001) curPercent = intendedPercent;
			else curPercent = FlxMath.lerp(intendedPercent, curPercent, Math.exp(-elapsed * 15));

			bar.scale.x = barWidth * curPercent;
			bar.updateHitbox();
		}
		if(progressBar != null && (loadMax > 0 || transitioning)) progressBar.setProgress(intendedPercent);
		if(throbber != null) turnThrobber(elapsed);
		
		#if HSCRIPT_ALLOWED
		if(hscript != null)
		{
			if(hscript.exists('onUpdate')) hscript.call('onUpdate', [elapsed]);
			return;
		}
		#end

		if(screenCamera != null) return;

		#if PSYCH_WATERMARKS // PSYCH LOADING SCREEN
		timePassed += elapsed;
		shakeFl += elapsed * 3000;
		var dots:String = '';
		switch(Math.floor(timePassed % 1 * 3))
		{
			case 0:
				dots = '.';
			case 1:
				dots = '..';
			case 2:
				dots = '...';
		}
		loadingText.text = Language.getPhrase('now_loading', 'Now Loading{1}', [dots]);

		if(!spawnedPessy)
		{
			if(!transitioning && controls.ACCEPT)
			{
				shakeMult = 1;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				pressedTimes++;
			}
			shakeMult = Math.max(0, shakeMult - elapsed * 5);
			logo.offset.x = Math.sin(shakeFl * Math.PI / 180) * shakeMult * 100;

			if(pressedTimes >= 5)
			{
				FlxG.camera.fade(0xAAFFFFFF, 0.5, true);
				logo.visible = false;
				spawnedPessy = true;
				stateChangeDelay = 5;
				FlxG.sound.play(Paths.sound('secret'));

				pessy = new FlxSprite(700, 140);
				pessy.frames = Paths.getSparrowAtlas('loading_screen/pessy');
				pessy.animation.addByPrefix('run', 'run', 24, true);
				pessy.animation.addByPrefix('spin', 'spin', 24, true);
				pessy.antialiasing = ClientPrefs.data.antialiasing;
				pessy.flipX = (logo.offset.x > 0);
				pessy.visible = false;

				new FlxTimer().start(0.01, function(tmr:FlxTimer) {
					pessy.x = FlxG.width + 200;
					pessy.velocity.x = -1100;
					if(pessy.flipX)
					{
						pessy.x = -pessy.width - 200;
						pessy.velocity.x *= -1;
					}
		
					pessy.visible = true;
					pessy.animation.play('run', true);
					#if ACHIEVEMENTS_ALLOWED Achievements.unlock('pessy_easter_egg'); #end
					
					insert(members.indexOf(loadingText), pessy);
				});
			}
		}
		else if(!isSpinning && (pessy.flipX && pessy.x > FlxG.width) || (!pessy.flipX && pessy.x < -pessy.width))
		{
			isSpinning = true;
			pessy.animation.play('spin', true);
			pessy.flipX = false;
			pessy.x = 500;
			pessy.y = FlxG.height + 500;
			pessy.velocity.x = 0;
			FlxTween.tween(pessy, {y: 10}, 0.65, {ease: FlxEase.quadOut});
		}
		#end
	}

	#if HSCRIPT_ALLOWED
	override function destroy()
	{
		if(hscript != null)
		{
			if(hscript.exists('onDestroy')) hscript.call('onDestroy');
			hscript.destroy();
		}
		hscript = null;
		super.destroy();
	}
	#end
	
	var finishedLoading:Bool = false;
	var scriptAllowedFinish:Bool = false;
	var waitingForScript:Bool = false;
	function onLoad()
	{
		// (a state script can keep the loading screen on, after it's done: see psychlua.StateScripts)
		if(!scriptAllowedFinish && psychlua.StateScripts.call('onFinishedLoading') == psychlua.LuaUtils.Function_Stop)
		{
			waitingForScript = true;
			transitioning = true;
			intendedPercent = curPercent = 1;
			bar.scale.x = barWidth;
			bar.updateHitbox();
			backend.StepLog.add('Loading screen: everything loaded, a script keeps it on');
			return;
		}
		backend.StepLog.add('Loading screen: everything loaded, going on');
		_loaded();

		if (stopMusic && FlxG.sound.music != null)
			FlxG.sound.music.stop();

		FlxG.camera.visible = false;
		if(screenCamera != null) screenCamera.visible = false;
		MusicBeatState.switchState(target);
		backend.StepLog.add('Loading screen: asked for ' + Type.getClassName(Type.getClass(target)));
		transitioning = true;
		finishedLoading = true;
	}

	/**
	 * For state scripts that kept the loading screen on (returning Function_Stop on onFinishedLoading): goes on to the song.
	 */
	public function finishLoading():Void
	{
		if(!waitingForScript) return;
		waitingForScript = false;
		scriptAllowedFinish = true;
		onLoad();
	}

	/**
	 * Hides the loading screen's own picture (and the bar too, if asked), for a state script to show its own.
	 */
	public function hideDefaultScreen(hideBar:Bool = false):Void
	{
		#if PSYCH_WATERMARKS
		var things:Array<FlxSprite> = [logo, loadingText];
		#else
		var things:Array<FlxSprite> = [funkay];
		#end
		for (thing in things)
			if(thing != null) thing.visible = false;
		if(defaultBg != null) defaultBg.visible = false;
		if(progressBar != null) progressBar.visible = false;
		if(throbber != null) throbber.visible = false;
		barGroup.visible = !hideBar;
	}
	var defaultBg:FlxSprite;

	// A waiting decoder must also wake up if a loading screen is skipped or times out.
	static function replaceBatch(next:PreloadBatch):Void
	{
		mutex.acquire();
		var previous = batch;
		batch = next;
		if(previous.waiting) previous.available.release();
		mutex.release();
	}

	static function _loaded()
	{
		preparation++; //(finished, or given up on: what's still being found for it is thrown away)
		loaded = 0;
		loadMax = 0;
		initialThreadCompleted = true;
		isIntrusive = false;
		givenUp = false;
		if(batch.limitImages && backend.DirectPlay.has('perf'))
			trace('Image preload peak reservation: ${batch.peakReserved} bytes');
		replaceBatch(new PreloadBatch());

		FlxTransitionableState.skipNextTransIn = true;
		if (threadPool != null) threadPool.shutdown(); // kill all workers safely
		threadPool = null;
		backend.StepLog.add('Loading screen: loading threads let go (images made in ' + FlxMath.roundDecimal(imageSeconds, 2)
			+ 's, sounds in ' + FlxMath.roundDecimal(soundSeconds, 2) + 's)');
	}

	/**
	 * If a song is being loaded right now: its threads are looking for files by the mod that's set.
	 * Nothing else should change which mod that is until they're done (the scripts of the menus do it, each for its own mod).
	 */
	public static function isBusy():Bool
	{
		return !initialThreadCompleted || loaded < loadMax;
	}

	/**
	 * Turns what the loading threads read into images and sounds, for up to `budget` seconds (0 for all of it: when nothing is
	 * being shown), and says if everything is loaded.
	 */
	public static function checkLoaded(budget:Float = 0.03):Bool
	{
		if(givenUp)
		{
			replaceBatch(new PreloadBatch());
			return true;
		}

		mutex.acquire();
		var current = batch;
		mutex.release();
		var start:Float = Sys.time();
		while(true)
		{
			mutex.acquire();
			var item = current.ready.shift();
			mutex.release();
			if(item == null) break;

			var itemStart:Float = Sys.time();
			try
			{
				if(item.isSound) finishSound(item);
				else finishImage(item);
			}
			catch(e:Dynamic)
			{
				trace('ERROR! fail on preloading ${item.file}: $e');
			}
			if(item.isSound) soundSeconds += Sys.time() - itemStart;
			else
			{
				imageSeconds += Sys.time() - itemStart;
				if(current.limitImages)
				{
					mutex.acquire();
					releaseReservation(current, item);
					current.outstandingImages--;
					mutex.release();
					if(initialThreadCompleted) scheduleMobileImages(current);
				}
			}
			if(budget > 0 && Sys.time() - start > budget) break;
		}

		mutex.acquire();
		if(batch != current)
		{
			mutex.release();
			return false;
		}
		loaded = current.completed - current.ready.length;
		mutex.release();
		if(current.limitImages && initialThreadCompleted) scheduleMobileImages(current);
		return (loaded >= loadMax && initialThreadCompleted);
	}

	static function finishImage(item:ReadFile):Void
	{
		if(Paths.currentTrackedAssets.exists(item.key)) return;

		var bitmap:BitmapData = null;
		if(item.astc == true)
		{
			bitmap = backend.AstcDecoder.gpuBitmap(item.bytes, item.file, true);
			if(bitmap == null)
			{
				var pixels:backend.PngDecoder.PngPixels = backend.AstcDecoder.decode(item.bytes, item.file);
				if(pixels != null) bitmap = backend.PngDecoder.toBitmapData(pixels);
			}
		}
		else if(item.png != null && item.png.half == true)
		{
			bitmap = backend.TextureQuality.uploadHalf(item.png);
			if(bitmap == null) bitmap = BitmapData.fromFile(backend.MobileStorage.forLime(item.file));
		}
		else if(item.png != null) bitmap = backend.PngDecoder.toBitmapData(item.png);
		else if(item.bytes != null) bitmap = BitmapData.fromBytes(item.bytes);
		else bitmap = OpenFlAssets.getBitmapData(item.file, false);
		var graphic:FlxGraphic = (bitmap != null) ? Paths.cacheBitmap(item.key, null, bitmap, true, item.file) : null;
		if (graphic == null)
			trace('failed to cache image ${item.file}');
		else
			uploadToGPU(graphic.bitmap);
	}

	// The image goes to the graphics card now, on the loading screen (like V-Slice's preloading): otherwise it goes the first time it's
	// drawn, which on a phone can stop the song for a moment, when a character changes or a part of the stage shows up. Its copy in the
	// RAM stays (the pixels can still be read), and it takes the same memory of the graphics card it takes once it's drawn anyway.
	// (With GPU Caching or Texture Quality, and for a giant image (see Paths.isGiant), the image is there already)
	@:access(openfl.display.BitmapData)
	static function uploadToGPU(bitmap:BitmapData):Void
	{
		if(bitmap == null || !bitmap.readable || bitmap.image == null || bitmap.__texture != null) return;
		var context = FlxG.stage.context3D;
		if(context == null) return;
		try
		{
			bitmap.getTexture(context);
		}
		catch(e:Dynamic) {}
	}

	static function finishSound(item:ReadFile):Void
	{
		if(!Paths.currentTrackedSounds.exists(item.file))
		{
			var sound:Sound = null;
			if(item.bytes != null && !backend.SoundLoader.validBytes(item.bytes))
			{
				trace('The sound "${item.file}" is empty or is not one that can be played: it was left out');
				return;
			}
			if(item.bytes != null)
			{
				var buffer:lime.media.AudioBuffer = lime.media.AudioBuffer.fromBytes(item.bytes);
				if(buffer != null) sound = Sound.fromAudioBuffer(buffer);
			}
			else sound = OpenFlAssets.getSound(item.file, false);

			if(sound == null)
			{
				trace('failed to load sound ${item.file}');
				return;
			}
			Paths.currentTrackedSounds.set(item.file, sound);
		}
		Paths.localTrackedAssets.push(item.file);
	}

	public static function loadNextDirectory()
	{
		var directory:String = 'shared';
		var weekDir:String = StageData.forceNextDirectory;
		StageData.forceNextDirectory = null;

		if (weekDir != null && weekDir.length > 0 && weekDir != '') directory = weekDir;

		Paths.setCurrentLevel(directory);
		trace('Setting asset folder to ' + directory);
	}

	static var isIntrusive:Bool = false;
	static function getNextState(target:FlxState, stopMusic = false, intrusive:Bool = true):FlxState
	{
		#if !SHOW_LOADING_SCREEN
		intrusive = false;
		#end

		LoadingState.isIntrusive = intrusive;
		_startPool();
		loadNextDirectory();
		backend.StepLog.add('Loading: the folder of the files is set');

		if(intrusive)
		{
			var state:LoadingState = new LoadingState(target, stopMusic);
			backend.StepLog.add('Loading: the loading screen was made');
			return state;
		}
		
		if (stopMusic && FlxG.sound.music != null)
			FlxG.sound.music.stop();

		// The window doesn't answer to anything during this, so it can't be allowed to last forever
		var waitStart:Float = Sys.time();
		var lastProgress:Float = waitStart;
		var lastLoaded:Int = -1;
		backend.StepLog.add('Loading without a loading screen: waiting for the loading threads');
		while(true)
		{
			if(checkLoaded(0))
			{
				_loaded();
				backend.StepLog.add('Loading threads finished in ' + FlxMath.roundDecimal(Sys.time() - waitStart, 2) + 's');
				break;
			}

			if(loaded != lastLoaded)
			{
				lastLoaded = loaded;
				lastProgress = Sys.time();
			}
			else if(Sys.time() - lastProgress > waitTimeout)
			{
				var report:String = 'The loading threads stopped answering: $loaded of $loadMax things loaded, song prepared: $initialThreadCompleted. Going on without them'
					+ '\nimages: $imagesToPrepare\nsounds: $soundsToPrepare\nmusic: $musicToPrepare\nsongs: $songsToPrepare';
				trace(report);
				backend.StepLog.add(report);
				_loaded();
				break;
			}
			Sys.sleep(0.001);
		}
		return target;
	}

	static var imagesToPrepare:Array<String> = [];
	static var soundsToPrepare:Array<String> = [];
	static var musicToPrepare:Array<String> = [];
	static var songsToPrepare:Array<String> = [];
	public static function prepare(images:Array<String> = null, sounds:Array<String> = null, music:Array<String> = null)
		prepareFor(preparation, images, sounds, music);

	static function prepareFor(id:Int, images:Array<String> = null, sounds:Array<String> = null, music:Array<String> = null)
	{
		// (added to the same lists, which belong to the song being prepared: see `preparation`)
		mutex.acquire();
		if (id != preparation)
		{
			mutex.release();
			return;
		}
		if (images != null) for (image in images) if (!imagesToPrepare.contains(image)) imagesToPrepare.push(image);
		if (sounds != null) for (sound in sounds) soundsToPrepare.push(sound);
		if (music != null) for (track in music) musicToPrepare.push(track);
		mutex.release();
	}

	/**
	 * Which time `prepareToSong()` was called is the one that counts: what an older one (a song left behind, or one whose loading
	 * screen gave up on its threads) finds later is thrown away, so it doesn't end up on the next song's lists or start its loading again.
	 */
	static var preparation:Int = 0;

	static function prepareSong(id:Int, track:String)
	{
		mutex.acquire();
		if (id == preparation) songsToPrepare.push(track);
		mutex.release();
	}

	static var initialThreadCompleted:Bool = true;
	static var dontPreloadDefaultVoices:Bool = false;
	static function _startPool()
	{
		// One for each time something is loaded: this is called from every place that might be the first to need it,
		// and each call made another one. The ones before the last were left with their threads waiting forever
		// (only the last is told to stop when the loading ends), a dozen more threads for every song played
		if(threadPool != null) return;

		#if MULTITHREADED_LOADING
		// Due to the Main thread and Discord thread, we decrease it by 2.
		var threadCount:Int = Std.int(Math.max(1, getCPUThreadsCount() - #if DISCORD_ALLOWED 2 #else 1 #end));
		#else
		var threadCount:Int = 1;
		#end
		threadPool = new FixedThreadPool(threadCount);
	}

	/**
	 * V-Slice's way of opening a song, for the scripts of its mods: `LoadingState.loadPlayState({targetSong: song, targetDifficulty: 'hard'})`,
	 * with the song (or its id), and optionally `practiceMode`, `startTimestamp` (in milliseconds) and `playbackRate`. The song is found
	 * like Freeplay finds it, on the weeks of the mod being played first; its variation is the one for the character picked on Character Select.
	 */
	/**
	 * V-Slice's: goes to a screen (a screen or a function that makes it), stopping the music if asked.
	 */
	public static function transitionToState(state:Dynamic, stopMusic:Bool = false):Void
	{
		if(stopMusic && FlxG.sound.music != null) FlxG.sound.music.stop();
		var next:Dynamic = Reflect.isFunction(state) ? state() : state;
		if(Std.isOfType(next, flixel.FlxState)) MusicBeatState.switchState(next);
	}

	public static function loadPlayState(params:Dynamic, shouldStopMusic:Bool = false, asSubState:Bool = false, ?onConstruct:Dynamic):Void
	{
		if(!songFromParams(params)) return;

		if(shouldStopMusic && FlxG.sound.music != null) FlxG.sound.music.stop();

		@:privateAccess
		if(PlayState._lastLoadedModDirectory != Mods.currentModDirectory) Paths.freeGraphicsFromMemory();

		prepareToSong();
		loadAndSwitchState(new PlayState(), shouldStopMusic);
	}

	/**
	 * Sets up the song V-Slice's `PlayStateParams` ask for (see `loadPlayState()`) as the next one to be played, without opening it:
	 * for the scripts that make the song's screen themselves, `new PlayState(params)` (VS Fliqpy's loading screen). False if it
	 * couldn't be found.
	 */
	public static function songFromParams(params:Dynamic):Bool
	{
		var target:Dynamic = (params != null) ? params.targetSong : null;
		var id:String = Std.isOfType(target, String) ? target : ((target != null && target.id != null) ? Std.string(target.id) : null);
		if(id == null)
		{
			trace('loadPlayState: no song to open');
			return false;
		}
		var key:String = Paths.formatToSongPath(id);

		// (the variation asked for, V-Slice's `targetVariation`: see PolymodCompat.playlistVariation)
		var variation:String = (params.targetVariation != null) ? Std.string(params.targetVariation) : null;
		#if MODS_ALLOWED
		backend.PolymodCompat.playlistVariation = (variation != null && variation != 'default') ? variation : null;
		#end

		// the week that has it: with the variation asked for, the current mod's first
		var week:WeekData = null;
		var weekIndex:Int = -1;
		WeekData.reloadWeekFiles(false);
		for (pass in 0...3)
		{
			for (index => weekName in WeekData.weeksList)
			{
				var candidate:WeekData = WeekData.weeksLoaded.get(weekName);
				if(candidate == null || (pass == 1 && candidate.folder != Mods.currentModDirectory)) continue;
				#if MODS_ALLOWED
				if(pass == 0 && (backend.PolymodCompat.playlistVariation == null
					|| !backend.PolymodCompat.hasVariation(candidate.folder, key, backend.PolymodCompat.playlistVariation))) continue;
				#else
				if(pass == 0) continue;
				#end

				for (entry in candidate.songs)
					if(Paths.formatToSongPath(Std.string(entry[0])) == key)
					{
						week = candidate;
						weekIndex = index;
						break;
					}
				if(week != null) break;
			}
			if(week != null) break;
		}
		if(week == null)
		{
			trace('loadPlayState: no week has the song "$id"');
			return false;
		}

		WeekData.setDirectoryFromWeek(week);
		PlayState.storyWeek = weekIndex;
		Difficulty.loadFromWeek();

		var wanted:String = (params.targetDifficulty != null) ? Paths.formatToSongPath(Std.string(params.targetDifficulty)) : Paths.formatToSongPath(Difficulty.getDefault());
		// (the week has the difficulties shown for the player picked: a variation of another player's, the Pico Mix's "normal" while
		// Boyfriend is picked, isn't on it. V-Slice looks for the difficulty in the variation asked for, so its list is the one used)
		#if MODS_ALLOWED
		if(backend.PolymodCompat.playlistVariation != null && params.targetDifficulty != null
			&& ![for (name in Difficulty.list) Paths.formatToSongPath(name)].contains(wanted))
		{
			var own:Array<String> = backend.PolymodCompat.variationDifficulties(week.folder, key, backend.PolymodCompat.playlistVariation);
			if(own != null && [for (name in own) Paths.formatToSongPath(name)].contains(wanted)) Difficulty.list = own;
		}
		#end
		var difficulty:Int = -1;
		for (index => name in Difficulty.list)
			if(Paths.formatToSongPath(name) == wanted)
				difficulty = index;
		if(difficulty < 0) difficulty = Std.int(Math.max(0, Difficulty.list.indexOf(Difficulty.getDefault())));

		try
		{
			Song.loadFromJson(Highscore.formatSong(key, difficulty), key);
		}
		catch(e:Dynamic)
		{
			trace('loadPlayState: the chart of "$id" could not be loaded: $e');
			return false;
		}
		if(PlayState.SONG == null) return false;

		PlayState.storyDifficulty = difficulty;
		if(params.practiceMode != null) ClientPrefs.data.gameplaySettings.set('practice', params.practiceMode == true);
		if(params.playbackRate != null) ClientPrefs.data.gameplaySettings.set('songspeed', FlxMath.bound(params.playbackRate, 0.5, 3));
		if(params.startTimestamp != null) PlayState.startOnTime = Math.max(0, params.startTimestamp);
		if(!PlayState.isStoryMode) PlayState.storyPlaylist = [key];
		// (opened by a script during a song, the next of the week: after it come the ones the scripts' list still has)
		else if(PlayState.instance != null && FlxG.state == PlayState.instance) funkin.play.PlayStatePlaylist.keepUpcoming(key);
		// (V-Slice's week list has the songs after the one being opened, which its scripts take out of it first: the engine's has
		// the one being played first, and takes it out when it's over)
		else if(PlayState.storyPlaylist == null) PlayState.storyPlaylist = [key];
		else if(PlayState.storyPlaylist.length < 1 || Paths.formatToSongPath(PlayState.storyPlaylist[0]) != key) PlayState.storyPlaylist.insert(0, key);
		return true;
	}

	// Reuse only the list from the matching load. PlayState must still mark every image as in use.
	static var futureImages:{song:SwagSong, mod:String, keys:Array<String>};
	static function findFutureImages(song:SwagSong):Array<String>
	{
		var keys = StageData.laterStageImages(song);
		for(character in StageData.laterCharacters(song))
			for(key in characterImages(character)) if(!keys.contains(key)) keys.push(key);
		return keys;
	}

	/**
	 * What the loading screen read for this song stays until the song ends, even what nothing asked for while its screen was being made: a
	 * mod's `preload` list and what the scripts ask for later were let go right after it, and read again in the middle of the song.
	 */
	public static function keepPrepared(song:SwagSong):Void
	{
		if(song == null || preparedFor != song) return;
		for (image in imagesToPrepare)
		{
			var key:String = 'images/$image';
			#if TRANSLATIONS_ALLOWED key = Language.getFileTranslation(key); #end
			if(key.lastIndexOf('.') < 0) key += '.png';
			if(Paths.currentTrackedAssets.exists(key)) Paths.trackLocal(key);
		}
	}
	static var preparedFor:SwagSong = null;

	public static function takeFutureImages(song:SwagSong):Array<String>
	{
		var prepared = futureImages;
		futureImages = null;
		if(prepared != null && prepared.song == song && prepared.mod == Mods.currentModDirectory && prepared.keys != null)
			return prepared.keys;
		return findFutureImages(song);
	}

	public static function prepareToSong()
	{
		futureImages = null;
		preparedFor = PlayState.SONG;
		var id:Int = ++preparation;
		var late:Array<String> = backend.LateImages.of(PlayState.SONG); //(what its scripts asked for the other times)
		if(PlayState.SONG == null)
		{
			imagesToPrepare = [];
			soundsToPrepare = [];
			musicToPrepare = [];
			songsToPrepare = [];
			loaded = 0;
			loadMax = 0;
			initialThreadCompleted = true;
			isIntrusive = false;
			return;
		}

		_startPool();
		#if (MODS_ALLOWED && HSCRIPT_ALLOWED)
		if(PlayState.SONG.vslice != null) backend.VSliceScripts.prepareBase(threadPool);
		#end
		imagesToPrepare = [];
		soundsToPrepare = [];
		musicToPrepare = [];
		songsToPrepare = [];

		initialThreadCompleted = false;
		givenUp = false;
		var threadsCompleted:Int = 0;
		var threadsMax:Int = 0;
		var startedLoading:Bool = false;

		// Starts loading what was found, once. Whatever happens the song counts as prepared, or the game would wait forever
		function finishPreparing()
		{
			mutex.acquire();
			var first:Bool = !startedLoading && id == preparation;
			startedLoading = true;
			mutex.release();
			if(!first) return;

			backend.StepLog.add('Loading thread: the files to load are known, the ones that don\'t exist are taken out');
			try
			{
				clearInvalids();
				startThreads();
			}
			catch(e:Dynamic)
			{
				trace('ERROR! while starting to load the song: $e');
			}
			initialThreadCompleted = true;
			backend.StepLog.add('Loading thread: $loadMax files are being loaded');
		}

		function completedThread()
		{
			mutex.acquire();
			threadsCompleted++;
			var done:Bool = (threadsCompleted >= threadsMax);
			mutex.release();

			if(done) finishPreparing();
		}

		var song:SwagSong = PlayState.SONG;
		var plan = futureImages = {song:song, mod:Mods.currentModDirectory, keys:null};
		var folder:String = Paths.formatToSongPath(Song.loadedSongName);
		backend.StepLog.add('Preparing the song: the notes\' images and the preload file');
		new Future<Bool>(() -> {
			if(id != preparation) return false;
			// LOAD NOTE IMAGE
			var noteSkin:String = Note.defaultNoteSkin;
			if(PlayState.SONG.arrowSkin != null && PlayState.SONG.arrowSkin.length > 1) noteSkin = PlayState.SONG.arrowSkin;
	
			var customSkin:String = noteSkin + Note.getNoteSkinPostfix();
			if(Paths.fileExists('images/$customSkin.png', IMAGE)) noteSkin = customSkin;
			prepareFor(id, [noteSkin]);
			//

			// LOAD NOTE SPLASH IMAGE
			var noteSplash:String = NoteSplash.defaultNoteSplash;
			if(PlayState.SONG.splashSkin != null && PlayState.SONG.splashSkin.length > 0) noteSplash = PlayState.SONG.splashSkin;
			else noteSplash += NoteSplash.getSplashSkinPostfix();
			prepareFor(id, [noteSplash]);

			try
			{
				var path:String = Paths.json('$folder/preload');
				var json:Dynamic = null;

				#if MODS_ALLOWED
				var moddyFile:String = Paths.modsJson('$folder/preload');
				if (FileSystem.exists(moddyFile)) json = Json.parse(File.getContent(moddyFile));
				else json = Json.parse(File.getContent(path));
				#else
				json = Json.parse(Assets.getText(path));
				#end

				if(json != null)
				{
					var imgs:Array<String> = [];
					var snds:Array<String> = [];
					var mscs:Array<String> = [];
					for (asset in Reflect.fields(json))
					{
						var filters:Int = Reflect.field(json, asset);
						var asset:String = asset.trim();

						if(filters < 0 || StageData.validateVisibility(filters))
						{
							if(asset.startsWith('images/'))
								imgs.push(asset.substr('images/'.length));
							else if(asset.startsWith('sounds/'))
								snds.push(asset.substr('sounds/'.length));
							else if(asset.startsWith('music/'))
								mscs.push(asset.substr('music/'.length));
						}
					}
					prepareFor(id, imgs, snds, mscs);
				}
			}
			catch(e:Dynamic) {}
			return true;
		}, isIntrusive)
		.then((_) -> new Future<Bool>(() -> {
			if(id != preparation) return false;
			backend.StepLog.add('Preparing the song: the stage, the tracks and the player');
			if (song.stage == null || song.stage.length < 1)
				song.stage = StageData.vanillaSongStage(folder);

			var stageData:StageFile = StageData.getStageFile(song.stage);
			if (stageData != null)
			{
				var imgs:Array<String> = [];
				var snds:Array<String> = [];
				var mscs:Array<String> = [];
				if(stageData.preload != null)
				{
					for (asset in Reflect.fields(stageData.preload))
					{
						var filters:Int = Reflect.field(stageData.preload, asset);
						var asset:String = asset.trim();

						if(filters < 0 || StageData.validateVisibility(filters))
						{
							if(asset.startsWith('images/'))
								imgs.push(asset.substr('images/'.length));
							else if(asset.startsWith('sounds/'))
								snds.push(asset.substr('sounds/'.length));
							else if(asset.startsWith('music/'))
								mscs.push(asset.substr('music/'.length));
						}
					}
				}
				
				if (stageData.objects != null)
				{
					for (sprite in stageData.objects)
					{
						if(sprite.type == 'sprite' || sprite.type == 'animatedSprite')
							if((sprite.filters < 0 || StageData.validateVisibility(sprite.filters)) && !imgs.contains(sprite.image))
								imgs.push(sprite.image);
					}
				}
				prepareFor(id, imgs, snds, mscs);
			}
			// (and the ones it changes to while it plays, with the characters)
			var keys = findFutureImages(song);
			prepareFor(id, keys);
			plan.keys = keys;
			prepareFor(id, late);

			// V-Slice songs have other file names (Inst-erect, Voices-bf...), already found by the chart loader
			var vsliceAudio:Dynamic = song.vslice;
			if (vsliceAudio != null)
			{
				var tracks:Array<String> = [vsliceAudio.inst, vsliceAudio.playerVoices, vsliceAudio.opponentVoices, vsliceAudio.voices];
				for (track in tracks)
					if (track != null) prepareSong(id, track);
			}
			else prepareSong(id, '$folder/Inst');

			var player1:String = song.player1;
			var player2:String = song.player2;
			var gfVersion:String = song.gfVersion;
			var prefixVocals:String = (song.needsVoices && vsliceAudio == null) ? '$folder/Voices' : null;
			if (gfVersion == null) gfVersion = 'gf';

			dontPreloadDefaultVoices = false;
			preloadCharacter(player1, prefixVocals, id, true);
			if (!dontPreloadDefaultVoices && prefixVocals != null)
			{
				if(Paths.fileExists('$prefixVocals-Player.${Paths.SOUND_EXT}', SOUND, false, 'songs') && Paths.fileExists('$prefixVocals-Opponent.${Paths.SOUND_EXT}', SOUND, false, 'songs'))
				{
					prepareSong(id, '$prefixVocals-Player');
					prepareSong(id, '$prefixVocals-Opponent');
				}
				else if(Paths.fileExists('$prefixVocals.${Paths.SOUND_EXT}', SOUND, false, 'songs'))
					prepareSong(id, prefixVocals);
			}

			for (own in objects.ExtraCharacter.voicesOf(song)) prepareSong(id, own.key);

			// how many there are is known before the first one starts, or a quick one could finish thinking it was the last
			var loadOpponent:Bool = (player2 != player1);
			var loadGirlfriend:Bool = ((stageData == null || !stageData.hide_girlfriend) && gfVersion != player2 && gfVersion != player1);
			threadsMax = (loadOpponent ? 1 : 0) + (loadGirlfriend ? 1 : 0);

			if (loadOpponent)
			{
				threadPool.run(() -> {
					backend.StepLog.add('Loading thread: reading the opponent $player2');
					#if sys
					if(id == 1 && backend.DirectPlay.has('slowprepare')) Sys.sleep(Std.parseFloat(backend.DirectPlay.option('slowprepare'))); //(for the tests)
					#end
					try { preloadCharacter(player2, prefixVocals, id); } catch (e:Dynamic) {}
					backend.StepLog.add('Loading thread: the opponent was read');
					completedThread();
				});
			}
			if (loadGirlfriend)
			{
				threadPool.run(() -> {
					backend.StepLog.add('Loading thread: reading the girlfriend $gfVersion');
					try { preloadCharacter(gfVersion, null, id); } catch (e:Dynamic) {}
					backend.StepLog.add('Loading thread: the girlfriend was read');
					completedThread();
				});
			}

			backend.StepLog.add('Preparing the song: $threadsMax characters are being read by the loading threads');
			if(threadsMax < 1) finishPreparing();
			return true;
		}, isIntrusive))
		.onError((err:Dynamic) -> {
			trace('ERROR! while preparing song: $err');
			finishPreparing();
		});
	}

	public static function clearInvalids()
	{
		clearInvalidFrom(imagesToPrepare, 'images', '.png', IMAGE);
		clearInvalidFrom(soundsToPrepare, 'sounds', '.${Paths.SOUND_EXT}', SOUND);
		clearInvalidFrom(musicToPrepare, 'music',' .${Paths.SOUND_EXT}', SOUND);
		clearInvalidFrom(songsToPrepare, 'songs', '.${Paths.SOUND_EXT}', SOUND, 'songs');

		for (arr in [imagesToPrepare, soundsToPrepare, musicToPrepare, songsToPrepare])
			while (arr.contains(null))
				arr.remove(null);
	}

	static function clearInvalidFrom(arr:Array<String>, prefix:String, ext:String, type:AssetType, ?parentFolder:String = null)
	{
		for (folder in arr.copy())
		{
			var nam:String = folder.trim();
			if(nam.endsWith('/'))
			{
				for (subfolder in Mods.directoriesWithFile(Paths.getSharedPath(), '$prefix/$nam'))
				{
					for (file in FileSystem.readDirectory(subfolder))
					{
						if(file.endsWith(ext))
						{
							var toAdd:String = nam + haxe.io.Path.withoutExtension(file);
							if(!arr.contains(toAdd)) arr.push(toAdd);
						}
					}
				}

				//trace('Folder detected! ' + folder);
			}
		}

		var i:Int = 0;
		while(i < arr.length)
		{

			var member:String = arr[i];
			var myKey = '$prefix/$member$ext';
			if(parentFolder == 'songs') myKey = '$member$ext';

			//trace('attempting on $prefix: $myKey');
			var doTrace:Bool = false;
			if(member.endsWith('/') || (!Paths.fileExists(myKey, type, false, parentFolder) && (doTrace = true)))
			{
				arr.remove(member);
				if(doTrace) trace('Removed invalid $prefix: $member');
			}
			else i++;
		}
	}

	public static function startThreads()
	{
		var current = new PreloadBatch();
		current.limitImages = #if mobile true #else backend.DirectPlay.has('phoneui') #end;
		if(current.limitImages) current.images = imagesToPrepare.copy();
		// (the song's tracks played straight from their files aren't loaded here, see Paths.songStreamFile)
		#if (sys && lime_vorbis)
		songsToPrepare = [for (song in songsToPrepare) if (Paths.songStreamFile(song) == null) song];
		#end
		loadMax = imagesToPrepare.length + soundsToPrepare.length + musicToPrepare.length + songsToPrepare.length;
		loaded = 0;
		givenUp = false;
		imageSeconds = 0;
		soundSeconds = 0;
		_startPool();
		replaceBatch(current);

		for (sound in soundsToPrepare) submitFile(current, () -> preloadSound('sounds/$sound'));
		for (music in musicToPrepare) submitFile(current, () -> preloadSound('music/$music'));
		for (song in songsToPrepare) submitFile(current, () -> preloadSound(song, 'songs', true, false));
		if(current.limitImages) scheduleMobileImages(current);
		else
			for (image in imagesToPrepare) submitFile(current, () -> preloadGraphic(image));
	}

	// Start a pair immediately, then refill slots as the main thread consumes images. A slot covers both
	// decoding and waiting for upload, so a queue of decoded character sheets cannot build up.
	static function scheduleMobileImages(current:PreloadBatch):Void
	{
		while(true)
		{
			mutex.acquire();
			if(current != batch || current.outstandingImages >= 2 || current.nextImage >= current.images.length)
			{
				mutex.release();
				break;
			}
			var key = current.images[current.nextImage++];
			current.outstandingImages++;
			mutex.release();
			submitFile(current, () -> preloadGraphic(key, current), true);
		}
	}

	static function submitFile(current:PreloadBatch, read:Void->ReadFile, limitedImage:Bool = false):Void
	{
		threadPool.run(() -> {
			var item:ReadFile = null;
			try { item = read(); }
			catch(e:Dynamic) { trace('ERROR! fail on preloading file: $e'); }
			mutex.acquire();
			if(item != null && current == batch) current.ready.push(item);
			else if(limitedImage) current.outstandingImages--;
			current.completed++;
			mutex.release();
		});
	}

	/**
	 * The images of a character, as they're asked for (its spritesheets, or the first spritemap of its texture atlas).
	 */
	public static function characterImages(char:String):Array<String>
	{
		var images:Array<String> = [];
		if(char == null || char.length < 1) return images;
		try
		{
			var path:String = Paths.getPath('characters/$char.json', TEXT);
			#if MODS_ALLOWED
			var character:Dynamic = PolymodCompat.getSongCharacterFile(char, false, path);
			if(character == null) character = Json.parse(File.getContent(path));
			#else
			var character:Dynamic = Json.parse(Assets.getText(path));
			#end

			var img:String = Std.string(character.image).trim();
			#if flxanimate
			var animToFind:String = Paths.getPath('images/$img/Animation.json', TEXT);
			if(#if MODS_ALLOWED FileSystem.exists(animToFind) || #end Assets.exists(animToFind))
			{
				for (i in 0...10)
				{
					var spritemap:String = '$img/spritemap' + ((i == 0) ? '' : '$i');
					if(Paths.fileExists('images/$spritemap.png', IMAGE))
					{
						images.push(spritemap);
						break;
					}
				}
				return images;
			}
			#end
			for (file in img.split(','))
				images.push(file.trim());
		}
		catch(e:Dynamic) {}
		return images;
	}

	inline private static function preloadCharacter(char:String, ?prefixVocals:String, id:Int, isPlayer:Bool = false)
	{
		if(char == null || char.length < 1 || id != preparation) return; //(a song without that character, or one left behind)
		try
		{
			var path:String = Paths.getPath('characters/$char.json', TEXT);
			#if MODS_ALLOWED
			// characters of V-Slice mods have their file somewhere else, without this their images were left for the song itself to load
			var character:Dynamic = PolymodCompat.getSongCharacterFile(char, false, path);
			if(character == null) character = Json.parse(File.getContent(path));
			#else
			var character:Dynamic = Json.parse(Assets.getText(path));
			#end

			var isAnimateAtlas:Bool = false;
			var img:String = character.image;
			img = img.trim();
			#if flxanimate
			var animToFind:String = Paths.getPath('images/$img/Animation.json', TEXT);
			if (#if MODS_ALLOWED FileSystem.exists(animToFind) || #end Assets.exists(animToFind))
				isAnimateAtlas = true;
			#end

			var images:Array<String> = [];
			if(!isAnimateAtlas)
			{
				for (file in img.split(',')) images.push(file.trim());
			}
			#if flxanimate
			else images = atlasPages(img);

			// The other atlases and spritesheets its animations are on (V-Slice's "multianimateatlas" characters, like Boyfriend with his
			// deaths): the song itself read them as it made the character, on the game's thread (77 ms on Bopeebo). V-Slice 0.9 asks
			// for them too (MultiAnimateAtlasCharacter.queryAssets). The ones that don't exist are taken out by clearInvalids()
			var animations:Array<Dynamic> = character.animations;
			if(animations != null)
				for (anim in animations)
				{
					if(anim == null) continue;
					var other:Dynamic = Reflect.field(anim, 'atlas');
					if(Std.isOfType(other, String) && other.length > 0 && other != img)
						for (page in atlasPages(other)) if(!images.contains(page)) images.push(page);
					var sheet:Dynamic = Reflect.field(anim, 'sheet');
					if(Std.isOfType(sheet, String) && sheet.length > 0)
						for (one in (sheet:String).split(','))
							if(one.trim().length > 0 && !images.contains(one.trim())) images.push(one.trim());
				}
			#end

			// the other characters are being read by other threads at the same time
			mutex.acquire();
			if(id == preparation)
				for (image in images)
					if(!imagesToPrepare.contains(image)) imagesToPrepare.push(image);
			mutex.release();
	
			if (prefixVocals != null && character.vocals_file != null && character.vocals_file.length > 0
				&& Paths.fileExists(prefixVocals + '-' + character.vocals_file + '.' + Paths.SOUND_EXT, SOUND, false, 'songs')) //(a song without it uses the usual tracks)
			{
				mutex.acquire();
				if(id == preparation)
				{
					songsToPrepare.push(prefixVocals + "-" + character.vocals_file);
					if(isPlayer) dontPreloadDefaultVoices = true;
				}
				mutex.release();
			}
		}
		catch(e:haxe.Exception)
		{
			trace(e.details());
		}
	}

	#if flxanimate
	// The images of a texture atlas' folder: its first "spritemap" and the ones after it of an atlas that didn't fit in one
	// (see Paths.readAtlasFiles)
	static function atlasPages(folder:String):Array<String>
	{
		var pages:Array<String> = [];
		for (i in 0...10)
		{
			var name:String = (i == 0) ? 'spritemap' : 'spritemap$i';
			if(!Paths.fileExists('images/$folder/$name.png', IMAGE)) continue;
			pages.push('$folder/$name');
			for (page in (i + 1)...10)
			{
				if(!Paths.fileExists('images/$folder/spritemap$page.png', IMAGE)) break;
				pages.push('$folder/spritemap$page');
			}
			break;
		}
		return pages;
	}
	#end

	// Workers read the sound. The game thread constructs it in finishSound().
	static function preloadSound(key:String, ?path:String, ?modsAllowed:Bool = true, ?beepOnNull:Bool = true):ReadFile
	{
		var file:String = Paths.getPath(Language.getFileTranslation(key) + '.${Paths.SOUND_EXT}', SOUND, path, modsAllowed);

		//trace('precaching sound: $file');
		if(!Paths.currentTrackedSounds.exists(file))
		{
			#if sys
			if (FileSystem.exists(file))
			{
				return {file: file, key: file, bytes: sys.io.File.getBytes(file), isSound: true};
			}
			#end
			if (OpenFlAssets.exists(file, SOUND))
			{
				return {file: file, key: file, bytes: null, isSound: true};
			}
			if (beepOnNull) trace('SOUND NOT FOUND: $key, PATH: $path');
			return null;
		}
		return {file: file, key: file, bytes: null, isSound: true}; //(already loaded: only kept for this song)
	}

	// Budget for decoded pixels waiting for the main thread, independently of the texture cache.
	// One larger image may use the budget alone. With two jobs at most, only one decoder can wait.
	static inline final IMAGE_BUDGET = 32 * 1024 * 1024;

	static function reserveImage(current:PreloadBatch, size:Float):Bool
	{
		mutex.acquire();
		while(batch == current && current.reserved > 0 && current.reserved + size > IMAGE_BUDGET)
		{
			current.waiting = true;
			mutex.release();
			current.available.wait();
			mutex.acquire();
			current.waiting = false;
		}
		var active = batch == current;
		if(active)
		{
			current.reserved += size;
			current.peakReserved = Math.max(current.peakReserved, current.reserved);
		}
		mutex.release();
		return active;
	}

	// Called with mutex held, after upload or on a decode error.
	static function releaseReservation(current:PreloadBatch, item:ReadFile):Void
	{
		if(item.reservation == null) return;
		current.reserved -= item.reservation;
		item.reservation = null;
		if(current.waiting) current.available.release();
	}

	static function imageBytes(bytes:haxe.io.Bytes, astc:Bool, dds:Bool):Float
	{
		var width:Int = 0;
		var height:Int = 0;
		if(astc && bytes.length >= 16)
		{
			width = bytes.get(7) | (bytes.get(8) << 8) | (bytes.get(9) << 16);
			height = bytes.get(10) | (bytes.get(11) << 8) | (bytes.get(12) << 16);
		}
		else if(dds && bytes.length >= 20)
		{
			width = bytes.getInt32(16);
			height = bytes.getInt32(12);
		}
		else if(bytes.length >= 24 && bytes.getString(12, 4) == 'IHDR')
		{
			width = @:privateAccess backend.PngDecoder.readInt(bytes, 16);
			height = @:privateAccess backend.PngDecoder.readInt(bytes, 20);
		}
		return Math.max(bytes.length, 4.0 * width * height);
	}

	static function preloadGraphic(key:String, ?current:PreloadBatch):ReadFile
	{
		var requestKey:String = 'images/$key';
		#if TRANSLATIONS_ALLOWED requestKey = Language.getFileTranslation(requestKey); #end
		if(requestKey.lastIndexOf('.') < 0) requestKey += '.png';
		if(Paths.currentTrackedAssets.exists(requestKey)) return null;
		var file = backend.ClassicBF.file(Paths.getPath(requestKey, IMAGE));
		var item:ReadFile = {file: file, key: requestKey, bytes: null, isSound: false};
		#if sys
		if(FileSystem.exists(file))
		{
			var bytes = sys.io.File.getBytes(file);
			var astc = backend.AstcDecoder.isAstc(file);
			var dds = backend.DdsDecoder.isDds(file);
			var direct = astc && backend.AstcDecoder.canGoAsIs(bytes, file);
			if(current != null)
			{
				var size = direct ? bytes.length : imageBytes(bytes, astc, dds);
				if(!reserveImage(current, size)) return null;
				item.reservation = size;
			}
			try
			{
				if(direct)
				{
					item.astc = true;
					item.bytes = bytes;
				}
				else
				{
					item.png = astc ? backend.AstcDecoder.decode(bytes, file) :
						dds ? backend.DdsDecoder.decode(bytes, file) : backend.PngDecoder.decode(bytes,
							current != null && current.limitImages && ClientPrefs.data.textureQuality == 'Half');
					if(item.png == null)
					{
						if(astc || dds) throw 'could not decode $file';
						item.bytes = bytes; // Lime can read PNG variants outside our decoder.
					}
				}
				return item;
			}
			catch(e:Dynamic)
			{
				if(current != null)
				{
					mutex.acquire();
					releaseReservation(current, item);
					mutex.release();
				}
				throw e;
			}
		}
		#end
		if(OpenFlAssets.exists(file, IMAGE)) return item;
		trace('no such image $key exists');
		return null;
	}

	#if cpp
	@:functionCode('
		return std::thread::hardware_concurrency();
    	')
	@:noCompletion
    	public static function getCPUThreadsCount():Int
    	{
        	return -1;
    	}
    	#end
}

private class PreloadBatch
{
	public var ready:Array<ReadFile> = [];
	public var completed:Int = 0;
	public var limitImages:Bool = false;
	public var images:Array<String>;
	public var nextImage:Int = 0;
	public var outstandingImages:Int = 0;
	public var reserved:Float = 0;
	public var peakReserved:Float = 0;
	public var waiting:Bool = false;
	public var available = new sys.thread.Lock();
	public function new() {}
}

// A file a loading thread read, for the game's thread to turn into an image or a sound (`bytes` is null for the game's own assets)
typedef ReadFile = {file:String, key:String, bytes:haxe.io.Bytes, ?png:backend.PngDecoder.PngPixels, isSound:Bool, ?astc:Bool, ?reservation:Float};
