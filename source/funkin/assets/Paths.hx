package funkin.assets;

import openfl.media.Sound;

/**
 * V-Slice 0.9's `funkin.assets.Paths`: the paths of files as objects (`AssetPath`), which its scripts give to the functions made for
 * them (`FunkinSound.loadSound()`, `VideoCutscene.play()`, `funkin.assets.Assets`). The `Paths` scripts have without importing is
 * still the old one (`funkin.Paths`), they import this one as another name (`import funkin.assets.Paths as NewPaths;`).
 *
 * On 0.9 a file is asked for by where it is from "assets/" ("gameplay/songs/lan/cutscene", with no "images/" or "sounds/"), or the old
 * way ("Lights_Shut_off", in "sounds/"), which 0.9 still finds (its `funkin.modding.compat.Paths`). Here the same: each `AssetPath`
 * finds its file in the mod (on its 0.9 place or its old one), in another mod that's on, or in the game, see `locate()`.
 */
class Paths
{
	public static function stripLibrary(path:String):String
	{
		var parts:Array<String> = path.split(':');
		return (parts.length < 2) ? path : parts[1];
	}

	public static function getLibrary(path:String):String
	{
		var parts:Array<String> = path.split(':');
		return (parts.length < 2) ? 'default' : parts[0];
	}

	public static function file(file:String, ext:String, validate:Bool = true, ?library:String):AssetPath
	{
		var name:String = (file != null) ? stripLibrary(file) : '';
		var whole:AssetPath = ofWholePath((ext != null && ext.length > 0 && !StringTools.endsWith(name, '.$ext')) ? '$name.$ext' : name);
		if(whole != null) return whole;
		if(StringTools.startsWith(name, 'assets/')) name = name.substr('assets/'.length);
		if(ext != null && ext.length > 0 && StringTools.endsWith(name, '.$ext')) name = name.substr(0, name.length - ext.length - 1);
		return new AssetPath(name, ext, (library != null) ? library : getLibrary(file != null ? file : ''));
	}

	/**
	 * The path of a file when it's written as a path is turned into text: where its file is ("mods/some mod/gameplay/x.ogg"), with
	 * the folder of the mod it's from. On 0.9 that text is as good as the path (`FunkinSound.playOnce(Paths.sound('x').toString())`).
	 * Null for anything else.
	 */
	@:allow(funkin.audio.FunkinSound)
	static function ofWholePath(file:String):AssetPath
	{
		#if sys
		var base:String = backend.PolymodCompat.BASE_FOLDER + '/';
		var name:String = null;
		if(StringTools.startsWith(file, base)) name = file.substr(base.length);
		else if(StringTools.startsWith(file, 'mods/'))
		{
			name = file.substr('mods/'.length);
			// (what's right in "mods" isn't in the folder of any mod: "mods/sounds/x.ogg")
			var slash:Int = name.indexOf('/');
			if(slash > 0 && !backend.Mods.ignoreModFolders.contains(name.substr(0, slash).toLowerCase())) name = name.substr(slash + 1);
		}
		if(name == null || !sys.FileSystem.exists(backend.MobileStorage.realPath(file)) || haxe.io.Path.extension(name).length < 1) return null;

		var path:AssetPath = new AssetPath(haxe.io.Path.withoutExtension(name), haxe.io.Path.extension(name));
		path.whole = backend.MobileStorage.realPath(file);
		return path;
		#else
		return null;
		#end
	}

	public static function image(key:String, validate:Bool = true):AssetPath return file(key, 'png', validate);
	public static function sound(key:String, validate:Bool = true):AssetPath return file(key, backend.Paths.SOUND_EXT, validate);
	public static function soundRandom(key:String, min:Int, max:Int, validate:Bool = true):AssetPath
		return sound(key + FlxG.random.int(min, max), validate);
	public static function xml(key:String, validate:Bool = true):AssetPath return file(key, 'xml', validate);
	public static function json(key:String, validate:Bool = true):AssetPath return file(key, 'json', validate);
	public static function txt(key:String, validate:Bool = true):AssetPath return file(key, 'txt', validate);
	public static function srt(key:String, validate:Bool = true):AssetPath return file(key, 'srt', validate);
	public static function frag(key:String, validate:Bool = true):AssetPath return file(key, 'frag', validate);
	public static function vert(key:String, validate:Bool = true):AssetPath return file(key, 'vert', validate);
	public static function video(key:String, ext:String = 'mp4', validate:Bool = true):AssetPath return file(key, ext, validate);
	public static function ui(key:String, validate:Bool = true):AssetPath return xml('ui/$key', validate);

	public static function videos(key:String, ?library:String):AssetPath
	{
		var ext:String = haxe.io.Path.extension(key);
		return video(key, (ext.length > 0) ? ext : 'mp4', true);
	}

	public static function musicMetadata(key:String, suffix:String = '', ?library:String):AssetPath
		return json('$key-metadata$suffix', true);

	public static function music(key:String, ?suffix:String, validate:Bool = true):MusicAssetPathBuilder
		return new MusicAssetPathBuilder(key, suffix);

	public static function inst(song:String, suffix:String = '', validate:Bool = true):AssetPath
		return file('gameplay/songs/${song.toLowerCase()}/Inst${suffix != null ? suffix : ''}', backend.Paths.SOUND_EXT, validate);

	public static function voices(song:String, suffix:String = '', validate:Bool = true):AssetPath
		return file('gameplay/songs/${song.toLowerCase()}/Voices${suffix != null ? suffix : ''}', backend.Paths.SOUND_EXT, validate);

	public static function font(key:String, ext:String = 'ttf', validate:Bool = true):String
	{
		var path:AssetPath = file(key, ext, validate);
		var rel:String = path.found;
		// (the engine's `Paths.font()` knows V-Slice's fonts and the mod's, by their name in "fonts/")
		if(rel != null && StringTools.startsWith(rel, 'fonts/')) return funkin.Paths.fontFile(rel.substr('fonts/'.length));
		return path.path;
	}

	public static function animateAtlas(path:String, validate:Bool = true, ?library:String):AnimateAtlasAssetPathBuilder
	{
		path = stripLibrary(path);
		if(StringTools.startsWith(path, 'assets/')) path = path.substr('assets/'.length);
		return new AnimateAtlasAssetPathBuilder(path, (library != null) ? library : 'default');
	}

	/**
	 * A file named in a data file, relative to the data's own folder (`start`) when that's where it is ("../shared/thing" goes up one),
	 * like 0.9's. As it's written when it's found as it is.
	 */
	public static function formatRelative(file:String, start:String, ?ext:String):String
	{
		if(ext == null && animateAtlas(file, false).exists()) return file;
		if(ext != null && Paths.file(file, ext, false).exists()) return file;
		while(StringTools.startsWith(file, '../'))
		{
			file = file.substr(3);
			if(start.length == 0) return file;
			start = start.substr(0, start.lastIndexOf('/'));
		}
		return start + '/' + file;
	}

	// ------------------------------------------------------------------------------------------
	// Finding the files
	// ------------------------------------------------------------------------------------------

	// Where a file can be by its kind, when it's asked for the old way: what 0.9's `funkin.modding.compat.Paths.tryGuessPath()` tries
	static function folders(ext:String):Array<String>
	{
		return switch(ext.toLowerCase())
		{
			case 'png', 'jpg', 'jpeg', 'astc', 'dds': ['images/', 'images/icons/'];
			case 'ogg', 'mp3', 'wav': ['sounds/', 'music/', 'songs/'];
			case 'json': ['data/', 'images/', 'songs/', 'data/songs/', 'music/'];
			case 'xml': ['images/', 'data/'];
			case 'frag', 'vert': ['shaders/'];
			case 'txt': ['data/'];
			case 'mp4', 'webm', 'mov', 'mkv': ['videos/'];
			case 'srt': ['data/', 'data/songs/', 'videos/'];
			case 'ttf', 'otf': ['fonts/'];
			default: ['data/'];
		}
	}

	// What each file was found as (by "id.ext"), "" for none: on phones looking for files that aren't there is slow. Forgotten
	// between screens, when the current mod and the mods that are on can change
	static var located:Map<String, String> = [];
	static var listening:Bool = false;

	/**
	 * Where a file asked for by a 0.9 script is, relative to a mod's folder or the game's: as it's written ("gameplay/songs/lan/x.ogg")
	 * or in the old folder of its kind ("sounds/x.ogg"). Null when it's nowhere.
	 */
	public static function locate(name:String, ext:String):String
	{
		if(!listening)
		{
			listening = true;
			FlxG.signals.preStateSwitch.add(() -> located.clear());
		}
		while(StringTools.startsWith(name, '/')) name = name.substr(1);
		var full:String = (ext != null && ext.length > 0) ? '$name.$ext' : name;
		var key:String = backend.Mods.currentModDirectory + '|' + full;
		if(located.exists(key))
		{
			var known:String = located.get(key);
			return (known.length > 0) ? known : null;
		}

		var candidates:Array<String> = [full];
		var kind:String = (ext != null) ? ext : haxe.io.Path.extension(full);
		for (folder in folders(kind)) candidates.push(folder + full);
		// (V-Slice's musics are each in a folder of its own, "freakyMenu/freakyMenu", the engine's are on their own)
		var parts:Array<String> = name.split('/');
		if(parts.length >= 2 && parts[parts.length - 1] == parts[parts.length - 2])
		{
			parts.pop();
			candidates.push('music/' + parts.join('/') + '.' + kind);
		}

		var found:String = null;
		for (candidate in candidates)
		{
			if(fileThere(candidate))
			{
				found = candidate;
				break;
			}
		}
		located.set(key, (found != null) ? found : '');
		return found;
	}

	/** If there's a file there (relative to the folder of a mod or of the game), see `locate()`. */
	public static function fileThere(rel:String):Bool
	{
		var path:String = funkin.Paths.anyModPath(rel);
		#if sys
		if(sys.FileSystem.exists(backend.MobileStorage.realPath(path))) return true;
		#end
		return openfl.utils.Assets.exists(path);
	}
}

/**
 * A file's path as 0.9's scripts have it (see `funkin.assets.Paths`). `path` (and what it's turned into text as) is where the file is,
 * which the engine's functions that take paths understand.
 */
class AssetPath
{
	public var library(default, null):String;
	public var id(default, null):String;
	public var ext(default, null):String;
	public var needsPixelData(default, null):Bool = false;

	public function new(id:String, ext:String, library:String = 'default')
	{
		var normalizedId:String = (id != null) ? id : '';
		var normalizedExt:String = (ext != null) ? ext : '';
		if(normalizedExt.length < 1 && normalizedId.length > 0)
		{
			var inferred:String = haxe.io.Path.extension(normalizedId);
			if(inferred.length > 0)
			{
				normalizedId = haxe.io.Path.withoutExtension(normalizedId);
				normalizedExt = inferred;
			}
		}
		this.id = normalizedId;
		this.ext = normalizedExt;
		this.library = (library != null) ? library : 'default';
	}

	// Where the file is, when it was asked for by its whole path (the same file name can be on more than one mod), see `Paths.ofWholePath()`
	@:allow(funkin.assets.Paths)
	var whole:String = null;

	/** The file relative to the folder of its mod or the game's ("gameplay/x.png", "images/x.png"), null if it isn't anywhere. */
	public var found(get, never):String;
	function get_found():String return (whole != null) ? ((ext.length > 0) ? '$id.$ext' : id) : Paths.locate(id, ext);

	/** Where the file is (the mod's, another mod's or the game's), what's written the way it was asked for when it isn't anywhere. */
	public var path(get, never):String;
	function get_path():String
	{
		if(whole != null) return whole;
		var rel:String = found;
		if(rel != null) return funkin.Paths.anyModPath(rel);
		return (ext.length > 0) ? '$id.$ext' : id;
	}

	public var fileName(get, never):String;
	function get_fileName():String return haxe.io.Path.withoutDirectory((ext.length > 0) ? '$id.$ext' : id);

	public var fileBareName(get, never):String;
	function get_fileBareName():String return haxe.io.Path.withoutDirectory(id);

	/**
	 * What the engine's own functions take for it: where it is from `folder` ("images/"), without its extension. For one found on
	 * its 0.9 place it's that place: the engine finds those on V-Slice mods from the old one (see backend.VSliceLayout).
	 */
	public function keyIn(folder:String):String
	{
		var rel:String = found;
		if(rel == null) rel = (ext.length > 0) ? '$id.$ext' : id;
		if(StringTools.startsWith(rel, folder)) rel = rel.substr(folder.length);
		return haxe.io.Path.withoutExtension(rel);
	}

	public function getAssetType():String return AssetType.byExtension(ext);
	public function isAssetType(type:String):Bool return getAssetType() == type;
	public function exists():Bool return found != null;
	public function orNull():AssetPath return exists() ? this : null;

	public function withExt(ext:String):AssetPath
	{
		var copy:AssetPath = new AssetPath(id, ext, library);
		copy.needsPixelData = needsPixelData;
		return copy;
	}

	public function withAssetType(type:String):AssetPath
	{
		var ext:String = this.ext;
		if(type == AssetType.IMAGE) ext = 'png';
		else if(type == AssetType.SOUND || type == AssetType.MUSIC) ext = backend.Paths.SOUND_EXT;
		else if(type == AssetType.JSON) ext = 'json';
		else if(type == AssetType.XML) ext = 'xml';
		else if(type == AssetType.TEXT) ext = 'txt';
		else if(type == AssetType.VIDEO) ext = 'mp4';
		else if(type == AssetType.FONT) ext = 'ttf';
		return withExt(ext);
	}

	public function withPixelData():AssetPath
	{
		var copy:AssetPath = withExt(ext);
		copy.needsPixelData = true;
		return copy;
	}

	/** The image, loaded (what flixel takes as a graphic). */
	public function toFlxGraphicAsset():Dynamic return found != null ? funkin.Paths.image(keyIn('images/')) : null;

	/** The sound, loaded. */
	public function toFlxSoundAsset():Dynamic return toSound();

	public function toFlxTilemapGraphicAsset():Dynamic return toFlxGraphicAsset();
	public function toFlxBitmapFontGraphicAsset():Dynamic return toFlxGraphicAsset();
	public function toFlxXmlAsset():Dynamic return path;

	/** The sound of the file, loaded. Null when there's none. */
	public function toSound():Sound
	{
		if(whole != null) return backend.Paths.soundOfFile(whole);
		var rel:String = found;
		if(rel == null) return null;
		if(StringTools.startsWith(rel, 'music/')) return funkin.Paths.music(keyIn('music/'));
		if(StringTools.startsWith(rel, 'sounds/')) return funkin.Paths.sound(keyIn('sounds/'));
		// (from the mod that has it, which can be another one: the current mod is the song's)
		@:privateAccess
		return funkin.Paths.fromItsMod(rel, () -> backend.Paths.returnSound(haxe.io.Path.withoutExtension(rel), null, true, false));
	}

	public function toString():String return path;

	public static function equals(a:AssetPath, b:AssetPath):Bool
	{
		if(a == null || b == null) return a == b;
		return a.id == b.id && a.ext == b.ext && a.library == b.library;
	}
}

/**
 * A texture atlas (Adobe Animate's export: a folder with "Animation.json" and its "spritemap" files), as 0.9's
 * `Paths.animateAtlas()` gives it. What it's turned into text as is the folder, which `FunkinSprite.loadTextureAtlas()` takes.
 */
class AnimateAtlasAssetPathBuilder
{
	public var id(default, null):String;
	public var library(default, null):String;

	public function new(id:String, library:String = 'default')
	{
		if(StringTools.startsWith(id, 'images/')) id = id.substr('images/'.length);
		this.id = id;
		this.library = library;
	}

	public function image():Array<AssetPath> return [for (name in files('png')) new AssetPath(name, 'png', library)];
	public function json():Array<AssetPath> return [for (name in files('json')) new AssetPath(name, 'json', library)];

	// The files of the folder of this kind, by their ids ("folder/spritemap1")
	function files(ext:String):Array<String>
	{
		var names:Array<String> = [];
		#if sys
		for (rel in ['$id/Animation.json', 'images/$id/Animation.json'])
		{
			if(!Paths.fileThere(rel)) continue;
			var folder:String = haxe.io.Path.directory(backend.MobileStorage.realPath(funkin.Paths.anyModPath(rel)));
			if(!sys.FileSystem.exists(folder)) continue;
			for (file in sys.FileSystem.readDirectory(folder))
				if(StringTools.endsWith(file.toLowerCase(), '.$ext')) names.push('$id/' + haxe.io.Path.withoutExtension(file));
			break;
		}
		#end
		return names;
	}

	public function imageExists():Bool return files('png').length > 0;
	public function jsonExists():Bool return Paths.locate('$id/Animation', 'json') != null || Paths.locate('images/$id/Animation', 'json') != null;
	public function exists():Bool return jsonExists();
	public function toString():String return id;
}

/**
 * A music, as 0.9's `Paths.music()` gives it: its audio ("music/freakyMenu/freakyMenu.ogg") and its metadata.
 */
class MusicAssetPathBuilder
{
	public var id(default, null):String;
	public var suffix(default, null):String;
	public var dir(default, null):String;
	public var nested(default, null):Bool;

	public function new(id:String, ?suffix:String = '', nested:Bool = true)
	{
		if(suffix == null) suffix = '';
		var normalized:String = id;
		var ext:String = '.' + backend.Paths.SOUND_EXT;
		if(StringTools.endsWith(normalized.toLowerCase(), ext))
		{
			normalized = normalized.substr(0, normalized.length - ext.length);
			nested = false;
		}
		var parts:Array<String> = normalized.split('/');
		this.id = parts[parts.length - 1];
		this.dir = parts.slice(0, parts.length - 1).join('/');
		this.suffix = suffix;
		this.nested = nested;
	}

	function base():String return (dir.length > 0) ? '$dir/' : '';

	public function audio():AssetPath
	{
		var name:String = nested ? '${base()}$id/$id$suffix' : '${base()}$id$suffix';
		var path:AssetPath = Paths.sound(name);
		// (0.9's musics are in "music/", asked for by their name alone: "freakyMenu" is "music/freakyMenu/freakyMenu.ogg")
		if(!path.exists() && dir.length == 0) path = Paths.sound('music/$name');
		return path;
	}

	public function metadata(?variation:String):AssetPath
	{
		var v:String = (variation == null || variation == 'default') ? '' : '-$variation';
		var name:String = nested ? '${base()}$id/$id$suffix-metadata$v' : '${base()}$id$suffix-metadata$v';
		var path:AssetPath = Paths.json(name);
		if(!path.exists() && dir.length == 0) path = Paths.json('music/$name');
		return path;
	}

	public function audioExists():Bool return audio().exists();
	public function metadataExists(?variation:String):Bool return metadata(variation).exists();
	public function withSuffix(newSuffix:String):MusicAssetPathBuilder return new MusicAssetPathBuilder('${base()}$id', newSuffix, nested);
	public function toString():String return '${base()}$id';
}
