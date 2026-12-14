package backend;

#if sys
import openfl.events.Event;

/**
 * What a test run writes down while it plays (see DirectPlay): the frames that took long and why, the screens that open, the sounds
 * that start. Nothing of it runs unless the game is opened with those options.
 */
class TestWatch
{
	static var began:Float = 0;

	static inline function time():Float
		return flixel.math.FlxMath.roundDecimal(haxe.Timer.stamp() - began, 2);

	// ------------------------------------------------------------------------------------------
	// "--hitches=SECONDS"
	// ------------------------------------------------------------------------------------------

	static var updateTime:Float = 0;
	static var drawTime:Float = 0;
	static var pictureTaken:Bool = false;

	/** A picture was taken on this frame: it stops the game for a moment, which isn't the game's doing. */
	public static function picture():Void
		pictureTaken = true;

	/**
	 * Every frame that took longer than that, with where its time went: the update, the drawing, the rest (the graphics card, the
	 * wait for the next frame), the parts that took the most, and if the garbage collector ran (how long it held the game).
	 */
	public static function hitches(limit:Float, say:String->Void):Void
	{
		if(began == 0) began = haxe.Timer.stamp();
		FrameProfile.enabled = true;
		FrameProfile.perFrame = true;

		var updateStart:Float = 0;
		var drawStart:Float = 0;
		FlxG.signals.preUpdate.add(function() updateStart = haxe.Timer.stamp());
		FlxG.signals.postUpdate.add(function() updateTime = haxe.Timer.stamp() - updateStart);
		FlxG.signals.preDraw.add(function() drawStart = haxe.Timer.stamp());
		FlxG.signals.postDraw.add(function()
		{
			drawTime = haxe.Timer.stamp() - drawStart;
			FrameProfile.drawEnded(drawTime * 1000);
		});

		#if cpp
		watchCollector();
		#end
		var last:Float = -1;
		var lastState:flixel.FlxState = null;
		var lastMemory:Float = 0;
		FlxG.stage.addEventListener(Event.ENTER_FRAME, function(_)
		{
			// (flixel's own update and drawing for this frame are already done when this is told)
			var now:Float = haxe.Timer.stamp();
			var memory:Float = 0;
			#if cpp
			memory = cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE) / 1048576;
			#end
			if(last >= 0 && now - last > limit)
			{
				var whole:Float = now - last;
				var line:String = 'HITCH ' + Std.int(whole * 1000) + ' ms at ' + time() + 's on ' + Type.getClassName(Type.getClass(FlxG.state));
				if(FlxG.state != lastState) line += ' (the screen changed)';
				if(pictureTaken) line += ' (a picture was taken)';
				line += ' | update ' + Std.int(updateTime * 1000) + ' draw ' + Std.int(drawTime * 1000)
					+ ' rest ' + Std.int(Math.max(0, whole - updateTime - drawTime) * 1000);
				#if cpp
				if(collectedAt > last)
				{
					line += ' | GARBAGE COLLECTOR';
					if(stoppedUntil > last) line += ', threads held ~' + Std.int(stoppedFor * 1000) + ' ms';
					line += ', memory ' + Std.int(lastMemory) + ' -> ' + Std.int(memory) + ' MB';
				}
				#end
				var parts:String = FrameProfile.frameReport();
				if(parts.length > 0) line += ' | ' + parts;
				say(line);
			}
			FrameProfile.newFrame();
			#if cpp
			if(collectedAt > sentinelMade) makeSentinel();
			#end
			pictureTaken = false;
			lastState = FlxG.state;
			lastMemory = memory;
			last = haxe.Timer.stamp();
		});
	}

	#if cpp
	// An object nothing holds: it's finished off every time the garbage collector runs, which is how it's known that it did. And a
	// thread that only sleeps: how long it's held when it wakes up is how long the collector stopped everything
	static var collectedAt:Float = 0;
	static var sentinelMade:Float = 0;
	static var stoppedFor:Float = 0;
	static var stoppedUntil:Float = 0;

	public static var collections(default, null):Int = 0;

	static function collected(_:Dynamic):Void
	{
		collectedAt = haxe.Timer.stamp();
		collections++;
	}

	static function makeSentinel():Void
	{
		var sentinel:Dynamic = {a: 1};
		sentinelMade = haxe.Timer.stamp();
		cpp.vm.Gc.setFinalizer(sentinel, cpp.Callable.fromStaticFunction(collected));
	}

	/**
	 * "--gccount": every 10 seconds, the collections that happened in them, and the longest time one held the game. Nothing else is
	 * measured, so the garbage made is the game's own.
	 */
	public static function countCollections(say:String->Void):Void
	{
		if(began == 0) began = haxe.Timer.stamp();
		holdLimit = 0.003;
		watchCollector();
		var from:Float = haxe.Timer.stamp();
		var counted:Int = 0;
		var longest:Float = 0;
		var held:Float = 0;
		var holds:Int = 0;
		var heldUntil:Float = 0;
		FlxG.stage.addEventListener(Event.ENTER_FRAME, function(_)
		{
			if(collectedAt > sentinelMade) makeSentinel();
			if(stoppedUntil > heldUntil)
			{
				heldUntil = stoppedUntil;
				longest = Math.max(longest, stoppedFor);
				held += stoppedFor;
				holds++;
			}
			var now:Float = haxe.Timer.stamp();
			if(now - from < 10) return;
			say('GCCOUNT ' + time() + 's on ' + Type.getClassName(Type.getClass(FlxG.state)) + ': ' + (collections - counted)
				+ ' collections in ' + Std.int(now - from) + ' s, the game held ' + holds + ' times for ' + Std.int(held * 1000) + ' ms (the longest ~'
				+ Std.int(longest * 1000) + ' ms), memory '
				+ Std.int(cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE) / 1048576) + ' MB');
			counted = collections;
			longest = 0;
			held = 0;
			holds = 0;
			from = now;
		});
	}

	static var holdLimit:Float = 0.025; //(a hold shorter than that isn't told: --gccount tells them from 3 ms)

	static function watchCollector():Void
	{
		makeSentinel();
		sys.thread.Thread.create(function()
		{
			while(true)
			{
				var before:Float = haxe.Timer.stamp();
				Sys.sleep(0.001);
				var after:Float = haxe.Timer.stamp();
				if(after - before < holdLimit) continue;
				stoppedFor = after - before;
				stoppedUntil = after;
			}
		});
	}
	#end

	// ------------------------------------------------------------------------------------------
	// "--events"
	// ------------------------------------------------------------------------------------------

	/**
	 * Each screen that opens (with the ones over it) and each sound that starts, with the time and the song's: what happened on a run
	 * that nobody saw or heard.
	 */
	public static function events(say:String->Void):Void
	{
		#if sys backend.SoundLoader.recentStreams = []; #end //(the sounds played from their files aren't in Paths' list, see check())
		if(began == 0) began = haxe.Timer.stamp();
		var lastScreens:String = '';
		var playing:haxe.ds.ObjectMap<flixel.sound.FlxSound, Dynamic> = new haxe.ds.ObjectMap();
		FlxG.stage.addEventListener(Event.ENTER_FRAME, function(_)
		{
			var screens:Array<String> = [];
			var state:flixel.FlxState = FlxG.state;
			while(state != null)
			{
				screens.push(Type.getClassName(Type.getClass(state)).split('.').pop());
				state = state.subState;
			}
			var text:String = screens.join(' > ');
			if(text != lastScreens)
			{
				lastScreens = text;
				say('SCREEN ' + time() + 's ' + text);
			}

			check(FlxG.sound.music, playing, say);
			for (sound in FlxG.sound.list.members) check(sound, playing, say);
		});
	}

	@:access(flixel.sound.FlxSound)
	static function check(sound:flixel.sound.FlxSound, playing:haxe.ds.ObjectMap<flixel.sound.FlxSound, Dynamic>, say:String->Void):Void
	{
		if(sound == null) return;
		// (each time a sound starts it gets a channel: the same one started again is told again)
		var channel:Dynamic = sound.playing ? sound._channel : null;
		if(channel == playing.get(sound)) return;
		if(channel == null)
		{
			playing.remove(sound);
			return;
		}
		playing.set(sound, channel);

		var name:String = null;
		for (file => asset in Paths.currentTrackedSounds)
			if(asset == sound._sound)
			{
				name = file;
				break;
			}
		#if sys
		if(name == null && SoundLoader.recentStreams != null)
			for (stream in SoundLoader.recentStreams)
				if(stream.sound == sound._sound)
				{
					name = stream.file;
					break;
				}
		#end
		if(name == null) name = (sound == FlxG.sound.music) ? 'the music' : 'a sound';
		var song:String = (states.PlayState.instance != null) ? ' song ' + Std.int(Conductor.songPosition) : '';
		say('SOUND ' + time() + 's $name$song');
	}
}
#end
