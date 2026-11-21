package options;

import backend.ExtraKeys;
import flixel.FlxCamera;
import flixel.group.FlxGroup;
import flixel.math.FlxPoint;
import objects.Bar;
import objects.Keystrokes;
import objects.StrumNote;

private typedef EditorButton = {bg:FlxSprite, label:FlxText, run:Void->Void}

private enum DragKind
{
	NONE;
	MOVING;
	PICKING;
}

/**
 * The "Custom" style of the Keystrokes: where each key goes, for each number of arrows, over a gray screen with what a song has on it
 * (the arrows of both sides, the health bar and the time bar), to see what's being covered.
 *
 * Dragging moves what's selected. CTRL + click adds to the selection or takes out of it, dragging from an empty place picks everything
 * in that area. The arrow keys move what's selected a pixel at a time (10 with SHIFT).
 */
class KeystrokesEditorSubState extends MusicBeatSubstate
{
	static var lastCount:Int = 4;
	static var snapOn:Bool = false;

	static inline var SNAP:Int = 10;
	static inline var PANEL_W:Int = 780;
	static inline var PANEL_H:Int = 172;
	static inline var HISTORY:Int = 60;

	var cam:FlxCamera;
	var keyCountBefore:Int;
	var mouseBefore:Bool;
	var mouse:FlxPoint = FlxPoint.get();

	var count:Int = 4;
	var previewDown:Bool = false;
	var panelOn:Bool = true;

	var grid:FlxSprite;
	var hud:FlxGroup;
	var layer:FlxGroup;
	var keys:Keystrokes = null;
	var marks:Array<FlxSprite> = [];
	var pickBox:FlxSprite;

	var spots:Array<Float> = [];
	var selected:Array<Bool> = [];
	var undos:Map<Int, Array<Array<Float>>> = [];
	var redos:Map<Int, Array<Array<Float>>> = [];

	var drag:DragKind = NONE;
	var dragX:Float = 0;
	var dragY:Float = 0;
	var dragFrom:Array<Float> = null;
	var dragGrabbed:Int = -1;
	var dragMoved:Bool = false;
	var pickedBefore:Array<Bool> = [];
	var nudgeWait:Float = 0;

	var panel:FlxGroup;
	var panelX:Float = 0;
	var panelY:Float = 0;
	var tabs:Array<EditorButton> = [];
	var buttons:Array<EditorButton> = [];
	var snapButton:EditorButton;
	var scrollButton:EditorButton;

	override function create()
	{
		keyCountBefore = ExtraKeys.keyCount;
		mouseBefore = FlxG.mouse.visible;
		FlxG.mouse.visible = true;
		previewDown = ClientPrefs.data.downScroll;
		count = lastCount;
		ExtraKeys.setKeyCount(count);

		// (a camera of its own: the menus under it can be scrolled or zoomed)
		cam = new FlxCamera();
		cam.bgColor = 0xFF6A6A72;
		FlxG.cameras.add(cam, false);
		cameras = [cam];

		grid = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.TRANSPARENT, true);
		var line:openfl.geom.Rectangle = new openfl.geom.Rectangle();
		for (x in 0...Std.int(FlxG.width / (SNAP * 4)) + 1)
		{
			line.setTo(x * SNAP * 4, 0, 1, FlxG.height);
			grid.pixels.fillRect(line, 0x26FFFFFF);
		}
		for (y in 0...Std.int(FlxG.height / (SNAP * 4)) + 1)
		{
			line.setTo(0, y * SNAP * 4, FlxG.width, 1);
			grid.pixels.fillRect(line, 0x26FFFFFF);
		}
		grid.dirty = true;
		grid.visible = snapOn;
		add(grid);

		hud = new FlxGroup();
		add(hud);
		makePanel(); //(under the keys: one put where it is can still be seen and grabbed)
		layer = new FlxGroup();
		add(layer);

		pickBox = new FlxSprite().makeGraphic(1, 1, 0x55FFE066);
		pickBox.origin.set(0, 0);
		pickBox.visible = false;
		add(pickBox);

		makeHud();
		makeKeys();
		refreshPanel();
		super.create();
	}

	// ------------------------------------------------------------------------------------------
	// What's on the screen
	// ------------------------------------------------------------------------------------------

	// What a song has on the screen, where PlayState puts it
	function makeHud():Void
	{
		for (member in hud.members) if(member != null) member.destroy();
		hud.clear();

		var middle:Bool = ClientPrefs.data.middleScroll;
		var strumX:Float = middle ? PlayState.STRUM_X_MIDDLESCROLL : PlayState.STRUM_X;
		var strumY:Float = previewDown ? FlxG.height - 150 : 50;
		for (player in 0...2)
		{
			for (i in 0...count)
			{
				var strum:StrumNote = new StrumNote(strumX, strumY, i, player);
				strum.downScroll = previewDown;
				if(player == 0)
				{
					if(!ClientPrefs.data.opponentStrums) strum.alpha = 0;
					else if(middle) strum.alpha = 0.35;
					if(middle)
					{
						strum.x += 310;
						if(i >= Std.int(count / 2)) strum.x += FlxG.width / 2 + 25;
					}
				}
				strum.playerPosition();
				strum.playAnim('static');
				hud.add(strum);
			}
		}

		var healthBar:Bar = new Bar(0, FlxG.height * (previewDown ? 0.11 : 0.89), 'healthBar', function() return 1, 0, 2);
		healthBar.screenCenter(X);
		healthBar.leftToRight = false;
		healthBar.setColors(0xFFAF66CE, 0xFF31B0D1);
		healthBar.alpha = ClientPrefs.data.healthBarAlpha;
		hud.add(healthBar);

		var score:FlxText = new FlxText(0, healthBar.y + 40, FlxG.width, 'Score: 0 | Misses: 0 | Rating: ?', 20);
		score.setFormat(Paths.font('vcr.ttf'), 20, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		score.borderSize = 1.25;
		hud.add(score);

		if(ClientPrefs.data.timeBarType == 'Disabled') return;
		var timeText:FlxText = new FlxText(PlayState.STRUM_X + (FlxG.width / 2) - 248, previewDown ? FlxG.height - 44 : 19, 400, '1:23', 32);
		timeText.setFormat(Paths.font('vcr.ttf'), 32, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		timeText.borderSize = 2;
		var timeBar:Bar = new Bar(0, timeText.y + (timeText.height / 4), 'timeBar', function() return 0.4, 0, 1);
		timeBar.screenCenter(X);
		hud.add(timeBar);
		hud.add(timeText);
	}

	// The keys of this number of arrows, and the outline each one has while it's selected
	function makeKeys():Void
	{
		for (member in layer.members) if(member != null) member.destroy();
		layer.clear();
		marks = [];

		spots = Keystrokes.customSpots(count);
		keys = new Keystrokes('Custom', ExtraKeys.actions(count));
		layer.add(keys);
		selected = [for (_ in 0...count + 1) false];

		for (i in 0...count + 1)
		{
			var width:Int = Std.int(keys.itemWidth(i)) + 8;
			var height:Int = Std.int(keys.itemHeight(i)) + 8;
			var mark:FlxSprite = new FlxSprite().makeGraphic(width, height, FlxColor.TRANSPARENT, true);
			flixel.util.FlxSpriteUtil.drawRect(mark, 1, 1, width - 2, height - 2, 0x33FFE066, {thickness: 2, color: 0xFFFFE066});
			mark.visible = false;
			layer.add(mark);
			marks.push(mark);
		}
		placeAll();
	}

	function placeAll():Void
	{
		for (i in 0...count + 1) placeOne(i);
	}

	inline function placeOne(i:Int):Void
	{
		keys.placeItem(i, spots[i * 2], spots[i * 2 + 1]);
		marks[i].setPosition(spots[i * 2] - 4, spots[i * 2 + 1] - 4);
	}

	function showSelection():Void
	{
		for (i in 0...marks.length) marks[i].visible = selected[i];
	}

	// ------------------------------------------------------------------------------------------
	// The panel
	// ------------------------------------------------------------------------------------------

	function makePanel():Void
	{
		panel = new FlxGroup();
		add(panel);
		panelX = (FlxG.width - PANEL_W) / 2;
		panelY = (FlxG.height - PANEL_H) / 2;
		panel.add(new FlxSprite(panelX, panelY).makeGraphic(PANEL_W, PANEL_H, 0xE6202028));

		var tabWidth:Int = 62;
		var left:Float = panelX + (PANEL_W - (9 * tabWidth + 8 * 6)) / 2;
		for (i in 0...9)
		{
			var keysOf:Int = i + 1;
			tabs.push(makeButton(left + i * (tabWidth + 6), panelY + 10, tabWidth, keysOf + 'K', function() changeCount(keysOf)));
		}

		var phrase = function(key:String, text:String) return Language.getPhrase('keystrokes_editor_$key', text);
		var row:Array<{width:Int, text:String, run:Void->Void}> = [
			{width: 90, text: phrase('undo', 'Undo'), run: undo},
			{width: 90, text: phrase('redo', 'Redo'), run: redo},
			{width: 90, text: phrase('reset', 'Reset'), run: resetLayout},
			{width: 90, text: phrase('snap', 'Snap'), run: toggleSnap},
			{width: 140, text: '', run: toggleScroll},
			{width: 76, text: phrase('done', 'Done'), run: leave}
		];
		var total:Float = 5 * 6;
		for (entry in row) total += entry.width;
		var x:Float = panelX + (PANEL_W - total) / 2;
		for (entry in row)
		{
			buttons.push(makeButton(x, panelY + 52, entry.width, entry.text, entry.run));
			x += entry.width + 6;
		}
		snapButton = buttons[3];
		scrollButton = buttons[4];

		var hint:FlxText = new FlxText(panelX + 12, panelY + 94, PANEL_W - 24, Language.getPhrase('keystrokes_editor_hint',
			'Drag: move | CTRL + click: pick several | Drag on nothing: pick an area | CTRL + A: all\nArrows: move a little (SHIFT: more) | 1 to 9 or Q/E: number of arrows | G: snap | D: scroll\nCTRL + Z / Y: undo, redo | R: reset | H: hide this panel | ESC: save and leave'), 14);
		hint.setFormat(Paths.font('vcr.ttf'), 14, FlxColor.WHITE, CENTER);
		panel.add(hint);
	}

	function makeButton(x:Float, y:Float, width:Int, text:String, run:Void->Void):EditorButton
	{
		var bg:FlxSprite = new FlxSprite(x, y).makeGraphic(width, 36, FlxColor.WHITE);
		panel.add(bg);
		var label:FlxText = new FlxText(x, y + 9, width, text, 16);
		label.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.WHITE, CENTER);
		panel.add(label);
		return {bg: bg, label: label, run: run};
	}

	inline function overButton(button:EditorButton):Bool
		return mouse.x >= button.bg.x && mouse.x < button.bg.x + button.bg.width && mouse.y >= button.bg.y && mouse.y < button.bg.y + button.bg.height;

	inline function overPanel():Bool
		return panel.visible && mouse.x >= panelX && mouse.x < panelX + PANEL_W && mouse.y >= panelY && mouse.y < panelY + PANEL_H;

	function refreshPanel():Void
	{
		var down:String = Language.getPhrase(previewDown ? 'keystrokes_editor_down' : 'keystrokes_editor_up', previewDown ? 'Scroll: Down' : 'Scroll: Up');
		if(scrollButton.label.text != down) scrollButton.label.text = down;
		for (i => tab in tabs) tintButton(tab, (i + 1) == count);
		for (button in buttons) tintButton(button, button == snapButton && snapOn);
	}

	inline function tintButton(button:EditorButton, on:Bool):Void
		button.bg.color = on ? 0xFF8A5BD6 : (overButton(button) ? 0xFF565668 : 0xFF3A3A48);

	// ------------------------------------------------------------------------------------------
	// What the player does
	// ------------------------------------------------------------------------------------------

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		FlxG.mouse.getScreenPosition(cam, mouse);
		panel.visible = panelOn && drag == NONE;

		updateMouse();
		if(drag == NONE) updateKeyboard(elapsed);
		if(panel.visible) refreshPanel();
	}

	function updateMouse():Void
	{
		if(drag != NONE)
		{
			if(drag == MOVING) moveDragged();
			else pickArea();
			if(FlxG.mouse.justReleased) endDrag();
			return;
		}
		if(!FlxG.mouse.justPressed) return;

		var hit:Int = itemAtMouse();
		if(hit < 0 && overPanel())
		{
			for (list in [tabs, buttons])
				for (button in list)
					if(overButton(button))
					{
						FlxG.sound.play(Paths.sound('scrollMenu'));
						button.run();
						return;
					}
			return;
		}

		var ctrl:Bool = FlxG.keys.pressed.CONTROL;
		dragX = mouse.x;
		dragY = mouse.y;
		dragMoved = false;
		if(hit < 0)
		{
			if(!ctrl) selectNone();
			pickedBefore = selected.copy();
			drag = PICKING;
			return;
		}

		if(ctrl) selected[hit] = !selected[hit];
		else if(!selected[hit])
		{
			selectNone();
			selected[hit] = true;
		}
		showSelection();
		if(!selected[hit]) return; //(taken out of the selection: nothing to drag)
		dragGrabbed = hit;
		dragFrom = spots.copy();
		drag = MOVING;
	}

	// The one on top of the others, where the mouse is
	function itemAtMouse():Int
	{
		var i:Int = count + 1;
		while(--i >= 0)
		{
			var x:Float = spots[i * 2];
			var y:Float = spots[i * 2 + 1];
			if(mouse.x >= x && mouse.x < x + keys.itemWidth(i) && mouse.y >= y && mouse.y < y + keys.itemHeight(i)) return i;
		}
		return -1;
	}

	function moveDragged():Void
	{
		var moveX:Float = mouse.x - dragX;
		var moveY:Float = mouse.y - dragY;
		if(!dragMoved && Math.abs(moveX) < 3 && Math.abs(moveY) < 3) return; //(a click isn't a drag)
		dragMoved = true;

		if(snapOn) //(the one being held goes on the grid, the others keep their distance to it)
		{
			moveX = Math.round((dragFrom[dragGrabbed * 2] + moveX) / SNAP) * SNAP - dragFrom[dragGrabbed * 2];
			moveY = Math.round((dragFrom[dragGrabbed * 2 + 1] + moveY) / SNAP) * SNAP - dragFrom[dragGrabbed * 2 + 1];
		}
		moveSelection(dragFrom, moveX, moveY);
	}

	// Moves what's selected from where it was, all of it staying on the screen
	function moveSelection(from:Array<Float>, moveX:Float, moveY:Float):Void
	{
		var left:Float = FlxG.width;
		var top:Float = FlxG.height;
		var right:Float = 0;
		var bottom:Float = 0;
		for (i in 0...count + 1)
		{
			if(!selected[i]) continue;
			left = Math.min(left, from[i * 2]);
			top = Math.min(top, from[i * 2 + 1]);
			right = Math.max(right, from[i * 2] + keys.itemWidth(i));
			bottom = Math.max(bottom, from[i * 2 + 1] + keys.itemHeight(i));
		}
		moveX = Math.max(-left, Math.min(moveX, FlxG.width - right));
		moveY = Math.max(-top, Math.min(moveY, FlxG.height - bottom));
		for (i in 0...count + 1)
		{
			if(!selected[i]) continue;
			spots[i * 2] = from[i * 2] + moveX;
			spots[i * 2 + 1] = from[i * 2 + 1] + moveY;
			placeOne(i);
		}
	}

	function pickArea():Void
	{
		var left:Float = Math.min(dragX, mouse.x);
		var top:Float = Math.min(dragY, mouse.y);
		var width:Float = Math.abs(mouse.x - dragX);
		var height:Float = Math.abs(mouse.y - dragY);
		pickBox.setPosition(left, top);
		pickBox.scale.set(width, height);
		pickBox.visible = true;

		for (i in 0...count + 1)
		{
			var x:Float = spots[i * 2];
			var y:Float = spots[i * 2 + 1];
			var inside:Bool = x < left + width && x + keys.itemWidth(i) > left && y < top + height && y + keys.itemHeight(i) > top;
			selected[i] = pickedBefore[i] || inside;
		}
		showSelection();
	}

	function endDrag():Void
	{
		if(drag == MOVING)
		{
			if(dragMoved)
			{
				remember(dragFrom);
				keep();
			}
			// (a click on one of many that were selected: only that one stays)
			else if(!FlxG.keys.pressed.CONTROL)
			{
				selectNone();
				selected[dragGrabbed] = true;
				showSelection();
			}
		}
		pickBox.visible = false;
		drag = NONE;
	}

	function updateKeyboard(elapsed:Float):Void
	{
		var keyboard = FlxG.keys;
		var ctrl:Bool = keyboard.pressed.CONTROL;
		if(controls.BACK)
		{
			leave();
			return;
		}

		if(ctrl)
		{
			if(keyboard.justPressed.A)
			{
				selected = [for (_ in 0...count + 1) true];
				showSelection();
			}
			if(keyboard.justPressed.Z) keyboard.pressed.SHIFT ? redo() : undo();
			if(keyboard.justPressed.Y) redo();
		}
		else
		{
			var pressed:Int = cast keyboard.firstJustPressed();
			if(pressed >= 49 && pressed <= 57) changeCount(pressed - 48); //(1 to 9)
			else if(pressed >= 97 && pressed <= 105) changeCount(pressed - 96); //(the same on the numeric keypad)
			if(keyboard.justPressed.Q) changeCount(FlxMath.wrap(count - 1, ExtraKeys.MIN, ExtraKeys.MAX));
			if(keyboard.justPressed.E) changeCount(FlxMath.wrap(count + 1, ExtraKeys.MIN, ExtraKeys.MAX));
			if(keyboard.justPressed.G) toggleSnap();
			if(keyboard.justPressed.D) toggleScroll();
			if(keyboard.justPressed.H) panelOn = !panelOn;
			if(controls.RESET) resetLayout();
		}

		// the arrows: a step on each press, and quickly while they're held
		var moveX:Int = (keyboard.pressed.RIGHT ? 1 : 0) - (keyboard.pressed.LEFT ? 1 : 0);
		var moveY:Int = (keyboard.pressed.DOWN ? 1 : 0) - (keyboard.pressed.UP ? 1 : 0);
		if(moveX == 0 && moveY == 0 || !selected.contains(true)) return;

		var justNow:Bool = keyboard.justPressed.LEFT || keyboard.justPressed.RIGHT || keyboard.justPressed.UP || keyboard.justPressed.DOWN;
		if(justNow)
		{
			remember(spots);
			nudgeWait = 0.35;
		}
		else
		{
			nudgeWait -= elapsed;
			if(nudgeWait > 0) return;
			nudgeWait = 0.04;
		}
		var step:Int = keyboard.pressed.SHIFT ? SNAP : 1;
		moveSelection(spots.copy(), moveX * step, moveY * step);
		keep();
	}

	function selectNone():Void
	{
		for (i in 0...selected.length) selected[i] = false;
		showSelection();
	}

	function changeCount(value:Int):Void
	{
		if(value == count) return;
		count = lastCount = value;
		ExtraKeys.setKeyCount(count);
		makeHud();
		makeKeys();
		refreshPanel();
		FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	function toggleSnap():Void
	{
		snapOn = !snapOn;
		grid.visible = snapOn;
		refreshPanel();
	}

	function toggleScroll():Void
	{
		previewDown = !previewDown;
		makeHud();
		refreshPanel();
	}

	inline function keep():Void
		Keystrokes.saveSpots(count, spots);

	// What it was before a change, to go back to
	function remember(before:Array<Float>):Void
	{
		if(!undos.exists(count)) undos.set(count, []);
		var list:Array<Array<Float>> = undos.get(count);
		list.push(before.copy());
		if(list.length > HISTORY) list.shift();
		redos.set(count, []);
	}

	function undo():Void
	{
		var list:Array<Array<Float>> = undos.get(count);
		if(list == null || list.length < 1) return;
		if(!redos.exists(count)) redos.set(count, []);
		redos.get(count).push(spots.copy());
		spots = list.pop();
		placeAll();
		keep();
	}

	function redo():Void
	{
		var list:Array<Array<Float>> = redos.get(count);
		if(list == null || list.length < 1) return;
		undos.get(count).push(spots.copy());
		spots = list.pop();
		placeAll();
		keep();
	}

	function resetLayout():Void
	{
		remember(spots);
		spots = Keystrokes.defaultSpots(count);
		Keystrokes.saveSpots(count, null);
		selectNone();
		placeAll();
		FlxG.sound.play(Paths.sound('cancelMenu'));
	}

	function leave():Void
	{
		ClientPrefs.saveSettings();
		FlxG.sound.play(Paths.sound('cancelMenu'));
		close();
	}

	override function destroy()
	{
		super.destroy();
		ExtraKeys.setKeyCount(keyCountBefore);
		FlxG.mouse.visible = mouseBefore;
		mouse.put();
		if(cam != null) FlxG.cameras.remove(cam);
	}
}
