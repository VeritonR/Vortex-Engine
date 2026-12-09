package objects;

#if hxvlc
import hxvlc.flixel.FlxVideo;
import lime.app.Event;
import openfl.display.BitmapData;
import openfl.display.Sprite;

/**
 * The video players of older Psych Engine versions, for their mods' HScript (`addHaxeLibrary('FlxVideo', 'hxcodec.flixel')`,
 * `import vlc.MP4Handler;`): hxCodec's `FlxVideo` (Psych 0.7), `VideoHandler` and `MP4Handler` (0.6). It's the video player of now
 * (hxvlc) the way those were used:
 *
 * - The video is over the game from when it's made, the size of the window (scripts hide it with `alpha = 0.001` and draw its
 *   `bitmapData` on a sprite of theirs instead).
 * - `play(path, loop)` starts it (FlxVideo), and `onEndReached` says when it's over; the script takes it away with `dispose()`.
 * - `playVideo(path, loop)` starts it (MP4Handler, VideoHandler): when it's over, or skipped with ENTER or SPACE, it goes away by
 *   itself and `finishCallback` is called.
 */
class LegacyVideo extends Sprite
{
	/**
	 * The hxvlc video that plays it.
	 */
	public var video(default, null):FlxVideo;

	/** MP4Handler and VideoHandler: called once the video is over and gone. */
	public var finishCallback:Void->Void = null;
	/** MP4Handler and VideoHandler: called when the video starts. */
	public var readyCallback:Void->Void = null;
	/** MP4Handler and VideoHandler: ENTER or SPACE ends the video. */
	public var canSkip:Bool = true;
	/** FlxVideo: the video is made the size of the window. */
	public var autoResize:Bool = true;

	public var onEndReached(get, never):Event<Void->Void>;
	public var onOpening(get, never):Event<Void->Void>;
	public var onPlaying(get, never):Event<Void->Void>;
	public var onPaused(get, never):Event<Void->Void>;
	public var onStopped(get, never):Event<Void->Void>;
	public var onTextureSetup(get, never):Event<Void->Void>; //(hxvlc's onVideoFormatSetup)
	public var bitmapData(get, never):BitmapData;
	public var isPlaying(get, never):Bool;
	public var volume(get, set):Float;

	var handlerMode:Bool = false;
	var finished:Bool = false;

	public function new(smoothing:Bool = true)
	{
		super();
		video = new FlxVideo(smoothing);
		addChild(video);
		video.onEndReached.add(function() if(handlerMode) finishVideo());
		video.onPlaying.add(function() if(handlerMode && readyCallback != null) readyCallback());
		FlxG.addChildBelowMouse(this);
	}

	/**
	 * hxCodec 3's: starts the video at that path (looping with `shouldLoop`). 0 when it plays, -1 when it can't.
	 */
	public function play(?location:String, shouldLoop:Bool = false):Int
	{
		if(location == null) return video.play() ? 0 : -1;
		if(!video.load(location, shouldLoop ? ['input-repeat=65535'] : null)) return -1;
		return video.play() ? 0 : -1;
	}

	/**
	 * hxCodec 2's (MP4Handler, VideoHandler): starts the video, which goes away by itself when it's over.
	 */
	public function playVideo(path:String, shouldLoop:Bool = false, ?hardwareAccelerated:Bool, ?pauseMusic:Bool):Void
	{
		handlerMode = true;
		finished = false;
		if(pauseMusic == true && FlxG.sound.music != null) FlxG.sound.music.pause();
		if(!FlxG.signals.postUpdate.has(checkSkip)) FlxG.signals.postUpdate.add(checkSkip);
		if(play(path, shouldLoop) != 0) finishVideo();
	}

	function checkSkip():Void
	{
		if(canSkip && handlerMode && !finished && FlxG.keys != null && (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE)) finishVideo();
	}

	/**
	 * hxCodec 2's: ends the video, takes it away and calls `finishCallback`.
	 */
	public function finishVideo():Void
	{
		if(finished) return;
		finished = true;
		dispose();
		if(finishCallback != null) finishCallback();
	}

	// (hxCodec's did nothing once the video was disposed: scripts pause every video of theirs when the song is paused)
	public function stop():Void if(video != null) video.stop();
	public function pause():Void if(video != null) video.pause();
	public function resume():Void if(video != null) video.resume();
	public function togglePaused():Void if(video != null) video.togglePaused();

	/**
	 * Takes the video off the screen and frees it.
	 */
	public function dispose():Void
	{
		FlxG.signals.postUpdate.remove(checkSkip);
		if(parent != null) parent.removeChild(this);
		if(video != null)
		{
			video.dispose();
			video = null;
		}
	}

	function get_onEndReached() return video.onEndReached;
	function get_onOpening() return video.onOpening;
	function get_onPlaying() return video.onPlaying;
	function get_onPaused() return video.onPaused;
	function get_onStopped() return video.onStopped;
	function get_onTextureSetup() return video.onVideoFormatSetup;
	function get_bitmapData():BitmapData return (video != null) ? video.bitmapData : null;
	function get_isPlaying():Bool return video != null && video.isPlaying;
	function get_volume():Float return (video != null) ? video.volumeAdjust : 1;

	// (hxCodec's went from 0 to 100, hxvlc's is a part of the game's volume)
	function set_volume(value:Float):Float
	{
		if(video != null) video.volumeAdjust = (value > 1) ? value / 100 : value;
		return value;
	}
}
#end
