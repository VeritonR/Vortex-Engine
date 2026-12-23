package backend;

import flixel.util.FlxColor;

/**
 * The color of the window's title bar and edge (the "Window Color" option, only on Windows).
 *
 * Windows 11 takes any color. Windows 10 only has the light and the dark one: a color is the dark one there.
 */
class WindowColor
{
	static final COLORS:Map<String, FlxColor> = [
		'Black' => 0xFF000000,
		'Red' => 0xFFFF0000,
		'Orange' => 0xFFFFA500,
		'Yellow' => 0xFFFFE000,
		'Green' => 0xFF00FF00,
		'Cyan' => 0xFF00E5FF,
		'Blue' => 0xFF1E5BFF,
		'Purple' => 0xFF7A1FE0,
		'Pink' => 0xFFFF7AC0
	];

	/** What the window has now. */
	public static var shown(default, null):String = 'Default';

	/** What can be chosen on this version of Windows. */
	public static function choices():Array<String>
	{
		var list:Array<String> = ['Default', 'Dark'];
		if(Native.windowTakesColors()) list = list.concat(['Black', 'Red', 'Orange', 'Yellow', 'Green', 'Cyan', 'Blue', 'Purple', 'Pink']);
		return list;
	}

	public static function apply():Void
	{
		var name:String = ClientPrefs.data.windowColor;
		if(name == shown) return; //(the usual window isn't touched at all)

		var done:Bool;
		if(COLORS.exists(name))
		{
			var color:FlxColor = COLORS.get(name);
			// (black letters and buttons on the light ones)
			var light:Bool = (color.red * 0.299 + color.green * 0.587 + color.blue * 0.114) > 140;
			done = Native.colorWindow(!light, color, light ? FlxColor.BLACK : FlxColor.WHITE);
		}
		else done = Native.colorWindow(name == 'Dark', null, null);
		if(done) shown = name;
	}
}
