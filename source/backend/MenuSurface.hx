package backend;

/** A full-width layer of a centred menu. Keep the Y animation and the layout
 * of the controls independent of the background's left and right edges. */
class MenuSurface extends FlxSprite
{
	var picture:Bool;
	var padding:Int = 0;

	public function new(x:Float = 0, y:Float = 0, picture:Bool = false)
	{
		super(x, y);
		this.picture = picture;
	}

	override public function draw():Void
	{
		if(padding != GameScaleMode.menuPadding && frameWidth > 0)
		{
			padding = GameScaleMode.menuPadding;
			var target = FlxG.width + 2 * padding;
			if(picture)
			{
				var ratio = Math.max(1, Math.max(target / frameWidth, FlxG.height / frameHeight));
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
		super.draw();
	}
}
