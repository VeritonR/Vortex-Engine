package funkin.play;

/**
 * V-Slice's countdown, which is Psych's own here. Scripts that stopped it to show something use this to start it afterwards.
 */
class Countdown
{
	/**
	 * The step the countdown is at: BEFORE it starts, THREE, TWO, ONE, GO, and AFTER it's over.
	 */
	public static var countdownStep(get, never):String;
	static function get_countdownStep():String
	{
		var game:states.PlayState = states.PlayState.instance;
		if(game == null || !@:privateAccess game.startedCountdown) return CountdownStep.BEFORE;
		if(!game.startingSong) return CountdownStep.AFTER;
		var timer:flixel.util.FlxTimer = countdownTimer();
		var ticks:Int = (timer != null) ? timer.elapsedLoops : 0;
		return [CountdownStep.BEFORE, CountdownStep.THREE, CountdownStep.TWO, CountdownStep.ONE, CountdownStep.GO][ticks] ?? CountdownStep.AFTER;
	}

	public static var soundSuffix:String = '';
	public static var graphicSuffix:String = '';

	/**
	 * Starts the countdown of the song, returns false if there's no song to start.
	 */
	public static function performCountdown():Bool
	{
		var game:states.PlayState = states.PlayState.instance;
		if(game == null) return false;

		game.inCutscene = false;
		game.startCountdown();
		return true;
	}

	/**
	 * Stops the countdown on the tick it's at, until `resumeCountdown()`.
	 */
	public static function pauseCountdown():Void
	{
		var timer:flixel.util.FlxTimer = countdownTimer();
		if(timer != null && !timer.finished) timer.active = false;
	}

	public static function resumeCountdown():Void
	{
		var timer:flixel.util.FlxTimer = countdownTimer();
		if(timer != null && !timer.finished) timer.active = true;
	}

	/**
	 * Takes away the rest of the countdown's ticks (like on V-Slice, the song still starts when its time comes).
	 */
	public static function stopCountdown():Void
	{
		var timer:flixel.util.FlxTimer = countdownTimer();
		if(timer != null) timer.cancel();
	}

	/**
	 * Stops the countdown and starts the song right away (Ejected, Soulless, Monster... do it as soon as the countdown starts).
	 */
	public static function skipCountdown():Void
	{
		stopCountdown();

		var game:states.PlayState = states.PlayState.instance;
		if(game != null && game.startingSong && @:privateAccess game.startedCountdown) backend.Conductor.songPosition = backend.Conductor.offset;
	}

	/**
	 * Starts the countdown's ticks over, if it's still going.
	 */
	public static function resetCountdown():Void
	{
		var timer:flixel.util.FlxTimer = countdownTimer();
		if(timer != null && !timer.finished) timer.reset();
	}

	/**
	 * The note style the next calls take their images and sounds from (the song's), forgotten with `reset()`.
	 */
	static var noteStyle:funkin.play.notes.notestyle.NoteStyle = null;

	public static function reset():Void
	{
		noteStyle = null;
	}

	static function style():funkin.play.notes.notestyle.NoteStyle
	{
		if(noteStyle != null) return noteStyle;
		var game:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(game != null) noteStyle = game.noteStyle;
		if(noteStyle == null) noteStyle = funkin.data.notestyle.NoteStyleRegistry.instance.fetchDefault();
		return noteStyle;
	}

	/**
	 * Shows the image of a step of the countdown ("THREE", "TWO", "ONE", "GO") of the song's note style on the HUD, fading out in a beat,
	 * like the countdown does (scripts that make a countdown of their own call it).
	 */
	public static function showCountdownGraphic(step:Dynamic):Void
	{
		var name:String = Std.string(step);
		var noteStyle = style();
		var game:states.PlayState = states.PlayState.instance;
		if(noteStyle == null || game == null) return;

		var sprite:funkin.graphics.FunkinSprite = noteStyle.buildCountdownSprite(name);
		if(sprite == null) return;

		var ease:Float->Float = flixel.tweens.FlxEase.cubeInOut;
		if(noteStyle.isCountdownSpritePixel(name)) ease = (t:Float) -> Math.floor(t * 8) / 8;
		FlxTween.tween(sprite, {alpha: 0}, backend.Conductor.crochet / 1000, {ease: ease, onComplete: (_) -> sprite.destroy()});

		sprite.cameras = [game.camHUD];
		game.add(sprite);
		sprite.screenCenter();
		var offsets:Array<Float> = noteStyle.getCountdownSpriteOffsets(name);
		sprite.x += offsets[0];
		sprite.y += offsets[1];
	}

	/**
	 * Plays the sound of a step of the countdown of the song's note style.
	 */
	public static function playCountdownSound(step:Dynamic):FlxSound
	{
		var noteStyle = style();
		var sound:Dynamic = (noteStyle != null) ? noteStyle.getCountdownSoundPath(Std.string(step)) : null;
		if(sound == null) return null;
		return funkin.audio.FunkinSound.playOnce(sound, 0.6);
	}

	/**
	 * The step after one: BEFORE, THREE, TWO, ONE, GO, AFTER.
	 */
	public static function decrement(step:Dynamic):String
	{
		return switch(Std.string(step))
		{
			case 'BEFORE': CountdownStep.THREE;
			case 'THREE': CountdownStep.TWO;
			case 'TWO': CountdownStep.ONE;
			case 'ONE': CountdownStep.GO;
			default: CountdownStep.AFTER;
		}
	}

	static function countdownTimer():flixel.util.FlxTimer
	{
		var game:states.PlayState = states.PlayState.instance;
		return (game != null) ? @:privateAccess game.startTimer : null;
	}
}

/**
 * The steps of the countdown before a song, as V-Slice scripts name them (the `step` of a `CountdownScriptEvent` is one of these).
 */
class CountdownStep
{
	public static var BEFORE:String = 'BEFORE';
	public static var THREE:String = 'THREE';
	public static var TWO:String = 'TWO';
	public static var ONE:String = 'ONE';
	public static var GO:String = 'GO';
	public static var AFTER:String = 'AFTER';
}
