package backend;

import flixel.FlxObject;
import flixel.FlxState;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxSpriteGroup;

typedef LayoutItem =
{
	/** Where it goes, on the game's 1280x720 (with the Widescreen option that size is in the middle of the window). */
	@:optional var x:Null<Float>;
	@:optional var y:Null<Float>;
	/** How far from where the screen puts it: for the lists and what else the screen moves by itself, which go on moving. */
	@:optional var moveX:Null<Float>;
	@:optional var moveY:Null<Float>;
	/** How many times bigger than the screen makes it. */
	@:optional var scale:Null<Float>;
	@:optional var angle:Null<Float>;
	@:optional var alpha:Null<Float>;
	/** False: hidden, and turned off if it's a button of the main menu. */
	@:optional var visible:Null<Bool>;
}

typedef LayoutThing = {name:String, thing:FlxObject, ?part:Array<FlxObject>};

private typedef Before =
{
	var thing:FlxObject;
	var x:Float;
	var y:Float;
	var scaleX:Float;
	var scaleY:Float;
	var offsetX:Float;
	var offsetY:Float;
	var angle:Float;
	var alpha:Float;
	var visible:Bool;
	var active:Bool;
	/** What the layout changed on it: only that is put back. */
	var changed:Array<String>;
	/** How many times bigger it was made, if it's a button of the disc: the disc changes its size too. */
	var times:Float;
}

// A thing out of the place its screen gave it, while the frame is drawn
private typedef Moved =
{
	var thing:FlxObject;
	var x:Float;
	var y:Float;
	var shownX:Float;
	var shownY:Float;
	var hidden:Bool;
}

/**
 * Where a mod puts the things of a menu, with no script: "states/<the screen>.json", beside the state scripts.
 *
 * `{"freeplay": {"x": 100, "y": 20}, "vortexVer": {"visible": false}, "credits": {"scale": 1.2}}`
 *
 * Each thing goes by the name it has on the screen's class (`logoBl`, `grpWeekCharacters.0`), a button of the main menu by its own
 * (`freeplay`), and the ones of a state script by its variables. What it says of the place stays that way while the screen is open.
 *
 * A list that scrolls is a single piece (`songList`, see `PARTS`), moved from where the screen puts it: `{"songList": {"moveX": 40}}`.
 * Its items can't be placed one by one: the screen moves them all the time, and gives the same one to another song.
 * The main menu's disc is a piece too (`wheel`), with the buttons that go around it, and each of those can also be moved from its
 * place there: it goes on turning with the others. With `x` and `y` it stays still.
 * The Menu Layout editor (states.editors.MenuLayoutEditor) makes these files with the mouse.
 */
class MenuLayout
{
	/**
	 * What goes together on the game's screens, by the screen's class: the lists with their icons, and what's placed again by its
	 * size or by what's selected. Each name is one piece for the layouts, made of these variables.
	 */
	static final PARTS:Map<String, Map<String, Array<String>>> = [
		'MainMenuState' => ['wheel' => ['wheel', 'menuItems']], //(only with the disc, see `partsOf()`)
		'FreeplayStateVslice' => ['songList' => ['renderedCapsules'], 'difficulty' => ['grpDifficulties', 'difficultyDots', 'diffSelLeft', 'diffSelRight']],
		'FreeplayState' => ['songList' => ['grpSongs', 'iconArray'], 'score' => ['scoreBG', 'scoreText', 'diffText', 'charLabel', 'charText']],
		'StoryMenuState' => ['weekList' => ['grpWeekText', 'grpLocks'], 'difficulty' => ['leftArrow', 'rightArrow', 'sprDifficulty'],
			'levelProps' => ['vsliceProps']],
		'CreditsState' => ['creditsList' => ['grpOptions', 'iconArray'], 'description' => ['descText', 'descBox']],
		'AchievementsMenuState' => ['grid' => ['tiles', 'icons', 'cursor']],
		'MultiplayerMenuState' => ['optionList' => ['connectionMenu']],
		'GalleryState' => ['picture' => ['imageSprite', 'frame', 'shadow']],
		'ModsMenuState' => ['modName' => ['modName']]
	];

	/** The screens that slide their things in and out or place them by what's selected: everything is moved from where they put it. */
	static final MOVING_SCREENS:Array<String> = ['FreeplayStateVslice', 'FreeplayState', 'StoryMenuState', 'CreditsState', 'AchievementsMenuState'];
	// (these stay still, and the mouse is looked for on them while the screen updates)
	static final STILL:Array<String> = ['searchButton'];
	// (the mods' list goes with its box, `bgList`; the other one has the songs' items a second time)
	static final NOT_PLACED:Array<String> = ['modsGroup', 'scriptCapsules', 'grpCapsules'];

	/** A thing that's left where the screen puts it for now (the song getting its new rank, in the middle of the screen). */
	public static var free:FlxObject = null;

	static var open:Array<MenuLayout> = [];

	public final screen:FlxState;
	public final name:String;
	public var items:Map<String, LayoutItem> = [];
	/** The ones that come from the first mod's own file, or were changed on the editor: what's saved. */
	public var own:Map<String, Bool> = [];

	var before:Map<String, Before> = [];
	// (names there's nothing by: looked for again now and then, not on every frame)
	var missing:Map<String, Float> = [];
	// (the same objects are used on every frame)
	var moved:Array<Moved> = [];
	var movedCount:Int = 0;
	var raised:Bool = false;
	final parts:Map<String, Array<String>>;
	final moving:Bool;
	// (null on the other screens)
	final mainMenu:states.MainMenuState;

	public function new(screen:FlxState, name:String)
	{
		this.screen = screen;
		this.name = name;
		mainMenu = Std.isOfType(screen, states.MainMenuState) ? cast screen : null;
		parts = partsOf(screen);
		moving = MOVING_SCREENS.contains(className(screen));
	}

	static function className(screen:FlxState):String
	{
		var name:String = Type.getClassName(Type.getClass(screen));
		return name.substr(name.lastIndexOf('.') + 1);
	}

	static function partsOf(screen:FlxState):Map<String, Array<String>>
	{
		var found:Map<String, Array<String>> = PARTS.get(className(screen));
		if(Std.isOfType(screen, states.MainMenuState) && (cast screen:states.MainMenuState).wheel == null) return [];
		return (found != null) ? found : [];
	}

	/**
	 * Places the things of a screen that was just made, if a mod has a file for it. `folders` are the "states" folders, the last
	 * one wins.
	 */
	public static function start(screen:FlxState, name:String, folders:Array<String>):Void
	{
		#if sys
		var layout:MenuLayout = null;
		for (folder in folders)
		{
			var path:String = folder + name + '.json';
			if(!FileSystem.exists(path)) continue;
			if(layout == null) layout = new MenuLayout(screen, name);
			layout.read(path);
		}
		if(layout == null) return;
		open.push(layout);
		layout.apply();
		#end
	}

	public static function of(screen:FlxState):MenuLayout
	{
		for (layout in open) if(layout.screen == screen) return layout;
		return null;
	}

	/** The layout of a screen, an empty one if it has none (the editor's). */
	public static function forEditing(screen:FlxState, name:String):MenuLayout
	{
		var layout:MenuLayout = of(screen);
		if(layout == null) open.push(layout = new MenuLayout(screen, name));
		return layout;
	}

	/** The screen (or everything, null) was left. */
	public static function stop(?screen:FlxState):Void
	{
		if(screen == null) free = null;
		if(open.length > 0) open = (screen == null) ? [] : open.filter(layout -> layout.screen != screen);
	}

	/** Every frame, after the screens moved their things. */
	public static function keep():Void
		for (layout in open) for (name => item in layout.items) if(!layout.isMoved(name)) layout.place(name, item);

	/**
	 * Every frame, when everything else is done: the lists and the other things that move go out of the places their screens gave them,
	 * only for the frame to be drawn. `lower()` puts them back before anything is updated again: the screen never knows, so its lists
	 * scroll, slide in and are picked as always.
	 */
	public static function raise():Void
	{
		for (layout in open)
		{
			layout.lowerThings();
			layout.movedCount = 0;
			for (name => item in layout.items) layout.raiseItem(name, item);
			layout.raised = true;
		}
	}

	public static function lower():Void
		for (layout in open) layout.lowerThings();

	/** How far a layout moves something of a screen, 0 if it doesn't. */
	public static function movedX(screen:FlxState, name:String):Float
	{
		var layout:MenuLayout = of(screen);
		var item:LayoutItem = (layout != null) ? layout.items.get(name) : null;
		return (item != null && item.moveX != null) ? item.moveX : 0;
	}

	public static function movedY(screen:FlxState, name:String):Float
	{
		var layout:MenuLayout = of(screen);
		var item:LayoutItem = (layout != null) ? layout.items.get(name) : null;
		return (item != null && item.moveY != null) ? item.moveY : 0;
	}

	/** Where a point of the screen is for a thing that's in its own place now, but isn't drawn there. Null: it's drawn nowhere. */
	public static function pointFor(thing:FlxObject, x:Float, y:Float, result:FlxPoint):FlxPoint
	{
		result.set(x, y);
		for (layout in open)
		{
			if(layout.raised) continue; //(it's where it's drawn)
			for (i in 0...layout.movedCount)
			{
				var entry:Moved = layout.moved[i];
				if(entry.thing != thing) continue;
				if(entry.hidden) return null;
				result.x -= entry.shownX - entry.x;
				result.y -= entry.shownY - entry.y;
			}
		}
		return result;
	}

	/** If a name is moved from where the screen puts it (`moveX`, `moveY`) instead of kept in a place (`x`, `y`). */
	public function isMoved(name:String):Bool
		return parts.exists(name) || (moving && !STILL.contains(name)) || isOnWheel(name) || listNamed(screen, name) != null;

	// A button that goes around the main menu's disc
	inline function isOnWheel(name:String):Bool
		return mainMenu != null && mainMenu.isOnWheel(name);

	// The things a name stands for: a piece's, a list's, or only one
	function raiseItem(name:String, item:LayoutItem):Void
	{
		if(!isMoved(name)) return;
		var part:Array<String> = parts.get(name);
		if(part != null)
		{
			if(item.moveX != null || item.moveY != null || item.visible == false)
				for (field in part)
				{
					// (without its disc the main menu still needs its buttons)
					raiseAll(Reflect.field(screen, field), item, item.visible == false && (mainMenu == null || field == name));
				}
			return;
		}
		var list:Dynamic = listNamed(screen, name);
		if(list != null)
		{
			raiseAll(list, item, item.visible == false);
			return;
		}
		place(name, item); //(its size and the rest, and `x` and `y` if someone wrote them)
		var found:Before = before.get(name);
		if(found != null) raiseThing(found.thing, item, item.visible == false);
	}

	function raiseAll(value:Dynamic, item:LayoutItem, hide:Bool):Void
	{
		if(value == null) return;
		if(Std.isOfType(value, FlxObject) && !isHolder(value))
		{
			raiseThing(value, item, hide);
			return;
		}
		var list:Array<Dynamic> = Std.isOfType(value, Array) ? value : (Std.isOfType(value, FlxTypedGroup) || isHolder(value)) ? value.members : null;
		if(list != null) for (member in list) if(member != null) raiseAll(member, item, hide);
	}

	// Freeplay's difficulties: each one is there or not by itself, so they're not moved as one thing
	static inline function isHolder(value:Dynamic):Bool
		return Std.isOfType(value, objects.freeplay.FreeplayDisplays.DifficultyGroup);

	function raiseThing(thing:FlxObject, item:LayoutItem, hide:Bool):Void
	{
		if(!thing.exists || !thing.visible || thing == free) return;
		var entry:Moved = moved[movedCount];
		if(entry == null) moved.push(entry = {thing: null, x: 0, y: 0, shownX: 0, shownY: 0, hidden: false});
		movedCount++;
		entry.thing = thing;
		entry.x = thing.x;
		entry.y = thing.y;
		entry.hidden = hide;
		if(item.moveX != null) thing.x += item.moveX;
		if(item.moveY != null) thing.y += item.moveY;
		if(entry.hidden) thing.visible = false;
		entry.shownX = thing.x;
		entry.shownY = thing.y;
	}

	function lowerThings():Void
	{
		if(!raised) return;
		raised = false;
		// (the last one first: a thing can be there twice. One that was given another place meanwhile stays there)
		var i:Int = movedCount;
		while(--i >= 0)
		{
			var entry:Moved = moved[i];
			var thing:FlxObject = entry.thing;
			if(!thing.exists) continue;
			if(thing.x == entry.shownX) thing.x = entry.x;
			if(thing.y == entry.shownY) thing.y = entry.y;
			if(entry.hidden) thing.visible = true;
		}
	}

	// A list that scrolls, by its name: the ones made of menu items (Alphabet), or with the name Psych gives them
	static function listNamed(screen:FlxState, name:String):Dynamic
	{
		if(name.indexOf('.') >= 0 || Std.isOfType(screen, psychlua.StateScripts.NamedObjects)) return null;
		var value:Dynamic = null;
		try value = Reflect.field(screen, name) catch(e:Dynamic) {}
		if(value == null) value = psychlua.StateScripts.variable(screen, name);
		return isList(name, value) ? value : null;
	}

	static function isList(name:String, value:Dynamic):Bool
	{
		if(value == null || !Std.isOfType(value, FlxTypedGroup)) return false;
		if(TouchControls.TouchMenus.LIST_GROUPS.contains(name)) return true;
		var members:Array<Dynamic> = value.members;
		if(members == null) return false;
		for (member in members)
			if(member != null) return Std.isOfType(member, objects.Alphabet) && (cast member:objects.Alphabet).isMenuItem;
		return false;
	}

	// The folder of the mod the menus belong to, where the editor saves
	public static function modFolder():String
	{
		#if MODS_ALLOWED
		var top:String = Mods.menuMod();
		return (top != null && top.length > 0) ? Paths.mods(top + '/' + psychlua.StateScripts.FOLDER) : Paths.mods(psychlua.StateScripts.FOLDER);
		#else
		return Paths.getSharedPath(psychlua.StateScripts.FOLDER);
		#end
	}

	#if sys
	function read(path:String):Void
	{
		try
		{
			var data:Dynamic = tjson.TJSON.parse(File.getContent(path));
			var mine:Bool = path == modFolder() + name + '.json';
			for (field in Reflect.fields(data))
			{
				var value:Dynamic = Reflect.field(data, field);
				if(value == null || !Reflect.isObject(value) || Std.isOfType(value, String)) continue;
				items.set(field, clean(value));
				if(mine) own.set(field, true);
			}
		}
		catch(e:Dynamic) psychlua.StateScripts.print('$path: $e', FlxColor.RED);
	}
	#end

	// Only numbers where numbers go: a text there would stop the screen
	static function clean(value:Dynamic):LayoutItem
	{
		var item:LayoutItem = {};
		for (field in ['x', 'y', 'moveX', 'moveY', 'scale', 'angle', 'alpha'])
		{
			var number:Float = Std.parseFloat(Std.string(Reflect.field(value, field)));
			if(!Math.isNaN(number) && Math.isFinite(number)) Reflect.setField(item, field, number);
		}
		if(item.scale != null && item.scale <= 0) item.scale = null;
		if(Reflect.field(value, 'visible') == false) item.visible = false;
		return item;
	}

	/** Puts everything where the layout says, from how the screen had made it. */
	public function apply():Void
	{
		lowerThings();
		for (name => old in before) restore(old);
		for (name => item in items) if(!parts.exists(name) && listNamed(screen, name) == null) place(name, item, true);
	}

	function place(name:String, item:LayoutItem, all:Bool = false):Void
	{
		// (a thing the screen made again, a list changed by the player: found and placed like the first time)
		var old:Before = before.get(name);
		if(old == null || !old.thing.exists)
		{
			var now:Float = haxe.Timer.stamp();
			if(!all && missing.exists(name) && now - missing.get(name) < 0.5) return;
			var thing:FlxObject = find(screen, name);
			if(thing == null || !thing.exists || (old != null && old.thing == thing))
			{
				missing.set(name, now);
				return;
			}
			missing.remove(name);
			old = remember(thing);
			before.set(name, old);
			all = true;
		}

		var thing:FlxObject = old.thing;
		if(all && Std.isOfType(thing, FlxSprite))
		{
			var sprite:FlxSprite = cast thing;
			if(item.scale != null && canScale(thing))
			{
				if(isOnWheel(name))
				{
					sprite.scale.scale(item.scale);
					old.times = item.scale;
				}
				else sprite.scale.set(old.scaleX * item.scale, old.scaleY * item.scale);
				sprite.updateHitbox();
				old.changed.push('scale');
			}
			if(item.angle != null)
			{
				sprite.angle = item.angle;
				old.changed.push('angle');
			}
			if(item.alpha != null)
			{
				sprite.alpha = item.alpha;
				old.changed.push('alpha');
			}
		}
		if(item.x != null)
		{
			thing.x = item.x + shift(thing);
			if(all) old.changed.push('x');
		}
		if(item.y != null)
		{
			thing.y = item.y;
			if(all) old.changed.push('y');
		}
		// (what moves is only not drawn, see raiseThing(): turned off, the DJ would never end the intro the Freeplay waits for. A button
		// of the main menu is: the disc closes up without it)
		if(item.visible == false && (!isMoved(name) || isOnWheel(name)))
		{
			thing.visible = thing.active = false;
			if(all) old.changed.push('visible');
		}
	}

	static function remember(thing:FlxObject):Before
	{
		if(thing == null) return null;
		var old:Before = {thing: thing, x: thing.x, y: thing.y, scaleX: 1, scaleY: 1, offsetX: 0, offsetY: 0, angle: thing.angle, alpha: 1,
			visible: thing.visible, active: thing.active, changed: [], times: 1};
		if(Std.isOfType(thing, FlxSprite))
		{
			var sprite:FlxSprite = cast thing;
			old.alpha = sprite.alpha;
			if(canScale(thing))
			{
				old.scaleX = sprite.scale.x;
				old.scaleY = sprite.scale.y;
				old.offsetX = sprite.offset.x;
				old.offsetY = sprite.offset.y;
			}
		}
		return old;
	}

	function restore(old:Before):Void
	{
		var thing:FlxObject = old.thing;
		var changed:Array<String> = old.changed;
		old.changed = [];
		if(!thing.exists) return;
		if(Std.isOfType(thing, FlxSprite))
		{
			var sprite:FlxSprite = cast thing;
			if(changed.contains('scale'))
			{
				if(old.times != 1)
				{
					sprite.scale.scale(1 / old.times);
					old.times = 1;
					sprite.updateHitbox();
				}
				else
				{
					sprite.scale.set(old.scaleX, old.scaleY);
					sprite.updateHitbox();
					sprite.offset.set(old.offsetX, old.offsetY);
				}
			}
			if(changed.contains('angle')) sprite.angle = old.angle;
			if(changed.contains('alpha')) sprite.alpha = old.alpha;
		}
		if(changed.contains('x')) thing.x = old.x;
		if(changed.contains('y')) thing.y = old.y;
		// (or it would think a script had moved it, and leave it there)
		if(mainMenu != null && (changed.contains('x') || changed.contains('y'))) mainMenu.letGo(cast thing);
		if(changed.contains('visible'))
		{
			thing.visible = old.visible;
			thing.active = old.active;
		}
	}

	/** What a file can say of a thing, in the order it's written. */
	public static final FIELDS:Array<String> = ['x', 'y', 'moveX', 'moveY', 'scale', 'angle', 'alpha', 'visible'];

	/** A group of sprites (a title made of letters) doesn't keep its parts together when it's scaled. */
	public static function canScale(thing:FlxObject):Bool
		return Std.isOfType(thing, FlxSprite) && !Std.isOfType(thing, FlxTypedSpriteGroup);

	/** How far the game's 1280 pixels are from the left edge of the thing's camera, wider than them with the Widescreen option. */
	public static function shift(thing:FlxObject):Float
	{
		var camera:FlxCamera = thing.camera;
		return (camera != null) ? (camera.width - FlxG.width) / 2 : 0;
	}

	/** A thing of a screen by its name, null if there's none. */
	public static function find(screen:FlxState, name:String):FlxObject
	{
		var parts:Array<String> = name.split('.');
		var current:Dynamic = null;
		if(parts.length > 1 && isTogether(screen, parts[0])) return null; //(an item of a list, see `PARTS`)
		if(Std.isOfType(screen, psychlua.StateScripts.NamedObjects))
			current = (cast screen:psychlua.StateScripts.NamedObjects).scriptObjects().get(parts[0]);
		if(current == null) current = Tutorial.child(screen, parts[0]);
		if(current == null) current = psychlua.StateScripts.variable(screen, parts[0]);
		for (i in 1...parts.length)
		{
			if(current == null) return null;
			current = Tutorial.child(current, parts[i]);
		}
		return Std.isOfType(current, FlxObject) ? current : null;
	}

	// If a variable of a screen is only placed as a whole
	static function isTogether(screen:FlxState, name:String):Bool
	{
		if(NOT_PLACED.contains(name)) return true;
		for (part in partsOf(screen)) if(part.contains(name)) return true;
		return listNamed(screen, name) != null;
	}

	static function collect(value:Dynamic, into:Array<FlxObject>):Array<FlxObject>
	{
		if(value == null) return into;
		if(Std.isOfType(value, FlxObject) && !isHolder(value)) into.push(value);
		else
		{
			var list:Array<Dynamic> = Std.isOfType(value, Array) ? value : (Std.isOfType(value, FlxTypedGroup) || isHolder(value)) ? value.members : null;
			if(list != null) for (member in list) collect(member, into);
		}
		return into;
	}

	/**
	 * The things of a screen that can be placed, by their names: the main menu's buttons, the variables of the screen and of its
	 * scripts. A piece made of many (a list that scrolls, see `PARTS`) has all of them in `part`, and any of them as its `thing`.
	 */
	public static function things(screen:FlxState):Array<LayoutThing>
	{
		var found:Array<LayoutThing> = [];
		var together:Array<FlxObject> = [];
		function addPart(name:String, part:Array<FlxObject>):Void
		{
			if(part.length < 1) return;
			found.push({name: name, thing: part[0], part: part});
			for (thing in part) together.push(thing);
		}
		for (name => fields in partsOf(screen))
		{
			var part:Array<FlxObject> = [];
			for (field in fields) collect(Reflect.field(screen, field), part);
			addPart(name, part);
		}

		function add(name:String, value:Dynamic, alone:Bool = false):Void
		{
			if(value == null || !Std.isOfType(value, FlxObject) || Std.isOfType(value, FlxCamera) || isHolder(value)) return;
			var thing:FlxObject = value;
			if(!thing.exists) return;
			if(!alone && together.contains(thing)) return;
			for (other in found) if(other.thing == thing) return;
			found.push({name: name, thing: thing});
		}
		if(Std.isOfType(screen, psychlua.StateScripts.NamedObjects))
			for (name => thing in (cast screen:psychlua.StateScripts.NamedObjects).scriptObjects()) add(name, thing, true); //(also one by one)

		function look(name:String, value:Dynamic):Void
		{
			if(value == null || NOT_PLACED.contains(name)) return;
			add(name, value);
			if(!Std.isOfType(value, FlxTypedGroup)) return;
			if(isTogether(screen, name))
			{
				// (not the ones that are part of a piece already)
				var part:Array<FlxObject> = (listNamed(screen, name) != null) ? collect(value, []) : [];
				if(part.length > 0 && !together.contains(part[0])) addPart(name, part);
				return;
			}
			var members:Array<Dynamic> = value.members;
			if(name != 'members' && members != null && members.length <= 12)
				for (i => member in members) add('$name.$i', member);
		}
		for (field in Type.getInstanceFields(Type.getClass(screen)))
		{
			// (its getters aren't called: only what's really a variable)
			var value:Dynamic = null;
			try value = Reflect.field(screen, field) catch(e:Dynamic) {}
			if(value != null && !Reflect.isFunction(value)) look(field, value);
		}
		for (name => value in psychlua.StateScripts.variables(screen)) look(name, value);
		return found;
	}

	/** Its file's text: only what's this mod's. */
	public function text():String
	{
		var names:Array<String> = [for (name in items.keys()) if(own.exists(name) && Reflect.fields(items.get(name)).length > 0) name];
		names.sort(Reflect.compare);
		var lines:Array<String> = [];
		for (name in names)
		{
			var item:LayoutItem = items.get(name);
			var values:Array<String> = [];
			for (field in FIELDS)
			{
				var value:Dynamic = Reflect.field(item, field);
				if(value != null) values.push('"$field": $value');
			}
			if(values.length > 0) lines.push('\t${haxe.Json.stringify(name)}: {${values.join(', ')}}');
		}
		return (lines.length > 0) ? '{\n' + lines.join(',\n') + '\n}\n' : '{\n}\n';
	}
}
