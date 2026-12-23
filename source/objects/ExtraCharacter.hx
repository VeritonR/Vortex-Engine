package objects;

import backend.Song.SwagSong;

/**
 * What a chart says about one of its extra characters (the "vortexCharacters" list of a Psych chart).
 */
typedef ExtraCharacterFile =
{
	/** The name notes and scripts know it by (unique in the song). */
	var tag:String;
	/** The character file. */
	var character:String;
	/** "opponent", "player" or "gf": the side it stands on and sings for. */
	@:optional var side:String;
	/** Where it stands, from the spot of the main character of its side. */
	@:optional var x:Float;
	@:optional var y:Float;
	/** It sings every note of its side (a duet), not only the ones marked for it. */
	@:optional var singsAll:Bool;
	/** It stands behind the main character of its side instead of in front. */
	@:optional var behind:Bool;
	/**
	 * Its notes come down receptors of its own instead of its side's (a strumline of its own, like Codename Engine's). Played by the
	 * player if it's on the player's side, by the computer otherwise; the player's keys press both.
	 */
	@:optional var ownStrum:Bool;
	/** Where its receptors are: the left of the first one (blank: in the middle of the screen) and the top (blank: the side's). */
	@:optional var strumX:Null<Float>;
	@:optional var strumY:Null<Float>;
	/** Its receptors can be seen (false: the notes come to nothing, see "hidden" for notes nobody sees either). */
	@:optional var strumVisible:Bool;
}

/**
 * Vortex Engine: a character a song has on top of the opponent, the player and the girlfriend, without a script.
 *
 * It stands next to the main character of its side, dances with them, and sings the notes of that side that are marked for it
 * ("Sung by" on the chart editor, the 5th value of a note on the chart), or all of them if it's set to. A note marked "main"
 * is only for the main character, "all" for everyone on its side, and a tag (or tags, "main,pico2") for those.
 * Scripts get it by its tag, like a Lua sprite: setProperty('pico2.alpha', 0.5), playAnim('pico2', 'hey', true).
 * The "Change Character" event changes it when its first value is the tag.
 */
class ExtraCharacter
{
	public static final SIDES:Array<String> = ['opponent', 'player', 'gf'];

	/** On a note's 5th value: only the main character sings it / everyone of its side does. */
	public static inline final MAIN:String = 'main';
	public static inline final ALL:String = 'all';
	/** Among other names: the ones a note with nothing set has (the main character and the extra ones that sing everything). */
	public static inline final DEFAULT:String = 'default';
	/** Among other names: the girlfriend sings it (like the "GF Sing" note type, which leaves the note its own type). */
	public static inline final GIRLFRIEND:String = 'gf';
	/** Among other names: nobody sees the note (a character singing in the background, see `objects.Note.hiddenNote`). */
	public static inline final HIDDEN:String = 'hidden';

	/** If a note's singers have that name. */
	public static function hasSinger(singers:String, name:String):Bool
	{
		if(singers == null || singers.length < 1) return false;
		for (part in singers.split(',')) if(part.trim() == name) return true;
		return false;
	}

	public var tag:String;
	public var side:String;
	public var singsAll:Bool;
	public var behind:Bool;
	public var offsetX:Float;
	public var offsetY:Float;
	public var place:backend.StageData.ExtraPosition;
	public var lastHitTime:Float = -9999;
	public var lastDirection:Int = -1;

	// A stage defines the anchor, a chart adjusts it, and a script can move the whole cast of this tag.
	public function moveBy(dx:Float, dy:Float):Void
	{
		offsetX += dx;
		offsetY += dy;
		for(c in characters) { c.x += dx; c.y += dy; }
	}

	public static function cameraPoint(c:Character, position:backend.StageData.ExtraPosition):flixel.math.FlxPoint
	{
		var point = c.getCameraCenter();
		point.x += c.cameraPosition[0] + backend.StageData.cameraOffset(position, 0);
		point.y += c.cameraPosition[1] - 100 + backend.StageData.cameraOffset(position, 1);
		return point;
	}

	public static function validTag(tag:String):Bool
		return tag != null && tag.trim().length > 0 && !tag.contains(',') && ![MAIN, ALL, DEFAULT, GIRLFRIEND, HIDDEN,
			'bf', 'boyfriend', 'dad', 'girlfriend', 'opponent', 'player', '0', '1', '2'].contains(tag.toLowerCase());

	// A section is a default. Keep note-specific choices, including GF Sing and multi-singer notes.
	public static function sectionSinger(section:backend.Song.SwagSection, player:Bool, noteType:String, explicit:String):String
	{
		if(section == null || section.extraSection == null || section.gfSection == true || player != (section.mustHitSection == true)
			|| noteType == 'GF Sing' || (explicit != null && explicit.trim().length > 0)) return explicit;
		return section.extraSection;
	}

	public var ownStrum:Bool;
	public var strumX:Null<Float>;
	public var strumY:Null<Float>;
	public var strumVisible:Bool;
	/**
	 * The computer plays its own receptors, also on the side being played: the chart's "vortexControlAllStrums" is false (on by
	 * default, the player's keys play every strumline of their side together, like Codename Engine's strumlines).
	 */
	public var cpuStrum:Bool = false;
	/** Its receptors, with `ownStrum` (made with the song's, see `states.PlayState.makeExtraStrums()`). */
	public var strums:Array<StrumNote> = null;

	/** The character it is now. */
	public var char:Character;
	/** Every character it has been on this song ("Change Character"), to go back to one without loading it again. */
	public var characters:Map<String, Character> = [];

	public function new(data:ExtraCharacterFile)
	{
		tag = data.tag;
		side = SIDES.contains(data.side) ? data.side : 'opponent';
		singsAll = (data.singsAll == true);
		behind = (data.behind == true);
		offsetX = (data.x != null && !Math.isNaN(data.x)) ? data.x : 0;
		offsetY = (data.y != null && !Math.isNaN(data.y)) ? data.y : 0;
		ownStrum = (data.ownStrum == true);
		strumX = (data.strumX != null && !Math.isNaN(data.strumX)) ? data.strumX : null;
		strumY = (data.strumY != null && !Math.isNaN(data.strumY)) ? data.strumY : null;
		strumVisible = (data.strumVisible != false);
	}

	/**
	 * The extra characters of a chart that can be used: with a character and a tag no other one has.
	 */
	public static function listOf(song:SwagSong):Array<ExtraCharacterFile>
	{
		var found:Array<ExtraCharacterFile> = [];
		if(song == null || song.vortexCharacters == null || !Std.isOfType(song.vortexCharacters, Array)) return found;

		var tags:Array<String> = [];
		for (entry in (song.vortexCharacters : Array<Dynamic>))
		{
			if(entry == null || entry.character == null || entry.tag == null) continue;
			var tag:String = Std.string(entry.tag).trim();
			if(tag.length < 1 || tags.contains(tag) || tag == MAIN || tag == ALL) continue;

			tags.push(tag);
			entry.tag = tag;
			found.push(entry);
		}
		return found;
	}

	/**
	 * The vocals of a chart's extra characters that have a file of their own in the song's folder: "Voices-<tag>.ogg" ("extra1" can be
	 * "Voices-Extra1.ogg" too), or "Voices-Extra1.ogg" for the first one of the list, whatever its tag is. `mains`: the names the main
	 * characters' own ones have (their "vocals_file"), which aren't played twice. A V-Slice song names its own files.
	 */
	public static function voicesOf(song:SwagSong, ?mains:Array<String>):Array<{tag:String, side:String, key:String}>
	{
		var found:Array<{tag:String, side:String, key:String}> = [];
		if(song == null || !song.needsVoices || song.vslice != null) return found;

		var list:Array<ExtraCharacterFile> = listOf(song);
		var tags:Array<String> = [for (extra in list) extra.tag.toLowerCase()];
		for (num => extra in list)
		{
			// (the number of one that's another's tag is that one's: "extra2", the first of the list once "extra1" was removed)
			var byNumber:Bool = !tags.contains('extra${num + 1}');
			var key:String = voicesKey(song.song, extra.tag, byNumber ? num + 1 : 0, mains);
			if(key != null) found.push({tag: extra.tag, side: extra.side, key: key});
		}
		return found;
	}

	/** Where the vocals of one extra character are in the "songs" folder, null if the song has none for it. `number`: 0 for none. */
	public static function voicesKey(song:String, tag:String, number:Int = 0, ?mains:Array<String>):String
	{
		#if MODS_ALLOWED
		if(backend.PolymodCompat.getSongAudio(song) != null) return null;
		#end
		for (name in voicesNames(tag, number))
		{
			if(mains != null && mains.filter(main -> main != null && main.toLowerCase() == name.toLowerCase()).length > 0) continue;
			var key:String = '${Paths.formatToSongPath(song)}/Voices-$name';
			if(Paths.fileExists('$key.${Paths.SOUND_EXT}', openfl.utils.AssetType.SOUND, false, 'songs')) return key;
		}
		return null;
	}

	/** What the file can be called after "Voices-", the first one that's there being the one used. */
	public static function voicesNames(tag:String, number:Int = 0):Array<String>
	{
		var names:Array<String> = [];
		if(tag != null && tag.length > 0 && !~/[\\\/:*?"<>|]/.match(tag))
		{
			// (phones and Linux tell capital letters apart)
			names.push(tag);
			var capital:String = tag.charAt(0).toUpperCase() + tag.substr(1);
			if(capital != tag) names.push(capital);
		}
		if(number > 0 && !names.contains('Extra$number')) names.push('Extra$number');
		return names;
	}

	/** The side of the song a note is on, as extra characters say it. */
	public static function sideOf(note:Note):String
		return note.gfNote ? 'gf' : (note.mustPress ? 'player' : 'opponent');

	/** If this one sings that note. */
	public function sings(note:Note):Bool
		return note != null && char != null && singsFor(note.singers, tag, singsAll, side == sideOf(note));

	public static function singsFor(who:String, tag:String, singsAll:Bool, sameSide:Bool):Bool
	{
		// (named on it, it sings it whatever side it stands on: a girlfriend's extra singing notes of the opponent's lanes)
		if(who != null && who.length > 0 && who != ALL)
		{
			for (name in who.split(','))
			{
				name = name.trim();
				if(name == tag) return true;
				if(name == DEFAULT && singsAll && sameSide) return true;
			}
			return false;
		}
		if(!sameSide) return false;
		return (who == ALL) || singsAll;
	}

	/** Who sings a note that two charted notes were (the same one, put on the fields of two singers). */
	public static function mergeSingers(a:String, b:String):String
	{
		if(a == ALL || b == ALL) return ALL;
		var names:Array<String> = [];
		for (list in [a, b])
		{
			var parts:Array<String> = (list == null || list.length < 1) ? [DEFAULT] : [for (name in list.split(',')) name.trim()];
			for (name in parts)
				if(name.length > 0 && !names.contains(name)) names.push(name);
		}
		return names.join(',');
	}

	/** If the main character of its side sings that note (the ones marked only for extra characters it doesn't). */
	public static function mainSings(note:Note):Bool
	{
		return mainSingsFor(note != null ? note.singers : null);
	}

	public static function mainSingsFor(who:String):Bool
	{
		if(who == null || who.length < 1 || who == ALL) return true;
		for (name in who.split(','))
		{
			name = name.trim();
			if(name == MAIN || name == DEFAULT) return true;
		}
		return false;
	}
}
