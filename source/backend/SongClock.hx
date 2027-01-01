package backend;

import flixel.sound.FlxSound;

/**
 * Where a song really is right now, to judge a press by.
 *
 * The time a sound gives only moves when the sound system takes another block of it (every 10 to 25 ms on a computer, 20 to 100 on
 * phones) and stays still in between, and the game only looks at it once in a while: when it's seen to have moved, that happened at
 * some moment since the last look. Counting from the look made every press up to a whole frame off, a different bit each time.
 * Each move says between which two moments the song was there: together they say when it really was, much closer than one frame.
 */
class SongClock
{
	// What the sound's clock may be off by on its own (it wakes up when it can, and its time is in whole milliseconds)
	static inline var SLACK:Float = 3;
	// Not looked at for this long (a pause, the game held by something): what was known about it is old
	static inline var FORGET:Float = 250;

	var sound:FlxSound;
	var rate:Float = 1;
	var lastRaw:Float = -1;
	var lastLook:Float = 0;
	// (what the song's time is ahead of the computer's: between these two)
	var low:Float = 0;
	var high:Float = 0;
	var known:Bool = false;
	var block:Float = FORGET; //(how much the sound moves at once, the least it was seen to)
	var moved:Bool = false; //(until the sound is seen moving, there's only the least it can be)

	public function new() {}

	/** What was known is not true anymore: the music was stopped, or moved. */
	public function reset():Void
	{
		known = false;
	}

	public function read(music:FlxSound, playbackRate:Float):Float
	{
		if(music == null) return 0;
		if(!music.playing)
		{
			known = false;
			return music.time;
		}

		// (asked to the sound itself: `time` is what it was when this frame started, or the one before)
		var channel = @:privateAccess music._channel;
		return follow(music, (channel != null) ? channel.position : music.time, haxe.Timer.stamp() * 1000, playbackRate);
	}

	/** `raw`: the time the sound gives at the moment `now`, in milliseconds. */
	public function follow(music:FlxSound, raw:Float, now:Float, playbackRate:Float):Float
	{
		var least:Float = raw - now * playbackRate; //(if it moved right now)
		if(!known || music != sound || playbackRate != rate || now - lastLook > FORGET || raw < lastRaw)
		{
			sound = music;
			rate = playbackRate;
			low = high = least;
			moved = false;
			block = FORGET * playbackRate;
			known = true;
		}
		else if(raw != lastRaw)
		{
			// (if it moved right after the last look, or a whole block ago: short blocks move more than once between two looks)
			var step:Float = raw - lastRaw;
			block = (step < block) ? step : block + (step - block) * 0.05;
			var most:Float = Math.min(raw - lastLook * playbackRate, least + block);
			// (a bit wider each time: two clocks are never exactly the same)
			low = Math.max(low - 0.02, least);
			high = moved ? Math.min(high + 0.02, most) : most;
			moved = true;
			if(low > high + SLACK)
			{
				// (the sound was late, or went ahead: what was known is from before that)
				low = least;
				high = most;
			}
		}
		lastRaw = raw;
		lastLook = now;

		// (a block is never this long: past it the music stopped for some reason, and its own time is the right one)
		return Math.max(raw, Math.min(now * playbackRate + (low + high) / 2, raw + FORGET * playbackRate));
	}
}
