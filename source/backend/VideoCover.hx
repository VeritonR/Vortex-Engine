package backend;

import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import objects.VideoSprite;
#if VIDEOS_ALLOWED
import hxvlc.flixel.FlxVideoSprite;
import hxvlc.openfl.Video;
#end

/**
 * While a video covers the whole screen, what's on the cameras behind it isn't drawn: the stage, its characters and the HUD, with
 * their shaders, were all drawn on every frame for nobody to see. Everything is still updated, and the scripts can't tell.
 *
 * Used by PlayState when it's drawn.
 */
@:access(flixel.FlxCamera)
class VideoCover
{
	// (what's behind is still drawn for a moment: the first time an image is drawn it goes to the graphics card, and that would
	// happen all at once when the video ends)
	static inline final WAIT:Int = 20;
	/** Pictures a second of the game while there's only a video to see. */
	static inline final FRAMERATE:Int = 60;

	/** While a song with something left out is being drawn. */
	public static var drawing(default, null):Bool = false;

	var frames:Int = 0;
	var hidden:Array<FlxCamera> = [];
	var offScreen:Array<FlxCamera> = [];

	public function new() {}

	/**
	 * Before drawing: the cameras that can't be seen are turned off.
	 * @param cutscene  If the video is a cutscene (there's no song being played under it).
	 */
	public function begin(state:FlxTypedGroup<FlxBasic>, cutscene:Bool):Void
	{
		#if VIDEOS_ALLOWED
		var top:Int = (Video.alive > 0) ? topCamera(state) : -1;
		if(top < 1)
		{
			if(frames > 0) stop();
			return;
		}
		if(++frames <= WAIT) return;

		ClientPrefs.limitFramerate(cutscene ? FRAMERATE : 0);
		for (i in 0...top)
		{
			var camera:FlxCamera = FlxG.cameras.list[i];
			if(camera == null || !camera.visible) continue;
			camera.visible = false;
			hidden.push(camera);
		}
		drawing = true;
		#end
	}

	/**
	 * After drawing: they're on again for the scripts. Only their pictures, which are empty, stay off the screen.
	 */
	public function end():Void
	{
		drawing = false;
		if(hidden.length < 1) return;
		for (camera in hidden)
		{
			if(camera.flashSprite == null) continue;
			camera.visible = true;
			camera.flashSprite.visible = false;
			if(!offScreen.contains(camera)) offScreen.push(camera);
		}
		hidden.resize(0);
	}

	/**
	 * There's no video over the screen anymore.
	 */
	public function stop():Void
	{
		frames = 0;
		ClientPrefs.limitFramerate(0);
		for (camera in offScreen)
			if(camera.flashSprite != null) camera.flashSprite.visible = camera.visible;
		offScreen.resize(0);
	}

	#if VIDEOS_ALLOWED
	/**
	 * The place on the list of the highest camera a video covers, -1 without one.
	 */
	static function topCamera(state:FlxTypedGroup<FlxBasic>):Int
	{
		var top:Int = -1;
		for (member in state.members)
		{
			if(member == null || !member.exists || !member.visible) continue;
			var video:FlxSprite = null;
			if(Std.isOfType(member, VideoSprite))
			{
				// (its black background covers the screen by itself)
				var player:VideoSprite = cast member;
				if(player.cover != null && player.cover.exists && player.cover.visible && player.cover.alpha >= 1) video = player.cover;
				else video = player.videoSprite;
				if(player.alpha < 1) continue;
			}
			else if(Std.isOfType(member, FlxVideoSprite)) video = cast member;
			if(video == null || !video.exists || !video.visible || !opaque(video)) continue;

			for (camera in video.getCameras())
			{
				var index:Int = FlxG.cameras.list.indexOf(camera);
				if(index > top && fills(camera) && covers(video, camera)) top = index;
			}
		}
		return top;
	}

	static function opaque(sprite:FlxSprite):Bool
	{
		if(sprite.alpha < 1 || sprite.shader != null || sprite.angle % 360 != 0) return false;
		if(sprite.blend != null && sprite.blend != openfl.display.BlendMode.NORMAL) return false;
		if(sprite.clipRect != null) return false;
		if(!Std.isOfType(sprite, FlxVideoSprite)) return true;
		var player:FlxVideoSprite = cast sprite;
		return player.bitmap != null && player.bitmap.shown;
	}

	// (a camera that's moved, turned, made smaller, see-through or shaking lets what's behind it be seen)
	static function fills(camera:FlxCamera):Bool
	{
		return camera != null && camera.exists && camera.visible && camera.alpha >= 1 && camera.angle % 360 == 0 && camera.zoom >= 1
			&& (camera.filters == null || camera.filters.length < 1) && camera._fxShakeDuration <= 0
			&& camera.x <= 0 && camera.y <= 0 && camera.x + camera.width >= FlxG.width && camera.y + camera.height >= FlxG.height;
	}

	static var bounds:flixel.math.FlxRect = flixel.math.FlxRect.get();
	static function covers(sprite:FlxSprite, camera:FlxCamera):Bool
	{
		sprite.getScreenBounds(bounds, camera);
		// (the part of the camera its zoom shows)
		var sideX:Float = (camera.width - camera.width / camera.zoom) / 2;
		var sideY:Float = (camera.height - camera.height / camera.zoom) / 2;
		return bounds.x <= sideX + 1 && bounds.y <= sideY + 1 && bounds.right >= camera.width - sideX - 1 && bounds.bottom >= camera.height - sideY - 1;
	}
	#end
}
