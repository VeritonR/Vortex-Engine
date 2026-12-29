package objects;

import flixel.math.FlxMatrix;
import flxanimate.animate.FlxElement;
import flxanimate.animate.FlxSymbol;
import flxanimate.data.AnimationData.Loop;
import flxanimate.data.AnimationData.SymbolT;

/**
 * A list of functions to call when something happens, like the ones V-Slice's sprites have (`onFinish.add(...)`).
 */
class AtlasSignal
{
	var handlers:Array<Dynamic> = [];
	var once:Array<Dynamic> = [];

	/**
	 * Calls them all with these values, the way V-Slice's signals are told something happened (`onFinish.dispatch('end')`
	 * in QT Rewired's Blissful Erect): scripts call it with the values themselves, any number of them. See `dispatchArgs()`.
	 */
	public var dispatch(default, null):Dynamic;

	public function new()
	{
		dispatch = Reflect.makeVarArgs(dispatchArgs);
	}

	public function add(handler:Dynamic):Void
	{
		if(handler != null && !handlers.contains(handler)) handlers.push(handler);
	}

	/**
	 * Adds a function that's only called the next time, and taken out after it.
	 */
	public function addOnce(handler:Dynamic):Void
	{
		add(handler);
		if(handler != null && !once.contains(handler)) once.push(handler);
	}

	public function has(handler:Dynamic):Bool
	{
		return handlers.contains(handler);
	}

	public function remove(handler:Dynamic):Void
	{
		handlers.remove(handler);
		once.remove(handler);
	}

	public function removeAll():Void
	{
		handlers = [];
		once = [];
	}

	public function dispatchArgs(args:Array<Dynamic>):Dynamic
	{
		for (handler in handlers.copy())
		{
			if(!handlers.contains(handler)) continue; //taken out by one of the others
			if(once.remove(handler)) handlers.remove(handler);
			Reflect.callMethod(null, handler, args);
		}
		return null;
	}
}

// An animation a script added under a name of its own: the library's animation it plays, and the frame of the main timeline it starts at
typedef AtlasAddedAnim =
{
	var real:String;
	var start:Int;
	var looped:Bool;
	// Frames per second it was added with, 0 for the atlas' own
	var rate:Float;
}

/**
 * A texture atlas that's placed and played the way V-Slice does it, for the things that are made for it:
 *
 * - Its position is the top left corner of everything its main timeline shows, instead of the timeline's own origin,
 *   and it's scaled and rotated around the middle of that.
 * - Animations are the frame labels of the main timeline ("" being the whole timeline), played through `player`,
 *   which tells when they change frame, reach a label or end.
 */
class AtlasSprite extends FlxAnimate
{
	static inline var MAIN:String = '__main__';

	public var loaded(default, null):Bool = false;

	/**
	 * V-Slice's "applyStageMatrix" setting. An atlas is exported from something that was placed somewhere on its Adobe Animate file:
	 * with this the sprite's position is that file's own corner, and the art is drawn as far from it as it was there.
	 * Without it (the default) the position is the top left corner of the art itself.
	 */
	public var applyStageMatrix(default, set):Bool = false;
	// (scripts turn it on after making the atlas, like V-Slice's do: Spooky Mix's lamp and its light, each placed by its file)
	function set_applyStageMatrix(value:Bool):Bool
	{
		if(applyStageMatrix == value) return value;
		applyStageMatrix = value;
		if(!loaded || anim.stageInstance == null || anim.stageInstance.matrix == null) return value;

		@:privateAccess
		for (added in anim.animsMap)
		{
			if(added == null || added.instance == null || added.instance.matrix == null) continue;
			if(value) added.instance.matrix.copyFrom(anim.stageInstance.matrix);
			else added.instance.matrix.identity();
		}
		placeByBounds();
		return value;
	}

	/**
	 * Plays the atlas' animations. V-Slice scripts know it as the sprite's `anim` and `animation`.
	 */
	public var player(default, null):AtlasPlayer;

	// What the main timeline shows from its first frame to its last one, on the timeline's own coordinates
	var boundsX:Float = 0;
	var boundsY:Float = 0;
	var boundsWidth:Float = 0;
	var boundsHeight:Float = 0;

	var mainName:String = null;
	var mainLength:Int = 0;

	/**
	 * Name of the atlas' main symbol, the one its whole timeline belongs to.
	 */
	public var defaultSymbol(get, never):String;
	function get_defaultSymbol():String return (loaded && mainName != null) ? mainName : '';

	// createTextureAtlas returns this sprite directly to V-Slice scripts.
	@:keep public function getDefaultSymbol():String return defaultSymbol;

	// (and these, which every one of V-Slice's sprites has: what asked the sprite of flixel behind it found no animation ever, and a
	// conversation's speaker, a texture atlas, stayed still while it talked)
	@:keep public function hasAnimation(name:String):Bool return player.exists(name);
	@:keep public function getCurrentAnimation():String return player.name;
	@:keep public function isAnimationFinished():Bool return player.finished;
	@:keep public function listAnimations():Array<String> return player.getNameList();
	@:keep public function getFrameLabelList():Array<String> return player.getFrameLabelNames();
	@:keep public function isAnimationDynamic(name:String):Bool return player.exists(name);
	@:keep public function playAnimation(name:String, restart:Bool = false, ignoreOther:Bool = false, reversed:Bool = false):Void
		player.playByScript(name, restart, reversed);
	var labelStarts:Map<String, Int> = [];
	var labelLengths:Map<String, Int> = [];
	var labelsAt:Map<Int, String> = [];

	public function new(x:Float = 0, y:Float = 0, ?key:String)
	{
		super(x, y);
		zIndex = 0;
		antialiasing = ClientPrefs.data.antialiasing;
		player = new AtlasPlayer(this);
		if(key != null && key.length > 0) loadTextureAtlas(key);
	}

	/**
	 * Loads an atlas from its folder inside of the images one. The other arguments are what V-Slice takes there, which isn't needed here.
	 */
	public function loadTextureAtlas(key:String, ?library:String, ?settings:Dynamic):AtlasSprite
	{
		var colon:Int = key.indexOf(':');
		if(colon > -1) key = key.substr(colon + 1);
		return loadWith(key, () -> Paths.loadAnimateAtlas(this, key), settings);
	}

	/**
	 * Loads an atlas from the path of its folder ("mods/My Mod/images/thing"), whichever mod is the current one.
	 */
	public function loadAtlasFolder(folder:String, ?settings:Dynamic):AtlasSprite
		return loadWith(folder, () -> loadAtlas(folder), settings);

	function loadWith(key:String, load:Void->Void, settings:Dynamic):AtlasSprite
	{
		loaded = false;
		applyStageMatrix = (settings != null && Reflect.field(settings, 'applyStageMatrix') == true);

		try
		{
			load();
			loaded = (anim.stageInstance != null && anim.symbolDictionary != null && anim.symbolDictionary.exists(anim.stageInstance.symbol.name));
		}
		catch(e:Dynamic)
		{
			trace('Could not load the atlas "$key": $e');
		}
		if(!loaded) return this;

		mainName = anim.stageInstance.symbol.name;
		var main:FlxSymbol = anim.symbolDictionary.get(mainName);
		mainLength = main.length;

		// the labels of the main timeline, and how long each one lasts
		labelStarts = [];
		labelLengths = [];
		labelsAt = [];
		for (label in main.getFrameLabelNames())
		{
			var keyFrame = main.getFrameLabel(label);
			if(keyFrame == null || labelStarts.exists(label)) continue; //the first one with a name is the one that's played

			labelStarts.set(label, keyFrame.index);
			labelLengths.set(label, keyFrame.duration);

			// (asked for without the spaces some have at the end, like V-Slice's library takes them)
			var trimmed:String = label.rtrim();
			if(trimmed != label && !labelStarts.exists(trimmed))
			{
				labelStarts.set(trimmed, keyFrame.index);
				labelLengths.set(trimmed, keyFrame.duration);
			}
		}
		for (layer in main.timeline.getList())
		{
			@:privateAccess
			for (keyFrame in layer._keyframes)
				if(keyFrame.name != null && keyFrame.name.length > 0 && !labelsAt.exists(keyFrame.index))
					labelsAt.set(keyFrame.index, keyFrame.name);
		}

		// the whole timeline as an animation of its own, without what the file does to it when it's put on its stage
		anim.addBySymbolIndices(MAIN, mainName, [for (i in 0...mainLength) i], 0, false);
		useStageMatrix(MAIN);

		placeByBounds();

		// Before anything is played it shows the first frame of its timeline, still, like V-Slice's atlases do (A-Bot's eyes are
		// only played when the camera moves: they weren't there until then). Nothing counts as being played yet
		anim.play(MAIN, true, false, 0);
		anim.pause();

		player.reset();
		return this;
	}

	// Where the sprite's position is on the art: the file's corner (placed by its stage) or the top left of what it shows
	function placeByBounds():Void
	{
		computeBounds();
		mainBox = [boundsX, boundsY, boundsWidth, boundsHeight];
		placeOnBox();
	}

	/*
	 * Where the sprite is on the art when it plays one of the atlas' symbols by itself: V-Slice's library places the box of the
	 * timeline that's playing (the symbol's own, not the main one's) at the sprite's position. QT Rewired's saw, which plays its
	 * symbols, was put where the main timeline's box is: lower and in front of where V-Slice has it.
	 * The main timeline and its frame labels keep its box.
	 */
	function placeFor(symbolName:String):Void
	{
		if(applyStageMatrix || mainBox == null) return; //(placed by its file's stage, whatever plays)
		var box:Array<Float> = mainBox;
		if(symbolName != null && symbolName != mainName && anim.symbolDictionary != null && anim.symbolDictionary.exists(symbolName))
		{
			box = symbolBoxes.get(symbolName);
			if(box == null)
			{
				var bounds:Array<Float> = [Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY];
				var length:Int = anim.symbolDictionary.get(symbolName).length;
				for (frame in 0...length) addFrameBounds(symbolName, frame, new FlxMatrix(), bounds, 0);
				box = (bounds[0] > bounds[2] || bounds[1] > bounds[3]) ? mainBox : [bounds[0], bounds[1], bounds[2] - bounds[0], bounds[3] - bounds[1]];
				symbolBoxes.set(symbolName, box);
			}
		}
		if(box[0] == boundsX && box[1] == boundsY && box[2] == boundsWidth && box[3] == boundsHeight) return;
		boundsX = box[0];
		boundsY = box[1];
		boundsWidth = box[2];
		boundsHeight = box[3];
		placeOnBox();
	}
	var mainBox:Array<Float> = null;
	var symbolBoxes:Map<String, Array<Float>> = [];

	/**
	 * What a regular sprite does (its size is its frame's, scaled, and it grows from the middle of it), with the box of what the atlas
	 * shows as its frame: V-Slice's atlases (flixel-animate's) are drawn from the corner of that box. flixel's own put the timeline's
	 * own origin at the sprite's position: a title screen's "Press Enter" went 580 pixels to the left after `updateHitbox()`.
	 */
	override public function updateHitbox():Void
	{
		if(!loaded || mainBox == null)
		{
			super.updateHitbox();
			return;
		}
		width = Math.abs(scale.x) * boundsWidth;
		height = Math.abs(scale.y) * boundsHeight;
		if(applyStageMatrix) return; //(it grows from its file's corner, which stays where the sprite is: see placeOnBox())

		offset.set(boundsX - 0.5 * (width - boundsWidth), boundsY - 0.5 * (height - boundsHeight));
		origin.set(boundsX + boundsWidth / 2, boundsY + boundsHeight / 2);
	}

	function placeOnBox():Void
	{
		if(applyStageMatrix)
		{
			// scaled and rotated around the file's corner, which is where the sprite is
			origin.set(0, 0);
			offset.set(0, 0);
		}
		else
		{
			origin.set(boundsX + boundsWidth / 2, boundsY + boundsHeight / 2);
			offset.set(boundsX, boundsY);
		}
		width = boundsWidth;
		height = boundsHeight;

		// flipped, the art is mirrored inside of the box
		flipWidth = boundsX * 2 + boundsWidth;
		flipHeight = boundsY * 2 + boundsHeight;
	}

	/**
	 * What was found on the atlas, for when something about it looks wrong.
	 */
	public function describe():String
	{
		if(!loaded) return 'not loaded';
		return 'main symbol "$mainName" with $mainLength frames, labels: ' + [for (label => start in labelStarts) '$label@$start'].join(', ')
			+ ', bounds: x ' + Math.round(boundsX) + ' y ' + Math.round(boundsY) + ' width ' + Math.round(boundsWidth) + ' height ' + Math.round(boundsHeight);
	}

	// ------------------------------------------------------------------------------------------
	// Bounds
	// ------------------------------------------------------------------------------------------

	// One of the library's animations gets the placement the atlas has on its file, when that's wanted
	@:allow(objects.AtlasPlayer)
	function useStageMatrix(animName:String):Void
	{
		if(!applyStageMatrix || anim.stageInstance == null || anim.stageInstance.matrix == null) return;

		@:privateAccess
		var added = anim.animsMap.get(animName);
		if(added != null && added.instance != null && added.instance.matrix != null)
			added.instance.matrix.copyFrom(anim.stageInstance.matrix);
	}

	function computeBounds():Void
	{
		var bounds:Array<Float> = [Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY];
		var identity:FlxMatrix = new FlxMatrix();
		if(applyStageMatrix && anim.stageInstance != null && anim.stageInstance.matrix != null) identity.copyFrom(anim.stageInstance.matrix);
		for (frame in 0...mainLength)
			addFrameBounds(mainName, frame, identity, bounds, 0);

		if(bounds[0] > bounds[2] || bounds[1] > bounds[3]) bounds = [0, 0, 0, 0]; //nothing on it

		boundsX = bounds[0];
		boundsY = bounds[1];
		boundsWidth = bounds[2] - bounds[0];
		boundsHeight = bounds[3] - bounds[1];
	}

	// ------------------------------------------------------------------------------------------
	// For V-Slice scripts
	// ------------------------------------------------------------------------------------------

	/**
	 * Every place a symbol is put on the atlas' timelines.
	 */
	public function getSymbolElements(symbolName:String):Array<FlxElement>
	{
		var found:Array<FlxElement> = [];
		if(!loaded) return found;

		for (symbol in anim.symbolDictionary)
		{
			for (layer in symbol.timeline.getList())
			{
				@:privateAccess
				for (keyFrame in layer._keyframes)
					for (element in keyFrame.getList())
						if(element.symbol != null && element.symbol.name == symbolName)
							found.push(element);
			}
		}
		return found;
	}

	// The sprite of the spritemap each swapped symbol showed, as it was (see `replaceSymbolGraphic()`)
	var originalFrames:Map<String, flixel.graphics.frames.FlxFrame> = [];

	/**
	 * V-Slice's `replaceSymbolGraphic()`: the image a symbol shows (its sprite of the spritemap) is swapped for another one, wherever the
	 * symbol is. With `adjustScale` it's stretched to take the space of the old one, without it it keeps its own size. A null image puts the
	 * original back. False if the atlas has no symbol by that name with a sprite in it.
	 */
	public function replaceSymbolGraphic(symbolName:String, graphic:flixel.graphics.FlxGraphic, adjustScale:Bool = true):Bool
	{
		if(!loaded || frames == null) return false;

		var symbol:FlxSymbol = anim.symbolDictionary.get(symbolName);
		if(symbol == null) return false;

		var spriteName:String = null;
		for (layer in symbol.timeline.getList())
		{
			@:privateAccess
			for (keyFrame in layer._keyframes)
			{
				for (element in keyFrame.getList())
				{
					if(element.bitmap == null) continue;
					spriteName = element.bitmap;
					break;
				}
				if(spriteName != null) break;
			}
			if(spriteName != null) break;
		}

		var frame:flixel.graphics.frames.FlxFrame = (spriteName != null) ? frames.getByName(spriteName) : null;
		if(frame == null) return false;

		var original:flixel.graphics.frames.FlxFrame = originalFrames.get(spriteName);
		if(original == null)
		{
			original = frame.copyTo();
			originalFrames.set(spriteName, original);
		}

		if(graphic == null)
		{
			original.copyTo(frame);
			return true;
		}

		graphic.imageFrame.frame.copyTo(frame);
		frame.name = spriteName;
		if(adjustScale && frame.frame.width > 0 && frame.frame.height > 0)
		{
			@:privateAccess
			{
				frame.tileMatrix.a = original.frame.width / frame.frame.width;
				frame.tileMatrix.d = original.frame.height / frame.frame.height;
			}
		}
		return true;
	}

	public function getFirstElement(symbolName:String):FlxElement
	{
		var elements:Array<FlxElement> = getSymbolElements(symbolName);
		return (elements.length > 0) ? elements[0] : null;
	}

	/**
	 * Makes something of the atlas bigger, like V-Slice does to the things that are small on the file to save space.
	 */
	public function scaleElement(element:FlxElement, scale:Float, positionOffset:Float = 0, scaleEverything:Bool = false):Void
	{
		if(element == null || element.matrix == null) return;

		if(scaleEverything)
		{
			element.matrix.scale(scale, scale);
			return;
		}

		var pivotX:Float = (element.symbol != null && element.symbol.transformationPoint != null) ? element.symbol.transformationPoint.x : 0;
		var pivotY:Float = (element.symbol != null && element.symbol.transformationPoint != null) ? element.symbol.transformationPoint.y : 0;

		element.matrix.a += scale;
		element.matrix.d += scale;
		element.matrix.tx -= pivotX * scale + positionOffset;
		element.matrix.ty -= pivotY * scale + positionOffset;
	}

	/**
	 * Makes a symbol take the whole sprite and then some, wherever it's put on the main timeline.
	 * For the flashes of V-Slice's atlases: a tiny square on the file, that its scripts stretch over the screen.
	 */
	public function stretchSymbol(symbolName:String, margin:Float = 0.5):Void
	{
		if(!loaded || !anim.symbolDictionary.exists(symbolName)) return;

		var own:Array<Float> = [Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY];
		addFrameBounds(symbolName, 0, new FlxMatrix(), own, 0);
		if(own[0] >= own[2] || own[1] >= own[3]) return;

		var targetX:Float = boundsX - boundsWidth * margin;
		var targetY:Float = boundsY - boundsHeight * margin;
		var scaleX:Float = boundsWidth * (1 + margin * 2) / (own[2] - own[0]);
		var scaleY:Float = boundsHeight * (1 + margin * 2) / (own[3] - own[1]);

		var main:FlxSymbol = anim.symbolDictionary.get(mainName);
		for (layer in main.timeline.getList())
		{
			@:privateAccess
			for (keyFrame in layer._keyframes)
				for (element in keyFrame.getList())
					if(element.symbol != null && element.symbol.name == symbolName && element.matrix != null)
						element.matrix.setTo(scaleX, 0, 0, scaleY, targetX - own[0] * scaleX, targetY - own[1] * scaleY);
		}
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if(loaded) player.update(elapsed);
	}

	override function destroy():Void
	{
		if(player != null) player.destroy();
		super.destroy();
	}
}

/**
 * Plays the animations of an `AtlasSprite` with the functions and the signals V-Slice's sprites have.
 */
@:access(objects.AtlasSprite)
class AtlasPlayer
{
	/**
	 * Called with the animation's name and its frame every time the frame changes.
	 */
	public var onFrameChange(default, null):AtlasSignal = new AtlasSignal();

	/**
	 * Called with the name of the frame label the main timeline got to.
	 */
	public var onFrameLabel(default, null):AtlasSignal = new AtlasSignal();

	/**
	 * Called with the animation's name when it ends, looped ones don't.
	 */
	public var onFinish(default, null):AtlasSignal = new AtlasSignal();

	/**
	 * Called with the animation's name every time a looped one starts over.
	 */
	public var onLoop(default, null):AtlasSignal = new AtlasSignal();

	/**
	 * Name of the animation being played: a frame label, or the name of the atlas' main symbol when it's the whole timeline.
	 */
	public var name(default, null):String = '';
	var requested:String = '';

	public var finished(default, null):Bool = true;
	// (scripts pause it by setting it, like flixel's: `animation.curAnim.paused = true`, and set its frames themselves)
	public var paused(default, set):Bool = false;
	function set_paused(value:Bool):Bool
	{
		if(value == paused) return value;
		paused = value;
		if(sprite.loaded)
		{
			if(value) sprite.anim.pause();
			else if(started && !finished) sprite.anim.resume();
		}
		return value;
	}

	/**
	 * Frames per second it plays at: what the animation was added with, the atlas' without that (scripts work out the frame to show from
	 * the song's time with it: QT Rewired's lip syncs). Changing it changes that animation, which keeps it the next times it's played.
	 */
	public var frameRate(get, set):Float;
	function get_frameRate():Float return sprite.loaded ? sprite.anim.framerate : 0;
	function set_frameRate(value:Float):Float
	{
		if(!sprite.loaded || value <= 0) return value;
		sprite.anim.framerate = value;
		var mine:AtlasAddedAnim = started ? added.get(requested) : null;
		if(mine != null) mine.rate = value;
		return value;
	}

	/**
	 * Seconds each frame lasts (flixel's `frameDuration`).
	 */
	public var frameDuration(get, set):Float;
	function get_frameDuration():Float return (frameRate > 0) ? 1 / frameRate : 0;
	function set_frameDuration(value:Float):Float
	{
		if(value > 0) frameRate = 1 / value;
		return value;
	}

	/**
	 * If the animation starts over when it gets to its end.
	 */
	public var looped(default, set):Bool = false;

	// To scripts the animation being played is an object of its own: `anim.curAnim.looped = true`
	public var curAnim(get, never):AtlasPlayer;
	function get_curAnim():AtlasPlayer return started ? this : null;

	public var curFrame(get, set):Int;
	function get_curFrame():Int return sprite.loaded ? sprite.anim.curFrame : 0;
	function set_curFrame(value:Int):Int
	{
		if(sprite.loaded)
		{
			if(sprite.anim.curFrame != value)
			{
				sprite.anim.curFrame = value;
				sprite.anim.update(0); //what's drawn comes from the last update, and whoever sets the frames by hand may not be updating the sprite
			}
			lastFrame = sprite.anim.curFrame;
		}
		return value;
	}

	public var isPlaying(get, never):Bool;
	function get_isPlaying():Bool return started && !paused && !finished;

	public var numFrames(get, never):Int;
	function get_numFrames():Int return (sprite.loaded && started) ? sprite.anim.length : 0;

	// Frame of the main timeline that's being shown (set like flixel's: `animation.frameIndex = 0`)
	public var frameIndex(get, set):Int;
	function get_frameIndex():Int return startFrame + curFrame;
	function set_frameIndex(value:Int):Int
	{
		curFrame = Std.int(Math.max(0, value - startFrame));
		return value;
	}

	/**
	 * Called with the animation's name when it ends, like flixel's `animation.finishCallback` (`onFinish` is V-Slice's way).
	 */
	public var finishCallback:String->Void = null;
	/** On each of its frames, like flixel's `animation.callback` (`onFrameChange` is V-Slice's way). */
	public var callback:String->Int->Int->Void = null;

	public var hasAnimateAtlas(get, never):Bool;
	function get_hasAnimateAtlas():Bool return sprite.loaded;

	// Animations scripts added by name, see addBySymbol() and the others
	var added:Map<String, AtlasAddedAnim> = [];

	// The symbol whose timeline each of the library's animations is made of (it makes a symbol of its own for each, with only those
	// frames): where the sprite is put while it plays is that whole timeline's box, like V-Slice's library does
	var sourceSymbols:Map<String, String> = [];

	var sprite:AtlasSprite;
	var started:Bool = false;
	var startFrame:Int = 0; //of the main timeline, where the animation being played starts
	var lastFrame:Int = -1;
	var finishTimer:Float = -1;
	var plays:Int = 0;

	/**
	 * Works out again what the atlas shows and where (flixel-animate's, which V-Slice scripts call after changing it).
	 */
	public function updateTimelineBounds():Void
	{
		@:privateAccess if(sprite != null && sprite.loaded) sprite.placeByBounds();
	}

	public function new(sprite:AtlasSprite)
	{
		this.sprite = sprite;
	}

	@:allow(objects.AtlasSprite)
	function reset():Void
	{
		started = false;
		finished = true;
		paused = false;
		name = '';
		requested = '';
		added = [];
	}

	public function exists(animName:String):Bool
	{
		if(!sprite.loaded) return false;
		if(animName == null || animName == '' || animName == sprite.mainName || added.exists(animName)) return true;
		if(sprite.labelStarts.exists(animName) || sprite.anim.symbolDictionary.exists(animName))
		{
			known.set(animName, true); //(V-Slice's `hasAnimation()` adds the frame label or the symbol as an animation, see playByScript())
			return true;
		}
		return false;
	}

	/*
	 * `animation.play()` as scripts call it, like V-Slice's (`FunkinAnimationController.play()`): what the sprite doesn't have as an
	 * animation, a frame label or a symbol isn't played, the sprite stays as it was (a frame label or a symbol is added as an animation
	 * by `hasAnimation()` there, and played).
	 */
	public function playByScript(animName:String = '', force:Bool = false, reversed:Bool = false, frame:Int = 0):Void
	{
		if(!exists(animName))
		{
			trace('Animation $animName does not exist!');
			return;
		}
		play(animName, force, reversed, frame);
	}
	var known:Map<String, Bool> = [];

	// ------------------------------------------------------------------------------------------
	// Animations added by name, like V-Slice's sprites do. They're played at the speed they're added with, the atlas' own if it's left out:
	// a cutscene made of them goes by the clock, one made for 20 frames per second was over three seconds early at the atlas' 24.
	// Like V-Slice's (flixel-animate's and flixel's), they loop unless they're told not to
	// ------------------------------------------------------------------------------------------

	/**
	 * Adds one of the atlas' symbols as an animation. Its main one (see `AtlasSprite.defaultSymbol`) is the whole timeline.
	 */
	public function addBySymbol(animName:String, symbol:String, frameRate:Float = 0, looped:Bool = true, flipX:Bool = false, flipY:Bool = false):Void
	{
		if(!sprite.loaded || animName == null) return;

		if(symbol == null || symbol == '' || symbol == sprite.mainName)
		{
			added.set(animName, {real: AtlasSprite.MAIN, start: 0, looped: looped, rate: frameRate});
			return;
		}
		if(!sprite.anim.symbolDictionary.exists(symbol)) return;

		var realName:String = 'added_$animName';
		sprite.anim.addBySymbol(realName, flxanimate.PsychFlxAnimate.symbolQuery(sprite.anim, symbol), 0, false);
		sprite.useStageMatrix(realName);
		added.set(animName, {real: realName, start: 0, looped: looped, rate: frameRate});
	}

	/**
	 * The atlas' whole timeline (flixel-animate's), for scripts to add as an animation: `anim.addByTimeline('name', anim.getDefaultTimeline())`.
	 */
	public function getDefaultTimeline():funkin.graphics.ScriptTimeline
	{
		if(!sprite.loaded || sprite.anim.symbolDictionary == null) return null;
		var main:flxanimate.animate.FlxSymbol = sprite.anim.symbolDictionary.get(sprite.mainName);
		return (main != null) ? new funkin.graphics.ScriptTimeline.ScriptSymbol(sprite, main).timeline : null;
	}

	/**
	 * Adds a timeline as an animation: a symbol's, the whole one, or one a script made.
	 */
	public function addByTimeline(animName:String, timeline:funkin.graphics.ScriptTimeline, frameRate:Float = 0, looped:Bool = true, flipX:Bool = false,
		flipY:Bool = false):Void
	{
		var symbol:String = symbolOf(timeline);
		if(symbol != null) addBySymbol(animName, symbol, frameRate, looped, flipX, flipY);
	}

	public function addByTimelineIndices(animName:String, timeline:funkin.graphics.ScriptTimeline, indices:Array<Int>, frameRate:Float = 0,
		looped:Bool = true, flipX:Bool = false, flipY:Bool = false):Void
	{
		var symbol:String = symbolOf(timeline);
		if(symbol != null) addBySymbolIndices(animName, symbol, indices, frameRate, looped, flipX, flipY);
	}

	// The name of the symbol with a timeline. One that's of no symbol of the atlas gets a symbol of its own
	function symbolOf(timeline:funkin.graphics.ScriptTimeline):String
	{
		if(timeline == null || !sprite.loaded || sprite.anim.symbolDictionary == null) return null;

		if(timeline.parent != null && timeline.parent != sprite) sprite.borrowSymbols(timeline.parent);
		var layers = timeline.getList(); //(what scripts get is a view of the symbol's own timeline, with the same layers)
		for (name => symbol in sprite.anim.symbolDictionary)
			if(symbol != null && symbol.timeline != null && symbol.timeline.getList() == layers) return name;

		var name:String = 'vortex timeline ' + (++timelinesMade);
		@:privateAccess
		sprite.anim.symbolDictionary.set(name, new flxanimate.animate.FlxSymbol(name, timeline));
		return name;
	}
	static var timelinesMade:Int = 0;

	/**
	 * Adds a frame label of the main timeline as an animation with another name.
	 */
	public function addByFrameLabel(animName:String, label:String, frameRate:Float = 0, looped:Bool = true, flipX:Bool = false, flipY:Bool = false):Void
	{
		if(!sprite.loaded || animName == null || label == null || !sprite.labelStarts.exists(label)) return;

		added.set(animName, {real: makeLabel(label), start: sprite.labelStarts.get(label), looped: looped, rate: frameRate});
	}

	/**
	 * Adds some of the frames of a symbol as an animation.
	 */
	public function addBySymbolIndices(animName:String, symbol:String, indices:Array<Int>, frameRate:Float = 0, looped:Bool = true, flipX:Bool = false,
		flipY:Bool = false):Void
	{
		if(!sprite.loaded || animName == null || indices == null || indices.length < 1) return;
		if(symbol == null || symbol == '') symbol = sprite.mainName;
		if(!sprite.anim.symbolDictionary.exists(symbol)) return;

		var realName:String = 'added_$animName';
		sprite.anim.addBySymbolIndices(realName, symbol, indices, 0, false);
		sprite.useStageMatrix(realName);
		sourceSymbols.set(realName, symbol);
		added.set(animName, {real: realName, start: (symbol == sprite.mainName) ? indices[0] : 0, looped: looped, rate: frameRate});
	}

	/**
	 * Adds some of the frames of a frame label as an animation.
	 */
	public function addByFrameLabelIndices(animName:String, label:String, indices:Array<Int>, frameRate:Float = 0, looped:Bool = true, flipX:Bool = false,
		flipY:Bool = false):Void
	{
		if(!sprite.loaded || label == null || indices == null || !sprite.labelStarts.exists(label)) return;

		var start:Int = sprite.labelStarts.get(label);
		addBySymbolIndices(animName, sprite.mainName, [for (index in indices) start + index], frameRate, looped, flipX, flipY);
	}

	/**
	 * Adds a frame label or a symbol of the atlas as an animation, by how its name starts (flixel's `addByPrefix()`, which V-Slice
	 * scripts use with texture atlases too): a frame label first, then a symbol. The one named just like that comes before the rest.
	 */
	public function addByPrefix(animName:String, prefix:String, frameRate:Float = 0, looped:Bool = true, flipX:Bool = false, flipY:Bool = false):Void
	{
		if(!sprite.loaded || animName == null || prefix == null) return;

		var label:String = byPrefix([for (name in sprite.labelStarts.keys()) name], prefix);
		if(label != null)
		{
			addByFrameLabel(animName, label, frameRate, looped, flipX, flipY);
			return;
		}
		var symbol:String = byPrefix([for (name in sprite.anim.symbolDictionary.keys()) name], prefix);
		if(symbol != null) addBySymbol(animName, symbol, frameRate, looped, flipX, flipY);
	}

	/**
	 * Some of the frames of a frame label or a symbol, found by how its name starts (see `addByPrefix()`).
	 */
	public function addByIndices(animName:String, prefix:String, indices:Array<Int>, postfix:String = '', frameRate:Float = 0, looped:Bool = true,
		flipX:Bool = false, flipY:Bool = false):Void
	{
		if(!sprite.loaded || animName == null || prefix == null) return;

		var label:String = byPrefix([for (name in sprite.labelStarts.keys()) name], prefix);
		if(label != null)
		{
			addByFrameLabelIndices(animName, label, indices, frameRate, looped, flipX, flipY);
			return;
		}
		var symbol:String = byPrefix([for (name in sprite.anim.symbolDictionary.keys()) name], prefix);
		if(symbol != null) addBySymbolIndices(animName, symbol, indices, frameRate, looped, flipX, flipY);
	}

	static function byPrefix(names:Array<String>, prefix:String):String
	{
		if(names.contains(prefix)) return prefix;
		names.sort(Reflect.compare);
		for (name in names)
			if(name.startsWith(prefix)) return name;
		return null;
	}

	// The library's animation for a frame label of the main timeline, made the first time it's needed
	function makeLabel(label:String):String
	{
		var realName:String = 'label_$label';
		var start:Int = sprite.labelStarts.get(label);
		@:privateAccess
		if(!sprite.anim.animsMap.exists(realName))
		{
			sprite.anim.addBySymbolIndices(realName, sprite.mainName, [for (i in 0...sprite.labelLengths.get(label)) start + i], 0, false);
			sprite.useStageMatrix(realName);
		}
		sourceSymbols.set(realName, sprite.mainName);
		return realName;
	}

	public function hasAnimation(animName:String):Bool return exists(animName);

	public function getNameList():Array<String>
	{
		// what scripts added, then the frame labels (which are animations too as soon as they're asked for)
		var names:Array<String> = [for (name in added.keys()) name];
		for (label in sprite.labelStarts.keys())
			if(!added.exists(label)) names.push(label);
		return names;
	}

	public function getFrameLabelNames():Array<String> return [for (label in sprite.labelStarts.keys()) label];

	/**
	 * Plays a frame label of the main timeline from its first frame to its last one, or the whole timeline if given no name.
	 *
	 * @param frame 	Frame to start from, counting from the animation's first one.
	 */
	public function play(animName:String = '', force:Bool = false, reversed:Bool = false, frame:Int = 0):Void
	{
		if(!sprite.loaded) return;
		// (an animation a script added comes before the timeline: one called like the atlas' file was played once, however it was added)
		if(animName == null || (animName == sprite.mainName && !added.exists(animName))) animName = '';

		if(!force && started && !finished && animName == requested)
		{
			resume();
			return;
		}

		var realName:String = AtlasSprite.MAIN;
		var start:Int = 0;
		var loops:Bool = false;
		var mine:AtlasAddedAnim = (animName != '') ? added.get(animName) : null;
		if(mine != null)
		{
			realName = mine.real;
			start = mine.start;
			loops = mine.looped;
		}
		else if(animName != '' && sprite.labelStarts.exists(animName))
		{
			realName = makeLabel(animName);
			start = sprite.labelStarts.get(animName);
		}
		else if(animName != '' && sprite.anim.symbolDictionary.exists(animName))
		{
			// like on V-Slice: what isn't a frame label can be one of the atlas' symbols
			realName = 'symbol_$animName';
			@:privateAccess
			if(!sprite.anim.animsMap.exists(realName))
			{
				sprite.anim.addBySymbol(realName, flxanimate.PsychFlxAnimate.symbolQuery(sprite.anim, animName), 0, false);
				sprite.useStageMatrix(realName);
			}
			sourceSymbols.set(realName, animName);
		}
		else if(animName != '')
		{
			// like flixel's (V-Slice's): an animation it doesn't have isn't played, the sprite stays as it was. It played its whole
			// timeline: QT Rewired's saw, whose animations its script never adds (it gives their arguments in another order), went
			// through its whole attack in front of everyone instead of staying on its first frame behind them
			trace('The atlas has no frame label or symbol called "$animName", nothing was played');
			return;
		}

		sprite.anim.play(realName, true, false, 0);
		@:privateAccess
		{
			// (a frame label is the main timeline's: its box. QT Rewired's KB had his eyes put by the box of the frames of the label they
			// were playing, far from his face)
			var playing = sprite.anim.animsMap.get(realName);
			var source:String = sourceSymbols.get(realName);
			if(source == null && realName == AtlasSprite.MAIN) source = sprite.mainName;
			if(source == null) source = (playing != null && playing.instance != null && playing.instance.symbol != null) ? playing.instance.symbol.name : null;
			sprite.placeFor(source);
		}
		if(mine != null && mine.rate > 0) sprite.anim.framerate = mine.rate;
		sprite.anim.loopType = PlayOnce;
		if(frame > 0) sprite.anim.curFrame = frame;

		requested = animName;
		name = (animName == '') ? sprite.mainName : animName;
		startFrame = start;
		started = true;
		finished = false;
		paused = false;
		finishTimer = -1;
		lastFrame = sprite.anim.curFrame;
		plays++;
		@:bypassAccessor looped = false;
		if(loops) looped = true;

		// what's drawn comes from the last update, without this the next draw would still show what was there before
		sprite.anim.update(0);
	}

	function set_looped(value:Bool):Bool
	{
		looped = value;
		if(sprite.loaded && started) sprite.anim.loopType = value ? Loop : PlayOnce;
		return value;
	}

	public function pause():Void
	{
		paused = true;
		if(sprite.loaded) sprite.anim.pause();
	}

	public function resume():Void
	{
		paused = false;
		if(sprite.loaded && started && !finished) sprite.anim.resume();
	}

	public function stop():Void
	{
		pause();
		finished = true;
	}

	// More of flixel's animation controller and animation, which scripts use on texture atlases too (V-Slice's library has them):
	// one that's missing reads as nothing, without an error, and the script quietly does the wrong thing

	/**
	 * This player when it has an animation called that (the settings of a texture atlas' animations are the atlas'), null otherwise.
	 */
	public function getByName(animName:String):AtlasPlayer return exists(animName) ? this : null;

	/**
	 * Forgets an animation a script added.
	 */
	public function remove(animName:String):Void
	{
		if(animName != null) added.remove(animName);
	}

	/**
	 * Plays what's playing again from its start.
	 */
	public function restart():Void
	{
		if(started) play(requested, true);
	}

	public var frames(get, never):Int;
	function get_frames():Int return numFrames;

	public var curIndex(get, set):Int;
	function get_curIndex():Int return frameIndex;
	function set_curIndex(value:Int):Int return frameIndex = value;

	public var reversed(default, null):Bool = false;
	public var loopPoint:Int = 0;
	public var flipX:Bool = false;
	public var flipY:Bool = false;

	public var delay(get, set):Float;
	function get_delay():Float return frameDuration;
	function set_delay(value:Float):Float return frameDuration = value;

	/**
	 * Jumps to the end of the animation, which then ends like it would have.
	 */
	public function finish():Void
	{
		if(!sprite.loaded || !started || finished) return;

		paused = false;
		@:bypassAccessor looped = false;
		sprite.anim.loopType = PlayOnce;
		curFrame = sprite.anim.length - 1;
		finishTimer = 0;
	}

	@:allow(objects.AtlasSprite)
	function update(elapsed:Float):Void
	{
		if(!started || paused) return;

		var playing:Int = plays;
		var frame:Int = sprite.anim.curFrame;
		if(frame != lastFrame)
		{
			var wentAround:Bool = (looped && frame < lastFrame);
			lastFrame = frame;
			if(wentAround)
			{
				onLoop.dispatchArgs([name]);
				if(plays != playing) return;
			}
			if(callback != null) callback(name, frame, startFrame + frame);
			if(plays != playing) return;
			onFrameChange.dispatchArgs([name, frame, startFrame + frame]); //its number on the animation, and on everything the atlas has
			if(plays != playing) return; //something else was played by who was listening

			var label:String = sprite.labelsAt.get(startFrame + frame);
			if(label != null) onFrameLabel.dispatchArgs([label]);
			if(plays != playing) return;
		}

		if(finished || looped || !sprite.anim.finished) return;

		// the last frame stays on the screen for as long as the others before the animation counts as over
		if(finishTimer < 0) finishTimer = (sprite.anim.framerate > 0) ? 1 / sprite.anim.framerate : 0;
		else finishTimer -= elapsed;

		if(finishTimer <= 0)
		{
			finished = true;
			onFinish.dispatchArgs([name]);
			if(finishCallback != null) finishCallback(name);
		}
	}

	public function destroy():Void
	{
		onFrameChange.removeAll();
		onFrameLabel.removeAll();
		onFinish.removeAll();
		onLoop.removeAll();
	}
}
