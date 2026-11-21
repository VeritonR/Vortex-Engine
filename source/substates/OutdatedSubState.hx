package substates;

import backend.UpdateChecker;
import flixel.tweens.FlxTween;
import flixel.tweens.FlxEase;

/**
 * A new version of Vortex Engine is out (see backend.UpdateChecker): shown over the main menu.
 */
class OutdatedSubState extends MusicBeatSubstate
{
	public static var updateVersion:String = '';

	var leftState:Bool = false;
	var waitToAnswer:Float = 0.4; //(a key that was already down when this opened isn't an answer)

	var bg:FlxSprite;
	var texts:Array<FlxText> = [];
	var openText:FlxText;
	var laterText:FlxText;

	override function create()
	{
		super.create();
		UpdateChecker.markWarned();
		updateVersion = (UpdateChecker.latest != null) ? UpdateChecker.latest : '';

		bg = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		bg.scale.set(FlxG.width * 2, FlxG.height * 2);
		bg.updateHitbox();
		bg.screenCenter();
		bg.scrollFactor.set();
		bg.alpha = 0;
		add(bg);

		makeText(190, Language.getPhrase('update_title', 'NEW VERSION AVAILABLE'), 56, 0xFFFFD34D);
		makeText(280, Language.getPhrase('update_body', 'Vortex Engine v{1} is out. You have v{2}.', [updateVersion, UpdateChecker.current]), 30, FlxColor.WHITE);
		openText = makeText(380, Language.getPhrase('update_open', 'ENTER: open the download page'), 32, FlxColor.WHITE);
		laterText = makeText(430, Language.getPhrase('update_later', 'ESC: not now'), 32, FlxColor.WHITE);
		makeText(540, Language.getPhrase('update_hint', 'This can be turned off in Options > Vortex Engine > Check for Updates.'), 20, 0xFFBBBBBB);

		FlxTween.tween(bg, {alpha: 0.85}, 0.4, {ease: FlxEase.sineOut});
		for (text in texts) FlxTween.tween(text, {alpha: 1}, 0.4, {ease: FlxEase.sineOut});
	}

	function makeText(y:Float, text:String, size:Int, color:FlxColor):FlxText
	{
		var line:FlxText = new FlxText(40, y, FlxG.width - 80, text, size);
		line.setFormat(Paths.font('vcr.ttf'), size, color, CENTER, OUTLINE, FlxColor.BLACK);
		line.borderSize = 2;
		line.scrollFactor.set();
		line.alpha = 0;
		add(line);
		texts.push(line);
		return line;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(leftState) return;

		// (the two lines can be clicked or tapped too: a phone has neither of those keys)
		var overOpen:Bool = FlxG.mouse.overlaps(openText);
		var overLater:Bool = FlxG.mouse.overlaps(laterText);
		openText.color = overOpen ? 0xFFFFD34D : FlxColor.WHITE;
		laterText.color = overLater ? 0xFFFFD34D : FlxColor.WHITE;

		waitToAnswer -= elapsed;
		if(waitToAnswer > 0) return;

		if(controls.ACCEPT || (FlxG.mouse.justPressed && overOpen))
		{
			CoolUtil.browserLoad(UpdateChecker.DOWNLOAD_PAGE);
			leave();
		}
		else if(controls.BACK || (FlxG.mouse.justPressed && overLater))
		{
			UpdateChecker.skipLatest();
			leave();
		}
	}

	function leave():Void
	{
		leftState = true;
		FlxG.sound.play(Paths.sound('cancelMenu'));
		for (text in texts) FlxTween.tween(text, {alpha: 0}, 0.3, {ease: FlxEase.sineIn});
		FlxTween.tween(bg, {alpha: 0}, 0.35, {
			ease: FlxEase.sineIn,
			onComplete: function(_)
			{
				FlxG.state.persistentUpdate = true;
				close();
			}
		});
	}
}
