package funkin.modding.compat;

import flixel.util.FlxSignal;

/**
 * V-Slice 0.9's place for the video cutscenes of 0.8 (`VideoCutscene.play(Paths.video('name'))`), which the mods made for 0.8 and
 * compiled for 0.9 call: it's the engine's `funkin.play.cutscene.VideoCutscene`, the one of 0.8 here.
 */
class VideoCutscene
{
	public static var onVideoStarted(get, never):FlxSignal;
	static function get_onVideoStarted():FlxSignal return funkin.play.cutscene.VideoCutscene.onVideoStarted;
	public static var onVideoPaused(get, never):FlxSignal;
	static function get_onVideoPaused():FlxSignal return funkin.play.cutscene.VideoCutscene.onVideoPaused;
	public static var onVideoResumed(get, never):FlxSignal;
	static function get_onVideoResumed():FlxSignal return funkin.play.cutscene.VideoCutscene.onVideoResumed;
	public static var onVideoRestarted(get, never):FlxSignal;
	static function get_onVideoRestarted():FlxSignal return funkin.play.cutscene.VideoCutscene.onVideoRestarted;
	public static var onVideoEnded(get, never):FlxSignal;
	static function get_onVideoEnded():FlxSignal return funkin.play.cutscene.VideoCutscene.onVideoEnded;

	/**
	 * @param cutsceneType 	STARTING (the default: the countdown comes after it), MIDSONG or ENDING (the song ends with it): 0.9's
	 * 						`OldCutsceneType`, or its name.
	 */
	public static function play(assetPath:Dynamic, ?cutsceneType:Dynamic):Void
		funkin.play.cutscene.VideoCutscene.play(assetPath, (cutsceneType != null) ? Std.string(cutsceneType) : null);

	public static function isPlaying():Bool return funkin.play.cutscene.VideoCutscene.isPlaying();
	public static function restartVideo():Void funkin.play.cutscene.VideoCutscene.restartVideo();
	public static function pauseVideo():Void funkin.play.cutscene.VideoCutscene.pauseVideo();
	public static function resumeVideo():Void funkin.play.cutscene.VideoCutscene.resumeVideo();
	public static function hideVideo():Void funkin.play.cutscene.VideoCutscene.hideVideo();
	public static function showVideo():Void funkin.play.cutscene.VideoCutscene.showVideo();
	public static function finishVideo(transitionTime:Float = 0.5):Void funkin.play.cutscene.VideoCutscene.finishVideo(transitionTime);
	public static function destroyVideo():Void funkin.play.cutscene.VideoCutscene.destroyVideo();
}
