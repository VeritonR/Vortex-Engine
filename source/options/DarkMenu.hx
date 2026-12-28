package options;

import flixel.addons.display.FlxBackdrop;
import flixel.group.FlxGroup;
import flixel.text.FlxText.FlxTextAlign;
import states.editors.content.ChartEditorStyle as Style;

/**
 * The engine's dark look, for the options menu (`OptionsMenu`) and the menus it opens (Note Colors, Controls, Extra Keys,
 * Language...): the chart editor's colors (`ChartEditorStyle`), near black panels with a thin border, warm off-white text and the
 * pink accent on what's selected.
 */
class DarkMenu
{
	/**
	 * How tall the bar with a panel's title is.
	 */
	public static inline final TITLE_H:Int = 56;

	/**
	 * The background of the options: near black, the menu's picture faint through it (the returned `picture`, which a menu can tint),
	 * darker at the top and the bottom, and Boyfriend's icons in gray going by (`icons`).
	 */
	public static function addBackground(holder:FlxGroup):{picture:FlxSprite, icons:FlxBackdrop}
	{
		var ink:FlxSprite = new backend.MenuSurface().makeGraphic(1, 1, Style.INK);
		ink.setGraphicSize(FlxG.width, FlxG.height);
		ink.updateHitbox();
		ink.scrollFactor.set();
		holder.add(ink);

		var picture:FlxSprite = new backend.MenuSurface(0, 0, true).loadGraphic(Paths.image('menuDesat'));
		picture.antialiasing = ClientPrefs.data.antialiasing;
		picture.color = Style.BACKGROUND;
		picture.alpha = 0.55;
		picture.updateHitbox();
		picture.screenCenter();
		picture.x = backend.MenuPicture.placeX(picture, FlxG.width / 2, FlxG.width);
		picture.scrollFactor.set();
		holder.add(picture);

		// (darker at the top and the bottom)
		var shade:FlxSprite = new backend.MenuSurface().loadGraphic(flixel.util.FlxGradient.createGradientBitmapData(1, FlxG.height,
			[0xDD0A0A0B, 0x660A0A0B, 0x660A0A0B, 0xDD0A0A0B]));
		shade.scale.x = FlxG.width;
		shade.updateHitbox();
		shade.scrollFactor.set();
		holder.add(shade);

		var icons:FlxBackdrop = new FlxBackdrop(Paths.image('mainmenu/othermenus/bficom'));
		icons.antialiasing = ClientPrefs.data.antialiasing;
		icons.velocity.set(35, 35);
		icons.spacing.set(50, 50);
		icons.scrollFactor.set();
		icons.color = 0xFF8A8680; //(the icons in gray, faint)
		icons.alpha = 0;
		holder.add(icons);
		FlxTween.tween(icons, {alpha: 0.06}, 1.2, {ease: FlxEase.quadOut});

		return {picture: picture, icons: icons};
	}

	/**
	 * A panel: a soft shadow, a thin border and the near black inside. With a title, a darker bar on its top with the title on it
	 * and a pink mark on its left: the title's text is returned (null without one).
	 */
	public static function addPanel(holder:FlxGroup, x:Float, y:Float, width:Int, height:Int, ?title:String):FlxText
	{
		var shadow:FlxSprite = new FlxSprite(x + 8, y + 10).makeGraphic(width, height, 0x66000000);
		shadow.scrollFactor.set();
		holder.add(shadow);
		var border:FlxSprite = new FlxSprite(x - 1, y - 1).makeGraphic(width + 2, height + 2, Style.EDGE);
		border.scrollFactor.set();
		holder.add(border);
		var panel:FlxSprite = new FlxSprite(x, y).makeGraphic(width, height, Style.PANEL);
		panel.alpha = 0.94;
		panel.scrollFactor.set();
		holder.add(panel);
		if(title == null) return null;

		var bar:FlxSprite = new FlxSprite(x, y).makeGraphic(width, TITLE_H, Style.INK);
		bar.scrollFactor.set();
		holder.add(bar);
		var line:FlxSprite = new FlxSprite(x, y + TITLE_H).makeGraphic(width, 1, Style.EDGE);
		line.scrollFactor.set();
		holder.add(line);
		var mark:FlxSprite = new FlxSprite(x + 16, y + 16).makeGraphic(4, TITLE_H - 32, Style.ACCENT);
		mark.scrollFactor.set();
		holder.add(mark);

		var text:FlxText = new FlxText(x + 32, y + (TITLE_H - 26) / 2, width - 48, title, 26);
		text.setFormat(Paths.font('vcr.ttf'), 26, Style.TEXT, LEFT);
		text.scrollFactor.set();
		holder.add(text);
		return text;
	}

	/**
	 * A darker bar along the bottom of a panel (`y` is the panel's bottom), with the keys of the menu on it in gray.
	 */
	public static function addHintBar(holder:FlxGroup, x:Float, bottom:Float, width:Int, height:Int, hint:String):FlxText
	{
		var bar:FlxSprite = new FlxSprite(x, bottom - height).makeGraphic(width, height, Style.INK);
		bar.scrollFactor.set();
		holder.add(bar);
		var line:FlxSprite = new FlxSprite(x, bar.y).makeGraphic(width, 1, Style.EDGE);
		line.scrollFactor.set();
		holder.add(line);

		var text:FlxText = new FlxText(x + 16, bar.y + 8, width - 32, hint, 18);
		text.setFormat(Paths.font('vcr.ttf'), 18, Style.MUTED, CENTER);
		text.scrollFactor.set();
		holder.add(text);
		return text;
	}

	/**
	 * A text of the menus: the font of the options, in their off-white, with a thin dark outline.
	 */
	public static function makeText(x:Float, y:Float, width:Float, text:String, size:Int, ?color:Null<FlxColor>, ?align:FlxTextAlign = LEFT):FlxText
	{
		var made:FlxText = new FlxText(x, y, width, text, size);
		made.setFormat(Paths.font('vcr.ttf'), size, (color != null) ? color : Style.TEXT, align, OUTLINE, Style.INK);
		made.borderSize = 2;
		made.scrollFactor.set();
		return made;
	}
}
