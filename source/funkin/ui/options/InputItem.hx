package funkin.ui.options;

import flixel.input.gamepad.FlxGamepadInputID;
import flixel.input.keyboard.FlxKey;
import funkin.input.Controls.Control;
import funkin.input.Controls.Device;
import funkin.ui.TextMenuList.TextMenuItem;

/**
 * V-Slice's item of its controls page (`ControlsMenu.InputItem`): one key or button of a control, shown by its name. The keys are
 * the engine's binds (Options > Controls), the control's name in lowercase ("NOTE_LEFT": "note_left").
 */
class InputItem extends TextMenuItem
{
	public var device(default, null):Device = Keys;
	public var control:Control;
	public var input:Int = -1;
	public var index:Int = -1;

	public function new(x:Float = 0.0, y:Float = 0.0, device:Device, control:Control, index:Int, ?callback:Void->Void)
	{
		this.device = device;
		this.control = control;
		this.index = index;
		this.input = getInput();

		super(x, y, getLabel(input), 'default', callback);

		this.fireInstantly = true;
	}

	public function updateDevice(device:Device)
	{
		if (this.device != device)
		{
			this.device = device;
			input = getInput();
			label.text = getLabel(input);
		}
	}

	function getInput():Int
	{
		var name:String = Type.enumConstructor(control).toLowerCase();
		var binds:Array<Int> = switch (device)
		{
			case Gamepad(_): cast backend.ClientPrefs.gamepadBinds.get(name);
			default: cast backend.ClientPrefs.keyBinds.get(name);
		}
		if (binds == null) return -1;

		var list:Array<Int> = [];
		for (bind in binds)
			if (bind != FlxKey.NONE && !list.contains(bind)) list.push(bind);
		return (list.length > index) ? list[index] : -1;
	}

	/**
	 * The engine's key this is one of (`ClientPrefs.keyBinds`, the control's name in lowercase).
	 */
	public var bind(get, never):String;
	function get_bind():String return (control != null) ? Type.enumConstructor(control).toLowerCase() : null;

	/**
	 * Gives it another key or button, on the engine's binds too (V-Slice's controls page changes them with it, see `ControlsMenu`).
	 */
	public function setInput(value:Int):Void
	{
		input = value;
		label.text = getLabel(value);
		if (bind == null) return;

		var map:Map<String, Array<Int>> = switch (device)
		{
			case Gamepad(_): cast backend.ClientPrefs.gamepadBinds;
			default: cast backend.ClientPrefs.keyBinds;
		}
		var binds:Array<Int> = map.get(bind);
		if (binds == null)
		{
			binds = [];
			map.set(bind, binds);
		}
		// (in the order they're shown, the way getInput() reads them: the ones it has, none twice, none empty)
		var list:Array<Int> = [];
		for (old in binds)
			if (old != FlxKey.NONE && !list.contains(old)) list.push(old);
		while (list.length <= index) list.push(FlxKey.NONE);
		list[index] = value;
		binds.resize(0);
		for (key in list)
			if (key != FlxKey.NONE && !binds.contains(key)) binds.push(key);
		if (binds.length < 1) binds.push(FlxKey.NONE);
	}

	public function getLabel(input:Int):String
	{
		if (input == FlxKey.NONE) return "---";
		return switch (device)
		{
			case Gamepad(_):
				var name:Null<String> = FlxGamepadInputID.toStringMap.get(input);
				(name != null) ? name : '---';
			default: funkin.util.InputUtil.format(input);
		}
	}
}
