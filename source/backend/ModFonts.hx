package backend;

#if (MODS_ALLOWED && lime_cffi)
import haxe.io.Bytes;
import haxe.io.Path;
import openfl.text.Font;
import sys.io.File;

/**
 * The fonts of V-Slice mods, known by their own names: on V-Slice a mod's font is one of the game's from when it's loaded, and scripts
 * ask for it by what it's called inside (`text.setFormat('PhantomMuff 1.5', 25)`) instead of by its file. Here only the file was
 * looked for, and a conversation had the system's font.
 *
 * Only their names are read (a few hundred bytes of each file); a font is loaded the first time a text uses it.
 */
class ModFonts
{
	static inline final BASE = PolymodCompat.BASE_FOLDER + '/fonts';
	static var pending:sys.thread.Deque<Array<FontInfo>>;

	// Only read names on the worker. OpenFL objects and the registry stay on the main thread.
	public static function prepareBase(pool:sys.thread.FixedThreadPool):Void
	{
		if(folders.exists(BASE) || pending != null) return;
		var ready = pending = new sys.thread.Deque<Array<FontInfo>>();
		pool.run(() -> {
			try ready.add(read(BASE)) catch(_:Dynamic) {} // Fall back to normal discovery.
		});
	}

	public static function clearCache():Void
	{
		pending = null;
		folders.clear();
	}

	// By the folder they're in, which is looked at once
	static var folders:Map<String, Array<ModFont>> = [];
	static var used:Array<ModFont> = [];

	/**
	 * Makes the fonts of these mods (their folders' names) the ones that are found by name, the first mod's before the others'.
	 */
	public static function use(mods:Array<String>):Void
	{
		var paths:Array<String> = [for (mod in mods) Paths.mods('$mod/fonts')];
		if(!paths.contains(BASE)) paths.push(BASE);
		var prepared = pending == null ? null : pending.pop(false);
		pending = null;

		var fonts:Array<ModFont> = [];
		for (folder in paths)
		{
			if(!folders.exists(folder))
			{
				var names = (folder == BASE && prepared != null) ? prepared : read(folder);
				folders.set(folder, [for(info in names) new ModFont(info.family, info.path)]);
			}
			for (font in folders.get(folder)) fonts.push(font);
		}
		// (after the ones there are: the engine's own come first)
		@:privateAccess
		{
			for (font in used) Font.__registeredFonts.remove(font);
			for (font in fonts) Font.__registeredFonts.push(font);
		}
		used = fonts;
	}

	static function read(folder:String):Array<FontInfo>
	{
		var fonts:Array<FontInfo> = [];
		if(!FileSystem.exists(folder) || !FileSystem.isDirectory(folder)) return fonts;

		for (file in FileSystem.readDirectory(folder))
		{
			if(!['ttf', 'otf'].contains(Path.extension(file).toLowerCase())) continue;

			var path:String = FileSystem.absolutePath('$folder/$file');
			var name:{family:String, style:String} = null;
			try
			{
				name = nameOf(path);
			}
			catch(e:Dynamic)
			{
				trace('Could not read the name of the font "$path": $e');
			}
			if(name == null || name.family == null || name.family.length < 1) continue;

			var font:FontInfo = {family: name.family, path: path};
			// (several files can be of one family: its regular one is the one called just like it)
			if(name.style == null || name.style.toLowerCase() == 'regular') fonts.unshift(font);
			else fonts.push(font);
		}
		return fonts;
	}

	/**
	 * What a TrueType or OpenType font says it's called: its family and its style.
	 */
	public static function nameOf(path:String):{family:String, style:String}
	{
		var input = File.read(path, true);
		input.bigEndian = true;
		try
		{
			input.readInt32();
			var tables:Int = input.readUInt16();
			input.read(6);

			var start:Int = -1;
			for (i in 0...tables)
			{
				var tag:String = input.readString(4);
				input.readInt32();
				var offset:Int = input.readInt32();
				input.readInt32();
				if(tag == 'name')
				{
					start = offset;
					break;
				}
			}
			if(start < 0)
			{
				input.close();
				return null;
			}

			input.seek(start, SeekBegin);
			input.readUInt16();
			var count:Int = input.readUInt16();
			var strings:Int = start + input.readUInt16();
			var records:Array<{platform:Int, language:Int, id:Int, length:Int, offset:Int}> = [];
			for (i in 0...count)
			{
				var platform:Int = input.readUInt16();
				input.readUInt16();
				var language:Int = input.readUInt16();
				var id:Int = input.readUInt16();
				var length:Int = input.readUInt16();
				var offset:Int = input.readUInt16();
				if(id == 1 || id == 2) records.push({platform: platform, language: language, id: id, length: length, offset: offset});
			}

			var found:Map<Int, String> = [];
			// Windows' name in English, then the old one of the Mac, then any
			for (wanted in [3, 1, -1])
				for (record in records)
				{
					if(found.exists(record.id)) continue;
					if(wanted >= 0 && record.platform != wanted) continue;
					if(wanted == 3 && record.language != 0x409) continue;

					input.seek(strings + record.offset, SeekBegin);
					var name:String = decode(input.read(record.length), record.platform != 1);
					if(name.length > 0) found.set(record.id, name);
				}
			input.close();
			return {family: found.get(1), style: found.get(2)};
		}
		catch(e:Dynamic)
		{
			input.close();
			throw e;
		}
	}

	static function decode(bytes:Bytes, wide:Bool):String
	{
		var text:StringBuf = new StringBuf();
		if(wide)
			for (i in 0...(bytes.length >> 1)) text.addChar((bytes.get(i * 2) << 8) | bytes.get(i * 2 + 1));
		else
			for (i in 0...bytes.length) text.addChar(bytes.get(i));
		return text.toString().trim();
	}
}

/**
 * A font that's only loaded when a text uses it.
 */
class ModFont extends Font
{
	var file:String;

	public function new(name:String, file:String)
	{
		super(name);
		this.file = file;
	}

	@:noCompletion override function __initialize():Bool
	{
		if(!__initialized)
		{
			var asked:String = fontName;
			__fromFile(file);
			fontName = asked; //(what it's found by)
			if(src != null) __initialized = true;
		}
		return __initialized;
	}
}

private typedef FontInfo = {family:String, path:String};
#end
