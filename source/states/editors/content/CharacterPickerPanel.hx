package states.editors.content;

import backend.ui.PsychUIInputText;
import flixel.FlxBasic;
import flixel.group.FlxGroup.FlxTypedGroup;
import states.editors.content.ChartEditorStyle as Style;

/**
 * The character editor's list of characters: a panel on the left of the screen, from the top to the bottom, opened by the tab
 * on the screen's edge (or Ctrl + F). It has a field on top to look for a name, and the list moves with the mouse wheel or by being
 * dragged with the mouse. A click picks a character. A press that moved more than a few pixels was a drag and picks nothing, and
 * one that stops the list while it still slides from a drag only stops it.
 *
 * Its things are on the editor's HUD camera, the names on a camera of their own (`listCamera`), which cuts them where the list ends.
 */
class CharacterPickerPanel extends FlxTypedGroup<FlxBasic>
{
	public static inline final WIDTH:Int = 330;
	static inline final ROW:Int = 30;
	static inline final TOP:Int = 100; // where the list starts
	static inline final BOTTOM_GAP:Int = 10;
	static inline final DRAG_START:Float = 8; // how far a press has to move to be a drag
	static inline final TAB_WIDTH:Int = 28;
	static inline final TAB_HEIGHT:Int = 136;

	public var isOpen(default, null):Bool = false;
	/** Called with the name of the character picked (the panel closes itself). */
	public var onPick:String->Void = null;
	/** The small text on a row's right, null for none: the V-Slice mod a character is from. */
	public var describe:String->String = null;

	public var search(default, null):PsychUIInputText;
	public var listCamera(default, null):FlxCamera;

	var hud:FlxCamera;
	var tab:FlxSprite;
	var tabLine:FlxSprite;
	var tabText:FlxText;
	var bg:FlxSprite;
	var edge:FlxSprite;
	var title:FlxText;
	var closeText:FlxText;
	var countText:FlxText;
	var hintText:FlxText;
	var emptyText:FlxText;

	// (in listCamera: a row is at y = index * ROW)
	var hoverBg:FlxSprite;
	var currentBg:FlxSprite;
	var keyBg:FlxSprite;
	var names:Array<FlxText> = [];
	var notes:Array<FlxText> = [];
	var rowIndex:Array<Int> = [];

	var all:Array<String> = [];
	var shown:Array<String> = [];
	var current:String = null;
	var highlighted:Int = -1; // the one ENTER picks while typing (UP and DOWN move it)

	var slide:Float = 0; // 0 closed, 1 open
	var scroll:Float = 0;
	var wheelTarget:Float = -1; // where the wheel is taking the list (-1: nowhere)
	var velocity:Float = 0; // pixels per second the list goes on sliding at after a drag

	var pressing:Bool = false;
	var dragging:Bool = false;
	var stopOnly:Bool = false;
	var pressY:Float = 0;
	var pressScroll:Float = 0;
	var pressRow:Int = -1;
	var lastY:Float = 0;

	public function new(hud:FlxCamera)
	{
		super();
		this.hud = hud;

		listCamera = new FlxCamera(0, TOP, WIDTH, FlxG.height - TOP - BOTTOM_GAP);
		listCamera.bgColor = FlxColor.TRANSPARENT;
		listCamera.visible = false;
		FlxG.cameras.add(listCamera, false);

		bg = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		bg.setGraphicSize(WIDTH, FlxG.height);
		bg.updateHitbox();
		bg.color = Style.PANEL;
		addHud(bg);

		edge = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		edge.setGraphicSize(2, FlxG.height);
		edge.updateHitbox();
		edge.color = Style.EDGE;
		addHud(edge);

		title = new FlxText(0, 12, WIDTH - 60, 'Characters', 20);
		title.color = Style.TEXT;
		addHud(title);

		closeText = new FlxText(0, 12, 30, 'X', 20);
		closeText.alignment = CENTER;
		closeText.color = Style.MUTED;
		addHud(closeText);

		search = new PsychUIInputText(0, 46, WIDTH - 24, '', 16);
		search.onChange = function(_, _) filter();
		search.onPressEnter = function(_) pickHighlighted();
		search.cameras = [hud];
		Style.styleInput(search);
		add(search);

		hintText = new FlxText(0, 47, WIDTH - 30, 'Type a name to search...', 16);
		hintText.color = Style.FAINT;
		addHud(hintText);

		countText = new FlxText(0, 74, WIDTH - 24, '', 12);
		countText.color = Style.FAINT;
		addHud(countText);

		tab = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		tab.setGraphicSize(TAB_WIDTH, TAB_HEIGHT);
		tab.updateHitbox();
		tab.color = Style.PANEL;
		addHud(tab);

		tabLine = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		tabLine.setGraphicSize(3, TAB_HEIGHT);
		tabLine.updateHitbox();
		tabLine.color = Style.ACCENT;
		addHud(tabLine);

		tabText = new FlxText(0, 0, 0, 'CHARACTERS', 12);
		tabText.color = Style.TEXT;
		tabText.angle = 90;
		addHud(tabText);

		// the rows
		currentBg = rowBg(Style.SELECTED, 1);
		keyBg = rowBg(Style.PANEL_HOVER, 1);
		hoverBg = rowBg(Style.PANEL_HOVER, 0.8);
		var count:Int = Math.ceil(listCamera.height / ROW) + 1;
		for (i in 0...count)
		{
			var name:FlxText = new FlxText(12, 0, WIDTH - 24, '', 16);
			name.cameras = [listCamera];
			name.active = false;
			add(name);
			names.push(name);

			var note:FlxText = new FlxText(12, 0, WIDTH - 24, '', 12);
			note.alignment = RIGHT;
			note.color = Style.FAINT;
			note.cameras = [listCamera];
			note.active = false;
			add(note);
			notes.push(note);
			rowIndex.push(-2);
		}

		emptyText = new FlxText(12, 10, WIDTH - 24, 'No character has that name', 16);
		emptyText.color = Style.MUTED;
		emptyText.cameras = [listCamera];
		add(emptyText);

		place();
	}

	function addHud(sprite:FlxSprite):Void
	{
		sprite.cameras = [hud];
		sprite.scrollFactor.set();
		sprite.active = false;
		add(sprite);
	}

	function rowBg(color:FlxColor, alpha:Float):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		sprite.setGraphicSize(WIDTH, ROW);
		sprite.updateHitbox();
		sprite.color = color;
		sprite.alpha = alpha;
		sprite.cameras = [listCamera];
		sprite.active = false;
		sprite.visible = false;
		add(sprite);
		return sprite;
	}

	/**
	 * Opens the panel with these characters, the current one in sight, and the search field ready to be typed on.
	 */
	public function open(characters:Array<String>, current:String):Void
	{
		all = (characters != null) ? [for (name in characters) if(name != null && name.length > 0) name] : [];
		this.current = current;
		isOpen = true;
		search.text = '';
		filter();
		var index:Int = shown.indexOf(current);
		scroll = (index > -1) ? index * ROW - (listCamera.height - ROW) / 2 : 0;
		clampScroll();
		velocity = 0;
		wheelTarget = -1;
		pressing = dragging = false;
		PsychUIInputText.focusOn = search;
		search.selectIndex = -1;
		search.caretIndex = 0; //(focused without a click, the caret was at -1: the second letter went before the first)
	}

	public function close():Void
	{
		if(!isOpen) return;
		isOpen = false;
		pressing = dragging = false;
		if(PsychUIInputText.focusOn == search) PsychUIInputText.focusOn = null;
	}

	/**
	 * If the mouse is on the panel or on its tab (the editor leaves the mouse alone then).
	 */
	public function mouseOver():Bool
	{
		var x:Float = FlxG.mouse.gameX, y:Float = FlxG.mouse.gameY;
		if(slide > 0 && x < panelX() + WIDTH && y >= 0 && y < FlxG.height) return true;
		return x >= tab.x && x < tab.x + TAB_WIDTH && y >= tab.y && y < tab.y + TAB_HEIGHT;
	}

	inline function panelX():Float return Math.round(-WIDTH * (1 - slide));
	inline function listHeight():Float return listCamera.height;
	inline function maxScroll():Float return Math.max(0, shown.length * ROW - listHeight());

	function clampScroll():Void
	{
		var most:Float = maxScroll();
		if(scroll < 0 || scroll > most)
		{
			scroll = FlxMath.bound(scroll, 0, most);
			velocity = 0;
		}
	}

	function filter():Void
	{
		var wanted:String = (search.text != null) ? search.text.trim().toLowerCase() : '';
		if(wanted.length < 1) shown = all.copy();
		else
		{
			// the names that start with it first, then the ones that have it
			var starting:Array<String> = [], having:Array<String> = [];
			for (name in all)
			{
				var lower:String = name.toLowerCase();
				if(lower.startsWith(wanted)) starting.push(name);
				else if(lower.contains(wanted) || (describe != null && (describe(name) ?? '').toLowerCase().contains(wanted))) having.push(name);
			}
			shown = starting.concat(having);
		}
		highlighted = (wanted.length > 0 && shown.length > 0) ? 0 : -1;
		scroll = 0;
		velocity = 0;
		wheelTarget = -1;
		for (i in 0...rowIndex.length) rowIndex[i] = -2; //(written again)
		countText.text = (shown.length == 1) ? '1 character' : '${shown.length} characters';
	}

	function pickHighlighted():Void
	{
		var index:Int = (highlighted > -1) ? highlighted : 0;
		if(index < shown.length) pick(shown[index]);
	}

	function pick(name:String):Void
	{
		close();
		if(onPick != null) onPick(name);
	}

	function rowAtMouse():Int
	{
		var x:Float = FlxG.mouse.gameX - panelX(), y:Float = FlxG.mouse.gameY - TOP;
		if(x < 0 || x >= WIDTH || y < 0 || y >= listHeight()) return -1;
		var index:Int = Math.floor((y + scroll) / ROW);
		return (index < shown.length) ? index : -1;
	}

	function inList():Bool
	{
		var x:Float = FlxG.mouse.gameX - panelX(), y:Float = FlxG.mouse.gameY - TOP;
		return x >= 0 && x < WIDTH && y >= 0 && y < listHeight();
	}

	override function update(elapsed:Float):Void
	{
		var overTab:Bool = FlxG.mouse.gameX >= tab.x && FlxG.mouse.gameX < tab.x + TAB_WIDTH && FlxG.mouse.gameY >= tab.y && FlxG.mouse.gameY < tab.y + TAB_HEIGHT;
		tab.color = overTab ? Style.PANEL_HOVER : Style.PANEL;

		if(isOpen) updateOpen(elapsed, overTab);
		else if(FlxG.mouse.justPressed && overTab && onTabPressed != null) onTabPressed();

		// sliding in and out
		var target:Float = isOpen ? 1 : 0;
		slide += (target - slide) * Math.min(1, elapsed * 16);
		if(Math.abs(target - slide) < 0.004) slide = target;
		place();

		super.update(elapsed);
	}

	/** What the tab does when it's pressed with the panel closed (the editor opens it with its characters). */
	public var onTabPressed:Void->Void = null;

	function updateOpen(elapsed:Float, overTab:Bool):Void
	{
		var overClose:Bool = FlxG.mouse.overlaps(closeText, hud);
		closeText.color = overClose ? Style.ACCENT_SOFT : Style.MUTED;

		if(FlxG.mouse.justPressed)
		{
			if(overClose || overTab)
			{
				close();
				return;
			}
			if(!mouseOver())
			{
				close(); //(a click outside of it)
				return;
			}
			if(inList())
			{
				pressing = true;
				dragging = false;
				stopOnly = Math.abs(velocity) > 120 || wheelTarget > -1; //(a press that stops the list sliding only stops it)
				velocity = 0;
				wheelTarget = -1;
				pressY = lastY = FlxG.mouse.gameY;
				pressScroll = scroll;
				pressRow = rowAtMouse();
			}
		}

		if(pressing)
		{
			var y:Float = FlxG.mouse.gameY;
			if(!dragging && Math.abs(y - pressY) > DRAG_START) dragging = true;
			if(dragging)
			{
				scroll = pressScroll - (y - pressY);
				if(elapsed > 0) velocity = velocity * 0.6 + ((lastY - y) / elapsed) * 0.4;
				// (pulled past its ends, it gives way a little)
				var most:Float = maxScroll();
				if(scroll < 0) scroll *= 0.35;
				else if(scroll > most) scroll = most + (scroll - most) * 0.35;
			}
			lastY = y;

			if(FlxG.mouse.justReleased || !FlxG.mouse.pressed)
			{
				pressing = false;
				if(!dragging && !stopOnly && pressRow > -1 && rowAtMouse() == pressRow)
				{
					pick(shown[pressRow]);
					return;
				}
				if(!dragging) velocity = 0;
				dragging = false;
			}
		}
		else
		{
			if(FlxG.mouse.wheel != 0 && mouseOver())
			{
				var from:Float = (wheelTarget > -1) ? wheelTarget : scroll;
				wheelTarget = FlxMath.bound(from - FlxG.mouse.wheel * ROW * 3, 0, maxScroll());
				velocity = 0;
			}
			if(wheelTarget > -1)
			{
				scroll += (wheelTarget - scroll) * Math.min(1, elapsed * 14);
				if(Math.abs(wheelTarget - scroll) < 0.5)
				{
					scroll = wheelTarget;
					wheelTarget = -1;
				}
			}
			else if(velocity != 0)
			{
				scroll += velocity * elapsed;
				velocity *= Math.exp(-elapsed * 4);
				if(Math.abs(velocity) < 10) velocity = 0;
			}
			// back inside of its ends after a pull
			var most:Float = maxScroll();
			if(scroll < 0 || scroll > most)
			{
				var end:Float = (scroll < 0) ? 0 : most;
				velocity = 0;
				scroll += (end - scroll) * Math.min(1, elapsed * 14);
				if(Math.abs(end - scroll) < 0.5) scroll = end;
			}
		}

		// typing: UP and DOWN go through what was found, ENTER picks it (see search.onPressEnter)
		if(PsychUIInputText.focusOn == search && shown.length > 0)
		{
			var move:Int = (FlxG.keys.justPressed.DOWN ? 1 : 0) - (FlxG.keys.justPressed.UP ? 1 : 0);
			if(move != 0)
			{
				highlighted = FlxMath.wrap(highlighted + move, 0, shown.length - 1);
				var top:Float = highlighted * ROW;
				if(top < scroll) scroll = top;
				else if(top + ROW > scroll + listHeight()) scroll = top + ROW - listHeight();
				velocity = 0;
				wheelTarget = -1;
			}
		}
	}

	// Where everything is, for how far the panel slid in and how far the list went
	function place():Void
	{
		var x:Float = panelX();
		var visible:Bool = slide > 0;
		for (sprite in [bg, edge, title, closeText, countText])
			sprite.visible = visible;
		search.visible = search.active = visible;
		listCamera.visible = visible;

		bg.x = x;
		edge.x = x + WIDTH - 2;
		title.x = x + 12;
		closeText.x = x + WIDTH - 40;
		search.x = x + 12;
		hintText.x = x + 16;
		hintText.visible = visible && (search.text == null || search.text.length < 1);
		countText.x = x + 12;

		tab.x = x + WIDTH;
		tab.y = (FlxG.height - TAB_HEIGHT) / 2;
		tabLine.x = tab.x + TAB_WIDTH - 3;
		tabLine.y = tab.y;
		tabText.text = isOpen ? '<  CLOSE' : 'CHARACTERS  >';
		tabText.x = tab.x + (TAB_WIDTH - tabText.width) / 2;
		tabText.y = tab.y + (TAB_HEIGHT - tabText.height) / 2;

		if(!visible) return;
		listCamera.x = x;
		listCamera.scroll.y = Math.round(scroll);

		// the rows in sight, on the texts that are there for them
		var first:Int = Math.floor(Math.max(0, scroll) / ROW);
		for (i in 0...names.length)
		{
			var index:Int = first + i;
			var name:FlxText = names[i], note:FlxText = notes[i];
			if(index >= shown.length)
			{
				name.visible = note.visible = false;
				rowIndex[i] = -1;
				continue;
			}
			name.visible = true;
			if(rowIndex[i] != index)
			{
				rowIndex[i] = index;
				name.text = shown[index];
				var described:String = (describe != null) ? describe(shown[index]) : null;
				note.text = (described != null) ? described : '';
			}
			note.visible = note.text.length > 0;
			name.y = index * ROW + (ROW - name.height) / 2;
			note.y = index * ROW + (ROW - note.height) / 2;
			name.color = (shown[index] == current) ? Style.ACCENT_SOFT : Style.TEXT;
		}
		emptyText.visible = shown.length < 1;

		var currentIndex:Int = shown.indexOf(current);
		currentBg.visible = currentIndex > -1;
		currentBg.y = currentIndex * ROW;
		keyBg.visible = highlighted > -1 && highlighted != currentIndex;
		keyBg.y = highlighted * ROW;
		var hovered:Int = (isOpen && !dragging) ? rowAtMouse() : -1;
		hoverBg.visible = hovered > -1 && hovered != currentIndex;
		hoverBg.y = hovered * ROW;
	}

	override function destroy():Void
	{
		if(PsychUIInputText.focusOn == search) PsychUIInputText.focusOn = null;
		if(listCamera != null && FlxG.cameras.list.contains(listCamera)) FlxG.cameras.remove(listCamera);
		listCamera = null;
		super.destroy();
	}
}
