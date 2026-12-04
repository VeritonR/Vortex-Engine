package funkin;

/**
 * The player's options with the names V-Slice gives them.
 */
class Preferences
{
	public static var downscroll(get, never):Bool;
	static function get_downscroll():Bool return ClientPrefs.data.downScroll;

	public static var middlescroll(get, never):Bool;
	static function get_middlescroll():Bool return ClientPrefs.data.middleScroll;

	public static var flashingLights(get, never):Bool;
	static function get_flashingLights():Bool return ClientPrefs.data.flashing;

	public static var zoomCamera(get, never):Bool;
	static function get_zoomCamera():Bool return ClientPrefs.data.camZooms;

	public static var naughtyness(get, never):Bool;
	static function get_naughtyness():Bool return ClientPrefs.data.naughtyness;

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
	public static var shouldHideMouse:Bool = true;
	public static var fancyPreview:Bool = true;
	public static var previewOnSave:Bool = true;

	public static var autoPause(get, never):Bool;
	static function get_autoPause():Bool return ClientPrefs.data.autoPause;

	public static var framerate(get, never):Int;
	static function get_framerate():Int return ClientPrefs.data.framerate;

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

	public static var unlockedFramerate(get, never):Bool;
	static function get_unlockedFramerate():Bool return false;

	// What the phone vibrates for: 0 nothing, 1 the notes, 2 all (the engine's "Vibrations", see `funkin.util.HapticUtil`)
	public static var hapticsMode(get, never):Int;
	static function get_hapticsMode():Int return funkin.util.HapticUtil.hapticsMode;
	public static var hapticsIntensityMultiplier(get, never):Float;
	static function get_hapticsIntensityMultiplier():Float return 1.0;

	/**
	 * How visible the dark lanes behind the arrows are, from 0 to 100 (the engine's "Lane Underlay": 0 when it's off).
	 */
	public static var strumlineBackgroundOpacity(get, never):Int;
	static function get_strumlineBackgroundOpacity():Int
	{
		if(!ClientPrefs.data.laneUnderlay) return 0;
		var game:states.PlayState = states.PlayState.instance;
		return Std.int(((game != null) ? game.laneUnderlayAlpha : 0.5) * 100);
	}

	public static var enabledDiscordRPC(get, never):Bool;
	static function get_enabledDiscordRPC():Bool return ClientPrefs.data.discordRPC;

	public static var debugDisplayBGOpacity(get, never):Int;
	static function get_debugDisplayBGOpacity():Int return 50;

	public static var autoFullscreen(get, never):Bool;
	static function get_autoFullscreen():Bool return false;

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
