package objects;

import backend.Rating;

/**
 * How many notes got each rating so far, and the misses, on a side of the screen during a song (the "Judgement Counter" option):
 * "Sick: 87", "Good: 13"... Written again only when a number changes. On the left or the right, in the middle of the screen's
 * height, past the game's edges with the Widescreen option like the receptors.
 */
class JudgementCounter extends FlxText
{
	static inline var EDGE:Float = 20;

	public var onRight:Bool = false;

	var game:states.PlayState;
	var shown:Array<Int> = [];

	public function new(game:states.PlayState, onRight:Bool)
	{
		super(0, 0, 0, '', 20);
		this.game = game;
		this.onRight = onRight;
		setFormat(Paths.font('vcr.ttf'), 20, FlxColor.WHITE, onRight ? RIGHT : LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		borderSize = 1.25;
		scrollFactor.set();
		refresh();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		refresh();
	}

	// (its camera is the game's size, and with the Widescreen option this is past it, on the window's edge)
	override function draw():Void
	{
		backend.GameScaleMode.drawOnSides(camera, drawText);
	}
	function drawText():Void super.draw();

	// (a number changed: the text again, and where it goes)
	function refresh():Void
	{
		var ratings:Array<Rating> = game.ratingsData;
		var changed:Bool = (shown.length != ratings.length + 1);
		if(!changed)
		{
			for (i in 0...ratings.length) if(shown[i] != ratings[i].hits) changed = true;
			if(shown[ratings.length] != game.songMisses) changed = true;
		}

		if(changed)
		{
			shown = [for (rating in ratings) rating.hits];
			shown.push(game.songMisses);
			var lines:Array<String> = [for (rating in ratings) label(rating.name) + ': ' + rating.hits];
			lines.push(Language.getPhrase('judgement_misses', 'Misses') + ': ' + game.songMisses);
			text = lines.join('\n');
		}

		var pad:Float = backend.GameScaleMode.hudPad();
		x = onRight ? FlxG.width - width - EDGE + pad : EDGE - pad;
		y = (FlxG.height - height) / 2;
	}

	// "sick" is "Sick" (another language has its own, "judgement_sick")
	static function label(name:String):String
	{
		var fallback:String = (name.length > 0) ? name.charAt(0).toUpperCase() + name.substr(1) : name;
		return Language.getPhrase('judgement_$name', fallback);
	}
}
