package backend;

// Both the gameplay state and substates follow the same variable-length chart sections.
// Each state retains its own counters and dispatches its own sectionHit callbacks.
class SectionTiming
{
	public static function beats(index:Int):Float
	{
		var song = PlayState.SONG;
		if(song == null || song.notes == null || song.notes[index] == null) return 4;
		var value:Null<Float> = song.notes[index].sectionBeats;
		return value == null ? 4 : value;
	}

	public static function atStep(step:Int):{section:Int, end:Int}
	{
		var index = 0;
		var end = 0;
		var notes = PlayState.SONG.notes;
		for(i in 0...notes.length)
		{
			if(notes[i] == null) continue;
			end += Math.round(beats(index) * 4);
			if(end > step) break;
			index++;
		}
		return {section:index, end:end};
	}
}
