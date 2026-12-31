package objects;

import flixel.math.FlxPoint.FlxCallbackPoint;
import flixel.math.FlxRect;
import shaders.RoundBarShader;

class Bar extends FlxSpriteGroup
{
	public var leftBar:FlxSprite;
	public var rightBar:FlxSprite;
	public var bg:FlxSprite;
	public var valueFunction:Void->Float = null;
	public var percent(default, set):Float = 0;
	public var bounds:Dynamic = {min: 0, max: 1};
	public var leftToRight(default, set):Bool = true;
	public var barCenter(default, null):Float = 0;

	// you might need to change this if you want to use a custom bar
	public var barWidth(default, set):Int = 1;
	public var barHeight(default, set):Int = 1;
	public var barOffset:FlxPoint = new FlxPoint(3, 3);

	public function new(x:Float, y:Float, image:String = 'healthBar', valueFunction:Void->Float = null, boundX:Float = 0, boundY:Float = 1)
	{
		super(x, y);
		
		this.valueFunction = valueFunction;
		setBounds(boundX, boundY);
		
		bg = new FlxSprite().loadGraphic(Paths.image(image));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		barWidth = Std.int(bg.width - 6);
		barHeight = Std.int(bg.height - 6);

		leftBar = new FlxSprite().makeGraphic(Std.int(bg.width), Std.int(bg.height), FlxColor.WHITE);
		//leftBar.color = FlxColor.WHITE;
		leftBar.antialiasing = antialiasing = ClientPrefs.data.antialiasing;

		rightBar = new FlxSprite().makeGraphic(Std.int(bg.width), Std.int(bg.height), FlxColor.WHITE);
		rightBar.color = FlxColor.BLACK;
		rightBar.antialiasing = ClientPrefs.data.antialiasing;

		add(leftBar);
		add(rightBar);
		add(bg);
		regenerateClips();
	}

	/**
	 * How round the ends are: 0 are the usual square ones, 1 half a circle. For the bars of mods that go under a round frame of their
	 * own (a sprite over the bar), whose corners showed past it: `setProperty('healthBar.roundness', 1)`. The engine's plain frame is
	 * made round too, a mod's own picture is left as it is.
	 *
	 * A round frame that's the bar's picture itself ("healthBar.png") needs nothing: the colors never go past it.
	 */
	public var roundness(default, set):Float = 0;

	function set_roundness(value:Float):Float
		return roundness = Math.isNaN(value) ? 0 : FlxMath.bound(value, 0, 1);

	// What the frame's picture was when its shape was read, and what for
	var shape:BarFrameShape = null;
	var shapeGraphic:flixel.graphics.FlxGraphic = null;
	var shapeBox:Array<Int> = [0, 0, 0, 0];

	function updateShape():Void
	{
		if(bg == null || leftBar == null || rightBar == null) return;

		var boxX:Int = Std.int(barOffset.x), boxY:Int = Std.int(barOffset.y);
		if(shapeGraphic != bg.graphic || shapeBox[0] != boxX || shapeBox[1] != boxY || shapeBox[2] != barWidth || shapeBox[3] != barHeight)
		{
			shapeGraphic = bg.graphic;
			shapeBox = [boxX, boxY, barWidth, barHeight];
			if(shape != null) shape.destroy();
			// (one that's animated has no single shape)
			shape = (bg.graphic != null && bg.frames != null && bg.frames.frames.length == 1) ? new BarFrameShape(bg.graphic, boxX, boxY, barWidth, barHeight) : null;
		}

		for (part in [leftBar, rightBar])
		{
			if(part.frame == null) continue;
			var mask = (shape != null && !bgApart && isOverFrame(part)) ? shape.mask : null;
			var own:RoundBarShader = Std.isOfType(part.shader, RoundBarShader) ? cast part.shader : null;
			if(mask == null && roundness <= 0)
			{
				if(own != null) part.shader = null;
				continue;
			}
			if(own == null)
			{
				if(part.shader != null) continue; //(a script's)
				part.shader = own = new RoundBarShader();
			}
			own.setMask(mask);
			own.setBox(part, barOffset.x, barOffset.y, barWidth, barHeight, radiusOf(part));
		}

		var ownFrame:RoundFrameShader = Std.isOfType(bg.shader, RoundFrameShader) ? cast bg.shader : null;
		if(roundness <= 0 || bgApart || shape == null || !shape.plain || bg.frame == null)
		{
			if(ownFrame != null) bg.shader = null;
			return;
		}
		if(ownFrame == null)
		{
			if(bg.shader != null) return;
			bg.shader = ownFrame = new RoundFrameShader();
		}
		var hole:Array<Int> = shape.hole;
		ownFrame.setBox(bg, hole[0], hole[1], hole[2], hole[3], roundness * Math.min(hole[2] * Math.abs(bg.scale.x), hole[3] * Math.abs(bg.scale.y)) / 2);
	}

	inline function radiusOf(part:FlxSprite):Float
		return roundness * Math.min(barWidth * Math.abs(part.scale.x), barHeight * Math.abs(part.scale.y)) / 2;

	// If a part's picture is right over the frame's: scripts move, size and turn them apart
	function isOverFrame(part:FlxSprite):Bool
		return part.frameWidth == bg.frameWidth && part.frameHeight == bg.frameHeight && part.scale.equals(bg.scale) && part.angle == bg.angle
			&& Math.abs(part.x - part.offset.x - bg.x + bg.offset.x) < 1 && Math.abs(part.y - part.offset.y - bg.y + bg.offset.y) < 1;

	override public function draw():Void
	{
		updateShape();
		super.draw();
	}

	override public function destroy():Void
	{
		if(shape != null) shape.destroy();
		shape = null;
		shapeGraphic = null;
		super.destroy();
	}

	public var enabled:Bool = true;
	override function update(elapsed:Float) {
		if(!enabled)
		{
			super.update(elapsed);
			return;
		}

		if(valueFunction != null)
		{
			var value:Null<Float> = FlxMath.remapToRange(FlxMath.bound(valueFunction(), bounds.min, bounds.max), bounds.min, bounds.max, 0, 100);
			percent = (value != null ? value : 0);
		}
		else percent = 0;
		super.update(elapsed);
	}
	
	public function setBounds(min:Float, max:Float)
	{
		bounds.min = min;
		bounds.max = max;
	}

	public function setColors(left:FlxColor = null, right:FlxColor = null)
	{
		if (left != null)
			leftBar.color = left;
		if (right != null)
			rightBar.color = right;
	}

	/**
	 * If a V-Slice script gave the bar its colors: they're kept when a character is changed, like on V-Slice, where the bar's colors
	 * never come from the characters (see `states.PlayState.reloadHealthBarColors()`).
	 */
	public var colorsFromScript:Bool = false;

	/**
	 * FlxBar's colors can be see-through (`createFilledBar(0x00FFFFFF, yellow)`: only the filled part shows, over a frame of the
	 * mod's own). It goes in the picture: the part's `alpha` is the whole bar's, and its `color` has none (that side came out white).
	 */
	function setOpacity(part:FlxSprite, color:FlxColor):Void
	{
		if(part == null) return;
		var old:Int = (part == leftBar) ? leftOpacity : rightOpacity;
		if(color.alpha == old) return;
		if(part == leftBar) leftOpacity = color.alpha;
		else rightOpacity = color.alpha;

		var clip:FlxRect = part.clipRect;
		part.makeGraphic(part.frameWidth, part.frameHeight, FlxColor.fromRGB(255, 255, 255, color.alpha), true);
		part.clipRect = clip;
		part.updateHitbox();
		updateBar();
	}
	var leftOpacity:Int = 255;
	var rightOpacity:Int = 255;

	// How V-Slice scripts color the health bar: FlxBar's function, the "empty" side is the left one here
	public function createFilledBar(empty:FlxColor, fill:FlxColor, showBorder:Bool = false, ?border:FlxColor):Bar
	{
		setColors(empty, fill);
		setOpacity(leftBar, empty);
		setOpacity(rightBar, fill);
		colorsFromScript = true;
		return this;
	}

	// FlxBar's gradient (older Psych versions' bars were FlxBars): each side with its colors, top to bottom like FlxBar does
	public function createGradientBar(empty:Array<FlxColor>, fill:Array<FlxColor>, chunkSize:Int = 1, rotation:Int = 180, showBorder:Bool = false, ?border:FlxColor):Bar
	{
		var width:Int = Std.int(Math.max(1, bg.frameWidth));
		var height:Int = Std.int(Math.max(1, bg.frameHeight));
		if(empty != null && empty.length > 0)
		{
			leftBar.pixels = flixel.util.FlxGradient.createGradientBitmapData(width, height, empty, chunkSize, rotation);
			leftBar.color = FlxColor.WHITE;
		}
		if(fill != null && fill.length > 0)
		{
			rightBar.pixels = flixel.util.FlxGradient.createGradientBitmapData(width, height, fill, chunkSize, rotation);
			rightBar.color = FlxColor.WHITE;
		}
		colorsFromScript = true;
		regenerateClips();
		return this;
	}

	// (FlxBar's: how many steps the bar fills in. This one fills smoothly, the number is only kept)
	public var numDivisions:Int = 100;

	// One side at a time
	public function createColoredEmptyBar(empty:FlxColor, showBorder:Bool = false, ?border:FlxColor):Bar
	{
		setColors(empty, null);
		setOpacity(leftBar, empty);
		colorsFromScript = true;
		return this;
	}

	public function createColoredFilledBar(fill:FlxColor, showBorder:Bool = false, ?border:FlxColor):Bar
	{
		setColors(null, fill);
		setOpacity(rightBar, fill);
		colorsFromScript = true;
		return this;
	}

	/**
	 * On V-Slice the health bar and its frame are two sprites, and scripts move, scale and center them apart: "healthBar" is only the
	 * colored part and "healthBarBG" the frame. Here both are this group, so when a V-Slice script asks for them (see
	 * `funkin.play.PlayState`) the frame comes apart: the bar's place, size and scale become the colored part's, and the colors stop
	 * following the frame. Mods that change the frame for one of their own put it around the bar like that (Sonic.exe's HUD).
	 */
	public var bgApart(default, null):Bool = false;

	static inline final VSLICE_INSET:Int = 4;

	public function separateBg():Void
	{
		if(bgApart || bg == null || leftBar == null || rightBar == null) return;
		bgApart = true;

		// (and under the colors, like V-Slice's healthBarBG at layer 800 under its bar at 801: a frame of a mod's own that's filled in
		// the middle covered them, VS Fliqpy's)
		remove(bg, true);
		insert(0, bg);

		// (the colors 4 pixels inside of the frame and 8 smaller than it, like V-Slice's FlxBar is made from its healthBarBG: the 3 of
		// Psych's bar, now over the frame instead of under it, covered most of its border and looked out of place)
		var frameX:Float = bg.x;
		var frameY:Float = bg.y;
		barOffset.set(VSLICE_INSET, VSLICE_INSET);
		@:bypassAccessor barWidth = Std.int(Math.max(1, bg.width - VSLICE_INSET * 2));
		@:bypassAccessor barHeight = Std.int(Math.max(1, bg.height - VSLICE_INSET * 2));
		@:bypassAccessor x = frameX + barOffset.x;
		@:bypassAccessor y = frameY + barOffset.y;
		regenerateClips();
		var oldScale:FlxPoint = scale;
		scale = new FlxCallbackPoint(function(point:FlxPoint) {
			for (part in [leftBar, rightBar])
				if(part != null) part.scale.copyFrom(point);
		});
		scale.set(leftBar.scale.x, leftBar.scale.y);
		if(oldScale != null) oldScale.destroy();
		updateBar();
	}

	override function set_x(value:Float):Float
	{
		if(!bgApart) return super.set_x(value);
		@:bypassAccessor x = value;
		updateBar();
		return value;
	}

	override function set_y(value:Float):Float
	{
		if(!bgApart) return super.set_y(value);
		@:bypassAccessor y = value;
		updateBar();
		return value;
	}

	override public function setPosition(X:Float = 0, Y:Float = 0):Void
	{
		if(!bgApart)
		{
			super.setPosition(X, Y);
			return;
		}
		@:bypassAccessor x = X;
		@:bypassAccessor y = Y;
		updateBar();
	}

	override function get_width():Float
		return bgApart ? barWidth : super.get_width();

	override function get_height():Float
		return bgApart ? barHeight : super.get_height();

	/**
	 * V-Slice's health bar is one sprite (flixel's FlxBar), the colored part only: scripts size it to fit a frame of their own
	 * (`healthBar.setGraphicSize(w, h)`, VS Fliqpy's HUD). Once the frame is apart (see `separateBg()`) that's the size of the colored
	 * part here too. This group has no picture of its own to size: its parts came out huge, a white block past the frame.
	 */
	override public function setGraphicSize(width:Float = 0, height:Float = 0):Void
	{
		if(!bgApart)
		{
			super.setGraphicSize(width, height);
			return;
		}
		if(width <= 0 && height <= 0) return;
		var newWidth:Int = Std.int(Math.max(1, (width > 0) ? width : barWidth * height / barHeight));
		var newHeight:Int = Std.int(Math.max(1, (height > 0) ? height : barHeight * width / barWidth));

		barOffset.set(0, 0);
		for (part in [leftBar, rightBar])
		{
			if(part == null) continue;
			var color:FlxColor = part.color;
			part.makeGraphic(newWidth, newHeight, FlxColor.fromRGB(255, 255, 255, (part == leftBar) ? leftOpacity : rightOpacity), true);
			part.color = color;
			part.scale.set(1, 1);
			part.updateHitbox();
			part.clipRect = new FlxRect(0, 0, newWidth, newHeight);
		}
		@:bypassAccessor barWidth = newWidth;
		@:bypassAccessor barHeight = newHeight;
		updateBar();
	}

	// (apart from its frame its size is the colored part's already, see setGraphicSize(): a group's own hitbox would move its parts)
	override public function updateHitbox():Void
	{
		if(!bgApart) super.updateHitbox();
	}

	// (V-Slice's health bar is flixel's FlxBar: scripts that change it ask it to draw itself again like that)
	public function updateFilledBar():Void updateBar();

	public function updateBar()
	{
		if(leftBar == null || rightBar == null) return;

		var left:Float = bgApart ? x - barOffset.x : bg.x;
		var top:Float = bgApart ? y - barOffset.y : bg.y;
		leftBar.setPosition(left, top);
		rightBar.setPosition(left, top);

		var leftSize:Float = 0;
		if(leftToRight) leftSize = FlxMath.lerp(0, barWidth, percent / 100);
		else leftSize = FlxMath.lerp(0, barWidth, 1 - percent / 100);

		leftBar.clipRect.width = leftSize;
		leftBar.clipRect.height = barHeight;
		leftBar.clipRect.x = barOffset.x;
		leftBar.clipRect.y = barOffset.y;

		rightBar.clipRect.width = barWidth - leftSize;
		rightBar.clipRect.height = barHeight;
		rightBar.clipRect.x = barOffset.x + leftSize;
		rightBar.clipRect.y = barOffset.y;

		barCenter = leftBar.x + leftSize + barOffset.x;

		// flixel is retarded
		leftBar.clipRect = leftBar.clipRect;
		rightBar.clipRect = rightBar.clipRect;
	}

	public function regenerateClips()
	{
		if(leftBar != null)
		{
			leftBar.setGraphicSize(Std.int(bg.width), Std.int(bg.height));
			leftBar.updateHitbox();
			leftBar.clipRect = new FlxRect(0, 0, Std.int(bg.width), Std.int(bg.height));
		}
		if(rightBar != null)
		{
			rightBar.setGraphicSize(Std.int(bg.width), Std.int(bg.height));
			rightBar.updateHitbox();
			rightBar.clipRect = new FlxRect(0, 0, Std.int(bg.width), Std.int(bg.height));
		}
		updateBar();
	}

	private function set_percent(value:Float)
	{
		var doUpdate:Bool = false;
		if(value != percent) doUpdate = true;
		percent = value;

		if(doUpdate) updateBar();
		return value;
	}

	private function set_leftToRight(value:Bool)
	{
		leftToRight = value;
		updateBar();
		return value;
	}

	private function set_barWidth(value:Int)
	{
		barWidth = value;
		regenerateClips();
		return value;
	}

	private function set_barHeight(value:Int)
	{
		barHeight = value;
		regenerateClips();
		return value;
	}
}