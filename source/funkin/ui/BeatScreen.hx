package funkin.ui;

import flixel.FlxState;
import flixel.text.FlxText;
import flixel.util.FlxColor;

class BeatScreen
{
	public static function watermark(screen:FlxState, right:Bool, x:Float):FlxText
	{
		var text = new FlxText(x, FlxG.height - 18, FlxG.width, '', 12);
		#if HSCRIPT_ALLOWED hxc.HxcRuntime.setExtra(text, 'zIndex', 100000); #end
		text.scrollFactor.set(0, 0);
		text.setFormat(funkin.assets.Paths.font('ui/fonts/VCR OSD Mono'), 16, FlxColor.WHITE,
			right ? RIGHT : LEFT, OUTLINE, FlxColor.BLACK);
		screen.add(text);
		return text;
	}
}
