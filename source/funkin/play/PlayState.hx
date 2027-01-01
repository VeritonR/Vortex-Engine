package funkin.play;

import flixel.FlxBasic;
import flixel.FlxObject;
import flixel.tweens.FlxEase.EaseFunction;
import funkin.modding.events.ScriptEvent;
import funkin.play.notes.Strumline;
import funkin.play.song.Song;
import funkin.play.stage.Stage;
import objects.HealthIcon;


/**
 * What V-Slice opens a song with (`targetSong`, `targetDifficulty`, `targetVariation`...): see `PlayState.lastParams`.
 */
typedef PlayStateParams = Dynamic;

/**
 * Psych's PlayState with the names V-Slice gives to things, this is what `PlayState.instance` is for V-Slice scripts.
 * It only exists while a song of a V-Slice mod is being played.
 *
 * The cameras work differently on both: on V-Slice the zoom is `currentCameraZoom * cameraBopMultiplier`, with the multiplier
 * jumping on the beat and going back to 1. Here those two are Psych's `defaultCamZoom` and how far the camera is from it.
 */
@:access(states.PlayState)
class PlayState
{
	public static var instance:PlayState = null;

	/**
	 * The names V-Slice's PlayState has, with the ones of MusicBeatSubState it extends (taken from V-Slice 0.8.7, the ones of flixel's
	 * FlxSubState are added to them by `backend.VSliceScripts`). What scripts ask of `PlayState.instance` that this class doesn't have
	 * is asked of Psych's PlayState, but only by one of these names: Psych's has things V-Slice's doesn't (`strumLineNotes`, `camFollow`,
	 * `scoreTxt`...), that scripts made for both kinds of engines look for to do what they only do on the other kind.
	 */
	public static final VSLICE_MEMBERS:Array<String> = [
		'BACKGROUND_COLOR', 'CONDUCTOR_DRIFT_THRESHOLD', 'MUSIC_EASE_RATIO', 'RESYNC_THRESHOLD', '_conductorInUse', 'addBackButton',
		'addHitbox', 'applyScore', 'assertChartExists', 'backButton', 'beatHit', 'buildDiscordRPCDetails', 'buildDiscordRPCState',
		'camControls', 'camCutouts', 'camCutscene', 'camGame', 'camHUD', 'camPause', 'camSubtitles', 'camTransition',
		'cameraBopIntensity', 'cameraBopMultiplier', 'cameraFollowPoint', 'cameraFollowTween', 'cameraTweensPausedBySubState',
		'cameraZoomRate', 'cameraZoomRateOffset', 'cameraZoomTween', 'cancelAllCameraTweens', 'cancelCameraFollowTween',
		'cancelCameraZoomTween', 'cancelScrollSpeedTweens', 'changeSection', 'close', 'closeSubState', 'comboPopUps', 'conductorInUse',
		'controls', 'create', 'createWatermarkText', 'criticalFailure', 'currentCameraZoom', 'currentChart', 'currentConversation',
		'currentDifficulty', 'currentInstrumental', 'currentSong', 'currentSongLengthMs', 'currentStage', 'currentStageId',
		'currentVariation', 'deathCounter', 'debugKeyShit', 'debugUnbindCameraZoom', 'defaultHUDCameraZoom', 'destroy', 'disableKeys',
		'discordRPCAlbum', 'discordRPCIcon', 'dispatchEvent', 'endSong', 'forEachPausedSound', 'generateSong', 'generatedMusic',
		'ghostNoteMiss', 'goodNoteHit', 'handleCutsceneKeys', 'handleSkippedNotes', 'health', 'healthBar', 'healthBarBG', 'healthLerp',
		'hitbox', 'hudCameraZoomIntensity', 'iconP1', 'iconP2', 'initCallbacks', 'initCameras', 'initCharacters', 'initConsoleHelpers',
		'initDiscord', 'initHealthBar', 'initMinimalMode', 'initNoteHitbox', 'initPauseSprites', 'initPopups', 'initPreciseInputs',
		'initStage', 'initStrumlines', 'initialized', 'inputPressQueue', 'inputReleaseQueue', 'instance', 'instrumentalVolume',
		'isBotPlayMode', 'isChartingMode', 'isExitingViaPauseMenu', 'isGameOverState', 'isGamePaused', 'isInCountdown', 'isInCutscene',
		'isMinimalMode', 'isPlayerDying', 'isPlaytestResults', 'isPracticeMode', 'isSongEnd', 'isSubState', 'justUnpaused', 'lastParams',
		'leftWatermarkText', 'loadStage', 'mayPauseGame', 'mirrorSongData', 'moveToGameOver', 'moveToResultsScreen',
		'musicPausedBySubState', 'needsReset', 'new', 'noteStyle', 'onCloseSubStateComplete', 'onConversationComplete', 'onFocus',
		'onFocusLost', 'onKeyPress', 'onKeyRelease', 'onNoteMiss', 'onOpenSubStateComplete', 'onStrumlineNoteIncoming',
		'openPauseSubState', 'openSubState', 'opponentStrumline', 'opponentVocalsVolume', 'overrideMusic', 'pause', 'pauseButton',
		'pauseCircle', 'pauseMusic', 'performCleanup', 'playbackRate', 'playerStrumline', 'playerVocalsVolume', 'popUpScore',
		'preparePauseUI', 'prevScrollTargets', 'previousCameraFollowPoint', 'previousDifficulty', 'processInputQueue', 'processNotes',
		'processSongEvents', 'refresh', 'regenNoteData', 'reloadAssets', 'resetCamera', 'resetCameraZoom', 'resyncVocals',
		'rightWatermarkText', 'scoreText', 'scrollSpeedTweens', 'shouldSubstatePause', 'skipEndingTransition', 'skipHeldTimer',
		'skipVideoCutscene', 'songEvents', 'songScore', 'soundsPausedBySubState', 'stageZoom', 'startConversation', 'startCountdown',
		'startOutro', 'startSong', 'startTimestamp', 'startingSong', 'stepHit', 'subtitles', 'switchSubState', 'togglePauseButton',
		'tweenCameraToFollowPoint', 'tweenCameraToPosition', 'tweenCameraZoom', 'tweenPauseButtonIn', 'tweenScrollSpeed', 'update',
		'updateHealthBar', 'updateScoreText', 'vocals', 'vwooshTimer', 'zoomIntoResultsScreen'
	];

	/**
	 * What the song being played was opened with, like V-Slice's (`PlayState.lastParams.targetDifficulty`...).
	 */
	public static var lastParams(get, never):Dynamic;
	static function get_lastParams():Dynamic
	{
		if(instance == null) return null;
		return {
			targetSong: instance.currentSong,
			targetDifficulty: instance.currentDifficulty,
			targetVariation: instance.currentVariation,
			targetInstrumental: instance.currentInstrumental,
			practiceMode: instance.isPracticeMode,
			botPlayMode: instance.isBotPlayMode,
			playtestResults: false,
			minimalMode: false,
			startTimestamp: states.PlayState.startOnTime,
			playbackRate: instance.playbackRate,
			overrideMusic: false,
			cameraFollowPoint: null,
			mirrored: false
		};
	}

	/**
	 * Psych's PlayState, for whatever isn't here.
	 */
	public var game(default, null):states.PlayState;

	/**
	 * The stage. Scripts can put another one in its place in the middle of the song (`currentStage = StageRegistry.instance.fetchEntry(id)`),
	 * its script is the one that gets the events of the song from then on.
	 */
	public var currentStage(default, set):Stage;
	function set_currentStage(value:Stage):Stage
	{
		currentStage = value;
		#if HSCRIPT_ALLOWED
		if(value != null && instance == this) backend.VSliceScripts.stageChanged(value);
		#end
		return value;
	}
	public var currentSong:Song;
	/**
	 * The receptors of each side of the chart: Boyfriend's (the notes that are `mustPress`) and the opponent's.
	 */
	public var chartPlayerStrumline(default, null):Strumline;
	public var chartOpponentStrumline(default, null):Strumline;

	/**
	 * What scripts know as the player's and the opponent's receptors: with Play as Opponent, the player's are the ones being played
	 * (the opponent's side of the chart). Mods hide or fade "the opponent's notes" and move "the player's" around for whoever plays
	 * the song, which on V-Slice is always Boyfriend: without this their mechanics hide the notes being played.
	 *
	 * Not while they're told about a note (`noteSides`): what they do then goes by whose note it is (`getMustHitNote()`), and a splash
	 * of their own for a note of Boyfriend's was put on the receptors of the one playing. Nor for a mod that numbers the receptors
	 * like the chart does (see `hxc.HxcRuntime.chartLaneMods`).
	 */
	public var playerStrumline(get, set):Strumline;
	function get_playerStrumline():Strumline
		return sidesSwapped() ? chartOpponentStrumline : chartPlayerStrumline;

	function set_playerStrumline(value:Strumline):Strumline
		return replaceStrumline(value, !sidesSwapped());

	public var opponentStrumline(get, set):Strumline;
	function get_opponentStrumline():Strumline
		return sidesSwapped() ? chartPlayerStrumline : chartOpponentStrumline;

	function set_opponentStrumline(value:Strumline):Strumline
		return replaceStrumline(value, sidesSwapped());

	/** If scripts are being told about a note (one that was hit, missed, held...), or a mod that goes by the chart's sides is asking. */
	public static var noteSides:Bool = false;

	inline function sidesSwapped():Bool
		return !noteSides && game != null && game.playAsOpponent;

	function replaceStrumline(value:Strumline, player:Bool):Strumline
	{
		var previous = player ? chartPlayerStrumline : chartOpponentStrumline;
		if(value == null || value == previous) return previous;
		value.attachToSide(player);
		if(player) chartPlayerStrumline = value;
		else chartOpponentStrumline = value;
		return value;
	}

	public var currentVariation:String = 'default';

	/**
	 * The subtitles of the song (its "songs/(id)/subtitles/song-lyrics.srt") and of the cutscenes scripts give them to. Null with
	 * the Subtitles option off, as on V-Slice.
	 */
	public var subtitles:funkin.play.components.Subtitles = null;

	/**
	 * Gives the song its subtitles when it starts, the ones of its variation if there are some, as V-Slice's `startSong()` does.
	 */
	public function assignSongSubtitles():Void
	{
		if(subtitles == null || currentSong == null) return;
		var file:String = 'songs/${currentSong.id}/subtitles/song-lyrics';
		if(currentVariation != null && currentVariation != 'default') file += '-$currentVariation';
		subtitles.assignSubtitles(file, FlxG.sound.music);
	}

	/**
	 * What the chart being played says about itself: `album`, `difficulty`, `variation`, `stage`, `noteStyle`, `scrollSpeed`, `songName`...
	 * and `characters` with `player`, `opponent` and `girlfriend`.
	 */
	public var currentChart:Dynamic = null;

	// (V-Slice's: a debug key's, the timer of the notes coming in, and the camera its transitions are drawn on, Psych's top one here)
	public var debugUnbindCameraZoom:Bool = false;
	public var vwooshTimer:flixel.util.FlxTimer = new flixel.util.FlxTimer();
	public var camTransition(get, never):FlxCamera;
	function get_camTransition():FlxCamera return game.camOther;
	// (V-Slice's getter, which scripts call themselves: `PlayState.instance.get_currentChart().characters`)
	public function get_currentChart():Dynamic return currentChart;

	/**
	 * The events of the chart, all of them: scripts go through it to know what the song is going to ask for (the characters it
	 * changes to, to have them loaded beforehand).
	 */
	public var songEvents:Array<funkin.data.song.SongData.SongEventData> = [];

	// Images scripts pick for Discord, the engine shows its own
	public var discordRPCAlbum:String = '';
	public var discordRPCIcon:String = '';

	/**
	 * The two lines V-Slice shows on Discord during a song, for scripts that set the presence themselves.
	 */
	public function buildDiscordRPCDetails():String
	{
		if(currentSong != null && currentSong.isDiscordRPCAnonymous()) return 'In Game';
		if(PlayStatePlaylist.isStoryMode) return 'Story Mode: ${PlayStatePlaylist.campaignTitle}';
		if(isChartingMode) return 'Chart Editor [Playtest]';
		if(isPracticeMode) return 'Freeplay [Practice]';
		if(isBotPlayMode) return 'Freeplay [Bot Play]';
		return 'Freeplay';
	}

	public function buildDiscordRPCState():String
	{
		if(currentSong != null && currentSong.isDiscordRPCAnonymous()) return '??? [???]';

		var chart:Dynamic = currentChart;
		var name:String = (chart != null && chart.songName != null) ? Std.string(chart.songName) : '???';
		var difficulty:String = (currentDifficulty != null) ? funkin.util.tools.StringTools.toTitleCase(currentDifficulty.split('-').join(' ')) : '???';
		return '$name [$difficulty]';
	}

	// scripts that take over the end of a dialogue (their own "completeCallback") remove it themselves: "currentConversation = null"
	public var currentConversation(get, set):cutscenes.VSliceConversation;
	function get_currentConversation():cutscenes.VSliceConversation return game.conversation;
	function set_currentConversation(value:cutscenes.VSliceConversation):cutscenes.VSliceConversation
	{
		if(value == null) @:privateAccess game.removeConversation();
		else game.conversation = value;
		return value;
	}
	public var stageZoom:Float = 1;
	public var defaultHUDCameraZoom:Float = 1;
	public var isMinimalMode:Bool = false;

	/**
	 * V-Slice's: the next screen opened over the song pauses it (the music, the voices, timers and tweens), for mods with a pause
	 * menu of their own (VS Fliqpy's cancels the pause and opens its own with this on: the song went on under it).
	 */
	public var shouldSubstatePause:Bool = false;

	/**
	 * V-Slice's: counts a hit's score, health and rating, for scripts that hit notes themselves (VS Fliqpy's own Bot Play). A combo
	 * break resets the combo without counting a miss, like V-Slice. The accuracy goes with it.
	 */
	@:access(states.PlayState)
	public function applyScore(score:Float, daRating:String, healthChange:Float, isComboBreak:Bool):Void
	{
		game.health += healthChange;
		if(isComboBreak) game.combo = 0;
		else game.combo++;
		game.songScore += Std.int(score);

		for (rating in game.ratingsData)
		{
			if(rating.name != daRating) continue;
			rating.hits++;
			game.totalNotesHit += rating.ratingMod;
			game.totalPlayed++;
			// (not the hits: like on V-Slice, scripts count those themselves, `Highscore.tallies.totalNotesHit++`, and each hit counted twice)
			break;
		}
		game.RecalculateRating(false);
	}

	/**
	 * Opens a screen over the song. With `shouldSubstatePause` the song is paused the way the engine's pause menu does it, and it
	 * goes on when the screen is closed.
	 */
	public function openSubState(subState:flixel.FlxSubState):Void
	{
		if(shouldSubstatePause && !game.paused)
		{
			shouldSubstatePause = false;
			// (the engine's PlayState pauses all of that for a screen opened while it's paused, and plays it again when it's closed)
			game.persistentUpdate = false;
			game.paused = true;
		}
		game.openSubState(subState);
	}
	/**
	 * The pause button of the touch controls, as something scripts can look at (V-Slice's on phones): mods skip their cutscenes when
	 * it's touched (`TouchUtil.overlapsComplex(PlayState.instance.pauseButton)`). Null without touch controls; a script can give
	 * another.
	 */
	public var pauseButton(get, set):Dynamic;
	var ownPauseButton:Dynamic = null;
	var pauseButtonSpot:flixel.FlxSprite = null;
	static var pauseArea:flixel.math.FlxRect = new flixel.math.FlxRect();
	function get_pauseButton():Dynamic
	{
		if(ownPauseButton != null) return ownPauseButton;
		if(game == null || game.touchNotes == null) return null;
		if(pauseButtonSpot == null)
		{
			pauseButtonSpot = new flixel.FlxSprite();
			pauseButtonSpot.scrollFactor.set(0, 0);
		}
		if(game.touchNotes.pauseArea(pauseArea))
		{
			pauseButtonSpot.setPosition(pauseArea.x, pauseArea.y);
			pauseButtonSpot.width = pauseArea.width;
			pauseButtonSpot.height = pauseArea.height;
		}
		else pauseButtonSpot.setPosition(-10000, -10000);
		if(game.camOther != null) pauseButtonSpot.cameras = [game.camOther];
		return pauseButtonSpot;
	}
	function set_pauseButton(value:Dynamic):Dynamic return ownPauseButton = value;

	/**
	 * The ratings and combo numbers that pop up.
	 */
	public var comboPopUps(default, null):funkin.play.components.PopUpStuff;

	/**
	 * The voices of the song, both sides as one thing.
	 */
	/**
	 * The song's touch controls (V-Slice's on phones): all of them, the arrows' part and the pause button, which scripts hide.
	 */
	public var camControls(default, null):backend.TouchControls.ScriptTouchPart;
	public var hitbox(default, null):backend.TouchControls.ScriptTouchPart;
	public var pauseCircle(default, null):backend.TouchControls.ScriptTouchPart;

	public var vocals(default, set):funkin.audio.VoicesGroup;
	// (a script giving the song other voices, made with `new VoicesGroup()` or `currentChart.buildVocals()`: they become Psych's)
	function set_vocals(value:funkin.audio.VoicesGroup):funkin.audio.VoicesGroup
	{
		if(value == null) return vocals;
		if(vocals != null && value != vocals) value.giveTo(game);
		return vocals = value;
	}

	// Beats the camera's zooms are moved by (Psych's are on the first beat of each section, until a script or an event sets these)
	public var cameraZoomRateOffset(get, set):Float;
	function get_cameraZoomRateOffset():Float return game.camBopOffset;
	function set_cameraZoomRateOffset(value:Float):Float return game.camBopOffset = value;

	// Set by scripts that pause and resume things themselves, so the game doesn't take the next frame for a pause
	public var justUnpaused:Bool = false;

	/**
	 * Shows or hides the pause button of the touch controls (V-Slice's scripts hide it during their cutscenes).
	 */
	@:access(states.PlayState.touchNotes)
	public function togglePauseButton(visible:Bool = false):Void
	{
		if(game != null && game.touchNotes != null) game.touchNotes.pauseShown = visible;
	}

	public var cameraZoomTween:FlxTween = null;
	public var cameraFollowTween:FlxTween = null;

	public function new(game:states.PlayState)
	{
		this.game = game;
		chartPlayerStrumline = new Strumline(true);
		chartOpponentStrumline = new Strumline(false);
		comboPopUps = new funkin.play.components.PopUpStuff(game);
		vocals = new funkin.audio.VoicesGroup(game);
		camControls = new backend.TouchControls.ScriptTouchPart(game, 'all');
		hitbox = new backend.TouchControls.ScriptTouchPart(game, 'lanes');
		pauseCircle = new backend.TouchControls.ScriptTouchPart(game, 'pause');
		stageZoom = game.defaultCamZoom;
	}

	// ------------------------------------------------------------------------------------------
	// Things with another name
	// ------------------------------------------------------------------------------------------

	public var camGame(get, never):FlxCamera;
	function get_camGame():FlxCamera return game.camGame;

	public var camHUD(get, never):FlxCamera;
	function get_camHUD():FlxCamera return game.camHUD;

	public var camCutscene(get, never):FlxCamera;
	function get_camCutscene():FlxCamera return game.camOther;

	// (scripts put an icon of their own in the place of one: they take the song's off the screen and add theirs)
	public var iconP1(get, set):HealthIcon;
	function get_iconP1():HealthIcon return game.iconP1;
	function set_iconP1(value:HealthIcon):HealthIcon return game.iconP1 = value;

	public var iconP2(get, set):HealthIcon;
	function get_iconP2():HealthIcon return game.iconP2;
	function set_iconP2(value:HealthIcon):HealthIcon return game.iconP2 = value;

	// A compiled mod can remove and destroy the FlxBar it replaces. The Psych
	// group must survive for its background, icon positions and health bounds.
	var initialBar:flixel.ui.FlxBar;
	var barInitialized = false;
	function createCompiledBar():Void
	{
		barInitialized = true;
		var source = game.healthBar;
		separateBar();
		initialBar = new flixel.ui.FlxBar(source.x, source.y, RIGHT_TO_LEFT, //(where the colors start: see objects.Bar.separateBg())
			source.barWidth, source.barHeight, null, "", 0, 2);
		initialBar.createFilledBar(source.leftBar.color, source.rightBar.color);
		initialBar.scrollFactor.set();
		initialBar.cameras = [game.camHUD];
		initialBar.alpha = source.alpha;
		initialBar.visible = source.visible;
		initialBar.value = get_health();
		source.leftBar.visible = source.rightBar.visible = false;
		game.uiGroup.insert(game.uiGroup.members.indexOf(source) + 1, initialBar);
		activeBar = initialBar;
	}

	var lastFillDirection:flixel.ui.FlxBar.FlxBarFillDirection;
	public function syncHealthBar(value:Float):Void
	{
		if(activeBar == null) return;
		var bar = Std.downcast(activeBar, flixel.ui.FlxBar);
		if(bar == null || !bar.exists) return;
		// Flixel only writes the offsets used by the current direction. Clear
		// the old crop before the first update after a script reverses the bar.
		if(bar.fillDirection != lastFillDirection)
		{
			lastFillDirection = bar.fillDirection;
			@:privateAccess bar._filledBarRect.setTo(0, 0, bar.barWidth, bar.barHeight);
			@:privateAccess bar._filledBarPoint.setTo(0, 0);
		}
		bar.value = value;
	}

	var activeBar:Dynamic;
	public var healthBar(get, set):Dynamic;
	function set_healthBar(value:Dynamic):Dynamic
	{
		barInitialized = true;
		if(activeBar != value) lastFillDirection = null;
		return activeBar = value;
	}
	function get_healthBar():Dynamic
	{
		if(barInitialized) return activeBar;
		#if (cpp && scriptable && MODS_ALLOWED)
		// Leave an untouched HUD alone even with global compiled modules installed.
		if(game.healthBar != null && funkin.modding.CppiaScripts.hasActiveClasses())
		{
			createCompiledBar();
			return activeBar;
		}
		#end
		separateBar();
		return game.healthBar;
	}

	/**
	 * The bar and its frame are two sprites on V-Slice (see `objects.Bar.separateBg()`), and they're 7 pixels closer to the edge of the
	 * screen than Psych's: scripts put frames of their own by the size of the screen, around where V-Slice has its bar. Only for the
	 * songs with a script that asks for them, and if nothing moved the bar before.
	 */
	function separateBar():Void
	{
		var bar:objects.Bar = game.healthBar;
		if(bar == null || bar.bgApart) return;

		var downScroll:Bool = ClientPrefs.data.downScroll;
		if(Math.abs(bar.y - FlxG.height * (downScroll ? 0.11 : 0.89)) < 0.01) bar.y = FlxG.height * (downScroll ? 0.1 : 0.9);
		bar.separateBg();
	}

	public var healthBarBG(get, never):FlxSprite;
	function get_healthBarBG():FlxSprite
	{
		if(game.healthBar == null) return null;
		separateBar();
		return game.healthBar.bg;
	}

	public var scoreText(get, never):FlxText;
	var watchScorePosition = false;
	function get_scoreText():FlxText
	{
		watchScorePosition = true;
		return game.scoreTxt;
	}

	public function syncScoreLayout():Void
	{
		if(!watchScorePosition) return;
		var score = game.scoreTxt;
		if(score == null || score.x == 0) return;
		watchScorePosition = false;
		// V-Slice positions a content-sized label. Keep Psych's centered layout
		// until a script moves the default full-width field.
		if(!score.autoSize && score.fieldWidth == FlxG.width && score.alignment == CENTER)
		{
			score.alignment = LEFT;
			score.fieldWidth = 0;
		}
	}

	public var playerVocalsVolume(get, set):Float;
	function get_playerVocalsVolume():Float return vocals.playerVolume;
	function set_playerVocalsVolume(value:Float):Float return vocals.playerVolume = value;

	public var opponentVocalsVolume(get, set):Float;
	function get_opponentVocalsVolume():Float return vocals.opponentVolume;
	function set_opponentVocalsVolume(value:Float):Float return vocals.opponentVolume = value;

	public var conductorInUse(get, never):funkin.Conductor;
	function get_conductorInUse():funkin.Conductor return funkin.Conductor.instance;

	public var controls(get, never):Controls;
	function get_controls():Controls return Controls.instance;

	public var cameraFollowPoint(get, never):FlxObject;
	function get_cameraFollowPoint():FlxObject return game.camFollow;

	// On V-Slice the health is always Boyfriend's (its side of the bar), and scripts draw their own bars and drain it that way. With Play
	// as Opponent (the dad's side online too) the game's own is the one of who's playing, the dad's: scripts get it as Boyfriend's, so
	// a mod's own health bar looks like the engine's (the one playing the dad on the left, their part growing from there) and its drains
	// go by the sides of the chart: what the opponent's notes take from Boyfriend is what the one playing them wins
	public var health(get, set):Float;
	function get_health():Float return game.playAsOpponent ? 2 - game.health : game.health;
	function set_health(value:Float):Float
	{
		game.health = game.playAsOpponent ? 2 - value : value;
		return value;
	}

	public var songScore(get, set):Int;
	function get_songScore():Int return game.songScore;
	function set_songScore(value:Int):Int return game.songScore = value;

	public var isInCutscene(get, set):Bool;
	// (a video in the middle of the song is one too, like on V-Slice: here the song goes on under it, and isn't "in a cutscene")
	function get_isInCutscene():Bool return game.inCutscene || funkin.play.cutscene.VideoCutscene.isPlaying();
	function set_isInCutscene(value:Bool):Bool return game.inCutscene = value;

	/** V-Slice 0.9's states of the song (`gameplayState.enterCutscene()` is `isInCutscene = true`), see GameplayStateMachine. */
	public var gameplayState(get, never):GameplayStateMachine;
	var _gameplayState:GameplayStateMachine = null;
	function get_gameplayState():GameplayStateMachine
	{
		if(_gameplayState == null) _gameplayState = new GameplayStateMachine(this);
		return _gameplayState;
	}

	/**
	 * V-Slice 0.9's player of the song's cutscenes (see `funkin.play.cutscene.CutscenePlayer`): the queues played before the countdown
	 * and after the song (`setAutoPlayQueue(queue, SongState.Starting)`), and others when asked.
	 */
	public var cutscenePlayer(get, never):funkin.play.cutscene.CutscenePlayer;
	var _cutscenePlayer:funkin.play.cutscene.CutscenePlayer = null;
	function get_cutscenePlayer():funkin.play.cutscene.CutscenePlayer
	{
		if(_cutscenePlayer == null) _cutscenePlayer = new funkin.play.cutscene.CutscenePlayer();
		return _cutscenePlayer;
	}

	/**
	 * If the queue of cutscenes of the song's end is playing (the song is `Ending` for 0.9's `songState`).
	 */
	public var songEndCutscene:Bool = false;

	/**
	 * V-Slice 0.9's: a script's own cutscene is playing the old way (its pause menu doesn't open then). Only kept for the scripts here.
	 */
	public var legacyCutscenePlaying:Bool = false;

	/**
	 * Ends the cutscenes the song was playing, when it's left (nothing they'd do then is done).
	 */
	public function endCutscenes():Void
	{
		if(_cutscenePlayer != null) _cutscenePlayer.destroy();
		_cutscenePlayer = null;
		songEndCutscene = false;
	}

	/** V-Slice 0.9's custom events going on in the song (see `funkin.play.event.CustomSongEvent`). */
	public var customEvents:funkin.play.event.CustomSongEvent.CustomEventRunner = new funkin.play.event.CustomSongEvent.CustomEventRunner();

	public var mayPauseGame(get, set):Bool;
	// (0.8's scripts set it; 0.9's read it, and it says what `gameplayState` lets too)
	function get_mayPauseGame():Bool return game.canPause && gameplayState.mayPauseGame;
	function set_mayPauseGame(value:Bool):Bool return game.canPause = value;

	// Psych ignores the keys while the player's character is stunned
	public var disableKeys(get, set):Bool;
	function get_disableKeys():Bool return (game.boyfriend != null && game.boyfriend.stunned);
	function set_disableKeys(value:Bool):Bool
	{
		if(game.boyfriend != null) game.boyfriend.stunned = value;
		return value;
	}

	// (both are variables V-Slice scripts set: a mod that makes the player fail on purpose turns Practice Mode off first)
	public var isBotPlayMode(get, set):Bool;
	function get_isBotPlayMode():Bool return game.cpuControlled;
	function set_isBotPlayMode(value:Bool):Bool
	{
		game.cpuControlled = value;
		if(game.botplayTxt != null) game.botplayTxt.visible = value;
		return value;
	}

	public var isPracticeMode(get, set):Bool;
	function get_isPracticeMode():Bool return game.practiceMode;
	function set_isPracticeMode(value:Bool):Bool return game.practiceMode = value;

	public var startingSong(get, set):Bool;
	function get_startingSong():Bool return game.startingSong;
	function set_startingSong(value:Bool):Bool
	{
		if(value) saidStarted = false;
		else if(game.startingSong) saidStarted = true;
		return game.startingSong = value;
	}

	// (a script said the song had started (`startingSong = false`), but nothing started it yet: see `startSong()`)
	var saidStarted:Bool = false;

	// (a variable scripts set on V-Slice, after a countdown of their own: what they set is what they read from then on)
	public var isInCountdown(get, set):Bool;
	var countdownSetTo:Null<Bool> = null;
	function get_isInCountdown():Bool
	{
		if(!game.startingSong) return false; //(V-Slice's is put back to false when the song starts)
		return (countdownSetTo != null) ? countdownSetTo : game.startedCountdown;
	}
	function set_isInCountdown(value:Bool):Bool
	{
		// (a script that stopped the countdown and says it's in it anyway: like on V-Slice the time goes on from where it is (5 beats before
		// the start, or where the script puts it with `Conductor.instance.update()`) and the song starts when it gets there.
		// Done on the next frame, after the script is done with the countdown)
		if(value && game != null && game.startingSong && !game.startedCountdown)
		{
			var playing:states.PlayState = game;
			FlxG.signals.preUpdate.addOnce(function() if(states.PlayState.instance == playing) playing.startWithoutCountdown());
		}
		return countdownSetTo = value;
	}

	public var isChartingMode(get, never):Bool;
	function get_isChartingMode():Bool return states.PlayState.chartingMode;

	public var isPlayerDying(get, set):Bool;
	public function get_isPlayerDying():Bool return get_isGameOverState();
	public function set_isPlayerDying(value:Bool):Bool return set_isGameOverState(value);

	// If something is open over the song (the pause menu, a mod's own, the game over...): what scripts check to stop what they do
	// on every frame, like on V-Slice
	public var isGamePaused(get, never):Bool;
	function get_isGamePaused():Bool return game.subState != null;

	public var isGameOverState(get, set):Bool;
	public function get_isGameOverState():Bool return game.isDead || Std.isOfType(game.subState, substates.GameOverSubstate);
	public function set_isGameOverState(value:Bool):Bool return game.isDead = value;

	// scripts set it to keep the game from being paused while they show something at the end
	public var isSongEnd(get, set):Bool;
	var songEndSetTo:Null<Bool> = null;
	function get_isSongEnd():Bool return (songEndSetTo != null) ? songEndSetTo : game.endingSong;
	function set_isSongEnd(value:Bool):Bool return songEndSetTo = value;

	public var isPlaytestResults(get, never):Bool;
	function get_isPlaytestResults():Bool return false;

	public var initialized(get, never):Bool;
	function get_initialized():Bool return game.generatedMusic;

	public var currentSongLengthMs(get, never):Float;
	function get_currentSongLengthMs():Float return (FlxG.sound.music != null) ? FlxG.sound.music.length : game.songLength;

	public var instrumentalVolume(get, set):Float;
	function get_instrumentalVolume():Float return (FlxG.sound.music != null) ? FlxG.sound.music.volume : 1;
	function set_instrumentalVolume(value:Float):Float
	{
		if(FlxG.sound.music != null) FlxG.sound.music.volume = value;
		return value;
	}

	// (the health the bar shows, which goes after the real one on V-Slice; here the bar follows it by itself)
	public var healthLerp(get, set):Float;
	function get_healthLerp():Float return get_health();
	function set_healthLerp(value:Float):Float return value;

	public var previousDifficulty(get, never):String;
	function get_previousDifficulty():String return currentDifficulty;

	/**
	 * The note style of the song (`currentChart.noteStyle`), like V-Slice's.
	 */
	public var noteStyle(get, never):funkin.play.notes.notestyle.NoteStyle;
	var _noteStyle:funkin.play.notes.notestyle.NoteStyle = null;
	function get_noteStyle():funkin.play.notes.notestyle.NoteStyle
	{
		if(_noteStyle == null)
		{
			var id:String = (currentChart != null && currentChart.noteStyle != null) ? Std.string(currentChart.noteStyle) : 'funkin';
			_noteStyle = funkin.data.notestyle.NoteStyleRegistry.instance.fetchEntry(id);
			if(_noteStyle == null) _noteStyle = funkin.data.notestyle.NoteStyleRegistry.instance.fetchEntry('funkin');
		}
		return _noteStyle;
	}

	public var playbackRate(get, never):Float;
	function get_playbackRate():Float return game.playbackRate;

	public var currentStageId(get, never):String;
	function get_currentStageId():String return states.PlayState.curStage;

	// (scripts can set it, like V-Slice's: IndieCross sets "hard" for the songs that have one difficulty. What they set is what they read)
	public var currentDifficulty(get, set):String;
	var setDifficulty:String = null;
	function get_currentDifficulty():String
		return (setDifficulty != null) ? setDifficulty : Paths.formatToSongPath(Difficulty.getString(null, false));
	function set_currentDifficulty(value:String):String
		return setDifficulty = value;

	// Cameras V-Slice has for what goes over the HUD, Psych has one for all of it
	public var camPause(get, never):FlxCamera;
	function get_camPause():FlxCamera return game.camOther;

	public var camSubtitles(get, never):FlxCamera;
	function get_camSubtitles():FlxCamera return game.camOther;

	public var camCutouts(get, never):FlxCamera;
	function get_camCutouts():FlxCamera return game.camOther;

	public var deathCounter(get, set):Int;
	function get_deathCounter():Int return states.PlayState.deathCounter;
	function set_deathCounter(value:Int):Int return states.PlayState.deathCounter = value;

	// Where the song starts from, in milliseconds
	public var startTimestamp(get, set):Float;
	function get_startTimestamp():Float return states.PlayState.startOnTime;
	function set_startTimestamp(value:Float):Float return states.PlayState.startOnTime = value;

	public var currentInstrumental:String = '';
	@:allow(backend.VSliceScripts) var loadedInstrumental:String = ''; //(the one the song was started with)
	public var isSubState(get, never):Bool;
	function get_isSubState():Bool return false;

	/**
	 * Scripts set it to play the song again from the start.
	 */
	public var needsReset(get, set):Bool;
	var restarting:Bool = false;
	function get_needsReset():Bool return restarting;
	function set_needsReset(value:Bool):Bool
	{
		if(value && !restarting && instance == this && states.PlayState.instance == game)
		{
			restarting = true;
			// (a script can have put another instrumental first, a mod's "Change Instrumental" on the pause menu)
			#if MODS_ALLOWED
			if(currentInstrumental != loadedInstrumental) backend.PolymodCompat.setInstrumental(states.PlayState.SONG, currentInstrumental);
			#end
			substates.PauseSubState.restartSong(true);
		}
		return value;
	}

	// ------------------------------------------------------------------------------------------
	// Camera
	// ------------------------------------------------------------------------------------------

	public var currentCameraZoom(get, set):Float;
	function get_currentCameraZoom():Float return game.defaultCamZoom;
	function set_currentCameraZoom(value:Float):Float
	{
		// V-Slice puts the camera on this zoom on every frame, before the song too. Psych only goes after it while the song has the camera
		// bopping, so before that (a cutscene setting it) it's put there now
		if(!game.camZooming) FlxG.camera.zoom = value;
		return game.defaultCamZoom = value;
	}

	public var cameraBopMultiplier(get, set):Float;
	function get_cameraBopMultiplier():Float
		return (game.defaultCamZoom != 0) ? FlxG.camera.zoom / game.defaultCamZoom : 1;
	function set_cameraBopMultiplier(value:Float):Float
	{
		FlxG.camera.zoom = game.defaultCamZoom * value;
		return value;
	}

	// How much the camera zooms in on the beat: 1.015 on V-Slice is Psych's regular 0.015
	public var cameraBopIntensity(get, set):Float;
	function get_cameraBopIntensity():Float return 1 + 0.015 * game.camZoomingMult;
	function set_cameraBopIntensity(value:Float):Float
	{
		game.camZoomingMult = (value - 1) / 0.015;
		return value;
	}

	public var hudCameraZoomIntensity(get, set):Float;
	function get_hudCameraZoomIntensity():Float return 0.015 * 2 * game.camZoomingMult;
	function set_hudCameraZoomIntensity(value:Float):Float return value;

	// Beats between each zoom. Psych does it on each section by itself (every 4 beats) or not at all; once a script or an event sets it,
	// it's every that many beats (moved by `cameraZoomRateOffset`), like on V-Slice, any number of them (Psych's "Camera Bop" way)
	public var cameraZoomRate(get, set):Float;
	var zoomRate:Float = 4;
	function get_cameraZoomRate():Float return game.camZooming ? zoomRate : 0;
	function set_cameraZoomRate(value:Float):Float
	{
		game.bopRateSetByScript = true;
		game.camZooming = (value > 0);
		game.bopsOffByScript = (value <= 0);
		if(value > 0)
		{
			zoomRate = value;
			game.camBopEvery = value;
		}
		return value;
	}

	/**
	 * Moves the camera to a position, leaving it there until something else moves it.
	 */
	public function tweenCameraToPosition(?x:Float, ?y:Float, ?duration:Float, ?ease:EaseFunction):Void
	{
		cancelCameraFollowTween();

		var follow:FlxObject = game.camFollow;
		if(x == null) x = follow.x;
		if(y == null) y = follow.y;

		// the song's sections don't get to move it anymore
		game.isCameraOnForcedPos = true;

		follow.setPosition(x, y);
		if(duration == null || duration <= 0)
		{
			FlxG.camera.snapToTarget();
			return;
		}

		// It's the camera itself that gets moved, like on V-Slice: it stops following for as long as the tween lasts.
		// Moving what it follows instead would have the camera chasing it at its own speed, always behind where the song wants it
		var camera:FlxCamera = FlxG.camera;
		camera.target = null;

		var midpoint:FlxPoint = follow.getMidpoint();
		var scrollX:Float = midpoint.x - camera.width * 0.5 + camera.targetOffset.x;
		var scrollY:Float = midpoint.y - camera.height * 0.5 + camera.targetOffset.y;
		midpoint.put();

		// (sped up or slowed down with the song, like on V-Slice: Playback Rate)
		cameraFollowTween = FlxTween.tween(camera.scroll, {x: scrollX, y: scrollY}, duration / Math.max(game.playbackRate, 0.01), {
			ease: (ease != null) ? ease : FlxEase.linear,
			onComplete: function(_)
			{
				cameraFollowTween = null;
				followAgain();
			}
		});
	}

	public function cancelCameraFollowTween():Void
	{
		if(cameraFollowTween != null) cameraFollowTween.cancel();
		cameraFollowTween = null;
		followAgain();
	}

	// The camera goes back to following its point, from where it is
	function followAgain():Void
	{
		if(FlxG.camera.target != null || instance != this || states.PlayState.instance != game || game.camFollow == null) return;
		FlxG.camera.follow(game.camFollow, LOCKON, 0);
	}

	/**
	 * Changes the zoom the camera rests on.
	 *
	 * @param direct 	If false, the zoom is relative to the stage's own instead of an exact value.
	 */
	public function tweenCameraZoom(?zoom:Float, ?duration:Float, ?direct:Bool, ?ease:EaseFunction):Void
	{
		cancelCameraZoomTween();

		if(zoom == null) zoom = 1;
		var target:Float = (direct == true) ? zoom : zoom * stageZoom;

		if(duration == null || duration <= 0)
		{
			game.defaultCamZoom = target;
			FlxG.camera.zoom = target;
			return;
		}
		cameraZoomTween = FlxTween.tween(game, {defaultCamZoom: target}, duration / Math.max(game.playbackRate, 0.01), {
			ease: (ease != null) ? ease : FlxEase.linear,
			onUpdate: function(_)
			{
				// The camera only goes after the zoom it rests on while the song has it bopping, which isn't before its first notes
				// nor once it's over: a cutscene that zooms after the song (Stress Pico Mix) would stay where the song left it
				if(!game.camZooming) FlxG.camera.zoom = game.defaultCamZoom;
			}
		});
	}

	public function cancelCameraZoomTween():Void
	{
		if(cameraZoomTween != null) cameraZoomTween.cancel();
		cameraZoomTween = null;
	}

	public function cancelAllCameraTweens():Void
	{
		cancelCameraFollowTween();
		cancelCameraZoomTween();
	}

	/**
	 * Puts the camera back on who the song says it should be on.
	 */
	public function resetCamera(resetZoom:Bool = true, cancelTweens:Bool = true, snap:Bool = true):Void
	{
		if(cancelTweens) cancelAllCameraTweens();
		if(resetZoom)
		{
			game.defaultCamZoom = stageZoom;
			FlxG.camera.zoom = stageZoom;
		}

		// (V-Slice's goes to the follow point where it is: stage scripts put it somewhere and call this. Taken to who sings first
		// instead, Blazin's camera left the characters out of the screen the whole song)
		game.isCameraOnForcedPos = false;
		FlxG.camera.follow(game.camFollow, LOCKON, FlxG.camera.followLerp);
		FlxG.camera.targetOffset.set();
		if(snap) FlxG.camera.snapToTarget();
	}

	/**
	 * Takes the camera to where its follow point is, over some time: for when a script moved the point itself.
	 */
	public function tweenCameraToFollowPoint(?duration:Float, ?ease:EaseFunction):Void
	{
		tweenCameraToPosition(game.camFollow.x, game.camFollow.y, duration, ease);
	}

	// The zoom of the stage, without the camera's jump on the beat
	public function resetCameraZoom():Void
	{
		if(isMinimalMode) return;

		game.defaultCamZoom = stageZoom;
		FlxG.camera.zoom = stageZoom;
	}

	// Where the camera was looking at when the player died, for the game over to start from
	public var previousCameraFollowPoint:FlxPoint = null;

	public var scrollSpeedTweens:Array<FlxTween> = [];

	// Where the last change of the speed is going: the side (null: the song's, both of them), the speed and its tween
	var scrollSpeedTargets:Array<{side:Strumline, speed:Float, tween:FlxTween}> = [];

	/**
	 * Changes how fast the notes go, on the sides `strumlines` says ("player", "opponent" or V-Slice's "playerStrumline"...; both
	 * without it). They're the chart's sides, also with Play as Opponent. Both at once is the song's own speed, Psych's single one,
	 * unless one of them has its own already.
	 */
	public function tweenScrollSpeed(?speed:Float, ?duration:Float, ?ease:EaseFunction, ?strumlines:Array<String>, ?startSpeed:Float):Void
	{
		// (a change that's cut short gets to its end first, like on V-Slice)
		var unfinished = [for (target in scrollSpeedTargets) if(target.tween != null && !target.tween.finished) target];
		cancelScrollSpeedTweens();
		for (target in unfinished) setSideSpeed(target.side, target.speed);
		if(speed == null) return;

		var sides:Array<Strumline> = [];
		if(strumlines == null || strumlines.length < 1) sides = [chartPlayerStrumline, chartOpponentStrumline];
		else for (name in strumlines)
		{
			var side:Strumline = StringTools.startsWith(name, 'opponent') ? chartOpponentStrumline : chartPlayerStrumline;
			if(!sides.contains(side)) sides.push(side);
		}
		var instant:Bool = (duration == null || duration <= 0);
		if(sides.length > 1 && (instant || !hasSideSpeeds()))
		{
			for (side in sides) if(side != null) side.clearOwnSpeed();
			sides = [null];
		}

		for (side in sides)
		{
			if(instant)
			{
				setSideSpeed(side, speed);
				continue;
			}
			if(startSpeed != null) setSideSpeed(side, startSpeed); //(0.9: the tween starts from there)
			var time:Float = duration / Math.max(game.playbackRate, 0.01);
			var options:TweenOptions = {ease: (ease != null) ? ease : FlxEase.linear};
			var tween:FlxTween = (side == null) ? FlxTween.tween(game, {songSpeed: speed}, time, options) : FlxTween.tween(side, {scrollSpeed: speed}, time, options);
			scrollSpeedTweens.push(tween);
			scrollSpeedTargets.push({side: side, speed: speed, tween: tween});
		}
	}

	function setSideSpeed(side:Strumline, speed:Float):Void
	{
		if(side == null) game.songSpeed = speed;
		else side.scrollSpeed = speed;
	}

	/**
	 * If a side's notes go at a speed of their own, not the song's.
	 */
	public function hasSideSpeeds():Bool
		return (chartPlayerStrumline != null && chartPlayerStrumline.hasOwnSpeed) || (chartOpponentStrumline != null && chartOpponentStrumline.hasOwnSpeed);

	public function cancelScrollSpeedTweens():Void
	{
		for (tween in scrollSpeedTweens)
			if(tween != null) tween.cancel();
		scrollSpeedTweens = [];
		scrollSpeedTargets = [];
	}

	// ------------------------------------------------------------------------------------------
	// Actions
	// ------------------------------------------------------------------------------------------

	// (a stage is one more thing on V-Slice's PlayState, here its sprites are: it's put on and taken off by building and killing it)
	// V-Slice's `NoteSprite` is a sprite, here it's around a note of the engine's: scripts that make their own and add them (VS Vamp's
	// notes of its middle key) put that note on the screen
	static function shownObject(object:Dynamic):Dynamic
	{
		var line = Std.downcast(object, Strumline);
		if(line != null && line.display != null) return line.display;
		var sprite:funkin.play.notes.NoteSprite = Std.downcast(object, funkin.play.notes.NoteSprite);
		return (sprite != null) ? sprite.note : object;
	}

	public function add(object:Dynamic):Dynamic
	{
		object = shownObject(object);
		if(Std.isOfType(object, Stage) || !Std.isOfType(object, FlxBasic)) return object;
		addedByScripts.set(object, true);
		tellReceptorShown(object);
		if(addedByStage != null && !addedByStage.contains(object)) addedByStage.push(object);
		return game.add(object);
	}

	// A receptor a script made that goes on the screen by itself, see `hxc.HxcInterp.ownReceptors`
	inline function tellReceptorShown(object:Dynamic):Void
	{
		#if HSCRIPT_ALLOWED
		var receptor:funkin.play.notes.StrumlineNote = Std.downcast(object, funkin.play.notes.StrumlineNote);
		if(receptor != null && receptor.maker != null) receptor.maker.ownReceptors = true;
		#end
	}

	// What the stage's script puts here (not on the stage itself) while it's told it's made, null the rest of the time
	var addedByStage:Array<FlxBasic> = null;

	/**
	 * Lets the stage's script do something while it's being made. V-Slice tells it that before the stage is on its PlayState, so what
	 * the script puts there itself (`PlayState.instance.add()`, not the stage's `add()`) comes before the stage, characters and all, and
	 * stays behind it unless it's given a layer over the stage's (0). Here the characters are there already and it covered them.
	 */
	@:allow(backend.VSliceScripts)
	function makingStage(work:Void->Void):Void
	{
		addedByStage = [];
		try work() catch(e:Dynamic)
		{
			addedByStage = null;
			throw e;
		}
		var added:Array<FlxBasic> = addedByStage;
		addedByStage = null;

		var behind:Array<{object:FlxBasic, layer:Float, order:Int}> = [];
		for (index => object in added)
		{
			var layer:Null<Float> = layerOf(object);
			if(layer == null) layer = 0;
			if(layer <= 0 && game.members.contains(object)) behind.push({object: object, layer: layer, order: index});
		}
		behind.sort((a, b) -> (a.layer != b.layer) ? ((a.layer < b.layer) ? -1 : 1) : a.order - b.order);
		for (index => entry in behind)
		{
			game.remove(entry.object, true);
			game.insert(index, entry.object);
			behindStage.set(entry.object, true);
		}
	}

	// What `makingStage()` left behind the stage, which goes on there while its layer is the stage's
	var behindStage:haxe.ds.ObjectMap<Dynamic, Bool> = new haxe.ds.ObjectMap();

	// Where the first thing of the stage is on the game (its props and the characters), -1 if there's none
	function stageStart():Int
	{
		for (index => member in game.members)
			if(member != null && isOfStage(member)) return index;
		return -1;
	}

	function isOfStage(object:FlxBasic):Bool
	{
		if(object == game.gfGroup || object == game.dadGroup || object == game.boyfriendGroup) return true;
		if(currentStage != null && currentStage.owns(object)) return true;
		if(addedByScripts.exists(object) || object == game.uiGroup || object == game.comboGroup || object == game.noteGroup
			|| object == game.hudLayerMark || object == game.iconP1 || object == game.iconP2) return false;
		return object.cameras.contains(game.camGame);
	}

	/**
	 * On V-Slice the stage is a single thing on its PlayState, at layer 0, with the characters inside: what a script puts on the world is
	 * all behind it or all in front of it, by its layer. Here the stage's things are the song's own, so this puts each on its side.
	 * Gives where the stage starts, 0 if there's none.
	 */
	function sideWithStage():Int
	{
		var start:Int = stageStart();
		if(start < 0) return 0;

		var behind:Array<FlxBasic> = [];
		var front:Array<FlxBasic> = [];
		for (index => member in game.members)
		{
			if(member == null || !addedByScripts.exists(member) || !member.cameras.contains(game.camGame)) continue;
			if(currentStage != null && currentStage.owns(member)) continue;
			var layer:Float = hudLayerOf(member);
			if(layer < 0 || (layer == 0 && behindStage.exists(member)))
			{
				if(index > start) behind.push(member);
			}
			else if(layer > 0 && index < start) front.push(member);
		}
		for (member in behind)
		{
			game.remove(member, true);
			game.insert(start++, member);
		}
		if(front.length > 0)
		{
			for (member in front) game.remove(member, true);
			var end:Int = 0;
			for (index => member in game.members)
				if(member != null && isOfStage(member)) end = index + 1;
			for (index => member in front) game.insert(end + index, member);
			start -= front.length;
		}
		return start;
	}

	// What scripts put here themselves: `refresh()` puts it in its layer whatever camera it's on (they give it one after adding it,
	// even after refreshing), like V-Slice sorts all of its things. The engine's things of the world are left where they are
	var addedByScripts:haxe.ds.ObjectMap<Dynamic, Bool> = new haxe.ds.ObjectMap();

	public function remove(object:Dynamic, splice:Bool = false):Dynamic
	{
		object = shownObject(object);
		if(initialBar != null && object == initialBar)
		{
			game.uiGroup.remove(initialBar, splice);
			initialBar.cameras = [game.camHUD]; //(like the icons below)
			initialBar = null;
			return object;
		}
		if(Std.isOfType(object, Stage) || !Std.isOfType(object, FlxBasic)) return object;
		// (the health icons are in the group of the HUD here, on V-Slice they're on the PlayState itself,
		// with the HUD's camera as their own: a script that takes one out and adds it again, to have it over a bar it made, had it on
		// the camera of the stage)
		if(game.uiGroup != null && game.uiGroup.members.contains(object))
		{
			var icon:FlxSprite = cast object;
			var cameras:Array<FlxCamera> = icon.cameras;
			game.uiGroup.remove(icon, splice); //(which leaves it with none)
			icon.cameras = (cameras != null && cameras != game.uiGroup.cameras) ? cameras : [game.camHUD];
			return object;
		}
		return game.remove(object, splice);
	}

	public function insert(position:Int, object:Dynamic):Dynamic
	{
		object = shownObject(object);
		if(Std.isOfType(object, Stage) || !Std.isOfType(object, FlxBasic)) return object;
		addedByScripts.set(object, true);
		tellReceptorShown(object);

		// (a place in `members`, where the strumlines are things of their own: it goes before what's there)
		betweenStrumlines.remove(object);
		var list:Array<Dynamic> = get_members();
		if(position >= 0 && position < list.length)
		{
			var there:Dynamic = list[position];
			// V-Slice has the player's strumline and then the opponent's: `insert(members.indexOf(playerStrumline) + 1, thing)` is
			// between them, over the player's notes (a mod's splashes on them). Here both are the one group of the notes: before the
			// first one is under it, between them over it, in the order they were put there, which `members` keeps between the two
			// strumlines like V-Slice's list (a mod puts its health bar there piece by piece, each one a place further: they went under
			// its black background, which covered them)
			var playerAt:Int = list.indexOf(playerStrumline);
			var notesAt:Int = game.members.indexOf(game.noteGroup);
			if(playerAt > -1 && notesAt > -1 && position > playerAt && position <= list.indexOf(opponentStrumline))
			{
				var offset:Int = position - playerAt - 1;
				var at:Int = notesAt + 1;
				if(offset < betweenStrumlines.length) at = game.members.indexOf(betweenStrumlines[offset]);
				else if(betweenStrumlines.length > 0) at = game.members.indexOf(betweenStrumlines[betweenStrumlines.length - 1]) + 1;
				if(at < 0) at = notesAt + 1;
				betweenStrumlines.insert(offset, object);
				return game.insert(at, object);
			}
			if(there == playerStrumline || there == opponentStrumline) there = game.noteGroup;
			var real:Int = game.members.indexOf(there);
			if(real > -1) return game.insert(real, object);
		}
		return game.insert(position, object);
	}

	/**
	 * What's on the screen, in its order. On V-Slice the strumlines are some of it, scripts put things right under them with
	 * `insert(members.indexOf(playerStrumline), thing)`: here both are where the group of the notes is.
	 */
	public var members(get, never):Array<Dynamic>;
	function get_members():Array<Dynamic>
	{
		// (what was put between the strumlines, and is still on the screen)
		var between:Array<FlxBasic> = [for (object in betweenStrumlines) if(game.members.contains(object)) object];
		betweenStrumlines = between;

		var list:Array<Dynamic> = [];
		for (member in game.members)
		{
			if(member != null && member == game.noteGroup)
			{
				list.push(playerStrumline);
				for (object in between) list.push(object);
				list.push(opponentStrumline);
			}
			else if(member == null || !between.contains(member)) list.push(member);
		}
		return list;
	}

	// What scripts put between the two strumlines (`insert()`), in order: it's over the notes, right after their group
	var betweenStrumlines:Array<FlxBasic> = [];

	/**
	 * How much of the screen a wider phone leaves out on V-Slice, where the strumlines are moved for it. None here.
	 */
	public var cutoutSize:Float = 0;

	/**
	 * A rating popping up with no note hit: what scripts show for a hit of their own ("dodged" of a mechanic). V-Slice also shows the
	 * combo with it; here the numbers only come with the hits of notes.
	 */
	public function popUpScore(daRating:String, ?combo:Int):Void
	{
		if(daRating == null || daRating == 'miss') return;
		if(comboPopUps != null) comboPopUps.displayRating(daRating);
	}

	/**
	 * Hits a note the way the player does (scripts do it for notes of keys of their own).
	 */
	public function goodNoteHit(note:Dynamic, ?input:Dynamic):Void
	{
		var real:objects.Note = Std.isOfType(note, funkin.play.notes.NoteSprite) ? cast(note, funkin.play.notes.NoteSprite).note : Std.downcast(note, objects.Note);
		if(real != null) game.goodNoteHit(real);
	}
	/**
	 * Puts what's on the HUD in the order of its layers (`zIndex`), like V-Slice does with everything on its PlayState. Only what has a
	 * layer moves, and only to the places things with a layer take. The stage's own things are left to the stage (see `Stage.refresh()`).
	 *
	 * The icons are inside of the group of the HUD here: when a script gives them a layer they come out of it and are sorted like the rest,
	 * so they can go on top of a health bar of a mod's own.
	 */
	public function refresh():Void
	{
		// (on V-Slice the icons are at layer 850 when nobody gave them one, over its health bar at 800: what a script puts between
		// them, like VS Fliqpy's frame over the bar at 849, needs them out of the group too, or it covered them)
		var between:Bool = false;
		for (member in game.members)
		{
			var layer:Null<Float> = (member != null && member != game.uiGroup) ? layerOf(member) : null;
			if(layer != null && layer > 800 && layer < ICON_LAYER) between = true;
		}
		for (icon in [game.iconP1, game.iconP2])
		{
			if(icon == null || (layerOf(icon) == null && !between) || game.uiGroup == null || !game.uiGroup.members.contains(icon)) continue;

			game.uiGroup.remove(icon, true);
			icon.cameras = [game.camHUD];
			game.add(icon);
		}

		// (each side of the stage on its own: a script's thing of another layer took the place of the stage's background, which went
		// to the next one, in front of the characters. They vanished in the middle of a song)
		var start:Int = sideWithStage();
		sortByLayer(0, start);
		sortByLayer(start, game.members.length);
	}

	function sortByLayer(from:Int, to:Int):Void
	{
		var places:Array<Int> = [];
		var sorted:Array<FlxBasic> = [];
		for (index in from...to)
		{
			var member:FlxBasic = game.members[index];
			if(member == null || hudLayerOf(member) == null || (member.cameras.contains(game.camGame) && !addedByScripts.exists(member))) continue;
			// (what's on the stage is in the stage's group on V-Slice, under all of the HUD: a video on its HUD camera at layer 9999 too)
			if(currentStage != null && currentStage.owns(member)) continue;
			places.push(index);
			sorted.push(member);
		}

		// (stable: what's on the same layer keeps the order it had)
		var order:Map<FlxBasic, Int> = [for (index => member in sorted) member => index];
		sorted.sort(function(a, b)
		{
			var difference:Float = hudLayerOf(a) - hudLayerOf(b);
			if(difference != 0) return (difference < 0) ? -1 : 1;
			return order.get(a) - order.get(b);
		});
		for (index => place in places)
			game.members[place] = sorted[index];
	}

	/**
	 * V-Slice's `sort()` of its PlayState (flixel's, on everything it has): scripts sort it by layer after adding something with one
	 * (`game.sort(SortUtil.byZIndex, FlxSort.ASCENDING)`, My Fully Customizable HUD). On V-Slice the stage is a single thing in there,
	 * its sprites and characters inside: here they're the song's own, and sorting them all by layer put the characters, which have none,
	 * behind the stage's background (they were gone, Whitty's Lo-Fight). So it sorts what `refresh()` sorts, the stage left to itself.
	 */
	public function sort(func:Dynamic, order:Int = -1):Void
	{
		if(func == null) return;
		if(Reflect.compareMethods(func, funkin.util.SortUtil.byZIndex) && order == flixel.util.FlxSort.ASCENDING)
		{
			refresh();
			return;
		}

		var places:Array<Int> = [];
		var sorted:Array<FlxBasic> = [];
		for (index => member in game.members)
		{
			if(member == null || hudLayerOf(member) == null || (member.cameras.contains(game.camGame) && !addedByScripts.exists(member))) continue;
			if(currentStage != null && currentStage.owns(member)) continue;
			places.push(index);
			sorted.push(member);
		}
		var before:Map<FlxBasic, Int> = [for (index => member in sorted) member => index];
		sorted.sort(function(a, b)
		{
			var result:Int = 0;
			try { result = Std.int(func(order, a, b)); } catch(e:Dynamic) {}
			return (result != 0) ? result : before.get(a) - before.get(b);
		});
		for (index => place in places)
			game.members[place] = sorted[index];
	}

	// The layer of something on the HUD. The engine's groups have the ones of what they are on V-Slice (the health bar and its icons,
	// the ratings, the strumlines with their notes), which mods' things go under or over: a video at 300 is under the notes there
	function hudLayerOf(object:FlxBasic):Null<Float>
	{
		var layer:Null<Float> = layerOf(object);
		if(layer != null) return layer;

		if(object == game.iconP1 || object == game.iconP2) return ICON_LAYER;
		if(object == game.uiGroup) return 800;
		if(object == game.comboGroup) return 900;
		if(object == game.noteGroup) return 1000;
		if(object == game.hudLayerMark) return 999.999; //(right before the notes, where the HUD's camera starts drawing on itself again)
		// (V-Slice's flixel gives everything a layer, 0 when nobody set one: what scripts added without one goes under the HUD then,
		// like a health bar's frame under its icons)
		if(addedByScripts.exists(object)) return 0;
		return null;
	}

	static inline final ICON_LAYER:Float = 850; //(V-Slice's icons')

	static function layerOf(object:FlxBasic):Null<Float>
	{
		var value:Dynamic = null;
		#if HSCRIPT_ALLOWED
		value = hxc.HxcRuntime.getValue(object, 'zIndex');
		#else
		try
		{
			value = Reflect.getProperty(object, 'zIndex');
		}
		catch(e:Dynamic) {}
		#end
		return Std.isOfType(value, Float) ? value : null;
	}

	/**
	 * Starts the song right away, with no countdown: V-Slice scripts cancel the countdown and call this.
	 * Psych sets up what a song needs (its receptors, its clock) when the countdown starts, so the countdown is started here
	 * without its ticks, and the song begins on the next frame.
	 */
	public function startSong():Void
	{
		// (V-Slice's starts the song whatever `startingSong` says: scripts that start it themselves set it to false right before.
		// Taken for a song already playing, it never began, and with no countdown either it couldn't even be paused)
		if(saidStarted)
		{
			saidStarted = false;
			game.startingSong = true;
		}
		if(!game.startingSong) return;
		if(game.startedCountdown)
		{
			// (during the countdown, or a script's own: V-Slice starts the song there and then, at its start)
			backend.Conductor.songPosition = backend.Conductor.offset;
			@:privateAccess game.startSong();
			return;
		}

		game.skipCountdown = true;
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.songStartedWhileCreating();
		backend.VSliceScripts.countdownForced = true;
		#end
		game.startCountdown();
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.countdownForced = false;
		#end
	}

	/**
	 * The game over, right now (V-Slice's scripts kill the player themselves with it: a stage's hazard).
	 */
	public function moveToGameOver():Void
	{
		// (V-Slice's goes to the game over whatever the health is. The engine's check only skips the health with "instakill on miss":
		// the health is emptied first. Practice mode still keeps the player alive)
		game.health = 0;
		@:privateAccess game.doDeathCheck(true);
	}

	/**
	 * Opens the pause menu, like pausing does.
	 */
	public function openPauseSubState(?_:Dynamic):Void
	{
		if(game.canPause && !game.paused) @:privateAccess game.openPauseMenu();
	}

	// (V-Slice's: its pause menu's things are made by the menu itself here)
	public function preparePauseUI():Void {}

	/**
	 * What V-Slice does when a note comes on a strumline, for scripts that give a strumline of their own the song's listener
	 * (`strumline.onNoteIncoming.add(PlayState.instance.onStrumlineNoteIncoming)`): the scripts are told about the note.
	 */
	public function onStrumlineNoteIncoming(note:Dynamic):Void
	{
		#if HSCRIPT_ALLOWED
		var sprite:funkin.play.notes.NoteSprite = Std.isOfType(note, funkin.play.notes.NoteSprite) ? note : (Std.isOfType(note, objects.Note) ? funkin.play.notes.NoteSprite.get(note) : null);
		if(sprite != null) backend.VSliceScripts.dispatch(new funkin.modding.events.ScriptEvent.NoteScriptEvent(funkin.modding.events.ScriptEventType.NOTE_INCOMING, sprite, 0, 0, false));
		#end
	}

	public function startCountdown():Void
	{
		game.startCountdown();
	}

	/**
	 * @param rightGoddamnNow 	If the song ends without asking the scripts about it (they're the ones who can stop it to show something first).
	 */
	public function endSong(rightGoddamnNow:Bool = false):Void
	{
		#if HSCRIPT_ALLOWED
		if(rightGoddamnNow) backend.VSliceScripts.skipSongEnd = true;
		#end
		// (ended by a script, for a cutscene: the notes left aren't skipped ones that cost health, like Psych's check has them.
		// SKYREBORN's Tutorial ends the song when Sky is taken out, and that was a game over)
		game.endedByScript = true;
		game.endSong();
	}

	/**
	 * Starts one of the mod's dialogues ("data/dialogue/conversations"), over everything else.
	 * When it ends the song starts, if it was waiting for it.
	 */
	public function startConversation(conversationId:String):Void
	{
		game.inCutscene = true;
		if(game.startConversation(conversationId, onConversationComplete)) return;

		// goes on as if it had been read to the end
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.warn('The dialogue "$conversationId" was not found or could not be read, it was skipped');
		#end
		new FlxTimer().start(0.1, function(_) onConversationComplete());
	}

	// On V-Slice the end of a dialogue only starts the song, a script that shows one when the song ends is the one that ends it
	function onConversationComplete():Void
	{
		if(instance != this || states.PlayState.instance != game) return;

		game.inCutscene = false;
		if(game.startingSong && !game.startedCountdown) game.startCountdown();
	}

	/**
	 * Sends an event to every script, like the game itself does.
	 */
	public function dispatchEvent(event:ScriptEvent, finish:Bool = true):Void
	{
		backend.VSliceScripts.dispatch(event);
		if(finish) event.finish();
	}

	/**
	 * V-Slice 0.9's: how far the notes were moved from the music by the song's offset in beats (an instrumental of a variation that
	 * starts later). Always 0: that offset isn't read yet.
	 */
	public var noteOffsetMs:Float = 0.0;

	public function toString():String
	{
		return 'PlayState';
	}
}
