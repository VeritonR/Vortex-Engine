package funkin.ui.quickpanel;

/**
 * V-Slice 0.9's: a button of its quick panel (a menu of shortcuts, with the editors on the base game), which mods make in
 * "ui/quick-panel/buttons/" (`class MyButton extends PanelEntry`). The engine has no quick panel: these are never shown, the class is
 * here so those scripts load.
 */
class PanelEntry
{
	public static final DEFAULT_ANIM_DATA:Dynamic = {animType: 'none', idleName: '', idlePrefix: '', acceptName: '', acceptPrefix: ''};

	public var id(default, null):String;
	var _data:Dynamic = null;

	public function new(id:String, ?params:Dynamic)
	{
		this.id = id;
	}

	public static function queryAssets(type:Dynamic, entryId:String, ?params:Dynamic):Array<Dynamic> return [];

	public function getText():String return (_data != null && _data.text != null) ? _data.text : 'NO TEXT';
	public function getIcon():String return (_data != null && _data.icon != null) ? _data.icon : '';
	public function getDescription():String return (_data != null && _data.description != null) ? _data.description : '';
	public function getAction():String return (_data != null && _data.action != null) ? _data.action : 'none';
	public function getPanel():String return (_data != null && _data.panel != null) ? _data.panel : QuickPanelState.DEFAULT_PANEL_ID;
	public function getOrder():Int return (_data != null && _data.order != null) ? _data.order : 0;
	public function isDisabled():Bool return (_data != null && _data.disabled == true) || !PanelActions.exists(getAction());
	public function isVisible():Bool return _data == null || _data.visible != false;
	public function isTransitioning():Bool return _data == null || _data.transitioning != false;
	public function getPanelAnim():Dynamic return (_data != null && _data.buttonAnim != null) ? _data.buttonAnim : DEFAULT_ANIM_DATA;

	public function onAccept():Void PanelActions.run(getAction());
	public function onSelect():Void {}
	public function onUnSelect():Void {}

	public function toButtonData():Dynamic
	{
		return {
			id: id, text: getText(), icon: getIcon(), description: getDescription(), disabled: isDisabled(), callback: onAccept,
			callbackSelect: onSelect, callbackUnselect: onUnSelect, transitioning: isTransitioning(), buttonAnim: getPanelAnim()
		};
	}

	public function destroy():Void {}

	public function toString():String return 'PanelEntry($id)';
}
