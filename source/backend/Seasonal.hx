package backend;

/**
 * Themes of a time of the year, by the date of the computer. In December the menus have the Christmas ones: the backgrounds
 * (`menuBG` and its colors), and on the main menu the gifts in the snow (`snowbg`) and snow falling (objects.MenuSnow).
 * On January 1 they're the usual ones again.
 *
 * Their pictures are inside the game (`assets/seasonal/<theme>/images`, built into it by `Project.xml`), not loose in its
 * folder: they're a surprise. `Paths.image()` gives them in place of the usual ones while it's their time, unless a mod has
 * its own picture with that name (a mod's menu stays the mod's).
 *
 * The `SEASONAL_THEMES` line of `Project.xml` turns all of it on: without it, the menus are always the usual ones. The "Holiday
 * Themes" option (Interface) turns it off for a player.
 */
class Seasonal
{
	/**
	 * A date to take as today's, for tests (DirectPlay's `--date=2026-12-25`).
	 */
	public static var fakeDate:Date = null;

	// The pictures the Christmas theme has (in assets/seasonal/christmas/images)
	static final CHRISTMAS_IMAGES:Array<String> = ['menuBG', 'menuBGBlue', 'menuBGMagenta', 'menuDark', 'menuDesat', 'snowbg', 'snow'];

	/**
	 * If it's the time of the Christmas theme: December.
	 */
	public static var christmas(get, never):Bool;
	static function get_christmas():Bool
	{
		#if SEASONAL_THEMES
		if (ClientPrefs.data != null && !ClientPrefs.data.seasonalThemes) return false;
		var today:Date = (fakeDate != null) ? fakeDate : Date.now();
		return today.getMonth() == 11;
		#else
		return false;
		#end
	}

	/**
	 * Where the picture of a theme is, in place of the game's (`images/menuBG.png`): `assets/seasonal/christmas/images/menuBG.png`.
	 * Null when it isn't the time of a theme, the theme has no picture with that name, or a mod has one.
	 */
	public static function imageFor(key:String):String
	{
		#if SEASONAL_THEMES
		if (!christmas || !key.startsWith('images/') || !key.endsWith('.png')) return null;
		if (!CHRISTMAS_IMAGES.contains(key.substring('images/'.length, key.length - '.png'.length))) return null;
		if (modHasImage(key)) return null;
		return 'assets/seasonal/christmas/' + key;
		#else
		return null;
		#end
	}

	/**
	 * If a mod has its own picture with that name ("images/menuBG.png"), which it shows in place of the game's: one in the mods'
	 * folder. The game's own don't count: a V-Slice mod is given the base game's pictures when it doesn't have its own (see
	 * `Paths.findInMods()`), which are the usual ones. After a menu with a V-Slice mod picked (Freeplay), the main menu found the
	 * usual background that way and took it for the mod's: back on it, it had the usual pictures with the snow falling on them.
	 */
	public static function modHasImage(key:String):Bool
	{
		#if MODS_ALLOWED
		// (kept until the next screen: a picture no mod has is looked for in every folder of every mod, and menus ask for the same ones)
		if (!clearing)
		{
			clearing = true;
			FlxG.signals.preStateSwitch.add(() -> answers.clear());
			FlxG.signals.preStateCreate.add(_ -> answers.clear());
		}
		var asked:String = Mods.currentModDirectory + '|' + Paths.scriptModDirectory + '|' + key;
		var known:Null<Bool> = answers.get(asked);
		if (known != null) return known;

		var modded:String = Paths.modFolders(key);
		var folder:String = haxe.io.Path.addTrailingSlash(haxe.io.Path.normalize(Paths.mods())).toLowerCase();
		var has:Bool = modded != null && FileSystem.exists(modded) && haxe.io.Path.normalize(modded).toLowerCase().startsWith(folder);
		answers.set(asked, has);
		return has;
		#else
		return false;
		#end
	}

	#if MODS_ALLOWED
	static var answers:Map<String, Bool> = [];
	static var clearing:Bool = false;
	#end
}
