package backend;

import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxRect;
import openfl.geom.Rectangle;

/**
 * With the Widescreen option, the screens made for the game's 1280x720 (the menus) have bars on the sides of a wider window (or
 * above and under a taller one). Their background is often bigger than the game (the menus' pictures are 1680x756): what of it is
 * past the game's edges is shown in the bars, right where it would be, instead of a blurred copy of the screen (computers) or
 * black (phones). The same for what covers the game from one edge to the other with a picture that's the same all along that way
 * (a dark backdrop, the black of a transition, a fade), drawn on the bars too so they go dark with the screen.
 *
 * It's drawn on cameras of its own that only cover the bars (behind the game's, not in FlxG.cameras: scripts count those), with
 * what the screen already has: no copy of anything, and nothing drawn twice where the game is.
 */
@:access(flixel.FlxCamera)
@:access(flixel.FlxBasic)
class MenuSides extends FlxBasic
{
	static var instance:MenuSides = null;

	/** If the bars were all covered this frame (with a background, a backdrop...): nothing else has to fill them. */
	public static var covered(default, null):Bool = false;

	/** A screen that's black at the top and the bottom: what's above and under it on a taller window is black too. */
	public static var black:Bool = false;

	/**
	 * Starts it (once the game is running).
	 */
	public static function install():Void
	{
		if(instance != null) return;
		instance = new MenuSides();
		FlxG.plugins.addPlugin(instance);
	}

	// The bars' cameras (left and right, or top and bottom) and the part of the window each covers, in the game's pixels
	var bars:Array<FlxCamera> = [];
	var barScale:Float = 0;
	var barArea:Rectangle = new Rectangle();
	#if !openfl_dpi_aware
	var trimmed:Array<FlxCamera> = [];
	var originalClip:Rectangle = new Rectangle();
	var menuClip:Rectangle = new Rectangle();
	#end

	// What's drawn on them this frame, in the order the screen draws them (the arrays are kept: nothing is made every frame)
	var pickedSprites:Array<FlxSprite> = [];
	var pickedCameras:Array<FlxCamera> = [];
	var pickedRanks:Array<Int> = [];
	var barCameras:Array<Array<FlxCamera>> = []; //(each bar alone, what the sprites are given while they're drawn on it)
	var bounds:FlxRect = FlxRect.get();

	public function new()
	{
		super();
		visible = true;
	}

	override function update(elapsed:Float):Void {}

	override function draw():Void
	{
		covered = false;
		var area:Rectangle = GameScaleMode.barsToFill();
		if(area == null)
		{
			hideBars();
			return;
		}

		var horizontal:Bool = area.x < 0;
		if(black && !horizontal)
		{
			covered = true;
			hideBars();
			return;
		}
		pickSprites(horizontal);
		if(pickedSprites.length == 0)
		{
			hideBars();
			return;
		}

		fitBars(area);
		#if !openfl_dpi_aware
		fitMenuClips(horizontal);
		#end
		var allCovered:Bool = true;
		for (b in 0...bars.length)
		{
			var bar:FlxCamera = bars[b];
			bar.flashSprite.visible = true;
			bar.clearDrawStack();
			bar.canvas.graphics.clear();

			var barCovered:Bool = false;
			for (i in 0...pickedSprites.length)
			{
				if(drawOn(bar, barCameras[b], pickedSprites[i], pickedCameras[i], horizontal)) barCovered = true;
			}
			bar.render();
			if(!barCovered) allCovered = false;

			// (the fades and flashes of the screen's cameras, which only cover the middle)
			for (camera in FlxG.cameras.list)
			{
				if(!isGameSized(camera)) continue;
				if(camera._fxFlashAlpha > 0) bar.fill(camera._fxFlashColor.rgb, true, camera._fxFlashColor.alphaFloat * camera._fxFlashAlpha);
				if(camera._fxFadeAlpha > 0) bar.fill(camera._fxFadeColor.rgb, true, camera._fxFadeColor.alphaFloat * camera._fxFadeAlpha);
			}
		}
		covered = allCovered;
	}


	/**
	 * What's drawn on the bars: what covers the game from one side to the other, the way the bars are (and reaches past it, or
	 * is the same all along), and the pictures repeated over the whole screen. In the order the screen draws them.
	 */
	function pickSprites(horizontal:Bool):Void
	{
		pickedSprites.resize(0);
		pickedCameras.resize(0);
		pickedRanks.resize(0);
		var list:Array<FlxCamera> = FlxG.cameras.list;
		var state:flixel.FlxState = FlxG.state;
		var order:Int = 0;
		while(state != null)
		{
			// (a state under a substate is drawn only if it keeps being drawn)
			if(state.subState == null || state.persistentDraw)
			{
				for (member in state.members)
				{
					order++;
					var sprite:FlxSprite = Std.downcast(member, FlxSprite);
					if(sprite == null || Std.isOfType(sprite, FlxSpriteGroup)) continue;
					if(!sprite.exists || !sprite.visible || sprite.alpha <= 0) continue;
					if(Std.isOfType(sprite, MenuPicture)) cast(sprite, MenuPicture).follow();
					var cameras:Array<FlxCamera> = sprite.getCameras();
					if(cameras == null || cameras.length != 1 || !isGameSized(cameras[0])) continue;
					if(!Std.isOfType(sprite, flixel.addons.display.FlxBackdrop))
					{
						sprite.getScreenBounds(bounds, cameras[0]);
						if(horizontal ? (bounds.x > 1 || bounds.right < FlxG.width - 1) : (bounds.y > 1 || bounds.bottom < FlxG.height - 1)) continue;
					}

					// (the cameras in their order, then what's on each in the screen's)
					var rank:Int = list.indexOf(cameras[0]) * 1000000 + order;
					var at:Int = pickedRanks.length;
					while(at > 0 && pickedRanks[at - 1] > rank) at--;
					pickedSprites.insert(at, sprite);
					pickedCameras.insert(at, cameras[0]);
					pickedRanks.insert(at, rank);
				}
			}
			state = state.subState;
		}
	}

	/**
	 * A camera that shows the game's 1280x720 as it is: where it is, not zoomed or turned.
	 */
	static function isGameSized(camera:FlxCamera):Bool
	{
		return camera != null && camera.exists && camera.visible && camera.alpha > 0 && camera.x == 0 && camera.y == 0
			&& camera.width == FlxG.width && camera.height == FlxG.height && camera.zoom == 1 && camera.angle == 0;
	}

	/**
	 * Draws a sprite on one of the bars, if it's there: as it is where it reaches past the game, or moved to the bar if it's the
	 * same all along. True if it covers the whole bar.
	 */
	function drawOn(bar:FlxCamera, alone:Array<FlxCamera>, sprite:FlxSprite, camera:FlxCamera, horizontal:Bool):Bool
	{
		// (a picture repeated over the whole screen goes on over the bars too, from where it is)
		if(Std.isOfType(sprite, flixel.addons.display.FlxBackdrop))
		{
			drawMoved(bar, alone, sprite, camera, -bar.x, -bar.y);
			return false;
		}

		sprite.getScreenBounds(bounds, camera);
		var width:Float = FlxG.width;
		var height:Float = FlxG.height;
		var leftOrTop:Bool = horizontal ? bar.x < 0 : bar.y < 0;

		// it covers the game from one side to the other (where the bars are)
		if(horizontal ? (bounds.x > 1 || bounds.right < width - 1) : (bounds.y > 1 || bounds.bottom < height - 1)) return false;

		var reaches:Bool = horizontal ? (leftOrTop ? bounds.x < bar.x + bar.width - 1 : bounds.right > bar.x + 1)
			: (leftOrTop ? bounds.y < bar.y + bar.height - 1 : bounds.bottom > bar.y + 1);
		var same:Bool = horizontal ? sprite.frameWidth <= 2 : sprite.frameHeight <= 2;
		if(!reaches && !same) return false;

		// where it's drawn on the bar's camera: the bar's own corner is its 0,0, and what was scrolled on the screen's is here too
		var moveX:Float = -bar.x;
		var moveY:Float = -bar.y;
		if(!reaches) //(moved so it covers the bar, which it does all along: nothing changes)
		{
			if(horizontal) moveX += leftOrTop ? bar.x - bounds.x : (bar.x + bar.width) - bounds.right;
			else moveY += leftOrTop ? bar.y - bounds.y : (bar.y + bar.height) - bounds.bottom;
		}

		drawMoved(bar, alone, sprite, camera, moveX, moveY);

		var shownLeft:Float = bounds.x + moveX + bar.x;
		var shownTop:Float = bounds.y + moveY + bar.y;
		return shownLeft <= bar.x + 1 && shownLeft + bounds.width >= bar.x + bar.width - 1
			&& shownTop <= bar.y + 1 && shownTop + bounds.height >= bar.y + bar.height - 1;
	}

	static function drawMoved(bar:FlxCamera, alone:Array<FlxCamera>, sprite:FlxSprite, camera:FlxCamera, moveX:Float, moveY:Float):Void
	{
		var oldX:Float = sprite.x;
		var oldY:Float = sprite.y;
		var oldCameras:Array<FlxCamera> = sprite._cameras;
		bar.scroll.copyFrom(camera.scroll);
		sprite._cameras = alone;
		sprite.x += moveX;
		sprite.y += moveY;
		try sprite.draw() catch(e:Dynamic) {}
		sprite.x = oldX;
		sprite.y = oldY;
		sprite._cameras = oldCameras;
	}

	/**
	 * The bars' cameras, made again when the window changes.
	 */
	function fitBars(area:Rectangle):Void
	{
		var scale:Float = FlxG.scaleMode.scale.x;
		if(bars.length > 0 && scale == barScale && area.equals(barArea) && bars[0].flashSprite.parent == FlxG.game) return;
		barScale = scale;
		barArea.copyFrom(area);
		for (bar in bars)
		{
			if(bar.flashSprite.parent != null) bar.flashSprite.parent.removeChild(bar.flashSprite);
			bar.destroy();
		}
		bars = [];
		barCameras = [];

		var places:Array<Array<Float>> = (area.x < 0)
			? [[area.x, area.y, -area.x, area.height], [FlxG.width, area.y, -area.x, area.height]]
			: [[area.x, area.y, area.width, -area.y], [area.x, FlxG.height, area.width, -area.y]];
		for (place in places)
		{
			var bar:FlxCamera = new FlxCamera(place[0], place[1], Math.ceil(place[2]), Math.ceil(place[3]), 1);
			bar.bgColor = 0x00000000;
			bar.antialiasing = ClientPrefs.data.antialiasing;
			FlxG.game.addChildAt(bar.flashSprite, 0); //(behind the game's cameras)
			bars.push(bar);
			barCameras.push([bar]);
		}
	}

	#if !openfl_dpi_aware
	// OpenFL 9.5.2 adds 1.5 device pixels to the GL scissor size in high-DPI mode.
	// After truncation this lets the centre camera paint one column/row over the
	// adjacent bar. Compensate only on the shared edge, without moving the canvas.
	@:access(openfl.display.DisplayObject)
	@:access(openfl.display3D.Context3D)
	function fitMenuClips(horizontal:Bool):Void
	{
		var context = FlxG.stage.context3D;
		if(context == null || !context.__backBufferWantsBestResolution)
		{
			restoreMenuClips();
			return;
		}
		var scale = FlxG.scaleMode.scale;
		var w = FlxG.width * scale.x;
		var h = FlxG.height * scale.y;
		// At 1.5x either edge may land halfway through a pixel. Match the
		// integer origin of the GL scissor before removing its extra pixel.
		var factor = Supersampling.factor;
		var start = horizontal ? FlxG.game.x : FlxG.game.y;
		var end = start + (horizontal ? w : h);
		var extent = (Math.floor(end * factor) - Math.floor(start * factor) - 1) / factor;
		var cw = horizontal ? extent : w;
		var ch = horizontal ? h : extent;
		if(menuClip.width != cw || menuClip.height != ch)
		{
			restoreMenuClips();
			originalClip.setTo(0, 0, w, h);
			menuClip.setTo(0, 0, cw, ch);
		}

		var i = trimmed.length;
		while(i > 0)
		{
			var camera = trimmed[--i];
			if(!FlxG.cameras.list.contains(camera) || !isGameSized(camera)) restoreMenuClip(i);
		}
		for(camera in FlxG.cameras.list)
		{
			if(!isGameSized(camera) || camera.initialZoom != 1 || camera._scrollRect == null) continue;
			var clip = camera._scrollRect.__scrollRect;
			if(clip == null || !clip.equals(originalClip)) continue;
			camera._scrollRect.scrollRect = menuClip;
			if(!trimmed.contains(camera)) trimmed.push(camera);
		}
	}

	@:access(openfl.display.DisplayObject)
	function restoreMenuClip(index:Int):Void
	{
		var mask = trimmed[index]._scrollRect;
		if(mask != null && mask.__scrollRect != null && mask.__scrollRect.equals(menuClip))
			mask.scrollRect = originalClip;
		trimmed.splice(index, 1);
	}

	function restoreMenuClips():Void
	{
		while(trimmed.length > 0) restoreMenuClip(trimmed.length - 1);
	}
	#end

	function hideBars():Void
	{
		#if !openfl_dpi_aware
		restoreMenuClips();
		#end
		for (bar in bars) bar.flashSprite.visible = false;
	}
}
