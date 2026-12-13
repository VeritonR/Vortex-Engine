package backend;

import backend.Song;
import objects.Note;

typedef BPMChangeEvent =
{
	var stepTime:Int;
	var songTime:Float;
	var bpm:Float;
	@:optional var stepCrochet:Float;
}

class Conductor
{
	public static var bpm(default, set):Float = 100;
	public static var crochet:Float = ((60 / bpm) * 1000); // beats in milliseconds
	public static var stepCrochet:Float = crochet / 4; // steps in milliseconds
	public static var songPosition:Float = 0;
	public static var offset:Float = 0;

	//public static var safeFrames:Int = 10;
	public static var safeZoneOffset:Float = 0; // is calculated in create(), is safeFrames in milliseconds

	public static var bpmChangeMap:Array<BPMChangeEvent> = [];

	public static function judgeNote(arr:Array<Rating>, diff:Float=0):Rating // die
	{
		var data:Array<Rating> = arr;
		for(i in 0...data.length-1) //skips last window (Shit)
			if (diff <= data[i].hitWindow)
				return data[i];

		return data[data.length - 1];
	}

	public static function getCrotchetAtTime(time:Float){
		var change = changeAtTime(time);
		return (change == null ? stepCrochet : change.stepCrochet) * 4;
	}

	// Public queries still give scripts their own mutable default event. Internal
	// timing calculations read the current values directly before the first change.
	static inline function defaultEvent():BPMChangeEvent
		return {stepTime: 0, songTime: 0, bpm: bpm, stepCrochet: stepCrochet};

	public static function getBPMFromSeconds(time:Float):BPMChangeEvent
		return changeAtTime(time) ?? defaultEvent();

	public static function getBPMFromStep(step:Float):BPMChangeEvent
		return changeAtStep(step) ?? defaultEvent();

	@:allow(backend.MusicBeatState)
	@:allow(backend.MusicBeatSubstate)
	@:allow(funkin.Conductor)
	static function changeAtTime(time:Float):Null<BPMChangeEvent>
	{
		var i:Int = bpmChangeMap.length;

		while(i > 0)
		{
			var change:BPMChangeEvent = bpmChangeMap[--i];

			if(time >= change.songTime)
				return change;
		}

		return null;
	}

	@:allow(funkin.Conductor)
	static function changeAtStep(step:Float):Null<BPMChangeEvent>
	{
		var i:Int = bpmChangeMap.length;

		while(i > 0)
		{
			var change:BPMChangeEvent = bpmChangeMap[--i];

			if(change.stepTime <= step)
				return change;
		}

		return null;
	}

	public static function beatToSeconds(beat:Float): Float{
		var step = beat * 4;
		var lastChange = changeAtStep(step);
		if(lastChange == null) return (step / (bpm / 60) / 4) * 1000;
		return lastChange.songTime + ((step - lastChange.stepTime) / (lastChange.bpm / 60)/4) * 1000; // TODO: make less shit and take BPM into account PROPERLY
	}

	public static function getStep(time:Float){
		var lastChange = changeAtTime(time);
		if(lastChange == null) return time / stepCrochet;
		return lastChange.stepTime + (time - lastChange.songTime) / lastChange.stepCrochet;
	}

	public static function getStepRounded(time:Float){
		var lastChange = changeAtTime(time);
		if(lastChange == null) return Math.floor(time) / stepCrochet;
		return lastChange.stepTime + Math.floor(time - lastChange.songTime) / lastChange.stepCrochet;
	}

	public static function getBeat(time:Float){
		return getStep(time)/4;
	}

	public static function getBeatRounded(time:Float):Int{
		return Math.floor(getStepRounded(time)/4);
	}

	public static function mapBPMChanges(song:SwagSong)
	{
		bpmChangeMap = [];

		var curBPM:Float = song.bpm;
		var totalSteps:Int = 0;
		var totalPos:Float = 0;
		for (i in 0...song.notes.length)
		{
			if(song.notes[i].changeBPM && song.notes[i].bpm != curBPM)
			{
				curBPM = song.notes[i].bpm;
				var event:BPMChangeEvent = {
					stepTime: totalSteps,
					songTime: totalPos,
					bpm: curBPM,
					stepCrochet: calculateCrochet(curBPM)/4
				};
				bpmChangeMap.push(event);
			}

			var deltaSteps:Int = Math.round(getSectionBeats(song, i) * 4);
			totalSteps += deltaSteps;
			totalPos += ((60 / curBPM) * 1000 / 4) * deltaSteps;
		}
		trace("new BPM map BUDDY " + bpmChangeMap);
	}

	static function getSectionBeats(song:SwagSong, section:Int)
	{
		var val:Null<Float> = null;
		if(song.notes[section] != null) val = song.notes[section].sectionBeats;
		return val != null ? val : 4;
	}

	inline public static function calculateCrochet(bpm:Float){
		return (60/bpm)*1000;
	}

	public static function set_bpm(newBPM:Float):Float {
		bpm = newBPM;
		crochet = calculateCrochet(bpm);
		stepCrochet = crochet / 4;

		return bpm = newBPM;
	}
}
