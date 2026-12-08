package funkin.play.event;

import funkin.data.event.SongEventSchema;
import funkin.data.song.SongData.SongEventData;

/**
 * V-Slice 0.9's "RenderDistance" event: how long before their time the notes of a strumline come in (in ms), or back to the usual.
 * The engine does it (see `backend.VSliceScripts.runBuiltInEvent()`).
 */
class RenderDistanceEvent extends SongEvent
{
	public static final DEFAULT_DISTANCE:Float = 1000;
	public static final DEFAULT_STRUMLINE:String = 'both';

	public function new(?_:Dynamic)
	{
		super('RenderDistance', {processOldEvents: true});
	}

	override public function handleEvent(data:SongEventData):Void
	{
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.runBuiltInEvent(data);
		#end
	}

	override public function getTitle():String return 'Render Distance';

	override public function getEventSchema():Dynamic
	{
		var fields:Array<Dynamic> = [
			{name: 'distance', title: 'Distance', defaultValue: DEFAULT_DISTANCE, min: 0, step: 50, type: 'float', units: 'ms'},
			{name: 'useDefault', title: 'Use Default', defaultValue: false, type: 'bool'},
			{name: 'strumline', title: 'Target Strumline', defaultValue: DEFAULT_STRUMLINE, type: 'enum', keys: ['Both' => 'both', 'Player' => 'player', 'Opponent' => 'opponent']}
		];
		return new SongEventSchema(fields);
	}
}
