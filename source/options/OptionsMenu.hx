package options;

import backend.StageData;
import flixel.FlxCamera;
import flixel.FlxBasic;
import flixel.addons.display.FlxBackdrop;
import flixel.group.FlxSpriteGroup;
import objects.StrumNote;
import objects.NoteSplash;
import states.editors.content.ChartEditorStyle as Style;

/**
 * The options menu itself: a panel with a tab for each kind of setting (Gameplay, Graphics, Visuals, V-Slice, Vortex Engine and
 * "More": themes, note colors, controls, delay and combo, language), the settings of the tab as "Name: < value >" lines, and what the
 * selected one does at the bottom. It has the engine's dark look, the chart editor's (`ChartEditorStyle`): near black panels,
 * warm off-white text and the pink accent on what's selected.
 *
 * It's a substate so it can be opened right on top of the main menu, the main menu staying where it is underneath. `OptionsState`
 * opens it too, when the options are opened from a song or come back from "Adjust Delay and Combo".
 *
 * The settings themselves are the ones of the menus each tab used to open (GraphicsSettingsSubState...): they're made to read their
 * list, and changing a value works the same way it did there.
 */
class OptionsMenu extends MusicBeatSubstate
{
	public static final OPTIONS:Array<String> = [
		'Note Colors',
		#if !mobile 'Controls', #end
		'Adjust Delay and Combo',
		'Graphics',
		'Visuals',
		'Gameplay',
		'V-Slice',
		'Vortex Engine'
		#if TRANSLATIONS_ALLOWED , 'Language' #end
	];

	// The tabs, in their order, and what the "More" one lists (each opens a menu of its own)
	static final TABS:Array<String> = ['Gameplay', 'Graphics', 'Visuals', 'V-Slice', 'Vortex Engine', 'Mods', 'More'];
	static final MORE:Array<String> = ['Themes', 'Note Colors', 'Controls', 'Adjust Delay and Combo', 'Mobile Options' #if TRANSLATIONS_ALLOWED , 'Language' #end];
	static final MOBILE_MORE = MORE.filter(name -> name != 'Controls');
	// (the settings V-Slice mods add are on V-Slice's own options menu, opened from here: Psych mods have theirs on the mods menu)
	static final MOD_LINKS:Array<String> = ['Open Mod Configs'];

	// The tabs that are a list of things to open ("More", and "Mods"): their lines, null for the tabs of settings
	static function linksOf(tab:String):Array<String>
	{
		return switch(tab)
		{
			case 'More': backend.TouchControls.mobileMenus() ? MOBILE_MORE : MORE;
			case 'Mods': MOD_LINKS;
			default: null;
		}
	}

	/**
	 * Called once it's closed, to the main menu (which it was opened over).
	 */
	public var onClosed:Void->Void = null;

	// Where it was the last time (it opens on the same tab and line)
	static var lastTab:Int = 0;
	static var lastRows:Map<Int, Int> = [];

	// The panel
	static inline final PANEL_X:Float = 90;
	static inline final PANEL_Y:Float = 40;
	static inline final PANEL_W:Float = 1130;
	static inline final PANEL_H:Float = 640;
	static inline final TAB_H:Float = 62;
	static inline final ROW_H:Float = 56;
	static inline final ROW_FONT:Int = 36;
	static inline final LIST_TOP:Float = PANEL_Y + TAB_H + 32;
	static inline final LIST_BOTTOM:Float = PANEL_Y + PANEL_H - 93;

	static inline final ACCENT_H:Int = 3; //(the pink line under the tab picked, and along the left of the line picked)

	var onPlayState:Bool;
	var inMainMenu:Bool;

	var bfBackdrop:FlxBackdrop;
	var content:FlxSpriteGroup; //(everything of the panel)

	var tabBacks:Array<FlxSprite> = [];
	var tabTexts:Array<FlxText> = [];
	var tabGlow:FlxSprite;
	var tabMark:FlxSprite;
	var rowHighlight:FlxSprite;
	var rowMark:FlxSprite;
	var scrollUp:FlxSprite;
	var scrollDown:FlxSprite;
	var rows:Array<FlxText> = [];
	var descText:FlxText;
	var hintText:FlxText;

	var curTab:Int = 0;
	var curRow:Int = 0;
	var scroll:Float = 0;
	var scrollTarget:Float = 0;

	// The settings of each tab, read from the menu that has them (made once, never shown)
	var menus:Map<String, BaseOptionsMenu> = [];
	var tabOptions:Array<Option> = [];

	var holdTime:Float = 0;
	var holdValue:Float = 0;

	// The receptors and splashes of the Visuals tab (its own, so a change of skin shows on them), shown by the note and splash settings
	var previewNotes:FlxTypedGroup<StrumNote> = null;
	var previewSplashes:FlxTypedGroup<NoteSplash> = null;
	var previewShown:Float = 0;
	var previewWanted:Bool = false;
	var splashesPending:Bool = false;

	//Receptor for up and down scroll
	var scrollPreview:ScrollPreview = null;
	var scrollPreviewSkin:String = null;

	// What the style of the Keystrokes looks like, shown while that setting is selected. "Custom" on a small screen of its own
	var keysPreview:objects.Keystrokes = null;
	var keysFrame:FlxSprite = null;
	var keysPreviewStyle:String = null;
	var keysPreviewShown:Float = 0;
	var keysPreviewTime:Float = 0;
	var keysPreviewPressed:Array<Bool> = [];

	var exiting:Bool = false;

	/**
	 * @param onPlayState 	Opened from a song: going back goes back to it.
	 * @param inMainMenu 	Opened over the main menu, which going back closes it to.
	 */
	public function new(onPlayState:Bool, inMainMenu:Bool)
	{
		super();
		this.onPlayState = onPlayState;
		this.inMainMenu = inMainMenu;
	}

	/**
	 * The one that's open, null when none is.
	 */
	public static var current:OptionsMenu = null;

	/**
	 * Shows a warning where the description is, in yellow, until another setting is selected.
	 */
	public function warn(text:String):Void
	{
		if(descText == null) return;
		descText.text = text;
		descText.color = FlxColor.YELLOW;
	}

	override function create()
	{
		current = this;
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Options Menu", null);
		#end

		FlxG.mouse.visible = true;

		// (over the main menu, which with the Widescreen option covers the whole window on its camera: this one is made for the game's
		// 1280x720, in the middle of it, where the taps are)
		if(inMainMenu) backend.GameScaleMode.narrowMenu(FlxG.camera);
		backend.GameScaleMode.centerMenu(FlxG.camera);

		bfBackdrop = DarkMenu.addBackground(this).icons;

		content = new FlxSpriteGroup();
		content.scrollFactor.set();
		add(content);
		makePanel();

		curTab = FlxMath.wrap(lastTab, 0, TABS.length - 1);
		showTab(curTab, false);
		ClientPrefs.saveSettings();

		super.create();

		lime.app.Application.current.onExit.add(saveOnExit);
		#if mobile FlxG.signals.focusLost.add(ClientPrefs.saveSettings); #end //(a phone closes a game that's behind without telling it)
	}

	// The game closed with this menu open: what was changed was lost, it's only saved on the way out of the menu
	function saveOnExit(_):Void
		ClientPrefs.saveSettings();

	// ------------------------------------------------------------------------------------------
	// The panel
	// ------------------------------------------------------------------------------------------

	function makePanel():Void
	{
		// a soft shadow, the panel with a thin border, the tabs on a darker bar
		var shadow:FlxSprite = new FlxSprite(PANEL_X + 8, PANEL_Y + 10).makeGraphic(Std.int(PANEL_W), Std.int(PANEL_H), 0x66000000);
		content.add(shadow);
		var border:FlxSprite = new FlxSprite(PANEL_X - 1, PANEL_Y - 1).makeGraphic(Std.int(PANEL_W + 2), Std.int(PANEL_H + 2), Style.EDGE);
		content.add(border);
		var panel:FlxSprite = new FlxSprite(PANEL_X, PANEL_Y).makeGraphic(Std.int(PANEL_W), Std.int(PANEL_H), Style.PANEL);
		panel.alpha = 0.94;
		content.add(panel);
		var tabBar:FlxSprite = new FlxSprite(PANEL_X, PANEL_Y).makeGraphic(Std.int(PANEL_W), Std.int(TAB_H), Style.INK);
		content.add(tabBar);

		var tabWidth:Float = PANEL_W / TABS.length;
		tabGlow = new FlxSprite(PANEL_X, PANEL_Y).makeGraphic(Std.int(tabWidth), Std.int(TAB_H), Style.PANEL_LIGHT);
		content.add(tabGlow);
		tabMark = new FlxSprite(PANEL_X, PANEL_Y + TAB_H - ACCENT_H).makeGraphic(Std.int(tabWidth), ACCENT_H, Style.ACCENT);
		content.add(tabMark);
		for (i => tab in TABS)
		{
			var back:FlxSprite = new FlxSprite(PANEL_X + i * tabWidth, PANEL_Y).makeGraphic(Std.int(tabWidth), Std.int(TAB_H), 0x00FFFFFF);
			tabBacks.push(back);
			content.add(back);

			var text:FlxText = new FlxText(back.x, PANEL_Y + 20, tabWidth, tabName(tab), 20);
			text.setFormat(Paths.font('vcr.ttf'), 20, Style.TEXT, CENTER);
			tabTexts.push(text);
			content.add(text);
		}
		var line:FlxSprite = new FlxSprite(PANEL_X, PANEL_Y + TAB_H).makeGraphic(Std.int(PANEL_W), 1, Style.EDGE);
		content.add(line);

		rowHighlight = new FlxSprite(PANEL_X + 14, LIST_TOP).makeGraphic(Std.int(PANEL_W - 28), Std.int(ROW_H - 4), Style.PANEL_LIGHT);
		content.add(rowHighlight);
		rowMark = new FlxSprite(PANEL_X + 14, LIST_TOP).makeGraphic(ACCENT_H + 1, Std.int(ROW_H - 4), Style.ACCENT);
		content.add(rowMark);
		scrollUp = makeScrollArrow(LIST_TOP - 14, -90);
		scrollDown = makeScrollArrow(LIST_BOTTOM + 15, 90);

		var bottom:FlxSprite = new FlxSprite(PANEL_X, PANEL_Y + PANEL_H - 62).makeGraphic(Std.int(PANEL_W), 62, Style.INK);
		content.add(bottom);
		var bottomLine:FlxSprite = new FlxSprite(PANEL_X, bottom.y).makeGraphic(Std.int(PANEL_W), 1, Style.EDGE);
		content.add(bottomLine);
		descText = new FlxText(PANEL_X + 16, bottom.y + 6, PANEL_W - 32, '', 18);
		descText.setFormat(Paths.font('vcr.ttf'), 18, Style.TEXT, LEFT);
		content.add(descText);

		hintText = new FlxText(PANEL_X, PANEL_Y + PANEL_H + 6, PANEL_W, backend.TouchControls.mobileMenus()
			? Language.getPhrase('options_touch_hint', 'Tap a tab or setting to select it. Tap again to open or toggle. Swipe left or right to change a value.')
			: Language.getPhrase('options_tabs_hint',
			'Q/E or TAB: tab | UP/DOWN: setting | LEFT/RIGHT: change | ENTER: on/off, open | R: default'), 16);
		hintText.setFormat(Paths.font('vcr.ttf'), 16, Style.MUTED, CENTER, OUTLINE, Style.INK);
		content.add(hintText);
	}

	function makeScrollArrow(centerY:Float, angle:Float):FlxSprite
	{
		var arrow = new FlxSprite();
		arrow.frames = Paths.getSparrowAtlas('alphabet');
		arrow.animation.addByPrefix('arrow', '> bold', 24, true);
		arrow.animation.play('arrow');
		arrow.scale.set(0.38, 0.38);
		arrow.updateHitbox();
		arrow.setPosition(PANEL_X + (PANEL_W - arrow.width) / 2, centerY - arrow.height / 2);
		arrow.angle = angle;
		arrow.color = Style.MUTED;
		arrow.antialiasing = ClientPrefs.data.antialiasing;
		arrow.visible = false;
		content.add(arrow);
		return arrow;
	}

	static function tabName(tab:String):String
	{
		return (tab == 'More') ? Language.getPhrase('options_more', 'More') : Language.getPhrase('options_$tab', tab);
	}

	// A menu of "More" whose settings are shown on the panel, in the place of the tab's lines (ESC goes back to them). Null on the tab's own
	var openList:String = null;
	var openListRow:Int = 0; //(the line of "More" it was opened from)

	// What the lines are now: the tab's, or the ones of a menu of "More" opened on the panel
	inline function listName():String
		return (openList != null) ? openList : TABS[curTab];

	// The settings of a tab, read from the menu that has them
	function optionsOf(tab:String):Array<Option>
	{
		if(linksOf(tab) != null) return [];
		var menu:BaseOptionsMenu = menus.get(tab);
		if(menu == null)
		{
			menu = switch(tab)
			{
				case 'Graphics': new options.GraphicsSettingsSubState();
				case 'Visuals': new options.VisualsSettingsSubState();
				case 'Gameplay': new options.GameplaySettingsSubState();
				case 'V-Slice': new options.InterfaceSettingsSubState();
				case 'Vortex Engine': new options.VortexSettingsSubState();
				case 'Mobile Options': new options.MobileSettingsSubState();
				case 'Themes': new options.ThemesSettingsSubState();
				default: null;
			}
			if(menu == null) return [];
			menus.set(tab, menu);
			if(Std.isOfType(menu, options.VisualsSettingsSubState)) attachPreview(cast menu);
		}
		@:privateAccess return (menu.optionsArray != null) ? menu.optionsArray : [];
	}

	function showTab(index:Int, playSound:Bool = true):Void
	{
		lastRows[curTab] = (openList != null) ? openListRow : curRow;
		openList = null;
		curTab = FlxMath.wrap(index, 0, TABS.length - 1);
		lastTab = curTab;
		var tab:String = TABS[curTab];
		tabOptions = optionsOf(tab);
		makeRows();

		var tabWidth:Float = PANEL_W / TABS.length;
		for (sprite in [tabGlow, tabMark])
		{
			FlxTween.cancelTweensOf(sprite);
			FlxTween.tween(sprite, {x: content.x + PANEL_X + curTab * tabWidth}, 0.18, {ease: FlxEase.quadOut});
		}
		for (i => text in tabTexts) text.color = (i == curTab) ? Style.TEXT : Style.FAINT;

		curRow = lastRows.exists(curTab) ? lastRows.get(curTab) : 0;
		scroll = scrollTarget = 0;
		changeRow(0, false);
		if(playSound) FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	// A menu of "More" shown on the panel, with its name over its settings
	function showList(name:String):Void
	{
		openListRow = curRow;
		openList = name;
		var title:Option = Type.createEmptyInstance(Option);
		title.header = true;
		title.name = Language.getPhrase('options_' + name, name);
		title.description = '';
		tabOptions = [title].concat(optionsOf(name));
		makeRows();
		curRow = 0;
		scroll = scrollTarget = 0;
		changeRow(1, false); //(past its name)
		FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	// Back to the lines of "More"
	function closeList():Void
	{
		openList = null;
		tabOptions = optionsOf(TABS[curTab]);
		makeRows();
		curRow = openListRow;
		scroll = scrollTarget = 0;
		changeRow(0, false);
	}

	// A line for each setting (or menu) of what's shown
	function makeRows():Void
	{
		for (row in rows)
		{
			content.remove(row, true);
			row.destroy();
		}
		rows = [];
		var links:Array<String> = linksOf(listName());
		var count:Int = (links != null) ? links.length : tabOptions.length;
		for (i in 0...count)
		{
			var text:FlxText = new FlxText(PANEL_X + 34, LIST_TOP + i * ROW_H + 6, PANEL_W - 68, '', ROW_FONT);
			text.setFormat(Paths.font('vcr.ttf'), ROW_FONT, Style.MUTED, LEFT, OUTLINE, Style.INK);
			text.borderSize = 2;
			rows.push(text);
			content.insert(content.members.indexOf(rowMark) + 1, text);
		}
		for (i in 0...rows.length) refreshRow(i);
	}

	// "Name: < value >", or the name of a menu of "More"
	function refreshRow(index:Int):Void
	{
		var text:FlxText = rows[index];
		var links:Array<String> = linksOf(listName());
		if(links != null)
		{
			text.text = Language.getPhrase('options_' + links[index], links[index]);
			return;
		}
		var option:Option = tabOptions[index];
		if(option.header)
		{
			text.text = '- ' + option.name + ' -';
			return;
		}
		// (the names of the options with a list of choices already end in ":" in Psych's menus, "Note Skins:")
		var label:String = option.name.endsWith(':') ? option.name.substr(0, option.name.length - 1) : option.name;
		text.text = label + ':  < ' + valueText(option) + ' >';
	}

	static function valueText(option:Option):String
	{
		var value:Dynamic = option.getValue();
		if(option.variable == 'downScroll')
		{
			return value == true ? Language.getPhrase('options_downscroll', 'Downscroll') : Language.getPhrase('options_upscroll', 'Upscroll');
		}
		if(option.formatter != null && Reflect.isFunction(option.formatter))
			try return Std.string(Reflect.callMethod(null, option.formatter, [value])) catch(e:Dynamic) {}
		switch(option.type)
		{
			case BOOL:
				return (value == true) ? Language.getPhrase('options_on', 'ON') : Language.getPhrase('options_off', 'OFF');
			case KEYBIND:
				return backend.InputFormatter.getKeyName(value);
			case STRING:
				@:privateAccess var key:String = option._translationKey;
				return Language.getPhrase('setting_$key-$value', Std.string(value));
			default:
				var shown:Dynamic = value;
				if(option.type == PERCENT) shown = Math.round(value * 100);
				return option.displayFormat.replace('%v', Std.string(shown)).replace('%d', Std.string(option.defaultValue));
		}
	}

	function attachPreview(visuals:options.VisualsSettingsSubState):Void
	{
		@:privateAccess
		{
			previewNotes = visuals.notes;
			previewSplashes = visuals.splashes;
		}
		if(previewNotes == null || previewSplashes == null) return;
		var cameras:Array<FlxCamera> = (content != null) ? content.cameras : null;
		for (group in [previewNotes, cast previewSplashes])
		{
			add(group);
			if(cameras != null) group.cameras = cameras;
		}
		for (note in previewNotes.members) if(note != null) note.alpha = 0;
	}

	// Shown while a setting of the notes or of their splashes is selected
	function updatePreview(elapsed:Float):Void
	{
		if(previewNotes == null) return;
		var option:Option = (linksOf(listName()) == null && curRow >= 0 && curRow < tabOptions.length) ? tabOptions[curRow] : null;
		var wanted:Bool = listName() == 'Visuals' && option != null && ['noteSkin', 'splashSkin', 'splashAlpha'].contains(option.variable);
		var splashOption:Bool = wanted && option.variable.startsWith('splash');
		if(wanted && !previewWanted && splashOption) splashesPending = true;
		if(wanted && previewWanted && splashOption && previewShown >= 1 && option != lastPreviewOption) splashesPending = true;
		previewWanted = wanted;
		lastPreviewOption = option;

		previewShown = wanted ? Math.min(1, previewShown + elapsed * 4) : Math.max(0, previewShown - elapsed * 5);
		var eased:Float = FlxEase.quadOut(previewShown);
		var spacing:Float = 112;
		var left:Float = content.x + PANEL_X + PANEL_W - previewNotes.length * spacing - 30;
		var top:Float = content.y + LIST_TOP + 24;
		for (i => note in previewNotes.members)
		{
			if(note == null) continue;
			note.x = left + i * spacing + (spacing - note.width) / 2;
			note.y = top - 30 * (1 - eased);
			note.alpha = eased;
			note.visible = previewShown > 0;
		}
		if(previewShown <= 0) for (splash in previewSplashes.members) if(splash != null && splash.alive) splash.kill();

		// (the splashes play once the receptors are there, like they did in the Visuals menu)
		if(splashesPending && previewShown >= 1)
		{
			splashesPending = false;
			var visuals = menus.get('Visuals');
			if(visuals != null) @:privateAccess (cast visuals:options.VisualsSettingsSubState).playNoteSplashes();
		}
	}
	var lastPreviewOption:Option = null;

	static inline final KEYS_ZOOM:Float = 0.3; //(how big the screen of the "Custom" style is shown)

	function updateScrollPreview(elapsed:Float):Void
	{
		var option:Option = (
			linksOf(listName()) == null &&
			curRow >= 0 &&
			curRow < tabOptions.length
		) ? tabOptions[curRow] : null;

		var wanted:Bool = !exiting &&
			subState == null &&
			listName() == 'Gameplay' &&
			option != null &&
			option.variable == 'downScroll';

		// Do not create a preview if it isn't needed.
		if(wanted && (scrollPreview == null ||
			scrollPreviewSkin != ClientPrefs.data.noteSkin))
		{
			if(scrollPreview != null)
			{
				remove(scrollPreview, true);
				scrollPreview.destroy();
			}

			scrollPreviewSkin = ClientPrefs.data.noteSkin;

			scrollPreview = new ScrollPreview();
			scrollPreview.cameras = content.cameras;

			add(scrollPreview);
		}

		if(scrollPreview == null) return;

		// Nothing to animate anymore.
		if(!wanted && !scrollPreview.visible) return;

		// Use the rendered label widths, including the translated option values.
		var right = content.x + PANEL_X + PANEL_W - 30;
		var left = right - 4 * ScrollPreview.SPACING;
		for(row in rows)
			if(row.visible) left = Math.max(left, row.x + row.textField.textWidth + 24);
		var spacing = (right - left) / 4;
		if(spacing < 24)
		{
			scrollPreview.hidePreview();
			return;
		}

		var top:Float = content.y + LIST_TOP + 60;
		var bottom:Float = content.y + LIST_BOTTOM - 60;

		scrollPreview.showPreview(
			elapsed,
			ClientPrefs.data.downScroll,
			left,
			spacing,
			top,
			bottom,
			wanted
		);
	}

	function updateKeysPreview(elapsed:Float):Void
	{
		var option:Option = (linksOf(listName()) == null && curRow >= 0 && curRow < tabOptions.length) ? tabOptions[curRow] : null;
		var style:String = (option != null && option.variable == 'keystrokes') ? Std.string(option.getValue()) : 'Off';
		var wanted:Bool = style != 'Off';
		if(wanted && style != keysPreviewStyle) makeKeysPreview(style);

		keysPreviewShown = wanted ? Math.min(1, keysPreviewShown + elapsed * 4) : Math.max(0, keysPreviewShown - elapsed * 5);
		var shown:Bool = keysPreviewShown > 0 && keysPreview != null;
		if(keysPreview != null) keysPreview.visible = shown;
		if(keysFrame != null) keysFrame.visible = shown;
		if(!shown) return;

		// in the top right of the list, where the receptors of the notes' preview are
		var slide:Float = -30 * (1 - FlxEase.quadOut(keysPreviewShown));
		var width:Float = (keysPreviewStyle == 'Custom') ? FlxG.width * KEYS_ZOOM : ((keysPreviewStyle == 'WASD') ? 162 : 218);
		var left:Float = content.x + PANEL_X + PANEL_W - width - 40;
		var top:Float = content.y + LIST_TOP + 14 + slide;
		keysPreview.setPosition(left, top);
		if(keysFrame != null) keysFrame.setPosition(left, top);

		// a key after the other, to see them light up
		keysPreviewTime += elapsed;
		var count:Int = keysPreviewPressed.length;
		var lit:Int = Math.floor(keysPreviewTime * 5) % count;
		for (i in 0...count) keysPreviewPressed[i] = (i == lit);
		keysPreview.setPressed(keysPreviewPressed, elapsed);
	}

	function makeKeysPreview(style:String):Void
	{
		keysPreviewStyle = style;
		if(keysPreview != null)
		{
			remove(keysPreview, true);
			keysPreview.destroy();
			keysPreview = null;
		}
		if(keysFrame != null)
		{
			remove(keysFrame, true);
			keysFrame.destroy();
			keysFrame = null;
		}

		var cameras:Array<FlxCamera> = content.cameras;
		var custom:Bool = style == 'Custom';
		if(custom)
		{
			var width:Int = Std.int(FlxG.width * KEYS_ZOOM);
			var height:Int = Std.int(FlxG.height * KEYS_ZOOM);
			keysFrame = new FlxSprite().makeGraphic(width, height, FlxColor.TRANSPARENT, true);
			flixel.util.FlxSpriteUtil.drawRect(keysFrame, 1, 1, width - 2, height - 2, Style.PANEL_LIGHT, {thickness: 2, color: Style.EDGE});
			keysFrame.scrollFactor.set();
			keysFrame.cameras = cameras;
			add(keysFrame);
		}
		keysPreview = new objects.Keystrokes(style, backend.ExtraKeys.actions(4), custom ? KEYS_ZOOM : 1);
		keysPreview.scrollFactor.set();
		keysPreview.cameras = cameras;
		add(keysPreview);
		keysPreviewPressed = [for (_ in 0...4) false];
	}

	function changeRow(change:Int, playSound:Bool = true):Void
	{
		var count:Int = rows.length;
		if(count < 1)
		{
			rowHighlight.visible = rowMark.visible = false;
			descText.text = '';
			return;
		}
		rowHighlight.visible = true;
		curRow = FlxMath.wrap(curRow + change, 0, count - 1);
		// (the titles of the "Mods" tab are skipped, in the way it was going)
		if(linksOf(listName()) == null)
		{
			var step:Int = (change < 0) ? -1 : 1;
			var tries:Int = 0;
			while(tabOptions[curRow] != null && tabOptions[curRow].header && tries++ < count) curRow = FlxMath.wrap(curRow + step, 0, count - 1);
		}
		if(playSound && change != 0) FlxG.sound.play(Paths.sound('scrollMenu'));

		var visibleRows:Int = Std.int((LIST_BOTTOM - LIST_TOP) / ROW_H);
		var top:Float = scrollTarget / ROW_H;
		if(curRow < top) scrollTarget = curRow * ROW_H;
		else if(curRow >= top + visibleRows) scrollTarget = (curRow - visibleRows + 1) * ROW_H;

		descText.text = switch(listName())
		{
			case 'More': backend.TouchControls.mobileMenus()
				? Language.getPhrase('options_more_touch_desc', 'Tap the selected item to open it.')
				: Language.getPhrase('options_more_desc', 'Press ENTER to open.');
			case 'Mods': Language.getPhrase('options_mod_configs_desc', 'The settings V-Slice mods add, on V-Slice\'s own options menu.\nPsych mods have theirs on the mods menu.');
			default: tabOptions[curRow].description;
		}
		descText.color = Style.TEXT;
		holdTime = 0;
	}

	// The lines where they are with the scroll, the ones out of the list hidden
	function placeRows(elapsed:Float):Void
	{
		scroll = FlxMath.lerp(scrollTarget, scroll, Math.exp(-elapsed * 14));
		for (i => text in rows)
		{
			var y:Float = LIST_TOP + i * ROW_H - scroll;
			text.y = content.y + y + 6;
			text.visible = (y >= LIST_TOP - 2 && y + ROW_H <= LIST_BOTTOM + 2);
			var isHeader:Bool = linksOf(listName()) == null && tabOptions[i] != null && tabOptions[i].header;
			text.color = isHeader ? Style.ACCENT_SOFT : ((i == curRow) ? Style.TEXT : Style.MUTED);
			text.alpha = 1;
		}
		var selectedY:Float = LIST_TOP + curRow * ROW_H - scroll;
		scrollUp.visible = rows.length > 0 && !rows[0].visible;
		scrollDown.visible = rows.length > 0 && !rows[rows.length - 1].visible;
		rowHighlight.visible = rows.length > 0 && selectedY >= LIST_TOP - 2 && selectedY + ROW_H <= LIST_BOTTOM + 2;
		rowHighlight.y = FlxMath.lerp(content.y + selectedY, rowHighlight.y, Math.exp(-elapsed * 20));
		rowMark.visible = rowHighlight.visible;
		rowMark.y = rowHighlight.y;
	}

	// ------------------------------------------------------------------------------------------

	function openSelectedSubstate(label:String)
	{
		switch(label)
		{
			case 'Note Colors':
				openSubState(new options.NotesColorSubState());
			case 'Controls':
				openSubState(new options.ControlsSubState());
			case 'Graphics':
				openSubState(new options.GraphicsSettingsSubState());
			case 'Visuals':
				openSubState(new options.VisualsSettingsSubState());
			case 'Gameplay':
				openSubState(new options.GameplaySettingsSubState());
			case 'V-Slice':
				openSubState(new options.InterfaceSettingsSubState());
			case 'Vortex Engine':
				openSubState(new options.VortexSettingsSubState());
			case 'Adjust Delay and Combo':
				exiting = true;
				MusicBeatState.switchState(new options.NoteOffsetState());
			case 'Mobile Options', 'Themes':
				showList(label);
			case 'Language':
				openSubState(new options.LanguageSubState());
			case 'Open Mod Configs':
				exiting = true;
				FlxG.sound.play(Paths.sound('confirmMenu'));
				funkin.ui.options.OptionsState.openModConfigs();
		}
	}

	// (the menus that open over this one are made for a camera that's standing still)
	override function openSubState(SubState:flixel.FlxSubState)
	{
		FlxG.camera.scroll.y = 0;
		super.openSubState(SubState);
	}

	override function closeSubState()
	{
		super.closeSubState();
		ClientPrefs.saveSettings();
		keysPreviewStyle = null; //(the keys may have been moved or changed)
		// (a language or a control may have changed what the lines say)
		for (i in 0...rows.length) refreshRow(i);
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Options Menu", null);
		#end
	}

	// (Alt+Enter changes the "Window Mode" option while the menu is open: what it says is shown again)
	var shownWindowMode:String = ClientPrefs.data.windowMode;

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		placeRows(elapsed);
		updatePreview(elapsed);
		updateKeysPreview(elapsed);
		updateScrollPreview(elapsed);
		if(ClientPrefs.data.windowMode != shownWindowMode)
		{
			shownWindowMode = ClientPrefs.data.windowMode;
			for (i in 0...rows.length) refreshRow(i);
		}
		if(exiting || subState != null) return;

		// tabs: Q/E, TAB (SHIFT+TAB back), or a click on them
		if(FlxG.keys.justPressed.E || (FlxG.keys.justPressed.TAB && !FlxG.keys.pressed.SHIFT)) showTab(curTab + 1);
		else if(FlxG.keys.justPressed.Q || (FlxG.keys.justPressed.TAB && FlxG.keys.pressed.SHIFT)) showTab(curTab - 1);
		var menuClick = backend.TouchControls.menuClick(this);
		var touchTap = backend.TouchControls.TouchMenus.tapTarget == this;
		var clickX = touchTap ? backend.TouchControls.TouchMenus.tapX : FlxG.mouse.screenX;
		var clickY = touchTap ? backend.TouchControls.TouchMenus.tapY : FlxG.mouse.screenY;
		if(menuClick)
			for (i => back in tabBacks)
				if(clickX >= back.x && clickX < back.x + back.width && clickY >= back.y && clickY < back.y + back.height && i != curTab) showTab(i);

		if(controls.UI_UP_P) changeRow(-1);
		if(controls.UI_DOWN_P) changeRow(1);
		if(FlxG.mouse.wheel != 0) changeRow(-FlxG.mouse.wheel);

		// a click on a line selects it (and does what ENTER does, on a setting that's on/off or a menu)
		var clicked:Bool = false;
		if(menuClick && clickX >= PANEL_X && clickX < PANEL_X + PANEL_W)
		{
			for (i => text in rows)
			{
				var top:Float = text.y - 6;
				if(!text.visible || clickY < top || clickY >= top + ROW_H) continue;
				clicked = (i == curRow);
				if(i != curRow) changeRow(i - curRow);
				break;
			}
		}

		if(controls.BACK)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			if(openList != null) closeList();
			else goBack();
			return;
		}

		if(rows.length < 1) return;
		var links:Array<String> = linksOf(listName());
		if(links != null)
		{
			if(controls.ACCEPT || clicked) openSelectedSubstate(links[curRow]);
			return;
		}

		var option:Option = tabOptions[curRow];
		if(option == null || option.header) return;
		switch(option.type)
		{
			case BOOL:
				if(controls.ACCEPT || clicked || controls.UI_LEFT_P || controls.UI_RIGHT_P)
				{
					FlxG.sound.play(Paths.sound('scrollMenu'));
					option.setValue(option.getValue() != true);
					option.change();
					refreshRow(curRow);
				}
			case KEYBIND:
				//(changed in the Controls menu)
			default:
				if(option.onAccept != null && (controls.ACCEPT || clicked)) option.onAccept();
				changeValue(option, elapsed);
		}

		if(controls.RESET && option.type != KEYBIND)
		{
			option.setValue(option.defaultValue);
			if(option.type == STRING) option.curOption = option.options.indexOf(option.getValue());
			option.change();
			refreshRow(curRow);
			FlxG.sound.play(Paths.sound('cancelMenu'));
		}
	}

	// LEFT and RIGHT on a number or a list: a step on each press, quicker while held (like the menus of each kind did)
	function changeValue(option:Option, elapsed:Float):Void
	{
		if(!(controls.UI_LEFT || controls.UI_RIGHT))
		{
			if(controls.UI_LEFT_R || controls.UI_RIGHT_R)
			{
				if(holdTime > 0.5) FlxG.sound.play(Paths.sound('scrollMenu'));
				holdTime = 0;
			}
			return;
		}

		var pressed:Bool = (controls.UI_LEFT_P || controls.UI_RIGHT_P);
		if(pressed)
		{
			switch(option.type)
			{
				case INT, FLOAT, PERCENT:
					var step:Dynamic = controls.UI_LEFT ? -option.changeValue : option.changeValue;
					holdValue = FlxMath.bound(option.getValue() + step, option.minValue, option.maxValue);
					if(option.type == INT) holdValue = Math.round(holdValue);
					else holdValue = FlxMath.roundDecimal(holdValue, option.decimals);
					option.setValue(holdValue);
				case STRING:
					var num:Int = option.curOption + (controls.UI_LEFT_P ? -1 : 1);
					num = FlxMath.wrap(num, 0, option.options.length - 1);
					option.curOption = num;
					option.setValue(option.options[num]);
				default:
			}
			option.change();
			refreshRow(curRow);
			FlxG.sound.play(Paths.sound('scrollMenu'));
		}
		else if(option.type != STRING && holdTime > 0.5)
		{
			holdValue = FlxMath.bound(holdValue + option.scrollSpeed * elapsed * (controls.UI_LEFT ? -1 : 1), option.minValue, option.maxValue);
			switch(option.type)
			{
				case INT: option.setValue(Math.round(holdValue));
				case PERCENT: option.setValue(FlxMath.roundDecimal(holdValue, option.decimals));
				default: option.setValue(holdValue);
			}
			option.change();
			refreshRow(curRow);
		}
		if(option.type != STRING) holdTime += elapsed;
	}

	function goBack():Void
	{
		ClientPrefs.saveSettings();
		if(onPlayState)
		{
			exiting = true;
			StageData.loadDirectory(PlayState.SONG);
			LoadingState.loadAndSwitchState(new PlayState());
			FlxG.sound.music.volume = 0;
			return;
		}

		FlxG.sound.play(Paths.sound('cancelMenu'));
		if(inMainMenu)
		{
			exiting = true;
			backend.GameScaleMode.widenMenuAgain(FlxG.camera);
			close();
			if(onClosed != null) onClosed();
			return;
		}

		// (opened by OptionsState: back to the main menu)
		exiting = true;
		MusicBeatState.switchState(new states.MainMenuState());
	}

	override function destroy()
	{
		lime.app.Application.current.onExit.remove(saveOnExit);
		#if mobile FlxG.signals.focusLost.remove(ClientPrefs.saveSettings); #end
		if(current == this) current = null;
		lastRows[curTab] = (openList != null) ? openListRow : curRow;
		// (the preview is the Visuals menu's own: it goes with it)
		if(previewNotes != null) remove(previewNotes, true);
		if(previewSplashes != null) remove(previewSplashes, true);
		previewNotes = null;
		previewSplashes = null;
		for (menu in menus) menu.destroy();
		menus.clear();
		// (what was changed in the tabs is written down before the save is read again: without it every change was undone on leaving)
		ClientPrefs.saveSettings();
		ClientPrefs.loadPrefs();
		super.destroy();
	}
}
