package backend;

import flixel.FlxBasic;
import flixel.graphics.FlxGraphic;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup;
import openfl.display.Shader;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;

/**
 * What a song has when it's done loading, made ready for the graphics card then instead of on the frame it's first drawn: its
 * shaders compiled (shaders.ShaderCompile) and its images sent to the graphics card. Both happen by themselves the first time
 * something is drawn, and a phone takes long to do them (a big image is tens of milliseconds to send, a shader tens to hundreds to
 * compile): something a mod made hidden and shows later (an image that jumps out, an effect on a drop) froze the song right there.
 *
 * Everything in the state counts (inside its groups too, hidden or not), the effects on its cameras, the notes still to come, and
 * every image the song loaded.
 * What's drawn at the start was made ready on its first frame anyway: now that's while the song loads.
 */
class SceneWarmup
{
	public static function song(state:flixel.FlxState, ?notes:Array<FlxSprite>):Void
	{
		if (state == null || FlxG.stage == null || FlxG.stage.context3D == null || !lime.system.ThreadPool.isMainThread()) return;
		var warmup = new SceneWarmup();
		warmup.inGroup(state);
		if (notes != null) for (note in notes) warmup.inObject(note);
		for (camera in FlxG.cameras.list) if (camera != null) warmup.inFilters(camera.filters);
		@:privateAccess if (FlxG.game != null) warmup.inFilters(FlxG.game._filters);
		// and the images the song loaded that nothing shows yet: the countdown's, the ratings', the characters and stages it changes to
		// later, what a script loaded ahead of time to show at some point (`precacheImage`). Loading them ahead was meant to keep the
		// song from stopping there, and on a phone it still stopped to send them to the graphics card
		for (key in Paths.localTrackedAssets) warmup.image(Paths.currentTrackedAssets.get(key));
	}

	var seenShaders:Map<Shader, Bool> = new Map();
	var seenGraphics:Map<FlxGraphic, Bool> = new Map();
	var seenFrames:Map<flixel.graphics.frames.FlxFramesCollection, Bool> = new Map();

	function new() {}

	function inGroup(group:FlxTypedGroup<Dynamic>):Void
	{
		if (group == null || group.members == null) return;
		for (member in group.members) inObject(member);
	}

	function inObject(object:FlxBasic):Void
	{
		if (object == null || !object.exists) return;
		var sprite:FlxSprite = Std.downcast(object, FlxSprite);
		if (sprite != null)
		{
			compile(sprite.shader);
			images(sprite);
			var spriteGroup:FlxTypedSpriteGroup<Dynamic> = Std.downcast(sprite, FlxTypedSpriteGroup);
			if (spriteGroup != null && spriteGroup.members != null) for (member in spriteGroup.members) inObject(member);
			return;
		}
		var group:FlxTypedGroup<Dynamic> = Std.downcast(object, FlxTypedGroup);
		if (group != null) inGroup(group);
	}

	function inFilters(filters:Array<BitmapFilter>):Void
	{
		if (filters == null) return;
		for (filter in filters)
		{
			var shaderFilter:ShaderFilter = Std.downcast(filter, ShaderFilter);
			if (shaderFilter != null) compile(shaderFilter.shader);
		}
	}

	function compile(shader:Shader):Void
	{
		if (shader == null || seenShaders.exists(shader)) return;
		seenShaders.set(shader, true);
		shaders.ShaderCompile.now(shader);
	}

	// The images a sprite is drawn from: its own, or the ones of its frames (a character's can come from several)
	function images(sprite:FlxSprite):Void
	{
		image(sprite.graphic);

		var frames = sprite.frames;

		if(frames == null || seenFrames.exists(frames))
			return;

		seenFrames.set(frames, true);

		image(frames.parent);

		if(frames.frames != null)
		{
			for(frame in frames.frames)
			{
				if(frame != null && frame.parent != frames.parent)
					image(frame.parent);
			}
		}
	}

	@:access(openfl.display.BitmapData)
	function image(graphic:FlxGraphic):Void
	{
		if (graphic == null || seenGraphics.exists(graphic)) return;
		seenGraphics.set(graphic, true);
		var bitmap = graphic.bitmap;
		// (only one with its pixels still here and not on the graphics card yet, or changed since)
		if (bitmap == null || !bitmap.__isValid || bitmap.image == null) return;
		if (bitmap.__texture != null && bitmap.__textureVersion >= bitmap.image.version) return;
		try
		{
			bitmap.getTexture(FlxG.stage.context3D);
		}
		catch (e:Dynamic) {}
	}
}
