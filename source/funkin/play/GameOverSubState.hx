package funkin.play;

import flixel.FlxBasic;
import flixel.FlxObject;
import objects.Character;
import substates.GameOverSubstate;

/**
 * The game over as V-Slice scripts know it. The game over itself is the engine's (`substates.GameOverSubstate`),
 * what scripts set here goes to it: the suffixes are how V-Slice picks the sounds of each character ("-pixel", "-pico"...).
 */
@:access(substates.GameOverSubstate)
class GameOverSubState
{
	static var facade:GameOverSubState = null;

	/**
	 * The game over that's on the screen, null when there's none.
	 */
	public static var instance(get, never):GameOverSubState;
	static function get_instance():GameOverSubState
	{
		var real:GameOverSubstate = GameOverSubstate.instance;
		if(real == null || !real.exists)
		{
			facade = null;
			return null;
		}
		if(facade == null || facade.real != real)
		{
			facade = new GameOverSubState(real);
			blueballed = true;
		}
		return facade;
	}

	/**
	 * Added to the names of the character's death animations, like on V-Slice ("firstDeath-combust"): the ones the character has
	 * with it are played instead of the regular ones (see `substates.GameOverSubstate.deathAnimation()`).
	 */
	public static var animationSuffix:String = '';

	// What the engine's game over had before a script changed it, to go back to when the script takes its suffix away
	static var defaultLoop:String = null;
	static var defaultEnd:String = null;
	static var defaultDeath:String = null;

	// What the suffixes gave the engine's game over: when it isn't that anymore something else chose it (a stage, a Psych script)
	static var givenLoop:String = null;
	static var givenEnd:String = null;
	static var givenDeath:String = null;

	// What was found for each suffix on this song. A suffix is a plain variable on V-Slice and modules set it on every frame: looking
	// through the folders of every mod each time took 26 ms of each one. The game over itself looks again, see `findSounds()`
	static var found:Map<String, String> = [];

	static function sound(kind:String, suffix:String):String
	{
		var game:states.PlayState = states.PlayState.instance;
		var key:String = kind + '|' + suffix + '|' + backend.Mods.currentModDirectory + '|'
			+ ((game != null && game.boyfriend != null) ? game.boyfriend.curCharacter : '');
		if(found.exists(key)) return found.get(key);

		var own:String = ownerFolder();
		var name:String = switch(kind)
		{
			case 'loop': find('music', s -> ['gameplay/gameover/gameOver$s', 'gameOver$s', '$own/game-over$s/game-over$s'], suffix);
			case 'end': find('music', s -> ['gameplay/gameover/gameOverEnd$s', 'gameOverEnd$s', '$own/game-over$s/game-over$s-end'], suffix);
			case 'start': find('music', s -> ['gameplay/gameover/gameOverStart$s', 'gameOverStart$s', '$own/game-over$s/game-over$s-start'], suffix);
			default: find('sounds', s -> ['gameplay/gameover/fnf_loss_sfx$s', 'fnf_loss_sfx$s', '$own/loss-sfx$s'], suffix);
		}
		found.set(key, name);
		return name;
	}

	// Where 0.9 has the sounds of the player the character is of, Boyfriend's for a character that's nobody's
	static function ownerFolder():String
	{
		var game:states.PlayState = states.PlayState.instance;
		var owner:String = (game != null && game.boyfriend != null)
			? funkin.data.freeplay.player.PlayerRegistry.instance.getCharacterOwnerId(game.boyfriend.curCharacter) : null;
		return 'gameplay/playable-characters/${owner != null ? owner : 'bf'}/game-over';
	}

	// The first of the names that exists with the suffix, which loses its last part until something is found: "-pixel-pico", "-pixel", "".
	// The song's mod's, the game's and, for a suffix a script asked for, another mod's
	static function find(folder:String, names:String->Array<String>, suffix:String):String
	{
		var asked:Bool = suffix.length > 0;
		while(true)
		{
			var list:Array<String> = names(suffix);
			#if MODS_ALLOWED
			if(backend.Mods.currentModDirectory != null && backend.Mods.currentModDirectory.length > 0)
				for (name in list)
					if(backend.PolymodCompat.findFile(backend.Mods.currentModDirectory, '$folder/$name.${backend.Paths.SOUND_EXT}') != null) return name;
			#end
			for (name in list)
				if(backend.Paths.fileExists('$folder/$name.${backend.Paths.SOUND_EXT}', folder == 'music' ? MUSIC : SOUND)) return name;
			if(asked)
				for (name in list)
					if(funkin.assets.Paths.fileThere('$folder/$name.${backend.Paths.SOUND_EXT}')) return name;

			if(suffix.length < 1) return null;

			var parts:Array<String> = suffix.split('-');
			parts.pop();
			suffix = parts.join('-');
		}
	}

	/**
	 * Suffix of the music: "gameOver(suffix)" and "gameOverEnd(suffix)", on V-Slice's folder ("music/gameplay/gameover") or on the music folder
	 * itself, or 0.9's "game-over(suffix)" and "game-over(suffix)-end" of the player the character is of.
	 */
	public static var musicSuffix(default, set):String = '';
	static function set_musicSuffix(value:String):String
	{
		musicSuffix = (value != null) ? value : '';
		findMusic();
		return musicSuffix;
	}

	static function findMusic():Void
	{
		var suffix:String = (musicSuffix != null) ? musicSuffix : '';
		if(defaultLoop == null)
		{
			defaultLoop = GameOverSubstate.loopSoundName;
			defaultEnd = GameOverSubstate.endSoundName;
		}

		var loop:String = sound('loop', suffix);
		var end:String = sound('end', suffix);
		GameOverSubstate.loopSoundName = givenLoop = (loop != null && (suffix.length > 0 || loop.startsWith('gameplay/'))) ? loop : defaultLoop;
		GameOverSubstate.endSoundName = givenEnd = (end != null && (suffix.length > 0 || end.startsWith('gameplay/'))) ? end : defaultEnd;
		// (played once before the loop, like V-Slice's "gameOverStart(suffix)", 0.9's "game-over(suffix)-start")
		var start:String = sound('start', suffix);
		startMusicName = (start != null && (suffix.length > 0 || start.startsWith('gameplay/'))) ? start : null;
	}

	/**
	 * The music played once before the game over's loop, null when it has none (V-Slice's "starting" music).
	 */
	public static var startMusicName:String = null;

	/**
	 * Suffix of the sound of the character dying: "fnf_loss_sfx(suffix)", 0.9's "loss-sfx(suffix)" of the player the character is of.
	 */
	public static var blueBallSuffix(default, set):String = '';
	static function set_blueBallSuffix(value:String):String
	{
		blueBallSuffix = (value != null) ? value : '';
		findDeathSound();
		return blueBallSuffix;
	}

	static function findDeathSound():Void
	{
		var suffix:String = (blueBallSuffix != null) ? blueBallSuffix : '';
		if(defaultDeath == null) defaultDeath = GameOverSubstate.deathSoundName;

		var death:String = sound('death', suffix);
		GameOverSubstate.deathSoundName = givenDeath = (death != null && (suffix.length > 0 || death.startsWith('gameplay/'))) ? death : defaultDeath;
	}

	/**
	 * Called by the engine's game over before it plays one of its sounds. V-Slice looks for each when it's played: the one who died can
	 * be another by then, and a compiled script puts its suffix straight on the variable, the functions above aren't called.
	 * What something else chose for the game over since is left alone (the base game's stages have sounds for deaths of their own).
	 */
	public static function findSounds():Void
	{
		#if HSCRIPT_ALLOWED
		if(!backend.VSliceScripts.active) return;
		found.clear();
		if(givenLoop == null || (GameOverSubstate.loopSoundName == givenLoop && GameOverSubstate.endSoundName == givenEnd)) findMusic();
		// (a script chose the loop itself: it's played from its start)
		else startMusicName = null;
		if(givenDeath == null || GameOverSubstate.deathSoundName == givenDeath) findDeathSound();
		#end
	}

	/**
	 * Forgets what the scripts of the last song set.
	 */
	public static function reset():Void
	{
		if(defaultLoop != null)
		{
			GameOverSubstate.loopSoundName = defaultLoop;
			GameOverSubstate.endSoundName = defaultEnd;
		}
		if(defaultDeath != null) GameOverSubstate.deathSoundName = defaultDeath;
		defaultLoop = defaultEnd = defaultDeath = null;
		startMusicName = null;
		givenLoop = givenEnd = givenDeath = null;

		animationSuffix = '';
		facade = null;
		found.clear();

		// (a mod that replaces the base game's own files gets them used from the start, like on V-Slice)
		musicSuffix = '';
		blueBallSuffix = '';
	}

	public static function playBlueBalledSFX():Void
	{
		findSounds();
		var sound:openfl.media.Sound = GameOverSubstate.deathSound();
		if(sound != null) FlxG.sound.play(sound);
	}

	// ------------------------------------------------------------------------------------------

	var real:GameOverSubstate;

	/**
	 * Stops the player from leaving or retrying, for the characters that have something to show first (the base game's Boyfriend,
	 * on its rare death).
	 */
	public var mustNotExit:Bool = false;

	// If a script made the game over on the screen wait (see `mustNotExit`)
	public static function holdsExit(real:GameOverSubstate):Bool
		return facade != null && facade.real == real && facade.mustNotExit;

	// (the engine went on from the rare death by itself)
	public static function letExit(real:GameOverSubstate):Void
		if(facade != null && facade.real == real) facade.mustNotExit = false;

	public var hasPlayedDeathQuote:Bool = false;

	function new(real:GameOverSubstate)
	{
		this.real = real;
	}

	public var boyfriend(get, never):Character;
	function get_boyfriend():Character return real.boyfriend;

	public var cameraFollowPoint(get, never):FlxObject;
	function get_cameraFollowPoint():FlxObject return real.camFollow;

	// (V-Slice's PlayState, the one scripts know: the plain name is Psych's here, see import.hx. QT Rewired's Boyfriend puts himself back
	// on the stage and has the song start over through it, `needsReset`: that went to Psych's, and the song was left without him)
	public var parentPlayState(get, never):funkin.play.PlayState;
	function get_parentPlayState():funkin.play.PlayState return funkin.play.PlayState.instance;

	public function add(object:FlxBasic):FlxBasic return real.add(object);
	public function remove(object:FlxBasic, splice:Bool = false):FlxBasic return real.remove(object, splice);
	public function insert(position:Int, object:FlxBasic):FlxBasic return real.insert(position, object);

	/**
	 * What's on the game over (V-Slice's is a group): scripts go through it and add their things to it.
	 */
	public var members(get, never):Array<FlxBasic>;
	function get_members():Array<FlxBasic> return real.members;

	/**
	 * Puts what's on the game over in the order of their `zIndex` (V-Slice's, after a script added something behind the character).
	 */
	public function refresh():Void
	{
		real.sort(funkin.util.SortUtil.byZIndex, flixel.util.FlxSort.ASCENDING);
	}

	/**
	 * Puts the camera on the character again (V-Slice's characters call it when their death animation moves them).
	 */
	public function setCameraTarget():Void
	{
		var bf:Character = real.boyfriend;
		if(bf == null || real.camFollow == null) return;
		if(real.vsliceDeath)
		{
			real.lookAtVSliceDeath();
			return;
		}
		var middle = bf.getGraphicMidpoint();
		real.camFollow.setPosition(middle.x + bf.cameraPosition[0], middle.y + bf.cameraPosition[1]);
		middle.put();
		FlxG.camera.follow(real.camFollow, LOCKON, 0.01);
	}

	/**
	 * The zoom the camera goes to, little by little (V-Slice's: its stage's zoom times the character's death zoom). With a character
	 * that isn't V-Slice's it's null until a script sets it: the engine's game over keeps the song's zoom.
	 */
	public var targetCameraZoom(get, set):Float;
	function get_targetCameraZoom():Float return (real.targetCameraZoom != null) ? real.targetCameraZoom : FlxG.camera.zoom;
	function set_targetCameraZoom(value:Float):Float return real.targetCameraZoom = value;

	/**
	 * Closes the game over (V-Slice's scripts close it themselves for deaths of their own).
	 */
	public function close():Void real.close();

	public function startDeathMusic(startingVolume:Float = 1, force:Bool = false):Void
	{
		if(FlxG.sound.music == null || real.isEnding) return;
		if(force || !FlxG.sound.music.playing) real.coolStartDeath(startingVolume);
	}

	// The line the character's script has for whoever died (`getDeathQuote()`), played by the engine's game over
	public function playDeathQuote():Void
	{
		hasPlayedDeathQuote = true;
		real.playDeathQuote();
	}

	/**
	 * If the player died and hasn't left or retried yet (V-Slice's).
	 */
	public static var blueballed:Bool = false;

	/**
	 * The game over's music, while it plays (V-Slice's): the engine's plays it as the game's music.
	 */
	public var gameOverMusic(get, never):FlxSound;
	function get_gameOverMusic():FlxSound return FlxG.sound.music;

	public var isEnding(get, set):Bool;
	function get_isEnding():Bool return real.isEnding;
	function set_isEnding(value:Bool):Bool return real.isEnding = value;

	public var canInput(get, never):Bool;
	function get_canInput():Bool return !real.isEnding;

	public var controls(get, never):Dynamic;
	function get_controls():Dynamic return @:privateAccess real.controls;

	// (the engine's game over plays the death line itself, see playDeathQuote(); there's no button for phones here)
	public var deathQuoteSound:Dynamic = null;
	public var backButton:Dynamic = null;

	/**
	 * Leaves the game over for the menu the song was picked on (V-Slice's, which scripts call for deaths that wait on them:
	 * QT Rewired's saw). Once, with the engine's own BACK.
	 */
	public function goBack():Void
	{
		if(mustNotExit) return;
		blueballed = false;
		real.leaveToMenu();
	}

	public function resetCameraZoom():Void
	{
		var game:states.PlayState = states.PlayState.instance;
		if(game != null) FlxG.camera.zoom = game.defaultCamZoom;
	}

	public function toString():String
	{
		return 'GameOverSubState';
	}
}
