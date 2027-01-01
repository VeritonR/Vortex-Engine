package backend;

import flixel.FlxBasic;
import flixel.group.FlxGroup.FlxTypedGroup;

/**
 * A menu made for 1280x720 on a window that's taller than that, with the Widescreen option (see `GameScaleMode.menuPaddingY`): what goes
 * by the top or the bottom of the screen is drawn by the window's, and what covers the screen is drawn over all of it.
 *
 * Only while it's drawn: `back()` puts everything where it was, so the menu, its tweens and the mods' scripts keep the places they know.
 */
class TallMenu
{
	var moved:Array<FlxSprite> = [];
	var oldX:Array<Float> = [];
	var oldY:Array<Float> = [];
	var stretched:Array<FlxSprite> = [];
	var oldScaleX:Array<Float> = [];
	var oldScaleY:Array<Float> = [];

	public function new() {}

	function keep(sprite:FlxSprite):Void
	{
		moved.push(sprite);
		oldX.push(sprite.x);
		oldY.push(sprite.y);
	}

	/** A sprite, or everything on a group, `by` pixels lower. */
	public function move(item:FlxBasic, by:Float):Void
	{
		if(item == null || !item.exists) return;
		if(Std.isOfType(item, FlxSprite))
		{
			var sprite:FlxSprite = cast item;
			keep(sprite);
			sprite.y += by;
		}
		else if(Std.isOfType(item, FlxTypedGroup))
		{
			var group:FlxTypedGroup<FlxBasic> = cast item;
			for (member in group.members) move(member, by);
		}
	}

	/**
	 * Something as tall as the screen, drawn as tall as the window, with its middle where it was from the screen's middle. With `whole`
	 * it keeps its shape: it's bigger to its right, from the same left (and `moveX` from it).
	 */
	public function stretch(sprite:FlxSprite, pad:Float, whole:Bool = false, moveX:Float = 0):Void
	{
		if(sprite == null || !sprite.exists) return;
		keep(sprite);
		stretched.push(sprite);
		oldScaleX.push(sprite.scale.x);
		oldScaleY.push(sprite.scale.y);

		var grow:Float = 1 + 2 * pad / FlxG.height;
		var middle:Float = sprite.y + sprite.height / 2;
		sprite.y += (middle - FlxG.height / 2) * (grow - 1);
		sprite.scale.y *= grow;
		if(whole)
		{
			sprite.scale.x *= grow;
			sprite.x += moveX + sprite.width * (grow - 1) / 2;
		}
	}

	public function back():Void
	{
		// (from the last one: something that was moved twice)
		var i:Int = moved.length;
		while(--i >= 0)
		{
			moved[i].x = oldX[i];
			moved[i].y = oldY[i];
		}
		i = stretched.length;
		while(--i >= 0) stretched[i].scale.set(oldScaleX[i], oldScaleY[i]);
		moved.resize(0);
		oldX.resize(0);
		oldY.resize(0);
		stretched.resize(0);
		oldScaleX.resize(0);
		oldScaleY.resize(0);
	}
}
