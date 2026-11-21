package funkin.ui.options;

import flixel.FlxBasic;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.util.FlxSignal;

/**
 * V-Slice's options menu, as the mods' scripts see it. Mods add their own options to it when it opens (a module's
 * `onStateChangeEnd`, with `event.targetState.optionsCodex.pages.get('preferences').createPrefItemCheckbox(...)`, or a page of
 * their own with `optionsCodex.addPage(...)`).
 *
 * The engine's menu is another one: this one is only made to be given to those scripts (see `VSliceScripts.collectModOptions()`),
 * and what they ask for is written down in its pages. The "Mods" tab of the options shows them, and calls the mods' own functions
 * when they're changed, like V-Slice does (the mods keep their values themselves, usually in `Save.instance.modOptions`).
 */
class OptionsState extends flixel.FlxState
{
	public var optionsCodex:OptionsCodex;

	// (a state like V-Slice's, which scripts can find as `FlxG.state` while their options are asked for: it's never really opened)
	public function new()
	{
		super();
		optionsCodex = new OptionsCodex();
	}

	// (a mod that opens V-Slice's options menu, `FlxG.switchState(new OptionsState())`, gets the engine's)
	override public function create():Void
	{
		super.create();
		MusicBeatState.switchState(new options.OptionsState());
	}

	// (V-Slice's is a state: mods open their own menus over it. Here they go over whatever is open when they ask)
	override public function openSubState(subState:flixel.FlxSubState):Void
	{
		var over:flixel.FlxState = FlxG.state;
		while(over != null && over.subState != null) over = over.subState;
		if(over != null) over.openSubState(subState);
	}

	override public function closeSubState():Void
	{
		var over:flixel.FlxState = FlxG.state;
		while(over != null && over.subState != null && over.subState.subState != null) over = over.subState;
		if(over != null && over.subState != null) over.closeSubState();
	}
}

/**
 * The pages of the menu: "options" (the list of pages), "preferences" and "controls", plus the ones mods add.
 */
class OptionsCodex
{
	public var pages:Map<String, Dynamic> = new Map();
	public var pageOrder:Array<String> = [];

	/**
	 * The name of the page that's open, and the page itself (V-Slice's `Codex`: scripts get the page, not its name).
	 */
	public var currentName:String = 'options';
	public var currentPage(get, never):Dynamic;
	function get_currentPage():Dynamic return pages.get(currentName);

	public function new()
	{
		addPage('options', new OptionsMenu());
		addPage('preferences', new PreferencesMenu());
		addPage('controls', new ControlsMenu());
	}

	public function addPage(name:String, page:Dynamic):Dynamic
	{
		if(!pages.exists(name)) pageOrder.push(name);
		pages.set(name, page);
		if(Std.isOfType(page, PreferencesMenu)) cast(page, PreferencesMenu).pageName = name;
		return page;
	}

	public function switchPage(name:String):Void
	{
		currentName = name;
	}

	public function setPage(name:String):Void
	{
		currentName = name;
	}
}

/**
 * What a mod asked for: a setting of the kind it says, with the function of the mod that's called when it changes.
 */
typedef ModPreference = {
	var kind:String; //"checkbox", "number", "percentage", "enum"
	var name:String;
	var description:String;
	var onChange:Dynamic;
	var value:Dynamic;
	@:optional var values:Array<String>; //(enum: the values, in the order they were given)
	@:optional var labels:Array<String>; //(enum: what's shown for each one)
	@:optional var rawValues:Array<Dynamic>; //(enum: what the mod gave for each one, given back to its function with the name)
	@:optional var min:Null<Float>;
	@:optional var max:Null<Float>;
	@:optional var step:Null<Float>;
	@:optional var precision:Null<Int>;
	@:optional var formatter:Dynamic;
	var mod:String; //(the folder of the mod whose script asked for it)
}

/**
 * The page of settings ("preferences", or one a mod added).
 */
class PreferencesMenu extends FlxTypedGroup<FlxBasic>
{
	/**
	 * The mod whose script is being given the menu (set by `VSliceScripts.collectModOptions()`).
	 */
	public static var currentMod:String = null;

	public var pageName:String = 'preferences';
	public var entries:Array<ModPreference> = [];
	public var onExit:FlxSignal = new FlxSignal();
	public var enabled:Bool = true;

	/**
	 * What V-Slice's page is made of, which scripts that build a page of their own empty and fill in: its lines (`items`), what's
	 * drawn next to each (`preferenceItems`), each one's description (`preferenceDesc`) and the text and box it's shown on. The engine
	 * shows the options in its own menu: these are only there for those scripts.
	 */
	public var items:OptionsMenuItems = new OptionsMenuItems();
	public var preferenceItems:flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup<flixel.FlxSprite> = new flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup<flixel.FlxSprite>();
	public var preferenceDesc:Array<String> = [];
	public var itemDesc:flixel.text.FlxText = new flixel.text.FlxText(0, 0, 1180, null, 32);
	public var itemDescBox:flixel.FlxSprite = new flixel.FlxSprite();

	public function new()
	{
		super();
	}

	public function createPrefItemCheckbox(name:String, description:String, onChange:Dynamic, defaultValue:Bool, ?available:Bool):Dynamic
	{
		if(available == false) return null;
		entries.push({kind: 'checkbox', name: name, description: description, onChange: onChange, value: (defaultValue == true), mod: currentMod});
		return null;
	}

	public function createPrefItemNumber(name:String, description:String, onChange:Dynamic, ?formatter:Dynamic, defaultValue:Dynamic, min:Dynamic,
		max:Dynamic, ?step:Dynamic, ?precision:Dynamic):Dynamic
	{
		entries.push({kind: 'number', name: name, description: description, onChange: onChange, value: number(defaultValue, 0), formatter: formatter,
			min: number(min, 0), max: number(max, 100), step: number(step, 1), precision: Std.int(number(precision, 0)), mod: currentMod});
		return null;
	}

	public function createPrefItemPercentage(name:String, description:String, onChange:Dynamic, defaultValue:Dynamic, ?min:Dynamic, ?max:Dynamic):Dynamic
	{
		entries.push({kind: 'percentage', name: name, description: description, onChange: onChange, value: Std.int(number(defaultValue, 100)),
			min: number(min, 0), max: number(max, 100), step: 10, mod: currentMod});
		return null;
	}

	public function createPrefItemEnum(name:String, description:String, values:Dynamic, onChange:Dynamic, defaultValue:Dynamic):Dynamic
	{
		var keys:Array<String> = [];
		var raw:Array<Dynamic> = [];
		// (V-Slice's is a map of what's shown => its value: the key is shown, and both are given to the mod's function. Or a plain list)
		if(Std.isOfType(values, Array))
		{
			for (value in (values:Array<Dynamic>))
			{
				keys.push(Std.string(value));
				raw.push(value);
			}
		}
		else if(values != null)
		{
			var map:haxe.Constraints.IMap<Dynamic, Dynamic> = cast values;
			for (key in map.keys())
			{
				keys.push(Std.string(key));
				raw.push(map.get(key));
			}
		}
		if(keys.length < 1) return null;
		entries.push({kind: 'enum', name: name, description: description, onChange: onChange, value: Std.string(defaultValue), values: keys,
			labels: keys.copy(), rawValues: raw, mod: currentMod});
		return null;
	}

	// (anything else of V-Slice's page a script may call: nothing to do here)
	public function createPrefHeader(?name:String):Dynamic return null;

	// (what V-Slice's pages have: leaving them is the engine's menu's to do)
	public var canExit:Bool = true;
	public function exit():Void {}

	static function number(value:Dynamic, fallback:Float):Float
	{
		if(value == null) return fallback;
		var parsed:Float = Std.parseFloat(Std.string(value));
		return Math.isNaN(parsed) ? fallback : parsed;
	}
}

/**
 * The list of pages. A mod can add a line to it that opens its own page: the engine shows all of them in one tab anyway.
 */
class OptionsMenu extends FlxTypedGroup<FlxBasic>
{
	public var onExit:FlxSignal = new FlxSignal();
	public var enabled:Bool = true;
	public var canExit:Bool = true;

	/**
	 * Its lines, as V-Slice's has them on a computer (scripts rename one and put it back at the end: "EXIT").
	 */
	public var items:OptionsMenuItems = new OptionsMenuItems();

	public function new()
	{
		super();
		for (name in ['PREFERENCES', 'CONTROLS', 'INPUT OFFSETS', 'EXIT'])
			items.createItem(0, 0, name, 'bold', null);
	}

	public function createItem(name:String, ?onChange:Dynamic, ?fireInstantly:Bool = false):Dynamic
	{
		var item:OptionsMenuItem = items.createItem(0, 100 + items.length * 100, name, 'bold', onChange);
		item.fireInstantly = (fireInstantly == true);
		return item;
	}

	// (leaving it is the engine's menu's to do)
	public function exit():Void {}
}

/**
 * The lines of V-Slice's list of pages (a `TextMenuList`): kept by name, with what each does.
 */
class OptionsMenuItems
{
	public var members:Array<OptionsMenuItem> = [];
	public var byName:Map<String, OptionsMenuItem> = new Map();
	public var active:Bool = true;
	public var enabled:Bool = true;
	public var length(get, never):Int;
	function get_length():Int return members.length;

	/**
	 * The line that's selected, from 0.
	 */
	public var selectedIndex:Int = 0;
	public var selectedItem(get, never):OptionsMenuItem;
	function get_selectedItem():OptionsMenuItem return members[selectedIndex];

	public function new() {}

	public function clear():Void
	{
		members = [];
		byName.clear();
		selectedIndex = 0;
	}

	public function createItem(x:Float = 0, y:Float = 0, name:String, ?font:String, ?callback:Dynamic, ?fireInstantly:Bool = false):OptionsMenuItem
	{
		var item:OptionsMenuItem = new OptionsMenuItem(x, y, name, callback);
		item.fireInstantly = (fireInstantly == true);
		members.push(item);
		byName.set(name, item);
		return item;
	}

	// The line called `name` becomes `newName`, doing something else
	public function resetItem(name:String, newName:String, ?callback:Dynamic):OptionsMenuItem
	{
		var item:OptionsMenuItem = byName.get(name);
		if(item == null) return null;
		byName.remove(name);
		item.name = newName;
		item.label.text = newName;
		if(callback != null) item.callback = callback;
		byName.set(newName, item);
		return item;
	}

	public function has(name:String):Bool return byName.exists(name);
	public function getItem(name:String):OptionsMenuItem return byName.get(name);
}

class OptionsMenuItem extends flixel.FlxSprite
{
	public var name:String;
	public var callback:Dynamic;
	public var fireInstantly:Bool = false;
	public var available:Bool = true;
	public var label:flixel.text.FlxText;

	public function new(x:Float, y:Float, name:String, ?callback:Dynamic)
	{
		super(x, y);
		this.name = name;
		this.callback = callback;
		label = new flixel.text.FlxText(0, 0, 0, name);
	}

	public function setItem(name:String, ?callback:Dynamic):Void
	{
		this.name = name;
		label.text = name;
		if(callback != null) this.callback = callback;
	}
}

class ControlsMenu extends FlxTypedGroup<FlxBasic>
{
	// (where V-Slice's page puts its lines, which scripts that add their own controls lay them out by)
	public static inline final COLUMNS:Int = 2;
	public static final CONTROL_BASE_X:Int = 50;
	public static final CONTROL_MARGIN_X:Int = 700;
	public static final CONTROL_SPACING_X:Int = 300;

	public var onExit:FlxSignal = new FlxSignal();
	public var enabled:Bool = true;

	public function new()
	{
		super();
	}
}

// (V-Slice's, for scripts: see the import of it on V-Slice)
enum abstract OptionsMenuPageName(String) to funkin.ui.Page.PageName
{
	public var Options = 'options';
	public var Controls = 'controls';
	public var Colors = 'colors';
	public var Mods = 'mods';
	public var Preferences = 'preferences';
	public var Offsets = 'offsets';
	public var SaveData = 'saveData';
}
