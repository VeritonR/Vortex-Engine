package funkin.touch.input;

/** Compiled scripts refer to the 0.9 class and its static accessors by their full names. */
class ControlsHandler
{
	public static var hasExternalInputDevice(get, never):Bool;
	public static function get_hasExternalInputDevice():Bool
		return funkin.mobile.input.ControlsHandler.hasExternalInputDevice;

	public static var usingExternalInputDevice(get, never):Bool;
	public static function get_usingExternalInputDevice():Bool
		return funkin.mobile.input.ControlsHandler.usingExternalInputDevice;
}
