package funkin.play.notes;

import flixel.FlxCamera;
import flixel.math.FlxPoint;
import flixel.system.FlxAssets.FlxShader;
import funkin.data.song.SongData.SongNoteData;
import objects.Note;

/**
 * A note as V-Slice scripts know it, around one of Psych's.
 *
 * It can't be the Psych note itself: scripts read `note.noteData.time` and such, and on Psych's notes `noteData` is just the direction.
 * What scripts usually change on the sprite goes to the real note, which is also here as `note` for anything else.
 */
class NoteSprite
{
	/**
	 * Psych's note.
	 */
	public var note(default, null):Note;

	public var noteData(default, set):SongNoteData;
	function set_noteData(value:SongNoteData):SongNoteData
	{
		// (a note a script made takes the time it's given: its engine's note isn't on the song, and is only drawn)
		if(ownNote && value != null && note != null) note.strumTime = value.time;
		return noteData = value;
	}

	// If the engine's note is this one's own, made by a script (`new NoteSprite(noteStyle, direction)`), not one of the song's
	var ownNote:Bool = false;

	/**
	 * Set by scripts to tell the note's miss was already dealt with.
	 */
	public var handledMiss:Bool = false;

	/**
	 * The note's long note (`SustainTrail`), null for a note without one. Scripts can give it another.
	 */
	public var holdNoteSprite(get, set):Dynamic;
	var customHold:Dynamic = null;
	function get_holdNoteSprite():Dynamic
	{
		if(customHold != null) return customHold;
		// (any note with a length has one, like on V-Slice, where `isHoldNote` and this always agree: one too short for a piece of its own here
		// has an empty one)
		return (note.sustainLength > 0 || (note.tail != null && note.tail.length > 0)) ? SustainTrail.get(note) : null;
	}
	function set_holdNoteSprite(value:Dynamic):Dynamic return customHold = value;

	/**
	 * Gives the note the look of a note style (V-Slice's mods change the style of the notes on the screen with it).
	 */
	public function setupNoteGraphic(noteStyle:funkin.play.notes.notestyle.NoteStyle):Void setupNoteGraphicOf(note, noteStyle);

	static function setupNoteGraphicOf(note:Note, noteStyle:funkin.play.notes.notestyle.NoteStyle):Void
	{
		if(noteStyle == null || note == null) return;
		if(noteStyle.usesEngineLook('note')) note.restoreEngineLook();
		else noteStyle.applyToNote(note);
	}

	public function playNoteAnimation(?direction:Int):Void
	{
		if(direction == null) direction = note.noteData;
		var name:String = Note.colArray[direction % Note.colArray.length] + 'Scroll';
		if(note.animation.exists(name)) note.animation.play(name, true);
	}

	/**
	 * The same object is returned for the same note every time.
	 */
	// (V-Slice's: the colors of the four directions, which its animations are named by. Private there, but scripts read it)
	public static final DIRECTION_COLORS:Array<String> = ['purple', 'blue', 'green', 'red'];

	public static function get(note:Note):NoteSprite
	{
		if(note == null) return null;

		var sprite:NoteSprite = note.extraData.get('vsliceNote');
		if(sprite == null)
		{
			sprite = new NoteSprite(note);
			note.extraData.set('vsliceNote', sprite);
		}
		return sprite;
	}

	/**
	 * Scripts make their own too, like on V-Slice (`new NoteSprite(noteStyle, direction)`: YOURSELF's held notes send a hit of one every
	 * step): one around a note of the engine's of its own, which isn't on the song.
	 */
	public function new(noteOrStyle:Dynamic, ?direction:Int)
	{
		var note:Note = Std.downcast(noteOrStyle, Note);
		if(note == null)
		{
			ownNote = true;
			note = new Note(0, (direction != null) ? direction : 0, null, false, true);
			if(Std.isOfType(noteOrStyle, funkin.play.notes.notestyle.NoteStyle)) setupNoteGraphicOf(note, noteOrStyle);
		}
		this.note = note;
		noteData = new SongNoteData(note.strumTime, note.noteData + (note.mustPress ? 0 : 4), note.sustainLength, (note.noteType != null) ? note.noteType : '');

		// what the chart says besides the kind: [{n: (name), v: (value)}, ...]
		var raw:Dynamic = note.extraData.get('vsliceParams');
		if(Std.isOfType(raw, Array))
		{
			var list:Array<Dynamic> = raw;
			for (param in list)
				if(param != null)
					noteData.params.push({name: (param.n != null) ? param.n : param.name, value: (param.v != null) ? param.v : param.value});
		}
	}

	/**
	 * The parameters the note has on the chart, for the note kinds that have them.
	 */
	/**
	 * If hitting the note counts for the score (V-Slice's): false for the note kinds that say so. Scripts that score the hits themselves
	 * check it, VS Vamp's scored nothing without it.
	 */
	public var scoreable(get, set):Bool;
	var scoreableSet:Null<Bool> = null;
	function get_scoreable():Bool
	{
		if(scoreableSet != null) return scoreableSet;
		#if HSCRIPT_ALLOWED
		var kind = (noteData != null && noteData.kind != null && noteData.kind.length > 0) ? backend.VSliceScripts.getNoteKind(noteData.kind) : null;
		if(kind != null) return kind.scoreable;
		#end
		return true;
	}
	function set_scoreable(value:Bool):Bool return scoreableSet = value;

	public var params(get, never):Array<Dynamic>;
	function get_params():Array<Dynamic> return noteData.params;

	public function getParam(name:String):Dynamic
	{
		for (param in noteData.params)
			if(param.name == name)
				return param.value;
		return null;
	}

	public var kind(get, set):String;
	function get_kind():String return noteData.kind;
	function set_kind(value:String):String
	{
		note.noteType = value;
		return noteData.kind = value;
	}

	public var direction(get, set):Int;
	function get_direction():Int return note.noteData;
	function set_direction(value:Int):Int return note.noteData = value;

	/**
	 * The note's time, which is its `noteData`'s like on V-Slice: notes scripts make get it by being given one (VS Vamp's notes of its
	 * middle key were all at the start of the song, missed as soon as they showed up).
	 */
	public var strumTime(get, set):Float;
	function get_strumTime():Float return (noteData != null) ? noteData.time : note.strumTime;
	function set_strumTime(value:Float):Float
	{
		if(noteData != null) noteData.time = value;
		if(ownNote) note.strumTime = value;
		return value;
	}

	public var isHoldNote(get, never):Bool;
	function get_isHoldNote():Bool return note.sustainLength > 0;

	// (scripts that hit notes themselves set these three: see funkin.util.GRhythmUtil.processWindow())
	public var hasMissed(get, set):Bool;
	function get_hasMissed():Bool return note.missed || note.tooLate;
	function set_hasMissed(value:Bool):Bool return note.tooLate = value;

	// Scripts that deal with a note themselves (cancelling its hit) set this so the game leaves it alone from then on
	public var hasBeenHit(get, set):Bool;
	function get_hasBeenHit():Bool return note.mustPress ? note.wasGoodHit : note.hitByOpponent;
	function set_hasBeenHit(value:Bool):Bool
	{
		if(note.mustPress) note.wasGoodHit = value;
		else note.hitByOpponent = value;
		return value;
	}

	public var mayHit(get, set):Bool;
	function get_mayHit():Bool return note.canBeHit;
	function set_mayHit(value:Bool):Bool return note.canBeHit = value;

	// (the note works it out again each frame, from its time)
	public var tooEarly(get, set):Bool;
	function get_tooEarly():Bool return !note.canBeHit && !note.tooLate && !note.wasGoodHit;
	function set_tooEarly(value:Bool):Bool return value;

	public var lowPriority(get, set):Bool;
	function get_lowPriority():Bool return note.lowPriority;
	function set_lowPriority(value:Bool):Bool return note.lowPriority = value;

	// The sprite

	public var x(get, set):Float;
	function get_x():Float return note.x;
	function set_x(value:Float):Float
	{
		if(!ownNote)
		{
			// (put in the middle of its lane, where V-Slice's strumline puts it: that's where it goes by itself, and it stays with it)
			var line:Strumline = parentStrumline;
			note.copyX = line != null && line.isLanePlace(value, note.noteData, note.width, false);
			note.followedX = note.copyX ? value : Math.NaN; //(not somewhere else than where it went by itself, see `Note.followStrumNote()`)
		}

		return note.x = value;
	}

	public var y(get, set):Float;
	function get_y():Float return note.y;
	function set_y(value:Float):Float return note.y = value;

	public var alpha(get, set):Float;
	function get_alpha():Float return note.alpha;
	function set_alpha(value:Float):Float
	{
		note.multAlpha = value; //the note's own alpha follows its strum's every frame
		return note.alpha = value;
	}

	public var visible(get, set):Bool;
	function get_visible():Bool return note.visible;
	function set_visible(value:Bool):Bool return note.visible = value;

	public var angle(get, set):Float;
	function get_angle():Float return note.angle;
	function set_angle(value:Float):Float return note.angle = value;

	public var color(get, set):FlxColor;
	function get_color():FlxColor return note.color;
	function set_color(value:FlxColor):FlxColor return note.color = value;

	public var shader(get, set):FlxShader;
	function get_shader():FlxShader return note.shader;
	function set_shader(value:FlxShader):FlxShader
	{
		// (taking it off gives the note back its own, the one that colors it: see SustainTrail's)
		note.shader = (value != null) ? value : note.engineShader();
		return value;
	}

	// (scripts put the notes they make on the HUD with it, VS Vamp's: they stayed on the game's camera, smaller and somewhere else)
	public var camera(get, set):FlxCamera;
	function get_camera():FlxCamera return note.camera;
	function set_camera(value:FlxCamera):FlxCamera return note.camera = value;

	public var cameras(get, set):Array<FlxCamera>;
	function get_cameras():Array<FlxCamera> return note.cameras;
	function set_cameras(value:Array<FlxCamera>):Array<FlxCamera> return note.cameras = value;

	/**
	 * The strumline the note is on.
	 */
	public var parentStrumline(get, default):Strumline = null;
	function get_parentStrumline():Strumline
		return (parentStrumline != null || ownNote) ? parentStrumline : Strumline.ofNote(note);

	public var scale(get, never):FlxPoint;
	function get_scale():FlxPoint return note.scale;

	/**
	 * After changing its `scale`, like on any sprite: the note stays in the middle of its lane.
	 */
	public function updateHitbox():Void
	{
		if(ownNote) note.updateHitbox();
		else note.updateCentered();
	}

	public function centerOffsets(adjustPosition:Bool = false):Void note.centerOffsets(adjustPosition);
	public function centerOrigin():Void note.centerOrigin();

	public var offset(get, never):FlxPoint;
	function get_offset():FlxPoint return note.offset;

	public var width(get, never):Float;
	function get_width():Float return note.width;

	public var height(get, never):Float;
	function get_height():Float return note.height;

	/**
	 * The length of the note's hold, in milliseconds (0 for a note without one).
	 */
	public var length(get, set):Float;
	function get_length():Float return (noteData != null) ? noteData.length : note.sustainLength;
	function set_length(value:Float):Float
	{
		if(noteData != null) noteData.length = value;
		return note.sustainLength = value;
	}

	// (moves the note up or down from where it goes, like V-Slice's)
	public var yOffset(get, set):Float;
	function get_yOffset():Float return note.offsetY;
	function set_yOffset(value:Float):Float return note.offsetY = value;

	/**
	 * Takes most of the color out of the note, like V-Slice's do to the holds that were let go.
	 */
	public function desaturate():Void
	{
		note.extraData.set('vsliceSaturation', 0.2);
		applyHSV();
	}

	/**
	 * Changes the hue of the note, V-Slice's way (1: as it is; it also gets lighter or darker with it).
	 */
	public function setHue(hue:Float):Void
	{
		note.extraData.set('vsliceHue', hue);
		applyHSV();
	}

	// The engine's notes are colored by their palette (the Note Colors' options): the hue and saturation are applied to its three colors,
	// the way V-Slice's shader does to each pixel. Notes without one get V-Slice's shader
	function applyHSV():Void
	{
		var hue:Float = note.extraData.exists('vsliceHue') ? note.extraData.get('vsliceHue') : 1.0;
		var saturation:Float = note.extraData.exists('vsliceSaturation') ? note.extraData.get('vsliceSaturation') : 1.0;

		if(note.rgbShader != null && note.rgbShader.enabled)
		{
			var base:Array<FlxColor> = note.extraData.get('vsliceHSVBase');
			if(base == null)
			{
				base = [note.rgbShader.r, note.rgbShader.g, note.rgbShader.b];
				note.extraData.set('vsliceHSVBase', base);
			}
			note.rgbShader.r = shifted(base[0], hue, saturation);
			note.rgbShader.g = shifted(base[1], hue, saturation);
			note.rgbShader.b = shifted(base[2], hue, saturation);
			return;
		}

		var hsv:funkin.graphics.shaders.HSVShader = note.extraData.get('vsliceHSVShader');
		if(hsv == null)
		{
			hsv = new funkin.graphics.shaders.HSVShader();
			note.extraData.set('vsliceHSVShader', hsv);
		}
		hsv.hue = hue;
		hsv.saturation = saturation;
		note.shader = hsv;
	}

	static function shifted(color:FlxColor, hue:Float, saturation:Float):FlxColor
	{
		var h:Float = ((color.hue / 360) * hue) % 1;
		var v:Float = Math.min(1, color.brightness * (hue * 0.5 + 0.5));
		return FlxColor.fromHSB(h * 360, Math.min(1, color.saturation * saturation), v, color.alphaFloat);
	}

	public function toString():String
	{
		return 'NoteSprite($noteData)';
	}
}
