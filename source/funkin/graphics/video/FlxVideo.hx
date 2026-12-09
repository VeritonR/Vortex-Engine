package funkin.graphics.video;

#if hxvlc
/**
 * V-Slice's FlxVideo: a video that starts playing when it's made (`new FlxVideo(Paths.videos('thing'))`), with `finishCallback` called
 * when it ends. Here it's the engine's video sprite (`FunkinVideoSprite`, which scripts also get), sized to the screen.
 */
class FlxVideo extends FunkinVideoSprite
{
	/**
	 * Called when the video ends, or when `finishVideo()` ends it.
	 */
	public var finishCallback:Null<Void->Void> = null;

	var finished:Bool = false;

	public function new(videoPath:String)
	{
		super(0, 0);
		if(bitmap != null)
		{
			bitmap.onVideoFormatSetup.add(function()
			{
				if(bitmap == null || bitmap.bitmapData == null) return;
				setGraphicSize(FlxG.width, FlxG.height);
				updateHitbox();
				screenCenter();
			});
			bitmap.onEndReached.add(finishVideo);
		}
		if(videoPath != null && load(videoPath)) play();
	}

	public function pauseVideo():Void pause();
	public function resumeVideo():Void resume();

	/**
	 * Back to the start of the video.
	 */
	public function restartVideo():Void
	{
		if(bitmap != null) bitmap.time = 0;
	}

	/**
	 * Ends the video: it stops and `finishCallback` is called.
	 */
	public function finishVideo():Void
	{
		if(finished) return;
		finished = true;
		stop();
		if(finishCallback != null) finishCallback();
	}

	// (V-Slice's is told the video's size this way, the library here does it by itself)
	public function onClientMetaData(metaData:Dynamic):Void {}
}
#end
