package funkin.play.cutscene;

import flixel.util.FlxSignal;

/**
 * V-Slice 0.9's list of things a cutscene does at given times (ported from its `CutsceneSequence`): `{time: (seconds), callback}`.
 * It goes by the cutscene's update, so it stops with it when the game is paused. `onComplete` is told when the last one is done.
 */
class CutsceneSequence
{
	public var events:Array<Dynamic> = [];

	/**
	 * The last of `events` that was done, -1 before the first.
	 */
	public var lastEventPlayed:Int = -1;

	public var finalEventIndex(get, never):Int;
	function get_finalEventIndex():Int return events.length - 1;

	public var onComplete:FlxSignal = new FlxSignal();

	var currentTime:Float = 0;

	/**
	 * When its last event is, in seconds.
	 */
	public var sequenceLength(get, never):Float;
	function get_sequenceLength():Float return (events.length > 0) ? events[finalEventIndex].time : 0;

	public var playing:Bool = false;

	public var complete(get, never):Bool;
	function get_complete():Bool return currentTime >= sequenceLength;

	public function new(?events:Array<Dynamic>)
	{
		if(events != null) addEvents(events);
	}

	public function start():Void
	{
		lastEventPlayed = -1;
		currentTime = 0;
		playing = true;
	}

	public function pause():Void playing = false;

	public function resume():Void playing = true;

	public function update(elapsed:Float):Void
	{
		if(!playing) return;
		if(complete && lastEventPlayed >= finalEventIndex)
		{
			playing = false;
			return;
		}

		currentTime += elapsed;
		var i:Int = lastEventPlayed + 1;
		while(i < events.length)
		{
			var event:Dynamic = events[i];
			if(currentTime < event.time) break;

			lastEventPlayed = i;
			if(event.callback != null) event.callback();
			if(!playing) return; //(stopped by what it just did)
			if(i == finalEventIndex && onComplete != null) onComplete.dispatch();
			i = lastEventPlayed + 1;
		}
	}

	/**
	 * @param force If it takes the place of another one at that same time (otherwise it isn't added).
	 */
	public function addEvent(time:Float, callback:Void->Void, force:Bool = false):Void
	{
		if(callback == null)
		{
			trace('[CUTSCENE] Could not add a sequence event, its callback is null');
			return;
		}

		for (event in events)
		{
			if(event.time != time) continue;
			if(!force)
			{
				trace('[CUTSCENE] Could not add a sequence event, there is already one at $time');
				return;
			}
			events.remove(event);
			break;
		}

		events.push({time: time, callback: callback});
		refresh();
	}

	public function addEvents(events:Array<Dynamic>, force:Bool = false):Void
	{
		if(events == null) return;
		for (event in events)
			addEvent(event.time, event.callback, force);
	}

	public function removeEvent(time:Float):Void
	{
		for (event in events)
		{
			if(event.time != time) continue;
			events.remove(event);
			return;
		}
	}

	public function moveEventTimestamp(time:Float, newTime:Float, force:Bool = false):Void
	{
		var target:Dynamic = null;
		for (event in events)
		{
			if(event.time != time) continue;
			target = event;
			events.remove(event);
			break;
		}
		if(target != null) addEvent(newTime, target.callback, force);
	}

	/**
	 * Puts the events in the order of their times.
	 */
	public function refresh():Void
	{
		events.sort(function(a:Dynamic, b:Dynamic):Int return (a.time < b.time) ? -1 : ((a.time > b.time) ? 1 : 0));
	}
}
