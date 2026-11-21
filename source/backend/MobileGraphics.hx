package backend;

#if android
@:cppFileCode('#include <dlfcn.h>\nstatic int vortexSwapInterval(int set, int value)\n{\n	void* lime = dlopen("liblime.so", RTLD_NOW);\n	if (!lime) return -100;\n	typedef int (*SetSwap)(int);\n	typedef int (*GetSwap)(void);\n	GetSwap get = (GetSwap)dlsym(lime, "SDL_GL_GetSwapInterval");\n	if (set)\n	{\n		SetSwap change = (SetSwap)dlsym(lime, "SDL_GL_SetSwapInterval");\n		if (change) change(value);\n	}\n	return get ? get() : -100;\n}\n')
#end

/**
 * The "Render Resolution" option (Graphics, phones only): how many lines of pixels the game is drawn at. A phone's screen has
 * many more pixels than the game's 1280x720 (2400x1080 is 2.6 million, drawn again for every layer of a stage), and filling them
 * is what slows its graphics card down; drawn at fewer, the phone's screen stretches it by itself, at no cost.
 * "720p" is as many lines as the game has, which is the default: what's drawn above that is the art made bigger.
 */
class MobileGraphics
{
	public static final RESOLUTIONS:Array<String> = ['Native', '1080p', '900p', '720p', '540p'];

	/**
	 * Turns the screen's VSync off on Android. SDL can turn it back on by itself after the app leaves the screen and comes back
	 * (V-Slice turns it off again there for the same reason): with it on, a phone that can't keep 60 FPS drops straight to 30.
	 */
	public static function keepVSyncOff():Void
	{
		#if android
		turnVSyncOff('start');
		FlxG.signals.focusGained.add(function() turnVSyncOff('back on the screen'));
		FlxG.signals.focusLost.add(function() turnVSyncOff('left the screen'));
		#end
	}

	#if android
	static function turnVSyncOff(when:String):Void
	{
		var before:Int = untyped __cpp__('vortexSwapInterval(0, 0)');
		if(before == 0) return;
		var after:Int = untyped __cpp__('vortexSwapInterval(1, 0)');
		trace('VSync ($when): was $before, now $after');
	}
	#end

	/**
	 * Draws the game at the option's resolution. Nothing on computers.
	 */
	public static function apply():Void
	{
		#if android
		var lines:Int = switch(ClientPrefs.data.renderResolution)
		{
			case '1080p': 1080;
			case '900p': 900;
			case '720p': 720;
			case '540p': 540;
			default: 0;
		}
		try
		{
			var setLines:Dynamic = lime.system.JNI.createStaticMethod('com/veriton/vortexengine/RenderScale', 'setLines', '(I)V');
			if(setLines != null) setLines(lines);
		}
		catch(e:Dynamic)
		{
			trace('Could not change the resolution: $e');
		}
		#end
	}
}
