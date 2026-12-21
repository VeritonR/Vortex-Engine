package funkin.play;

/**
 * The pause menu as V-Slice scripts know it. The menu itself is the engine's, scripts only pick its music here.
 */
@:access(states.PlayState)
class PauseSubState
{
	/**
	 * Suffix of the pause music: "breakfast(suffix)", which is how V-Slice gives each character theirs ("-pixel", "-pico").
	 * When there's none with it the pause menu plays what's chosen on the options, like on any other song.
	 */
	public static var musicSuffix:String = '';

	/**
	 * The music of the suffix, by its name from the music folder: the way 0.8 keeps it ("breakfast-pico/breakfast-pico"), on the music
	 * folder itself, on its 0.9 place ("ui/pause/music/breakfast-pico/breakfast-pico") and with Psych's names ("breakfast-(pico)").
	 * Null when there's no suffix or no such music. Looked for when the menu opens, like on V-Slice: a compiled script puts the suffix
	 * straight on the variable, a function to set it wouldn't be called.
	 */
	public static function findMusic():String
	{
		var suffix:String = musicSuffix;
		if(suffix == null || suffix.length < 1) return null;

		var plain:String = suffix.startsWith('-') ? suffix.substr(1) : suffix;
		for (name in ['breakfast$suffix/breakfast$suffix', 'breakfast$suffix', 'ui/pause/music/breakfast$suffix/breakfast$suffix', 'breakfast-($plain)'])
			if(funkin.assets.Paths.fileThere('music/$name.${backend.Paths.SOUND_EXT}')) return name;
		return null;
	}

	/**
	 * V-Slice's lists of the pause menu's options (`{text, callback, filter}`): mods add their own to them
	 * (`PAUSE_MENU_ENTRIES_STANDARD.insert(at, {text: 'Enable Botplay', callback: toggle, filter: () -> ...})`). The ones of V-Slice
	 * here do what the engine's options do; the others a mod adds to the standard list show up on the engine's menu, where they are
	 * on the list (see `extraEntries()`), and their callback is given the menu when they're picked.
	 */
	public static var PAUSE_MENU_ENTRIES_STANDARD:Array<Dynamic> = [
		{text: 'Resume', callback: resume},
		{text: 'Restart Song', callback: restartPlayState},
		{text: 'Change Difficulty', callback: (state) -> switchMode(state, 'Difficulty')},
		{text: 'Enable Practice Mode', callback: enablePracticeMode, filter: () -> states.PlayState.instance != null && !states.PlayState.instance.practiceMode},
		{text: 'Exit to Menu', callback: quitToMenu}
	];
	public static var PAUSE_MENU_ENTRIES_CHARTING:Array<Dynamic> = [
		{text: 'Resume', callback: resume},
		{text: 'Restart Song', callback: restartPlayState},
		{text: 'Return to Chart Editor', callback: quitToChartEditor}
	];
	public static var PAUSE_MENU_ENTRIES_DIFFICULTY:Array<Dynamic> = [{text: 'Back', callback: (state) -> switchMode(state, 'Standard')}];
	public static var PAUSE_MENU_ENTRIES_VIDEO_CUTSCENE:Array<Dynamic> = [
		{text: 'Resume', callback: resume},
		{text: 'Skip Cutscene', callback: skipVideoCutscene},
		{text: 'Restart Cutscene', callback: restartVideoCutscene}
	];
	public static var PAUSE_MENU_ENTRIES_CONVERSATION:Array<Dynamic> = [
		{text: 'Resume', callback: resume},
		{text: 'Skip Dialogue', callback: skipConversation},
		{text: 'Restart Dialogue', callback: restartConversation}
	];

	// The options of V-Slice's own lists, which the engine's menu has its own of
	static final BUILT_IN:Array<String> = ['Resume', 'Restart Song', 'Change Difficulty', 'Enable Practice Mode', 'Exit to Menu',
		'Return to Chart Editor', 'Back', 'Skip Cutscene', 'Restart Cutscene', 'Skip Dialogue', 'Restart Dialogue'];
	// (V-Slice's name => the engine's, for where the mods' options go)
	static final ENGINE_NAMES:Map<String, String> = ['Resume' => 'Resume', 'Restart Song' => 'Restart Song',
		'Change Difficulty' => 'Change Difficulty', 'Exit to Menu' => 'Exit to menu'];

	/**
	 * The options mods added to the standard list that are to be shown now (their `filter` says yes), each with the engine's option it
	 * goes before (the next of V-Slice's own after it on the list, null for the end).
	 */
	public static function extraEntries():Array<{entry:Dynamic, before:String}>
	{
		var found:Array<{entry:Dynamic, before:String}> = [];
		var list:Array<Dynamic> = PAUSE_MENU_ENTRIES_STANDARD;
		if(list == null) return found;
		for (index => entry in list)
		{
			if(entry == null || entry.text == null || BUILT_IN.contains(Std.string(entry.text))) continue;
			if(entry.filter != null && Reflect.isFunction(entry.filter))
			{
				var shown:Dynamic = try Reflect.callMethod(null, entry.filter, []) catch(e:Dynamic) false;
				if(shown != true) continue;
			}
			var before:String = null;
			for (next in (index + 1)...list.length)
			{
				var name:String = (list[next] != null && list[next].text != null) ? ENGINE_NAMES.get(Std.string(list[next].text)) : null;
				if(name != null)
				{
					before = name;
					break;
				}
			}
			found.push({entry: entry, before: before});
		}
		return found;
	}

	public static function reset():Void
	{
		musicSuffix = '';
	}

	// ------------------------------------------------------------------------------------------
	// What V-Slice's pause menu options do, for scripts that give the menu options of their own (`currentMenuEntries`) and use these as
	// their callbacks. `state` is the pause menu (the engine's, which scripts are given as V-Slice's)
	// ------------------------------------------------------------------------------------------

	static function menu(state:Dynamic):substates.PauseSubState
		return Std.downcast(state, substates.PauseSubState);

	// (closes it, from the engine's own pause menu or anything else that can close)
	static function close(state:Dynamic):Void
	{
		var pause:substates.PauseSubState = menu(state);
		if(pause != null) pause.close();
		else if(state != null && Reflect.isFunction(Reflect.field(state, 'close'))) Reflect.callMethod(state, Reflect.field(state, 'close'), []);
	}

	public static function resume(state:Dynamic):Void
	{
		funkin.play.cutscene.VideoCutscene.resumeVideo();
		var pause:substates.PauseSubState = menu(state);
		if(pause != null) pause.resume();
		else close(state);
	}

	public static function switchMode(state:Dynamic, targetMode:Dynamic):Void
	{
		var pause:substates.PauseSubState = menu(state);
		if(pause != null) pause.regenerateMenu(targetMode);
	}

	public static function changeDifficulty(state:Dynamic, difficulty:String):Void
	{
		var pause:substates.PauseSubState = menu(state);
		if(pause != null && !pause.changeDifficultyTo(difficulty)) pause.resume();
	}

	public static function restartPlayState(state:Dynamic):Void
	{
		close(state);
		substates.PauseSubState.restartSong();
	}

	public static function enablePracticeMode(state:Dynamic):Void
	{
		if(states.PlayState.instance == null) return;
		states.PlayState.instance.practiceMode = true;
		states.PlayState.changedDifficulty = true;
		var pause:substates.PauseSubState = menu(state);
		if(pause != null) pause.regenerateMenu();
	}

	public static function restartVideoCutscene(state:Dynamic):Void
	{
		funkin.play.cutscene.VideoCutscene.restartVideo();
		close(state);
	}

	public static function skipVideoCutscene(state:Dynamic):Void
	{
		funkin.play.cutscene.VideoCutscene.finishVideo();
		close(state);
	}

	public static function restartConversation(state:Dynamic):Void
	{
		var conversation:cutscenes.VSliceConversation = (funkin.play.PlayState.instance != null) ? funkin.play.PlayState.instance.currentConversation : null;
		if(conversation == null) return;
		conversation.resetConversation();
		close(state);
	}

	public static function skipConversation(state:Dynamic):Void
	{
		var conversation:cutscenes.VSliceConversation = (funkin.play.PlayState.instance != null) ? funkin.play.PlayState.instance.currentConversation : null;
		if(conversation == null) return;
		conversation.skipConversation();
		close(state);
	}

	public static function quitToMenu(state:Dynamic):Void
	{
		var pause:substates.PauseSubState = menu(state);
		if(pause != null)
		{
			pause.allowInput = false;
			pause.exitToMenu();
		}
	}

	/**
	 * Back to the Chart Editor, from a song played from it.
	 */
	public static function quitToChartEditor(state:Dynamic):Void
	{
		close(state);
		if(states.PlayState.instance != null) states.PlayState.instance.openChartEditor();
	}
}

// (V-Slice's, for scripts: see the import of it on V-Slice)
/**
 * Which set of options the pause menu should display.
 */
enum PauseMode
{
	/**
	 * The menu displayed when the player pauses the game during a song.
	 */
	Standard;

	/**
	 * The menu displayed when the player pauses the game during a song while in charting mode.
	 */
	Charting;

	/**
	 * The menu displayed when the player moves to change the game's difficulty.
	 */
	Difficulty;

	/**
	 * The menu displayed when the player pauses the game during a conversation.
	 */
	Conversation;

	/**
	 * The menu displayed when the player pauses the game during a video cutscene.
	 */
	Cutscene;
}
