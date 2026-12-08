package states.editors.content;

import backend.ui.*;
import backend.ui.PsychUIBox.UIStyleData;
import flixel.group.FlxGroup;
import flixel.group.FlxSpriteGroup;
import flixel.util.FlxGradient;
import flixel.util.FlxSpriteUtil;

/**
 * The chart editor's own look, the engine's dark and monochrome one (its logo's, and the site's: docs/assets/style.css): near black
 * panels, warm off-white text, a pink accent used sparingly, and each character's field marked with the color of its health bar. Only how things look: what they do is the editor's (states.editors.ChartingState).
 */
class ChartEditorStyle
{
	public static inline final INK:FlxColor = 0xFF0A0A0B; // the darkest: what's behind everything
	public static inline final PANEL:FlxColor = 0xFF131314; // panels
	public static inline final PANEL_LIGHT:FlxColor = 0xFF1E1E20; // tabs and fields on them
	public static inline final PANEL_HOVER:FlxColor = 0xFF2A2A2C;
	public static inline final SELECTED:FlxColor = 0xFF3A3A3D; // the tab, item or button picked
	public static inline final EDGE:FlxColor = 0xFF2A2A2C; // borders and lines
	public static inline final ACCENT:FlxColor = 0xFFE07BA5;
	public static inline final ACCENT_SOFT:FlxColor = 0xFFEAA3C1;
	public static inline final COOL:FlxColor = 0xFF9FBCC9; // the events' field
	public static inline final TEXT:FlxColor = 0xFFE9E6E1;
	public static inline final MUTED:FlxColor = 0xFFA9A59F;
	public static inline final FAINT:FlxColor = 0xFF6F6C68;

	// The "Vortex" theme's grid: the section being charted, and the ones before and after it
	public static final GRID:Array<FlxColor> = [0xFF2B2B2E, 0xFF232325];
	public static final GRID_OTHER:Array<FlxColor> = [0xFF18181A, 0xFF141415];
	public static inline final BACKGROUND:FlxColor = 0xFF3A3A3C; // the menu's picture, tinted
	public static inline final STRIPE:FlxColor = 0xFF55555A; // between the fields
	public static inline final BEAT:FlxColor = 0xFF6B3D52; // the vortex's lines, every beat

	/**
	 * The colors of a box of the editor (its panel and its tabs).
	 */
	public static function styleBox(box:PsychUIBox, bgAlpha:Float = 0.92):Void
	{
		if(box == null) return;
		box.bg.color = PANEL;
		box.bg.alpha = bgAlpha;
		box.selectedStyle = {bgColor: SELECTED, textColor: TEXT, bgAlpha: 1};
		box.hoverStyle = {bgColor: PANEL_HOVER, textColor: TEXT, bgAlpha: 1};
		box.unselectedStyle = {bgColor: PANEL_LIGHT, textColor: MUTED, bgAlpha: 1};
		box.forceCheckNext = true;
	}

	/**
	 * The look of the chart editor on another editor, or a window over one: its boxes, and the buttons, text fields, steppers and lists
	 * in them or on their own, wherever they are in `holder` (a state, a substate, a group).
	 */
	public static function styleEditor(holder:Dynamic):Void
	{
		if(holder == null) return;
		if(Std.isOfType(holder, PsychUIBox))
		{
			styleBox(cast holder);
			styleWidgets(holder);
			return;
		}
		if(Std.isOfType(holder, PsychUIButton) || Std.isOfType(holder, PsychUIInputText))
		{
			styleWidgets(holder);
			return;
		}
		if(Std.isOfType(holder, FlxTypedSpriteGroup))
		{
			var group:FlxTypedSpriteGroup<Dynamic> = cast holder;
			for (member in group.members) styleEditor(member);
			return;
		}
		if(Std.isOfType(holder, FlxTypedGroup))
		{
			var group:FlxTypedGroup<Dynamic> = cast holder;
			for (member in group.members) styleEditor(member);
		}
	}

	/**
	 * The buttons, text fields, steppers and lists in a box (or anything that holds them), in the editor's colors. Buttons a
	 * color was given to on purpose (red to remove, green to add) keep it.
	 */
	public static function styleWidgets(holder:Dynamic):Void
	{
		if(holder == null) return;
		if(Std.isOfType(holder, PsychUIBox))
		{
			for (tab in cast(holder, PsychUIBox).tabs)
				if(tab != null && tab.menu != null) styleWidgets(tab.menu);
			return;
		}
		if(Std.isOfType(holder, PsychUIButton))
		{
			styleButton(cast holder);
			return;
		}
		if(Std.isOfType(holder, PsychUIInputText)) //(steppers and lists are ones too)
		{
			styleInput(cast holder);
			return;
		}
		if(Std.isOfType(holder, FlxTypedSpriteGroup))
		{
			var group:FlxTypedSpriteGroup<Dynamic> = cast holder;
			for (member in group.members) styleWidgets(member);
			return;
		}
		if(Std.isOfType(holder, FlxTypedGroup))
		{
			var group:FlxTypedGroup<Dynamic> = cast holder;
			for (member in group.members) styleWidgets(member);
		}
	}

	public static function styleButton(button:PsychUIButton):Void
	{
		if(button == null) return;
		// (a color given on purpose keeps what it says, in a shade that goes with the dark panels: red to remove, green to add)
		var given:FlxColor = button.normalStyle.bgColor;
		var meant:Null<FlxColor> = null;
		if(given == FlxColor.RED) meant = 0xFFB8404F;
		else if(given == FlxColor.GREEN) meant = 0xFF3E8E5C;
		else if(given == FlxColor.BLUE) meant = 0xFF3E66A8;
		if(meant != null)
		{
			var tone:FlxColor = meant;
			button.normalStyle = {bgColor: meant, textColor: FlxColor.WHITE, bgAlpha: 1};
			button.hoverStyle = {bgColor: tone.getLightened(0.15), textColor: FlxColor.WHITE, bgAlpha: 1};
			button.clickStyle = {bgColor: tone.getDarkened(0.2), textColor: FlxColor.WHITE, bgAlpha: 1};
			button.bg.color = tone;
			button.text.color = FlxColor.WHITE;
			return;
		}
		if(button.normalStyle.bgColor != 0xFFAAAAAA) return;
		button.normalStyle = {bgColor: PANEL_LIGHT, textColor: TEXT, bgAlpha: 1};
		button.hoverStyle = {bgColor: PANEL_HOVER, textColor: FlxColor.WHITE, bgAlpha: 1};
		button.clickStyle = {bgColor: SELECTED, textColor: ACCENT_SOFT, bgAlpha: 1};
		button.bg.color = PANEL_LIGHT;
		button.text.color = TEXT;
	}

	public static function styleInput(input:PsychUIInputText):Void
	{
		if(input == null) return;
		input.bg.color = EDGE;
		input.behindText.color = INK;
		input.textObj.color = TEXT;
		input.selection.color = SELECTED;
		input.caret.color = TEXT;
		if(Std.isOfType(input, PsychUIDropDownMenu))
		{
			var list:PsychUIDropDownMenu = cast input;
			list.itemNormalStyle = {bgColor: PANEL_LIGHT, textColor: TEXT, bgAlpha: 1};
			list.itemHoverStyle = {bgColor: SELECTED, textColor: ACCENT_SOFT, bgAlpha: 1};
			if(list.list != null && list.list.length > 0) list.list = list.list.copy(); //(the items it has are made again with them)
		}
	}

	/**
	 * A panel with round corners, made once (its picture is kept by flixel's cache under a name of its size).
	 */
	public static function roundPanel(width:Int, height:Int, radius:Int, color:FlxColor):FlxSprite
	{
		var key:String = 'charteditor_panel_${width}x${height}_${radius}_${color.toHexString()}';
		var sprite:FlxSprite = new FlxSprite();
		if(FlxG.bitmap.checkCache(key))
			sprite.loadGraphic(key);
		else
		{
			sprite.makeGraphic(width, height, FlxColor.TRANSPARENT, true, key);
			FlxSpriteUtil.drawRoundRect(sprite, 0, 0, width, height, radius, radius, color);
		}
		return sprite;
	}

	/**
	 * The line of where the song is on the grid: the pink accent fading to off-white, with a soft glow around it.
	 */
	public static function makeTimeLine(width:Int):FlxSprite
	{
		return FlxGradient.createGradientFlxSprite(Std.int(Math.max(1, width)), 4, [ACCENT, ACCENT_SOFT, TEXT], 1, 0);
	}

	public static function makeTimeGlow(width:Int):FlxSprite
	{
		var glow:FlxSprite = FlxGradient.createGradientFlxSprite(Std.int(Math.max(1, width)), 28, [0x00E07BA5, 0x40E07BA5, 0x00E07BA5]);
		return glow;
	}
}
