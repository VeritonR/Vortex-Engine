package funkin.assets;

import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import funkin.assets.Paths.AssetPath;
import funkin.assets.Paths.AnimateAtlasAssetPathBuilder;
import lime.app.Future;
import openfl.display.BitmapData;
import openfl.media.Sound;

/**
 * V-Slice 0.9's `funkin.assets.Assets`: files read by their `AssetPath` (see `funkin.assets.Paths`). Its scripts import it as another
 * name (`import funkin.assets.Assets as NewAssets;`), the old `Assets` (`funkin.Assets`) is still the one they have without importing.
 *
 * 0.9 loads files ahead of time and keeps them (`cache*`, `load*` give promises of them): the engine loads each file the first time it's
 * used and keeps it there, so loading ahead is only saying it's there, and the promises are kept right away.
 */
class Assets
{
	public static var initialized(default, null):Bool = true;

	public static function initialize():Void {}

	// What's given as a path: an `AssetPath`, or text written the way 0.9 writes its paths ("assets/gameplay/x.png")
	static function asPath(value:Dynamic):AssetPath
	{
		if(value == null) return null;
		if(Std.isOfType(value, AssetPath)) return value;
		var text:String = Std.string(value);
		return Paths.file(haxe.io.Path.withoutExtension(text), haxe.io.Path.extension(text), false);
	}

	public static function getBitmapData(assetPath:Dynamic):BitmapData
	{
		var path:AssetPath = asPath(assetPath);
		if(path == null || !path.exists()) return null;
		var graphic:FlxGraphic = path.toFlxGraphicAsset();
		return (graphic != null) ? graphic.bitmap : funkin.Assets.getBitmapData(path.path);
	}

	public static function getFlxGraphic(assetPath:Dynamic):FlxGraphic
	{
		var path:AssetPath = asPath(assetPath);
		return (path != null) ? path.toFlxGraphicAsset() : null;
	}

	public static function getSparrowAtlas(assetPath:Dynamic):FlxAtlasFrames
	{
		var path:AssetPath = asPath(assetPath);
		return (path != null) ? funkin.Paths.getSparrowAtlas(path.withExt('png').keyIn('images/')) : null;
	}

	public static function getPackerAtlas(assetPath:Dynamic):FlxAtlasFrames
	{
		var path:AssetPath = asPath(assetPath);
		return (path != null) ? funkin.Paths.getPackerAtlas(path.withExt('png').keyIn('images/')) : null;
	}

	public static function getAnimateAtlas(assetPath:Dynamic, ?settings:Dynamic):Dynamic
	{
		if(assetPath == null) return null;
		var id:String = Std.isOfType(assetPath, AnimateAtlasAssetPathBuilder) ? cast(assetPath, AnimateAtlasAssetPathBuilder).id : Std.string(assetPath);
		return funkin.Paths.getAnimateAtlas(id, null, settings);
	}

	public static function getBytes(assetPath:Dynamic):haxe.io.Bytes
	{
		var path:AssetPath = asPath(assetPath);
		return (path != null && path.exists()) ? funkin.Assets.getBytes(path.path) : null;
	}

	public static function getText(assetPath:Dynamic):String
	{
		var path:AssetPath = asPath(assetPath);
		return (path != null && path.exists()) ? funkin.Assets.getText(path.path) : null;
	}

	public static function getSound(assetPath:Dynamic):Sound
	{
		var path:AssetPath = asPath(assetPath);
		return (path != null) ? path.toSound() : null;
	}

	public static function getMusic(assetPath:Dynamic):Sound return getSound(assetPath);

	public static function loadBitmapData(assetPath:Dynamic):Future<BitmapData> return Future.withValue(getBitmapData(assetPath));
	public static function loadFlxGraphic(assetPath:Dynamic):Future<FlxGraphic> return Future.withValue(getFlxGraphic(assetPath));
	public static function loadText(assetPath:Dynamic):Future<String> return Future.withValue(getText(assetPath));
	public static function loadSound(assetPath:Dynamic):Future<Sound> return Future.withValue(getSound(assetPath));
	public static function loadMusic(assetPath:Dynamic):Future<Sound> return Future.withValue(getMusic(assetPath));
	public static function loadSparrowAtlas(assetPath:Dynamic):Future<FlxAtlasFrames> return Future.withValue(getSparrowAtlas(assetPath));
	public static function loadPackerAtlas(assetPath:Dynamic):Future<FlxAtlasFrames> return Future.withValue(getPackerAtlas(assetPath));

	public static function loadBytes(assetPath:Dynamic):Future<openfl.utils.ByteArray>
	{
		var bytes:haxe.io.Bytes = getBytes(assetPath);
		return Future.withValue((bytes != null) ? openfl.utils.ByteArray.fromBytes(bytes) : null);
	}

	public static function loadFont(assetPath:Dynamic):Future<openfl.text.Font> return Future.withValue(null);

	// (loading ahead: see the class)
	static function present(assetPath:Dynamic):Future<Bool>
	{
		var path:AssetPath = asPath(assetPath);
		return Future.withValue(path != null && path.exists());
	}

	public static function cacheBitmapData(assetPath:Dynamic, permanent:Bool = false):Future<Bool> return present(assetPath);
	public static function cacheFlxGraphic(assetPath:Dynamic, permanent:Bool = false):Future<Bool> return present(assetPath);
	public static function cacheSound(assetPath:Dynamic, permanent:Bool = false):Future<Bool> return present(assetPath);
	public static function cacheText(assetPath:Dynamic, permanent:Bool = false):Future<Bool> return present(assetPath);
	public static function cacheBytes(assetPath:Dynamic, permanent:Bool = false):Future<Bool> return present(assetPath);
	public static function cacheFont(assetPath:Dynamic):Future<Bool> return present(assetPath);
	public static function cacheAsset(assetPath:Dynamic, permanent:Bool = false):Future<Bool> return present(assetPath);

	public static function cacheAll(assetPaths:Array<Dynamic>, permanent:Bool = false):Future<Array<Future<Bool>>>
		return Future.withValue((assetPaths != null) ? [for (path in assetPaths) present(path)] : []);

	public static function cacheAllBitmapData(assetPaths:Array<Dynamic>, permanent:Bool = false) return cacheAll(assetPaths);
	public static function cacheAllFlxGraphics(assetPaths:Array<Dynamic>, permanent:Bool = false) return cacheAll(assetPaths);
	public static function cacheAllSounds(assetPaths:Array<Dynamic>, permanent:Bool = false) return cacheAll(assetPaths);
	public static function cacheAllText(assetPaths:Array<Dynamic>, permanent:Bool = false) return cacheAll(assetPaths);
	public static function cacheAllFonts(assetPaths:Array<Dynamic>) return cacheAll(assetPaths);
	public static function cacheAllBytes(assetPaths:Array<Dynamic>, permanent:Bool = false) return cacheAll(assetPaths);

	// (the engine keeps what it loaded: a file that's there is one it can have right away)
	public static function isFlxGraphicCached(assetPath:Dynamic):Bool return false;
	public static function isBitmapDataCached(assetPath:Dynamic):Bool return false;
	public static function isSoundCached(assetPath:Dynamic):Bool return false;
	public static function isTextCached(assetPath:Dynamic):Bool return false;
	public static function isBytesCached(assetPath:Dynamic):Bool return false;
	public static function isAssetCached(assetPath:Dynamic):Bool return false;

	public static function queryPersistentAssets(type:String):Array<AssetPath> return [];

	public static function exists(path:String, ?type:Dynamic):Bool
	{
		var asked:AssetPath = asPath(path);
		return (asked != null && asked.exists()) || funkin.Assets.exists(path, type);
	}

	public static function assetExists(assetPath:Dynamic):Bool
	{
		var path:AssetPath = asPath(assetPath);
		return path != null && path.exists();
	}

	public static function getPath(assetPath:Dynamic):String
	{
		var path:AssetPath = asPath(assetPath);
		return (path != null) ? path.path : null;
	}

	/**
	 * The files of a folder (0.9's place of it, "gameplay/songs/lan/"), of the current mod and the game's, as paths: only the
	 * ones of a kind when it's given.
	 */
	public static function listInPath(path:String, ?type:String, defaultPrefix:Bool = true):Array<AssetPath>
	{
		var found:Array<AssetPath> = [];
		var seen:Array<String> = [];
		for (rel in filesIn(path))
		{
			if(type != null && AssetType.byExtension(rel) != type) continue;
			if(seen.contains(rel)) continue;
			seen.push(rel);
			found.push(new AssetPath(haxe.io.Path.withoutExtension(rel), haxe.io.Path.extension(rel)));
		}
		return found;
	}

	public static function list(?type:String):Array<AssetPath> return [];

	/**
	 * The data files of a folder, by their names without `suffix` (".json"), and the ones inside its folders too when `nested`.
	 */
	public static function listDataFilesInPath(path:String, suffix:String = '.json', ?blacklist:Array<String>, nested:Bool = false):Array<String>
	{
		var names:Array<String> = [];
		var folder:String = haxe.io.Path.addTrailingSlash(path);
		for (rel in filesIn(path, nested))
		{
			if(!StringTools.endsWith(rel, suffix)) continue;
			var name:String = rel.substr(folder.length, rel.length - folder.length - suffix.length);
			if(blacklist != null && blacklist.contains(name)) continue;
			if(!names.contains(name)) names.push(name);
		}
		return names;
	}

	// The files in a folder, relative to the folder of their mod or of the game ("gameplay/songs/lan/x.ogg")
	static function filesIn(path:String, nested:Bool = false):Array<String>
	{
		var files:Array<String> = [];
		#if sys
		if(path == null) return files;
		if(StringTools.startsWith(path, 'assets/')) path = path.substr('assets/'.length);
		var folder:String = haxe.io.Path.addTrailingSlash(path);
		var roots:Array<String> = [];
		#if MODS_ALLOWED
		if(backend.Mods.currentModDirectory != null && backend.Mods.currentModDirectory.length > 0)
			roots.push(backend.Paths.mods(backend.Mods.currentModDirectory) + '/');
		roots.push(backend.PolymodCompat.BASE_FOLDER + '/');
		#end
		function read(root:String, sub:String):Void
		{
			var full:String = backend.MobileStorage.realPath(root + sub);
			if(!sys.FileSystem.exists(full) || !sys.FileSystem.isDirectory(full)) return;
			for (entry in sys.FileSystem.readDirectory(full))
			{
				if(sys.FileSystem.isDirectory('$full/$entry'))
				{
					if(nested) read(root, '$sub$entry/');
				}
				else files.push(sub + entry);
			}
		}
		for (root in roots) read(root, folder);

		// (and the base game's by their 0.9 place, which is where 0.8 had them: "ui/freeplay/dj/bf/cartoons/" is "shared/sounds/cartoons/")
		for (file in backend.VSliceLayout.baseFilesIn(folder, nested))
			if(!files.contains(file)) files.push(file);
		#end
		return files;
	}

	public static function hasLibrary(name:String):Bool return funkin.Assets.hasLibrary(name);
	public static function getLibrary(name:String):lime.utils.AssetLibrary return funkin.Assets.getLibrary(name);
	public static function loadLibrary(name:String):Future<openfl.utils.AssetLibrary> return funkin.Assets.loadLibrary(name);
}
