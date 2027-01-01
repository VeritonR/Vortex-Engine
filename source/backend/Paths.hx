package backend;

import flixel.graphics.frames.FlxFrame.FlxFrameAngle;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.FlxGraphic;
import flixel.math.FlxRect;
import flixel.system.FlxAssets;

import openfl.display.BitmapData;
import openfl.display3D.textures.RectangleTexture;
import openfl.utils.AssetType;
import openfl.utils.Assets as OpenFlAssets;
import openfl.system.System;
import openfl.geom.Rectangle;

import lime.utils.Assets;
import flash.media.Sound;

import haxe.Json;


#if MODS_ALLOWED
import backend.Mods;
#end

#if MODS_ALLOWED
// (see `Paths.findInMods()`)
private typedef SearchedFile = {path:String, there:Bool, wait:Float, until:Float};
#end

@:access(openfl.display.BitmapData)
class Paths
{
	inline public static var SOUND_EXT = #if web "mp3" #else "ogg" #end;
	inline public static var VIDEO_EXT = "mp4";

	public static function excludeAsset(key:String) {
		if (!dumpExclusions.contains(key))
			dumpExclusions.push(key);
	}

	public static var dumpExclusions:Array<String> = ['assets/shared/music/freakyMenu.$SOUND_EXT'];
	// haya I love you for the base cache dump I took to the max

	public static function clearUnusedMemory()
	{
		var localAssets:Map<String, Bool> = [];

		for (key in localTrackedAssets)
			localAssets.set(key, true);

		for (key in currentTrackedAssets.keys())
		{
			if (!localAssets.exists(key) && !dumpExclusions.contains(key))
			{
				destroyGraphic(currentTrackedAssets.get(key));
				currentTrackedAssets.remove(key);
			}
		}

		// run the garbage collector for good measure lmfao
		System.gc();
	}

	//public static function clearUnusedMemory()
	//{
		// clear non local assets in the tracked assets list
	//	for (key in currentTrackedAssets.keys())
	//	{
			// if it is not currently contained within the used local assets
	//		if (!localTrackedAssets.contains(key) && !dumpExclusions.contains(key))
	//		{
	//			destroyGraphic(currentTrackedAssets.get(key)); // get rid of the graphic
	//			currentTrackedAssets.remove(key); // and remove the key from local cache map
	//		}
	//	}

		// run the garbage collector for good measure lmfao
	//	System.gc();
	//}

	// define the locally tracked assets
	public static var localTrackedAssets:Array<String> = [];

	// Each asset once on that list: images are asked for on every note hit, and it grew by thousands in a song
	static var trackedKeys:Map<String, Bool> = [];
	static var trackedList:Array<String> = null;
	static var trackedCount:Int = 0;

	public static function trackLocal(key:String):Void
	{
		if(trackedList != localTrackedAssets || trackedCount > localTrackedAssets.length) forgetTracked();
		while(trackedCount < localTrackedAssets.length) trackedKeys.set(localTrackedAssets[trackedCount++], true); //(what others put there)
		if(trackedKeys.exists(key)) return;

		localTrackedAssets.push(key);
		trackedKeys.set(key, true);
		trackedCount++;
	}

	static function forgetTracked():Void
	{
		trackedList = localTrackedAssets;
		trackedCount = 0;
		trackedKeys.clear();
	}

	/**
	 * Takes an asset off the list of the ones in use.
	 */
	public static function untrackLocal(key:String):Void
	{
		localTrackedAssets.remove(key);
		forgetTracked();
	}

	@:access(flixel.system.frontEnds.BitmapFrontEnd._cache)
	public static function clearStoredMemory()
	{
		#if flxanimate
		atlasFiles.clear();
		atlasFilesSize = 0;
		flxanimate.PsychFlxAnimate.forgetSharedBoxes();
		#end

		// clear anything not in the tracked assets list
		for (key in FlxG.bitmap._cache.keys())
		{
			if (!currentTrackedAssets.exists(key))
				destroyGraphic(FlxG.bitmap.get(key));
		}

		// clear all sounds that are cached
		for (key => asset in currentTrackedSounds)
		{
			if (!localTrackedAssets.contains(key) && !dumpExclusions.contains(key) && asset != null)
			{
				Assets.cache.clear(key);
				currentTrackedSounds.remove(key);
			}
		}
		// flags everything to be cleared out next unused memory clear
		localTrackedAssets = [];
		#if !html5 openfl.Assets.cache.clear("songs"); #end
	}

	public static function freeGraphicsFromMemory()
	{
		var protectedGfx:Array<FlxGraphic> = [];
		function checkForGraphics(spr:Dynamic)
		{
			try
			{
				var grp:Array<Dynamic> = Reflect.getProperty(spr, 'members');
				if(grp != null)
				{
					//trace('is actually a group');
					for (member in grp)
					{
						checkForGraphics(member);
					}
					return;
				}
			}

			//trace('check...');
			try
			{
				var gfx:FlxGraphic = Reflect.getProperty(spr, 'graphic');
				if(gfx != null)
				{
					protectedGfx.push(gfx);
					//trace('gfx added to the list successfully!');
				}
			}
			//catch(haxe.Exception) {}

			// A sprite's frames can come from more images than its own graphic: texture atlases split in pages, multi atlases,
			// and atlases that had one of their sprites swapped (the album of the V-Slice Freeplay). Drawing a frame of a destroyed image crashes the game
			if(spr != null)
			{
				var spriteFrames:Dynamic = Reflect.getProperty(spr, 'frames');
				if(spriteFrames != null && Std.isOfType(spriteFrames, flixel.graphics.frames.FlxFramesCollection))
				{
					var frames:flixel.graphics.frames.FlxFramesCollection = cast spriteFrames;
					if(frames.frames == null) return;

					var lastParent:FlxGraphic = null;
					for (frame in frames.frames)
					{
						if(frame == null || frame.parent == null || frame.parent == lastParent) continue;

						lastParent = frame.parent;
						if(!protectedGfx.contains(lastParent)) protectedGfx.push(lastParent);
					}
				}

				// and the texture atlas a sprite draws in its place (V-Slice's `FunkinSprite`: the animation a Freeplay card plays when a song
				// is picked, shown while the next one loads, had its image thrown away and crashed the game)
				var atlas:Dynamic = (Std.isOfType(spr, funkin.graphics.FunkinSprite)) ? Reflect.getProperty(spr, 'atlas') : null;
				if(atlas != null && atlas != spr) checkForGraphics(atlas);
			}
		}

		for (member in FlxG.state.members)
			checkForGraphics(member);

		if(FlxG.state.subState != null)
			for (member in FlxG.state.subState.members)
				checkForGraphics(member);

		for (key in currentTrackedAssets.keys())
		{
			// if it is not currently contained within the used local assets
			if (!dumpExclusions.contains(key))
			{
				var graphic:FlxGraphic = currentTrackedAssets.get(key);
				if(!protectedGfx.contains(graphic))
				{
					destroyGraphic(graphic); // get rid of the graphic
					currentTrackedAssets.remove(key); // and remove the key from local cache map
					//trace('deleted $key');
				}
			}
		}
	}

	inline static function destroyGraphic(graphic:FlxGraphic)
	{
		// free some gpu memory
		if (graphic != null && graphic.bitmap != null && graphic.bitmap.__texture != null)
			graphic.bitmap.__texture.dispose();
		if (graphic != null) GPUImages.forget(graphic.bitmap);
		if (graphic != null && graphic.key != null) forgetGPUImage(graphic.key);
		FlxG.bitmap.remove(graphic);
	}

	/**
	 * Images whose pixels are only on the graphics card (GPU Caching, or Texture Quality's smaller copy): their key and the file they
	 * came from (null when it isn't known). Nothing can read them there, so the file is read again when something asks for them (see
	 * `backend.GPUImages`), and when the phone throws away what was on its graphics card (leaving the app and coming back, on some phones).
	 */
	static var gpuImages:Map<String, String> = [];
	static var watchingContext:Bool = false;

	public static function keepOnGPU(key:String, file:String, bitmap:BitmapData):Void
	{
		bitmap.gpuFile = file;
		gpuImages.set(key, file);
		if (watchingContext || FlxG.stage == null || FlxG.stage.window == null) return;
		watchingContext = true;
		FlxG.stage.window.onRenderContextRestored.add(function(_) restoreGPUImages());
	}

	static function forgetGPUImage(key:String):Void
	{
		ScreenCover.forgetEdges(key);
		gpuImages.remove(key);
	}

	// (its colors in the order OpenFL's images have them: red and blue were swapped on the ones sent to the graphics card again)
	public static function readImageFile(file:String):lime.graphics.Image
	{
		if (file == null) return null;
		try
		{
			#if MODS_ALLOWED
			if (FileSystem.exists(file))
			{
				var image:lime.graphics.Image = AstcDecoder.imageFromAnyFile(file);
				if (image != null && image.format != BGRA32) image.format = BGRA32;
				return image;
			}
			#end
			if (OpenFlAssets.exists(file, IMAGE))
			{
				var bitmap:BitmapData = OpenFlAssets.getBitmapData(file, false);
				if (bitmap != null && bitmap.image != null) return bitmap.image.clone();
			}
		}
		catch (e:Dynamic) {}
		return null;
	}

	/**
	 * The pixels of an image that can be read (for its colors). If they're only on the graphics card, they're read again from its file
	 * (see `backend.GPUImages`).
	 */
	public static function readablePixels(graphic:FlxGraphic):BitmapData
	{
		if (graphic == null || graphic.bitmap == null) return null;
		var bitmap:BitmapData = graphic.bitmap;
		if (bitmap.image == null) GPUImages.bringBack(bitmap, false);
		return bitmap;
	}

	/**
	 * Sends the images that were only on the graphics card to it again, from their files: after the phone threw away what was on it,
	 * they would be black or not there at all.
	 */
	public static function restoreGPUImages():Void
	{
		var restored:Int = 0;
		for (key in [for (key in gpuImages.keys()) key])
		{
			var graphic:FlxGraphic = FlxG.bitmap.get(key);
			if (graphic == null || graphic.bitmap == null)
			{
				gpuImages.remove(key);
				continue;
			}
			var bitmap:BitmapData = graphic.bitmap;
			// (a script changed it: its pixels are in the RAM, and OpenFL sends them again)
			if (bitmap.gpuFile == null && bitmap.image != null)
			{
				gpuImages.remove(key);
				continue;
			}
			// (an ".astc" image that was there as it is goes back the same way, see AstcDecoder.gpuBitmap())
			if (bitmap.image == null && AstcDecoder.isAstc(gpuImages.get(key)) && AstcDecoder.restoreTexture(bitmap, gpuImages.get(key)))
			{
				restored++;
				continue;
			}
			var image = readImageFile(gpuImages.get(key));
			if (image == null) continue;

			bitmap.__texture = null;
			bitmap.__textureContext = null;
			bitmap.__textureVersion = -1;
			bitmap.image = image;
			// (smaller again if Texture Quality had made it so; otherwise it's sent as it is the next time it's drawn, and let go of then)
			if (!backend.TextureQuality.lighten(bitmap) && bitmap.image != null) bitmap.image.premultiplied = true;
			restored++;
		}
		trace('Images sent to the graphics card again: $restored');
	}

	static public var currentLevel:String;
	static public function setCurrentLevel(name:String)
		currentLevel = name.toLowerCase();

	public static function getPath(file:String, ?type:AssetType = TEXT, ?parentfolder:String, ?modsAllowed:Bool = true):String
	{
		#if MODS_ALLOWED
		if(modsAllowed)
		{
			var customFile:String = file;
			if (parentfolder != null) customFile = '$parentfolder/$file';

			var modded:String = modFolders(customFile);
			if(MobileStorage.exists(modded)) return modded;
		}
		#end

		// (MobileStorage.realPath(): on phones the files are found whatever their capital letters, like on Windows)
		if (parentfolder != null)
			return MobileStorage.realPath(getFolderPath(file, parentfolder));

		if (currentLevel != null && currentLevel != 'shared')
		{
			var levelPath = MobileStorage.realPath(getFolderPath(file, currentLevel));
			if (OpenFlAssets.exists(levelPath, type))
				return levelPath;
		}

		var sharedPath:String = MobileStorage.realPath(getSharedPath(file));
		#if sys
		// Not there: one of the game's other libraries may have it (a V-Slice mod's stage that uses the base game's "stageback"
		// of week 1 without saying which library it's in). Only looked for when it's nowhere else, and only once for each file
		if (!OpenFlAssets.exists(sharedPath, type) && !FileSystem.exists(sharedPath))
		{
			var found:String = libraryFallbacks.get(file);
			if (found == null)
			{
				found = '';
				for (library in listLibraries())
				{
					var libraryPath:String = getFolderPath(file, library);
					if (FileSystem.exists(libraryPath)) { found = libraryPath; break; }
				}
				libraryFallbacks.set(file, found);
			}
			if (found.length > 0) return found;
		}
		#end
		return sharedPath;
	}

	#if sys
	static var libraryFallbacks:Map<String, String> = [];
	static var libraries:Array<String> = null;

	// The folders of "assets" that are libraries of the game (the weeks), "shared" and the engine's own ones left out
	static function listLibraries():Array<String>
	{
		if (libraries != null) return libraries;
		libraries = [];
		if (FileSystem.exists('assets') && FileSystem.isDirectory('assets'))
			for (name in FileSystem.readDirectory('assets'))
				if (!['shared', 'base_game', 'fonts', 'videos', 'embed', 'translations'].contains(name) && FileSystem.isDirectory('assets/$name'))
					libraries.push(name);
		libraries.sort((a, b) -> (a < b) ? -1 : ((a > b) ? 1 : 0));
		return libraries;
	}
	#end

	inline static public function getFolderPath(file:String, folder = "shared")
		return 'assets/$folder/$file';

	inline public static function getSharedPath(file:String = '')
		return 'assets/shared/$file';

	inline static public function txt(key:String, ?folder:String)
		return getPath('data/$key.txt', TEXT, folder, true);

	inline static public function xml(key:String, ?folder:String)
		return getPath('data/$key.xml', TEXT, folder, true);

	inline static public function json(key:String, ?folder:String)
		return getPath('data/$key.json', TEXT, folder, true);

	inline static public function shaderFragment(key:String, ?folder:String)
		return getPath('shaders/$key.frag', TEXT, folder, true);

	inline static public function shaderVertex(key:String, ?folder:String)
		return getPath('shaders/$key.vert', TEXT, folder, true);

	inline static public function lua(key:String, ?folder:String)
		return getPath('$key.lua', TEXT, folder, true);

	#if sys
	/**
	 * If it's where a video already is, not its name: V-Slice 0.9 has them in any folder ("mods/(mod)/ui/(menu)/videos/x.mp4").
	 */
	public static function isWholeVideoPath(path:String):Bool
	{
		if(path == null || path.indexOf('.') < 0) return false;
		if(!path.startsWith('assets/') #if MODS_ALLOWED && !path.startsWith(mods()) #end) return false;
		return FileSystem.exists(path) && !FileSystem.isDirectory(path);
	}
	#end

	static public function video(key:String)
	{
		#if sys
		if(isWholeVideoPath(key)) return key;
		#end

		// The name can come with its extension, and the videos of V-Slice aren't all of the same kind
		var names:Array<String> = ['$key.$VIDEO_EXT'];
		var dot:Int = key.lastIndexOf('.');
		if(dot > 0 && ['mp4', 'mkv', 'mov', 'webm', 'avi'].contains(key.substr(dot + 1).toLowerCase())) names = [key];
		else names = names.concat(['$key.mkv', '$key.mov', '$key.webm']);

		#if MODS_ALLOWED
		for (name in names)
		{
			var file:String = modFolders('videos/$name');
			if(FileSystem.exists(file)) return file;
		}
		#end
		#if sys
		for (name in names)
			if(FileSystem.exists('assets/videos/$name'))
				return 'assets/videos/$name';
		#end
		return 'assets/videos/${names[0]}';
	}

	inline static public function sound(key:String, ?modsAllowed:Bool = true):Sound
		return returnSound('sounds/$key', modsAllowed);

	static public function music(key:String, ?modsAllowed:Bool = true):Sound
	{
		// (the menus' music is the one the player picked, see the "Menu Music" option)
		var picked:Sound = MenuMusic.get(key);
		if(picked != null) return picked;
		#if HSCRIPT_ALLOWED
		// (or what a V-Slice script puts in its place)
		if(modsAllowed && hxc.HxcPatches.any)
		{
			var patched:Sound = MenuMusic.fromPatches(key);
			if(patched != null) return patched;
		}
		#end
		// (the menus' own music with the Stream Audio option: played from its file, it isn't kept whole the whole game, 19 MB. A new
		// stream each time, like streamMusic())
		#if (sys && lime_vorbis)
		if(key == 'freakyMenu' && modsAllowed && ClientPrefs.data.streamAudio) return MenuMusic.asked(key, streamMusic(key));
		#end
		return MenuMusic.asked(key, returnSound('music/$key', modsAllowed));
	}

	public static function pauseMusic(key:String):Sound
		return streamMusic(key);

	// Pause and game over each need their own seekable stream. Do not put a
	// shared cursor in the cache used by scripts and song audio.
	public static function streamMusic(key:String):Sound
	{
		#if (sys && lime_vorbis)
		var picked = MenuMusic.get(key);
		if(picked != null) return picked;
		var file = SoundLoader.getFile('music/$key');
		if(!currentTrackedSounds.exists(file) && file.toLowerCase().endsWith('.ogg') && SoundLoader.streamable(file))
		{
			var stream = SoundLoader.openStream(file);
			if(stream != null) return stream;
		}
		#end
		return returnSound('music/$key');
	}

	/**
	 * Where the instrumental of a song is inside of the "songs" folder, without its extension: what `returnSound()` is given to load it.
	 */
	static public function instKey(song:String):String
	{
		#if MODS_ALLOWED
		var vslice:Dynamic = PolymodCompat.getSongAudio(song);
		if(vslice != null) return vslice.inst;
		#end
		return '${formatToSongPath(song)}/Inst';
	}

	static public function inst(song:String, ?modsAllowed:Bool = true):Sound
	{
		return returnSound(instKey(song), 'songs', modsAllowed);
	}

	/**
	 * Where a vocals track of a song is inside of the "songs" folder, null if the song is known not to have it.
	 */
	static public function voicesKey(song:String, postfix:String = null):String
	{
		#if MODS_ALLOWED
		// V-Slice songs name their vocals after the characters (Voices-bf-erect...), the chart loader already found the right files.
		// The postfix here is either "Player", "Opponent" or a character's "vocals_file", anything but "Opponent" is taken as the player's track
		var vslice:Dynamic = PolymodCompat.getSongAudio(song);
		if(vslice != null) return (postfix == null) ? vslice.voices : ((postfix == 'Opponent') ? vslice.opponentVoices : vslice.playerVoices);
		#end

		var songKey:String = '${formatToSongPath(song)}/Voices';
		if(postfix != null) songKey += '-' + postfix;
		return songKey;
	}

	static public function voices(song:String, postfix:String = null, ?modsAllowed:Bool = true):Sound
	{
		var songKey:String = voicesKey(song, postfix);
		return (songKey != null) ? returnSound(songKey, 'songs', modsAllowed, false) : null;
	}

	/**
	 * A vocal track of a song for one of its characters. A character can have a track of its own (the "vocals_file" of its file,
	 * which is what the track's name ends with): a song that doesn't have that one is sung with the usual track of the character's side,
	 * "Voices-Player" or "Voices-Opponent". Null if the song has neither.
	 */
	static public function characterVoices(song:String, vocalsFile:String, opponent:Bool):Sound
	{
		var usual:String = opponent ? 'Opponent' : 'Player';
		if(vocalsFile != null && vocalsFile.length > 0 && vocalsFile != usual)
		{
			var own:Sound = voices(song, vocalsFile);
			if(own != null) return own;
		}
		return voices(song, usual);
	}

	inline static public function soundRandom(key:String, min:Int, max:Int, ?modsAllowed:Bool = true)
		return sound(key + FlxG.random.int(min, max), modsAllowed);

	public static var currentTrackedAssets:Map<String, FlxGraphic> = [];
	static public function image(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxGraphic
	{
		key = Language.getFileTranslation('images/$key') + '.png';
		var bitmap:BitmapData = null;
		#if MODS_ALLOWED
		if (recordedFiles != null) modFolders(key); //(one already read is taken from memory, without looking for its file)
		#end
		#if SEASONAL_THEMES
		// (the picture of a time of the year's theme, inside the game: see backend.Seasonal. Kept in memory under its own name)
		if (parentFolder == null)
		{
			var seasonal:String = backend.Seasonal.imageFor(key);
			if (seasonal != null && OpenFlAssets.exists(seasonal, IMAGE))
			{
				if (currentTrackedAssets.exists(seasonal))
				{
					trackLocal(seasonal);
					return currentTrackedAssets.get(seasonal);
				}
				return cacheBitmap(seasonal, null, OpenFlAssets.getBitmapData(seasonal), allowGPU, seasonal);
			}
		}
		#end
		if (currentTrackedAssets.exists(key))
		{
			if (LateImages.watching) LateImages.ask(key, false, allowGPU);
			#if MODS_ALLOWED
			// (read while another mod was the current one: this one may have its own image by that name)
			var readIn:String = imageMods.get(key);
			if (readIn != null && readIn != currentMod())
			{
				var file:String = ClassicBF.file(getPath(key, IMAGE, parentFolder, true));
				if (file != imageFiles.get(key)) return otherModImage(file, allowGPU);
			}
			#end
			trackLocal(key);
			return currentTrackedAssets.get(key);
		}
		return cacheBitmap(key, parentFolder, bitmap, allowGPU);
	}

	#if MODS_ALLOWED
	// The mod that was the current one when each image was read and its file, by the name it's kept under. Two mods can have
	// different images by the same name ("freeplay/icons/garcellopixel"): on the Freeplay list, with songs of every mod, each
	// showed the image of the mod that read it first
	static var imageMods:Map<String, String> = [];
	static var imageFiles:Map<String, String> = [];

	/**
	 * If an image is a mod's file, by the name it's kept under (the same one the game's own has, for the first one that was read).
	 */
	public static function isModImage(key:String):Bool
	{
		var file:String = imageMods.exists(key) ? imageFiles.get(key) : key;
		return file != null && file.startsWith(mods());
	}

	static inline function currentMod():String
		return (Mods.currentModDirectory != null) ? Mods.currentModDirectory : '';

	/**
	 * The image of a mod that has another file by the name of one read before (see image()): kept under its file's path.
	 */
	static function otherModImage(file:String, allowGPU:Bool):FlxGraphic
	{
		if (currentTrackedAssets.exists(file))
		{
			trackLocal(file);
			return currentTrackedAssets.get(file);
		}
		var bitmap:BitmapData = null;
		if (FileSystem.exists(file)) bitmap = AstcDecoder.bitmapFromAnyFile(file, allowGPU);
		else if (OpenFlAssets.exists(file, IMAGE)) bitmap = OpenFlAssets.getBitmapData(file);
		if (bitmap == null)
		{
			trace('Bitmap not found: $file');
			return null;
		}
		return cacheBitmap(file, null, bitmap, allowGPU, file);
	}
	#end

	/** The image of a file, by its whole path, whichever mod is the current one. Kept and let go like the others. */
	public static function imageOfFile(file:String):FlxGraphic
	{
		#if MODS_ALLOWED
		return otherModImage(file, true);
		#else
		return cacheBitmap(file, null, OpenFlAssets.getBitmapData(file), true, file);
		#end
	}

	#if MODS_ALLOWED
	/**
	 * An image that isn't there as a PNG but as an ".astc" file (the mod is the version made for phones, whose images V-Slice turns
	 * into that format when it builds itself for them), which couldn't be read: an HDR or 3D one, or a broken file (see AstcDecoder).
	 * Says so (once on each song's log).
	 */
	static function warnCompressedImage(key:String):Void
	{
		if(key == null) return;
		// (the image's path inside of a mod: "images/name", with or without its extension)
		var name:String = key.toLowerCase().endsWith('.png') ? key.substr(0, key.length - 4) : key;
		if(!name.startsWith('images/')) name = 'images/' + name;
		var compressed:String = modFolders(name + '.astc');
		var dds:Bool = false;
		if(compressed == null || !FileSystem.exists(compressed))
		{
			compressed = modFolders(name + '.dds');
			if(compressed == null || !FileSystem.exists(compressed)) return;
			dds = true;
		}

		var mod:String = (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0) ? Mods.currentModDirectory : 'this mod';

		var message:String = dds
			? 'An image of "' + mod + '" is a ".dds" file that could not be read (' + compressed + '): only DXT1, DXT3, DXT5 and images with no compression are read.'
			: 'An image of "' + mod + '" is an ".astc" file that could not be read (' + compressed + '): only 2D images with colors of 8 bits are read, which is what V-Slice makes. Try the PC version of the mod, which has PNG images.';
		trace(message);
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.warn(message);
		#else
		if(states.PlayState.instance != null) states.PlayState.instance.addTextToDebug(message, FlxColor.YELLOW);
		#end
	}
	#end

	// An image of 4096x4096 or more (64 MB in the RAM, 256 MB at 8192x8192): once it's on the graphics card its copy in the RAM is let go
	// even without GPU Caching, like that option does to every image. It looks the same, and what reads its colors (rare on images this
	// big: they're spritesheets and backgrounds) reads the file again, see readablePixels(). On a PC with little RAM, or a graphics chip
	// that shares it (the RAM the copy took and the texture's own were the same memory), a mod with a few of them doesn't run out of it
	static inline final GIANT_PIXELS:Int = 4096 * 4096;
	static inline function isGiant(bitmap:BitmapData):Bool
		return bitmap.width * bitmap.height >= GIANT_PIXELS;

	/**
	 * Lets go of an image's copy in the RAM once it's on the graphics card, with GPU Caching or when it's giant. True if it was.
	 * (`keepOnGPU()` has to be told its file, for what needs its pixels later)
	 */
	public static function onlyOnGPU(bitmap:BitmapData):Bool
	{
		if (bitmap == null || bitmap.image == null || !(ClientPrefs.data.cacheOnGPU || isGiant(bitmap)) || FlxG.stage.context3D == null) return false;
		if (bitmap.__texture == null)
		{
			bitmap.image.premultiplied = true;
			bitmap.getTexture(FlxG.stage.context3D);
		}
		if (bitmap.image.data != null) bitmap.image.data = null;
		bitmap.image = null;
		bitmap.__surface = null; //(it was of those pixels)
		bitmap.readable = false;
		return true;
	}

	public static function cacheBitmap(key:String, ?parentFolder:String = null, ?bitmap:BitmapData, ?allowGPU:Bool = true, ?sourceFile:String):FlxGraphic
	{
		var file:String = sourceFile; //(the file a bitmap given here was read from, when it's known)
		if (bitmap == null)
		{
			file = ClassicBF.file(getPath(key, IMAGE, parentFolder, true));
			#if MODS_ALLOWED
			if (FileSystem.exists(file))
				bitmap = AstcDecoder.bitmapFromAnyFile(file, allowGPU); //(".astc" ones too: see AstcDecoder)
			else #end if (OpenFlAssets.exists(file, IMAGE))
				bitmap = OpenFlAssets.getBitmapData(file);

			if (bitmap == null)
			{
				trace('Bitmap not found: $file | key: $key');
				#if MODS_ALLOWED
				warnCompressedImage(key);
				#end
				return null;
			}
			if (LateImages.watching && parentFolder == null) LateImages.ask(key, true, allowGPU);
		}

		// (Texture Quality: a big image goes to the GPU at half its size, its copy in the RAM let go)
		// (true when its pixels are only on the graphics card from now on)
		var edges = allowGPU ? ScreenCover.edgesOf(bitmap) : null; //(for the Widescreen option, while its pixels can be read)
		var lightened:Bool = allowGPU && backend.TextureQuality.lighten(bitmap);
		// (or it already is: an ".astc" image that went to the graphics card as it is, see AstcDecoder.gpuBitmap())
		if (!lightened && bitmap.image == null && bitmap.__texture != null) lightened = true;
		if (!lightened && allowGPU) lightened = onlyOnGPU(bitmap);
		if (lightened) ScreenCover.rememberEdges(key, edges);
		if (lightened) keepOnGPU(key, (file != null) ? file : ClassicBF.file(getPath(key, IMAGE, parentFolder, true)), bitmap);

		var graph:FlxGraphic = FlxGraphic.fromBitmapData(bitmap, false, key);
		graph.persist = true;
		graph.destroyOnNoUse = false;

		currentTrackedAssets.set(key, graph);
		#if MODS_ALLOWED
		if (file != null && file != key)
		{
			imageMods.set(key, currentMod());
			imageFiles.set(key, file);
		}
		else imageMods.remove(key);
		#end
		trackLocal(key);
		return graph;
	}

	/**
	 * Forgets the images read from the files `which` says, for them to be read again. One that's still on the screen stays there until
	 * what shows it goes away.
	 */
	public static function forgetImages(which:String->Bool):Void
	{
		for (key in [for (key in currentTrackedAssets.keys()) key])
		{
			var file:String = #if MODS_ALLOWED imageFiles.exists(key) ? imageFiles.get(key) : #end key;
			if (!which(file)) continue;

			var graphic:FlxGraphic = currentTrackedAssets.get(key);
			currentTrackedAssets.remove(key);
			untrackLocal(key);
			if (graphic == null) continue;
			if (graphic.useCount < 1)
			{
				destroyGraphic(graphic);
				continue;
			}
			@:privateAccess
			{
				FlxG.bitmap.removeKey(key);
				graphic.key = '$key (forgotten)'; //(not the name of the one that comes in its place)
			}
			graphic.persist = false;
			graphic.destroyOnNoUse = true;
		}
	}

	static public function getTextFromFile(key:String, ?ignoreMods:Bool = false):String
	{
		var path:String = getPath(key, TEXT, !ignoreMods);
		#if sys
		var text:String = (FileSystem.exists(path)) ? File.getContent(path) : null;
		#if MODS_ALLOWED
		// what V-Slice mods add to the file ("_append" and "_merge" folders), see PolymodMerge
		if(text != null && !ignoreMods) text = PolymodMerge.apply(key, text);
		#end
		return text;
		#else
		return (OpenFlAssets.exists(path, TEXT)) ? Assets.getText(path) : null;
		#end
	}

	inline static public function font(key:String)
	{
		var folderKey:String = Language.getFileTranslation('fonts/$key');
		#if MODS_ALLOWED
		var file:String = modFolders(folderKey);
		// (not V-Slice's own, from the V-Slice content that comes with the engine: those are for V-Slice scripts, see funkin.Paths.font.
		// The engine's texts keep the engine's fonts on its songs too)
		// (by its whole path: phones open a font's file from their own folder when the path isn't whole, not the game's, see
		// MobileStorage. A mod's own font wasn't found there, and its texts had the phone's font: the Freeplay of a mod with a copy of
		// V-Slice's "5by7.ttf")
		if(FileSystem.exists(file) && !file.startsWith(PolymodCompat.BASE_FOLDER + '/')) return FileSystem.absolutePath(file);
		#end
		return 'assets/$folderKey';
	}

	public static function fileExists(key:String, type:AssetType, ?ignoreMods:Bool = false, ?parentFolder:String = null)
	{
		#if MODS_ALLOWED
		if(!ignoreMods)
		{
			var modKey:String = key;
			if(parentFolder == 'songs') modKey = 'songs/$key';

			for(mod in Mods.getGlobalMods())
				if (FileSystem.exists(mods('$mod/$modKey')))
					return true;

			if (FileSystem.exists(mods(Mods.currentModDirectory + '/' + modKey)) || FileSystem.exists(mods(modKey)))
				return true;

			if (PolymodCompat.findInLibraries(Mods.currentModDirectory, modKey) != null || findInReskins(modKey) != null)
				return true;

			if (astcInMod(Mods.currentModDirectory, modKey) != null) //(an image of a mod made for phones, see AstcDecoder)
				return true;

			// (a V-Slice 0.9 mod's file, "images/icons/icon-hex.png" in "gameplay/characters/hex/", and the base game's by its 0.9 place)
			if (inNewLayout(Mods.currentModDirectory, modKey) != null)
				return true;
			if (PolymodCompat.isPolymod(Mods.currentModDirectory) && isMediaKey(modKey))
			{
				var base:String = VSliceLayout.baseFile(modKey);
				if (base != null && FileSystem.exists(MobileStorage.realPath(base))) return true;
				// (the V-Slice base content, like modFolders(): what only it has was said not to be there, and then a dialogue had no box)
				if (parentFolder == null && PolymodCompat.findFile(PolymodCompat.BASE_MOD, modKey) != null) return true;
			}
		}
		#end
		return (OpenFlAssets.exists(getPath(key, type, parentFolder, false)));
	}

	/**
	 * Frames of a sheet that have no size (a "0 x 0" frame, what Animate exports for the empty frames at the end of an animation)
	 * are made empty frames, which draw nothing, the way the newer flixel V-Slice is made with does. Here they were normal frames,
	 * and the camera drew something else in their place: the water SKYREBORN's Pico throws on Manifest stayed on the screen until
	 * the song was over.
	 */
	public static function emptyZeroFrames(frames:FlxAtlasFrames):FlxAtlasFrames
	{
		if(frames == null) return frames;
		for (frame in frames.frames)
			if(frame != null && frame.type != flixel.graphics.frames.FlxFrame.FlxFrameType.EMPTY && frame.frame != null && (frame.frame.width <= 0 || frame.frame.height <= 0))
				frame.type = flixel.graphics.frames.FlxFrame.FlxFrameType.EMPTY;
		return frames;
	}

	static public function getAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var useMod = false;
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		if(imageLoaded != null)
		{
			var cached = FlxAtlasFrames.findFrame(imageLoaded);
			if(cached != null) return cached;
		}

		var myXml:Dynamic = getPath('images/$key.xml', TEXT, parentFolder, true);
		if(OpenFlAssets.exists(myXml) #if MODS_ALLOWED || (FileSystem.exists(myXml) && (useMod = true)) #end )
		{
			#if MODS_ALLOWED
			return emptyZeroFrames(FlxAtlasFrames.fromSparrow(imageLoaded, (useMod ? File.getContent(myXml) : myXml)));
			#else
			return emptyZeroFrames(FlxAtlasFrames.fromSparrow(imageLoaded, myXml));
			#end
		}
		else
		{
			var myJson:Dynamic = getPath('images/$key.json', TEXT, parentFolder, true);
			if(OpenFlAssets.exists(myJson) #if MODS_ALLOWED || (FileSystem.exists(myJson) && (useMod = true)) #end )
			{
				#if MODS_ALLOWED
				return emptyZeroFrames(FlxAtlasFrames.fromTexturePackerJson(imageLoaded, (useMod ? File.getContent(myJson) : myJson)));
				#else
				return emptyZeroFrames(FlxAtlasFrames.fromTexturePackerJson(imageLoaded, myJson));
				#end
			}
		}
		return getPackerAtlas(key, parentFolder);
	}
	
	static public function getMultiAtlas(keys:Array<String>, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		
		var parentFrames:FlxAtlasFrames = Paths.getAtlas(keys[0].trim());
		if(keys.length > 1)
		{
			var original:FlxAtlasFrames = parentFrames;
			parentFrames = new FlxAtlasFrames(parentFrames.parent);
			parentFrames.addAtlas(original, true);
			for (i in 1...keys.length)
			{
				var extraFrames:FlxAtlasFrames = Paths.getAtlas(keys[i].trim(), parentFolder, allowGPU);
				if(extraFrames != null)
					parentFrames.addAtlas(extraFrames, true);
			}
		}
		return parentFrames;
	}

	/**
	 * The spritesheets of a V-Slice character ("multisparrow"), put together the way V-Slice does (`FlxAnimateFrames.combineAtlas()`
	 * with the main one last): a frame keeps the name it has in the main sheet, and the other sheets only add the frames it doesn't have.
	 * Between two of the others, the later one wins. Psych's `getMultiAtlas()` keeps every frame, so an animation that has the same
	 * name in two sheets plays both mixed: Boyfriend's Christmas outfit kept turning into his usual clothes, because his death
	 * animations come from his usual sheet, which has "BF idle dance", "BF NOTE UP"... too.
	 *
	 * @param keys 	The main sheet first, then the others in the order the character's animations use them.
	 */
	static public function getVSliceMultiAtlas(keys:Array<String>, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var main:FlxAtlasFrames = Paths.getAtlas(keys[0].trim(), parentFolder, allowGPU);
		if(keys.length < 2 || main == null) return main;

		var combined:FlxAtlasFrames = new FlxAtlasFrames(main.parent);
		combined.addAtlas(main, false);
		var index:Int = keys.length - 1;
		while(index > 0)
		{
			var extraFrames:FlxAtlasFrames = Paths.getAtlas(keys[index].trim(), parentFolder, allowGPU);
			if(extraFrames != null) combined.addAtlas(extraFrames, false);
			index--;
		}
		return combined;
	}

	static public function getSparrowAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		// (frames already read for this image: flixel would give these back anyway, after the file was read for nothing)
		if(imageLoaded != null)
		{
			var cached:FlxAtlasFrames = FlxAtlasFrames.findFrame(imageLoaded);
			if(cached != null) return cached;
		}
		#if MODS_ALLOWED
		var xmlExists:Bool = false;

		var xml:String = modsXml(key);
		if(FileSystem.exists(xml)) xmlExists = true;

		return emptyZeroFrames(FlxAtlasFrames.fromSparrow(imageLoaded, (xmlExists ? File.getContent(xml) : getPath(Language.getFileTranslation('images/$key') + '.xml', TEXT, parentFolder))));
		#else
		return emptyZeroFrames(FlxAtlasFrames.fromSparrow(imageLoaded, getPath(Language.getFileTranslation('images/$key') + '.xml', TEXT, parentFolder)));
		#end
	}

	static public function getPackerAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		// (frames already read for this image: flixel would give these back anyway, after the file was read for nothing)
		if(imageLoaded != null)
		{
			var cached:FlxAtlasFrames = FlxAtlasFrames.findFrame(imageLoaded);
			if(cached != null) return cached;
		}
		#if MODS_ALLOWED
		var txtExists:Bool = false;
		
		var txt:String = modsTxt(key);
		if(FileSystem.exists(txt)) txtExists = true;

		return emptyZeroFrames(FlxAtlasFrames.fromSpriteSheetPacker(imageLoaded, (txtExists ? File.getContent(txt) : getPath(Language.getFileTranslation('images/$key') + '.txt', TEXT, parentFolder))));
		#else
		return emptyZeroFrames(FlxAtlasFrames.fromSpriteSheetPacker(imageLoaded, getPath(Language.getFileTranslation('images/$key') + '.txt', TEXT, parentFolder)));
		#end
	}

	static public function getAsepriteAtlas(key:String, ?parentFolder:String = null, ?allowGPU:Bool = true):FlxAtlasFrames
	{
		var imageLoaded:FlxGraphic = image(key, parentFolder, allowGPU);
		// (frames already read for this image: flixel would give these back anyway, after the file was read for nothing)
		if(imageLoaded != null)
		{
			var cached:FlxAtlasFrames = FlxAtlasFrames.findFrame(imageLoaded);
			if(cached != null) return cached;
		}
		#if MODS_ALLOWED
		var jsonExists:Bool = false;

		var json:String = modsImagesJson(key);
		if(FileSystem.exists(json)) jsonExists = true;

		return emptyZeroFrames(FlxAtlasFrames.fromTexturePackerJson(imageLoaded, (jsonExists ? File.getContent(json) : getPath(Language.getFileTranslation('images/$key') + '.json', TEXT, parentFolder))));
		#else
		return emptyZeroFrames(FlxAtlasFrames.fromTexturePackerJson(imageLoaded, getPath(Language.getFileTranslation('images/$key') + '.json', TEXT, parentFolder)));
		#end
	}

	// (without regular expressions, see `CoolUtil.swapChars()`: called all the time, the ones it made a call stopped the game when
	// they were cleaned up, Freeplay's songs passed by quickly made thousands of them)
	static public function formatToSongPath(path:String):String
		return CoolUtil.swapChars(path, '~&;:<># \t\n\x0B\x0C\r', ".,'\"%?!").trim().toLowerCase();

	public static var currentTrackedSounds:Map<String, Sound> = [];
	#if (sys && lime_vorbis)
	/**
	 * Set by PlayState while it loads the song's own tracks (its instrumental and vocals): with the Stream Audio option, those are played
	 * straight from their files (see `songStreamFile()`), each a stream of its own that isn't kept here (two sounds can't share one).
	 */
	public static var loadingSongTracks:Bool = false;

	/**
	 * The file a track of a song (`key` inside the "songs" folder, like `instKey()`) is played from with the Stream Audio option, null when
	 * it's loaded whole: the option is off, it's loaded already (a script asked for it), or it isn't an OGG with only its audio.
	 *
	 * A song's tracks were turned into raw audio before it started: a good fraction of a second on the loading screen (seconds on a weak
	 * processor), and 10 MB of RAM for each minute of each track (the 3 of Darnell, of 2 minutes, were 63 MB). Played from the file they're
	 * turned into audio a bit at a time as they play (lime does it on a thread of its own).
	 */
	public static function songStreamFile(key:String, modsAllowed:Bool = true):String
	{
		if(!ClientPrefs.data.streamAudio || key == null) return null;
		var file:String = getPath(Language.getFileTranslation(key) + '.$SOUND_EXT', SOUND, 'songs', modsAllowed);
		if(currentTrackedSounds.exists(file) || !file.toLowerCase().endsWith('.ogg') || !FileSystem.exists(file) || !SoundLoader.streamable(file)) return null;
		return file;
	}
	#end

	public static function returnSound(key:String, ?path:String, ?modsAllowed:Bool = true, ?beepOnNull:Bool = true)
	{
		#if (sys && lime_vorbis)
		if(loadingSongTracks && path == 'songs')
		{
			var streamFile:String = songStreamFile(key, modsAllowed);
			var stream:Sound = (streamFile != null) ? SoundLoader.openStream(streamFile) : null;
			if(stream != null) return stream;
		}
		#end
		var file:String = getPath(Language.getFileTranslation(key) + '.$SOUND_EXT', SOUND, path, modsAllowed);
		var sound:Sound = soundOfFile(file);
		if(beepOnNull && !currentTrackedSounds.exists(file))
		{
			trace('SOUND NOT FOUND: $key, PATH: $path');
			FlxG.log.error('SOUND NOT FOUND: $key, PATH: $path');
			return FlxAssets.getSound('flixel/sounds/beep');
		}
		return sound;
	}

	/**
	 * The sound of a file, by where it is from the game's folder (what `getPath()` gives), kept like the rest of the sounds.
	 * Null when there's no file there.
	 */
	public static function soundOfFile(file:String):Sound
	{
		if(!currentTrackedSounds.exists(file))
		{
			#if sys
			if(!FileSystem.exists(file) || !SoundLoader.validFile(file)) return null;
			currentTrackedSounds.set(file, SoundLoader.decodeMusicFile(MobileStorage.forLime(file)));
			#else
			if(!OpenFlAssets.exists(file, SOUND)) return null;
			currentTrackedSounds.set(file, OpenFlAssets.getSound(file));
			#end
		}
		trackLocal(file);
		return currentTrackedSounds.get(file);
	}

	#if MODS_ALLOWED
	static public function mods(key:String = ''):String
	{
		// The base game's own V-Slice content is found like a mod's, but it's inside of the game's assets (see PolymodCompat.BASE_MOD)
		var base:String = PolymodCompat.BASE_MOD;
		if(key.startsWith(base) && (key.length == base.length || key.fastCodeAt(base.length) == '/'.code))
			return PolymodCompat.BASE_FOLDER + key.substr(base.length);

		return 'mods/' + key;
	}

	inline static public function modsJson(key:String)
		return modFolders('data/' + key + '.json');

	inline static public function modsVideo(key:String)
		return modFolders('videos/' + key + '.' + VIDEO_EXT);

	inline static public function modsSounds(path:String, key:String)
		return modFolders(path + '/' + key + '.' + SOUND_EXT);

	inline static public function modsImages(key:String)
		return modFolders('images/' + key + '.png');

	inline static public function modsXml(key:String)
		return modFolders('images/' + key + '.xml');

	inline static public function modsTxt(key:String)
		return modFolders('images/' + key + '.txt');

	inline static public function modsImagesJson(key:String)
		return modFolders('images/' + key + '.json');

	/**
	 * The mod of the V-Slice script that's running, when it isn't the song's (one made for every song, like a scoring system):
	 * its own files are found after the song's mod's, the way V-Slice has the files of every mod at once. Null otherwise.
	 */
	public static var scriptModDirectory:String = null;

	// An image, a sound or a music: "images/...", or inside of a library ("week7/images/...", what `Paths.image('bg', 'week7')` asks for:
	// a V-Slice mod's stage of the base game's week 7 art had none of it)
	static function isMediaKey(key:String):Bool
	{
		if(key.startsWith('images/') || key.startsWith('sounds/') || key.startsWith('music/')) return true;
		var slash:Int = key.indexOf('/');
		if(slash < 1) return false;
		var rest:String = key.substr(slash + 1);
		return rest.startsWith('images/') || rest.startsWith('sounds/') || rest.startsWith('music/');
	}

	/**
	 * A PNG a mod only has as an ".astc" image, the format of the version of V-Slice mods made for phones, or as a ".dds" one
	 * (DirectX's): that file, which the game opens like a PNG (see `AstcDecoder` and `DdsDecoder`). Null when the mod doesn't have it
	 * either, or when it isn't a PNG.
	 */
	static function astcInMod(mod:String, key:String):String
	{
		if(mod == null || mod.length < 1) return null;
		for (compressed in compressedVersions(key))
		{
			var path:String = MobileStorage.realPath(mods(mod + '/' + compressed));
			if(MobileStorage.exists(path)) return path;
			path = PolymodCompat.findInLibraries(mod, compressed);
			if(path != null) return path;
		}
		return null;
	}

	/**
	 * The files a PNG can be in its place, compressed: its ".astc" and its ".dds" ("images/bg.png" gives "images/bg.astc" and
	 * "images/bg.dds"). Empty when it isn't a PNG.
	 */
	public static function compressedVersions(png:String):Array<String>
	{
		var astc:String = AstcDecoder.astcOf(png);
		return (astc != null) ? [astc, DdsDecoder.ddsOf(png)] : [];
	}

	/**
	 * While it's not null, the files of mods that were looked for and found are put here (see backend.OnlineSkin.filesOf(): which
	 * files a character is made of).
	 */
	public static var recordedFiles:Array<String> = null;

	static public function modFolders(key:String)
	{
		var found:String = findInMods(key);
		if(recordedFiles != null && found != null && MobileStorage.exists(found)) recordedFiles.push(found);
		return found;
	}

	/**
	 * A file of a V-Slice mod made for 0.9 asked for by its 0.8 place (see `VSliceLayout.newKeys()`): "images/gameplay/x.png" (a 0.9
	 * script's `Paths.image('gameplay/x')`) is "gameplay/x.png", "data/characters/hex.json" is "gameplay/characters/hex/hex.json".
	 * Only after the 0.8 place, which is the one of every mod made before. Null when it isn't there, or the mod isn't a V-Slice one.
	 */
	public static function inNewLayout(mod:String, key:String):String
	{
		if(mod == null || mod.length < 1 || !PolymodCompat.isPolymod(mod)) return null;
		for (newKey in VSliceLayout.newKeys(key))
		{
			var path:String = MobileStorage.realPath(mods(mod + '/' + newKey));
			if(MobileStorage.exists(path)) return path;
			path = astcInMod(mod, newKey);
			if(path != null) return path;
		}
		return null;
	}

	// The images, sounds and musics already looked for on this screen (see `MobileStorage.searches`). One that wasn't there is looked
	// for again later, in case a script makes the file by itself: after 1 second, then 2, 4... up to 30
	static var searched:Map<String, SearchedFile> = [];
	static var searchedAt:Int = -1;

	static function findInMods(key:String)
	{
		if(!isMediaKey(key) || !MobileStorage.keepsSearches()) return searchMods(key);

		if(searchedAt != MobileStorage.searches)
		{
			searchedAt = MobileStorage.searches;
			searched.clear();
		}
		var id:String = Mods.currentModDirectory + '|' + scriptModDirectory + '|' + key;
		var known:SearchedFile = searched.get(id);
		var now:Float = haxe.Timer.stamp();
		if(known != null && (known.there || now < known.until)) return known.path;

		var path:String = searchMods(key);
		var wait:Float = (known != null) ? Math.min(known.wait * 2, 30) : 1;
		searched.set(id, {path: path, there: MobileStorage.exists(path), wait: wait, until: now + wait});
		return path;
	}

	// (see `PolymodCompat.findInReskins()`: its pictures, sounds and videos, whichever way they're compressed)
	static function findInReskins(key:String):String
	{
		if(!isMediaKey(key) && !key.startsWith('videos/')) return null;
		var found:String = PolymodCompat.findInReskins(key);
		if(found == null)
			for (compressed in compressedVersions(key))
			{
				found = PolymodCompat.findInReskins(compressed);
				if(found != null) break;
			}
		return found;
	}

	static function searchMods(key:String)
	{
		// (on the V-Slice content that comes with the engine, the song's mod is the base game itself: what changes it goes first)
		var ofBase:Bool = (Mods.currentModDirectory == PolymodCompat.BASE_MOD);
		if(ofBase)
		{
			var changed:String = findInReskins(key);
			if(changed != null) return changed;
		}

		if(Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
		{
			var fileToCheck:String = MobileStorage.realPath(mods(Mods.currentModDirectory + '/' + key)); //(on phones, whatever its capital letters)
			if(MobileStorage.exists(fileToCheck))
				return fileToCheck;

			// Polymod (V-Slice) mods keep most of their assets inside library folders: shared/, week1/...
			fileToCheck = PolymodCompat.findInLibraries(Mods.currentModDirectory, key);
			if(fileToCheck != null)
				return fileToCheck;

			fileToCheck = astcInMod(Mods.currentModDirectory, key);
			if(fileToCheck != null)
				return fileToCheck;

			fileToCheck = inNewLayout(Mods.currentModDirectory, key);
			if(fileToCheck != null)
				return fileToCheck;
		}

		if(scriptModDirectory != null && scriptModDirectory != Mods.currentModDirectory)
		{
			var fileToCheck:String = MobileStorage.realPath(mods(scriptModDirectory + '/' + key));
			if(MobileStorage.exists(fileToCheck))
				return fileToCheck;

			fileToCheck = PolymodCompat.findInLibraries(scriptModDirectory, key);
			if(fileToCheck != null)
				return fileToCheck;

			fileToCheck = astcInMod(scriptModDirectory, key);
			if(fileToCheck != null)
				return fileToCheck;

			fileToCheck = inNewLayout(scriptModDirectory, key);
			if(fileToCheck != null)
				return fileToCheck;
		}

		for(mod in Mods.getGlobalMods())
		{
			var fileToCheck:String = MobileStorage.realPath(mods(mod + '/' + key));
			if(MobileStorage.exists(fileToCheck))
				return fileToCheck;

			fileToCheck = astcInMod(mod, key);
			if(fileToCheck != null)
				return fileToCheck;
		}

		// The base game's files another V-Slice mod changes for every song and menu, a reskin
		var reskinned:String = ofBase ? null : findInReskins(key);
		if(reskinned != null) return reskinned;

		// A V-Slice mod is made on top of the base game: the images and sounds it uses and doesn't have are the base game's
		// (a character with the base game's death animations, for one), which is the V-Slice content that comes with the engine.
		// Only those: data files are found by what they are, each mod's and the base game's, somewhere else
		if(Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0 && Mods.currentModDirectory != PolymodCompat.BASE_MOD
			&& isMediaKey(key) && PolymodCompat.isPolymod(Mods.currentModDirectory))
		{
			var fileToCheck:String = PolymodCompat.findFile(PolymodCompat.BASE_MOD, key);
			if(fileToCheck != null) return fileToCheck;

			// (asked for by its 0.9 place, "gameplay/notestyles/funkin/popup/sick.png", which is where 0.8 had it here)
			fileToCheck = VSliceLayout.baseFile(key);
			if(fileToCheck != null && MobileStorage.exists(MobileStorage.realPath(fileToCheck))) return MobileStorage.realPath(fileToCheck);

			// or the mod's the song took a character from (its images and sounds), when the engine doesn't have it either. Only those:
			// every other mod's took the place of the engine's own (another mod's ratings), see PolymodCompat.findInBorrowedMods()
			if(!MobileStorage.exists(getSharedPath(key)) && !MobileStorage.exists('assets/$key'))
			{
				fileToCheck = PolymodCompat.findInBorrowedMods(key);
				for (compressed in compressedVersions(key))
					if(fileToCheck == null) fileToCheck = PolymodCompat.findInBorrowedMods(compressed);
				if(fileToCheck != null) return fileToCheck;
			}
		}

		// Last, an image or a sound of a V-Slice mod that changes data of the game or of other mods ("_merge"), which can be on the
		// mod's own files: on V-Slice every mod's files are there at once. Only when nothing has it, so it never takes another's place
		if((key.startsWith('images/') || key.startsWith('sounds/') || key.startsWith('music/'))
			&& !MobileStorage.exists(getSharedPath(key)) && !MobileStorage.exists('assets/$key'))
		{
			var fileToCheck:String = PolymodCompat.findInChangingMods(key);
			// (or its ".astc", on the version of the mod made for phones: a character's death animation added by one of them)
			for (compressed in compressedVersions(key))
				if(fileToCheck == null) fileToCheck = PolymodCompat.findInChangingMods(compressed);
			if(fileToCheck != null) return fileToCheck;
		}
		return 'mods/' + key;
	}
	#end

	#if flxanimate
	/*
	 * The files of the texture atlases already read on this screen, ready to be used again (until the next screen clears the memory,
	 * see `clearStoredMemory()`). A character made again reads its atlases again: mods that change the stage in the middle of a song make
	 * Boyfriend and Girlfriend again each time, and Boyfriend has six atlases. Reading and parsing them was most of the game's freeze.
	 * The sprites are still made out of them every time, each one has its own (the data isn't changed by that).
	 */
	static var atlasFiles:Map<String, AtlasFiles> = [];
	static var atlasFilesSize:Int = 0;
	// (how much of them is kept, in characters of the files: the parsed data takes a few times that in memory)
	static inline final ATLAS_FILES_LIMIT:Int = #if mobile 6 #else 24 #end * 1024 * 1024;
	// (and the biggest one that's kept. The parsed files are lots of small objects, which the garbage collector goes through each
	// time it runs, and it stops the game for that: the LE SSERAFIM song's characters and cutscene, 14 MB of them, made each of its
	// pauses 40 ms longer for the whole song. Boyfriend's and Girlfriend's, the ones made again in the middle of songs, are small)
	static inline final ATLAS_FILE_LIMIT:Int = 512 * 1024;

	static inline function atlasFileKey(folder:String):String
		return folder + '|' + #if MODS_ALLOWED Mods.currentModDirectory + #end '|' + flxanimate.PsychFlxAnimate.atlasBlendModes;

	// Short-lived sharing for several instances created together, even above the persistent cache's limit.
	public static function withAtlasFiles<T>(folder:String, create:Void->T):T
	{
		var key = atlasFileKey(folder);
		if(atlasFiles.exists(key)) return create();
		var files = readAtlasFiles(folder);
		if(files == null) return create();
		atlasFiles.set(key, files);
		var result:T;
		try result = create() catch(e:Dynamic)
		{
			atlasFiles.remove(key);
			throw e;
		}
		atlasFiles.remove(key);
		return result;
	}

	public static function loadAnimateAtlas(spr:FlxAnimate, folderOrImg:Dynamic, spriteJson:Dynamic = null, animationJson:Dynamic = null)
	{
		// (which files it's made from, when they're an atlas' folder: see `PsychFlxAnimate.atlasKey`)
		var animate:flxanimate.PsychFlxAnimate = Std.downcast(spr, flxanimate.PsychFlxAnimate);
		if(animate != null) animate.atlasKey = null;

		// an atlas' folder, with its own files: the ones read before, if it was (and if it can't be, the usual way below)
		if(spriteJson == null && animationJson == null && Std.isOfType(folderOrImg, String))
		{
			var folder:String = folderOrImg;
			var key = atlasFileKey(folder);
			if(animate != null) animate.atlasKey = key;
			var files:AtlasFiles = atlasFiles.get(key);
			if(files == null)
			{
				files = readAtlasFiles(folder);
				if(files != null && files.size <= ATLAS_FILE_LIMIT && atlasFilesSize + files.size <= ATLAS_FILES_LIMIT)
				{
					atlasFiles.set(key, files);
					atlasFilesSize += files.size;
				}
			}
			if(files != null)
			{
				spr.loadAtlasParsed(image(files.image), files.spriteMap, files.animation);
				for (page in files.pages)
				{
					var pageImage:FlxGraphic = image(page.image);
					if(pageImage != null) spr.addParsedSpriteMap(pageImage, page.spriteMap);
				}
				return;
			}
		}

		var changedAnimJson = false;
		var changedAtlasJson = false;
		var changedImage = false;
		
		if(spriteJson != null)
		{
			changedAtlasJson = true;
			spriteJson = File.getContent(spriteJson);
		}

		if(animationJson != null) 
		{
			changedAnimJson = true;
			animationJson = File.getContent(animationJson);
		}

		// spritemap2, spritemap3... of atlases that didn't fit in a single image
		var extraPagesFolder:String = null;
		var extraPagesStart:Int = 0;

		// is folder or image path
		if(Std.isOfType(folderOrImg, String))
		{
			var originalPath:String = folderOrImg;
			for (i in 0...10)
			{
				var st:String = '$i';
				if(i == 0) st = '';

				if(!changedAtlasJson)
				{
					spriteJson = getTextFromFile('images/$originalPath/spritemap$st.json');
					if(spriteJson != null)
					{
						//trace('found Sprite Json');
						changedImage = true;
						changedAtlasJson = true;
						folderOrImg = image('$originalPath/spritemap$st');
						extraPagesFolder = originalPath;
						extraPagesStart = i + 1;
						break;
					}
				}
				else if(fileExists('images/$originalPath/spritemap$st.png', IMAGE))
				{
					//trace('found Sprite PNG');
					changedImage = true;
					folderOrImg = image('$originalPath/spritemap$st');
					break;
				}
			}

			if(!changedImage)
			{
				//trace('Changing folderOrImg to FlxGraphic');
				changedImage = true;
				folderOrImg = image(originalPath);
			}

			if(!changedAnimJson)
			{
				//trace('found Animation Json');
				changedAnimJson = true;
				animationJson = getTextFromFile('images/$originalPath/Animation.json');
			}
		}

		//trace(folderOrImg);
		//trace(spriteJson);
		//trace(animationJson);
		// (said before the sprite is touched: one left half loaded stopped the game when it was drawn)
		if(spriteJson == null || animationJson == null) throw 'there is no ' + (spriteJson == null ? 'spritemap' : 'Animation.json') + ' there';
		spr.loadAtlasEx(folderOrImg, spriteJson, animationJson);

		if(extraPagesFolder != null)
		{
			for (i in extraPagesStart...10)
			{
				var pageJson:String = getTextFromFile('images/$extraPagesFolder/spritemap$i.json');
				if(pageJson == null) break;

				var pageImage:FlxGraphic = image('$extraPagesFolder/spritemap$i');
				if(pageImage != null) spr.addSpriteMap(pageImage, pageJson);
			}
		}
	}

	// The files of an atlas' folder, parsed, the same ones `loadAnimateAtlas()` looks for. Null when they aren't JSON files that parse
	static function readAtlasFiles(folder:String):AtlasFiles
	{
		try
		{
			var files:AtlasFiles = null;
			for (i in 0...10)
			{
				var name:String = (i == 0) ? 'spritemap' : 'spritemap$i';
				var text:String = getTextFromFile('images/$folder/$name.json');
				if(text == null) continue;

				var animationText:String = getTextFromFile('images/$folder/Animation.json');
				if(animationText == null) return null;
				files = {
					image: '$folder/$name',
					spriteMap: Json.parse(withoutBOM(text)),
					animation: Json.parse(withoutBOM(animationText)),
					pages: [],
					size: text.length + animationText.length
				};

				// spritemap2, spritemap3... of atlases that didn't fit in a single image
				for (page in (i + 1)...10)
				{
					var pageText:String = getTextFromFile('images/$folder/spritemap$page.json');
					if(pageText == null) break;
					files.pages.push({image: '$folder/spritemap$page', spriteMap: Json.parse(withoutBOM(pageText))});
					files.size += pageText.length;
				}
				break;
			}
			return files;
		}
		catch(e:Dynamic) {}
		return null;
	}

	static inline function withoutBOM(text:String):String
		return (text.length > 0 && StringTools.fastCodeAt(text, 0) == 0xFEFF) ? text.substr(1) : text;
	#end
}

#if flxanimate
// (see `Paths.atlasFiles`)
typedef AtlasFiles = {
	var image:String;
	var spriteMap:Dynamic;
	var animation:Dynamic;
	var pages:Array<{image:String, spriteMap:Dynamic}>;
	var size:Int;
}
#end
