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

		#if MODS_ALLOWED
		var option:Option = new Option('Menus From',
			"Which mod the menus are of.\nFirst Mod: the one at the top of the mods list. None: the engine's own.\nOnly mods with something for the menus are here.",
			'menusFrom',
			STRING,
			Mods.menuChoices());
		addOption(option);
		#end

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

		#if (cpp && windows)
		var option:Option = new Option('Window Color',
			"The color of the window's title bar and edge.\nDefault: the usual one of Windows. On Windows 10, there's only Default and Dark.",
			'windowColor',
			STRING,
			backend.WindowColor.choices());
		option.onChange = backend.WindowColor.apply;
		addOption(option);
		#end

		var option:Option = new Option('Classic BF Skin',
			"If checked, Boyfriend has his white shirt and red cap back on songs, Freeplay,\nCharacter Select and the results. A mod's own Boyfriend doesn't change.",
			'classicBF',
			BOOL);
		option.onChange = backend.ClassicBF.changed;
		addOption(option);

		#if SEASONAL_THEMES
		var option:Option = new Option('Holiday Themes',
			"If checked, the menus change their look on some holidays.",
			'seasonalThemes',
			BOOL);
		addOption(option);
		#end

		super();
	}
}
