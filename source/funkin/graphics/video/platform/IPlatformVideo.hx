package funkin.graphics.video.platform;

/**
 * V-Slice 0.9's video of a cutscene (`Cutscene.createPlatformVideo()`): on computers and phones it's a `NativeVideo`.
 */
interface IPlatformVideo
{
	public function loadAsset(assetPath:Dynamic, finishCallback:Void->Void):Bool;
	public function startPlayback():Void;
	public function restartPlayback():Void;
	public function pausePlayback():Void;
	public function resumePlayback():Void;
	public function hideBitmap():Void;
	public function showBitmap():Void;
}
