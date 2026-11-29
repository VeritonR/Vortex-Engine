package funkin.util;

import flixel.input.keyboard.FlxKey;

/**
 * V-Slice's names of the keys, for the scripts that show them.
 */
class InputUtil
{
	/**
	 * If every one of the keys is held, and one of them was pressed just now (a key combination, done once).
	 */
	public static function allPressedWithDebounce(keyArray:Array<FlxKey>):Bool
		return allPressed(keyArray) && FlxG.keys.anyJustPressed(keyArray);

	public static function allPressed(keyArray:Array<FlxKey>):Bool
		return !anyNotPressed(keyArray);

	public static function anyNotPressed(keyArray:Array<FlxKey>):Bool
	{
		for (key in keyArray)
			if(FlxG.keys.checkStatus(key, RELEASED) || FlxG.keys.checkStatus(key, JUST_RELEASED)) return true;
		return false;
	}

	/**
	 * The name of a button of a controller ("A", "LB"...), its label when the controller has one.
	 */
	public static function getButtonName(id:Int, gamepad:flixel.input.gamepad.FlxGamepad):String
	{
		var label:String = (gamepad != null) ? gamepad.getInputLabel(id) : null;
		if(label == null || label.length < 1) label = flixel.input.gamepad.FlxGamepadInputID.toStringMap.get(id);
		return (label == null || label.length < 1) ? '[?]' : label.toUpperCase();
	}

	public static function getPadName(gamepad:flixel.input.gamepad.FlxGamepad):ControllerName return ControllerName.getName(gamepad);
	public static function getPadNameById(id:Int):ControllerName return ControllerName.getNameById(id);
	public static function parsePadName(name:String):ControllerName return ControllerName.parseName(name);

	/**
	 * The short name of a key, like V-Slice shows them ("#+" for the numpad's plus, "BckSpc"...): its own list.
	 */
	public static function getKeyName(id:Int):String
	{
		if(id < 0) return '[?]';
		return switch(id)
		{
			case FlxKey.ZERO: '0';
			case FlxKey.ONE: '1';
			case FlxKey.TWO: '2';
			case FlxKey.THREE: '3';
			case FlxKey.FOUR: '4';
			case FlxKey.FIVE: '5';
			case FlxKey.SIX: '6';
			case FlxKey.SEVEN: '7';
			case FlxKey.EIGHT: '8';
			case FlxKey.NINE: '9';
			case FlxKey.PAGEUP: 'PgUp';
			case FlxKey.PAGEDOWN: 'PgDown';
			case FlxKey.BACKSPACE: 'BckSpc';
			case FlxKey.LBRACKET: '[';
			case FlxKey.RBRACKET: ']';
			case FlxKey.BACKSLASH: '\\';
			case FlxKey.CAPSLOCK: 'Caps';
			case FlxKey.SEMICOLON: ';';
			case FlxKey.QUOTE: "'";
			case FlxKey.COMMA: ',';
			case FlxKey.PERIOD: '.';
			case FlxKey.SLASH: '/';
			case FlxKey.GRAVEACCENT: '`';
			case FlxKey.CONTROL: 'Ctrl';
			case FlxKey.ALT: 'Alt';
			case FlxKey.PRINTSCREEN: 'PrtScrn';
			case FlxKey.NUMPADZERO: '#0';
			case FlxKey.NUMPADONE: '#1';
			case FlxKey.NUMPADTWO: '#2';
			case FlxKey.NUMPADTHREE: '#3';
			case FlxKey.NUMPADFOUR: '#4';
			case FlxKey.NUMPADFIVE: '#5';
			case FlxKey.NUMPADSIX: '#6';
			case FlxKey.NUMPADSEVEN: '#7';
			case FlxKey.NUMPADEIGHT: '#8';
			case FlxKey.NUMPADNINE: '#9';
			case FlxKey.NUMPADMINUS: '#-';
			case FlxKey.NUMPADPLUS: '#+';
			case FlxKey.NUMPADPERIOD: '#.';
			case FlxKey.NUMPADMULTIPLY: '#*';
			default:
				var name:String = FlxKey.toStringMap.get(id);
				(name != null) ? titleCase(name) : '?';
		}
	}

	/**
	 * The name of a key, or of a gamepad's button when the device is a gamepad (V-Slice's `Device`).
	 */
	public static function format(id:Int, ?device:Dynamic):String
	{
		if(device != null && Type.enumConstructor(device) == 'Gamepad')
		{
			var name:String = flixel.input.gamepad.FlxGamepadInputID.toStringMap.get(id);
			return (name != null) ? titleCase(name) : '[?]';
		}
		return getKeyName(id);
	}

	static inline function titleCase(str:String):String
		return str.charAt(0).toUpperCase() + str.substr(1).toLowerCase();
}

// (V-Slice's, for scripts: see the import of it on V-Slice)
enum abstract ControllerName(String) from String to String
{
	/**
	 * Ouya controller
	 */
	public var OUYA = 'Ouya';

	/**
	 * PlayStation 4 controller
	 */
	public var PS4 = 'PS4';

	/**
	 * Logitech controller
	 */
	public var LOGI = 'Logi';

	/**
	 * XBox controller
	 */
	public var XBOX = 'XBox';

	/**
	 * XInput controller
	 */
	public var XINPUT = 'XInput';

	/**
	 * Wii controller
	 */
	public var WII = 'Wii';

	/**
	 * Nintendo Switch Pro Controller
	 */
	public var PRO_CON = 'Pro_Con';

	/**
	 * Nintendo Switch JoyCons
	 */
	public var JOYCONS = 'Joycons';

	/**
	 * Nintendo Switch JoyCon (Left Only)
	 */
	public var JOYCON_L = 'Joycon_L';

	/**
	 * Nintendo Switch JoyCon (Right Only)
	 */
	public var JOYCON_R = 'Joycon_R';

	/**
	 * MFi controller
	 */
	public var MFI = 'MFI';

	/**
	 * A generic gamepad.
	 */
	public var PAD = 'Pad';

	/**
	 * Get the asset path for a device.
	 * @param device The input device
	 * @return The path to the device asset image
	 */
	public static function getAssetByDevice(device:funkin.input.Controls.Device):String
	{
		return switch (device)
		{
			case Keys:
				getAsset(null);
			case Gamepad(id):
				getAsset(FlxG.gamepads.getByID(id));
		}
	}

	/**
	 * Get the asset path for a gamepad.
	 * @param gamepad The gamepad to get the asset for, or null for keyboard
	 * @return The path to the device asset image
	 */
	public static function getAsset(gamepad:Null<flixel.input.gamepad.FlxGamepad>):String
	{
		if (gamepad == null) return 'assets/images/ui/devices/Keys.png';

		var name = parseName(gamepad.name);
		var path = 'assets/images/ui/devices/$name.png';
		if (openfl.utils.Assets.exists(path)) return path;

		return 'assets/images/ui/devices/Pad.png';
	}

	/**
	 * Get the controller name for a gamepad by its ID.
	 * @param id The gamepad ID
	 * @return The controller name
	 */
	public static inline function getNameById(id:Int):ControllerName
	{
		return getName(FlxG.gamepads.getByID(id));
	}

	/**
	 * Get the controller name for a gamepad.
	 * @param gamepad The gamepad to get the name from
	 * @return The controller name
	 */
	public static inline function getName(gamepad:flixel.input.gamepad.FlxGamepad):ControllerName
	{
		return parseName(gamepad.name);
	}

	/**
	 * Parse a controller name string and return the corresponding ControllerName.
	 * @param name The controller name string to parse
	 * @return The corresponding ControllerName enum value
	 */
	public static function parseName(name:String):ControllerName
	{
		name = name.toLowerCase().replace('-', '').replace('_', '');

		if (name.contains('ouya'))
		{
			return OUYA;
		}
		else if (name.contains('wireless controller') || name.contains('ps4'))
		{
			return PS4;
		}
		else if (name.contains('logitech'))
		{
			return LOGI;
		}
		else if (name.contains('xbox'))
		{
			return XBOX;
		}
		else if (name.contains('xinput'))
		{
			return XINPUT;
		}
		else if (name.contains('nintendo rvlcnt01tr') || name.contains('nintendo rvlcnt01'))
		{
			return WII;
		}
		else if (name.contains('mayflash wiimote pc adapter'))
		{
			return WII;
		}
		else if (name.contains('pro controller'))
		{
			return PRO_CON;
		}
		else if (name.contains('joycon l+r'))
		{
			return JOYCONS;
		}
		else if (name.contains('joycon (l)'))
		{
			return JOYCON_L;
		}
		else if (name.contains('joycon (r)'))
		{
			return JOYCON_R;
		}
		else if (name.contains('mfi'))
		{
			return MFI;
		}
		else
		{
			return PAD;
		}
	}
}
