package funkin.play.event;

import funkin.data.event.SongEventSchema;
import funkin.data.song.SongData.SongEventData;

/**
 * V-Slice 0.9's "BopCameraOnce" event: one bop of the cameras it names, or of the game's and the HUD's. The engine does it (see
 * `backend.VSliceScripts.runBuiltInEvent()`). Scripts extend it to change it (`super.handleEvent(data)` does the usual thing).
 */
class BopCameraOnceSongEvent extends SongEvent
{
	public static final DEFAULT_CAMERAS:Array<String> = ['camGame', 'camHUD'];
	public static final DEFAULT_CAMERA_TITLES:Array<String> = ['Game', 'HUD'];
	public static final DEFAULT_INTENSITY:Float = 1.0;
	public static final INTENSITY_STEP:Float = 0.1;

	public function new(?_:Dynamic)
	{
		super('BopCameraOnce', {processOldEvents: true});
	}

	override public function handleEvent(data:SongEventData):Void
	{
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.runBuiltInEvent(data);
		#end
	}

	override public function getTitle():String return 'Bop Camera Once';

	override public function getEventSchema():Dynamic
	{
		var fields:Array<Dynamic> = [
			for (i => camName in DEFAULT_CAMERAS)
				{name: camName, title: '${DEFAULT_CAMERA_TITLES[i]} Intensity', defaultValue: DEFAULT_INTENSITY, min: 0, step: INTENSITY_STEP, type: 'float', units: 'x'}
		];
		return new SongEventSchema(fields);
	}
}
