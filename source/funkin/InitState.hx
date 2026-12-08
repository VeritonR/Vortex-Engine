package funkin;

/**
 * V-Slice 0.9's first screen of the game, which a mod can tell to open a title screen of its own instead of the game's
 * (`InitState.customTitleState = () -> new MyTitle()`) the next time the game starts.
 *
 * The engine has its own start and menus, and a mod's module only starts with its mod: what the scripts set here is kept, and
 * not used to replace the engine's title screen.
 */
class InitState
{
	public static var customTitleState:Dynamic = null;
	public static var customTitleStateAssetsQuery:Dynamic = null;

	public static function resetTitleState():Void
	{
		customTitleState = null;
		customTitleStateAssetsQuery = null;
	}
}
