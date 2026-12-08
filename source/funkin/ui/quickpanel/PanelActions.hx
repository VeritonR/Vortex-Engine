package funkin.ui.quickpanel;

/**
 * V-Slice 0.9's actions of its quick panel's buttons, by name (scripts add their own with `register()`). See `PanelEntry`.
 */
class PanelActions
{
	static final actions:Map<String, Void->Void> = [
		'none' => () -> {},
		'exitToTitle' => () -> backend.MusicBeatState.switchState(new states.TitleState()),
		'freeplay' => () -> backend.MusicBeatState.switchState(new states.FreeplayState()),
		'options' => () -> backend.MusicBeatState.switchState(new options.OptionsState()),
		'mods' => () -> backend.MusicBeatState.switchState(new states.ModsMenuState())
	];

	public static function register(id:String, action:Void->Void):Void actions.set(id, action);
	public static function unregister(id:String):Void actions.remove(id);
	public static function exists(id:String):Bool return actions.exists(id);

	public static function run(id:String):Void
	{
		var action:Void->Void = actions.get(id);
		if(action == null)
		{
			trace('[QUICKPANEL] Unknown action: $id');
			return;
		}
		action();
	}
}
