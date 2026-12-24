package options;

// The settings of the touch controls (and the phone's own ones), under Options > More
class MobileSettingsSubState extends BaseOptionsMenu
{
	public function new()
	{
		title = Language.getPhrase('mobile_menu', 'Mobile Options');
		rpcTitle = 'Mobile Options Menu'; //for Discord Rich Presence

		var option:Option = new Option('Touch Controls',
			"How songs are played by touching the screen (phones, touch screens, or the mouse):
Arrows: touch your arrows. Hitbox: one lane of the screen per arrow.
Buttons: a button per arrow on each side (press ENTER or touch it to move them). A pause button is in the corner.",
			'touchControls',
			STRING,
			backend.TouchControls.MODES);
		option.onAccept = function()
		{
			if(ClientPrefs.data.touchControls != 'Buttons') return;
			FlxG.sound.play(Paths.sound('scrollMenu'));
			// (the tabs of the options menu read this menu's settings, it's never the one open there)
			if(OptionsMenu.current != null) OptionsMenu.current.openSubState(new TouchButtonsEditorSubState());
			else openSubState(new TouchButtonsEditorSubState());
		};
		addOption(option);

		addOption(new Option('Menu Touch Pad',
			'Show the direction buttons and A/B in menus. You can also tap items and swipe to move.',
			'menuTouchPad', BOOL));

		var option:Option = new Option('Touch Controls Opacity',
			'How visible the touch controls are.',
			'touchOpacity',
			PERCENT);
		option.scrollSpeed = 1.6;
		option.minValue = 0;
		option.maxValue = 1;
		option.changeValue = 0.1;
		option.decimals = 1;
		addOption(option);

		var option:Option = new Option('Arrow Size',
			"How big your arrows (and their notes) are with the touch controls.
Bigger arrows come closer together to fit the screen.",
			'touchArrowSize',
			PERCENT);
		option.scrollSpeed = 1;
		option.minValue = 0.7;
		option.maxValue = 1.6;
		option.changeValue = 0.05;
		option.decimals = 2;
		addOption(option);

		var option:Option = new Option('Computer Interface',
			"If checked, the phone shows songs like a computer does: the arrows where the
song puts them, and V-Slice mods do what they do on a computer instead of on a phone.",
			'computerInterface',
			BOOL);
		addOption(option);

		var option:Option = new Option('Touch Upscroll',
			"If checked, with the touch controls your arrows are at the top
of the screen and the notes go up (they're at the bottom otherwise).",
			'touchUpscroll',
			BOOL);
		addOption(option);

		var option:Option = new Option('Vibrations',
			"What the phone vibrates for, when a V-Slice mod asks for it:
Notes Only: just the notes that are hit. All: also its menus and buttons.",
			'vibrations',
			STRING,
			['Off', 'Notes Only', 'All']);
		addOption(option);

		#if mobile
		var option:Option = new Option('Render Resolution',
			"How many lines of pixels the game is drawn at, stretched to the screen by the phone.
Lower is faster: 720p is the game's own, Native the screen's (the slowest).",
			'renderResolution',
			STRING,
			backend.MobileGraphics.RESOLUTIONS);
		option.onChange = backend.MobileGraphics.apply;
		addOption(option);

		var option:Option = new Option('Shader Resolution',
			"The size the shaders over the whole screen are drawn at (the ones of a mod, on its stage or on the game).
Half is much faster, a bit softer: they're drawn on every pixel, and they slow phones and weak graphics cards down the most.",
			'shaderResolution',
			STRING,
			backend.FilterResolution.CHOICES);
		addOption(option);

		#if (android && VIDEOS_ALLOWED)
		var option:Option = new Option('Hardware Videos',
			"The phone's video chip reads the videos (cutscenes) instead of its processor: less heat and battery.
Turn it off if a video stays black, has wrong colors or closes the game.",
			'hardwareVideos',
			BOOL);
		addOption(option);
		#end
		#end

		super();
	}
}
