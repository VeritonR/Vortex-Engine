package funkin.play.event;

import funkin.data.song.SongData.SongEventData;

/**
 * V-Slice's "ZoomCamera" event: the engine does it (see `backend.VSliceScripts.runBuiltInEvent()`). Scripts extend it to change it
 * (`super.handleEvent(data)` does the usual thing).
 */
class ZoomCameraSongEvent extends SongEvent
{
	public static final DEFAULT_ZOOM:Float = 1.0;
	public static final DEFAULT_WIDESCREEN_SCALE:Float = 0.0;
	public static final DEFAULT_MODE:String = 'direct';
	public static final DEFAULT_DURATION:Float = 4.0;

	public function new(?_:Dynamic)
	{
		super('ZoomCamera');
	}

	override public function handleEvent(data:SongEventData):Void
	{
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.runBuiltInEvent(data);
		#end
	}

	override public function getTitle():String return 'Zoom Camera';
}
