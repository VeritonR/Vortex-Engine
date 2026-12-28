package backend;

import flixel.FlxCamera;

/**
 * A menu's background (`images/menuDesat.png`), in its place on the window.
 *
 * What the engine's own drawing is about is on its right (1680x756, the last 1344 are what a 16:9 screen is for): it goes by the right
 * edge of the window, and wider ones show more of its left. Any other one (a mod's, the ones of a time of the year) is in the middle.
 */
class MenuPicture extends FlxSprite
{
	var placedFor:Float = -1;

	public function new(image:String = 'menuDesat')
	{
		super();
		loadGraphic(Paths.image(image));
		antialiasing = ClientPrefs.data.antialiasing;
		follow();
	}

	override public function draw():Void
	{
		follow();
		super.draw();
	}

	// (only when the window changes: a script can move it)
	function follow():Void
	{
		var shown:Float = GameScaleMode.shownArea().width;
		if(shown == placedFor) return;
		placedFor = shown;
		screenCenter();
		x = placeX(this, FlxG.width / 2, shown);
	}

	/**
	 * Where a background goes, from side to side, on something `shown` wide with its middle at `middle`.
	 */
	public static function placeX(sprite:FlxSprite, middle:Float, shown:Float):Float
	{
		if(isEngines(sprite.graphic) && sprite.width > shown) return middle + shown / 2 - sprite.width;
		return middle - sprite.width / 2;
	}

	static final NAMES:Array<String> = ['menuBG', 'menuBGBlue', 'menuBGMagenta', 'menuDesat', 'menuDark'];

	/** If it's one of the menus' backgrounds, the game's or the ones of a time of the year. */
	public static function isGames(graphic:flixel.graphics.FlxGraphic):Bool
	{
		if(graphic == null || graphic.key == null) return false;
		#if MODS_ALLOWED if(Paths.isModImage(graphic.key)) return false; #end
		return NAMES.contains(haxe.io.Path.withoutDirectory(haxe.io.Path.withoutExtension(graphic.key)));
	}

	/** If it's one with the engine's own drawing. */
	public static function isEngines(graphic:flixel.graphics.FlxGraphic):Bool
		return isGames(graphic) && graphic.key.indexOf('seasonal/') < 0;
}
