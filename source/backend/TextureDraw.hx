package backend;

import haxe.ds.ObjectMap;
import openfl.Lib;
import openfl.display.BitmapData;
import openfl.display.DisplayObject;
import openfl.display.OpenGLRenderer;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;

/**
 * `BitmapData.draw()` on a picture that's only on the graphics card, for one drawn on every frame. OpenFL's makes a new renderer
 * (with three shaders of its own) on every call: on every frame, that's enough garbage for the garbage collector to stop the game
 * for a moment every second or two (45 ms on its own, 180 ms with a lot of mods' scripts in memory). The renderer of each picture is
 * kept here and used again, the way OpenFL keeps the one of a `cacheAsBitmap`.
 */
@:access(openfl.display.BitmapData)
@:access(openfl.display.DisplayObject)
@:access(openfl.display.OpenGLRenderer)
@:access(openfl.geom.ColorTransform)
class TextureDraw
{
	static var renderers:ObjectMap<BitmapData, OpenGLRenderer> = new ObjectMap();
	static var transform:Matrix = new Matrix();
	static var colors:ColorTransform = new ColorTransform();

	/**
	 * Draws `source` on `target` like `target.draw(source, matrix, colorTransform, null, null, smoothing)`.
	 */
	public static function draw(target:BitmapData, source:DisplayObject, matrix:Matrix, ?colorTransform:ColorTransform, smoothing:Bool = false):Void
	{
		var stage = Lib.current.stage;
		var context = (stage != null) ? stage.context3D : null;
		if(target == null || source == null) return;
		if(target.readable || context == null)
		{
			target.draw(source, matrix, colorTransform, null, null, smoothing);
			return;
		}

		var wasVisible:Bool = source.visible;
		source.visible = true;
		source.__update(false, true);

		transform.copyFrom(source.__renderTransform);
		transform.invert();
		if(matrix != null) transform.concat(matrix);

		colors.__copyFrom(source.__worldColorTransform);
		colors.__invert();
		if(colorTransform != null) colors.__combine(colorTransform);

		if(target.__textureContext == null) target.__textureContext = lime.app.Application.current.window.context;

		var renderer:OpenGLRenderer = renderers.get(target);
		if(renderer == null)
		{
			renderer = new OpenGLRenderer(context, target);
			renderers.set(target, renderer);
		}
		renderer.__allowSmoothing = smoothing;
		renderer.__pixelRatio = #if openfl_disable_hdpi 1 #else stage.window.scale #end;
		renderer.__overrideBlendMode = null;
		renderer.__worldTransform = transform;
		renderer.__worldAlpha = 1 / source.__worldAlpha;
		renderer.__worldColorTransform = colors;
		renderer.__resize(target.width, target.height);

		target.__drawGL(source, renderer);

		source.visible = wasVisible;
	}

	/**
	 * Lets go of the renderer of a picture that's being disposed.
	 */
	public static function forget(target:BitmapData):Void
	{
		if(target != null) renderers.remove(target);
	}
}
