package states;

import flixel.addons.display.FlxBackdrop;
import flixel.util.FlxSort;
import flixel.util.FlxSpriteUtil;
import states.editors.content.ChartEditorStyle as Style;

#if ACHIEVEMENTS_ALLOWED
/**
 * The achievements: a grid of their icons on the left (the ones still locked with a lock), and the one selected on a panel on the
 * right: its icon big, its name, what to do for it, whether it's unlocked and how far it is (the ones that count something). At the
 * top, how many are unlocked of all of them. The secret ones only show up once unlocked. The engine's dark look, like the options
 * menu's (`ChartEditorStyle`).
 *
 * The arrows, the mouse wheel or pointing at one pick it; a finger drags the grid. R resets the one selected.
 */
class AchievementsMenuState extends MusicBeatState
{
	public var curSelected:Int = 0;
	public var options:Array<Dynamic> = [];

	static inline final COLUMNS:Int = 5;
	static inline final TILE:Int = 124;
	static inline final GAP:Int = 14;
	static inline final GRID_X:Float = 40;
	static inline final GRID_TOP:Float = 100;
	static inline final GRID_BOTTOM:Float = 668;
	static inline final PANEL_X:Float = 770;
	static inline final PANEL_Y:Float = 100;
	static inline final PANEL_W:Int = 470;
	static inline final PANEL_H:Int = 568;
	static inline final BAR_W:Int = 380;
	static inline final BIG_ICON:Int = 180;

	var tiles:Array<FlxSprite> = [];
	var icons:Array<FlxSprite> = [];
	var cursor:FlxSprite;

	var bigIcon:FlxSprite;
	var nameText:FlxText;
	var statusText:FlxText;
	var descText:FlxText;
	var progressBack:FlxSprite;
	var progressFill:FlxSprite;
	var progressText:FlxText;
	var modText:FlxText;

	var counterText:FlxText;
	var secretText:FlxText;
	var totalFill:FlxSprite;

	var scroll:Float = 0;
	var scrollTarget:Float = 0;
	var shownProgress:Float = 0;
	var intro:Float = 0;

	// the mouse: where it was, and a drag of the grid (a finger on phones)
	var lastMouseX:Float = -1;
	var lastMouseY:Float = -1;
	var dragging:Bool = false;
	var dragStartY:Float = -1;
	var dragStartScroll:Float = 0;

	override function create()
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

		#if DISCORD_ALLOWED
		DiscordClient.changePresence(Language.getPhrase('discord_achievements', 'Looking at the Achievements'), Language.getPhrase('discord_achievements_count', '{1} of {2} unlocked', [unlockedCount(), Lambda.count(Achievements.achievements)]), 'results');
		#end

		for (achievement => data in Achievements.achievements)
		{
			var unlocked:Bool = Achievements.isUnlocked(achievement);
			if(data.hidden != true || unlocked)
				options.push(makeAchievement(achievement, data, unlocked, data.mod));
		}
		options.sort(sortByID);

		makeBackground();
		makeGrid();
		makePanel();
		makeTopBar();

		var bottom:FlxSprite = new FlxSprite(0, GRID_BOTTOM + 14).makeGraphic(FlxG.width, Std.int(FlxG.height - GRID_BOTTOM - 14), Style.INK);
		add(bottom);
		var hint:FlxText = new FlxText(0, bottom.y + 12, FlxG.width, Language.getPhrase('achievements_hint',
			'ARROWS or MOUSE: select | R: reset | ESC: back'), 16);
		hint.setFormat(Paths.font('vcr.ttf'), 16, Style.MUTED, CENTER);
		add(hint);

		FlxG.mouse.visible = true;
		refreshPanel(false);
		placeGrid(1);
		super.create();
	}

	// ------------------------------------------------------------------------------------------
	// Building it
	// ------------------------------------------------------------------------------------------

	function makeBackground():Void
	{
		var ink:FlxSprite = new FlxSprite().makeGraphic(1, 1, Style.INK);
		ink.setGraphicSize(FlxG.width, FlxG.height);
		ink.updateHitbox();
		add(ink);

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.color = Style.BACKGROUND;
		bg.alpha = 0.55;
		bg.screenCenter();
		add(bg);

		// (darker at the top and the bottom)
		add(flixel.util.FlxGradient.createGradientFlxSprite(FlxG.width, FlxG.height, [0xDD0A0A0B, 0x660A0A0B, 0x660A0A0B, 0xDD0A0A0B]));

		var pattern:FlxBackdrop = new FlxBackdrop(Paths.image('mainmenu/othermenus/bficom'));
		pattern.antialiasing = ClientPrefs.data.antialiasing;
		pattern.velocity.set(20, 20);
		pattern.spacing.set(50, 50);
		pattern.color = 0xFF8A8680; //(the icons in gray, faint)
		pattern.alpha = 0.05;
		add(pattern);
	}

	function makeGrid():Void
	{
		for (i => option in options)
		{
			var tile:FlxSprite = new FlxSprite().makeGraphic(TILE, TILE, FlxColor.WHITE);
			tile.color = option.unlocked ? Style.PANEL_LIGHT : Style.PANEL;
			tiles.push(tile);
			add(tile);

			var icon:FlxSprite = new FlxSprite();
			setIcon(icon, option, TILE - 20);
			icons.push(icon);
			add(icon);
		}
		#if MODS_ALLOWED Mods.loadTopMod(); #end

		cursor = new FlxSprite().makeGraphic(TILE + 8, TILE + 8, FlxColor.TRANSPARENT, true);
		FlxSpriteUtil.drawRect(cursor, 1, 1, TILE + 6, TILE + 6, FlxColor.TRANSPARENT, {thickness: 3, color: Style.ACCENT});
		cursor.visible = options.length > 0;
		add(cursor);
	}

	function makePanel():Void
	{
		var border:FlxSprite = new FlxSprite(PANEL_X - 1, PANEL_Y - 1).makeGraphic(PANEL_W + 2, PANEL_H + 2, Style.EDGE);
		add(border);
		var panel:FlxSprite = new FlxSprite(PANEL_X, PANEL_Y).makeGraphic(PANEL_W, PANEL_H, Style.PANEL);
		panel.alpha = 0.94;
		add(panel);

		bigIcon = new FlxSprite();
		add(bigIcon);

		nameText = new FlxText(PANEL_X + 20, 0, PANEL_W - 40, '', 30);
		nameText.setFormat(Paths.font('vcr.ttf'), 30, Style.TEXT, CENTER);
		add(nameText);
		statusText = new FlxText(PANEL_X + 20, 0, PANEL_W - 40, '', 18);
		statusText.setFormat(Paths.font('vcr.ttf'), 18, Style.ACCENT, CENTER);
		add(statusText);
		descText = new FlxText(PANEL_X + 24, 0, PANEL_W - 48, '', 20);
		descText.setFormat(Paths.font('vcr.ttf'), 20, Style.MUTED, CENTER);
		add(descText);

		var barX:Float = PANEL_X + (PANEL_W - BAR_W) / 2;
		progressText = new FlxText(PANEL_X + 20, PANEL_Y + PANEL_H - 112, PANEL_W - 40, '', 20);
		progressText.setFormat(Paths.font('vcr.ttf'), 20, Style.TEXT, CENTER);
		add(progressText);
		progressBack = new FlxSprite(barX, PANEL_Y + PANEL_H - 82).makeGraphic(BAR_W, 12, Style.PANEL_LIGHT);
		add(progressBack);
		progressFill = new FlxSprite(barX, progressBack.y).makeGraphic(1, 12, Style.ACCENT);
		progressFill.origin.set(0, 0);
		add(progressFill);

		modText = new FlxText(PANEL_X + 20, PANEL_Y + PANEL_H - 40, PANEL_W - 40, '', 16);
		modText.setFormat(Paths.font('vcr.ttf'), 16, Style.FAINT, CENTER);
		add(modText);
	}

	// (over the grid, which scrolls under it)
	function makeTopBar():Void
	{
		var bar:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, Std.int(GRID_TOP - 14), Style.INK);
		add(bar);
		var line:FlxSprite = new FlxSprite(0, bar.height).makeGraphic(FlxG.width, 1, Style.EDGE);
		add(line);

		var title:FlxText = new FlxText(GRID_X, 24, 0, Language.getPhrase('achievements_title', 'ACHIEVEMENTS'), 36);
		title.setFormat(Paths.font('vcr.ttf'), 36, Style.ACCENT, LEFT);
		add(title);

		var total:Int = Lambda.count(Achievements.achievements);
		var unlocked:Int = unlockedCount();
		var percent:Int = (total > 0) ? Math.floor(unlocked / total * 100) : 0;
		counterText = new FlxText(FlxG.width - 440, 16, 400, Language.getPhrase('achievements_count', '{1} / {2} unlocked ({3}%)', [unlocked, total, percent]), 22);
		counterText.setFormat(Paths.font('vcr.ttf'), 22, Style.TEXT, RIGHT);
		add(counterText);

		var back:FlxSprite = new FlxSprite(FlxG.width - 340, 48).makeGraphic(300, 8, Style.PANEL_LIGHT);
		add(back);
		totalFill = new FlxSprite(back.x, back.y).makeGraphic(1, 8, Style.ACCENT);
		totalFill.origin.set(0, 0);
		totalFill.scale.x = 0;
		totalFill.ID = Std.int(300 * ((total > 0) ? unlocked / total : 0)); //(how wide it grows to)
		add(totalFill);

		var secrets:Int = 0;
		for (name => data in Achievements.achievements) if(data.hidden == true && !Achievements.isUnlocked(name)) secrets++;
		secretText = new FlxText(FlxG.width - 440, 60, 400, (secrets > 0) ? Language.getPhrase('achievements_secrets', '{1} secret ones left', [secrets]) : '', 16);
		secretText.setFormat(Paths.font('vcr.ttf'), 16, Style.FAINT, RIGHT);
		add(secretText);
	}

	function makeAchievement(achievement:String, data:Achievement, unlocked:Bool, mod:String = null)
	{
		return {
			name: achievement,
			displayName: Language.getPhrase('achievement_$achievement', data.name),
			description: Language.getPhrase('description_$achievement', data.description),
			curProgress: data.maxScore > 0 ? Achievements.getScore(achievement) : 0,
			maxProgress: data.maxScore > 0 ? data.maxScore : 0,
			decProgress: data.maxScore > 0 ? data.maxDecimals : 0,
			unlocked: unlocked,
			ID: data.ID,
			mod: mod
		};
	}

	public static function sortByID(Obj1:Dynamic, Obj2:Dynamic):Int
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1.ID, Obj2.ID);

	static function unlockedCount():Int
	{
		var count:Int = 0;
		for (name in Achievements.achievementsUnlocked) if(Achievements.exists(name)) count++;
		return count;
	}

	// Its picture (the lock while it's locked), fit in a square of `size`
	function setIcon(sprite:FlxSprite, option:Dynamic, size:Int):Void
	{
		var pixel:Bool = false;
		if(option.unlocked)
		{
			var icon = Achievements.icon(option.name);
			sprite.loadGraphic(icon.graphic);
			pixel = icon.pixel;
		}
		else sprite.loadGraphic(Paths.image('achievements/locked')); //(Psych's "lockedachievement" is blue: this one is gray, like the rest)
		sprite.setGraphicSize(size, size);
		sprite.updateHitbox();
		sprite.antialiasing = ClientPrefs.data.antialiasing && !pixel;
	}

	// ------------------------------------------------------------------------------------------
	// The one selected
	// ------------------------------------------------------------------------------------------

	public function refreshPanel(playSound:Bool = true):Void
	{
		if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'));
		var option:Dynamic = options[curSelected];
		var visible:Bool = option != null;
		for (sprite in [bigIcon, nameText, statusText, descText, progressBack, progressFill, progressText, modText]) sprite.visible = visible;
		if(!visible)
		{
			nameText.visible = true;
			nameText.text = Language.getPhrase('achievements_none', 'No achievements here yet.');
			nameText.y = PANEL_Y + PANEL_H / 2 - 20;
			return;
		}

		#if MODS_ALLOWED Mods.currentModDirectory = option.mod; #end
		setIcon(bigIcon, option, BIG_ICON);
		#if MODS_ALLOWED Mods.loadTopMod(); #end
		bigIcon.setPosition(PANEL_X + (PANEL_W - BIG_ICON) / 2, PANEL_Y + 30);
		bigIcon.alpha = option.unlocked ? 1 : 0.8;
		bigIcon.scale.set(bigIcon.scale.x * 1.08, bigIcon.scale.y * 1.08);
		iconScale = bigIcon.scale.x / 1.08;

		nameText.text = option.displayName;
		nameText.color = option.unlocked ? Style.TEXT : Style.MUTED;
		nameText.y = PANEL_Y + 30 + BIG_ICON + 24;
		statusText.text = option.unlocked ? Language.getPhrase('achievements_unlocked', 'UNLOCKED') : Language.getPhrase('achievements_locked', 'LOCKED');
		statusText.color = option.unlocked ? Style.ACCENT : Style.FAINT;
		statusText.y = nameText.y + nameText.height + 8;
		descText.text = option.description;
		descText.y = statusText.y + statusText.height + 16;

		var hasProgress:Bool = option.maxProgress > 0;
		progressBack.visible = progressFill.visible = progressText.visible = hasProgress;
		if(hasProgress)
		{
			var current:Float = option.unlocked ? option.maxProgress : option.curProgress;
			progressText.text = CoolUtil.floorDecimal(current, option.decProgress) + ' / ' + CoolUtil.floorDecimal(option.maxProgress, option.decProgress);
			shownProgress = 0;
		}

		var mod:String = option.mod;
		modText.text = (mod != null && mod.length > 0) ? Language.getPhrase('achievements_mod', 'From the mod: {1}', [mod]) : '';

		// (the row of the one selected is brought into view)
		var row:Int = Math.floor(curSelected / COLUMNS);
		var top:Float = row * (TILE + GAP);
		var height:Float = GRID_BOTTOM - GRID_TOP;
		if(top < scrollTarget) scrollTarget = top;
		else if(top + TILE > scrollTarget + height) scrollTarget = top + TILE - height;
		clampScroll();
	}
	var iconScale:Float = 1;

	function maxScroll():Float
	{
		var rows:Int = Math.ceil(options.length / COLUMNS);
		return Math.max(0, rows * (TILE + GAP) - GAP - (GRID_BOTTOM - GRID_TOP));
	}

	function clampScroll():Void
		scrollTarget = FlxMath.bound(scrollTarget, 0, maxScroll());

	function tileX(i:Int):Float
		return GRID_X + (i % COLUMNS) * (TILE + GAP);

	function tileY(i:Int):Float
		return GRID_TOP + Math.floor(i / COLUMNS) * (TILE + GAP) - scroll;

	function placeGrid(elapsed:Float):Void
	{
		scroll = FlxMath.lerp(scrollTarget, scroll, Math.exp(-elapsed * 14));
		for (i => tile in tiles)
		{
			// (they come in one after the other when the menu opens)
			var shown:Float = FlxMath.bound((intro - i * 0.025) * 5, 0, 1);
			var y:Float = tileY(i) + 16 * (1 - FlxEase.quadOut(shown));
			tile.setPosition(tileX(i), y);
			tile.alpha = shown;
			var icon:FlxSprite = icons[i];
			icon.setPosition(tile.x + (TILE - icon.width) / 2, y + (TILE - icon.height) / 2);
			icon.alpha = shown * (options[i].unlocked ? 1 : 0.8);
			tile.visible = icon.visible = (y + TILE > GRID_TOP - 20 && y < GRID_BOTTOM + 20);
		}
		if(cursor.visible)
		{
			var targetX:Float = tileX(curSelected) - 4;
			var targetY:Float = tileY(curSelected) - 4;
			cursor.x = FlxMath.lerp(targetX, cursor.x, Math.exp(-elapsed * 22));
			cursor.y = FlxMath.lerp(targetY, cursor.y, Math.exp(-elapsed * 22));
		}
	}

	// ------------------------------------------------------------------------------------------

	var goingBack:Bool = false;
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		intro += elapsed;
		placeGrid(elapsed);

		// the icon settles after it pops, the bars fill up
		var s:Float = FlxMath.lerp(iconScale, bigIcon.scale.x, Math.exp(-elapsed * 12));
		bigIcon.scale.set(s, s);
		var option:Dynamic = options[curSelected];
		if(option != null && option.maxProgress > 0)
		{
			var target:Float = option.unlocked ? 1 : FlxMath.bound(option.curProgress / option.maxProgress, 0, 1);
			shownProgress = FlxMath.lerp(target, shownProgress, Math.exp(-elapsed * 8));
			progressFill.scale.x = Math.max(0.001, BAR_W * shownProgress);
		}
		totalFill.scale.x = Math.max(0.001, FlxMath.lerp(totalFill.ID, totalFill.scale.x, Math.exp(-elapsed * 5)));

		if(goingBack || subState != null) return;

		if(options.length > 0)
		{
			var move:Int = 0;
			if(controls.UI_LEFT_P) move = -1;
			else if(controls.UI_RIGHT_P) move = 1;
			else if(controls.UI_UP_P) move = -COLUMNS;
			else if(controls.UI_DOWN_P) move = COLUMNS;
			else if(FlxG.mouse.wheel != 0) move = -FlxG.mouse.wheel * COLUMNS;
			if(move != 0) select(stepFrom(curSelected, move));

			updateMouse();

			if(controls.RESET && (options[curSelected].unlocked || options[curSelected].curProgress > 0))
				openSubState(new ResetAchievementSubstate());
		}

		if(controls.BACK)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			MusicBeatState.switchState(new MainMenuState());
			goingBack = true;
		}
	}

	// LEFT/RIGHT go one by one through all of them; UP/DOWN a row, around to the other end on the same column
	function stepFrom(index:Int, move:Int):Int
	{
		var count:Int = options.length;
		if(Math.abs(move) == 1) return FlxMath.wrap(index + move, 0, count - 1);
		var next:Int = index + move;
		var column:Int = index % COLUMNS;
		if(next < 0)
		{
			var lastRow:Int = Math.floor((count - 1) / COLUMNS);
			next = lastRow * COLUMNS + column;
			if(next >= count) next -= COLUMNS;
		}
		else if(next >= count) next = (Math.floor(index / COLUMNS) == Math.floor((count - 1) / COLUMNS)) ? column : count - 1;
		return FlxMath.wrap(next, 0, count - 1);
	}

	function select(index:Int):Void
	{
		if(index == curSelected || index < 0 || index >= options.length) return;
		curSelected = index;
		refreshPanel();
	}

	// Pointing at an icon picks it; pressing on the grid and moving drags it (a finger on phones), a tap picks
	function updateMouse():Void
	{
		// (a mod's layout can have the grid somewhere else)
		var mx:Float = FlxG.mouse.screenX - backend.MenuLayout.movedX(this, 'grid');
		var my:Float = FlxG.mouse.screenY - backend.MenuLayout.movedY(this, 'grid');
		var moved:Bool = (mx != lastMouseX || my != lastMouseY);
		lastMouseX = mx;
		lastMouseY = my;
		var onGrid:Bool = mx >= GRID_X && mx < GRID_X + COLUMNS * (TILE + GAP) && my >= GRID_TOP - 14 && my < GRID_BOTTOM + 14;

		if(FlxG.mouse.justPressed && onGrid)
		{
			dragStartY = my;
			dragStartScroll = scrollTarget;
			dragging = false;
		}
		if(FlxG.mouse.pressed && !FlxG.mouse.justPressed && dragStartY >= 0)
		{
			if(!dragging && Math.abs(my - dragStartY) > 10) dragging = true;
			if(dragging)
			{
				scrollTarget = dragStartScroll - (my - dragStartY);
				clampScroll();
				scroll = scrollTarget;
			}
		}
		if(FlxG.mouse.justReleased)
		{
			if(!dragging && dragStartY >= 0) pickAt(mx, my);
			dragging = false;
			dragStartY = -1;
		}
		else if(moved && !FlxG.mouse.pressed && onGrid) pickAt(mx, my);
	}

	function pickAt(x:Float, y:Float):Void
	{
		for (i in 0...tiles.length)
		{
			if(!tiles[i].visible) continue;
			var tx:Float = tileX(i);
			var ty:Float = tileY(i);
			if(x >= tx && x < tx + TILE && y >= ty && y < ty + TILE && y >= GRID_TOP - 14 && y < GRID_BOTTOM + 14)
			{
				select(i);
				return;
			}
		}
	}

	/**
	 * After one was reset: its tile, its icon and the counters at the top.
	 */
	public function onReset(index:Int):Void
	{
		var option:Dynamic = options[index];
		tiles[index].color = Style.PANEL;
		setIcon(icons[index], option, TILE - 20);
		var total:Int = Lambda.count(Achievements.achievements);
		var unlocked:Int = unlockedCount();
		counterText.text = Language.getPhrase('achievements_count', '{1} / {2} unlocked ({3}%)', [unlocked, total, (total > 0) ? Math.floor(unlocked / total * 100) : 0]);
		totalFill.ID = Std.int(300 * ((total > 0) ? unlocked / total : 0));
		refreshPanel(false);
	}
}

/**
 * "Reset this achievement?", with Yes and No (the arrows, or the mouse), over the achievements.
 */
class ResetAchievementSubstate extends MusicBeatSubstate
{
	static inline final BOX_W:Int = 560;
	static inline final BOX_H:Int = 250;
	static inline final BUTTON_W:Int = 180;
	static inline final BUTTON_H:Int = 56;

	var onYes:Bool = false;
	var yesButton:FlxSprite;
	var noButton:FlxSprite;
	var yesText:FlxText;
	var noText:FlxText;

	public function new()
	{
		super();

		var dim:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		dim.setGraphicSize(FlxG.width, FlxG.height);
		dim.updateHitbox();
		dim.alpha = 0;
		add(dim);
		FlxTween.tween(dim, {alpha: 0.6}, 0.25, {ease: FlxEase.quadOut});

		var x:Float = (FlxG.width - BOX_W) / 2;
		var y:Float = (FlxG.height - BOX_H) / 2;
		add(new FlxSprite(x - 1, y - 1).makeGraphic(BOX_W + 2, BOX_H + 2, Style.EDGE));
		add(new FlxSprite(x, y).makeGraphic(BOX_W, BOX_H, Style.PANEL));
		add(new FlxSprite(x, y).makeGraphic(BOX_W, 3, Style.ACCENT));

		var title:FlxText = new FlxText(x, y + 30, BOX_W, Language.getPhrase('reset_achievement', 'Reset Achievement:'), 28);
		title.setFormat(Paths.font('vcr.ttf'), 28, Style.TEXT, CENTER);
		add(title);

		var state:AchievementsMenuState = cast FlxG.state;
		var name:FlxText = new FlxText(x + 20, title.y + 46, BOX_W - 40, state.options[state.curSelected].displayName, 24);
		name.setFormat(Paths.font('vcr.ttf'), 24, Style.ACCENT_SOFT, CENTER);
		add(name);

		var buttonsY:Float = y + BOX_H - BUTTON_H - 28;
		yesButton = new FlxSprite(x + BOX_W / 2 - BUTTON_W - 16, buttonsY).makeGraphic(BUTTON_W, BUTTON_H, FlxColor.WHITE);
		add(yesButton);
		noButton = new FlxSprite(x + BOX_W / 2 + 16, buttonsY).makeGraphic(BUTTON_W, BUTTON_H, FlxColor.WHITE);
		add(noButton);
		yesText = new FlxText(yesButton.x, buttonsY + 17, BUTTON_W, Language.getPhrase('Yes'), 22);
		yesText.setFormat(Paths.font('vcr.ttf'), 22, Style.TEXT, CENTER);
		add(yesText);
		noText = new FlxText(noButton.x, buttonsY + 17, BUTTON_W, Language.getPhrase('No'), 22);
		noText.setFormat(Paths.font('vcr.ttf'), 22, Style.TEXT, CENTER);
		add(noText);
		updateOptions(false);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(controls.BACK)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
			return;
		}

		if(controls.UI_LEFT_P || controls.UI_RIGHT_P)
		{
			onYes = !onYes;
			updateOptions();
		}
		var overYes:Bool = FlxG.mouse.overlaps(yesButton);
		var overNo:Bool = FlxG.mouse.overlaps(noButton);
		if((overYes && !onYes) || (overNo && onYes))
		{
			onYes = overYes;
			updateOptions();
		}

		if(controls.ACCEPT || (FlxG.mouse.justPressed && (overYes || overNo)))
		{
			if(onYes) resetIt();
			close();
		}
	}

	function resetIt():Void
	{
		var state:AchievementsMenuState = cast FlxG.state;
		var option:Dynamic = state.options[state.curSelected];
		Achievements.variables.remove(option.name);
		Achievements.achievementsUnlocked.remove(option.name);
		option.unlocked = false;
		option.curProgress = 0;
		Achievements.save();
		FlxG.save.flush();
		state.onReset(state.curSelected);
		FlxG.sound.play(Paths.sound('cancelMenu'));
	}

	function updateOptions(playSound:Bool = true):Void
	{
		yesButton.color = onYes ? 0xFFE06C6C : Style.PANEL_LIGHT;
		noButton.color = onYes ? Style.PANEL_LIGHT : Style.SELECTED;
		yesText.color = onYes ? Style.INK : Style.MUTED;
		noText.color = onYes ? Style.MUTED : Style.TEXT;
		if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'));
	}
}
#end
