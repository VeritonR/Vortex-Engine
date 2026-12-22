package states.editors;

import backend.MenuLayout;
import backend.Tutorial;
import flixel.FlxObject;
import flixel.FlxState;
import states.editors.content.Prompt;

private typedef Thing = LayoutThing;
private typedef Box = {x:Float, y:Float, width:Float, height:Float};

/**
 * Places the things of the game's menus with the mouse, for a mod: opens over the menu itself, stopped, and saves what was changed
 * in the mod's "states/<the menu>.json" (backend.MenuLayout). No script is needed for it.
 */
class MenuLayoutEditor extends MusicBeatSubstate
{
	/** The menus it goes through with PAGE UP and PAGE DOWN, before the ones made by the mod. */
	static final SCREENS:Array<String> = ['MainMenuState', 'StoryMenuState', 'FreeplayState', 'CreditsState', 'AchievementsMenuState',
		'GalleryState', 'MultiplayerMenuState', 'ModsMenuState'];

	/** The menu that's being opened to be edited. */
	public static var wanted(default, null):String = null;

	static inline final BAR:Int = 72;
	static final HANDLE:Int = 0xFF5FFFB4;
	static final HOVER:Int = 0xFFFFFFFF;

	/** Opens the editor on a menu. */
	public static function edit(name:String):Void
	{
		FlxTransitionableState.skipNextTransIn = true;
		var next:FlxState = screenFor(name);
		if(next != null) MusicBeatState.switchState(next);
	}

	/** The menu to open to edit it: the editor comes over it when it's made. */
	public static function screenFor(name:String):FlxState
	{
		var next:FlxState = psychlua.StateScripts.makeState(name);
		if(next == null) return null;
		wanted = name;
		FlxTransitionableState.skipNextTransOut = true;
		return next;
	}

	/** A menu was made: called by psychlua.StateScripts. */
	public static function screenMade(state:FlxState):Void
	{
		if(wanted == null || Std.isOfType(state, states.TitleState)) return; //(the title: what's under the first menu, see backend.DirectPlay)
		var name:String = wanted;
		wanted = null;
		if(psychlua.StateScripts.nameOf(state) != name && !Std.isOfType(state, states.FreeplayStateVslice)) return;
		state.openSubState(new MenuLayoutEditor(state));
	}

	var screen:FlxState;
	var name:String;
	var layout:MenuLayout;
	var things:Array<Thing> = [];
	var selected:Thing = null;
	var hovered:Thing = null;

	var cam:FlxCamera;
	var lines:FlxSprite;
	var info:FlxText;
	var help:FlxText;
	var bar:FlxSprite;

	var undo:Array<String> = [];
	var redo:Array<String> = [];
	var saved:String;
	var dragging:Bool = false;
	var dragX:Float = 0;
	var dragY:Float = 0;
	// (the menu goes on for a moment: it's still putting its things in their places when it opens, or something was hidden)
	var settling:Float = 0;
	var oldUpdate:Bool;
	var oldMouse:Bool;
	var notice:String = null;
	var noticeTime:Float = 0;
	var leaving:Bool = false;

	public function new(screen:FlxState)
	{
		super();
		this.screen = screen;
	}

	override function create():Void
	{
		super.create();
		name = psychlua.StateScripts.nameOf(screen);
		layout = MenuLayout.forEditing(screen, name);
		saved = snapshot();
		oldUpdate = screen.persistentUpdate;
		oldMouse = FlxG.mouse.visible;
		screen.persistentDraw = true;
		settle(Std.isOfType(screen, states.FreeplayStateVslice) ? 2 : 0.8);

		cam = new FlxCamera();
		cam.bgColor = FlxColor.TRANSPARENT;
		FlxG.cameras.add(cam, false);
		cameras = [cam];

		lines = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		lines.origin.set();
		lines.scrollFactor.set();

		bar = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		bar.origin.set();
		bar.scale.set(FlxG.width, BAR);
		bar.scrollFactor.set();
		bar.alpha = 0.75;
		add(bar);
		info = makeText(8, 0xFFFFFFFF);
		help = makeText(32, 0xFFCFC6E0);
		help.text = Language.getPhrase('menu_layout_help',
			'Drag: move | Arrows: 1 px (SHIFT: 10) | Wheel: size | A/D: turn | C: center | H: hide | R: reset | TAB: next one\nCTRL+Z/Y: undo, redo | CTRL+S: save | PAGE UP/DOWN: other menu | ESC: leave');
	}

	function makeText(y:Float, color:FlxColor):FlxText
	{
		var text:FlxText = new FlxText(10, y, FlxG.width - 20, '', 16);
		text.setFormat(Paths.font('vcr.ttf'), (y > 20) ? 14 : 16, color, LEFT, OUTLINE, FlxColor.BLACK);
		text.scrollFactor.set();
		add(text);
		return text;
	}

	function settle(time:Float):Void
	{
		settling = Math.max(settling, time);
		screen.persistentUpdate = true;
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if(leaving) return;
		MenuLayout.raise(); //(what moves is where it's drawn: the mouse is on what's seen)
		FlxG.mouse.visible = true;
		if(noticeTime > 0) noticeTime -= elapsed;

		if(settling > 0)
		{
			settling -= elapsed;
			if(settling <= 0)
			{
				screen.persistentUpdate = false;
				things = MenuLayout.things(screen);
				if(selected != null) selected = thingNamed(selected.name);
			}
			updateInfo();
			return;
		}

		mouse();
		if(!keys()) return;
		updateInfo();
	}

	// ------------------------------------------------------------------------------------------
	// The mouse and the keys
	// ------------------------------------------------------------------------------------------

	function mouse():Void
	{
		var point:FlxPoint = FlxG.mouse.getViewPosition(cam);
		var x:Float = point.x, y:Float = point.y;
		point.put();

		// (out of the way of what's being placed: on the other side of the screen from the mouse)
		var top:Float = (y < BAR + 20) ? FlxG.height - BAR : (y > FlxG.height - BAR - 20) ? 0 : bar.y;
		if(top != bar.y)
		{
			bar.y = top;
			info.y = top + 8;
			help.y = top + 32;
		}

		if(dragging)
		{
			if(!FlxG.mouse.pressed || selected == null) dragging = false;
			else if(x != dragX || y != dragY)
			{
				var zoom:Float = (selected.thing.camera != null && selected.thing.camera.zoom != 0) ? selected.thing.camera.zoom : 1;
				moveTo(dragFromX + (x - dragX) / zoom, dragFromY + (y - dragY) / zoom);
			}
			return;
		}

		hovered = under(x, y);
		if(FlxG.mouse.justPressed)
		{
			selected = hovered;
			if(selected != null)
			{
				remember();
				dragging = true;
				dragX = x;
				dragY = y;
				dragFromX = placeX(selected);
				dragFromY = placeY(selected);
			}
		}
		if(FlxG.mouse.wheel != 0) scale(FlxG.mouse.wheel > 0 ? 0.05 : -0.05);
	}

	var dragFromX:Float = 0;
	var dragFromY:Float = 0;

	// The smallest thing under a point: a button, not the background behind it
	function under(x:Float, y:Float):Thing
	{
		var best:Thing = null;
		var bestSize:Float = Math.POSITIVE_INFINITY;
		for (thing in things)
		{
			var box:Box = boxOf(thing);
			if(box == null || x < box.x || y < box.y || x > box.x + box.width || y > box.y + box.height) continue;
			var size:Float = box.width * box.height;
			if(size <= 0 || size >= bestSize) continue;
			best = thing;
			bestSize = size;
		}
		return best;
	}

	function boxOf(thing:Thing):Box
	{
		if(thing == null) return null;
		if(thing.part != null) return Tutorial.boundsOf([for (piece in thing.part) if(shown(piece)) piece]);
		if(!thing.thing.exists) return null;
		if(Std.isOfType(thing.thing, FlxSprite) && (cast thing.thing:FlxSprite).alpha <= 0) return null;
		return Tutorial.boundsOf(thing.thing);
	}

	static function shown(thing:FlxObject):Bool
		return thing.exists && thing.visible && !(Std.isOfType(thing, FlxSprite) && (cast thing:FlxSprite).alpha <= 0);

	// Where a thing is, or how far it was moved if that's what's written for it
	function placeX(thing:Thing):Float
		return layout.isMoved(thing.name) ? MenuLayout.movedX(screen, thing.name) : thing.thing.x - MenuLayout.shift(thing.thing);

	function placeY(thing:Thing):Float
		return layout.isMoved(thing.name) ? MenuLayout.movedY(screen, thing.name) : thing.thing.y;

	// False: the menu is being left
	function keys():Bool
	{
		var pressed = FlxG.keys.justPressed;
		if(FlxG.keys.pressed.CONTROL)
		{
			if(pressed.S) save();
			else if(pressed.Z) step(undo, redo);
			else if(pressed.Y) step(redo, undo);
			return true;
		}
		if(pressed.ESCAPE)
		{
			leave(() -> MusicBeatState.switchState(new MasterEditorMenu()));
			return false;
		}
		if(pressed.PAGEUP || pressed.PAGEDOWN)
		{
			var list:Array<String> = screens();
			var index:Int = FlxMath.wrap(list.indexOf(name) + (pressed.PAGEDOWN ? 1 : -1), 0, list.length - 1);
			leave(() -> edit(list[index]));
			return false;
		}
		if(pressed.TAB && things.length > 0)
			selected = things[FlxMath.wrap(things.indexOf(selected) + (FlxG.keys.pressed.SHIFT ? -1 : 1), 0, things.length - 1)];
		if(selected == null || dragging) return true;

		var by:Int = FlxG.keys.pressed.SHIFT ? 10 : 1;
		var moveX:Int = (pressed.RIGHT ? by : 0) - (pressed.LEFT ? by : 0);
		var moveY:Int = (pressed.DOWN ? by : 0) - (pressed.UP ? by : 0);
		if(moveX != 0 || moveY != 0)
		{
			remember();
			moveTo(placeX(selected) + moveX, placeY(selected) + moveY);
		}
		if(pressed.C)
		{
			var box:Box = boxOf(selected);
			if(layout.isMoved(selected.name) && box != null)
			{
				remember();
				var camera:FlxCamera = selected.thing.camera;
				moveTo(placeX(selected) + (cam.width / 2 - box.x - box.width / 2) / ((camera != null && camera.zoom != 0) ? camera.zoom : 1), placeY(selected));
			}
			else if(!layout.isMoved(selected.name))
			{
				remember();
				moveTo((FlxG.width - selected.thing.width) / 2, selected.thing.y);
			}
		}
		if((pressed.A || pressed.D) && selected.part != null) tellGroup();
		else if(pressed.A || pressed.D)
		{
			var item:LayoutItem = change();
			item.angle = Math.round(selected.thing.angle + (pressed.D ? by : -by));
			layout.apply();
		}
		if(pressed.H)
		{
			var item:LayoutItem = change();
			item.visible = (item.visible == false) ? null : false;
			layout.apply();
			settle(0.05); //(the main menu closes up without the button)
		}
		if(pressed.R && layout.items.exists(selected.name))
		{
			remember();
			layout.items.remove(selected.name);
			layout.apply();
			settle(0.05);
		}
		return true;
	}

	function moveTo(x:Float, y:Float):Void
	{
		var item:LayoutItem = itemOf(selected.name);
		x = Math.round(x);
		y = Math.round(y);
		if(layout.isMoved(selected.name))
		{
			item.moveX = (x != 0) ? x : null;
			item.moveY = (y != 0) ? y : null;
			MenuLayout.raise();
			return;
		}
		// (only what moved is written down: a button moved sideways still goes up and down with the list)
		if(item.x != null || x != Math.round(selected.thing.x - MenuLayout.shift(selected.thing))) item.x = x;
		if(item.y != null || y != Math.round(selected.thing.y)) item.y = y;
		MenuLayout.keep();
	}

	function scale(by:Float):Void
	{
		if(selected == null) return;
		if(selected.part != null || !MenuLayout.canScale(selected.thing))
		{
			tellGroup();
			return;
		}
		var item:LayoutItem = change();
		item.scale = Math.max(0.05, Math.round(((item.scale != null) ? item.scale + by : 1 + by) * 100) / 100);
		layout.apply();
	}

	function tellGroup():Void
		tell(Language.getPhrase('menu_layout_group', 'This one is a group: it can be moved and hidden, not resized or turned.'));

	// ------------------------------------------------------------------------------------------
	// What was changed
	// ------------------------------------------------------------------------------------------

	function itemOf(thing:String):LayoutItem
	{
		var item:LayoutItem = layout.items.get(thing);
		if(item == null) layout.items.set(thing, item = {});
		layout.own.set(thing, true);
		return item;
	}

	function change():LayoutItem
	{
		remember();
		return itemOf(selected.name);
	}

	// Everything as it is now, always written the same way: it's compared with what was saved
	function snapshot():String
	{
		var list:Array<Dynamic> = [];
		for (thing => item in layout.items)
		{
			var values:Dynamic = {};
			for (field in MenuLayout.FIELDS)
				if(Reflect.field(item, field) != null) Reflect.setField(values, field, Reflect.field(item, field));
			if(Reflect.fields(values).length > 0) list.push({name: thing, item: values, own: layout.own.exists(thing)});
		}
		list.sort((a, b) -> Reflect.compare(a.name, b.name));
		return haxe.Json.stringify(list);
	}

	function remember():Void
	{
		var now:String = snapshot();
		if(undo.length < 1 || undo[undo.length - 1] != now) undo.push(now);
		if(undo.length > 100) undo.shift();
		redo = [];
	}

	function step(from:Array<String>, to:Array<String>):Void
	{
		var now:String = snapshot();
		// (a click that moved nothing left one that's the same)
		while(from.length > 0 && from[from.length - 1] == now) from.pop();
		if(from.length < 1) return;
		to.push(now);
		layout.items.clear();
		layout.own.clear();
		var list:Array<Dynamic> = haxe.Json.parse(from.pop());
		for (entry in list)
		{
			layout.items.set(entry.name, entry.item);
			if(entry.own) layout.own.set(entry.name, true);
		}
		layout.apply();
		settle(0.05);
	}

	inline function unsaved():Bool return snapshot() != saved;

	function save():Void
	{
		var folder:String = MenuLayout.modFolder();
		try
		{
			if(!FileSystem.exists(folder)) FileSystem.createDirectory(folder);
			var problem:String = CoolUtil.saveFilesTogether([{path: folder + name + '.json', text: layout.text()}]);
			if(problem != null) throw problem;
			saved = snapshot();
			FlxG.sound.play(Paths.sound('confirmMenu'), 0.5);
			tell(Language.getPhrase('menu_layout_saved', 'Saved: {1}', [folder + name + '.json']));
		}
		catch(e:Dynamic) tell(Language.getPhrase('menu_layout_not_saved', 'It couldn\'t be saved: {1}', [Std.string(e)]));
	}

	// ------------------------------------------------------------------------------------------
	// Going to another menu
	// ------------------------------------------------------------------------------------------

	// The engine's menus, and the ones the mod made with a file of its own
	static function screens():Array<String>
	{
		var list:Array<String> = SCREENS.copy();
		if(states.FreeplayState.vsliceInstead()) list[list.indexOf('FreeplayState')] = 'FreeplayStateVslice';
		var folder:String = MenuLayout.modFolder();
		if(FileSystem.exists(folder))
			for (file in FileSystem.readDirectory(folder))
			{
				if(!file.endsWith('.hx')) continue;
				var made:String = file.substr(0, file.length - 3);
				if(!list.contains(made) && Type.resolveClass('states.' + made) == null && Type.resolveClass('options.' + made) == null
					&& psychlua.StateScripts.makeState(made) != null) list.push(made);
			}
		return list;
	}

	function leave(then:Void->Void):Void
	{
		if(!unsaved())
		{
			go(then);
			return;
		}
		persistentUpdate = false;
		var prompt:Prompt = new Prompt(Language.getPhrase('menu_layout_unsaved', 'There\'s unsaved progress,\nare you sure you want to exit?'),
			() -> go(then), null, 'Exit');
		prompt.cameras = [cam];
		openSubState(prompt);
	}

	function go(then:Void->Void):Void
	{
		leaving = true;
		wanted = null;
		FlxTransitionableState.skipNextTransIn = true;
		then();
	}

	override function destroy():Void
	{
		if(screen != null) screen.persistentUpdate = oldUpdate;
		FlxG.mouse.visible = oldMouse;
		super.destroy();
	}

	// ------------------------------------------------------------------------------------------
	// What's shown
	// ------------------------------------------------------------------------------------------

	function thingNamed(name:String):Thing
	{
		for (thing in things) if(thing.name == name) return thing;
		return null;
	}

	function tell(text:String):Void
	{
		notice = text;
		noticeTime = 4;
	}

	function updateInfo():Void
	{
		var text:String = name + (unsaved() ? '*' : '');
		if(noticeTime > 0) text += '  |  ' + notice;
		else if(selected != null)
		{
			var item:LayoutItem = layout.items.get(selected.name);
			text += '  |  ${selected.name}   ';
			if(layout.isMoved(selected.name)) text += Language.getPhrase('menu_layout_moved', 'moved: {1}, {2}', [placeX(selected), placeY(selected)]);
			else text += 'x: ${Math.round(placeX(selected))}   y: ${Math.round(placeY(selected))}';
			if(item != null && item.scale != null) text += '   ${Math.round(item.scale * 100)}%';
			if(selected.part == null && selected.thing.angle != 0) text += '   ${Math.round(selected.thing.angle)}°';
			if(item != null && item.visible == false) text += '   ' + Language.getPhrase('menu_layout_hidden', '(hidden: H shows it)');
		}
		else text += '  |  ' + Language.getPhrase('menu_layout_pick', 'Click on something to pick it');
		if(info.text != text) info.text = text;
	}

	override function draw():Void
	{
		if(!leaving && settling <= 0)
		{
			for (name in layout.items.keys())
			{
				var thing:Thing = thingNamed(name);
				if(thing != null && thing != selected) outline(boxOf(thing), HANDLE, 1, 0.5);
			}
			if(hovered != selected) outline(boxOf(hovered), HOVER, 2, 0.8);
			outline(boxOf(selected), HANDLE, 3, 1);
		}
		super.draw();
	}

	function outline(box:Box, color:Int, size:Int, alpha:Float):Void
	{
		if(box == null) return;
		line(box.x, box.y, box.width, size, color, alpha);
		line(box.x, box.y + box.height - size, box.width, size, color, alpha);
		line(box.x, box.y, size, box.height, color, alpha);
		line(box.x + box.width - size, box.y, size, box.height, color, alpha);
	}

	function line(x:Float, y:Float, width:Float, height:Float, color:Int, alpha:Float):Void
	{
		lines.setPosition(x, y);
		lines.scale.set(width, height);
		lines.color = color & 0xFFFFFF;
		lines.alpha = alpha;
		lines.cameras = [cam];
		lines.draw();
	}
}
