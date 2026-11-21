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
