package funkin.play;

/**
 * The pause menu as V-Slice scripts know it. The menu itself is the engine's, scripts only pick its music here.
 */
@:access(states.PlayState)
class PauseSubState
{
	/**
	 * Suffix of the pause music: "breakfast(suffix)", which is how V-Slice gives each character theirs ("-pixel", "-pico").
	 * It's looked for the way V-Slice keeps it ("music/breakfast-pico/breakfast-pico"), on the music folder itself and with Psych's names ("breakfast-(pico)").
	 * When there's none the pause menu plays what's chosen on the options, like on any other song.
	 */
	public static var musicSuffix(default, set):String = '';
	static function set_musicSuffix(value:String):String
	{
		if(value == null) value = '';

		var found:String = null;
		if(value.length > 0)
		{
			var plain:String = value.startsWith('-') ? value.substr(1) : value;
			for (name in ['breakfast$value/breakfast$value', 'breakfast$value', 'breakfast-($plain)'])
			{
				if(backend.Paths.fileExists('music/$name.${backend.Paths.SOUND_EXT}', MUSIC))
				{
					found = name;
					break;
				}
			}
		}
		substates.PauseSubState.songName = found;
		return musicSuffix = value;
	}

	public static function reset():Void
	{
		if(musicSuffix.length > 0) musicSuffix = '';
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
