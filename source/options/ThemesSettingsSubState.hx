package options;

/**
 * How the engine looks: a menu of the options' "More" tab.
 */
class ThemesSettingsSubState extends BaseOptionsMenu
{
	public function new()
	{
		title = Language.getPhrase('themes_menu', 'Themes');
		rpcTitle = 'Themes Settings Menu';

		var option:Option = new Option('Main Menu Style',
			'Vortex: the buttons go around a disc that turns with the music.\nClassic: a list in the middle of the screen, like Psych Engine.',
			'mainMenuStyle',
			STRING,
			['Vortex', 'Classic']);
		addOption(option);

		var option:Option = new Option('Freeplay Style',
			'Choose the visual style for the Freeplay Menu.',
			'freeplayStyle',
			STRING,
			['Standard', 'V-Slice']);
		addOption(option);

		var option:Option = new Option('Loading Screen Style',
			"V-Slice: black, with a character running on the corner while the song loads.\nClassic: a picture that covers the screen, with a bar. A mod's own screen doesn't change.",
			'loadingScreenStyle',
			STRING,
			['V-Slice', 'Classic']);
		addOption(option);

		var option:Option = new Option('Classic BF Skin',
			"If checked, Boyfriend has his white shirt and red cap back on songs, Freeplay,\nCharacter Select and the results. A mod's own Boyfriend doesn't change.",
			'classicBF',
			BOOL);
		option.onChange = backend.ClassicBF.changed;
		addOption(option);

		super();
	}
}
