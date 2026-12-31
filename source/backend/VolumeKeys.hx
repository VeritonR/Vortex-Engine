package backend;

import flixel.input.keyboard.FlxKey;
import flixel.system.frontEnds.SoundFrontEnd;
import flixel.text.FlxInputText;

/**
 * Flixel's sounds (`FlxG.sound`), with volume keys that reach any volume: a tap goes to the next 5%, and held down the volume goes up
 * or down, 1% at a time, until the key is let go. Flixel's only had ten volumes, one each time a key was let go. What scripts use is the same (`volumeUpKeys`, `changeVolume()`...).
 */
class VolumeKeys extends SoundFrontEnd
{
	/** The volumes a tap goes through: 20, one for each block of the bar. */
	static inline var STEPS:Int = 20;
	/** How long a key is held until the volume starts going, and how much it goes in a second. */
	static inline var WAIT:Float = 0.25;
	static inline var SPEED:Float = 0.4;

	// 1 up, -1 down, 0 when no key is held
	var way:Int = 0;
	var held:Float = 0;
	var going:Float = 0;
	var last:Float = 0;

	/** The game's sounds from now on. Right after flixel made its own, before anything uses it. */
	public static function install():Void
	{
		@:privateAccess FlxG.sound = new VolumeKeys();
	}

	override function update(elapsed:Float):Void
	{
		if(music != null && music.active) music.update(elapsed);
		if(list != null && list.active) list.update(elapsed);

		// (the real time: a script that slows the game down doesn't slow the keys)
		var now:Float = haxe.Timer.stamp();
		var passed:Float = Math.min(now - last, 0.1);
		last = now;

		if(FlxInputText.globalManager.isTyping)
		{
			way = 0;
			return;
		}
		if(muteKeys != null && FlxG.keys.anyJustReleased(muteKeys)) toggleMuted();

		if(volumeUpKeys != null && FlxG.keys.anyJustPressed(volumeUpKeys)) start(1);
		else if(volumeDownKeys != null && FlxG.keys.anyJustPressed(volumeDownKeys)) start(-1);
		else if(way != 0) hold(passed);
	}

	function start(way:Int):Void
	{
		this.way = way;
		held = 0;
		// (from between two of them, where holding the key left it, to the next one on that side)
		var step:Float = rounded(volume) * STEPS;
		var next:Float = (way > 0) ? Math.floor(step + 0.001) + 1 : Math.ceil(step - 0.001) - 1;
		going = rounded(FlxMath.bound(next / STEPS, 0, 1));
		changeVolume(going - volume);
		volume = going;
	}

	function hold(passed:Float):Void
	{
		var keys:Array<FlxKey> = (way > 0) ? volumeUpKeys : volumeDownKeys;
		if(keys == null || !FlxG.keys.anyPressed(keys))
		{
			// (heard once more where it stopped, not all the way there)
			if(held > WAIT && keys != null && keys.length > 0) showSoundTray(way > 0);
			way = 0;
			return;
		}

		held += passed;
		if(held <= WAIT) return;

		going = FlxMath.bound(going + SPEED * passed * way, 0, 1);
		var next:Float = rounded(going);
		if(next != volume) volume = next;
		#if FLX_SOUND_TRAY
		if(soundTrayEnabled && FlxG.game.soundTray != null) FlxG.game.soundTray.showAnim(volume);
		#end
		if(going == 0 || going == 1)
		{
			showSoundTray(way > 0);
			way = 0;
		}
	}

	// (the volume is the number the bar shows)
	static inline function rounded(value:Float):Float
		return Math.round(value * 100) / 100;
}
