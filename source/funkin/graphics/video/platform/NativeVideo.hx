package funkin.graphics.video.platform;

#if hxvlc
/**
 * V-Slice 0.9's video sprite of a cutscene (ported from its `NativeVideo`): loaded from where the engine finds videos (the mod's
 * `videos` folder, or the path 0.9 gives it), made to fit the screen when it opens, and told to the cutscene when it ends.
 */
class NativeVideo extends FunkinVideoSprite implements IPlatformVideo
{
	public function loadAsset(assetPath:Dynamic, finishCallback:Void->Void):Bool
	{
		zIndex = 0;

		var file:String = Paths.video(@:privateAccess funkin.play.cutscene.VideoCutscene.getKey(assetPath));
		#if sys
		if(file == null || !sys.FileSystem.exists(file)) return false;
		#end
		if(bitmap == null || !load(file)) return false;

		bitmap.onVideoFormatSetup.add(function()
		{
			if(bitmap == null || bitmap.bitmapData == null) return;
			var scale:Float = Math.min(FlxG.width / bitmap.bitmapData.width, FlxG.height / bitmap.bitmapData.height);
			setGraphicSize(bitmap.bitmapData.width * scale, bitmap.bitmapData.height * scale);
			updateHitbox();
			screenCenter();
		});
		if(finishCallback != null)
		{
			// (one that can't be played is over: the cutscene goes on)
			bitmap.onEncounteredError.add(function(message:String)
			{
				trace('Error playing the video "$file": $message');
				finishCallback();
			});
			bitmap.onEndReached.add(finishCallback);
		}
		return true;
	}

	public function startPlayback():Void
	{
		if(bitmap == null) return;
		play();
		showBitmap();
	}

	public function restartPlayback():Void
	{
		if(bitmap == null) return;
		bitmap.time = haxe.Int64.ofInt(0);
		resume();
	}

	public function pausePlayback():Void
	{
		if(bitmap != null) pause();
	}

	public function resumePlayback():Void
	{
		if(bitmap != null) resume();
	}

	public function hideBitmap():Void
	{
		if(bitmap != null) visible = false;
	}

	public function showBitmap():Void
	{
		if(bitmap != null) visible = true;
	}
}
#end
