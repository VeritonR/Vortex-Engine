package options;

class InterfaceSettingsSubState extends BaseOptionsMenu
{
	public function new()
	{
		title = Language.getPhrase('vslice_menu', 'V-Slice Settings');
		rpcTitle = 'V-Slice Settings Menu';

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

		// (two settings in one, one for each way)
		var option:Option = new Option('Cross-Engine Scripts',
			"If the scripts of a kind of mod (its HUDs and mechanics) also run on the songs of the other kind.\nThis takes effect the next time you open a song.",
			'vSliceScriptsOnPsychSongs',
			STRING,
			['Off', 'V-Slice on Psych', 'Psych on V-Slice', 'Both']);
		option.getValue = function():Dynamic
			return option.options[(ClientPrefs.data.vSliceScriptsOnPsychSongs ? 1 : 0) + (ClientPrefs.data.psychScriptsOnVSliceSongs ? 2 : 0)];
		option.setValue = function(value:Dynamic):Dynamic
		{
			ClientPrefs.data.vSliceScriptsOnPsychSongs = (value == 'V-Slice on Psych' || value == 'Both');
			ClientPrefs.data.psychScriptsOnVSliceSongs = (value == 'Psych on V-Slice' || value == 'Both');
			return value;
		};
		option.defaultValue = 'Both';
		option.curOption = option.options.indexOf(option.getValue());
		addOption(option);

		super();
	}
}
