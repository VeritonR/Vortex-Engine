package funkin;

import flixel.util.FlxSignal;
import funkin.data.song.SongData.SongTimeChange;

private typedef TempoPoint = { var change:SongTimeChange; var measure:Float; var beatMs:Float; }

/**
 * V-Slice's Conductor. `Conductor.instance` is the song's: Psych's own Conductor, with the names V-Slice gives to things.
 *
 * Scripts can also make one of their own (`new Conductor()`) to keep the time of something else, like the music of a cutscene:
 * those are given a tempo (`forceBPM()` or `mapTimeChanges()`) and told where the music is at every frame (`update(music.time)`),
 * and tell back when a step, a beat or a measure goes by (`onStepHit`, `onBeatHit` and `onMeasureHit`).
 */
class Conductor
{
	public static var instance:Conductor = new Conductor();
	// The compiled 0.9 scripts call the accessor by name.
	public static function get_instance():Conductor return instance;

	/**
	 * Dispatched with the steps, beats and measures of the song being played.
	 */
	public static var stepHit(default, null):FlxSignal = new FlxSignal();
	public static var beatHit(default, null):FlxSignal = new FlxSignal();
	public static var measureHit(default, null):FlxSignal = new FlxSignal();

	public var onStepHit(default, null):FlxSignal = new FlxSignal();
	public var onBeatHit(default, null):FlxSignal = new FlxSignal();
	public var onMeasureHit(default, null):FlxSignal = new FlxSignal();

	public var instrumentalOffset:Float = 0;
	public var formatOffset:Float = 0;

	// For the ones scripts make
	var ownPosition:Float = 0;
	var ownChanges:Array<TempoPoint> = [];
	var forcedBpm:Null<Float> = null;
	var lastStep:Int = -1;
	var lastBeat:Int = -1;
	var lastMeasure:Int = -1;

	@:allow(backend.VSliceScripts)
	var hasSongMap(get, never):Bool;
	inline function get_hasSongMap():Bool return isSong && ownChanges.length > 0;

	var usePsychTime(get, never):Bool;
	inline function get_usePsychTime():Bool return isSong && ownChanges.length == 0;

	var isSong(get, never):Bool;
	inline function get_isSong():Bool return this == instance;

	/** No song is being played: `instance` goes by the music of the menus. */
	public static var onMenu(get, never):Bool;
	static inline function get_onMenu():Bool return states.PlayState.instance == null && funkin.play.PlayState.instance == null;

	public function new() {}

	// ------------------------------------------------------------------------------------------
	// The song's own
	// ------------------------------------------------------------------------------------------

	/**
	 * Called by the engine with each step, beat and section of the song being played.
	 */
	public static function dispatchSongStep():Void
	{
		instance.onStepHit.dispatch();
		stepHit.dispatch();
	}

	public static function dispatchSongBeat():Void
	{
		instance.onBeatHit.dispatch();
		beatHit.dispatch();
	}

	public static function dispatchSongMeasure():Void
	{
		instance.onMeasureHit.dispatch();
		measureHit.dispatch();
	}

	/**
	 * Replace the song conductor. The static signals keep their subscribers across songs.
	 */
	public static function reset():Void
	{
		instance = new Conductor();
	}

	// ------------------------------------------------------------------------------------------
	// Tempo
	// ------------------------------------------------------------------------------------------

	/**
	 * A single tempo for everything, null to go back to the ones `mapTimeChanges()` gave. The song's own tempo isn't changed from here,
	 * on a menu it's the one of its music.
	 */
	public function forceBPM(?bpm:Float):Void
	{
		if(isSong)
		{
			if(!onMenu || bpm == null || bpm <= 0) return;
			ownChanges = [];
			backend.Conductor.bpmChangeMap = [];
			backend.Conductor.bpm = bpm;
			return;
		}
		forcedBpm = (bpm != null && bpm > 0) ? bpm : null;
	}

	/**
	 * The tempo changes of a music, as its data file has them: `[{t: (milliseconds), bpm: (tempo)}, ...]`.
	 */
	public function mapTimeChanges(songTimeChanges:Array<Dynamic>):Void
	{
		if(songTimeChanges == null) return;

		ownChanges = [];
		var changes:Array<SongTimeChange> = [];
		for (raw in songTimeChanges)
		{
			if(raw == null || !Std.isOfType(raw.bpm, Float) || raw.bpm <= 0) continue;
			var time:Dynamic = raw.t != null ? raw.t : raw.timeStamp;
			var num:Dynamic = raw.n != null ? raw.n : raw.timeSignatureNum;
			var den:Dynamic = raw.d != null ? raw.d : raw.timeSignatureDen;
			var tuplets:Dynamic = raw.bt != null ? raw.bt : raw.beatTuplets;
			changes.push(new SongTimeChange(Std.isOfType(time, Float) ? Math.max(time, 0) : 0, raw.bpm,
				Std.isOfType(num, Int) && num > 0 ? num : 4, Std.isOfType(den, Int) && den > 0 ? den : 4,
				0, Std.isOfType(tuplets, Array) ? tuplets : null));
		}
		haxe.ds.ArraySort.sort(changes, (a, b) -> Reflect.compare(a.timeStamp, b.timeStamp));
		var previous:TempoPoint = null;
		for (change in changes)
		{
			var measure:Float = 0;
			if(previous == null) change.timeStamp = 0;
			else
			{
				var elapsedBeats = (change.timeStamp - previous.change.timeStamp) / previous.beatMs;
				change.beatTime = flixel.math.FlxMath.roundDecimal(previous.change.beatTime + elapsedBeats, 4);
				measure = previous.measure + elapsedBeats / previous.change.timeSignatureNum;
			}
			previous = {change: change, measure: measure, beatMs: 60000 / change.bpm * 4 / change.timeSignatureDen};
			ownChanges.push(previous);
		}
		if(isSong && onMenu && ownChanges.length > 0) giveToMenus();
	}

	// The engine's menus (and the screens scripts make, which are one of them) count their steps with the engine's own clock
	function giveToMenus():Void
	{
		backend.Conductor.bpm = 60000 / ownChanges[0].beatMs;
		backend.Conductor.bpmChangeMap = [];
		if(ownChanges.length > 1)
			for (point in ownChanges)
				backend.Conductor.bpmChangeMap.push({stepTime: Math.round(point.change.beatTime * 4), songTime: point.change.timeStamp,
					bpm: 60000 / point.beatMs, stepCrochet: point.beatMs / 4});
		// (a single tempo in 4/4 is all in there: kept here too, it'd go on being this one after a menu puts another)
		else if(ownChanges[0].change.timeSignatureNum == 4 && ownChanges[0].change.timeSignatureDen == 4) ownChanges = [];
	}

	function tempoAt(ms:Float):TempoPoint
	{
		if(forcedBpm != null || ownChanges.length == 0) return null;
		var found = ownChanges[0];
		for (point in ownChanges)
		{
			if(point.change.timeStamp > ms) break;
			found = point;
		}
		return found;
	}

	function ownBpmAt(ms:Float):Float
	{
		var point = tempoAt(ms);
		return point != null ? point.change.bpm : (forcedBpm != null ? forcedBpm : 100);
	}

	function ownStepsAt(ms:Float):Float
	{
		var point = tempoAt(ms);
		if(point == null) return ms / (15000 / ownBpmAt(ms));
		return 4 * (point.change.beatTime + (ms - point.change.timeStamp) / point.beatMs);
	}

	function ownTimeAt(value:Float, measure:Bool):Float
	{
		if(forcedBpm != null || ownChanges.length == 0)
			return value * (measure ? 240000 : 15000) / ownBpmAt(0);
		var found = ownChanges[0];
		for (point in ownChanges)
		{
			if((measure ? point.measure : point.change.beatTime * 4) > value) break;
			found = point;
		}
		var beats = measure ? (value - found.measure) * found.change.timeSignatureNum : value / 4 - found.change.beatTime;
		return found.change.timeStamp + beats * found.beatMs;
	}

	/**
	 * Tells a Conductor made by a script where its music is at, in milliseconds (the game's music when given nothing).
	 * The song's own is kept up to date by the engine. On a menu a screen made by a script updates it on each frame, like V-Slice's.
	 */
	public function update(?songPos:Float, applyOffsets:Bool = true, forceDispatch:Bool = false):Void
	{
		if(isSong)
		{
			// (before the song starts, where its time is at is up to the scripts like on V-Slice: one that cancels the countdown puts it
			// at the start (the song starts right away) or a few beats before it (for a countdown of its own). After that the music says)
			var game:states.PlayState = states.PlayState.instance;
			if(game != null && game.startingSong && songPos != null)
			{
				var time:Float = songPos + (applyOffsets ? backend.Conductor.offset : 0);
				backend.Conductor.songPosition = time;
				if(!@:privateAccess game.startedCountdown) game.scriptSongPosition = time;
			}
			if(!onMenu) return;
		}

		if(songPos == null) songPos = (FlxG.sound.music != null) ? FlxG.sound.music.time : 0;
		if(isSong) backend.Conductor.songPosition = songPos; //(the state's steps and beats come from it, see backend.MusicBeatState)
		else ownPosition = songPos + (applyOffsets ? combinedOffset : 0);

		var step:Int = currentStep;
		var beat:Int = Math.floor(step / 4);
		var measure:Int = currentMeasure;

		var stepChanged:Bool = (step != lastStep);
		var beatChanged:Bool = (beat != lastBeat);
		var measureChanged:Bool = (measure != lastMeasure);
		lastStep = step;
		lastBeat = beat;
		lastMeasure = measure;

		if(stepChanged || forceDispatch) isSong ? dispatchSongStep() : onStepHit.dispatch();
		if(beatChanged || forceDispatch) isSong ? dispatchSongBeat() : onBeatHit.dispatch();
		if(measureChanged || forceDispatch) isSong ? dispatchSongMeasure() : onMeasureHit.dispatch();
	}

	// ------------------------------------------------------------------------------------------
	// Values
	// ------------------------------------------------------------------------------------------

	public var songPosition(get, never):Float;
	function get_songPosition():Float return isSong ? backend.Conductor.songPosition : ownPosition;

	public var bpm(get, never):Float;
	function get_bpm():Float return usePsychTime ? backend.Conductor.bpm : ownBpmAt(songPosition);

	public var startingBPM(get, never):Float;
	function get_startingBPM():Float
	{
		if(!usePsychTime) return ownBpmAt(0);
		return (states.PlayState.SONG != null) ? states.PlayState.SONG.bpm : backend.Conductor.bpm;
	}

	public var beatLengthMs(get, never):Float;
	function get_beatLengthMs():Float return usePsychTime ? backend.Conductor.crochet : 60000 / bpm * 4 / timeSignatureDenominator;

	public var stepLengthMs(get, never):Float;
	function get_stepLengthMs():Float return usePsychTime ? backend.Conductor.stepCrochet : beatLengthMs / 4;

	public var measureLengthMs(get, never):Float;
	function get_measureLengthMs():Float return beatLengthMs * timeSignatureNumerator;

	public var timeSignatureNumerator(get, never):Int;
	function get_timeSignatureNumerator():Int
	{
		var point = tempoAt(songPosition);
		return point == null ? 4 : point.change.timeSignatureNum;
	}

	public var timeSignatureDenominator(get, never):Int;
	function get_timeSignatureDenominator():Int
	{
		var point = tempoAt(songPosition);
		return point == null ? 4 : point.change.timeSignatureDen;
	}

	public var beatsPerMeasure(get, never):Float;
	function get_beatsPerMeasure():Float return timeSignatureNumerator;

	public var stepsPerMeasure(get, never):Int;
	function get_stepsPerMeasure():Int return timeSignatureNumerator * 4;

	public var currentStepTime(get, never):Float;
	function get_currentStepTime():Float return continuousSteps(songPosition);

	public var currentBeatTime(get, never):Float;
	function get_currentBeatTime():Float return currentStepTime / 4;

	public var currentMeasureTime(get, never):Float;
	function get_currentMeasureTime():Float return getTimeInMeasures(songPosition);

	public var currentStep(get, never):Int;
	function get_currentStep():Int return Math.floor(currentStepTime);

	public var currentBeat(get, never):Int;
	function get_currentBeat():Int return Math.floor(currentStep / 4);

	public var currentMeasure(get, never):Int;
	function get_currentMeasure():Int return Math.floor(currentMeasureTime);

	public function getTimeInSteps(ms:Float):Float
	{
		var steps = continuousSteps(ms);
		return !usePsychTime && ownChanges.length == 0 ? Math.floor(steps) : steps;
	}

	inline function continuousSteps(ms:Float):Float
		return usePsychTime ? backend.Conductor.getStep(ms) : ownStepsAt(ms);

	public function getStepTimeInMs(stepTime:Float):Float
	{
		return usePsychTime ? songTimeOfStep(stepTime) : ownTimeAt(stepTime, false);
	}

	public function getBeatTimeInMs(beatTime:Float):Float
	{
		return usePsychTime ? songTimeOfStep(beatTime * 4) : ownTimeAt(beatTime * 4, false);
	}

	public function getMeasureTimeInMs(measureTime:Float):Float
	{
		return usePsychTime ? songTimeOfStep(measureTime * 16) : ownTimeAt(measureTime, true);
	}

	// When a step of the song is, with its tempo changes (like V-Slice, which goes through its time changes)
	static function songTimeOfStep(step:Float):Float
	{
		var change = backend.Conductor.changeAtStep(step);
		if(change == null)
			return step * (backend.Conductor.stepCrochet > 0 ? backend.Conductor.stepCrochet : 15000 / backend.Conductor.bpm);
		var stepLength:Float = (change.stepCrochet != null && change.stepCrochet > 0) ? change.stepCrochet : 15000 / change.bpm;
		return change.songTime + (step - change.stepTime) * stepLength;
	}

	public function getTimeInMeasures(ms:Float):Float
	{
		var point = tempoAt(ms);
		if(point == null) return continuousSteps(ms) / 16;
		return point.measure + (ms - point.change.timeStamp) / (point.beatMs * point.change.timeSignatureNum);
	}

	// ------------------------------------------------------------------------------------------
	// Offsets and the rest of V-Slice's
	// ------------------------------------------------------------------------------------------

	/**
	 * The player's own offset (Psych's Delay option).
	 */
	public var globalOffset(get, never):Int;
	function get_globalOffset():Int return ClientPrefs.data.noteOffset;

	public var audioVisualOffset(get, never):Int;
	function get_audioVisualOffset():Int return 0;

	/**
	 * What the song's time is ahead of its music: `songPosition` is about `FlxG.sound.music.time + combinedOffset`.
	 * For the song it's Psych's (the chart's offset), which its `songPosition` has.
	 */
	public var combinedOffset(get, never):Float;
	function get_combinedOffset():Float return isSong ? backend.Conductor.offset : instrumentalOffset + formatOffset + globalOffset;

	public var instrumentalOffsetSteps(get, never):Float;
	function get_instrumentalOffsetSteps():Float return instrumentalOffset / (15000 / startingBPM);

	/**
	 * The tempo at the time.
	 */
	public var currentTimeChange(get, never):funkin.data.song.SongData.SongTimeChange;
	function get_currentTimeChange():funkin.data.song.SongData.SongTimeChange return getTimeChange(songPosition);

	public function getTimeChange(ms:Float):funkin.data.song.SongData.SongTimeChange
	{
		if(ms < 0) ms = 0;
		if(usePsychTime)
		{
			var change = backend.Conductor.changeAtTime(ms);
			if(change == null) return new SongTimeChange(0, backend.Conductor.bpm, 4, 4, 0);
			return new funkin.data.song.SongData.SongTimeChange(change.songTime, change.bpm, 4, 4, change.stepTime / 4);
		}
		var point = tempoAt(ms);
		return point != null ? point.change : new SongTimeChange(0, ownBpmAt(ms));
	}

	/**
	 * How long a beat (or a step, or a measure: "step", "beat", "measure") is at the time.
	 */
	public function getTypeLengthAtMs(ms:Float, type:String = 'beat'):Float
	{
		var point = tempoAt(ms);
		var change = point == null && isSong ? backend.Conductor.changeAtTime(ms) : null;
		var beat:Float = point != null ? point.beatMs : 60000 / (isSong ? (change == null ? backend.Conductor.bpm : change.bpm) : ownBpmAt(ms));
		return switch(type)
		{
			case 'step': beat / 4;
			case 'measure': beat * (point == null ? 4 : point.change.timeSignatureNum);
			default: beat;
		}
	}

	public function getTimeWithDelta():Float return songPosition;

	public function getTimeWithDiff(?soundToCheck:flixel.sound.FlxSound):Float
	{
		if(soundToCheck == null) soundToCheck = FlxG.sound.music;
		return (soundToCheck != null) ? soundToCheck.time : songPosition;
	}

	public static function watchQuick(?target:Conductor):Void
	{
		if(target == null) target = instance;
		FlxG.watch.addQuick('songPosition', target.songPosition);
		FlxG.watch.addQuick('bpm', target.bpm);
		FlxG.watch.addQuick('currentMeasureTime', target.currentMeasureTime);
		FlxG.watch.addQuick('currentBeatTime', target.currentBeatTime);
		FlxG.watch.addQuick('currentStepTime', target.currentStepTime);
	}
}
