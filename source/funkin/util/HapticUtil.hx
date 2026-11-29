package funkin.util;

/**
 * V-Slice's vibration, on phones (Android: what the phone has, without the strength). "Vibrations" on the Mobile Options says
 * what for: nothing, the notes only (the ones that ask with `NOTES_ONLY`) or all.
 */
class HapticUtil
{
	public static var amplitudeTween:FlxTween = null;
	public static var defaultVibrationPreset(get, never):Dynamic;
	static function get_defaultVibrationPreset():Dynamic return {period: 0.1, duration: 0.1, amplitude: 0.5, sharpness: 1};

	public static var hapticsAvailable(get, never):Bool;
	static function get_hapticsAvailable():Bool return #if android true #else false #end;

	// (V-Slice's `Preferences.hapticsMode`)
	public static var hapticsMode(get, never):Int;
	static function get_hapticsMode():Int
	{
		return switch(ClientPrefs.data.vibrations)
		{
			case 'Off': HapticsMode.NONE;
			case 'Notes Only': HapticsMode.NOTES_ONLY;
			default: HapticsMode.ALL;
		}
	}

	/**
	 * @param period 	Seconds of each pulse, for a vibration made of them (0: a single one).
	 * @param duration 	Seconds it lasts.
	 * @param targetHapticsModes 	The settings it's done for (only "All" if not given).
	 */
	public static function vibrate(period:Float = 0.1, duration:Float = 0.1, amplitude:Float = 0.5, sharpness:Float = 1, ?targetHapticsModes:Array<Dynamic>):Void
	{
		if(!hapticsAvailable || amplitude <= 0 || duration <= 0) return;
		var modes:Array<Dynamic> = (targetHapticsModes != null) ? targetHapticsModes : [HapticsMode.ALL];
		if(!modes.contains(hapticsMode)) return;

		#if android
		lime.ui.Haptic.vibrate(Std.int(Math.max(0, period) * 1000), Std.int(Math.max(1, duration * 1000)));
		#end
	}

	public static function vibrateByPreset(?vibrationPreset:Dynamic):Void
	{
		var preset:Dynamic = (vibrationPreset != null) ? vibrationPreset : defaultVibrationPreset;
		vibrate(preset.period, preset.duration, preset.amplitude, preset.sharpness);
	}

	/**
	 * Small vibrations getting stronger for some time, then a strong one.
	 */
	public static function increasingVibrate(startAmplitude:Float, targetAmplitude:Float, tweenDuration:Float = 1):Void
	{
		if(!hapticsAvailable) return;
		if(amplitudeTween != null) amplitudeTween.cancel();

		amplitudeTween = FlxTween.num(startAmplitude, targetAmplitude, tweenDuration, {
			onComplete: (_) -> vibrate(0.1, 0.1, targetAmplitude * 2)
		}, (amplitude:Float) -> vibrate(0, 0.01, amplitude));
	}

	public static function stopVibration():Void
	{
		if(amplitudeTween != null) amplitudeTween.cancel();
		amplitudeTween = null;
	}
}

// (V-Slice's, for scripts: see the import of it on V-Slice)
/**
 * An abstract for vibrations preference.
 */
enum abstract HapticsMode(Int) from Int to Int
{
	/**
	 * Haptics are completely disabled.
	 */
	public var NONE:Int = 0;

	/**
	 * Only note haptics are enabled.
	 */
	public var NOTES_ONLY:Int = 1;

	/**
	 * All the haptics are enabled.
	 */
	public var ALL:Int = 2;
}
