package states;

import backend.Highscore;
import backend.StageData;
import backend.WeekData;
import backend.Song;
import backend.Rating;

import flixel.FlxBasic;
import flixel.FlxObject;
import flixel.FlxSubState;
import flixel.util.FlxSort;
import flixel.util.FlxStringUtil;
import flixel.util.FlxSave;
import flixel.input.keyboard.FlxKey;
import flixel.animation.FlxAnimationController;
import lime.utils.Assets;
import openfl.utils.Assets as OpenFlAssets;
import openfl.events.KeyboardEvent;
import haxe.Json;

import cutscenes.DialogueBoxPsych;

import states.StoryMenuState;
import states.FreeplayState;
import states.FreeplayStateVslice;
import states.editors.ChartingState;
import states.editors.CharacterEditorState;

import substates.PauseSubState;
import substates.GameOverSubstate;

#if !flash
	import openfl.filters.ShaderFilter;
#end
	import shaders.WiggleEffect;
	import shaders.WiggleEffect.WiggleEffectType;

import shaders.ErrorHandledShader;

import objects.VideoSprite;
import objects.Note.EventNote;
import objects.*;
import states.stages.*;
import states.stages.objects.*;

#if LUA_ALLOWED
import psychlua.*;
#else
import psychlua.LuaUtils;
import psychlua.HScript;
#end

#if HSCRIPT_ALLOWED
import psychlua.HScript.HScriptInfos;
import crowplexus.iris.Iris;
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Printer;
#end

/**
 * This is where all the Gameplay stuff happens and is managed
 *
 * here's some useful tips if you are making a mod in source:
 *
 * If you want to add your stage to the game, copy states/stages/Template.hx,
 * and put your stage code there, then, on PlayState, search for
 * "switch (curStage)", and add your stage to that list.
 *
 * If you want to code Events, you can either code it on a Stage file or on PlayState, if you're doing the latter, search for:
 *
 * "function eventPushed" - Only called *one time* when the game loads, use it for precaching events that use the same assets, no matter the values
 * "function eventPushedUnique" - Called one time per event, use it for precaching events that uses different assets based on its values
 * "function eventEarlyTrigger" - Used for making your event start a few MILLISECONDS earlier
 * "function triggerEvent" - Called when the song hits your event's timestamp, this is probably what you were looking for
**/
class PlayState extends MusicBeatState
{
	public static var STRUM_X = 42;
	public static var STRUM_X_MIDDLESCROLL = -278;

	public static var ratingStuff:Array<Dynamic> = [
		['You Suck!', 0.2], //From 0% to 19%
		['Shit', 0.4], //From 20% to 39%
		['Bad', 0.5], //From 40% to 49%
		['Bruh', 0.6], //From 50% to 59%
		['Meh', 0.69], //From 60% to 68%
		['Nice', 0.7], //69%
		['Good', 0.8], //From 70% to 79%
		['Great', 0.9], //From 80% to 89%
		['Sick!', 1], //From 90% to 99%
		['Perfect!!', 1] //The value on this one isn't used actually, since Perfect is always "1"
	];

	//event variables
	private var isCameraOnForcedPos:Bool = false;

	public var boyfriendMap:Map<String, Character> = new Map<String, Character>();
	public var dadMap:Map<String, Character> = new Map<String, Character>();
	public var gfMap:Map<String, Character> = new Map<String, Character>();

	#if HSCRIPT_ALLOWED
	public var hscriptArray:Array<HScript> = [];
	#end

	public var isVSliceStage:Bool = false; //Stage converted from a V-Slice (Polymod) mod
	var vsliceBoppers:Array<{sprite:FlxSprite, every:Int}> = [];

	// What a V-Slice stage gives to the characters on each of its places: scale, alpha, angle and how much they move with the camera
	var vsliceStagePlaces:Dynamic = null;

	public var BF_X:Float = 770;
	public var BF_Y:Float = 100;
	public var DAD_X:Float = 100;
	public var DAD_Y:Float = 100;
	public var GF_X:Float = 400;
	public var GF_Y:Float = 130;

	public var songSpeedTween:FlxTween;
	public var songSpeed(default, set):Float = 1;
	public var songSpeedType:String = "multiplicative";
	public var noteKillOffset:Float = 350;

	public var playbackRate(default, set):Float = 1;

	public var boyfriendGroup:FlxSpriteGroup;
	public var dadGroup:FlxSpriteGroup;
	public var gfGroup:FlxSpriteGroup;
	public static var curStage:String = '';
	public static var stageUI(default, set):String = "normal";
	public static var uiPrefix:String = "";
	public static var uiPostfix:String = "";
	public static var isPixelStage(get, set):Bool;

	@:noCompletion
	static function set_stageUI(value:String):String
	{
		uiPrefix = uiPostfix = "";
		if (value != "normal")
		{
			uiPrefix = value.split("-pixel")[0].trim();
			if (value == "pixel" || value.endsWith("-pixel")) uiPostfix = "-pixel";
		}
		return stageUI = value;
	}

	@:noCompletion
	static function get_isPixelStage():Bool
		return stageUI == "pixel" || stageUI.endsWith("-pixel");

	// (older versions had it as a variable of its own, which their stage scripts set)
	@:noCompletion
	static function set_isPixelStage(value:Bool):Bool
	{
		if(value != isPixelStage) stageUI = value ? "pixel" : "normal";
		return value;
	}

	public static var SONG:SwagSong = null;

	/**
	 * V-Slice 0.9's "ScrollVelocity" events of the song: a lane for each column of each side ([opponent, player]), which says how
	 * far its notes are from their receptor (see `objects.Note.followStrumNote()`). Null when the song has none.
	 */
	public static var velocityLanes:Array<Array<funkin.play.notes.ScrollVelocityLane>> = null;
	static var velocityLaneList:Array<funkin.play.notes.ScrollVelocityLane> = null; //(each one once, sides and columns share them)
	public static var isStoryMode:Bool = false;
	public static var storyWeek:Int = 0;
	public static var storyPlaylist:Array<String> = [];
	public static var storyDifficulty:Int = 1;

	public var spawnTime:Float = 2000;

	public var inst:FlxSound;
	// (a script that destroys one of them, `vocals.destroy()`, leaves the game with a sound it can't use anymore: it's given an empty
	// one in its place, which the game can still turn up, stop and move like before)
	public var vocals(get, set):FlxSound;
	var _vocals:FlxSound;
	function get_vocals():FlxSound
	{
		if(_vocals != null && backend.SoundLoader.isDestroyed(_vocals)) _vocals = new FlxSound();
		return _vocals;
	}
	function set_vocals(value:FlxSound):FlxSound return _vocals = value;
	public var opponentVocals(get, set):FlxSound;
	var _opponentVocals:FlxSound;
	function get_opponentVocals():FlxSound
	{
		if(_opponentVocals != null && backend.SoundLoader.isDestroyed(_opponentVocals)) _opponentVocals = new FlxSound();
		return _opponentVocals;
	}
	function set_opponentVocals(value:FlxSound):FlxSound return _opponentVocals = value;

	public var dad:Character = null;
	public var gf:Character = null;
	public var boyfriend:Character = null;

	public var notes:FlxTypedGroup<Note>;
	public var unspawnNotes:Array<Note> = [];
	public var eventNotes:Array<EventNote> = [];

	public var camFollow:FlxObject;
	private static var prevCamFollow:FlxObject;

	public var strumLineNotes:FlxTypedGroup<StrumNote> = new objects.StrumGroup();
	public var opponentStrums:FlxTypedGroup<StrumNote> = new objects.StrumGroup();
	public var playerStrums:FlxTypedGroup<StrumNote> = new objects.StrumGroup();
	public var grpNoteSplashes:FlxTypedGroup<NoteSplash> = new FlxTypedGroup<NoteSplash>();
	public var grpHoldCovers:objects.HoldCover.HoldCoverGroup = null; //the sparks on the receptors while a long note is held

	public var camZooming:Bool = false;
	public var camZoomingMult:Float = 1;
	public var camZoomingDecay:Float = 1;
	private var curSong:String = "";

	public var gfSpeed:Int = 1;
	public var health(default, set):Float = 1;
	var visualHealth:Float = 1.0;
	public var combo:Int = 0;

	public var healthBar:Bar;
	public var timeBar:Bar;

	// What older versions' scripts call by its old name: the backgrounds of the bars were sprites of their own (0.6), and the
	// camera was locked on `camFollowPos`, which went after `camFollow` (moving it moved the camera right away)
	public var healthBarBG(get, never):FlxSprite;
	function get_healthBarBG():FlxSprite return (healthBar != null) ? healthBar.bg : null;
	public var timeBarBG(get, never):FlxSprite;
	function get_timeBarBG():FlxSprite return (timeBar != null) ? timeBar.bg : null;
	// (and the maps older versions kept what Lua made in, now all in `variables`: see LegacyCompat.VariablesView)
	public var modchartSprites(get, never):psychlua.LegacyCompat.VariablesView;
	function get_modchartSprites() return legacyMap('', FlxSprite);
	public var modchartTexts(get, never):psychlua.LegacyCompat.VariablesView;
	function get_modchartTexts() return legacyMap('', FlxText);
	public var modchartTweens(get, never):psychlua.LegacyCompat.VariablesView;
	function get_modchartTweens() return legacyMap('tween_');
	public var modchartTimers(get, never):psychlua.LegacyCompat.VariablesView;
	function get_modchartTimers() return legacyMap('timer_');
	public var modchartSounds(get, never):psychlua.LegacyCompat.VariablesView;
	function get_modchartSounds() return legacyMap('sound_');
	public var modchartSaves(get, never):psychlua.LegacyCompat.VariablesView;
	function get_modchartSaves() return legacyMap('save_');
	var legacyMaps:Map<String, psychlua.LegacyCompat.VariablesView> = [];
	function legacyMap(prefix:String, ?kind:Class<Dynamic>):psychlua.LegacyCompat.VariablesView
	{
		var key:String = prefix + (kind != null ? Type.getClassName(kind) : '');
		if(!legacyMaps.exists(key)) legacyMaps.set(key, new psychlua.LegacyCompat.VariablesView(this, prefix, kind));
		return legacyMaps.get(key);
	}

	// (0.4 and 0.5: if a control is pressed, by its name in Controls: "NOTE_LEFT_P")
	public function getControl(key:String):Bool
		return Reflect.getProperty(controls, key) == true;

	public var camFollowPos(get, never):psychlua.LegacyCompat.CameraPosition;
	var _camFollowPos:psychlua.LegacyCompat.CameraPosition;
	function get_camFollowPos()
	{
		if(_camFollowPos == null) _camFollowPos = new psychlua.LegacyCompat.CameraPosition(this);
		return _camFollowPos;
	}
	var songPercent:Float = 0;

	public var ratingsData:Array<Rating> = Rating.loadDefault();

	// (up to 0.6 the hits of each rating were variables of their own: scripts of then read and set these)
	public var sicks(get, set):Int;
	function get_sicks():Int return ratingHits('sick');
	function set_sicks(value:Int):Int return setRatingHits('sick', value);
	public var goods(get, set):Int;
	function get_goods():Int return ratingHits('good');
	function set_goods(value:Int):Int return setRatingHits('good', value);
	public var bads(get, set):Int;
	function get_bads():Int return ratingHits('bad');
	function set_bads(value:Int):Int return setRatingHits('bad', value);
	public var shits(get, set):Int;
	function get_shits():Int return ratingHits('shit');
	function set_shits(value:Int):Int return setRatingHits('shit', value);
	function ratingHits(name:String):Int
	{
		for (rating in ratingsData) if(rating.name == name) return rating.hits;
		return 0;
	}
	function setRatingHits(name:String, value:Int):Int
	{
		for (rating in ratingsData) if(rating.name == name) rating.hits = value;
		return value;
	}

	private var generatedMusic:Bool = false;
	public var endingSong:Bool = false;
	public var startingSong:Bool = false;
	private var updateTime:Bool = true;
	public static var changedDifficulty:Bool = false;
	public static var chartingMode:Bool = false;

	//Gameplay settings
	public var healthGain:Float = 1;
	public var healthLoss:Float = 1;
	public var healthDrain:Float = 0;
	public var ghostNotes:Bool = false;
    public var speedMiss:Bool = false;
    private var _previousMisses:Int = 0;
	/**
	 * "Play as Opponent": the one playing hits the opponent's notes, and the player's side plays by itself.
	 *
	 * Nothing of the song changes sides for it. The opponent's notes are still the opponent's (`mustPress` false, on `opponentStrums`,
	 * sung by `dad`, told to scripts as "opponentNoteHit") and the icons and the health bar are where they always are, so everything
	 * a mod's script reads or changes means what it meant when the script was written. What changes is who each side is played by:
	 * see `Note.playable`, `playableStrums` and `playableCharacter`.
	 */
	public var playAsOpponent:Bool = false;

	/**
	 * The receptors of the side that's being played, and the ones of the side that plays by itself.
	 */
	public var playableStrums(get, never):FlxTypedGroup<StrumNote>;
	inline function get_playableStrums():FlxTypedGroup<StrumNote> return playAsOpponent ? opponentStrums : playerStrums;

	public var otherStrums(get, never):FlxTypedGroup<StrumNote>;
	inline function get_otherStrums():FlxTypedGroup<StrumNote> return playAsOpponent ? playerStrums : opponentStrums;

	/**
	 * The character that's being played, and the one that sings by itself.
	 */
	public var playableCharacter(get, never):Character;
	inline function get_playableCharacter():Character return playAsOpponent ? dad : boyfriend;

	public var otherCharacter(get, never):Character;
	inline function get_otherCharacter():Character return playAsOpponent ? boyfriend : dad;

	// The receptor a note goes to, by the side of the song it's on
	function strumOf(note:Note):StrumNote
	{
		var column:Int = Std.int(Math.abs(note.noteData));
		// (an extra character with receptors of its own: see makeExtraStrums())
		if(note.strumOwner != null && note.strumOwner.strums != null && column < note.strumOwner.strums.length)
			return note.strumOwner.strums[column];
		return (note.mustPress ? playerStrums : opponentStrums).members[column];
	}

	// The voice track of whoever is being played, which is the one that goes quiet on a miss
	function playableVoice():FlxSound
		return (playAsOpponent && opponentVocals != null && opponentVocals.length > 0) ? opponentVocals : vocals;

	/**
	 * The keys being pressed, on the screen (the "Keystrokes" option), see objects.Keystrokes.
	 */
	public var keystrokes:objects.Keystrokes = null;
	public var judgementCounter:objects.JudgementCounter = null; //(scripts can hide or move it: "judgementCounter.visible")

	function makeKeystrokes():Void
	{
		// (the WASD layout only has room for 4 keys: other songs get them in a row. "Custom" has a layout for every number of arrows)
		var style:String = (totalColumns == 4 || ClientPrefs.data.keystrokes == 'Custom') ? ClientPrefs.data.keystrokes : 'DFJK';
		keystrokes = new objects.Keystrokes(style, keysArray);
		if (style != 'Custom') //(its keys are already where the player put them on the screen)
		{
			keystrokes.x = 20;
			keystrokes.y = ClientPrefs.data.downScroll ? 20 : FlxG.height - keystrokes.height - 20;
		}
		keystrokes.cameras = [camOverlay];
		overlayGroup.add(keystrokes);
	}

	function updateKeystrokes(elapsed:Float):Void
	{
		if (keystrokes == null) return;
		var pressed:Array<Bool> = [];
		for (i in 0...keysArray.length)
		{
			var held:Bool = !cpuControlled && controls.pressed(keysArray[i]);
			// (botplay: the receptors it lights up)
			if (cpuControlled)
			{
				var strum:StrumNote = playableStrums.members[i];
				held = strum != null && strum.animation.curAnim != null && strum.animation.curAnim.name == 'confirm';
			}
			pressed.push(held);
		}
		keystrokes.setPressed(pressed, elapsed);
	}

	public var showLaneUnderlay:Bool = false;
	public var laneUnderlays:FlxTypedGroup<FlxSprite>;
	/**
	 * How dark the lanes of "Lane Underlay" are, from 0 to 1 (they also fade with the receptors).
	 */
	public var laneUnderlayAlpha:Float = 0.5;

	/**
	 * Online, with "Online: Opponent's View": the other player's receptors where they have them (at the bottom with their
	 * Downscroll) and the dark lanes under them if they use "Lane Underlay". Otherwise like this player's.
	 */
	public var otherDownScroll:Bool = false;
	public var otherLaneUnderlay:Bool = false;
	public var otherLanes:FlxTypedGroup<FlxSprite>;
	/** If the other side's lanes are shown (a V-Slice 0.9 script hides them with `strumline.background.visible = false`). */
	public var showOtherLanes:Bool = true;

	/**
	 * If the notes of that side go down (`mustPress`: the right side's).
	 */
	public function downScrollOf(mustPress:Bool):Bool
		return (mustPress == playAsOpponent) ? otherDownScroll : ClientPrefs.data.downScroll;

	public var guitarHeroSustains:Bool = false;
	public var instakillOnMiss:Bool = false;
	/** "Only Sick" (Gameplay Changers): anything but a Sick is a game over. */
	public var onlySick:Bool = false;
	/** "Random Chart" (Gameplay Changers): the notes of the side being played go to random columns, at the same times. */
	public var randomChart:Bool = false;
	/** "Random Scroll Invert" (Gameplay Changers): every now and then the receptors glide to the other side and the notes come the other way. */
	public var scrollSwap:Bool = false;
	/** "Fade In" / "Fade Out" (Gameplay Changers): the notes being played show up close to the receptors / are gone before getting to them. */
	public var noteFadeIn:Bool = false;
	public var noteFadeOut:Bool = false;
	/** "Random Note Speed" (Gameplay Changers): each note of the side being played comes at a speed of its own, from 0.8 to 1.25 times the song's. */
	public var randomNoteSpeed:Bool = false;

	// Where the receptors are for "Random Scroll Invert": 0 at the top (upscroll), 1 at the bottom; and where they're going
	var scrollSide:Float = 0;
	var scrollTarget:Float = 0;
	static inline var SCROLL_SWAP_TIME:Float = 1.1;
	public var cpuControlled:Bool = false;
	public var practiceMode:Bool = false;
	public var pressMissDamage:Float = 0.05;

	public var botplaySine:Float = 0;
	public var botplayTxt:FlxText;

	// Textos Flutuantes do Nickname
	public var myNameTxt:FlxText;
	public var oppNameTxt:FlxText;

	// ---> ONLINE: KEEPING BOTH SIDES IN STEP <---
	public var multiplayerSynced:Bool = false;
	public var iAmReady:Bool = false;
	// (online: the start is being waited for again, after a script stopped the countdown)
	var onlineResync:Bool = false;
	public var opponentReady:Bool = false;
	public var syncWaitText:FlxText;
	// set while the pause menu is closed because the other player resumed (it isn't told back)
	public var resumedByNetwork:Bool = false;
	// the last health the host told the other player about, and the step it did
	var lastSentHealth:Float = -1;
	var lastHealthStep:Int = -100;
	// if this song is being played online (to know when the connection is lost in the middle of it)
	// (from the start: it can be lost while the song loads)
	var playedOnline:Bool = backend.NetworkManager.inMatch();
	var onlineNotice:FlxText;

	public var iconP1:HealthIcon;
	public var iconP2:HealthIcon;
	public var camHUD:FlxCamera;
	public var camGame:FlxCamera;
	public var camOther:FlxCamera;
	/**
	 * Over every other camera, camOther too: the keystrokes, the judgement counter and the break timer, which stay on the screen when a song hides or moves
	 * the HUD (see `keepOverlayOnTop()`). Pause menus and videos that take the camera on top end up on this one, over them.
	 */
	public var camOverlay:FlxCamera;
	public var overlayGroup:FlxTypedGroup<FlxBasic>;
public var cameraSpeed:Float = 1;
	public var camSus:FlxCamera;
	/**
	 * What the HUD has under the notes, drawn under the long notes' camera (see `backend.HudCamera`). Made to look like `camHUD`.
	 */
	public var camHUDUnder:FlxCamera;
	public var hudLayerMark(default, null):backend.HudCamera.HudLayerMark;

	/**
	 * If the long notes are on their own camera (`camSus`), for the Sustain Wiggle: only while it's on (and fading out after) with
	 * shaders on. Otherwise they're on the HUD's like on Psych, and nothing is drawn twice (see `backend.HudCamera`).
	 */
	public var susCameraInUse(get, never):Bool;
	function get_susCameraInUse():Bool
		return camSus != null && susWiggle != null && ClientPrefs.data.shaders && (sustainWiggle || susWiggle.waveAmplitude > 0.0005);
	var susCameraWasInUse:Null<Bool> = null;

	// The camera of a long note as it comes in
	inline function sustainCamera():FlxCamera return susCameraInUse ? camSus : camHUD;

	// The long notes already on the screen go to the other camera when the Sustain Wiggle is turned on or off (only the ones on the
	// camera the game gave them: a script's own camera stays)
	function moveSustainsToTheirCamera():Void
	{
		var inUse:Bool = susCameraInUse;
		if (susCameraWasInUse == inUse) return;
		susCameraWasInUse = inUse;

		var from:FlxCamera = inUse ? camHUD : camSus;
		var to:FlxCamera = inUse ? camSus : camHUD;
		if (notes != null)
			for (note in notes.members)
			{
				if (note == null || !note.isSustainNote) continue;
				@:privateAccess var own:Array<FlxCamera> = note._cameras;
				if (own != null && own.length == 1 && own[0] == from) note.cameras = [to];
			}
	}
	public var camLanes:FlxCamera; //(under the long notes: the lanes of "Lane Underlay", only when they're on)
    public var susWiggle:WiggleEffect;
	var susWiggleFilter:ShaderFilter;
	var susWiggleFilterOn:Bool = false;
	public var restCountdownTxt:FlxText;
	public var restTimerBar:objects.BreakTimerBar;
	public var restportrait:FlxSprite;
    public var maxRestTime:Float = 0;
    public var isResting:Bool = false;
	public var showBreakTimer:Bool = true;

	public var songScore:Int = 0;
	public var songHits:Int = 0;
	public var songMisses:Int = 0;
	/**
	 * How many notes the whole song has for the player, V-Slice's `Highscore.tallies.totalNotes`: the ones that don't count for the
	 * score aren't there. `scriptedTotalNotes` is if a script changed it (to take from or give to the rank of the song).
	 */
	public var totalPlayerNotes:Int = 0;
	public var scriptedTotalNotes:Bool = false;
	public var scoreTxt:FlxText;
	var timeTxt:FlxText;
	var cachedTimeSeconds:Int = -1;
	var cachedTimeText:String = '';
	var scoreTxtTween:FlxTween;

	public static var campaignScore:Int = 0;

	/**
	 * The title of the week being played on Story Mode, as the menu showed it when it was picked (V-Slice's `campaignTitle`).
	 */
	public static var campaignTitle:String = null;
	public static var campaignMisses:Int = 0;
	public static var seenCutscene:Bool = false;
	public static var deathCounter:Int = 0;

	public var defaultCamZoom:Float = 1.05;

	/**
	 * With Play as Opponent the game's health is the one playing's (the dad's), and scripts get it as Boyfriend's, the way they
	 * were made (a drain when the opponent sings goes the right way: The Basement Show's Reburning). Except when what they mean
	 * is the player's: the health a song starts with (Gorefield's Cryfield starts it at 2 - a dead dad, flipped) and what they
	 * take on a miss (noteMiss, noteMissPress: it healed the dad).
	 */
	/**
	 * Camera filters made from a shader that isn't there are taken off: the camera came out all black with them. Scripts make them
	 * from the shader of one of their sprites, which there's none of with the "Shaders" option off (The Skeleton's grayscale).
	 */
	function dropEmptyShaderFilters():Void
	{
		for (camera in FlxG.cameras.list)
		{
			if(camera == null || camera.filters == null || camera.filters.length < 1) continue;

			var empty:Bool = false;
			for (filter in camera.filters)
			{
				var shaderFilter:openfl.filters.ShaderFilter = Std.downcast(filter, openfl.filters.ShaderFilter);
				if(filter == null || (shaderFilter != null && shaderFilter.shader == null)) empty = true;
			}
			if(!empty) continue;

			camera.filters = [for (filter in camera.filters) if(filter != null && !(Std.isOfType(filter, openfl.filters.ShaderFilter) && cast(filter, openfl.filters.ShaderFilter).shader == null)) filter];
		}
	}

	public function scriptHealthFlipped():Bool
		return playAsOpponent && !healthForPlayer && generatedMusic && !startingSong;
	public var healthForPlayer:Bool = false;
	var stageCamZoom:Float = 1.05; //(the stage's, for "Set Camera Zoom" with no zoom)

	// how big to stretch the pixel art assets
	public static var daPixelZoom:Float = 6;
	private var singAnimations:Array<String> = ['singLEFT', 'singDOWN', 'singUP', 'singRIGHT'];

	public var inCutscene:Bool = false;
	public var skipCountdown:Bool = false;
	var songLength:Float = 0;

	public var boyfriendCameraOffset:Array<Float> = null;
	public var opponentCameraOffset:Array<Float> = null;
	public var girlfriendCameraOffset:Array<Float> = null;

	#if DISCORD_ALLOWED
	// Discord RPC variables
	var storyDifficultyText:String = "";
	var detailsText:String = "";
	var detailsPausedText:String = "";
	#end

	//Achievement shit
	var keysPressed:Array<Int> = [];
	var boyfriendIdleTime:Float = 0.0;
	var boyfriendIdled:Bool = false;

	// Lua shit
	public static var instance:PlayState;
	#if LUA_ALLOWED public var luaArray:Array<FunkinLua> = []; #end

	#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
	private var luaDebugGroup:FlxTypedGroup<psychlua.DebugLuaText>;
	#end
	public var introSoundsSuffix:String = '';

	// Less laggy controls
	private var keysArray:Array<String>;
	var touchNotes:backend.TouchControls.TouchNotes = null; //the touch controls (backend.TouchControls)
	public var songName:String;

	// Callbacks for stages
	public var startCallback:Void->Void = null;
	public var endCallback:Void->Void = null;

	private static var _lastLoadedModDirectory:String = '';
	var restrictPsychScripts:Bool = false;
	public static var nextReloadAll:Bool = false;

	var lastPlayerHitTime:Float = -9999;
	var lastPlayerNoteData:Int = -1;
	var lastPlayerSinger:Character = null;

	var lastOpponentHitTime:Float = -9999;
	var lastOpponentNoteData:Int = -1;
	var lastOpponentSinger:Character = null;
	public var scoreCamera:String = '';

	public var iconBop:Bool = true;
	private var _wasIconBop:Bool = true;
	public var sustainWiggle:Bool = true;
	public var hiddennotes:Bool = false;

	/**
	 * More vocal tracks of a side: V-Slice songs can have several for each (`playerVocals: ["bf", "gf"]`), all played together. VS
	 * Fliqpy's Flippin' Out has Pico's as Boyfriend's second, which its script turns up when he sings (`vocals.getPlayerVoice(1)`).
	 * They follow their side's first track (see followMainVoices()): their volume is theirs.
	 * The ones of the chart's extra characters ("Voices-<tag>.ogg", see objects.ExtraCharacter.voicesOf()) are here too, with their tag.
	 */
	public var extraVocals:Array<{sound:FlxSound, player:Bool, ?tag:String}> = [];

	function loadExtraVoices(songData:SwagSong):Void
	{
		extraVocals = [];
		for (own in ExtraCharacter.voicesOf(songData, [boyfriend.vocalsFile, dad.vocalsFile]))
			addExtraVoice(own.key, own.side == 'player', own.tag);
		for (extra in extraCharacters) loadVoiceOf(extra); //(the ones a script added before)

		#if MODS_ALLOWED
		var audio:Dynamic = (songData != null && songData.needsVoices) ? backend.PolymodCompat.getSongAudio(songData.song) : null;
		if(audio == null) return;
		for (side in [{files: audio.extraPlayerVoices, player: true}, {files: audio.extraOpponentVoices, player: false}])
		{
			if(side.files == null) continue;
			for (file in (side.files:Array<String>)) addExtraVoice(file, side.player);
		}
		#end
	}

	function addExtraVoice(file:String, player:Bool, ?tag:String):Void
	{
		var sound:openfl.media.Sound = null;
		try sound = Paths.returnSound(file, 'songs', true, false) catch(e:Dynamic) {}
		if(sound == null) return;
		var voice:FlxSound = new FlxSound().loadEmbedded(sound);
		#if FLX_PITCH voice.pitch = playbackRate; #end
		FlxG.sound.list.add(voice);
		extraVocals.push({sound: voice, player: player, tag: tag});
		// (scripts: setProperty('pico2Vocals.volume', 0))
		if(tag != null && !variables.exists(tag + 'Vocals')) variables.set(tag + 'Vocals', voice);
	}

	// The vocals of an extra character that isn't in the chart (a script added it): by its tag only, the numbers are the chart's
	function loadVoiceOf(extra:ExtraCharacter):Void
	{
		if(SONG == null || !SONG.needsVoices || SONG.vslice != null) return;
		for (voice in extraVocals) if(voice.tag == extra.tag) return;

		var key:String = ExtraCharacter.voicesKey(SONG.song, extra.tag, 0, [boyfriend.vocalsFile, dad.vocalsFile]);
		if(key != null) addExtraVoice(key, extra.side == 'player', extra.tag);
	}

	function removeVoiceOf(tag:String):Void
	{
		for (voice in extraVocals.copy())
		{
			if(voice.tag != tag) continue;
			extraVocals.remove(voice);
			if(variables.get(tag + 'Vocals') == voice.sound) variables.remove(tag + 'Vocals');
			voice.sound.stop();
			FlxG.sound.list.remove(voice.sound, true);
			voice.sound.destroy();
		}
	}

	// The extra tracks do what their side's first one does: playing, paused (the pause menu, a game over), where it is and how fast
	function followMainVoices():Void
	{
		if(extraVocals.length < 1) return;

		// (an extra character's goes with the instrumental: its side can have no vocals, or shorter ones. Not with another music that
		// took its place, the game over's)
		var music:FlxSound = FlxG.sound.music;
		@:privateAccess var song:Bool = (music != null && inst != null && music._sound != null && music._sound == inst._sound);
		for (extra in extraVocals)
			backend.SoundLoader.followTrack(extra.sound, (extra.tag != null && song) ? music : (extra.player ? vocals : opponentVocals));
	}

	override public function create()
	{
		// State creation runs outside the normal update/draw timers.
		var loadingProfile = #if sys backend.DirectPlay.has('perf') #else false #end;
		var beganLoading = loadingProfile ? haxe.Timer.stamp() : 0.0;
		var lastPart = beganLoading;
		var loadingParts = loadingProfile ? new StringBuf() : null;
		function loadedPart(name:String):Void
		{
			if(!loadingProfile) return;
			var now = haxe.Timer.stamp();
			loadingParts.add(' $name=' + Math.round((now - lastPart) * 1000));
			lastPart = now;
		}
		backend.StepLog.add('Song: being made, mod "' + Mods.currentModDirectory + '"');
		backend.LateImages.start(SONG);
		HealthIcon.vsliceIcons.clear(); //(the song's V-Slice characters put theirs again, see HealthIcon.vsliceIcons)
		#if DISCORD_ALLOWED DiscordClient.scriptPresence = false; #end
		FlxG.signals.preUpdate.add(restoreGuardedHud);
		FlxG.signals.preUpdate.add(followMainVoices);
		scoreCamera = ClientPrefs.data.scoreCamera;
		iconBop = ClientPrefs.data.iconBop;
		_wasIconBop = iconBop;
		sustainWiggle = ClientPrefs.data.sustainWiggle;
		ghostNotes = ClientPrefs.data.ghostNotes;
		showLaneUnderlay = ClientPrefs.data.laneUnderlay;
		laneUnderlayAlpha = ClientPrefs.data.laneUnderlayAlpha;
		// (the touch layout, V-Slice's on phones: Downscroll for the song, see backend.TouchControls.touchLayout())
		if(backend.TouchControls.touchLayout()) backend.TouchControls.forceDownScroll();
		otherDownScroll = ClientPrefs.data.downScroll;
		if (backend.NetworkManager.connected && ClientPrefs.data.opponentView)
		{
			var down:Null<Bool> = backend.NetworkManager.opponentFlag('downscroll');
			if (down != null) otherDownScroll = down;
			otherLaneUnderlay = (backend.NetworkManager.opponentFlag('lane') == true);
		}
		if (ClientPrefs.data.gameplaySettings.exists('healthdrain')) {
            healthDrain = ClientPrefs.data.gameplaySettings.get('healthdrain');
        }
		if (ClientPrefs.data.gameplaySettings.exists('hiddennotes')) {
            hiddennotes = ClientPrefs.data.gameplaySettings.get('hiddennotes');
        }
        if (ClientPrefs.data.gameplaySettings.exists('speedmiss')) {
            speedMiss = ClientPrefs.data.gameplaySettings.get('speedmiss');
        }
		if (ClientPrefs.data.gameplaySettings.exists('playasopponent')) {
            playAsOpponent = ClientPrefs.data.gameplaySettings.get('playasopponent');
        }
		Note.opponentPlay = playAsOpponent; //(before the notes are made: what they are for depends on it)
		
		
		//trace('Playback Rate: ' + playbackRate);
		_lastLoadedModDirectory = Mods.currentModDirectory;
		#if MODS_ALLOWED
		restrictPsychScripts = !ClientPrefs.data.psychScriptsOnVSliceSongs && backend.PolymodCompat.isPolymod(_lastLoadedModDirectory);
		#end
		Paths.clearStoredMemory();
		if(nextReloadAll)
		{
			Paths.clearUnusedMemory();
			Language.reloadPhrases();
		}
		nextReloadAll = false;
		backend.StepLog.add('Song: what the last screen loaded was let go');
		loadedPart('cleanup');
		visualHealth = health;
		startCallback = startCountdown;
		endCallback = endSong;

		// for lua
		instance = this;

		PauseSubState.songName = null; //Reset to default
		playbackRate = ClientPrefs.getGameplaySetting('songspeed');

		// (a song can have more or fewer than 4 arrows per side, see backend.ExtraKeys)
		backend.ExtraKeys.setKeyCount(backend.ExtraKeys.countOf(SONG));
		#if sys
		// (tests: "--keycount=5", the song is played with that many arrows, see backend.DirectPlay)
		if(backend.DirectPlay.has('keycount')) backend.ExtraKeys.setKeyCount(Std.parseInt(backend.DirectPlay.option('keycount')));
		#end
		totalColumns = backend.ExtraKeys.keyCount;
		keysArray = backend.ExtraKeys.actions();

		if(FlxG.sound.music != null)
			FlxG.sound.music.stop();

		// Gameplay settings
		healthGain = ClientPrefs.getGameplaySetting('healthgain');
		healthLoss = ClientPrefs.getGameplaySetting('healthloss');
		instakillOnMiss = ClientPrefs.getGameplaySetting('instakill');
		onlySick = ClientPrefs.getGameplaySetting('onlysick') == true;
		if(onlySick) instakillOnMiss = true; //(a miss isn't a Sick either)
		randomChart = ClientPrefs.getGameplaySetting('randomchart') == true;
		scrollSwap = ClientPrefs.getGameplaySetting('scrollswap') == true;
		noteFadeIn = ClientPrefs.getGameplaySetting('notefadein') == true;
		noteFadeOut = ClientPrefs.getGameplaySetting('notefadeout') == true;
		randomNoteSpeed = ClientPrefs.getGameplaySetting('randomspeed') == true;
		scrollSide = scrollTarget = ClientPrefs.data.downScroll ? 1 : 0;
		practiceMode = ClientPrefs.getGameplaySetting('practice');
		cpuControlled = ClientPrefs.getGameplaySetting('botplay');
		guitarHeroSustains = ClientPrefs.data.guitarHeroSustains;

		// var gameCam:FlxCamera = FlxG.camera;
		camGame = initPsychCamera();
		camHUD = new backend.HudCamera();
		camOther = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		camOther.bgColor.alpha = 0;

        if (showLaneUnderlay) makeLaneCamera();

        // (what the HUD has under the notes: under the long notes, which are on a camera of their own)
        camHUDUnder = new FlxCamera();
        camHUDUnder.bgColor.alpha = 0;
        FlxG.cameras.add(camHUDUnder, false);

        camSus = new FlxCamera();
        camSus.bgColor.alpha = 0;
        FlxG.cameras.add(camSus, false);

        susWiggle = new WiggleEffect();
        susWiggle.waveAmplitude = 0.07;
		susWiggle.effectType = WiggleEffectType.DREAMY;
        susWiggle.waveFrequency = 0;
        susWiggle.waveSpeed = 0.8;
        
        susWiggleFilter = new ShaderFilter(susWiggle.shader);
        setSusWiggleFilter(ClientPrefs.data.shaders);
        
        FlxG.cameras.add(camHUD, false);
		FlxG.cameras.add(camOther, false);
		camOverlay = new FlxCamera();
		camOverlay.bgColor.alpha = 0;
		FlxG.cameras.add(camOverlay, false);
		backend.GameScaleMode.widen(camGame); //(the Widescreen option)
		backend.GameScaleMode.widenHud([camHUD, camHUDUnder, camSus, camLanes]); //(its HUD too)
		FlxG.signals.gameResized.add(onWideHudResized);
		if(ClientPrefs.data.touchControls != 'Off') touchNotes = new backend.TouchControls.TouchNotes(this);

		persistentUpdate = true;
		persistentDraw = true;

		backend.StepLog.add('Song: cameras made');
		loadedPart('setup');
		Conductor.mapBPMChanges(SONG);
		Conductor.bpm = SONG.bpm;

		#if DISCORD_ALLOWED
		// String that contains the mode defined here so it isn't necessary to call changePresence for each mode
		storyDifficultyText = Difficulty.getString();

		if (isStoryMode)
			detailsText = "Story Mode: " + WeekData.getCurrentWeek().weekName;
		else
			detailsText = "Freeplay";

		// String for when the game is paused
		detailsPausedText = "Paused - " + detailsText;
		#end

		GameOverSubstate.resetVariables();
		gameOverDefaults = {characterName: GameOverSubstate.characterName, deathSoundName: GameOverSubstate.deathSoundName,
			loopSoundName: GameOverSubstate.loopSoundName, endSoundName: GameOverSubstate.endSoundName, deathDelay: GameOverSubstate.deathDelay};
		levelAtStart = Paths.currentLevel;
		songName = Paths.formatToSongPath(SONG.song);
		if(SONG.stage == null || SONG.stage.length < 1)
			SONG.stage = StageData.vanillaSongStage(Paths.formatToSongPath(Song.loadedSongName));

		curStage = SONG.stage;

		backend.StepLog.add('Song: reading the stage "$curStage"');
		var stageData:StageFile = StageData.getStageFile(curStage);
		extraStage = stageData;
		defaultCamZoom = stageCamZoom = stageData.defaultZoom;

		stageUI = "normal";
		if (stageData.stageUI != null && stageData.stageUI.trim().length > 0)
			stageUI = stageData.stageUI;
		else if (stageData.isPixelStage == true) //Backward compatibility
			stageUI = "pixel";

		BF_X = stageData.boyfriend[0];
		BF_Y = stageData.boyfriend[1];
		GF_X = stageData.girlfriend[0];
		GF_Y = stageData.girlfriend[1];
		DAD_X = stageData.opponent[0];
		DAD_Y = stageData.opponent[1];

		if(stageData.camera_speed != null)
			cameraSpeed = stageData.camera_speed;

		boyfriendCameraOffset = stageData.camera_boyfriend;
		if(boyfriendCameraOffset == null) //Fucks sake should have done it since the start :rolling_eyes:
			boyfriendCameraOffset = [0, 0];

		opponentCameraOffset = stageData.camera_opponent;
		if(opponentCameraOffset == null)
			opponentCameraOffset = [0, 0];

		girlfriendCameraOffset = stageData.camera_girlfriend;
		if(girlfriendCameraOffset == null)
			girlfriendCameraOffset = [0, 0];

		boyfriendGroup = new FlxSpriteGroup(BF_X, BF_Y);
		dadGroup = new FlxSpriteGroup(DAD_X, DAD_Y);
		gfGroup = new FlxSpriteGroup(GF_X, GF_Y);

		// A converted V-Slice stage is built only from its own data, even if it's named like one of these
		isVSliceStage = (stageData.vslice != null);
		if(isVSliceStage && stageData.vslice.characters != null)
		{
			// how much they move with the camera (the girlfriend's is given below, where Psych gives her its own)
			var places:Dynamic = stageData.vslice.characters;
			vsliceStagePlaces = places;
			boyfriendGroup.scrollFactor.set(places.bf.scroll[0], places.bf.scroll[1]);
			dadGroup.scrollFactor.set(places.dad.scroll[0], places.dad.scroll[1]);
		}
		recordingStage = true;
		if(!isVSliceStage)
		switch (curStage)
		{
			case 'stage': new StageWeek1(); 			//Week 1
			case 'spooky': new Spooky();				//Week 2
			case 'philly': new Philly();				//Week 3
			case 'limo': new Limo();					//Week 4
			case 'mall': new Mall();					//Week 5 - Cocoa, Eggnog
			case 'mallEvil': new MallEvil();			//Week 5 - Winter Horrorland
			case 'school': new School();				//Week 6 - Senpai, Roses
			case 'schoolEvil': new SchoolEvil();		//Week 6 - Thorns
			case 'tank': new Tank();					//Week 7 - Ugh, Guns, Stress
			case 'phillyStreets': new PhillyStreets(); 	//Weekend 1 - Darnell, Lit Up, 2Hot
			case 'phillyBlazin': new PhillyBlazin();	//Weekend 1 - Blazin
		}
		recordingStage = false;
		stageClasses = stages.copy();
		if(isPixelStage) introSoundsSuffix = '-pixel';

		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		luaDebugGroup = new FlxTypedGroup<psychlua.DebugLuaText>();
		luaDebugGroup.cameras = [camOther];
		add(luaDebugGroup);
		loadedPart('stage');
		#end

		if (!stageData.hide_girlfriend && SONG.hideGirlfriend != true)
		{
			if(SONG.gfVersion == null || SONG.gfVersion.length < 1) SONG.gfVersion = 'gf'; //Fix for the Chart Editor
			gf = new Character(0, 0, SONG.gfVersion);
			// A V-Slice song whose girlfriend doesn't exist just has none (mods name one that isn't there to have it that way)
			if(SONG.vslice != null && gf.missingCharacter)
			{
				gf.visible = false;
				gf.absent = true;
			}
			startCharacterPos(gf);
			if(isVSliceStage) gfGroup.scrollFactor.set(stageData.vslice.gfScroll[0], stageData.vslice.gfScroll[1]);
			else gfGroup.scrollFactor.set(0.95, 0.95);
			gfGroup.add(gf);
		}

		loadedPart('gf');
		dad = backend.OnlineSkin.makeCharacter('dad', SONG.player2, false); //(online: the skin of the player on this side, if they picked one)
		if(SONG.vslice != null && dad.missingCharacter) dad.absent = true; //(and so do the others)
		startCharacterPos(dad, true);
		dadGroup.add(dad);
		loadedPart('opponent');

		// The player picked on Character Select replaces the chart's one on songs that weren't made for it
		var playerOverride:backend.PlayableCharacters.PlayerOverride = backend.PlayableCharacters.getOverride(SONG);
		var isCustomSkin:Bool = (playerOverride != null);
		var player1ToUse:String = isCustomSkin ? playerOverride.character : SONG.player1;

		var oldModDir_CS = backend.Mods.currentModDirectory;
		if (isCustomSkin && playerOverride.mod != null) backend.Mods.currentModDirectory = playerOverride.mod;

		if (backend.OnlineSkin.forSide('bf') != null) boyfriend = backend.OnlineSkin.makeCharacter('bf', SONG.player1, true);
		else boyfriend = new Character(0, 0, player1ToUse, true);

		backend.Mods.currentModDirectory = oldModDir_CS;

		if(SONG.vslice != null && boyfriend.missingCharacter) boyfriend.absent = true;
		startCharacterPos(boyfriend);
		boyfriendGroup.add(boyfriend);

		createExtraCharacters();
		middleSpread = ClientPrefs.data.middleScroll && autoPlacedStrumlines().length > 0;
		backend.ExtraKeys.setFitScale(strumlinesFitScale()); //(before the notes are made: they take the receptors' size)
		loadedPart('player+extras');
		
		recordingStage = true;
		if(stageData.objects != null && stageData.objects.length > 0)
		{
			var list:Map<String, FlxSprite> = StageData.addObjectsToState(stageData.objects, !stageData.hide_girlfriend ? gfGroup : null, dadGroup, boyfriendGroup, this);
			for (key => spr in list)
				if(!StageData.reservedNames.contains(key))
					variables.set(key, spr);

			if(isVSliceStage) setupVSliceProps(stageData.objects, list);
		}
		else
		{
			add(gfGroup);
			add(dadGroup);
			add(boyfriendGroup);
		}
		recordingStage = false;
		loadedPart('props');
		
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		// "SCRIPTS FOLDER" SCRIPTS
		for (folder in songScriptFolders('scripts/'))
			for (file in FileSystem.readDirectory(folder))
			{
				#if LUA_ALLOWED
				if(file.toLowerCase().endsWith('.lua'))
					new FunkinLua(folder + file);
				#end

				#if HSCRIPT_ALLOWED
				if(file.toLowerCase().endsWith('.hx') && !isVSliceClassScript(folder + file))
					initHScript(folder + file);
				#end
			}
		#end
			
		var camPos:FlxPoint = FlxPoint.get(girlfriendCameraOffset[0], girlfriendCameraOffset[1]);
		if(gf != null)
		{
			camPos.x += gf.getGraphicMidpoint().x + gf.cameraPosition[0];
			camPos.y += gf.getGraphicMidpoint().y + gf.cameraPosition[1];
		}

		// (Psych's rule: an opponent named "gf..." takes Girlfriend's place. V-Slice has none: its songs keep the opponent where the
		// stage puts it, and only the base game's "gf" moves itself there, from its own script. Fruit Ninja's "gf-katana" went up there)
		if(dad.curCharacter.startsWith('gf') && SONG.vslice == null) {
			dad.setPosition(GF_X, GF_Y);
			if(gf != null)
				gf.visible = false;
		}
		
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		// STAGE SCRIPTS
		startStageScripts(curStage);

		// CHARACTER SCRIPTS
		if(gf != null) startCharacterScripts(gf.curCharacter);
		startCharacterScripts(dad.curCharacter);
		startCharacterScripts(boyfriend.curCharacter);
		for (extra in extraCharacters) startCharacterScripts(extra.char.curCharacter);
		#end

		uiGroup = new FlxSpriteGroup();
		loadedPart('scripts');
		comboGroup = new FlxSpriteGroup();
		noteGroup = new FlxTypedGroup<FlxBasic>();
		add(comboGroup);
		add(uiGroup);
		// (from the notes on, the HUD's camera draws on itself again: what's before is on `camHUDUnder`, under the long notes)
		hudLayerMark = new backend.HudCamera.HudLayerMark(Std.downcast(camHUD, backend.HudCamera));
		// (on the HUD's camera, which is where it acts: without one it counted as the game's, and scripts that sort the HUD by layer
		// left it out, so what they put under the notes went over the long notes: YOURSELF's cutscene video covered them)
		hudLayerMark.cameras = [camHUD];
		add(hudLayerMark);
		add(noteGroup);

		Conductor.songPosition = -Conductor.crochet * 5 + Conductor.offset;
		var showTime:Bool = (ClientPrefs.data.timeBarType != 'Disabled');
		timeTxt = new FlxText(STRUM_X + (FlxG.width / 2) - 248, 19, 400, "", 32);
		timeTxt.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		timeTxt.scrollFactor.set();
		timeTxt.alpha = 0;
		timeTxt.borderSize = 2;
		timeTxt.visible = updateTime = showTime;
		if(ClientPrefs.data.downScroll) timeTxt.y = FlxG.height - 44;
		if(ClientPrefs.data.timeBarType == 'Song Name') timeTxt.text = SONG.song;

		timeBar = new Bar(0, timeTxt.y + (timeTxt.height / 4), 'timeBar', function() return songPercent, 0, 1);
		timeBar.scrollFactor.set();
		timeBar.screenCenter(X);
		timeBar.alpha = 0;
		timeBar.visible = showTime;
		uiGroup.add(timeBar);
		uiGroup.add(timeTxt);

		noteGroup.add(strumLineNotes);

		if(ClientPrefs.data.timeBarType == 'Song Name')
		{
			timeTxt.size = 24;
			timeTxt.y += 3;
		}

		loadedPart('strumSetup');
		generateSong();

		noteGroup.add(grpNoteSplashes);
		loadedPart('chart+audio');

		camFollow = new FlxObject();
		camFollow.setPosition(camPos.x, camPos.y);
		camPos.put();

		if (prevCamFollow != null)
		{
			camFollow = prevCamFollow;
			prevCamFollow = null;
		}
		add(camFollow);

		FlxG.camera.follow(camFollow, LOCKON, 0);
		FlxG.camera.zoom = defaultCamZoom;
		FlxG.camera.snapToTarget();

		FlxG.worldBounds.set(0, 0, FlxG.width, FlxG.height);
		if(SONG.vslice != null && dad != null)
		{
			// (V-Slice's songs start with the camera already on the opponent, whoever sings first: it isn't seen going there)
			moveCamera(true);
			callOnScripts('onMoveCamera', ['dad']);
			FlxG.camera.snapToTarget();
		}
		else moveCameraSection();

		//healthBar = new Bar(0, FlxG.height * (!ClientPrefs.data.downScroll ? 0.89 : 0.11), 'healthBar', function() return health, 0, 2);
		healthBar = new Bar(0, FlxG.height * (!ClientPrefs.data.downScroll ? 0.89 : 0.11), 'healthBar', function() return playAsOpponent ? 2 - visualHealth : visualHealth, 0, 2);
		healthBar.screenCenter(X);
		healthBar.leftToRight = false;
		healthBar.scrollFactor.set();
		healthBar.visible = !ClientPrefs.data.hideHud;
		healthBar.alpha = ClientPrefs.data.healthBarAlpha;
		reloadHealthBarColors();
		uiGroup.add(healthBar);

		var oldModDir_Icon = backend.Mods.currentModDirectory;
		if (isCustomSkin && playerOverride.mod != null) backend.Mods.currentModDirectory = playerOverride.mod;

		if (backend.OnlineSkin.forSide('bf') != null) iconP1 = backend.OnlineSkin.makeIcon('bf', boyfriend.healthIcon, true);
		else iconP1 = new HealthIcon(boyfriend.healthIcon, true);
		backend.Mods.currentModDirectory = oldModDir_Icon;
		iconP1.y = healthBar.y - 75;
		iconP1.visible = !ClientPrefs.data.hideHud;
		iconP1.alpha = ClientPrefs.data.healthBarAlpha;
		iconP1.absent = boyfriend.absent;
		uiGroup.add(iconP1);

		iconP2 = backend.OnlineSkin.makeIcon('dad', dad.healthIcon, false);
		iconP2.y = healthBar.y - 75;
		iconP2.visible = !ClientPrefs.data.hideHud;
		iconP2.alpha = ClientPrefs.data.healthBarAlpha;
		iconP2.absent = dad.absent;
		uiGroup.add(iconP2);

		scoreTxt = new FlxText(0, healthBar.y + 40, FlxG.width, "", 20);
		scoreTxt.setFormat(Paths.font("vcr.ttf"), 20, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		scoreTxt.scrollFactor.set();
		scoreTxt.borderSize = 1.25;
		scoreTxt.visible = !ClientPrefs.data.hideHud;
		uiGroup.add(scoreTxt);

		// Online: the other player's score, misses and accuracy, in the corner of their side
		if (backend.NetworkManager.connected) makeOnlineStats();
		overlayGroup = new FlxTypedGroup<FlxBasic>();
		overlayGroup.cameras = [camOverlay];
		add(overlayGroup);
		// (the Judgement Counter option: how many of each rating, on a side. With the keystrokes: it doesn't bump with the HUD, nor go away with it)
		if (ClientPrefs.data.judgementCounter == 'Left' || ClientPrefs.data.judgementCounter == 'Right')
		{
			judgementCounter = new objects.JudgementCounter(this, ClientPrefs.data.judgementCounter == 'Right');
			judgementCounter.visible = !ClientPrefs.data.hideHud;
			judgementCounter.cameras = [camOverlay];
			overlayGroup.add(judgementCounter);
		}
		if (ClientPrefs.data.keystrokes != null && ClientPrefs.data.keystrokes != 'Off') makeKeystrokes();
		// (tested from the chart editor: the time, BPM, section, beat, step... on the overlay, away from the camera's bumps)
		if (chartingMode && !backend.NetworkManager.connected) overlayGroup.add(new objects.ChartTestInfo(this));

		var startY:Float = ClientPrefs.data.downScroll ? FlxG.height - 250 : 200;
        var playerX:Float = ClientPrefs.data.middleScroll ? FlxG.width / 2 : (playAsOpponent ? FlxG.width * 0.25 : FlxG.width * 0.75); 

        restTimerBar = new objects.BreakTimerBar();
        restTimerBar.antialiasing = ClientPrefs.data.antialiasing;
        restTimerBar.scrollFactor.set();
        restTimerBar.cameras = [camOverlay];
        restTimerBar.alpha = 0;
        overlayGroup.add(restTimerBar);

        restCountdownTxt = new FlxText(0, 0, 400, "", 40);
        restCountdownTxt.setFormat(Paths.font("vcr.ttf"), 40, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        restCountdownTxt.scrollFactor.set();
        restCountdownTxt.borderSize = 2;
        restCountdownTxt.cameras = [camOverlay];
        restCountdownTxt.alpha = 0;
		overlayGroup.add(restCountdownTxt);

		restportrait = new FlxSprite().loadGraphic(Paths.image('InGameSprites/restBar'));
		restportrait.antialiasing = ClientPrefs.data.antialiasing;
		restportrait.scrollFactor.set(0, 0);
		restportrait.cameras = [camOverlay];
        restportrait.alpha = 0;
		overlayGroup.add(restportrait); //(with the rest of the timer: over everything, see camOverlay)
		layoutBreakTimer(playerX, startY);

		showBreakTimer = ClientPrefs.data.breakTimer && !ClientPrefs.data.hideHud; //(part of the HUD: "Hide HUD" hides it too)

		botplayTxt = new FlxText(400, healthBar.y - 90, FlxG.width - 800, Language.getPhrase("AI Gameplay").toUpperCase(), 32);
		botplayTxt.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		botplayTxt.scrollFactor.set();
		botplayTxt.borderSize = 1.25;
		botplayTxt.visible = cpuControlled;
		uiGroup.add(botplayTxt);
		if(ClientPrefs.data.downScroll)
			botplayTxt.y = healthBar.y + 70;

		uiGroup.cameras = [camHUD];
		noteGroup.cameras = [camHUD];

		scoreCamera = ClientPrefs.data.scoreCamera;
				
				if (scoreCamera == 'Game') {
					comboGroup.cameras = [camGame];
				} else {
					comboGroup.cameras = [camHUD];
				}

		startingSong = true;
		loadedPart('hud');

		#if LUA_ALLOWED
		for (notetype in noteTypes)
			startLuasNamed('custom_notetypes/' + notetype + '.lua');
		for (event in eventsPushed)
			startLuasNamed('custom_events/' + event + '.lua');
		#end

		#if HSCRIPT_ALLOWED
		for (notetype in noteTypes)
			startHScriptsNamed('custom_notetypes/' + notetype + '.hx');
		for (event in eventsPushed)
			startHScriptsNamed('custom_events/' + event + '.hx');
		#end
		noteTypes = null;
		eventsPushed = null;

		// SONG SPECIFIC SCRIPTS
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		for (folder in songScriptFolders('data/$songName/'))
			for (file in FileSystem.readDirectory(folder))
			{
				#if LUA_ALLOWED
				if(file.toLowerCase().endsWith('.lua'))
					new FunkinLua(folder + file);
				#end

				#if HSCRIPT_ALLOWED
				if(file.toLowerCase().endsWith('.hx') && !isVSliceClassScript(folder + file))
					initHScript(folder + file);
				#end
			}
		#end

		if(eventNotes.length > 0)
		{
			for (event in eventNotes) event.strumTime -= eventEarlyTrigger(event);
			eventNotes.sort(sortByTime);
		}

		loadedPart('psych');
		#if HSCRIPT_ALLOWED
		// Before the countdown, which is one of the things V-Slice scripts wait for
		backend.VSliceScripts.create();
		#end
		loadedPart('vslice');

		startCallback();
		RecalculateRating(false, false);
		loadedPart('countdown');

		FlxG.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyPress);
		FlxG.stage.addEventListener(KeyboardEvent.KEY_UP, onKeyRelease);
		// "Click Between Frames": the note keys are watched on a thread of their own, for when each press really was
		if (ClientPrefs.data.clickBetweenFrames)
		{
			var watched:Array<Int> = [];
			for (action in keysArray)
			{
				var binds:Array<FlxKey> = ClientPrefs.keyBinds.get(action);
				if (binds != null) for (bind in binds) if (bind != NONE) watched.push(bind);
			}
			backend.ClickBetweenFrames.start(watched);
		}

		//PRECACHING THINGS THAT GET USED FREQUENTLY TO AVOID LAGSPIKES
		if(ClientPrefs.data.hitsoundVolume > 0) Paths.sound('hitsound');
		if(!ClientPrefs.data.ghostTapping) for (i in 1...4) Paths.sound('missnote$i');
		Paths.image('alphabet');

		loadedPart('commonAssets');
		resetRPC();

		recordingStage = true;
		stagesFunc(function(stage:BaseStage) stage.createPost());
		recordingStage = false;
		callOnScripts('onCreatePost');
		
		var splash:NoteSplash = new NoteSplash();
		grpNoteSplashes.add(splash);
		splash.alpha = 0.000001; //cant make it invisible or it won't allow precaching
		splash.onlyToLoad = true;

		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.createDone();
		#end
		loadedPart('scriptsPost');

		super.create();
		// the images of the stages and characters the song changes to later: loaded now (or kept, the loading screen already did), not in the middle of it
		loadedPart('postCreate');
		for (image in LoadingState.takeFutureImages(SONG)) Paths.image(image);
		LoadingState.keepPrepared(SONG);
		Paths.clearUnusedMemory();

		loadedPart('futureImages+gc');
		cacheCountdown();
		cachePopUpScore();
		for (i in 1...4) Paths.image('credit_bg$i'); // used by startSongCredits(), avoids a stutter when the song starts
		loadedPart('scoreAssets');
		// the shaders and images of what's here (hidden things too) and of the notes to come, ready for the graphics card now instead of
		// when they're first drawn (see backend.SceneWarmup)
		backend.SceneWarmup.song(this, cast unspawnNotes);
		loadedPart('warmup');
		GameOverSubstate.preload(this); // Only schedule optional image decoding here.

		if(eventNotes.length < 1) checkEventNote();
		loadedPart('gameOver');
		if(loadingProfile) trace('SONG LOAD ms' + loadingParts.toString() + ' total=' + Math.round((lastPart - beganLoading) * 1000));

		// ===============================================
		// ONLINE: THE PLAYERS' NICKNAMES
		// ===============================================
		if (backend.NetworkManager.connected) {
			myNameTxt = new FlxText(0, 0, 0, backend.NetworkManager.myNickname, 28);
			myNameTxt.setFormat(Paths.font("vcr.ttf"), 28, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			add(myNameTxt);

			oppNameTxt = new FlxText(0, 0, 0, backend.NetworkManager.opponentNickname, 28);
			oppNameTxt.setFormat(Paths.font("vcr.ttf"), 28, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			add(oppNameTxt);
		}
	}

	function set_songSpeed(value:Float):Float
	{
		if(generatedMusic)
		{
			var ratio:Float = value / songSpeed; //funny word huh
			if(ratio != 1)
			{
				for (note in notes.members) note.resizeByRatio(ratio);
				for (note in unspawnNotes) if(note != null) note.resizeByRatio(ratio);
			}
		}
		songSpeed = value;
		updateKillOffset();
		// (a side a V-Slice script gave a speed of its own keeps it: see funkin.play.notes.Strumline.scrollSpeed)
		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(generatedMusic && facade != null)
		{
			for (side in [facade.playerStrumline, facade.opponentStrumline])
				if(side != null) side.applyOwnSpeed();
		}
		return value;
	}

	// How long after its time a note is missed. Not before the time there is to hit it late is over ("Safe Frames"): on songs faster
	// than 2.1 it was taken away sooner (100 ms at a speed of 3.5), and a late press that still counted found no note
	function updateKillOffset():Void
		noteKillOffset = Math.max(Math.max(Conductor.stepCrochet, 350 / songSpeed * playbackRate), Conductor.safeZoneOffset);

	function set_playbackRate(value:Float):Float
	{
		#if FLX_PITCH
		if(generatedMusic)
		{
			vocals.pitch = value;
			opponentVocals.pitch = value;
			FlxG.sound.music.pitch = value;

			var ratio:Float = playbackRate / value; //funny word huh
			if(ratio != 1)
			{
				for (note in notes.members) note.resizeByRatio(ratio);
				for (note in unspawnNotes) if(note != null) note.resizeByRatio(ratio);
			}
		}
		playbackRate = value;
		FlxG.animationTimeScale = value;
		Conductor.offset = Reflect.hasField(PlayState.SONG, 'offset') ? (PlayState.SONG.offset / value) : 0;
		Conductor.safeZoneOffset = (ClientPrefs.data.safeFrames / 60) * 1000 * value;
		updateKillOffset();
		#if VIDEOS_ALLOWED
		// (a video played over the song is let go when it ends, and hxvlc 2 empties its bitmap then)
		if(videoCutscene != null && videoCutscene.videoSprite != null && videoCutscene.videoSprite.bitmap != null) videoCutscene.videoSprite.bitmap.rate = value;
		#end
		setOnScripts('playbackRate', playbackRate);
		#else
		playbackRate = 1.0; // ensuring -Crow
		#end
		return playbackRate;
	}

	#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
	public function addTextToDebug(text:String, color:FlxColor) {
		var newText:psychlua.DebugLuaText = luaDebugGroup.recycle(psychlua.DebugLuaText);
		newText.text = text;
		newText.color = color;
		newText.disableTime = 6;
		newText.alpha = 1;
		newText.setPosition(10, 8 - newText.height);

		luaDebugGroup.forEachAlive(function(spr:psychlua.DebugLuaText) {
			spr.y += newText.height + 2;
		});
		luaDebugGroup.add(newText);

		Sys.println(text);
	}
	#end

	public function reloadHealthBarColors() 
    {
        // same colors in both modes: playing as opponent only flips the fill direction (healthBar.leftToRight)
        if (healthBar != null && !healthBar.colorsFromScript) {
            healthBar.setColors(
                FlxColor.fromRGB(dad.healthColorArray[0], dad.healthColorArray[1], dad.healthColorArray[2]),
                FlxColor.fromRGB(boyfriend.healthColorArray[0], boyfriend.healthColorArray[1], boyfriend.healthColorArray[2])
            );
        }
    }

	public function addCharacterToList(newCharacter:String, type:Int) {
		switch(type) {
			case 0:
				if(!boyfriendMap.exists(newCharacter)) {
					var newBoyfriend:Character = new Character(0, 0, newCharacter, true);
					boyfriendMap.set(newCharacter, newBoyfriend);
					boyfriendGroup.add(newBoyfriend);
					startCharacterPos(newBoyfriend);
					newBoyfriend.alpha = 0.00001;
					startCharacterScripts(newBoyfriend.curCharacter);
				}

			case 1:
				if(!dadMap.exists(newCharacter)) {
					var newDad:Character = new Character(0, 0, newCharacter);
					dadMap.set(newCharacter, newDad);
					dadGroup.add(newDad);
					startCharacterPos(newDad, true);
					newDad.alpha = 0.00001;
					startCharacterScripts(newDad.curCharacter);
				}

			case 2:
				if(gf != null && !gfMap.exists(newCharacter)) {
					var newGf:Character = new Character(0, 0, newCharacter);
					newGf.scrollFactor.set(0.95, 0.95);
					gfMap.set(newCharacter, newGf);
					gfGroup.add(newGf);
					startCharacterPos(newGf);
					newGf.alpha = 0.00001;
					startCharacterScripts(newGf.curCharacter);
				}
		}
	}

	function startCharacterScripts(name:String)
	{
		// Lua
		#if LUA_ALLOWED
		var doPush:Bool = false;
		var luaFile:String = 'characters/$name.lua';
		#if MODS_ALLOWED
		var replacePath:String = songScriptPath(luaFile);
		if(FileSystem.exists(replacePath))
		{
			luaFile = replacePath;
			doPush = true;
		}
		else
		{
			luaFile = Paths.getSharedPath(luaFile);
			if(FileSystem.exists(luaFile))
				doPush = true;
		}
		#else
		luaFile = Paths.getSharedPath(luaFile);
		if(Assets.exists(luaFile)) doPush = true;
		#end

		if(doPush)
		{
			for (script in luaArray)
			{
				if(script.scriptName == luaFile)
				{
					doPush = false;
					break;
				}
			}
			if(doPush) new FunkinLua(luaFile);
		}
		#end

		// HScript
		#if HSCRIPT_ALLOWED
		var doPush:Bool = false;
		var scriptFile:String = 'characters/' + name + '.hx';
		#if MODS_ALLOWED
		var replacePath:String = songScriptPath(scriptFile);
		if(FileSystem.exists(replacePath))
		{
			scriptFile = replacePath;
			doPush = true;
		}
		else
		#end
		{
			scriptFile = Paths.getSharedPath(scriptFile);
			if(FileSystem.exists(scriptFile))
				doPush = true;
		}

		if(doPush)
		{
			if(Iris.instances.exists(scriptFile))
				doPush = false;

			if(doPush) initHScript(scriptFile);
		}
		#end
	}

	// (Psych 0.7's took whether to look among the texts too, `getLuaObject('name', true)`: everything is in one place here)
	public function getLuaObject(tag:String, ?text:Bool):Dynamic
		return variables.get(tag);

	function startCharacterPos(char:Character, ?gfCheck:Bool = false) {
		if(isVSliceStage || char.isVSlice)
		{
			positionCharacterByFeet(char);
			return;
		}

		if(gfCheck && char.curCharacter.startsWith('gf')) { //IF DAD IS GIRLFRIEND, HE GOES TO HER POSITION
			char.setPosition(GF_X, GF_Y);
			char.scrollFactor.set(0.95, 0.95);
			char.danceEveryNumBeats = 2;
		}
		char.x += char.positionArray[0];
		char.y += char.positionArray[1];
	}

	// V-Slice places characters by the bottom center of their idle pose instead of their top left corner.
	// Everything here is relative, as the character might already be inside its group
	function positionCharacterByFeet(char:Character)
	{
		var startX:Float = char.x;
		var startY:Float = char.y;
		var boxHeight:Float = char.frameHeight * char.scale.y;

		var feetX:Float = 0;
		var feetY:Float = 0;
		var places:Dynamic = null;
		if(!isVSliceStage)
		{
			// V-Slice character on a Psych stage, which only says where a top left corner goes:
			// use the spot where the feet of the default characters end up at
			if(char == gf || gfMap.get(char.curCharacter) == char)
			{
				feetX = 350;
				feetY = 655;
			}
			else
			{
				feetX = char.isPlayer ? 220 : 235;
				feetY = 785;
			}
			// (the engine's version of one of V-Slice's stages: where V-Slice has it, from the corner this one gives)
			places = (char.isVSlice) ? backend.PolymodCompat.placesOnEngineStage(curStage) : null;
			if(places != null)
			{
				var isGirlfriend:Bool = (char == gf || gfMap.get(char.curCharacter) == char);
				var spot:Array<Float> = isGirlfriend ? places.girlfriend : (char.isPlayer ? places.boyfriend : places.opponent);
				feetX = spot[0] - (isGirlfriend ? GF_X : (char.isPlayer ? BF_X : DAD_X));
				feetY = spot[1] - (isGirlfriend ? GF_Y : (char.isPlayer ? BF_Y : DAD_Y));
			}
		}

		// V-Slice's characters, the same way its own code does it (`Stage.addCharacter()` and `BaseCharacter.setScale()` there):
		// the bottom center of their box goes on the stage's spot. For a texture atlas that's the area of the whole timeline its idle is on
		// and not the feet of its pose, which can be far from there: a stage of another format has nothing made for that, so there
		// the atlases are still placed by their pose, below. See `Character.placedByCorner`
		// (not on the engine's version of one of V-Slice's stages, where the spots are V-Slice's)
		if(char.placedByCorner && (isVSliceStage || !char.isAnimateAtlas || places != null))
		{
			// what the stage gives to who's on that place
			var given:Dynamic = null;
			if(isVSliceStage && vsliceStagePlaces != null)
			{
				var places:Dynamic = vsliceStagePlaces;
				if(char == gf || gfMap.get(char.curCharacter) == char) given = places.gf;
				else given = char.isPlayer ? places.bf : places.dad;
			}
			if(given != null && given.scale != null && given.scale != 1)
			{
				char.setScale(char.getBaseScale() * given.scale);
				char.setPosition(startX, startY);
			}

			char.updateHitbox();
			char.x += feetX - char.width / 2 + char.positionArray[0];
			char.y += feetY - char.height + char.positionArray[1];

			if(given != null)
			{
				if(given.alpha != null && given.alpha != 1) char.alpha = given.alpha;
				if(given.angle != null && given.angle != 0) char.angle = given.angle;
			}

			// (the camera looks at the middle of the box)
			if(char.focusOffset == null) char.focusOffset = FlxPoint.get();
			char.focusOffset.set(char.width / 2, char.height / 2);
			return;
		}

		// texture atlases aren't drawn from their top left corner, so the area their idle pose takes is used instead
		var atlasBounds:flixel.math.FlxRect = #if flxanimate char.getAtlasBounds() #else null #end;
		if(atlasBounds != null)
		{
			char.x += feetX - (atlasBounds.x + atlasBounds.width / 2);
			char.y += feetY - (atlasBounds.y + atlasBounds.height);
			boxHeight = atlasBounds.height;
			atlasBounds.put();

			// that area already had the idle animation's offset in it, which has the part of the character's own offsets
			// V-Slice uses when drawing (see VSliceConvert). Lining the feet up took it away, so it's put back
			if(char.isVSlice)
			{
				char.x += char.positionArray[0] * char.scale.x;
				char.y += char.positionArray[1] * char.scale.y;
			}
		}
		else
		{
			// a scaled sprite grows from the center of its frame, hence the scale on the Y
			char.x += feetX - char.frameWidth / 2;
			char.y += feetY - char.frameHeight * (1 + char.scale.y) / 2;
		}

		if(char.isVSlice) //the character's own offsets, Psych characters have a top left corner position there instead
		{
			// (V-Slice uses them a second time when drawing the character, that part is on its animation offsets: see VSliceConvert)
			char.x += char.positionArray[0];
			char.y += char.positionArray[1];

			// Where the camera looks at when it's on the character: the middle of its box, which goes up from the feet
			// and is moved by those offsets as well. Kept from the character's position, so it goes along if something moves it
			var centerX:Float = startX + feetX + char.positionArray[0];
			var centerY:Float = startY + feetY + char.positionArray[1] - boxHeight / 2;
			if(char.focusOffset == null) char.focusOffset = FlxPoint.get();
			char.focusOffset.set(centerX - char.x, centerY - char.y);
		}
		else if(char.focusOffset != null)
		{
			char.focusOffset.put();
			char.focusOffset = null;
		}
	}

	// Things the stage's object list doesn't cover: blend modes and props that dance to the beat
	function setupVSliceProps(objects:Array<Dynamic>, sprites:Map<String, FlxSprite>)
	{
		for (data in objects)
		{
			if(data.name == null || !sprites.exists(data.name)) continue;

			// (regular sprites, or the props that are texture atlases)
			var sprite:FlxSprite = sprites.get(data.name);
			var prop:funkin.play.stage.StageProp = Std.downcast(sprite, funkin.play.stage.StageProp);
			if(prop == null && !Std.isOfType(sprite, psychlua.ModchartSprite)) continue;

			if(data.blend != null)
			{
				sprite.blend = LuaUtils.blendModeFromString(data.blend);
				// (the blend modes the game can't draw by itself are done by the cameras, like V-Slice's: an "overlay" or "hue" layer over
				// the characters was drawn as a plain picture, VS Vamp's castle all washed in red)
				var plain:psychlua.ModchartSprite = Std.downcast(sprite, psychlua.ModchartSprite);
				if(plain != null) plain.cameraBlends = true;
			}
			if(data.danceEvery != null && data.danceEvery > 0)
			{
				if(prop != null) prop.danceEvery = data.danceEvery;
				vsliceBoppers.push({sprite: sprite, every: Std.int(Math.max(1, Math.round(data.danceEvery)))});
			}
		}
	}

	/**
	 * Changes how often a sprite of a V-Slice stage dances, in beats: 0 for never.
	 */
	public function setPropDanceRate(sprite:FlxSprite, rate:Float):Void
	{
		var prop:funkin.play.stage.StageProp = Std.downcast(sprite, funkin.play.stage.StageProp);
		if(prop != null) prop.danceEvery = rate;

		var every:Int = Std.int(Math.max(1, Math.round(rate)));
		for (bopper in vsliceBoppers)
		{
			if(bopper.sprite != sprite) continue;

			if(rate > 0) bopper.every = every;
			else vsliceBoppers.remove(bopper);
			return;
		}
		if(rate > 0) vsliceBoppers.push({sprite: sprite, every: every});
	}

	function vslicePropsBop(beat:Int)
	{
		for (bopper in vsliceBoppers)
		{
			if(beat % bopper.every != 0) continue;

			var prop:funkin.play.stage.StageProp = Std.downcast(bopper.sprite, funkin.play.stage.StageProp);
			if(prop != null)
			{
				if(prop.shouldBop && prop.danceEvery > 0) prop.dance(true);
				continue;
			}

			var sprite:psychlua.ModchartSprite = cast bopper.sprite;

			// scripts change what a prop dances with by giving it a suffix: "idle-alt"
			var suffix:String = '';
			#if HSCRIPT_ALLOWED
			var given:Dynamic = hxc.HxcRuntime.getExtra(sprite, 'idleSuffix');
			if(given != null) suffix = Std.string(given);
			#end

			var anim:String = 'idle' + suffix;
			if(sprite.animation.exists('danceLeft' + suffix))
			{
				if(Math.floor(beat / bopper.every) % 2 == 0) anim = 'danceLeft' + suffix;
				else if(sprite.animation.exists('danceRight' + suffix)) anim = 'danceRight' + suffix;
			}

			if(sprite.animation.exists(anim)) sprite.playAnim(anim, true);
		}
	}

	public var videoCutscene:VideoSprite = null;
	public function startVideo(name:String, forMidSong:Bool = false, canSkip:Bool = true, loop:Bool = false, playOnLoad:Bool = true)
	{
		#if VIDEOS_ALLOWED
		inCutscene = !forMidSong;
		canPause = forMidSong;

		var foundFile:Bool = false;
		var fileName:String = Paths.video(name);

		#if sys
		if (FileSystem.exists(fileName))
		#else
		if (OpenFlAssets.exists(fileName))
		#end
		foundFile = true;

		if (foundFile)
		{
			videoCutscene = new VideoSprite(fileName, forMidSong, canSkip, loop);
			if(forMidSong) videoCutscene.videoSprite.bitmap.rate = playbackRate;

			// Finish callback
			if (!forMidSong)
			{
				function onVideoEnd()
				{
					if (!isDead && generatedMusic && PlayState.SONG.notes[Std.int(curStep / 16)] != null && !endingSong && !isCameraOnForcedPos)
					{
						moveCameraSection();
						FlxG.camera.snapToTarget();
					}
					videoCutscene = null;
					canPause = true;
					inCutscene = false;
					startAndEnd();
				}
				videoCutscene.finishCallback = onVideoEnd;
				videoCutscene.onSkip = onVideoEnd;
			}
			if (GameOverSubstate.instance != null && isDead) GameOverSubstate.instance.add(videoCutscene);
			else add(videoCutscene);

			if (playOnLoad)
				videoCutscene.play();
			return videoCutscene;
		}
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		else addTextToDebug("Video not found: " + fileName, FlxColor.RED);
		#else
		else FlxG.log.error("Video not found: " + fileName);
		#end
		#else
		FlxG.log.warn('Platform not supported!');
		startAndEnd();
		#end
		return null;
	}

	function startAndEnd()
	{
		if(endingSong)
			endSong();
		else
			startCountdown();
	}

	var dialogueCount:Int = 0;
	public var psychDialogue:DialogueBoxPsych;
	//You don't have to add a song, just saying. You can just do "startDialogue(DialogueBoxPsych.parseDialogue(Paths.json(songName + '/dialogue')))" and it should load dialogue.json
	public function startDialogue(dialogueFile:DialogueFile, ?song:String = null):Void
	{
		// TO DO: Make this more flexible, maybe?
		if(psychDialogue != null) return;

		if(dialogueFile.dialogue.length > 0) {
			inCutscene = true;
			psychDialogue = new DialogueBoxPsych(dialogueFile, song);
			psychDialogue.scrollFactor.set();
			if(endingSong) {
				psychDialogue.finishThing = function() {
					psychDialogue = null;
					endSong();
				}
			} else {
				psychDialogue.finishThing = function() {
					psychDialogue = null;
					startCountdown();
				}
			}
			psychDialogue.nextDialogueThing = startNextDialogue;
			psychDialogue.skipDialogueThing = skipDialogue;
			psychDialogue.cameras = [camHUD];
			add(psychDialogue);
		} else {
			FlxG.log.warn('Your dialogue file is badly formatted!');
			startAndEnd();
		}
	}

	// ------------------------------------------------------------------------------------------
	// V-Slice dialogues
	// ------------------------------------------------------------------------------------------

	/**
	 * The V-Slice dialogue being shown, if there's one.
	 */
	public var conversation:cutscenes.VSliceConversation = null;
	var conversationCouldPause:Bool = true;

	/**
	 * Starts a V-Slice dialogue, one of the mod's "data/dialogue/conversations" (see `cutscenes.VSliceConversation`).
	 * Any mod can have them: scripts start one with `startConversation('name')`.
	 *
	 * @param id 			Name of the conversation's file.
	 * @param onComplete 	What to do when it ends. By default the song starts, or ends if the dialogue was started when it was ending,
	 * 						like with Psych's own dialogues.
	 * @return If the conversation exists and was started. If it doesn't nothing else is done.
	 */
	public function startConversation(id:String, ?onComplete:Void->Void):Bool
	{
		var next:cutscenes.VSliceConversation = null;
		try
		{
			next = cutscenes.VSliceConversation.load(id);
		}
		catch(e:Dynamic)
		{
			trace('Could not make the dialogue "$id": $e');
		}
		if(next == null) return false;

		if(conversation != null) removeConversation();
		conversation = next;
		inCutscene = true;

		// the key that goes through the dialogue is one of the keys that pause the game
		conversationCouldPause = canPause;
		canPause = false;

		next.completeCallback = function()
		{
			removeConversation();
			inCutscene = false;
			callOnScripts('onConversationEnd', [id]);

			if(onComplete != null) onComplete();
			else startAndEnd();
		};
		next.cameras = [camOther];
		add(next);
		next.start();
		return true;
	}

	function removeConversation():Void
	{
		if(conversation == null) return;

		var old:cutscenes.VSliceConversation = conversation;
		conversation = null;
		old.completeCallback = null;
		remove(old, true);
		old.destroy();
		canPause = conversationCouldPause;
	}

	var startTimer:FlxTimer;
	var finishTimer:FlxTimer = null;

	// For being able to mess with the sprites on Lua
	public var countdownReady:FlxSprite;
	public var countdownSet:FlxSprite;
	public var countdownGo:FlxSprite;
	public static var startOnTime:Float = 0;

	function cacheCountdown()
	{
		// (a V-Slice song counts down with its note style's pictures and sounds, see showVSliceCountdownStep(): loaded now instead of
		// on each step of the countdown, which stopped the game a moment four times in a row on a phone)
		var vsliceStyle:funkin.play.notes.notestyle.NoteStyle = vsliceCountdownStyle();
		if (vsliceStyle != null)
		{
			for (step in ['THREE', 'TWO', 'ONE', 'GO'])
			{
				try
				{
					vsliceStyle.getCountdownSoundPath(step);
					var path:String = vsliceStyle.buildCountdownSpritePath(step);
					if (path != null) funkin.Paths.image(path);
				}
				catch(e:Dynamic) {}
			}
			return;
		}

		var introAssets:Map<String, Array<String>> = new Map<String, Array<String>>();
		var introImagesArray:Array<String> = switch(stageUI) {
			case "pixel": ['pixelUI/ready-pixel', 'pixelUI/set-pixel', 'pixelUI/date-pixel'];
			case "normal": ["ready", "set" ,"go"];
			default: ['${uiPrefix}UI/ready${uiPostfix}', '${uiPrefix}UI/set${uiPostfix}', '${uiPrefix}UI/go${uiPostfix}'];
		}
		introAssets.set(stageUI, introImagesArray);
		var introAlts:Array<String> = introAssets.get(stageUI);
		for (asset in introAlts) Paths.image(asset);

		Paths.sound('intro3' + introSoundsSuffix);
		Paths.sound('intro2' + introSoundsSuffix);
		Paths.sound('intro1' + introSoundsSuffix);
		Paths.sound('introGo' + introSoundsSuffix);
	}

	/**
	 * Starts the song with no countdown, after a V-Slice script stopped the countdown and said the song is in it anyway
	 * (`isInCountdown = true`): on V-Slice the song then starts on its own (QT Rewired's Obliterated Erect stayed on its intro forever).
	 * The scripts aren't asked about the countdown again.
	 */
	public function startWithoutCountdown():Void
	{
		if(startedCountdown || !startingSong || endingSong) return;
		var wasSkipping:Bool = skipCountdown;
		skipCountdown = true;
		startingByScript = true;
		startCountdown();
		startingByScript = false;
		skipCountdown = wasSkipping;
	}
	var startingByScript:Bool = false;

	/**
	 * Where a V-Slice script put the song's time before it started (`Conductor.instance.update()`), null if none did: it stays there
	 * instead of 5 beats before the start, and the song starts when it gets to it (see `funkin.play.PlayState.isInCountdown`).
	 */
	public var scriptSongPosition:Null<Float> = null;

	public function startCountdown()
	{
		if(startedCountdown) {
			callOnScripts('onStartCountdown');
			return false;
		}

		// =======================================================
		// ONLINE: WAITING FOR BOTH PLAYERS TO LOAD
		// =======================================================
		if (backend.NetworkManager.connected && !multiplayerSynced) {
			// (once: a script can keep asking for the countdown while it waits)
			if (!iAmReady) {
				iAmReady = true;
				// (the scripts running and the chart's MD5 go with it, to see if both have the same, see backend.OnlineGuard)
				backend.OnlineGuard.sendScripts();
				var chart:String = backend.OnlineGuard.chart;
				backend.NetworkManager.send("PLAYER_READY" + (chart != null ? "|" + chart : ""));
			}
			
			if (syncWaitText == null) {
				syncWaitText = new FlxText(0, FlxG.height / 2 - 50, FlxG.width, onlineResync ? Language.getPhrase('online_waiting_other', "Waiting for the other player...") : Language.getPhrase('online_waiting_load', "Waiting for the other player to load..."), 48);
				var hint:String = backend.TouchControls.menusTouched() ? Language.getPhrase('online_waiting_leave_touch', "Pause button: back to the lobby")
					: Language.getPhrase('online_waiting_leave', "BACK: back to the lobby");
				var waiting:Int = syncWaitText.text.length;
				syncWaitText.text += "\n" + hint;
				syncWaitText.setFormat(Paths.font("vcr.ttf"), 48, FlxColor.CYAN, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
				syncWaitText.addFormat(new FlxTextFormat(FlxColor.WHITE, 24), waiting, syncWaitText.text.length);
				syncWaitText.cameras = [camOther];
				add(syncWaitText);
			}

			// The player waits on the black loading screen
			inCutscene = true; 
			canPause = false;

			// Checks if the song can start (the opponent may have loaded first)
			checkMultiplayerSync();
			
			return false; // not yet
		}
		
		// Both are ready: the text goes away
		if (syncWaitText != null) {
			syncWaitText.destroy();
			syncWaitText = null;
		}
		// =======================================================

		seenCutscene = true;
		inCutscene = false;
		//startSongCredits();

		if (skipCountdown || startOnTime > 0) skipArrowStartTween = true;
		// (V-Slice: they're already showing up when the scripts are told about the countdown, and one that hides them stops that)
		if(strumsMadeEarly) showStaticArrows();

		var ret:Dynamic = startingByScript ? LuaUtils.Function_Continue : callOnScripts('onStartCountdown', null, true);
		if(ret != LuaUtils.Function_Stop) {
			if (skipCountdown || startOnTime > 0) skipArrowStartTween = true;

			canPause = true;
			if(strumsMadeEarly) hurryStaticArrows();
			else
			{
				generateStaticArrows(0);
				generateStaticArrows(1);
				makeExtraStrums(false);
			}

			rememberPlayableStrums();

			if (showLaneUnderlay) makeLaneUnderlays(!skipArrowStartTween);
			if (otherLaneUnderlay && !middleSpread) makeOtherLanes(!skipArrowStartTween);

			for (i in 0...playerStrums.length) {
				setOnScripts('defaultPlayerStrumX' + i, playerStrums.members[i].x);
				setOnScripts('defaultPlayerStrumY' + i, playerStrums.members[i].y);
			}
			for (i in 0...opponentStrums.length) {
				setOnScripts('defaultOpponentStrumX' + i, opponentStrums.members[i].x);
				setOnScripts('defaultOpponentStrumY' + i, opponentStrums.members[i].y);
				//if(ClientPrefs.data.middleScroll) opponentStrums.members[i].visible = false;
			}

			startedCountdown = true;
			Conductor.songPosition = -Conductor.crochet * 5 + Conductor.offset;
			setOnScripts('startedCountdown', true);
			callOnScripts('onCountdownStarted');

			var swagCounter:Int = 0;
			if (startOnTime > 0) {
				clearNotesBefore(startOnTime);
				setSongTime(startOnTime - 350);
				countdownSkipped();
				return true;
			}
			else if (startingByScript && SONG.vslice != null)
			{
				// (V-Slice: a script that cancelled the countdown says it's in it, the time goes on from where it is, 5 beats before the
				// start or where the script put it, and the song starts when it gets there)
				if(scriptSongPosition != null) Conductor.songPosition = scriptSongPosition;
				return true;
			}
			else if (skipCountdown)
			{
				setSongTime(0);
				if(!startingByScript) countdownSkipped();
				return true;
			}
			// (V-Slice's countdown doesn't move the camera, the chart's first event does when the song starts: it's on the opponent since
			// the song was made, or where a script put it, like a stage that has a spot of its own for it)
			// (Psych songs: a script that holds it somewhere on `onStartCountdown` ("Camera Follow Pos") keeps it there, like on Psych 0.6.
			// It was taken to whoever sings first, and stayed there the whole song)
			if(!isCameraOnForcedPos && SONG.vslice == null) moveCameraSection();

			startTimer = new FlxTimer().start(Conductor.crochet / 1000 / playbackRate, function(tmr:FlxTimer)
			{
				characterBopper(tmr.loopsLeft);

				var introAssets:Map<String, Array<String>> = new Map<String, Array<String>>();
				var introImagesArray:Array<String> = switch(stageUI) {
					case "pixel": ['pixelUI/ready-pixel', 'pixelUI/set-pixel', 'pixelUI/date-pixel'];
					case "normal": ["ready", "set" ,"go"];
					default: ['${uiPrefix}UI/ready${uiPostfix}', '${uiPrefix}UI/set${uiPostfix}', '${uiPrefix}UI/go${uiPostfix}'];
				}
				introAssets.set(stageUI, introImagesArray);

				var introAlts:Array<String> = introAssets.get(stageUI);
				var antialias:Bool = (ClientPrefs.data.antialiasing && !isPixelStage);
				var tick:Countdown = THREE;

				// V-Slice's songs count down with their note style, like on V-Slice: its pictures (their size and place) and its sounds.
				// A mod's style that has a countdown of its own (Vs Kapi's: no pictures, ticks for sounds, its traffic light does the rest)
				// had the engine's ready/set/go and sounds on top of it, a second countdown
				var vsliceStyle:funkin.play.notes.notestyle.NoteStyle = vsliceCountdownStyle();
				if (vsliceStyle != null && swagCounter < 4)
				{
					var step:String = ['THREE', 'TWO', 'ONE', 'GO'][swagCounter];
					var sprite:FlxSprite = showVSliceCountdownStep(vsliceStyle, step);
					switch (swagCounter)
					{
						case 0: tick = THREE;
						case 1: tick = TWO; countdownReady = sprite;
						case 2: tick = ONE; countdownSet = sprite;
						default: tick = GO; countdownGo = sprite;
					}
				}
				else switch (swagCounter)
				{
					case 0:
						FlxG.sound.play(Paths.sound('intro3' + introSoundsSuffix), 0.6);
						tick = THREE;
					case 1:
						countdownReady = createCountdownSprite(introAlts[0], antialias);
						FlxG.sound.play(Paths.sound('intro2' + introSoundsSuffix), 0.6);
						tick = TWO;
					case 2:
						countdownSet = createCountdownSprite(introAlts[1], antialias);
						FlxG.sound.play(Paths.sound('intro1' + introSoundsSuffix), 0.6);
						tick = ONE;
					case 3:
						countdownGo = createCountdownSprite(introAlts[2], antialias);
						FlxG.sound.play(Paths.sound('introGo' + introSoundsSuffix), 0.6);
						tick = GO;
					case 4:
						tick = START;
				}

				if(!skipArrowStartTween)
				{
					notes.forEachAlive(function(note:Note) {
						if(ClientPrefs.data.opponentStrums || note.playable)
						{
							note.copyAlpha = false;
							note.alpha = note.multAlpha;
							if(ClientPrefs.data.middleScroll && !note.playable)
								note.alpha *= 0.35;
						}
					});
				}

				stagesFunc(function(stage:BaseStage) stage.countdownTick(tick, swagCounter));
				callOnLuas('onCountdownTick', [swagCounter]);
				callOnHScript('onCountdownTick', [tick, swagCounter]);

				swagCounter += 1;
			}, 5);
		}
		else if (backend.NetworkManager.connected && multiplayerSynced) {
			// Online, a script stopped the countdown to show something first (a dialogue, a cutscene, a loading screen that waits for
			// ENTER like Gorefield's): each player gets to the end of it at a different moment. When the script starts the countdown
			// again both wait for each other once more, like at the start, and begin together
			multiplayerSynced = false;
			iAmReady = false;
			opponentReady = false;
			onlineResync = true;
			backend.NetworkManager.log('a script stopped the countdown: waiting for both players again when it starts it');
		}
		return true;
	}

	// The note style V-Slice's song counts down with (its own), null for the other songs
	function vsliceCountdownStyle():funkin.play.notes.notestyle.NoteStyle
	{
		#if HSCRIPT_ALLOWED
		if (SONG == null || SONG.vslice == null || funkin.play.PlayState.instance == null) return null;
		try
		{
			return funkin.play.PlayState.instance.noteStyle;
		}
		catch(e:Dynamic) {}
		#end
		return null;
	}

	// A step of the countdown of a V-Slice note style, like V-Slice's: its picture on the HUD fading out in a beat (none if it has none, like
	// the "three"), and its sound
	function showVSliceCountdownStep(style:funkin.play.notes.notestyle.NoteStyle, step:String):FlxSprite
	{
		var sound:Dynamic = style.getCountdownSoundPath(step);
		if (sound != null) FlxG.sound.play(sound, 0.6);

		var sprite:funkin.graphics.FunkinSprite = style.buildCountdownSprite(step);
		if (sprite == null) return null;

		sprite.cameras = [camHUD];
		sprite.scrollFactor.set();
		sprite.updateHitbox();
		sprite.screenCenter();
		var offsets:Array<Float> = style.getCountdownSpriteOffsets(step);
		if (offsets != null && offsets.length > 1)
		{
			sprite.x += offsets[0];
			sprite.y += offsets[1];
		}
		var pixel:Bool = style.isCountdownSpritePixel(step);
		sprite.antialiasing = !pixel && ClientPrefs.data.antialiasing;
		insert(members.indexOf(noteGroup), sprite);

		var ease:Float->Float = pixel ? function(t:Float) return Math.floor(t * 8) / 8 : FlxEase.cubeInOut;
		FlxTween.tween(sprite, {alpha: 0}, Conductor.crochet / 1000, {
			ease: ease,
			onComplete: function(twn:FlxTween)
			{
				remove(sprite);
				sprite.destroy();
			}
		});
		return sprite;
	}

	inline private function createCountdownSprite(image:String, antialias:Bool):FlxSprite
	{
		var spr:FlxSprite = new FlxSprite().loadGraphic(Paths.image(image));
		spr.cameras = [camHUD];
		spr.scrollFactor.set();
		spr.updateHitbox();

		if (PlayState.isPixelStage)
			spr.setGraphicSize(Std.int(spr.width * daPixelZoom));

		spr.screenCenter();
		spr.antialiasing = antialias;
		insert(members.indexOf(noteGroup), spr);
		FlxTween.tween(spr, {/*y: spr.y + 100,*/ alpha: 0}, Conductor.crochet / 1000, {
			ease: FlxEase.cubeInOut,
			onComplete: function(twn:FlxTween)
			{
				remove(spr);
				spr.destroy();
			}
		});
		return spr;
	}

	public function addBehindGF(obj:FlxBasic)
	{
		insert(members.indexOf(gfGroup), obj);
	}
	public function addBehindBF(obj:FlxBasic)
	{
		insert(members.indexOf(boyfriendGroup), obj);
	}
	public function addBehindDad(obj:FlxBasic)
	{
		insert(members.indexOf(dadGroup), obj);
	}

	public function clearNotesBefore(time:Float)
	{
		var i:Int = unspawnNotes.length - 1;
		while (i >= 0) {
			var daNote:Note = unspawnNotes[i];
			if(daNote.strumTime - 350 < time)
			{
				daNote.active = false;
				daNote.visible = false;
				daNote.ignoreNote = true;

				daNote.kill();
				unspawnNotes.remove(daNote);
				daNote.destroy();
			}
			--i;
		}

		i = notes.length - 1;
		while (i >= 0) {
			var daNote:Note = notes.members[i];
			if(daNote.strumTime - 350 < time)
			{
				daNote.active = false;
				daNote.visible = false;
				daNote.ignoreNote = true;
				invalidateNote(daNote);
			}
			--i;
		}
	}

	// fun fact: Dynamic Functions can be overriden by just doing this
	// `updateScore = function(miss:Bool = false) { ... }
	// its like if it was a variable but its just a function!
	// cool right? -Crow
	public dynamic function updateScore(miss:Bool = false, scoreBop:Bool = true)
	{
		var ret:Dynamic = callOnScripts('preUpdateScore', [miss], true);
		if (ret == LuaUtils.Function_Stop)
			return;

		updateScoreText();
		if (!miss && !cpuControlled && scoreBop)
			doScoreBop();

		callOnScripts('onUpdateScore', [miss]);
	}

	public dynamic function updateScoreText()
	{
		var str:String = Language.getPhrase('rating_$ratingName', ratingName);
		if(totalPlayed != 0)
		{
			var percent:Float = CoolUtil.floorDecimal(ratingPercent * 100, 2);
			str += ' (${percent}%) - ' + Language.getPhrase(ratingFC);
		}

		var tempScore:String;
		if(!instakillOnMiss) tempScore = Language.getPhrase('score_text', 'Score: {1} | Misses: {2} | Rating: {3}', [songScore, songMisses, str]);
		else tempScore = Language.getPhrase('score_text_instakill', 'Score: {1} | Rating: {2}', [songScore, str]);
		scoreTxt.text = tempScore;
	}

	public dynamic function fullComboFunction()
	{
		var sicks:Int = ratingsData[0].hits;
		var goods:Int = ratingsData[1].hits;
		var bads:Int = ratingsData[2].hits;
		var shits:Int = ratingsData[3].hits;

		ratingFC = "";
		if(songMisses == 0)
		{
			if (bads > 0 || shits > 0) ratingFC = 'FC';
			else if (goods > 0) ratingFC = 'GFC';
			else if (sicks > 0) ratingFC = 'SFC';
		}
		else {
			if (songMisses < 10) ratingFC = 'SDCB';
			else ratingFC = 'Clear';
		}
	}

	public function doScoreBop():Void {
		if(!ClientPrefs.data.scoreZoom)
			return;

		if(scoreTxtTween != null)
			scoreTxtTween.cancel();

		scoreTxt.scale.x = 1.075;
		scoreTxt.scale.y = 1.075;
		scoreTxtTween = FlxTween.tween(scoreTxt.scale, {x: 1, y: 1}, 0.2, {
			onComplete: function(twn:FlxTween) {
				scoreTxtTween = null;
			}
		});
	}

	public function setSongTime(time:Float)
	{
		FlxG.sound.music.pause();
		vocals.pause();
		opponentVocals.pause();

		// A sound sent past its end crashes the game (OpenAL): a time after the end of the song is its last moment, where it ends by
		// itself. Each vocal track is checked against the new time and its own length (they can be shorter than the song)
		var musicTime:Float = time - Conductor.offset;
		if (FlxG.sound.music.length > 0 && musicTime > FlxG.sound.music.length - 20)
		{
			musicTime = Math.max(0, FlxG.sound.music.length - 20);
			time = musicTime + Conductor.offset;
		}
		if (musicTime < 0) musicTime = 0;

		// (the time goes in play() too: a track that hasn't played yet, as the song starts, starts from 0 with play() alone,
		// and its time is kept only by a paused one)
		FlxG.sound.music.time = musicTime;
		#if FLX_PITCH FlxG.sound.music.pitch = playbackRate; #end
		FlxG.sound.music.play(false, musicTime);

		for (voc in [vocals, opponentVocals])
		{
			if (musicTime < voc.length - 20)
			{
				var vocalTime:Float = musicTime - vocalOffsetOf(voc);
				voc.time = vocalTime;
				#if FLX_PITCH voc.pitch = playbackRate; #end
				voc.play(false, Math.max(0, vocalTime));
			}
			else voc.pause();
		}
		followMainVoices();
		Conductor.songPosition = time;
	}

	public function startNextDialogue() {
		dialogueCount++;
		callOnScripts('onNextDialogue', [dialogueCount]);
	}

	public function skipDialogue() {
		callOnScripts('onSkipDialogue', [dialogueCount]);
	}

	function startSong():Void
	{
		startingSong = false;

		if (songName != 'tutorial' && playAsOpponent) {
			camZooming = true;
		}
		// (V-Slice's songs bop the camera from their start, Psych's from the first note sung: unless a script set the bops itself)
		if (SONG != null && SONG.vslice != null && !bopRateSetByScript) camZooming = true;

		// (FlxG.sound.playMusic() without starting it: setSongTime() below starts the tracks, once. Each start of a sound played from
		// its file turns its next seconds into audio (see Paths.songStreamFile): started here and again there was twice that, as the
		// song began)
		var music:FlxSound = FlxG.sound.music;
		if (music == null) music = FlxG.sound.music = new FlxSound();
		else if (music.active) music.stop();
		@:privateAccess music.loadEmbedded(inst._sound, false);
		music.volume = 1;
		music.persist = true;
		FlxG.sound.defaultMusicGroup.add(music);
		#if FLX_PITCH FlxG.sound.music.pitch = playbackRate; #end
		FlxG.sound.music.onComplete = finishSong.bind();

		setSongTime(Math.max(0, startOnTime - 500) + Conductor.offset);
		startOnTime = 0;

		if(paused) {
			//trace('Oopsie doopsie! Paused sound');
			FlxG.sound.music.pause();
			vocals.pause();
			opponentVocals.pause();
		}

		stagesFunc(function(stage:BaseStage) stage.startSong());

		// Song duration in a float, useful for the time left feature
		songLength = FlxG.sound.music.length;
		FlxTween.tween(timeBar, {alpha: 1}, 0.5, {ease: FlxEase.circOut});
		FlxTween.tween(timeTxt, {alpha: 1}, 0.5, {ease: FlxEase.circOut});

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence (with Time Left)
		discordPresence('playing', true);
		#end
		setOnScripts('songLength', songLength);
		callOnScripts('onSongStart');

		startSongCredits();
	}

	private var noteTypes:Array<String> = [];
	private var eventsPushed:Array<String> = [];
	public var totalColumns(default, null): Int = 4;

	/**
	 * "Fade In" / "Fade Out": how much of a note shows, by how far it is from its receptor (in pixels, the same at any speed).
	 */
	function fadeOf(note:Note, strum:StrumNote):Float
	{
		var distance:Float = Math.abs(note.y - strum.y);
		var shown:Float = 1;
		if (noteFadeIn) shown *= FlxMath.bound((450 - distance) / 160, 0, 1); //(shows up between 450 and 290 pixels away)
		if (noteFadeOut) shown *= FlxMath.bound((distance - 110) / 150, 0, 1); //(gone between 260 and 110 pixels away)
		return shown;
	}

	/**
	 * "Random Scroll Invert": every 16 beats, half of the times, the receptors change sides. They glide there, and the notes turn
	 * around with them (see `StrumNote.scrollBlend`). Only while they change sides is their height set: scripts can move them otherwise.
	 */
	function updateScrollSwap(elapsed:Float)
	{
		if (!scrollSwap || strumLineNotes == null) return;

		var moving:Bool = (scrollSide != scrollTarget);
		if (moving)
		{
			var step:Float = elapsed / SCROLL_SWAP_TIME;
			scrollSide = (scrollTarget > scrollSide) ? Math.min(scrollTarget, scrollSide + step) : Math.max(scrollTarget, scrollSide - step);
		}
		var eased:Float = FlxEase.sineInOut(scrollSide);
		var blend:Float = Math.cos(eased * Math.PI); //(1 at the top, -1 at the bottom)
		var top:Float = 50;
		var bottom:Float = FlxG.height - 150;
		for (strum in strumLineNotes.members)
		{
			if (strum == null) continue;
			strum.scrollBlend = blend;
			strum.downScroll = (eased > 0.5);
			if (moving)
			{
				var before:Float = strum.y;
				strum.y = FlxMath.lerp(top, bottom, eased);
				strum.moveHome(0, strum.y - before);
			}
		}
		if (moving) moveSwappedHud(eased);
	}

	// The HUD goes to the other side with the receptors, like with "Downscroll": the health bar, its icons and the score where the
	// receptors aren't, the time where they are. It stayed where it was, under the receptors that came down over it. Moved by how much
	// its place changes, so where a script put something is kept
	var swappedHudSide:Float = -1;
	function moveSwappedHud(eased:Float):Void
	{
		if (swappedHudSide < 0) swappedHudSide = ClientPrefs.data.downScroll ? 1 : 0;
		var before:Float = swappedHudSide;
		swappedHudSide = eased;
		if (before == eased) return;

		var height:Float = FlxG.height;
		var health:Float = height * (FlxMath.lerp(0.89, 0.11, eased) - FlxMath.lerp(0.89, 0.11, before));
		var time:Float = FlxMath.lerp(19, height - 44, eased) - FlxMath.lerp(19, height - 44, before);
		var corner:Float = FlxMath.lerp(1, -1, eased) - FlxMath.lerp(1, -1, before); //(the corners' boxes, from the bottom to the top)

		for (object in ([healthBar, iconP1, iconP2, scoreTxt]:Array<FlxObject>))
			if (object != null) object.y += health;
		if (botplayTxt != null) botplayTxt.y += health + (eased - before) * 160; //(over the bar going up, under it going down)
		if (timeTxt != null) timeTxt.y += time;
		if (timeBar != null) timeBar.y += time;
		if (keystrokes != null) keystrokes.y += (corner / 2) * (height - keystrokes.height - 40);
		if (onlineStatsTxt != null)
		{
			var move:Float = (corner / 2) * (height - onlineStatsTxt.height - 36);
			onlineStatsTxt.y += move;
			if (onlineStatsBg != null) onlineStatsBg.y += move;
		}
	}

	/**
	 * "Random Chart": a random column for each note of the side being played, by its place in the chart (section * 100000 + note).
	 * Notes at the same time get different columns, and a column isn't given to a note while a long note is still on it.
	 * The same note twice (same column and time) stays together, so the chart's repeated notes are still taken out.
	 */
	function makeRandomColumns(sections:Array<SwagSection>):Map<Int, Int>
	{
		var playable:Array<{key:Int, time:Float, column:Int, hold:Float}> = [];
		for (sectionIndex in 0...sections.length)
		{
			var notes:Array<Dynamic> = sections[sectionIndex].sectionNotes;
			for (i in 0...notes.length)
			{
				var data:Array<Dynamic> = notes[i];
				var raw:Int = Std.int(data[1]);
				if (raw < 0 || raw >= totalColumns * 2) continue; //(the fields of extra characters)
				var mustPress:Bool = (raw < totalColumns);
				if (mustPress == playAsOpponent) continue;
				var hold:Float = data[2];
				playable.push({key: sectionIndex * 100000 + i, time: data[0], column: raw % totalColumns, hold: Math.isNaN(hold) ? 0 : hold});
			}
		}
		playable.sort((a, b) -> Reflect.compare(a.time, b.time));

		var columns:Map<Int, Int> = [];
		var busyUntil:Array<Float> = [for (_ in 0...totalColumns) -1.0];
		var index:Int = 0;
		while (index < playable.length)
		{
			// the notes at this time (a chord)
			var time:Float = playable[index].time;
			var group:Array<{key:Int, time:Float, column:Int, hold:Float}> = [];
			while (index < playable.length && Math.abs(playable[index].time - time) < 2)
				group.push(playable[index++]);

			var given:Map<Int, Int> = []; //original column -> new one, in this chord
			for (note in group)
			{
				if (!given.exists(note.column))
				{
					var free:Array<Int> = [for (c in 0...totalColumns) if (busyUntil[c] < time - 1 && !Lambda.has(given, c)) c];
					if (free.length < 1) free = [for (c in 0...totalColumns) if (!Lambda.has(given, c)) c];
					given.set(note.column, (free.length > 0) ? free[FlxG.random.int(0, free.length - 1)] : note.column);
				}
				var column:Int = given.get(note.column);
				columns.set(note.key, column);
				busyUntil[column] = Math.max(busyUntil[column], time + note.hold);
			}
		}
		return columns;
	}

	private function generateSong():Void
	{
		// (online: the chart's MD5, as it was read, to compare it with the other player's, see backend.OnlineGuard)
		if (backend.NetworkManager.connected) backend.OnlineGuard.start(this);
		songSpeed = PlayState.SONG.speed;
		songSpeedType = ClientPrefs.getGameplaySetting('scrolltype');
		switch(songSpeedType)
		{
			case "multiplicative":
				songSpeed = SONG.speed * ClientPrefs.getGameplaySetting('scrollspeed');
			case "constant":
				songSpeed = ClientPrefs.getGameplaySetting('scrollspeed');
		}

		var songData = SONG;
		Conductor.bpm = songData.bpm;

		curSong = songData.song;

		vocals = new FlxSound();
		opponentVocals = new FlxSound();
		// (the song's tracks are played straight from their files with the Stream Audio option, see Paths.songStreamFile)
		#if (sys && lime_vorbis) Paths.loadingSongTracks = true; #end
		try
		{
			if (songData.needsVoices)
			{
				var playerVocals = Paths.characterVoices(songData.song, boyfriend.vocalsFile, false);
				vocals.loadEmbedded(playerVocals != null ? playerVocals : Paths.voices(songData.song));
				
				var oppVocals = Paths.characterVoices(songData.song, dad.vocalsFile, true);
				if(oppVocals != null && oppVocals.length > 0) opponentVocals.loadEmbedded(oppVocals);
			}
		}
		catch (e:Dynamic) {}

		#if FLX_PITCH
		vocals.pitch = playbackRate;
		opponentVocals.pitch = playbackRate;
		#end
		FlxG.sound.list.add(backend.SoundLoader.keepEmpty(vocals));
		FlxG.sound.list.add(backend.SoundLoader.keepEmpty(opponentVocals));
		loadExtraVoices(songData);

		inst = new FlxSound();
		try
		{
			inst.loadEmbedded(Paths.inst(songData.song));
		}
		catch (e:Dynamic) {}
		#if (sys && lime_vorbis) Paths.loadingSongTracks = false; #end
		FlxG.sound.list.add(backend.SoundLoader.keepEmpty(inst));

		notes = new FlxTypedGroup<Note>();
		noteGroup.add(notes);

		// over the notes
		grpHoldCovers = new objects.HoldCover.HoldCoverGroup();
		noteGroup.add(grpHoldCovers);

		// (a V-Slice chart has its events in itself: an "events.json" of the same name is the one of a Psych song with that name, like
		// the base game's Cocoa, whose "Hey!" events made the Christmas Girlfriend of Cocoa Erect jump to her cheer every 16 beats)
		if(SONG.vslice == null) try
		{
			var eventsChart:SwagSong = Song.getChart('events', songName);
			if(eventsChart != null)
				for (event in eventsChart.events) //Event Notes
					for (i in 0...event[1].length)
						makeEvent(event, i);
		}
		catch(e:Dynamic) {}

		var oldNote:Note = null;
		var sectionsData:Array<SwagSection> = PlayState.SONG.notes;
		var ghostNotesCaught:Int = 0;
		var candidateChecks:Float = 0;
		// A bit per column and side for each millisecond that already has notes or hold pieces.
		// Stale bits after a duplicate is removed only cause an extra exact check.
		var occupied = new haxe.ds.IntMap<Int>();
		function markTime(time:Float, laneBit:Int):Void
		{
			var ms = Math.floor(time);
			var mask = occupied.get(ms);
			occupied.set(ms, (mask == null ? 0 : mask) | laneBit);
		}
		function mayOverlap(time:Float, laneBit:Int):Bool
		{
			var first = Math.floor(time - FlxMath.EPSILON);
			var last = Math.floor(time + FlxMath.EPSILON);
			var mask = occupied.get(first);
			if(mask != null && (mask & laneBit) != 0) return true;
			if(last == first) return false;
			mask = occupied.get(last);
			return mask != null && (mask & laneBit) != 0;
		}
		var randomColumns:Map<Int, Int> = randomChart ? makeRandomColumns(sectionsData) : null;
		var daBpm:Float = Conductor.bpm;

		for (sectionIndex => section in sectionsData)
		{
			var sectionHasExtra = section.extraSection != null && sectionExtra(section) != null;
			if(sectionHasExtra) hasExtraSections = true;
			if (section.changeBPM != null && section.changeBPM && section.bpm != null && daBpm != section.bpm)
				daBpm = section.bpm;

			for (i in 0...section.sectionNotes.length)
			{
				final songNotes: Array<Dynamic> = section.sectionNotes[i];
				var spawnTime: Float = songNotes[0];
				var noteColumn: Int = Std.int(songNotes[1] % totalColumns);
				if(randomColumns != null)
				{
					var randomColumn:Null<Int> =
						randomColumns.get(sectionIndex * 100000 + i);

					if(randomColumn != null)
						noteColumn = randomColumn;
				}
				var holdLength: Float = songNotes[2];
				var noteType: String = !Std.isOfType(songNotes[3], String) ? Note.defaultNoteTypes[songNotes[3]] : songNotes[3];
				if (Math.isNaN(holdLength))
					holdLength = 0.0;

				var gottaHitNote:Bool = (songNotes[1] < totalColumns);
				var noteSingers:String = (songNotes.length > 4 && Std.isOfType(songNotes[4], String)) ? songNotes[4] : null;

				if(sectionHasExtra)
					noteSingers = ExtraCharacter.sectionSinger(section, gottaHitNote, noteType, noteSingers);

				var laneBit = 1 << (noteColumn + (gottaHitNote ? totalColumns : 0));
				if (i != 0 && mayOverlap(spawnTime, laneBit)) {
					candidateChecks += unspawnNotes.length;
					// CLEAR ANY POSSIBLE GHOST NOTES
					for (evilNote in unspawnNotes) {
						var matches: Bool = (noteColumn == evilNote.noteData && gottaHitNote == evilNote.mustPress && evilNote.noteType == noteType);
						// (one on the side's receptors and one on an extra character's own ones are two notes, each of its strumline)
						if (matches && Math.abs(spawnTime - evilNote.strumTime) < flixel.math.FlxMath.EPSILON
							&& ownStrumOf(evilNote.singers) == ownStrumOf(noteSingers)) {
							// (the same note for two singers, from the fields of the chart editor: one note both of them sing)
							if (evilNote.singers != noteSingers) noteSingers = ExtraCharacter.mergeSingers(evilNote.singers, noteSingers);
							if (evilNote.tail.length > 0)
								for (tail in evilNote.tail)
								{
									tail.destroy();
									unspawnNotes.remove(tail);
								}
							evilNote.destroy();
							unspawnNotes.remove(evilNote);
							ghostNotesCaught++;
							//continue;
						}
					}
				}

				var swagNote:Note = new Note(spawnTime, noteColumn, oldNote);
				var isAlt: Bool = section.altAnim && !gottaHitNote;
				// (on charts converted from V-Slice a "GF section" only says where the camera goes, nobody sings for anyone else there)
				swagNote.gfNote = (section.gfSection && gottaHitNote == section.mustHitSection && SONG.vslice == null);
				swagNote.animSuffix = isAlt ? "-alt" : "";
				swagNote.mustPress = gottaHitNote;
				swagNote.sustainLength = holdLength;
				swagNote.noteType = noteType;
				// (the 5th value: who sings it, on Vortex charts with extra characters, or the parameters of a V-Slice note)
				if(noteSingers != null) { swagNote.singers = noteSingers; applySingerNames(swagNote); }
				else if(songNotes.length > 4 && Std.isOfType(songNotes[4], String)) {}
				else if(songNotes.length > 4 && songNotes[4] != null) swagNote.extraData.set('vsliceParams', songNotes[4]); //see funkin.play.notes.NoteSprite

				swagNote.scrollFactor.set();
				unspawnNotes.push(swagNote);
				markTime(swagNote.strumTime, laneBit);
				// (safe both ways: never so slow it bunches up, never so fast there's no time to see it)
				if (randomNoteSpeed && gottaHitNote != playAsOpponent) swagNote.multSpeed = FlxG.random.float(0.8, 1.25);

				var curStepCrochet:Float = 60 / daBpm * 1000 / 4.0;
				final roundSus:Int = Math.round(swagNote.sustainLength / curStepCrochet);
				if(roundSus > 0)
				{
					for (susNote in 0...roundSus)
					{
						oldNote = unspawnNotes[Std.int(unspawnNotes.length - 1)];

						var sustainNote:Note = new Note(spawnTime + (curStepCrochet * susNote), noteColumn, oldNote, true);
						sustainNote.animSuffix = swagNote.animSuffix;
						sustainNote.mustPress = swagNote.mustPress;
						sustainNote.flipY = downScrollOf(sustainNote.mustPress);
						sustainNote.gfNote = swagNote.gfNote;
						sustainNote.singers = swagNote.singers;
						applySingerNames(sustainNote);
						sustainNote.noteType = swagNote.noteType;
						sustainNote.scrollFactor.set();
						if (swagNote.multSpeed != 1) sustainNote.multSpeed = swagNote.multSpeed;
						sustainNote.parent = swagNote;
						unspawnNotes.push(sustainNote);
						markTime(sustainNote.strumTime, laneBit);
						swagNote.tail.push(sustainNote);

						sustainNote.correctionOffset = swagNote.height / 2;
						if(!PlayState.isPixelStage)
						{
							if(oldNote.isSustainNote)
							{
								oldNote.scale.y *= Note.SUSTAIN_SIZE / oldNote.frameHeight;
								oldNote.scale.y /= playbackRate;
								oldNote.resizeByRatio(curStepCrochet / Conductor.stepCrochet);
							}

							if(downScrollOf(sustainNote.mustPress))
								sustainNote.correctionOffset = 0;
						}
						else if(oldNote.isSustainNote)
						{
							oldNote.scale.y /= playbackRate;
							oldNote.resizeByRatio(curStepCrochet / Conductor.stepCrochet);
						}

						if (sustainNote.mustPress) sustainNote.x += FlxG.width / 2; // general offset
						else if(ClientPrefs.data.middleScroll)
						{
							sustainNote.x += 310;
							if(noteColumn > 1) //Up and Right
								sustainNote.x += FlxG.width / 2 + 25;
						}
					}
				}

				if (swagNote.mustPress)
				{
					swagNote.x += FlxG.width / 2; // general offset
				}
				else if(ClientPrefs.data.middleScroll)
				{
					swagNote.x += 310;
					if(noteColumn > 1) //Up and Right
					{
						swagNote.x += FlxG.width / 2 + 25;
					}
				}
				if(!noteTypes.contains(swagNote.noteType))
					noteTypes.push(swagNote.noteType);

				oldNote = swagNote;
			}
		}
		trace('["${SONG.song.toUpperCase()}" CHART INFO]: Ghost Notes Cleared: $ghostNotesCaught');
		for (event in songData.events) //Event Notes
			for (i in 0...event[1].length)
				makeEvent(event, i);

		unspawnNotes.sort(sortByTime);
		countPlayerNotes();
		buildVelocityLanes();
		#if sys
		if(backend.DirectPlay.has('perf')) trace('Chart duplicate search: $candidateChecks candidates');
		#end
		generatedMusic = true;
	}

	// called only once per different event (Used for precaching)
	function eventPushed(event:EventNote) {
		eventPushedUnique(event);
		if(eventsPushed.contains(event.event)) {
			return;
		}

		stagesFunc(function(stage:BaseStage) stage.eventPushed(event));
		eventsPushed.push(event.event);
	}

	// called by every event with the same name
	function eventPushedUnique(event:EventNote) {
		// ("Change Character" with no character to change to is not Psych's event: mods of V-Slice have one of their own
		// with this name, and loading a character with no name for it left the player as one)
		// A character that doesn't exist isn't changed to either: charts of V-Slice mods made from Psych ports still have
		// some of these, for characters that the port doesn't have (on V-Slice the mod's own script ignores them)
		var notPsychs:Bool = (event.event == 'Change Character' && !Character.characterExists(event.value2));
		switch(notPsychs ? '' : event.event) {
			case "Change Character" if(precacheExtraCharacter(event.value1, event.value2)):
				//(for an extra character)

			case "Change Character":
				var charType:Int = 0;
				switch(event.value1.toLowerCase()) {
					case 'gf' | 'girlfriend':
						charType = 2;
					case 'dad' | 'opponent':
						charType = 1;
					default:
						var val1:Int = Std.parseInt(event.value1);
						if(Math.isNaN(val1)) val1 = 0;
						charType = val1;
				}

				var newCharacter:String = event.value2;
				addCharacterToList(newCharacter, charType);

			case 'Play Sound':
				Paths.sound(event.value1); //Precache sound

			case 'Change Stage' if(!modOwnsEvent(event.event)):
				precacheStage(event.value1);

			case 'Play Video' if(!modOwnsEvent(event.event)):
				preloadEventVideo(event.value1, event.value2);
		}
		stagesFunc(function(stage:BaseStage) stage.eventPushedUnique(event));
	}

	function eventEarlyTrigger(event:EventNote):Float {
		var returnedValue:Null<Float> = callOnScripts('eventEarlyTrigger', [event.event, event.value1, event.value2, event.strumTime], true);
		if(returnedValue != null && returnedValue != 0) {
			return returnedValue;
		}

		switch(event.event) {
			case 'Kill Henchmen': //Better timing so that the kill sound matches the beat intended
				return 280; //Plays 280ms before the actual position
		}
		return 0;
	}

	public static function sortByTime(Obj1:Dynamic, Obj2:Dynamic):Int
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1.strumTime, Obj2.strumTime);

	function makeEvent(event:Array<Dynamic>, i:Int)
	{
		var subEvent:EventNote = {
			strumTime: event[0] + ClientPrefs.data.noteOffset,
			event: event[1][i][0],
			value1: event[1][i][1],
			value2: event[1][i][2]
		};
		eventNotes.push(subEvent);
		eventPushed(subEvent);
		callOnScripts('onEventPushed', [subEvent.event, subEvent.value1 != null ? subEvent.value1 : '', subEvent.value2 != null ? subEvent.value2 : '', subEvent.strumTime]);
	}

	public var skipArrowStartTween:Bool = false; //for lua

	// If the receptors were made before the countdown (see `makeStrumsEarly()`)
	var strumsMadeEarly:Bool = false;

	/**
	 * Makes the receptors right away, hidden, instead of when the countdown starts. On V-Slice they're there when the song's
	 * scripts are told the song was made, and those move them around then (to make room for a lane of their own...).
	 * They show up when the countdown is about to start (see `showStaticArrows()`).
	 */
	public function makeStrumsEarly():Void
	{
		if(strumsMadeEarly || playerStrums.length > 0) return;

		generateStaticArrows(0, true);
		generateStaticArrows(1, true);
		makeExtraStrums(true);
		strumsMadeEarly = true;
	}

	// The tween of each receptor made by `makeStrumsEarly()` that is showing up, null before they start
	var strumFades:Array<{strum:StrumNote, alpha:Float, tween:FlxTween}> = null;

	/**
	 * The receptors made by `makeStrumsEarly()` showing up, the way they do when they're made with the countdown. It's done once, right
	 * before the scripts are told about the countdown: V-Slice's strumlines fade in since the song was made, and a script that hides one
	 * on `onCountdownStart` (`FlxTween.cancelTweensOf(arrow); arrow.alpha = 0;`) has a tween to stop. Started after it, the receptors
	 * came back.
	 */
	function showStaticArrows():Void
	{
		if(strumFades != null) return;
		strumFades = [];

		function show(strum:StrumNote, i:Int, target:Float)
		{
			if(isStoryMode || skipArrowStartTween)
			{
				strum.alpha = target;
				return;
			}
			strum.alpha = 0;
			strumFades.push({strum: strum, alpha: target, tween: FlxTween.tween(strum, {alpha: target}, 1, {ease: FlxEase.circOut, startDelay: 0.5 + (0.2 * i)})});
		}

		for (extra in extraCharacters)
			if(extra.strums != null)
				for (i => strum in extra.strums)
					show(strum, i, extra.strumVisible ? strumAlphaFor(extra.side == 'player' ? 1 : 0, true) : 0);
		for (player in 0...2)
		{
			var group:FlxTypedGroup<StrumNote> = (player == 1) ? playerStrums : opponentStrums;
			for (i in 0...group.length)
			{
				if(group.members[i] != null) show(group.members[i], i, strumAlphaFor(player));
			}
		}
	}

	// `skipArrowStartTween` turned on after they started to show up: the ones no script stopped are shown at once
	function hurryStaticArrows():Void
	{
		if(!skipArrowStartTween || strumFades == null) return;
		for (fade in strumFades)
		{
			if(!fade.tween.active) continue;
			fade.tween.cancel();
			fade.strum.alpha = fade.alpha;
		}
		strumFades = [];
	}

	// How visible one side's receptors are meant to be
	public function strumAlphaFor(player:Int, ?extra:Bool = false):Float
	{
		var played:Bool = (player == 1) != playAsOpponent;
		if (!played)
		{
			if(!ClientPrefs.data.opponentStrums) return 0;
			if(middleSpread) return extra ? 1 : 0; //(the other side's main ones are hidden, the extra characters' are in their place)
			if(ClientPrefs.data.middleScroll) return 0.35;
		}
		return 1;
	}

	// V-Slice's countdown always gets to its end (a song started from a point has it before that point), and its scripts undo there
	// what they did when it started: a black frame over the screen that fades away at its end stayed. Skipped here, they're told it ended
	function countdownSkipped():Void
	{
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.onCallback('onCountdownSkipped', []);
		#end
	}

	private function generateStaticArrows(player:Int, hidden:Bool = false):Void
	{
		var strumLineX:Float = ClientPrefs.data.middleScroll ? STRUM_X_MIDDLESCROLL : STRUM_X;
		var down:Bool = downScrollOf(player == 1);
		var strumLineY:Float = down ? (FlxG.height - 150) : 50;
		StrumNote.vsliceHitbox = vsliceStrumSize();
		StrumNote.songRoom = StrumNote.vsliceHitbox;
		for (i in 0...totalColumns)
		{
			// FlxG.log.add(i);
			var targetAlpha:Float = strumAlphaFor(player);
			var played:Bool = (player == 1) != playAsOpponent;

			var babyArrow:StrumNote = new StrumNote(strumLineX, strumLineY, i, player);
			babyArrow.downScroll = down;
			if (hidden) babyArrow.alpha = 0;
			else if (!isStoryMode && !skipArrowStartTween)
			{
				//babyArrow.y -= 10;
				babyArrow.alpha = 0;
				FlxTween.tween(babyArrow, {/*y: babyArrow.y + 10,*/ alpha: targetAlpha}, 1, {ease: FlxEase.circOut, startDelay: 0.5 + (0.2 * i)});
			}
			else babyArrow.alpha = targetAlpha;

			if (player == 1)
				playerStrums.add(babyArrow);
			else
				opponentStrums.add(babyArrow);

			if(ClientPrefs.data.middleScroll && !played)
			{
				babyArrow.x += 310;
				if(i >= Std.int(totalColumns / 2)) { //Up and Right (the second half)
					babyArrow.x += FlxG.width / 2 + 25;
				}
			}

			strumLineNotes.add(babyArrow);
			babyArrow.playerPosition();

			// (playerPosition() puts the player's half a screen to the right, which with Middlescroll is the middle:
			// when the opponent is the one being played, that's the line that goes there)
			if(ClientPrefs.data.middleScroll && playAsOpponent) babyArrow.x += played ? FlxG.width / 2 : -FlxG.width / 2;

			// (the songs of V-Slice mods have theirs where V-Slice has them, 45 pixels to the left of Psych's: their scripts move one side
			// to a place they know, and it went over the other side. Not with Middlescroll, which V-Slice doesn't have)
			if(StrumNote.vsliceHitbox != null && !ClientPrefs.data.middleScroll && totalColumns == 4)
				babyArrow.x = funkin.play.notes.Strumline.startingMiddle(i, player == 1) - babyArrow.width / 2;
		}
		StrumNote.vsliceHitbox = null;
		layoutStrums(player);
		if(backend.TouchControls.touchLayout()) backend.TouchControls.layoutStrums(this, player);
		else if(player == 0)
		{
			wideHudShift = 0; //(new receptors: none of them was moved yet)
			fitWideHud();
		}

		// the look of the note style of the side, on the songs of V-Slice mods
		#if HSCRIPT_ALLOWED
		if(backend.VSliceScripts.active && funkin.play.PlayState.instance != null)
			(player == 1 ? funkin.play.PlayState.instance.chartPlayerStrumline : funkin.play.PlayState.instance.chartOpponentStrumline).styleReceptors();
		#end

		// (where the strumline put them: V-Slice's notes come from there, see StrumNote.homeX)
		for (strum in (player == 1 ? playerStrums : opponentStrums).members)
			if(strum != null) strum.setHome();
	}

	// The room a receptor of the song's note style takes on V-Slice, for the songs of its mods (see `StrumNote.vsliceHitbox`)
	function vsliceStrumSize():FlxPoint
	{
		if(SONG == null || SONG.vslice == null) return null;
		var styleId:String = (SONG.vslice.noteStyle != null) ? Std.string(SONG.vslice.noteStyle) : 'funkin';
		try
		{
			var style:funkin.play.notes.notestyle.NoteStyle = funkin.data.notestyle.NoteStyleRegistry.instance.fetchEntry(styleId);
			if(style == null) style = funkin.data.notestyle.NoteStyleRegistry.instance.fetchEntry('funkin');
			return (style != null) ? style.getStrumlineSize() : null;
		}
		catch(e:Dynamic)
		{
			trace('Could not read the receptors of the note style "$styleId": $e');
		}
		return null;
	}

	override function openSubState(SubState:FlxSubState)
	{
		// (the keystrokes, the judgement counter and the break timer are over everything: only the pause menu shows them, other screens would be under them)
		if (overlayGroup != null) overlayGroup.visible = Std.isOfType(SubState, PauseSubState);
stagesFunc(function(stage:BaseStage) stage.openSubState(SubState));
		if (paused)
		{
			if (FlxG.sound.music != null)
			{
				FlxG.sound.music.pause();
				vocals.pause();
				opponentVocals.pause();
			}
			#if VIDEOS_ALLOWED
			for (video in eventVideosPlaying) video.pause();
			#end
			// (the ones left on a V-Slice song's game over are what its scripts started when the player died, see `doDeathCheck()`)
			if(!Std.isOfType(SubState, GameOverSubstate) || SONG == null || SONG.vslice == null)
			{
				FlxTimer.globalManager.forEach(function(tmr:FlxTimer) if(!tmr.finished) tmr.active = false);
				FlxTween.globalManager.forEach(function(twn:FlxTween) if(!twn.finished) twn.active = false);
			}
		}

		super.openSubState(SubState);
	}

	public var canResync:Bool = true;
	override function closeSubState()
	{
		super.closeSubState();
		if (overlayGroup != null) overlayGroup.visible = true;

		stagesFunc(function(stage:BaseStage) stage.closeSubState());
		if (paused)
		{
			// ---> TELLS THE OTHER PLAYER TO UNPAUSE <---
			if (backend.NetworkManager.connected && !resumedByNetwork && !isDead && !endingSong) {
				backend.NetworkManager.send("UNPAUSE_GAME");
			}
			if (backend.NetworkManager.connected) backend.NetworkManager.log('resumed' + (resumedByNetwork ? ' (by the other player)' : '') + ' at ' + Math.round(Conductor.songPosition));
			resumedByNetwork = false;
			// -----------------------------------------

			if (FlxG.sound.music != null && !startingSong && canResync)
			{
				resyncVocals();
			}
			FlxTimer.globalManager.forEach(function(tmr:FlxTimer) if(!tmr.finished) tmr.active = true);
			FlxTween.globalManager.forEach(function(twn:FlxTween) if(!twn.finished) twn.active = true);
			#if VIDEOS_ALLOWED
			for (video in eventVideosPlaying) video.resume();
			#end
			#if HSCRIPT_ALLOWED
			var cutscenes:funkin.play.cutscene.CutscenePlayer = backend.VSliceScripts.playingCutscenes();
			if (cutscenes != null) cutscenes.resumeCutscene();
			#end

			paused = false;
			callOnScripts('onResume');
			resetRPC(startTimer != null && startTimer.finished);
		}
	}

	#if DISCORD_ALLOWED
	override public function onFocus():Void
	{
		super.onFocus();
		if (!paused && health > 0)
		{
			resetRPC(Conductor.songPosition > 0.0);
		}
	}

	override public function onFocusLost():Void
	{
		super.onFocusLost();

		// (not on test runs: their windows are kept out of the way, and lose the focus all the time)
		if (backend.NetworkManager.connected && !backend.NetworkManager.testLog && !paused && canPause && startedCountdown && !isDead) {
			openPauseMenu();
		}

		if (!paused && health > 0) discordPresence('paused');
	}
	#end

	// Updating Discord Rich Presence.
	public var autoUpdateRPC:Bool = true; //performance setting for custom RPC things
	function resetRPC(?showTime:Bool = false)
	{
		#if DISCORD_ALLOWED
		discordPresence('playing', showTime);
		#end
	}

	#if DISCORD_ALLOWED
	var discordShowsTime:Bool = false;
	var discordState:String = null;
	var discordCheck:Float = 0;

	/**
	 * What Discord shows while a song is played: the song with its difficulty and mod, the score as it goes (accuracy, misses or the
	 * full combo), and in the small picture's tooltip how it's played. `status`: 'playing', 'paused' or 'gameover'.
	 */
	function discordPresence(status:String, showTime:Bool = false):Void
	{
		if(!autoUpdateRPC || SONG == null) return;

		var online:Bool = backend.NetworkManager.connected;
		var song:String = SONG.song + ' (' + storyDifficultyText + ')';
		var details:String = (status == 'gameover') ? Language.getPhrase('discord_game_over', 'Game Over: {1}', [song]) : song;
		var mod:String = DiscordClient.modName(Mods.currentModDirectory);
		if(mod != null) details += ' · ' + mod;

		var state:String = switch(status)
		{
			case 'paused': Language.getPhrase('discord_paused', 'Paused · {1}', [discordStats()]);
			case 'gameover': Language.getPhrase('discord_deaths', 'Deaths: {1}', [deathCounter]);
			default: discordStats();
		}

		var how:String = online ? Language.getPhrase('discord_online', 'Online match')
			: (isStoryMode ? Language.getPhrase('discord_story', 'Story Mode: {1}', [WeekData.getCurrentWeek().weekName]) : Language.getPhrase('discord_freeplay', 'Freeplay'));
		var player:String = playAsOpponent ? ((dad != null) ? dad.curCharacter : null) : backend.PlayableCharacters.getCurrent().name;
		if(player != null && player.length > 0) how += ' · ' + Language.getPhrase('discord_playing_as', 'Playing as {1}', [player]);

		var picture:String = (status == 'playing') ? (online ? 'online' : 'playing') : status;
		discordShowsTime = (status == 'playing' && showTime);
		discordState = state;
		DiscordClient.setParty(online ? 2 : 0, online ? 2 : 0);
		DiscordClient.changePresence(details, state, picture, discordShowsTime, discordShowsTime ? songLength - Conductor.songPosition - ClientPrefs.data.noteOffset : 0, 'icon', how);
	}

	// "Score: 123,456 · 98.12% · FC" ("2 misses" instead of the full combo, "Botplay" when it plays by itself)
	function discordStats():String
	{
		if(cpuControlled) return Language.getPhrase('discord_botplay', 'Botplay');

		var text:String = Language.getPhrase('discord_score', 'Score: {1}', [flixel.util.FlxStringUtil.formatMoney(songScore, false)]);
		if(totalPlayed > 0)
		{
			text += ' · ' + CoolUtil.floorDecimal(ratingPercent * 100, 2) + '%';
			if(songMisses == 1) text += ' · ' + Language.getPhrase('discord_miss', '1 miss');
			else if(songMisses > 1) text += ' · ' + Language.getPhrase('discord_misses', '{1} misses', [songMisses]);
			else if(ratingFC != null && ratingFC.length > 0) text += ' · ' + ratingFC;
		}
		if(practiceMode) text += ' · ' + Language.getPhrase('discord_practice', 'Practice');
		return text;
	}

	// The score on Discord follows the song, a few seconds at a time (Discord takes a few changes every 20 seconds)
	function updateDiscordScore(elapsed:Float):Void
	{
		if(simulation != null) return;
		discordCheck += elapsed;
		if(discordCheck < 5) return;
		discordCheck = 0;
		if(!autoUpdateRPC || DiscordClient.scriptPresence || paused || isDead || !startedCountdown || discordState == null) return;
		if(discordStats() != discordState) discordPresence('playing', discordShowsTime);
	}
	#end

	// Where the song really is right now: the music's own time only moves from one block of sound to the next (see backend.SongClock).
	// A press judged by it was off by up to a whole block, a Bad or a Shit for a press right on time
	var songClock:backend.SongClock = new backend.SongClock();
	public function musicTime():Float
	{
		if(FlxG.sound.music == null) return 0;
		if(simulation != null) return Conductor.songPosition - Conductor.offset; //(the music isn't heard then)
		return songClock.read(FlxG.sound.music, playbackRate);
	}

	function resyncVocals():Void
	{
		if(finishTimer != null) return;

		trace('resynced vocals at ' + Math.floor(Conductor.songPosition));

		songClock.reset(); //(it's moved, or was stopped: what was known about it is from before)
		FlxG.sound.music.play();
		#if FLX_PITCH FlxG.sound.music.pitch = playbackRate; #end
		Conductor.songPosition = FlxG.sound.music.time + Conductor.offset;

		var checkVocals = [vocals, opponentVocals];
		for (voc in checkVocals)
		{
			// (each by its own length: a song can have only the opponent's vocals, and the player's being empty paused them for good)
			if (FlxG.sound.music.time < voc.length - 20)
			{
				voc.time = FlxG.sound.music.time - vocalOffsetOf(voc);
				#if FLX_PITCH voc.pitch = playbackRate; #end
				voc.play();
			}
			else voc.pause();
		}
	}

	/**
	 * How many milliseconds ahead of the instrumental the player's and the opponent's vocals are (V-Slice's `playerVoicesOffset` and
	 * `opponentVoicesOffset`, set by scripts through `PlayState.instance.vocals`).
	 */
	public var vocalsOffset:Float = 0;
	public var opponentVocalsOffset:Float = 0;

	function vocalOffsetOf(voc:FlxSound):Float
		return (voc == vocals) ? vocalsOffset : ((voc == opponentVocals) ? opponentVocalsOffset : 0);

	public var paused:Bool = false;
	public var canReset:Bool = true;
	var startedCountdown:Bool = false;
	var canPause:Bool = true;
	var freezeCamera:Bool = false;
	var allowDebugKeys:Bool = true;

	/**
	 * Takes out of Flixel's list the tweens a script destroyed while they were ending (`twn.destroy()` in its own `onComplete`, like
	 * a song's script does with its receptors). Destroying it takes its manager away, so the manager doesn't take it out when it
	 * ends: it stays in the list without its fields, and the next `FlxTween.cancelTweensOf()` (the rating, the icons, the receptors)
	 * stopped the game on a "Null Object Reference". On Psych it only stays there.
	 */
	static function dropDestroyedTweens():Void
	{
		@:privateAccess var list:Array<FlxTween> = FlxTween.globalManager._tweens;
		var i:Int = list.length;
		while (i-- > 0) if(list[i].manager == null) list.splice(i, 1);
	}

	/**
	 * The song being played hidden and fast up to a point ("Simulate Scripts" of the pause menu), null when it isn't.
	 */
	public var simulation:backend.SongSimulation = null;

	/**
	 * The next song opened is simulated from its start up to this time (milliseconds), -1 for none.
	 */
	public static var simulateOnStart:Float = -1;

	public function simulateTo(time:Float):Void
	{
		if(simulation != null || backend.NetworkManager.connected) return;
		if(songLength > 0) time = Math.min(time, songLength - 1000);
		simulation = new backend.SongSimulation(this, time);
	}

	// (called when it's over: the song goes on from here, with the notes about to come taken away like when skipping)
	public function simulationEnded():Void
	{
		if(health <= 0) health = 1;
		for (strums in [playableStrums, otherStrums])
			if(strums != null)
				for (strum in strums)
				{
					strum.playAnim('static');
					strum.resetAnim = 0;
				}
		if(startingSong) return;

		clearNotesBefore(Conductor.songPosition);
		setSongTime(Conductor.songPosition);
		if(ClientPrefs.data.resumeCountdown && subState == null && !paused) openPauseMenu(false, false, true);
	}

	override public function update(elapsed:Float)
	{
		if(simulateOnStart >= 0)
		{
			var time:Float = simulateOnStart;
			simulateOnStart = -1;
			simulateTo(time);
		}
		if(simulation != null && !simulation.stepping && !simulation.run(elapsed)) return;

		backend.FrameProfile.start(); //(the parts of a frame, for the test tool's --perf)
		dropDestroyedTweens();
		#if DISCORD_ALLOWED updateDiscordScore(elapsed); #end
		if (ClientPrefs.data.smoothHealthBar)
		{
			// '14 * elapsed' is how fast it slides:
			// a bigger number (14, 16) is faster and smoother.
			visualHealth = FlxMath.lerp(visualHealth, health, FlxMath.bound(elapsed * 14, 0, 1));
		}
		else
		{
			visualHealth = health;
		}
		
		if (healthBar != null && healthBar.enabled)
		{
			var shownHealth:Float = playAsOpponent ? (healthBar.bounds.min + healthBar.bounds.max) - visualHealth : visualHealth; //(the opponent's part of the bar is the one that grows)
			var newPercent:Null<Float> = FlxMath.remapToRange(FlxMath.bound(shownHealth, healthBar.bounds.min, healthBar.bounds.max), healthBar.bounds.min, healthBar.bounds.max, 0, 100);
			healthBar.percent = (newPercent != null ? newPercent : 0);
			if(funkin.play.PlayState.instance != null) funkin.play.PlayState.instance.syncHealthBar(shownHealth);
			
			if (iconsAnimations && iconP1 != null && iconP2 != null)
			{
				if(iconP1.autoUpdate) iconP1.updateIconAnim(healthBar.percent);
				if(iconP2.autoUpdate) iconP2.updateIconAnim(100 - healthBar.percent);
			}
		}
		
		if(funkin.play.PlayState.instance != null) funkin.play.PlayState.instance.syncScoreLayout();
		guardPlayableStrums();
		updateKeystrokes(elapsed);
		backend.FrameProfile.mark('start');

		if (laneUnderlays != null)
        {
            for (i in 0...laneUnderlays.length)
            {
                var strum:StrumNote = playableStrums.members[i];
                var lane:FlxSprite = laneUnderlays.members[i];

                if (strum != null && lane != null)
                {
                    lane.x = strum.x + (strum.width - lane.width) / 2;
                    lane.visible = showLaneUnderlay && strum.visible;
                    lane.alpha = strum.alpha * laneUnderlayAlpha;
                }
            }
        }
		if (otherLanes != null)
		{
			for (i in 0...otherLanes.length)
			{
				var strum:StrumNote = otherStrums.members[i];
				var lane:FlxSprite = otherLanes.members[i];
				if (strum == null || lane == null) continue;
				lane.x = strum.x + (strum.width - lane.width) / 2;
				lane.visible = showOtherLanes && strum.visible;
				lane.alpha = strum.alpha * laneUnderlayAlpha; //(they come in and go away with the receptors)
			}
		}

		if(!inCutscene && !paused && !freezeCamera) {
			FlxG.camera.followLerp = 0.04 * cameraSpeed * playbackRate;
			var idleAnim:Bool = (boyfriend.getAnimationName().startsWith('idle') || boyfriend.getAnimationName().startsWith('danceLeft') || boyfriend.getAnimationName().startsWith('danceRight'));
			if(!startingSong && !endingSong && idleAnim) {
				boyfriendIdleTime += elapsed;
				if(boyfriendIdleTime >= 0.15) { // Kind of a mercy thing for making the achievement easier to get as it's apparently frustrating to some playerss
					boyfriendIdled = true;
				}
			} else {
				boyfriendIdleTime = 0;
			}
		}
		// V-Slice's camera keeps following its point during cutscenes (only pausing stops it): its scripts move the point to have the
		// camera go there while one plays (Spooky Mix's OOGA BOOGEY intro). Psych's stops, and its scripts move the camera themselves
		else if(inCutscene && !paused && !freezeCamera && funkin.play.PlayState.instance != null) FlxG.camera.followLerp = 0.04 * playbackRate;
		else FlxG.camera.followLerp = 0;
		backend.FrameProfile.mark('camera');
		// (on V-Slice the health icons put themselves by the bar as the objects update, and only then the scripts get onUpdate: a script
		// that puts them somewhere of its own every frame (at the ends of the bar, VS Fliqpy's second week) is where they end up)
		var iconsBeforeScripts:Bool = backend.VSliceScripts.active && !backend.VSliceScripts.modulesOnly;
		if(iconsBeforeScripts)
		{
			updateIconsScale(elapsed);
			updateIconsPosition();
		}
		callOnScripts('onUpdate', [elapsed]);
		backend.FrameProfile.mark('onUpdate');

		var timedMembers = backend.FrameProfile.updateMembers(cast this, elapsed); //(only with --perf: each object timed)
		super.update(elapsed);
		backend.FrameProfile.restore(timedMembers);
		backend.FrameProfile.mark('objects');

		// ===============================================
		// ONLINE: THE OTHER PLAYER'S MESSAGES DURING THE SONG
		// ===============================================
		if (backend.NetworkManager.connected) playedOnline = true;
		else if (playedOnline) onlineConnectionLost();
		if (backend.NetworkManager.connected && !paused && !isDead) updateOnlineTime(elapsed);

		// (the other game can take forever to load, or never do it)
		if (syncWaitText != null && !multiplayerSynced && !endingSong && backend.NetworkManager.connected
			&& (controls.BACK || (controls.PAUSE && backend.TouchControls.menusTouched()))) {
			backend.NetworkManager.send("RETURN_TO_LOBBY");
			onlineBackToLobby();
			return;
		}

		if (backend.NetworkManager.connected && !paused && !isDead) {
			sendOnlineStats(elapsed);
			backend.OnlineGuard.update(elapsed);

			var msgs = backend.NetworkManager.getNewMessages();
			for (msg in msgs) {
				var data = msg.split("|");

				if (data[0] == "STATS") {
					updateOnlineStats(data);
				}
				else if (data[0] == "FINAL_STATS") {
					// (the other one's song ended a moment before this one's)
					otherFinalStats = data;
					updateOnlineStats(data);
				}
				else if (data[0] == "PLAYER_DIED") {
					backend.NetworkManager.log('the other player died: victory');
					persistentUpdate = false;
					persistentDraw = true;
					paused = true;
					openSubState(new states.VictorySubstate());
				}
				else if (data[0] == "HIT") {
					var nData:Null<Int> = backend.NetworkManager.readInt(data[1], 0, totalColumns - 1);
					if (nData != null) networkOpponentHit(nData, (data[2] == "1"));
				}
				else if (data[0] == "MISS") {
					var nData:Null<Int> = backend.NetworkManager.readInt(data[1], 0, totalColumns - 1);
					if (nData != null) networkOpponentMiss(nData, false, (data[2] == "1"));
				}
				else if (data[0] == "MISSPRESS") {
					var nData:Null<Int> = backend.NetworkManager.readInt(data[1], 0, totalColumns - 1);
					if (nData != null) networkOpponentMiss(nData, true);
				}
				else if (data[0] == "SYNC_HEALTH") {
					// ---> THE CLIENT TAKES THE HOST'S HEALTH <---
					if (!backend.NetworkManager.isHost) {
						var hostHealth = Std.parseFloat(data[1]);
						// The client turns it around, to its own side
						if (Math.isFinite(hostHealth)) health = 2.0 - hostHealth;
					}
				}
				else if (data[0] == "LOAD_FAILED") {
					// The other player couldn't open the song: both go back to the lobby
					onlineBackToLobby(Language.getPhrase('online_other_cant_open', "The other player couldn't open the song."));
				}
				else if (data[0] == "RETURN_TO_LOBBY" || data[0] == "RESULTS_LEFT") {
					// (once the other one finished the song, they're leaving its results: this one's song is about to end too)
					if (otherFinalStats == null) onlineBackToLobby(Language.getPhrase('online_other_left_song', "The other player went back to the lobby."));
				}
				// ===================================================
				// ---> NOVOS COMANDOS: VISUALIZANDO AS TECLAS <---
				// ===================================================
				else if (data[0] == "KEY_PRESS") {
					var nData:Null<Int> = backend.NetworkManager.readInt(data[1], 0, totalColumns - 1);
					if (nData == null) continue;
					var spr:StrumNote = otherStrums.members[nData];

					// Faz a setinha do inimigo brilhar (Pressed)
					if (spr != null && (spr.animation.curAnim == null || spr.animation.curAnim.name != 'confirm')) {
						spr.playAnim('pressed');
						spr.resetAnim = 0;
					}
					// (the character isn't posed here: on the other player's own screen a key with no note to hit doesn't move them,
					// and a hit comes as "HIT" just before this, with the note's own animation ("singLEFT-alt" of a sitting Luigi on
					// Alone), which a plain "singLEFT" here would have replaced)
				}
				else if (data[0] == "KEY_RELEASE") {
					var nData:Null<Int> = backend.NetworkManager.readInt(data[1], 0, totalColumns - 1);
					if (nData == null) continue;
					var spr:StrumNote = otherStrums.members[nData];

					// The opponent's receptor goes back to static when it lets go of the key
					if (spr != null && (spr.animation.curAnim == null || spr.animation.curAnim.name != 'confirm')) {
						spr.playAnim('static');
						spr.resetAnim = 0;
					}
				}
				// ===================================================
				// ---> SCREEN MESSAGES <---
				// ===================================================
				else if (data[0] == "PLAYER_READY") {
					if (!backend.OnlineGuard.sameChart(data[1])) {
						onlineBackToLobby(Language.getPhrase('online_guard_chart', "The chart of this song isn't the same in both games: one of them was changed."));
						break;
					}
					opponentReady = true;
					checkMultiplayerSync();
				}
				else if (backend.OnlineGuard.message(data)) {}
				else if (data[0] == "SYNC_START") {
					// O Host liberou a largada!
					multiplayerSynced = true;
					backend.NetworkManager.log('starting the countdown');
					startCountdown();
				}
				// ---> PAUSING ON BOTH SIDES <---
				else if (data[0] == "PAUSE_GAME") {
					if (!paused && canPause && startedCountdown) {
						openPauseMenu(true); // pauses without sending the message back
						// Both go on from the same point of the song: the one of who paused
						var pausedAt:Float = Std.parseFloat(data[1]);
						if (Math.isFinite(pausedAt) && !startingSong && pausedAt >= 0 && FlxG.sound.music != null && pausedAt <= FlxG.sound.music.length) seekWhilePaused(pausedAt);
					}
				}
				else if (data[0] == "UNPAUSE_GAME") {
					if (paused) {
						closeSubState(); // Closes the pause menu
					}
				}
				// ===================================================
			}
		}
		// ===============================================

		backend.FrameProfile.mark('online');
		setOnScripts('curDecStep', curDecStep);
		setOnScripts('curDecBeat', curDecBeat);
		backend.FrameProfile.mark('setOnScripts');

		if(botplayTxt != null && botplayTxt.visible) {
			botplaySine += 180 * elapsed;
			botplayTxt.alpha = 1 - Math.sin((Math.PI * botplaySine) / 180);
		}

		#if HSCRIPT_ALLOWED
		// (a skip asked for on the pause menu is done once the game goes on, like on V-Slice 0.9)
		if (!paused && backend.VSliceScripts.playingCutscenes() != null) backend.VSliceScripts.playingCutscenes().processQueuedSkip();
		#end

		if (controls.PAUSE && startedCountdown && canPause && scriptsLetPause())
		{
			var ret:Dynamic = callOnScripts('onPause', null, true);
			if(ret != LuaUtils.Function_Stop) {
				openPauseMenu();
			}
		}
		#if HSCRIPT_ALLOWED
		// (V-Slice 0.9: a mod's cutscenes before the countdown or at the end can be paused, to skip one or start it over)
		else if (controls.PAUSE && canPause && !paused && !backend.NetworkManager.connected && backend.VSliceScripts.playingCutscenes() != null && scriptsLetPause())
		{
			var ret:Dynamic = callOnScripts('onPause', null, true);
			if(ret != LuaUtils.Function_Stop) openPauseMenu(false, true);
		}
		#end

		if(!endingSong && !inCutscene && allowDebugKeys)
		{
			if (controls.justPressed('debug_1'))
				openChartEditor();
			else if (controls.justPressed('debug_2'))
				openCharacterEditor();
		}

		if (healthBar.bounds.max != null && health > healthBar.bounds.max)
			health = healthBar.bounds.max;

		if(!iconsBeforeScripts)
		{
			updateIconsScale(elapsed);
			updateIconsPosition();
		}

		if (startedCountdown && !paused)
		{
			Conductor.songPosition += elapsed * 1000 * playbackRate;
			if (Conductor.songPosition >= Conductor.offset)
			{
				var heard:Float = musicTime();
				Conductor.songPosition = FlxMath.lerp(heard + Conductor.offset, Conductor.songPosition, Math.exp(-elapsed * 5));
				var timeDiff:Float = Math.abs((heard + Conductor.offset) - Conductor.songPosition);
				if (timeDiff > 1000 * playbackRate)
					Conductor.songPosition = Conductor.songPosition + 1000 * FlxMath.signOf(timeDiff);
			}
		}

		if (startingSong)
		{
			if (startedCountdown && Conductor.songPosition >= Conductor.offset)
				startSong();
			else if(!startedCountdown)
				Conductor.songPosition = (scriptSongPosition != null) ? scriptSongPosition : -Conductor.crochet * 5 + Conductor.offset;
		}
		else if (!paused && updateTime)
		{
			var curTime:Float = Math.max(0, Conductor.songPosition - ClientPrefs.data.noteOffset);
			songPercent = (curTime / songLength);

			var songCalc:Float = (songLength - curTime);
			if(ClientPrefs.data.timeBarType == 'Time Elapsed') songCalc = curTime;

			var secondsTotal:Int = Math.floor(songCalc / 1000);
			if(secondsTotal < 0) secondsTotal = 0;

			if(ClientPrefs.data.timeBarType != 'Song Name')
			{
				if(cachedTimeSeconds != secondsTotal)
				{
					cachedTimeSeconds = secondsTotal;
					cachedTimeText = FlxStringUtil.formatTime(secondsTotal, false);
				}

				timeTxt.text = cachedTimeText;
			}
		}

		if (camZooming)
		{
			FlxG.camera.zoom = FlxMath.lerp(defaultCamZoom, FlxG.camera.zoom, Math.exp(-elapsed * 3.125 * camZoomingDecay * playbackRate));
			camHUD.zoom = FlxMath.lerp(defaultHUDZoom, camHUD.zoom, Math.exp(-elapsed * 3.125 * camZoomingDecay * playbackRate));
		}
		else if(bopsOffByScript) returnHUDZoom(elapsed);

		FlxG.watch.addQuick("secShit", curSection);
		FlxG.watch.addQuick("beatShit", curBeat);
		FlxG.watch.addQuick("stepShit", curStep);

		// RESET = Quick Game Over Screen
		if (!ClientPrefs.data.noReset && controls.RESET && canReset && !inCutscene && startedCountdown && !endingSong)
		{
			health = 0;
			trace("RESET = True");
		}
		doDeathCheck();
		backend.FrameProfile.mark('hud and song time');

		updateVelocityLanes();
		if (unspawnNotes.length > 0) //(the first one may be a null a script left: it is taken out below)
		{
			var time:Float = spawnTime * playbackRate;
			if(songSpeed < 1) time /= songSpeed;
			// (a side slower than the song shows its notes further ahead)
			var sides:funkin.play.PlayState = funkin.play.PlayState.instance;
			if(sides != null && sides.hasSideSpeeds())
			{
				var slowest:Float = Math.min(sides.chartPlayerStrumline.scrollSpeed, sides.chartOpponentStrumline.scrollSpeed);
				if(slowest > 0 && slowest < 1) time = Math.max(time, spawnTime * playbackRate / slowest);
			}
			else if(unspawnNotes[0] != null && unspawnNotes[0].multSpeed < 1) time /= unspawnNotes[0].multSpeed;
			// (a lane slowed down or stopped by a "ScrollVelocity" shows the notes further ahead: they come in sooner. Each side as far
			// as the slowest of its own lanes goes with the usual distance, like V-Slice 0.9's Strumline.updateNotes(): every lane gets
			// the same distance, not the one the lane before made longer)
			var sideTimes:Array<Float> = null;
			if(velocityLanes != null)
			{
				sideTimes = [time, time];
				for (side in 0...2)
					if(velocityLanes[side] != null)
						for (lane in velocityLanes[side])
							if(lane != null) sideTimes[side] = Math.max(sideTimes[side], lane.spawnTime(time) - Conductor.songPosition);
			}

			// (a V-Slice strumline a script gave a distance of its own: its notes come in that long before their time, the others'
			// as usual. The list is in order of time: what's further than the longest of them waits)
			var ownTimes:Array<Null<Float>> = customSpawnTimes();
			// (a side's own distance goes further too when its lanes are slowed down, like on V-Slice 0.9)
			if(ownTimes != null && velocityLanes != null)
				for (side in 0...2)
					if(ownTimes[side] != null && velocityLanes[side] != null)
					{
						var own:Float = ownTimes[side];
						for (lane in velocityLanes[side]) if(lane != null) own = Math.max(own, lane.spawnTime(ownTimes[side]) - Conductor.songPosition);
						ownTimes[side] = own;
					}
			var longest:Float = time;
			if(sideTimes != null) for (side in sideTimes) if(side > longest) longest = side;
			if(ownTimes != null) for (own in ownTimes) if(own != null && own > longest) longest = own;
			var at:Int = 0;
			while (at < unspawnNotes.length)
			{
				var dunceNote:Note = unspawnNotes[at];
				if(dunceNote == null || !dunceNote.exists || !dunceNote.alive)
				{
					unspawnNotes.splice(at, 1); //(killed or taken out by a script before it came in)
					continue;
				}
				if(dunceNote.strumTime - Conductor.songPosition >= longest) break;
				var side:Int = dunceNote.mustPress ? 1 : 0;
				var own:Null<Float> = (ownTimes != null) ? ownTimes[side] : null;
				if(own == null && sideTimes != null) own = sideTimes[side];
				if(dunceNote.strumTime - Conductor.songPosition >= ((own != null) ? own : time))
				{
					at++;
					continue;
				}
				notes.insert(0, dunceNote);
				dunceNote.spawned = true;
				if(backend.TouchControls.touchLayout()) backend.TouchControls.fitNote(this, dunceNote);
				#if HSCRIPT_ALLOWED
				// V-Slice's buildNoteSprite places the head before onNoteIncoming.
				// Let scripts offset that position, including on touch layouts.
				if(backend.VSliceScripts.active && !dunceNote.isSustainNote && dunceNote.copyX)
				{
					var receptor = strumOf(dunceNote);
					if(receptor != null) dunceNote.x = dunceNote.laneX(receptor);
				}
				#end

				if (dunceNote.isSustainNote) {
					dunceNote.cameras = [sustainCamera()];
				} else {
					dunceNote.cameras = [camHUD];
				}
				if (hiddennotes) {
					dunceNote.visible = false; 
				}

				callOnLuas('onSpawnNote', [notes.members.indexOf(dunceNote), dunceNote.noteData, dunceNote.noteType, dunceNote.isSustainNote, dunceNote.strumTime]);
				callOnHScript('onSpawnNote', [dunceNote]);

				// (a script may have taken it out of the list itself, or moved it: -1 would take out the song's last note)
				var index:Int = unspawnNotes.indexOf(dunceNote);
				if(index > -1) unspawnNotes.splice(index, 1);
			}
		}
		backend.FrameProfile.mark('note spawn');

		if (generatedMusic)
		{
			// (the touch layout's receptors where it put them, whatever a script did this frame: see TouchControls.holdLayout())
			if(backend.TouchControls.touchLayout()) backend.TouchControls.holdLayout(this);
			if(!inCutscene)
			{
				if(!cpuControlled && simulation == null)
					keysCheck();
				else
					playerDance();
				extrasBackToIdle();

				#if HSCRIPT_ALLOWED
				var patchedNotes = hxc.HxcPatches.any ? backend.VSliceScripts.beforeNotes() : null;
				#end
				if(notes.length > 0)
				{
					if(startedCountdown)
					{
						if(playAsOpponent) guardPlayableStrums(); // Before notes follow positions changed by this frame's scripts or tweens.
						var fakeCrochet:Float = (60 / SONG.bpm) * 1000;
						var i:Int = 0;
						while(i < notes.length)
						{
							var daNote:Note = notes.members[i];
							if(daNote == null)
							{
								i++;
								continue;
							}
							// (a note a script killed, like V-Slice scripts do to the ones they want gone: it goes away with no hit and no
							// miss, as on V-Slice. Left there, it was looked at again and again and the game froze)
							if(!daNote.exists || !daNote.alive)
							{
								invalidateNote(daNote);
								continue;
							}
							#if HSCRIPT_ALLOWED
							if(patchedNotes != null && backend.VSliceScripts.notesHeld[daNote.mustPress ? 1 : 0])
							{
								i++;
								continue;
							}
							#end

							var strum:StrumNote = strumOf(daNote);
							if(strum == null)
							{
								// a note for a receptor that isn't there (taken out by a script, or a direction the chart shouldn't have)
								i++;
								continue;
							}
							if(playAsOpponent && daNote.playable) guardPlayableNote(daNote, strum);
							daNote.followStrumNote(strum, fakeCrochet, songSpeed / playbackRate);
							if(strum.notesFollowView)
							{
								if(daNote.cameras != strum.cameras) daNote.cameras = strum.cameras;
								daNote.scrollFactor.copyFrom(strum.scrollFactor);
							}
							if ((noteFadeIn || noteFadeOut) && daNote.playable) daNote.alpha *= fadeOf(daNote, strum);

							if(daNote.playable)
							{
								if((cpuControlled || (simulation != null && !daNote.ignoreNote)) && !daNote.blockHit && daNote.canBeHit && (daNote.isSustainNote || daNote.strumTime <= Conductor.songPosition))
									goodNoteHit(daNote);
							}
							else if (daNote.wasGoodHit && !daNote.hitByOpponent && !daNote.ignoreNote)
							{
								// Online, the other player says when it hit the note (not the extra characters' receptors the computer plays)
								if (!backend.NetworkManager.connected || daNote.cpuStrumNote) {
									opponentNoteHit(daNote);
								}
							}

							if(daNote.isSustainNote && strum.sustainReduce) daNote.clipToStrumNote(strum);

							// Kill extremely late notes and cause misses
							// (online, the other player's notes wait for their "HIT" or "MISS" a bit longer: it comes as late as the network
							// is. Gone before it came, a hit was only half done and a miss took the next note of that direction away)
							var killOffset:Float = noteKillOffset;
							if (!daNote.playable && backend.NetworkManager.connected) killOffset += (backend.NetworkManager.latency + 150) * playbackRate;
							// (a note of the computer's whose hit a V-Slice script called off is the script's to deal with: on V-Slice it stays until it's
							// past its hit window, which scripts that have the one playing hit those notes count a miss from (VS Fliqpy's 8 keys).
							// Taken away sooner it was never missed)
							if (!daNote.playable && daNote.extraData.exists('vsliceCancelled'))
								killOffset = Math.max(killOffset, (funkin.util.Constants.HIT_WINDOW_MS + 100) * playbackRate);
							if (Conductor.songPosition - daNote.strumTime > killOffset)
							{
								if (daNote.playable && !daNote.ignoreNote && !endingSong && (daNote.tooLate || !daNote.wasGoodHit))
								{
									if (!cpuControlled) noteMiss(daNote);
									else botNoteMiss(daNote);
								}

								daNote.active = daNote.visible = false;
								invalidateNote(daNote);
							}
							if(daNote.exists) i++;
						}
					}
					else
					{
						notes.forEachAlive(function(daNote:Note)
						{
							daNote.canBeHit = false;
							daNote.wasGoodHit = false;
						});
					}
				}
				#if HSCRIPT_ALLOWED
				if(patchedNotes != null) backend.VSliceScripts.afterNotes(patchedNotes);
				#end
			}
			checkEventNote();
		}
		keyboardPresses.resize(0);
		keyboardReleases.resize(0);

		#if debug
		if(!endingSong && !startingSong) {
			if (FlxG.keys.justPressed.ONE) {
				KillNotes();
				FlxG.sound.music.onComplete();
			}
			if(FlxG.keys.justPressed.TWO) { //Go 10 seconds into the future :O
				setSongTime(Conductor.songPosition + 10000);
				clearNotesBefore(Conductor.songPosition);
			}
		}
		#end

		setOnScripts('botPlay', cpuControlled);
		#if LUA_ALLOWED
		// (variables older versions kept up to date for their scripts)
		if(luaArray.length > 0 && camFollow != null)
		{
			setOnLuas('cameraX', camFollow.x);
			setOnLuas('cameraY', camFollow.y);
			setOnLuas('ghostMisses', songMisses);
		}
		#end
		#if HSCRIPT_ALLOWED
		if(hscriptArray.length > 0 && camFollow != null)
		{
			setOnHScript('cameraX', camFollow.x);
			setOnHScript('cameraY', camFollow.y);
		}
		#end
		backend.FrameProfile.mark('notes');
		callOnScripts('onUpdatePost', [elapsed]);
		backend.FrameProfile.mark('onUpdatePost');
		dropEmptyShaderFilters();
		guardPlayableStrums(); //(what scripts did on this frame is seen before it's drawn)
		guardPlayableNotesLate();
		guardPlayableHud(elapsed);
        
        if (susWiggle != null) 
        {
            // framerate independent decay, same speed the old per-frame lerp had at 75 FPS
            var decay:Float = FlxMath.bound(elapsed * (sustainWiggle ? 2.625 : 9), 0, 1);
            susWiggle.waveAmplitude = FlxMath.lerp(susWiggle.waveAmplitude, 0, decay);
            susWiggle.waveFrequency = FlxMath.lerp(susWiggle.waveFrequency, 0, decay);
            susWiggle.update(elapsed);

            // the filter is an extra render pass for camSus, drop it once the wiggle is turned off and has faded out
            setSusWiggleFilter(susCameraInUse);
            moveSustainsToTheirCamera();
        }

        if (camHUD != null) {
            keepNoteCamerasUnderHud();
            if (camSus != null) copyHudCamera(camSus);
            if (camLanes != null) copyHudCamera(camLanes);
            if (camHUDUnder != null)
            {
                copyHudCamera(camHUDUnder);
                // (empty while the long notes are on the HUD's: not drawn then. A turned camera costs the graphics card more to cut)
                if (!susCameraInUse) camHUDUnder.visible = false;
            }
        }
		keepOverlayOnTop();

        //notes.forEachAlive(function(note:Note) {
           // if (note.isSustainNote) {
             //   note.cameras = [camSus];
            //} else {
              //  note.cameras = [camHUD]; 
            //}
			//if (hiddennotes) {
             //   note.visible = false; 
            //}
        //});

        updateBreakTimer(elapsed);
        updateScrollSwap(elapsed);

		// (online test runs write the health down once a second)
		if (backend.NetworkManager.testLog && backend.NetworkManager.connected && Std.int(Conductor.songPosition / 1000) != _lastHealthLog)
		{
			_lastHealthLog = Std.int(Conductor.songPosition / 1000);
			backend.NetworkManager.log('health ' + FlxMath.roundDecimal(health, 3) + ' at ' + _lastHealthLog + 's');
		}

		if (iconBop != _wasIconBop) 
        {
            if (!iconBop) 
            {
                FlxTween.cancelTweensOf(iconP1, ['angle']);
                FlxTween.cancelTweensOf(iconP2, ['angle']);
                
                FlxTween.tween(iconP1, {angle: 0}, 0.25, {ease: FlxEase.circOut});
                FlxTween.tween(iconP2, {angle: 0}, 0.25, {ease: FlxEase.circOut});
            }
            _wasIconBop = iconBop;
        }
		if (speedMiss && songMisses > _previousMisses)
        {
            // the playbackRate setter already updates the pitch of the music and vocals
            if (playbackRate < 2.0)
                playbackRate = Math.min(2.0, playbackRate + 0.05 * (songMisses - _previousMisses));

            _previousMisses = songMisses;
        }

		// ===============================================
		// ONLINE: THE NICKNAMES FOLLOW THE CHARACTERS
		// ===============================================
		if (backend.NetworkManager.connected && myNameTxt != null && oppNameTxt != null) {
			var myChar:Character = playableCharacter; // Se "Play as Opponent" for True, myChar vira o Dad automaticamente
			var oppChar:Character = otherCharacter;

			if (myChar != null) {
				myNameTxt.x = myChar.getGraphicMidpoint().x - (myNameTxt.width / 2);
				myNameTxt.y = myChar.y - 60; // 60 pixels over the character's head
			}
			if (oppChar != null) {
				oppNameTxt.x = oppChar.getGraphicMidpoint().x - (oppNameTxt.width / 2);
				oppNameTxt.y = oppChar.y - 60;
			}
		}
	}

	// Only publish a copy when the list changes. Mods can edit the HUD or a secondary camera's filters in place.
	final pendingSusFilters:Array<openfl.filters.BitmapFilter> = [];

	function setSusWiggleFilter(enable:Bool)
	{
		susWiggleFilterOn = enable;
		if (camSus == null) return;

		// the HUD's own (shaders scripts put on it) go on the long notes too, they're part of it. Not while the long notes aren't on it
		var filters = pendingSusFilters;
		filters.resize(0);
		if (enable) filters.push(susWiggleFilter);
		if (enable && camHUD != null && camHUD.filtersEnabled && camHUD.filters != null)
			for (filter in camHUD.filters)
				if (filter != null) filters.push(filter);
		if (!sameFilters(camSus.filters, filters)) camSus.filters = filters.copy();
	}

	static function sameFilters(a:Array<openfl.filters.BitmapFilter>, b:Array<openfl.filters.BitmapFilter>):Bool
	{
		var lengthA:Int = (a != null) ? a.length : 0;
		var lengthB:Int = (b != null) ? b.length : 0;
		if (lengthA != lengthB) return false;
		for (i in 0...lengthA)
			if (a[i] != b[i]) return false;
		return true;
	}

	// The long notes (and the lanes under them) are on cameras of their own, right under the HUD's. Mods made before those cameras
	// existed put cameras of their own in the list and take the HUD's out and back on top ("camHUD" and "camOther" over a camera
	// for the characters): the long notes stayed under the new ones, behind the characters (Gorefield's Bigotes). They're put back
	// under the HUD's whenever that happens, as if they were part of it
	// The overlay's camera (keystrokes, judgement counter, break timer) goes back on top when a song adds a camera of its own, or takes the HUD's out
	// and puts them back over the rest
	function keepOverlayOnTop():Void
	{
		if (camOverlay == null) return;
		var list:Array<FlxCamera> = FlxG.cameras.list;
		var index:Int = list.indexOf(camOverlay);
		if (index < 0 || index == list.length - 1) return;
		FlxG.cameras.remove(camOverlay, false);
		FlxG.cameras.add(camOverlay, false);
	}

	final noteCameraOrder:Array<FlxCamera> = [];

	function keepNoteCamerasUnderHud():Void
	{
		var list:Array<FlxCamera> = FlxG.cameras.list;
		var hud:Int = list.indexOf(camHUD);
		if (hud < 0) return;

		var ours = noteCameraOrder;
		ours.resize(0);
		if (camLanes != null && camLanes.flashSprite != null) ours.push(camLanes);
		if (camHUDUnder != null && camHUDUnder.flashSprite != null) ours.push(camHUDUnder);
		if (camSus != null && camSus.flashSprite != null) ours.push(camSus);
		if (ours.length < 1) return;

		var placed:Bool = hud >= ours.length;
		for (i => camera in ours)
			if (placed && list[hud - ours.length + i] != camera) placed = false;
		if (placed) return;

		// (flixel has no way to put a camera between others: the ones from there on are taken out and put back in order)
		var first:Int = hud;
		for (camera in ours)
		{
			var index:Int = list.indexOf(camera);
			if (index > -1 && index < first) first = index;
		}
		var moved:Array<FlxCamera> = [for (camera in list.slice(first)) if (!ours.contains(camera)) camera];
		@:privateAccess var defaults:Array<FlxCamera> = FlxG.cameras.defaults;
		var drawTargets:Map<FlxCamera, Bool> = [for (camera in moved.concat(ours)) camera => defaults.contains(camera)];
		for (camera in ours) if (list.contains(camera)) FlxG.cameras.remove(camera, false);
		for (camera in moved) FlxG.cameras.remove(camera, false);
		for (camera in moved)
		{
			if (camera == camHUD)
				for (own in ours) FlxG.cameras.add(own, drawTargets.get(own));
			FlxG.cameras.add(camera, drawTargets.get(camera));
		}
	}

	var videoCover:backend.VideoCover = new backend.VideoCover();

	override function draw()
	{
		if(simulation != null) return; //(it covers the screen)
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.drawStage(this);
		#end

		// (and again after the scripts' onUpdatePost, the last ones that could move them)
		if(generatedMusic && backend.TouchControls.touchLayout()) backend.TouchControls.holdLayout(this);

		// What's drawn on the HUD before the notes goes under the long notes (see backend.HudCamera), when that camera is being shown
		var hud:backend.HudCamera = Std.downcast(camHUD, backend.HudCamera);
		var under:Bool = hud != null && susCameraInUse && camHUDUnder != null && FlxG.cameras.list.contains(camHUDUnder) && hudLayerMark != null && members.contains(hudLayerMark);
		if (hud != null) hud.drawInto = under ? camHUDUnder : null;

		// (and the cameras that go with the HUD's shake with it: it moves its picture after it's updated)
		if (camHUD != null && camHUD.flashSprite != null)
			for (camera in [camHUDUnder, camSus, camLanes])
				if (camera != null && camera.flashSprite != null)
				{
					camera.flashSprite.x = camHUD.flashSprite.x;
					camera.flashSprite.y = camHUD.flashSprite.y;
				}

		// (the ratings and combo numbers on the game's camera go over everything on it, whatever the song puts there after them.
		// Not when the song isn't drawn: the ones left when the player dies were seen over the game over)
		var ratingsOnTop:Bool = (persistentDraw || subState == null) && scoreCamera == 'Game' && comboGroup != null && comboGroup.visible && comboGroup.exists && members.contains(comboGroup);
		if (ratingsOnTop) comboGroup.visible = false;
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		// (the scripts' messages too: a cutscene's video, put on the same camera after them, hid an error until it was gone)
		var messagesOnTop:Bool = (persistentDraw || subState == null) && luaDebugGroup != null && luaDebugGroup.visible && luaDebugGroup.exists
			&& luaDebugGroup.getFirstAlive() != null && members.contains(luaDebugGroup);
		if (messagesOnTop) luaDebugGroup.visible = false;
		#end
		// (a video over the whole screen: what's behind it isn't drawn)
		videoCover.begin(this, inCutscene && videoCutscene != null);
		// (with the test tool's --perf: each object timed, see backend.FrameProfile)
		if (!backend.FrameProfile.drawMembers(this)) super.draw();
		if (ratingsOnTop)
		{
			comboGroup.visible = true;
			comboGroup.draw();
		}
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		if (messagesOnTop)
		{
			luaDebugGroup.visible = true;
			// (on the camera of the cutscene's video, which can be one over theirs)
			var theirs = luaDebugGroup.cameras;
			#if VIDEOS_ALLOWED
			if (videoCutscene != null && videoCutscene.cameras != null) luaDebugGroup.cameras = videoCutscene.cameras;
			#end
			luaDebugGroup.draw();
			luaDebugGroup.cameras = theirs;
		}
		#end
		videoCover.end();
		if (hud != null) hud.drawInto = null;

		// (the wiggle is a pass over the whole screen each frame, even with no long note on it: a lot for a phone's graphics card)
		if (camSus != null && camSus.flashSprite != null) camSus.flashSprite.visible = camSus.visible && !sustainCameraEmpty();
	}

	// If there's nothing to see on the long notes' camera. Not with the HUD's shaders on it too: one can draw over nothing
	@:access(flixel.FlxCamera)
	function sustainCameraEmpty():Bool
	{
		return camSus._headOfDrawStack == null && camSus.bgColor.alpha == 0 && camSus.canvas.numChildren == 0 && camSus.flashSprite.numChildren <= 1
			&& camSus._fxFlashAlpha <= 0 && camSus._fxFadeAlpha <= 0
			&& camSus.filters != null && camSus.filters.length == 1 && camSus.filters[0] == susWiggleFilter;
	}

	// The long notes (and the lanes under them) are on cameras of their own, under the HUD's: they're made to look at the same place
	function copyHudCamera(camera:FlxCamera)
	{
		camera.zoom = camHUD.zoom;
		camera.visible = camHUD.visible;
		backend.Camera3D.copy(camHUD, camera); //(turned in 3D with it: setCamera3D)
		camera.x = camHUD.x;
		camera.y = camHUD.y;
		camera.alpha = camHUD.alpha;
		camera.angle = camHUD.angle;
		camera.color = camHUD.color;
		camera.scroll.copyFrom(camHUD.scroll);
		camera.flashSprite.scaleX = camHUD.flashSprite.scaleX;
		camera.flashSprite.scaleY = camHUD.flashSprite.scaleY;
		// (the HUD's shaders, on the part of it under the long notes only while there's one: they'd be done twice for nothing)
		if (camera != camSus)
		{
			var wanted = camHUD.filtersEnabled && (camera != camHUDUnder || susCameraInUse) ? camHUD.filters : null;
			if (!sameFilters(camera.filters, wanted)) camera.filters = wanted == null ? [] : wanted.copy();
		}
	}

	function updateBreakTimer(elapsed:Float)
	{
		var wasResting:Bool = isResting;
		computeBreak(elapsed);
		if (restCountdownTxt.alpha > 0) placeBreakTimer();

		// scripts are told when a break starts ("onBreakStart", with how long it is in seconds) and ends ("onBreakEnd")
		if (isResting != wasResting)
		{
			if (isResting) callOnScripts('onBreakStart', [maxRestTime]);
			else callOnScripts('onBreakEnd', []);
		}
	}

	/**
	 * Puts the break timer with the receptors being played, wherever they are: songs that move them (Malediction, Obey, Oh God No...)
	 * left it where they were at the start. The same distance as always: 150 under them when they're at the top, 100 over them at the bottom.
	 */
	function placeBreakTimer()
	{
		var strums = playableStrums;
		if (strums == null) return;

		var count:Int = 0;
		var centerX:Float = 0;
		var top:Float = 0;
		var height:Float = 0;
		for (strum in strums.members)
		{
			if (strum == null || !strum.exists || !strum.visible) continue;
			centerX += strum.x + strum.width / 2;
			top += strum.y;
			height += strum.height;
			count++;
		}
		if (count < 1) return;
		centerX /= count;
		top /= count;
		height /= count;

		// (the receptors are on the HUD's camera, which can be zoomed or moved, and the timer is on the overlay's: where they're seen)
		var zoom:Float = camHUD.zoom;
		centerX = (centerX - camHUD.scroll.x - FlxG.width / 2) * zoom + FlxG.width / 2 + camHUD.x;
		top = (top - camHUD.scroll.y - FlxG.height / 2) * zoom + FlxG.height / 2 + camHUD.y;
		height *= zoom;

		var startY:Float = (top + height / 2 < FlxG.height / 2) ? top + 150 : top - 100;
		startY = FlxMath.bound(startY, 40, FlxG.height - 80); //(still on the screen when the receptors aren't)

		layoutBreakTimer(centerX, startY);
	}

	/** The bar and the seconds beside it, together around this point. **/
	function layoutBreakTimer(centerX:Float, centerY:Float)
	{
		// (room for the number the break started with: the bar doesn't move when it goes from 10 to 9)
		var numbers:Float = (Std.string(Math.ceil(maxRestTime)).length + 1) * restCountdownTxt.size * 0.6;
		var gap:Float = 6;
		var all:Float = restportrait.width + gap + numbers;
		var left:Float = FlxMath.bound(centerX - all / 2, 10, Math.max(10, FlxG.width - all - 10));

		restportrait.setPosition(left, centerY - restportrait.height / 2);
		restTimerBar.setPosition(left + (restportrait.width - restTimerBar.width) / 2, centerY - restTimerBar.height / 2);
		restCountdownTxt.setPosition(left + restportrait.width + gap, centerY - restCountdownTxt.height / 2);
	}

	var breakNextNote:Note = null;
	var breakNextFrames:Int = 0;
	var breakNextListLength:Int = 0;

	inline function countsForBreak(note:Note, songPos:Float):Bool
		return note != null && note.alive && note.playable && !note.ignoreNote && !note.hitCausesMiss && note.strumTime > songPos;

	function computeBreak(elapsed:Float)
	{
		// (the notes that have to be hit: not the ones that are there to be avoided)
		var songPos:Float = Conductor.songPosition;
		var nextNoteTime:Float = -1;
		for (note in notes.members)
		{
			if (note != null && note.alive && note.playable && !note.ignoreNote && !note.hitCausesMiss && note.strumTime > songPos && (nextNoteTime == -1 || note.strumTime < nextNoteTime))
				nextNoteTime = note.strumTime;
		}

		if (nextNoteTime == -1)
		{
			// (the one found last time while it's still the next one: an opponent's solo has hundreds of notes before it, that were looked
			// at again every frame. Looked for again when the list grows (going back in the song, notes added by a script), when it stops
			// being one, and every 30 frames anyway, for what a script changes on the notes before it)
			var next:Note = breakNextNote;
			if (next == null || breakNextFrames >= 30 || unspawnNotes.length > breakNextListLength || next.spawned || !countsForBreak(next, songPos))
			{
				next = null;
				for (note in unspawnNotes)
				{
					// (the same notes as above: one a script killed or left null on the list isn't one)
					if (countsForBreak(note, songPos))
					{
						next = note;
						break;
					}
				}
				breakNextFrames = 0;
			}
			else breakNextFrames++;
			breakNextNote = next;
			breakNextListLength = unspawnNotes.length;
			if (next != null) nextNoteTime = next.strumTime;
		}
		else breakNextNote = null;

		// in real seconds: the song's own ones go faster or slower with the playback rate
		var timeLeft:Float = (nextNoteTime != -1) ? (nextNoteTime - songPos) / 1000 / playbackRate : 0;
		var fadeIn:Bool = false;
		if (timeLeft > 0)
		{
			if (timeLeft >= 3.0 && (!isResting || timeLeft > maxRestTime))
			{
				isResting = true;
				maxRestTime = timeLeft;
			}
			else if (timeLeft < 0.1) isResting = false;

			restCountdownTxt.text = Math.ceil(timeLeft) + "s";
			if (maxRestTime > 0) restTimerBar.filled = FlxMath.bound(timeLeft / maxRestTime, 0, 1);

			fadeIn = (isResting && timeLeft > 1.5 && maxRestTime >= 3.0);
		}
		else isResting = false;

		// (not before the countdown: the song isn't going yet, a loading screen or the online wait would show it counting down)
		if (!showBreakTimer || !startedCountdown) fadeIn = false;
		var newAlpha:Float = FlxMath.bound(restCountdownTxt.alpha + (fadeIn ? elapsed : -elapsed) / 1.5, 0, 1);
		restCountdownTxt.alpha = restTimerBar.alpha = restportrait.alpha = newAlpha;
	}

	public dynamic function updateIconsScale(elapsed:Float)
	{
		// (not when a script made the icon stop bopping, `bopEvery = 0`: it handles its size itself)
		if(iconP1.autoUpdate && iconP1.bopEvery != 0)
		{
			var mult:Float = FlxMath.lerp(iconP1.targetScale, iconP1.scale.x, Math.exp(-elapsed * 9 * playbackRate));
			iconP1.scale.set(mult, mult);
			iconP1.updateHitbox();
		}

		if(iconP2.autoUpdate && iconP2.bopEvery != 0)
		{
			var mult:Float = FlxMath.lerp(iconP2.targetScale, iconP2.scale.x, Math.exp(-elapsed * 9 * playbackRate));
			iconP2.scale.set(mult, mult);
			iconP2.updateHitbox();
		}
	}

	public dynamic function updateIconsPosition()
    {
        var iconOffset:Int = 26;
        
        // (the bop's size, the same for an animated icon scaled down to fit)
        var bopP1:Float = iconP1.scale.x / iconP1.targetScale;
        var bopP2:Float = iconP2.scale.x / iconP2.targetScale;
        if(iconP1.autoUpdate && !iconP1.positionsItself) iconP1.x = healthBar.barCenter + (150 * bopP1 - 150) / 2 - iconOffset;
        if(iconP2.autoUpdate && !iconP2.positionsItself) iconP2.x = healthBar.barCenter - (150 * bopP2) / 2 - iconOffset * 2;
        if(SONG != null && SONG.vslice != null && healthBar.bgApart)
        {
            iconP1.followVSliceBar(healthBar, true);
            iconP2.followVSliceBar(healthBar, false);
        }
        // (V-Slice's icons of the scripts, the ones in the place of these too, place themselves: see HealthIcon.positionsItself)
        HealthIcon.placeOwnIcons();
    }

	var iconsAnimations:Bool = true;
	function set_health(value:Float):Float 
	{
		health = FlxMath.roundDecimal(value, 5);
		return health;
	}

	// If a V-Slice song's scripts let the player pause now (`gameplayState.allowPause`...): only ever stops a pause
	inline function scriptsLetPause():Bool
	{
		#if HSCRIPT_ALLOWED
		return backend.VSliceScripts.mayPause();
		#else
		return true;
		#end
	}

	function openPauseMenu(fromNetwork:Bool = false, cutscene:Bool = false, counting:Bool = false)
	{
		if (backend.NetworkManager.connected && !fromNetwork) {
			backend.NetworkManager.send("PAUSE_GAME|" + Conductor.songPosition);
		}
		if (backend.NetworkManager.connected) backend.NetworkManager.log('paused at ' + Math.round(Conductor.songPosition) + (fromNetwork ? ' (by the other player)' : ''));
		// ---------------------------------------------

		FlxG.camera.followLerp = 0;
		persistentUpdate = false;
		persistentDraw = true;
		paused = true;

		if(FlxG.sound.music != null) {
			FlxG.sound.music.pause();
			vocals.pause();
			opponentVocals.pause();
		}
		if(!cpuControlled)
		{
			for (note in playableStrums)
				if(note.animation.curAnim != null && note.animation.curAnim.name != 'static')
				{
					note.playAnim('static');
					note.resetAnim = 0;
				}
		}
		var pauseMenu:PauseSubState = new PauseSubState();
		pauseMenu.countAtOnce = counting;
		#if HSCRIPT_ALLOWED
		if(cutscene)
		{
			pauseMenu.cutsceneMode = true;
			backend.VSliceScripts.playingCutscenes().pauseCutscene();
		}
		#end
		openSubState(pauseMenu);

		#if DISCORD_ALLOWED
		discordPresence('paused');
		#end
	}

	function openChartEditor()
	{
		canResync = false;
		FlxG.camera.followLerp = 0;
		persistentUpdate = false;
		chartingMode = true;
		paused = true;

		if(FlxG.sound.music != null)
			FlxG.sound.music.stop();
		if(vocals != null)
			vocals.pause();
		if(opponentVocals != null)
			opponentVocals.pause();

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Chart Editor", null, null, true);
		DiscordClient.resetClientID();
		#end

		MusicBeatState.switchState(new ChartingState());
	}

	function openCharacterEditor()
	{
		canResync = false;
		FlxG.camera.followLerp = 0;
		persistentUpdate = false;
		paused = true;

		if(FlxG.sound.music != null)
			FlxG.sound.music.stop();
		if(vocals != null)
			vocals.pause();
		if(opponentVocals != null)
			opponentVocals.pause();

		#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end
		MusicBeatState.switchState(new CharacterEditorState(SONG.player2));
	}

	public var isDead:Bool = false; //Don't mess with this on Lua!!!
	public var gameOverTimer:FlxTimer;
	function doDeathCheck(?skipHealthCheck:Bool = false) {
		if (simulation != null) return false;
		if (((skipHealthCheck && instakillOnMiss) || health <= 0) && !practiceMode && !isDead && gameOverTimer == null)
		{
			// (V-Slice stops nothing when the player dies: what its scripts start right then, a timer that takes a shader off who died, goes on)
			var vsliceSong:Bool = (SONG != null && SONG.vslice != null);
			var oldTimers:Array<FlxTimer> = vsliceSong ? @:privateAccess FlxTimer.globalManager._timers.copy() : null;
			var oldTweens:Array<FlxTween> = vsliceSong ? @:privateAccess FlxTween.globalManager._tweens.copy() : null;
			var ret:Dynamic = callOnScripts('onGameOver', null, true);
			if(ret != LuaUtils.Function_Stop)
			{

				// ---> AVISA O OUTRO PC DA SUA MORTE <---
				if (backend.NetworkManager.connected) {
					backend.NetworkManager.log('died');
					backend.NetworkManager.sendDeath();
				}
				// ---------------------------------------

				FlxG.animationTimeScale = 1;
				boyfriend.stunned = true;
				playableCharacter.stunned = true; //(the opponent, on "Play as Opponent")
				deathCounter++;
				#if ACHIEVEMENTS_ALLOWED
				if(!chartingMode && !cpuControlled)
				{
					if(Achievements.exists('deaths_50')) Achievements.addScore('deaths_50');
					countHitNotes();
				}
				#end

				paused = true;
				canResync = false;
				canPause = false;
				#if VIDEOS_ALLOWED
				if(videoCutscene != null)
				{
					videoCutscene.destroy();
					videoCutscene = null;
				}
				clearEventVideos();
				#end

				persistentUpdate = false;
				persistentDraw = false;
				if(vsliceSong)
				{
					for (timer in oldTimers) @:privateAccess FlxTimer.globalManager.remove(timer);
					for (tween in oldTweens)
						@:privateAccess if(FlxTween.globalManager._tweens.contains(tween)) FlxTween.globalManager.remove(tween);
				}
				else
				{
					FlxTimer.globalManager.clear();
					FlxTween.globalManager.clear();
				}
				FlxG.camera.filters = [];

				var deathDelay:Float = (GameOverSubstate.deathDelay > 0) ? GameOverSubstate.deathDelay : GameOverSubstate.vsliceDelay(boyfriend);
				if(deathDelay > 0)
				{
					gameOverTimer = new FlxTimer().start(deathDelay, function(_)
					{
						vocals.stop();
						opponentVocals.stop();
						FlxG.sound.music.stop();
						openSubState(new GameOverSubstate(boyfriend));
						gameOverTimer = null;
					});
				}
				else
				{
					vocals.stop();
					opponentVocals.stop();
					FlxG.sound.music.stop();
					openSubState(new GameOverSubstate(boyfriend));
				}

				// MusicBeatState.switchState(new GameOverState(boyfriend.getScreenPosition().x, boyfriend.getScreenPosition().y));

				#if DISCORD_ALLOWED
				// Game Over doesn't get his its variable because it's only used here
				discordPresence('gameover');
				#end
				isDead = true;
				return true;
			}
		}
		return false;
	}

	public function checkEventNote() {
		while(eventNotes.length > 0) {
			var leStrumTime:Float = eventNotes[0].strumTime;
			if(Conductor.songPosition < leStrumTime) {
				return;
			}

			var value1:String = '';
			if(eventNotes[0].value1 != null)
				value1 = eventNotes[0].value1;

			var value2:String = '';
			if(eventNotes[0].value2 != null)
				value2 = eventNotes[0].value2;

			triggerEvent(eventNotes[0].event, value1, value2, leStrumTime);
			eventNotes.shift();
		}
	}

	public function triggerEvent(eventName:String, value1:String, value2:String, strumTime:Float) {
		#if HSCRIPT_ALLOWED
		// V-Slice scripts get the events of the chart before they happen, and can cancel them
		if(backend.VSliceScripts.onChartEvent(eventName, value1, value2, strumTime)) return;
		var vsliceEvent:Bool = backend.VSliceScripts.ownChartEvent;
		#else
		var vsliceEvent:Bool = false;
		#end

		var flValue1:Null<Float> = Std.parseFloat(value1);
		var flValue2:Null<Float> = Std.parseFloat(value2);
		if(Math.isNaN(flValue1)) flValue1 = null;
		if(Math.isNaN(flValue2)) flValue2 = null;

		// (an event of a V-Slice chart that was already done by its own rules is not one of these, even with the name of one.
		// Nor is a "Change Character" with no character: see `eventPushedUnique()`)
		if(eventName == 'Change Character' && (value2 == null || value2.trim().length < 1)) vsliceEvent = true;
		if(!vsliceEvent) triggerVortexEvent(eventName, value1, value2);
		switch(vsliceEvent ? '' : eventName) {
			case 'Hey!' if(getExtraCharacter(value1) != null):
				var extra = getExtraCharacter(value1);
				extraHey(extra, flValue2 != null && flValue2 > 0 ? flValue2 : 0.6);

			case 'Hey!':
				var value:Int = 2;
				switch(value1.toLowerCase().trim()) {
					case 'bf' | 'boyfriend' | '0':
						value = 0;
					case 'gf' | 'girlfriend' | '1':
						value = 1;
				}

				if(flValue2 == null || flValue2 <= 0) flValue2 = 0.6;

				if(value != 0) {
					if(dad.curCharacter.startsWith('gf')) { //Tutorial GF is actually Dad! The GF is an imposter!! ding ding ding ding ding ding ding, dindinding, end my suffering
						dad.playAnim('cheer', true);
						dad.specialAnim = true;
						dad.heyTimer = flValue2;
					} else if (gf != null) {
						gf.playAnim('cheer', true);
						gf.specialAnim = true;
						gf.heyTimer = flValue2;
					}
				}
				if(value != 1) {
					boyfriend.playAnim('hey', true);
					boyfriend.specialAnim = true;
					boyfriend.heyTimer = flValue2;
				}

			case 'Set GF Speed':
				if(flValue1 == null || flValue1 < 1) flValue1 = 1;
				gfSpeed = Math.round(flValue1);

			case 'Add Camera Zoom':
				if(ClientPrefs.data.camZooms && FlxG.camera.zoom < 1.35) {
					if(flValue1 == null) flValue1 = 0.015;
					if(flValue2 == null) flValue2 = 0.03;

					FlxG.camera.zoom += flValue1;
					camHUD.zoom += flValue2;
				}

			case 'Play Animation':
				//trace('Anim to play: ' + value1);
				var char:Character = dad;
				switch(value2.toLowerCase().trim()) {
					case 'bf' | 'boyfriend':
						char = boyfriend;
					case 'gf' | 'girlfriend':
						char = gf;
					default:
						// (Vortex: an extra character by its tag)
						var extra:ExtraCharacter = getExtraCharacter(value2);
						if(extra != null && extra.char != null) char = extra.char;
						else
						{
							if(flValue2 == null) flValue2 = 0;
							switch(Math.round(flValue2)) {
								case 1: char = boyfriend;
								case 2: char = gf;
							}
						}
				}

				if (char != null)
				{
					#if HSCRIPT_ALLOWED
					if(backend.VSliceScripts.playsUnforced(value1, value2, strumTime)) char.playAnimation(value1);
					else
					#end
					{
						char.playAnim(value1, true);
						char.specialAnim = true;
					}
				}

			case 'Camera Follow Pos':
				if(camFollow != null)
				{
					isCameraOnForcedPos = false;
					if(flValue1 != null || flValue2 != null)
					{
						isCameraOnForcedPos = true;
						if(flValue1 == null) flValue1 = 0;
						if(flValue2 == null) flValue2 = 0;
						camFollow.x = flValue1;
						camFollow.y = flValue2;
					}
				}

			case 'Alt Idle Animation':
				var extra = getExtraCharacter(value1);
				var char:Character = extra != null ? extra.char : dad;
				if(extra == null) switch(value1.toLowerCase().trim()) {
					case 'gf' | 'girlfriend':
						char = gf;
					case 'boyfriend' | 'bf':
						char = boyfriend;
					default:
						var val:Int = Std.parseInt(value1);
						if(Math.isNaN(val)) val = 0;

						switch(val) {
							case 1: char = boyfriend;
							case 2: char = gf;
						}
				}

				if (char != null)
				{
					char.idleSuffix = value2;
					char.recalculateDanceIdle();
				}

			case 'Screen Shake':
				var valuesArray:Array<String> = [value1, value2];
				var targetsArray:Array<FlxCamera> = [camGame, camHUD];
				for (i in 0...targetsArray.length) {
					var split:Array<String> = valuesArray[i].split(',');
					var duration:Float = 0;
					var intensity:Float = 0;
					if(split[0] != null) duration = Std.parseFloat(split[0].trim());
					if(split[1] != null) intensity = Std.parseFloat(split[1].trim());
					if(Math.isNaN(duration)) duration = 0;
					if(Math.isNaN(intensity)) intensity = 0;

					if(duration > 0 && intensity != 0) {
						targetsArray[i].shake(intensity, duration);
					}
				}


			case 'Change Character' if(Character.characterExists(value2) && changeExtraCharacter(value1, value2)):
				//(the first value was the tag of an extra character: that one was changed)

			case 'Change Character' if(Character.characterExists(value2)):
				var charType:Int = 0;
				switch(value1.toLowerCase().trim()) {
					case 'gf' | 'girlfriend':
						charType = 2;
					case 'dad' | 'opponent':
						charType = 1;
					default:
						charType = Std.parseInt(value1);
						if(Math.isNaN(charType)) charType = 0;
				}

				switch(charType) {
					case 0:
						// --- THE CHARACTER PICKED ON CHARACTER SELECT ---
						var isCustomSkinActive = (backend.PlayableCharacters.getOverride(SONG) != null);
						
						// Only when the character isn't a custom skin
						if (!isCustomSkinActive) {
							if(boyfriend.curCharacter != value2) {
								if(!boyfriendMap.exists(value2)) {
									addCharacterToList(value2, charType);
								}

								var lastAlpha:Float = boyfriend.alpha;
								boyfriend.alpha = 0.00001;
								boyfriend = boyfriendMap.get(value2);
								boyfriend.alpha = lastAlpha;
								iconP1.changeIcon(boyfriend.healthIcon);
							}
						}
						setOnScripts('boyfriendName', boyfriend.curCharacter);
						// ---------------------------------------------

					case 1:
						if(dad.curCharacter != value2) {
							if(!dadMap.exists(value2)) {
								addCharacterToList(value2, charType);
							}

							var wasGf:Bool = dad.curCharacter.startsWith('gf-') || dad.curCharacter == 'gf';
							var lastAlpha:Float = dad.alpha;
							dad.alpha = 0.00001;
							dad = dadMap.get(value2);
							if(!dad.curCharacter.startsWith('gf-') && dad.curCharacter != 'gf') {
								if(wasGf && gf != null) {
									gf.visible = true;
								}
							} else if(gf != null) {
								gf.visible = false;
							}
							dad.alpha = lastAlpha;
							iconP2.changeIcon(dad.healthIcon);
						}
						setOnScripts('dadName', dad.curCharacter);

					case 2:
						if(gf != null)
						{
							if(gf.curCharacter != value2)
							{
								if(!gfMap.exists(value2)) {
									addCharacterToList(value2, charType);
								}

								var lastAlpha:Float = gf.alpha;
								gf.alpha = 0.00001;
								gf = gfMap.get(value2);
								gf.alpha = lastAlpha;
							}
							setOnScripts('gfName', gf.curCharacter);
						}
				}
				reloadHealthBarColors();

			case 'Change Scroll Speed':
				if (songSpeedType != "constant")
				{
					if(flValue1 == null) flValue1 = 1;
					if(flValue2 == null) flValue2 = 0;

					var newValue:Float = SONG.speed * ClientPrefs.getGameplaySetting('scrollspeed') * flValue1;
					if(flValue2 <= 0)
						songSpeed = newValue;
					else
						songSpeedTween = FlxTween.tween(this, {songSpeed: newValue}, flValue2 / playbackRate, {ease: FlxEase.linear, onComplete:
							function (twn:FlxTween)
							{
								songSpeedTween = null;
							}
						});
				}

			case 'Set Property':
				try
				{
					var trueValue:Dynamic = value2.trim();
					if (trueValue == 'true' || trueValue == 'false') trueValue = trueValue == 'true';
					else if (flValue2 != null) trueValue = flValue2;
					else trueValue = value2;

					var split:Array<String> = value1.split('.');
					if(split.length > 1) {
						LuaUtils.setVarInArray(LuaUtils.getPropertyLoop(split), split[split.length-1], trueValue);
					} else {
						LuaUtils.setVarInArray(this, value1, trueValue);
					}
				}
				catch(e:Dynamic)
				{
					var len:Int = e.message.indexOf('\n') + 1;
					if(len <= 0) len = e.message.length;
					#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
					addTextToDebug('ERROR ("Set Property" Event) - ' + e.message.substr(0, len), FlxColor.RED);
					#else
					FlxG.log.warn('ERROR ("Set Property" Event) - ' + e.message.substr(0, len));
					#end
				}

			case 'Play Sound':
				if(flValue2 == null) flValue2 = 1;
				FlxG.sound.play(Paths.sound(value1), flValue2);
		}

		stagesFunc(function(stage:BaseStage) stage.eventCalled(eventName, value1, value2, flValue1, flValue2, strumTime));
		callOnScripts('onEvent', [eventName, value1, value2, strumTime]);
	}

	// ------------------------------------------------------------------------------------------
	// Vortex Engine's own chart events (the ones mods kept making themselves, see ChartingState.defaultEvents)
	// ------------------------------------------------------------------------------------------

	public static final VORTEX_EVENTS:Array<String> = ['Flash Camera', 'Fade Screen', 'Set Camera Zoom', 'Fade HUD', 'Cinematic Bars',
		'Lyrics', 'Camera Target', 'Camera Bop', 'Character Trail', 'Notes Fade', 'Camera Angle', 'Change Stage', 'Play Video'];

	// A mod with an event of its own with the same name keeps its own: these aren't done for it too
	var eventOwnedByMod:Map<String, Bool> = [];
	function modOwnsEvent(name:String):Bool
	{
		if(!eventOwnedByMod.exists(name))
		{
			var owned:Bool = false;
			#if MODS_ALLOWED
			for (ext in ['.lua', '.hx'])
				if(FileSystem.exists(Paths.modFolders('custom_events/$name$ext'))) owned = true;
			#end
			eventOwnedByMod.set(name, owned);
		}
		return eventOwnedByMod.get(name);
	}

	static function eventParts(value:String):Array<String>
		return [for (part in (value != null ? value : '').split(',')) part.trim()];

	static function eventNumber(parts:Array<String>, index:Int, def:Float):Float
	{
		if(index >= parts.length || parts[index].length < 1) return def;
		var num:Float = Std.parseFloat(parts[index]);
		return Math.isNaN(num) ? def : num;
	}

	static function eventColor(text:String, def:FlxColor):FlxColor
	{
		if(text == null || text.length < 1) return def;
		var found:Null<FlxColor> = CoolUtil.parseColor(text, true);
		return (found != null) ? found : def;
	}

	function eventCamera(text:String):FlxCamera
	{
		return switch((text != null ? text : '').toLowerCase().trim())
		{
			case 'hud' | 'camhud': camHUD;
			case 'other' | 'camother': camOther;
			default: camGame;
		}
	}

	static function eventEase(parts:Array<String>, index:Int):flixel.tweens.FlxEase.EaseFunction
		return (index < parts.length && parts[index].length > 0) ? LuaUtils.getTweenEaseByString(parts[index]) : FlxEase.linear;

	// A tween of an event, which takes the place of the last one it did on the same thing
	var eventTweens:Map<String, FlxTween> = [];
	function eventTween(id:String, object:Dynamic, values:Dynamic, duration:Float, ease:flixel.tweens.FlxEase.EaseFunction):Void
	{
		var last:FlxTween = eventTweens.get(id);
		if(last != null) last.cancel();
		if(duration <= 0)
		{
			for (field in Reflect.fields(values)) Reflect.setProperty(object, field, Reflect.field(values, field));
			eventTweens.remove(id);
			return;
		}
		eventTweens.set(id, FlxTween.tween(object, values, duration / playbackRate, {ease: ease, onComplete: function(_) eventTweens.remove(id)}));
	}

	var screenFade:FlxSprite;
	var cinematicTop:FlxSprite;
	var cinematicBottom:FlxSprite;
	var lyricsText:FlxText;
	var characterTrails:Map<Character, flixel.addons.effects.FlxTrail> = [];
	/** Beats between the camera bops of "Camera Bop" (-1: on each section, as always; 0: none). */
	public var camBopEvery:Float = -1;

	// (a V-Slice script set how often the camera bops, `cameraZoomRate`: the song doesn't turn the bops on by itself at its start)
	public var bopRateSetByScript:Bool = false;

	// A V-Slice script turned the song's bops off (`cameraZoomRate = 0`), usually to make its own. V-Slice 0.9 brings the HUD back to its
	// size anyway (0.8 didn't: each bop of a script stayed there, and the HUD grew until only the notes could be seen)
	public var bopsOffByScript(default, set):Bool = false;
	function set_bopsOffByScript(value:Bool):Bool
	{
		if(!value) hudZoomIsScripts = false;
		else if(!bopsOffByScript) lastHUDZoom = camHUD.zoom;
		return bopsOffByScript = value;
	}
	var lastHUDZoom:Float = 1;
	var hudZoomIsScripts:Bool = false;
	var hudZoomFrom08:Null<Bool> = null;

	function returnHUDZoom(elapsed:Float):Void
	{
		if(SONG == null || SONG.vslice == null) return;

		// (a mod made for 0.8 that moves the HUD's zoom by itself, with a tween or taking it back, keeps doing it alone)
		if(hudZoomFrom08 == null) hudZoomFrom08 = backend.VSliceScripts.madeBefore09(Mods.currentModDirectory);
		if(hudZoomFrom08 && !hudZoomIsScripts)
			hudZoomIsScripts = camHUD.zoom < lastHUDZoom - 0.00001 || @:privateAccess FlxTween.globalManager.containsTweensOf(camHUD, ['zoom']);
		if(hudZoomIsScripts) return;

		camHUD.zoom = FlxMath.lerp(defaultHUDZoom, camHUD.zoom, Math.exp(-elapsed * 3.125 * camZoomingDecay * playbackRate));
		lastHUDZoom = camHUD.zoom;
	}

	// The camera's bop on the beat. V-Slice's songs bop like V-Slice: the stage's zoom times 1.015 (Psych adds 0.015 to the zoom, which is
	// more on a stage seen from far), and up to the HUD's zoom being 1.35 times its own (Psych stops at a game camera zoom of 1.35, so a
	// stage seen from up close never bopped)
	function canBopCamera():Bool
	{
		if(!ClientPrefs.data.camZooms) return false;
		if(SONG != null && SONG.vslice != null) return camHUD.zoom < 1.35 * defaultHUDZoom;
		return FlxG.camera.zoom < 1.35;
	}

	function bopCamera():Void
	{
		var amount:Float = 0.015 * camZoomingMult * camBopIntensity;
		if(SONG != null && SONG.vslice != null) FlxG.camera.zoom = Math.max(FlxG.camera.zoom, defaultCamZoom * (1 + amount));
		else FlxG.camera.zoom += amount;
		camHUD.zoom += 0.03 * camZoomingMult * camBopIntensity;
	}
	public var camBopIntensity:Float = 1;
	public var camBopOffset:Float = 0; //(beats the bops of `camBopEvery` are moved by, V-Slice's `cameraZoomRateOffset`)

	/**
	 * Does one of Vortex's own events. False if it's not one of them, or the mod has its own with that name.
	 */
	function triggerVortexEvent(name:String, value1:String, value2:String):Bool
	{
		if(!VORTEX_EVENTS.contains(name) || modOwnsEvent(name)) return false;
		// (a V-Slice chart's events are its mod's: one with the same name as these that no script does is left alone, as V-Slice
		// leaves it. Sonic.exe's Prey has "Lyrics" events that showed all their values; its lyrics are subtitles, see Subtitles)
		if(backend.VSliceScripts.active && !backend.VSliceScripts.modulesOnly) return false;

		var parts1:Array<String> = eventParts(value1);
		var parts2:Array<String> = eventParts(value2);
		switch(name)
		{
			case 'Flash Camera':
				// Value 1: color, duration. Value 2: camera
				if(!ClientPrefs.data.flashing) return true;
				eventCamera(value2).flash(eventColor(parts1[0], FlxColor.WHITE), eventNumber(parts1, 1, 1) / playbackRate, null, true);

			case 'Fade Screen':
				// Value 1: color, alpha (0 to 1). Value 2: duration, ease
				if(screenFade == null)
				{
					screenFade = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
					screenFade.scale.set(FlxG.width * 2, FlxG.height * 2);
					screenFade.updateHitbox();
					screenFade.screenCenter();
					screenFade.scrollFactor.set();
					screenFade.cameras = [camOther];
					screenFade.color = FlxColor.BLACK;
					screenFade.alpha = 0;
					add(screenFade);
				}
				if(parts1[0].length > 0) screenFade.color = eventColor(parts1[0], FlxColor.BLACK);
				eventTween('fadeScreen', screenFade, {alpha: FlxMath.bound(eventNumber(parts1, 1, 1), 0, 1)}, eventNumber(parts2, 0, 1), eventEase(parts2, 1));

			case 'Set Camera Zoom':
				// Value 1: zoom (blank: the stage's). Value 2: duration, ease (blank: at once)
				// ("*1.2": the stage's zoom times that, as Codename Engine's "stage" mode)
				var zoom:Float = (parts1[0].startsWith('*') || parts1[0].startsWith('x'))
					? stageCamZoom * Std.parseFloat(parts1[0].substr(1))
					: eventNumber(parts1, 0, stageCamZoom);
				if(Math.isNaN(zoom)) zoom = stageCamZoom;
				var duration:Float = eventNumber(parts2, 0, 0);
				// (", hud" after the ease: the HUD's zoom, which then stays instead of going back to 1)
				if(parts2.length > 2 && parts2[2].toLowerCase() == 'hud')
				{
					if(parts1[0].length < 1) zoom = 1;
					else if(parts1[0].startsWith('*') || parts1[0].startsWith('x')) zoom = Std.parseFloat(parts1[0].substr(1));
					if(Math.isNaN(zoom)) zoom = 1;
					eventTween('hudZoom', this, {defaultHUDZoom: zoom}, duration, eventEase(parts2, 1));
					eventTween('hudZoomNow', camHUD, {zoom: zoom}, duration, eventEase(parts2, 1));
				}
				else
				{
					eventTween('camZoom', this, {defaultCamZoom: zoom}, duration, eventEase(parts2, 1));
					eventTween('camZoomNow', FlxG.camera, {zoom: zoom}, duration, eventEase(parts2, 1));
				}

			case 'Fade HUD':
				// Value 1: alpha (0 to 1). Value 2: duration, ease
				eventTween('fadeHud', camHUD, {alpha: FlxMath.bound(eventNumber(parts1, 0, 1), 0, 1)}, eventNumber(parts2, 0, 0.5), eventEase(parts2, 1));

			case 'Cinematic Bars':
				// Value 1: size (blank: 100, 0: gone). Value 2: duration, ease
				if(cinematicTop == null)
				{
					for (num in 0...2)
					{
						var bar:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
						bar.scale.set(FlxG.width * 2, FlxG.height / 2 + 100);
						bar.updateHitbox();
						bar.x = -FlxG.width / 2;
						bar.scrollFactor.set();
						bar.cameras = [camHUD];
						insert(members.indexOf(uiGroup), bar); //(under the notes and the rest of the HUD)
						if(num == 0) cinematicTop = bar;
						else cinematicBottom = bar;
					}
					cinematicTop.y = -cinematicTop.height;
					cinematicBottom.y = FlxG.height;
				}
				var size:Float = Math.max(0, eventNumber(parts1, 0, 100));
				var duration:Float = eventNumber(parts2, 0, 0.5);
				var ease:flixel.tweens.FlxEase.EaseFunction = eventEase(parts2, 1);
				eventTween('cinematicTop', cinematicTop, {y: size - cinematicTop.height}, duration, ease);
				eventTween('cinematicBottom', cinematicBottom, {y: FlxG.height - size}, duration, ease);

			case 'Lyrics':
				// Value 1: the text (blank: none; "\n" for a new line). Value 2: color
				if(lyricsText == null)
				{
					lyricsText = new FlxText(50, FlxG.height * 0.7, FlxG.width - 100, '', 32);
					lyricsText.setFormat(Paths.font('vcr.ttf'), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
					lyricsText.borderSize = 2;
					lyricsText.scrollFactor.set();
					lyricsText.cameras = [camOther];
					add(lyricsText);
				}
				var text:String = (value1 != null) ? value1.replace('\\n', '\n') : '';
				var color:FlxColor = eventColor(value2, FlxColor.WHITE);
				lyricsText.text = text;
				lyricsText.color = color;
				lyricsText.alpha = 1;
				lyricsText.visible = text.trim().length > 0;

			case 'Camera Target':
				// Value 1: dad, bf, gf or the tag of an extra character (blank: back to following the sections), or a spot: "x, y"
				// ("+x, +y": from where it's looking). Value 2: how it gets there: seconds (blank: the camera's own easing, "snap": at
				// once), ease, and an offset x, y (like the Camera Movement event of Codename Engine)
				var target:String = (value1 != null) ? value1.toLowerCase().trim() : '';
				var spotX:Float = (parts1.length > 1) ? Std.parseFloat(parts1[0].replace('+', '')) : Math.NaN;
				var spotY:Float = (parts1.length > 1) ? Std.parseFloat(parts1[1].replace('+', '')) : Math.NaN;
				if(!Math.isNaN(spotX) && !Math.isNaN(spotY))
				{
					var relative:Bool = parts1[0].startsWith('+');
					camFollow.setPosition(relative ? camFollow.x + spotX : spotX, relative ? camFollow.y + spotY : spotY);
				}
				else switch(target)
				{
					case '':
						isCameraOnForcedPos = false;
						moveCameraSection();
						return true;
					case 'dad' | 'opponent' | '1':
						moveCamera(true);
					case 'bf' | 'boyfriend' | 'player' | '0':
						moveCamera(false);
					case 'gf' | 'girlfriend' | '2':
						if(gf == null) return true;
						moveCameraToGirlfriend();
					default:
						var extra:ExtraCharacter = getExtraCharacter(value1);
						if(extra == null || extra.char == null) return true;
						moveCameraToExtra(extra);
				}
				isCameraOnForcedPos = true;
				camFollow.x += eventNumber(parts2, 2, 0);
				camFollow.y += eventNumber(parts2, 3, 0);
				moveCameraTo(parts2);

			case 'Camera Bop':
				// Value 1: beats between bops (blank: each section, 0: none). Value 2: how strong (1 is normal)
				camBopEvery = (parts1[0].length < 1) ? -1 : Std.int(Math.max(0, eventNumber(parts1, 0, 4)));
				camBopIntensity = eventNumber(parts2, 0, 1);

			case 'Character Trail':
				// Value 1: dad, bf, gf or the tag of an extra character. Value 2: color (blank: no trail)
				var char:Character = null;
				var group:FlxSpriteGroup = null;
				switch((value1 != null ? value1 : '').toLowerCase().trim())
				{
					case 'dad' | 'opponent': char = dad; group = dadGroup;
					case 'bf' | 'boyfriend' | 'player': char = boyfriend; group = boyfriendGroup;
					case 'gf' | 'girlfriend': char = gf; group = gfGroup;
					default:
						var extra:ExtraCharacter = getExtraCharacter(value1);
						if(extra != null)
						{
							char = extra.char;
							group = (extra.side == 'player') ? boyfriendGroup : ((extra.side == 'gf' && gf != null) ? gfGroup : dadGroup);
						}
				}
				if(char == null) return true;

				var trail:flixel.addons.effects.FlxTrail = characterTrails.get(char);
				if(value2 == null || value2.trim().length < 1)
				{
					if(trail != null)
					{
						remove(trail, true);
						trail.destroy();
						characterTrails.remove(char);
					}
					return true;
				}
				if(trail == null)
				{
					trail = new flixel.addons.effects.FlxTrail(char, null, 4, 24, 0.3, 0.069);
					var at:Int = members.indexOf(group);
					if(at > -1) insert(at, trail);
					else add(trail);
					characterTrails.set(char, trail);
				}
				trail.color = eventColor(value2, FlxColor.WHITE);

			case 'Notes Fade':
				// Value 1: player, opponent or both. Value 2: alpha, duration, ease
				var side:String = (value1 != null ? value1 : '').toLowerCase().trim();
				var groups:Array<FlxTypedGroup<StrumNote>> = switch(side)
				{
					case 'player' | 'bf' | 'boyfriend': [playerStrums];
					case 'opponent' | 'dad': [opponentStrums];
					default: [playerStrums, opponentStrums];
				}
				var alpha:Float = FlxMath.bound(eventNumber(parts2, 0, 0), 0, 1);
				for (strums in groups)
					for (num => strum in strums.members)
						if(strum != null)
							eventTween('notesFade' + (strums == playerStrums ? 'P' : 'O') + num, strum, {alpha: alpha}, eventNumber(parts2, 1, 0.5), eventEase(parts2, 2));

			case 'Camera Angle':
				// Value 1: game or hud. Value 2: angle, duration, ease
				var cam:FlxCamera = eventCamera(value1);
				eventTween('camAngle' + (cam == camHUD ? 'H' : (cam == camOther ? 'O' : 'G')), cam, {angle: eventNumber(parts2, 0, 0)}, eventNumber(parts2, 1, 0), eventEase(parts2, 2));

			case 'Change Stage':
				// Value 1: the stage. Value 2: keep, snap, keepzoom
				changeStage(value1, value2);

			case 'Play Video':
				// Value 1: the video (its file in "videos", without ".mp4"). Value 2: pause, skip, hud
				playEventVideo(value1, value2);
		}
		return true;
	}

	// ------------------------------------------------------------------------------------------
	// "Play Video": a video (a cutscene) at its place in the chart, instead of a script that starts it on the right step
	// ------------------------------------------------------------------------------------------

	#if VIDEOS_ALLOWED
	// the videos of the song's "Play Video" events, loaded with the song so they start at once: by name and options, in the
	// chart's order (only the first few: the others are loaded when they play)
	var eventVideos:Map<String, Array<VideoSprite>> = [];
	var eventVideosLoaded:Int = 0;
	static inline var EVENT_VIDEOS_LOADED:Int = 4;
	// the ones playing over the song (they stop with the pause menu)
	var eventVideosPlaying:Array<VideoSprite> = [];
	#end

	static function eventVideoOptions(value:String):Array<String>
		return [for (part in eventParts(value)) part.toLowerCase()];

	// "pause": the song waits for the video, like a cutscene (not online: the other player's song would go on)
	static function eventVideoPauses(options:Array<String>):Bool
		return options.contains('pause') && !backend.NetworkManager.connected;

	function eventVideoFile(name:String):String
	{
		var file:String = Paths.video(name.trim());
		#if sys
		return FileSystem.exists(file) ? file : null;
		#else
		return OpenFlAssets.exists(file) ? file : null;
		#end
	}

	function preloadEventVideo(name:String, value2:String):Void
	{
		#if VIDEOS_ALLOWED
		name = (name != null) ? name.trim() : '';
		if(name.length < 1) return;
		var file:String = eventVideoFile(name);
		if(file == null)
		{
			addTextToDebug('"Play Video": the video "$name" isn\'t in "videos"', FlxColor.RED);
			return;
		}
		if(eventVideosLoaded >= EVENT_VIDEOS_LOADED) return;
		eventVideosLoaded++;
		var options:Array<String> = eventVideoOptions(value2);
		var key:String = name + '|' + options.join(',');
		if(!eventVideos.exists(key)) eventVideos.set(key, []);
		eventVideos.get(key).push(new VideoSprite(file, !eventVideoPauses(options), options.contains('skip'), false));
		#end
	}

	/**
	 * Plays a video the way the "Play Video" event does. `value2`: "pause" (the song waits for it), "skip" (holding ENTER skips it),
	 * "hud" (behind the notes, instead of over everything).
	 */
	public function playEventVideo(name:String, value2:String):Void
	{
		#if VIDEOS_ALLOWED
		name = (name != null) ? name.trim() : '';
		var options:Array<String> = eventVideoOptions(value2);
		if(name.length < 1)
		{
			// with no video: the ones playing over the song stop here, even if they haven't ended
			stopEventVideos();
			return;
		}
		if(simulation != null && eventVideoPauses(options)) return; //(the song stays where it is during it: it's as if it had been seen)
		var key:String = name + '|' + options.join(',');
		var video:VideoSprite = null;
		var loaded:Array<VideoSprite> = eventVideos.get(key);
		if(loaded != null && loaded.length > 0) video = loaded.shift();
		else
		{
			var file:String = eventVideoFile(name);
			if(file != null) video = new VideoSprite(file, !eventVideoPauses(options), options.contains('skip'), false);
		}
		if(video == null)
		{
			addTextToDebug('"Play Video": the video "$name" isn\'t in "videos"', FlxColor.RED);
			return;
		}
		if(video.videoSprite != null && video.videoSprite.bitmap != null) video.videoSprite.bitmap.rate = playbackRate;

		if(eventVideoPauses(options) && !endingSong && !isDead && subState == null)
		{
			// a cutscene: the song stops like with the pause menu, and goes on from the same point when the video ends
			var cutscene:FlxSubState = new FlxSubState();
			video.cameras = [camOther];
			cutscene.add(video);
			function done() if(subState == cutscene) closeSubState();
			video.finishCallback = done;
			video.onSkip = done;
			FlxG.camera.followLerp = 0;
			persistentUpdate = false;
			persistentDraw = true;
			paused = true;
			openSubState(cutscene);
			video.play();
			return;
		}

		// over the song (with "hud", behind the notes and the rest of the HUD)
		var at:Int = members.indexOf(uiGroup);
		if(options.contains('hud') && at > -1)
		{
			video.cameras = [camHUD];
			insert(at, video);
		}
		else
		{
			video.cameras = [camOther];
			add(video);
		}
		eventVideosPlaying.push(video);
		video.finishCallback = function() eventVideosPlaying.remove(video);
		video.onSkip = function() eventVideosPlaying.remove(video);
		video.play();
		#end
	}

	/**
	 * Stops the videos of "Play Video" playing over the song (what the event does with no video).
	 */
	public function stopEventVideos():Void
	{
		#if VIDEOS_ALLOWED
		for (video in eventVideosPlaying.copy())
		{
			video.finishCallback = null;
			video.onSkip = null;
			video.destroy();
		}
		eventVideosPlaying = [];
		#end
	}

	// The event videos go away (the song ends, the player dies)
	function clearEventVideos():Void
	{
		#if VIDEOS_ALLOWED
		for (video in eventVideosPlaying) video.destroy();
		eventVideosPlaying = [];
		for (list in eventVideos) for (video in list) video.destroy();
		eventVideos.clear();
		#end
	}

	// ------------------------------------------------------------------------------------------
	// "Change Stage": another stage in the middle of the song
	// ------------------------------------------------------------------------------------------

	// What the stage made, to take it away when another one comes: its sprites, the classes of the stages the game makes, its scripts
	var stageObjects:Array<FlxBasic> = [];
	var stageClasses:Array<BaseStage> = [];
	#if LUA_ALLOWED var stageLuas:Array<FunkinLua> = []; #end
	#if HSCRIPT_ALLOWED var stageHScripts:Array<HScript> = []; #end
	var recordingStage:Bool = false;
	// (where what's added goes while a stage is built in the middle of the song: among the characters, like at the start)
	var stageAddCursor:Int = -1;
	var stageFiles:Map<String, StageFile> = [];
	var gameOverDefaults:Dynamic = null;
	var levelAtStart:String = null;

	override public function add(basic:FlxBasic):FlxBasic
	{
		if(basic != null && stageAddCursor >= 0 && !members.contains(basic))
		{
			noteStageObject(basic);
			return super.insert(stageAddCursor++, basic);
		}
		noteStageObject(basic);
		return super.add(basic);
	}

	override public function insert(position:Int, basic:FlxBasic):FlxBasic
	{
		if(basic != null && stageAddCursor >= 0 && position <= stageAddCursor && !members.contains(basic)) stageAddCursor++;
		noteStageObject(basic);
		return super.insert(position, basic);
	}

	function noteStageObject(basic:FlxBasic):Void
	{
		if(!recordingStage || basic == null || stageObjects.contains(basic)) return;
		if(basic == boyfriendGroup || basic == dadGroup || basic == gfGroup || basic == uiGroup || basic == comboGroup || basic == noteGroup) return;
		#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
		if(basic == luaDebugGroup) return;
		#end
		stageObjects.push(basic);
	}

	/**
	 * Something a stage's Lua script added later than its `onCreate()`: it goes away with its stage.
	 */
	public function stageScriptAdded(script:Dynamic, basic:FlxBasic):Void
	{
		#if LUA_ALLOWED
		if(basic != null && stageLuas.contains(script) && !stageObjects.contains(basic)) stageObjects.push(basic);
		#end
	}

	// The stage's own scripts ("stages/<name>.lua" and ".hx"), kept apart from the others
	function startStageScripts(name:String):Void
	{
		#if LUA_ALLOWED
		var luasBefore:Array<FunkinLua> = luaArray.copy();
		#end
		#if HSCRIPT_ALLOWED
		var hscriptsBefore:Array<HScript> = hscriptArray.copy();
		#end
		recordingStage = true;
		#if LUA_ALLOWED startLuasNamed('stages/' + name + '.lua'); #end
		#if HSCRIPT_ALLOWED startHScriptsNamed('stages/' + name + '.hx'); #end
		recordingStage = false;
		#if LUA_ALLOWED
		for (script in luaArray) if(!luasBefore.contains(script)) stageLuas.push(script);
		#end
		#if HSCRIPT_ALLOWED
		for (script in hscriptArray) if(!hscriptsBefore.contains(script)) stageHScripts.push(script);
		#end
	}

	// A stage the chart changes to: its file and its images are loaded with the song (from its own library), not when it comes
	function precacheStage(value:String):Void
	{
		var name:String = StageData.stageIdOf(value);
		if(name.length < 1 || stageFiles.exists(name)) return;
		if(!StageData.stageExists(name))
		{
			addTextToDebug('Change Stage: there is no stage called "$name"', FlxColor.RED);
			return;
		}

		var file:StageFile = StageData.getStageFile(name);
		stageFiles.set(name, file);
		var level:String = Paths.currentLevel;
		Paths.setCurrentLevel((file.directory != null && file.directory.length > 0) ? file.directory : 'shared');
		for (image in StageData.stageImages(file)) Paths.image(image);
		Paths.setCurrentLevel(level);
	}

	/**
	 * Changes the stage in the middle of the song (the "Change Stage" event): the old stage's sprites and scripts go away, the new one
	 * is built where the characters are, and they go to its places. The chart still starts on its own stage (a restart is back there).
	 * Flags, separated by commas: "keep" (the characters stay where they are), "snap" (the camera is there at once), "keepzoom" (the
	 * camera's zoom stays). Scripts get `onChangeStage(new, old)` before (`Function_Stop` calls it off) and `onChangeStagePost(new, old)`.
	 * Returns false if the stage didn't change.
	 */
	public function changeStage(value:String, ?flags:String):Bool
	{
		var name:String = StageData.stageIdOf(value);
		var options:Array<String> = [for (part in eventParts(flags)) part.toLowerCase()];
		if(name.length < 1 || (name == curStage && !options.contains('reload'))) return false;
		if(!StageData.stageExists(name))
		{
			addTextToDebug('Change Stage: there is no stage called "$name"', FlxColor.RED);
			return false;
		}

		var oldStage:String = curStage;
		if(callOnScripts('onChangeStage', [name, oldStage]) == LuaUtils.Function_Stop) return false;
		backend.StepLog.add('Changing the stage from "$oldStage" to "$name"');

		var file:StageFile = stageFiles.exists(name) ? stageFiles.get(name) : StageData.getStageFile(name);
		var keep:Bool = options.contains('keep');
		var keepZoom:Bool = options.contains('keepzoom');
		var wasVSlice:Bool = isVSliceStage;
		var gfVersion:String = SONG.gfVersion;

		removeStage();

		Paths.setCurrentLevel((file.directory != null && file.directory.length > 0) ? file.directory : 'shared');
		curStage = name;
		isVSliceStage = (file.vslice != null);
		applyStagePlaces(file, keepZoom);
		var kept:Array<Array<Float>> = [[boyfriendGroup.x, boyfriendGroup.y], [dadGroup.x, dadGroup.y], [gfGroup.x, gfGroup.y]];

		// the new one's sprites, among the characters (V-Slice songs: built the way their scripts build another stage)
		var builtByScripts:Bool = false;
		recordingStage = true;
		#if HSCRIPT_ALLOWED
		builtByScripts = backend.VSliceScripts.swapStage(name, isVSliceStage);
		#end
		var newClasses:Array<BaseStage> = [];
		if(!builtByScripts)
		{
			var place:Int = -1;
			for (group in [gfGroup, dadGroup, boyfriendGroup])
			{
				var index:Int = members.indexOf(group);
				if(index > -1 && (place < 0 || index < place)) place = index;
			}
			for (group in [gfGroup, dadGroup, boyfriendGroup]) remove(group, true);
			if(place < 0) place = (comboGroup != null && members.contains(comboGroup)) ? members.indexOf(comboGroup) : members.length;

			stageAddCursor = place;
			var classesBefore:Array<BaseStage> = stages.copy();
			if(!isVSliceStage) makeStageClass(name);
			for (stage in stages) if(!classesBefore.contains(stage)) newClasses.push(stage);

			var hideGirlfriend:Bool = (file.hide_girlfriend == true);
			if(file.objects != null && file.objects.length > 0)
			{
				var list:Map<String, FlxSprite> = StageData.addObjectsToState(file.objects, hideGirlfriend ? null : gfGroup, dadGroup, boyfriendGroup, this);
				for (key => sprite in list)
					if(!StageData.reservedNames.contains(key))
						variables.set(key, sprite);
				if(isVSliceStage) setupVSliceProps(file.objects, list);
			}
			else
			{
				if(!hideGirlfriend) add(gfGroup);
				add(dadGroup);
				add(boyfriendGroup);
			}
			if(!members.contains(gfGroup)) add(gfGroup); //(hidden, but still where its character is kept)
			stageAddCursor = -1;
		}
		stageClasses = stageClasses.concat(newClasses);
		recordingStage = false;
		if(gf != null) gfGroup.visible = (file.hide_girlfriend != true && SONG.hideGirlfriend != true);

		// the characters go to its places
		if(keep)
		{
			boyfriendGroup.setPosition(kept[0][0], kept[0][1]);
			dadGroup.setPosition(kept[1][0], kept[1][1]);
			gfGroup.setPosition(kept[2][0], kept[2][1]);
		}
		else
		{
			if(!builtByScripts) placeCharacterGroups(file); //(the V-Slice stage's script put the groups on its spots)
			if(builtByScripts || wasVSlice || isVSliceStage) placeCharactersAgain(wasVSlice);
			if(dad != null && dad.curCharacter.startsWith('gf') && SONG.vslice == null)
			{
				dad.setPosition(GF_X, GF_Y);
				dad.scrollFactor.set(0.95, 0.95);
			}
		}
		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.stageBuilt();
		#end
		for (char => trail in characterTrails)
		{
			var group:FlxSpriteGroup = groupOfCharacter(char);
			if(group == null || !members.contains(trail)) continue;
			remove(trail, true);
			insert(members.indexOf(group), trail);
		}

		// its scripts
		startStageScripts(name);
		#if LUA_ALLOWED
		for (script in stageLuas)
		{
			script.set('curStage', name);
			script.set('startedCountdown', startedCountdown);
		}
		#end
		recordingStage = true;
		// (the events still to come, for the new stage's classes, like when the chart was loaded: once per event, and once per name)
		var pushed:Array<String> = [];
		for (event in eventNotes)
		{
			for (stage in newClasses)
			{
				stage.eventPushedUnique(event);
				if(!pushed.contains(event.event)) stage.eventPushed(event);
			}
			if(!pushed.contains(event.event)) pushed.push(event.event);
		}
		for (stage in newClasses)
		{
			stage.curBeat = curBeat;
			stage.curStep = curStep;
			stage.curSection = curSection;
			stage.createPost();
		}
		#if LUA_ALLOWED
		for (script in stageLuas) script.call('onCreatePost', []);
		#end
		#if HSCRIPT_ALLOWED
		for (script in stageHScripts) if(script.exists('onCreatePost')) script.call('onCreatePost');
		#end
		recordingStage = false;
		SONG.gfVersion = gfVersion; //(a stage the game makes can set it: not for the chart, nor for a restart)

		// the camera
		#if HSCRIPT_ALLOWED
		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(facade != null && backend.VSliceScripts.active && !keepZoom) facade.stageZoom = defaultCamZoom;
		#end
		if(!isCameraOnForcedPos) moveCameraSection();
		if(options.contains('snap') || options.contains('instant'))
		{
			if(!keepZoom) FlxG.camera.zoom = defaultCamZoom;
			FlxG.camera.snapToTarget();
		}

		setOnScripts('curStage', curStage);
		setOnScripts('defaultBoyfriendX', BF_X);
		setOnScripts('defaultBoyfriendY', BF_Y);
		setOnScripts('defaultOpponentX', DAD_X);
		setOnScripts('defaultOpponentY', DAD_Y);
		setOnScripts('defaultGirlfriendX', GF_X);
		setOnScripts('defaultGirlfriendY', GF_Y);
		callOnScripts('onChangeStagePost', [curStage, oldStage]);
		return true;
	}

	// The stage's places for the characters and the camera (its zoom, with "keepzoom" the zoom stays)
	function applyStagePlaces(file:StageFile, keepZoom:Bool):Void
	{
		if(!keepZoom)
		{
			for (id in ['camZoom', 'camZoomNow'])
			{
				var running:FlxTween = eventTweens.get(id);
				if(running != null) running.cancel();
				eventTweens.remove(id);
			}
			defaultCamZoom = stageCamZoom = file.defaultZoom;
		}
		BF_X = file.boyfriend[0];
		BF_Y = file.boyfriend[1];
		GF_X = file.girlfriend[0];
		GF_Y = file.girlfriend[1];
		DAD_X = file.opponent[0];
		DAD_Y = file.opponent[1];
		cameraSpeed = (file.camera_speed != null) ? file.camera_speed : 1;
		boyfriendCameraOffset = (file.camera_boyfriend != null) ? file.camera_boyfriend : [0, 0];
		opponentCameraOffset = (file.camera_opponent != null) ? file.camera_opponent : [0, 0];
		girlfriendCameraOffset = (file.camera_girlfriend != null) ? file.camera_girlfriend : [0, 0];
		vsliceStagePlaces = (file.vslice != null) ? file.vslice.characters : null;
	}

	// The characters' groups (and everyone in them) where the stage puts them, moving with the camera as much as it says
	function placeCharacterGroups(file:StageFile):Void
	{
		boyfriendGroup.setPosition(BF_X, BF_Y);
		dadGroup.setPosition(DAD_X, DAD_Y);
		gfGroup.setPosition(GF_X, GF_Y);

		var bfScroll:Array<Float> = [1, 1];
		var dadScroll:Array<Float> = [1, 1];
		var gfScroll:Array<Float> = [0.95, 0.95];
		if(file.vslice != null && file.vslice.characters != null)
		{
			var places:Dynamic = file.vslice.characters;
			bfScroll = [places.bf.scroll[0], places.bf.scroll[1]];
			dadScroll = [places.dad.scroll[0], places.dad.scroll[1]];
			if(file.vslice.gfScroll != null) gfScroll = [file.vslice.gfScroll[0], file.vslice.gfScroll[1]];
		}
		if(boyfriendGroup.scrollFactor.x != bfScroll[0] || boyfriendGroup.scrollFactor.y != bfScroll[1]) boyfriendGroup.scrollFactor.set(bfScroll[0], bfScroll[1]);
		if(dadGroup.scrollFactor.x != dadScroll[0] || dadGroup.scrollFactor.y != dadScroll[1]) dadGroup.scrollFactor.set(dadScroll[0], dadScroll[1]);
		if(gfGroup.scrollFactor.x != gfScroll[0] || gfGroup.scrollFactor.y != gfScroll[1]) gfGroup.scrollFactor.set(gfScroll[0], gfScroll[1]);
	}

	// Between stages of two kinds (Psych's places say where a character's corner goes, V-Slice's where its feet go, and can scale it)
	// the characters are placed again, from their group's spot
	// (leaving a V-Slice stage, what its script put on the characters goes too: its shader and its color. The new one's gives its own)
	function placeCharactersAgain(fromVSlice:Bool):Void
	{
		var placed:Array<Character> = [];
		function place(char:Character, group:FlxSpriteGroup, opponent:Bool):Void
		{
			if(char == null || placed.contains(char)) return;
			placed.push(char);
			char.setScale(char.getBaseScale());
			char.alpha = 1;
			char.angle = 0;
			if(fromVSlice)
			{
				char.shader = null;
				char.color = FlxColor.WHITE;
			}
			char.setPosition(group.x, group.y);
			startCharacterPos(char, opponent);
		}
		place(boyfriend, boyfriendGroup, false);
		place(dad, dadGroup, true);
		place(gf, gfGroup, false);
		for (char in boyfriendMap) place(char, boyfriendGroup, false);
		for (char in dadMap) place(char, dadGroup, true);
		for (char in gfMap) place(char, gfGroup, false);
	}

	function groupOfCharacter(char:Character):FlxSpriteGroup
	{
		for (group in [boyfriendGroup, dadGroup, gfGroup])
			if(group.members.contains(char)) return group;
		return null;
	}

	// The stages the game makes by itself, by their name
	function makeStageClass(name:String):Void
	{
		switch (name)
		{
			case 'stage': new StageWeek1();
			case 'spooky': new Spooky();
			case 'philly': new Philly();
			case 'limo': new Limo();
			case 'mall': new Mall();
			case 'mallEvil': new MallEvil();
			case 'school': new School();
			case 'schoolEvil': new SchoolEvil();
			case 'tank': new Tank();
			case 'phillyStreets': new PhillyStreets();
			case 'phillyBlazin': new PhillyBlazin();
		}
	}

	// Takes the current stage away: its scripts are told (`onDestroy`) and closed, its sprites taken off. They're killed and not
	// destroyed: the timers of the stages the game makes (the train, the car of the limo) can still touch them once
	function removeStage():Void
	{
		#if LUA_ALLOWED
		for (script in stageLuas)
		{
			if(script.closed) continue;
			script.call('onDestroy', []);
			script.stop();
		}
		luaArray = [for (script in luaArray) if(!stageLuas.contains(script)) script];
		stageLuas = [];
		#end
		#if HSCRIPT_ALLOWED
		for (script in stageHScripts)
		{
			if(script.exists('onDestroy')) script.call('onDestroy');
			script.destroy();
		}
		hscriptArray = [for (script in hscriptArray) if(!stageHScripts.contains(script)) script];
		stageHScripts = [];
		#end

		for (stage in stageClasses)
		{
			stages.remove(stage);
			stage.destroy();
		}
		if(stageClasses.length > 0 && gameOverDefaults != null)
		{
			// (what those stages set for the game over: Week 6's pixel one)
			GameOverSubstate.characterName = gameOverDefaults.characterName;
			GameOverSubstate.deathSoundName = gameOverDefaults.deathSoundName;
			GameOverSubstate.loopSoundName = gameOverDefaults.loopSoundName;
			GameOverSubstate.endSoundName = gameOverDefaults.endSoundName;
			GameOverSubstate.deathDelay = gameOverDefaults.deathDelay;
		}
		stageClasses = [];

		var names:Array<String> = [];
		for (object in stageObjects)
		{
			if(object == null) continue;
			FlxTween.cancelTweensOf(object);
			for (key => thing in variables) if(thing == object) names.push(key);
			if(members.contains(object)) remove(object, true);
			object.kill();
		}
		for (key in names) variables.remove(key);
		vsliceBoppers = [for (bopper in vsliceBoppers) if(!stageObjects.contains(bopper.sprite)) bopper];
		stageObjects = [];
	}

	/**
	 * If the start of a section moves the camera to who it's on. Psych's sections do every time; on a V-Slice song the camera moves
	 * when one of its "FocusCamera" events is reached and stays where it is until the next one, which the sections are made from:
	 * only a section that's on someone else than the last one moves it. Songs whose scripts move the camera themselves (the chart has
	 * no such events) had it pulled back to the opponent every 4 beats, for a frame, before the script put it back.
	 */
	// If the V-Slice chart has a camera event in its first section (where `VSliceConvert` puts the ones up to half of it)
	function vsliceFocusAtStart():Bool
	{
		var list:Array<Dynamic> = (SONG != null && SONG.vslice != null) ? SONG.vslice.eventValues : null;
		if(list == null) return false;
		var first:SwagSection = SONG.notes[0];
		var beats:Float = (first != null && first.sectionBeats > 0) ? first.sectionBeats : 4;
		for (event in list)
		{
			if(event == null || event.e != 'FocusCamera') continue;
			var time:Float = (event.t != null) ? event.t : 0;
			if(time < beats * Conductor.crochet / 2) return true;
		}
		return false;
	}

	function sectionMovesCamera(sec:Int):Bool
	{
		if(SONG == null || SONG.vslice == null) return true;
		if(sec <= 0) return vsliceFocusAtStart();
		var current:SwagSection = SONG.notes[sec];
		var last:SwagSection = SONG.notes[sec - 1];
		if(current == null || last == null) return true;
		return (current.gfSection == true) != (last.gfSection == true) || (current.mustHitSection == true) != (last.mustHitSection == true);
	}

	public function moveCameraSection(?sec:Null<Int>):Void {
		if(sec == null) sec = curSection;
		if(sec < 0) sec = 0;

		if(SONG.notes[sec] == null) return;

		var extra = sectionExtra(SONG.notes[sec]);
		if(extra != null)
		{
			moveCameraToExtra(extra);
			callOnScripts('onMoveCamera', [extra.tag]);
			return;
		}

		if (gf != null && SONG.notes[sec].gfSection)
		{
			moveCameraToGirlfriend();
			callOnScripts('onMoveCamera', ['gf']);
			return;
		}

		var isDad:Bool = (SONG.notes[sec].mustHitSection != true);
		moveCamera(isDad);
		if (isDad)
			callOnScripts('onMoveCamera', ['dad']);
		else
			callOnScripts('onMoveCamera', ['boyfriend']);
	}
	
	// Both explicit FocusCamera events and section-only charts use the
	// character's live point. A V-Slice stage already applied its offsets.
	function focusCharacter(char:Character, offsetX:Float, offsetY:Float):Void
	{
		if(SONG != null && SONG.vslice != null)
		{
			var focus = char.cameraFocusPoint;
			camFollow.setPosition(focus.x, focus.y);
			return;
		}
		var center = char.getCameraCenter();
		camFollow.setPosition(center.x + offsetX, center.y + offsetY);
		center.put();
	}

	public function moveCameraToGirlfriend()
	{
		focusCharacter(gf, gf.cameraPosition[0] + girlfriendCameraOffset[0], gf.cameraPosition[1] + girlfriendCameraOffset[1]);
		tweenCamIn();
	}

	var cameraTwn:FlxTween;
	public function moveCamera(isDad:Bool)
	{
		if(isDad)
		{
			if(dad == null) return;
			focusCharacter(dad, 150 + dad.cameraPosition[0] + opponentCameraOffset[0], -100 + dad.cameraPosition[1] + opponentCameraOffset[1]);
			tweenCamIn();
		}
		else
		{
			if(boyfriend == null) return;
			focusCharacter(boyfriend, -100 - boyfriend.cameraPosition[0] + boyfriendCameraOffset[0], -100 + boyfriend.cameraPosition[1] + boyfriendCameraOffset[1]);

			if (songName == 'tutorial' && cameraTwn == null && FlxG.camera.zoom != 1)
			{
				cameraTwn = FlxTween.tween(FlxG.camera, {zoom: 1}, (Conductor.stepCrochet * 4 / 1000), {ease: FlxEase.elasticInOut, onComplete:
					function (twn:FlxTween)
					{
						cameraTwn = null;
					}
				});
			}
		}
	}

	public function tweenCamIn() {
		if (songName == 'tutorial' && cameraTwn == null && FlxG.camera.zoom != 1.3) {
			cameraTwn = FlxTween.tween(FlxG.camera, {zoom: 1.3}, (Conductor.stepCrochet * 4 / 1000), {ease: FlxEase.elasticInOut, onComplete:
				function (twn:FlxTween) {
					cameraTwn = null;
				}
			});
		}
	}

	public function finishSong(?ignoreNoteOffset:Bool = false):Void
	{
		updateTime = false;
		FlxG.sound.music.volume = 0;

		vocals.volume = 0;
		vocals.pause();
		opponentVocals.volume = 0;
		opponentVocals.pause();
		for (extra in extraVocals) if(extra.tag != null) extra.sound.volume = 0;

		if(ClientPrefs.data.noteOffset <= 0 || ignoreNoteOffset) {
			endCallback();
		} else {
			finishTimer = new FlxTimer().start(ClientPrefs.data.noteOffset / 1000, function(tmr:FlxTimer) {
				endCallback();
			});
		}
	}


	public var transitioning = false;
	// (a V-Slice script ending the song early, for a cutscene: V-Slice has no check for skipped notes, see endSong())
	public var endedByScript:Bool = false;

	public function endSong()
	{
		//Should kill you if you tried to cheat
		if(!startingSong && !endedByScript)
		{
			notes.forEachAlive(function(daNote:Note)
			{
				if(daNote.strumTime < songLength - Conductor.safeZoneOffset)
					health -= 0.05 * healthLoss;
			});
			for (daNote in unspawnNotes)
			{
				if(daNote != null && daNote.strumTime < songLength - Conductor.safeZoneOffset)
					health -= 0.05 * healthLoss;
			}

			if(doDeathCheck()) {
				return false;
			}
		}

		backend.LateImages.finished();
		timeBar.visible = false;
		timeTxt.visible = false;
		canPause = false;
		endingSong = true;
		camZooming = false;
		inCutscene = false;
		updateTime = false;

		deathCounter = 0;
		seenCutscene = false;

		#if ACHIEVEMENTS_ALLOWED
		var weekNoMiss:String = WeekData.getWeekFileName() + '_nomiss';
		checkForAchievement([weekNoMiss, 'ur_bad', 'ur_good', 'hype', 'two_keys', 'toastie' #if BASE_GAME_FILES, 'debugger' #end,
			'sick_only', 'combo_500', 'close_call', 'opponent_side', 'extra_keys', 'vslice_song', 'mod_song', 'night_owl']);
		countHitNotes();
		#end

		var ret:Dynamic = callOnScripts('onEndSong', null, true);
		if(ret != LuaUtils.Function_Stop && !transitioning)
		{
			var isNewHighscore:Bool = false;
			#if !switch
			var percent:Float = ratingPercent;
			if(Math.isNaN(percent)) percent = 0;
			// (each mix of a V-Slice song keeps its own scores)
			var scoreSong:String = Highscore.scoreName(Song.loadedSongName, (SONG != null && SONG.vslice != null) ? SONG.vslice.variation : null, #if MODS_ALLOWED Mods.currentModDirectory #else null #end);
			isNewHighscore = (!cpuControlled && !practiceMode && songScore > Highscore.getScore(scoreSong, storyDifficulty));
			if(!cpuControlled && !practiceMode && !chartingMode)
			{
				var tallies = getTallies();
				if(tallies.totalNotes > 0 || SONG.vslice == null)
					Highscore.saveScore(scoreSong, songScore, storyDifficulty, percent, tallies.totalNotes > 0 ? tallies : null);
			}
			else if(SONG.vslice == null)
				Highscore.saveScore(scoreSong, songScore, storyDifficulty, percent);
			#end
			playbackRate = 1;

			if (chartingMode)
			{
				openChartEditor();
				return false;
			}

			if (isStoryMode)
			{
				campaignScore += songScore;
				campaignMisses += songMisses;
				addToCampaignTallies();

				// (what V-Slice scripts did to the songs after this one: they took one out, or put others there)
				funkin.play.PlayStatePlaylist.keepUpcoming();
				storyPlaylist.remove(storyPlaylist[0]);

				if (storyPlaylist.length <= 0)
				{
					// the results screen of the week comes first if it's on, and goes to the menu by itself
					if(!openResults(false))
					{
						backend.StickerTransition.prepare();
						Mods.loadTopMod();
						FlxG.sound.playMusic(Paths.music('freakyMenu'));
						#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end

						canResync = false;
						backend.StickerTransition.switchState(new StoryMenuState());
					}

					// if ()
					if(!ClientPrefs.getGameplaySetting('practice') && !ClientPrefs.getGameplaySetting('botplay')) {
						StoryMenuState.weekCompleted.set(WeekData.weeksList[storyWeek], true);
						Highscore.saveWeekScore(WeekData.getWeekFileName(), campaignScore, storyDifficulty, campaignTallies);

						FlxG.save.data.weekCompleted = StoryMenuState.weekCompleted;
						FlxG.save.flush();
					}
					changedDifficulty = false;
				}
				else
				{
					var difficulty:String = Difficulty.getFilePath();

					trace('LOADING NEXT SONG');
					trace(Paths.formatToSongPath(PlayState.storyPlaylist[0]) + difficulty);
					backend.StepLog.add('Song ended, loading the next one of the week: ' + PlayState.storyPlaylist[0] + difficulty);

					FlxTransitionableState.skipNextTransIn = true;
					FlxTransitionableState.skipNextTransOut = true;
					prevCamFollow = camFollow;

					Song.loadFromJson(PlayState.storyPlaylist[0] + difficulty, PlayState.storyPlaylist[0]);
					FlxG.sound.music.stop();
					backend.StepLog.add('Chart loaded, preparing what the song needs');

					canResync = false;
					LoadingState.prepareToSong();
					LoadingState.loadAndSwitchState(new PlayState(), false, false);
				}
			}
			else
			{
				trace('WENT BACK TO FREEPLAY??');
				
				// ---> ONLINE: BACK TO THE LOBBY WHEN THE SONG ENDS <---
				var isMultiplayer:Bool = (backend.NetworkManager.socket != null && backend.NetworkManager.connected);
				
				// Multiplayer: the screen of who won (nobody was knocked out), and from there back to the lobby
				if(isMultiplayer)
				{
					openOnlineResults();
				}
				else if(!openResults(isNewHighscore))
				{
					backend.StickerTransition.prepare();
					Mods.loadTopMod();
					#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end

					canResync = false;
					
					if (ClientPrefs.data.freeplayStyle == 'V-Slice') {
						backend.StickerTransition.switchState(new FreeplayStateVslice());
					} else {
						backend.StickerTransition.switchState(new FreeplayState());
					}
					FlxG.sound.playMusic(Paths.music('freakyMenu'));
				}
				changedDifficulty = false;
			}
			transitioning = true;
		}
		return true;
	}

	public function KillNotes() {
		while(notes.length > 0) {
			var daNote:Note = notes.members[0];
			daNote.active = false;
			daNote.visible = false;
			invalidateNote(daNote);
		}
		unspawnNotes = [];
		eventNotes = [];
	}

	public var totalPlayed:Int = 0;
	public var totalNotesHit:Float = 0.0;

	// ------------------------------------------------------------------------------------------
	// Results screen
	// ------------------------------------------------------------------------------------------

	/**
	 * Biggest combo of the song.
	 */
	public var maxCombo:Int = 0;

	// What was done on the songs of the week being played, for the results screen at its end
	public static var campaignTallies:states.ResultsState.ResultsTallies = null;
	static var campaignNotesHit:Float = 0;
	static var campaignPlayed:Int = 0;

	public static function resetCampaignTallies():Void
	{
		campaignTallies = {sick: 0, good: 0, bad: 0, shit: 0, missed: 0, combo: 0, maxCombo: 0, totalNotesHit: 0, totalNotes: 0};
		campaignNotesHit = 0;
		campaignPlayed = 0;
	}

	// ------------------------------------------------------------------------------------------
	// For scripts: the engine's options of the song, changed while it's being played

	// (under the long notes, which are on a camera under the HUD's: on the HUD's they'd darken them)
	function makeLaneCamera():Void
	{
		if (camLanes != null) return;
		camLanes = new FlxCamera();
		camLanes.bgColor.alpha = 0;
		backend.GameScaleMode.widenHudWith(camLanes); //(when the lanes are turned on in the middle of the song)
		var under:Int = (camHUDUnder != null) ? FlxG.cameras.list.indexOf(camHUDUnder) : ((camSus != null) ? FlxG.cameras.list.indexOf(camSus) : -1);
		if (under < 0)
		{
			FlxG.cameras.add(camLanes, false);
			return;
		}
		// (flixel has no way to put a camera between others: the ones from there on are taken out and put back after it)
		var after:Array<FlxCamera> = FlxG.cameras.list.slice(under);
		@:privateAccess var drawTargets:Array<Bool> = [for (camera in after) FlxG.cameras.defaults.contains(camera)];
		for (camera in after) FlxG.cameras.remove(camera, false);
		FlxG.cameras.add(camLanes, false);
		for (i => camera in after) FlxG.cameras.add(camera, drawTargets[i]);
	}

	function makeLaneUnderlays(fadeIn:Bool):Void
	{
		if (laneUnderlays != null || playableStrums.length < totalColumns) return;
		makeLaneCamera();

		laneUnderlays = new FlxTypedGroup<FlxSprite>();
		for (i in 0...totalColumns)
		{
			var lane:FlxSprite = new FlxSprite(playableStrums.members[i].x, -FlxG.height).makeGraphic(1, 1, FlxColor.BLACK);
			lane.scale.set(Note.swagWidth, FlxG.height * 3);
			lane.updateHitbox();
			lane.alpha = fadeIn ? 0 : laneUnderlayAlpha;
			lane.cameras = [camLanes];
			laneUnderlays.add(lane);
			if (fadeIn) FlxTween.tween(lane, {alpha: laneUnderlayAlpha}, 1, {ease: FlxEase.circOut, startDelay: 0.5 + (0.2 * i)});
		}
		insert(members.indexOf(uiGroup), laneUnderlays);
	}

	// The other player's lanes (online, when they use "Lane Underlay"): see `otherLaneUnderlay`
	function makeOtherLanes(fadeIn:Bool):Void
	{
		if (otherLanes != null || otherStrums.length < totalColumns) return;
		makeLaneCamera();

		otherLanes = new FlxTypedGroup<FlxSprite>();
		for (i in 0...totalColumns)
		{
			var lane:FlxSprite = new FlxSprite(otherStrums.members[i].x, -FlxG.height).makeGraphic(1, 1, FlxColor.BLACK);
			lane.scale.set(Note.swagWidth, FlxG.height * 3);
			lane.updateHitbox();
			lane.alpha = 0;
			lane.cameras = [camLanes];
			otherLanes.add(lane);
		}
		insert(members.indexOf(uiGroup), otherLanes);
	}

	/**
	 * Turns "Lane Underlay" (the dark lanes under the notes being played) on or off, whatever the option says.
	 * @param alpha How dark they are, from 0 to 1 (0.5 if not given).
	 */
	public function setLaneUnderlay(show:Bool, ?alpha:Float):Void
	{
		showLaneUnderlay = show;
		if (alpha != null) laneUnderlayAlpha = FlxMath.bound(alpha, 0, 1);
		if (show && playableStrums.length >= totalColumns) makeLaneUnderlays(false);
		else if (show) makeLaneCamera(); //(the lanes are made with the receptors)
	}

	/**
	 * Where the ratings, combo numbers and "Combo" go: "game" (in the scene, moving with it) or "hud" (on the screen).
	 */
	public function setScoreCamera(where:String):Void
	{
		scoreCamera = (where != null && where.toLowerCase() == 'game') ? 'Game' : 'HUD';
		if (comboGroup != null) comboGroup.cameras = [scoreCamera == 'Game' ? camGame : camHUD];
	}

	/**
	 * Hides the notes (the "Hidden Notes" gameplay changer), the ones already coming too, or shows them again.
	 */
	public function setHiddenNotes(hide:Bool):Void
	{
		hiddennotes = hide;
		for (note in notes.members)
			if (note != null && note.alive)
				note.visible = !hide;
	}

	function countPlayerNotes():Void
	{
		totalPlayerNotes = 0;
		var scoreableTypes:Map<String, Bool> = [];
		for (note in unspawnNotes)
		{
			if(note == null || note.isSustainNote || note.mustPress == playAsOpponent || note.strumTime < startOnTime) continue;

			var type:String = (note.noteType != null) ? note.noteType : '';
			if(!scoreableTypes.exists(type))
			{
				var scoreable:Bool = true;
				#if HSCRIPT_ALLOWED
				var kind = (type.length > 0) ? backend.VSliceScripts.getNoteKind(type) : null;
				if(kind != null) scoreable = kind.scoreable;
				#end
				scoreableTypes.set(type, scoreable);
			}
			if(scoreableTypes.get(type)) totalPlayerNotes++;
		}
	}

	/**
	 * How many notes got each judgement on this song.
	 */
	public function getTallies():states.ResultsState.ResultsTallies
	{
		var tallies:states.ResultsState.ResultsTallies = {sick: 0, good: 0, bad: 0, shit: 0, missed: songMisses, combo: combo, maxCombo: maxCombo, totalNotesHit: 0, totalNotes: 0};
		for (rating in ratingsData)
		{
			switch(rating.name)
			{
				case 'sick': tallies.sick += rating.hits;
				case 'good': tallies.good += rating.hits;
				case 'bad': tallies.bad += rating.hits;
				case 'shit': tallies.shit += rating.hits;
			}
			tallies.totalNotesHit += rating.hits;
		}
		tallies.totalNotes = tallies.totalNotesHit + tallies.missed;
		if(scriptedTotalNotes && totalPlayerNotes > tallies.totalNotes) tallies.totalNotes = totalPlayerNotes;
		return tallies;
	}

	// Adds this song to what the week has so far
	function addToCampaignTallies():Void
	{
		if(campaignTallies == null) resetCampaignTallies();

		var tallies = getTallies();
		campaignTallies.sick += tallies.sick;
		campaignTallies.good += tallies.good;
		campaignTallies.bad += tallies.bad;
		campaignTallies.shit += tallies.shit;
		campaignTallies.missed += tallies.missed;
		campaignTallies.totalNotesHit += tallies.totalNotesHit;
		campaignTallies.totalNotes += tallies.totalNotes;
		campaignTallies.combo = tallies.combo;
		if(tallies.maxCombo > campaignTallies.maxCombo) campaignTallies.maxCombo = tallies.maxCombo;

		campaignNotesHit += totalNotesHit;
		campaignPlayed += totalPlayed;
	}

	/**
	 * Goes to V-Slice's results screen, about the song that just ended or about the whole week if it was its last song.
	 * Returns false if the screen is turned off, and nothing is done.
	 */
	function openResults(isNewHighscore:Bool):Bool
	{
		if(!ClientPrefs.data.resultsScreen) return false;

		var tallies:states.ResultsState.ResultsTallies = getTallies();
		var accuracy:Float = ratingPercent;
		var title:String = SONG.song;

		var songData:Dynamic = SONG.vslice;
		if(songData != null && songData.artist != null && songData.artist != 'Unknown') title += ' by ' + songData.artist;

		if(isStoryMode)
		{
			if(campaignTallies != null) tallies = campaignTallies;
			accuracy = (campaignPlayed > 0) ? campaignNotesHit / campaignPlayed : 0;

			var week:WeekData = WeekData.getCurrentWeek();
			title = (week != null && week.storyName != null && week.storyName.length > 0) ? week.storyName : WeekData.getWeekFileName();
			if(campaignTitle != null && campaignTitle.length > 0) title = campaignTitle;
		}
		if(Math.isNaN(accuracy)) accuracy = 0;

		// The results are of the player that was picked, who is the chart's player whichever side was played:
		// with Play as Opponent on it'd be the opponent, who has no results of its own and would be shown as Boyfriend
		var player:Character = boyfriend;
		canResync = false;

		#if HSCRIPT_ALLOWED
		backend.VSliceScripts.rememberPlay(this, Paths.formatToSongPath(Song.loadedSongName), Paths.formatToSongPath(Difficulty.getString(null, false)),
			(songData != null && songData.variation != null) ? songData.variation : 'default');
		#end
		MusicBeatState.switchState(new funkin.play.ResultState({
			storyMode: isStoryMode,
			title: title,
			songId: Paths.formatToSongPath(Song.loadedSongName),
			characterId: (player != null) ? player.curCharacter : SONG.player1,
			isNewHighscore: isNewHighscore,
			isPracticeMode: practiceMode,
			isBotPlayMode: cpuControlled,
			difficultyId: Paths.formatToSongPath(Difficulty.getString(null, false)),
			variationId: (songData != null && songData.variation != null) ? songData.variation : 'default',
			scoreData: {
				score: isStoryMode ? campaignScore : songScore,
				tallies: tallies,
				accuracy: accuracy
			}
		}));
		return true;
	}

	public var showCombo:Bool = false;
	public var showComboNum:Bool = true;
	public var showRating:Bool = true;

	// Stores Ratings and Combo Sprites in a group
	public var comboGroup:FlxSpriteGroup;
	// Stores HUD Objects in a Group
	public var uiGroup:FlxSpriteGroup;
	// Stores Note Objects in a Group
	public var noteGroup:FlxTypedGroup<FlxBasic>;

	// The ratings and the combo's numbers of each hit are the same few sprites used again, kept by the image they show. Making new
	// ones for every note leaves a lot for the garbage collector, which on phones is felt as the song stopping for a moment
	var popUpPool:Map<flixel.graphics.FlxGraphic, Array<FlxSprite>> = [];
	var popUpImages:Map<FlxSprite, flixel.graphics.FlxGraphic> = [];
	var popUpsShown:Map<FlxSprite, Bool> = [];

	// Scripts that go through the ratings themselves (Psych's comboGroup, V-Slice's comboPopUps) can keep every sprite they saw and
	// destroy it later, or change one only the first time they see it (VsGorefield's ratings did both, and the song crashed). On a
	// song with one of them each hit makes new sprites, like Psych does
	var popUpsWatched:Bool = false;
	// (V-Slice's scripts that do: V-Slice never takes a rating away before its own fade, those scripts keep them until they're done)
	var vslicePopUpsWatched:Bool = false;
	var popUpScriptsSeen:Int = -1;
	var popUpScriptsRead:Map<String, Bool> = [];

	function scriptsWatchPopUps():Bool
	{
		if(popUpsWatched) return true;

		var files:Array<String> = [];
		#if LUA_ALLOWED
		if(luaArray != null) for (script in luaArray) if(script != null) files.push(script.scriptName);
		#end
		#if HSCRIPT_ALLOWED
		if(hscriptArray != null) for (script in hscriptArray) if(script != null) files.push(script.origin);
		#end
		if(files.length == popUpScriptsSeen) return false; //(no script came since the last look)
		popUpScriptsSeen = files.length;

		for (file in files)
		{
			if(file == null || popUpScriptsRead.exists(file)) continue;
			var mentions:Bool = false;
			#if sys
			if(FileSystem.exists(file))
			{
				var text:String = File.getContent(file);
				mentions = text.indexOf('comboGroup') > -1;
			}
			#end
			popUpScriptsRead.set(file, mentions);
			if(mentions) popUpsWatched = true;
		}

		// (V-Slice's scripts, all of the ones read so far: a script made for a song can be the one that does it)
		#if HSCRIPT_ALLOWED
		if(!popUpsWatched && backend.VSliceScripts.active && hxc.HxcRuntime.loadedCodeMentions('comboPopUps')) popUpsWatched = vslicePopUpsWatched = true;
		#end
		return popUpsWatched;
	}

	// A sprite showing that image, the same as a new one
	function takePopUp(image:flixel.graphics.FlxGraphic):FlxSprite
	{
		if(image == null) return new FlxSprite();
		if(scriptsWatchPopUps()) return new FlxSprite().loadGraphic(image); //(not the game's to use again, see `popUpsWatched`)

		// (one a script destroyed after it was put away is left out)
		var kept:Array<FlxSprite> = popUpPool.get(image);
		var sprite:FlxSprite = null;
		while(kept != null && kept.length > 0 && sprite == null)
		{
			var candidate:FlxSprite = kept.pop();
			if(candidate.velocity != null && candidate.scale != null && candidate.graphic == image) sprite = candidate;
			else popUpImages.remove(candidate);
		}
		if(sprite == null)
		{
			sprite = new FlxSprite().loadGraphic(image);
			popUpImages.set(sprite, image);
			return sprite;
		}

		// (scripts go through the group and change these)
		FlxTween.cancelTweensOf(sprite);
		sprite.revive();
		sprite.active = sprite.visible = sprite.moves = true;
		sprite.setPosition(0, 0);
		sprite.velocity.set();
		sprite.acceleration.set();
		sprite.drag.set();
		sprite.angle = sprite.angularVelocity = sprite.angularAcceleration = 0;
		sprite.setColorTransform();
		sprite.alpha = 1;
		sprite.flipX = sprite.flipY = false;
		sprite.scrollFactor.set(1, 1);
		sprite.shader = null;
		sprite.blend = null;
		sprite.clipRect = null;
		sprite.scale.set(1, 1);
		sprite.updateHitbox();
		return sprite;
	}

	function showPopUp(sprite:FlxSprite):Void
	{
		comboGroup.add(sprite);
		if(popUpImages.exists(sprite)) popUpsShown.set(sprite, true);
	}

	// Done showing: kept to be used again
	function releasePopUp(sprite:FlxSprite):Void
	{
		var image:flixel.graphics.FlxGraphic = popUpImages.get(sprite);
		var moved:Bool = popUpsShown.remove(sprite) && sprite.exists && !comboGroup.members.contains(sprite);
		comboGroup.remove(sprite, true);

		// (one of a script, or one a script destroyed, gave another image or took to a group of its own, isn't the game's to use again)
		if(image == null || moved || sprite.scale == null || sprite.graphic != image)
		{
			popUpImages.remove(sprite);
			sprite.destroy();
			return;
		}

		sprite.exists = false;
		if(!popUpPool.exists(image)) popUpPool.set(image, []);
		popUpPool.get(image).push(sprite);
	}

	private function cachePopUpScore()
	{
		var uiFolder:String = "";
		if (stageUI != "normal")
			uiFolder = uiPrefix + "UI/";

		for (rating in ratingsData)
			Paths.image(uiFolder + rating.image + uiPostfix);
		for (i in 0...10)
			Paths.image(uiFolder + 'num' + i + uiPostfix);
	}

	// The note style the ratings and the combo numbers are drawn with on the songs of V-Slice mods: the song's, or the one a script
	// gave them (`PlayState.instance.comboPopUps.noteStyle`)
	function popUpStyle():funkin.play.notes.notestyle.NoteStyle
	{
		#if HSCRIPT_ALLOWED
		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(!backend.VSliceScripts.active || facade == null) return null;
		var style:funkin.play.notes.notestyle.NoteStyle = (facade.comboPopUps != null) ? facade.comboPopUps.noteStyle : null;
		return (style != null) ? style : facade.noteStyle;
		#else
		return null;
		#end
	}

	/**
	 * Only the rating of a hit popping up ("sick", "good", "bad", "shit"...), with no note and no score: what V-Slice scripts show
	 * with `comboPopUps.displayRating()`. Null when there's no picture for it.
	 */
	public function popUpRating(name:String):FlxSprite
	{
		if(name == null || name.length < 1) name = 'good';
		var image:String = name;
		for (rating in ratingsData)
			if(rating.name == name) image = rating.image;

		var uiFolder:String = "";
		var antialias:Bool = ClientPrefs.data.antialiasing;
		if (stageUI != "normal")
		{
			uiFolder = uiPrefix + "UI/";
			antialias = !isPixelStage;
		}
		var style:funkin.play.notes.notestyle.NoteStyle = popUpStyle();
		var scripted:FlxSprite = scriptedJudgement(style, name);
		if(judgementHidden) return null;
		if(scripted != null)
		{
			placeScriptedJudgement(scripted, false);
			comboGroup.add(scripted);
			fadeJudgement(scripted);
			return scripted;
		}

		var look = (style != null) ? style.getPopUpLook('judgement' + name.charAt(0).toUpperCase() + name.substr(1)) : null;
		var path:String = (look != null) ? look.path : uiFolder + image + uiPostfix;
		if(look == null && !Paths.fileExists('images/$path.png', IMAGE)) return null;

		var rating:FlxSprite = new FlxSprite().loadGraphic(Paths.image(path));
		rating.screenCenter();
		rating.x = FlxG.width * 0.35 - 40 + ClientPrefs.data.comboOffset[0];
		rating.y -= 60 + ClientPrefs.data.comboOffset[1];
		rating.acceleration.y = 550 * playbackRate * playbackRate;
		rating.velocity.y -= FlxG.random.int(140, 175) * playbackRate;
		rating.velocity.x -= FlxG.random.int(0, 10) * playbackRate;
		rating.visible = (!ClientPrefs.data.hideHud && showRating);
		if (!PlayState.isPixelStage) rating.setGraphicSize(Std.int(rating.width * 0.7));
		else rating.setGraphicSize(Std.int(rating.width * daPixelZoom * 0.85));
		rating.antialiasing = antialias;
		if (look != null)
		{
			rating.scale.set(look.scale, look.scale);
			rating.antialiasing = !look.pixel && ClientPrefs.data.antialiasing;
		}
		rating.updateHitbox();
		comboGroup.add(rating);
		fadeJudgement(rating);
		return rating;
	}

	function fadeJudgement(rating:FlxSprite):Void
	{
		FlxTween.tween(rating, {alpha: 0}, 0.2 / playbackRate, {
			onComplete: function(_)
			{
				comboGroup.remove(rating, true);
				rating.destroy();
			},
			startDelay: Conductor.crochet * 0.001 / playbackRate
		});
	}

	/**
	 * A rating as the engine draws it for a note style, sized and at no place yet: what a style of a script gets from
	 * `super.buildJudgementSprite()`. Null when there's no picture for it.
	 */
	public function makeJudgementSprite(name:String, ?style:funkin.play.notes.notestyle.NoteStyle):FlxSprite
	{
		var image:String = name;
		for (rating in ratingsData)
			if(rating.name == name) image = rating.image;

		var uiFolder:String = "";
		var antialias:Bool = ClientPrefs.data.antialiasing;
		if (stageUI != "normal")
		{
			uiFolder = uiPrefix + "UI/";
			antialias = !isPixelStage;
		}
		var look = (style != null) ? style.getPopUpLook('judgement' + name.charAt(0).toUpperCase() + name.substr(1)) : null;
		var path:String = (look != null) ? look.path : uiFolder + image + uiPostfix;
		if(look == null && !Paths.fileExists('images/$path.png', IMAGE)) return null;

		var rating:FlxSprite = new funkin.graphics.FunkinSprite().loadGraphic(Paths.image(path));
		if (!PlayState.isPixelStage) rating.setGraphicSize(Std.int(rating.width * 0.7));
		else rating.setGraphicSize(Std.int(rating.width * daPixelZoom * 0.85));
		rating.antialiasing = antialias;
		if (look != null)
		{
			rating.scale.set(look.scale, look.scale);
			rating.antialiasing = !look.pixel && ClientPrefs.data.antialiasing;
		}
		rating.updateHitbox();
		return rating;
	}

	// If the last `scriptedJudgement()` was a script that wants no rating shown (its `buildJudgementSprite()` gave null)
	var judgementHidden:Bool = false;

	/**
	 * The rating a note style of a script makes of its own (`buildJudgementSprite()`, V-Slice's "dodged" of a mechanic, a rating
	 * with an animation...). Null when the style has no script for it, or leaves it to the engine (`super.buildJudgementSprite()`).
	 */
	function scriptedJudgement(style:funkin.play.notes.notestyle.NoteStyle, name:String):FlxSprite
	{
		judgementHidden = false;
		if(style == null || !style.hasScriptedJudgement()) return null;

		funkin.play.notes.notestyle.NoteStyle.lastDefault = null;
		var sprite:FlxSprite = style.buildJudgementSprite(name);
		var made:FlxSprite = funkin.play.notes.notestyle.NoteStyle.lastDefault;
		funkin.play.notes.notestyle.NoteStyle.lastDefault = null;

		if(made != null && made != sprite) made.destroy(); //(asked for and not used)
		if(sprite == null)
		{
			judgementHidden = true;
			return null;
		}
		if(sprite == made)
		{
			sprite.destroy();
			return null;
		}
		return sprite;
	}

	// The "Game" score camera's ratings pop up next to the player. If the player is out of what the camera shows (or hidden), next to
	// the opponent, then Girlfriend, and if none of them is in it, in the middle of it. Kept inside it. The rating's top left corner,
	// the combo's numbers go under it.
	var gameRatingX:Float = 0;
	var gameRatingY:Float = 0;
	static inline final GAME_RATING_WIDTH:Float = 300;
	static inline final GAME_RATING_HEIGHT:Float = 200;

	function findGameRatingSpot():Void
	{
		var left:Float = camGame.viewLeft;
		var top:Float = camGame.viewTop;
		var right:Float = camGame.viewRight;
		var bottom:Float = camGame.viewBottom;

		for (char in [playableCharacter, otherCharacter, gf])
		{
			if (char == null || !char.exists || !char.visible || char.alpha <= 0) continue;

			// the player's side: Boyfriend's on his left, the opponent's on his right, Girlfriend's over her
			var x:Float = (char == gf) ? (char.x + char.width / 2 - GAME_RATING_WIDTH / 2) : ((char == dad) ? (char.x + char.width + 50) : (char.x - 250));
			var y:Float = char.y + 50;
			var middleX:Float = x + GAME_RATING_WIDTH / 2;
			var middleY:Float = y + GAME_RATING_HEIGHT / 2;
			if (middleX < left || middleX > right || middleY < top || middleY > bottom) continue;

			gameRatingX = Math.max(left, Math.min(x, right - GAME_RATING_WIDTH));
			gameRatingY = Math.max(top, Math.min(y, bottom - GAME_RATING_HEIGHT));
			return;
		}

		gameRatingX = (left + right) / 2 - GAME_RATING_WIDTH / 2;
		gameRatingY = (top + bottom) / 2 - GAME_RATING_HEIGHT / 2;
	}

	// Where a rating made by a script pops up from: where the engine's are (V-Slice puts them in the same place), the size is the script's
	function placeScriptedJudgement(rating:FlxSprite, forHit:Bool):Void
	{
		rating.x = FlxG.width * 0.474 - rating.width / 2 + ClientPrefs.data.comboOffset[0];
		rating.y = FlxG.height * 0.5 - rating.height / 2 - 60 - ClientPrefs.data.comboOffset[1];
		if (forHit && scoreCamera == 'Game')
		{
			findGameRatingSpot();
			rating.x = gameRatingX;
			rating.y = gameRatingY;
		}
		rating.acceleration.y = 550 * playbackRate * playbackRate;
		rating.velocity.y -= FlxG.random.int(140, 175) * playbackRate;
		rating.velocity.x -= FlxG.random.int(0, 10) * playbackRate;
		rating.visible = (!ClientPrefs.data.hideHud && showRating);
	}

	// The numbers of the combo, under the rating, and how far right the last one went. V-Slice's songs show them from a combo of 10, like
	// V-Slice (Psych's from the first note)
	function showComboNumbers(value:Int, placement:Float, style:funkin.play.notes.notestyle.NoteStyle, uiFolder:String, antialias:Bool, xThing:Float):Float
	{
		var shown:Bool = (SONG == null || SONG.vslice == null || value >= 10 || value == 0);
		var daLoop:Int = 0;
		var separatedScore:String = Std.string(value).lpad('0', 3);
		for (i in 0...separatedScore.length)
		{
			var digit:Int = Std.parseInt(separatedScore.charAt(i));
			var digitLook = (style != null) ? style.getPopUpLook('comboNumber$digit') : null;
			var numScore:FlxSprite = takePopUp(Paths.image((digitLook != null) ? digitLook.path : uiFolder + 'num' + digit + uiPostfix));
			numScore.screenCenter();
			numScore.x = placement + (43 * daLoop) - 90 + ClientPrefs.data.comboOffset[2];
			numScore.y += 80 - ClientPrefs.data.comboOffset[3];
			if (scoreCamera == 'Game')
			{
				numScore.x = gameRatingX + 10 + (43 * i);
				numScore.y = gameRatingY + 110;
			}

			if (!PlayState.isPixelStage) numScore.setGraphicSize(Std.int(numScore.width * 0.5));
			else numScore.setGraphicSize(Std.int(numScore.width * daPixelZoom));
			if (digitLook != null) numScore.scale.set(digitLook.scale, digitLook.scale);
			numScore.updateHitbox();

			numScore.acceleration.y = FlxG.random.int(200, 300) * playbackRate * playbackRate;
			numScore.velocity.y -= FlxG.random.int(140, 160) * playbackRate;
			numScore.velocity.x = FlxG.random.float(-5, 5) * playbackRate;
			numScore.visible = !ClientPrefs.data.hideHud;
			numScore.antialiasing = (digitLook != null) ? (!digitLook.pixel && ClientPrefs.data.antialiasing) : antialias;

			if(showComboNum && !cpuControlled && shown)
				showPopUp(numScore);

			FlxTween.tween(numScore, {alpha: 0}, 0.2 / playbackRate, {
				onComplete: function(tween:FlxTween)
				{
					// (out of the group: scripts that go through it, like Gorefield's ratings, would find it there)
					releasePopUp(numScore);
				},
				startDelay: Conductor.crochet * 0.002 / playbackRate
			});

			daLoop++;
			if(numScore.x > xThing) xThing = numScore.x;
		}
		return xThing;
	}

	// V-Slice's songs show "000" when a combo of 10 or more is broken, like V-Slice
	function showComboBreak():Void
	{
		if(cpuControlled || ClientPrefs.data.hideHud) return;
		hideLastPopUps();
		var uiFolder:String = "";
		var antialias:Bool = ClientPrefs.data.antialiasing;
		if (stageUI != "normal")
		{
			uiFolder = uiPrefix + "UI/";
			antialias = !isPixelStage;
		}
		if (scoreCamera == 'Game') findGameRatingSpot();
		showComboNumbers(0, FlxG.width * 0.35, popUpStyle(), uiFolder, antialias, 0);
	}

	// Without Combo Stacking, the ratings and numbers still on the screen go away for the new ones
	function hideLastPopUps():Void
	{
		if (ClientPrefs.data.comboStacking || comboGroup.members.length < 1) return;

		// (V-Slice's scripts that move the ratings themselves destroy them when their own animation ends, and one the game destroyed
		// before was an error then, My Fully Customizable HUD's: those are only hidden, and go when their fade is over)
		var onlyHide:Bool = scriptsWatchPopUps() && vslicePopUpsWatched;
		for (spr in comboGroup.members.copy())
		{
			if(spr == null || spr == msOffsetText) continue; //(that one is used again)
			if(onlyHide)
			{
				spr.visible = false;
				continue;
			}

			comboGroup.remove(spr, true);
			if(popUpImages.exists(spr)) spr.exists = false; //(used again when its fade is over)
			else spr.destroy();
		}
	}

	private function popUpScore(note:Note = null):Void
	{
		var noteDiff:Float = Math.abs(note.strumTime - Conductor.songPosition + ClientPrefs.data.ratingOffset);
		vocals.volume = 1;

		hideLastPopUps();

		var placement:Float = FlxG.width * 0.35;
		var rating:FlxSprite = null;
		var score:Int = 350;

		//tryna do MS based judgment due to popular demand
		var daRating:Rating = Conductor.judgeNote(ratingsData, noteDiff / playbackRate);

		totalNotesHit += daRating.ratingMod;
		note.ratingMod = daRating.ratingMod;
		if(!note.ratingDisabled) daRating.hits++;
		note.rating = daRating.name;
		score = daRating.score;

		// "Only Sick": anything else ends the song
		if (onlySick && !cpuControlled && daRating.name != 'sick')
		{
			vocals.volume = 0;
			opponentVocals.volume = 0;
			doDeathCheck(true);
		}

		if(daRating.noteSplash && !note.noteSplashData.disabled)
			spawnNoteSplashOnNote(note);

		if(!cpuControlled) {
			songScore += score;
			if(!note.ratingDisabled)
			{
				songHits++;
				totalPlayed++;
				RecalculateRating(false);
			}
		}

		var uiFolder:String = "";
		var antialias:Bool = ClientPrefs.data.antialiasing;
		if (stageUI != "normal")
		{
			uiFolder = uiPrefix + "UI/";
			antialias = !isPixelStage;
		}

		var style:funkin.play.notes.notestyle.NoteStyle = popUpStyle();
		var ratingLook = (style != null) ? style.getPopUpLook('judgement' + daRating.name.charAt(0).toUpperCase() + daRating.name.substr(1)) : null;
		// (a note style of a script can make the rating its own way, or have none shown)
		var scriptedRating:FlxSprite = scriptedJudgement(style, daRating.name);
		var ratingShown:Bool = !judgementHidden;
		if(scriptedRating != null) rating = scriptedRating;
		else rating = takePopUp(Paths.image((ratingLook != null) ? ratingLook.path : uiFolder + daRating.image + uiPostfix));
		rating.screenCenter();
		rating.x = placement - 40;
		rating.y -= 60;
		rating.acceleration.y = 550 * playbackRate * playbackRate;
		rating.velocity.y -= FlxG.random.int(140, 175) * playbackRate;
		rating.velocity.x -= FlxG.random.int(0, 10) * playbackRate;
		rating.visible = (!ClientPrefs.data.hideHud && showRating);
		rating.x += ClientPrefs.data.comboOffset[0];
		rating.y -= ClientPrefs.data.comboOffset[1];
		if (scoreCamera == 'Game')
		{
			findGameRatingSpot();
			rating.x = gameRatingX;
			rating.y = gameRatingY;
		}
		if(scriptedRating == null) rating.antialiasing = antialias;

		var comboSpr:FlxSprite = takePopUp(Paths.image(uiFolder + 'combo' + uiPostfix));
		comboSpr.screenCenter();
		comboSpr.x = placement;
		comboSpr.acceleration.y = FlxG.random.int(200, 300) * playbackRate * playbackRate;
		comboSpr.velocity.y -= FlxG.random.int(140, 160) * playbackRate;
		comboSpr.visible = (!ClientPrefs.data.hideHud && showCombo);
		comboSpr.x += ClientPrefs.data.comboOffset[0];
		comboSpr.y -= ClientPrefs.data.comboOffset[1];
		comboSpr.antialiasing = antialias;
		comboSpr.y += 60;
		comboSpr.velocity.x += FlxG.random.int(1, 10) * playbackRate;



		if (!PlayState.isPixelStage)
		{
			if(scriptedRating == null) rating.setGraphicSize(Std.int(rating.width * 0.7));
			comboSpr.setGraphicSize(Std.int(comboSpr.width * 0.7));
		}
		else
		{
			if(scriptedRating == null) rating.setGraphicSize(Std.int(rating.width * daPixelZoom * 0.85));
			comboSpr.setGraphicSize(Std.int(comboSpr.width * daPixelZoom * 0.85));
		}
		if (ratingLook != null && scriptedRating == null)
		{
			rating.scale.set(ratingLook.scale, ratingLook.scale);
			rating.antialiasing = !ratingLook.pixel && ClientPrefs.data.antialiasing;
		}

		comboSpr.updateHitbox();
		if(scriptedRating != null) placeScriptedJudgement(rating, true); //(it's sized already, by the script)
		else rating.updateHitbox();

		var daLoop:Int = 0;
		var xThing:Float = 0;

		if (!cpuControlled)
		{
			if(ratingShown) showPopUp(rating);
			if (showCombo)
				showPopUp(comboSpr);
		}

		xThing = showComboNumbers(combo, placement, style, uiFolder, antialias, xThing);
		comboSpr.x = xThing + 50;
		if (ClientPrefs.data.msOffsetDisplay && !cpuControlled && ratingShown && rating.visible)
			showMsOffset(note, daRating, rating);
		// (each one leaves when its own tween is done, like on V-Slice: a script that cancels the tweens of the ones it sees, to move them
		// its own way, keeps them until it's done with them. The rating went with the combo's tween, which isn't seen when it's hidden)
		FlxTween.tween(rating, {alpha: 0}, 0.2 / playbackRate, {
			onComplete: function(tween:FlxTween)
			{
				releasePopUp(rating);
			},
			startDelay: Conductor.crochet * 0.001 / playbackRate
		});

		FlxTween.tween(comboSpr, {alpha: 0}, 0.2 / playbackRate, {
			onComplete: function(tween:FlxTween)
			{
				releasePopUp(comboSpr);
			},
			startDelay: Conductor.crochet * 0.002 / playbackRate
		});
	}

	/**
	 * "MS Offset Display" (Kade Engine had it): how early or late a note was hit, under its rating. "+12ms Late", "-5ms Early".
	 * One text used again for every hit, it goes up and falls with the rating and fades with it.
	 */
	public var msOffsetText:FlxText;

	function showMsOffset(note:Note, daRating:Rating, rating:FlxSprite):Void
	{
		// (how long after the note's time it was hit, in the song's own time: late is positive)
		var ms:Int = Math.round((Conductor.songPosition - note.strumTime - ClientPrefs.data.ratingOffset) / playbackRate);
		if (msOffsetText == null)
		{
			msOffsetText = new FlxText(0, 0, 0, '', 30);
			msOffsetText.setFormat(Paths.font("vcr.ttf"), 30, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			msOffsetText.borderSize = 2;
		}
		FlxTween.cancelTweensOf(msOffsetText);
		comboGroup.remove(msOffsetText, true); //(added again: over the ratings that came before it)

		var word:String = (ms > 0) ? Language.getPhrase('ms_offset_late', 'Late') : ((ms < 0) ? Language.getPhrase('ms_offset_early', 'Early') : '');
		msOffsetText.text = ((ms > 0) ? '+' : '') + ms + 'ms' + (word.length > 0 ? ' ' + word : '');
		msOffsetText.color = switch (daRating.name)
		{
			case 'sick': 0xFF7FE9FF;
			case 'good': 0xFF7FFF8E;
			case 'bad': 0xFFFFB347;
			case 'shit': 0xFFFF6B6B;
			default: FlxColor.WHITE;
		}
		msOffsetText.antialiasing = ClientPrefs.data.antialiasing;
		msOffsetText.alpha = 1;
		msOffsetText.visible = true;
		comboGroup.add(msOffsetText);
		msOffsetText.cameras = comboGroup.cameras;
		msOffsetText.x = rating.x + (rating.width - msOffsetText.width) / 2;
		msOffsetText.y = rating.y + rating.height + 2;
		msOffsetText.velocity.copyFrom(rating.velocity);
		msOffsetText.acceleration.copyFrom(rating.acceleration);

		FlxTween.tween(msOffsetText, {alpha: 0}, 0.2 / playbackRate, {
			startDelay: Conductor.crochet * 0.001 / playbackRate
		});
	}

	public var strumsBlocked:Array<Bool> = [];
	private function onKeyPress(event:KeyboardEvent):Void
	{

		var eventKey:FlxKey = event.keyCode;
		var key:Int = getKeyFromEvent(keysArray, eventKey);

		if (key > -1)
		{
			#if debug
			//Prevents crash specifically on debug without needing to try catch shit
			@:privateAccess if (!FlxG.keys._keyListMap.exists(eventKey)) return;
			#end

			if(FlxG.keys.checkStatus(eventKey, JUST_PRESSED))
			{
				// (also right after the controller was used: the first key pressed then was lost. keysCheck() sees it too, with a
				// controller's button held at the same time: it's not pressed twice)
				if(!paused) keyboardPresses.push(key);
				// (how long before this frame the key really went down: "Click Between Frames")
				pressDelay = backend.ClickBetweenFrames.delayOf(eventKey);
				keyPressed(key);
				pressDelay = 0;
			}
		}
	}

	// The lanes the keyboard pressed and let go since the last frame: done already, see keysCheck()
	var keyboardPresses:Array<Int> = [];
	var keyboardReleases:Array<Int> = [];

	/** "Click Between Frames": seconds between the key going down and this frame, for the press being handled (0 otherwise). */
	var pressDelay:Float = 0;

	private function keyPressed(key:Int)
	{
		if(cpuControlled || simulation != null || paused || inCutscene || key < 0 || key >= playableStrums.length || !generatedMusic || endingSong || playableCharacter.stunned) return;

		var ret:Dynamic = callOnScripts('onKeyPressPre', [key]);
		if(ret == LuaUtils.Function_Stop) return;

		// more accurate hit time for the ratings?
		var lastTime:Float = Conductor.songPosition;
		if(Conductor.songPosition >= 0 && !startingSong) Conductor.songPosition = musicTime() + Conductor.offset - pressDelay * 1000 * playbackRate;

		// obtain notes that the player can hit
		var plrInputNotes:Array<Note> = notes.members.filter(function(n:Note):Bool {
			var canHit:Bool = n != null && !strumsBlocked[n.noteData] && n.canBeHit && n.playable && !n.tooLate && !n.wasGoodHit && !n.blockHit;
			return canHit && !n.isSustainNote && n.noteData == key;
		});
		plrInputNotes.sort(sortHitNotes);

		if (plrInputNotes.length != 0) { // slightly faster than doing `> 0` lol
			// (the front note of each strumline: the side's receptors and the extra characters' own ones the keys play together. A
			// note of another strumline at the same time is that one's to hit, not a copy to throw away)
			var lines:Array<ExtraCharacter> = [];
			for (index => candidate in plrInputNotes)
			{
				var line:ExtraCharacter = strumlineOf(candidate);
				if(lines.indexOf(line) > -1) continue;
				lines.push(line);

				var funnyNote:Note = candidate; // front note
				var doubleNote:Note = null;
				for (next in (index + 1)...plrInputNotes.length)
					if(strumlineOf(plrInputNotes[next]) == line)
					{
						doubleNote = plrInputNotes[next];
						break;
					}

				if (doubleNote != null && doubleNote.noteData == funnyNote.noteData) {
					// if the note has a 0ms distance (is on top of the current note), kill it
					if (Math.abs(doubleNote.strumTime - funnyNote.strumTime) < 1.0)
						invalidateNote(doubleNote);
					else if (doubleNote.strumTime < funnyNote.strumTime && doubleNote.lowPriority == funnyNote.lowPriority)
					{
						// (not one to be hit last, a Hurt Note right before a note: it took the note's place)
						// replace the note if its ahead of time (or at least ensure "doubleNote" is ahead)
						funnyNote = doubleNote;
					}
				}
				goodNoteHit(funnyNote);
			}
		}
		else
		{
			// V-Slice scripts are told of every press with nothing to hit, before it counts (V-Slice always tells them,
			// `onNoteGhostMiss`): they can call it off or change what it costs. With Ghost Tapping on only the characters' are
			var calledOff:Bool = false;
			#if HSCRIPT_ALLOWED
			var ghostTap:Bool = ClientPrefs.data.ghostTapping;
			calledOff = backend.VSliceScripts.onGhostMiss(key, ghostTap ? 0 : -pressMissDamage * healthLoss, ghostTap ? 0 : -10);
			#end
			if (ClientPrefs.data.ghostTapping)
				callOnScripts('onGhostTap', [key]);
			else if (!calledOff)
				noteMissPress(key);
		}

		// Needed for the  "Just the Two of Us" achievement.
		//									- Shadow Mario
		if(!keysPressed.contains(key)) keysPressed.push(key);

		//more accurate hit time for the ratings? part 2 (Now that the calculations are done, go back to the time it was before for not causing a note stutter)
		Conductor.songPosition = lastTime;

		var spr:StrumNote = playableStrums.members[key];
		if(strumsBlocked[key] != true && spr != null && (spr.animation.curAnim == null || spr.animation.curAnim.name != 'confirm'))
		{
			spr.playAnim('pressed');
			spr.resetAnim = 0;
		}
		for (extraStrum in playedExtraStrums(key))
			if(extraStrum.animation.curAnim == null || extraStrum.animation.curAnim.name != 'confirm')
			{
				extraStrum.playAnim('pressed');
				extraStrum.resetAnim = 0;
			}

		// ---> ADICIONADO AQUI: Envia que a tecla foi pressionada! <---
		if (backend.NetworkManager.connected) {
			backend.NetworkManager.send("KEY_PRESS|" + key);
		}

		callOnScripts('onKeyPress', [key]);
	}

	public static function sortHitNotes(a:Note, b:Note):Int
	{
		if (a.lowPriority && !b.lowPriority)
			return 1;
		else if (!a.lowPriority && b.lowPriority)
			return -1;

		return FlxSort.byValues(FlxSort.ASCENDING, a.strumTime, b.strumTime);
	}

	private function onKeyRelease(event:KeyboardEvent):Void
	{
		var eventKey:FlxKey = event.keyCode;
		var key:Int = getKeyFromEvent(keysArray, eventKey);
		if(key > -1)
		{
			if(!paused) keyboardReleases.push(key);
			keyReleased(key);
		}
	}

	private function keyReleased(key:Int)
	{
		if(cpuControlled || simulation != null || !startedCountdown || paused || key < 0 || key >= playableStrums.length) return;

		var ret:Dynamic = callOnScripts('onKeyReleasePre', [key]);
		if(ret == LuaUtils.Function_Stop) return;

		for (extraStrum in playedExtraStrums(key))
		{
			extraStrum.playAnim('static');
			extraStrum.resetAnim = 0;
		}
		var spr:StrumNote = playableStrums.members[key];
		if(spr != null)
		{
			spr.playAnim('static');
			spr.resetAnim = 0;
		}

		// ---> ADICIONADO AQUI: Envia que a tecla foi solta! <---
		if (backend.NetworkManager.connected) {
			backend.NetworkManager.send("KEY_RELEASE|" + key);
		}

		callOnScripts('onKeyRelease', [key]);
	}

	public static function getKeyFromEvent(arr:Array<String>, key:FlxKey):Int
	{
		if(key != NONE)
		{
			for (i in 0...arr.length)
			{
				var note:Array<FlxKey> = Controls.instance.keyboardBinds[arr[i]];
				for (noteKey in note)
					if(key == noteKey)
						return i;
			}
		}
		return -1;
	}

	// Hold notes
	private function keysCheck():Void
	{
		// HOLDING
		var holdArray:Array<Bool> = [];
		var pressArray:Array<Bool> = [];
		var releaseArray:Array<Bool> = [];
		for (key in keysArray)
		{
			holdArray.push(controls.pressed(key));
			pressArray.push(controls.justPressed(key));
			releaseArray.push(controls.justReleased(key));
		}
		var anyReleased:Bool = releaseArray.contains(true);
		for (key in keyboardPresses) pressArray[key] = false;
		for (key in keyboardReleases) releaseArray[key] = false;

		// TO DO: Find a better way to handle controller inputs, this should work for now
		if(controls.controllerMode && pressArray.contains(true))
			for (i in 0...pressArray.length)
				if(pressArray[i] && strumsBlocked[i] != true)
					keyPressed(i);

		// the touch controls press and let go of the keys like a keyboard would (a controller already goes through the lines above)
		if(touchNotes != null && !controls.controllerMode)
			for (i in 0...keysArray.length)
			{
				if(backend.TouchControls.justPressed(keysArray[i]) && strumsBlocked[i] != true)
				{
					// (judged at the moment the finger touched the screen, not when this frame saw it: see TouchControls.pressDelayOf())
					pressDelay = backend.TouchControls.pressDelayOf(keysArray[i]);
					keyPressed(i);
					pressDelay = 0;
				}
				else if(backend.TouchControls.justReleased(keysArray[i])) keyReleased(i);
			}

		if (startedCountdown && !inCutscene && !playableCharacter.stunned && generatedMusic)
		{
			if (notes.length > 0) {
				for (n in notes) { // I can't do a filter here, that's kinda awesome
					var canHit:Bool = (n != null && !strumsBlocked[n.noteData] && n.canBeHit
						&& n.playable && !n.tooLate && !n.wasGoodHit && !n.blockHit);

					if (guitarHeroSustains)
						canHit = canHit && n.parent != null && n.parent.wasGoodHit;

					if (canHit && n.isSustainNote) {
						var released:Bool = !holdArray[n.noteData];

						if (!released)
							goodNoteHit(n);
					}
				}
			}

			if (!holdArray.contains(true) || endingSong || playAsOpponent)
				playerDance();

			#if ACHIEVEMENTS_ALLOWED
			else checkForAchievement(['oversinging']);
			#end
		}

		// TO DO: Find a better way to handle controller inputs, this should work for now
		if((controls.controllerMode || strumsBlocked.contains(true)) && anyReleased)
			for (i in 0...releaseArray.length)
				if(releaseArray[i] || strumsBlocked[i] == true)
					keyReleased(i);
	}

	function noteMiss(daNote:Note):Void { //You didn't hit the key and let it go offscreen, also used by Hurt Notes
		#if HSCRIPT_ALLOWED
		if(backend.VSliceScripts.onNoteMiss(daNote)) return; //a V-Slice script dealt with it, like the notes that aren't supposed to be hit
		#end

		// a long note that was let go, or not hit at all
		if(grpHoldCovers != null && (daNote.isSustainNote || daNote.tail.length > 0)) grpHoldCovers.drop(strumOf(daNote));

		//Dupe note remove
		notes.forEachAlive(function(note:Note) {
			if (daNote != note && daNote.mustPress == note.mustPress && daNote.noteData == note.noteData && daNote.isSustainNote == note.isSustainNote && Math.abs(daNote.strumTime - note.strumTime) < 1)
				invalidateNote(note);
		});

		noteMissCommon(daNote.noteData, daNote);

		if (backend.NetworkManager.connected && daNote.playable) {
			backend.NetworkManager.send("MISS|" + daNote.noteData + "|" + (daNote.isSustainNote ? "1" : "0"));
		}

		stagesFunc(function(stage:BaseStage) stage.noteMiss(daNote));
		healthForPlayer = true;
		var result:Dynamic = callOnLuas('noteMiss', [notes.members.indexOf(daNote), daNote.noteData, daNote.noteType, daNote.isSustainNote]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript('noteMiss', [daNote]);
		healthForPlayer = false;
	}

	// With Bot Play, a note whose hit a V-Slice script called off (one that's made to be missed) is missed like on V-Slice: the scripts
	// are told and the character misses it, it just costs nothing. (The bot's other notes are never missed)
	function botNoteMiss(daNote:Note):Void
	{
		#if HSCRIPT_ALLOWED
		if(daNote.isSustainNote || !daNote.extraData.exists('vsliceCancelled') || backend.VSliceScripts.onNoteMiss(daNote)) return;
		missAnimations(daNote.noteData, daNote, 0);
		#end
	}

	function noteMissPress(direction:Int = 1):Void //You pressed a key when there was no notes to press for this key
	{
		if(ClientPrefs.data.ghostTapping) return; //fuck it

		// (what V-Slice scripts made of it: its health and score, and if the sound and the animation are played)
		var asked:Dynamic = null;
		#if HSCRIPT_ALLOWED
		asked = backend.VSliceScripts.takeGhostMissResult();
		#end
		noteMissCommon(direction, null, asked == null || asked.anim);
		if(asked != null)
		{
			health += asked.health + pressMissDamage * healthLoss;
			songScore += Std.int(asked.score + 10);
		}

		if (backend.NetworkManager.connected) {
			backend.NetworkManager.send("MISSPRESS|" + direction);
		}

		if(asked == null || asked.sound) FlxG.sound.play(Paths.soundRandom('missnote', 1, 3), FlxG.random.float(0.1, 0.2));
		stagesFunc(function(stage:BaseStage) stage.noteMissPress(direction));
		healthForPlayer = true;
		callOnScripts('noteMissPress', [direction]);
		healthForPlayer = false;
	}

	function noteMissCommon(direction:Int, note:Note = null, playAnims:Bool = true)
	{
		// score and data
		var subtract:Float = pressMissDamage;
		if(note != null) subtract = note.missHealth;

		// GUITAR HERO SUSTAIN CHECK LOL!!!!
		if (note != null && guitarHeroSustains && note.parent == null) {
			if(note.tail.length > 0) {
				note.alpha = 0.35;
				for(childNote in note.tail) {
					childNote.alpha = note.alpha;
					childNote.missed = true;
					childNote.canBeHit = false;
					childNote.ignoreNote = true;
					childNote.tooLate = true;
				}
				note.missed = true;
				note.canBeHit = false;

				//subtract += 0.385; // you take more damage if playing with this gameplay changer enabled.
				// i mean its fair :p -Crow
				subtract *= note.tail.length + 1;
				// i think it would be fair if damage multiplied based on how long the sustain is -[REDACTED]
			}

			if (note.missed)
				return;
		}
		if (note != null && guitarHeroSustains && note.parent != null && note.isSustainNote) {
			if (note.missed)
				return;

			var parentNote:Note = note.parent;
			if (parentNote.wasGoodHit && parentNote.tail.length > 0) {
				for (child in parentNote.tail) if (child != note) {
					child.missed = true;
					child.canBeHit = false;
					child.ignoreNote = true;
					child.tooLate = true;
				}
			}
		}

		if(instakillOnMiss)
		{
			vocals.volume = 0;
			opponentVocals.volume = 0;
			doDeathCheck(true);
		}

		var lastCombo:Int = combo;
		combo = 0;
		if(lastCombo >= 10 && SONG != null && SONG.vslice != null) showComboBreak();

		health -= subtract * healthLoss;
		songScore -= 10;
		if(!endingSong) { songMisses++; backend.OnlineGuard.misses++; }
		totalPlayed++;
		RecalculateRating(true);

		if(playAnims) missAnimations(direction, note, lastCombo);
	}

	// Whoever missed plays the animation of it (and Girlfriend is sad about the combo that was lost)
	function missAnimations(direction:Int, note:Note, lastCombo:Int):Void
	{
		var char:Character = playableCharacter;
		if((note != null && note.gfNote) || (SONG.notes[curSection] != null && SONG.notes[curSection].gfSection)) char = gf;

		#if HSCRIPT_ALLOWED
		// (on V-Slice's songs the ones that miss are whoever is singing the player's side: see backend.VSliceScripts)
		char = backend.VSliceScripts.missCharacters(char, direction, note);
		#end

		missExtraCharacters(note, direction, playAsOpponent ? 'opponent' : 'player');
		if(char != null && (note == null || !note.noMissAnimation) && char.hasMissAnimations && ExtraCharacter.mainSings(note))
		{
			var postfix:String = '';
			if(note != null) postfix = note.animSuffix;

			var dirIndex:Int = Std.int(Math.abs(Math.min(singAnimations.length-1, backend.ExtraKeys.animShape(direction))));
			var animToPlay:String = singAnimations[dirIndex] + 'miss' + postfix;
			if((note == null || note.isSustainNote || !sungByScript(char, note, animToPlay)) && !char.singByScript(dirIndex, true, postfix)) char.playAnim(animToPlay, true);

			// (Psych's: V-Slice's characters have the "drop" ones for it, see Character.playComboDropAnimation(), and nothing there plays
			// a "sad" that a mod left in its file, which can be out of place)
			if(char != gf && lastCombo > 5 && gf != null && !gf.isVSlice && gf.hasAnimation('sad'))
			{
				gf.playAnim('sad');
				gf.specialAnim = true;
			}
		}
		//playableVoice().volume = 0;
	}

	var _lastHealthLog:Int = -1;

	// Online: when the other player last had a long note held (see otherSideHolding())
	var lastOtherHoldTime:Float = -99999;

	/**
	 * Online, if the other player is holding a long note right now.
	 */
	public function otherSideHolding():Bool
		return backend.NetworkManager.connected && Math.abs(Conductor.songPosition - lastOtherHoldTime) < 150;

	// If the last callOnHScript() was stopped by a V-Slice script (see hitCalledOff())
	var vsliceStopped:Bool = false;

	/**
	 * If a script called off a note's hit, returning `Function_Stop` on `goodNoteHitPre`/`opponentNoteHitPre`.
	 * That's what it does since Psych 1.0; on Psych 0.7.3 and older it only kept HScript from being told about the hit, and old mods
	 * return it with that in mind (on every note of a song, to keep their HScript out of it): with the hit called off, the notes
	 * were never hit and the one playing missed them all. So the songs of those mods, whose charts are from before Psych 1.0, keep
	 * that old meaning. V-Slice scripts always call the hit off (their `event.cancel()`).
	 */
	function hitCalledOff(result:Dynamic):Bool
	{
		if(result != LuaUtils.Function_Stop) return false;
		return vsliceStopped || SONG == null || SONG.oldPsychChart != true;
	}

	// The lanes of V-Slice 0.9's "ScrollVelocity" events, when the V-Slice chart has some (see `velocityLanes`)
	function buildVelocityLanes():Void
	{
		velocityLanes = null;
		velocityLaneList = null;
		var vslice:Dynamic = (SONG != null) ? SONG.vslice : null;
		var list:Array<Dynamic> = (vslice != null) ? vslice.eventValues : null;
		if(list == null) return;
		var events:Array<funkin.data.song.SongData.SongEventData> = [
			for (event in list)
				if(event != null && event.e == 'ScrollVelocity')
					new funkin.data.song.SongData.SongEventData((event.t != null) ? event.t : 0, event.e, event.v)
		];
		if(events.length < 1) return;

		velocityLanes = [
			funkin.play.notes.ScrollVelocityLane.build(events, 'opponent'),
			funkin.play.notes.ScrollVelocityLane.build(events, 'player')
		];
		velocityLanesChanged();
		updateVelocityLanes();
	}

	/**
	 * After `velocityLanes` was changed (a script gave a strumline lanes of its own): the ones updated each frame.
	 */
	public static function velocityLanesChanged():Void
	{
		velocityLaneList = null;
		if(velocityLanes == null) return;
		velocityLaneList = [];
		for (side in velocityLanes) if(side != null) for (lane in side) if(lane != null && !velocityLaneList.contains(lane)) velocityLaneList.push(lane);
	}

	function updateVelocityLanes():Void
	{
		if(velocityLaneList == null) return;
		var sides:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(sides != null && !sides.hasSideSpeeds()) sides = null;
		for (lane in velocityLaneList)
		{
			var speed:Float = songSpeed;
			if(sides != null) speed = ((velocityLanes[1] != null && velocityLanes[1].contains(lane)) ? sides.chartPlayerStrumline : sides.chartOpponentStrumline).scrollSpeed;
			lane.update(Conductor.songPosition, speed);
		}
	}

	// The time before their own each side's notes come in at, from V-Slice's strumlines that have one of their own
	// (`useCustomRenderDistance`): [opponent, player], null for the sides without one, or null for no side
	function customSpawnTimes():Array<Null<Float>>
	{
		#if HSCRIPT_ALLOWED
		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;

		if(facade == null || !backend.VSliceScripts.active)
			return null;

		var opponent = facade.opponentStrumline;
		var player = facade.playerStrumline;

		var opponentCustom:Bool =
			opponent != null && opponent.useCustomRenderDistance;

		var playerCustom:Bool =
			player != null && player.useCustomRenderDistance;

		if(!opponentCustom && !playerCustom)
			return null;

		return [
			opponentCustom ? opponent.customRenderDistanceMs : null,
			playerCustom ? player.customRenderDistanceMs : null
		];
		#else
		return null;
		#end
	}

	function opponentNoteHit(note:Note):Void
	{
		// (a note whose hit a V-Slice script called off comes back every frame until it's gone: what it costs is taken once)
		var calledOff:Bool = note.extraData.exists('vsliceCancelled');
        // (only notes that are sung count: the ghost is the pose of the last one, so it has to be the same character's)
        if (!note.isSustainNote && !note.noAnimation && !note.hitCausesMiss && !calledOff && ExtraCharacter.mainSings(note))
        {
            var singer:Character = (note.gfNote || note.noteType == 'GF Sing') ? gf : otherCharacter;
            var timeDiff = Math.abs(note.strumTime - lastOpponentHitTime);
            
            if (timeDiff <= 35 && ghostNotes && singer == lastOpponentSinger)
                spawnGhost(singer, lastOpponentNoteData);
            
            lastOpponentHitTime = note.strumTime;
            lastOpponentNoteData = note.noteData;
            lastOpponentSinger = singer;
        }

		//var result:Dynamic = callOnLuas('opponentNoteHitPre', [notes.members.indexOf(note), Math.abs(note.noteData), note.noteType, note.isSustainNote]);
		// (scripts are told by the side of the song the note is on: the player's notes are "goodNoteHit" whoever hits them)
		// Online the other player is the one singing these, and every note they hit already costs health (the tug of war, see
		// networkOpponentHit()). Songs that take health whenever the opponent sings do it on these callbacks, made for a computer
		// opponent: what they take is given back, everything else they do here stays
		var guardHealth:Bool = backend.NetworkManager.connected;
		if(guardHealth && note.isSustainNote) lastOtherHoldTime = Conductor.songPosition;
		var healthBefore:Float = health;
		var luaPre = note.mustPress ? 'goodNoteHitPre' : 'opponentNoteHitPre';
		vsliceStopped = false;
		var result:Dynamic = callOnLuas(luaPre, [notes.members.indexOf(note), Math.abs(note.noteData), note.noteType, note.isSustainNote]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) result = callOnHScript(luaPre, [note]);
		if(guardHealth && health < healthBefore) health = healthBefore;
		if(hitCalledOff(result)) return;

		// (Health Drain: only for a hit that happens, not one a script called off: those notes are the one playing's to hit on some
		// songs)
		if (healthDrain > 0 && !calledOff && note.mustPress == playAsOpponent)
        {
            var balancedDrain:Float = healthDrain * 0.1;

            if (note.isSustainNote) {
                health -= balancedDrain * 0.02; 
            } else {
                health -= balancedDrain;
            }
            if (health < 0.01) {
                health = 0.01;
            }
        }

		// (V-Slice's songs bop from their start, unless a script stopped them: a note doesn't turn them back on)
		if (songName != 'tutorial' && (SONG == null || SONG.vslice == null))
			camZooming = true;

        var botChar:Character = note.mustPress ? boyfriend : dad;

        if(note.noteType == 'Hey!' && ExtraCharacter.mainSings(note) && botChar.hasAnimation('hey'))
        {
            if(!note.noAnimation) singExtraCharacters(note, singAnimations[backend.ExtraKeys.animShape(note.noteData)] + note.animSuffix);
            botChar.playAnim('hey', true);
            botChar.specialAnim = true;
            botChar.heyTimer = 0.6;
        }
        else if(!note.noAnimation)
        {
            var char:Character = botChar;
            var animToPlay:String = singAnimations[Std.int(Math.abs(Math.min(singAnimations.length-1, backend.ExtraKeys.animShape(note.noteData))))] + note.animSuffix;
            if(note.gfNote) char = gf;
            singExtraCharacters(note, animToPlay);

            if(char != null && char.animation != null && ExtraCharacter.mainSings(note)) //(not one a script destroyed)
            {
                var canPlay:Bool = true;
                if(note.isSustainNote)
                {
                    var holdAnim:String = animToPlay + '-hold';
                    if(char.animation.exists(holdAnim)) animToPlay = holdAnim;
                    if(char.getAnimationName() == holdAnim || char.getAnimationName() == holdAnim + '-loop') canPlay = false;
                    // (a long note keeps the singing going, it doesn't cut what an event or a script made the character do)
                    if(char.specialAnim) canPlay = false;
                    if(!holdSingsAgain()) canPlay = false;
                }

                if(canPlay && !sungByScript(char, note, animToPlay) && !char.singByScript(Std.int(Math.abs(Math.min(singAnimations.length-1, backend.ExtraKeys.animShape(note.noteData)))), false, note.animSuffix))
                    char.playAnim(animToPlay, true);
                char.holdTimer = 0;
            }
        }

        if(playAsOpponent || opponentVocals.length <= 0) vocals.volume = 1;
        lightReceptor(note, false);
        note.hitByOpponent = true;
        showHoldCover(note, false);
        
        healthBefore = health;
        if(note.mustPress) stagesFunc(function(stage:BaseStage) stage.goodNoteHit(note));
        else stagesFunc(function(stage:BaseStage) stage.opponentNoteHit(note));
		var luaEvent = note.mustPress ? 'goodNoteHit' : 'opponentNoteHit';
        var result:Dynamic = callOnLuas(luaEvent, [notes.members.indexOf(note), Math.abs(note.noteData), note.noteType, note.isSustainNote]);
        if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript(luaEvent, [note]);
        if(guardHealth && health < healthBefore) health = healthBefore;

        if (!note.isSustainNote) invalidateNote(note);

        if (note.isSustainNote)
        {
            if (note.gfNote || note.noteType == 'GF Sing')
            {
                if (gf != null) gf.holdTimer = 0;
            }
            else if (ExtraCharacter.mainSings(note))
            {
                botChar.holdTimer = 0;
            }
        }
	}

	public function goodNoteHit(note:Note):Void
	{
		if(note.wasGoodHit) return;

        if (!note.isSustainNote && !note.noAnimation && !note.hitCausesMiss && ExtraCharacter.mainSings(note))
        {
            var singer:Character = (note.gfNote || note.noteType == 'GF Sing') ? gf : playableCharacter;
            var timeDiff = Math.abs(note.strumTime - lastPlayerHitTime);
            
            if (timeDiff <= 35 && ghostNotes && singer == lastPlayerSinger)
                spawnGhost(singer, lastPlayerNoteData);
            
            lastPlayerHitTime = note.strumTime;
            lastPlayerNoteData = note.noteData;
            lastPlayerSinger = singer;
        }

		if(cpuControlled && note.ignoreNote) return;

		var isSus:Bool = note.isSustainNote;
		var leData:Int = Math.round(Math.abs(note.noteData));
		var leType:String = note.noteType;

		//var result:Dynamic = callOnLuas('goodNoteHitPre', [notes.members.indexOf(note), leData, leType, isSus]);
		// Songs that take health away whenever the opponent sings do it on these callbacks, to be hard on the player.
		// With the opponent being the one played, these are the notes that were just hit right: they don't cost health
		var healthBefore:Float = health;
		var luaPre = note.mustPress ? 'goodNoteHitPre' : 'opponentNoteHitPre';
		vsliceStopped = false;
		var result:Dynamic = callOnLuas(luaPre, [notes.members.indexOf(note), leData, leType, isSus]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) result = callOnHScript(luaPre, [note]);
		if(playAsOpponent && health < healthBefore) health = healthBefore;
		if(hitCalledOff(result)) return;

		note.wasGoodHit = true;

		if (backend.NetworkManager.connected && note.playable) {
			var isSus:String = note.isSustainNote ? "1" : "0";
			backend.NetworkManager.send("HIT|" + note.noteData + "|" + isSus);
		}

		if (note.hitsoundVolume > 0 && !note.hitsoundDisabled)
			FlxG.sound.play(Paths.sound(note.hitsound), note.hitsoundVolume);

		var playerChar:Character = note.mustPress ? boyfriend : dad;

		if(!note.hitCausesMiss)
		{
			if(!note.noAnimation)
			{
				var animToPlay:String = singAnimations[Std.int(Math.abs(Math.min(singAnimations.length-1, backend.ExtraKeys.animShape(note.noteData))))] + note.animSuffix;
				singExtraCharacters(note, animToPlay);

				var char:Character = playerChar;
				var animCheck:String = 'hey';
				if(note.gfNote)
				{
					char = gf;
					animCheck = 'cheer';
				}

				if(char != null && char.animation != null && ExtraCharacter.mainSings(note)) //(not one a script destroyed)
				{
					var canPlay:Bool = true;
					if(note.isSustainNote)
					{
						var holdAnim:String = animToPlay + '-hold';
						if(char.animation.exists(holdAnim)) animToPlay = holdAnim;
						if(char.getAnimationName() == holdAnim || char.getAnimationName() == holdAnim + '-loop') canPlay = false;
						// (a long note keeps the singing going, it doesn't cut what an event or a script made the character do)
						if(char.specialAnim) canPlay = false;
						if(!holdSingsAgain()) canPlay = false;
					}
	
					if(canPlay && !sungByScript(char, note, animToPlay) && !char.singByScript(Std.int(Math.abs(Math.min(singAnimations.length-1, backend.ExtraKeys.animShape(note.noteData)))), false, note.animSuffix))
						char.playAnim(animToPlay, true);
					char.holdTimer = 0;

					if(note.noteType == 'Hey!')
					{
						if(char.hasAnimation(animCheck))
						{
							char.playAnim(animCheck, true);
							char.specialAnim = true;
							char.heyTimer = 0.6;
						}
					}
				}
			}

			lightReceptor(note, !cpuControlled && simulation == null);
			playableVoice().volume = 1;
			showHoldCover(note, true);

			if (!note.isSustainNote)
			{
				combo++;
				if(combo > 9999) combo = 9999;
				if(combo > maxCombo) maxCombo = combo;
				popUpScore(note);
			}
			var gainHealth:Bool = true;
			if (guitarHeroSustains && note.isSustainNote) gainHealth = false;
			
			if (gainHealth) {
				health += note.hitHealth * healthGain;
				
				// ---> LIMITE SEGURO DE ACERTOS <---
				// Online, hitting notes only fills the health up to 1.75:
				// playing well alone doesn't knock the opponent out.
				if (backend.NetworkManager.connected && health > 1.75) {
					health = 1.75;
				}
			}

		}
		else
		{
			if(!note.noMissAnimation)
			{
				switch(note.noteType)
				{
					case 'Hurt Note':
						if(playerChar.hasAnimation('hurt'))
						{
							playerChar.playAnim('hurt', true);
							playerChar.specialAnim = true;
						}
				}
			}

			noteMiss(note);
			if(!note.noteSplashData.disabled && !note.isSustainNote) spawnNoteSplashOnNote(note);
		}

		if(note.mustPress) stagesFunc(function(stage:BaseStage) stage.goodNoteHit(note));
		else stagesFunc(function(stage:BaseStage) stage.opponentNoteHit(note));
		healthBefore = health;
		var luaEvent = note.mustPress ? 'goodNoteHit' : 'opponentNoteHit';
		var result:Dynamic = callOnLuas(luaEvent, [notes.members.indexOf(note), leData, leType, isSus]);
		if(result != LuaUtils.Function_Stop && result != LuaUtils.Function_StopHScript && result != LuaUtils.Function_StopAll) callOnHScript(luaEvent, [note]);
		if(playAsOpponent && health < healthBefore) health = healthBefore;

		if(!note.isSustainNote) invalidateNote(note);

        if (note.isSustainNote)
        {
            if (note.gfNote || note.noteType == 'GF Sing')
            {
                if (gf != null) gf.holdTimer = 0;
            }
            else
            {
                playerChar.holdTimer = 0;
            }
        }
	}

	public function invalidateNote(note:Note):Void {
		note.kill();
		notes.remove(note, true);
		note.destroy();
	}

	public function spawnNoteSplashOnNote(note:Note) {
		if(note != null) {
			var strum:StrumNote = strumOf(note);
			if(strum != null)
				spawnNoteSplash(strum.psychX, strum.psychY, note.noteData, note, strum);
		}
	}

	public function spawnNoteSplash(x:Float = 0, y:Float = 0, ?data:Int = 0, ?note:Note, ?strum:StrumNote, ?texture:String) {
		if(cpuControlled || (note != null && note.touchMiniMode)) return;
		if(strum != null && strum.touchHome != null && otherStrums.members.contains(strum)) return;
		var splash:NoteSplash = grpNoteSplashes.recycle(NoteSplash);
		splash.babyArrow = strum;
		splash.spawnSplashNote(x, y, data, note, true, texture);
		grpNoteSplashes.add(splash);
	}

	// ------------------------------------------------------------------------------------------
	// The HUD with the Widescreen option
	// ------------------------------------------------------------------------------------------

	// How far left the opponent's receptors were moved for the Widescreen option (in the game's pixels)
	var wideHudShift:Float = 0;

	/**
	 * With Widescreen (and a window wider than 16:9), the opponent's receptors go to the left edge of the screen, the same
	 * distance from it they have from the game's edge, like V-Slice places them on wide screens. The player's stay where they are,
	 * from the middle, like there. Moved by the difference only, when the window changes: where a script put them is kept.
	 * (Not with Middlescroll, whose sides are laid out around the middle, nor with the touch layout of phones)
	 */
	function fitWideHud():Void
	{
		var wanted:Float = (ClientPrefs.data.middleScroll || backend.TouchControls.touchLayout()) ? 0 : backend.GameScaleMode.hudPad();
		var move:Float = wanted - wideHudShift;
		if(move == 0 || opponentStrums == null) return;
		wideHudShift = wanted;
		for (strum in opponentStrums.members)
		{
			if(strum == null) continue;
			strum.x -= move;
			strum.setHome();
		}
	}

	function onWideHudResized(_:Int, _:Int):Void
	{
		if(opponentStrums == null || opponentStrums.length == 0) return;
		fitWideHud();
		for (i in 0...opponentStrums.length)
			setOnScripts('defaultOpponentStrumX' + i, opponentStrums.members[i].x);
	}

	override function destroy() {
		backend.LateImages.stop();
		// (the song went on alone: the player's own settings for the next one)
		if(backend.NetworkManager.inMatch() && !backend.NetworkManager.connected) backend.NetworkManager.restoreSettings();
		if(simulation != null) simulation.destroy();
		videoCover.stop();
		FlxG.signals.gameResized.remove(onWideHudResized);
		backend.ExtraKeys.setFitScale(1); //(the menus' arrows are the usual size)
		velocityLanes = null;
		velocityLaneList = null;
		for (kept in popUpPool)
			for (sprite in kept) sprite.destroy();
		popUpPool.clear();
		popUpImages.clear();
		popUpsShown.clear();

		if(touchNotes != null) touchNotes.destroy();
		touchNotes = null;
		backend.TouchControls.restoreDownScroll();
		if(levelAtStart != null) Paths.setCurrentLevel(levelAtStart); //(a stage changed to in the middle of the song had its own library)
		backend.ClickBetweenFrames.stop();
		#if LUA_ALLOWED psychlua.VortexFunctions.restoreWindow(); #end //(what scripts did to the window)
		Note.opponentPlay = false;
		FlxG.signals.preUpdate.remove(restoreGuardedHud);
		FlxG.signals.preUpdate.remove(followMainVoices);
		extraVocals = [];
		GameOverSubstate.dropPreloaded();

		if (psychlua.CustomSubstate.instance != null)
		{
			closeSubState();
			resetSubState();
		}

		#if LUA_ALLOWED
		for (lua in luaArray)
		{
			lua.call('onDestroy', []);
			lua.stop();
		}
		luaArray = null;
		FunkinLua.customFunctions.clear();
		#end

		#if HSCRIPT_ALLOWED
		for (script in hscriptArray)
			if(script != null)
			{
				if(script.exists('onDestroy')) script.call('onDestroy');
				script.destroy();
			}

		hscriptArray = null;
		backend.VSliceScripts.destroy();
		#end
		stagesFunc(function(stage:BaseStage) stage.destroy());

		#if VIDEOS_ALLOWED
		if(videoCutscene != null)
		{
			videoCutscene.destroy();
			videoCutscene = null;
		}
		clearEventVideos();
		#end

		FlxG.stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyPress);
		FlxG.stage.removeEventListener(KeyboardEvent.KEY_UP, onKeyRelease);

		FlxG.camera.filters = [];

		#if FLX_PITCH FlxG.sound.music.pitch = 1; #end
		FlxG.animationTimeScale = 1;

		Note.globalRgbShaders = [];
		backend.NoteTypesConfig.clearNoteTypesData();

		NoteSplash.configs.clear();
		instance = null;
		super.destroy();
	}

	var lastStepHit:Int = -1;
	override function stepHit()
	{
		super.stepHit();

		if(curStep == lastStepHit) {
			return;
		}

		// ("Camera Bop" every some beats instead of on each section. On the steps, like V-Slice's `cameraZoomRate`: its songs bop every
		// half or quarter of a beat too, and a quarter of a beat late (they bopped once a beat, on it)
		if(camBopEvery > 0 && (curStep + camBopOffset * 4) % (camBopEvery * 4) == 0 && camZooming && canBopCamera())
			bopCamera();

		// (icons a script set to bop on other steps than every beat: V-Slice's `bopEvery`)
		for (icon in [iconP1, iconP2])
			if(icon != null && icon.bopEvery > 0 && icon.bopEvery != 4 && curStep % icon.bopEvery == 0)
			{
				icon.scale.set(1.2 * icon.targetScale, 1.2 * icon.targetScale);
				icon.updateHitbox();
			}

		// ===================================
		// ONLINE: THE HOST DECIDES THE HEALTH
		if (backend.NetworkManager.connected && backend.NetworkManager.isHost) {
			// the health is only sent when it changed (and now and then, to be sure)
			if (Math.abs(health - lastSentHealth) > 0.0005 || curStep - lastHealthStep >= 16) {
				backend.NetworkManager.send("SYNC_HEALTH|" + health);
				lastSentHealth = health;
				lastHealthStep = curStep;
			}
		}
		// ===================================

		lastStepHit = curStep;
		setOnScripts('curStep', curStep);
		callOnScripts('onStepHit');
	}

	var lastBeatHit:Int = -1;

	override function beatHit()
	{
		if(lastBeatHit >= curBeat) {
			//trace('BEAT HIT: ' + curBeat + ', LAST HIT: ' + lastBeatHit);
			return;
		}

		if (generatedMusic)
			notes.sort(FlxSort.byY, ClientPrefs.data.downScroll ? FlxSort.ASCENDING : FlxSort.DESCENDING);

		// "Random Scroll Invert": every 16 beats, half of the times, the receptors go to the other side
		if (scrollSwap && curBeat > 0 && curBeat % 16 == 0 && scrollSide == scrollTarget && FlxG.random.bool(50))
			scrollTarget = 1 - scrollTarget;

		// (on the beat, for the icons that bop every beat; others bop on their steps, see stepHit())
		if(iconP1.bopEvery == 4) iconP1.scale.set(1.2 * iconP1.targetScale, 1.2 * iconP1.targetScale);
		if(iconP2.bopEvery == 4) iconP2.scale.set(1.2 * iconP2.targetScale, 1.2 * iconP2.targetScale);


		// (not an icon whose script made it stop bopping: V-Slice leaves the size it has alone then)
		if(iconP1.bopEvery != 0) iconP1.updateHitbox();
		if(iconP2.bopEvery != 0) iconP2.updateHitbox();

		characterBopper(curBeat);
		vslicePropsBop(curBeat);

		super.beatHit();
		lastBeatHit = curBeat;

		setOnScripts('curBeat', curBeat);
		callOnScripts('onBeatHit');

		if (iconBop) 
        {
			var turnvalue:Float = (curBeat % 2 == 0) ? -20 : 20;

			iconP1.angle = turnvalue;
			iconP2.angle = -turnvalue;

			FlxTween.cancelTweensOf(iconP1, ['angle']);
			FlxTween.cancelTweensOf(iconP2, ['angle']);

			FlxTween.tween(iconP1, {angle: 0}, Conductor.crochet / 1000, {ease: FlxEase.circOut});
			FlxTween.tween(iconP2, {angle: 0}, Conductor.crochet / 1000, {ease: FlxEase.circOut});
		}

		if (susWiggle != null && curBeat % 2 == 0 && sustainWiggle) 
        {
            susWiggle.waveAmplitude = 0.035;
            susWiggle.waveFrequency = 10;
        }
	}

	public function characterBopper(beat:Int):Void
	{
		if (gf != null && beat % Math.round(gfSpeed * gf.danceEveryNumBeats) == 0 && gf.canDanceOnBeat() && !gf.stunned)
			gf.dance();
		if (boyfriend != null && beat % boyfriend.danceEveryNumBeats == 0 && boyfriend.canDanceOnBeat() && !boyfriend.stunned)
			boyfriend.dance();
		if (dad != null && beat % dad.danceEveryNumBeats == 0 && dad.canDanceOnBeat() && !dad.stunned)
			dad.dance();

		for (extra in extraCharacters)
		{
			var char:Character = extra.char;
			if(char == null || char.cantAnimate()) continue;
			var every:Int = (extra.side == 'gf') ? Math.round(gfSpeed * char.danceEveryNumBeats) : char.danceEveryNumBeats;
			if(every > 0 && beat % every == 0 && char.canDanceOnBeat() && !char.stunned)
				char.dance();
		}
	}

	// ------------------------------------------------------------------------------------------
	// Extra characters (Vortex Engine): see objects.ExtraCharacter
	// ------------------------------------------------------------------------------------------

	/**
	 * The song's extra characters, made from its chart. Scripts also get each one by its tag (`getProperty('pico2.x')`).
	 */
	public var extraCharacters:Array<ExtraCharacter> = [];
	var extraStage:StageFile;
	var hasExtraSections:Bool = false;

	function sectionExtra(section:SwagSection):ExtraCharacter
	{
		if(section == null || section.gfSection == true || SONG.vslice != null) return null;
		return getExtraCharacter(section.extraSection);
	}

	public function moveCameraToExtra(extra:ExtraCharacter):Void
	{
		var center = ExtraCharacter.cameraPoint(extra.char, extra.place);
		camFollow.setPosition(center.x, center.y);
		center.put();
	}

	function createExtraCharacters():Void
	{
		for (data in ExtraCharacter.listOf(SONG))
		{
			if(!Character.characterExists(data.character))
			{
				addTextToDebug('Extra character "${data.tag}": there is no character named "${data.character}"', FlxColor.RED);
				continue;
			}

			var extra:ExtraCharacter = new ExtraCharacter(data);
			extra.cpuStrum = extra.ownStrum && SONG.vortexControlAllStrums == false;
			extra.char = makeExtraCharacter(extra, data.character);
			extra.characters.set(data.character, extra.char);
			extraCharacters.push(extra);
			variables.set(extra.tag, extra.char);
		}
	}

	// The extra character with its own receptors that a note's singers send it to (as applySingerNames() does), null: its side's
	function ownStrumOf(singers:String):ExtraCharacter
	{
		if(singers == null) return null;
		for (extra in extraCharacters)
			if(extra.ownStrum && ExtraCharacter.hasSinger(singers, extra.tag)) return extra;
		return null;
	}

	// The strumline a note comes down: an extra character's own receptors, or null for its side's
	inline function strumlineOf(note:Note):ExtraCharacter
		return (note.strumOwner != null && note.strumOwner.strums != null) ? note.strumOwner : null;

	// A character for an extra one, on the spot of its side's main character (and what the chart moves it from there)
	function makeExtraCharacter(extra:ExtraCharacter, name:String):Character
	{
		var group:FlxSpriteGroup = switch(extra.side)
		{
			case 'player': boyfriendGroup;
			case 'gf': (gf != null) ? gfGroup : dadGroup;
			default: dadGroup;
		}

		var char:Character = new Character(0, 0, name, extra.side == 'player');
		startCharacterPos(char);
		extra.place = StageData.extraPosition(extraStage, extra.tag);
		// (only when it's made: a script can change it afterwards, before a "Change Character")
		if(extra.char == null && extra.place != null && extra.place.behind != null) extra.behind = (extra.place.behind == true);
		if(extra.place != null)
		{
			// FlxSpriteGroup adds its own position on insertion.
			if(extra.place.x != null && Math.isFinite(extra.place.x)) char.x += extra.place.x - group.x;
			if(extra.place.y != null && Math.isFinite(extra.place.y)) char.y += extra.place.y - group.y;
		}
		char.x += extra.offsetX;
		char.y += extra.offsetY;
		if(extra.behind) group.insert(0, char);
		else group.add(char);
		return char;
	}

	/** The zoom the HUD goes back to after its bops (1; "Set Camera Zoom" with ", hud" changes it). */
	public var defaultHUDZoom:Float = 1;

	var cameraMoveTween:FlxTween = null;

	// How the camera gets to camFollow ("Camera Target"'s value 2): blank, its usual easing; "snap", at once; seconds and an ease, a
	// tween of its own (the camera stops following meanwhile, and goes on from there)
	function moveCameraTo(parts:Array<String>):Void
	{
		if(cameraMoveTween != null)
		{
			cameraMoveTween.cancel();
			cameraMoveTween = null;
			freezeCamera = false;
		}
		var first:String = (parts.length > 0) ? parts[0].toLowerCase() : '';
		if(first == 'snap')
		{
			FlxG.camera.snapToTarget();
			return;
		}
		var seconds:Float = eventNumber(parts, 0, 0) / playbackRate;
		if(seconds <= 0) return;
		freezeCamera = true;
		var goalX:Float = camFollow.x + camFollow.width / 2 - FlxG.camera.width / 2;
		var goalY:Float = camFollow.y + camFollow.height / 2 - FlxG.camera.height / 2;
		cameraMoveTween = FlxTween.tween(FlxG.camera.scroll, {x: goalX, y: goalY}, seconds, {ease: eventEase(parts, 1), onComplete: function(_)
		{
			cameraMoveTween = null;
			freezeCamera = false;
		}});
	}

	// The receptors of the extra characters with their own ones that the player's keys press (a column of them)
	function playedExtraStrums(column:Int):Array<StrumNote>
	{
		var found:Array<StrumNote> = [];
		for (extra in extraCharacters)
		{
			if(extra.strums == null || column >= extra.strums.length) continue;
			var playerSide:Bool = (extra.side == 'player');
			if(playerSide != playAsOpponent && !extra.cpuStrum && extra.strums[column] != null) found.push(extra.strums[column]);
		}
		return found;
	}

	/**
	 * The receptors of the extra characters that have their own (`ownStrum`), like Codename Engine's other strumlines: at their
	 * "strumX" (the left of the first one; blank: the middle of the screen) and "strumY" (blank: the line of their side).
	 */
	function makeExtraStrums(hidden:Bool):Void
	{
		for (extra in extraCharacters)
		{
			if(!extra.ownStrum || extra.strums != null) continue;
			var player:Int = (extra.side == 'player') ? 1 : 0;
			var down:Bool = downScrollOf(player == 1);
			var width:Float = Note.swagWidth * totalColumns;
			var left:Float = (extra.strumX != null) ? extra.strumX : (FlxG.width - width) / 2;
			var top:Float = down ? (FlxG.height - 150) : 50;
			if(extra.strumY != null) top = down ? FlxG.height - 150 - (extra.strumY - 50) : extra.strumY;

			extra.strums = [];
			for (i in 0...totalColumns)
			{
				var strum:StrumNote = new StrumNote(left, top, i, player);
				strum.downScroll = down;
				strum.x = left + Note.swagWidth * i;
				var target:Float = extra.strumVisible ? strumAlphaFor(player, true) : 0;
				if(hidden) strum.alpha = 0;
				else if(!isStoryMode && !skipArrowStartTween)
				{
					strum.alpha = 0;
					FlxTween.tween(strum, {alpha: target}, 1, {ease: FlxEase.circOut, startDelay: 0.5 + (0.2 * i)});
				}
				else strum.alpha = target;
				strumLineNotes.add(strum);
				extra.strums.push(strum);
			}
		}
		fitStrumlines();
	}

	/**
	 * The extra characters whose receptors are placed by the song itself: their own, seen, with no "strumX" of the chart (or any, with
	 * Middlescroll: the player's option goes first, like with the main ones' places in the chart, see `layoutStrums()`). They go
	 * between the opponent's and the player's, all of them side by side (not with the phone's touch layout, which places the
	 * receptors its own way).
	 */
	function autoPlacedStrumlines():Array<ExtraCharacter>
	{
		if(backend.TouchControls.touchLayout()) return [];
		var opponents:Array<ExtraCharacter> = [], players:Array<ExtraCharacter> = [];
		for (extra in extraCharacters)
			if(extra.ownStrum && extra.strumVisible && (extra.strumX == null || ClientPrefs.data.middleScroll))
				(extra.side == 'player' ? players : opponents).push(extra);
		return opponents.concat(players);
	}

	static inline final STRUMLINE_GAP:Float = 24;

	/**
	 * Middlescroll with extra characters' receptors placed by the song: the receptors are laid out as if it were off, with the main
	 * ones of the side the computer plays hidden (their notes too) and the extra characters' in their place.
	 */
	var middleSpread:Bool = false;

	// How much smaller the arrows are for every strumline to fit on the screen, side by side: 1 (their size) with two of them
	function strumlinesFitScale():Float
	{
		var extras:Int = autoPlacedStrumlines().length;
		if(extras < 1) return 1;
		var lines:Int = (middleSpread ? 1 : 2) + extras;
		var usual:Float = 160 * 0.7 * backend.ExtraKeys.scale() / backend.ExtraKeys.fitScale; //(a column, at the usual size)
		return Math.min(1, (FlxG.width / lines - STRUMLINE_GAP) / (usual * totalColumns));
	}

	/**
	 * Puts the strumlines side by side, each in the middle of its part of the screen: the opponent's on the left, then the extra
	 * characters' of the opponent's side, then the player's side's ones, the player's on the right. With two that's where they
	 * always are, so only songs with extra characters' receptors are changed (see `strumlinesFitScale()`, their size).
	 */
	function fitStrumlines():Void
	{
		var extras:Array<ExtraCharacter> = autoPlacedStrumlines();
		if(extras.length < 1) return;
		var opponentLine:Array<StrumNote> = [for (strum in opponentStrums.members) strum];
		var playerLine:Array<StrumNote> = [for (strum in playerStrums.members) strum];
		var lines:Array<Array<StrumNote>> = [];
		if(!middleSpread || playAsOpponent) lines.push(opponentLine);
		for (extra in extras) if(extra.strums != null) lines.push(extra.strums);
		if(!middleSpread || !playAsOpponent) lines.push(playerLine);

		var part:Float = FlxG.width / lines.length;
		var width:Float = Note.swagWidth * totalColumns;
		for (num => line in lines)
		{
			// (a side the chart places itself stays there: see layoutStrums())
			var side:String = (line == opponentLine) ? 'opponent' : ((line == playerLine) ? 'player' : null);
			var placed:Dynamic = (side != null && SONG.vortexStrumlines != null && !ClientPrefs.data.middleScroll) ? Reflect.field(SONG.vortexStrumlines, side) : null;
			if(placed != null && placed.x != null && !Math.isNaN(placed.x)) continue;

			var left:Float = part * (num + 0.5) - width / 2;
			if(line == opponentLine) left -= wideHudShift; //(Widescreen: the opponent's go to the left edge, see fitWideHud())
			for (i => strum in line)
			{
				if(strum == null) continue;
				strum.x = left + Note.swagWidth * i;
				strum.setHome();
			}
		}
	}

	/**
	 * Where a side's receptors go, from the chart ("vortexStrumlines": {"player": {"x", "y", "visible"}, "opponent": ...}, as the
	 * strumlines of Codename Engine have them). Not with Middlescroll: the player's option goes first.
	 */
	function layoutStrums(player:Int):Void
	{
		if(SONG.vortexStrumlines == null || ClientPrefs.data.middleScroll) return;
		var layout:Dynamic = Reflect.field(SONG.vortexStrumlines, (player == 1) ? 'player' : 'opponent');
		if(layout == null) return;
		var group:FlxTypedGroup<StrumNote> = (player == 1) ? playerStrums : opponentStrums;
		var down:Bool = downScrollOf(player == 1);
		for (i => strum in group.members)
		{
			if(strum == null) continue;
			if(layout.x != null && !Math.isNaN(layout.x)) strum.x = layout.x + Note.swagWidth * i;
			if(layout.y != null && !Math.isNaN(layout.y)) strum.y = down ? FlxG.height - 150 - (layout.y - 50) : layout.y;
			if(layout.visible == false) strum.visible = false;
		}
	}

	// The singers' names that change the note itself: "gf" (the girlfriend sings it, the note keeps its own type) and "hidden"
	// (nobody sees it: a character singing in the background, Codename Engine's strumlines that aren't visible)
	function applySingerNames(note:Note):Void
	{
		if(note.singers == null) return;
		if(ExtraCharacter.hasSinger(note.singers, ExtraCharacter.GIRLFRIEND)) note.gfNote = true;
		for (extra in extraCharacters)
			if(extra.ownStrum && ExtraCharacter.hasSinger(note.singers, extra.tag))
			{
				note.strumOwner = extra;
				break;
			}
		if(ExtraCharacter.hasSinger(note.singers, ExtraCharacter.HIDDEN))
		{
			note.hiddenNote = true;
			note.noteSplashData.disabled = true;
		}
	}

	/**
	 * The extra character with that tag, null if there's none.
	 */
	public function getExtraCharacter(tag:String):ExtraCharacter
	{
		if(tag == null) return null;
		tag = tag.trim();
		for (extra in extraCharacters)
			if(extra.tag == tag) return extra;
		return null;
	}

	/**
	 * Adds an extra character during the song (Lua: addExtraCharacter), the same as one of the chart's: it dances, sings the notes
	 * of its side that are marked for it (or all of them with `singsAll`), and scripts get it by its tag. False if the tag is taken
	 * or the character doesn't exist.
	 */
	public function addExtraCharacter(tag:String, character:String, ?side:String = 'opponent', ?x:Float = 0, ?y:Float = 0, ?singsAll:Bool = false, ?behind:Bool = false):Bool
	{
		if(tag == null || character == null) return false;
		tag = tag.trim();
		if(!ExtraCharacter.validTag(tag) || getExtraCharacter(tag) != null || variables.exists(tag)) return false;
		if(!Character.characterExists(character)) return false;

		var extra:ExtraCharacter = new ExtraCharacter({tag: tag, character: character, side: side, x: x, y: y, singsAll: singsAll, behind: behind});
		extra.char = makeExtraCharacter(extra, character);
		extra.characters.set(character, extra.char);
		extraCharacters.push(extra);
		variables.set(extra.tag, extra.char);
		if(inst != null) loadVoiceOf(extra); //(before the song's tracks are loaded it's loaded with them)
		startCharacterScripts(character);
		extra.char.dance();
		return true;
	}

	/**
	 * Takes an extra character out of the song (Lua: removeExtraCharacter), every character it has been included. False if no
	 * extra character has that tag.
	 */
	public function removeExtraCharacter(tag:String):Bool
	{
		var extra:ExtraCharacter = getExtraCharacter(tag);
		if(extra == null) return false;

		extraCharacters.remove(extra);
		removeVoiceOf(extra.tag);
		if(extra.strums != null)
		{
			// Notes already in flight and their holds fall back to the side's receptors.
			for(list in [unspawnNotes, notes != null ? notes.members : null])
				if(list != null) for(note in list)
					if(note != null && note.strumOwner == extra) note.strumOwner = null;
			for(strum in extra.strums)
			{
				FlxTween.cancelTweensOf(strum);
				if(grpHoldCovers != null) grpHoldCovers.forget(strum);
				strumLineNotes.remove(strum, true);
				strum.destroy();
			}
			extra.strums = null;
		}
		if(variables.get(extra.tag) == extra.char) variables.remove(extra.tag);
		for (char in extra.characters)
		{
			if(char == null) continue;
			var trail:flixel.addons.effects.FlxTrail = characterTrails.get(char);
			if(trail != null)
			{
				remove(trail, true);
				trail.destroy();
				characterTrails.remove(char);
			}
			for (group in [boyfriendGroup, dadGroup, gfGroup])
				if(group != null && group.members.contains(char)) group.remove(char, true);
			char.destroy();
		}
		extra.characters.clear();
		extra.char = null;
		return true;
	}

	/**
	 * Adds a note to the song while it's being played (Lua: spawnNote), like one of the chart's, with its long note if it has a
	 * length. `column` goes from 0 to the number of arrows of a side minus 1; `mustPress` is the right side (the player's). Null if
	 * the column doesn't exist. A note added for a time that already went by is a miss.
	 */
	public function spawnNote(strumTime:Float, column:Int, mustPress:Bool, ?sustainLength:Float = 0, ?noteType:String = '', ?singers:String = null):Note
	{
		if(column < 0 || column >= totalColumns || Math.isNaN(strumTime)) return null;
		if(noteType == null) noteType = '';
		if(Math.isNaN(sustainLength) || sustainLength < 0) sustainLength = 0;

		if(hasExtraSections && (singers == null || singers.length == 0))
		{
			var bpm = SONG.bpm;
			var end:Float = 0;
			for(section in SONG.notes)
			{
				if(section.changeBPM && section.bpm != null && section.bpm > 0) bpm = section.bpm;
				end += Math.round((section.sectionBeats > 0 ? section.sectionBeats : 4) * 4) * 15000 / bpm;
				if(strumTime >= end) continue;
				if(sectionExtra(section) != null) singers = ExtraCharacter.sectionSinger(section, mustPress, noteType, singers);
				break;
			}
		}
		var made = buildNotePieces(strumTime, column, mustPress, sustainLength, noteType, singers);
		// (in time order with the ones still to come: they're taken from the front as the song gets to them)
		for (note in made)
		{
			var index:Int = 0;
			while(index < unspawnNotes.length && unspawnNotes[index].strumTime <= note.strumTime) index++;
			unspawnNotes.insert(index, note);
		}
		if(noteTypes != null && !noteTypes.contains(noteType)) noteTypes.push(noteType); //(the list is let go once the song is made)
		return made[0];
	}

	// Script-controlled strumlines use the same hold geometry without adding
	// their notes to the chart's input, scoring or opponent hit queues.
	@:allow(funkin.play.notes.ScriptStrumlineGroup)
	function buildNotePieces(strumTime:Float, column:Int, mustPress:Bool, sustainLength:Float, noteType:String, ?singers:String):Array<Note>
	{
		var made:Array<Note> = [];
		var swagNote:Note = new Note(strumTime, column, null);
		swagNote.mustPress = mustPress;
		swagNote.sustainLength = sustainLength;
		swagNote.noteType = noteType;
		if(singers != null && singers.length > 0) { swagNote.singers = singers; applySingerNames(swagNote); }
		swagNote.scrollFactor.set();
		made.push(swagNote);

		var stepCrochet:Float = Conductor.stepCrochet;
		var holdPieces:Int = Math.round(sustainLength / stepCrochet);
		var oldNote:Note = swagNote;
		for (piece in 0...holdPieces)
		{
			var sustainNote:Note = new Note(strumTime + stepCrochet * piece, column, oldNote, true);
			sustainNote.mustPress = mustPress;
			sustainNote.flipY = downScrollOf(mustPress);
			sustainNote.singers = swagNote.singers;
			applySingerNames(sustainNote);
			sustainNote.noteType = noteType;
			sustainNote.scrollFactor.set();
			sustainNote.parent = swagNote;
			swagNote.tail.push(sustainNote);
			sustainNote.correctionOffset = swagNote.height / 2;
			if(oldNote.isSustainNote)
			{
				if(!PlayState.isPixelStage) oldNote.scale.y *= Note.SUSTAIN_SIZE / oldNote.frameHeight;
				oldNote.scale.y /= playbackRate;
				oldNote.updateHitbox();
			}
			if(!PlayState.isPixelStage && downScrollOf(mustPress)) sustainNote.correctionOffset = 0;
			made.push(sustainNote);
			oldNote = sustainNote;
		}

		return made;
	}

	// "Change Character" with the tag of an extra character: that one changes. False if it's not one's tag
	function changeExtraCharacter(tag:String, name:String):Bool
	{
		var extra:ExtraCharacter = getExtraCharacter(tag);
		if(extra == null) return false;
		if(extra.char.curCharacter == name) return true;

		precacheExtraCharacter(tag, name);
		var next:Character = extra.characters.get(name);
		next.alpha = extra.char.alpha;
		extra.char.alpha = 0.00001;
		extra.lastHitTime = -9999;
		extra.char = next;
		variables.set(extra.tag, next);
		return true;
	}

	public function precacheExtraCharacter(tag:String, name:String):Bool
	{
		var extra:ExtraCharacter = getExtraCharacter(tag);
		if(extra == null) return false;
		if(!extra.characters.exists(name) && Character.characterExists(name))
		{
			var char:Character = makeExtraCharacter(extra, name);
			char.alpha = 0.00001;
			extra.characters.set(name, char);
			startCharacterScripts(name);
		}
		return true;
	}

	// Each piece of a long note makes the character sing it again on Psych's songs, like Psych 1.0.4 (mods count on it: a character
	// whose animation plays once is held on it by its long notes). On V-Slice's songs the character sings the note once and holds the
	// pose while it's held, like V-Slice's: its "-hold" animation comes on by itself when the first one is over
	inline function holdSingsAgain():Bool
		return SONG == null || SONG.vslice == null;

	// If a V-Slice character sang the note by itself, when its script was told about it
	inline function sungByScript(char:Character, note:Note, name:String):Bool
	{
		#if HSCRIPT_ALLOWED
		return backend.VSliceScripts.alreadySang(char, note, name);
		#else
		return false;
		#end
	}

	// The extra characters that sing a note sing it, the way the main ones do (long notes keep the pose going)
	function extraHey(extra:ExtraCharacter, duration:Float):Bool
	{
		var c = extra.char;
		var anim = extra.side == 'gf' && c.hasAnimation('cheer') ? 'cheer' : 'hey';
		if(!c.hasAnimation(anim)) anim = 'cheer';
		if(!c.hasAnimation(anim)) return false;
		c.playAnim(anim, true);
		c.specialAnim = true;
		c.heyTimer = duration;
		return true;
	}

	function singExtraCharacters(note:Note, anim:String):Void
	{
		for (extra in extraCharacters)
		{
			if(!extra.sings(note)) continue;
			if(ghostNotes && !note.isSustainNote && !note.hitCausesMiss)
			{
				if(Math.abs(note.strumTime - extra.lastHitTime) <= 35) spawnGhost(extra.char, extra.lastDirection);
				extra.lastHitTime = note.strumTime;
				extra.lastDirection = note.noteData;
			}
			if(note.noteType == 'Hey!' && !note.isSustainNote && extraHey(extra, 0.6)) continue;

			var char:Character = extra.char;
			var animToPlay:String = anim;
			var canPlay:Bool = true;
			if(note.isSustainNote)
			{
				var holdAnim:String = animToPlay + '-hold';
				if(char.animation.exists(holdAnim)) animToPlay = holdAnim;
				if(char.getAnimationName() == holdAnim || char.getAnimationName() == holdAnim + '-loop') canPlay = false;
				if(char.specialAnim || !holdSingsAgain()) canPlay = false;
			}

			if(canPlay && !char.singByScript(backend.ExtraKeys.animShape(note.noteData), false, note.animSuffix)) char.playAnim(animToPlay, true);
			char.holdTimer = 0;
		}
	}

	// The ones that would have sung a missed note miss it (a key pressed on nothing: the ones that sing all of that side)
	function missExtraCharacters(note:Note, direction:Int, side:String):Void
	{
		if(note != null && note.noMissAnimation) return;

		for (extra in extraCharacters)
		{
			var char:Character = extra.char;
			if(char == null || !char.hasMissAnimations) continue;
			if(note != null ? !extra.sings(note) : (extra.side != side || !extra.singsAll)) continue;

			var postfix:String = (note != null) ? note.animSuffix : '';
			var dir = Std.int(Math.abs(Math.min(singAnimations.length - 1, backend.ExtraKeys.animShape(direction))));
			if(!char.singByScript(dir, true, postfix)) char.playAnim(singAnimations[dir] + 'miss' + postfix, true);
		}
	}

	// The ones on the player's side don't go back to dancing by themselves after singing (like the player): done here
	function extrasBackToIdle():Void
	{
		for (extra in extraCharacters)
		{
			var char:Character = extra.char;
			if(char == null || !char.isPlayer) continue;

			var anim:String = char.getAnimationName();
			if(char.holdTimer > Conductor.stepCrochet * (0.0011 #if FLX_PITCH / FlxG.sound.music.pitch #end) * char.singDuration && char.isSinging() && !anim.endsWith('miss'))
				char.stopSinging();
		}
	}

	public function playerDance():Void
	{
		var anim:String = boyfriend.getAnimationName();
		if(boyfriend.holdTimer > Conductor.stepCrochet * (0.0011 #if FLX_PITCH / FlxG.sound.music.pitch #end) * boyfriend.singDuration && boyfriend.isSinging() && !anim.endsWith('miss'))
			boyfriend.stopSinging();
	}

	override function sectionHit()
	{
		if (SONG.notes[curSection] != null)
		{
			if (generatedMusic && !endingSong && !isCameraOnForcedPos && sectionMovesCamera(curSection))
				moveCameraSection();

			// (not on a section that's the rest of the last one, cut where a V-Slice song changes its BPM, see `VSliceConvert.convertChart()`)
			if (camZooming && canBopCamera() && camBopEvery < 0 && SONG.notes[curSection].continuesSection != true)
				bopCamera();

			if (SONG.notes[curSection].changeBPM)
			{
				Conductor.bpm = SONG.notes[curSection].bpm;
				setOnScripts('curBpm', Conductor.bpm);
				setOnScripts('crochet', Conductor.crochet);
				setOnScripts('stepCrochet', Conductor.stepCrochet);
			}
			setOnScripts('mustHitSection', SONG.notes[curSection].mustHitSection);
			setOnScripts('altAnim', SONG.notes[curSection].altAnim);
			setOnScripts('gfSection', SONG.notes[curSection].gfSection);
			setOnScripts('extraSection', SONG.notes[curSection].extraSection);
		}
		super.sectionHit();

		setOnScripts('curSection', curSection);
		callOnScripts('onSectionHit');
	}

	#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
	function songScriptFolders(relative:String):Array<String>
	{
		var folders = Mods.directoriesWithFile(Paths.getSharedPath(), relative, !restrictPsychScripts);
		#if MODS_ALLOWED
		if(restrictPsychScripts)
		{
			var own = Paths.mods(_lastLoadedModDirectory + '/' + relative);
			if(FileSystem.exists(own) && !folders.contains(own)) folders.push(own);
		}
		#end
		return folders;
	}
	#end

	#if MODS_ALLOWED
	function songScriptPath(relative:String):String
	{
		if(!restrictPsychScripts) return Paths.modFolders(relative);
		var own = backend.PolymodCompat.findFile(_lastLoadedModDirectory, relative);
		return own != null ? own : Paths.getSharedPath(relative);
	}
	#end

	#if LUA_ALLOWED
	public function startLuasNamed(luaFile:String)
	{
		#if MODS_ALLOWED
		var luaToLoad:String = songScriptPath(luaFile);
		if(!FileSystem.exists(luaToLoad))
			luaToLoad = Paths.getSharedPath(luaFile);

		if(FileSystem.exists(luaToLoad))
		#elseif sys
		var luaToLoad:String = Paths.getSharedPath(luaFile);
		if(OpenFlAssets.exists(luaToLoad))
		#end
		{
			for (script in luaArray)
				if(script.scriptName == luaToLoad) return false;

			new FunkinLua(luaToLoad);
			return true;
		}
		return false;
	}
	#end

	#if HSCRIPT_ALLOWED
	public function startHScriptsNamed(scriptFile:String)
	{
		#if MODS_ALLOWED
		var scriptToLoad:String = songScriptPath(scriptFile);
		if(!FileSystem.exists(scriptToLoad))
			scriptToLoad = Paths.getSharedPath(scriptFile);
		#else
		var scriptToLoad:String = Paths.getSharedPath(scriptFile);
		#end

		if(FileSystem.exists(scriptToLoad))
		{
			if (Iris.instances.exists(scriptToLoad)) return false;

			initHScript(scriptToLoad);
			return true;
		}
		return false;
	}

	// A .hx file of a V-Slice mod with a class in it is one of that mod's scripts, which VSliceScripts runs (V-Slice reads .hx files as
	// scripts since 0.8.4, YOURSELF's are all .hx): not one of Psych's
	static function isVSliceClassScript(path:String):Bool
	{
		#if MODS_ALLOWED
		if(!hxc.HxcRuntime.isClassScript(path)) return false;
		var folder:String = haxe.io.Path.directory(path);
		for (i in 0...4)
		{
			if(folder == null || folder.length < 1) break;
			if(FileSystem.exists(haxe.io.Path.addTrailingSlash(folder) + backend.PolymodCompat.META_FILE)) return true;
			folder = haxe.io.Path.directory(folder);
		}
		#end
		return false;
	}

	public function initHScript(file:String)
	{
		var newScript:HScript = null;
		try
		{
			newScript = new HScript(null, file);
			if (newScript.exists('onCreate')) newScript.call('onCreate');
			trace('initialized hscript interp successfully: $file');
			hscriptArray.push(newScript);
		}
		catch(e:Dynamic)
		{
			// (one that failed on the way is gone already. Another that's running from the same file was closed in its place)
			HScript.tellBrokenFile(file, e);
			if(newScript != null) newScript.destroy();
		}
	}
	#end

	// An explicit list replaces Lua's default, even when it is empty.
	static inline function excludedLuaValue(value:Dynamic, excluded:Array<Dynamic>):Bool
		return excluded == null ? value == LuaUtils.Function_Continue : excluded.contains(value);

	public function callOnScripts(funcToCall:String, args:Array<Dynamic> = null, ignoreStops = false, exclusions:Array<String> = null, excludeValues:Array<Dynamic> = null):Dynamic {
		var result:Dynamic = LuaUtils.Function_Continue;
		#if LUA_ALLOWED
		if(luaArray.length > 0) result = callOnLuas(funcToCall, args, ignoreStops, exclusions, excludeValues);
		#end
		#if HSCRIPT_ALLOWED
		// A V-Slice module can receive the event even when both Psych lists are empty.
		if((hscriptArray.length > 0 || backend.VSliceScripts.active) && (result == null || excludedLuaValue(result, excludeValues)))
			return callOnHScript(funcToCall, args, ignoreStops, exclusions, excludeValues);
		#end
		return result;
	}

	public function callOnLuas(funcToCall:String, args:Array<Dynamic> = null, ignoreStops = false, exclusions:Array<String> = null, excludeValues:Array<Dynamic> = null):Dynamic {
		var returnVal:Dynamic = LuaUtils.Function_Continue;

		#if LUA_ALLOWED
		if(luaArray.length == 0)
			return returnVal;

		var arr:Array<FunkinLua> = null;

		for(script in luaArray)
		{
			if(script.closed)
			{
				if(arr == null) arr = [];
				arr.push(script);
				continue;
			}

			if(exclusions != null && exclusions.contains(script.scriptName))
				continue;

			if(args == null) args = [];
			var myValue:Dynamic = script.call(funcToCall, args);
			if(myValue != null && !excludedLuaValue(myValue, excludeValues))
			{
				returnVal = myValue;
				if(!ignoreStops && (myValue == LuaUtils.Function_StopLua || myValue == LuaUtils.Function_StopAll))
					break;
			}

			if(script.closed)
			{
				if(arr == null) arr = [];
				arr.push(script);
			}
		}

		if(arr != null)
			for(script in arr)
				luaArray.remove(script);
		#end

		return returnVal;
	}

	public function callOnHScript(funcToCall:String, args:Array<Dynamic> = null, ?ignoreStops:Bool = false, exclusions:Array<String> = null, excludeValues:Array<Dynamic> = null):Dynamic {
		var returnVal:Dynamic = LuaUtils.Function_Continue;

		#if HSCRIPT_ALLOWED
		// Scripts of V-Slice mods (.hxc) hear about everything through here too, and can stop the same things
		if(backend.VSliceScripts.onCallback(funcToCall, args))
		{
			returnVal = LuaUtils.Function_Stop;
			vsliceStopped = true;
		}

		for(script in hscriptArray)
		{
			@:privateAccess
			if(script == null || !script.exists(funcToCall) || (exclusions != null && exclusions.contains(script.origin)))
				continue;

			if(args == null) args = [];
			var callValue = script.call(funcToCall, args);
			if(callValue != null)
			{
				var myValue:Dynamic = callValue.returnValue;

				// HScript always ignores Continue. Never append to the caller's array.
				if(myValue == null || myValue == LuaUtils.Function_Continue || (excludeValues != null && excludeValues.contains(myValue)))
					continue;
				returnVal = myValue;
				if(!ignoreStops && (myValue == LuaUtils.Function_StopHScript || myValue == LuaUtils.Function_StopAll))
					break;
			}
		}
		#end

		return returnVal;
	}

	public function setOnScripts(variable:String, arg:Dynamic, exclusions:Array<String> = null) {
		setOnLuas(variable, arg, exclusions);
		setOnHScript(variable, arg, exclusions);
	}

	public function setOnLuas(variable:String, arg:Dynamic, exclusions:Array<String> = null) {
		#if LUA_ALLOWED
		for (script in luaArray) {
			if(exclusions != null && exclusions.contains(script.scriptName))
				continue;

			script.set(variable, arg);
		}
		#end
	}

	public function setOnHScript(variable:String, arg:Dynamic, exclusions:Array<String> = null) {
		#if HSCRIPT_ALLOWED
		for (script in hscriptArray) {
			if(exclusions != null && exclusions.contains(script.origin))
				continue;

			script.set(variable, arg);
		}
		#end
	}

	// ------------------------------------------------------------------------------------------
	// Play as Opponent: keeping what has to be hit where it can be seen
	// ------------------------------------------------------------------------------------------

	// Songs are made with the opponent's notes as something to look at, not to play: mods hide them, shrink them, send them off the
	// screen or put the player's on top of them, and none of that was meant for someone who has to hit those notes. Mods are left to
	// do what they want with them (their modcharts play like they would on the player's side) up to the point where the notes
	// can't be played anymore: that's what this is for, and only while there are notes coming.

	static inline final GUARD_MARGIN:Float = 30; //how close to the edges of the screen the middle of a receptor can get
	static inline final GUARD_ALPHA:Float = 0.8; //the least a receptor can be seen
	static inline final GUARD_NOTE_ALPHA:Float = 0.3;

	// Where the receptors being played were put when the song started, and how big they were
	var guardHome:Array<GuardHome> = [];

	function rememberPlayableStrums():Void
	{
		guardHome = [];
		if(!playAsOpponent) return;

		for (strum in playableStrums.members)
			if(strum != null)
				guardHome.push({x: strum.x, y: strum.y, scaleX: strum.scale.x, scaleY: strum.scale.y, width: strum.frameWidth * Math.abs(strum.scale.x),
					graphic: strum.graphic});
	}

	// A song can change the picture of the receptors halfway (a pixel part), and the scale it started with is of the other one's size:
	// they went back to their place too small to be seen, or many times too big
	function playableHome(index:Int, strum:StrumNote):GuardHome
	{
		var home:GuardHome = guardHome[index];
		if(home.graphic != strum.graphic && strum.graphic != null && strum.frameWidth > 0)
		{
			home.graphic = strum.graphic;
			var width:Float = strum.frameWidth * Math.abs(strum.scale.x);
			if(width > home.width * 0.5 && width < home.width * 1.7)
			{
				home.scaleX = strum.scale.x;
				home.scaleY = strum.scale.y;
			}
			else home.scaleX = home.scaleY = home.width / strum.frameWidth;
		}
		return home;
	}

	// If the one playing has something to hit soon: a note that's already on its way, or one about to show up
	function playableNotesAhead():Bool
	{
		for (note in notes.members)
			if(note != null && note.alive && note.playable && !note.wasGoodHit)
				return true;

		var limit:Float = Conductor.songPosition + 1500 * playbackRate;
		for (note in unspawnNotes)
		{
			if(note == null) continue;
			if(note.strumTime > limit) break;
			if(note.playable) return true;
		}
		return false;
	}

	function guardPlayableStrums():Void
	{
		if(!playAsOpponent || !generatedMusic || endingSong || guardHome.length < 1) return;
		if(startingSong && Conductor.songPosition < -Conductor.crochet) return; //(they're still showing up)
		if(!playableNotesAhead()) return;

		var strums:Array<StrumNote> = playableStrums.members;
		var reach:Float = Note.swagWidth * 0.35;

		// One of them gone (off the screen, shrunk to nothing, or on top of another one) and the whole line goes back to where
		// it started: four receptors in a row are easier to play than three where the song left them and one somewhere else
		var lost:Bool = false;
		for (i => strum in strums)
		{
			if(strum == null || i >= guardHome.length) continue;

			var home = playableHome(i, strum);
			var middleX:Float = strum.x + strum.width / 2;
			var middleY:Float = strum.y + strum.height / 2;
			if(middleX < GUARD_MARGIN || middleX > FlxG.width - GUARD_MARGIN || middleY < GUARD_MARGIN || middleY > FlxG.height - GUARD_MARGIN) lost = true;
			else if(Math.abs(strum.scale.x) < Math.abs(home.scaleX) * 0.4 || Math.abs(strum.scale.y) < Math.abs(home.scaleY) * 0.4) lost = true;
			else
			{
				for (j in 0...i)
				{
					var other:StrumNote = strums[j];
					if(other != null && Math.abs(other.x - strum.x) < reach && Math.abs(other.y - strum.y) < reach) lost = true;
				}
			}
			if(lost) break;
		}

		for (i => strum in strums)
		{
			if(strum == null || i >= guardHome.length) continue;

			if(lost)
			{
				var home = playableHome(i, strum);
				strum.x = home.x;
				strum.y = home.y;
				strum.scale.set(home.scaleX, home.scaleY);
				strum.angle = 0;
				strum.direction = 90;
			}

			if(!strum.visible) strum.visible = true;
			if(strum.alpha < GUARD_ALPHA) strum.alpha = GUARD_ALPHA;

			// (moved to a camera that isn't being shown, or one where it can't be played: see badPlayableCamera())
			@:privateAccess
			var own:Array<FlxCamera> = strum._cameras;
			if(own != null && own.length > 0 && badPlayableCamera(own[0]))
			{
				strum.cameras = [camHUD];
				guardRescuedUntil = Conductor.songPosition + 500;
			}

			// (and back where it was made, for a moment: the song placed it for that camera - on the HUD it'd be somewhere else -
			// and does it with tweens that end right after)
			if(Conductor.songPosition < guardRescuedUntil)
			{
				var home = playableHome(i, strum);
				strum.x = home.x;
				strum.y = home.y;
				strum.scale.set(home.scaleX, home.scaleY);
				strum.angle = 0;
				strum.direction = 90;
			}
		}

		// The other side's receptors on top of these (songs that put the player's in the middle of the screen do it): they're not
		// shown while they are, and neither are their notes (even see-through they got in the way). Only on the screen: they're
		// shown again when the next frame starts, so they come back by themselves when they move away (see restoreGuardedHud())
		for (lane => other in otherStrums.members)
		{
			if(other == null || !other.visible || other.alpha <= 0) continue;

			for (strum in strums)
			{
				if(strum != null && Math.abs(other.x - strum.x) < Note.swagWidth * 0.9 && Math.abs(other.y - strum.y) < Note.swagWidth * 0.9)
				{
					other.visible = false;
					guardHiddenStrums.push(other);
					if(!guardHiddenLanes.contains(lane)) guardHiddenLanes.push(lane);
					break;
				}
			}
		}
	}

	var guardRescuedUntil:Float = -99999;
	var guardHiddenStrums:Array<StrumNote> = [];
	var guardHiddenLanes:Array<Int> = [];
	var guardHiddenNotes:Array<Note> = [];

	// After the scripts' "onUpdatePost": a song that hides the opponent's notes every frame hides the ones being played with
	// Play as Opponent (Gorefield's Mondaylovania). They're shown again, and the other side's notes under them are hidden
	function guardPlayableNotesLate():Void
	{
		if(!playAsOpponent || !generatedMusic || endingSong) return;

		for (note in notes.members)
		{
			if(note == null || !note.alive) continue;

			if(note.playable)
			{
				if(note.wasGoodHit || note.tooLate || note.missed) continue;
				fixPlayableNoteCamera(note);
				if(!note.visible && !hiddennotes) note.visible = true;
				if(note.alpha < GUARD_NOTE_ALPHA)
				{
					var strum:StrumNote = playableStrums.members[note.noteData];
					note.alpha = Math.max(GUARD_ALPHA, (strum != null) ? strum.alpha : 1) * (note.isSustainNote ? 0.6 : 1);
				}
			}
			else if(note.visible && guardHiddenLanes.contains(note.noteData))
			{
				note.visible = false;
				guardHiddenNotes.push(note);
			}
		}
	}

	// The whole HUD faded out or hidden by the song (an intro where only the opponent sings, a cutscene) while there's something to
	// hit: it shows up while there is, coming in and going away smoothly. Only on the screen: it's put back as the song left it when
	// the next frame starts (a camera's alpha is the one of its sprite on the window, which is drawn after the game's frame), so scripts
	// and tweens keep reading and changing their own values (see restoreGuardedHud())
	var hudGuard:Float = 0;
	var hudGuardAlpha:Null<Float> = null;
	var hudGuardVisible:Bool = true;

	function guardPlayableHud(elapsed:Float):Void
	{
		if(camHUD == null) return;

		var shown:Float = camHUD.visible ? camHUD.alpha : 0;
		var needed:Bool = playAsOpponent && generatedMusic && !endingSong && shown < GUARD_ALPHA && playableNotesAhead();
		hudGuard = needed ? Math.min(1, hudGuard + elapsed * 3) : Math.max(0, hudGuard - elapsed * 3);
		if(hudGuard <= 0 || hudGuard <= shown) return;

		hudGuardAlpha = camHUD.alpha;
		hudGuardVisible = camHUD.visible;
		camHUD.visible = true;
		camHUD.alpha = hudGuard;
	}

	function restoreGuardedHud():Void
	{
		for (strum in guardHiddenStrums) if(strum != null && strum.exists) strum.visible = true;
		for (note in guardHiddenNotes) if(note != null && note.exists) note.visible = true;
		guardHiddenStrums.resize(0);
		guardHiddenLanes.resize(0);
		guardHiddenNotes.resize(0);

		if(hudGuardAlpha == null) return;

		if(camHUD != null)
		{
			camHUD.alpha = hudGuardAlpha;
			camHUD.visible = hudGuardVisible;
		}
		hudGuardAlpha = null;
	}

	// A note the one playing has to hit, before it's put on its place for this frame
	function guardPlayableNote(note:Note, strum:StrumNote):Void
	{
		if(note.wasGoodHit || note.tooLate || note.missed) return;

		if(!note.visible && !hiddennotes) note.visible = true;
		if(note.multAlpha < GUARD_NOTE_ALPHA) note.multAlpha = note.isSustainNote ? 0.6 : 1;
		if(!note.copyAlpha && note.alpha < GUARD_NOTE_ALPHA) note.copyAlpha = true;

		// (somewhere else than over its receptor, or not coming at all)
		if(Math.abs(note.offsetX) > Note.swagWidth * 1.5) note.offsetX = (note.isSustainNote && note.styleCenter == null) ? (strum.width - strum.hitboxShift.x * 2 - note.width) / 2 : 0;
		if(!note.copyX && Math.abs(note.x - (strum.psychX + note.offsetX)) > Note.swagWidth) note.copyX = true;
		if(!note.copyY) note.copyY = true;

		fixPlayableNoteCamera(note);
	}

	function fixPlayableNoteCamera(note:Note):Void
	{
		@:privateAccess
		var own:Array<FlxCamera> = note._cameras;
		if(own != null && own.length > 0 && badPlayableCamera(own[0]))
			note.cameras = [note.isSustainNote ? sustainCamera() : camHUD];
	}

	/**
	 * If what the one playing has to hit can't be played on that camera, with Play as Opponent: not shown, turned on its side
	 * (Gorefield's Ultra Field turns the opponent's notes 90 degrees on a camera of its own), or drawn under the characters (the
	 * same song puts the characters on a camera above the notes'). Those effects stay for the side the computer plays.
	 */
	function badPlayableCamera(cam:FlxCamera):Bool
	{
		if(cam == null || !cam.visible || cam.alpha <= 0 || !FlxG.cameras.list.contains(cam)) return true;
		if(cam == camHUD || cam == camSus || cam == camOther || (camLanes != null && cam == camLanes)) return false;

		var angle:Float = ((cam.angle % 360) + 360) % 360;
		if(angle > 35 && angle < 325) return true; //(a tilt some songs give their cameras is fine)

		var index:Int = FlxG.cameras.list.indexOf(cam);
		for (char in [boyfriend, dad])
		{
			if(char == null || !char.visible || char.alpha <= 0) continue;
			var charCam:FlxCamera = char.camera;
			if(charCam != null && charCam != cam && FlxG.cameras.list.indexOf(charCam) > index) return true;
		}
		return false;
	}

	// The receptor a note was sung on lights up (its extra character's own one, or its side's)
	// The receptor of a note that was hit lights up: until the key is let go (`held`), or for a moment.
	// (these two are where a V-Slice script can have something run around them, see `VSliceScripts.patchedHit()`)
	function lightReceptor(note:Note, held:Bool):Void
	{
		#if HSCRIPT_ALLOWED
		if(hxc.HxcPatches.any)
		{
			backend.VSliceScripts.patchedHit(note, () -> lightReceptorNow(note, held));
			return;
		}
		#end
		lightReceptorNow(note, held);
	}

	function lightReceptorNow(note:Note, held:Bool):Void
	{
		if(held)
		{
			var spr = strumOf(note);
			if(spr != null) spr.playAnim('confirm', true);
		}
		else if(!note.hiddenNote) confirmStrumOf(note, Conductor.stepCrochet * 1.25 / 1000 / playbackRate);
	}

	function showHoldCover(note:Note, burst:Bool):Void
	{
		if(grpHoldCovers == null) return;
		#if HSCRIPT_ALLOWED
		if(hxc.HxcPatches.any)
		{
			backend.VSliceScripts.patchedCover(note, () -> grpHoldCovers.noteHit(note, strumOf(note), burst));
			return;
		}
		#end
		grpHoldCovers.noteHit(note, strumOf(note), burst);
	}

	function confirmStrumOf(note:Note, time:Float):Void
	{
		var spr:StrumNote = strumOf(note);
		if(spr == null) return;
		spr.playAnim('confirm', true);
		spr.resetAnim = time;
	}

	function strumPlayAnim(isDad:Bool, id:Int, time:Float) {
		var spr:StrumNote = null;
		if(isDad) {
			spr = opponentStrums.members[id];
		} else {
			spr = playerStrums.members[id];
		}

		if(spr != null) {
			spr.playAnim('confirm', true);
			spr.resetAnim = time;
		}
	}

	public var ratingName:String = '?';
	public var ratingPercent:Float;
	public var ratingFC:String;
	public function RecalculateRating(badHit:Bool = false, scoreBop:Bool = true) {
		setOnScripts('score', songScore);
		setOnScripts('misses', songMisses);
		setOnScripts('hits', songHits);
		setOnScripts('combo', combo);

		var ret:Dynamic = callOnScripts('onRecalculateRating', null, true);
		if(ret != LuaUtils.Function_Stop)
		{
			ratingName = '?';
			if(totalPlayed != 0) //Prevent divide by 0
			{
				// Rating Percent
				ratingPercent = Math.min(1, Math.max(0, totalNotesHit / totalPlayed));
				//trace((totalNotesHit / totalPlayed) + ', Total: ' + totalPlayed + ', notes hit: ' + totalNotesHit);

				// Rating Name
				ratingName = ratingStuff[ratingStuff.length-1][0]; //Uses last string
				if(ratingPercent < 1)
					for (i in 0...ratingStuff.length-1)
						if(ratingPercent < ratingStuff[i][1])
						{
							ratingName = ratingStuff[i][0];
							break;
						}
			}
			fullComboFunction();
		}
		setOnScripts('rating', ratingPercent);
		setOnScripts('ratingName', ratingName);
		setOnScripts('ratingFC', ratingFC);
		setOnScripts('totalPlayed', totalPlayed);
		setOnScripts('totalNotesHit', totalNotesHit);
		updateScore(badHit, scoreBop); // score will only update after rating is calculated, if it's a badHit, it shouldn't bounce
	}

	#if ACHIEVEMENTS_ALLOWED
	// The notes hit on this song go to "Ten Thousand Taps", once: at its end, or when the player dies on it
	var hitNotesCounted:Bool = false;
	function countHitNotes():Void
	{
		if(hitNotesCounted || chartingMode || cpuControlled || songHits < 1 || !Achievements.exists('notes_10k')) return;
		hitNotesCounted = true;
		Achievements.addScore('notes_10k', songHits);
	}

	private function checkForAchievement(achievesToCheck:Array<String> = null)
	{
		if(chartingMode) return;

		var usedPractice:Bool = (ClientPrefs.getGameplaySetting('practice') || ClientPrefs.getGameplaySetting('botplay'));
		if(cpuControlled) return;

		for (name in achievesToCheck) {
			if(!Achievements.exists(name)) continue;

			var unlock:Bool = false;
			if (name != WeekData.getWeekFileName() + '_nomiss') // common achievements
			{
				switch(name)
				{
					case 'ur_bad':
						unlock = (ratingPercent < 0.2 && !practiceMode);

					case 'ur_good':
						unlock = (ratingPercent >= 1 && !usedPractice);

					case 'oversinging':
						unlock = (boyfriend.holdTimer >= 10 && !usedPractice);

					case 'hype':
						unlock = (!boyfriendIdled && !usedPractice);

					case 'two_keys':
						unlock = (!usedPractice && keysPressed.length <= 2);

					case 'toastie':
						unlock = (!ClientPrefs.data.cacheOnGPU && !ClientPrefs.data.shaders && ClientPrefs.data.lowQuality && !ClientPrefs.data.antialiasing);

					#if BASE_GAME_FILES
					case 'debugger':
						unlock = (songName == 'test' && !usedPractice);
					#end

					case 'sick_only':
						unlock = (!usedPractice && songMisses < 1 && sicks > 0 && goods < 1 && bads < 1 && shits < 1);

					case 'combo_500':
						unlock = (!usedPractice && maxCombo >= 500);

					case 'close_call': //(5% of the bar or less)
						unlock = (!usedPractice && health > 0 && health <= 0.1);

					case 'opponent_side':
						unlock = (!usedPractice && playAsOpponent);

					case 'extra_keys':
						unlock = (!usedPractice && backend.ExtraKeys.keyCount >= 7);

					case 'vslice_song': //(the V-Slice songs that come with the engine count, the Erect remixes)
						unlock = (!usedPractice && backend.PolymodCompat.isPolymod(_lastLoadedModDirectory));

					case 'mod_song':
						unlock = (!usedPractice && _lastLoadedModDirectory != null && _lastLoadedModDirectory.length > 0
							&& _lastLoadedModDirectory != backend.PolymodCompat.BASE_MOD);

					case 'night_owl': //(from 2:00 to 4:59)
						var hour:Int = Date.now().getHours();
						unlock = (!usedPractice && hour >= 2 && hour < 5);
				}
			}
			else // any FC achievements, name should be "weekFileName_nomiss", e.g: "week3_nomiss";
			{
				if(isStoryMode && campaignMisses + songMisses < 1 && Difficulty.getString().toUpperCase() == 'HARD'
					&& storyPlaylist.length <= 1 && !changedDifficulty && !usedPractice)
					unlock = true;
			}

			if(unlock) Achievements.unlock(name);
		}
	}
	#end

	#if (!flash && sys)
	public var runtimeShaders:Map<String, Array<String>> = new Map<String, Array<String>>();
	#end
	public function createRuntimeShader(shaderName:String):ErrorHandledRuntimeShader
	{
		#if (!flash && sys)
		if(!ClientPrefs.data.shaders) return new ErrorHandledRuntimeShader(shaderName);

		if(!runtimeShaders.exists(shaderName) && !initLuaShader(shaderName))
		{
			FlxG.log.warn('Shader $shaderName is missing!');
			return new ErrorHandledRuntimeShader(shaderName);
		}

		var arr:Array<String> = runtimeShaders.get(shaderName);
		return new ErrorHandledRuntimeShader(shaderName, arr[0], arr[1]);
		#else
		FlxG.log.warn("Platform unsupported for Runtime Shaders!");
		return null;
		#end
	}

	public function initLuaShader(name:String, ?glslVersion:Int = 120)
	{
		if(!ClientPrefs.data.shaders) return false;

		#if (!flash && sys)
		if(runtimeShaders.exists(name))
		{
			FlxG.log.warn('Shader $name was already initialized!');
			return true;
		}

		for (folder in Mods.directoriesWithFile(Paths.getSharedPath(), 'shaders/'))
		{
			var frag:String = folder + name + '.frag';
			var vert:String = folder + name + '.vert';
			var found:Bool = false;
			if(FileSystem.exists(frag))
			{
				frag = File.getContent(frag);
				found = true;
			}
			else frag = null;

			if(FileSystem.exists(vert))
			{
				vert = File.getContent(vert);
				found = true;
			}
			else vert = null;

			if(found)
			{
				runtimeShaders.set(name, [frag, vert]);
				shaders.ShaderCompile.code(frag, vert); //(compiled now, not when something shows it in the middle of the song)
				//trace('Found shader $name!');
				return true;
			}
		}
			#if (LUA_ALLOWED || HSCRIPT_ALLOWED)
			addTextToDebug('Missing shader $name .frag AND .vert files!', FlxColor.RED);
			#else
			FlxG.log.warn('Missing shader $name .frag AND .vert files!');
			#end
		#else
		FlxG.log.warn('This platform doesn\'t support Runtime Shaders!');
		#end
		return false;
	}

	// (a song's data says "Unknown" when it doesn't know who made something: that's no one to credit)
	static function creditKnown(name:String):Bool
	{
		if(name == null) return false;
		name = name.trim();
		return name.length > 0 && name.toLowerCase() != 'unknown';
	}

	function startSongCredits()
	{
		if(!ClientPrefs.data.songCredits || ClientPrefs.data.hideHud) return;

		var songName:String = PlayState.SONG.song;
		var composer:String = "Unknown";
		var charter:String = "Unknown";
		
		var parsedPath = Paths.formatToSongPath(songName);
		var txtData = Paths.getTextFromFile('data/' + parsedPath + '/credits.txt');
		
		if (txtData != null && txtData.length > 0) {
			var lines = txtData.split('\n');
			if (lines.length > 0) composer = lines[0].trim();
			if (lines.length > 1) charter = lines[1].trim();
		}
		else
		{
			// V-Slice songs have all of it on their own data
			var known:Array<Dynamic> = [for (field in ['displayName', 'artist', 'charter']) Reflect.field(PlayState.SONG, field)];
			if(known[0] != null && Std.string(known[0]).trim().length > 0) songName = Std.string(known[0]).trim();
			if(known[1] != null && Std.string(known[1]).trim().length > 0) composer = Std.string(known[1]).trim();
			if(known[2] != null && Std.string(known[2]).trim().length > 0) charter = Std.string(known[2]).trim();
		}

		// A card for each one that's known: the song's name always, who composed and who charted it only when the song says ("Unknown"
		// or nothing leaves its card out, the ones after it go up in its place)
		var cards:Array<{text:String, size:Int}> = [{text: songName, size: 32}];
		if(creditKnown(composer)) cards.push({text: Language.getPhrase('credits_composed_by', "COMPOSED BY: {1}", [composer]), size: 24});
		if(creditKnown(charter)) cards.push({text: Language.getPhrase('credits_charted_by', "CHARTED BY: {1}", [charter]), size: 24});

		var animTime:Float = 0.5;
		var targetX:Float = -10;
		var shown:Array<objects.SongCreditCard> = [];
		var nextY:Float = 200;
		for (i in 0...cards.length)
		{
			var first:Bool = (i == 0);
			var card = new objects.SongCreditCard(nextY, 'credit_bg' + (i + 1), first ? 0.5 : 0.65, cards[i].text, cards[i].size, first ? 60 : 25);
			card.cameras = [camOther];
			add(card);
			nextY = card.y + card.members[0].height + 10;

			FlxTween.tween(card, {x: first ? targetX - 25 : targetX}, animTime, {ease: FlxEase.circOut, startDelay: 0.15 * i});
			shown.push(card);
		}

		new FlxTimer().start(5, function(tmr:FlxTimer) {
			for (i => card in shown)
				FlxTween.tween(card, {x: -600}, animTime, {ease: FlxEase.circIn, startDelay: 0.15 * i, onComplete: function(twn:FlxTween) {
					remove(card, true);
					card.destroy();
				}});
		});
	}

    // The character that's showing for one that sings: itself, or when a script hid it and shows another one in its place, doing
    // the same animations (Whitty's Julian going orange: the other character is made and shown by the mod), that one. Null if it's
    // hidden and nothing stands in for it
    function shownFor(char:Character):Character
    {
        if (char == null) return null;
        if (char.visible && char.alpha > 0) return char;

        // (the same animation, whatever comes after a dash: Julian sings "singLEFT-crazy" hidden, the orange one "singLEFT")
        inline function baseName(name:String):String
            return (name == null) ? '' : ((name.indexOf('-') > 0) ? name.substr(0, name.indexOf('-')) : name);
        var anim:String = baseName(char.getAnimationName());
        var best:Character = null;
        var bestDistance:Float = Math.POSITIVE_INFINITY;
        var pending:Array<flixel.FlxBasic> = members.copy();
        while (pending.length > 0)
        {
            var member:flixel.FlxBasic = pending.shift();
            if (member == null || !member.exists || !member.visible) continue;
            var group:FlxTypedGroup<flixel.FlxBasic> = Std.downcast(member, FlxTypedGroup);
            if (group != null)
            {
                for (inner in group.members) pending.push(inner);
                continue;
            }
            var spriteGroup = Std.downcast(member, flixel.group.FlxSpriteGroup);
            if (spriteGroup != null)
            {
                for (inner in spriteGroup.members) pending.push(inner);
                continue;
            }
            var other:Character = Std.downcast(member, Character);
            if (other == null || other == char || other.alpha <= 0 || baseName(other.getAnimationName()) != anim) continue;

            var distance:Float = Math.abs(other.x - char.x) + Math.abs(other.y - char.y);
            if (distance < bestDistance)
            {
                bestDistance = distance;
                best = other;
            }
        }
        return best;
    }

    // The cameras a character is drawn on: its own, or the ones of the innermost group it's in that has some (a script that put
    // the character, or its group, on another camera). Null when it's drawn on the default ones
    function camerasOf(target:flixel.FlxBasic):Array<FlxCamera>
    {
        @:privateAccess if (target._cameras != null) return target._cameras;
        function search(list:Array<flixel.FlxBasic>, found:Array<FlxCamera>):Array<FlxCamera>
        {
            for (member in list)
            {
                if (member == null) continue;
                if (member == target) return (found != null) ? found : [];
                var inner:Array<flixel.FlxBasic> = null;
                var group:FlxTypedGroup<flixel.FlxBasic> = Std.downcast(member, FlxTypedGroup);
                if (group != null) inner = group.members;
                else
                {
                    var spriteGroup = Std.downcast(member, flixel.group.FlxSpriteGroup);
                    if (spriteGroup != null) inner = cast spriteGroup.members;
                }
                if (inner == null) continue;
                var own:Array<FlxCamera> = null;
                @:privateAccess own = member._cameras;
                var result = search(inner, (own != null) ? own : found);
                if (result != null) return result;
            }
            return null;
        }
        var result = search(members, null);
        return (result != null && result.length > 0) ? result : null;
    }

    function spawnGhost(singer:Character, noteDirection:Int)
    {
        // (the one that's showing: see shownFor())
        var char:Character = shownFor(singer);
        if (char == null) return;
        #if flxanimate
        // (a texture atlas has no frames to copy: it draws the pose it's in once more, see objects.AtlasGhost)
        if (char.isAnimateAtlas)
        {
            if (char.isSinging() && char.atlasPose() != null) showGhost(new objects.Character.AtlasGhost(char), char, singer, noteDirection);
            return;
        }
        #end
        if (char.frames == null || char.frame == null) return;

        var ghost:FlxSprite = #if flxanimate new objects.GhostPaint.SheetGhost(char.x, char.y) #else new FlxSprite(char.x, char.y) #end;
        ghost.frames = char.frames;
        ghost.frame = char.frame;
        ghost.offset.set(char.offset.x, char.offset.y);

        // the ghost sings the note it's for (the first of the two), the whole animation, instead of standing still on one frame.
        // It's what the character is playing for that note right now (the second one hasn't changed it yet): a note type or a
        // script may have given it an animation of its own (Fruity's custom notes), the usual one of its direction otherwise
        var singAnim:String = char.getAnimationName();
        var startFrame:Int = (char.animation.curAnim != null) ? char.animation.curAnim.curFrame : 0;
        if (singAnim == null || char.animation.getByName(singAnim) == null || singAnim.startsWith('idle') || singAnim.startsWith('dance'))
        {
            singAnim = (noteDirection >= 0) ? singAnimations[backend.ExtraKeys.animShape(noteDirection)] : null;
            startFrame = 0;
        }
        if (singAnim != null && char.animation.getByName(singAnim) != null && char.offsetOf(singAnim) != null)
        {
            ghost.animation.copyFrom(char.animation);
            ghost.animation.play(singAnim, true, false, startFrame);
            var offsets:Array<Float> = char.offsetOf(singAnim);
            ghost.offset.set(offsets[0], offsets[1]);
        }
        ghost.scrollFactor.set(char.scrollFactor.x, char.scrollFactor.y);
        ghost.flipX = char.flipX;
        ghost.flipY = char.flipY;
        ghost.angle = char.angle;
        // (the whole tint, not only `color`: a character painted black or white by a script, with the offsets of its color
        // transform, has a ghost painted the same. Its own transparency stays the ghost's)
        var tint = char.colorTransform;
        if (tint != null)
            ghost.setColorTransform(tint.redMultiplier, tint.greenMultiplier, tint.blueMultiplier, 1, tint.redOffset, tint.greenOffset, tint.blueOffset, 0);
        else
            ghost.color = char.color;
        ghost.blend = char.blend;
        ghost.shader = char.shader; //(a character tinted by one, the ghost the same)
        ghost.scale.set(char.scale.x, char.scale.y);
        ghost.antialiasing = char.antialiasing;
        showGhost(ghost, char, singer, noteDirection);
    }

    // A ghost goes right behind the character and fades away
    function showGhost(ghost:FlxSprite, char:Character, singer:Character, noteDirection:Int):Void
    {
        ghost.alpha = 0.75;
        // (on the character's camera: a script that moved it to another one, with its own zoom and place, has the ghost there too)
        var characterCameras:Array<FlxCamera> = camerasOf(char);
        if (characterCameras != null) ghost.cameras = characterCameras.copy();

        var groupIndex = members.indexOf(char);
        if (groupIndex == -1) groupIndex = members.indexOf(singer);
        if (groupIndex == -1) {
            if (singer == boyfriend) groupIndex = members.indexOf(boyfriendGroup);
            else if (singer == dad) groupIndex = members.indexOf(dadGroup);
            else if (singer == gf) groupIndex = members.indexOf(gfGroup);
            else for (group in [boyfriendGroup, dadGroup, gfGroup])
                if (group != null && group.members.contains(singer)) { groupIndex = members.indexOf(group); break; }
        }
        
        if (groupIndex != -1) insert(groupIndex, ghost);
        else add(ghost);

        var slideDist:Float = 0;
        var targetX:Float = ghost.x;
        var targetY:Float = ghost.y;

        switch(noteDirection)
        {
            case 0: targetX -= slideDist;
            case 1: targetY += slideDist;
            case 2: targetY -= slideDist;
            case 3: targetX += slideDist;
        }

        var timeThing:Float = 0.4; 
        
        FlxTween.tween(ghost, {x: targetX, y: targetY, alpha: 0}, timeThing, {
            ease: FlxEase.linear, 
            onComplete: function(twn:FlxTween) {
                // (out of the state's list too, or every ghost of the song would stay in it)
                remove(ghost, true);
                ghost.destroy();
            }
        });
    }
	
	// ===============================================
	// ONLINE: WHAT THE OTHER PLAYER DID (A TUG OF WAR)
	// ===============================================
	public function networkOpponentHit(noteData:Int, isSustain:Bool) {
		var noteToHit:Note = null;
		// Finds the same note on this screen, to take it away
		// (not one still on its way: the other player can hit a note only a bit before its time, and it only gets here later)
		var latest:Float = Conductor.songPosition + Conductor.safeZoneOffset + 100;
		for (note in notes.members) {
			if (note != null && !note.playable && note.mustPress == playAsOpponent && !note.cpuStrumNote && !note.hitByOpponent && !note.ignoreNote && note.noteData == noteData && note.isSustainNote == isSustain && note.strumTime <= latest) {
				if (noteToHit == null || note.strumTime < noteToHit.strumTime) {
					noteToHit = note;
				}
			}
		}

		if (noteToHit != null) {
			opponentNoteHit(noteToHit); 
		} else {
			// If it's late and the note isn't there anymore, the animation plays anyway (with the section's "-alt", like its notes would)
			backend.NetworkManager.log('HIT ' + noteData + (isSustain ? ' (long)' : '') + ' with no note for it at ' + Math.round(Conductor.songPosition));
			var char:Character = otherCharacter;
			var animToPlay:String = singAnimations[backend.ExtraKeys.animShape(Std.int(Math.abs(noteData)))];
			var section = SONG.notes[curSection];
			if (char != null && section != null && section.altAnim && char.hasAnimation(animToPlay + '-alt')) animToPlay += '-alt';
			if (char != null && char.hasAnimation(animToPlay)) {
				char.playAnim(animToPlay, true);
				char.holdTimer = 0;
			}
			// (the receptors of the other player's side: the dad's only when they're the dad. Always the dad's made the receptors of
			// the one playing the dad flash whenever the boyfriend hit a note)
			strumPlayAnim(!playAsOpponent, noteData, Conductor.stepCrochet * 1.25 / 1000 / playbackRate);
			var otherVocals:FlxSound = (playAsOpponent || opponentVocals == null || opponentVocals.length <= 0) ? vocals : opponentVocals;
			if (otherVocals != null) otherVocals.volume = 1;
		}

		// TUG OF WAR: a note the opponent hits takes some of your health
		health -= 0.023 * healthLoss;

		// ---> LIMITE SEGURO DE DANO <---
		// Your health doesn't go under 0.25 only because the opponent hit its notes.
		if (health < 0.25) {
			health = 0.25;
		}
	}

	public function networkOpponentMiss(noteData:Int, isPress:Bool = false, isSustain:Bool = false) {
		// the note missed (not on a press with nothing to hit): the oldest of that direction
		// (one whose time is long gone: a miss is told once the note went past the other player's receptors, never one still coming)
		var missed:Note = null;
		if (!isPress) {
			var latest:Float = Conductor.songPosition - Conductor.safeZoneOffset;
			for (note in notes.members) {
				if (note != null && note.alive && !note.playable && note.mustPress == playAsOpponent && !note.cpuStrumNote && note.noteData == noteData && note.isSustainNote == isSustain && !note.ignoreNote && !note.hitByOpponent && note.strumTime <= latest) {
					if (missed == null || note.strumTime < missed.strumTime) missed = note;
				}
			}
		}

		// the miss animation the other player's own game plays (noteMissCommon()): with the note's suffix ("-alt"), Girlfriend's
		// for her notes, none for notes without one
		missExtraCharacters(missed, noteData, playAsOpponent ? 'player' : 'opponent');
		var char:Character = otherCharacter;
		var section = SONG.notes[curSection];
		if ((missed != null && missed.gfNote) || (section != null && section.gfSection)) char = gf;
		if (char != null && (missed == null || !missed.noMissAnimation) && char.hasMissAnimations && ExtraCharacter.mainSings(missed)) {
			var animToPlay:String = singAnimations[backend.ExtraKeys.animShape(Std.int(Math.abs(noteData)))] + 'miss' + ((missed != null) ? missed.animSuffix : '');
			if (char.hasAnimation(animToPlay)) char.playAnim(animToPlay, true);
		}
		//if (opponentVocals != null) opponentVocals.volume = 0;

		// TUG OF WAR: a note the opponent misses gives you health
		health += 0.0475 * healthGain;

		// The note goes away if it was a real miss (not a ghost tap)
		if (missed != null) {
			missed.active = missed.visible = false;
			missed.ignoreNote = true;
			invalidateNote(missed);
		}
	}

	// ===============================================
	// ONLINE: THE SONG AT THE SAME POINT FOR BOTH
	// ===============================================
	// The host tells where its song is once a second; the client works out where the host's song is right now (what it said,
	// plus how long that took to get here and to be read) and compares it with its own. A message can take longer than another,
	// so one alone doesn't move anything: only when the middle one of the last few says the songs are apart (and not too often),
	// the client's song is put where the host's is. Both play the same song at the same speed: once they start together that's rare.
	var hostTimeSent:Float = 0;
	var timeOffsets:Array<Float> = [];
	var lastTimeFix:Float = 0;
	static inline var TIME_FIX_LIMIT:Float = 60; // ms apart before it's fixed
	static inline var TIME_FIX_SAMPLES:Int = 5;
	static inline var TIME_FIX_COOLDOWN:Float = 8; // seconds between two fixes

	// Moves the song while it's paused, and leaves it paused (`setSongTime()` plays it: it went on playing during the pause)
	function seekWhilePaused(time:Float) {
		setSongTime(time);
		if (FlxG.sound.music != null) FlxG.sound.music.pause();
		if (vocals != null) vocals.pause();
		if (opponentVocals != null) opponentVocals.pause();
	}

	function updateOnlineTime(elapsed:Float) {
		var music:FlxSound = FlxG.sound.music;
		var playing:Bool = !startingSong && !endingSong && music != null && music.playing;
		var now:Float = haxe.Timer.stamp();

		if (backend.NetworkManager.isHost) {
			// (the audio's own position: the song's moves a frame at a time)
			if (playing && now - hostTimeSent >= 1) {
				hostTimeSent = now;
				backend.NetworkManager.send("SYNC_TIME|" + music.time);
			}
			return;
		}

		var samples = backend.NetworkManager.takeTimeSamples();
		if (!playing) {
			timeOffsets = [];
			return;
		}
		for (sample in samples) {
			// (one that waited, while this game was paused or busy, says nothing about now)
			if (now - sample.arrival > 1.5) continue;
			var hostNow:Float = sample.time + (backend.NetworkManager.latency + (now - sample.arrival) * 1000) * playbackRate;
			timeOffsets.push(music.time - hostNow);
			if (timeOffsets.length > 9) timeOffsets.shift();
		}
		if (samples.length < 1 || timeOffsets.length < TIME_FIX_SAMPLES) return;

		var sorted:Array<Float> = timeOffsets.copy();
		sorted.sort(Reflect.compare);
		var middle:Float = sorted[Std.int(sorted.length / 2)];
		backend.NetworkManager.log('time: ' + Math.round(middle) + 'ms from the host (ping ' + Math.round(backend.NetworkManager.latency * 2) + 'ms)');

		if (Math.abs(middle) > TIME_FIX_LIMIT && now - lastTimeFix > TIME_FIX_COOLDOWN) {
			lastTimeFix = now;
			timeOffsets = [];
			backend.NetworkManager.log('time: fixed by ' + Math.round(-middle) + 'ms');
			setSongTime(Conductor.songPosition - middle);
		}
	}

	// The other player is gone in the middle of the song: it goes on without them (their notes are sung by the game again)
	function onlineConnectionLost() {
		playedOnline = false;
		if (syncWaitText != null) {
			// still waiting for them to start: it starts now
			multiplayerSynced = true;
			startCountdown();
		}
		showOnlineNotice(backend.NetworkManager.statusString + Language.getPhrase('online_song_goes_on', " The song goes on without the other player."));
	}

	public function showOnlineNotice(text:String, seconds:Float = 4) {
		if (onlineNotice == null) {
			onlineNotice = new FlxText(0, FlxG.height * 0.2, FlxG.width, "", 28);
			onlineNotice.setFormat(Paths.font("vcr.ttf"), 28, FlxColor.YELLOW, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			onlineNotice.cameras = [camOther];
			add(onlineNotice);
		}
		onlineNotice.text = text;
		onlineNotice.alpha = 1;
		FlxTween.cancelTweensOf(onlineNotice);
		FlxTween.tween(onlineNotice, {alpha: 0}, 1, {startDelay: seconds});
	}

	/**
	 * Both players go back to the lobby, still connected (the other one left the song, or couldn't open it).
	 */
	/**
	 * Online: the other player's score, misses and accuracy ("STATS|score|misses|accuracy|rating" from them), in the corner of the
	 * screen on their side. Scripts can move it or hide it like any text.
	 */
	public var onlineStatsTxt:FlxText;
	var lastStatsSent:String = null;
	var statsSendTimer:Float = 0;
	static inline var STATS_WIDTH:Int = 360;

	function makeOnlineStats() {
		// (the other player has the side this one doesn't)
		var otherOnLeft:Bool = !playAsOpponent;
		onlineStatsTxt = new FlxText(otherOnLeft ? 12 : FlxG.width - 12 - STATS_WIDTH, 0, STATS_WIDTH, "", 18);
		onlineStatsTxt.setFormat(Paths.font("vcr.ttf"), 18, FlxColor.WHITE, otherOnLeft ? LEFT : RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		onlineStatsTxt.borderSize = 1.25;
		onlineStatsTxt.scrollFactor.set();
		onlineStatsTxt.visible = !ClientPrefs.data.hideHud;
		updateOnlineStats(null);
		onlineStatsTxt.y = ClientPrefs.data.downScroll ? 18 : FlxG.height - onlineStatsTxt.height - 18;

		// a dark box behind it, to be read over any stage
		onlineStatsBg = new FlxSprite(onlineStatsTxt.x - 8, onlineStatsTxt.y - 6).makeGraphic(STATS_WIDTH + 16, Std.int(onlineStatsTxt.height) + 12, FlxColor.TRANSPARENT, true);
		flixel.util.FlxSpriteUtil.drawRoundRect(onlineStatsBg, 0, 0, onlineStatsBg.width, onlineStatsBg.height, 16, 16, 0x8C000000);
		onlineStatsBg.scrollFactor.set();
		onlineStatsBg.visible = onlineStatsTxt.visible;
		uiGroup.add(onlineStatsBg);
		uiGroup.add(onlineStatsTxt);
	}
	public var onlineStatsBg:FlxSprite;

	// The other player's last numbers ("STATS"), and the ones they finished the song with ("FINAL_STATS")
	public var otherOnlineStats:states.OnlineResultsSubstate.OnlineStats = {score: 0, misses: 0, accuracy: -1, rating: ''};
	public var otherFinalStats:Array<String> = null;

	/**
	 * This player's numbers, the way they're sent and compared (an accuracy below 0 is no note played yet).
	 */
	public function myOnlineStats():states.OnlineResultsSubstate.OnlineStats
	{
		var tallies = getTallies();
		return {
			score: songScore,
			misses: songMisses,
			accuracy: (totalPlayed > 0) ? CoolUtil.floorDecimal(ratingPercent * 100, 2) : -1,
			rating: (ratingFC != null) ? ratingFC : '',
			sick: tallies.sick,
			good: tallies.good,
			bad: tallies.bad,
			shit: tallies.shit,
			maxCombo: maxCombo
		};
	}

	function updateOnlineStats(data:Array<String>) {
		if (data != null) otherOnlineStats = states.OnlineResultsSubstate.parseStats(data);
		refreshOnlineStats();
	}

	// The box: the other player's numbers, and who's ahead by the match's condition
	function refreshOnlineStats() {
		if (onlineStatsTxt == null) return;
		if (onlineStatsBg != null) {
			// (the box goes with the text, if a script hides or fades it)
			onlineStatsBg.visible = onlineStatsTxt.visible;
			onlineStatsBg.alpha = onlineStatsTxt.alpha;
		}

		var other = otherOnlineStats;
		var accuracy:String = (other.accuracy >= 0) ? other.accuracy + "%" : "?";
		var rating:String = (other.rating != null && other.rating.length > 0) ? " (" + other.rating + ")" : "";
		var nick:String = backend.NetworkManager.opponentNickname;

		var lead:Int = backend.NetworkManager.compareResults(myOnlineStats(), other).result;
		var leadText:String = (lead > 0) ? Language.getPhrase('online_you_ahead', "you're ahead") : ((lead < 0) ? Language.getPhrase('online_other_ahead', "{1} is ahead", [nick]) : Language.getPhrase('online_tied', "tied"));
		var leadLine:String = Language.getPhrase('online_lead_line', "Win by {1}: {2}", [backend.NetworkManager.winConditionName(backend.NetworkManager.winCondition), leadText]);

		var text:String = nick + "\n" + Language.getPhrase('online_stats_line', "Score: {1} | Misses: {2}", [other.score, other.misses])
			+ "\n" + Language.getPhrase('online_accuracy_line', "Accuracy: {1}", [accuracy + rating]) + "\n" + leadLine;
		if (onlineStatsTxt.text == text) return;

		// (the nick in the color of the other player's character, who's ahead in green or red)
		var otherChar:Character = otherCharacter;
		var color:FlxColor = (otherChar != null && otherChar.healthColorArray != null) ? FlxColor.fromRGB(otherChar.healthColorArray[0], otherChar.healthColorArray[1], otherChar.healthColorArray[2]) : FlxColor.WHITE;
		onlineStatsTxt.clearFormats();
		onlineStatsTxt.text = text;
		if (nick.length > 0) onlineStatsTxt.addFormat(new FlxTextFormat(color), 0, nick.length);
		var leadColor:FlxColor = (lead > 0) ? 0xFF66FF66 : ((lead < 0) ? 0xFFFF6666 : 0xFFDDDDDD);
		onlineStatsTxt.addFormat(new FlxTextFormat(leadColor), text.length - leadLine.length, text.length);
	}

	// What this player has done, sent a few times per second when it changes
	function sendOnlineStats(elapsed:Float) {
		statsSendTimer -= elapsed;
		if (statsSendTimer > 0) return;
		statsSendTimer = 0.25;
		refreshOnlineStats(); //(this player's numbers change who's ahead too)

		var accuracy:String = (totalPlayed > 0) ? Std.string(CoolUtil.floorDecimal(ratingPercent * 100, 2)) : "-";
		var stats:String = "STATS|" + songScore + "|" + songMisses + "|" + accuracy + "|" + (ratingFC != null ? ratingFC : "");
		if (stats == lastStatsSent) return;
		lastStatsSent = stats;
		backend.NetworkManager.send(stats);
	}

	/**
	 * Online, the song ended and nobody was knocked out: this player's numbers go to the other one, and both see who won
	 * (see `states.OnlineResultsSubstate`).
	 */
	function openOnlineResults():Void
	{
		var mine = myOnlineStats();
		backend.NetworkManager.send("FINAL_STATS|" + mine.score + "|" + mine.misses + "|" + (mine.accuracy >= 0 ? Std.string(mine.accuracy) : "-") + "|" + mine.rating
			+ "|" + mine.sick + "|" + mine.good + "|" + mine.bad + "|" + mine.shit + "|" + mine.maxCombo);
		backend.NetworkManager.log('song over: ' + mine.score + ' points, ' + mine.misses + ' misses, ' + mine.accuracy + '%');

		if (vocals != null) vocals.stop();
		if (opponentVocals != null) opponentVocals.stop();
		persistentUpdate = false;
		persistentDraw = true;
		paused = true;
		openSubState(new states.OnlineResultsSubstate(mine));
	}

	public function onlineBackToLobby(?reason:String) {
		if (endingSong) return;
		endingSong = true;
		canPause = false;
		if (reason != null) backend.NetworkManager.statusString = reason;

		if (FlxG.sound.music != null) FlxG.sound.music.stop();
		if (vocals != null) vocals.stop();
		if (opponentVocals != null) opponentVocals.stop();
		Mods.loadTopMod();
		backend.StickerTransition.prepare();
		backend.StickerTransition.switchState(states.MultiplayerMenuState.lobby());
		FlxG.sound.playMusic(Paths.music('freakyMenu'));
	}

	// ===============================================
	// MULTIPLAYER: CHECADOR DE SINCRONIA
	// ===============================================
	function checkMultiplayerSync() {
		if (iAmReady && opponentReady && !multiplayerSynced) {
			if (backend.NetworkManager.isHost) {
				multiplayerSynced = true;
				// Waits 1.5 seconds, for a slower computer to finish the fade to black
				new flixel.util.FlxTimer().start(1.5, function(tmr:flixel.util.FlxTimer) {
					backend.NetworkManager.send("SYNC_START");
					// The client gets the message a little later (the network's delay): the host waits that long too,
					// and both start together
					var delay:Float = backend.NetworkManager.latency / 1000;
					backend.NetworkManager.log('starting the countdown in ' + Math.round(delay * 1000) + 'ms');
					if (delay > 0.005) new flixel.util.FlxTimer().start(Math.min(delay, 0.5), function(_) startCountdown());
					else startCountdown();
				});
			}
		}
	}
}

/** Where a receptor being played was when the song started, and how big: `width` is on the screen, with the picture it has now. */
typedef GuardHome = {
	x:Float,
	y:Float,
	scaleX:Float,
	scaleY:Float,
	width:Float,
	graphic:flixel.graphics.FlxGraphic
}
