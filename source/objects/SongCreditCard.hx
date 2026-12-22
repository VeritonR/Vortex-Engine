package objects;

import flixel.group.FlxSpriteGroup;
import backend.GameScaleMode;

/**
 * One of the cards of the "Song Credits" option (the song's name, who composed it, who charted it), which come in from the left when
 * a song starts. With the Widescreen option they come from the window's edge and stop there, not where the game's 1280x720 ends: it's
 * only where they're drawn, so they follow the window when its size changes, and their position is the same as always.
 */
class SongCreditCard extends FlxSpriteGroup
{
	public function new(y:Float, image:String, scale:Float, text:String, size:Int, textY:Float)
	{
		super();

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image(image));
		bg.scale.set(scale, scale);
		bg.updateHitbox();
		add(bg);

		var label:FlxText = new FlxText(0, textY, bg.width, text, size);
		label.setFormat(Paths.font('vcr.ttf'), size, FlxColor.WHITE, CENTER);
		add(label);

		setPosition(-600, y);
	}

	override function draw():Void
	{
		var pad:Float = GameScaleMode.songPad();
		if(pad <= 0)
		{
			super.draw();
			return;
		}
		x -= pad;
		GameScaleMode.drawOnSides(camera, drawCard);
		x += pad;
	}

	function drawCard():Void super.draw();
}
