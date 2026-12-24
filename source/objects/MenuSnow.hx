package objects;

/**
 * Snow falling on the main menu, for the Christmas theme (see backend.Seasonal): flakes of `images/snow.png`
 * at a few depths, the far ones smaller, slower and fainter, swaying a little as they fall. A flake that leaves the bottom
 * goes back to the top: the same sprites the whole time, nothing is made while the snow falls.
 */
class MenuSnow extends FlxTypedGroup<SnowFlake>
{
	var areaWidth:Float;
	var areaHeight:Float;

	public function new(width:Float, height:Float)
	{
		super();
		areaWidth = width;
		areaHeight = height;

		// (asked for once: each time looks for the mods' own picture in all of their folders. Once per flake was the menu's opening
		// standing still for over a second with many mods, 15 on a phone)
		var picture:flixel.graphics.FlxGraphic = Paths.image('snow');
		var count:Int = ClientPrefs.data.lowQuality ? 45 : 90;
		var depths:Array<Float> = [for (i in 0...count) FlxG.random.float(0, 1)];
		depths.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0)); //(the near ones drawn last, over the far ones)
		for (depth in depths)
		{
			var flake:SnowFlake = new SnowFlake(depth, picture);
			flake.antialiasing = ClientPrefs.data.antialiasing;
			add(flake);
			// (spread over the screen at first, so it doesn't start empty)
			place(flake, FlxG.random.float(-flake.height, areaHeight));
		}
	}

	/**
	 * The size of what the snow falls over (the menu's camera, which follows the window with the Widescreen option).
	 */
	public function setArea(width:Float, height:Float):Void
	{
		areaWidth = width;
		areaHeight = height;
	}

	override function update(elapsed:Float)
	{
		for (flake in members)
		{
			if (flake == null) continue;
			flake.y += flake.fallSpeed * elapsed;
			flake.phase += flake.swaySpeed * elapsed;
			flake.x = flake.baseX + Math.sin(flake.phase) * flake.swayAmount;
			flake.angle = Math.cos(flake.phase) * 10;
			if (flake.y > areaHeight + 10) place(flake, -flake.height - FlxG.random.float(0, 80));
		}
	}

	function place(flake:SnowFlake, y:Float):Void
	{
		flake.baseX = FlxG.random.float(-30, areaWidth + 30);
		flake.phase = FlxG.random.float(0, Math.PI * 2);
		flake.y = y;
		flake.x = flake.baseX + Math.sin(flake.phase) * flake.swayAmount;
	}
}

class SnowFlake extends FlxSprite
{
	public var fallSpeed:Float;
	public var swaySpeed:Float;
	public var swayAmount:Float;
	public var phase:Float = 0;
	public var baseX:Float = 0;

	public function new(depth:Float, picture:flixel.graphics.FlxGraphic)
	{
		super();
		loadGraphic(picture);
		scale.set(0.45 + 0.6 * depth, 0.45 + 0.6 * depth);
		updateHitbox();
		alpha = 0.7 + 0.3 * depth;
		fallSpeed = 45 + 120 * depth + FlxG.random.float(-10, 10);
		swaySpeed = FlxG.random.float(0.8, 1.6);
		swayAmount = 6 + 16 * depth;
		scrollFactor.set();
		moves = false;
	}
}
