package objects;

import backend.animation.PsychAnimationController;

import shaders.RGBPalette;
import shaders.RGBPalette.RGBShaderReference;

class StrumNote extends FlxSprite
{
	/** Turned in 3D: forward/back, left/right (degrees), and pushed away from the screen (see backend.Perspective3D). */
	public var angleX:Float = 0;
	public var angleY:Float = 0;
	public var z:Float = 0;

	override function draw()
	{
		if(backend.Perspective3D.isTurned(angleX, angleY, z) && backend.Perspective3D.draw(this, angleX, angleY, z)) return;
		super.draw();
	}

	public var rgbShader:RGBShaderReference;
	public var resetAnim:Float = 0;

	// (older versions' scripts: the colors were a hue/saturation/brightness shader over receptors already colored, see Note.colorSwap)
	public var colorSwap(get, never):shaders.ColorSwap;
	var _colorSwap:shaders.ColorSwap;
	function get_colorSwap():shaders.ColorSwap
	{
		if(_colorSwap == null)
		{
			_colorSwap = new shaders.ColorSwap();
			if(!useRGBShader) shader = _colorSwap.shader; //(a receptor with a skin of its own, colored like the old ones)
		}
		return _colorSwap;
	}
	private var noteData:Int = 0;

	/**
	 * The direction of the receptor, 0 to 3 (its `ID` too, like on Psych, but scripts can change that one).
	 */
	public var noteDirection(get, never):Int;
	inline function get_noteDirection():Int return noteData;

	/**
	 * The scale the receptor's look comes with (Psych's, or the one of the note style that gave it its look): what it's scaled by
	 * when nothing changed it.
	 */
	public var lookScale(default, null):Float = 0;

	/**
	 * The picture the receptor's look came with (see `lookScale`). A script that puts a picture of its own on the receptor (a pixel
	 * one with `loadGraphic`, scaled by 6) changes it: what goes with the receptor (the hold covers) is sized by how wide it is then.
	 */
	public var lookGraphic(default, null):flixel.graphics.FlxGraphic = null;
	public var direction:Float = 90;

	@:allow(objects.Note)
	var cachedDirection:Float = Math.NaN;

	@:allow(objects.Note)
	var directionCos:Float = 0;

	@:allow(objects.Note)
	var directionSin:Float = 1;

	@:allow(objects.Note)
	inline function updateDirectionTrig(value:Float):Void
	{
		if(cachedDirection != value)
		{
			cachedDirection = value;

			var radians:Float = value * Math.PI / 180;

			directionCos = Math.cos(radians);
			directionSin = Math.sin(radians);
		}
	}
	public var downScroll:Bool = false;
	/**
	 * "Random Scroll Invert" (Gameplay Changers): which way the notes come, from 1 (from below) to -1 (from above), going through
	 * the values between while the receptors change sides. NaN when the changer is off: then it's `downScroll` that says it.
	 */
	public var scrollBlend:Float = Math.NaN;
	public var sustainReduce:Bool = true;
	/**
	 * Its notes are drawn on its cameras and with its scroll factor (set when a V-Slice script gives its strumline cameras of its own,
	 * where the notes go with the receptors as they're inside it: YOURSELF's opponent side, behind the stage)
	 */
	public var notesFollowView:Bool = false;

	/**
	 * Where the touch layout keeps the receptor (its middle) and how much bigger it makes it than its look (the engine's or a note
	 * style's, `lookScale`): see backend.TouchControls.layoutStrums() and holdLayout(). Null when the touch layout isn't used.
	 */
	public var touchHome:FlxPoint = null;
	public var touchScale:Float = 1;
	private var player:Int;
	
	public var texture(default, set):String = null;
	private function set_texture(value:String):String {
		if(texture != value) {
			texture = value;
			// (a skin colored already, like the ones of 0.6 and older: the RGB shader would color it over its own colors when pressed)
			var wasColored:Bool = coloredSkin;
			coloredSkin = value != null && psychlua.LegacyCompat.isColoredSkin((PlayState.isPixelStage ? 'pixelUI/' : '') + Note.resolveSkin(value), null, PlayState.isPixelStage);
			if(coloredSkin)
			{
				useRGBShader = false;
				if(rgbShader != null) rgbShader.enabled = false;
			}
			else if(wasColored) useRGBShader = !(PlayState.SONG != null && PlayState.SONG.disableNoteRGB);
			reloadNote();
		}
		return value;
	}
	var coloredSkin:Bool = false;

	/**
	 * The room a receptor takes on V-Slice (its note style's, see `funkin.play.notes.notestyle.NoteStyle.getStrumlineSize()`), for the
	 * receptors made while it's set: PlayState sets it for the songs of V-Slice mods, whose scripts place receptors by their corner and
	 * their size, which have to mean what they do there. Psych's are smaller, these get that room with their picture in the middle of it.
	 */
	public static var vsliceHitbox:FlxPoint = null;

	/**
	 * The room of the receptors of the song being played (the last `vsliceHitbox` PlayState made them with), for the ones scripts make.
	 */
	public static var songRoom:FlxPoint = null;
	var vsliceSize:FlxPoint = null;
	var baseRoom:FlxPoint = null; //(the room of the song's own receptors, for when a note style gives it back its look)

	/**
	 * How much bigger than Psych's this receptor's room is on each side (see `vsliceHitbox`): Psych puts things on a receptor from where
	 * its own receptor's corner would be, which is this much inside of `x` and `y` (`psychX`, `psychY`).
	 */
	public var hitboxShift(default, null):FlxPoint = FlxPoint.get();
	/**
	 * Where its strumline put the receptor, NaN until the song placed it (see `PlayState.generateStaticArrows()`). On V-Slice a note
	 * comes from there (the strumline's place and the direction's column), not from the receptor: its scripts move a receptor by
	 * itself (to make room for a lane of their own, to swap the sides) and move the notes after it themselves, by how far it went.
	 * Moving the whole strumline (`Strumline.x`) moves this too. See `notesFromHome`.
	 */
	/**
	 * V-Slice's StrumlineNote: how far below its place it's drawn, and if it keeps updating even with no animation that moves.
	 */
	public var yOffset:Float = 0;
	public var forceActive:Bool = false;

	/**
	 * If a script places the notes of this receptor's strumline itself (V-Slice's `Strumline.customPositionData`): their height is
	 * left to it.
	 */
	public var notesPlacedByScript:Bool = false;

	public var homeX:Float = Math.NaN;
	public var homeY:Float = Math.NaN;

	/**
	 * The receptor's place is where its strumline puts it (the song placed it).
	 */
	public function setHome():Void
	{
		homeX = x;
		homeY = y;
	}

	/**
	 * The strumline moved the receptor that much (its own place moved with it).
	 */
	public function moveHome(dx:Float, dy:Float):Void
	{
		if(Math.isNaN(homeX)) return;
		homeX += dx;
		homeY += dy;
	}

	/**
	 * If the notes of this receptor come from where its strumline put it (`homeX`, `homeY`) and not from the receptor itself: on the
	 * songs of V-Slice mods, like there. Psych's notes follow the receptor.
	 */
	public var notesFromHome(get, never):Bool;
	inline function get_notesFromHome():Bool
		return #if HSCRIPT_ALLOWED backend.VSliceScripts.active && #else false && #end !Math.isNaN(homeX);

	/**
	 * Where the notes of this receptor come from (its `x` and `y`, or its place, see `notesFromHome`).
	 */
	public var noteX(get, never):Float;
	inline function get_noteX():Float return notesFromHome ? homeX : x;
	public var noteY(get, never):Float;
	inline function get_noteY():Float return notesFromHome ? homeY : y;

	public var psychX(get, never):Float;
	inline function get_psychX():Float return x + hitboxShift.x;
	public var psychY(get, never):Float;
	inline function get_psychY():Float return y + hitboxShift.y;

	// Measure the actual scaled picture before placing a touch receptor.
	public function useOwnRoom():Void
	{
		if(hitboxShift.x == 0 && hitboxShift.y == 0) return;
		// (only when a room was given: the size of the picture it has now, which changes on its confirm animation, isn't taken otherwise)
		updateHitbox();
		hitboxShift.set(0, 0);
	}

	// V-Slice scales the artwork without changing the width scripts use to
	// place notes relative to the receptor's left edge. Keep Psych's origin
	// at the edge of the scaled picture, and both centers at touchHome.
	public function useTouchWidth():Void
	{
		if(vsliceSize == null || (width == vsliceSize.x && hitboxShift.y == 0)) return;
		if(width == vsliceSize.x) updateHitbox();
		hitboxShift.set((vsliceSize.x - width) / 2, 0);
		width = vsliceSize.x;
		x = touchHome.x - width / 2;
		centerOffsets();
		centerOrigin();
	}

	public var useRGBShader:Bool = true;
	public function new(x:Float, y:Float, leData:Int, player:Int) {
		if(vsliceHitbox != null)
		{
			vsliceSize = FlxPoint.get(vsliceHitbox.x, vsliceHitbox.y);
			baseRoom = FlxPoint.get(vsliceHitbox.x, vsliceHitbox.y);
		}
		animation = new PsychAnimationController(this);

		rgbShader = new RGBShaderReference(this, Note.initializeGlobalRGBShader(leData));
		rgbShader.enabled = false;
		if(PlayState.SONG != null && PlayState.SONG.disableNoteRGB) useRGBShader = false;
		
		var arr:Array<FlxColor> = backend.ExtraKeys.rgbOf(leData, PlayState.isPixelStage);

		if(arr != null)
		{
			@:bypassAccessor
			{
				rgbShader.r = arr[0];
				rgbShader.g = arr[1];
				rgbShader.b = arr[2];
			}
		}

		noteData = leData;
		this.player = player;
		this.noteData = leData;
		super(x, y);
		// (after flixel gave it its own: scripts put the receptors in place by it, "x + ID * 130")
		this.ID = noteData;

		var skin:String = null;
		if(PlayState.SONG != null && PlayState.SONG.arrowSkin != null && PlayState.SONG.arrowSkin.length > 1) skin = PlayState.SONG.arrowSkin;
		else
		{
			// (a mod for 0.6 or older with its skin where those had it: images/NOTE_assets.png)
			var oldSkin:String = psychlua.LegacyCompat.oldNoteSkin(PlayState.isPixelStage);
			skin = (oldSkin != null) ? oldSkin : Note.defaultNoteSkin;
		}

		var customSkin:String = skin + Note.getNoteSkinPostfix();
		if(Paths.fileExists('images/$customSkin.png', IMAGE)) skin = customSkin;

		texture = skin; //Load texture and anims
		scrollFactor.set();
		playAnim('static');
	}

	public function reloadNote()
	{
		var middleX:Null<Float> = (vsliceSize != null && psychSize != null) ? x + width / 2 : null;
		var middleY:Null<Float> = (vsliceSize != null && psychSize != null) ? y + height / 2 : null;

		var lastAnim:String = null;
		if(animation.curAnim != null) lastAnim = animation.curAnim.name;

		var skin = Note.resolveSkin(texture);
		// (the middle column has its own picture with the engine's skin, see backend.ExtraKeys.middlePixelSkin())
		var middlePixel:String = PlayState.isPixelStage ? backend.ExtraKeys.middlePixelSkin(noteData, skin) : null;
		if(middlePixel != null)
		{
			var graphic = Paths.image(middlePixel);
			loadGraphic(graphic, true, graphic.width, Math.floor(graphic.height / 5));

			antialiasing = false;
			setGraphicSize(Std.int(width * PlayState.daPixelZoom * backend.ExtraKeys.scale()));

			for (color in ['green', 'red', 'blue', 'purple']) animation.add(color, [1]);
			animation.add('static', [0]);
			animation.add('pressed', [1, 2], 12, false);
			animation.add('confirm', [3, 4], 24, false);
		}
		else if(PlayState.isPixelStage)
		{
			loadGraphic(Paths.image('pixelUI/' + skin));
			width = width / 4;
			height = height / 5;
			loadGraphic(Paths.image('pixelUI/' + skin), true, Math.floor(width), Math.floor(height));

			antialiasing = false;
			setGraphicSize(Std.int(width * PlayState.daPixelZoom * backend.ExtraKeys.scale()));

			animation.add('green', [6]);
			animation.add('red', [7]);
			animation.add('blue', [5]);
			animation.add('purple', [4]);
			switch (backend.ExtraKeys.animShape(noteData))
			{
				case 0:
					animation.add('static', [0]);
					animation.add('pressed', [4, 8], 12, false);
					animation.add('confirm', [12, 16], 24, false);
				case 1:
					animation.add('static', [1]);
					animation.add('pressed', [5, 9], 12, false);
					animation.add('confirm', [13, 17], 24, false);
				case 2:
					animation.add('static', [2]);
					animation.add('pressed', [6, 10], 12, false);
					animation.add('confirm', [14, 18], 12, false);
				case 3:
					animation.add('static', [3]);
					animation.add('pressed', [7, 11], 12, false);
					animation.add('confirm', [15, 19], 24, false);
			}
		}
		else
		{
			// (the middle column has its own picture with the engine's skin, see backend.ExtraKeys.middleSkin())
			var middle:String = backend.ExtraKeys.middleSkin(noteData, skin);
			frames = Paths.getSparrowAtlas((middle != null) ? middle : skin);
			animation.addByPrefix('green', 'arrowUP');
			animation.addByPrefix('blue', 'arrowDOWN');
			animation.addByPrefix('purple', 'arrowLEFT');
			animation.addByPrefix('red', 'arrowRIGHT');

			antialiasing = ClientPrefs.data.antialiasing;
			setGraphicSize(Std.int(width * 0.7 * backend.ExtraKeys.scale()));

			if(middle != null)
			{
				animation.addByPrefix('static', 'arrowMIDDLE');
				animation.addByPrefix('pressed', 'middle press', 24, false);
				animation.addByPrefix('confirm', 'middle confirm', 24, false);
			}
			else switch (backend.ExtraKeys.animShape(noteData))
			{
				case 0:
					animation.addByPrefix('static', 'arrowLEFT');
					animation.addByPrefix('pressed', 'left press', 24, false);
					animation.addByPrefix('confirm', 'left confirm', 24, false);
				case 1:
					animation.addByPrefix('static', 'arrowDOWN');
					animation.addByPrefix('pressed', 'down press', 24, false);
					animation.addByPrefix('confirm', 'down confirm', 24, false);
				case 2:
					animation.addByPrefix('static', 'arrowUP');
					animation.addByPrefix('pressed', 'up press', 24, false);
					animation.addByPrefix('confirm', 'up confirm', 24, false);
				case 3:
					animation.addByPrefix('static', 'arrowRIGHT');
					animation.addByPrefix('pressed', 'right press', 24, false);
					animation.addByPrefix('confirm', 'right confirm', 24, false);
			}

			// (a skin made for "Psych Engine Extra Keys": each column's arrows have a letter, see backend.ExtraKeys.letterOf())
			var letter:String = (middle == null && animation.getByName('pressed') == null) ? backend.ExtraKeys.letterOf(noteData) : null;
			if(letter != null && hasPrefix(letter + ' press'))
			{
				var receptor:String = backend.ExtraKeys.letterReceptorOf(noteData);
				if(hasPrefix(receptor)) animation.addByPrefix('static', receptor);
				animation.addByPrefix('pressed', letter + ' press', 24, false);
				animation.addByPrefix('confirm', letter + ' confirm', 24, false);
			}
		}
		updateHitbox();
		lookScale = scale.x;
		lookGraphic = graphic;
		applyVSliceSize(middleX, middleY);

		if(lastAnim != null)
		{
			playAnim(lastAnim, true);
		}
	}

	function hasPrefix(prefix:String):Bool
	{
		if(frames == null) return false; //(a script left it with no picture, before putting its own)
		var found:Array<flixel.graphics.frames.FlxFrame> = [];
		@:privateAccess animation.findByPrefix(found, prefix);
		return found.length > 0;
	}

	// The size Psych's own receptor has here, which what Psych puts on receptors is made for (see `hitboxShift`)
	var psychSize:FlxPoint = null;

	// The room of a V-Slice receptor instead of the picture's own, with the receptor's middle staying where it was: given, or the middle
	// of Psych's receptor the first time (made at the corner Psych gives it)
	function applyVSliceSize(middleX:Null<Float>, middleY:Null<Float>):Void
	{
		if(vsliceSize == null)
		{
			hitboxShift.set(0, 0);
			return;
		}

		var ownWidth:Float = width;
		var ownHeight:Float = height;
		if(psychSize == null) psychSize = FlxPoint.get(ownWidth, ownHeight);

		width = vsliceSize.x;
		height = vsliceSize.y;
		centerOffsets();
		centerOrigin();
		hitboxShift.set((width - psychSize.x) / 2, (height - psychSize.y) / 2);

		if(middleX == null) middleX = x + ownWidth / 2;
		if(middleY == null) middleY = y + ownHeight / 2;
		x = middleX - width / 2;
		y = middleY - height / 2;
	}

	/**
	 * Gives the receptor the look of a V-Slice note style (see `funkin.play.notes.notestyle.NoteStyle.applyToStrum()`): its pictures,
	 * the animations `addAnimations` gives it ("static", "pressed", "confirm"), its size and its room, with its middle where it was.
	 */
	public function takeLook(frames:flixel.graphics.frames.FlxAtlasFrames, addAnimations:FlxSprite->Void, scale:Float, pixel:Bool, ?room:FlxPoint):Void
	{
		var middleX:Float = x + width / 2;
		var middleY:Float = y + height / 2;
		if(psychSize == null) psychSize = FlxPoint.get(width - hitboxShift.x * 2, height - hitboxShift.y * 2);

		var lastAnim:String = (animation.curAnim != null) ? animation.curAnim.name : 'static';
		this.frames = frames;
		addAnimations(this);
		this.scale.set(scale, scale);
		updateHitbox();
		lookScale = scale;
		lookGraphic = graphic;
		antialiasing = !pixel && ClientPrefs.data.antialiasing;
		useRGBShader = false;
		rgbShader.enabled = false;

		if(room != null)
		{
			if(vsliceSize == null) vsliceSize = FlxPoint.get();
			vsliceSize.copyFrom(room);
		}
		applyVSliceSize(middleX, middleY);
		if(vsliceSize == null)
		{
			x = middleX - width / 2;
			y = middleY - height / 2;
		}
		playAnim(animation.exists(lastAnim) ? lastAnim : 'static', true);
		hasStyleLook = true;
	}

	/**
	 * If a V-Slice note style gave the receptor its look (`takeLook()`).
	 */
	public var hasStyleLook(default, null):Bool = false;

	/**
	 * Where V-Slice has the middle of the receptor with the look of a note style, from the corner of its lane (see `Note.styleCenter`):
	 * 28.6 pixels before the lane, plus the style's "offsets", plus half of the first picture of its spritesheet. Null with the engine's look.
	 */
	public var styleAnchor:FlxPoint = null;

	// (the engine's look, for a note with a style's look on one: V-Slice's own style's, which it looks like)
	public static inline final ENGINE_ANCHOR_X:Float = -28.6 + 235 * 0.7 / 2;
	public static inline final ENGINE_ANCHOR_Y:Float = 230 * 0.7 / 2;

	/**
	 * Gives the receptor back the engine's own look after a note style gave it another, with its middle where it is.
	 */
	public function restoreEngineLook():Void
	{
		if(!hasStyleLook) return;
		hasStyleLook = false;
		styleAnchor = null;

		if(baseRoom != null)
		{
			if(vsliceSize == null) vsliceSize = FlxPoint.get();
			vsliceSize.copyFrom(baseRoom);
		}
		useRGBShader = !(PlayState.SONG != null && PlayState.SONG.disableNoteRGB) && !coloredSkin;
		antialiasing = ClientPrefs.data.antialiasing && !PlayState.isPixelStage;
		reloadNote();
		playAnim((animation.curAnim != null) ? animation.curAnim.name : 'static', true);
	}

	public static inline final COLUMN_OFFSET:Float = 50;

	public function playerPosition()
	{
		x += Note.swagWidth * noteData;
		x += COLUMN_OFFSET + backend.ExtraKeys.sideShift(); //(more or fewer than 4 arrows: centered where 4 would be)
		x += ((FlxG.width / 2) * player);
	}

	override function update(elapsed:Float) {
		if(resetAnim > 0) {
			resetAnim -= elapsed;
			if(resetAnim <= 0) {
				playAnim('static');
				resetAnim = 0;
			}
		}
		super.update(elapsed);
	}

	public function playAnim(anim:String, ?force:Bool = false) {
		// a receptor whose pictures were changed has no animation until one it has is played: one asked for that it doesn't have
		// (a note style without "pressed"...) would leave it like that, with nothing to show or to be checked by the input
		if(anim == null || !animation.exists(anim))
		{
			if(animation.curAnim != null || !animation.exists('static')) return;
			anim = 'static';
		}
		animation.play(anim, force);
		if(animation.curAnim != null)
		{
			centerOffsets();
			centerOrigin();
		}
		if(useRGBShader) rgbShader.enabled = (animation.curAnim != null && animation.curAnim.name != 'static');
	}

	// V-Slice's names for what a receptor does (its StrumlineNote's), which its scripts call: YOURSELF's long notes light up the
	// receptors with `playConfirm()` on every step. Its "press" and "confirm-hold" are "pressed" and "confirm" here
	public function playAnimation(name:String = 'static', force:Bool = false, reversed:Bool = false, startFrame:Int = 0):Void
	{
		playAnim(switch(name) { case 'press': 'pressed'; case 'confirm-hold': 'confirm'; default: name; }, force);
	}

	public function playStatic():Void playAnim('static', true);

	public function playPress():Void playAnim('pressed', true);

	public function playConfirm():Void
	{
		playAnim('confirm', true);
		// (the opponent's go back by themselves, like after the opponent's hits)
		if(player != 1 || states.PlayState.instance == null || states.PlayState.instance.cpuControlled) resetAnim = Conductor.stepCrochet * 1.25 / 1000;
	}

	/**
	 * V-Slice's: how long the receptor has been lit up by itself, -1 when it isn't going back by itself. Scripts keep one lit up for the
	 * whole of a long note with -1 (it went off and on again).
	 */
	public var confirmHoldTimer(get, set):Float;
	static inline final CONFIRM_HOLD_TIME:Float = 0.15;
	function get_confirmHoldTimer():Float return (resetAnim > 0) ? Math.max(0, CONFIRM_HOLD_TIME - resetAnim) : -1;
	function set_confirmHoldTimer(value:Float):Float
	{
		resetAnim = (value < 0) ? 0 : Math.max(0.001, CONFIRM_HOLD_TIME - value);
		return value;
	}

	public function isConfirm():Bool return animation.curAnim != null && animation.curAnim.name.startsWith('confirm');

	public function holdConfirm():Void
	{
		if(!isConfirm()) playAnim('confirm', false);
	}
}
