package objects;

import backend.animation.PsychAnimationController;
import backend.NoteTypesConfig;

import shaders.RGBPalette;
import shaders.RGBPalette.RGBShaderReference;

import objects.StrumNote;

import flixel.math.FlxRect;

using StringTools;

typedef EventNote = {
	strumTime:Float,
	event:String,
	value1:String,
	value2:String
}

typedef NoteSplashData = {
	disabled:Bool,
	texture:String,
	useGlobalShader:Bool, //breaks r/g/b but makes it copy default colors for your custom note
	useRGBShader:Bool,
	antialiasing:Bool,
	r:FlxColor,
	g:FlxColor,
	b:FlxColor,
	a:Float
}

/**
 * The note object used as a data structure to spawn and manage notes during gameplay.
 * 
 * If you want to make a custom note type, you should search for: "function set_noteType"
**/
class Note extends FlxSprite
{
	/** Turned in 3D: forward/back, left/right (degrees), and pushed away from the screen (see backend.Perspective3D). Copied from the receptor with `copyAngle`. */
	public var angleX:Float = 0;
	public var angleY:Float = 0;
	public var z:Float = 0;

	override function draw()
	{
		// V-Slice's mini mode hides the parent group. A script can still set an
		// individual note's visible/alpha without making it appear on the HUD.
		if(touchMiniMode) return;
		// (a V-Slice script draws the whole long note with a shape of its own: see SustainTrail.customVertexData)
		if(holdMesh != null && holdMesh.customVertexData)
		{
			holdMesh.drawFrom(this);
			return;
		}
		if(backend.Perspective3D.isTurned(angleX, angleY, z) && backend.Perspective3D.draw(this, angleX, angleY, z)) return;
		super.draw();
	}

	//This is needed for the hardcoded note types to appear on the Chart Editor,
	//It's also used for backwards compatibility with 0.1 - 0.3.2 charts.
	public static final defaultNoteTypes:Array<String> = [
		'', //Always leave this one empty pls
		'Alt Animation',
		'Hey!',
		'Hurt Note',
		'GF Sing',
		'No Animation'
	];

	public var extraData:Map<String, Dynamic> = new Map<String, Dynamic>();

	public var strumTime:Float = 0;
	public var noteData:Int = 0;

	public var mustPress:Bool = false;

	/**
	 * "Play as Opponent" is on: the opponent's notes are the ones that have to be hit. Set by PlayState for the song it's playing.
	 */
	public static var opponentPlay:Bool = false;

	/**
	 * If the one playing has to hit this note. `mustPress` is the side of the song the note is on (true for the player's),
	 * which is the same thing unless the opponent is the one being played.
	 */
	public var playable(get, never):Bool;
	inline function get_playable():Bool return mustPress != opponentPlay && !cpuStrumNote;
	/** On the receptors of an extra character the computer plays (`objects.ExtraCharacter.cpuStrum`): hit like the opponent's notes. */
	public var cpuStrumNote(get, never):Bool;
	inline function get_cpuStrumNote():Bool return strumOwner != null && strumOwner.cpuStrum && strumOwner.strums != null;
	public var canBeHit:Bool = false;
	public var tooLate:Bool = false;

	public var wasGoodHit:Bool = false;
	public var missed:Bool = false;

	public var ignoreNote:Bool = false;
	public var hitByOpponent:Bool = false;
	public var noteWasHit:Bool = false;
	public var prevNote:Note;
	public var nextNote:Note;

	public var spawned:Bool = false;

	public var tail:Array<Note> = []; // for sustains
	/** On the pieces of a long note V-Slice scripts gave their own shape to (curved, for example). */
	public var holdMesh:funkin.play.notes.SustainTrail = null;
	public var parent:Note;
	
	public var blockHit:Bool = false; // only works for player

	public var sustainLength:Float = 0;
	public var isSustainNote:Bool = false;
	public var noteType(default, set):String = null;

	public var eventName:String = '';
	public var eventLength:Int = 0;
	public var eventVal1:String = '';
	public var eventVal2:String = '';

	public var rgbShader:RGBShaderReference;
	public static var globalRgbShaders:Array<RGBPalette> = [];
	public var inEditor:Bool = false;

	public var animSuffix:String = '';
	public var gfNote:Bool = false;
	/**
	 * Vortex Engine: who sings this note, when the song has extra characters (see objects.ExtraCharacter). Null is the main
	 * character of its side and the extra ones that sing everything; "main", "all", or the tags of extra characters ("pico2").
	 */
	public var singers:String = null;
	public var earlyHitMult:Float = 1;
	public var lateHitMult:Float = 1;
	public var lowPriority:Bool = false;

	public static var SUSTAIN_SIZE:Int = 44;
	public static var swagWidth:Float = 160 * 0.7;
	public static var colArray:Array<String> = ['purple', 'blue', 'green', 'red'];
	public static var defaultNoteSkin(default, never):String = 'noteSkins/NOTE_assets';

	public var noteSplashData:NoteSplashData = {
		disabled: false,
		texture: null,
		antialiasing: !PlayState.isPixelStage,
		useGlobalShader: false,
		useRGBShader: (PlayState.SONG != null) ? !(PlayState.SONG.disableNoteRGB == true) : true,
		r: -1,
		g: -1,
		b: -1,
		a: ClientPrefs.data.splashAlpha
	};

	public var offsetX:Float = 0;
	public var offsetY:Float = 0;
	public var offsetAngle:Float = 0;
	public var multAlpha:Float = 1;
	public var multSpeed(default, set):Float = 1;

	public var copyX:Bool = true;
	// where `followStrumNote()` put the note the last time (to know if something else moved it since)
	public var followedX:Float = Math.NaN;
	public var copyY:Bool = true;
	public var copyAngle:Bool = true;
	/**
	 * A note nobody sees, of a character that sings in the background (the "hidden" singer, a Codename Engine strumline that isn't
	 * visible): it's drawn see-through, and its receptor doesn't light up when it's sung.
	 */
	public var hiddenNote(default, set):Bool = false;
	/** The extra character whose own receptors the note comes down (see `objects.ExtraCharacter.ownStrum`), null: its side's. */
	public var strumOwner:ExtraCharacter = null;
	function set_hiddenNote(value:Bool):Bool
	{
		if(value) multAlpha = 0;
		return hiddenNote = value;
	}

	/** It's turned in 3D like its receptor (angleX, angleY, z), long notes too. */
	public var copy3D:Bool = true;
	public var copyAlpha:Bool = true;

	public var hitHealth:Float = 0.02;
	public var missHealth:Float = 0.1;
	public var rating:String = 'unknown';
	public var ratingMod:Float = 0; //9 = unknown, 0.25 = shit, 0.5 = bad, 0.75 = good, 1 = sick
	public var ratingDisabled:Bool = false;
	var coloredSkin:Bool = false; //(see reloadNote())

	// What older versions' scripts set on notes by its old name (0.6): the splash's skin and if it's shown are in `noteSplashData`
	// now, and the colors were a hue/saturation/brightness shader (`colorSwap`) over notes already colored
	public var noteSplashTexture(get, set):String;
	function get_noteSplashTexture():String return noteSplashData.texture;
	function set_noteSplashTexture(value:String):String return noteSplashData.texture = value;
	public var noteSplashDisabled(get, set):Bool;
	function get_noteSplashDisabled():Bool return noteSplashData.disabled;
	function set_noteSplashDisabled(value:Bool):Bool return noteSplashData.disabled = value;
	public var noteSplashHue:Float = 0;
	public var noteSplashSat:Float = 0;
	public var noteSplashBrt:Float = 0;
	public var colorSwap(get, never):shaders.ColorSwap;
	var _colorSwap:shaders.ColorSwap;
	function get_colorSwap():shaders.ColorSwap
	{
		if(_colorSwap == null)
		{
			_colorSwap = new shaders.ColorSwap();
			// (only on a note that isn't colored by the RGB shader: one with a skin of its own, colored like the old ones)
			if(rgbShader == null || !rgbShader.enabled) shader = _colorSwap.shader;
		}
		return _colorSwap;
	}

	public var texture(default, set):String = null;

	public var noAnimation:Bool = false;
	public var noMissAnimation:Bool = false;
	public var hitCausesMiss:Bool = false;
	public var distance:Float = 2000; //plan on doing scroll directions soon -bb

	public var hitsoundDisabled:Bool = false;
	public var hitsoundChartEditor:Bool = true;
	/**
	 * Forces the hitsound to be played even if the user's hitsound volume is set to 0
	**/
	public var hitsoundForce:Bool = false;
	public var hitsoundVolume(get, default):Float = 1.0;
	function get_hitsoundVolume():Float {
		if(ClientPrefs.data.hitsoundVolume > 0)
			return ClientPrefs.data.hitsoundVolume;
		return hitsoundForce ? hitsoundVolume : 0.0;
	}
	public var hitsound:String = 'hitsound';

	private function set_multSpeed(value:Float):Float {
		resizeByRatio(value / multSpeed);
		multSpeed = value;
		//trace('fuck cock');
		return value;
	}

	public function resizeByRatio(ratio:Float) //haha funny twitter shit
	{
		if(isSustainNote && animation.curAnim != null && !animation.curAnim.name.endsWith('end'))
		{
			scale.y *= ratio;
			updateHitbox();
		}
	}

	private function set_texture(value:String):String {
		if(texture != value) reloadNote(value);

		texture = value;
		return value;
	}

	public function defaultRGB()
	{
		var arr:Array<FlxColor> = (noteData > -1) ? backend.ExtraKeys.rgbOf(noteData, PlayState.isPixelStage) : null; //(by column, see backend.ExtraKeys)

		if (arr != null && noteData > -1)
		{
			rgbShader.r = arr[0];
			rgbShader.g = arr[1];
			rgbShader.b = arr[2];
		}
		else
		{
			rgbShader.r = 0xFFFF0000;
			rgbShader.g = 0xFF00FF00;
			rgbShader.b = 0xFF0000FF;
		}
	}

	private function set_noteType(value:String):String {
		noteSplashData.texture = PlayState.SONG != null ? PlayState.SONG.splashSkin : 'noteSplashes/noteSplashes';
		defaultRGB();

		if(noteData > -1 && noteType != value) {
			switch(value) {
				case 'Hurt Note':
					ignoreNote = mustPress || opponentPlay; //(nobody is made to hit one of these: not the one playing, not the player's side when it plays by itself)
					//reloadNote('HURTNOTE_assets');
					//this used to change the note texture to HURTNOTE_assets.png,
					//but i've changed it to something more optimized with the implementation of RGBPalette:

					// note colors
					rgbShader.r = 0xFF101010;
					rgbShader.g = 0xFFFF0000;
					rgbShader.b = 0xFF990022;

					// splash data and colors
					noteSplashData.r = 0xFFFF0000;
					noteSplashData.g = 0xFF101010;
					noteSplashData.texture = 'noteSplashes/noteSplashes-electric';

					// gameplay data
					lowPriority = true;
					missHealth = isSustainNote ? 0.25 : 0.1;
					hitCausesMiss = true;
					hitsound = 'cancelMenu';
					hitsoundChartEditor = false;
				case 'Alt Animation':
					animSuffix = '-alt';
				case 'No Animation':
					noAnimation = true;
					noMissAnimation = true;
				case 'GF Sing':
					gfNote = true;
			}
			if (value != null && value.length > 1) NoteTypesConfig.applyNoteTypeData(this, value);
			if (hitsound != 'hitsound' && hitsoundVolume > 0) Paths.sound(hitsound); //precache new sound for being idiot-proof
			noteType = value;
		}
		return value;
	}

	public function new(strumTime:Float, noteData:Int, ?prevNote:Note, ?sustainNote:Bool = false, ?inEditor:Bool = false, ?createdFrom:Dynamic = null)
	{
		super();

		animation = new PsychAnimationController(this);

		antialiasing = ClientPrefs.data.antialiasing;
		if(createdFrom == null) createdFrom = PlayState.instance;

		if (prevNote == null)
			prevNote = this;

		this.prevNote = prevNote;
		isSustainNote = sustainNote;
		this.inEditor = inEditor;
		this.moves = false;

		x += (ClientPrefs.data.middleScroll ? PlayState.STRUM_X_MIDDLESCROLL : PlayState.STRUM_X) + 50;
		// MAKE SURE ITS DEFINITELY OFF SCREEN?
		y -= 2000;
		this.strumTime = strumTime;
		if(!inEditor) this.strumTime += ClientPrefs.data.noteOffset;

		this.noteData = noteData;

		if(noteData > -1)
		{
			rgbShader = new RGBShaderReference(this, initializeGlobalRGBShader(noteData));
			if(PlayState.SONG != null && PlayState.SONG.disableNoteRGB) rgbShader.enabled = false;
			texture = '';

			x += swagWidth * (noteData);
			if(!isSustainNote && noteData < backend.ExtraKeys.keyCount) { //Doing this 'if' check to fix the warnings on Senpai songs
				var animToPlay:String = '';
				animToPlay = colArray[shape];
				animation.play(animToPlay + 'Scroll');
			}
		}

		// trace(prevNote);

		if(prevNote != null)
			prevNote.nextNote = this;

		if (isSustainNote && prevNote != null)
		{
			alpha = 0.6;
			multAlpha = 0.6;
			hitsoundDisabled = true;
			if(ClientPrefs.data.downScroll) flipY = true;

			offsetX += width / 2;
			copyAngle = false;

			animation.play(colArray[shape] + 'holdend');

			updateHitbox();

			offsetX -= width / 2;

			if (PlayState.isPixelStage)
				offsetX += 30;

			if (prevNote.isSustainNote)
			{
				prevNote.animation.play(colArray[prevNote.shape] + 'hold');

				prevNote.scale.y *= Conductor.stepCrochet / 100 * 1.05;
				if(createdFrom != null && createdFrom.songSpeed != null) prevNote.scale.y *= createdFrom.songSpeed;

				if(PlayState.isPixelStage) {
					prevNote.scale.y *= 1.19;
					prevNote.scale.y *= (6 / height); //Auto adjust note size
				}
				prevNote.updateHitbox();
				// prevNote.setGraphicSize();
			}

			if(PlayState.isPixelStage)
			{
				scale.y *= PlayState.daPixelZoom;
				updateHitbox();
			}
			earlyHitMult = 0;
		}
		else if(!isSustainNote)
		{
			centerOffsets();
			centerOrigin();
		}
		x += offsetX;
	}

	public static function initializeGlobalRGBShader(noteData:Int)
	{
		if(globalRgbShaders[noteData] == null)
		{
			var newRGB:RGBPalette = new RGBPalette();
			// (by column: with more or fewer than 4 arrows, each one has the color of its place, see backend.ExtraKeys)
			var arr:Array<FlxColor> = (noteData > -1) ? backend.ExtraKeys.rgbOf(noteData, PlayState.isPixelStage) : null;
			
			if (arr != null && noteData > -1)
			{
				newRGB.r = arr[0];
				newRGB.g = arr[1];
				newRGB.b = arr[2];
			}
			else
			{
				newRGB.r = 0xFFFF0000;
				newRGB.g = 0xFF00FF00;
				newRGB.b = 0xFF0000FF;
			}
			
			globalRgbShaders[noteData] = newRGB;
		}
		return globalRgbShaders[noteData];
	}

	var _lastNoteOffX:Float = 0;
	// If a note skin's image exists, for each one asked about on this screen: every note made checked the disk (thousands per song)
	static var skinChecks:Map<String, Bool> = [];
	static var skinChecksState:flixel.FlxState = null;

	static function skinExists(name:String):Bool
	{
		if(skinChecksState != FlxG.state)
		{
			skinChecks.clear();
			skinChecksState = FlxG.state;
		}
		var key:String = Mods.currentModDirectory + '|' + name;
		var known:Null<Bool> = skinChecks.get(key);
		if(known == null)
		{
			known = Paths.fileExists('images/' + name + '.png', IMAGE);
			skinChecks.set(key, known);
		}
		return known;
	}
	public var originalHeight:Float = 6;
	// Older scripts restore the stock sheet by this name. Keep a mod's own sheet when it supplies one.
	public static function resolveSkin(skin:String):String
	{
		return skin == 'NOTE_assets' && !skinExists((PlayState.isPixelStage ? 'pixelUI/' : '') + skin) ? defaultNoteSkin : skin;
	}
	public var correctionOffset:Float = 0; //dont mess with this
	public function reloadNote(texture:String = '', postfix:String = '') {
		if(texture == null) texture = '';
		if(postfix == null) postfix = '';

		var skin:String = texture + postfix;
		if(texture.length < 1)
		{
			skin = PlayState.SONG != null ? PlayState.SONG.arrowSkin : null;
			if(skin == null || skin.length < 1)
			{
				// (a mod for 0.6 or older with its skin where those had it: images/NOTE_assets.png)
				var oldSkin:String = psychlua.LegacyCompat.oldNoteSkin(PlayState.isPixelStage);
				skin = (oldSkin != null ? oldSkin : defaultNoteSkin) + postfix;
			}
		}
		var requestedSkin = skin;
		skin = resolveSkin(requestedSkin);
		if(texture.length > 0)
			rgbShader.enabled = skin != requestedSkin && !(PlayState.SONG != null && PlayState.SONG.disableNoteRGB);

		var animName:String = null;
		if(animation.curAnim != null) {
			animName = animation.curAnim.name;
		}

		var skinPixel:String = skin;
		var lastScaleY:Float = scale.y;
		var skinPostfix:String = getNoteSkinPostfix();
		var customSkin:String = skin + skinPostfix;
		var path:String = PlayState.isPixelStage ? 'pixelUI/' : '';
		if(skinExists(path + customSkin))
			skin = customSkin;
		else skinPostfix = '';

		// (a skin colored already, like the ones of 0.6 and older: the RGB shader would color it over its own colors)
		coloredSkin = texture.length < 1 && psychlua.LegacyCompat.isColoredSkin(path + skin, null, PlayState.isPixelStage);
		if(coloredSkin) rgbShader.enabled = false;

		if(PlayState.isPixelStage) {
			if(isSustainNote) {
				// (a pixel skin with no picture for its tails: the skin's own without the look picked on the options, or the engine's.
				// The song stopped with an error)
				var tails:String = skinPixel + 'ENDS' + skinPostfix;
				if(!skinExists('pixelUI/' + tails)) tails = skinPixel + 'ENDS';
				if(!skinExists('pixelUI/' + tails)) tails = defaultNoteSkin + 'ENDS';
				var graphic = Paths.image('pixelUI/' + tails);
				loadGraphic(graphic, true, Math.floor(graphic.width / 4), Math.floor(graphic.height / 2));
				originalHeight = graphic.height / 2;
			} else {
				// (the middle column has its own picture with the engine's skin, see backend.ExtraKeys.middlePixelSkin())
				var middle:String = (texture.length < 1 && !coloredSkin) ? backend.ExtraKeys.middlePixelSkin(noteData, skinPixel + skinPostfix) : null;
				middleLook = (middle != null);
				var graphic = Paths.image(middleLook ? middle : 'pixelUI/' + skinPixel + skinPostfix);
				loadGraphic(graphic, true, Math.floor(graphic.width / (middleLook ? 1 : 4)), Math.floor(graphic.height / 5));
			}
			setGraphicSize(Std.int(width * PlayState.daPixelZoom * backend.ExtraKeys.scale()));
			loadPixelNoteAnims();
			antialiasing = false;

			if(isSustainNote) {
				offsetX += _lastNoteOffX;
				_lastNoteOffX = (width - 7) * (PlayState.daPixelZoom / 2);
				offsetX -= _lastNoteOffX;
			}
		} else {
			// (the middle column has its own picture with the engine's skin, see backend.ExtraKeys.middleSkin())
			var middle:String = (texture.length < 1) ? backend.ExtraKeys.middleSkin(noteData, skin) : null;
			middleLook = (middle != null);
			frames = Paths.getSparrowAtlas(middleLook ? middle : skin);
			loadNoteAnims();
			if(!isSustainNote)
			{
				centerOffsets();
				centerOrigin();
			}
		}

		if(isSustainNote) {
			scale.y = lastScaleY;
		}
		updateHitbox();

		if(animName != null)
			animation.play(animName, true);
	}

	/**
	 * If a V-Slice note style gave the note its look.
	 */
	public var hasStyleLook:Bool = false;

	/**
	 * Where V-Slice puts the middle of the note with the look of a note style, from the corner of its receptor's lane (in the style's
	 * size): its strumline places notes and receptors by its own rules (the note in the middle of a lane of 104 pixels, the receptor
	 * 28.6 pixels before the lane with the style's "offsets", both by the size of the first picture of their spritesheet), and each
	 * style's pictures are made to look right that way. The note goes that far from its receptor's middle here too (see
	 * `followStrumNote()` and `StrumNote.styleAnchor`). Long notes only have `x` (their middle). Null with the engine's own look.
	 */
	public var styleCenter:FlxPoint = null;

	// The `offsetX` the engine's look had, given back by `restoreEngineLook()` (a style's look is placed by `styleCenter`)
	public var engineOffsetX:Float = 0;
	public var engineOffsetY:Float = 0;

	/**
	 * How much bigger the touch layout made the note (see `backend.TouchControls.fitNote()`): a note style's look given after keeps it.
	 */
	public var touchScale:Float = 1;
	public var touchMiniMode:Bool = false;

	// How much bigger its strumline made it (V-Slice's `strumlineScale`, see `setLineSize()`), and what it was before that
	var lineSizeX:Float = 1;
	var lineSizeY:Float = 1;
	var beforeLine:{scaleX:Float, scaleY:Float, offsetX:Float, offsetY:Float} = null;

	/**
	 * Makes the note that many times the size of its look, with its middle staying where it is on its receptor.
	 */
	public function setLineSize(sizeX:Float, sizeY:Float):Void
	{
		if(sizeX == lineSizeX && sizeY == lineSizeY) return;
		if(beforeLine == null) beforeLine = {scaleX: scale.x, scaleY: scale.y, offsetX: offsetX, offsetY: offsetY};
		else
		{
			scale.set(beforeLine.scaleX, beforeLine.scaleY);
			updateHitbox();
			offsetX = beforeLine.offsetX;
			offsetY = beforeLine.offsetY;
		}
		lineSizeX = sizeX;
		lineSizeY = sizeY;
		if(sizeX == 1 && sizeY == 1)
		{
			beforeLine = null;
			return;
		}
		scale.set(beforeLine.scaleX * sizeX, beforeLine.scaleY * sizeY);
		updateCentered();
	}

	/**
	 * `updateHitbox()` after the note was resized, with its middle staying where it was. (A note style's look is placed by its middle
	 * already, see `styleCenter`; the engine's by its corner.)
	 */
	public function updateCentered():Void
	{
		var oldWidth:Float = width;
		var oldHeight:Float = height;
		updateHitbox();
		if(styleCenter != null) return;
		offsetX += (oldWidth - width) / 2;
		if(!isSustainNote) offsetY += (oldHeight - height) / 2;
	}

	/**
	 * Does something that gives the note another look, which is made the size its strumline has it at again after.
	 */
	public function keepLineSize(change:Void->Void):Void
	{
		var sizeX:Float = lineSizeX;
		var sizeY:Float = lineSizeY;
		setLineSize(1, 1);
		change();
		setLineSize(sizeX, sizeY);
	}

	/**
	 * Gives the note back the engine's own look after a V-Slice note style gave it another (see `funkin.play.notes.notestyle.NoteStyle.applyToNote()`),
	 * staying where it is on its receptor and as long as it is.
	 */
	public function restoreEngineLook():Void
	{
		if(!hasStyleLook) return;
		hasStyleLook = false;
		var sizeX:Float = lineSizeX;
		var sizeY:Float = lineSizeY;
		setLineSize(1, 1);

		var oldWidth:Float = width;
		var oldHeight:Float = height;
		var isEnd:Bool = animation.curAnim == null || StringTools.endsWith(animation.curAnim.name, 'holdend');

		reloadNote(texture);
		if(texture == null || texture.length < 1) rgbShader.enabled = !(PlayState.SONG != null && PlayState.SONG.disableNoteRGB) && !coloredSkin;
		// (the touch layout's size, see `touchScale`: only the width of the long notes, like `TouchControls.fitNote()`)
		scale.x *= touchScale;
		if(!isSustainNote) scale.y *= touchScale;
		if(isSustainNote)
		{
			scale.y = isEnd ? scale.x / touchScale : oldHeight / frameHeight;
			updateHitbox();
		}
		else
		{
			updateHitbox();
			centerOffsets();
			centerOrigin();
		}
		styleCenter = null;
		offsetX = engineOffsetX;
		offsetY = engineOffsetY;
		setLineSize(sizeX, sizeY);
	}

	/**
	 * The shader the note is drawn with when nothing gave it another: the one that colors it, if it's colored by one.
	 */
	public function engineShader():flixel.system.FlxAssets.FlxShader
		return (rgbShader != null && rgbShader.enabled) ? rgbShader.parent.shader : null;

	public static function getNoteSkinPostfix()
	{
		var skin:String = '';
		if(ClientPrefs.data.noteSkin != ClientPrefs.defaultData.noteSkin)
			skin = '-' + ClientPrefs.data.noteSkin.trim().toLowerCase().replace(' ', '_');
		return skin;
	}

	/**
	 * The arrow this note is drawn with: 0 left, 1 down, 2 up, 3 right (its column, unless the song has more or fewer than 4 arrows,
	 * see backend.ExtraKeys).
	 */
	public var shape(get, never):Int;
	function get_shape():Int
		return (noteData < 0) ? 0 : backend.ExtraKeys.animShape(noteData);

	// If the note has the middle column's own picture (see `reloadNote()`)
	var middleLook:Bool = false;

	function loadNoteAnims() {
		if (noteData < 0 || colArray[shape] == null)
			return;

		var color:String = colArray[shape];
		if(middleLook)
		{
			// (its animations have the names of the up arrow's, the note plays those)
			if(isSustainNote)
			{
				animation.addByPrefix(color + 'holdend', 'middle hold end', 24, true);
				animation.addByPrefix(color + 'hold', 'middle hold piece', 24, true);
			}
			else animation.addByPrefix(color + 'Scroll', 'middle0');
		}
		else if (isSustainNote)
		{
			attemptToAddAnimationByPrefix('purpleholdend', 'pruple end hold', 24, true); // this fixes some retarded typo from the original note .FLA
			animation.addByPrefix(color + 'holdend', color + ' hold end', 24, true);
			animation.addByPrefix(color + 'hold', color + ' hold piece', 24, true);
		}
		else animation.addByPrefix(color + 'Scroll', color + '0');

		// (a skin made for "Psych Engine Extra Keys": each column's arrows have a letter, see backend.ExtraKeys.letterOf())
		if(!middleLook && animation.getByName(color + (isSustainNote ? 'hold' : 'Scroll')) == null)
		{
			var letter:String = backend.ExtraKeys.letterOf(noteData);
			if(letter != null)
			{
				if(isSustainNote)
				{
					attemptToAddAnimationByPrefix(color + 'holdend', letter + ' tail', 24, true);
					attemptToAddAnimationByPrefix(color + 'hold', letter + ' hold', 24, true);
				}
				else attemptToAddAnimationByPrefix(color + 'Scroll', letter + '0', 24, true);
			}
		}

		setGraphicSize(Std.int(width * 0.7 * backend.ExtraKeys.scale()));
		updateHitbox();
	}

	function loadPixelNoteAnims() {
		if (noteData < 0 || colArray[shape] == null)
			return;

		var color:String = colArray[shape];
		if(isSustainNote)
		{
			animation.add(color + 'holdend', [shape + 4], 24, true);
			animation.add(color + 'hold', [shape], 24, true);
		} else animation.add(color + 'Scroll', [middleLook ? 1 : shape + 4], 24, true);
	}

	function attemptToAddAnimationByPrefix(name:String, prefix:String, framerate:Float = 24, doLoop:Bool = true)
	{
		var animFrames = [];
		@:privateAccess
		animation.findByPrefix(animFrames, prefix); // adds valid frames to animFrames
		if(animFrames.length < 1) return;

		animation.addByPrefix(name, prefix, framerate, doLoop);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (playable)
		{
			canBeHit = (strumTime > Conductor.songPosition - (Conductor.safeZoneOffset * lateHitMult) &&
						strumTime < Conductor.songPosition + (Conductor.safeZoneOffset * earlyHitMult));

			if (strumTime < Conductor.songPosition - Conductor.safeZoneOffset && !wasGoodHit)
				tooLate = true;
		}
		else
		{
			canBeHit = false;

			if (!wasGoodHit && strumTime <= Conductor.songPosition)
			{
				if(!isSustainNote || (prevNote.wasGoodHit && !ignoreNote))
					wasGoodHit = true;
			}
		}

		if (tooLate && !inEditor)
		{
			if (alpha > 0.3)
				alpha = 0.3;
		}
	}

	override public function destroy()
	{
		super.destroy();

	}

	// Both the incoming-note event and normal scrolling use the same lane origin.
	public inline function laneX(strum:StrumNote):Float
	{
		if(styleCenter == null) return strum.noteX + strum.hitboxShift.x + offsetX;
		var scaleX = strum.touchHome != null ? strum.touchScale : 1;
		var anchorX = strum.styleAnchor != null ? strum.styleAnchor.x : StrumNote.ENGINE_ANCHOR_X;
		return strum.noteX + strum.width / 2 + (styleCenter.x - anchorX) * scaleX - width / 2 + offsetX;
	}

	public function followStrumNote(myStrum:StrumNote, fakeCrochet:Float, songSpeed:Float = 1)
	{
		// (from where the receptor's strumline put it, on V-Slice's songs: see StrumNote.notesFromHome)
		var baseY:Float = myStrum.noteY;
		var strumY:Float = baseY + myStrum.hitboxShift.y;
		var strumAngle:Float = myStrum.angle;
		var strumAlpha:Float = myStrum.alpha;
		var strumDirection:Float = myStrum.direction;

		// (V-Slice 0.9's "ScrollVelocity" events: the lane of its side and column says how far it is, see `PlayState.velocityLanes`)
		var gap:Float = Conductor.songPosition - strumTime;
		var lanes:Array<Array<funkin.play.notes.ScrollVelocityLane>> = PlayState.velocityLanes;
		if(lanes != null)
		{
			var side:Array<funkin.play.notes.ScrollVelocityLane> = lanes[mustPress ? 1 : 0];
			if(side != null && noteData >= 0 && noteData < side.length) gap = -side[noteData].distance(strumTime);
		}
		distance = (0.45 * gap * songSpeed * multSpeed);
		if (!Math.isNaN(myStrum.scrollBlend))
		{
			// (on its way to the other side: the notes swing around with the receptors instead of jumping)
			distance *= -myStrum.scrollBlend;
			if (isSustainNote) flipY = myStrum.downScroll;
		}
		else if (!myStrum.downScroll) distance *= -1;

		myStrum.updateDirectionTrig(strumDirection);

		var dirCos:Float = myStrum.directionCos;
		var dirSin:Float = myStrum.directionSin;
		if (copyAngle)
			angle = strumDirection - 90 + strumAngle + offsetAngle;
		if (copy3D)
		{
			angleX = myStrum.angleX;
			angleY = myStrum.angleY;
			z = myStrum.z;
		}

		if(copyAlpha)
			alpha = strumAlpha * multAlpha;

		// A note style's look goes where V-Slice puts it from its receptor's middle (see `styleCenter`), times the touch layout's size
		var styleScale:Float = (myStrum.touchHome != null) ? myStrum.touchScale : 1;
		var anchorY:Float = (myStrum.styleAnchor != null) ? myStrum.styleAnchor.y : StrumNote.ENGINE_ANCHOR_Y;

		if(copyX)
		{
			// V-Slice puts a note where it goes when it shows up and leaves it there: when one of its scripts moves the note
			// somewhere else (a lane of its own), that's where it stays
			#if HSCRIPT_ALLOWED
			if(backend.VSliceScripts.active && !Math.isNaN(followedX) && x != followedX) copyX = false;
			else
			#end
			{
				x = laneX(myStrum) + dirCos * distance;
				followedX = x;
			}
		}

		if(copyY && !myStrum.notesPlacedByScript)
		{
			if(styleCenter != null && !isSustainNote && !Math.isNaN(styleCenter.y))
				y = baseY + myStrum.height / 2 + (styleCenter.y - anchorY) * styleScale - height / 2 + offsetY + dirSin * distance;
			else
			{
				y = strumY + offsetY + correctionOffset + dirSin * distance;
				if(myStrum.downScroll && isSustainNote)
				{
					if(PlayState.isPixelStage)
					{
						y -= PlayState.daPixelZoom * 9.5;
					}
					y -= (frameHeight * scale.y) - (Note.swagWidth / 2);
				}
				// (the touch layout's receptors are bigger than the ones Psych starts the long notes from the middle of: from theirs)
				if(isSustainNote && myStrum.touchHome != null) y += baseY + myStrum.height / 2 - (strumY + Note.swagWidth / 2);
			}
		}
	}

	public function clipToStrumNote(myStrum:StrumNote)
	{
		var center:Float = myStrum.noteY + myStrum.hitboxShift.y + offsetY + Note.swagWidth / 2;
		if((playable || !ignoreNote) && (wasGoodHit || (prevNote.wasGoodHit && !canBeHit)))
		{
			var swagRect:FlxRect = clipRect;
			if(swagRect == null) swagRect = new FlxRect(0, 0, frameWidth, frameHeight);

			if (myStrum.downScroll)
			{
				if(y - offset.y * scale.y + height >= center)
				{
					swagRect.width = frameWidth;
					swagRect.height = (center - y) / scale.y;
					swagRect.y = frameHeight - swagRect.height;
				}
			}
			else if (y + offset.y * scale.y <= center)
			{
				swagRect.y = (center - y) / scale.y;
				swagRect.width = width / scale.x;
				swagRect.height = (height / scale.y) - swagRect.y;
			}
			// Flixel also checks the clip in draw(). Keep the immediate update for projected notes and scripts.
			@:privateAccess if (swagRect != clipRect || !swagRect.equals(_lastClipRect))
				clipRect = swagRect;
		}
	}

	@:noCompletion
	override function set_clipRect(rect:FlxRect):FlxRect
	{
		clipRect = rect;

		if (frames != null)
		{
			frame = frames.frames[animation.frameIndex];
			// Snapshot the applied values. In-place script edits after this still trigger Flixel's check.
			@:privateAccess if (rect == null) _lastClipRect.set(Math.NaN);
			else _lastClipRect.set(rect.x, rect.y, rect.width, rect.height);
		}

		return rect;
	}
}
