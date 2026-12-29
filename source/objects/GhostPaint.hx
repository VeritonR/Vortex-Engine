package objects;

#if flxanimate
import flixel.FlxCamera;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFrame;
import flixel.math.FlxMatrix;
import flixel.math.FlxRect;
import flixel.system.FlxAssets.FlxShader;
import flixel.util.FlxDestroyUtil;
import flxanimate.PsychFlxAnimate;
import openfl.display.BitmapData;
import openfl.geom.ColorTransform;
import openfl.geom.Rectangle;

/**
 * The image of a ghost (the Ghost Notes option) with its character's shader already on it.
 *
 * Many shaders draw the character fully opaque whatever its `alpha` is (V-Slice's light on the edges, a lot of the mods'): a ghost
 * with one was a second whole character that didn't fade. So the shader draws on a texture, and that's what is shown fading.
 */
class GhostPaint
{
	/** Where a texture atlas's ghost is put together first, its own so the character's is left as it is. */
	public var wholeGraphic:FlxGraphic = null;
	public var wholeFrame:FlxFrame = null;

	var graphic:FlxGraphic = null;
	var frame:FlxFrame = null;
	var camera:FlxCamera = null;
	var matrix:FlxMatrix = new FlxMatrix();

	// (used again: making a texture for each double note would be felt on phones. They go with the song)
	static var unused:Array<GhostPaint> = [];
	static var usedOn:flixel.FlxState = null;

	public static function take():GhostPaint
	{
		if(usedOn != FlxG.state)
		{
			for (paint in unused) paint.destroy();
			unused = [];
			usedOn = FlxG.state;
		}
		return (unused.length > 0) ? unused.pop() : new GhostPaint();
	}

	public function putBack():Void
	{
		if(usedOn == FlxG.state) unused.push(this);
		else destroy();
	}

	function new() {}

	/**
	 * That frame as the shader draws it, or null if it couldn't be done.
	 */
	public function paint(source:FlxFrame, shader:FlxShader, antialiasing:Bool):FlxFrame
	{
		if(source == null || source.parent == null) return null;
		var wide:Int = Math.ceil(source.sourceSize.x);
		var tall:Int = Math.ceil(source.sourceSize.y);
		if(wide < 1 || tall < 1 || wide > 4096 || tall > 4096) return null;

		if(graphic == null || graphic.bitmap == null || graphic.width < wide || graphic.height < tall)
		{
			var newWidth:Int = Std.int(Math.max(Math.ceil(wide * 1.25), (graphic != null) ? graphic.width : 0));
			var newHeight:Int = Std.int(Math.max(Math.ceil(tall * 1.25), (graphic != null) ? graphic.height : 0));
			graphic = FlxDestroyUtil.destroy(graphic);
			var target = backend.GpuBitmap.create(newWidth, newHeight);
			if(target == null) return null;
			graphic = FlxGraphic.fromBitmapData(target, false, null, false);
			graphic.persist = true;
			graphic.destroyOnNoUse = false;
			frame = null;
		}
		@:privateAccess
		{
			if(frame == null) frame = new FlxFrame(graphic);
			if(frame.frame == null || frame.frame.width != wide || frame.frame.height != tall)
			{
				frame.frame = new FlxRect(0, 0, wide, tall);
				frame.sourceSize.set(wide, tall);
				frame.cacheFrameMatrix();
			}
		}

		// (V-Slice's light only looks for the edges inside of the character's own frame: here it's this one)
		var light:shaders.DropShadowShader = Std.downcast(shader, shaders.DropShadowShader);
		var bounds:Array<Float> = null;
		if(light != null && source.uv != null)
		{
			bounds = light.getFloatArray('uFrameBounds');
			light.setFloatArray('uFrameBounds', [source.uv.left, source.uv.top, source.uv.right, source.uv.bottom]);
		}

		if(camera == null) camera = new FlxCamera(0, 0, 0, 0, 1);
		@:privateAccess camera.clearDrawStack();
		camera.canvas.graphics.clear();
		source.prepareMatrix(matrix);
		camera.drawPixels(source, null, matrix, new ColorTransform(), null, antialiasing, shader);
		@:privateAccess camera.render();
		var drawn:Bool = @:privateAccess PsychFlxAnimate.renderOn(camera.canvas.graphics, graphic.bitmap, new Rectangle(0, 0, wide, tall));
		@:privateAccess camera.clearDrawStack();
		camera.canvas.graphics.clear();

		if(bounds != null) light.setFloatArray('uFrameBounds', bounds);
		return drawn ? frame : null;
	}

	public function destroy():Void
	{
		frame = null;
		wholeFrame = null;
		graphic = FlxDestroyUtil.destroy(graphic);
		wholeGraphic = FlxDestroyUtil.destroy(wholeGraphic);
		camera = FlxDestroyUtil.destroy(camera);
	}
}

/** The ghost of a character of a spritesheet. */
class SheetGhost extends FlxSprite
{
	var paint:GhostPaint = null;

	override function drawComplex(camera:FlxCamera):Void
	{
		var kept:FlxShader = shader;
		if(kept != null && paint == null) paint = GhostPaint.take();
		var painted:FlxFrame = (kept != null) ? paint.paint(_frame, kept, antialiasing) : null;
		if(painted == null)
		{
			super.drawComplex(camera);
			return;
		}
		shader = null;
		drawFrameComplex(painted, camera);
		shader = kept;
	}

	override function destroy():Void
	{
		if(paint != null) paint.putBack();
		paint = null;
		super.destroy();
	}
}
#end
