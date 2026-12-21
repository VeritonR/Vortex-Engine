package objects;

class MenuItem extends FlxSprite
{
	public var targetY:Float = 0;
	// V-Slice's LevelTitle wraps a sprite. Psych draws the title directly.
	@:keep public var level:funkin.ui.story.Level;
	@:keep public var title(get, never):FlxSprite;
	@:keep function get_title():FlxSprite return this;

	public function new(x:Float,y:Float,weekName:String = '',?loadTitle:Bool = true)
	{
		super(x, y);
		if(loadTitle)
			loadGraphic(Paths.image('storymenu/' + weekName));
		antialiasing = ClientPrefs.data.antialiasing;
	}

	public var isFlashing(default, set):Bool = false;
	private var _flashingElapsed:Float = 0;
	final _flashColor = 0xFF33FFFF;
	final flashes_ps:Int = 6;

	public function set_isFlashing(value:Bool = true):Bool
	{
		isFlashing = value;
		_flashingElapsed = 0;
		color = (isFlashing) ? _flashColor : FlxColor.WHITE;
		return isFlashing;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (isFlashing)
		{
			_flashingElapsed += elapsed;
			//(flashes_ps times a second, by the clock: going by the FPS it changed on almost every frame)
			color = (Math.floor(_flashingElapsed * flashes_ps * 2) % 2 == 0) ? _flashColor : FlxColor.WHITE;
		}
	}
}
