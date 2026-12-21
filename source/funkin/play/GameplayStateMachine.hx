package funkin.play;

/**
 * The names of V-Slice 0.9's states of a song (`GameplayState.Cutscene`...), the ones `GameplayStateMachine` has.
 */
class GameplayState
{
	public static final Cutscene:String = 'Cutscene';
	public static final InCountdown:String = 'InCountdown';
	public static final Song:String = 'Song';
	public static final GameOver:String = 'GameOver';
}

/**
 * V-Slice 0.9's states of a song (`PlayState.instance.gameplayState`): in a cutscene, in the countdown, playing, or the game over.
 * Its scripts call `enterCutscene()` where 0.8's set `isInCutscene = true`. Here each is what the engine's song already keeps
 * (see `funkin.play.PlayState`'s `isInCutscene`, `isInCountdown` and `isGameOverState`).
 */
class GameplayStateMachine
{
	public static final Cutscene:String = 'Cutscene';
	public static final InCountdown:String = 'InCountdown';
	public static final Song:String = 'Song';
	public static final GameOver:String = 'GameOver';
	public static final stateList:Array<String> = [Cutscene, InCountdown, Song, GameOver];

	public var parent:funkin.play.PlayState;
	public var id:String = 'gameplay';

	public function new(parent:funkin.play.PlayState)
	{
		this.parent = parent;
	}

	/** The state it's in. */
	public var currentState(get, never):String;
	function get_currentState():String
	{
		if(isGameOver()) return GameOver;
		if(isCutscene()) return Cutscene;
		if(isCountdown()) return InCountdown;
		return Song;
	}

	public function is(state:String):Bool return currentState == state;

	public function transition(state:String):Bool
	{
		if(state == Cutscene) return enterCutscene();
		if(state == InCountdown) return enterCountdown();
		if(state == Song) return enterSong();
		return state == GameOver && isGameOver();
	}

	public var isGamePaused(get, never):Bool;
	function get_isGamePaused():Bool return parent != null && parent.isGamePaused;

	/**
	 * If the player may pause at all (0.9 Preview 5: Senpai's and Thorns' scripts turn it off for their cutscenes). Off wins over
	 * everything else.
	 */
	public var allowPause:Bool = true;

	/**
	 * If pausing works in a cutscene that isn't one of the queue's (one played the old way).
	 */
	public var forceCutscenePausing:Bool = false;

	/**
	 * If the player may pause now (0.9 Preview 5's rules): not with `allowPause` off, not in the game over or once the song ended
	 * (out of a cutscene), and in a cutscene only if it's one of the queue's or pausing is forced.
	 */
	public var mayPauseGame(get, never):Bool;
	function get_mayPauseGame():Bool
	{
		if(!allowPause) return false;
		var cutscene:Bool = isCutscene();
		if(!cutscene && (isGameOver() || isSongEnding())) return false;
		if(!forceCutscenePausing && cutscene && (parent == null || parent.cutscenePlayer.currentCutscene == null)) return false;
		return true;
	}

	function isSongEnding():Bool return parent != null && (parent.songEndCutscene || @:privateAccess parent.game.endingSong);

	public function enterCutscene():Bool
	{
		if(parent == null || isGameOver()) return false;
		parent.isInCutscene = true;
		return true;
	}

	public function isCutscene():Bool return parent != null && parent.isInCutscene;

	public function enterCountdown():Bool
	{
		if(parent == null || isGameOver()) return false;
		parent.isInCutscene = false;
		return true;
	}

	public function isCountdown():Bool return parent != null && !isCutscene() && parent.isInCountdown;

	public function enterSong():Bool
	{
		if(parent == null || isGameOver()) return false;
		parent.isInCutscene = false;
		return true;
	}

	public function isSong():Bool return currentState == Song;

	// (the game over is the engine's: it opens when the health runs out)
	public function enterGameOver():Bool return isGameOver();
	public function isGameOver():Bool return parent != null && parent.isGameOverState;
}
