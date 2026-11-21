package backend;

import flixel.graphics.FlxGraphic;
import flixel.graphics.tile.FlxDrawTrianglesItem;
import flixel.system.FlxAssets.FlxShader;
import openfl.display.BlendMode;

/**
 * The HUD's camera of a song. The long notes are on a camera of their own (`PlayState.camSus`, for the Sustain Wiggle's effect,
 * which goes on a whole camera) right under it, and what the HUD has under the notes would end up over them: a mod's lava rising
 * behind the notes covered their long notes. So what's drawn on the HUD before the notes (`drawInto` set, until the song's layer
 * of notes takes it back) goes on another camera under the long notes', made to look like this one (`PlayState.camHUDUnder`):
 * everything is in the same order as if it all was on one camera, like Psych has it.
 *
 * Scripts still have this one as the HUD's: what they do to it (zoom, angle, alpha, shaders...) is done to the other one too.
 */
class HudCamera extends FlxCamera
{
	/**
	 * The camera what's drawn on this one goes on instead, null for this one.
	 */
	public var drawInto:FlxCamera = null;

	@:noCompletion
	override public function startQuadBatch(graphic:FlxGraphic, colored:Bool, hasColorOffsets:Bool = false, ?blend:BlendMode, smooth:Bool = false, ?shader:FlxShader)
	{
		if(drawInto != null && drawInto != this && drawInto.exists) return drawInto.startQuadBatch(graphic, colored, hasColorOffsets, blend, smooth, shader);
		return super.startQuadBatch(graphic, colored, hasColorOffsets, blend, smooth, shader);
	}

	@:noCompletion
	override public function startTrianglesBatch(graphic:FlxGraphic, smoothing:Bool = false, isColored:Bool = false, ?blend:BlendMode, ?hasColorOffsets:Bool, ?shader:FlxShader):FlxDrawTrianglesItem
	{
		if(drawInto != null && drawInto != this && drawInto.exists) return drawInto.startTrianglesBatch(graphic, smoothing, isColored, blend, hasColorOffsets, shader);
		return super.startTrianglesBatch(graphic, smoothing, isColored, blend, hasColorOffsets, shader);
	}

	@:noCompletion
	override public function getNewDrawTrianglesItem(graphic:FlxGraphic, smoothing:Bool = false, isColored:Bool = false, ?blend:BlendMode, ?hasColorOffsets:Bool, ?shader:FlxShader):FlxDrawTrianglesItem
	{
		if(drawInto != null && drawInto != this && drawInto.exists) return drawInto.getNewDrawTrianglesItem(graphic, smoothing, isColored, blend, hasColorOffsets, shader);
		return super.getNewDrawTrianglesItem(graphic, smoothing, isColored, blend, hasColorOffsets, shader);
	}
}

/**
 * Put on the song's state right before its notes: from there on what's drawn on the HUD's camera is drawn on it again.
 */
class HudLayerMark extends flixel.FlxBasic
{
	public var hud:HudCamera;

	public function new(hud:HudCamera)
	{
		super();
		this.hud = hud;
		active = false;
	}

	override function draw():Void
	{
		if(hud != null) hud.drawInto = null;
	}
}
