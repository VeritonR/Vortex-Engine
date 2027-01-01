package backend;

/** A full-width layer of a centred menu. Keep the Y animation and the layout
 * of the controls independent of the background's left and right edges. */
class MenuSurface extends FlxSprite
{
	var picture:Bool;
	var padding:Int = 0;
	var paddingY:Int = 0;

	public function new(x:Float = 0, y:Float = 0, picture:Bool = false)
	{
		super(x, y);
		this.picture = picture;
	}

	override public function draw():Void
	{
		if((padding != GameScaleMode.menuPadding || (picture && paddingY != GameScaleMode.menuPaddingY)) && frameWidth > 0)
		{
			padding = GameScaleMode.menuPadding;
			paddingY = GameScaleMode.menuPaddingY;
			var target = FlxG.width + 2 * padding;
			if(picture)
			{
				var ratio = Math.max(1, Math.max(target / frameWidth, (FlxG.height + 2 * paddingY) / frameHeight));
				scale.set(ratio, ratio);
				updateHitbox();
				screenCenter();
				x = MenuPicture.placeX(this, FlxG.width / 2, target);
			}
			else
			{
				scale.x = target / frameWidth;
				updateHitbox();
				x = -padding;
			}
		}

		// (above and under it: what's as tall as the screen covers the window, also while it slides in or out)
		var tall:Int = GameScaleMode.menuPaddingY;
		if(tall > 0 && !picture && height >= FlxG.height)
		{
			var oldY:Float = y;
			var oldScale:Float = scale.y;
			var grow:Float = 1 + 2 * tall / FlxG.height;
			y += (y + height / 2 - FlxG.height / 2) * (grow - 1);
			scale.y *= grow;
			super.draw();
			y = oldY;
			scale.y = oldScale;
			return;
		}
		super.draw();
	}
}
