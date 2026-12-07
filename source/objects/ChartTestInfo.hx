package objects;

/**
 * What a song tested from the chart editor ("Playtest") shows on the side of the screen: the time, the BPM, the section, beat and
 * step, the next event and so on. On the overlay's camera (`PlayState.camOverlay`), so the song's camera bumps and effects don't move
 * it. F1 hides it (and it stays hidden for the next tests, until F1 again).
 */
@:access(states.PlayState)
@:access(backend.MusicBeatState)
class ChartTestInfo extends FlxSpriteGroup
{
	static inline var WIDTH:Int = 310;
	static inline var MARGIN:Int = 8;

	public static var hidden:Bool = false;

	var game:PlayState;
	var back:FlxSprite;
	var text:FlxText;
	var wait:Float = 0;
	var difficulty:String = Difficulty.getString();

	public function new(game:PlayState)
	{
		super();
		this.game = game;

		back = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		back.alpha = 0.6;
		add(back);

		text = new FlxText(MARGIN, MARGIN - 2, WIDTH - MARGIN * 2, '', 16);
		text.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		text.borderSize = 1;
		add(text);

		scrollFactor.set();
		// (on the side of the notes that aren't the player's, under the FPS counter)
		x = game.playAsOpponent ? FlxG.width - WIDTH - 10 : 10;
		y = 110;
		visible = !hidden;
		refresh();
	}

	override function update(elapsed:Float)
	{
		if (FlxG.keys.justPressed.F1)
		{
			hidden = !hidden;
			visible = !hidden;
			wait = 0;
		}
		if (!visible) return;

		// (a text is drawn again each time it changes: 20 times a second is enough to read it)
		wait -= elapsed;
		if (wait > 0) return;
		wait = 0.05;
		refresh();
	}

	function refresh():Void
	{
		var song = PlayState.SONG;
		if (song == null) return;

		var lines:Array<String> = [Language.getPhrase('chart_test_title', 'CHART TEST (F1: hide)'), ''];

		var name:String = song.song + ' (' + difficulty + ')';
		if (song.vslice != null && song.vslice.variation != null && song.vslice.variation.length > 0 && song.vslice.variation != 'default')
			name += ' [' + song.vslice.variation + ']';
		lines.push(name);
		#if MODS_ALLOWED
		if (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
			lines.push(Language.getPhrase('chart_test_mod', 'Mod: {1}', [Mods.currentModDirectory]));
		#end
		lines.push('');

		lines.push(Language.getPhrase('chart_test_time', 'Time: {1} / {2}', [time(Conductor.songPosition - Conductor.offset), time(game.songLength)]));
		lines.push('BPM: ' + round(Conductor.bpm, 2) + '   ' + round(game.getBeatsOnSection(), 2) + '/4');
		lines.push(Language.getPhrase('chart_test_position', 'Section: {1}   Beat: {2}   Step: {3}', [game.curSection, game.curBeat, game.curStep]));
		lines.push(Language.getPhrase('chart_test_speed', 'Scroll speed: {1}   Rate: {2}x', [round(game.songSpeed, 2), round(game.playbackRate, 2)]));
		lines.push('');

		var left:Int = game.unspawnNotes.length + (game.notes != null ? game.notes.length : 0);
		lines.push(Language.getPhrase('chart_test_notes', 'Notes left: {1}', [left]));
		if (game.eventNotes.length > 0)
		{
			var next = game.eventNotes[0];
			lines.push(Language.getPhrase('chart_test_event', 'Next event: {1} {2}', [time(next.strumTime), next.event]));
		}
		else lines.push(Language.getPhrase('chart_test_no_event', 'Next event: none'));
		lines.push(Language.getPhrase('chart_test_health', 'Health: {1}%', [Math.round(game.health * 50)]));
		if (game.camGame != null)
			lines.push(Language.getPhrase('chart_test_zoom', 'Zoom: {1} (HUD: {2})', [round(game.camGame.zoom, 3), round(game.camHUD.zoom, 3)]));
		lines.push('');

		lines.push(Language.getPhrase('chart_test_stage', 'Stage: {1}', [PlayState.curStage]));
		var characters:Array<String> = [];
		for (character in [game.boyfriend, game.dad, game.gf])
			if (character != null) characters.push(character.curCharacter);
		lines.push(characters.join(' / '));

		var shown:String = lines.join('\n');
		if (shown == text.text) return;
		text.text = shown;
		back.setGraphicSize(WIDTH, Std.int(text.height + MARGIN * 2 - 4));
		back.updateHitbox();
	}

	static function time(ms:Float):String
	{
		var negative:Bool = ms < 0;
		ms = Math.abs(ms);
		var seconds:Int = Std.int(ms / 1000);
		var hundredths:Int = Std.int((ms % 1000) / 10);
		var secs:String = Std.string(seconds % 60);
		return (negative ? '-' : '') + Std.int(seconds / 60) + ':' + (secs.length < 2 ? '0' + secs : secs) + '.' + (hundredths < 10 ? '0' + hundredths : '' + hundredths);
	}

	static function round(value:Float, decimals:Int):Float
	{
		var scale:Float = Math.pow(10, decimals);
		return Math.round(value * scale) / scale;
	}
}
