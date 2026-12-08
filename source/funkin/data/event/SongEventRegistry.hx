package funkin.data.event;

import funkin.data.song.SongData.SongEventData;
import funkin.play.event.SongEvent;

/**
 * Lets scripts run song events by hand, the scripted ones of the mod being played and the built-in ones the engine knows.
 */
class SongEventRegistry
{
	public static function getEvent(id:String):SongEvent
	{
		return backend.VSliceScripts.getSongEvent(id);
	}

	/**
	 * Tells every song event that a script event happened (V-Slice's).
	 */
	public static function callEvent(scriptEvent:funkin.modding.events.ScriptEvent):Void
	{
		for (event in listEvents())
			if(event != null) funkin.modding.events.ScriptEventDispatcher.callEvent(event, scriptEvent);
	}

	public static function listEventIds():Array<String>
	{
		return backend.VSliceScripts.listSongEvents();
	}

	public static function handleEvent(data:SongEventData):Void
	{
		backend.VSliceScripts.handleSongEvent(data);
	}

	public static function handleEvents(events:Array<SongEventData>):Void
	{
		for (event in events)
			handleEvent(event);
	}

	/**
	 * The events there are, as objects (their ids are `listEventIds()`).
	 */
	public static function listEvents():Array<SongEvent>
		return [for (id in listEventIds()) {var event:SongEvent = getEvent(id); if(event != null) event;}];

	public static function getEventSchema(id:String):Dynamic
	{
		var event:SongEvent = getEvent(id);
		return (event != null) ? event.getEventSchema() : null;
	}

	// Where `queryEvents()` goes on from, like V-Slice's
	static var nextEventIndex:Int = 0;

	/**
	 * The events of a list (sorted by time) that weren't done yet and whose time came, from where the last call left off.
	 * Scripts that play songs of their own (in cutscenes, in menus) go through their events with these.
	 */
	public static function queryEvents(events:Array<SongEventData>, currentTime:Float, ?startIndex:Int):Array<SongEventData>
	{
		var start:Int = (startIndex != null) ? startIndex : nextEventIndex;
		var result:Array<SongEventData> = [];
		for (i in start...events.length)
		{
			if(events[i].activated) continue;
			if(events[i].getActivationTime() > currentTime)
			{
				nextEventIndex = i;
				return result;
			}
			result.push(events[i]);
		}
		return result;
	}

	/**
	 * Marks the events before a time as done and the ones after it as not (after jumping in the music).
	 */
	public static function handleSkippedEvents(events:Array<SongEventData>, currentTime:Float):Void
	{
		for (event in events)
		{
			var activationTime:Float = event.getActivationTime();
			if(activationTime > currentTime) event.activated = false;
			if(activationTime < currentTime) event.activated = true;
		}
	}

	/**
	 * Sorts the events by time and marks all of them as not done.
	 */
	public static function resetEvents(events:Array<SongEventData>):Void
	{
		events.sort((a, b) -> (a.time < b.time) ? -1 : ((a.time > b.time) ? 1 : 0));
		nextEventIndex = 0;
		for (event in events) event.activated = false;
	}

	// (the events are read with the scripts of the mod being played)
	public static function loadEventCache():Void {}
}
