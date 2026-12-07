package substates;

import backend.OnlineSkin;
import objects.HealthIcon;
import openfl.events.KeyboardEvent;

/**
 * Online: picks the character the player plays with (see backend.OnlineSkin), from every character of the game and of the mods
 * that are on, by their icons. Typing looks for them by name (or their mod's). The first one is "Default": the song's own.
 */
class SkinPickerSubState extends MusicBeatSubstate
{
	static inline var COLUMNS:Int = 8;
	static inline var ROWS:Int = 3;
	static inline var CELL:Int = 132;
	static inline var GRID_X:Float = (1280 - COLUMNS * 132) / 2;
	static inline var GRID_Y:Float = 196;

	// (made once a run: hundreds of files are read for it, and the mods only change on the mods menu)
	static var everything:Array<{choice:SkinChoice, icon:String}> = null;
	static var everythingMods:String = null;

	var current:SkinChoice;
	var onPick:SkinChoice->Void;

	var shown:Array<{choice:SkinChoice, icon:String}> = [];
	var selected:Int = 0;
	var topRow:Int = 0;
	var search:String = '';

	var cells:Array<FlxSprite> = [];
	var icons:Array<HealthIcon> = [];
	var cursor:FlxSprite;
	var titleText:FlxText;
	var searchText:FlxText;
	var nameText:FlxText;
	var hintText:FlxText;
	var countText:FlxText;

	public function new(current:SkinChoice, onPick:SkinChoice->Void)
	{
		super();
		this.current = current;
		this.onPick = onPick;
	}

	public static function t(key:String, english:String, ?values:Array<Dynamic>):String
		return Language.getPhrase('online_' + key, english, values);

	override function create()
	{
		super.create();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];

		var back:FlxSprite = new FlxSprite().makeGraphic(1, 1, 0xDD0A0614);
		back.setGraphicSize(FlxG.width, FlxG.height);
		back.updateHitbox();
		back.scrollFactor.set();
		add(back);

		titleText = text(0, 26, FlxG.width, 40, FlxColor.WHITE, CENTER);
		titleText.text = t('skin_title', 'CHOOSE YOUR SKIN');
		searchText = text(0, 84, FlxG.width, 26, 0xFFFFE08A, CENTER);
		countText = text(0, 122, FlxG.width, 18, 0xFFAAAAAA, CENTER);

		for (i in 0...COLUMNS * ROWS)
		{
			var cell:FlxSprite = new FlxSprite(GRID_X + (i % COLUMNS) * CELL + 6, GRID_Y + Std.int(i / COLUMNS) * CELL + 6).makeGraphic(CELL - 12, CELL - 12, 0x55FFFFFF);
			cell.scrollFactor.set();
			cells.push(cell);
			add(cell);
		}
		cursor = new FlxSprite().makeGraphic(CELL, CELL, FlxColor.TRANSPARENT, true);
		flixel.util.FlxSpriteUtil.drawRect(cursor, 2, 2, CELL - 4, CELL - 4, FlxColor.TRANSPARENT, {thickness: 5, color: 0xFFFFD84A});
		cursor.scrollFactor.set();
		add(cursor);

		nameText = text(0, GRID_Y + ROWS * CELL + 18, FlxG.width, 30, FlxColor.WHITE, CENTER);
		hintText = text(0, FlxG.height - 46, FlxG.width, 18, 0xFFBBBBBB, CENTER);
		hintText.text = t('skin_hint', 'ARROWS: move   ENTER: pick   TYPE: search   ESC: back');

		var mods:String = #if MODS_ALLOWED Mods.parseList().enabled.join('|') #else '' #end;
		if(everything == null || everythingMods != mods)
		{
			everything = OnlineSkin.catalog();
			everythingMods = mods;
		}
		filter();
		// (on the one picked now)
		for (i in 0...shown.length)
			if(OnlineSkin.same(shown[i].choice, current)) selected = i;
		moveTo(selected);

		#if mobile
		lime.app.Application.current.window.onTextInput.add(onScreenKeyboard);
		#else
		FlxG.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKey);
		#end
	}

	override function destroy()
	{
		#if mobile
		lime.app.Application.current.window.onTextInput.remove(onScreenKeyboard);
		lime.app.Application.current.window.textInputEnabled = false;
		#else
		FlxG.stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKey);
		#end
		super.destroy();
	}

	function text(x:Float, y:Float, width:Float, size:Int, color:FlxColor, align:FlxTextAlign):FlxText
	{
		var made:FlxText = new FlxText(x, y, width, '', size);
		made.setFormat(Paths.font('vcr.ttf'), size, color, align, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		made.borderSize = 2;
		made.scrollFactor.set();
		add(made);
		return made;
	}

	// ------------------------------------------------------------------------------------------
	// The search
	// ------------------------------------------------------------------------------------------

	function onKey(e:KeyboardEvent)
	{
		if((e.ctrlKey && !e.altKey) || e.commandKey) return;
		type(e.charCode);
	}

	function onScreenKeyboard(typed:String)
	{
		for (i in 0...typed.length) type(typed.charCodeAt(i));
	}

	function type(code:Int)
	{
		if(code < 32 || code > 126 || search.length >= 24) return;
		search += String.fromCharCode(code);
		filter();
		moveTo(0);
	}

	function filter()
	{
		var wanted:String = search.toLowerCase();
		shown = [{choice: null, icon: 'face'}];
		for (entry in everything)
			if(wanted.length < 1 || entry.choice.id.toLowerCase().indexOf(wanted) > -1 || entry.choice.folder.toLowerCase().indexOf(wanted) > -1)
				shown.push(entry);
		countText.text = t('skin_count', '{1} characters', [shown.length - 1]);
		showSearch();
	}

	function showSearch()
	{
		var cursorChar:String = (Math.floor(FlxG.game.ticks / 500) % 2 == 0) ? '_' : '';
		var wanted:String = t('skin_search', 'Search: {1}', [search + cursorChar]);
		if(searchText.text != wanted) searchText.text = wanted;
	}

	// ------------------------------------------------------------------------------------------
	// Moving
	// ------------------------------------------------------------------------------------------

	function moveTo(index:Int)
	{
		if(shown.length < 1) return;
		selected = Std.int(FlxMath.bound(index, 0, shown.length - 1));
		var row:Int = Std.int(selected / COLUMNS);
		var wantedTop:Int = topRow;
		if(row < wantedTop) wantedTop = row;
		if(row >= wantedTop + ROWS) wantedTop = row - ROWS + 1;
		if(wantedTop != topRow || icons.length == 0) showRows(wantedTop);
		else showRows(topRow, false);

		var cell:Int = selected - topRow * COLUMNS;
		cursor.setPosition(GRID_X + (cell % COLUMNS) * CELL, GRID_Y + Std.int(cell / COLUMNS) * CELL);
		var entry = shown[selected];
		nameText.text = (entry.choice == null) ? t('skin_default', "Default (the song's own character)") : OnlineSkin.label(entry.choice);
	}

	// The icons of the rows shown (made again only when other rows are shown)
	function showRows(top:Int, remake:Bool = true)
	{
		topRow = top;
		if(!remake && icons.length > 0) return;
		for (icon in icons) if(icon != null) { remove(icon, true); icon.destroy(); }
		icons = [];
		for (i in 0...COLUMNS * ROWS)
		{
			var index:Int = top * COLUMNS + i;
			var cell:FlxSprite = cells[i];
			cell.visible = index < shown.length;
			if(index >= shown.length) { icons.push(null); continue; }
			var entry = shown[index];
			var icon:HealthIcon = null;
			try
			{
				OnlineSkin.inFolder(entry.choice != null ? entry.choice.folder : '', function() icon = new HealthIcon(entry.icon, false));
			}
			catch(e:Dynamic)
			{
				icon = new HealthIcon('face', false);
			}
			var fit:Float = (CELL - 18) / Math.max(icon.frameWidth, icon.frameHeight);
			// (small pixel icons are made bigger, by whole steps so their pixels stay square)
			var size:Float = (fit >= 2) ? Math.floor(fit) : Math.min(1, fit);
			icon.scale.set(size, size);
			icon.updateHitbox();
			icon.centerOffsets(); //(HealthIcon's own offsets are for its place on the health bar)
			icon.setPosition(cell.x + (cell.width - icon.width) / 2, cell.y + (cell.height - icon.height) / 2);
			icon.active = false;
			if(entry.choice == null) icon.color = 0xFF777777;
			add(icon);
			icons.push(icon);
		}
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		showSearch(); //(its cursor blinks)

		var keys = FlxG.keys;
		var pads = FlxG.gamepads;
		if(keys.justPressed.LEFT || pads.anyJustPressed(DPAD_LEFT)) moveBy(-1);
		if(keys.justPressed.RIGHT || pads.anyJustPressed(DPAD_RIGHT)) moveBy(1);
		if(keys.justPressed.UP || pads.anyJustPressed(DPAD_UP)) moveBy(-COLUMNS);
		if(keys.justPressed.DOWN || pads.anyJustPressed(DPAD_DOWN)) moveBy(COLUMNS);
		if(FlxG.mouse.wheel != 0) moveBy(FlxG.mouse.wheel > 0 ? -COLUMNS : COLUMNS);

		if(keys.justPressed.BACKSPACE && search.length > 0)
		{
			search = search.substr(0, search.length - 1);
			filter();
			moveTo(0);
		}

		// (a click on an icon picks it)
		if(FlxG.mouse.justPressed)
		{
			for (i in 0...cells.length)
			{
				if(!cells[i].visible || !FlxG.mouse.overlaps(cells[i])) continue;
				var index:Int = topRow * COLUMNS + i;
				if(index == selected) pick();
				else
				{
					FlxG.sound.play(Paths.sound('CS_select'), 0.7);
					moveTo(index);
				}
				return;
			}
			#if mobile
			if(FlxG.mouse.overlaps(searchText)) lime.app.Application.current.window.textInputEnabled = true;
			#end
		}

		if(keys.justPressed.ENTER || pads.anyJustPressed(A)) pick();
		else if(keys.justPressed.ESCAPE || pads.anyJustPressed(B) #if android || FlxG.android.justReleased.BACK #end)
		{
			if(search.length > 0)
			{
				search = '';
				filter();
				moveTo(0);
				return;
			}
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
		}
	}

	function moveBy(change:Int)
	{
		var target:Int = selected + change;
		if(target < 0 || target >= shown.length) return;
		FlxG.sound.play(Paths.sound('CS_select'), 0.7);
		moveTo(target);
	}

	function pick()
	{
		var entry = shown[selected];
		if(entry == null) return;
		FlxG.sound.play(Paths.sound('CS_confirm'), 0.5);
		var choice:SkinChoice = entry.choice;
		close();
		if(onPick != null) onPick(choice);
	}
}
