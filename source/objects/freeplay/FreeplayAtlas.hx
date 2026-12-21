package objects.freeplay;

import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFrame;
import flxanimate.data.AnimationData.Loop;
import flxanimate.animate.FlxElement;
import flxanimate.animate.SymbolParameters;
import flixel.math.FlxMatrix;

/**
 * Texture atlas with named animations, made out of the frame labels of its main timeline or out of its symbols.
 * It also tells when an animation ends or changes frame, which the library doesn't do reliably by itself.
 *
 * It can be a spritesheet instead (an image with its .xml, V-Slice 0.9's "sparrow" DJs): a sprite of its own is drawn in its place,
 * with the same position, size, colors and offset, and the animations are the sheet's (see `addSheetAnim()`).
 */
class FreeplayAtlas extends FlxAnimate
{
	public var loaded(default, null):Bool = false;

	/**
	 * The spritesheet this is drawn with instead of a texture atlas, null for an atlas.
	 */
	public var sheet(default, null):FlxSprite = null;
	public var curAnim(default, null):String = null;
	public var animFinished(default, null):Bool = true;

	/**
	 * Called when an animation ends, or every time it starts over if it's a looped one.
	 */
	public var onAnimFinish:String->Void = null;

	/**
	 * Called with the animation's name and its new frame, counting from the animation's first one.
	 */
	public var onFrameChange:String->Int->Void = null;

	var curLooped:Bool = false;
	var lastFrame:Int = -1;
	var finishTimer:Float = -1;

	/**
	 * V-Slice's `scaleElement(getFirstElement(symbol), scale, positionOffset)`: the first thing inside a symbol (on its first frame)
	 * gets that much more scale, and is moved back by the offset. Its scripts do it to the flashes of their atlases, which are small
	 * on the file and are meant to cover the screen (Pico's backing card when a song is picked).
	 */
	public function scaleSymbolContent(symbolName:String, scale:Float, positionOffset:Float = 0):Void
	{
		if(!loaded || anim.symbolDictionary == null) return;
		var symbol = anim.symbolDictionary.get(symbolName);
		if(symbol == null || symbol.timeline == null) return;

		for (layer in symbol.timeline.getList())
		{
			var keyFrame = layer.get(0);
			if(keyFrame == null) continue;
			for (element in keyFrame.getList())
			{
				if(element == null || element.matrix == null) continue;
				element.matrix.a += scale;
				element.matrix.d += scale;
				element.matrix.tx -= positionOffset;
				element.matrix.ty -= positionOffset;
				return;
			}
		}
	}

	public function new(x:Float, y:Float, key:String, sparrow:Bool = false)
	{
		super(x, y);
		antialiasing = ClientPrefs.data.antialiasing;
		if(key == null || key.length < 1) return;
		if(sparrow)
		{
			loadSheet(key);
			return;
		}

		try
		{
			Paths.loadAnimateAtlas(this, key);
			loaded = (anim.curInstance != null && anim.curSymbol != null);
		}
		catch(e:Dynamic)
		{
			trace('Could not load the atlas "$key": $e');
		}
	}

	function loadSheet(key:String):Void
	{
		try
		{
			if(!Paths.fileExists('images/$key.png', IMAGE))
			{
				trace('The spritesheet "$key" is not there (images/$key.png)');
				return;
			}
			sheet = new FlxSprite();
			sheet.frames = Paths.getSparrowAtlas(key);
			loaded = (sheet.frames != null && sheet.frames.frames.length > 0);
		}
		catch(e:Dynamic)
		{
			trace('Could not load the spritesheet "$key": $e');
			loaded = false;
		}
	}

	/**
	 * Adds an animation of the spritesheet, out of the frames whose names start with the prefix (and only the ones given, when
	 * there are indices). False if the sheet has no such frames, or this is a texture atlas.
	 */
	public function addSheetAnim(name:String, prefix:String, frameRate:Float = 24, looped:Bool = false, ?indices:Array<Int>, flipX:Bool = false, flipY:Bool = false):Bool
	{
		if(sheet == null || !loaded) return false;
		if(indices != null && indices.length > 0) sheet.animation.addByIndices(name, prefix, indices, '', frameRate, looped, flipX, flipY);
		else sheet.animation.addByPrefix(name, prefix, frameRate, looped, flipX, flipY);
		return sheet.animation.exists(name);
	}

	public function hasAnim(name:String):Bool
	{
		if(sheet != null) return loaded && sheet.animation.exists(name);
		@:privateAccess
		return loaded && anim.animsMap.exists(name);
	}

	/**
	 * Adds an animation out of a frame label of the main timeline, returns false if the atlas doesn't have it.
	 */
	public function addLabelAnim(name:String, label:String):Bool
	{
		if(sheet != null || !loaded || !getLabels().contains(label)) return false;
		return addAnimByFrameLabel(name, label);
	}

	public function addSymbolAnim(name:String, symbol:String):Bool
	{
		if(sheet != null || !loaded || !anim.symbolDictionary.exists(symbol))
			return false;

		var params = new FlxElement(
			new SymbolParameters(Loop),
			new FlxMatrix(1, 0, 0, 1, 0, 0)
		);

		params.symbol.name = symbol;

		@:privateAccess
		anim.animsMap.set(name, {
			instance: params,
			frameRate: 0.0
		});

		return hasAnim(name);
	}

	/**
	 * Frame labels of the main timeline.
	 */
	public function getLabels():Array<String>
	{
		if(sheet != null || !loaded || anim.stageInstance == null) return [];

		var mainSymbol = anim.symbolDictionary.get(anim.stageInstance.symbol.name);
		return (mainSymbol != null) ? mainSymbol.getFrameLabelNames() : [];
	}

	/**
	 * Frame where a label of a symbol's own timeline starts, -1 if it doesn't exist.
	 */
	public function getSymbolLabelFrame(symbol:String, label:String):Int
	{
		if(sheet != null || !loaded) return -1;

		var symbolData = anim.symbolDictionary.get(symbol);
		if(symbolData == null || !symbolData.getFrameLabelNames().contains(label)) return -1;

		var keyFrame = symbolData.getFrameLabel(label);
		return (keyFrame != null) ? keyFrame.index : -1;
	}

	/**
	 * Returns false if there's no animation with that name.
	 */
	public function playAnim(name:String, looped:Bool = false, frame:Int = 0):Bool
	{
		if(!hasAnim(name)) return false;

		if(sheet != null)
		{
			sheet.animation.play(name, true, false, frame);
			if(sheet.animation.curAnim != null) sheet.animation.curAnim.looped = looped;
			curAnim = name;
			curLooped = looped;
			animFinished = false;
			finishTimer = -1;
			lastFrame = getAnimFrame();
			return true;
		}

		anim.play(name, true, false, 0);
		anim.loopType = looped ? Loop : PlayOnce;
		if(frame > 0) anim.curFrame = frame;

		curAnim = name;
		curLooped = looped;
		animFinished = false;
		finishTimer = -1;
		lastFrame = anim.curFrame;

		// what's drawn comes from the last update, without this the next draw would still show the previous animation
		anim.update(0);
		return true;
	}

	var replacedSizes:Map<String, FlxPoint> = [];

	/**
	 * Swaps the image of a symbol made of a single sprite for another graphic, stretched to take the same space.
	 * Returns false if the atlas doesn't have that symbol.
	 */
	public function replaceSymbolGraphic(symbol:String, graphic:FlxGraphic):Bool
	{
		if(sheet != null || !loaded || graphic == null || frames == null) return false;

		var symbolData = anim.symbolDictionary.get(symbol);
		if(symbolData == null) return false;

		// the sprite the symbol shows
		var spriteName:String = null;
		for (layer in symbolData.timeline.getList())
		{
			var keyFrame = layer.get(0);
			if(keyFrame == null) continue;

			for (element in keyFrame.getList())
			{
				if(element.bitmap == null) continue;

				spriteName = element.bitmap;
				break;
			}
			if(spriteName != null) break;
		}

		var frame:FlxFrame = (spriteName != null) ? frames.getByName(spriteName) : null;
		if(frame == null) return false;

		if(!replacedSizes.exists(spriteName)) replacedSizes.set(spriteName, FlxPoint.get(frame.frame.width, frame.frame.height));
		var size:FlxPoint = replacedSizes.get(spriteName);

		graphic.imageFrame.frame.copyTo(frame);
		frame.name = spriteName;
		@:privateAccess
		{
			frame.tileMatrix.a = size.x / frame.frame.width;
			frame.tileMatrix.d = size.y / frame.frame.height;
		}
		return true;
	}

	/**
	 * Plays the atlas' main timeline as a whole, like it's on the stage of the file it was made on.
	 */
	public function playMain(looped:Bool = false, frame:Int = 0):Void
	{
		if(sheet != null || !loaded) return;

		anim.curInstance = anim.stageInstance;
		anim.play('', true, false, 0);
		anim.loopType = looped ? Loop : PlayOnce;
		if(frame > 0) anim.curFrame = frame;

		curAnim = null;
		anim.update(0);
	}

	/**
	 * Frame of the current animation, counting from its first one.
	 */
	public function getAnimFrame():Int
	{
		if(sheet != null) return (loaded && sheet.animation.curAnim != null) ? sheet.animation.curAnim.curFrame : 0;
		return loaded ? anim.curFrame : 0;
	}

	override public function updateAnimation(elapsed:Float):Void
	{
		if(sheet != null)
		{
			if(loaded) sheet.animation.update(elapsed);
			return;
		}
		super.updateAnimation(elapsed);
	}

	override public function draw():Void
	{
		if(sheet == null)
		{
			super.draw();
			return;
		}
		if(!loaded) return;

		// (the sheet in this one's place, as it is)
		sheet.setPosition(x, y);
		sheet.offset.copyFrom(offset);
		sheet.scale.copyFrom(scale);
		sheet.scrollFactor.copyFrom(scrollFactor);
		sheet.angle = angle;
		sheet.flipX = flipX;
		sheet.flipY = flipY;
		sheet.antialiasing = antialiasing;
		sheet.shader = shader;
		sheet.blend = blend;
		sheet.cameras = cameras;
		sheet.setColorTransform(colorTransform.redMultiplier, colorTransform.greenMultiplier, colorTransform.blueMultiplier, colorTransform.alphaMultiplier,
			colorTransform.redOffset, colorTransform.greenOffset, colorTransform.blueOffset, colorTransform.alphaOffset);
		sheet.draw();
		width = sheet.width;
		height = sheet.height;
		frameWidth = sheet.frameWidth;
		frameHeight = sheet.frameHeight;
	}

	override function destroy():Void
	{
		sheet = flixel.util.FlxDestroyUtil.destroy(sheet);
		super.destroy();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(!loaded || curAnim == null) return;

		var name:String = curAnim;
		var frame:Int = getAnimFrame();
		if(frame != lastFrame)
		{
			var startedOver:Bool = (curLooped && frame < lastFrame);
			lastFrame = frame;

			if(onFrameChange != null) onFrameChange(name, frame);
			if(startedOver && curAnim == name && onAnimFinish != null) onAnimFinish(name);
		}

		// the callbacks above could have played something else
		if(curAnim != name || curLooped || animFinished) return;
		if(sheet != null ? (sheet.animation.curAnim == null || !sheet.animation.curAnim.finished) : !anim.finished) return;

		// the last frame has to stay on screen for as long as the others (a sheet's animation ends after its last frame was shown)
		if(finishTimer < 0) finishTimer = (sheet == null && anim.framerate > 0) ? 1 / anim.framerate : 0;
		else finishTimer -= elapsed;

		if(finishTimer <= 0)
		{
			animFinished = true;
			if(onAnimFinish != null) onAnimFinish(name);
		}
	}
}
