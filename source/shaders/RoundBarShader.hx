package shaders;

import flixel.graphics.FlxGraphic;
import flixel.math.FlxPoint;
import flixel.system.FlxAssets.FlxShader;
import openfl.display.BitmapData;

/**
 * The shape of a bar (see `objects.Bar`): its colors with round ends, and only where its frame's drawing doesn't leave them outside.
 */
class RoundBarShader extends FlxShader
{
	@:glFragmentSource('
		#pragma header

		uniform vec4 uFrame; // where the picture is on its texture: left, top, right, bottom
		uniform vec2 uSize; // its size, in pixels
		uniform vec4 uBox; // the part of it that is seen: x, y, width, height
		uniform float uRadius; // of its corners
		uniform sampler2D uMask; // black where nothing is drawn

		void main()
		{
			vec2 place = (openfl_TextureCoordv - uFrame.xy) / (uFrame.zw - uFrame.xy);
			vec2 fromCenter = abs(place * uSize - uBox.xy - uBox.zw * 0.5) - uBox.zw * 0.5 + uRadius;
			float distance = length(max(fromCenter, 0.0)) + min(max(fromCenter.x, fromCenter.y), 0.0) - uRadius;
			float shown = (uRadius > 0.0) ? clamp(0.5 - distance, 0.0, 1.0) : 1.0;
			gl_FragColor = flixel_texture2D(bitmap, openfl_TextureCoordv) * shown * texture2D(uMask, place).r;
		}
	')
	public function new()
	{
		super();
		uFrame.value = [0, 0, 1, 1];
		uSize.value = [1, 1];
		uBox.value = [0, 0, 1, 1];
		uRadius.value = [0];
		uMask.input = noMask();
		uMask.filter = LINEAR;
	}

	static var white:BitmapData = null;
	static function noMask():BitmapData
	{
		if(white == null) white = new BitmapData(1, 1, false, 0xFFFFFFFF);
		return white;
	}

	public function setMask(mask:BitmapData):Void
		uMask.input = (mask != null) ? mask : noMask();

	/** Where the sprite's picture is, and the box seen of it (in the picture's pixels, before the sprite's scale). */
	public function setBox(sprite:FlxSprite, x:Float, y:Float, width:Float, height:Float, radius:Float):Void
	{
		var uv = sprite.frame.uv;
		var scaleX:Float = Math.abs(sprite.scale.x), scaleY:Float = Math.abs(sprite.scale.y);
		uFrame.value[0] = uv.left;
		uFrame.value[1] = uv.top;
		uFrame.value[2] = uv.right;
		uFrame.value[3] = uv.bottom;
		uSize.value[0] = sprite.frameWidth * scaleX;
		uSize.value[1] = sprite.frameHeight * scaleY;
		uBox.value[0] = x * scaleX;
		uBox.value[1] = y * scaleY;
		uBox.value[2] = width * scaleX;
		uBox.value[3] = height * scaleY;
		uRadius.value[0] = radius;
	}
}

/**
 * A plain frame (a rectangle with a hole, the engine's) with round ends too, around the colors: its corners outside are cut, and
 * the ones the round colors leave empty inside get the frame's own color.
 */
class RoundFrameShader extends FlxShader
{
	@:glFragmentSource('
		#pragma header

		uniform vec4 uFrame;
		uniform vec2 uSize;
		uniform vec4 uBox; // the hole
		uniform float uRadius; // of the hole
		uniform float uOuterRadius;
		uniform vec2 uColorAt; // a spot of the border

		float roundBox(vec2 point, vec4 box, float radius)
		{
			vec2 fromCenter = abs(point - box.xy - box.zw * 0.5) - box.zw * 0.5 + radius;
			return length(max(fromCenter, 0.0)) + min(max(fromCenter.x, fromCenter.y), 0.0) - radius;
		}

		void main()
		{
			vec2 place = (openfl_TextureCoordv - uFrame.xy) / (uFrame.zw - uFrame.xy) * uSize;
			float shown = clamp(0.5 - roundBox(place, vec4(0.0, 0.0, uSize), uOuterRadius), 0.0, 1.0);
			float border = clamp(0.5 + roundBox(place, uBox, uRadius), 0.0, 1.0);
			vec4 own = flixel_texture2D(bitmap, openfl_TextureCoordv);
			vec4 edge = flixel_texture2D(bitmap, uFrame.xy + uColorAt * (uFrame.zw - uFrame.xy));
			gl_FragColor = (own + edge * (1.0 - own.a) * border) * shown;
		}
	')
	public function new()
	{
		super();
		uFrame.value = [0, 0, 1, 1];
		uSize.value = [1, 1];
		uBox.value = [0, 0, 1, 1];
		uRadius.value = [0];
		uOuterRadius.value = [0];
		uColorAt.value = [0, 0.5];
	}

	public function setBox(sprite:FlxSprite, x:Float, y:Float, width:Float, height:Float, radius:Float):Void
	{
		var uv = sprite.frame.uv;
		var scaleX:Float = Math.abs(sprite.scale.x), scaleY:Float = Math.abs(sprite.scale.y);
		var fullW:Float = sprite.frameWidth * scaleX, fullH:Float = sprite.frameHeight * scaleY;
		uFrame.value[0] = uv.left;
		uFrame.value[1] = uv.top;
		uFrame.value[2] = uv.right;
		uFrame.value[3] = uv.bottom;
		uSize.value[0] = fullW;
		uSize.value[1] = fullH;
		uBox.value[0] = x * scaleX;
		uBox.value[1] = y * scaleY;
		uBox.value[2] = width * scaleX;
		uBox.value[3] = height * scaleY;
		uRadius.value[0] = radius;
		uOuterRadius.value[0] = Math.min(Math.min(fullW, fullH) / 2, radius + Math.min(x * scaleX, y * scaleY));
		uColorAt.value[0] = x * 0.5 / sprite.frameWidth;
	}
}

/**
 * What a bar's frame leaves outside of itself: the see-through pixels that reach the picture's border.
 */
class BarFrameShape
{
	/** Black outside, white elsewhere. Null when the frame doesn't cut anything (or isn't closed, so there's no telling). */
	public var mask(default, null):BitmapData = null;

	/** If it's a rectangle, with nothing past its sides. */
	public var plain(default, null):Bool = false;

	/** The see-through part in the middle of a plain one: x, y, width and height (its border covers a bit of the colors). */
	public var hole(default, null):Array<Int> = null;

	// Colors cut by more than this aren't corners past the frame: they're meant to be there
	static inline final MOST_CUT:Float = 0.2;

	public function new(graphic:FlxGraphic, boxX:Int, boxY:Int, boxWidth:Int, boxHeight:Int)
	{
		var pixels:BitmapData = Paths.readablePixels(graphic);
		if(pixels == null || pixels.image == null) return;

		var width:Int = pixels.width, height:Int = pixels.height;
		if(width < 3 || height < 3 || width * height > 1000000) return;
		var alpha:Array<Int> = [for (y in 0...height) for (x in 0...width) pixels.getPixel32(x, y) >>> 24];
		var outside:Array<Bool> = [for (i in 0...alpha.length) false];
		var pending:Array<Int> = [];
		inline function reach(x:Int, y:Int):Void
		{
			var i:Int = y * width + x;
			if(!outside[i] && alpha[i] < 128)
			{
				outside[i] = true;
				pending.push(i);
			}
		}
		for (x in 0...width)
		{
			reach(x, 0);
			reach(x, height - 1);
		}
		for (y in 0...height)
		{
			reach(0, y);
			reach(width - 1, y);
		}

		plain = true;
		while(pending.length > 0)
		{
			var i:Int = pending.pop();
			var x:Int = i % width, y:Int = Std.int(i / width);
			// (a line of pixels at its sides is only how it was saved)
			if(x > 0 && y > 0 && x < width - 1 && y < height - 1) plain = false;
			if(x > 0) reach(x - 1, y);
			if(x < width - 1) reach(x + 1, y);
			if(y > 0) reach(x, y - 1);
			if(y < height - 1) reach(x, y + 1);
		}
		var middleX:Int = Std.int(width / 2), middleY:Int = Std.int(height / 2);
		if(outside[middleY * width + middleX]) plain = false;
		if(plain)
		{
			// (the soft pixels of the border's inside count as border)
			inline function open(x:Int, y:Int):Bool
				return x >= 0 && y >= 0 && x < width && y < height && alpha[y * width + x] < 64;
			var left:Int = middleX, right:Int = middleX, top:Int = middleY, bottom:Int = middleY;
			while(open(left - 1, middleY)) left--;
			while(open(right + 1, middleY)) right++;
			while(open(middleX, top - 1)) top--;
			while(open(middleX, bottom + 1)) bottom++;
			hole = [left, top, right - left + 1, bottom - top + 1];
		}
		if(plain || outside[middleY * width + middleX]) return;

		var cut:Int = 0;
		for (y in Std.int(Math.max(0, boxY))...Std.int(Math.min(height, boxY + boxHeight)))
			for (x in Std.int(Math.max(0, boxX))...Std.int(Math.min(width, boxX + boxWidth)))
				if(outside[y * width + x]) cut++;
		if(cut == 0 || cut > boxWidth * boxHeight * MOST_CUT) return;

		mask = new BitmapData(width, height, false, 0xFFFFFFFF);
		for (y in 0...height)
			for (x in 0...width)
			{
				var i:Int = y * width + x;
				// (the frame's own soft edge too: the color would show through it)
				var out:Bool = outside[i] || (alpha[i] >= 128 && alpha[i] < 255 && ((x > 0 && outside[i - 1]) || (x < width - 1 && outside[i + 1])
					|| (y > 0 && outside[i - width]) || (y < height - 1 && outside[i + width])));
				if(out) mask.setPixel(x, y, 0);
			}
	}

	public function destroy():Void
	{
		if(mask != null) mask.dispose();
		mask = null;
	}
}
