package objects;

import flixel.FlxStrip;

/**
 * The part of the Break Timer that empties: `images/InGameSprites/restBarFill`, under its frame (`restBar`).
 * It's cut, not squashed, and along the same slant as the sides of the picture.
 */
class BreakTimerBar extends FlxStrip
{
	/** How much is left: 1 is full, 0 is empty. **/
	public var filled:Float = 1;

	/** How far to the left the cut's bottom is from its top, in pixels of the picture (0 = a straight cut). **/
	public var slant:Float = 16;

	public function new(x:Float = 0, y:Float = 0)
	{
		super(x, y);
		loadGraphic(Paths.image('InGameSprites/restBarFill'));
		for (corner in [0, 1, 2, 0, 2, 3]) indices.push(corner);
		for (i in 0...8)
		{
			vertices.push(0);
			uvtData.push(0);
		}
	}

	override function draw()
	{
		if (alpha <= 0 || !visible || graphic == null || filled <= 0) return;

		var bottom:Float = (frameWidth - slant) * Math.min(filled, 1);
		corner(0, 0, 0);
		corner(1, bottom + slant, 0);
		corner(2, bottom, frameHeight);
		corner(3, 0, frameHeight);
		super.draw();
	}

	inline function corner(index:Int, x:Float, y:Float)
	{
		uvtData[index * 2] = x / frameWidth;
		uvtData[index * 2 + 1] = y / frameHeight;
		vertices[index * 2] = (x - origin.x) * scale.x + origin.x;
		vertices[index * 2 + 1] = (y - origin.y) * scale.y + origin.y;
	}
}
