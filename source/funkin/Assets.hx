package funkin;

import openfl.display.BitmapData;
import openfl.media.Sound;

#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * V-Slice's `Assets`, which its scripts have without importing (and what `openfl.utils.Assets` and `lime.utils.Assets` are for them).
 *
 * It's given the paths `Paths` makes: `Assets.getText(Paths.json('thing'))`. Here those are already the paths of the files themselves,
 * inside of the mod or of the game, so they're read right from there.
 */
class Assets
{
	// The file a path leads to: what `Paths` gave, or something written like on V-Slice ("assets/data/thing.json", "shared:assets/shared/images/thing.png")
	static function resolve(value:Dynamic):String
	{
		// (0.9's paths as objects, see funkin.assets.Paths)
		if(Std.isOfType(value, funkin.assets.Paths.AssetPath)) return cast(value, funkin.assets.Paths.AssetPath).path;
		// (the engine's `Paths` gives some things already loaded instead of their paths, those aren't files to look for)
		if(value == null || !Std.isOfType(value, String)) return null;
		var path:String = value;

		#if sys
		if(FileSystem.exists(path)) return path;
		#end

		var key:String = path;
		var colon:Int = key.indexOf(':');
		if(colon > 1) key = key.substr(colon + 1); //more than a drive's letter
		if(key.startsWith('assets/')) key = key.substr('assets/'.length);

		var found:String = backend.Paths.getPath(key);
		#if sys
		if(FileSystem.exists(found)) return found;

		// "assets/shared/images/thing.png"
		var slash:Int = key.indexOf('/');
		if(slash > -1)
		{
			found = backend.Paths.getPath(key.substr(slash + 1));
			if(FileSystem.exists(found)) return found;
		}
		return null;
		#else
		return found;
		#end
	}

	public static function getPath(path:Dynamic):String
	{
		// (what `Paths` already loaded: the file it came from, which is what V-Slice's `Paths` would have given)
		if(path != null && !Std.isOfType(path, String)) return fileOf(path);

		var found:String = resolve(path);
		return (found != null) ? found : path;
	}

	// The file a sound or an image `Paths` loaded came from (null if it isn't one of those)
	static function fileOf(loaded:Dynamic):String
	{
		if(Std.isOfType(loaded, Sound))
		{
			for (file => sound in backend.Paths.currentTrackedSounds)
				if(sound == loaded) return file;
			return null;
		}
		if(Std.isOfType(loaded, flixel.graphics.FlxGraphic))
		{
			var graphic:flixel.graphics.FlxGraphic = loaded;
			return (graphic.assetsKey != null) ? graphic.assetsKey : graphic.key;
		}
		return null;
	}

	public static function exists(path:Dynamic, ?type:Dynamic):Bool
	{
		if(path != null && !Std.isOfType(path, String)) return true; //something `Paths` already loaded

		var found:String = resolve(path);
		#if sys
		return found != null;
		#else
		return found != null && openfl.utils.Assets.exists(found);
		#end
	}

	public static function getText(path:String):String
	{
		var found:String = resolve(path);
		if(found == null) return null;

		#if sys
		return File.getContent(found);
		#else
		return openfl.utils.Assets.getText(found);
		#end
	}

	public static function getBytes(path:String):haxe.io.Bytes
	{
		var found:String = resolve(path);
		if(found == null) return null;

		#if sys
		return File.getBytes(found);
		#else
		return openfl.utils.Assets.getBytes(found);
		#end
	}

	public static function getBitmapData(path:Dynamic, useCache:Bool = true, allowCompressedTextures:Bool = true, allowHardwareTextures:Bool = true):BitmapData
	{
		if(Std.isOfType(path, BitmapData)) return path;
		if(Std.isOfType(path, flixel.graphics.FlxGraphic))
		{
			var graphic:flixel.graphics.FlxGraphic = cast path;
			return allowHardwareTextures ? graphic.bitmap : backend.Paths.readablePixels(graphic);
		}

		var found:String = resolve(path);
		#if sys
		if(allowCompressedTextures && (found == null || StringTools.endsWith(found.toLowerCase(), '.png')))
		{
			var requested = found != null ? found : getPath(path);
			if(requested != null && StringTools.endsWith(requested.toLowerCase(), '.png'))
			{
				var compressed = resolve(haxe.io.Path.withExtension(requested, 'astc'));
				if(compressed != null && FileSystem.exists(compressed)) found = compressed;
			}
		}
		found = backend.ClassicBF.file(found);
		if(found == null || !FileSystem.exists(found)) return null;
		if(useCache && cache.enabled)
		{
			var cached = cache.getBitmapData(found);
			if(cached != null && (allowHardwareTextures || cached.readable)) return cached;
		}
		var bitmap = backend.AstcDecoder.bitmapFromAnyFile(found, allowCompressedTextures && allowHardwareTextures);
		if(bitmap != null && useCache && cache.enabled && !cache.hasBitmapData(found)) cache.setBitmapData(found, bitmap);
		return bitmap;
		#else
		if(found == null) return null;
		return openfl.utils.Assets.getBitmapData(found, useCache);
		#end
	}

	public static function getSound(path:Dynamic):Sound
	{
		if(Std.isOfType(path, Sound)) return path;

		var found:String = resolve(path);
		if(found == null) return null;

		#if sys
		return backend.SoundLoader.validFile(found) ? Sound.fromFile(backend.MobileStorage.forLime(found)) : null;
		#else
		return openfl.utils.Assets.getSound(found);
		#end
	}

	public static function getMusic(path:Dynamic):Sound
	{
		return getSound(path);
	}

	static var listed:Array<String> = null;
	static var listedMod:String = null;

	// (`list()` reads the folders again the next time, see `PolymodHandler.forceReloadAssets()`)
	@:allow(funkin.modding.PolymodHandler)
	static function forgetFiles():Void
	{
		listed = null;
		listedMod = null;
	}

	/**
	 * Every file of the game and of the current mod, the way V-Slice names them: "assets/(folder)/(file)", whatever folder they're really in.
	 * Scripts go through it to find what a folder has (`Assets.list().filter(path -> path.startsWith('assets/sounds/cartoons/'))`).
	 */
	public static function list(?type:Dynamic):Array<String>
	{
		#if sys
		var mod:String = #if MODS_ALLOWED backend.Mods.currentModDirectory #else '' #end;
		if(listed != null && listedMod == mod) return listed.copy();

		var found:Map<String, Bool> = [];
		addFolder('assets/shared', 'assets', found);
		#if MODS_ALLOWED
		if(mod != null && mod.length > 0)
		{
			var root:String = backend.Paths.mods(mod);
			addFolder(root, 'assets', found, ['scripts']);

			// (the mod's copies of the base game's libraries)
			for (library in ['shared', 'week1', 'week2', 'week3', 'week4', 'week5', 'week6', 'week7', 'weekend1'])
				addFolder('$root/$library', 'assets', found);
		}
		#end

		listed = [for (path in found.keys()) path];
		listed.sort(Reflect.compare);
		listedMod = mod;
		return listed.copy();
		#else
		return openfl.utils.Assets.list(type);
		#end
	}

	#if sys
	static function addFolder(folder:String, name:String, found:Map<String, Bool>, ?skip:Array<String>):Void
	{
		if(!FileSystem.exists(folder) || !FileSystem.isDirectory(folder)) return;

		for (file in FileSystem.readDirectory(folder))
		{
			if(skip != null && skip.contains(file)) continue;

			var path:String = '$folder/$file';
			if(FileSystem.isDirectory(path)) addFolder(path, '$name/$file', found);
			else found.set('$name/$file', true);
		}
	}
	#end

	/**
	 * If V-Slice has a library by that name: the ones of its game ("shared", "songs", "videos", the weeks...), or a folder of the game or of
	 * the current mod with it. The libraries of V-Slice are just folders here, the game's files are all in one.
	 */
	public static function hasLibrary(name:String):Bool
	{
		if(name == null || name.length < 1) return false;
		if(BASE_LIBRARIES.contains(name) || openfl.utils.Assets.hasLibrary(name)) return true;
		#if sys
		if(FileSystem.exists('assets/$name') && FileSystem.isDirectory('assets/$name')) return true;
		#if MODS_ALLOWED
		var mod:String = backend.Mods.currentModDirectory;
		if(mod != null && mod.length > 0)
		{
			var folder:String = backend.Paths.mods('$mod/$name');
			if(FileSystem.exists(folder) && FileSystem.isDirectory(folder)) return true;
		}
		#end
		#end
		return false;
	}
	static final BASE_LIBRARIES:Array<String> = ['default', 'preload', 'songs', 'shared', 'videos', 'tutorial', 'week1', 'week2', 'week3', 'week4',
		'week5', 'week6', 'week7', 'weekend1'];

	/**
	 * V-Slice loads a library before its files are used (`Assets.loadLibrary("videos")`, YOURSELF's): here they're folders, there's
	 * nothing to load, it's done right away. It gives the library the game's files are in (null when there's no library by that name).
	 */
	public static function loadLibrary(name:String):lime.app.Future<openfl.utils.AssetLibrary>
	{
		return lime.app.Future.withValue(Std.downcast(getLibrary(name), openfl.utils.AssetLibrary));
	}

	public static function getLibrary(name:String):lime.utils.AssetLibrary
	{
		var library:lime.utils.AssetLibrary = openfl.utils.Assets.getLibrary(name);
		if(library == null && hasLibrary(name)) library = openfl.utils.Assets.getLibrary('default');
		return library;
	}

	// (V-Slice's ones that load in the background: the files are read right away here, the future is done when it's given)
	public static function loadText(path:String):lime.app.Future<String> return lime.app.Future.withValue(getText(path));

	public static function loadBytes(path:String):lime.app.Future<openfl.utils.ByteArray>
	{
		var bytes:haxe.io.Bytes = getBytes(path);
		return lime.app.Future.withValue((bytes != null) ? openfl.utils.ByteArray.fromBytes(bytes) : null);
	}

	public static function loadSound(path:String):lime.app.Future<Sound> return lime.app.Future.withValue(getSound(path));

	public static function loadMusic(path:String):lime.app.Future<Sound> return lime.app.Future.withValue(getMusic(path));

	public static function loadBitmapData(path:String, useCache:Null<Bool> = true, allowCompressedTextures:Bool = true, allowHardwareTextures:Bool = true):lime.app.Future<BitmapData>
		return lime.app.Future.withValue(getBitmapData(path, useCache != false, allowCompressedTextures, allowHardwareTextures));

	/**
	 * What's already loaded, by the path it came from (OpenFL's cache on V-Slice): scripts put another sound or image in the place of
	 * one ("Assets.cache.setSound(Paths.music('freakyMenu/freakyMenu'), ...)" to change the menu's music).
	 */
	public static var cache(default, null):AssetCache = new funkin.assets.FunkinAssetCache();
}

/**
 * The engine's loaded sounds and images, under the names V-Slice's cache has for them.
 */
class AssetCache
{
	public var enabled:Bool = true;

	public function new() {}

	// Stage only entries added through this API. Paths owns the other files and
	// handles atlas lifetimes when the game changes state.
	var images:Map<String, Bool> = [];
	var sounds:Map<String, Bool> = [];
	var oldImages:Map<String, flixel.graphics.FlxGraphic> = [];
	var oldSounds:Map<String, Sound> = [];

	function stageEntries():Void
	{
		oldImages.clear();
		oldSounds.clear();
		for(file in images.keys())
		{
			var graphic = FlxG.bitmap.get(file);
			if(graphic != null) oldImages.set(file, graphic);
		}
		for(file in sounds.keys())
		{
			var sound = backend.Paths.currentTrackedSounds.get(file);
			if(sound != null) oldSounds.set(file, sound);
		}
		images.clear();
		sounds.clear();
	}

	function purgeEntries():Void
	{
		for(file => graphic in oldImages)
		{
			if(FlxG.bitmap.get(file) != graphic) continue;
			if(graphic.useCount > 0 || graphic.persist || backend.Paths.currentTrackedAssets.exists(file)
				|| backend.Paths.dumpExclusions.contains(file)) images.set(file, true);
			else FlxG.bitmap.remove(graphic);
		}
		for(file => sound in oldSounds)
		{
			if(backend.Paths.currentTrackedSounds.get(file) != sound) continue;
			if(backend.Paths.localTrackedAssets.contains(file) || backend.Paths.dumpExclusions.contains(file))
				sounds.set(file, true);
			else backend.Paths.currentTrackedSounds.remove(file); // Don't dispose a playing channel's buffer.
		}
		oldImages.clear();
		oldSounds.clear();
	}

	// The file something is kept for: a path (V-Slice's, or the file's), or something `Paths` loaded
	static function key(id:Dynamic):String
	{
		if(id == null) return null;
		var path:String = Assets.getPath(id);
		return (path != null) ? path.replace('\\', '/') : null;
	}

	public function hasSound(id:Dynamic):Bool
	{
		var file:String = key(id);
		return file != null && backend.Paths.currentTrackedSounds.exists(file);
	}

	public function getSound(id:Dynamic):Sound
	{
		var file:String = key(id);
		if(file != null && oldSounds.remove(file)) sounds.set(file, true);
		return (file != null) ? backend.Paths.currentTrackedSounds.get(file) : null;
	}

	public function setSound(id:Dynamic, sound:Sound):Void
	{
		var file:String = key(id);
		if(file != null && sound != null) { oldSounds.remove(file); sounds.set(file, true); }
		if(file == null || sound == null) return;
		backend.Paths.currentTrackedSounds.set(file, sound);
	}

	public function removeSound(?id:Dynamic):Bool
	{
		var file:String = key(id);
		if(file != null) { oldSounds.remove(file); sounds.remove(file); }
		return file != null && backend.Paths.currentTrackedSounds.remove(file);
	}

	public function hasBitmapData(id:Dynamic):Bool
	{
		var file:String = key(id);
		return file != null && FlxG.bitmap.get(file) != null;
	}

	public function getBitmapData(id:Dynamic):BitmapData
	{
		var file:String = key(id);
		if(file != null && oldImages.remove(file)) images.set(file, true);
		var graphic:flixel.graphics.FlxGraphic = (file != null) ? FlxG.bitmap.get(file) : null;
		return (graphic != null) ? graphic.bitmap : null;
	}

	public function setBitmapData(id:Dynamic, bitmap:BitmapData):Void
	{
		var file:String = key(id);
		if(file != null && bitmap != null) { oldImages.remove(file); images.set(file, true); }
		if(file == null || bitmap == null) return;
		var old:flixel.graphics.FlxGraphic = FlxG.bitmap.get(file);
		if(old != null) FlxG.bitmap.remove(old);
		FlxG.bitmap.add(bitmap, false, file);
	}

	public function removeBitmapData(?id:Dynamic):Bool
	{
		var file:String = key(id);
		if(file != null) { oldImages.remove(file); images.remove(file); }
		var graphic:flixel.graphics.FlxGraphic = (file != null) ? FlxG.bitmap.get(file) : null;
		if(graphic == null) return false;
		FlxG.bitmap.remove(graphic);
		return true;
	}

	// (fonts are the engine's to keep)
	public function hasFont(id:Dynamic):Bool return false;
	public function removeFont(?id:Dynamic):Bool return false;

	public function clear(?prefix:String):Void {}
}
