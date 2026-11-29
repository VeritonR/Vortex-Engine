package funkin.data.song;

/**
 * V-Slice's helpers for a song's data, the ones scripts use. Time changes, notes and events are sorted by their time
 * (`timeStamp` on time changes, `time` on the others; their names on the chart, `t`, are read too).
 */
class SongDataUtils
{
	public static function sortTimeChanges(timeChanges:Array<Dynamic>, desc:Bool = false):Array<Dynamic>
	{
		if(timeChanges != null) timeChanges.sort((a, b) -> compare(timeOf(a, 'timeStamp'), timeOf(b, 'timeStamp'), desc));
		return timeChanges;
	}

	public static function sortNotes(notes:Array<Dynamic>, desc:Bool = false):Array<Dynamic>
	{
		if(notes != null) notes.sort((a, b) -> compare(timeOf(a, 'time'), timeOf(b, 'time'), desc));
		return notes;
	}

	public static function sortEvents(events:Array<Dynamic>, desc:Bool = false):Array<Dynamic>
	{
		if(events != null) events.sort((a, b) -> compare(timeOf(a, 'time'), timeOf(b, 'time'), desc));
		return events;
	}

	// ------------------------------------------------------------------------------------------
	// Lists of notes and events, made into new ones (V-Slice's chart editor and the scripts that make charts of their own use these)
	// ------------------------------------------------------------------------------------------

	public static function offsetSongNoteData(notes:Array<SongData.SongNoteData>, offset:Float):Array<SongData.SongNoteData>
		return [for (note in notes) new SongData.SongNoteData(note.time + offset, note.data, note.length, note.kind)];

	public static function offsetSongEventData(events:Array<SongData.SongEventData>, offset:Float):Array<SongData.SongEventData>
		return [for (event in events) new SongData.SongEventData(event.time + offset, event.eventKind, event.value)];

	public static function clampSongNoteData(notes:Array<SongData.SongNoteData>, startTime:Float, endTime:Float):Array<SongData.SongNoteData>
		return [for (note in notes) if(note.time >= startTime && note.time <= endTime) note];

	public static function clampSongEventData(events:Array<SongData.SongEventData>, startTime:Float, endTime:Float):Array<SongData.SongEventData>
		return [for (event in events) if(event.time >= startTime && event.time <= endTime) event];

	/**
	 * The notes that aren't in the other list (the same time, direction, length and kind).
	 */
	public static function subtractNotes(notes:Array<SongData.SongNoteData>, subtrahend:Array<SongData.SongNoteData>):Array<SongData.SongNoteData>
	{
		if(notes.length == 0 || subtrahend.length == 0) return notes;
		return [for (note in notes) if(!Lambda.exists(subtrahend, other -> sameNote(other, note))) note];
	}

	public static function subtractEvents(events:Array<SongData.SongEventData>, subtrahend:Array<SongData.SongEventData>):Array<SongData.SongEventData>
	{
		if(events.length == 0 || subtrahend.length == 0) return events;
		return [for (event in events) if(!Lambda.exists(subtrahend, other -> sameEvent(other, event))) event];
	}

	static function sameNote(a:SongData.SongNoteData, b:SongData.SongNoteData):Bool
	{
		if(a == b) return true;
		if(a == null || b == null) return false;
		return a.time == b.time && a.data == b.data && a.length == b.length && (a.kind != null ? a.kind : '') == (b.kind != null ? b.kind : '');
	}

	static function sameEvent(a:SongData.SongEventData, b:SongData.SongEventData):Bool
	{
		if(a == b) return true;
		if(a == null || b == null) return false;
		return a.time == b.time && a.eventKind == b.eventKind && haxe.Json.stringify(a.value) == haxe.Json.stringify(b.value);
	}

	/**
	 * The notes moved to the other side.
	 */
	public static function flipNotes(notes:Array<SongData.SongNoteData>, strumlineSize:Int = 4):Array<SongData.SongNoteData>
		return [for (note in notes) new SongData.SongNoteData(note.time, (note.data < strumlineSize) ? note.data + strumlineSize : note.data - strumlineSize, note.length, note.kind)];

	/**
	 * The notes mirrored left to right (`mirrorX`) and in time around their middle (`mirrorY`).
	 */
	public static function mirrorNotes(notes:Array<SongData.SongNoteData>, strumlineSize:Int = 4, flip:Bool = false, mirrorX:Bool = true, mirrorY:Bool = true):Array<SongData.SongNoteData>
	{
		if(notes.length == 0) return notes;
		var minTime:Float = notes[0].time;
		var maxTime:Float = notes[0].time;
		var minStrumline:Int = notes[0].data;
		var maxStrumline:Int = notes[0].data;
		for (note in notes)
		{
			if(flip)
			{
				if(note.data < minStrumline) minStrumline = note.data;
				else if(note.data > maxStrumline) maxStrumline = note.data;
			}
			if(note.time < minTime) minTime = note.time;
			else if(note.time > maxTime) maxTime = note.time;
		}
		var timeDiff:Float = minTime + (maxTime - minTime) / 2;
		if(flip && minStrumline < strumlineSize && strumlineSize < maxStrumline) notes = flipNotes(notes);

		return [for (note in notes)
		{
			var newData:Int = note.data;
			var newTime:Float = note.time;
			if(mirrorX) newData = (newData < strumlineSize) ? strumlineSize - 1 - newData : strumlineSize * 3 - 1 - newData;
			if(mirrorY)
			{
				if(newTime < timeDiff) newTime += (timeDiff - newTime) * 2;
				else if(newTime > timeDiff) newTime -= (newTime - timeDiff) * 2;
			}
			new SongData.SongNoteData(newTime, newData, note.length, note.kind);
		}];
	}

	// (what the chart editor copies: from the first one's time)
	public static function buildNoteClipboard(notes:Array<SongData.SongNoteData>, ?timeOffset:Int):Array<SongData.SongNoteData>
	{
		if(notes.length == 0) return notes;
		sortNotes(cast notes);
		return offsetSongNoteData(notes, -((timeOffset != null) ? timeOffset : Std.int(notes[0].time)));
	}

	public static function buildEventClipboard(events:Array<SongData.SongEventData>, ?timeOffset:Int):Array<SongData.SongEventData>
	{
		if(events.length == 0) return events;
		sortEvents(cast events);
		return offsetSongEventData(events, -((timeOffset != null) ? timeOffset : Std.int(events[0].time)));
	}

	public static function getNotesInTimeRange(notes:Array<SongData.SongNoteData>, start:Float, end:Float):Array<SongData.SongNoteData>
		return [for (note in notes) if(note.time >= start && note.time <= end) note];

	public static function getEventsInTimeRange(events:Array<SongData.SongEventData>, start:Float, end:Float):Array<SongData.SongEventData>
		return [for (event in events) if(event.time >= start && event.time <= end) event];

	public static function getNotesInDataRange(notes:Array<SongData.SongNoteData>, start:Int, end:Int):Array<SongData.SongNoteData>
		return [for (note in notes) if(note.data >= start && note.data <= end) note];

	public static function getNotesWithData(notes:Array<SongData.SongNoteData>, data:Array<Int>):Array<SongData.SongNoteData>
		return [for (note in notes) if(data.indexOf(note.data) != -1) note];

	public static function getEventsWithKind(events:Array<SongData.SongEventData>, kinds:Array<String>):Array<SongData.SongEventData>
		return [for (event in events) if(kinds.indexOf(event.eventKind) != -1) event];

	static function timeOf(item:Dynamic, name:String):Float
	{
		if(item == null) return 0;
		var value:Dynamic = Reflect.getProperty(item, name);
		if(value == null) value = Reflect.field(item, 't');
		return (value != null) ? value : 0;
	}

	static inline function compare(a:Float, b:Float, desc:Bool):Int
	{
		var result:Int = (a < b) ? -1 : ((a > b) ? 1 : 0);
		return desc ? -result : result;
	}
}
