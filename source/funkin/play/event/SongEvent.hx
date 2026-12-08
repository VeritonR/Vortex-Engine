package funkin.play.event;

import funkin.data.song.SongData.SongEventData;

/**
 * What V-Slice song event scripts extend: `handleEvent()` runs when an event with its id comes up on the chart.
 */
class SongEvent extends funkin.modding.ScriptedBase
{
	// What V-Slice's own events use for the easing of their tweens, which the ones of mods are copied from
	public static var DEFAULT_EASE:String = 'linear';
	public static var DEFAULT_EASE_DIR:String = 'In';
	public static var EASE_TYPE_DIR_REGEX:EReg = ~/(In|Out|InOut)$/i;

	public var id:String;
	public var processOldEvents:Bool = false;

	/**
	 * How much later than its place on the chart an event of this kind happens (0.9), in ms and in steps. Negative is earlier.
	 */
	public var activationOffsetMs:Float = 0.0;
	public var activationOffsetSteps:Float = 0.0;

	public function new(id:String, ?params:Dynamic)
	{
		this.id = id;
		if(params != null && params.processOldEvents == true) processOldEvents = true;
		if(params != null && params.activationOffsetMs != null) activationOffsetMs = params.activationOffsetMs;
		if(params != null && params.activationOffsetSteps != null) activationOffsetSteps = params.activationOffsetSteps;
	}

	/**
	 * When an event of this kind happens, in ms of the song (0.9): its place plus `activationOffsetSteps` and `activationOffsetMs`.
	 */
	public function calculateActivationTime(data:SongEventData, ?conductor:Dynamic):Float
	{
		if(activationOffsetMs == 0 && activationOffsetSteps == 0) return data.time;
		var counter:funkin.Conductor = Std.isOfType(conductor, funkin.Conductor) ? conductor : funkin.Conductor.instance;
		return counter.getStepTimeInMs(data.getStepTime(counter) + activationOffsetSteps) + activationOffsetMs;
	}

	public function handleEvent(data:SongEventData):Void {}

	public function getEventSchema():Dynamic
	{
		return null;
	}

	public function getIconPath():String
	{
		return 'ui/chart-editor/events/default';
	}

	public function getTitle():String
	{
		return id;
	}

	public function toString():String
	{
		return 'SongEvent($id)';
	}
}
