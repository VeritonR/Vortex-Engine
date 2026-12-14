package options;

class InterfaceSettingsSubState extends BaseOptionsMenu
{
	public function new()
	{
		title = Language.getPhrase('vslice_menu', 'V-Slice Settings');
		rpcTitle = 'V-Slice Settings Menu';

		var option:Option = new Option('Freeplay Style',
			'Choose the visual style for the Freeplay Menu.',
			'freeplayStyle',
			STRING,
			['Standard', 'V-Slice']);
		addOption(option);

		var option:Option = new Option('Results Screen',
			"If checked, the score, the tallies and the rank of what you played\nare shown after a song on Freeplay and after a week on Story Mode.",
			'resultsScreen',
			BOOL);
		addOption(option);

		var option:Option = new Option('Sticker Transition',
			"If checked, going from a song back to the menus covers the screen\nwith stickers instead of fading to black.",
			'stickerTransition',
			BOOL);
		addOption(option);

		#if SEASONAL_THEMES
		var option:Option = new Option('Holiday Themes',
			"If checked, the menus change their look on some holidays.",
			'seasonalThemes',
			BOOL);
		addOption(option);
		#end

		var option:Option = new Option('Hold Note Covers',
			"If checked, holding a long note makes sparks on its receptor,\nthat burst when it's held to the end.",
			'holdCovers',
			BOOL);
		addOption(option);

		var option:Option = new Option('Naughtyness',
			"If unchecked, the Results Screen shows the tamer version\nof the animations that have one.",
			'naughtyness',
			BOOL);
		addOption(option);

		addOption(new Option('Limit V-Slice Modules',
			"Keep unrelated HUDs and mechanics out of V-Slice songs. Declared dependencies and chart add-ons still run.\nTurn this off if an add-on stops working. Applies to the next song.",
			'limitVSliceModules', BOOL));
		addOption(new Option('V-Slice Scripts on Psych Songs',
			"Allow V-Slice mods to run scripts on Psych songs, including custom HUDs.\nThis takes effect the next time you open a song.",
			'vSliceScriptsOnPsychSongs', BOOL));
		addOption(new Option('Psych Scripts on V-Slice Songs',
			"Allow other Psych mods to run gameplay scripts on V-Slice songs.\nThis takes effect the next time you open a song.",
			'psychScriptsOnVSliceSongs', BOOL));

		super();
	}
}
