package funkin.data.character;

import objects.Character;

/**
 * Where V-Slice scripts get characters from. Here they're Psych's, made out of the mod's character files like the ones of the song.
 */
class CharacterDataParser
{
	// (V-Slice's: the version of its character files, and what a character has when its file doesn't say)
	public static final CHARACTER_DATA_VERSION:String = '1.0.2';
	public static final CHARACTER_DATA_VERSION_RULE:String = '1.0.x';
	public static final DEFAULT_SINGTIME:Float = 8.0;
	public static final DEFAULT_DANCEEVERY:Float = 1.0;
	public static final DEFAULT_FLIPX:Bool = false;
	public static final DEFAULT_FLIPY:Bool = false;
	public static final DEFAULT_FRAMERATE:Int = 24;
	public static final DEFAULT_ISPIXEL:Bool = false;
	public static final DEFAULT_LOOP:Bool = false;
	public static final DEFAULT_NAME:String = 'Untitled Character';
	public static final DEFAULT_OFFSETS:Array<Float> = [0, 0];
	public static final DEFAULT_HEALTHICON_OFFSETS:Array<Int> = [0, 25];
	public static final DEFAULT_SHOULDBOP:Bool = true;
	public static final DEFAULT_RENDERTYPE:String = 'sparrow';
	public static final DEFAULT_SCALE:Float = 1;
	public static final DEFAULT_SCROLL:Array<Float> = [0, 0];
	public static final DEFAULT_STARTINGANIM:String = 'idle';
	public static final DEFAULT_APPLYSTAGEMATRIX:Bool = false;
	public static final DEFAULT_ANIMTYPE:String = 'framelabel';
	public static final DEFAULT_ATLASSETTINGS:Dynamic = {swfMode: false, cacheOnLoad: false, filterQuality: 1, applyStageMatrix: false, useRenderTexture: false};
	
	// (the characters are read when they're asked for)
	public static function loadCharacterCache():Void {}
	
	/**
	 * The pixel icon of a character for Freeplay ("freeplay/icons/(character)pixel", or the one of a shorter name: "pico-playable" uses "pico"'s),
	 * the frame of its image. Null if there's none.
	 */
	public static function getCharPixelIconAsset(char:String):flixel.graphics.frames.FlxFrame
	{
		if(char == null) return null;
		var parts:Array<String> = char.split('-');
		var name:String = '';
		var found:String = null;
		for (i in 0...parts.length)
		{
			name += parts[i];
			if(backend.Paths.fileExists('images/freeplay/icons/${name}pixel.png', IMAGE)) found = name;
			if(i < parts.length - 1) name += '-';
		}
		if(found == null) return null;
		var graphic:flixel.graphics.FlxGraphic = backend.Paths.image('freeplay/icons/${found}pixel');
		return (graphic != null) ? graphic.imageFrame.frame : null;
	}

	/**
	 * Makes a character. It isn't put anywhere: `currentStage.addCharacter(character, type)` is what places it on the stage.
	 */
	public static function fetchCharacter(charId:String, debug:Bool = false):Character
	{
		if(charId == null || charId.length < 1) return null;

		var character:Character = new Character(0, 0, charId, false);
		if(character.missingCharacter) return null;

		// its script, which V-Slice tells about the character as soon as it's made
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.attachCharacterScript(character, true);
		#end
		return character;
	}

	/**
	 * What a character's file has, with V-Slice's values for what it leaves out: scripts read `data.healthIcon.id` right away. For one of
	 * Psych's characters it's what Psych's file has, with V-Slice's names for its icon and name.
	 */
	public static function fetchCharacterData(charId:String):Dynamic
	{
		#if MODS_ALLOWED
		var data:Dynamic = parseCharacterData(charId);
		if(data == null)
		{
			data = backend.PolymodCompat.getSongCharacterFile(charId, false, Paths.getPath('characters/$charId.json', TEXT));
			if(data == null) return null;
			data = Reflect.copy(data);
			if(data.healthIcon == null) data.healthIcon = {id: data.healthicon};
			data.isPixel = (data.no_antialiasing == true);
			if(data.name == null) data.name = charId;
		}

		fill(data, 'name', DEFAULT_NAME);
		fill(data, 'renderType', DEFAULT_RENDERTYPE);
		for (name in ['offsets', 'cameraOffsets']) fill(data, name, DEFAULT_OFFSETS.copy());
		fill(data, 'startingAnimation', DEFAULT_STARTINGANIM);
		fill(data, 'scale', DEFAULT_SCALE);
		fill(data, 'isPixel', DEFAULT_ISPIXEL);
		fill(data, 'danceEvery', DEFAULT_DANCEEVERY);
		fill(data, 'singTime', DEFAULT_SINGTIME);
		fill(data, 'flipX', DEFAULT_FLIPX);
		fill(data, 'animations', []);
		fill(data, 'healthIcon', {});
		var icon:Dynamic = data.healthIcon;
		fill(icon, 'id', charId);
		fill(icon, 'shouldBop', DEFAULT_SHOULDBOP);
		fill(icon, 'scale', DEFAULT_SCALE);
		fill(icon, 'flipX', DEFAULT_FLIPX);
		fill(icon, 'offsets', DEFAULT_OFFSETS.copy());
		fill(icon, 'isPixel', data.isPixel);
		return data;
		#else
		return null;
		#end
	}

	static function fill(data:Dynamic, name:String, value:Dynamic):Void
	{
		if(Reflect.field(data, name) == null) Reflect.setField(data, name, value);
	}

	/**
	 * What a character's file has, as it's written (V-Slice's `parseCharacterData()`). Null if there's no such character.
	 */
	public static function parseCharacterData(charId:String):Dynamic
	{
		#if MODS_ALLOWED
		if(charId == null) return null;
		for (mod in [backend.Mods.currentModDirectory, backend.PolymodCompat.BASE_MOD])
		{
			if(mod == null || mod.length < 1) continue;
			var path:String = backend.PolymodCompat.findFile(mod, 'data/characters/$charId.json');
			if(path == null) continue;
			try
			{
				return haxe.Json.parse(sys.io.File.getContent(path));
			}
			catch(e:Dynamic)
			{
				trace('The character "$charId" could not be read: $e');
			}
		}
		#end
		return null;
	}

	/**
	 * V-Slice keeps the characters it read here, scripts put theirs in it too. The engine reads them when it needs them:
	 * what scripts put here is kept and not used.
	 */
	public static var characterCache:Dynamic = {h: []};

	/**
	 * Every character there is, like on V-Slice: the mod's (its libraries too) and the base game's. Mods check this before changing
	 * to a character, so leaving the base game's out meant they never changed back to "bf" or "gf" (You Can't Run's pixel part).
	 */
	public static function listCharacterIds():Array<String>
	{
		#if MODS_ALLOWED
		return backend.PolymodCompat.listDataIds('characters');
		#else
		return [];
		#end
	}
}
