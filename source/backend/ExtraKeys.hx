package backend;

import flixel.input.keyboard.FlxKey;

/**
 * Songs with another number of arrows than 4 (1 to 9 per side), like Shaggy's 6 and 9 key songs.
 *
 * A song says how many with `"keyCount": 6` in its chart (Psych Engine Extra Keys' `"mania"` is read too: its number plus one).
 * The chart's notes are then 0 to keyCount-1 on one side and keyCount to keyCount*2-1 on the other, like Psych's 0-3 and 4-7.
 *
 * Each column is drawn with one of the 4 arrows or the middle one (its own picture with the engine's note skin, `noteSkins/middleNote_assets`,
 * and the up arrow with any other skin), colored as the arrow of its place:
 * a second arrow of the same direction gets another color (6 keys: purple, green, red, yellow, blue, dark blue). The arrows get
 * smaller the more there are, and the keys are set in Options > More > Extra Keys (S D F J K L for 6 keys...).
 */
class ExtraKeys
{
	public static inline var MIN:Int = 1;
	public static inline var MAX:Int = 9;

	/**
	 * The number of arrows of each side in the song being played (or charted): 4 everywhere else.
	 */
	public static var keyCount(default, null):Int = 4;

	// 0 left, 1 down, 2 up, 3 right, 4 the middle one (a "space" key)
	public static final LAYOUTS:Array<Array<Int>> = [
		[],
		[4],
		[0, 3],
		[0, 4, 3],
		[0, 1, 2, 3],
		[0, 1, 4, 2, 3],
		[0, 2, 3, 0, 1, 3],
		[0, 2, 3, 4, 0, 1, 3],
		[0, 1, 2, 3, 0, 1, 2, 3],
		[0, 1, 2, 3, 4, 0, 1, 2, 3]
	];

	// how big the arrows are, by how many there are
	static final SCALES:Array<Float> = [1, 1, 1, 1, 1, 0.9, 0.8, 0.7, 0.62, 0.56];

	public static final DEFAULT_KEYS:Array<Array<FlxKey>> = [
		[],
		[SPACE],
		[F, J],
		[F, SPACE, J],
		[], //(4 keys: the usual note keys)
		[D, F, SPACE, J, K],
		[S, D, F, J, K, L],
		[S, D, F, SPACE, J, K, L],
		[A, S, D, F, H, J, K, L],
		[A, S, D, F, SPACE, H, J, K, L]
	];

	// Separate rows are created for each save and each skin so editing one never changes a default.
	public static function defaultExtraColors():Array<Array<FlxColor>>
	{
		return [
			[0xFFD8D8D8, 0xFFFFFFFF, 0xFF4A4A4A], // middle
			[0xFFE8C400, 0xFFFFFFFF, 0xFF6B4A00], // second left
			[0xFF9B3FE0, 0xFFFFFFFF, 0xFF3A1060], // second down
			[0xFFB31D3A, 0xFFFFFFFF, 0xFF4A0011], // second up
			[0xFF2847D9, 0xFFFFFFFF, 0xFF0B1A5C]  // second right
		];
	}

	static var listening:Bool = false;

	/**
	 * Back to 4 on every screen change: the screens with notes of their own (a song, the chart editor) set theirs when they're made.
	 */
	public static function init():Void
	{
		if(listening) return;
		listening = true;
		FlxG.signals.preStateSwitch.add(function() setKeyCount(4));
	}

	/**
	 * How many arrows a song has: its "keyCount", or Extra Keys' "mania" plus one, or 4.
	 */
	public static function countOf(song:Dynamic):Int
	{
		if(song == null) return 4;
		var count:Dynamic = Reflect.field(song, 'keyCount');
		if(count == null)
		{
			var mania:Dynamic = Reflect.field(song, 'mania');
			var number:Null<Int> = (mania != null) ? Std.parseInt(Std.string(mania)) : null;
			if(number != null) count = maniaKeys(number, highestColumn(song));
		}
		var number:Null<Int> = (count != null) ? Std.parseInt(Std.string(count)) : null;
		return (number == null) ? 4 : Std.int(FlxMath.bound(number, MIN, MAX));
	}

	/**
	 * How many arrows a "mania" means. Two kinds of charts have it: Psych Engine Extra Keys' (its number plus one: 3 is 4 arrows) and
	 * the older one of Shaggy's mod and Kade forks (0 is 4 arrows, 1 is 6, 2 is 7, 3 is 9), which many Psych mods' charts still carry
	 * ("mania": 0 on a song of 4: Wednesday's Infidelity's played with one arrow). The one that fits the columns the notes use is taken.
	 */
	static function maniaKeys(mania:Int, highest:Int):Int
	{
		var extraKeys:Int = mania + 1;
		if(highest < 0 || highest < extraKeys * 2) return extraKeys;
		var shaggy:Int = (mania >= 0 && mania < 4) ? [4, 6, 7, 9][mania] : 0;
		if(shaggy > 0 && highest < shaggy * 2) return shaggy;
		// (neither: as many as the notes use, half on each side)
		return Std.int(FlxMath.bound(Math.ceil((highest + 1) / 2), MIN, MAX));
	}

	// The highest column a note of the chart is on (both sides: Psych's 0 to 7 for 4 arrows), -1 without notes
	static function highestColumn(song:Dynamic):Int
	{
		var highest:Int = -1;
		var sections:Array<Dynamic> = Reflect.field(song, 'notes');
		if(sections == null) return highest;
		for (section in sections)
		{
			var notes:Array<Dynamic> = (section != null) ? Reflect.field(section, 'sectionNotes') : null;
			if(notes == null) continue;
			for (note in notes)
			{
				if(note == null || note.length < 2) continue;
				var column:Null<Int> = Std.parseInt(Std.string(note[1]));
				if(column != null && column > highest) highest = column;
			}
		}
		return highest;
	}

	public static function setKeyCount(count:Int):Void
	{
		count = Std.int(FlxMath.bound(count, MIN, MAX));
		if(count == keyCount) return;
		keyCount = count;
		objects.Note.swagWidth = 160 * 0.7 * scale();
		objects.Note.globalRgbShaders = []; //(their colors are by column)
	}

	/**
	 * How big the arrows are compared to 4 keys (and to how much they were made smaller for more strumlines to fit, `fitScale`).
	 */
	public static inline function scale():Float
		return SCALES[keyCount] * fitScale;

	/**
	 * How much smaller a song makes every arrow for all of its strumlines to fit side by side (the extra characters' own receptors,
	 * see PlayState.fitStrumlines()): 1 is their usual size. Back to 1 when the song is left.
	 */
	public static var fitScale(default, null):Float = 1;

	public static function setFitScale(value:Float):Void
	{
		value = FlxMath.bound(value, 0.25, 1);
		if(value == fitScale) return;
		fitScale = value;
		objects.Note.swagWidth = 160 * 0.7 * scale();
	}

	/**
	 * What a column looks like: 0 left, 1 down, 2 up, 3 right, 4 the middle one.
	 */
	public static function shapeOf(column:Int):Int
	{
		if(column < 0) return 0;
		var layout:Array<Int> = LAYOUTS[keyCount];
		return layout[column % layout.length];
	}

	/**
	 * The arrow a column is drawn with, and the animation it makes characters sing: 0 left, 1 down, 2 up (the middle one too), 3 right.
	 */
	public static function animShape(column:Int):Int
	{
		var shape:Int = shapeOf(column);
		return (shape == 4) ? 2 : shape;
	}

	/**
	 * The picture of the middle column (and its receptor), when the arrows are the engine's own: "noteSkins/middleNote_assets", with the
	 * Note Skin option's ending if there's one made for it ("-future"...). Null for the other columns and the other skins, which draw
	 * the middle one with their up arrow. Its animations are "arrowMIDDLE" (the receptor), "middle" (the note), "middle press",
	 * "middle confirm", "middle hold piece" and "middle hold end".
	 */
	public static function middleSkin(column:Int, skin:String):String
	{
		if(column < 0 || skin == null || shapeOf(column) != 4) return null;

		final BASE:String = 'noteSkins/NOTE_assets';
		if(!StringTools.startsWith(skin, BASE)) return null;
		var ending:String = skin.substr(BASE.length);

		// (looked for once: the notes are made all the time, and a file that isn't there is slow to look for on phones)
		if(!middleSkins.exists(ending))
		{
			var candidate:String = 'noteSkins/middleNote_assets' + ending;
			middleSkins.set(ending, Paths.fileExists('images/$candidate.png', IMAGE) ? candidate : null);
		}
		return middleSkins.get(ending);
	}
	static var middleSkins:Map<String, String> = [];

	/**
	 * The letter of a column in the skins made for "Psych Engine Extra Keys" (`Note.keysShit` there): each column has its own colored
	 * arrows, named by letter ("A" the note, "A hold", "A tail", "A press", "A confirm"), and the receptors are "arrowLEFT", "arrowDOWN",
	 * "arrowUP", "arrowRIGHT" and "arrowSPACE" (the middle one). Its layouts of 1 to 9 arrows are the same as these.
	 */
	public static function letterOf(column:Int):String
	{
		var letters:Array<String> = LETTERS[keyCount];
		return (letters == null || column < 0) ? null : letters[column % letters.length];
	}
	static final LETTERS:Array<Array<String>> = [
		[], ['E'], ['A', 'D'], ['A', 'E', 'D'], ['A', 'B', 'C', 'D'], ['A', 'B', 'E', 'C', 'D'], ['A', 'C', 'D', 'F', 'B', 'I'],
		['A', 'C', 'D', 'E', 'F', 'B', 'I'], ['A', 'B', 'C', 'D', 'F', 'G', 'H', 'I'], ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I']
	];

	/**
	 * The name of a column's receptor in those skins ("arrowSPACE" for the middle one).
	 */
	public static function letterReceptorOf(column:Int):String
		return 'arrow' + ['LEFT', 'DOWN', 'UP', 'RIGHT', 'SPACE'][shapeOf(column)];

	/**
	 * The same for the pixel stages: "pixelUI/noteSkins/middleNote_assets" (with the Note Skin option's ending if there's one made for it),
	 * one column of 5 frames like the other pixel arrows have: the receptor, the note, the press (2) and the confirm (2... 3 and 4).
	 * Null where the middle one is drawn with the up arrow.
	 */
	public static function middlePixelSkin(column:Int, skin:String):String
	{
		if(column < 0 || skin == null || shapeOf(column) != 4) return null;

		final BASE:String = 'noteSkins/NOTE_assets';
		if(!StringTools.startsWith(skin, BASE)) return null;
		var ending:String = skin.substr(BASE.length);

		if(!middlePixelSkins.exists(ending))
		{
			var candidate:String = 'pixelUI/noteSkins/middleNote_assets' + ending;
			middlePixelSkins.set(ending, Paths.fileExists('images/$candidate.png', IMAGE) ? candidate : null);
		}
		return middlePixelSkins.get(ending);
	}
	static var middlePixelSkins:Map<String, String> = [];

	/**
	 * The colors of a column (fill, light, outline), from the ones set in Note Colors for its direction.
	 */
	public static function rgbOf(column:Int, ?pixel:Bool = false):Array<FlxColor>
	{
		if(keyCount == 4) return colorsForSlot(((column % 4) + 4) % 4, pixel);
		var shape = shapeOf(column);
		if(shape == 4) return colorsForSlot(4, pixel);

		var layout = LAYOUTS[keyCount];
		for (i in 0...(column % layout.length))
			if(layout[i] == shape) return colorsForSlot(5 + shape, pixel);
		return colorsForSlot(shape, pixel);
	}

	// The nine-key layout contains each palette once, in the same order as the color editor.
	public static function colorsForSlot(slot:Int, pixel:Bool, defaults:Bool = false):Array<FlxColor>
	{
		var prefs = defaults ? ClientPrefs.defaultData : ClientPrefs.data;
		if(slot < 4) return (pixel ? prefs.arrowRGBPixel : prefs.arrowRGB)[slot];
		return (pixel ? prefs.extraArrowRGBPixel : prefs.extraArrowRGB)[slot - 4];
	}

	/**
	 * How far the arrows of a side are moved so that they're centered where 4 would be.
	 */
	public static function sideShift():Float
		return (4 * 160 * 0.7 - keyCount * objects.Note.swagWidth) / 2;

	/**
	 * The names of the keys of each column (in the Controls' list): "note_left"... for 4, "ek6_0"... for the others.
	 */
	public static function actions(?count:Null<Int>):Array<String>
	{
		if(count == null) count = keyCount;
		if(count == 4) return ['note_left', 'note_down', 'note_up', 'note_right'];
		return [for (i in 0...count) 'ek${count}_$i'];
	}

	/**
	 * The default keys of every number of arrows, put in the game's list of keys (see ClientPrefs.keyBinds), so they're saved with the others.
	 */
	public static function addDefaultBinds(keyBinds:Map<String, Array<FlxKey>>):Void
	{
		for (count in MIN...MAX + 1)
		{
			if(count == 4) continue;
			for (i => action in actions(count))
				if(!keyBinds.exists(action)) keyBinds.set(action, [DEFAULT_KEYS[count][i]]);
		}
	}
}
