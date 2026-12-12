package options;

import backend.ExtraKeys;
import backend.InputFormatter;
import flixel.input.keyboard.FlxKey;
import objects.StrumNote;
import states.editors.content.ChartEditorStyle as Style;

/**
 * The keys of the songs with more or fewer than 4 arrows (see backend.ExtraKeys): UP/DOWN pick how many arrows, LEFT/RIGHT the arrow,
 * ENTER waits for its new key (ESC while waiting leaves it as it was), R puts that number's keys back to the default ones.
 * 4 arrows are the usual note keys, set in Controls. It has the engine's dark look, the options menu's (see `DarkMenu`).
 */
class ExtraKeysSubState extends MusicBeatSubstate
{
	static final COUNTS:Array<Int> = [1, 2, 3, 5, 6, 7, 8, 9];
	static var lastCount:Int = 4; //(index of COUNTS: 6 keys first)

	var countIndex:Int = 4;
	var column:Int = 0;
	var waiting:Bool = false;
	var waitTime:Float = 0;

	var countText:FlxText;
	var hintText:FlxText;
	var strums:FlxTypedGroup<StrumNote>;
	var keyTexts:FlxTypedGroup<FlxText>;
	var cursor:FlxSprite;
	var cursorMark:FlxSprite;

	static inline final PANEL_X:Float = 140;
	static inline final PANEL_Y:Float = 50;
	static inline final PANEL_W:Int = 1000;
	static inline final PANEL_H:Int = 600;
	static inline final STRUMS_Y:Float = 270;

	public function new()
	{
		super();
		countIndex = lastCount;

		DarkMenu.addBackground(this);
		DarkMenu.addPanel(this, PANEL_X, PANEL_Y, PANEL_W, PANEL_H, Language.getPhrase('extra_keys_title', 'Extra Keys'));

		countText = DarkMenu.makeText(PANEL_X, PANEL_Y + DarkMenu.TITLE_H + 40, PANEL_W, '', 32, Style.TEXT, CENTER);
		add(countText);

		cursor = new FlxSprite().makeGraphic(1, 1, Style.PANEL_LIGHT);
		add(cursor);
		cursorMark = new FlxSprite().makeGraphic(1, 1, Style.ACCENT);
		add(cursorMark);
		strums = new FlxTypedGroup<StrumNote>();
		add(strums);
		keyTexts = new FlxTypedGroup<FlxText>();
		add(keyTexts);

		hintText = DarkMenu.addHintBar(this, PANEL_X, PANEL_Y + PANEL_H, PANEL_W, 62, '');

		showCount();
	}

	function count():Int
		return COUNTS[countIndex];

	// The arrows of that number, as they look in a song, with their keys under them
	function showCount():Void
	{
		var keys:Int = count();
		ExtraKeys.setKeyCount(keys);
		for (strum in strums) strum.destroy();
		strums.clear();
		for (text in keyTexts) text.destroy();
		keyTexts.clear();

		var width:Float = objects.Note.swagWidth;
		var left:Float = (FlxG.width - keys * width) / 2;
		for (i in 0...keys)
		{
			var strum:StrumNote = new StrumNote(left + i * width, STRUMS_Y, i, 0);
			strum.playAnim('static');
			strum.x = left + i * width + (width - strum.width) / 2;
			strums.add(strum);

			keyTexts.add(DarkMenu.makeText(left + i * width, STRUMS_Y + 140, width, '', 24, Style.MUTED, CENTER));
		}
		column = Std.int(Math.min(column, keys - 1));
		countText.text = '< ' + Language.getPhrase('extra_keys_count', '{1} arrows', [keys]) + ' >';
		refreshKeys();
	}

	function refreshKeys():Void
	{
		var actions:Array<String> = ExtraKeys.actions(count());
		for (i => text in keyTexts.members)
		{
			var binds:Array<FlxKey> = ClientPrefs.keyBinds.get(actions[i]);
			var name:String = (binds != null && binds.length > 0) ? InputFormatter.getKeyName(binds[0]) : '---';
			text.text = (waiting && i == column) ? '...' : name;
			text.color = (i == column) ? ((waiting) ? Style.ACCENT_SOFT : Style.TEXT) : Style.MUTED;
		}
		var width:Float = objects.Note.swagWidth;
		var left:Float = (FlxG.width - count() * width) / 2;
		cursor.setGraphicSize(Std.int(width - 6), 200);
		cursor.updateHitbox();
		cursor.setPosition(left + column * width + 3, STRUMS_Y - 20);
		cursorMark.setGraphicSize(Std.int(width - 6), 3);
		cursorMark.updateHitbox();
		cursorMark.setPosition(cursor.x, cursor.y + cursor.height - 3);

		hintText.text = waiting
			? Language.getPhrase('extra_keys_waiting', 'Press the new key (ESC: leave it as it was)')
			: Language.getPhrase('extra_keys_hint', 'UP/DOWN: how many arrows | LEFT/RIGHT: arrow | ENTER: change its key | R: default keys | ESC: back');
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if(waiting)
		{
			if(backend.TouchControls.justPressed('back'))
			{
				waiting = false;
				refreshKeys();
				return;
			}
			waitTime += elapsed;
			if(waitTime < 0.15) return; //(the ENTER that started it)
			var pressed:FlxKey = FlxG.keys.firstJustPressed();
			if(pressed == NONE) return;
			waiting = false;
			if(pressed != ESCAPE && pressed != BACKSPACE)
			{
				var action:String = ExtraKeys.actions(count())[column];
				ClientPrefs.keyBinds.set(action, [pressed]);
				ClientPrefs.saveSettings();
				FlxG.sound.play(Paths.sound('confirmMenu'));
			}
			else FlxG.sound.play(Paths.sound('cancelMenu'));
			refreshKeys();
			return;
		}

		if(controls.UI_UP_P || controls.UI_DOWN_P)
		{
			countIndex = FlxMath.wrap(countIndex + (controls.UI_UP_P ? -1 : 1), 0, COUNTS.length - 1);
			lastCount = countIndex;
			FlxG.sound.play(Paths.sound('scrollMenu'));
			showCount();
		}
		if(controls.UI_LEFT_P || controls.UI_RIGHT_P)
		{
			column = FlxMath.wrap(column + (controls.UI_LEFT_P ? -1 : 1), 0, count() - 1);
			FlxG.sound.play(Paths.sound('scrollMenu'));
			refreshKeys();
		}
		if(controls.ACCEPT)
		{
			waiting = true;
			waitTime = 0;
			FlxG.sound.play(Paths.sound('scrollMenu'));
			refreshKeys();
		}
		if(controls.RESET)
		{
			for (i => action in ExtraKeys.actions(count()))
				ClientPrefs.keyBinds.set(action, [ExtraKeys.DEFAULT_KEYS[count()][i]]);
			ClientPrefs.saveSettings();
			FlxG.sound.play(Paths.sound('cancelMenu'));
			refreshKeys();
		}
		if(controls.BACK)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
		}
	}

	override function destroy()
	{
		ExtraKeys.setKeyCount(4); //(the menus' notes have 4 arrows)
		super.destroy();
	}
}
