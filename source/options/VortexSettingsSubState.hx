package options;

/**
 * What Vortex Engine adds to the game, all in one place (the V-Slice menus and the graphics options are on their own pages).
 */
class VortexSettingsSubState extends BaseOptionsMenu
{
	public function new()
	{
		title = Language.getPhrase('vortex_menu', 'Vortex Engine Settings');
		rpcTitle = 'Vortex Engine Settings Menu';

		// Gameplay
		var option:Option = new Option('Break Timer',
			"If checked, a countdown will appear when there is a long gap between your notes.",
			'breakTimer',
			BOOL);
		addOption(option);

		var option:Option = new Option('Resume Countdown',
			"If checked, the game counts \"3, 2, 1, GO!\" before the song goes on after a pause.
Press BACK while it counts to return to the pause menu.",
			'resumeCountdown',
			BOOL);
		addOption(option);

		var option:Option = new Option('Ghost Notes',
			"Ghost will appear if double notes are pressed.",
			'ghostNotes',
			BOOL);
		addOption(option);

		var option:Option = new Option('Lane Underlay',
			'If checked, a dark background is added behind your notes
making them easier to see.',
			'laneUnderlay',
			BOOL);
		addOption(option);

		var option:Option = new Option('Sustain Wiggle',
			"If checked, long notes will wave like a snake to the beat of the music.
The effect needs a camera of its own: shaders on the HUD are done twice.",
			'sustainWiggle',
			BOOL);
		option.onChange = function()
		{
			if(ClientPrefs.data.sustainWiggle)
				Option.warn(Language.getPhrase('sustain_wiggle_warning', "The Sustain Wiggle is made with a camera of its own, which gets the HUD's shaders too: they're done twice. Not recommended on songs with shaders."));
		};
		addOption(option);

		// HUD
		var option:Option = new Option('Score Camera:',
			"Where should the Ratings and Combo numbers appear?",
			'scoreCamera',
			STRING,
			['HUD', 'Game']);
		addOption(option);

		var option:Option = new Option('MS Offset Display',
			"If checked, how early or late each note was hit is shown under its rating,
like \"+12ms Late\" or \"-5ms Early\".",
			'msOffsetDisplay',
			BOOL);
		addOption(option);

		var option:Option = new Option('Judgement Counter:',
			"Shows how many notes got each rating (Sick, Good, Bad, Shit) and the misses
during songs, on a side of the screen.",
			'judgementCounter',
			STRING,
			['Off', 'Left', 'Right']);
		addOption(option);

		var option:Option = new Option('Smooth Health Bar',
			'If checked, health bar colors and icons transition smoothly.',
			'smoothHealthBar',
			BOOL);
		addOption(option);

		var option:Option = new Option('Icon Bop',
			"If checked, the character icons will tilt back and forth to the beat.",
			'iconBop',
			BOOL);
		addOption(option);

		var option:Option = new Option('Song Credits Card',
			"If checked, a card with the song's name, its composer and its charter
slides in when a song starts.",
			'songCredits',
			BOOL);
		addOption(option);

		var option:Option = new Option('Subtitles',
			"If checked, the lyrics and lines of V-Slice songs and cutscenes that come
with subtitles are shown at the bottom of the screen.",
			'subtitles',
			BOOL);
		addOption(option);

		var option:Option = new Option('Keystrokes:',
			"Shows the keys you press in songs. WASD: like W A S D. DFJK: in a row (used without 4 arrows).
Custom: press ENTER to place each key, for each number of arrows.",
			'keystrokes',
			STRING,
			['Off', 'WASD', 'DFJK', 'Custom']);
		option.onAccept = function()
		{
			if(ClientPrefs.data.keystrokes != 'Custom') return;
			FlxG.sound.play(Paths.sound('scrollMenu'));
			// (the tabs of the options menu read this menu's settings, it's never the one open there)
			if(OptionsMenu.current != null) OptionsMenu.current.openSubState(new KeystrokesEditorSubState());
			else openSubState(new KeystrokesEditorSubState());
		};
		addOption(option);

		// Menus
		var option:Option = new Option('Show Locked Songs',
			"If checked, Freeplay also shows the songs of the weeks that are still locked
(the ones unlocked by beating the week before them on Story Mode).",
			'showLockedSongs',
			BOOL);
		addOption(option);

		var option:Option = new Option('Tutorial Button',
			"If checked, the screens that have a tutorial show a \"Tutorial\" button
(the Tutorial key works either way).",
			'tutorialButton',
			BOOL);
		addOption(option);

		var option:Option = new Option('Check for Updates',
			"If checked, the main menu tells you when a new version of Vortex Engine is out.",
			'checkVortexUpdates',
			BOOL);
		addOption(option);

		var option:Option = new Option("Online: Opponent's View",
			"If checked, when playing online the other player's notes are shown
the way they see them: scrolling down if they use Downscroll,
and with the dark lanes if they use Lane Underlay.",
			'opponentView',
			BOOL);
		addOption(option);

		super();
	}
}
