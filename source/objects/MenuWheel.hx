package objects;

/**
 * The vortex of the main menu: a disc on the left edge of the screen that turns with the menu's music, with the menu's buttons
 * around it. Picking another button turns it, and the buttons go round with it (see states.MainMenuState.placeOnWheel()).
 * The picture is `images/mainmenu/wheel.png`, square and of any size: it's shown 690 pixels wide.
 */
class MenuWheel extends FlxSprite
{
	static inline final CENTER_X:Float = 60;
	static inline final SIZE:Float = 690;
	// How far from the middle of the disc the buttons are, and how many degrees there are from one to the next
	static inline final REACH:Float = 410;
	static inline final STEP:Float = 24;
	// With fewer buttons than this the ends would be seen going from one side of the list to the other: it doesn't go round
	static inline final ROUND_FROM:Int = 5;

	/** The button in front, by its place on the list: between two of them while it turns. */
	public var position(default, null):Float = 0;
	/** A button was picked: it spins fast while the menu is left. */
	public var picked:Bool = false;

	var target:Int = 0;
	var count:Int = 1;
	var areaHeight:Float = 720;
	var grow:Float = 1;
	var speed:Float = 0;
	// (the size it was given: a script or a layout may have changed it since)
	var givenScale:Float = 0;

	public function new(height:Float)
	{
		super();
		var picture = Paths.image('mainmenu/wheel');
		if(picture != null) loadGraphic(picture);
		else makeGraphic(1, 1, FlxColor.TRANSPARENT);
		antialiasing = ClientPrefs.data.antialiasing;
		scrollFactor.set();
		setArea(height);
	}

	/**
	 * How tall the screen is (the menu's camera, which follows the window with the Widescreen option).
	 */
	public function setArea(height:Float):Void
	{
		areaHeight = height;
		grow = FlxMath.bound(height / FlxG.height, 1, 1.3);

		var times:Float = (givenScale > 0) ? scale.x / givenScale : 1;
		givenScale = SIZE * grow / frameWidth;
		scale.set(givenScale * times, givenScale * times);
		updateHitbox();
		x = CENTER_X - width / 2;
		y = (height - this.height) / 2;
	}

	/**
	 * Turns to a place of the list, of `count` buttons. `now`: it's there already, with no turning.
	 */
	public function turnTo(place:Int, count:Int, now:Bool = false):Void
	{
		target = place;
		this.count = (count > 0) ? count : 1;
		if(now) position = place;
	}

	/** One of the music's beats: a push. */
	public function beat():Void
		speed += 60;

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);

		var left:Float = around(target - position);
		var step:Float = (Math.abs(left) < 0.002) ? left : left * (1 - Math.exp(-elapsed * 9.6));
		position += step;
		if(isRound()) position -= count * Math.floor(position / count);

		speed = FlxMath.lerp(picked ? 540 : 6, speed, Math.exp(-elapsed * (picked ? 3 : 6)));
		angle = (angle - step * STEP - speed * elapsed) % 360;
	}

	inline function isRound():Bool return count >= ROUND_FROM;

	// The short way round, from one side of the list to the other
	function around(distance:Float):Float
		return isRound() ? distance - count * Math.round(distance / count) : distance;

	/** How many buttons away from the front a place of the list is, negative above it. */
	public function distanceTo(place:Int):Float
		return around(place - position);

	// The third one is out of the screen already, where the ones that go round change sides
	static function degrees(distance:Float):Float
	{
		var far:Float = Math.abs(distance);
		var result:Float = (far <= 2) ? far * STEP : Math.min(2 * STEP + (far - 2) * 60, 90);
		return (distance < 0) ? -result : result;
	}

	/** Where a button that far from the front starts, on the left. */
	public function edgeX(distance:Float):Float
		return CENTER_X + Math.cos(degrees(distance) * Math.PI / 180) * REACH * grow;

	/** Its middle. */
	public function middleY(distance:Float):Float
		return areaHeight / 2 + Math.sin(degrees(distance) * Math.PI / 180) * REACH * (areaHeight / FlxG.height);

	/** How big it is: the ones farther from the front are smaller. */
	public static function sizeAt(distance:Float):Float
		return Math.max(0.74 - 0.125 * Math.abs(distance), 0.38);
}
