package funkin.play.event;

import funkin.data.song.SongData.SongEventData;

/**
 * V-Slice's "ScrollSpeed" event: the scroll speed tweened to `scroll` (times the song's own one unless `absolute`) over `duration`
 * steps, on the strumlines it says. The engine turns the ones of the charts into Psych's "Change Scroll Speed" when it loads them,
 * which has a single speed for both sides: the ones of a V-Slice chart are done by this when their time comes (see
 * `backend.VSliceScripts.onChartEvent()`), and scripts can extend it.
 */
class ScrollSpeedEvent extends SongEvent
{
	public function new(?_:Dynamic)
	{
		super('ScrollSpeed');
	}

	override public function handleEvent(data:SongEventData):Void
	{
		var game:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(game == null || data == null) return;

		var scroll:Null<Float> = data.getFloat('scroll');
		if(scroll == null) scroll = 1;
		var start:Null<Float> = null;
		if(data.getBool('useStart') == true)
		{
			start = data.getFloat('startScroll');
			if(start == null) start = 1;
		}
		// (the player's own Scroll Speed counts on it, and the "constant" one isn't changed by anything, like with Psych's event)
		var played:states.PlayState = states.PlayState.instance;
		if(played != null && played.songSpeedType == 'constant') return;
		var times:Float = backend.ClientPrefs.getGameplaySetting('scrollspeed');
		if(data.getBool('absolute') != true && states.PlayState.SONG != null) times *= states.PlayState.SONG.speed;
		scroll *= times;
		if(start != null) start *= times;

		var strumline:String = data.getString('strumline');
		var strumlines:Array<String> = switch(strumline)
		{
			case 'player': ['player'];
			case 'opponent': ['opponent'];
			default: ['player', 'opponent'];
		};

		// (like V-Slice's: 4 steps when it doesn't say, and the ease's direction only when its name doesn't end with one: "expoOut")
		var ease:String = data.getString('ease');
		if(ease == null) ease = 'linear';
		var duration:Null<Float> = data.getFloat('duration');
		if(duration == null) duration = 4;
		if(ease == 'INSTANT' || duration <= 0)
		{
			game.tweenScrollSpeed(scroll, 0, null, strumlines);
			return;
		}
		var easeDir:String = data.getString('easeDir');
		if(easeDir == null) easeDir = SongEvent.DEFAULT_EASE_DIR;
		if(~/(In|Out|InOut)$/i.match(ease) || ease == 'linear') easeDir = '';
		var easing:Dynamic = Reflect.field(flixel.tweens.FlxEase, ease + easeDir);
		if(easing == null || !Reflect.isFunction(easing))
		{
			trace('Invalid ease function: ' + ease + easeDir);
			return;
		}
		game.tweenScrollSpeed(scroll, duration * backend.Conductor.stepCrochet / 1000, easing, strumlines, start);
	}

	override public function getTitle():String return 'Scroll Speed';
}
