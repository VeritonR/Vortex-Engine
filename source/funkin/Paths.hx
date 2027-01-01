package funkin;

import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import openfl.media.Sound;

/**
 * Psych's Paths with the functions V-Slice scripts call.
 *
 * On V-Slice most of these return the path of the file, which the game then loads by itself.
 * That only works for files the game was built with, so here they return the loaded thing instead (found on the mods like anything else),
 * which is accepted wherever a path would be: `loadGraphic(Paths.image('thing'))`, `FunkinSound.playOnce(Paths.sound('thing'))`...
 */
class Paths
{
	/**
	 * The week's folder files are also looked for in ("week6", "weekend1"...).
	 */
	public static var currentLevel(get, set):String;
	static function get_currentLevel():String return backend.Paths.currentLevel;
	static function set_currentLevel(value:String):String return backend.Paths.currentLevel = value;

	// "shared:images/thing" -> "images/thing", the libraries of V-Slice are just folders here
	public static function stripLibrary(key:String):String
	{
		if(key == null) return null;
		var index:Int = key.indexOf(':');
		return (index > -1) ? key.substr(index + 1) : key;
	}

	/**
	 * The library of a path ("shared:images/thing": "shared"), "preload" when it has none.
	 */
	public static function getLibrary(key:String):String
	{
		var index:Int = (key != null) ? key.indexOf(':') : -1;
		return (index > -1) ? key.substr(0, index) : 'preload';
	}

	/**
	 * Where a file of a library is: here the libraries are folders, it's where the file really is (the current mod's, another mod's
	 * or the game's), whatever library it's asked of.
	 */
	public static function getLibraryPath(file:String, library:String = 'preload'):String
	{
		return anyModPath(stripLibrary(file));
	}

	public static function xml(key:String, ?library:String):String
	{
		var name:String = stripLibrary(key);
		return firstPath(['data/$name.xml', '$name.xml', 'images/$name.xml']);
	}

	public static function ui(key:String, ?library:String):String
	{
		return xml('ui/$key', library);
	}

	// The library something was asked from when it's one of the base game's weeks and the thing isn't found without it:
	// the engine only looks inside the folder of the week being played by itself
	static function libraryOf(key:String, library:String, file:String, type:openfl.utils.AssetType):String
	{
		var index:Int = key.indexOf(':');
		if(index > -1) library = key.substr(0, index);

		if(library == null || library.length < 1 || library == 'shared' || library == 'preload') return null;
		return backend.Paths.fileExists(file, type) ? null : library;
	}

	public static function image(key:String, ?library:String):FlxGraphic
	{
		var name:String = stripLibrary(key);
		return fromItsMod('images/$name.png', () -> backend.Paths.image(name, libraryOf(key, library, 'images/$name.png', IMAGE)));
	}

	// SDK code which needs the path (e.g. Assets.exists) must not stringify a FlxGraphic.
	@:keep public static function imagePath(key:String, ?library:String):String
	{
		var file = 'images/' + stripLibrary(key) + '.png';
		return fromItsMod(file, () -> backend.Paths.getPath(file, IMAGE, libraryOf(key, library, file, IMAGE)));
	}

	// `loadSparrow(key, 'shared')`: scripts made for 0.8 write a library where 0.9 has the id of a mod (0.8's function has nothing
	// there and left it out). Taken as an id it's of no mod, and the script stopped
	static function libraryAsMod(modId:String):Bool
		return backend.PolymodMerge.isLibrary(modId) && backend.PolymodCompat.folderForModId(modId) == null;

	public static function getSparrowAtlas(key:String, ?library:String, modId:String = ''):FlxAtlasFrames
	{
		var name:String = stripLibrary(key);
		#if MODS_ALLOWED if(libraryAsMod(modId)) modId = ''; #end
		#if MODS_ALLOWED
		if(modId != null && modId.length > 0)
		{
			var folder = backend.PolymodCompat.folderForModId(modId);
			var image:String = null;
			var xml:String = null;
			if(folder != null)
			{
				var paths = ['images/$name', name];
				if(library != null && library.length > 0) paths.unshift('$library/images/$name');
				for(path in paths)
				{
					xml = backend.PolymodCompat.findFile(folder, path + '.xml');
					if(xml == null) continue;
					image = backend.PolymodCompat.findFile(folder, path + '.png');
					if(image == null) image = backend.PolymodCompat.findFile(folder, path + '.astc');
					if(image != null) break;
				}
			}
			if(image == null || xml == null) throw 'Could not load Sparrow atlas "$key" from mod "$modId"';
			var bitmap = Assets.getBitmapData(image);
			if(bitmap == null) throw 'Could not decode atlas image "$image"';
			return backend.Paths.emptyZeroFrames(FlxAtlasFrames.fromSparrow(bitmap, sys.io.File.getContent(xml)));
		}
		#end
		return fromItsMod('images/$name.png', () -> backend.Paths.getSparrowAtlas(name));
	}

	public static function getPackerAtlas(key:String, ?library:String, modId:String = ''):FlxAtlasFrames
	{
		var name:String = stripLibrary(key);
		#if MODS_ALLOWED if(libraryAsMod(modId)) modId = ''; #end
		// (0.9: from the mod of that id, like `getSparrowAtlas()`)
		if(modId != null && modId.length > 0)
		{
			var frames:FlxAtlasFrames = fromMod(modId, () -> backend.Paths.getPackerAtlas(name));
			if(frames == null) throw 'Could not load Packer atlas "$key" from mod "$modId"';
			return frames;
		}
		return fromItsMod('images/$name.png', () -> backend.Paths.getPackerAtlas(name));
	}

	/**
	 * Loads something with the mod of that id (V-Slice 0.9's `modId` arguments) as the one files are looked for in first. With no
	 * such mod enabled it's loaded as usual.
	 */
	public static function fromMod<T>(modId:String, load:Void->T):T
	{
		#if MODS_ALLOWED
		var folder:String = (modId != null && modId.length > 0) ? backend.PolymodCompat.folderForModId(modId) : null;
		if(folder != null) return withModFolder(folder, load);
		#end
		return load();
	}

	/**
	 * The library the next files are looked for in first (V-Slice's are the week folders: "week7", "shared"...).
	 */
	public static function setCurrentLevel(name:String):Void
	{
		backend.Paths.setCurrentLevel(name);
	}

	// (a sound that isn't there is null, not the engine's "beep": on V-Slice it's the path of a file that isn't there, so
	// `Assets.exists(Paths.sound(...))` is false. Scripts look for numbered sounds that way, "thing1", "thing2"... until one is missing)
	public static function sound(key:String, ?library:String):Sound
	{
		var name:String = stripLibrary(key);
		return fromItsMod('sounds/$name.${backend.Paths.SOUND_EXT}', () -> backend.Paths.returnSound('sounds/$name', libraryOf(key, library, 'sounds/$name.${backend.Paths.SOUND_EXT}', SOUND), true, false));
	}

	/**
	 * One of the sounds numbered from `min` to `max`: "thing1", "thing2"...
	 */
	public static function soundRandom(key:String, min:Int, max:Int, ?library:String):Sound
	{
		return backend.Paths.sound(stripLibrary(key) + FlxG.random.int(min, max));
	}

	public static function music(key:String, ?library:String):Sound
	{
		var name:String = stripLibrary(key);
		var sound:Sound = fromItsMod('music/$name.${backend.Paths.SOUND_EXT}', () -> backend.Paths.returnSound('music/$name', libraryOf(key, library, 'music/$name.${backend.Paths.SOUND_EXT}', SOUND), true, false));

		// V-Slice keeps each music in a folder of its own ("freakyMenu/freakyMenu"), the engine's are on their own ("freakyMenu")
		var parts:Array<String> = name.split('/');
		if(sound == null && parts.length >= 2 && parts[parts.length - 1] == parts[parts.length - 2])
		{
			parts.pop();
			var plain:String = parts.join('/');
			sound = backend.Paths.returnSound('music/$plain', libraryOf(key, library, 'music/$plain.${backend.Paths.SOUND_EXT}', SOUND), true, false);
		}
		return sound;
	}

	/**
	 * A song's instrumental. With a suffix it's that file exactly, like on V-Slice ("-erect" is "Inst-erect.ogg"), null if the song
	 * doesn't have it; without one, the one the song being played uses.
	 */
	// (`withExtension`: V-Slice gives the path, with or without ".ogg". Here it's the sound itself, so there's no extension to leave out)
	public static function inst(song:String, ?suffix:String, withExtension:Bool = true):Sound
	{
		if(suffix == null || suffix.length < 1)
		{
			// (on a menu there's no song being played: the file of any mod that has it, like V-Slice's)
			var file:Sound = (states.PlayState.instance == null) ? songFile(song, 'Inst') : null;
			return (file != null) ? file : backend.Paths.inst(song);
		}
		return songFile(song, 'Inst' + suffix);
	}

	/**
	 * A song's vocals. With a suffix it's that file exactly ("-bf-erect" is "Voices-bf-erect.ogg"), null if the song doesn't have it:
	 * scripts look for each character's this way. Without one, the ones of the song being played.
	 */
	public static function voices(song:String, ?suffix:String):Sound
	{
		if(suffix == null || suffix.length < 1) return backend.Paths.voices(song);
		return songFile(song, 'Voices' + suffix);
	}

	static function songFile(song:String, name:String):Sound
	{
		if(song == null) return null;
		var key:String = backend.Paths.formatToSongPath(song) + '/' + name;
		var found:Sound = backend.Paths.returnSound(key, 'songs', true, false);
		if(found == null) found = backend.Paths.soundOfFile(anyModPath('songs/$key.${backend.Paths.SOUND_EXT}'));
		return found;
	}

	/**
	 * Folder of a texture atlas inside the images folder, as `FunkinSprite.loadTextureAtlas()` takes it.
	 */
	public static function animateAtlas(path:String, ?library:String):String
	{
		return stripLibrary(path);
	}

	/**
	 * The frames of a texture atlas (V-Slice's). A V-Slice sprite given them (`sprite.frames = Paths.getAnimateAtlas(key)`) becomes that
	 * texture atlas, its animations too (see `FunkinSprite.atlasesOfFrames`). Null if there's no such atlas.
	 */
	public static function getAnimateAtlas(key:String, ?library:String, ?settings:Dynamic):Dynamic
	{
		var sprite:objects.AtlasSprite = new objects.AtlasSprite();
		sprite.loadTextureAtlas(key, library, settings);
		if(!sprite.loaded || sprite.frames == null)
		{
			sprite.destroy();
			return null;
		}
		// (the sprite is kept: its frames are the ones given)
		funkin.graphics.FunkinSprite.atlasesOfFrames.set(sprite.frames, {key: key, library: library, settings: settings, sprite: sprite});
		return sprite.frames;
	}

	// A mod's own font, then V-Slice's (the engine's "vcr.ttf" is another font, its HUD's, and scripts lay their texts out by
	// V-Slice's: spaces to line words up), then the engine's
	public static function font(key:String, ext:String = 'ttf', validate:Bool = true):String
	{
		if(key.indexOf('/') >= 0) return funkin.assets.Paths.font(key, ext, validate);
		return fontFile(haxe.io.Path.extension(key) == '' && ext != null && ext != '' ? key + '.' + ext : key);
	}

	@:allow(funkin.assets.Paths)
	static function fontFile(key:String):String
	{
		var found:String = backend.Paths.font(key);
		#if sys
		if(StringTools.startsWith(found, 'assets/'))
		{
			var vslice:String = backend.PolymodCompat.BASE_FOLDER + '/fonts/$key';
			if(sys.FileSystem.exists(vslice)) return switch(haxe.io.Path.extension(key).toLowerCase())
			{
				case 'ttf', 'otf': vsliceFont(vslice);
				default: vslice;
			}
		}
		#end
		return found;
	}

	#if sys
	static var vsliceFonts:Map<String, String> = [];

	// A font of V-Slice's, loaded from its bytes and given by its name instead of by its path: OpenFL also finds fonts by the name
	// of their file, and the engine's own "vcr.ttf" (its HUD's) would be taken for it, or it for the engine's
	static function vsliceFont(path:String):String
	{
		if(vsliceFonts.exists(path)) return vsliceFonts.get(path);
		var font:openfl.text.Font = null;
		try
		{
			font = openfl.text.Font.fromBytes(openfl.utils.ByteArray.fromBytes(sys.io.File.getBytes(path)));
		}
		catch(e:Dynamic) {}
		if(font == null || font.fontName == null || font.fontName.length < 1) return path;

		@:privateAccess
		{
			openfl.text.Font.__registeredFonts.push(font);
			openfl.text.Font.__fontByName.set(font.fontName, font);
		}
		vsliceFonts.set(path, font.fontName);
		return font.fontName;
	}
	#end

	/**
	 * V-Slice (Polymod) puts the files of every mod that's on together: a mod's scripts find its files whatever mod is the current
	 * one. Here they're looked for in the current mod first; a script's timer, tween or video callback runs while another mod is
	 * the current one, and found nothing: VS Fliqpy's title screen (all black, with the HaxeFlixel logo of a picture that wasn't
	 * found) and its shader for the transition to a song. When a file isn't where it's looked for, it's taken from the mod that's
	 * on that has it. (Each answer is kept: on phones looking for files that aren't there is slow.)
	 */
	static var itsMods:Map<String, String> = [];
	static var itsModsListening:Bool = false;

	// The mod that has this file when the current one doesn't (and it isn't the game's own): null when it's found as usual
	static function itsMod(file:String):String
	{
		#if MODS_ALLOWED
		if(!itsModsListening)
		{
			itsModsListening = true;
			FlxG.signals.preStateSwitch.add(() -> itsMods.clear()); //(what's the current mod, and which mods are on, change between screens)
		}
		var cacheKey:String = backend.Mods.currentModDirectory + '|' + backend.Paths.scriptModDirectory + '|' + file;
		if(itsMods.exists(cacheKey)) return itsMods.get(cacheKey);

		var owner:String = null;
		var usual:String = backend.Paths.getPath(file);
		if(!sys.FileSystem.exists(usual) && !openfl.utils.Assets.exists(usual))
		{
			for (mod in backend.Mods.parseList().enabled)
				// A compiled substate can load its music after the originating module's callback returned.
				// Include the 0.9 layout in the same fallback lookup as the song's own files.
				if(backend.PolymodCompat.findFile(mod, file) != null)
				{
					owner = mod;
					break;
				}
		}
		itsMods.set(cacheKey, owner);
		return owner;
		#else
		return null;
		#end
	}

	// Loads something with the mod that has its file as the one scripts look in first (see `itsMod()`)
	static function fromItsMod<T>(file:String, load:Void->T):T
	{
		var owner:String = itsMod(file);
		if(owner == null) return load();
		return withModFolder(owner, load);
	}

	static function withModFolder<T>(owner:String, load:Void->T):T
	{
		var before:String = backend.Paths.scriptModDirectory;
		backend.Paths.scriptModDirectory = owner;
		var result:T = null;
		try
		{
			result = load();
		}
		catch(e:Dynamic)
		{
			backend.Paths.scriptModDirectory = before;
			throw e;
		}
		backend.Paths.scriptModDirectory = before;
		return result;
	}

	/** Loads a sound of the engine's by its name (`music/x`, with no extension), from the mod that has it when the current one doesn't. */
	public static function ofAnyMod(key:String, load:Void->Sound):Sound
		return fromItsMod('$key.${backend.Paths.SOUND_EXT}', load);

	/** Where a file is, like `backend.Paths.getPath()`, from the mod that has it when the current one doesn't (see `itsMod()`). */
	public static function anyModPath(file:String):String
		return fromItsMod(file, () -> backend.Paths.getPath(file));

	// On 0.8 `xml()`, `json()` and `txt()` are of the "data" folder. On 0.9 they're of any, and what older mods have is looked for where
	// it was: the .xml of a picture is next to it (`FlxAtlasFrames.fromSparrow(Paths.image(key), Paths.xml(key))`). The first one
	// there is, or the first one when there's none
	static function firstPath(files:Array<String>):String
	{
		var usual:String = anyModPath(files[0]);
		if(isThere(usual)) return usual;
		for (i in 1...files.length)
		{
			var path:String = anyModPath(files[i]);
			if(isThere(path)) return path;
		}
		return usual;
	}

	static function isThere(path:String):Bool
		return backend.MobileStorage.exists(path) || openfl.utils.Assets.exists(path);

	public static function file(key:String, ?type:Dynamic, ?library:String):String
	{
		return anyModPath(stripLibrary(key));
	}

	public static function txt(key:String, ?library:String):String
	{
		var name:String = stripLibrary(key);
		return firstPath(['data/$name.txt', '$name.txt']);
	}

	public static function json(key:String, ?library:String):String
	{
		var name:String = stripLibrary(key);
		return firstPath(['data/$name.json', '$name.json', 'images/$name.json']);
	}

	// A subtitles file, in "data" unless said otherwise
	public static function srt(key:String, ?library:String, ?directory:String = 'data/'):String
	{
		if(directory == null) directory = 'data/';
		return backend.Paths.getPath('$directory${stripLibrary(key)}.srt');
	}

	public static function frag(key:String, ?library:String):String
	{
		return anyModPath('shaders/${stripLibrary(key)}.frag');
	}

	public static function vert(key:String, ?library:String):String
	{
		return anyModPath('shaders/${stripLibrary(key)}.vert');
	}

	public static function videos(key:String, ?library:String):String
	{
		return backend.Paths.video(stripLibrary(key));
	}

	public static function exists(key:String):Bool
	{
		#if sys
		return sys.FileSystem.exists(backend.Paths.getPath(stripLibrary(key)));
		#else
		return openfl.utils.Assets.exists(backend.Paths.getPath(stripLibrary(key)));
		#end
	}
}

// (V-Slice's, for scripts: see the import of it on V-Slice)
enum abstract PathsFunction(String)
{
	public var MUSIC;
	public var INST;
	public var VOICES;
	public var SOUND;
}
