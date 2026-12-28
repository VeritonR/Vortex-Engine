package funkin;

/**
 * The player's options with the names V-Slice gives them.
 */
#if (windows && cpp)
@:cppFileCode('#include <windows.h>
static int vortexSetVSync(int mode) {
	HMODULE gl = GetModuleHandleW(L"opengl32.dll");
	if (!gl) return 0;
	typedef PROC (WINAPI *Lookup)(LPCSTR);
	Lookup lookup = (Lookup)GetProcAddress(gl, "wglGetProcAddress");
	if (!lookup) return 0;
	typedef BOOL (WINAPI *SetInterval)(int);
	typedef int (WINAPI *GetInterval)();
	SetInterval set = (SetInterval)lookup("wglSwapIntervalEXT");
	GetInterval get = (GetInterval)lookup("wglGetSwapIntervalEXT");
	if ((uintptr_t)set <= 3 || (intptr_t)set == -1 || (uintptr_t)get <= 3 || (intptr_t)get == -1) return 0;
	set(mode);
	return get();
}')
#end
class Preferences
{
	public static var vsyncMode(get, set):Int;
	static function get_vsyncMode():Int return ClientPrefs.data.vsyncMode;
	static function set_vsyncMode(value:Int):Int
	{
		var before = get_vsyncMode();
		ClientPrefs.data.vsyncMode = applyVSync(value);
		ClientPrefs.applyFramerate(); //(who sets the pace changes with it)
		if(get_vsyncMode() != before) ClientPrefs.saveSettings(); //(scripts set it on every frame: the save was written each time)
		return ClientPrefs.data.vsyncMode;
	}

	public static function applyVSync(value:Int):Int
	{
		#if (windows && cpp)
		if(value < -1 || value > 1) return get_vsyncMode();
		return untyped __cpp__('vortexSetVSync({0})', value);
		#else
		return 0;
		#end
	}

	public static var autoFullscreen(get, set):Bool;
	static function get_autoFullscreen():Bool return ClientPrefs.data.windowMode == 'Fullscreen';
	static function set_autoFullscreen(value:Bool):Bool
	{
		var before = get_autoFullscreen();
		ClientPrefs.data.windowMode = value ? 'Fullscreen' : 'Windowed';
		if(get_autoFullscreen() != before) ClientPrefs.saveSettings();
		return value;
	}

	public static var downscroll(get, set):Bool;
	static function get_downscroll():Bool return ClientPrefs.data.downScroll;
	static function set_downscroll(value:Bool):Bool
	{
		var before = get_downscroll();
		ClientPrefs.data.downScroll = value;
		if(get_downscroll() != before) ClientPrefs.saveSettings();
		return ClientPrefs.data.downScroll;
	}

	public static var middlescroll(get, never):Bool;
	static function get_middlescroll():Bool return ClientPrefs.data.middleScroll;

	public static var flashingLights(get, set):Bool;
	static function get_flashingLights():Bool return ClientPrefs.data.flashing;
	static function set_flashingLights(value:Bool):Bool
	{
		var before = get_flashingLights();
		ClientPrefs.data.flashing = value;
		if(get_flashingLights() != before) ClientPrefs.saveSettings();
		return ClientPrefs.data.flashing;
	}

	public static var zoomCamera(get, set):Bool;
	static function get_zoomCamera():Bool return ClientPrefs.data.camZooms;
	static function set_zoomCamera(value:Bool):Bool
	{
		var before = get_zoomCamera();
		ClientPrefs.data.camZooms = value;
		if(get_zoomCamera() != before) ClientPrefs.saveSettings();
		return ClientPrefs.data.camZooms;
	}

	public static var naughtyness(get, set):Bool;
	static function get_naughtyness():Bool return ClientPrefs.data.naughtyness;
	static function set_naughtyness(value:Bool):Bool
	{
		var before = get_naughtyness();
		ClientPrefs.data.naughtyness = value;
		if(get_naughtyness() != before) ClientPrefs.saveSettings();
		return ClientPrefs.data.naughtyness;
	}

	public static var subtitles(get, never):Bool;
	static function get_subtitles():Bool return ClientPrefs.data.subtitles;

	// How the arrows are laid out on a phone's screen
	// (the engine's "Touch Controls" option: its "Hitbox" is V-Slice's "Four Lanes"; the other layouts of V-Slice are kept until the
	// game closes, for its menu of layouts)
	public static var controlsScheme(get, set):String;
	static var otherScheme:Null<String> = null;
	static function get_controlsScheme():String
	{
		// Upstream exposes this preference only on mobile. HUD scripts also read it on desktop.
		if(!backend.TouchControls.phoneInterface()) return null;
		if(otherScheme != null) return otherScheme;
		return (ClientPrefs.data.touchControls == 'Hitbox') ? 'Four Lanes' : 'Arrows';
	}
	static function set_controlsScheme(value:String):String
	{
		otherScheme = null;
		switch(value)
		{
			case 'Four Lanes': ClientPrefs.data.touchControls = 'Hitbox';
			case 'Arrows': ClientPrefs.data.touchControls = 'Arrows';
			default: otherScheme = value;
		}
		ClientPrefs.saveSettings();
		return value;
	}

	// V-Slice's options of its screenshots (F3), kept until the game closes
	public static var shouldHideMouse(get, set):Bool;
	static function get_shouldHideMouse():Bool return ClientPrefs.data.shouldHideMouse;
	static function set_shouldHideMouse(value:Bool):Bool
	{
		var before = get_shouldHideMouse();
		ClientPrefs.data.shouldHideMouse = value;
		if(get_shouldHideMouse() != before) ClientPrefs.saveSettings();
		return ClientPrefs.data.shouldHideMouse;
	}
	public static var fancyPreview:Bool = true;
	public static var previewOnSave:Bool = true;

	public static var autoPause(get, set):Bool;
	static function get_autoPause():Bool return ClientPrefs.data.autoPause;
	static function set_autoPause(value:Bool):Bool
	{
		var before = get_autoPause();
		ClientPrefs.data.autoPause = value;
		flixel.FlxG.autoPause = value;
		if(get_autoPause() != before) ClientPrefs.saveSettings();
		return ClientPrefs.data.autoPause;
	}

	public static var framerate(get, set):Int;
	static function get_framerate():Int return ClientPrefs.data.framerate;
	static function set_framerate(value:Int):Int
	{
		var before = get_framerate();
		ClientPrefs.data.framerate = Std.int(flixel.math.FlxMath.bound(value, 30, 320));
		ClientPrefs.applyFramerate();
		if(get_framerate() != before) ClientPrefs.saveSettings();
		return ClientPrefs.data.framerate;
	}

	public static var globalOffset(get, never):Int;
	static function get_globalOffset():Int return ClientPrefs.data.noteOffset;

	public static var ghostTapping(get, never):Bool;
	static function get_ghostTapping():Bool return ClientPrefs.data.ghostTapping;

	public static var antialiasing(get, never):Bool;
	static function get_antialiasing():Bool return ClientPrefs.data.antialiasing;

	public static var shaders(get, never):Bool;
	static function get_shaders():Bool return ClientPrefs.data.shaders;

	public static var debugDisplay(get, never):Bool;
	static function get_debugDisplay():Bool return ClientPrefs.data.showFPS;

	public static var unlockedFramerate(get, set):Bool;
	static function get_unlockedFramerate():Bool return ClientPrefs.data.unlockedFramerate;
	static function set_unlockedFramerate(value:Bool):Bool
	{
		var before = get_unlockedFramerate();
		ClientPrefs.data.unlockedFramerate = value;
		ClientPrefs.applyFramerate();
		if(get_unlockedFramerate() != before) ClientPrefs.saveSettings();
		return ClientPrefs.data.unlockedFramerate;
	}

	// What the phone vibrates for: 0 nothing, 1 the notes, 2 all (the engine's "Vibrations", see `funkin.util.HapticUtil`)
	public static var hapticsMode(get, never):Int;
	static function get_hapticsMode():Int return funkin.util.HapticUtil.hapticsMode;
	public static var hapticsIntensityMultiplier(get, never):Float;
	static function get_hapticsIntensityMultiplier():Float return 1.0;

	/**
	 * How visible the dark lanes behind the arrows are, from 0 to 100 (the engine's "Lane Underlay": 0 when it's off).
	 */
	public static var strumlineBackgroundOpacity(get, set):Int;
	static function set_strumlineBackgroundOpacity(value:Int):Int
	{
		var before = get_strumlineBackgroundOpacity();
		value = Std.int(flixel.math.FlxMath.bound(value, 0, 100));
		ClientPrefs.data.laneUnderlay = value > 0;
		if(value > 0) ClientPrefs.data.laneUnderlayAlpha = value / 100;
		if(states.PlayState.instance != null) states.PlayState.instance.setLaneUnderlay(value > 0, value / 100);
		if(get_strumlineBackgroundOpacity() != before) ClientPrefs.saveSettings();
		return value;
	}
	static function get_strumlineBackgroundOpacity():Int
	{
		if(!ClientPrefs.data.laneUnderlay) return 0;
		var game:states.PlayState = states.PlayState.instance;
		return Std.int(((game != null) ? game.laneUnderlayAlpha : ClientPrefs.data.laneUnderlayAlpha) * 100);
	}

	public static var enabledDiscordRPC(get, never):Bool;
	static function get_enabledDiscordRPC():Bool return ClientPrefs.data.discordRPC;

	public static var debugDisplayBGOpacity(get, never):Int;
	static function get_debugDisplayBGOpacity():Int return 50;

	// (the phone's screen going off by itself during songs: the engine keeps it on)
	public static var screenTimeout(get, never):Bool;
	static function get_screenTimeout():Bool return false;

	// (no ads here)
	public static var noAds(get, never):Bool;
	static function get_noAds():Bool return true;

	// (the options are the engine's, already loaded and applied)
	public static function init():Void {}
	public static function toggleDiscordRPC(?enabled:Bool):Void {}
	public static function setDebugDisplayMode(?mode:Dynamic):Void {}
}
