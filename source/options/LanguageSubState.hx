package options;

import openfl.utils.Assets;
import states.editors.content.ChartEditorStyle as Style;

/**
 * The language of the game's texts, picked from the ones the game and the mods have ("data/<language>.lang"). It has the engine's
 * dark look, the options menu's (see `DarkMenu`): a panel with a line for each language, the one in use in pink.
 */
class LanguageSubState extends MusicBeatSubstate
{
	#if TRANSLATIONS_ALLOWED
	var rows:Array<FlxText> = [];
	var languages:Array<String> = [];
	var displayLanguages:Map<String, String> = [];
	var curSelected:Int = 0;
	var highlight:FlxSprite;
	var highlightMark:FlxSprite;
	var scroll:Float = 0;
	var scrollTarget:Float = 0;

	static inline final PANEL_X:Float = 290;
	static inline final PANEL_Y:Float = 50;
	static inline final PANEL_W:Int = 700;
	static inline final PANEL_H:Int = 620;
	static inline final ROW_H:Float = 56;
	static inline final LIST_TOP:Float = PANEL_Y + DarkMenu.TITLE_H + 24;
	static inline final LIST_BOTTOM:Float = PANEL_Y + PANEL_H - 62 - 16;

	public function new()
	{
		super();

		DarkMenu.addBackground(this);
		DarkMenu.addPanel(this, PANEL_X, PANEL_Y, PANEL_W, PANEL_H, Language.getPhrase('options_Language', 'Language'));
		highlight = new FlxSprite(PANEL_X + 14, LIST_TOP).makeGraphic(PANEL_W - 28, Std.int(ROW_H - 4), Style.PANEL_LIGHT);
		add(highlight);
		highlightMark = new FlxSprite(PANEL_X + 14, LIST_TOP).makeGraphic(4, Std.int(ROW_H - 4), Style.ACCENT);
		add(highlightMark);
		DarkMenu.addHintBar(this, PANEL_X, PANEL_Y + PANEL_H, PANEL_W, 62,
			Language.getPhrase('language_hint', 'UP/DOWN: language | ENTER: use it | ESC: back'));

		languages.push(ClientPrefs.defaultData.language); //English (US)
		displayLanguages.set(ClientPrefs.defaultData.language, Language.defaultLangName);
		var directories:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), 'data/');
		for (directory in directories)
		{
			for (file in FileSystem.readDirectory(directory))
			{
				if(file.toLowerCase().endsWith('.lang'))
				{
					var langFile:String = file.substring(0, file.length - '.lang'.length).trim();
					if(!languages.contains(langFile))
						languages.push(langFile);

					if(!displayLanguages.exists(langFile))
					{
						var path:String = '$directory/$file';
						#if MODS_ALLOWED 
						var txt:String = File.getContent(path);
						#else
						var txt:String = Assets.getText(path);
						#end

						var id:Int = txt.indexOf('\n');
						if(id > 0) //language display name shouldnt be an empty string or null
						{
							var name:String = txt.substr(0, id).trim();
							if(!name.contains(':')) displayLanguages.set(langFile, name);
						}
						else if(txt.trim().length > 0 && !txt.contains(':')) displayLanguages.set(langFile, txt.trim());
					}
				}
			}
		}

		languages.sort(function(a:String, b:String)
		{
			a = (displayLanguages.exists(a) ? displayLanguages.get(a) : a).toLowerCase();
			b = (displayLanguages.exists(b) ? displayLanguages.get(b) : b).toLowerCase();
			if (a < b) return -1;
			else if (a > b) return 1;
			return 0;
		});

		//trace(ClientPrefs.data.language);
		curSelected = languages.indexOf(ClientPrefs.data.language);
		if(curSelected < 0)
		{
			//trace('Language not found: ' + ClientPrefs.data.language);
			ClientPrefs.data.language = ClientPrefs.defaultData.language;
			curSelected = Std.int(Math.max(0, languages.indexOf(ClientPrefs.data.language)));
		}

		for (lang in languages)
		{
			var name:String = displayLanguages.get(lang);
			if(name == null) name = lang;
			var text:FlxText = DarkMenu.makeText(PANEL_X + 34, LIST_TOP, PANEL_W - 68, name, 32, Style.MUTED);
			rows.push(text);
			add(text);
		}
		changeSelected(0, false);
		scroll = scrollTarget;
		placeRows(1);
	}

	// The lines where they are with the scroll (the ones out of the panel hidden), the selected one lit and the one in use in pink
	function placeRows(elapsed:Float):Void
	{
		scroll = FlxMath.lerp(scrollTarget, scroll, Math.exp(-elapsed * 14));
		for (i => text in rows)
		{
			var y:Float = LIST_TOP + i * ROW_H - scroll;
			text.y = y + 10;
			text.visible = (y >= LIST_TOP - 2 && y + ROW_H <= LIST_BOTTOM + 2);
			var inUse:Bool = languages[i] == ClientPrefs.data.language;
			text.color = inUse ? Style.ACCENT_SOFT : ((i == curSelected) ? Style.TEXT : Style.MUTED);
		}
		var selectedY:Float = LIST_TOP + curSelected * ROW_H - scroll;
		highlight.y = FlxMath.lerp(selectedY, highlight.y, Math.exp(-elapsed * 20));
		highlightMark.y = highlight.y;
		highlight.visible = highlightMark.visible = selectedY >= LIST_TOP - 2 && selectedY + ROW_H <= LIST_BOTTOM + 2;
	}

	var changedLanguage:Bool = false;
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		placeRows(elapsed);

		var mult:Int = (FlxG.keys.pressed.SHIFT) ? 4 : 1;
		if(controls.UI_UP_P)
			changeSelected(-1 * mult);
		if(controls.UI_DOWN_P)
			changeSelected(1 * mult);
		if(FlxG.mouse.wheel != 0)
			changeSelected(-FlxG.mouse.wheel * mult);

		// (a click on a line picks it, and a click on the one picked uses it)
		var clicked:Bool = false;
		var menuClick = backend.TouchControls.menuClick(this);
		var touchTap = backend.TouchControls.TouchMenus.tapTarget == this;
		var clickX = touchTap ? backend.TouchControls.TouchMenus.tapX : FlxG.mouse.screenX;
		var clickY = touchTap ? backend.TouchControls.TouchMenus.tapY : FlxG.mouse.screenY;
		if(menuClick && clickX >= PANEL_X && clickX < PANEL_X + PANEL_W)
			for (i => text in rows)
			{
				var top:Float = text.y - 10;
				if(!text.visible || clickY < top || clickY >= top + ROW_H) continue;
				if(i == curSelected) clicked = true;
				else changeSelected(i - curSelected);
				break;
			}

		if(controls.BACK)
		{
			if(changedLanguage)
			{
				FlxTransitionableState.skipNextTransIn = true;
				FlxTransitionableState.skipNextTransOut = true;
				MusicBeatState.resetState();
			}
			else close();
			FlxG.sound.play(Paths.sound('cancelMenu'));
		}

		if(controls.ACCEPT || clicked)
		{
			FlxG.sound.play(Paths.sound('confirmMenu'), 0.6);
			ClientPrefs.data.language = languages[curSelected];
			//trace(ClientPrefs.data.language);
			ClientPrefs.saveSettings();
			Language.reloadPhrases();
			changedLanguage = true;
		}
	}

	function changeSelected(change:Int = 0, playSound:Bool = true)
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, languages.length-1);
		var visibleRows:Int = Std.int((LIST_BOTTOM - LIST_TOP) / ROW_H);
		var top:Float = scrollTarget / ROW_H;
		if(curSelected < top) scrollTarget = curSelected * ROW_H;
		else if(curSelected >= top + visibleRows) scrollTarget = (curSelected - visibleRows + 1) * ROW_H;
		if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
	}
	#end
}