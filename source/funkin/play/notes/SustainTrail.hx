package funkin.play.notes;

import flixel.FlxCamera;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFrame;
import flixel.graphics.tile.FlxDrawTrianglesItem.DrawData;
import flixel.math.FlxPoint;
import flixel.system.FlxAssets.FlxShader;
import funkin.data.song.SongData.SongNoteData;
import objects.Note;

/**
 * A long note as V-Slice scripts know it (what's in `strumline.holdNotes`): one for the whole hold, around the pieces Psych
 * makes it out of. What scripts change on it goes to all of its pieces.
 */
class SustainTrail
{
	/**
	 * Psych's note the hold comes out of (its pieces are its `tail`).
	 */
	public var parentNote(default, null):Note;

	/**
	 * The same object is returned for the same hold every time.
	 */
	public static function get(note:Note):SustainTrail
	{
		if(note == null) return null;

		var trail:SustainTrail = note.extraData.get('vsliceHold');
		if(trail == null)
		{
			trail = new SustainTrail(note);
			note.extraData.set('vsliceHold', trail);
		}
		return trail;
	}

	function new(note:Note)
	{
		parentNote = note;
	}

	// The pieces still on the screen
	function pieces():Array<Note>
	{
		return [for (piece in parentNote.tail) if(piece != null && piece.exists) piece];
	}

	function firstPiece():Note
	{
		for (piece in parentNote.tail)
			if(piece != null && piece.exists) return piece;
		return null;
	}

	public var noteData(get, never):SongNoteData;
	function get_noteData():SongNoteData return NoteSprite.get(parentNote).noteData;

	/**
	 * The arrow the long note goes with and the color it has. Scripts that mix the arrows up change it, like `NoteSprite.direction`.
	 */
	public var noteDirection(get, set):Int;
	function get_noteDirection():Int
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.noteData : parentNote.noteData;
	}
	function set_noteDirection(value:Int):Int
	{
		if(value == noteDirection) return value;
		var line:Strumline = parentStrumline;
		for (piece in pieces())
		{
			piece.noteData = value;
			if(piece.hasStyleLook)
			{
				if(line != null && line.noteStyle != null) line.noteStyle.applyToNote(piece);
			}
			else if(piece.rgbShader != null) piece.defaultRGB();
		}
		return value;
	}

	public var strumTime(get, never):Float;
	function get_strumTime():Float return parentNote.strumTime;

	public var fullSustainLength(get, never):Float;
	function get_fullSustainLength():Float return parentNote.sustainLength;

	/**
	 * How much of the hold is left: all of it until its note is hit, then less and less while it's held.
	 */
	public var sustainLength(get, set):Float;
	function get_sustainLength():Float
	{
		if(!hitNote) return parentNote.sustainLength;
		return Math.max(0, parentNote.strumTime + parentNote.sustainLength - backend.Conductor.songPosition);
	}
	// (scripts that hold notes themselves shorten it as the song goes, which it already is here: its pieces go as they're passed)
	function set_sustainLength(value:Float):Float return value;

	/** V-Slice's: how much longer it's drawn, for the "ScrollVelocity" events. Its pieces here are placed one by one. */
	public var lengthScale:Float = 1;

	public var hitNote(get, set):Bool;
	function get_hitNote():Bool return parentNote.mustPress ? parentNote.wasGoodHit : parentNote.hitByOpponent;

	// (a script that does the hit itself says it was: the engine doesn't hit it again)
	function set_hitNote(value:Bool):Bool
	{
		if(parentNote.mustPress) parentNote.wasGoodHit = value;
		else parentNote.hitByOpponent = value;
		return value;
	}

	public var missedNote(get, set):Bool;
	function get_missedNote():Bool return missedByScript || parentNote.missed || parentNote.tooLate;
	function set_missedNote(value:Bool):Bool return missedByScript = value;
	var missedByScript:Bool = false;

	public var handledMiss:Bool = false;

	public var alive(get, never):Bool;
	function get_alive():Bool
	{
		for (piece in parentNote.tail)
			if(piece != null && piece.exists && piece.alive) return true;
		return false;
	}

	public var exists(get, never):Bool;
	function get_exists():Bool return firstPiece() != null;

	public var x(get, set):Float;
	function get_x():Float
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.x : 0;
	}
	function set_x(value:Float):Float
	{
		// (put in the middle of its lane, where V-Slice's strumline puts it: that's where it goes by itself, see `NoteSprite.set_x()`)
		var line:Strumline = parentStrumline;
		var inLane:Bool = line != null && line.isLanePlace(value, parentNote.noteData, width, true);
		meshX = value;
		for (piece in pieces())
		{
			piece.x = value;
			if(!inLane) continue;
			piece.copyX = true;
			piece.followedX = value;
		}
		return value;
	}

	/**
	 * The strumline the long note is on.
	 */
	public var parentStrumline(get, default):Strumline = null;
	function get_parentStrumline():Strumline
		return (parentStrumline != null) ? parentStrumline : Strumline.ofNote(parentNote);

	public var y(get, set):Float;
	function get_y():Float
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.y : 0;
	}
	function set_y(value:Float):Float
	{
		meshY = value;
		var change:Float = value - y;
		for (piece in pieces()) piece.y += change;
		return value;
	}

	public var alpha(get, set):Float;
	function get_alpha():Float
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.alpha : 1;
	}
	function set_alpha(value:Float):Float
	{
		for (piece in pieces())
		{
			piece.multAlpha = value; //(the pieces take their strum's alpha every frame, times this)
			piece.alpha = value;
		}
		return value;
	}

	public var visible(get, set):Bool;
	function get_visible():Bool
	{
		var piece:Note = firstPiece();
		return piece != null && piece.visible;
	}
	function set_visible(value:Bool):Bool
	{
		for (piece in pieces()) piece.visible = value;
		return value;
	}

	public var color(get, set):FlxColor;
	function get_color():FlxColor
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.color : FlxColor.WHITE;
	}
	function set_color(value:FlxColor):FlxColor
	{
		for (piece in pieces()) piece.color = value;
		return value;
	}

	public var shader(get, set):FlxShader;
	function get_shader():FlxShader
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.shader : null;
	}
	function set_shader(value:FlxShader):FlxShader
	{
		// (taking it off gives the pieces back their own: V-Slice's long notes are drawn already colored, these are colored by a shader.
		// Vs Impostor's Monotone Attack takes it off every long note that isn't one of the third singer's)
		for (piece in pieces()) piece.shader = (value != null) ? value : piece.engineShader();
		return value;
	}

	/** The first of its `cameras`. */
	public var camera(get, set):FlxCamera;
	function get_camera():FlxCamera
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.camera : FlxG.camera;
	}
	function set_camera(value:FlxCamera):FlxCamera
	{
		for (piece in pieces()) piece.camera = value;
		return value;
	}

	public var cameras(get, set):Array<FlxCamera>;
	function get_cameras():Array<FlxCamera>
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.cameras : null;
	}
	function set_cameras(value:Array<FlxCamera>):Array<FlxCamera>
	{
		for (piece in pieces()) piece.cameras = value;
		return value;
	}

	/**
	 * The size of the first piece: change its `x` and call `updateHitbox()` to have all of them take it.
	 */
	public var scale(get, never):FlxPoint;
	function get_scale():FlxPoint
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.scale : FlxPoint.get(1, 1);
	}

	/**
	 * Where the first piece's picture is drawn from, like `scale` (scripts that move the trails read it: VS Vamp's).
	 */
	public var offset(get, never):FlxPoint;
	function get_offset():FlxPoint
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.offset : FlxPoint.get();
	}

	/**
	 * Gives the long note the look of a note style.
	 */
	public function setupHoldNoteGraphic(noteStyle:funkin.play.notes.notestyle.NoteStyle):Void
	{
		if(noteStyle == null) return;
		var own:Bool = noteStyle.usesEngineLook('holdNote');
		for (piece in parentNote.tail)
		{
			if(piece == null) continue;
			if(own) piece.restoreEngineLook();
			else noteStyle.applyToNote(piece);
		}
	}

	// What V-Slice draws its long notes with, the pieces here do it themselves
	public var graphic(get, never):flixel.graphics.FlxGraphic;
	function get_graphic():flixel.graphics.FlxGraphic
	{
		var piece:Note = firstPiece();
		if(piece != null && piece.hasStyleLook && piece.graphic != null) return piece.graphic;
		// (the engine's own look is drawn from the notes' picture: scripts work out sizes with V-Slice's, which has eight columns)
		var style:funkin.play.notes.notestyle.NoteStyle = lineStyle();
		var sheet:FlxGraphic = (style != null) ? style.holdPicture() : null;
		if(sheet != null) return sheet;
		// (before its pieces are there, the note's own)
		if(piece == null || piece.graphic == null) return (parentNote != null) ? parentNote.graphic : null;
		return piece.graphic;
	}

	function lineStyle():funkin.play.notes.notestyle.NoteStyle
	{
		var line:Strumline = parentStrumline;
		return (line != null) ? line.noteStyle : null;
	}

	/**
	 * The scroll speed of the chart (V-Slice's: scripts size their own long notes with it).
	 */
	public function getBaseScrollSpeed():Float
	{
		var chart:Dynamic = (funkin.play.PlayState.instance != null) ? funkin.play.PlayState.instance.currentChart : null;
		if(chart != null && chart.scrollSpeed != null) return chart.scrollSpeed;
		return (states.PlayState.SONG != null) ? states.PlayState.SONG.speed : 1.0;
	}
	/**
	 * V-Slice's size of the long note, which is how wide it is (its note style's to start with, see `NoteStyle.fetchHoldNoteScale()`):
	 * its length is the song's.
	 */
	public var zoom(get, set):Float;
	var size:Float = 1;
	function get_zoom():Float return size * styleZoom();
	function set_zoom(value:Float):Float
	{
		var base:Float = styleZoom();
		size = (base != 0) ? value / base : 1;
		for (piece in parentNote.tail)
			if(piece != null && piece.exists) piece.setLineSize(size, 1);
		return value;
	}

	function styleZoom():Float
	{
		var style:funkin.play.notes.notestyle.NoteStyle = lineStyle();
		return ((style != null) ? style.fetchHoldNoteScale() : 0.7) * parentNote.touchScale;
	}

	// (worked out from the picture of V-Slice's long notes and the zoom by the scripts that change it: here it's the pieces' own)
	public var graphicWidth(get, set):Float;
	function get_graphicWidth():Float return width;
	function set_graphicWidth(value:Float):Float return value;
	public function triggerRedraw():Void {}

	public var graphicHeight:Float = 0;
	public var noteStyleOffsets:Array<Float> = [0, 0];
	public function updateClipping(songTime:Float = 0):Void {}
	public function updateColorTransform():Void {}

	/** If the style of the long note is a pixel one. */
	public var isPixel(get, never):Bool;
	function get_isPixel():Bool
	{
		var style:funkin.play.notes.notestyle.NoteStyle = lineStyle();
		return style != null && style.isHoldNotePixel();
	}

	/** V-Slice's: where the picture's end starts to go past the long note, and where the picture stops being drawn (1 is all of it). */
	public var endOffset(get, set):Float;
	var ownEndOffset:Float = Math.NaN;
	function get_endOffset():Float return !Math.isNaN(ownEndOffset) ? ownEndOffset : (isPixel ? 1 : 0.5);
	function set_endOffset(value:Float):Float return ownEndOffset = value;

	public var bottomClip(get, set):Float;
	var ownBottomClip:Float = Math.NaN;
	function get_bottomClip():Float return !Math.isNaN(ownBottomClip) ? ownBottomClip : (isPixel ? 1 : 0.9);
	function set_bottomClip(value:Float):Float return ownBottomClip = value;

	public var yOffset:Float = 0;
	public var scoreable:Bool = true;
	public var trailSegments:Int = 0;

	public var flipY(get, set):Bool;
	function get_flipY():Bool
	{
		var piece:Note = firstPiece();
		return piece != null && piece.flipY;
	}
	function set_flipY(value:Bool):Bool
	{
		for (piece in pieces()) piece.flipY = value;
		return value;
	}

	public var blend(get, set):openfl.display.BlendMode;
	function get_blend():openfl.display.BlendMode
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.blend : null;
	}
	function set_blend(value:openfl.display.BlendMode):openfl.display.BlendMode
	{
		for (piece in pieces()) piece.blend = value;
		return value;
	}

	public var antialiasing(get, set):Bool;
	function get_antialiasing():Bool
	{
		var piece:Note = firstPiece();
		return piece != null && piece.antialiasing;
	}
	function set_antialiasing(value:Bool):Bool
	{
		for (piece in pieces()) piece.antialiasing = value;
		return value;
	}

	/**
	 * Multiplies and adds to the colors of the whole long note (FlxSprite's).
	 */
	public function setColorTransform(redMultiplier:Float = 1, greenMultiplier:Float = 1, blueMultiplier:Float = 1, alphaMultiplier:Float = 1,
		redOffset:Float = 0, greenOffset:Float = 0, blueOffset:Float = 0, alphaOffset:Float = 0):Void
	{
		for (piece in pieces())
		{
			piece.multAlpha = alphaMultiplier;
			piece.setColorTransform(redMultiplier, greenMultiplier, blueMultiplier, alphaMultiplier, redOffset, greenOffset, blueOffset, alphaOffset);
		}
	}

	/** The first piece's: change it with `setColorTransform()` to have all of them take it. */
	public var colorTransform(get, never):openfl.geom.ColorTransform;
	function get_colorTransform():openfl.geom.ColorTransform
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.colorTransform : new openfl.geom.ColorTransform();
	}

	// ---- A shape of its own. V-Slice draws a long note as triangles of its style's picture (eight columns: each direction's piece and
	// end), and scripts that curve them give it others: with `customVertexData` on, that's what's drawn, in place of the pieces.

	public var customVertexData(default, set):Bool = false;
	function set_customVertexData(value:Bool):Bool
	{
		if(value == customVertexData) return value;
		if(value)
		{
			keepPlace();
			// (0.9's scripts give the triangles where they go on the camera, the older ones from the long note's place)
			meshOnCamera = !backend.VSliceScripts.madeBefore09(backend.Mods.currentModDirectory);
		}
		for (piece in parentNote.tail)
			if(piece != null) piece.holdMesh = value ? this : null;
		return customVertexData = value;
	}

	static final DEFAULT_INDICES:Array<Int> = [0, 1, 2, 1, 2, 3, 4, 5, 6, 5, 6, 7];

	public var vertices:DrawData<Float> = new DrawData<Float>();
	public var uvtData:DrawData<Float> = new DrawData<Float>();
	public var indices:DrawData<Int> = new DrawData<Int>(DEFAULT_INDICES.length, false, DEFAULT_INDICES);
	public var vertexColors:DrawData<Int> = null;
	public var meshMinX:Float = 0;
	public var meshMinY:Float = 0;
	public var meshMaxX:Float = 0;
	public var meshMaxY:Float = 0;

	var meshOnCamera:Bool = false;
	// Where the long note was for the script that worked out the triangles (the pieces keep going with their receptor afterwards)
	var meshX:Float = 0;
	var meshY:Float = 0;
	var meshOffsetX:Float = 0;
	var meshOffsetY:Float = 0;
	var pieceUVs:DrawData<Float> = null;

	function keepPlace():Void
	{
		var piece:Note = firstPiece();
		if(piece == null) return;
		meshX = piece.x;
		meshY = piece.y;
		meshOffsetX = piece.offset.x;
		meshOffsetY = piece.offset.y;
	}

	public function setVertices(vertices:Array<Float>):Void
	{
		keepPlace();
		writeVertices(vertices, vertices.length);
	}

	public function setUVTData(uvtData:Array<Float>):Void writeUVTData(uvtData, uvtData.length);

	public function setIndices(indices:Array<Int>):Void
	{
		if(this.indices.length != indices.length) this.indices = new DrawData<Int>(indices.length, false, indices);
		else for (i in 0...indices.length) this.indices[i] = indices[i];
	}

	public function setVertexColors(colors:Array<Int>):Void writeVertexColors(colors, colors.length);

	public function writeVertices(source:Array<Float>, count:Int):Void
	{
		if(vertices.length != count) vertices.length = count;
		for (i in 0...count) vertices[i] = source[i];
	}

	public function writeUVTData(source:Array<Float>, count:Int):Void
	{
		if(uvtData.length != count) uvtData.length = count;
		for (i in 0...count) uvtData[i] = source[i];
	}

	public function writeVertexColors(source:Array<Int>, count:Int):Void
	{
		if(count < 1)
		{
			vertexColors = null;
			return;
		}
		if(vertexColors == null) vertexColors = new DrawData<Int>(count, false);
		else if(vertexColors.length != count) vertexColors.length = count;
		for (i in 0...count) vertexColors[i] = source[i];
	}

	public function restoreDefaultMesh():Void
	{
		vertexColors = null;
		vertices.length = 16;
		uvtData.length = 16;
		setIndices(DEFAULT_INDICES);
		updateClipping();
	}

	/**
	 * Draws the long note once more where it is (scripts that make copies of it on the screen).
	 */
	public function draw():Void
	{
		var first:Note = firstPiece();
		if(first == null) return;
		if(customVertexData)
		{
			drawFrom(first);
			return;
		}
		var shown:Float = first.colorTransform.alphaMultiplier;
		for (piece in pieces())
		{
			if(!piece.visible) continue;
			var before:Float = piece.colorTransform.alphaMultiplier;
			piece.colorTransform.alphaMultiplier = shown;
			piece.draw();
			piece.colorTransform.alphaMultiplier = before;
		}
	}

	/**
	 * Draws the shape the script gave it, when it's the turn of its first piece (the others are what it takes the place of).
	 */
	@:allow(objects.Note)
	function drawFrom(piece:Note):Void
	{
		if(piece != firstPiece() || piece.alpha <= 0 || vertices.length < 6 || indices.length < 3 || uvtData.length < vertices.length) return;

		var picture:FlxGraphic = piece.graphic;
		if(picture == null || picture.bitmap == null) return;
		// (the engine's look isn't on a picture like V-Slice's: the same parts are found on its own)
		var uvs:DrawData<Float> = piece.hasStyleLook ? uvtData : engineUVs(piece);
		if(uvs == null) return;

		for (camera in piece.cameras)
		{
			if(camera == null || !camera.visible || !camera.exists) continue;

			var place:FlxPoint = FlxPoint.get();
			if(meshOnCamera)
			{
				if(meshMaxX < 0 || meshMinX > camera.width || meshMaxY < 0 || meshMinY > camera.height)
				{
					place.put();
					continue;
				}
			}
			else place.set(meshX - meshOffsetX - camera.scroll.x * piece.scrollFactor.x, meshY - meshOffsetY - camera.scroll.y * piece.scrollFactor.y);

			camera.drawTriangles(picture, vertices, indices, uvs, vertexColors, place, piece.blend, true, piece.antialiasing, piece.colorTransform, piece.shader);
			place.put();
		}
	}

	// The triangles' places on V-Slice's picture, turned into the same ones of the engine's: each column is a frame here
	function engineUVs(piece:Note):DrawData<Float>
	{
		var color:String = Note.colArray[piece.noteData % Note.colArray.length];
		var body:FlxFrame = frameOf(piece, color + 'hold');
		var end:FlxFrame = frameOf(piece, color + 'holdend');
		if(body == null || end == null) return null;

		if(pieceUVs == null) pieceUVs = new DrawData<Float>();
		if(pieceUVs.length != uvtData.length) pieceUVs.length = uvtData.length;

		var clip:Float = bottomClip;
		var at:Int = 0;
		while(at + 2 < indices.length)
		{
			var middle:Float = 0;
			for (corner in 0...3) middle += uvtData[indices[at + corner] * 2];
			var column:Int = Math.floor(middle / 3 * 8);
			var isEnd:Bool = column % 2 != 0;
			var uv = isEnd ? end.uv : body.uv;
			for (corner in 0...3)
			{
				var index:Int = indices[at + corner] * 2;
				pieceUVs[index] = FlxMath.lerp(uv.left, uv.right, FlxMath.bound(uvtData[index] * 8 - column, 0, 1));
				// (the piece goes on for the whole length: the same line of its picture all along, which can't repeat a part of one)
				pieceUVs[index + 1] = isEnd ? FlxMath.lerp(uv.top, uv.bottom, FlxMath.bound(uvtData[index + 1] / clip, 0, 1)) : (uv.top + uv.bottom) / 2;
			}
			at += 3;
		}
		return pieceUVs;
	}

	static function frameOf(piece:Note, name:String):FlxFrame
	{
		var animation = piece.animation.getByName(name);
		if(animation == null || animation.frames.length < 1 || piece.frames == null) return null;
		return piece.frames.frames[animation.frames[0]];
	}

	public function updateHitbox():Void
	{
		var first:Note = firstPiece();
		if(first == null) return;
		for (piece in pieces())
		{
			piece.scale.x = first.scale.x;
			piece.updateCentered();
		}
	}

	public var width(get, never):Float;
	function get_width():Float
	{
		var piece:Note = firstPiece();
		return (piece != null) ? piece.width : 0;
	}

	public var height(get, never):Float;
	function get_height():Float
	{
		var total:Float = 0;
		for (piece in pieces()) total += piece.height;
		return total;
	}

	public function kill():Void
	{
		for (piece in pieces()) piece.kill();
	}

	public function toString():String
	{
		return 'SustainTrail(${noteData})';
	}
}
