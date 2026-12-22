package backend;

import flixel.sound.FlxSound;
import openfl.display.Sprite;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.text.TextFormatAlign;
import states.PlayState;

/**
 * "Simulate Scripts" of the pause menu's Skip Time: the song is really played up to the time picked, but hidden, with no sound and as
 * fast as the computer can, so everything its scripts, events, timers and tweens did on the way is done by then (a black screen one
 * takes away on step 150, a sprite another made, a character that changed). Skipping alone left all of that out.
 *
 * Each frame of the game does as many frames of the song as fit in it, each one the way Flixel does it: the signals, the plugins
 * (which run the timers and the tweens), the state and the cameras. The player's notes are hit by themselves meanwhile.
 *
 * What goes by the real time is taken along by hand: the music is kept where the song is, and the sounds and videos that start
 * on the way are held and go on, when it's over, from where they'd be. A script that measures time with the computer's clock
 * (`os.clock()`, `Date.now()`) can't be fooled.
 */
class SongSimulation
{
	static inline var STEP:Float = 1 / 60; //how long each frame of the song is, in seconds
	static inline var FRAME_TIME:Float = 0.045; //how much of a frame of the game goes to it
	static inline var STALLED_AFTER:Float = 30; //seconds of the song's frames without its time going on

	/**
	 * While a frame of the song that isn't the game's own is being done.
	 */
	public var stepping(default, null):Bool = false;

	/**
	 * Where it goes, in milliseconds.
	 */
	public var target(default, null):Float;

	var game:PlayState;
	var from:Float;
	var began:Float;
	var furthest:Float = Math.NEGATIVE_INFINITY;
	var stalled:Float = 0;
	var time:Float = 0; //of the frames done, in seconds
	var musicAt:Float = -1; //where the music was left, to see if a script moved it
	var frameElapsed:Float = 0; //of the game's own frame, when it's one of the song's

	var wasMuted:Bool;
	var oldMaxElapsed:Float;

	var sounds:Array<FlxSound> = [];
	#if VIDEOS_ALLOWED
	var videos:Array<SimulatedVideo> = [];
	#end

	public function new(game:PlayState, target:Float)
	{
		this.game = game;
		this.target = target;
		from = Math.min(Conductor.songPosition, target);
		began = haxe.Timer.stamp();

		wasMuted = FlxG.sound.muted;
		FlxG.sound.muted = true;
		// (the game's own frame is one of the song's too: it takes longer than this, so it counts as exactly this)
		oldMaxElapsed = FlxG.maxElapsed;
		FlxG.maxElapsed = STEP;
		makeCover();
	}

	/**
	 * Called by the song's update: does the frames that fit in this one. False if the song isn't updated on this frame.
	 */
	public function run(elapsed:Float):Bool
	{
		if(frameElapsed > 0) afterFrame(frameElapsed); //(the last one was the game's own)
		frameElapsed = 0;

		var now:Float = haxe.Timer.stamp();
		var stop:Bool = game.controls.BACK || (backend.TouchControls.touchLayout() && now - began > 0.5 && FlxG.mouse.justPressed);
		// (the keys being held are the menu's, not the song's)
		FlxG.inputs.reset();
		if(stop)
		{
			finish();
			return false;
		}

		#if VIDEOS_ALLOWED
		findVideos();
		holdVideos(); //(the one being waited for may be open by now: no frame of the song is done until it is)
		#end
		var step:Float = STEP * FlxG.timeScale;
		@:privateAccess FlxG.elapsed = step;
		var until:Float = now + FRAME_TIME;
		while(true)
		{
			if(leaving())
			{
				end();
				return true;
			}
			if(Conductor.songPosition >= target && !game.startingSong)
			{
				finish();
				return false;
			}
			if(stalled > STALLED_AFTER)
			{
				finish(Language.getPhrase('simulate_stalled', 'Simulate Scripts: the song stopped going on at {1}', [clock(Conductor.songPosition)]));
				return false;
			}
			if(haxe.Timer.stamp() >= until || waitsForVideo()) break;

			stepping = true;
			@:privateAccess game.tryUpdate(step);
			stepping = false;
			if(game.subState != null && !game.persistentUpdate)
			{
				// (a screen of the song's own, which may want the player: it's shown)
				finish(Language.getPhrase('simulate_screen', 'Simulate Scripts: the song opened a screen at {1}', [clock(Conductor.songPosition)]));
				return false;
			}
			if(leaving()) continue;
			@:privateAccess FlxG.cameras.update(step);
			FlxG.signals.postUpdate.dispatch();
			afterFrame(step);
			FlxG.signals.preUpdate.dispatch();
			@:privateAccess FlxG.plugins.update(step);
		}
		updateCover();

		// (waiting for a video, the timers and the tweens wait too: Flixel runs them on the game's frame whatever is done here)
		var waits:Bool = waitsForVideo();
		FlxG.maxElapsed = waits ? 0 : STEP;
		if(waits) return false;
		@:privateAccess FlxG.elapsed = elapsed;
		frameElapsed = elapsed;
		return true;
	}

	// The song ended, or another screen is on its way
	function leaving():Bool
		return game.endingSong || @:privateAccess FlxG.game._nextState != null;

	function afterFrame(elapsed:Float):Void
	{
		time += elapsed;
		if(Conductor.songPosition > furthest + 0.01)
		{
			furthest = Conductor.songPosition;
			stalled = 0;
		}
		else stalled += elapsed;

		holdMusic();
		holdSounds(elapsed);
		#if VIDEOS_ALLOWED holdVideos(); #end
	}

	// The music stays paused where the song is, for the scripts that look at its time. One that moves it takes the song there
	function holdMusic():Void
	{
		var music:FlxSound = FlxG.sound.music;
		if(music != null && !game.startingSong)
		{
			if(musicAt >= 0 && Math.abs(music.time - musicAt) > 1) Conductor.songPosition = music.time + Conductor.offset;
			if(music.playing) music.pause();
			musicAt = Math.max(0, Conductor.songPosition - Conductor.offset);
			music.time = musicAt;
		}
		for (voice in [game.vocals, game.opponentVocals])
			if(voice != null && voice.playing) voice.pause();
	}

	function isSongTrack(sound:FlxSound):Bool
	{
		if(sound == FlxG.sound.music || sound == game.vocals || sound == game.opponentVocals) return true;
		for (extra in game.extraVocals) if(extra.sound == sound) return true;
		return false;
	}

	// The other sounds are held, and their time goes on with the song's: they end (and tell it) when they would have
	@:access(flixel.sound.FlxSound)
	function holdSounds(elapsed:Float):Void
	{
		var i:Int = sounds.length;
		while(i-- > 0)
		{
			var sound:FlxSound = sounds[i];
			if(!sound.exists || (!sound._paused && !sound.playing)) //(stopped or destroyed by a script)
			{
				sounds.splice(i, 1);
				continue;
			}
			if(sound.playing) sound.pause();
			var at:Float = sound._time + elapsed * 1000 * sound.pitch;
			var end:Float = (sound.endTime != null) ? sound.endTime : sound.length;
			if(end > 0 && at >= end)
			{
				sounds.splice(i, 1);
				sound.stopped(); //(one that loops starts again, and is found below)
			}
			else sound._time = at;
		}

		for (sound in FlxG.sound.list.members)
			if(sound != null && sound.exists && sound.playing && !isSongTrack(sound))
			{
				sound.pause();
				if(!sounds.contains(sound)) sounds.push(sound);
			}
	}

	#if VIDEOS_ALLOWED
	/**
	 * A video was told to play (see `objects.VideoSprite`).
	 */
	public function videoPlayed(sprite:hxvlc.flixel.FlxVideoSprite, loops:Bool):Void
	{
		for (video in videos) if(video.sprite == sprite) return;
		videos.push({sprite: sprite, loops: loops, from: time, asked: haxe.Timer.stamp(), held: false});
	}

	// The ones that were playing already, and the ones scripts play without the engine's sprite (seen once they're open: a bit late)
	function findVideos():Void
	{
		for (member in game.members)
		{
			var sprite:hxvlc.flixel.FlxVideoSprite = null;
			var loops:Bool = false;
			if(Std.isOfType(member, objects.VideoSprite))
			{
				var video:objects.VideoSprite = cast member;
				sprite = video.videoSprite;
				loops = video.loops;
			}
			else if(Std.isOfType(member, hxvlc.flixel.FlxVideoSprite)) sprite = cast member;
			if(sprite == null || sprite.bitmap == null || !sprite.bitmap.isPlaying) continue;

			var known:Bool = false;
			for (video in videos) if(video.sprite == sprite) known = true;
			if(!known) videos.push({sprite: sprite, loops: loops, from: time - Math.max(0, asFloat(sprite.bitmap.time)) / 1000, asked: haxe.Timer.stamp(), held: false});
		}
	}

	static function asFloat(value:haxe.Int64):Float
		return Std.parseFloat(haxe.Int64.toStr(value));

	// (a video opens on its own time, and until then how long it is isn't known)
	function waitsForVideo():Bool
	{
		for (video in videos)
			if(!video.held && video.sprite.bitmap != null && haxe.Timer.stamp() - video.asked < 2) return true;
		return false;
	}

	static function lengthOf(video:SimulatedVideo):Float
		return asFloat(video.sprite.bitmap.length);

	function holdVideos():Void
	{
		for (video in videos.copy())
		{
			if(video.sprite.bitmap == null) //(destroyed)
			{
				videos.remove(video);
				continue;
			}
			var length:Float = lengthOf(video);
			if(length <= 0 || (!video.held && !video.sprite.bitmap.isPlaying)) continue;
			if(!video.held)
			{
				video.held = true;
				video.sprite.pause();
			}
			if(!video.loops && (time - video.from) * 1000 >= length)
			{
				videos.remove(video);
				video.sprite.bitmap.onEndReached.dispatch();
			}
		}
	}

	function releaseVideos():Void
	{
		for (video in videos)
		{
			if(video.sprite.bitmap == null) continue;
			var at:Float = (time - video.from) * 1000;
			var length:Float = lengthOf(video);
			if(video.loops && length > 0) at %= length;
			video.sprite.bitmap.time = haxe.Int64.fromFloat(Math.ffloor(at));
			if(video.held) video.sprite.resume();
		}
		videos = [];
	}
	#else
	inline function waitsForVideo():Bool return false;
	#end

	// ------------------------------------------------------------------------------------------
	// The end
	// ------------------------------------------------------------------------------------------

	// The song is given back to the player, from where it is
	function finish(?problem:String):Void
	{
		holdMusic();
		end();
		for (sound in sounds) if(sound.exists) sound.resume();
		sounds = [];
		#if VIDEOS_ALLOWED releaseVideos(); #end

		trace('Simulated the song up to ' + Math.round(Conductor.songPosition) + ' ms, ' + Math.round(time * 1000) + ' ms of it in '
			+ Math.round((haxe.Timer.stamp() - began) * 1000) + ' ms' + (problem != null ? ' (' + problem + ')' : ''));
		if(problem != null) game.addTextToDebug(problem, FlxColor.YELLOW);
		game.simulationEnded();
	}

	// Puts back what it changed, also when the song is left in the middle of it
	function end():Void
	{
		if(cover == null) return;
		FlxG.sound.muted = wasMuted;
		FlxG.maxElapsed = oldMaxElapsed;
		if(cover.parent != null) cover.parent.removeChild(cover);
		cover = null;
		game.simulation = null;
	}

	public function destroy():Void end();

	// ------------------------------------------------------------------------------------------
	// What's seen meanwhile. Over the game's window and not one of its cameras: the scripts have those, and a song's flashes at
	// this speed aren't something to look at
	// ------------------------------------------------------------------------------------------

	var cover:Sprite;
	var text:TextField;

	function makeCover():Void
	{
		cover = new Sprite();
		text = new TextField();
		text.selectable = false;
		text.mouseEnabled = false;
		text.multiline = true;
		cover.addChild(text);
		FlxG.stage.addChild(cover);
		updateCover();
	}

	function updateCover():Void
	{
		if(cover == null) return;
		var width:Float = FlxG.stage.stageWidth;
		var height:Float = FlxG.stage.stageHeight;
		var scale:Float = height / 720;
		var done:Float = FlxMath.bound((Conductor.songPosition - from) / Math.max(1, target - from), 0, 1);

		var barWidth:Float = 480 * scale;
		var barX:Float = (width - barWidth) / 2;
		var barY:Float = height / 2 + 24 * scale;
		cover.graphics.clear();
		cover.graphics.beginFill(0x000000);
		cover.graphics.drawRect(0, 0, width, height);
		cover.graphics.beginFill(0x333333);
		cover.graphics.drawRect(barX, barY, barWidth, 10 * scale);
		cover.graphics.beginFill(0xFFFFFF);
		cover.graphics.drawRect(barX, barY, barWidth * done, 10 * scale);
		cover.graphics.endFill();

		text.defaultTextFormat = new TextFormat(openfl.utils.Assets.getFont(Paths.font('vcr.ttf')).fontName, Std.int(26 * scale), 0xFFFFFF, null, null, null, null, null, TextFormatAlign.CENTER);
		text.width = width;
		text.height = 160 * scale;
		text.y = height / 2 - 70 * scale;
		text.text = Language.getPhrase('simulating_scripts', 'Simulating scripts...') + '\n' + clock(Conductor.songPosition) + ' / ' + clock(target) + '\n'
			+ (backend.TouchControls.touchLayout() ? Language.getPhrase('simulate_stop_touch', 'Tap to play from here') : Language.getPhrase('simulate_stop', 'BACK: play from here'));
	}

	static function clock(time:Float):String
		return flixel.util.FlxStringUtil.formatTime(Math.max(0, Math.floor(time / 1000)), false);
}

#if VIDEOS_ALLOWED
typedef SimulatedVideo =
{
	var sprite:hxvlc.flixel.FlxVideoSprite;
	var loops:Bool;
	var from:Float; //when it started, in seconds of the frames done
	var asked:Float; //the same by the computer's clock
	var held:Bool;
}
#end
