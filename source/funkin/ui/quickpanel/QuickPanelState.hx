package funkin.ui.quickpanel;

/**
 * V-Slice 0.9's quick panel (a menu of shortcuts). The engine doesn't have it: what its buttons' scripts call (`stopMusic()`) is
 * here so they load. See `PanelEntry`.
 */
class QuickPanelState
{
	public static var instance:QuickPanelState = null;
	public static final DEFAULT_PANEL_ID:String = 'default';

	public static function stopMusic():Void
	{
		if(FlxG.sound.music != null) FlxG.sound.music.stop();
	}

	public static function queryAssets(type:Dynamic):Array<Dynamic> return [];
	public static function queryPanelAssets(type:Dynamic, ?panelId:String):Array<Dynamic> return [];
}
