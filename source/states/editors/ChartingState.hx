package states.editors;

import flixel.FlxSubState;
import flixel.util.FlxSave;
import flixel.util.FlxSort;
import flixel.util.FlxSpriteUtil;
import flixel.util.FlxStringUtil;
import flixel.util.FlxDestroyUtil;
import flixel.input.keyboard.FlxKey;

import lime.utils.Assets;
import lime.media.AudioBuffer;

import flash.media.Sound;
import flash.geom.Rectangle;

import haxe.Json;
import haxe.Exception;
import haxe.io.Bytes;

import states.editors.content.MetaNote;
import states.editors.content.VSlice;
import states.editors.content.Prompt;
import states.editors.content.*;

import backend.Song;
import backend.StageData;
import backend.Highscore;
import backend.Difficulty;

import objects.Character;
import objects.ExtraCharacter;
import objects.HealthIcon;
import objects.Note;
import objects.StrumNote;
import states.editors.content.EditorMouse.ChartView;

using DateTools;

typedef UndoStruct = {
	var action:UndoAction;
	var data:Dynamic;
}

enum abstract UndoAction(String)
{
	var ADD_NOTE = 'Add Note';
	var DELETE_NOTE = 'Delete Note';
	var MOVE_NOTE = 'Move Note';
	var SELECT_NOTE = 'Select Note';
}

enum abstract ChartingTheme(String)
{
	var VORTEX = 'vortex'; //(the editor's own, see states.editors.content.ChartEditorStyle)
	var LIGHT = 'light';
	var CUSTOM = 'custom';
}

enum abstract WaveformTarget(String)
{
	var INST = 'inst';
	var PLAYER = 'voc';
	var OPPONENT = 'opp';
}

class ChartingState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	public static final defaultEvents:Array<Array<String>> =
	[
		['', "Nothing. Yep, that's right."], //Always leave this one empty pls
		['Dadbattle Spotlight', "Used in Dad Battle,\nValue 1: 0/1 = ON/OFF,\n2 = Target Dad\n3 = Target BF"],
		['Hey!', "Plays the \"Hey!\" animation from Bopeebo,\nValue 1: BF = Only Boyfriend, GF = Only Girlfriend,\nExtra tag = Only that character, otherwise both.\nValue 2: Custom animation duration,\nleave it blank for 0.6s"],
		['Set GF Speed', "Sets GF head bopping speed,\nValue 1: 1 = Normal speed,\n2 = 1/2 speed, 4 = 1/4 speed etc.\nUsed on Fresh during the beatbox parts.\n\nWarning: Value must be integer!"],
		['Philly Glow', "Exclusive to Week 3\nValue 1: 0/1/2 = OFF/ON/Reset Gradient\n \nNo, i won't add it to other weeks."],
		['Kill Henchmen', "For Mom's songs, don't use this please, i love them :("],
		['Add Camera Zoom', "Used on MILF on that one \"hard\" part\nValue 1: Camera zoom add (Default: 0.015)\nValue 2: UI zoom add (Default: 0.03)\nLeave the values blank if you want to use Default."],
		['BG Freaks Expression', "Should be used only in \"school\" Stage!"],
		['Trigger BG Ghouls', "Should be used only in \"schoolEvil\" Stage!"],
		['Play Animation', "Plays an animation on a Character,\nonce the animation is completed,\nthe animation changes to Idle\n\nValue 1: Animation to play.\nValue 2: Character (Dad, BF, GF or extra tag)"],
		['Camera Follow Pos', "Value 1: X\nValue 2: Y\n\nThe camera won't change the follow point\nafter using this, for getting it back\nto normal, leave both values blank."],
		['Alt Idle Animation', "Sets a specified postfix after the idle animation name.\nYou can use this to trigger 'idle-alt' if you set\nValue 2 to -alt\n\nValue 1: Character (Dad, BF, GF or extra tag)\nValue 2: New postfix (Leave it blank to disable)"],
		['Screen Shake', "Value 1: Camera shake\nValue 2: HUD shake\n\nEvery value works as the following example: \"1, 0.05\".\nThe first number (1) is the duration.\nThe second number (0.05) is the intensity."],
		['Change Character', "Value 1: Character to change (Dad, BF, GF or extra tag)\nValue 2: New character's name"],
		['Change Scroll Speed', "Value 1: Scroll Speed Multiplier (1 is default)\nValue 2: Time it takes to change fully in seconds."],
		['Set Property', "Value 1: Variable name\nValue 2: New value"],
		['Play Sound', "Value 1: Sound file name\nValue 2: Volume (Default: 1), ranges from 0 to 1"],
		// Vortex Engine (a mod with an event of its own with one of these names keeps using its own)
		['Flash Camera', "(Vortex) Flashes a camera.\nValue 1: Color, Duration (Default: FFFFFF, 1)\nValue 2: Camera: game, hud or other (Default: game)\n\nOff when the player turned off Flashing Lights."],
		['Fade Screen', "(Vortex) Covers the whole screen with a color.\nValue 1: Color, Alpha from 0 to 1 (Default: 000000, 1)\nValue 2: Duration, Ease (Default: 1, linear)\n\nFade to black: \"000000, 1\". Back: \", 0\"."],
		['Set Camera Zoom', "(Vortex) Changes how close the camera is.\nValue 1: Zoom (blank: the stage's)\nValue 2: Duration, Ease (blank: at once)\n\nExample: \"1.2\" and \"2, quadOut\""],
		['Fade HUD', "(Vortex) Fades the whole HUD in or out.\nValue 1: Alpha from 0 to 1 (Default: 1)\nValue 2: Duration, Ease (Default: 0.5, linear)"],
		['Cinematic Bars', "(Vortex) Black bars on the top and the bottom.\nValue 1: Size in pixels (blank: 100, 0: gone)\nValue 2: Duration, Ease (Default: 0.5, linear)"],
		['Lyrics', "(Vortex) A line of text at the bottom of the screen.\nValue 1: The text (blank: clears it, \\n: new line)\nValue 2: Color (Default: FFFFFF)"],
		['Camera Target', "(Vortex) Keeps the camera on someone.\nValue 1: dad, bf, gf or the tag of an extra\ncharacter. Blank: back to following the sections."],
		['Camera Bop', "(Vortex) How often the camera bops.\nValue 1: Beats between bops (blank: each section,\n0: none)\nValue 2: How strong (Default: 1)"],
		['Character Trail', "(Vortex) Afterimages behind a character.\nValue 1: dad, bf, gf or the tag of an extra character\nValue 2: Color (blank: removes the trail)"],
		['Notes Fade', "(Vortex) Fades the receptors and their notes.\nValue 1: player, opponent or both\nValue 2: Alpha, Duration, Ease (Default: 0, 0.5, linear)\n\nWith Play as Opponent the played ones stay visible."],
		['Camera Angle', "(Vortex) Turns a camera.\nValue 1: game, hud or other\nValue 2: Angle, Duration, Ease (Default: 0, 0, linear)"],
		['Change Stage', "(Vortex) Changes the stage in the middle of the song.\nValue 1: The stage's name (its file in \"stages\")\nValue 2 (optional), separated by commas:\nkeep = the characters stay where they are\nsnap = the camera is there at once\nkeepzoom = the camera's zoom stays\n\nIts images are loaded with the song."],
		['Play Video', "(Vortex) Plays a video (a cutscene) at this point.\nValue 1: The video's name (its file in \"videos\",\nwithout \".mp4\")\nValue 2 (optional), separated by commas:\npause = the song waits for the video to end\nskip = holding ENTER skips it\nhud = behind the notes (blank: over everything)\n\nWith both values blank: stops the videos playing\nover the song, even if they haven't ended.\nThe video is loaded with the song. Online, \"pause\"\nisn't used: the video plays over the song."]
	];
	
	public static var keysArray:Array<FlxKey> = [ONE, TWO, THREE, FOUR, FIVE, SIX, SEVEN, EIGHT]; //Used for Vortex Editor
	public static var SHOW_EVENT_COLUMN = true;
	public static var GRID_COLUMNS_PER_PLAYER = 4;
	public static var GRID_PLAYERS = 2;
	public static var GRID_SIZE = 40;
	final BACKUP_EXT = '.bkp';

	public var quantizations:Array<Int> = [
		4,
		8,
		12,
		16,
		20,
		24,
		32,
		48,
		64,
		96,
		192
	];
	public var quantColors:Array<FlxColor> = [
		0xFFDF0000,
		0xFF4040CF,
		0xFFAF00AF,
		0xFFFFAF00,
		0xFFFFFFFF,
		0xFFFFA0FF,
		0xFFFF6030,
		0xFF00CFCF,
		0xFF00CF00,
		0xFF9F9F9F,
		0xFF3F3F3F,
	];
	var curQuant(default, set):Int = 16;
	function set_curQuant(v:Int)
	{
		curQuant = v;
		updateVortexColor();
		return curQuant;
	}
	function updateVortexColor()
		vortexIndicator.color = quantColors[Std.int(FlxMath.bound(quantizations.indexOf(curQuant), 0, quantColors.length - 1))];

	var sectionFirstNoteID:Int = 0;
	var sectionFirstEventID:Int = 0;
	var curSec:Int = 0;

	var chartEditorSave:FlxSave;
	var mainBox:PsychUIBox;
	var mainBoxPosition:FlxPoint = FlxPoint.get(920, 40);
	var infoBox:PsychUIBox;
	var infoBoxPosition:FlxPoint = FlxPoint.get(1000, 360);
	var upperBox:PsychUIBox;
	
	var camUI:FlxCamera;
	// The chart's view (Ctrl + mouse wheel, the middle button held): only the chart is zoomed and moved, on its own camera (the
	// state's own one). The background and the little characters are on camBack, the fields' icons on camHeads (zoomed and moved
	// with the chart, kept at the top), the panels on camUI. Not the same as Z/X, which stretch the sections' time
	var camBack:FlxCamera;
	var camHeads:FlxCamera;
	var chartZoom:Float = 1;
	var chartPanX:Float = 0;
	static inline final CHART_ZOOM_MIN:Float = 0.35;
	static inline final CHART_ZOOM_MAX:Float = 3;

	var prevGridBg:ChartingGridSprite;
	var gridBg:ChartingGridSprite;
	var nextGridBg:ChartingGridSprite;
	var waveformSprite:FlxSprite;
	var extraWaveforms:Array<FlxSprite> = []; //on the fields of the extra characters, with their own vocals
	var scrollY:Float = 0;
	
	var zoomList:Array<Float> = [
		0.25,
		0.5,
		1,
		2,
		3,
		4,
		6,
		8,
		12,
		16,
		24
	];
	var curZoom:Float = 1;

	var mustHitIndicator:FlxSprite;
	var eventIcon:FlxSprite;
	var icons:Array<HealthIcon> = [];

	var events:Array<EventMetaNote> = [];
	var notes:Array<MetaNote> = [];

	var behindRenderedNotes:FlxTypedGroup<MetaNote> = new FlxTypedGroup<MetaNote>();
	var curRenderedNotes:FlxTypedGroup<MetaNote> = new FlxTypedGroup<MetaNote>();
	var movingNotes:FlxTypedGroup<MetaNote> = new FlxTypedGroup<MetaNote>();
	var eventLockOverlay:FlxSprite;
	var vortexIndicator:FlxSprite;
	var strumLineNotes:FlxTypedGroup<StrumNote> = new FlxTypedGroup<StrumNote>();
	var dummyArrow:FlxSprite;
	var isMovingNotes:Bool = false;
	var movingNotesLastData:Int = 0;
	var movingNotesLastY:Float = 0;
	
	var vocals:FlxSound = new FlxSound();
	var opponentVocals:FlxSound = new FlxSound();
	/** The vocals of the extra characters that have a file of their own, see objects.ExtraCharacter.voicesOf(). */
	var extraVoices:Array<{tag:String, key:String, sound:FlxSound}> = [];

	var timeLine:FlxSprite;
	var infoText:FlxText;
	var playbar:states.editors.content.ChartPlaybar;
	var playbarWasPlaying:Bool = false;

	var autoSaveIcon:FlxSprite;
	var outputTxt:FlxText;

	var selectionStart:FlxPoint = FlxPoint.get(); //(where the box started, in the chart: it stays there while the chart scrolls)
	var selectionBox:FlxSprite;
	var selectionEdges:Array<FlxSprite> = [];
	var selectionByLeft:Bool = false;

	// A left click on the grid waits to see if it becomes a drag: on nothing it makes a selection box (or adds a note when it's let go
	// where it was pressed), on a selected note it moves the selection (or does what a click does on it when it's let go there)
	static inline final PRESS_NONE:Int = 0;
	static inline final PRESS_EMPTY:Int = 1;
	static inline final PRESS_SELECTED:Int = 2;
	static inline final PRESS_OUTSIDE:Int = 3;
	static inline final DRAG_DISTANCE:Float = 5;
	var pendingPress:Int = PRESS_NONE;
	var pressPoint:FlxPoint = FlxPoint.get();
	var pressNoteData:Int = 0;
	var pressDummyY:Float = 0;

	var editorMusic:EditorMusic;

	var _shouldReset:Bool = true;
	public function new(?shouldReset:Bool = true)
	{
		this._shouldReset = shouldReset;
		super();
	}

	var bg:FlxSprite;
	var bgShade:FlxSprite;
	var laneGlow:FlxSprite;
	var theme:ChartingTheme = VORTEX;

	// The editor's look over the grid (ChartEditorStyle): a plate for each field with its character's color, the glow of the line
	var headPlates:Array<FlxSprite> = [];
	var headAccents:Array<FlxSprite> = [];
	var headNames:Array<FlxText> = [];
	var timeGlow:FlxSprite;

	var copiedNotes:Array<Dynamic> = [];
	var copiedEvents:Array<Dynamic> = [];
	
	var _keysPressedBuffer:Array<Bool> = [];

	var tipBg:FlxSprite;
	var fullTipText:FlxText;
	var helpColumns:Array<FlxText> = [];

	// A text of the F1 help: "*" around a heading colors it
	function makeHelpText(x:Float, y:Float, width:Float, text:String, ?align:flixel.text.FlxText.FlxTextAlign = LEFT):FlxText
	{
		var help:FlxText = new FlxText(x, y, width, '', 20);
		help.setFormat(Paths.font('vcr.ttf'), 20, FlxColor.WHITE, align);
		help.cameras = [camUI];
		help.scrollFactor.set();
		help.visible = help.active = false;
		help.applyMarkup(text, [new flixel.text.FlxText.FlxTextFormatMarkerPair(new flixel.text.FlxText.FlxTextFormat(ChartEditorStyle.ACCENT), '*')]);
		return help;
	}
	
	var vortexEnabled:Bool = false;
	var waveformEnabled:Bool = false;
	var waveformTarget:WaveformTarget = INST;

	var lilBf:FlxSprite;
	var lilExtraBf:FlxSprite;
    var lilOpp:FlxSprite;
    var lilExtraOpp:FlxSprite;

	override function create()
	{
		if(Difficulty.list.length < 1) Difficulty.resetList();
		_keysPressedBuffer.resize(keysArray.length);

		if(_shouldReset) Conductor.songPosition = 0;
		persistentUpdate = false;
		// (the song's number of arrows per side: the grid has that many columns for each one, see backend.ExtraKeys)
		GRID_COLUMNS_PER_PLAYER = backend.ExtraKeys.countOf(PlayState.SONG);
		backend.ExtraKeys.setKeyCount(GRID_COLUMNS_PER_PLAYER);
		setupExtraFields();
		FlxG.mouse.visible = true;
		FlxG.sound.list.add(vocals);
		FlxG.sound.list.add(opponentVocals);

		vocals.autoDestroy = false;
		vocals.looped = true;
		opponentVocals.autoDestroy = false;
		opponentVocals.looped = true;

		var camChart:FlxCamera = initPsychCamera();
		camBack = new FlxCamera();
		camBack.bgColor = camChart.bgColor;
		camChart.bgColor = FlxColor.TRANSPARENT;
		FlxG.cameras.insert(camBack, 0, false);
		camHeads = new FlxCamera();
		camHeads.bgColor.alpha = 0;
		FlxG.cameras.add(camHeads, false);
		camUI = new FlxCamera();
		camUI.bgColor.alpha = 0;
		FlxG.cameras.add(camUI, false);

		chartEditorSave = new FlxSave();
		chartEditorSave.bind('chart_editor_data', CoolUtil.getSavePath());

		bg = new backend.MenuPicture();
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.scrollFactor.set();
		bg.cameras = [camBack];
		add(bg);

		// (darker toward the bottom, where the bar is)
		bgShade = flixel.util.FlxGradient.createGradientFlxSprite(FlxG.width, FlxG.height, [0x330D0D0E, 0xCC0D0D0E]);
		bgShade.scrollFactor.set();
		bgShade.active = false;
		bgShade.cameras = [camBack];
		add(bgShade);

		if(chartEditorSave.data.autoSave != null) autoSaveCap = chartEditorSave.data.autoSave;
		if(chartEditorSave.data.backupLimit != null) backupLimit = chartEditorSave.data.backupLimit;
		if(chartEditorSave.data.vortex != null) vortexEnabled = chartEditorSave.data.vortex;

		if(chartEditorSave.data.customBgColor == null) chartEditorSave.data.customBgColor = '303030';
		if(chartEditorSave.data.customGridColors == null || chartEditorSave.data.customGridColors.length < 2)
			chartEditorSave.data.customGridColors = ['DFDFDF', 'BFBFBF'];
		if(chartEditorSave.data.customNextGridColors == null || chartEditorSave.data.customNextGridColors.length < 2)
			chartEditorSave.data.customNextGridColors = ['5F5F5F', '4A4A4A'];
		
		// (the editor's own look is the one it opens with, once: who picked another one after that keeps it)
		if(chartEditorSave.data.themeVersion == null)
		{
			chartEditorSave.data.themeVersion = 1;
			chartEditorSave.data.theme = VORTEX;
		}
		// (the themes that aren't there anymore, Dark, Psych and V-Slice, are the editor's own)
		var saved:ChartingTheme = chartEditorSave.data.theme;
		changeTheme((saved == LIGHT || saved == CUSTOM) ? saved : VORTEX, false);

		createGrids();

		// a glow behind the grid, in the middle of the screen
		laneGlow = flixel.util.FlxGradient.createGradientFlxSprite(Std.int(gridBg.width + 260), 2, [0x00000000, 0x1CE9E6E1, 0x00000000], 1, 0);
		laneGlow.setGraphicSize(Std.int(gridBg.width + 260), FlxG.height);
		laneGlow.updateHitbox();
		laneGlow.x = gridBg.x + gridBg.width / 2 - laneGlow.width / 2;
		laneGlow.scrollFactor.set();
		laneGlow.active = false;
		laneGlow.visible = (theme == VORTEX);
		insert(members.indexOf(prevGridBg), laneGlow);

		waveformSprite = new FlxSprite(gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0), 0).makeGraphic(1, 1, 0x00FFFFFF);
		waveformSprite.scrollFactor.x = 0;
		waveformSprite.visible = false;
		add(waveformSprite);
		for (num in 0...extraColumns.length)
		{
			var wave:FlxSprite = new FlxSprite(waveformSprite.x + GRID_SIZE * GRID_COLUMNS_PER_PLAYER * (GRID_PLAYERS + num), 0).makeGraphic(1, 1, 0x00FFFFFF, true);
			wave.scrollFactor.x = 0;
			wave.visible = false;
			add(wave);
			extraWaveforms.push(wave);
		}

		dummyArrow = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
		dummyArrow.setGraphicSize(GRID_SIZE, GRID_SIZE);
		dummyArrow.updateHitbox();
		dummyArrow.scrollFactor.x = 0;
		add(dummyArrow);

		vortexIndicator = new FlxSprite(gridBg.x - GRID_SIZE, FlxG.height/2).loadGraphic(Paths.image('editors/vortex_indicator'));
		vortexIndicator.setGraphicSize(GRID_SIZE);
		vortexIndicator.updateHitbox();
		vortexIndicator.scrollFactor.set();
		vortexIndicator.active = false;
		updateVortexColor();
		add(vortexIndicator);
		add(sectionLines);
		add(sectionNumbers);
		add(strumLineNotes);

		add(behindRenderedNotes);
		add(curRenderedNotes);
		add(movingNotes);

        var lilStage:FlxSprite = new FlxSprite(0).loadGraphic(Paths.image('ChartEditor/lilStage'));
        lilStage.antialiasing = false;
        lilStage.scrollFactor.set(0, 0);
        lilStage.x = 10;
        lilStage.y = FlxG.height - 60 - PLAYBAR_SPACE;
        lilStage.setGraphicSize(Std.int(lilStage.width));
        lilStage.updateHitbox();
        lilStage.cameras = [camBack];
        add(lilStage);

        lilBf = new FlxSprite(0, 0);
        lilBf.antialiasing = false;
        lilBf.frames = Paths.getSparrowAtlas('ChartEditor/lilBf');
        lilBf.animation.addByPrefix('idle', 'lilbf idle', 12);
        lilBf.animation.play('idle');
        
        lilBf.animation.addByPrefix('0', 'lilbf left', 12);
        lilBf.animation.addByPrefix('1', 'lilbf down', 12);
        lilBf.animation.addByPrefix('2', 'lilbf up', 12);
        lilBf.animation.addByPrefix('3', 'lilbf right', 12);
        lilBf.scrollFactor.set(0, 0);
        lilBf.setGraphicSize(Std.int(lilBf.width));
        lilBf.x = 50;
        lilBf.y = FlxG.height - 266 - PLAYBAR_SPACE;
        lilBf.updateHitbox();
        lilBf.cameras = [camBack];
        add(lilBf);
		
		lilExtraBf = new FlxSprite(0, 0);
        lilExtraBf.antialiasing = false;
        lilExtraBf.frames = Paths.getSparrowAtlas('ChartEditor/lilExtraBuddie');
        lilExtraBf.animation.addByPrefix('idle', 'idle', 12);
        lilExtraBf.animation.play('idle');
        
        lilExtraBf.animation.addByPrefix('0', 'left', 12);
        lilExtraBf.animation.addByPrefix('1', 'down', 12);
        lilExtraBf.animation.addByPrefix('2', 'up', 12);
        lilExtraBf.animation.addByPrefix('3', 'right', 12);
        lilExtraBf.scrollFactor.set(0, 0);
        lilExtraBf.scale.set(0.33, 0.33);
        lilExtraBf.x = 275;
        lilExtraBf.y = FlxG.height - 266 - PLAYBAR_SPACE;
        lilExtraBf.updateHitbox();
        lilExtraBf.cameras = [camBack];
        add(lilExtraBf);

        lilOpp = new FlxSprite(0, 0);
        lilOpp.antialiasing = false;
        lilOpp.frames = Paths.getSparrowAtlas('ChartEditor/lilOpp');
        
        lilOpp.animation.addByPrefix('idle', 'lilOpp idle', 12);
        lilOpp.animation.play('idle');
        
        lilOpp.animation.addByPrefix('0', 'lilOpp left', 12);
        lilOpp.animation.addByPrefix('1', 'lilOpp down', 12);
        lilOpp.animation.addByPrefix('2', 'lilOpp up', 12);
        lilOpp.animation.addByPrefix('3', 'lilOpp right', 12);
        lilOpp.scrollFactor.set(0, 0);
        lilOpp.setGraphicSize(Std.int(lilOpp.width));
        lilOpp.x = 100;
        lilOpp.y = FlxG.height - 266 - PLAYBAR_SPACE;
        lilOpp.updateHitbox();
        lilOpp.cameras = [camBack];
        add(lilOpp);

		lilExtraOpp = new FlxSprite(0, 0);
        lilExtraOpp.antialiasing = false;
        lilExtraOpp.frames = Paths.getSparrowAtlas('ChartEditor/lilExtraOpp');
        
        lilExtraOpp.animation.addByPrefix('idle', 'idle', 11);
        lilExtraOpp.animation.play('idle');
        
        lilExtraOpp.animation.addByPrefix('0', 'left', 11);
        lilExtraOpp.animation.addByPrefix('1', 'down', 11);
        lilExtraOpp.animation.addByPrefix('2', 'up', 11);
        lilExtraOpp.animation.addByPrefix('3', 'right', 11);
        lilExtraOpp.scrollFactor.set(0, 0);
        lilExtraOpp.scale.set(0.25, 0.25);
        lilExtraOpp.x = -15;
        lilExtraOpp.y = FlxG.height - 210 - PLAYBAR_SPACE;
        lilExtraOpp.updateHitbox();
		lilExtraOpp.visible = false;
        lilExtraOpp.cameras = [camBack];
        add(lilExtraOpp);

		eventLockOverlay = new FlxSprite(gridBg.x, 0).makeGraphic(1, 1, FlxColor.BLACK);
		eventLockOverlay.alpha = 0.6;
		eventLockOverlay.visible = false;
		eventLockOverlay.scrollFactor.x = 0;
		eventLockOverlay.scale.x = GRID_SIZE;
		eventLockOverlay.updateHitbox();
		add(eventLockOverlay);

		timeGlow = ChartEditorStyle.makeTimeGlow(Std.int(gridBg.width + 16));
		timeGlow.x = gridBg.x - 8;
		timeGlow.screenCenter(Y);
		timeGlow.scrollFactor.set();
		timeGlow.active = false;
		add(timeGlow);

		timeLine = ChartEditorStyle.makeTimeLine(Std.int(gridBg.width));
		timeLine.x = gridBg.x;
		timeLine.screenCenter(Y);
		timeLine.scrollFactor.set();
		timeLine.active = false;
		add(timeLine);
		
		var startX:Float = gridBg.x;
		var startY:Float = FlxG.height/2;
		vortexIndicator.visible = strumLineNotes.visible = strumLineNotes.active = vortexEnabled;
		if(SHOW_EVENT_COLUMN) startX += GRID_SIZE;

		for (i in 0...displayColumns)
		{
			var note:StrumNote = new StrumNote(startX + (GRID_SIZE * i), startY, i % GRID_COLUMNS_PER_PLAYER, 0);
			note.scrollFactor.set();
			note.playAnim('static');
			note.alpha = 0.4;
			note.updateHitbox();
			if(note.width > note.height)
				note.setGraphicSize(GRID_SIZE);
			else
				note.setGraphicSize(0, GRID_SIZE);
	
			note.updateHitbox();
			note.x += GRID_SIZE/2 - note.width/2;
			note.y += GRID_SIZE/2 - note.height/2;
			strumLineNotes.add(note);
		}

		var columns:Int = 0;
		var iconX:Float = gridBg.x;
		var iconY:Float = 50;
		if(SHOW_EVENT_COLUMN)
		{
			addHeadPlate(iconX, GRID_SIZE, ChartEditorStyle.COOL);
			eventIcon = new FlxSprite(0, iconY).loadGraphic(Paths.image('editors/eventIcon'));
			eventIcon.antialiasing = ClientPrefs.data.antialiasing;
			eventIcon.alpha = 0.6;
			eventIcon.setGraphicSize(30, 30);
			eventIcon.updateHitbox();
			eventIcon.scrollFactor.set();
			eventIcon.cameras = [camHeads];
			add(eventIcon);
			eventIcon.x = iconX + (GRID_SIZE * 0.5) - eventIcon.width/2;
			iconX += GRID_SIZE;

			columns++;
		}

		mustHitIndicator = FlxSpriteUtil.drawTriangle(new FlxSprite(0, iconY - 20).makeGraphic(16, 16, FlxColor.TRANSPARENT), 0, 0, 16);
		mustHitIndicator.color = ChartEditorStyle.ACCENT;
		mustHitIndicator.scrollFactor.set();
		mustHitIndicator.flipY = true;
		mustHitIndicator.offset.x += mustHitIndicator.width/2;
		mustHitIndicator.cameras = [camHeads];
		add(mustHitIndicator);

		var gridStripes:Array<Int> = [];
		for (i in 0...GRID_PLAYERS)
		{
			if(columns > 0) gridStripes.push(columns);
			columns += GRID_COLUMNS_PER_PLAYER;

			addHeadPlate(iconX, GRID_SIZE * GRID_COLUMNS_PER_PLAYER, ChartEditorStyle.FAINT);
			var icon:HealthIcon = new HealthIcon();
			icon.autoAdjustOffset = false;
			icon.y = iconY;
			icon.alpha = 0.6;
			icon.scrollFactor.set();
			icon.scale.set(0.3, 0.3);
			icon.updateHitbox();
			icon.ID = i+1;
			icon.cameras = [camHeads];
			add(icon);
			icons.push(icon);
			
			icon.x = iconX + GRID_SIZE * (GRID_COLUMNS_PER_PLAYER/2) - icon.width/2;

			var name:FlxText = new FlxText(iconX, iconY + icon.height - 4, GRID_SIZE * GRID_COLUMNS_PER_PLAYER, '', 10);
			name.alignment = CENTER;
			name.color = ChartEditorStyle.MUTED;
			name.borderStyle = OUTLINE;
			name.borderColor = ChartEditorStyle.INK;
			name.scrollFactor.set();
			name.active = false;
			name.cameras = [camHeads];
			add(name);
			headNames.push(name);
			iconX += GRID_SIZE * GRID_COLUMNS_PER_PLAYER;
		}

		// (a field of its own for each extra character, after the opponent's, with its icon)
		extraIcons = [];
		for (extra in extraColumns)
		{
			gridStripes.push(columns);
			columns += GRID_COLUMNS_PER_PLAYER;

			addHeadPlate(iconX, GRID_SIZE * GRID_COLUMNS_PER_PLAYER, extraColor(extra));
			var icon:HealthIcon = new HealthIcon(extraIconName(extra));
			icon.autoAdjustOffset = false;
			icon.y = iconY;
			icon.alpha = 0.6;
			icon.scrollFactor.set();
			icon.scale.set(0.3, 0.3);
			icon.updateHitbox();
			icon.x = iconX + GRID_SIZE * (GRID_COLUMNS_PER_PLAYER/2) - icon.width/2;
			icon.cameras = [camHeads];
			add(icon);
			extraIcons.push(icon);

			var label:FlxText = new FlxText(iconX, iconY + icon.height - 4, GRID_SIZE * GRID_COLUMNS_PER_PLAYER, Std.string(extra.tag), 10);
			label.alignment = CENTER;
			label.color = ChartEditorStyle.MUTED;
			label.borderStyle = OUTLINE;
			label.borderColor = ChartEditorStyle.INK;
			label.scrollFactor.set();
			label.cameras = [camHeads];
			add(label);
			extraLabels.push(label);
			iconX += GRID_SIZE * GRID_COLUMNS_PER_PLAYER;
		}
		prevGridBg.stripes = nextGridBg.stripes = gridBg.stripes = gridStripes;
		
		selectionBox = new FlxSprite().makeGraphic(1, 1, ChartEditorStyle.ACCENT);
		selectionBox.alpha = 0.12;
		selectionBox.scrollFactor.set();
		selectionBox.visible = false;
		selectionBox.cameras = [camUI];
		add(selectionBox);
		for (i in 0...4)
		{
			var edge:FlxSprite = new FlxSprite().makeGraphic(1, 1, ChartEditorStyle.ACCENT_SOFT);
			edge.scrollFactor.set();
			edge.visible = false;
			edge.cameras = [camUI];
			selectionEdges.push(edge);
			add(edge);
		}

		editorMusic = new EditorMusic(10, 20);
		editorMusic.busy = function() return FlxG.sound.music != null && FlxG.sound.music.playing;
		editorMusic.cameras = [camBack];
		add(editorMusic);

		makePlaybar();

		infoBox = new PsychUIBox(infoBoxPosition.x, infoBoxPosition.y, 220, 220, ['Information']);
		infoBox.scrollFactor.set();
		infoBox.cameras = [camUI];
		infoText = new FlxText(15, 15, 230, '', 16);
		infoText.color = ChartEditorStyle.TEXT;
		infoText.scrollFactor.set();
		infoBox.getTab('Information').menu.add(infoText);
		add(infoBox);

		mainBox = new PsychUIBox(mainBoxPosition.x, mainBoxPosition.y, 340, 280, ['Charting', 'Data', 'Events', 'Note', 'Section', 'Song', 'Extras']);
		mainBox.selectedName = (reopenTab != null) ? reopenTab : 'Song';
		reopenTab = null;
		mainBox.scrollFactor.set();
		mainBox.cameras = [camUI];
		add(mainBox);

		autoSaveIcon = new FlxSprite(50).loadGraphic(Paths.image('editors/autosave'));
		autoSaveIcon.screenCenter(Y);
		autoSaveIcon.scale.set(0.6, 0.6);
		autoSaveIcon.antialiasing = ClientPrefs.data.antialiasing;
		autoSaveIcon.scrollFactor.set();
		autoSaveIcon.alpha = 0;
		autoSaveIcon.cameras = [camBack];
		add(autoSaveIcon);

		// save data positions for the UI boxes
		if(chartEditorSave.data.mainBoxPosition != null && chartEditorSave.data.mainBoxPosition.length > 1)
			mainBox.setPosition(chartEditorSave.data.mainBoxPosition[0], chartEditorSave.data.mainBoxPosition[1]);
		if(chartEditorSave.data.infoBoxPosition != null && chartEditorSave.data.infoBoxPosition.length > 1)
			infoBox.setPosition(chartEditorSave.data.infoBoxPosition[0], chartEditorSave.data.infoBoxPosition[1]);

		upperBox = new PsychUIBox(40, 40, 330, 300, ['File', 'Edit', 'View']);
		upperBox.scrollFactor.set();
		upperBox.isMinimized = true;
		upperBox.minimizeOnFocusLost = true;
		upperBox.canMove = false;
		upperBox.cameras = [camUI];
		upperBox.bg.visible = false;
		add(upperBox);

		outputTxt = new FlxText(25, FlxG.height - 50, FlxG.width - 50, '', 20);
		outputTxt.borderSize = 2;
		outputTxt.borderStyle = OUTLINE_FAST;
		outputTxt.scrollFactor.set();
		outputTxt.cameras = [camUI];
		outputTxt.alpha = 0;
		add(outputTxt);

		if(PlayState.SONG == null) //Atleast try to avoid crashes
		{
			openNewChart();
		}
		lilExtraOpp.visible = getExtras().length >= 1;
		lilExtraBf.visible = getExtras().length >= 2;

		updateJsonData();
		
		// TABS
		////// for main box
		addChartingTab();
		addDataTab();
		addEventsTab();
		addNoteTab();
		addSectionTab();
		addSongTab();
		addExtrasTab();
		
		////// for upper box
		addFileTab();
		addEditTab();
		addViewTab();
		//
		for (box in [infoBox, mainBox, upperBox])
		{
			ChartEditorStyle.styleBox(box);
			ChartEditorStyle.styleWidgets(box);
		}
		upperBox.bg.visible = false;

		loadMusic();
		reloadNotesDropdowns();
		if(!_shouldReset)
		{
			vocals.time = opponentVocals.time = FlxG.sound.music.time = Conductor.songPosition - Conductor.offset;
			if(FlxG.sound.music.time >= vocals.length)
				vocals.pause();
			if(FlxG.sound.music.time >= opponentVocals.length)
				opponentVocals.pause();
		}

		reloadNotes();
		updateGridVisibility();

		// CHARACTERS FOR THE DROP DOWNS
		var gameOverCharacters:Array<String> = loadFileList('characters/', 'data/characterList.txt');
		#if MODS_ALLOWED
		// (a V-Slice mod's characters and stages are in its "data" folder, with the base game's: they're in the lists too)
		for (id in PolymodCompat.listDataIds('characters')) if(!gameOverCharacters.contains(id)) gameOverCharacters.push(id);
		#end
		var characterList:Array<String> = gameOverCharacters.filter((name:String) -> (!name.endsWith('-dead') && !name.endsWith('-death')));
		playerDropDown.list = characterList;
		extraCharDropDown.list = characterList;
		opponentDropDown.list = characterList;
		girlfriendDropDown.list = characterList;

		gameOverCharacters.insert(0, '');
		gameOverCharacters.sort(function(a:String, b:String)
		{
			if((a == '' || a.endsWith('-dead') || a.endsWith('-death')) && !(b == '' || b.endsWith('-dead') || b.endsWith('-death'))) return -1; //Prioritize "-dead" or "-death" characters
			return 0;
		});
		gameOverCharDropDown.list = gameOverCharacters;

		var stageList:Array<String> = loadFileList('stages/', 'data/stageList.txt');
		#if MODS_ALLOWED
		for (id in PolymodCompat.listDataIds('stages')) if(!stageList.contains(id)) stageList.push(id);
		#end
		stageDropDown.list = stageList;
		onChartLoaded();

		var tipText:FlxText = new FlxText(FlxG.width - 210, FlxG.height - 30 - PLAYBAR_SPACE, 200, 'Press F1 for Help', 20);
		tipText.cameras = [camUI];
		tipText.setFormat(null, 16, ChartEditorStyle.MUTED, RIGHT);
		tipText.borderColor = ChartEditorStyle.INK;
		tipText.scrollFactor.set();
		tipText.borderSize = 1;
		tipText.active = false;
		add(tipText);

		tipBg = new FlxSprite().makeGraphic(1, 1, ChartEditorStyle.INK);
		tipBg.cameras = [camUI];
		tipBg.scale.set(FlxG.width, FlxG.height);
		tipBg.updateHitbox();
		tipBg.scrollFactor.set();
		tipBg.visible = tipBg.active = false;
		tipBg.alpha = 0.88;
		add(tipBg);
		
		// (F1: every shortcut, by what it's for, in two columns)
		fullTipText = makeHelpText(FlxG.width / 2, 24, FlxG.width / 2, 'CHART EDITOR SHORTCUTS', CENTER);
		fullTipText.x -= fullTipText.fieldWidth / 2;
		helpColumns = [fullTipText,
			makeHelpText(50, 74, FlxG.width / 2 - 70, [
				"*Moving around*",
				"W/S, Mouse Wheel - Move through the song",
				"  (hold Shift / Alt: 4x more / less)",
				"A/D - Previous / next section",
				"R - Back to the start of the section",
				"Shift + R, Home - Back to the start of the song",
				"End - Go to the end of the song",
				"Bottom bar - Click/drag it to go anywhere",
				"Ctrl + Wheel - Zoom the view",
				"Middle Click + Drag - Move the view",
				"Ctrl + 0 - Reset the view",
				"",
				"*Playing*",
				"Space - Play / pause the song",
				"F12 - Preview the chart here",
				"Shift + F12 - Preview it as the opponent",
				"Enter - Playtest it in the game",
				#if FLX_PITCH
				"[ / ] - Change the playback rate",
				"Alt + [ / ] - Reset the playback rate",
				#end
			].join('\n')),
			makeHelpText(FlxG.width / 2 + 20, 74, FlxG.width / 2 - 70, [
				"*Notes*",
				"Click - Add a note, or remove the one there",
				"Q/E - Shorter / longer hold",
				"Left/Right - Change the snap",
				"Z/X - Stretch / shrink the sections (their time)",
				"",
				"*Selecting*",
				"Shift + Click - Select / unselect a note",
				"Alt + Click - Select a note",
				"Drag on nothing, Right Click - Selection box",
				"  (hold it at the top/bottom to scroll)",
				"Drag a selected note - Move the selection",
				"Ctrl + Click - Move the selection there",
				"Ctrl + A - Select all in the section",
				"Delete - Delete the selection",
				"",
				"*Editing*",
				"Ctrl + Z / Ctrl + Y - Undo / Redo",
				"Ctrl + X / C / V - Cut / Copy / Paste",
				"Ctrl + S - Quicksave",
			].join('\n')),
			makeHelpText(FlxG.width / 2, FlxG.height - 40, FlxG.width / 2, 'Press F1 to close', CENTER)];
		helpColumns[3].x -= helpColumns[3].fieldWidth / 2;
		helpColumns[3].color = ChartEditorStyle.MUTED;
		for (text in helpColumns) add(text);
		super.create();
	}

	var gridColors:Array<FlxColor>;
	var gridColorsOther:Array<FlxColor>;
	function changeTheme(changeTo:ChartingTheme, ?doSave:Bool = true)
	{
		var oldTheme:ChartingTheme = theme;
		theme = changeTo;
		chartEditorSave.data.theme = changeTo;
		if(doSave) chartEditorSave.flush();

		switch(theme)
		{
			case LIGHT:
				bg.color = 0xFFA0A0A0;
				gridColors = [0xFFDFDFDF, 0xFFBFBFBF];
				gridColorsOther = [0xFF5F5F5F, 0xFF4A4A4A];
			case CUSTOM:
				bg.color = CoolUtil.colorFromString(chartEditorSave.data.customBgColor);
				gridColors = [CoolUtil.colorFromString(chartEditorSave.data.customGridColors[0]), CoolUtil.colorFromString(chartEditorSave.data.customGridColors[1])];
				gridColorsOther = [CoolUtil.colorFromString(chartEditorSave.data.customNextGridColors[0]), CoolUtil.colorFromString(chartEditorSave.data.customNextGridColors[1])];
			default:
				theme = VORTEX;
				bg.color = ChartEditorStyle.BACKGROUND;
				gridColors = ChartEditorStyle.GRID.copy();
				gridColorsOther = ChartEditorStyle.GRID_OTHER.copy();
		}

		if(laneGlow != null) laneGlow.visible = (theme == VORTEX);
		applyGridLines();
		if(theme != oldTheme || theme == CUSTOM)
		{
			if(gridBg != null)
			{
				gridBg.loadGrid(gridColors[0], gridColors[1]);
				gridBg.vortexLineEnabled = vortexEnabled;
				gridBg.vortexLineSpace = GRID_SIZE * 4 * curZoom;
			}
			if(prevGridBg != null)
			{
				prevGridBg.loadGrid(gridColors[0], gridColors[1]);
				prevGridBg.vortexLineEnabled = vortexEnabled;
				prevGridBg.vortexLineSpace = GRID_SIZE * 4 * curZoom;
			}
			if(nextGridBg != null)
			{
				nextGridBg.loadGrid(gridColors[0], gridColors[1]);
				nextGridBg.vortexLineEnabled = vortexEnabled;
				nextGridBg.vortexLineSpace = GRID_SIZE * 4 * curZoom;
			}
		}
	}

	function openNewChart()
	{
		var song:SwagSong = {
			song: 'Test',
			notes: [],
			events: [],
			bpm: 150,
			needsVoices: true,
			speed: 1,
			offset: 0,

			player1: 'bf',
			player2: 'dad',
			gfVersion: 'gf',
			stage: 'stage',
			format: 'psych_v1'
		};
		Song.chartPath = null;
		loadChart(song);
	}

	// If the chart's extra characters aren't the ones the grid has fields for (a chart opened with others: a Codename Engine one's
	// strumlines): the editor is made again, with a field for each, like Codename's grid
	function extraFieldsChanged():Bool
	{
		var fromVSlice:Bool = (PlayState.SONG == null) #if MODS_ALLOWED || PolymodCompat.isVSliceChart(PlayState.SONG) #end;
		var wanted:Array<String> = [];
		if(!fromVSlice && PlayState.SONG.vortexCharacters != null)
			for (extra in PlayState.SONG.vortexCharacters)
				if(extra != null && extra.tag != null && wanted.length < MAX_EXTRA_FIELDS) wanted.push(Std.string(extra.tag));
		var current:Array<String> = [for (extra in extraColumns) Std.string(extra.tag)];
		return wanted.join('\n') != current.join('\n');
	}

	/**
	 * The name "Save" suggests for a Codename Engine chart that was opened (Psych's "<song>-<difficulty>.json": Codename's file is
	 * only "<difficulty>.json"). Kept while the editor is made again for it.
	 */
	static var codenameSaveName:String = null;

	function codenameNameFor(song:String, filePath:String):String
	{
		var difficulty:String = haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(filePath)).toLowerCase();
		var postfix:String = (difficulty.length < 1 || difficulty == 'normal') ? '' : '-' + Paths.formatToSongPath(difficulty);
		return Paths.formatToSongPath(song) + postfix + '.json';
	}

	function prepareReload()
	{
		// (a chart with another number of arrows: the editor is made again for it)
		if(backend.ExtraKeys.countOf(PlayState.SONG) != GRID_COLUMNS_PER_PLAYER || extraFieldsChanged())
		{
			Conductor.songPosition = 0;
			reopenTab = mainBox.selectedName;
			flixel.addons.transition.FlxTransitionableState.skipNextTransIn = true;
			flixel.addons.transition.FlxTransitionableState.skipNextTransOut = true;
			MusicBeatState.switchState(new ChartingState(false));
			return;
		}
		updateJsonData();
		loadMusic();
		reloadNotes();
		onChartLoaded();
		updateHeads(true);
		
		autoSaveTime = 0;
		Conductor.songPosition = 0;
		if(FlxG.sound.music != null) FlxG.sound.music.time = 0;
		curSec = 0;
		loadSection();
		forceDataUpdate = true;
	}

	function onChartLoaded()
	{
		if(PlayState.SONG == null) return;

		// SONG TAB
		songNameInputText.text = PlayState.SONG.song;
		allowVocalsCheckBox.checked = (PlayState.SONG.needsVoices != false); //If the song for some reason does not have this value, it will be set to true

		bpmStepper.value = PlayState.SONG.bpm;
		scrollSpeedStepper.value = PlayState.SONG.speed;
		audioOffsetStepper.value = Reflect.hasField(PlayState.SONG, 'offset') ? PlayState.SONG.offset : 0;
		Conductor.offset = audioOffsetStepper.value;

		playerDropDown.selectedLabel = PlayState.SONG.player1;
		opponentDropDown.selectedLabel = PlayState.SONG.player2;
		girlfriendDropDown.selectedLabel = PlayState.SONG.gfVersion;
		stageDropDown.selectedLabel = PlayState.SONG.stage;
		StageData.loadDirectory(PlayState.SONG);

		// DATA TAB
		gameOverCharDropDown.selectedLabel = PlayState.SONG.gameOverChar;
		gameOverSndInputText.text = PlayState.SONG.gameOverSound;
		gameOverLoopInputText.text = PlayState.SONG.gameOverLoop;
		gameOverRetryInputText.text = PlayState.SONG.gameOverEnd;

		noRGBCheckBox.checked = (PlayState.SONG.disableNoteRGB == true);

		noteTextureInputText.text = PlayState.SONG.arrowSkin;
		noteSplashesInputText.text = PlayState.SONG.splashSkin;

		// EXTRAS TAB
		curExtra = keptExtra;
		keptExtra = 0;
		refreshExtrasTab();
	}
	
	var noteSelectionSine:Float = 0;
	var selectedNotes:Array<MetaNote> = [];
	var ignoreClickForThisFrame:Bool = false;
	var outputAlpha:Float = 0;
	var songFinished:Bool = false;

	var fileDialog:FileDialogHandler = new FileDialogHandler();
	var lastFocus:PsychUIInputText;

	var autoSaveTime:Float = 0;
	var autoSaveCap:Int = 2; //in minutes
	var backupLimit:Int = 10;
	var lilBfResetAnim:Float = 0;
    var lilOppResetAnim:Float = 0;
    var lilExtraOppResetAnim:Float = 0;
    var lilExtraBfResetAnim:Float = 0;

	var lastBeatHit:Int = 0;
	// (the tab the box was last made the size of)
	var lastBoxTab:String = null;

	// The Extras tab is taller than the others (with an extra character's receptors): the box grows while it's open. Checked when it's
	// drawn, so also while the screen is stopped (the tutorial opens its tabs then)
	function fitBoxToTab():Void
	{
		if(mainBox == null || mainBox.selectedName == lastBoxTab) return;
		lastBoxTab = mainBox.selectedName;
		if(lastBoxTab != null && !mainBox.isMinimized) mainBox.resize(340, (lastBoxTab == 'Extras') ? 297 : 280);
	}

	function writeAutoSave(path:String, data:String):Bool
	{
		var temporary:String = path + '.tmp';

		try
		{
			if(!FileSystem.exists('backups'))
				FileSystem.createDirectory('backups');

			File.saveContent(temporary, data);
			FileSystem.rename(temporary, path);

			return true;
		}
		catch(e:Dynamic)
		{
			trace('Chart autosave failed: $e');

			try
			{
				if(FileSystem.exists(temporary))
					FileSystem.deleteFile(temporary);
			}
			catch(cleanupError:Dynamic) {}

			return false;
		}
	}

	override function update(elapsed:Float)
	{
		if(!fileDialog.completed)
		{
			lastFocus = PsychUIInputText.focusOn;
			return;
		}

		if(chartWarning != null)
		{
			showOutput(chartWarning, true);
			chartWarning = null;
		}

		for (num => key in keysArray)
			_keysPressedBuffer[num] = FlxG.keys.checkStatus(key, JUST_PRESSED);

		if(autoSaveCap > 0)
		{
			autoSaveTime += elapsed / 60.0;
			//trace(autoSaveTime);
			//#if debug if(FlxG.keys.justPressed.J) autoSaveTime += 20/60.0; #end
			if(autoSaveTime >= autoSaveCap #if debug || FlxG.keys.justPressed.NUMPADMULTIPLY #end)
			{
				FlxTween.cancelTweensOf(autoSaveIcon);
				autoSaveTime = 0;
				autoSaveIcon.alpha = 0;
				updateChartData();
				var chartName:String = 'unknown';
				if(Song.chartPath != null)
				{
					chartName = Song.chartPath.replace('\\', '/');
					chartName = chartName.substring(chartName.lastIndexOf('/')+1, chartName.lastIndexOf('.'));
				}
				else if(PlayState.SONG != null && PlayState.SONG.song != null && PlayState.SONG.song.length > 0)
					chartName = Paths.formatToSongPath(PlayState.SONG.song); //charts that have no file of their own yet, or that came from a V-Slice song
				chartName += DateTools.format(Date.now(), '_%Y-%m-%d_%H-%M-%S');
				var songCopy:SwagSong = Reflect.copy(PlayState.SONG);
				Reflect.setField(songCopy, '__original_path', Song.chartPath);
				var dataToSave:String = haxe.Json.stringify(songCopy);
				//trace(chartName, dataToSave);
				var backupSaved:Bool = writeAutoSave('backups/$chartName.$BACKUP_EXT', dataToSave);

				if(backupSaved && backupLimit > 0)
				{
					var files:Array<String> = FileSystem.readDirectory('backups/').filter((file:String) -> file.endsWith('.$BACKUP_EXT'));
					if(files.length > backupLimit)
					{
						var incorrect:Array<String> = [];
						var map:Map<String, Float> = [];
						for(file in files)
						{
							var split:Array<String> = file.split('_');
							if(split.length > 2) //is properly formatted
							{
								try
								{
									var timeStr:String = split[split.length-1].replace('-', ':');
									timeStr = timeStr.substr(0, timeStr.indexOf('.'));

									var fileJoin:String = split[split.length-2] + ' ' + timeStr;
									var date:Date = Date.fromString(fileJoin);
									//trace(fileJoin, date.getTime());
									map.set(file, date.getTime());
								}
								catch(e:Exception)
								{
									incorrect.push(file);
								}
							}
							else incorrect.push(file);
						}

						if(incorrect.length > 0) files = files.filter((file:String) -> !incorrect.contains(file));
						files.sort(function(a:String, b:String) return map.get(a) > map.get(b) ? 1 : -1);

						while(files.length > backupLimit)
						{
							var file = files.shift();
							//trace('removed $file');
							try
							{
								FileSystem.deleteFile('backups/$file');
							}
							catch(e:Exception) {}
						}
					}
				}
				
				if(backupSaved)
				{
					FlxTween.tween(autoSaveIcon, {alpha: 1}, 0.5, {onComplete: function(_)
						FlxTween.tween(autoSaveIcon, {alpha: 0}, 0.5, {startDelay: 2})
					});
				}
			}
		}

		ClientPrefs.toggleVolumeKeys(PsychUIInputText.focusOn == null);

		var lastTime:Float = Conductor.songPosition;
		outputAlpha = Math.max(0, outputAlpha - elapsed);
		var holdingAlt:Bool = FlxG.keys.pressed.ALT;
		chartViewControls();
		if(FlxG.sound.music != null)
		{
			if(PsychUIInputText.focusOn == null) //If not typing anything
			{
				if(FlxG.keys.justPressed.F12)
				{
					super.update(elapsed);
					openEditorPlayState(FlxG.keys.pressed.SHIFT);
					lastFocus = PsychUIInputText.focusOn;
					return;
				}
				else if(FlxG.keys.justPressed.F1)
				{
					var vis:Bool = !fullTipText.visible;
					tipBg.visible = tipBg.active = vis;
					for (text in helpColumns) text.visible = vis;
				}

				var goingBack:Bool = false;
				if(FlxG.keys.pressed.RBRACKET || (FlxG.keys.pressed.LBRACKET && (goingBack = true)))
				{
					if(holdingAlt)
					{
						if(playbackRate != 1)
						{
							playbackRate = 1;
							setPitch();
						}
					}
					else
					{
						playbackRate = FlxMath.bound(playbackRate + elapsed * (!goingBack ? 1 : -1), playbackSlider.min, playbackSlider.max);
						setPitch();
					}
					playbackSlider.value = playbackRate;
				}

				if(vortexEnabled && _keysPressedBuffer.contains(true))
				{
					var typeSelected:String = noteTypes[noteTypeDropDown.selectedIndex];
					if(typeSelected != null)
					{
						typeSelected = typeSelected.trim();
						if(typeSelected.length < 1) typeSelected = null;
					}

					var sectionStart:Float = cachedSectionTimes[curSec];
					var strumTime:Float = Conductor.songPosition - sectionStart;
					strumTime -= strumTime % (Conductor.stepCrochet * 16 / curQuant);
					strumTime += sectionStart;

					trace('Vortex editor press at time: $strumTime');
					var deletedNotes:Array<MetaNote> = [];
					var addedNotes:Array<MetaNote> = [];
					for (num => press in _keysPressedBuffer)
					{
						// (a song with fewer arrows has fewer columns than the 8 keys)
						if(!press || num >= GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS) continue;

						// Try to find a note to delete first
						var didDelete:Bool = false;
						for (note in curRenderedNotes)
						{
							if(note == null || note.isEvent) continue;

							if(note.songData[1] == num && Math.abs(strumTime - note.strumTime) < 1)
							{
								deletedNotes.push(note);
								didDelete = true;
								break;
							}
						}

						if(didDelete) continue;

						// If no notes were found, add a new in its place
						var didAdd:Bool = false;
						var noteSetupData:Array<Dynamic> = [strumTime, num, 0];
						if(typeSelected != null) noteSetupData.push(typeSelected);
	
						var noteAdded:MetaNote = createNote(noteSetupData);
						for (num in 0...notes.length)
						{
							var note = notes[num];
							if(note.strumTime >= strumTime)
							{
								notes.insert(num, noteAdded);
								didAdd = true;
								break;
							}
						}
						if(!didAdd) notes.push(noteAdded);
						addedNotes.push(noteAdded);
					}

					if(deletedNotes.length > 0)
					{
						var wasSelected:Bool = false;
						for (note in deletedNotes)
						{
							if(selectedNotes.contains(note))
							{
								selectedNotes.remove(note);
								wasSelected = true;
							}
							notes.remove(note);
						}
						if(wasSelected) onSelectNote();
						addUndoAction(DELETE_NOTE, {notes: deletedNotes});
					}
					if(addedNotes.length > 0)
						addUndoAction(ADD_NOTE, {notes: addedNotes});

					softReloadNotes(true);
				}
				else if(FlxG.keys.justPressed.A != FlxG.keys.justPressed.D && !holdingAlt && !FlxG.keys.pressed.CONTROL) //(Ctrl + A selects)
				{
					if(FlxG.sound.music.playing)
						setSongPlaying(false);

					var shiftAdd:Int = FlxG.keys.pressed.SHIFT ? 4 : 1;

					if(FlxG.keys.justPressed.A)
					{
						if(curSec - shiftAdd < 0) shiftAdd = curSec;

						if(shiftAdd > 0)
						{
							loadSection(curSec - shiftAdd);
							Conductor.songPosition = FlxG.sound.music.time = cachedSectionTimes[curSec] - Conductor.offset + 0.000001;
						}
					}
					else if(FlxG.keys.justPressed.D)
					{
						if(curSec + shiftAdd >= PlayState.SONG.notes.length) shiftAdd = PlayState.SONG.notes.length - curSec - 1;
						
						if(shiftAdd > 0)
						{
							loadSection(curSec + shiftAdd);
							Conductor.songPosition = FlxG.sound.music.time = cachedSectionTimes[curSec] - Conductor.offset + 0.000001;
						}
					}
				}
				else if(FlxG.keys.justPressed.HOME)
				{
					setSongPlaying(false);
					Conductor.songPosition = FlxG.sound.music.time = 0;
					loadSection(0);
				}
				else if(FlxG.keys.justPressed.END)
				{
					setSongPlaying(false);
					Conductor.songPosition = FlxG.sound.music.time = FlxG.sound.music.length - 1;
					loadSection(PlayState.SONG.notes.length - 1);
				}
				else if(FlxG.keys.justPressed.R)
				{
					var timeToGoBack:Float = 0;
					if(!FlxG.keys.pressed.SHIFT) timeToGoBack = cachedSectionTimes[curSec] + (curSec > 0 ? 0.000001 : 0);
					else loadSection(0);
					Conductor.songPosition = FlxG.sound.music.time = vocals.time = opponentVocals.time = timeToGoBack;
				}
				else if(!FlxG.keys.pressed.CONTROL && (FlxG.keys.pressed.W != FlxG.keys.pressed.S || FlxG.mouse.wheel != 0)) //(Ctrl + S saves)
				{
					if(FlxG.sound.music.playing)
						setSongPlaying(false);

					var wheel:Int = FlxG.keys.pressed.CONTROL ? 0 : FlxG.mouse.wheel;
					if(mouseSnapCheckBox.checked && wheel != 0)
					{
						var snap:Float = Conductor.stepCrochet / (curQuant/16) / curZoom;
						var timeAdd:Float = (FlxG.keys.pressed.SHIFT ? 4 : 1) / (holdingAlt ? 4 : 1) * -wheel * snap;
						var time:Float = Math.round((FlxG.sound.music.time + timeAdd) / snap) * snap;
						if(time > 0) time += 0.000001; //goes at the start of a section more properly
						FlxG.sound.music.time = time;
					}
					else
					{
						var speedMult:Float = (FlxG.keys.pressed.SHIFT ? 4 : 1) * (wheel != 0 ? 4 : 1) / (holdingAlt ? 4 : 1);
						if(FlxG.keys.pressed.W || wheel > 0)
							FlxG.sound.music.time -= Conductor.crochet * speedMult * 1.5 * elapsed / curZoom;
						else if(FlxG.keys.pressed.S || wheel < 0)
							FlxG.sound.music.time += Conductor.crochet * speedMult * 1.5 * elapsed / curZoom;
					}

					FlxG.sound.music.time = FlxMath.bound(FlxG.sound.music.time, 0, FlxG.sound.music.length - 1);
					if(FlxG.sound.music.playing) setSongPlaying(!FlxG.sound.music.playing);
				}
				else if(FlxG.keys.justPressed.SPACE)
				{
					setSongPlaying(!FlxG.sound.music.playing);
				}
			}

			if(!songFinished) Conductor.songPosition = FlxMath.bound(FlxG.sound.music.time + Conductor.offset, 0, FlxG.sound.music.length - 1);
			updateScrollY();
		}

		if(lilExtraBfResetAnim > 0) {
            lilExtraBfResetAnim -= elapsed;
            if(lilExtraBfResetAnim <= 0) {
                lilExtraBf.animation.play('idle');
                lilExtraBfResetAnim = 0;
            }
        }
		
		if(lilExtraOppResetAnim > 0) {
            lilExtraOppResetAnim -= elapsed;
            if(lilExtraOppResetAnim <= 0) {
                lilExtraOpp.animation.play('idle');
                lilExtraOppResetAnim = 0;
            }
        }

		if(lilOppResetAnim > 0) {
            lilOppResetAnim -= elapsed;
            if(lilOppResetAnim <= 0) {
                lilOpp.animation.play('idle');
                lilOppResetAnim = 0;
            }
        }
        
        if(lilBfResetAnim > 0) {
            lilBfResetAnim -= elapsed;
            if(lilBfResetAnim <= 0) {
                lilBf.animation.play('idle');
                lilBfResetAnim = 0;
            }
        }

		super.update(elapsed);
		
		if(songFinished)
		{
			onSongComplete();
			lastTime = FlxG.sound.music.time;
			songFinished = false;
		}
		else if(FlxG.sound.music != null)
		{
			if(FlxG.sound.music.time >= vocals.length)
				vocals.pause();
			if(FlxG.sound.music.time >= opponentVocals.length)
				opponentVocals.pause();
			for (voice in extraVoices) backend.SoundLoader.followTrack(voice.sound, FlxG.sound.music);

			while(curSec > 0 && Conductor.songPosition < cachedSectionTimes[curSec])
				loadSection(curSec - 1);
			while(curSec < PlayState.SONG.notes.length - 1 && Conductor.songPosition >= cachedSectionTimes[curSec + 1])
				loadSection(curSec + 1);
		}

		if(PsychUIInputText.focusOn == null && lastFocus == null)
		{
			var doCut:Bool = false;
			var canContinue:Bool = true;
			if(FlxG.keys.justPressed.ENTER)
			{
				goToPlayState();
				return;
			}
			else if(FlxG.keys.pressed.CONTROL && !isMovingNotes && (FlxG.keys.justPressed.Z || FlxG.keys.justPressed.Y || FlxG.keys.justPressed.X ||
				FlxG.keys.justPressed.C || FlxG.keys.justPressed.V || FlxG.keys.justPressed.A || FlxG.keys.justPressed.S))
			{
				canContinue = false;
				if(FlxG.keys.justPressed.Z)
					undo();
				else if(FlxG.keys.justPressed.Y)
					redo();
				else if((doCut = FlxG.keys.justPressed.X) || FlxG.keys.justPressed.C) // Cut (Ctrl + X) and Copy (Ctrl + C)
				{
					if(selectedNotes.length > 0)
					{
						copiedNotes = [];
						copiedEvents = [];
						var pushedNotes:Array<Array<Dynamic>> = [];

						for (note in selectedNotes)
						{
							if(note == null) continue;

							var copied:Array<Dynamic> = makeNoteDataCopy(note.songData, note.isEvent);
							pushedNotes.push(copied);
							if(note.isEvent) copiedEvents.push(copied);
							else copiedNotes.push(copied);
						}
						pushedNotes.sort((a:Array<Dynamic>, b:Array<Dynamic>) -> FlxSort.byValues(FlxSort.ASCENDING, a[0], b[0]));
						
						var minTime:Float = pushedNotes[0][0];
						for (note in pushedNotes)
							note[0] -= minTime;
					}
				}
				else if(FlxG.keys.justPressed.V) // Paste (Ctrl + V)
				{
					if(copiedNotes.length > 0 || copiedEvents.length > 0)
					{
						selectionBox.visible = false;
						stopMovingNotes();
						resetSelectedNotes();
						selectedNotes = pasteCopiedNotesToSection(); //(it adds its own undo action)
						selectedNotes.sort(PlayState.sortByTime);

						// (the first column of what's pasted goes where the mouse is, and stays where it was copied from with the mouse off the grid)
						var firstColumn:Int = -1;
						for (note in selectedNotes)
							if(note != null && !note.isEvent && (firstColumn < 0 || columnOf(note.songData) < firstColumn)) firstColumn = columnOf(note.songData);
						if(selectedNotes.length > 0) moveSelectedNotes(Std.int(Math.max(0, firstColumn)), selectedNotes[0].y);
					}
				}
				else if(FlxG.keys.justPressed.A) // Select All (Ctrl + A)
				{
					selectSection();
				}
				else if(FlxG.keys.justPressed.S) // Save (Ctrl + S)
					saveChart();
			}
			
			if(doCut || FlxG.keys.justPressed.DELETE || FlxG.keys.justPressed.BACKSPACE || (isMovingNotes && (FlxG.mouse.justPressedRight || FlxG.keys.justPressed.ESCAPE))) // Delete button
			{
				if(selectedNotes.length > 0)
				{
					var removedNotes:Array<MetaNote> = [];
					var removedEvents:Array<EventMetaNote> = [];
					while(selectedNotes.length > 0)
					{
						var note:MetaNote = selectedNotes[0];
						selectedNotes.shift();
						if(note == null) continue;
		
						var kind:String = !note.isEvent ? 'note' : 'event';
						trace('Removed $kind at time: ${note.strumTime}');
						if(!note.isEvent)
						{
							notes.remove(note);
							removedNotes.push(note);
						}
						else
						{
							var ev:EventMetaNote = cast (note, EventMetaNote);
							events.remove(ev);
							removedEvents.push(ev);
						}
					}
					movingNotes.clear();
					isMovingNotes = false;
					selectedNotes = [];
					onSelectNote();
					softReloadNotes();
					addUndoAction(DELETE_NOTE, {notes: removedNotes, events: removedEvents});
				}
			}
			else if(canContinue)
			{
				if(FlxG.keys.justPressed.LEFT != FlxG.keys.justPressed.RIGHT) //Lower/Higher quant
				{
					if(FlxG.keys.justPressed.LEFT)
						curQuant = quantizations[Std.int(Math.max(quantizations.indexOf(curQuant) - 1, 0))];
					else
						curQuant = quantizations[Std.int(Math.min(quantizations.indexOf(curQuant) + 1, quantizations.length - 1))];
					forceDataUpdate = true;
				}
				else if(FlxG.keys.justPressed.Z != FlxG.keys.justPressed.X) //Decrease/Increase Zoom
				{
					if(FlxG.keys.justPressed.Z)
						curZoom = zoomList[Std.int(Math.max(zoomList.indexOf(curZoom) - 1, 0))];
					else
						curZoom = zoomList[Std.int(Math.min(zoomList.indexOf(curZoom) + 1, zoomList.length - 1))];
	
					notes.sort(PlayState.sortByTime);
					var noteSec:Int = 0;
					for (num => note in notes)
					{
						if(note == null) continue;

						// (up to the last section: a note can be past its end)
						while(noteSec < PlayState.SONG.notes.length - 1 && cachedSectionTimes[noteSec + 1] <= note.strumTime) noteSec++;
						positionNoteYOnTime(note, noteSec);
						note.updateSustainToZoom(cachedSectionCrochets[noteSec] / 4, curZoom);
					}
	
					for (event in events)
					{
						var secNum:Int = sectionAtTime(event.strumTime);
						positionNoteYOnTime(event, secNum);
					}
					loadSection();
					showOutput('Zoom: ${Math.round(curZoom * 100)}%');
					updateScrollY();
				}
			}
		}

		if(selectionBox.visible)
		{
			if(selectionByLeft ? !FlxG.mouse.pressed : FlxG.mouse.releasedRight)
			{
				var sel = selectedNotes.copy();
				updateSelectionBox();
				if(!FlxG.keys.pressed.SHIFT && !holdingAlt)
					resetSelectedNotes();

				// (where the box is on the chart, and the notes: on camUI, which doesn't move, a note's bounds are its place on the chart)
				var selectionBounds = flixel.math.FlxRect.get(screenToChartX(selectionBox.x), screenToChartY(selectionBox.y), selectionBox.width / chartZoom, selectionBox.height / chartZoom);
				// (every note of the song, not only the shown ones: the box can go through many sections while the chart scrolls)
				var selected = new haxe.ds.ObjectMap<MetaNote, Bool>();
				for(note in selectedNotes) if(note != null) selected.set(note, true);
				var count = notes.length + (SHOW_EVENT_COLUMN ? events.length : 0);
				for (index in 0...count)
				{
					var note:MetaNote = index < notes.length ? notes[index] : events[index - notes.length];
					if(note == null || (note.isEvent && lockedEvents)) continue;

					if(!selected.exists(note) || holdingAlt)
					{
						var noteBounds = note.getScreenBounds(null, camUI);

						if(selectionBounds.overlaps(noteBounds))
						{
							if(holdingAlt && selected.exists(note))
							{
								selectedNotes.remove(note);
								selected.remove(note);
								note.colorTransform.redMultiplier = note.colorTransform.greenMultiplier = note.colorTransform.blueMultiplier = 1;
								if(note.animation.curAnim != null) note.animation.curAnim.curFrame = 0;
							}
							else
							{
								selectedNotes.push(note);
								selected.set(note, true);
							}
							onSelectNote();
						}
					}
				}
				showSelectionBox(false);
				addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
			}
			else
			{
				autoScrollWhileSelecting(elapsed);
				updateSelectionBox(); //(every frame: the chart can scroll under it)
			}
		}
		else if(FlxG.mouse.pressedRight && (FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0) && !playbar.mouseOver())
		{
			pendingPress = PRESS_NONE;
			startSelectionBox(false);
		}
		
		if(FlxG.mouse.justPressed && (FlxG.mouse.overlaps(mainBox.bg, camUI) || FlxG.mouse.overlaps(infoBox.bg, camUI) || playbar.mouseOver()))
			ignoreClickForThisFrame = true;

		var minX:Float = gridBg.x;
		if(SHOW_EVENT_COLUMN && lockedEvents) minX += GRID_SIZE;

		if(isMovingNotes && FlxG.mouse.justReleased)
			stopMovingNotes();

		var mouseX:Float = chartMouseX, mouseY:Float = chartMouseY;
		if(mouseX >= minX && mouseX < gridBg.x + gridBg.width && !playbar.mouseOver())
		{
			var diffX:Float = mouseX - gridBg.x;
			// (the section the mouse is on, any of the ones on the screen, and the place on it snapped to its own beats)
			var shownTop:Float = prevGridBg.visible ? prevGridBg.y : gridBg.y;
			var shownBottom:Float = nextGridBg.visible ? nextGridBg.y + nextGridBg.height : gridBg.y + gridBg.height;
			var mouseSec:Int = sectionAtY(FlxMath.bound(mouseY, shownTop, shownBottom - 1));
			var mouseSecY:Float = sectionY(mouseSec);
			var diffY:Float = mouseY - mouseSecY;
			if(!FlxG.keys.pressed.SHIFT)
			{
				var snap:Float = GRID_SIZE / (curQuant/16);
				diffY = Math.floor(diffY / snap) * snap;
			}
			diffY = FlxMath.bound(diffY, shownTop - mouseSecY, shownBottom - mouseSecY);

			var noteData:Int = Math.floor(diffX / GRID_SIZE);
			dummyArrow.visible = !selectionBox.visible;
			dummyArrow.x = gridBg.x + noteData * GRID_SIZE;
			if(SHOW_EVENT_COLUMN)
				noteData--;

			dummyArrow.y = mouseSecY + diffY;

			if(isMovingNotes)
			{
				// Move note data
				var nData:Int = Std.int(Math.max(0, noteData));
				if(movingNotesLastData != nData)
				{
					var isFirst:Bool = true;
					var movingNotesMinData:Int = 0;
					var movingNotesMaxData:Int = 0;
					for (note in selectedNotes) //Find boundaries first
					{
						if(note == null || note.isEvent) continue;
	
						var data:Int = columnOf(note.songData);
						if(isFirst || data < movingNotesMinData) movingNotesMinData = data;
						if(data > movingNotesMaxData) movingNotesMaxData = data;
						isFirst = false;
					}

					var diff:Int = nData - movingNotesLastData;
					var maxn:Int = displayColumns - 1;
					movingNotesMinData += diff;
					movingNotesMaxData += diff;
					if(movingNotesMinData < 0)
						diff -= movingNotesMinData;
					else if(movingNotesMaxData > maxn)
						diff -= movingNotesMaxData - maxn;

					for (note in movingNotes)
					{
						if(note == null || note.isEvent) continue; //Events shouldn't change note data as they don't have one

						applyColumn(note, columnOf(note.songData) + diff);
						positionNoteXByData(note);
					}
				}
				movingNotesLastData = nData;

				// Move note strum time
				if(dummyArrow.y != movingNotesLastY)
				{
					var diff:Float = dummyArrow.y - movingNotesLastY;
					var curSecRow:Int = 0;
					for (note in movingNotes) //Try to figure out new strum time for the notes, DEFINITELY INACCURATE WITH BPM CHANGING, ALTHOUGH UNTESTED
					{
						if(note == null) continue;

						note.chartY += diff;
						var row:Float = (note.chartY / GRID_SIZE) * curZoom;
						// (the section the note is on now: the last one that starts before it, never past the song's last one. It went one past,
						// which on the last section is only where the song ends, with no beat: the note stopped moving there)
						curSecRow = 0;
						while(curSecRow + 1 < cachedSectionCrochets.length && cachedSectionRow[curSecRow + 1] <= row)
						{
							curSecRow++;
						}

						note.setStrumTime(Math.max(-5000, note.strumTime + (diff * cachedSectionCrochets[curSecRow] / 4) / GRID_SIZE * curZoom));
						positionNoteYOnTime(note, curSecRow);
						if(note.isEvent) cast (note, EventMetaNote).updateEventText();
					}
					movingNotesLastY = dummyArrow.y;
				}
			}
			else if(gridClick(noteData))
			{
				if(FlxG.keys.pressed.CONTROL && FlxG.mouse.justPressed)
				{
					if(selectedNotes.length > 0)
						moveSelectedNotes(noteData, dummyArrow.y);
					else
						showOutput('You must select notes to move them!', true);
				}
				else if(mouseX >= gridBg.x && mouseX < gridBg.x + gridBg.width)
				{
					var closest:MetaNote = noteUnderMouse(noteData);
					if(closest != null && (!closest.isEvent || !lockedEvents))
					{
						if(FlxG.keys.pressed.SHIFT || holdingAlt) // Select Note/Event
						{
							var sel = selectedNotes.copy();
							if(!selectedNotes.contains(closest))
							{
								selectedNotes.push(closest);
								addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
							}
							else if(!holdingAlt)
							{
								resetSelectedNotes();
								selectedNotes.remove(closest);
								addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
							}
							trace('Notes selected: ' + selectedNotes.length);
						}
						else if(!FlxG.keys.pressed.CONTROL) // Remove Note/Event
						{
							var kind:String = !closest.isEvent ? 'note' : 'event';
							trace('Removed $kind at time: ${closest.strumTime}');
							if(!closest.isEvent)
								notes.remove(closest);
							else
								events.remove(cast (closest, EventMetaNote));

							selectedNotes.remove(closest);
							curRenderedNotes.remove(closest, true);
							behindRenderedNotes.remove(closest, true);
							addUndoAction(DELETE_NOTE, !closest.isEvent ? {notes: [closest]} : {events: [closest]});
						}
						if(selectedNotes.length == 1) onSelectNote();
						forceDataUpdate = true;
					}
					else if(!holdingAlt && mouseY >= shownTop && mouseY < shownBottom) // Add note
					{
						// (on the section the mouse is on, with its own BPM)
						var strumTime:Float = (diffY / GRID_SIZE * (cachedSectionCrochets[mouseSec] / 4) / curZoom) + cachedSectionTimes[mouseSec];
						if(noteData >= 0)
						{
							trace('Added note at time: $strumTime');
							var didAdd:Bool = false;

							// (on an extra character's field: a note of its side, sung by it)
							var field:Int = Math.floor(noteData / GRID_COLUMNS_PER_PLAYER) - GRID_PLAYERS;
							var lane:Int = (field >= 0) ? sideLane(extraColumns[field].side) + noteData % GRID_COLUMNS_PER_PLAYER : noteData;
							var noteSetupData:Array<Dynamic> = [strumTime, lane, 0];
							var typeSelected:String = noteTypes[noteTypeDropDown.selectedIndex].trim();
							if(typeSelected != null && typeSelected.length > 0)
								noteSetupData.push(typeSelected);
							if(field >= 0)
							{
								if(noteSetupData.length < 4) noteSetupData.push('');
								noteSetupData.push(Std.string(extraColumns[field].tag));
							}

							var noteAdded:MetaNote = createNote(noteSetupData);
							for (num in 0...notes.length)
							{
								var note = notes[num];
								if(note.strumTime >= strumTime)
								{
									notes.insert(num, noteAdded);
									didAdd = true;
									break;
								}
							}
							if(!didAdd) notes.push(noteAdded);

							if(!holdingAlt)
								resetSelectedNotes();

							selectedNotes.push(noteAdded);
							addUndoAction(ADD_NOTE, {notes: [noteAdded]});
						}
						else if(!lockedEvents)
						{
							trace('Added event at time: $strumTime');
							var didAdd:Bool = false;

							var eventAdded:EventMetaNote = createEvent([strumTime, [[eventsList[Std.int(Math.max(eventDropDown.selectedIndex, 0))][0], value1InputText.text, value2InputText.text]]]);
							for (num in 0...events.length)
							{
								var event = events[num];
								if(event.strumTime >= strumTime)
								{
									events.insert(num, eventAdded);
									didAdd = true;
									break;
								}
							}
							if(!didAdd) events.push(eventAdded);

							if(!holdingAlt)
								resetSelectedNotes();

							selectedNotes.push(eventAdded);
							addUndoAction(ADD_NOTE, {events: [eventAdded]});
						}
						onSelectNote();
						softReloadNotes();
					}
				}
			}
		}
		else if(!ignoreClickForThisFrame)
		{
			// (next to the grid a drag makes a selection box too, a click lets go of the selection)
			if(FlxG.mouse.justPressed && !selectionBox.visible)
			{
				var nearGrid:Bool = chartMouseX > gridBg.x - GRID_SIZE * 3 && chartMouseX < gridBg.x + gridBg.width + GRID_SIZE * 3;
				if(nearGrid && !FlxG.keys.pressed.CONTROL && !mouseOverBoxes())
				{
					pendingPress = PRESS_OUTSIDE;
					pressPoint.set(FlxG.mouse.gameX, FlxG.mouse.gameY);
				}
				else resetSelectedNotes();
			}
			if(pendingPress != PRESS_NONE)
			{
				if(!FlxG.mouse.pressed)
				{
					if(pendingPress == PRESS_OUTSIDE) resetSelectedNotes();
					pendingPress = PRESS_NONE;
				}
				else if(pressMoved())
				{
					if(pendingPress == PRESS_SELECTED) moveSelectedNotes(pressNoteData, pressDummyY);
					else startSelectionBox(true);
					pendingPress = PRESS_NONE;
				}
			}

			dummyArrow.visible = false;
		}
		ignoreClickForThisFrame = false;

		if(Conductor.songPosition != lastTime || forceDataUpdate)
		{
			var curTime:String = FlxStringUtil.formatTime(Conductor.songPosition / 1000, true);
			var songLength:String = (FlxG.sound.music != null) ? FlxStringUtil.formatTime(FlxG.sound.music.length / 1000, true) : '???';
			var str:String =  '$curTime / $songLength' +
							  '\n\nSection: $curSec' +
							  '\nBeat: $curBeat' +
							  '\nStep: $curStep' +
							  '\n\nBeat Snap: ${curQuant} / 16' +
							  '\nSelected: ${selectedNotes.length}';

			if(str != infoText.text)
			{
				infoText.text = str;
				if(infoText.autoSize) infoText.autoSize = false;
			}

			var vortexPlaying:Bool = (vortexEnabled && FlxG.sound.music != null && FlxG.sound.music.playing);
			var canPlayHitSound:Bool = (FlxG.sound.music != null && FlxG.sound.music.playing && lastTime < Conductor.songPosition);
			var hitSoundPlayer:Bool = (hitsoundPlayerStepper.value > 0);
			var hitSoundOpp:Bool = (hitsoundOpponentStepper.value > 0);
			for (note in curRenderedNotes)
			{
				if(note == null || note.isEvent) continue;

				note.alpha = (note.strumTime >= Conductor.songPosition) ? 1 : 0.6;
				if(Conductor.songPosition > note.strumTime && lastTime <= note.strumTime)
				{
					if(canPlayHitSound)
					{
						if(hitSoundPlayer && note.mustPress)
						{
							FlxG.sound.play(Paths.sound('hitsound'), hitsoundPlayerStepper.value);
							hitSoundPlayer = false;
						}
						else if(hitSoundOpp && !note.mustPress)
						{
							FlxG.sound.play(Paths.sound('hitsound'), hitsoundOpponentStepper.value);
							hitSoundOpp = false;
						}
					}

					if(vortexPlaying)
					{
						var strumNote:StrumNote = strumLineNotes.members[columnOf(note.songData)];
						if(strumNote != null)
						{
							strumNote.playAnim('confirm', true);
							strumNote.resetAnim = Math.max(Conductor.stepCrochet * 1.25, note.sustainLength) / 1000 / playbackRate;
						}
					}
					var extras = getExtras();
					var who = extras.length > 0 ? previewSingers(note) : note.singers;
					var anim = Std.string(backend.ExtraKeys.animShape(note.noteData));
					var duration = (( Conductor.stepCrochet * 3) + note.sustainLength) / 1000 / playbackRate;
					// Every extra gets feedback, even the third and fourth fields without a little singer.
					for(i => extra in extraColumns)
					{
						if(!lilExtraSings(note, extra, who)) continue;
						var line = headAccents[(SHOW_EVENT_COLUMN ? 1 : 0) + GRID_PLAYERS + i];
						if(line != null)
						{
							FlxTween.cancelTweensOf(line.scale);
							line.scale.y = 9;
							FlxTween.tween(line.scale, {y: 3}, 0.15 / playbackRate);
						}
					}
					if (extras.length >= 1 && lilExtraSings(note, extras[0], who))
					{
						lilExtraOpp.animation.play(anim, true);
						lilExtraOppResetAnim = duration;
					}

					if (extras.length >= 2 && lilExtraSings(note, extras[1], who))
					{
						lilExtraBf.animation.play(anim, true);
						lilExtraBfResetAnim = duration;
					}

					if (ExtraCharacter.mainSingsFor(who))
					{
						if (note.mustPress)
						{
							lilBf.animation.play(anim, true);
							lilBfResetAnim = duration;
						}
						else
						{
							lilOpp.animation.play(anim, true);
							lilOppResetAnim = duration;
						}	
					}

				}
			}
			forceDataUpdate = false;
			
			// moved from beatHit()
			if(metronomeStepper.value > 0 && lastBeatHit != curBeat)
				FlxG.sound.play(Paths.sound('Metronome_Tick'), metronomeStepper.value);

			lastBeatHit = curBeat;
		}

		if(selectedNotes.length > 0)
		{
			noteSelectionSine += elapsed;
			var sineValue:Float = 0.75 + Math.cos(Math.PI * noteSelectionSine * (isMovingNotes ? 8 : 2)) / 4;
			//trace(sineValue);

			var qPress = FlxG.keys.justPressed.Q;
			var ePress = FlxG.keys.justPressed.E;
			var addSus = (FlxG.keys.pressed.SHIFT ? 4 : 1) * (Conductor.stepCrochet / 2);
			if(qPress) addSus *= -1;

			if(qPress != ePress && selectedNotes.length != 1)
				susLengthStepper.value += addSus;

			for (note in selectedNotes)
			{
				if(note == null || !note.exists) continue;

				if(!note.isEvent)
				{
					if(qPress != ePress)
					{
						note.setSustainLength(note.sustainLength + addSus, stepCrochetAt(note.strumTime), curZoom);
						if(selectedNotes.length == 1)
							susLengthStepper.value = note.sustainLength;
					}
					note.animation.update(elapsed); //let selected notes be animated for better visibility
				}
				note.colorTransform.redMultiplier = note.colorTransform.greenMultiplier = note.colorTransform.blueMultiplier = sineValue;
			}
		}
		else noteSelectionSine = 0;

		outputTxt.alpha = outputAlpha;
		outputTxt.visible = (outputAlpha > 0);
		FlxG.camera.scroll.y = scrollY;
		if(updateShownSections()) softReloadNotes();
		lastFocus = PsychUIInputText.focusOn;
	}

	function moveSelectedNotes(noteData:Int = 0, lastY:Float) //This turns selected notes into moving notes
	{
		var originalNotes:Array<MetaNote> = [];
		var originalEvents:Array<EventMetaNote> = [];
		var movedNotes:Array<MetaNote> = [];
		var movedEvents:Array<EventMetaNote> = [];
		for (note in selectedNotes)
		{
			if(note == null) continue;

			if(!note.isEvent)
			{
				notes.remove(note);
				var secNum:Int = sectionAtTime(note.strumTime);
				originalNotes.push(note);
				var mov:MetaNote = createNote(makeNoteDataCopy(note.songData, false), secNum); //(data of its own: undoing gives back who sang it, its hold...)
				movingNotes.add(mov);
				movedNotes.push(mov);
			}
			else
			{
				events.remove(cast (note, EventMetaNote));
				originalEvents.push(cast (note, EventMetaNote));
				var mov:EventMetaNote = createEvent(makeNoteDataCopy(note.songData, true));
				movingNotes.add(mov);
				movedEvents.push(mov);
			}
		}
		selectedNotes = movingNotes.members.copy();
		isMovingNotes = true;
		movingNotesLastY = lastY;
		movingNotesLastData = noteData;
		movingNotes.sort(cast PlayState.sortByTime);
		addUndoAction(MOVE_NOTE, {originalNotes: originalNotes, originalEvents: originalEvents, movedNotes: movedNotes, movedEvents: movedEvents});
		softReloadNotes();
	}

	function stopMovingNotes() //This turns moving notes into saved notes
	{
		var pushedNotes:Array<MetaNote> = [];
		var pushedEvents:Array<EventMetaNote> = [];
		movingNotes.forEachAlive(function(note:MetaNote)
		{
			if(!note.isEvent)
			{
				notes.push(note);
				pushedNotes.push(note);
			}
			else
			{
				events.push(cast (note, EventMetaNote));
				pushedEvents.push(cast (note, EventMetaNote));
			}
		});
		notes.sort(PlayState.sortByTime);
		events.sort(PlayState.sortByTime);
		movingNotes.clear();
		isMovingNotes = false;
		softReloadNotes();
	}

	function makeNoteDataCopy(originalData:Array<Dynamic>, isEvent:Bool)
	{
		var dataCopy:Array<Dynamic> = originalData.copy();
		if(isEvent)
		{
			var eventGrp:Array<Array<Dynamic>> = cast dataCopy[1].copy();
			for (num => subEvent in eventGrp)
				eventGrp[num] = subEvent.copy();

			dataCopy[1] = eventGrp;
		}
		return dataCopy;
	}

	function updateScrollY()
	{
		var secStartTime:Null<Float> = cast cachedSectionTimes[curSec];
		var secCrochet:Null<Float> = cast cachedSectionCrochets[curSec];
		var secRows:Null<Float> = cast cachedSectionRow[curSec];
		if(secStartTime == null || secCrochet == null || secRows == null) return;

		scrollY = (((Conductor.songPosition - secStartTime) / secCrochet * GRID_SIZE * 4) + (secRows * GRID_SIZE)) * curZoom - FlxG.height/2;
	}

	/**
	 * Whether the click on the grid is to be done now. A plain left click on nothing, or on a note that's selected, waits: if the
	 * mouse moves while it's held it becomes a selection box or a move of the selected notes, and if it's let go there the click
	 * is done then, as it would have been.
	 */
	function gridClick(noteData:Int):Bool
	{
		if(ignoreClickForThisFrame) return false;

		if(FlxG.mouse.justPressed)
		{
			pendingPress = PRESS_NONE;
			if(FlxG.keys.pressed.CONTROL || FlxG.keys.pressed.SHIFT || FlxG.keys.pressed.ALT) return true;

			var closest:MetaNote = noteUnderMouse(noteData);
			if(closest == null) pendingPress = PRESS_EMPTY;
			else if(selectedNotes.contains(closest) && (!closest.isEvent || !lockedEvents)) pendingPress = PRESS_SELECTED;
			else return true;

			pressPoint.set(FlxG.mouse.gameX, FlxG.mouse.gameY);
			pressNoteData = noteData;
			pressDummyY = dummyArrow.y;
			return false;
		}

		// (one that started next to the grid and came onto it: it's still a selection box, or a click on nothing)
		if(pendingPress == PRESS_OUTSIDE)
		{
			if(!FlxG.mouse.pressed)
			{
				resetSelectedNotes();
				pendingPress = PRESS_NONE;
			}
			else if(pressMoved())
			{
				startSelectionBox(true);
				pendingPress = PRESS_NONE;
			}
			return false;
		}

		if(pendingPress != PRESS_EMPTY && pendingPress != PRESS_SELECTED) return false;
		if(!FlxG.mouse.pressed)
		{
			pendingPress = PRESS_NONE;
			return true;
		}
		if(!pressMoved()) return false;

		if(pendingPress == PRESS_EMPTY) startSelectionBox(true);
		else
		{
			moveSelectedNotes(pressNoteData, pressDummyY);
			showOutput('Moving ${selectedNotes.length} note(s)');
		}
		pendingPress = PRESS_NONE;
		return false;
	}

	// The note (or event) the mouse is on, for a click: of the ones over each other, the one that starts closest to it
	function noteUnderMouse(noteData:Int):MetaNote
	{
		var closeNotes:Array<MetaNote> = clickableNotes().filter(function(note:MetaNote)
		{
			if(note == null) return false;
			var chartY:Float = chartMouseY - note.chartY;
			return ((note.isEvent && noteData < 0) || (!note.isEvent && columnOf(note.songData) == noteData)) && chartY >= 0 && chartY < GRID_SIZE;
		});
		closeNotes.sort(function(a:MetaNote, b:MetaNote) return FlxSort.byValues(FlxSort.DESCENDING, a.chartY, b.chartY));
		return closeNotes[0];
	}

	inline function pressMoved():Bool
		return Math.abs(FlxG.mouse.gameX - pressPoint.x) > DRAG_DISTANCE || Math.abs(FlxG.mouse.gameY - pressPoint.y) > DRAG_DISTANCE;

	function mouseOverBoxes():Bool
	{
		for (box in [mainBox, infoBox, upperBox])
			if(box != null && box.visible && (FlxG.mouse.overlaps(box.bg, camUI) || FlxG.mouse.overlaps(box, camUI)))
				return true;
		return playbar != null && playbar.mouseOver();
	}

	// ------------------------------------------------------------------------------------------
	// The bar at the bottom that works like a music player (V-Slice's "playbar")
	// ------------------------------------------------------------------------------------------

	// what's left over it for the things that were at the bottom of the screen
	static inline final PLAYBAR_SPACE:Int = states.editors.content.ChartPlaybar.BAR_HEIGHT + 10;

	function makePlaybar():Void
	{
		playbar = new states.editors.content.ChartPlaybar();
		playbar.cameras = [camUI];
		for (part in playbar.members) part.cameras = [camUI];

		playbar.getTime = function() return Conductor.songPosition;
		playbar.getLength = function() return (FlxG.sound.music != null) ? FlxG.sound.music.length : 0;
		playbar.isPlaying = function() return FlxG.sound.music != null && FlxG.sound.music.playing;
		playbar.getStatus = function() return {
			beat: curDecBeat,
			step: curStep,
			bpm: Conductor.bpm,
			snap: curQuant,
			difficulty: Difficulty.getString(PlayState.storyDifficulty, false)
		};

		// the song stops while the slider is dragged, and goes on from where it was let go
		playbar.onDragStart = function()
		{
			playbarWasPlaying = FlxG.sound.music != null && FlxG.sound.music.playing;
			if(playbarWasPlaying) setSongPlaying(false);
		};
		playbar.onSeek = playbarSeek;
		playbar.onDragEnd = function()
		{
			if(playbarWasPlaying) setSongPlaying(true);
			playbarWasPlaying = false;
		};
		playbar.onButton = playbarButton;
		add(playbar);
	}

	// Goes to a time of the song (as Conductor.songPosition counts it), on the section it's in
	function playbarSeek(time:Float):Void
	{
		if(FlxG.sound.music == null) return;

		var musicTime:Float = FlxMath.bound(time - Conductor.offset, 0, Math.max(0, FlxG.sound.music.length - 1));
		FlxG.sound.music.time = musicTime;
		vocals.time = opponentVocals.time = musicTime;
		Conductor.songPosition = FlxMath.bound(musicTime + Conductor.offset, 0, Math.max(0, FlxG.sound.music.length - 1));

		var section:Int = 0;
		for (num => sectionTime in cachedSectionTimes)
		{
			if(sectionTime > Conductor.songPosition) break;
			section = num;
		}
		if(section != curSec) loadSection(section);
		forceDataUpdate = true;
		updateScrollY();
	}

	function playbarButton(name:String):Void
	{
		if(FlxG.sound.music == null) return;

		switch(name)
		{
			case 'play':
				setSongPlaying(!FlxG.sound.music.playing);

			case 'start':
				setSongPlaying(false);
				playbarSeek(0);

			case 'end':
				setSongPlaying(false);
				playbarSeek(FlxG.sound.music.length - 1 + Conductor.offset);

			case 'back':
				// to the start of this section, or of the one before if it's right at its start (like a music player's "previous")
				setSongPlaying(false);
				var target:Int = curSec;
				if(Conductor.songPosition - cachedSectionTimes[curSec] < 100) target = curSec - 1;
				target = Std.int(Math.max(0, target));
				playbarSeek(cachedSectionTimes[target] + 0.000001);

			case 'forward':
				setSongPlaying(false);
				var target:Int = Std.int(Math.min(curSec + 1, PlayState.SONG.notes.length - 1));
				if(target != curSec) playbarSeek(cachedSectionTimes[target] + 0.000001);

			case 'snapUp', 'snapDown':
				var index:Int = quantizations.indexOf(curQuant) + (name == 'snapUp' ? 1 : -1);
				curQuant = quantizations[Std.int(FlxMath.bound(index, 0, quantizations.length - 1))];
				forceDataUpdate = true;
		}
	}

	function startSelectionBox(byLeft:Bool):Void
	{
		selectionByLeft = byLeft;
		selectionStart.set(chartMouseX, chartMouseY);
		if(byLeft) selectionStart.set(screenToChartX(pressPoint.x), screenToChartY(pressPoint.y));
		showSelectionBox(true);
		updateSelectionBox();
	}

	function showSelectionBox(show:Bool):Void
	{
		selectionBox.visible = show;
		for (edge in selectionEdges) edge.visible = show;
	}

	// Holding the box against the top or the bottom of the screen goes through the chart, to select more than what's on it
	function autoScrollWhileSelecting(elapsed:Float):Void
	{
		if(FlxG.sound.music == null || FlxG.sound.music.playing) return;

		var edge:Float = 60;
		var push:Float = 0;
		if(FlxG.mouse.gameY < edge) push = -(edge - FlxG.mouse.gameY) / edge;
		else if(FlxG.mouse.gameY > FlxG.height - edge) push = (FlxG.mouse.gameY - (FlxG.height - edge)) / edge;
		if(push == 0) return;

		push = FlxMath.bound(push, -1, 1);
		FlxG.sound.music.time = FlxMath.bound(FlxG.sound.music.time + push * Conductor.crochet * 8 * elapsed / curZoom, 0, FlxG.sound.music.length - 1);
	}

	function updateSelectionBox()
	{
		var startX:Float = chartToScreenX(selectionStart.x);
		var startY:Float = chartToScreenY(selectionStart.y);
		var diffX:Float = FlxG.mouse.gameX - startX;
		var diffY:Float = FlxG.mouse.gameY - startY;
		selectionBox.setPosition(startX, startY);

		if(diffX < 0) //Fixes negative X scale
		{
			diffX = Math.abs(diffX);
			selectionBox.x -= diffX;
		}
		if(diffY < 0) //Fixes negative Y scale
		{
			diffY = Math.abs(diffY);
			selectionBox.y -= diffY;
		}
		selectionBox.scale.set(Math.max(1, diffX), Math.max(1, diffY));
		selectionBox.updateHitbox();

		// its edge
		var boxX:Float = selectionBox.x, boxY:Float = selectionBox.y, boxW:Float = selectionBox.width, boxH:Float = selectionBox.height;
		var sizes:Array<Array<Float>> = [[boxX, boxY, boxW, 1], [boxX, boxY + boxH - 1, boxW, 1], [boxX, boxY, 1, boxH], [boxX + boxW - 1, boxY, 1, boxH]];
		for (i => edge in selectionEdges)
		{
			edge.setPosition(sizes[i][0], sizes[i][1]);
			edge.scale.set(sizes[i][2], sizes[i][3]);
			edge.updateHitbox();
		}
	}

	function showOutput(message:String, isError:Bool = false)
	{
		trace(message);
		outputTxt.text = message;
		outputTxt.y = FlxG.height - outputTxt.height - 30 - PLAYBAR_SPACE;
		outputAlpha = 4;
		if(isError)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
			outputTxt.color = FlxColor.RED;
		}
		else
		{
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
			outputTxt.color = FlxColor.WHITE;
		}
	}

	// Every note and event of the section (not the events while they're locked)
	function selectSection():Void
	{
		var sel = selectedNotes.copy();
		resetSelectedNotes();
		selectedNotes = [for (note in curRenderedNotes.members) if(note != null && !(note.isEvent && lockedEvents)) note];
		addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
		onSelectNote();
		trace('Notes selected: ' + selectedNotes.length);
	}

	function resetSelectedNotes()
	{
		for (note in selectedNotes)
		{
			if(note == null || !note.exists) continue;

			note.colorTransform.redMultiplier = note.colorTransform.greenMultiplier = note.colorTransform.blueMultiplier = 1;
			if(note.animation.curAnim != null) note.animation.curAnim.curFrame = 0;
		}
		selectedNotes = [];
		onSelectNote();
		forceDataUpdate = true;
	}

	function onSelectNote()
	{
		if(selectedNotes.length == 1) //Only one note selected
		{
			var note:MetaNote = selectedNotes[0];
			strumTimeStepper.value = note.strumTime;
			if(!note.isEvent) //Normal note
			{
				susLengthLastVal = susLengthStepper.value = note.sustainLength;
				noteTypeDropDown.selectedIndex = Std.int(Math.max(0, noteTypes.indexOf(note.noteType)));
				sungByDropDown.selectedLabel = switch(note.singers)
				{
					case null: SUNG_DEFAULT;
					case ExtraCharacter.MAIN: SUNG_MAIN;
					case ExtraCharacter.ALL: SUNG_ALL;
					default: note.singers;
				}
			}
			else //Event note
			{
				var eventNote:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
				updateSelectedEventText();
			}
		}
		else if(selectedNotes.length > 1)
		{
			susLengthStepper.min = -susLengthStepper.max;
			susLengthLastVal = susLengthStepper.value = 0;
			strumTimeStepper.value = selectedNotes[0].strumTime;
			noteTypeDropDown.selectedLabel = '';
			sungByDropDown.selectedLabel = '';
			eventDropDown.selectedLabel = '';
			value1InputText.text = '';
			value2InputText.text = '';
		}
		forceDataUpdate = true;
	}

	function updateSelectedEventText()
	{
		if(selectedNotes.length == 1 && selectedNotes[0].isEvent)
		{
			var eventNote:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
			curEventSelected = Std.int(FlxMath.bound(curEventSelected, 0, eventNote.events.length - 1));
			selectedEventText.text = 'Selected Event: ${curEventSelected + 1} / ${eventNote.events.length}';
			selectedEventText.visible = true;
			
			var myEvent:Array<String> = eventNote.events[curEventSelected];
			if(myEvent != null)
			{
				var eventName:String = (myEvent[0] != null) ? myEvent[0] : '';
				eventDropDown.selectedLabel = eventName; //(one that isn't on the list too: a script's of its own, or of another mod)
				for (num => event in eventsList)
				{
					if(event[0] == eventName)
					{
						eventDropDown.selectedIndex = num;
						break;
					}
				}
				if(eventDropDown.selectedIndex < 0) eventDropDown.text = eventName;
				value1InputText.text = (myEvent[1] != null) ? myEvent[1] : '';
				value2InputText.text = (myEvent[2] != null) ? myEvent[2] : '';
			}
		}
		else selectedEventText.visible = false;
	}

	function createGrids()
	{
		var destroyed:Bool = false;
		var stripes:Array<Int> = null;
		if(prevGridBg != null)
		{
			stripes = prevGridBg.stripes;
			remove(prevGridBg);
			remove(gridBg);
			remove(nextGridBg);
			prevGridBg = FlxDestroyUtil.destroy(prevGridBg);
			gridBg = FlxDestroyUtil.destroy(gridBg);
			nextGridBg = FlxDestroyUtil.destroy(nextGridBg);
			destroyed = true;
		}

		var columnCount:Int = displayColumns + (SHOW_EVENT_COLUMN ? 1 : 0);
		gridBg = new ChartingGridSprite(columnCount, gridColors[0], gridColors[1]);
		gridBg.screenCenter(X);

		prevGridBg = new ChartingGridSprite(columnCount, gridColors[0], gridColors[1]);
		nextGridBg = new ChartingGridSprite(columnCount, gridColors[0], gridColors[1]);
		prevGridBg.x = nextGridBg.x = gridBg.x;
		prevGridBg.stripes = nextGridBg.stripes = gridBg.stripes = stripes;
		applyGridLines();
		
		if(destroyed)
		{
			insert(getFirstNull(), prevGridBg);
			insert(getFirstNull(), nextGridBg);
			insert(getFirstNull(), gridBg);
			loadSection();
		}
		else
		{
			add(prevGridBg);
			add(nextGridBg);
			add(gridBg);
		}
	}

	var cachedSectionRow:Array<Int>;
	var cachedSectionTimes:Array<Float>;
	var cachedSectionCrochets:Array<Float>;
	var cachedSectionBPMs:Array<Float>;
	function loadChart(song:SwagSong)
	{
		PlayState.SONG = song;
		StageData.loadDirectory(PlayState.SONG);
		Conductor.bpm = PlayState.SONG.bpm;
	}

	function loadMusic(?killAudio:Bool = false)
	{
		setSongPlaying(false);
		var time:Float = Conductor.songPosition;

		if(killAudio)
		{
			var sndsToKill:Array<String> = [];
			for (key => snd in Paths.currentTrackedSounds)
			{
				//trace(key, snd);
				if(key.contains('/songs/${Paths.formatToSongPath(PlayState.SONG.song)}/') && snd != null)
				{
					sndsToKill.push(key);
					snd.close();
				}
			}

			dropExtraVoices([]);
			for (key in sndsToKill)
			{
				Assets.cache.clear(key);
				Paths.currentTrackedSounds.remove(key);
				Paths.untrackLocal(key);
			}
		}

		try
		{
			FlxG.sound.playMusic(Paths.inst(PlayState.SONG.song), 0);
			FlxG.sound.music.pause();
			FlxG.sound.music.time = time;
			FlxG.sound.music.onComplete = (function() songFinished = true);
		}
		catch(e:Exception)
		{
			FlxG.log.error('Error loading song: $e');
			_cacheSections();
			return;
		}

		@:privateAccess vocals.cleanup(true);
		@:privateAccess opponentVocals.cleanup(true);
		if (PlayState.SONG.needsVoices)
		{
			try
			{
				var playerVocals:Sound = Paths.characterVoices(PlayState.SONG.song, characterData.vocalsP1, false);
				vocals.loadEmbedded(playerVocals != null ? playerVocals : Paths.voices(PlayState.SONG.song));
				vocals.volume = 0;
				vocals.play();
				vocals.pause();
				vocals.time = time;
				
				var oppVocals:Sound = Paths.characterVoices(PlayState.SONG.song, characterData.vocalsP2, true);
				if(oppVocals != null && oppVocals.length > 0)
				{
					opponentVocals.loadEmbedded(oppVocals);
					opponentVocals.volume = 0;
					opponentVocals.play();
					opponentVocals.pause();
					opponentVocals.time = time;
				}
			}
			catch (e:Dynamic) {}
		}
		loadExtraVoices();

		#if DISCORD_ALLOWED
		DiscordClient.changePresence('Chart Editor', 'Song: ' + PlayState.SONG.song);
		#end

		updateAudioVolume();
		setPitch();
		_cacheSections();

		// The notes that are after the audio (the song's file isn't there, or it's another one) are kept, and it's told
		if(FlxG.sound.music != null && lastChartNote >= FlxG.sound.music.length)
		{
			var missing:Bool = false;
			try missing = (Paths.returnSound(Paths.instKey(PlayState.SONG.song), 'songs', true, false) == null) catch(e:Dynamic) {}
			chartWarning = missing ? Language.getPhrase('editor_chart_no_audio', 'The audio of "{1}" was not found: its notes are kept, but the ones after it can\'t be reached.', [PlayState.SONG.song])
				: Language.getPhrase('editor_chart_after_audio', 'This chart has notes after the end of its audio: they are kept, but can\'t be reached.');
		}
	}

	var lastChartNote:Float = 0; //(the time of the chart's last note, as it was when the sections were counted)
	var chartWarning:String = null; //(told on the next frame, over "Opened chart...")

	// The song's audio is read again while its chart is being edited: the sections get the notes as they are now first
	function reloadSongAudio(?killAudio:Bool = false):Void
	{
		updateChartData();
		loadMusic(killAudio);
	}

	// The extra characters' own vocals, as the chart has them now: only the ones that changed are read
	function loadExtraVoices():Void
	{
		var wanted = #if MODS_ALLOWED PolymodCompat.isVSliceChart(PlayState.SONG) ? [] : #end
			ExtraCharacter.voicesOf(PlayState.SONG, [characterData.vocalsP1, characterData.vocalsP2]);
		dropExtraVoices([for (own in wanted) own.tag + '/' + own.key]);
		for (own in wanted)
		{
			if(extraVoices.filter(voice -> voice.tag == own.tag).length > 0) continue;
			var loaded:Sound = null;
			try loaded = Paths.returnSound(own.key, 'songs', true, false) catch(e:Dynamic) {}
			if(loaded == null || loaded.length <= 0) continue;

			var sound:FlxSound = new FlxSound();
			sound.loadEmbedded(loaded, true, false);
			FlxG.sound.list.add(sound);
			extraVoices.push({tag: own.tag, key: own.key, sound: sound});
		}
		updateAudioVolume();
		showExtraVoice();
	}

	function dropExtraVoices(keep:Array<String>):Void
	{
		for (voice in extraVoices.copy())
		{
			if(keep.contains(voice.tag + '/' + voice.key)) continue;
			extraVoices.remove(voice);
			voice.sound.stop();
			FlxG.sound.list.remove(voice.sound, true);
			voice.sound.destroy();
		}
	}

	function extraVoiceOf(tag:String):FlxSound
	{
		for (voice in extraVoices) if(voice.tag == tag) return voice.sound;
		return null;
	}

	function onSongComplete()
	{
		trace('song completed');
		setSongPlaying(false);
		Conductor.songPosition = FlxG.sound.music.time = vocals.time = opponentVocals.time = FlxG.sound.music.length - 1;
		curSec = PlayState.SONG.notes.length - 1;
		forceDataUpdate = true;
	}

	function updateAudioVolume()
	{
		FlxG.sound.music.volume = instVolumeStepper.value;
		vocals.volume = playerVolumeStepper.value;
		opponentVocals.volume = opponentVolumeStepper.value;
		if(instMuteCheckBox.checked) FlxG.sound.music.volume = 0;
		if(playerMuteCheckBox.checked) vocals.volume = 0;
		if(opponentMuteCheckBox.checked) opponentVocals.volume = 0;
		for (voice in extraVoices) voice.sound.volume = extraMuteCheckBox.checked ? 0 : extraVolumeStepper.value;
	}

	var playbackRate:Float = 1;
	function setPitch(?value:Null<Float>)
	{
		#if FLX_PITCH
		if(value == null) value = playbackRate;
		FlxG.sound.music.pitch = value;
		vocals.pitch = value;
		opponentVocals.pitch = value;
		#end
	}

	function setSongPlaying(doPlay:Bool)
	{
		if(FlxG.sound.music == null) return;

		vocals.time = FlxG.sound.music.time;
		opponentVocals.time = FlxG.sound.music.time;

		if(doPlay)
		{
			FlxG.sound.music.play();
			if(FlxG.sound.music.time < vocals.length) vocals.play(true, FlxG.sound.music.time);
			if(FlxG.sound.music.time < opponentVocals.length) opponentVocals.play(true, FlxG.sound.music.time);
			updateAudioVolume();
		}
		else
		{
			FlxG.sound.music.pause();
			vocals.pause();
			opponentVocals.pause();
		}
		for (voice in extraVoices) backend.SoundLoader.followTrack(voice.sound, FlxG.sound.music);

		for (note in strumLineNotes)
		{
			note.alpha = doPlay ? 1 : 0.4;
			if(!doPlay)
			{
				note.playAnim('static');
				note.resetAnim = 0;
			}
		}
	}

	function reloadNotes()
	{
		selectedNotes = [];
		for (note in notes) if(note != null) note.destroy();
		for (event in events) if(event != null) event.destroy();
		notes = [];
		events = [];
		clearUndo();

		for (secNum => section in PlayState.SONG.notes)
			for (note in section.sectionNotes)
				if(note != null)
				{
					// (one that's a hair off its section is still that section's, with its singer. Farther than that it's another section's:
					// its time stays, it's what's heard)
					var time:Float = note[0];
					if(secNum > 0 && time < cachedSectionTimes[secNum] && time >= cachedSectionTimes[secNum] - SECTION_SLACK) note[0] = cachedSectionTimes[secNum];
					else if(time >= cachedSectionTimes[secNum + 1] && time < cachedSectionTimes[secNum + 1] + SECTION_SLACK) note[0] = cachedSectionTimes[secNum + 1] - 0.000001;
					notes.push(createNote(note));
				}

		if(PlayState.SONG.events != null)
			for (event in PlayState.SONG.events)
				if(event != null && Std.isOfType(event[1], Array) && event[1].length > 0)
					events.push(createEvent(event));

		notes.sort(PlayState.sortByTime);
		events.sort(PlayState.sortByTime);

		trace('Note count: ${notes.length}');
		trace('Events count: ${events.length}');
		loadSection();
	}

	function createNote(note:Dynamic, ?secNum:Null<Int> = null)
	{
		if(secNum == null) secNum = sectionAtTime(note[0]);
		var section = PlayState.SONG.notes[secNum];

		var daStrumTime:Float = note[0];
		var daNoteData:Int = Std.int(note[1] % GRID_COLUMNS_PER_PLAYER);
		var gottaHitNote:Bool = (note[1] < GRID_COLUMNS_PER_PLAYER);

		var swagNote:MetaNote = new MetaNote(daStrumTime, daNoteData, note);
		swagNote.mustPress = gottaHitNote;
		swagNote.setSustainLength(note[2], cachedSectionCrochets[secNum] / 4, curZoom, true);
		swagNote.gfNote = (section.gfSection && gottaHitNote == section.mustHitSection);
		swagNote.noteType = note[3];
		swagNote.singers = (note.length > 4 && Std.isOfType(note[4], String)) ? note[4] : null;
		refreshSingerLabel(swagNote);
		swagNote.scrollFactor.x = 0;
		var txt:FlxText = swagNote.findNoteTypeText(swagNote.noteType != null ? noteTypes.indexOf(swagNote.noteType) : 0);
		if(txt != null) txt.visible = showNoteTypeLabels;

		swagNote.updateHitbox();
		if(swagNote.width > swagNote.height)
			swagNote.setGraphicSize(GRID_SIZE);
		else
			swagNote.setGraphicSize(0, GRID_SIZE);

		swagNote.updateHitbox();
		swagNote.active = false;
		positionNoteXByData(swagNote);
		positionNoteYOnTime(swagNote, secNum);
		return swagNote;
	}

	function createEvent(event:Dynamic)
	{
		var daStrumTime:Float = event[0];
		var swagEvent:EventMetaNote = new EventMetaNote(daStrumTime, event);
		swagEvent.x = gridBg.x;
		swagEvent.eventText.x = swagEvent.x - swagEvent.eventText.width - 10;
		swagEvent.scrollFactor.x = 0;
		swagEvent.active = false;

		var secNum:Int = sectionAtTime(daStrumTime);
		positionNoteYOnTime(swagEvent, secNum);
		return swagEvent;
	}

	static inline final SECTION_SLACK:Float = 5;
	static inline final MAX_AFTER_AUDIO:Float = 1000 * 60 * 30;

	// (`notesInTime`: the notes are where the sections being counted say. Not while the BPM is being changed: they move after)
	function _cacheSections(?notesInTime:Bool = true)
	{
		var time:Float = 0;
		var row:Int = 0;
		cachedSectionRow = [];
		cachedSectionTimes = [];
		cachedSectionCrochets = [];
		cachedSectionBPMs = [];

		if(PlayState.SONG == null)
		{
			cachedSectionRow.push(0);
			cachedSectionTimes.push(0);
			cachedSectionCrochets.push(0);
			cachedSectionBPMs.push(0);
			return;
		}

		// Sections go up to the end of the audio, and never fewer than the ones the notes need: with the song's audio missing (or a
		// shorter one) the ones after it were deleted with their notes, and saving lost them
		var lastUsed:Int = -1;
		lastChartNote = 0;
		for (secNum => section in PlayState.SONG.notes)
		{
			if(section.sectionNotes == null) section.sectionNotes = [];
			for (note in section.sectionNotes)
			{
				if(note == null) continue;
				lastUsed = secNum;
				var noteTime:Float = note[0];
				if(noteTime > lastChartNote) lastChartNote = noteTime;
			}
		}
		var end:Float = (FlxG.sound.music != null) ? FlxG.sound.music.length : 0;
		// (a note hours away, a mod's way of hiding it, doesn't get sections up to it)
		if(notesInTime && lastChartNote >= end && lastChartNote < end + MAX_AFTER_AUDIO) end = lastChartNote + 1;

		if(!(PlayState.SONG.bpm > 0)) PlayState.SONG.bpm = 100;
		var bpm:Float = PlayState.SONG.bpm;
		var reachedLimit:Bool = false;
		for (secNum => section in PlayState.SONG.notes)
		{
			var secs:Null<Float> = cast section.sectionBeats;
			if(secs == null || Math.isNaN(secs) || secs <= 0) section.sectionBeats = 4;
	
			if(section.changeBPM && section.bpm > 0) bpm = section.bpm;
			var beat:Float = Conductor.calculateCrochet(bpm);
			//trace(secBPM, beat);
			
			cachedSectionRow.push(row);
			cachedSectionTimes.push(time);
			cachedSectionCrochets.push(beat);
			cachedSectionBPMs.push(bpm);

			var rowRound:Int = Std.int(Math.max(1, Math.round(4 * section.sectionBeats)));
			row += rowRound;
			time += beat * (rowRound / 4);

			if(FlxG.sound.music != null && time >= end && secNum >= lastUsed)
			{
				var lastSectionNum:Int = PlayState.SONG.notes.length - 1;
				if(secNum < lastSectionNum) //Delete extra sections
				{
					while(PlayState.SONG.notes.length - 1 > secNum)
					{
						PlayState.SONG.notes.pop();
					}
	
					trace('breaking at section $secNum');
					reachedLimit = true;
					break;
				}
				else if(secNum == lastSectionNum)
				{
					trace('reached limit at section $secNum');
					reachedLimit = true;
				}
			}
		}

		if(FlxG.sound.music != null && !reachedLimit) //Created sections to fill blank space
		{
			var lastSection = PlayState.SONG.notes[PlayState.SONG.notes.length-1];
			var beat:Float = Conductor.calculateCrochet(bpm);
			var sectionBeats:Float = lastSection != null ? lastSection.sectionBeats : 4;
			var rowRound:Int = Std.int(Math.max(1, Math.round(4 * sectionBeats)));
			var timeAdd:Float = beat * (rowRound / 4);
			var mustHitSec:Bool = lastSection != null ? lastSection.mustHitSection : true;
			var changeBpmSec:Bool = lastSection != null ? lastSection.changeBPM : false;
			var altAnimSec:Bool = lastSection != null ? lastSection.altAnim : false;
			var gfSec:Bool = lastSection != null ? lastSection.gfSection : false;

			while(!reachedLimit)
			{
				var newSection:SwagSection = {
					sectionNotes: [],
					sectionBeats: sectionBeats,
					mustHitSection: mustHitSec,
					bpm: bpm,
					changeBPM: changeBpmSec,
					altAnim: altAnimSec,
					gfSection: gfSec
				};
				if(lastSection != null && lastSection.extraSection != null) newSection.extraSection = lastSection.extraSection;
				PlayState.SONG.notes.push(newSection);

				cachedSectionRow.push(row);
				cachedSectionTimes.push(time);
				cachedSectionCrochets.push(beat);
				cachedSectionBPMs.push(bpm);

				row += rowRound;
				time += timeAdd;

				if(time >= end)
				{
					trace('created sections until ${PlayState.SONG.notes.length-1}');
					reachedLimit = true;
				}
			}
		}
		cachedSectionRow.push(row);
		cachedSectionTimes.push(time);
	}

	var showPreviousSection:Bool = true;
	var showNextSection:Bool = true;

	// Every section on the screen is shown with the current one's colors and takes notes, with a line where each one starts and its
	// number, like Codename Engine's chart editor: notes go on any of them without going to that section first. The grid above
	// the current section (prevGridBg) and the one below it (nextGridBg) are as tall as the sections shown there
	var firstShownSec:Int = -1;
	var lastShownSec:Int = -1;
	var sectionLines:FlxTypedGroup<FlxSprite> = new FlxTypedGroup<FlxSprite>();
	var sectionNumbers:FlxTypedGroup<FlxText> = new FlxTypedGroup<FlxText>();
	var showNoteTypeLabels:Bool = true;
	var forceDataUpdate:Bool = true;
	function loadSection(?sec:Null<Int> = null)
	{
		if(sec != null) curSec = sec;
		curSec = Std.int(FlxMath.bound(curSec, 0, PlayState.SONG.notes.length-1));
		Conductor.bpm = cachedSectionBPMs[curSec];

		gridBg.y = cachedSectionRow[curSec] * GRID_SIZE * curZoom;
		gridBg.rows = 4 * PlayState.SONG.notes[curSec].sectionBeats * curZoom;
		updateShownSections(true);

		softReloadNotes();
		updateHeads();

		var sec = getCurChartSection();
		if(sec != null)
		{
			mustHitCheckBox.checked = sec.mustHitSection;
			gfSectionCheckBox.checked = sec.gfSection;
			showSectionExtra(sec);
			altAnimSectionCheckBox.checked = sec.altAnim;
			changeBpmCheckBox.checked = sec.changeBPM;
			changeBpmStepper.value = Conductor.bpm;
			beatsPerSecStepper.value = sec.sectionBeats;

			strumTimeStepper.step = Conductor.stepCrochet;
			susLengthStepper.step = cachedSectionCrochets[curSec] / 4 / 2;
			susLengthStepper.max = susLengthStepper.step * 128;
			if(selectedNotes.length > 1) susLengthStepper.min = -susLengthStepper.max;
			else susLengthStepper.min = 0;
		}
		prevGridBg.vortexLineEnabled = gridBg.vortexLineEnabled = nextGridBg.vortexLineEnabled = vortexEnabled;
		prevGridBg.vortexLineSpace = gridBg.vortexLineSpace = nextGridBg.vortexLineSpace = GRID_SIZE * 4 * curZoom;
		updateWaveform();
	}

	function softReloadNotes(onlyCurrent:Bool = false)
	{
		if(!onlyCurrent) behindRenderedNotes.clear();
		curRenderedNotes.clear();

		var minTime:Float = getMinNoteTime(curSec);
		var maxTime:Float = getMaxNoteTime(curSec);
		function curSecFilter(note:MetaNote)
		{
			return (note.strumTime >= minTime && note.strumTime < maxTime);
		}

		var firstNote:Bool = false;
		var firstEvent:Bool = false;
		sectionFirstNoteID = 0;
		sectionFirstEventID = 0;
		for (num => note in notes)
		{
			if(note != null && curSecFilter(note))
			{
				if(!firstNote) sectionFirstNoteID = num;
				curRenderedNotes.add(note);
				note.alpha = (note.strumTime >= Conductor.songPosition) ? 1 : 0.6;
				if(note.hasSustain) note.updateSustainToZoom(cachedSectionCrochets[curSec] / 4, curZoom);
			}
		}

		if(SHOW_EVENT_COLUMN)
		{
			for (num => event in events)
			{
				if(event != null && curSecFilter(event))
				{
					if(!firstEvent) sectionFirstEventID = num;
					curRenderedNotes.add(event);
					event.alpha = (event.strumTime >= Conductor.songPosition) ? 1 : 0.6;
					event.eventText.visible = true;
				}
			}
		}

		if(!onlyCurrent && firstShownSec > -1 && (firstShownSec < curSec || lastShownSec > curSec))
		{
			// (the other sections on the screen: shown and edited like the current one)
			var shownMinTime:Float = getMinNoteTime(firstShownSec);
			var shownMaxTime:Float = getMaxNoteTime(lastShownSec);
			function otherSecFilter(note:MetaNote)
			{
				return note != null && note.strumTime >= shownMinTime && note.strumTime < shownMaxTime && !curSecFilter(note);
			}

			for(note in notes.filter(otherSecFilter))
			{
				behindRenderedNotes.add(note);
				note.alpha = (note.strumTime >= Conductor.songPosition) ? 1 : 0.6;
				if(note.hasSustain) note.updateSustainToZoom(cachedSectionCrochets[sectionAtTime(note.strumTime)] / 4, curZoom);
			}

			if(SHOW_EVENT_COLUMN)
			{
				for(event in events.filter(otherSecFilter))
				{
					behindRenderedNotes.add(event);
					event.alpha = (event.strumTime >= Conductor.songPosition) ? 1 : 0.6;
					event.eventText.visible = true;
				}
			}
		}
	}

	// The chart's view (camera.zoom and a move to the sides, see ChartView): where a place of the screen is on the chart and back.
	// The chart's camera is the game's size at (0, 0), its zoom from the middle
	inline function chartMarginX():Float
		return 0.5 * FlxG.width * (chartZoom - 1) / chartZoom + chartPanX;
	inline function chartMarginY():Float
		return 0.5 * FlxG.height * (chartZoom - 1) / chartZoom;
	inline function screenToChartX(x:Float):Float
		return x / chartZoom + chartMarginX() + FlxG.camera.scroll.x;
	inline function screenToChartY(y:Float):Float
		return y / chartZoom + chartMarginY() + FlxG.camera.scroll.y;
	inline function chartToScreenX(x:Float):Float
		return (x - FlxG.camera.scroll.x - chartMarginX()) * chartZoom;
	inline function chartToScreenY(y:Float):Float
		return (y - FlxG.camera.scroll.y - chartMarginY()) * chartZoom;
	var chartMouseX(get, never):Float;
	inline function get_chartMouseX():Float
		return screenToChartX(FlxG.mouse.gameX);
	var chartMouseY(get, never):Float;
	inline function get_chartMouseY():Float
		return screenToChartY(FlxG.mouse.gameY);

	var draggingView:Bool = false;
	var lastDragX:Int = 0;
	var lastDragY:Int = 0;
	function chartViewControls():Void
	{
		if(PsychUIInputText.focusOn != null || subState != null) return;

		// Ctrl + the wheel: zoomed in and out where the mouse is
		if(FlxG.keys.pressed.CONTROL && FlxG.mouse.wheel != 0 && !mouseOverBoxes() && !playbar.mouseOver())
		{
			var before:Float = chartMouseX;
			var zoom:Float = FlxMath.bound(chartZoom * Math.pow(1.1, FlxG.mouse.wheel), CHART_ZOOM_MIN, CHART_ZOOM_MAX);
			if(Math.abs(zoom - 1) < 0.04) zoom = 1;
			chartZoom = zoom;
			chartPanX += before - chartMouseX;
			keepChartInView();
			showViewZoom();
		}
		if(FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.ZERO) resetChartView();

		#if FLX_MOUSE_ADVANCED
		// The middle button held: to the sides it moves the view, up and down it goes through the song, like dragging the chart
		if(FlxG.mouse.justPressedMiddle && !mouseOverBoxes() && !playbar.mouseOver())
		{
			draggingView = true;
			lastDragX = FlxG.mouse.gameX;
			lastDragY = FlxG.mouse.gameY;
		}
		if(draggingView)
		{
			if(!FlxG.mouse.pressedMiddle) draggingView = false;
			else
			{
				var moveX:Int = FlxG.mouse.gameX - lastDragX;
				var moveY:Int = FlxG.mouse.gameY - lastDragY;
				lastDragX = FlxG.mouse.gameX;
				lastDragY = FlxG.mouse.gameY;
				if(moveX != 0)
				{
					chartPanX -= moveX / chartZoom;
					keepChartInView();
				}
				if(moveY != 0 && FlxG.sound.music != null && cachedSectionCrochets != null && curSec < cachedSectionCrochets.length)
				{
					if(FlxG.sound.music.playing) setSongPlaying(false);
					var time:Float = FlxG.sound.music.time - moveY / chartZoom / (GRID_SIZE * 4 * curZoom) * cachedSectionCrochets[curSec];
					FlxG.sound.music.time = FlxMath.bound(time, 0, FlxG.sound.music.length - 1);
				}
			}
		}
		#end
	}

	// The view can't leave the grid: some of it is always on the screen
	function keepChartInView():Void
	{
		if(gridBg == null) return;
		var base:Float = 0.5 * FlxG.width * (chartZoom - 1) / chartZoom;
		var shown:Float = FlxG.width / chartZoom;
		var keep:Float = Math.min(80, gridBg.width / 2);
		chartPanX = FlxMath.bound(chartPanX, gridBg.x + keep - shown - base, gridBg.x + gridBg.width - keep - base);
	}

	function resetChartView():Void
	{
		chartZoom = 1;
		chartPanX = 0;
		showViewZoom();
	}

	function showViewZoom():Void
	{
		outputTxt.text = 'Chart View: ${Math.round(chartZoom * 100)}%';
		outputTxt.y = FlxG.height - outputTxt.height - 30 - PLAYBAR_SPACE;
		outputTxt.color = FlxColor.WHITE;
		outputAlpha = 2;
	}

	override function draw()
	{
		fitBoxToTab();
		applyChartView();
		super.draw();
	}

	// The cameras of the chart and of its fields' icons show the view (the icons stay at the top)
	function applyChartView():Void
	{
		if(camHeads == null) return;
		var camChart:FlxCamera = FlxG.camera;
		if(camChart.zoom != chartZoom) camChart.zoom = chartZoom;
		if(camHeads.zoom != chartZoom) camHeads.zoom = chartZoom;
		ChartView.show(camChart, chartPanX, 0);
		ChartView.show(camHeads, chartPanX, -0.5 * FlxG.height * (chartZoom - 1) / chartZoom);
		if(laneGlow != null)
		{
			// (the glow behind the fields goes from the top to the bottom of the screen at any zoom)
			laneGlow.setGraphicSize(Std.int(laneGlow.width), Std.int(FlxG.height / chartZoom) + 2);
			laneGlow.updateHitbox();
			laneGlow.y = FlxG.height / 2 - laneGlow.height / 2;
		}
	}

	inline function sectionY(sec:Int):Float
		return cachedSectionRow[sec] * GRID_SIZE * curZoom;

	// The section a place of the chart is in (its y on the chart): the last one that starts at it or before it
	function sectionAtY(y:Float):Int
	{
		var row:Float = y / (GRID_SIZE * curZoom);
		var last:Int = PlayState.SONG.notes.length - 1;
		var sec:Int = 0;
		while(sec < last && cachedSectionRow[sec + 1] <= row) sec++;
		return sec;
	}

	// The notes the mouse can click: the current section's and the other ones on the screen
	function clickableNotes():Array<MetaNote>
		return curRenderedNotes.members.concat(behindRenderedNotes.members);

	/**
	 * The sections on the screen: the grids above and below the current one go over them, with a line and the number of each.
	 * True when they changed (the notes have to be shown again).
	 */
	function updateShownSections(force:Bool = false):Bool
	{
		if(gridBg == null || cachedSectionRow == null || PlayState.SONG == null || PlayState.SONG.notes.length < 1) return false;
		var count:Int = PlayState.SONG.notes.length;
		var first:Int = showPreviousSection ? Std.int(Math.min(sectionAtY(screenToChartY(0)), curSec)) : curSec;
		var last:Int = showNextSection ? Std.int(Math.max(sectionAtY(screenToChartY(FlxG.height)), curSec)) : curSec;
		if(!force && first == firstShownSec && last == lastShownSec) return false;
		firstShownSec = first;
		lastShownSec = last;

		prevGridBg.visible = (first < curSec);
		if(prevGridBg.visible)
		{
			prevGridBg.y = sectionY(first);
			prevGridBg.rows = (cachedSectionRow[curSec] - cachedSectionRow[first]) * curZoom;
		}
		nextGridBg.visible = (last > curSec);
		if(nextGridBg.visible)
		{
			nextGridBg.y = sectionY(curSec + 1);
			nextGridBg.rows = (cachedSectionRow[last + 1] - cachedSectionRow[curSec + 1]) * curZoom;
		}

		var top:Float = prevGridBg.visible ? prevGridBg.y : gridBg.y;
		var bottom:Float = nextGridBg.visible ? nextGridBg.y + nextGridBg.height : gridBg.y + gridBg.height;
		eventLockOverlay.y = top;
		eventLockOverlay.scale.y = bottom - top;
		eventLockOverlay.updateHitbox();

		// a line where each section starts (and where the last one shown ends), the current one's two in the accent color
		for (line in sectionLines) line.kill();
		for (number in sectionNumbers) number.kill();
		for (sec in first...(last + 2))
		{
			if(sec >= cachedSectionRow.length) break;
			var current:Bool = (sec == curSec || sec == curSec + 1);
			var line:FlxSprite = sectionLines.recycle(FlxSprite, function() {
				var made:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.WHITE);
				made.scrollFactor.x = 0;
				made.active = false;
				return made;
			});
			line.setGraphicSize(gridBg.width, current ? 3 : 2);
			line.updateHitbox();
			line.x = gridBg.x;
			line.y = sectionY(sec) - line.height / 2;
			line.color = current ? ChartEditorStyle.ACCENT : ChartEditorStyle.MUTED;
			line.alpha = current ? 0.95 : 0.6;

			if(sec >= count) continue;
			var number:FlxText = sectionNumbers.recycle(FlxText, function() {
				var made:FlxText = new FlxText(0, 0, 0, '', 14);
				made.setFormat(Paths.font('vcr.ttf'), 14, FlxColor.WHITE, LEFT, OUTLINE, ChartEditorStyle.INK);
				made.scrollFactor.x = 0;
				made.active = false;
				return made;
			});
			number.text = Std.string(sec);
			number.x = gridBg.x + gridBg.width + 6;
			number.y = sectionY(sec) + 2;
			number.color = (sec == curSec) ? ChartEditorStyle.ACCENT : ChartEditorStyle.MUTED;
		}
		return true;
	}

	function getMinNoteTime(sec:Int)
	{
		var minTime:Float = Math.NEGATIVE_INFINITY;
		if(sec > 0)
			minTime = cachedSectionTimes[sec];
		return minTime;
	}

	function getMaxNoteTime(sec:Int)
	{
		var maxTime:Float = Math.POSITIVE_INFINITY;
		if(sec < cachedSectionTimes.length)
			maxTime = cachedSectionTimes[sec + 1];
		return maxTime;
	}

	function positionNoteXByData(note:MetaNote, ?data:Null<Int> = null)
	{
		if(data == null) data = note.isEvent ? note.songData[1] : columnOf(note.songData);

		var noteX:Float = gridBg.x + (GRID_SIZE - note.width) / 2;
		if(SHOW_EVENT_COLUMN) noteX += GRID_SIZE;

		noteX += GRID_SIZE * data;
		note.x = noteX;
		//trace(gridBg.x, noteX);
	}

	// The section a time is in: the last one that starts before it, or at it. (Counting every section that starts before it, like it
	// was done when moving notes and zooming, gave the one after: on the last section there's none, and dragging a note there closed
	// the game)
	function sectionAtTime(time:Float):Int
	{
		var secNum:Int = 0;
		// (the last time is where the last section ends: what's after it is still that section's)
		for (i in 1...cachedSectionTimes.length - 1)
		{
			if(cachedSectionTimes[i] > time) break;
			secNum++;
		}
		return secNum;
	}

	// How long a step is at a time of the song (each section can have a BPM of its own)
	function stepCrochetAt(time:Float):Float
		return cachedSectionCrochets[sectionAtTime(time)] / 4;

	function positionNoteYOnTime(note:MetaNote, section:Int)
	{
		var time:Float = note.strumTime - cachedSectionTimes[section];
		var noteY:Float = (time / cachedSectionCrochets[section]) * GRID_SIZE * 4 * curZoom;
		noteY += cachedSectionRow[section] * GRID_SIZE * curZoom;
		noteY = Math.max(noteY, -150);
		note.y = noteY + (GRID_SIZE/2 - note.height/2);
		note.chartY = noteY;
		//trace(gridBg.y, noteY);
	}

	var characterData:Dynamic = {};
	function updateJsonData():Void
	{
		for (i in 1...GRID_PLAYERS+1)
		{
			//trace('adding iconP$i');
			var data:CharacterFile = loadCharacterFile(Reflect.field(PlayState.SONG, 'player$i'), i == 1);
			Reflect.setField(characterData, 'iconP$i', data != null && data.healthicon != null ? data.healthicon : 'face');
			Reflect.setField(characterData, 'vocalsP$i', data != null && data.vocals_file != null ? data.vocals_file : '');
			Reflect.setField(characterData, 'colorP$i', healthColorOf(data, ChartEditorStyle.FAINT));
			Reflect.setField(characterData, 'nameP$i', Std.string(Reflect.field(PlayState.SONG, 'player$i')));
		}
	}

	static function healthColorOf(data:CharacterFile, fallback:FlxColor):FlxColor
	{
		if(data == null || data.healthbar_colors == null || data.healthbar_colors.length < 3) return fallback;
		return FlxColor.fromRGB(Std.int(data.healthbar_colors[0]), Std.int(data.healthbar_colors[1]), Std.int(data.healthbar_colors[2]));
	}

	function extraColor(extra:Dynamic):FlxColor
		return healthColorOf(loadCharacterFile(extra.character), ChartEditorStyle.FAINT);

	// A plate over a field of the grid, where its icon goes, with a line of its color at the bottom
	function addHeadPlate(x:Float, width:Float, accent:FlxColor):Void
	{
		var plateWidth:Int = Std.int(Math.max(8, width - 4));
		var plate:FlxSprite = ChartEditorStyle.roundPanel(plateWidth, HEAD_HEIGHT, 10, FlxColor.WHITE);
		plate.setPosition(x + 2, HEAD_TOP);
		plate.color = ChartEditorStyle.PANEL;
		plate.alpha = 0.94;
		plate.scrollFactor.set();
		plate.active = false;
		plate.cameras = [camHeads];
		add(plate);
		headPlates.push(plate);

		var line:FlxSprite = new FlxSprite(x + 10, HEAD_TOP + HEAD_HEIGHT - 7).makeGraphic(1, 1, FlxColor.WHITE);
		line.setGraphicSize(Std.int(Math.max(1, width - 20)), 3);
		line.updateHitbox();
		line.color = accent;
		line.scrollFactor.set();
		line.active = false;
		line.cameras = [camHeads];
		add(line);
		headAccents.push(line);
	}

	static inline final HEAD_TOP:Int = 28;
	static inline final HEAD_HEIGHT:Int = 86;

	// The icons fit on their plates, their names under them
	function fitIconsOnPlates():Void
	{
		var firstX:Float = gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0);
		var fieldWidth:Float = GRID_SIZE * GRID_COLUMNS_PER_PLAYER;
		var size:Int = Std.int(Math.min(56, fieldWidth * 0.8));
		for (num => icon in icons.concat(extraIcons))
		{
			if(icon == null) continue;
			icon.setGraphicSize(0, size);
			icon.updateHitbox();
			icon.x = firstX + fieldWidth * num + fieldWidth / 2 - icon.width / 2;
			icon.y = HEAD_TOP + 6;
		}
		for (num => label in extraLabels)
			if(label != null) label.y = HEAD_TOP + 6 + size;
		if(eventIcon != null) eventIcon.y = HEAD_TOP + 6 + (size - eventIcon.height) / 2;
	}

	// The colors of the plates of the main fields: their characters', the one whose section it is lit
	function updateHeadPlates(mustHitSection:Bool, focused:Int):Void
	{
		fitIconsOnPlates();
		var first:Int = SHOW_EVENT_COLUMN ? 1 : 0;
		for (i in 0...GRID_PLAYERS)
		{
			var plate:FlxSprite = headPlates[first + i];
			var line:FlxSprite = headAccents[first + i];
			if(plate == null || line == null) continue;
			var color:Null<FlxColor> = Reflect.field(characterData, 'colorP${i + 1}');
			line.color = (color != null) ? color : ChartEditorStyle.FAINT;
			var lit:Bool = focused < 0 && (icons.length > 1) && ((i == 0) == mustHitSection);
			plate.color = lit ? ChartEditorStyle.PANEL_LIGHT : ChartEditorStyle.PANEL;
			line.alpha = lit ? 1 : 0.45;
			if(icons[i] != null) icons[i].alpha = lit ? 1 : 0.55;
			var name:FlxText = headNames[i];
			if(name != null)
			{
				var label:String = Reflect.field(characterData, 'nameP${i + 1}');
				if(name.text != label) name.text = (label != null) ? label : '';
				name.color = lit ? ChartEditorStyle.TEXT : ChartEditorStyle.MUTED;
				if(icons[i] != null) name.y = icons[i].y + icons[i].height;
			}
		}
		for(i => icon in extraIcons)
		{
			var at = first + GRID_PLAYERS + i;
			if(headPlates[at] != null) headPlates[at].color = focused == i ? ChartEditorStyle.PANEL_LIGHT : ChartEditorStyle.PANEL;
			if(headAccents[at] != null) headAccents[at].alpha = focused == i ? 1 : 0.45;
			icon.alpha = focused == i ? 1 : 0.65;
			if(extraLabels[i] != null) extraLabels[i].color = focused == i ? ChartEditorStyle.TEXT : ChartEditorStyle.MUTED;
		}
		var lit:HealthIcon = focused >= 0 ? extraIcons[focused] : icons[mustHitSection ? 0 : 1];
		if(lit != null)
		{
			mustHitIndicator.x = lit.x + lit.width / 2;
			mustHitIndicator.y = HEAD_TOP - 12;
		}
	}

	// The lines of the grid in the theme's colors (between the fields, and every beat with the vortex)
	function applyGridLines():Void
	{
		var stripe:FlxColor = (theme == VORTEX) ? ChartEditorStyle.STRIPE : FlxColor.BLACK;
		var beat:FlxColor = (theme == VORTEX) ? ChartEditorStyle.BEAT : 0xFF660000;
		for (grid in [prevGridBg, gridBg, nextGridBg])
			if(grid != null) grid.setLineColors(stripe, beat);
	}
	
	var _lastSec:Int = -1;
	var _lastGfSection:Null<Bool> = null;
	function updateHeads(ignoreCheck:Bool = false):Void
	{
		var curSecData:SwagSection = PlayState.SONG.notes[curSec];
		var isGfSection:Bool = (curSecData != null && curSecData.gfSection == true);
		if(_lastGfSection == isGfSection && _lastSec == curSec && !ignoreCheck) return; //optimization

		for (i in 0...GRID_PLAYERS)
		{
			var icon:HealthIcon = icons[i];
			//trace('changing iconP${icon.ID}');
			var iconName:String = Reflect.field(characterData, 'iconP${icon.ID}');
			icon.changeIcon(iconName);
		}

		if(icons.length > 1)
		{
			var iconP1:HealthIcon = icons[0];
			var iconP2:HealthIcon = icons[1];
			var mustHitSection:Bool = (curSecData != null && curSecData.mustHitSection == true);
			if (isGfSection)
			{
				if (mustHitSection)
					iconP1.changeIcon('gf');
				else
					iconP2.changeIcon('gf');
			}

			fitHeadIcons();
			if(mustHitSection)
				mustHitIndicator.x = iconP1.x + iconP1.width/2;
			else
				mustHitIndicator.x = iconP2.x + iconP2.width/2;
			var focused = !isGfSection && curSecData != null && curSecData.extraSection != null ? extraFieldOf(curSecData.extraSection) : -1;
			updateHeadPlates(mustHitSection, focused);
		}
		_lastGfSection = isGfSection;
		_lastSec = curSec;
	}

	var playbackSlider:PsychUISlider;

	var mouseSnapCheckBox:PsychUICheckBox;
	var ignoreProgressCheckBox:PsychUICheckBox;
	var hitsoundPlayerStepper:PsychUINumericStepper;
	var hitsoundOpponentStepper:PsychUINumericStepper;
	var metronomeStepper:PsychUINumericStepper;

	var instVolumeStepper:PsychUINumericStepper;
	var instMuteCheckBox:PsychUICheckBox;
	var playerVolumeStepper:PsychUINumericStepper;
	var playerMuteCheckBox:PsychUICheckBox;
	var opponentVolumeStepper:PsychUINumericStepper;
	var opponentMuteCheckBox:PsychUICheckBox;
	var extraVolumeStepper:PsychUINumericStepper;
	var extraMuteCheckBox:PsychUICheckBox;
	function addChartingTab()
	{
		var tab_group = mainBox.getTab('Charting').menu;
		var objX = 10;
		var objY = 10;

		var txt = new FlxText(objX, objY, 280, "Any options here won't actually affect gameplay!");
		txt.alignment = CENTER;
		tab_group.add(txt);

		objY += 25;
		playbackSlider = new PsychUISlider(50, objY, function(v:Float) setPitch(playbackRate = v), 1, 0.1, 5.0, 200);
		playbackSlider.label = 'Playback Rate';
		
		objY += 60;
		mouseSnapCheckBox = new PsychUICheckBox(objX, objY, 'Mouse Scroll Snap', 100, function() chartEditorSave.data.mouseScrollSnap = mouseSnapCheckBox.checked);
		mouseSnapCheckBox.checked = chartEditorSave.data.mouseScrollSnap;

		ignoreProgressCheckBox = new PsychUICheckBox(objX + 150, objY, 'Ignore Progress Warnings', 100, function() chartEditorSave.data.ignoreProgressWarns = ignoreProgressCheckBox.checked);
		ignoreProgressCheckBox.checked = chartEditorSave.data.ignoreProgressWarns;

		objY += 50;
		hitsoundPlayerStepper = new PsychUINumericStepper(objX, objY, 0.2, 0, 0, 1, 1);
		hitsoundOpponentStepper = new PsychUINumericStepper(objX + 100, objY, 0.2, 0, 0, 1, 1);
		metronomeStepper = new PsychUINumericStepper(objX + 200, objY, 0.2, 0, 0, 1, 1);

		objY += 50;
		instVolumeStepper = new PsychUINumericStepper(objX, objY, 0.1, 0.6, 0, 1, 1);
		instVolumeStepper.onValueChange = updateAudioVolume;
		playerVolumeStepper = new PsychUINumericStepper(objX + 80, objY, 0.1, 1, 0, 1, 1);
		playerVolumeStepper.onValueChange = updateAudioVolume;
		opponentVolumeStepper = new PsychUINumericStepper(objX + 160, objY, 0.1, 1, 0, 1, 1);
		opponentVolumeStepper.onValueChange = updateAudioVolume;
		extraVolumeStepper = new PsychUINumericStepper(objX + 240, objY, 0.1, 1, 0, 1, 1);
		extraVolumeStepper.onValueChange = updateAudioVolume;

		objY += 25;
		instMuteCheckBox = new PsychUICheckBox(objX, objY, 'Mute', 60, updateAudioVolume);
		playerMuteCheckBox = new PsychUICheckBox(objX + 80, objY, 'Mute', 60, updateAudioVolume);
		opponentMuteCheckBox = new PsychUICheckBox(objX + 160, objY, 'Mute', 60, updateAudioVolume);
		extraMuteCheckBox = new PsychUICheckBox(objX + 240, objY, 'Mute', 60, updateAudioVolume);

		tab_group.add(playbackSlider);
		tab_group.add(mouseSnapCheckBox);
		tab_group.add(ignoreProgressCheckBox);

		tab_group.add(new FlxText(hitsoundPlayerStepper.x, hitsoundPlayerStepper.y - 15, 100, 'Hitsound (Player):'));
		tab_group.add(new FlxText(hitsoundOpponentStepper.x, hitsoundOpponentStepper.y - 15, 100, 'Hitsound (Opp.):'));
		tab_group.add(new FlxText(metronomeStepper.x, metronomeStepper.y - 15, 100, 'Metronome:'));
		tab_group.add(hitsoundPlayerStepper);
		tab_group.add(hitsoundOpponentStepper);
		tab_group.add(metronomeStepper);
		
		tab_group.add(new FlxText(instVolumeStepper.x, instVolumeStepper.y - 15, 100, 'Inst. Volume:'));
		tab_group.add(new FlxText(playerVolumeStepper.x, playerVolumeStepper.y - 15, 100, 'Main Vocals:'));
		tab_group.add(new FlxText(opponentVolumeStepper.x, opponentVolumeStepper.y - 15, 100, 'Opp. Vocals:'));
		tab_group.add(new FlxText(extraVolumeStepper.x, extraVolumeStepper.y - 15, 100, 'Extra Vocals:'));
		tab_group.add(instVolumeStepper);
		tab_group.add(instMuteCheckBox);
		tab_group.add(playerVolumeStepper);
		tab_group.add(playerMuteCheckBox);
		tab_group.add(opponentVolumeStepper);
		tab_group.add(opponentMuteCheckBox);
		tab_group.add(extraVolumeStepper);
		tab_group.add(extraMuteCheckBox);
	}

	var gameOverCharDropDown:PsychUIDropDownMenu;
	var gameOverSndInputText:PsychUIInputText;
	var gameOverLoopInputText:PsychUIInputText;
	var gameOverRetryInputText:PsychUIInputText;
	var noRGBCheckBox:PsychUICheckBox;
	var noteTextureInputText:PsychUIInputText;
	var noteSplashesInputText:PsychUIInputText;
	function addDataTab()
	{
		var tab_group = mainBox.getTab('Data').menu;
		var objX = 10;
		var objY = 25;
		gameOverCharDropDown = new PsychUIDropDownMenu(objX, objY, [''], function(id:Int, character:String)
		{
			PlayState.SONG.gameOverChar = character;
			if(character.length < 1) Reflect.deleteField(PlayState.SONG, 'gameOverChar');
			trace('selected $character');
		});

		objY += 40;
		gameOverSndInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		gameOverSndInputText.onChange = function(old:String, cur:String)
		{
			PlayState.SONG.gameOverSound = cur;
			if(cur.trim().length < 1) Reflect.deleteField(PlayState.SONG, 'gameOverSound');
		}
		objY += 40;
		gameOverLoopInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		gameOverLoopInputText.onChange = function(old:String, cur:String)
		{
			PlayState.SONG.gameOverLoop = cur;
			if(cur.trim().length < 1) Reflect.deleteField(PlayState.SONG, 'gameOverLoop');
		}
		objY += 40;
		gameOverRetryInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		gameOverRetryInputText.onChange = function(old:String, cur:String)
		{
			PlayState.SONG.gameOverEnd = cur;
			if(cur.trim().length < 1) Reflect.deleteField(PlayState.SONG, 'gameOverEnd');
		}

		objY += 35;
		noRGBCheckBox = new PsychUICheckBox(objX, objY, 'Disable Note RGB', 100, updateNotesRGB);
		
		objY += 40;
		noteTextureInputText = new PsychUIInputText(objX, objY, 120, '');
		noteTextureInputText.unfocus = function()
		{
			var changed:Bool = false;
			if(PlayState.SONG.arrowSkin != noteTextureInputText.text) changed = true;
			PlayState.SONG.arrowSkin = noteTextureInputText.text.trim();
			if(PlayState.SONG.arrowSkin.trim().length < 1) PlayState.SONG.arrowSkin = null;

			if(changed)
			{
				var textureLoad:String = 'images/${noteTextureInputText.text}.png';
				if(Paths.fileExists(textureLoad, IMAGE) || noteTextureInputText.text.trim() == '')
				{
					for (note in notes)
					{
						if(note == null) continue;
						note.reloadNote(note.texture);
		
						if(note.width > note.height)
							note.setGraphicSize(GRID_SIZE);
						else
							note.setGraphicSize(0, GRID_SIZE);
		
						note.updateHitbox();
					}
					if(noteTextureInputText.text.trim().length > 0) showOutput('Reloaded notes to: "$textureLoad"');
					else showOutput('Reloaded notes to default texture');
					
				}
				else showOutput('ERROR: "$textureLoad" not found.', true);
			}
		};

		noteSplashesInputText = new PsychUIInputText(objX + 140, objY, 120, '');
		noteSplashesInputText.onChange = function(old:String, cur:String)
		{
			PlayState.SONG.splashSkin = cur;
			if(cur.trim().length < 1) PlayState.SONG.splashSkin = null;
		}
	
		tab_group.add(new FlxText(gameOverCharDropDown.x, gameOverCharDropDown.y - 15, 120, 'Game Over Character:'));
		tab_group.add(new FlxText(gameOverSndInputText.x, gameOverSndInputText.y - 15, 180, 'Game Over Death Sound (sounds/):'));
		tab_group.add(new FlxText(gameOverLoopInputText.x, gameOverLoopInputText.y - 15, 180, 'Game Over Loop Music (music/):'));
		tab_group.add(new FlxText(gameOverRetryInputText.x, gameOverRetryInputText.y - 15, 180, 'Game Over Retry Music (music/):'));
		tab_group.add(gameOverSndInputText);
		tab_group.add(gameOverLoopInputText);
		tab_group.add(gameOverRetryInputText);
		tab_group.add(noRGBCheckBox);

		tab_group.add(new FlxText(noteTextureInputText.x, noteTextureInputText.y - 15, 100, 'Note Texture:'));
		tab_group.add(new FlxText(noteSplashesInputText.x, noteSplashesInputText.y - 15, 120, 'Note Splashes Texture:'));
		tab_group.add(noteTextureInputText);
		tab_group.add(noteSplashesInputText);

		tab_group.add(gameOverCharDropDown); //lowest priority to display properly
	}

	var eventDropDown:PsychUIDropDownMenu;
	var value1InputText:PsychUIInputText;
	var value2InputText:PsychUIInputText;
	var selectedEventText:FlxText;
	var eventDescriptionText:FlxText;

	var eventsList:Array<Array<String>>;
	var curEventSelected:Int = 0;
	function addEventsTab()
	{
		var tab_group = mainBox.getTab('Events').menu;
		var objX = 10;
		var objY = 25;

		eventDropDown = new PsychUIDropDownMenu(objX, objY, [], function(id:Int, character:String)
		{
			var eventSelected:Array<String> = eventsList[id];
			var eventName:String = eventSelected[0];
			var description:String = eventSelected[1];
			eventDescriptionText.text = description;
			if(selectedNotes.length > 1)
			{
				for (note in selectedNotes)
				{
					if(note == null || !note.isEvent) continue;

					var event:EventMetaNote = cast (note, EventMetaNote);
					event.events[event.events.length - 1][0] = eventName;
					event.updateEventText();
				}
			}
			else if(selectedNotes.length == 1 && selectedNotes[0].isEvent)
			{
				var event:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
				event.events[Std.int(FlxMath.bound(curEventSelected, 0, event.events.length - 1))][0] = eventName;
				event.updateEventText();
			}
		});

		function genericEventButton(func:EventMetaNote->Void)
		{
			if(selectedNotes.length == 1)
			{
				if(selectedNotes[0].isEvent)
				{
					var event:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
					func(event);
					updateSelectedEventText();
				}
				else showOutput('Note selected must be an Event!', true);
			}
			else showOutput('You must select a single event to press this button.', true);
		}

		var objX2 = 140;
		var removeButton:PsychUIButton = new PsychUIButton(objX2, objY, '-', function()
		{
			genericEventButton(function(event:EventMetaNote)
			{
				if(event.events.length > 1)
				{
					var selectedEvent = event.events[curEventSelected];
					if(selectedEvent != null)
					{
						event.events.remove(selectedEvent);
						event.updateEventText();
						curEventSelected--;
					}
					else showOutput('No event is selected when you deleted it?? Weird.', true);
				}
				else
				{
					selectedNotes.remove(event);
					events.remove(event);
					curRenderedNotes.remove(event, true);
					behindRenderedNotes.remove(event, true);
					addUndoAction(DELETE_NOTE, {events: [event]});
				}
			});
		}, 20);
		var addButton:PsychUIButton = new PsychUIButton(objX2 + 30, objY, '+', function()
		{
			genericEventButton(function(event:EventMetaNote)
			{
				event.events.push([eventsList[Std.int(Math.max(eventDropDown.selectedIndex, 0))][0], value1InputText.text, value2InputText.text]);
				event.updateEventText();
				curEventSelected++;
			});
		}, 20);
		var leftButton:PsychUIButton = new PsychUIButton(objX2 + 80, objY, '<', function()
		{
			genericEventButton(function(event:EventMetaNote) curEventSelected = FlxMath.wrap(curEventSelected - 1, 0, event.events.length - 1));
		}, 20);
		var rightButton:PsychUIButton = new PsychUIButton(objX2 + 110, objY, '>', function()
		{
			genericEventButton(function(event:EventMetaNote) curEventSelected = FlxMath.wrap(curEventSelected + 1, 0, event.events.length - 1));
		}, 20);
		removeButton.normalStyle.bgColor = FlxColor.RED;
		removeButton.normalStyle.textColor = FlxColor.WHITE;
		addButton.normalStyle.bgColor = FlxColor.GREEN;
		addButton.normalStyle.textColor = FlxColor.WHITE;

		selectedEventText = new FlxText(150, objY + 30, 150, '');
		selectedEventText.visible = false;

		function changeEventsValue(str:String, n:Int)
		{
			if(selectedNotes.length > 1)
			{
				for (note in selectedNotes)
				{
					if(note == null || !note.isEvent) continue;

					var event:EventMetaNote = cast (note, EventMetaNote);
					event.events[event.events.length - 1][n] = str;
					event.updateEventText();
				}
			}
			else if(selectedNotes.length == 1 && selectedNotes[0].isEvent)
			{
				var event:EventMetaNote = cast (selectedNotes[0], EventMetaNote);
				event.events[Std.int(FlxMath.bound(curEventSelected, 0, event.events.length - 1))][n] = str;
				event.updateEventText();
			}
		}

		objY += 70;
		value1InputText = new PsychUIInputText(objX, objY, 120, '', 8);
		value1InputText.onChange = function(old:String, cur:String) changeEventsValue(cur, 1);
		value2InputText = new PsychUIInputText(objX + 150, objY, 120, '', 8);
		value2InputText.onChange = function(old:String, cur:String) changeEventsValue(cur, 2);

		objY += 40;
		eventDescriptionText = new FlxText(objX, objY, 280, defaultEvents[0][1]);

		tab_group.add(new FlxText(eventDropDown.x, eventDropDown.y - 15, 80, 'Event:'));
		tab_group.add(new FlxText(value1InputText.x, value1InputText.y - 15, 80, 'Value 1:'));
		tab_group.add(new FlxText(value2InputText.x, value2InputText.y - 15, 80, 'Value 2:'));

		tab_group.add(removeButton);
		tab_group.add(addButton);
		tab_group.add(leftButton);
		tab_group.add(rightButton);
		tab_group.add(selectedEventText);

		tab_group.add(value1InputText);
		tab_group.add(value2InputText);
		tab_group.add(eventDescriptionText);
		
		tab_group.add(eventDropDown); //lowest priority to display properly
	}

	// Whether a number field still says what it was given (going in and out of one, with nothing written, counts as a change for it:
	// the BPM ones took the undo history away, and rounded a BPM with more decimals than they show)
	function sameValue(stepper:PsychUINumericStepper, value:Float):Bool
		return Math.abs(FlxMath.roundDecimal(FlxMath.bound(value, stepper.min, stepper.max), stepper.decimals) - stepper.value) < 0.0001;

	var susLengthLastVal:Float = 0; //used for multiple notes selected
	var susLengthStepper:PsychUINumericStepper;
	var strumTimeStepper:PsychUINumericStepper;
	var noteTypeDropDown:PsychUIDropDownMenu;
	var noteTypes:Array<String>;
	function addNoteTab()
	{
		var tab_group = mainBox.getTab('Note').menu;
		var objX = 10;
		var objY = 25;

		susLengthStepper = new PsychUINumericStepper(objX, objY, Conductor.stepCrochet / 2, 0, 0, Conductor.stepCrochet * 128, 1, 80);
		susLengthStepper.onValueChange = function()
		{
			var halfStep:Float = (Conductor.stepCrochet / 2);
			trace(halfStep, susLengthStepper.value);
			var val:Float = Math.round(susLengthStepper.value / halfStep) * halfStep;
			susLengthStepper.value = val;
			if(susLengthLastVal != susLengthStepper.value)
			{
				if(selectedNotes.length > 1)
				{
					for (note in selectedNotes)
					{
						if(note == null || note.isEvent) continue;
						note.setSustainLength(note.sustainLength + (susLengthStepper.value - susLengthLastVal), stepCrochetAt(note.strumTime), curZoom);
					}
				}
				else if(selectedNotes.length == 1) selectedNotes[0].setSustainLength(susLengthStepper.value, stepCrochetAt(selectedNotes[0].strumTime), curZoom);
				susLengthLastVal = susLengthStepper.value;
			}
		};

		objY += 40;
		strumTimeStepper = new PsychUINumericStepper(objX, objY, Conductor.stepCrochet, 0, -5000, Math.POSITIVE_INFINITY, 3, 120);
		strumTimeStepper.onValueChange = function()
		{
			if(selectedNotes.length < 1 || sameValue(strumTimeStepper, selectedNotes[0].strumTime)) return;

			var firstTime:Float = selectedNotes[0].strumTime;
			for (note in selectedNotes)
			{
				if(note == null) continue;

				note.setStrumTime(Math.max(-5000, strumTimeStepper.value + (note.strumTime - firstTime)));
				positionNoteYOnTime(note, sectionAtTime(note.strumTime));

				if(note.isEvent)
				{
					cast (note, EventMetaNote).updateEventText();
				}
			}
			notes.sort(PlayState.sortByTime);
			events.sort(PlayState.sortByTime);
			softReloadNotes();
		};
		
		objY += 40;
		noteTypeDropDown = new PsychUIDropDownMenu(objX, objY, [], function(id:Int, changeToType:String)
		{
			var newSelected:Array<MetaNote> = [];
			var typeSelected:String = noteTypes[id].trim();
			for (note in selectedNotes)
			{
				if(note == null || note.isEvent) continue;

				if(typeSelected != null && typeSelected.length > 0)
					note.songData[3] = typeSelected;
				else if(note.songData.length > 4)
					note.songData[3] = ''; //(the 5th value, who sings it, stays where it is)
				else if(note.songData.length > 3)
					note.songData.splice(3, 1);

				var id:Int = notes.indexOf(note);
				if(id > -1)
				{
					notes[id] = createNote(note.songData);
					actionReplaceNotes(note, notes[id]);
					newSelected.push(notes[id]);
					note.destroy();
				}
			}
			selectedNotes = newSelected;
			softReloadNotes();
		}, 150);
		
		tab_group.add(new FlxText(susLengthStepper.x, susLengthStepper.y - 15, 80, 'Sustain length:'));
		tab_group.add(new FlxText(strumTimeStepper.x, strumTimeStepper.y - 15, 100, 'Note Hit time (ms):'));
		// who sings the note, when the song has extra characters (see the Extras tab)
		objY += 40;
		sungByDropDown = new PsychUIDropDownMenu(objX, objY, [SUNG_DEFAULT], function(id:Int, label:String)
		{
			var value:String = switch(label)
			{
				case SUNG_DEFAULT: null;
				case SUNG_MAIN: ExtraCharacter.MAIN;
				case SUNG_ALL: ExtraCharacter.ALL;
				default: label;
			}
			var changed:Int = 0;
			for (note in selectedNotes)
			{
				if(note == null || note.isEvent) continue;
				setNoteSingers(note, value);
				changed++;
			}
			if(changed > 0) showOutput('"$label" sings $changed note(s)');
		}, 150);

		tab_group.add(new FlxText(noteTypeDropDown.x, noteTypeDropDown.y - 15, 80, 'Note Type:'));
		tab_group.add(new FlxText(sungByDropDown.x, sungByDropDown.y - 15, 200, 'Sung by (extra characters):'));
		tab_group.add(susLengthStepper);
		tab_group.add(strumTimeStepper);
		tab_group.add(sungByDropDown);
		tab_group.add(noteTypeDropDown);
	}

	// ------------------------------------------------------------------------------------------
	// Extra characters (Vortex Engine): see objects.ExtraCharacter
	// ------------------------------------------------------------------------------------------

	static inline final SUNG_DEFAULT:String = 'Default';
	static inline final SUNG_MAIN:String = 'Main character only';
	static inline final SUNG_ALL:String = 'Everyone on its side';
	static final SIDE_NAMES:Array<String> = ['Opponent', 'Player', 'Girlfriend'];

	var sungByDropDown:PsychUIDropDownMenu;
	var curExtra(default, set):Int = 0;
	static var keptExtra:Int = 0;
	function set_curExtra(v:Int):Int return keptExtra = curExtra = v;
	var extraSelectDropDown:PsychUIDropDownMenu;
	var extraCharDropDown:PsychUIDropDownMenu;
	var extraSideDropDown:PsychUIDropDownMenu;
	var extraTagInputText:PsychUIInputText;
	var extraXStepper:PsychUINumericStepper;
	var extraYStepper:PsychUINumericStepper;
	var extraSingsAllCheckBox:PsychUICheckBox;
	var extraBehindCheckBox:PsychUICheckBox;
	var extraOwnStrumCheckBox:PsychUICheckBox;
	var extraStrumVisibleCheckBox:PsychUICheckBox;
	var extraStrumAutoCheckBox:PsychUICheckBox;
	var controlAllStrumsCheckBox:PsychUICheckBox;
	var extraStrumXStepper:PsychUINumericStepper;
	var extraStrumYStepper:PsychUINumericStepper;
	var extraRemoveButton:PsychUIButton;
	var extraInfoText:FlxText;
	var extraVoiceText:FlxText; //its own vocals' file, or the names it can have
	var extraFields:Array<FlxSprite> = [];
	// Where it stands is the Stage Editor's. A V-Slice stage has no place to keep it: only there it's still the chart's
	var extraStageButton:PsychUIButton;
	var extraPlaceFields:Array<FlxSprite> = [];
	var extraStrumFields:Array<FlxSprite> = [];

	function getExtras():Array<Dynamic>
	{
		if(PlayState.SONG.vortexCharacters == null) PlayState.SONG.vortexCharacters = [];
		return PlayState.SONG.vortexCharacters;
	}

	// Resolve on playback so editing a section or moving a note never writes an inherited tag into the note itself.
	function previewSingers(note:MetaNote):String
	{
		var section = PlayState.SONG.notes[sectionAtTime(note.strumTime)];
		note.gfNote = note.noteType == 'GF Sing' || ExtraCharacter.hasSinger(note.singers, ExtraCharacter.GIRLFRIEND)
			|| (section != null && section.gfSection == true && note.mustPress == section.mustHitSection && PlayState.SONG.vslice == null);
		if(section == null || section.extraSection == null || !extraTagExists(section.extraSection)) return note.singers;
		return ExtraCharacter.sectionSinger(section, note.mustPress, note.noteType, note.singers);
	}

	function lilExtraSings(note:MetaNote, extra:Dynamic, who:String):Bool
	{
		if(extra == null) return false;
		var side:String = ExtraCharacter.SIDES.contains(extra.side) ? extra.side : 'opponent';
		return ExtraCharacter.singsFor(who, extra.tag, extra.singsAll == true, side == ExtraCharacter.sideOf(note));
	}

	function getCurExtra():Dynamic
	{
		var list:Array<Dynamic> = getExtras();
		return (curExtra >= 0 && curExtra < list.length) ? list[curExtra] : null;
	}

	// Who sings a note: its 5th value (null: the default ones)
	function setNoteSingers(note:MetaNote, value:String):Void
	{
		var data:Array<Dynamic> = note.songData;
		if(value == null || value.length < 1)
		{
			if(data.length > 4 && Std.isOfType(data[4], String)) data.splice(4, data.length - 4);
		}
		else
		{
			while(data.length < 4) data.push(data.length == 2 ? 0 : '');
			data[4] = value;
		}
		note.singers = (value != null && value.length > 0) ? value : null;
		refreshSingerLabel(note);
		if(note.exists && gridBg != null) positionNoteXByData(note);
	}

	// ------------------------------------------------------------------------------------------
	// The fields of the extra characters on the grid (like Codename Engine's strumlines)
	// ------------------------------------------------------------------------------------------

	/** The most extra characters with a field of their own (the columns get smaller with each one). */
	static inline final MAX_EXTRA_FIELDS:Int = 4;
	/** The tab the editor goes back to when it's made again for a new field. */
	public static var reopenTab:String = null;

	/** The extra characters that have a field, in order, after the opponent's. */
	var extraColumns:Array<Dynamic> = [];
	var extraIcons:Array<HealthIcon> = [];
	var extraLabels:Array<FlxText> = [];

	var displayColumns(get, never):Int;
	inline function get_displayColumns():Int return GRID_COLUMNS_PER_PLAYER * (GRID_PLAYERS + extraColumns.length);

	function setupExtraFields():Void
	{
		extraColumns = [];
		var fromVSlice:Bool = (PlayState.SONG == null) #if MODS_ALLOWED || PolymodCompat.isVSliceChart(PlayState.SONG) #end;
		if(!fromVSlice && PlayState.SONG.vortexCharacters != null)
		{
			for (extra in PlayState.SONG.vortexCharacters)
				if(extra != null && extra.tag != null && extraColumns.length < MAX_EXTRA_FIELDS)
					extraColumns.push(extra);
		}

		// smaller columns for more fields, so they all fit
		GRID_SIZE = switch(GRID_PLAYERS + extraColumns.length)
		{
			case 3: 34;
			case 4: 30;
			case 5: 26;
			case 6: 22;
			default: 40;
		}
	}

	// The first lane of a side on the chart: the player's notes are 0-3, the opponent's 4-7 (the girlfriend sings the opponent's)
	inline function sideLane(side:String):Int
		return (side == 'player') ? 0 : GRID_COLUMNS_PER_PLAYER;

	function extraFieldOf(tag:String):Int
	{
		if(tag == null) return -1;
		for (num => extra in extraColumns)
			if(extra.tag == tag) return num;
		return -1;
	}

	/**
	 * The column a note is drawn in: on the field of the extra character that sings it alone, or its lane.
	 */
	function columnOf(data:Array<Dynamic>):Int
	{
		var lane:Int = Std.int(data[1]);
		if(data.length > 4 && Std.isOfType(data[4], String))
		{
			var field:Int = extraFieldOf(data[4]);
			if(field > -1 && Math.floor(lane / GRID_COLUMNS_PER_PLAYER) == Math.floor(sideLane(extraColumns[field].side) / GRID_COLUMNS_PER_PLAYER))
				return (GRID_PLAYERS + field) * GRID_COLUMNS_PER_PLAYER + lane % GRID_COLUMNS_PER_PLAYER;
		}
		return lane;
	}

	// A note put on a column: on an extra's field it's that one's (on its side), off it it's the main ones'
	function applyColumn(note:MetaNote, column:Int):Void
	{
		var field:Int = Math.floor(column / GRID_COLUMNS_PER_PLAYER) - GRID_PLAYERS;
		if(field >= 0 && field < extraColumns.length)
		{
			var extra:Dynamic = extraColumns[field];
			note.changeNoteData(sideLane(extra.side) + column % GRID_COLUMNS_PER_PLAYER);
			setNoteSingers(note, Std.string(extra.tag));
		}
		else
		{
			if(note.singers != null && extraFieldOf(note.singers) > -1) setNoteSingers(note, null);
			note.changeNoteData(column);
		}
	}

	// The name of who sings it shows on a note, unless it's on that one's own field
	function refreshSingerLabel(note:MetaNote):Void
	{
		var onOwnField:Bool = (columnOf(note.songData) >= GRID_PLAYERS * GRID_COLUMNS_PER_PLAYER);
		note.setSingerLabel(onOwnField ? null : note.singers);
	}

	// With the fields of extra characters the columns are narrower: the icons on top of them too, so they don't cover each other
	function fitHeadIcons():Void
	{
		if(extraColumns.length < 1) return;

		var firstX:Float = gridBg.x + (SHOW_EVENT_COLUMN ? GRID_SIZE : 0);
		var fieldWidth:Float = GRID_SIZE * GRID_COLUMNS_PER_PLAYER;
		var all:Array<HealthIcon> = icons.concat(extraIcons);
		for (num => icon in all)
		{
			if(icon == null) continue;
			icon.setGraphicSize(0, Std.int(fieldWidth * 0.8));
			icon.updateHitbox();
			icon.x = firstX + fieldWidth * num + fieldWidth / 2 - icon.width / 2;
		}
		for (num => label in extraLabels)
			label.y = extraIcons[num].y + extraIcons[num].height - 6;
	}

	function extraIconName(extra:Dynamic):String
	{
		var data:CharacterFile = loadCharacterFile(extra.character);
		return (data != null && data.healthicon != null) ? data.healthicon : 'face';
	}

	/**
	 * The editor is made again with the song as it is now: the grid has a field more or less.
	 */
	function rebuildForFields():Void
	{
		updateChartData();
		reopenTab = mainBox.selectedName;
		flixel.addons.transition.FlxTransitionableState.skipNextTransIn = true;
		flixel.addons.transition.FlxTransitionableState.skipNextTransOut = true;
		MusicBeatState.switchState(new ChartingState(false));
	}

	// A tag can occur in duets, section defaults and built-in event parameters too.
	function replaceExtraTag(old:String, replacement:String):Void
	{
		for(section in PlayState.SONG.notes)
			if(section.extraSection == old)
			{
				if(replacement == null) Reflect.deleteField(section, 'extraSection');
				else section.extraSection = replacement;
			}
		for(note in notes)
		{
			if(note == null || note.isEvent || !ExtraCharacter.hasSinger(note.singers, old)) continue;
			var keep:Array<String> = [];
			for(part in note.singers.split(','))
			{
				var name = part.trim() == old ? replacement : part.trim();
				if(name != null && name.length > 0 && !keep.contains(name)) keep.push(name);
			}
			if(keep.length > 0 && keep.filter(n -> n != ExtraCharacter.HIDDEN && n != ExtraCharacter.GIRLFRIEND).length == 0)
				keep.unshift(ExtraCharacter.DEFAULT);
			setNoteSingers(note, keep.join(','));
		}
		if(replacement != null)
			for(event in events)
			{
				if(event == null || event.songData[1] == null) continue;
				var entries:Array<Array<Dynamic>> = event.songData[1];
				for(entry in entries)
				{
					var index = switch(entry[0])
					{
						case 'Change Character', 'Camera Target', 'Character Trail', 'Alt Idle Animation', 'Hey!': 1;
						case 'Play Animation': 2;
						default: -1;
					}
					if(index > 0 && entry[index] == old) entry[index] = replacement;
				}
			}
	}

	function addExtrasTab()
	{
		var tab_group = mainBox.getTab('Extras').menu;
		var objX:Float = 10;
		var objY:Float = 25;

		extraSelectDropDown = new PsychUIDropDownMenu(objX, objY, [''], function(id:Int, label:String)
		{
			curExtra = id;
			refreshExtrasTab();
		}, 120);

		var addButton:PsychUIButton = new PsychUIButton(objX + 130, objY, 'Add', function()
		{
			var list:Array<Dynamic> = getExtras();
			var num:Int = list.length + 1;
			while(extraTagExists('extra$num')) num++;
			var opponent:String = (PlayState.SONG.player2 != null) ? PlayState.SONG.player2 : 'dad';
			if(list.length >= MAX_EXTRA_FIELDS)
			{
				showOutput('A song can have up to $MAX_EXTRA_FIELDS extra characters', true);
				return;
			}
			curExtra = list.length;
			list.push({tag: 'extra$num', character: opponent, side: 'opponent', x: -250, y: 0, singsAll: false, behind: true});
			rebuildForFields();
		}, 55);

		extraRemoveButton = new PsychUIButton(objX + 195, objY, 'Remove', function()
		{
			var extra:Dynamic = getCurExtra();
			if(extra == null) return;

			replaceExtraTag(extra.tag, null);
			getExtras().remove(extra);
			curExtra = Std.int(Math.max(0, curExtra - 1));
			rebuildForFields();
		}, 70);
		extraRemoveButton.normalStyle.bgColor = FlxColor.RED;
		extraRemoveButton.normalStyle.textColor = FlxColor.WHITE;

		objY += 40;
		extraTagInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		extraTagInputText.onChange = function(old:String, cur:String)
		{
			var extra:Dynamic = getCurExtra();
			if(extra == null) return;

			cur = cur.trim();
			if(!ExtraCharacter.validTag(cur) || cur == extra.tag) return;
			if(cur != extra.tag && extraTagExists(cur)) return;

			var oldTag:String = extra.tag;
			extra.tag = cur;
			replaceExtraTag(oldTag, cur);
			var field:Int = extraColumns.indexOf(extra);
			if(field > -1 && field < extraLabels.length) extraLabels[field].text = cur;
			refreshExtraLists();
			updateHeads(true);
			loadExtraVoices();
			updateWaveform();
		};

		extraSideDropDown = new PsychUIDropDownMenu(objX + 140, objY, SIDE_NAMES, function(id:Int, label:String)
		{
			var extra:Dynamic = getCurExtra();
			if(extra == null || extra.side == ExtraCharacter.SIDES[id]) return;

			var tag:String = Std.string(extra.tag);
			var fieldNotes:Array<MetaNote> = [for (note in notes) if(note != null && !note.isEvent && note.singers == tag && columnOf(note.songData) >= GRID_PLAYERS * GRID_COLUMNS_PER_PLAYER) note];
			extra.side = ExtraCharacter.SIDES[id];
			for (note in fieldNotes)
			{
				note.changeNoteData(sideLane(extra.side) + Std.int(note.songData[1]) % GRID_COLUMNS_PER_PLAYER);
				positionNoteXByData(note);
			}
			softReloadNotes();
		}, 120);

		objY += 40;
		extraCharDropDown = new PsychUIDropDownMenu(objX, objY, [''], function(id:Int, character:String)
		{
			var extra:Dynamic = getCurExtra();
			if(extra == null) return;
			extra.character = character;
			var field:Int = extraColumns.indexOf(extra);
			if(field > -1 && field < extraIcons.length)
			{
				extraIcons[field].changeIcon(extraIconName(extra));
				var at = (SHOW_EVENT_COLUMN ? 1 : 0) + GRID_PLAYERS + field;
				if(headAccents[at] != null) headAccents[at].color = extraColor(extra);
				updateHeads(true);
			}
		}, 150);

		objY += 40;
		extraXStepper = new PsychUINumericStepper(objX, objY, 10, 0, -9999, 9999, 0, 80);
		extraXStepper.onValueChange = function()
		{
			var extra:Dynamic = getCurExtra();
			if(extra != null) extra.x = extraXStepper.value;
		};
		extraYStepper = new PsychUINumericStepper(objX + 110, objY, 10, 0, -9999, 9999, 0, 80);
		extraYStepper.onValueChange = function()
		{
			var extra:Dynamic = getCurExtra();
			if(extra != null) extra.y = extraYStepper.value;
		};

		extraBehindCheckBox = new PsychUICheckBox(objX + 220, objY, 'Behind the main character', 85, function()
		{
			var extra:Dynamic = getCurExtra();
			if(extra != null) extra.behind = extraBehindCheckBox.checked;
		});
		extraStageButton = new PsychUIButton(objX, objY - 8, Language.getPhrase('editor_extra_stage', 'Place it in the Stage Editor'), openStageForExtra, 220);

		objY += 25;
		extraSingsAllCheckBox = new PsychUICheckBox(objX, objY, 'Sings every note of its side (duet)', 220, function()
		{
			var extra:Dynamic = getCurExtra();
			if(extra != null) extra.singsAll = extraSingsAllCheckBox.checked;
		});

		// Its notes on the side's receptors (shared), or on receptors of its own: a strumline of its own, like Codename Engine's
		objY += 25;
		extraOwnStrumCheckBox = new PsychUICheckBox(objX, objY, 'Own strumline', 100, function()
		{
			var extra:Dynamic = getCurExtra();
			if(extra == null) return;
			extra.ownStrum = extraOwnStrumCheckBox.checked;
			// (no "strumX"/"strumY": the game places them, side by side with the others. A fixed place went over the main ones)
			refreshExtrasTab();
		});
		// (the whole song's: the player's keys play every strumline of their side together, the extra characters' own ones too. Off:
		// the computer plays the extra characters' ones)
		controlAllStrumsCheckBox = new PsychUICheckBox(objX + 130, objY, 'Player controls all strumlines', 180, function()
		{
			if(controlAllStrumsCheckBox.checked) Reflect.deleteField(PlayState.SONG, 'vortexControlAllStrums');
			else PlayState.SONG.vortexControlAllStrums = false;
		});
		objY += 40;
		extraStrumXStepper = new PsychUINumericStepper(objX, objY, 10, 416, -9999, 9999, 0, 80);
		extraStrumXStepper.onValueChange = function()
		{
			var extra:Dynamic = getCurExtra();
			if(extra != null) extra.strumX = extraStrumXStepper.value;
			if(extra != null && extra.strumY == null) extra.strumY = extraStrumYStepper.value;
			extraStrumAutoCheckBox.checked = false;
		};
		extraStrumYStepper = new PsychUINumericStepper(objX + 110, objY, 10, 50, -9999, 9999, 0, 80);
		extraStrumYStepper.onValueChange = function()
		{
			var extra:Dynamic = getCurExtra();
			if(extra != null) extra.strumY = extraStrumYStepper.value;
			if(extra != null && extra.strumX == null) extra.strumX = extraStrumXStepper.value;
			extraStrumAutoCheckBox.checked = false;
		};
		// (blank "strumX" and "strumY": the game puts them between the opponent's and the player's, all side by side)
		extraStrumAutoCheckBox = new PsychUICheckBox(objX, objY + 25, 'Placed by the game (side by side)', 220, function()
		{
			var extra:Dynamic = getCurExtra();
			if(extra == null) return;
			if(extraStrumAutoCheckBox.checked)
			{
				Reflect.deleteField(extra, 'strumX');
				Reflect.deleteField(extra, 'strumY');
			}
			else
			{
				extra.strumX = extraStrumXStepper.value;
				extra.strumY = extraStrumYStepper.value;
			}
		});
		extraStrumVisibleCheckBox = new PsychUICheckBox(objX + 220, objY, 'Seen', 60, function()
		{
			var extra:Dynamic = getCurExtra();
			if(extra == null) return;
			if(extraStrumVisibleCheckBox.checked) Reflect.deleteField(extra, 'strumVisible');
			else extra.strumVisible = false;
		});

		extraInfoText = new FlxText(objX, extraOwnStrumCheckBox.y + 30, 280, '', 8); //(where the receptors' fields go: only shown without them)

		extraVoiceText = new FlxText(extraCharDropDown.x + 175, extraCharDropDown.y - 15, 150, '', 8);

		var labels:Array<FlxText> = [
			new FlxText(extraSelectDropDown.x, extraSelectDropDown.y - 15, 200, 'Extra character:'),
			new FlxText(extraTagInputText.x, extraTagInputText.y - 15, 130, 'Tag (notes, scripts):'),
			new FlxText(extraSideDropDown.x, extraSideDropDown.y - 15, 120, 'Side:'),
			new FlxText(extraCharDropDown.x, extraCharDropDown.y - 15, 120, 'Character:'),
			new FlxText(extraXStepper.x, extraXStepper.y - 15, 100, Language.getPhrase('editor_extra_x', 'X offset')),
			new FlxText(extraYStepper.x, extraYStepper.y - 15, 100, Language.getPhrase('editor_extra_y', 'Y offset')),
			new FlxText(extraStrumXStepper.x, extraStrumXStepper.y - 15, 110, 'Receptors X (left):'),
			new FlxText(extraStrumYStepper.x, extraStrumYStepper.y - 15, 110, 'Receptors Y (top):')
		];
		for (label in labels) tab_group.add(label);
		tab_group.add(addButton);
		tab_group.add(extraRemoveButton);
		tab_group.add(extraXStepper);
		tab_group.add(extraYStepper);
		tab_group.add(extraSingsAllCheckBox);
		tab_group.add(extraBehindCheckBox);
		tab_group.add(extraStageButton);
		tab_group.add(extraOwnStrumCheckBox);
		tab_group.add(controlAllStrumsCheckBox);
		tab_group.add(extraStrumXStepper);
		tab_group.add(extraStrumYStepper);
		tab_group.add(extraStrumVisibleCheckBox);
		tab_group.add(extraStrumAutoCheckBox);
		tab_group.add(extraInfoText);
		tab_group.add(extraVoiceText);
		tab_group.add(extraTagInputText);
		tab_group.add(extraCharDropDown);
		tab_group.add(extraSideDropDown);
		tab_group.add(extraSelectDropDown);

		// (what's hidden while there are none)
		extraFields = [extraRemoveButton, extraTagInputText, extraSideDropDown, extraCharDropDown,
			extraSingsAllCheckBox, extraOwnStrumCheckBox, controlAllStrumsCheckBox, labels[1], labels[2], labels[3]];
		extraPlaceFields = [extraXStepper, extraYStepper, extraBehindCheckBox, labels[4], labels[5]];
		extraStrumFields = [extraStrumXStepper, extraStrumYStepper, extraStrumVisibleCheckBox, extraStrumAutoCheckBox, labels[6], labels[7]];
	}

	// The song's stage, on its Extras tab, with this character picked. Leaving it comes back here
	function openStageForExtra():Void
	{
		var extra:Dynamic = getCurExtra();
		if(extra == null) return;
		setSongPlaying(false);
		editorMusic.stop();
		updateChartData();
		chartEditorSave.flush();
		StageData.loadDirectory(PlayState.SONG);
		LoadingState.loadAndSwitchState(new StageEditorState(songStage(), null, Std.string(extra.tag)));
	}

	function songStage():String
	{
		if(PlayState.SONG.stage != null && PlayState.SONG.stage.length > 0) return PlayState.SONG.stage;
		return StageData.vanillaSongStage(Paths.formatToSongPath(Song.loadedSongName));
	}

	function extraTagExists(tag:String):Bool
	{
		for (extra in getExtras())
			if(extra != null && extra.tag == tag) return true;
		return false;
	}

	/**
	 * The Extras tab filled with an example character with receptors of its own, only shown (the chart gets nothing): the tutorial
	 * turns it on to show every option when the song has no extra characters, and off when it ends.
	 */
	public var extrasPreview(default, set):Bool = false;
	function set_extrasPreview(value:Bool):Bool
	{
		extrasPreview = value;
		refreshExtrasTab();
		return value;
	}

	// The tab shows the extra character picked on it
	function refreshExtrasTab():Void
	{
		if(extraSelectDropDown == null || PlayState.SONG == null) return;

		var fromVSlice:Bool = #if MODS_ALLOWED PolymodCompat.isVSliceChart(PlayState.SONG) #else false #end;
		var list:Array<Dynamic> = fromVSlice ? [] : getExtras();
		curExtra = Std.int(FlxMath.bound(curExtra, 0, Math.max(0, list.length - 1)));
		refreshExtraLists();

		var extra:Dynamic = fromVSlice ? null : getCurExtra();
		// (the tutorial's example, see `extrasPreview`: what the fields change goes nowhere, they edit the character picked, none)
		var example:Bool = (extra == null && extrasPreview);
		if(example)
		{
			fromVSlice = false;
			extra = {tag: 'example', side: 'player', character: Character.DEFAULT_CHARACTER, ownStrum: true};
			extraSelectDropDown.list = ['example'];
		}
		var has:Bool = (extra != null);
		for (field in extraFields) field.visible = field.active = has;
		var onStage:Bool = !has || StageData.getStageFile(songStage()).vslice == null;
		extraStageButton.visible = extraStageButton.active = has && onStage;
		for (field in extraPlaceFields) field.visible = field.active = has && !onStage;
		// (where its receptors are: only with receptors of its own)
		var ownStrum:Bool = has && extra.ownStrum == true;
		for (field in extraStrumFields) field.visible = field.active = ownStrum;
		extraInfoText.visible = !ownStrum;
		extraSelectDropDown.visible = extraSelectDropDown.active = !fromVSlice;
		// (a list shown that way shows its options too, all of them where they were made: closed again)
		for (field in extraFields.concat([extraSelectDropDown]))
			if(field.visible && Std.isOfType(field, PsychUIDropDownMenu)) cast(field, PsychUIDropDownMenu).showDropDown(false);

		if(fromVSlice)
			extraInfoText.text = "Extra characters are a Vortex Engine feature of Psych charts:\na V-Slice chart is saved back to its own files, which can't have them.";
		else if(!has)
			extraInfoText.text = 'Characters that sing besides the opponent, the player\nand the girlfriend, with no script needed. Press "Add".';
		else
		{
			extraSelectDropDown.selectedIndex = example ? 0 : curExtra;
			extraTagInputText.text = extra.tag;
			extraSideDropDown.selectedIndex = Std.int(Math.max(0, ExtraCharacter.SIDES.indexOf(extra.side)));
			extraCharDropDown.selectedLabel = extra.character;
			extraXStepper.value = (extra.x != null) ? extra.x : 0;
			extraYStepper.value = (extra.y != null) ? extra.y : 0;
			extraSingsAllCheckBox.checked = (extra.singsAll == true);
			extraBehindCheckBox.checked = (extra.behind == true);
			extraOwnStrumCheckBox.checked = ownStrum;
			controlAllStrumsCheckBox.checked = (PlayState.SONG.vortexControlAllStrums != false);
			extraStrumXStepper.value = (extra.strumX != null) ? extra.strumX : 416;
			extraStrumYStepper.value = (extra.strumY != null) ? extra.strumY : 50;
			extraStrumVisibleCheckBox.checked = (extra.strumVisible != false);
			extraStrumAutoCheckBox.checked = (extra.strumX == null);
			extraInfoText.text = 'Who sings each note: Note tab, "Sung by".\nScripts get it by its tag; "Change Character" with\nthe tag changes it. (Vortex Engine only)';
		}
		showExtraVoice();
	}

	function showExtraVoice():Void
	{
		if(extraVoiceText == null) return;
		var fromVSlice:Bool = #if MODS_ALLOWED PolymodCompat.isVSliceChart(PlayState.SONG) #else false #end;
		var extra:Dynamic = fromVSlice ? null : getCurExtra();
		extraVoiceText.visible = (extra != null || (extrasPreview && !fromVSlice));
		if(!extraVoiceText.visible) return;

		for (voice in extraVoices)
			if(extra != null && voice.tag == extra.tag)
			{
				extraVoiceText.text = Language.getPhrase('editor_extra_voice', 'Own vocals:\n{1}', [voice.key.substr(voice.key.lastIndexOf('/') + 1) + '.' + Paths.SOUND_EXT]);
				return;
			}
		var names:Array<String> = ExtraCharacter.voicesNames(extra != null ? Std.string(extra.tag) : null, curExtra + 1);
		extraVoiceText.text = Language.getPhrase('editor_extra_no_voice', 'No vocals of its own.\nIts file would be:\n{1}',
			['Voices-' + names[names.length - 1] + '.' + Paths.SOUND_EXT]);
	}

	// The names on the lists of extra characters: the one to edit, and who can sing a note
	function refreshExtraLists():Void
	{
		var fromVSlice:Bool = #if MODS_ALLOWED PolymodCompat.isVSliceChart(PlayState.SONG) #else false #end;
		var tags:Array<String> = fromVSlice ? [] : [for (extra in getExtras()) if(extra != null) Std.string(extra.tag)];
		if(extraSelectDropDown != null)
		{
			extraSelectDropDown.list = (tags.length > 0) ? tags : [''];
			extraSelectDropDown.selectedIndex = (tags.length > 0) ? curExtra : 0;
		}
		if(sungByDropDown != null) sungByDropDown.list = [SUNG_DEFAULT, SUNG_MAIN, SUNG_ALL].concat(tags);
		if(sectionExtraList != null)
		{
			sectionExtraList.list = [Language.getPhrase('editor_no_extra', 'None')].concat(tags);
			sectionExtraLabel.visible = sectionExtraList.visible = sectionExtraList.active = tags.length > 0;
			showSectionExtra(getCurChartSection());
		}
	}

	var sectionExtraList:PsychUIDropDownMenu;
	var sectionExtraLabel:FlxText;

	function showSectionExtra(section:SwagSection):Void
	{
		if(sectionExtraList == null) return;
		var index = section != null && section.gfSection != true ? sectionExtraList.list.indexOf(section.extraSection, 1) : -1;
		sectionExtraList.selectedIndex = index > 0 ? index : 0;
	}

	function selectSectionExtra(index:Int, tag:String):Void
	{
		var section = getCurChartSection();
		if(section == null) return;
		if(index > 0 && extraTagExists(tag))
		{
			section.extraSection = tag;
			section.gfSection = gfSectionCheckBox.checked = false;
			// (it sings the side the section is on: the camera goes to the side of the extra picked, else an extra next to the
			// player would sing the opponent's notes)
			var extra:Dynamic = getExtras().filter(function(e:Dynamic) return e != null && Std.string(e.tag) == tag)[0];
			var side:String = extra != null && ExtraCharacter.SIDES.contains(extra.side) ? extra.side : 'opponent';
			if(side != 'gf') section.mustHitSection = mustHitCheckBox.checked = (side == 'player');
		}
		else Reflect.deleteField(section, 'extraSection');
		showSectionExtra(section);
		updateHeads(true);
	}

	var mustHitCheckBox:PsychUICheckBox;
	var gfSectionCheckBox:PsychUICheckBox;
	var altAnimSectionCheckBox:PsychUICheckBox;

	var changeBpmCheckBox:PsychUICheckBox;
	var changeBpmStepper:PsychUINumericStepper;
	var beatsPerSecStepper:PsychUINumericStepper;

	function addSectionTab()
	{
		var affectNotes:PsychUICheckBox = null;
		var affectEvents:PsychUICheckBox = null;
		var copyLastSecStepper:PsychUINumericStepper = null;
		var tab_group = mainBox.getTab('Section').menu;
		var objX = 10;
		var objY = 10;
		function copyNotesOnSection(?secOff:Int = 0, ?showMessage:Bool = true) //Used on "Copy Section" and "Copy Last Section" buttons
		{
			var curSectionTime:Null<Float> = cachedSectionTimes[curSec - secOff];
			if(curSectionTime == null)
			{
				//showOutput('ERROR: Unknown section??', true);
				return;
			}

			var nextSectionTime:Null<Float> = cachedSectionTimes[curSec - secOff + 1];
			if(nextSectionTime == null) Math.POSITIVE_INFINITY;

			var notesCopyNum:Int = 0;
			if(affectNotes.checked)
			{
				copiedNotes = [];
				for (note in notes)
				{
					if(note.strumTime >= curSectionTime && note.strumTime < nextSectionTime)
					{
						var dataCopy:Array<Dynamic> = makeNoteDataCopy(note.songData, false);
						dataCopy[0] = note.strumTime - curSectionTime;
						copiedNotes.push(dataCopy);
						notesCopyNum++;
					}
				}
			}

			var eventsCopyNum:Int = 0;
			if(affectEvents.checked)
			{
				copiedEvents = [];
				for (event in events)
				{
					if(event.strumTime >= curSectionTime && event.strumTime < nextSectionTime)
					{
						var dataCopy:Array<Dynamic> = makeNoteDataCopy(event.songData, true);
						dataCopy[0] = event.strumTime - curSectionTime;
						copiedEvents.push(dataCopy);
						eventsCopyNum++;
					}
				}
			}

			if(showMessage)
			{
				if(notesCopyNum == 0 && eventsCopyNum == 0)
				{
					showOutput('Nothing to copy!', true);
					return;
				}

				var str:String = '';
				if(notesCopyNum > 0) str += 'Notes Copied: $notesCopyNum';
				if(eventsCopyNum > 0)
				{
					if(str.length > 0) str += '\n';
					str += 'Events Copied: $eventsCopyNum';
				}
	
				if(str.length > 0) showOutput(str);
			}
		}

		mustHitCheckBox = new PsychUICheckBox(objX, objY, 'Must Hit Sec.', 70, function()
		{
			var sec = getCurChartSection();
			if(sec != null) sec.mustHitSection = mustHitCheckBox.checked;
			updateHeads(true);
		});
		gfSectionCheckBox = new PsychUICheckBox(objX + 100, objY, 'GF Section', 70, function()
		{
			var sec = getCurChartSection();
			if(sec != null)
			{
				sec.gfSection = gfSectionCheckBox.checked;
				if(sec.gfSection) Reflect.deleteField(sec, 'extraSection');
				showSectionExtra(sec);
			}
			updateHeads(true);
		});
		altAnimSectionCheckBox = new PsychUICheckBox(objX + 200, objY, 'Alt Anim', 70, function()
		{
			var sec = getCurChartSection();
			if(sec != null) sec.altAnim = altAnimSectionCheckBox.checked;
		});

		objY += 40;
		changeBpmCheckBox = new PsychUICheckBox(objX, objY, 'Change BPM', 80, function()
		{
			var sec = getCurChartSection();
			if(sec != null)
			{
				var oldTimes:Array<Float> = cachedSectionTimes.copy();
				sec.changeBPM = changeBpmCheckBox.checked;
				if(!Reflect.hasField(sec, 'bpm')) sec.bpm = changeBpmStepper.value;
				adaptNotesToNewTimes(oldTimes);
			}
		});

		objY += 25;
		changeBpmStepper = new PsychUINumericStepper(objX, objY, 1, 0, 1, 400, 3);
		changeBpmStepper.onValueChange = function()
		{
			var sec = getCurChartSection();
			if(sec != null && !sameValue(changeBpmStepper, cachedSectionBPMs[curSec]))
			{
				var oldTimes:Array<Float> = cachedSectionTimes.copy();
				sec.bpm = changeBpmStepper.value;
				sec.changeBPM = true;
				changeBpmCheckBox.checked = true;
				adaptNotesToNewTimes(oldTimes);
			}
		};

		beatsPerSecStepper = new PsychUINumericStepper(objX + 150, objY, 1, 4, 1, 16, 2);
		beatsPerSecStepper.onValueChange = function()
		{
			beatsPerSecStepper.value = Math.round(beatsPerSecStepper.value * 4) / 4;
			var sec = getCurChartSection();
			if(sec != null && !sameValue(beatsPerSecStepper, sec.sectionBeats))
			{
				var oldTimes:Array<Float> = cachedSectionTimes.copy();
				sec.sectionBeats = beatsPerSecStepper.value;
				adaptNotesToNewTimes(oldTimes);
			}
		};

		objY += 40;
		var copyButton:PsychUIButton = new PsychUIButton(objX, objY, 'Copy Section', copyNotesOnSection.bind());
		var pasteButton:PsychUIButton = new PsychUIButton(objX + 100, objY, 'Paste Section', function()
		{
			pasteCopiedNotesToSection(affectNotes.checked, affectEvents.checked);
		});
		var clearButton:PsychUIButton = new PsychUIButton(objX + 200, objY, 'Clear', function()
		{
			var removedNotes:Array<MetaNote> = [];
			var removedEvents:Array<EventMetaNote> = [];
			for (note in curRenderedNotes)
			{
				if(note == null) continue;

				if(!note.isEvent && affectNotes.checked)
				{
					notes.remove(note);
					removedNotes.push(note);
				}
				else if(note.isEvent && affectEvents.checked && !lockedEvents)
				{
					var event:EventMetaNote = cast (note, EventMetaNote);
					events.remove(event);
					removedEvents.push(event);
				}
				else continue;

				selectedNotes.remove(note);
			}
			if(removedNotes.length > 0 || removedEvents.length > 0) addUndoAction(DELETE_NOTE, {notes: removedNotes, events: removedEvents});
			onSelectNote();
			softReloadNotes(true);
		});
		clearButton.normalStyle.bgColor = FlxColor.RED;
		clearButton.normalStyle.textColor = FlxColor.WHITE;

		objY += 25;
		affectNotes = new PsychUICheckBox(objX, objY, 'Notes', 60);
		affectNotes.checked = true;
		affectEvents = new PsychUICheckBox(objX + 100, objY, 'Events', 60);

		objY += 32;
		var copyLastSecButton:PsychUIButton = new PsychUIButton(objX, objY, 'Copy Last Section', function()
		{
			var lastCopiedNotes = copiedNotes;
			var lastCopiedEvents = copiedEvents;
			copyNotesOnSection(Std.int(copyLastSecStepper.value), false);
			pasteCopiedNotesToSection(affectNotes.checked, affectEvents.checked);
			copiedNotes = lastCopiedNotes;
			copiedEvents = lastCopiedEvents;
		});
		copyLastSecButton.resize(80, 26);
		copyLastSecStepper = new PsychUINumericStepper(objX + 110, objY + 2, 1, 1, -999, 999, 0);
		
		objY += 40;
		var swapSectionButton:PsychUIButton = new PsychUIButton(objX, objY, 'Swap Section', function()
		{
			var maxData:Int = GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS;
			for (note in curRenderedNotes)
			{
				if(note != null && !note.isEvent)
				{
					var data:Int = note.songData[1] + GRID_COLUMNS_PER_PLAYER;
					if(data >= maxData) data -= maxData;
					note.changeNoteData(data);
					positionNoteXByData(note);
				}
			}
			softReloadNotes(true);
		});
		var duetSectionButton:PsychUIButton = new PsychUIButton(objX + 100, objY, 'Duet Section', function()
		{
			var side:Int = -1;
			for (note in curRenderedNotes.members)
			{
				if(note == null || note.isEvent) continue;

				//First figure out if there are notes on more than one player's sides to cancel operation early
				if(side > -1)
				{
					if(Math.floor(note.songData[1] / GRID_COLUMNS_PER_PLAYER) != side)
					{
						showOutput('You cannot press this button with notes on more than one side.');
						return;
					}
				}
				else side = Math.floor(note.songData[1] / GRID_COLUMNS_PER_PLAYER);
			}

			var pushedNotes:Array<MetaNote> = [];
			for (note in curRenderedNotes.members)
			{
				if(note == null || note.isEvent) continue;

				for (i in 0...GRID_PLAYERS)
				{
					if(i == side) continue;

					var songDataCopy:Array<Dynamic> = note.songData.copy();
					songDataCopy[1] = note.noteData + i * GRID_COLUMNS_PER_PLAYER;
					var newNote = createNote(songDataCopy);
					notes.push(newNote);
					pushedNotes.push(newNote);
				}
			}
			notes.sort(PlayState.sortByTime);
			softReloadNotes(true);
			
			addUndoAction(ADD_NOTE, {notes: pushedNotes});
		});
		var mirrorNotesButton:PsychUIButton = new PsychUIButton(objX + 200, objY, 'Mirror Notes', function()
		{
			var maxData:Int = GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS;
			for (note in curRenderedNotes)
			{
				if(note == null || note.isEvent) continue;

				var data:Int = Std.int(note.songData[1]);
				note.changeNoteData((Math.floor(data / GRID_COLUMNS_PER_PLAYER) * GRID_COLUMNS_PER_PLAYER) + GRID_COLUMNS_PER_PLAYER - note.noteData - 1);
				positionNoteXByData(note);
			}
			softReloadNotes(true);
		});

		tab_group.add(mustHitCheckBox);
		tab_group.add(gfSectionCheckBox);
		tab_group.add(altAnimSectionCheckBox);

		tab_group.add(new FlxText(beatsPerSecStepper.x, beatsPerSecStepper.y - 15, 100, 'Beats per Section:'));
		tab_group.add(changeBpmCheckBox);
		tab_group.add(changeBpmStepper);
		tab_group.add(beatsPerSecStepper);
		
		tab_group.add(copyButton);
		tab_group.add(pasteButton);
		tab_group.add(clearButton);
		tab_group.add(affectNotes);
		tab_group.add(affectEvents);

		tab_group.add(copyLastSecButton);
		tab_group.add(copyLastSecStepper);

		tab_group.add(swapSectionButton);
		tab_group.add(duetSectionButton);
		tab_group.add(mirrorNotesButton);

		sectionExtraLabel = new FlxText(objX + 205, copyLastSecStepper.y - 16, 115, Language.getPhrase('editor_extra_section', 'Extra Section'));
		sectionExtraList = new PsychUIDropDownMenu(objX + 205, copyLastSecStepper.y, [''], selectSectionExtra, 90);
		tab_group.add(sectionExtraLabel);
		tab_group.add(sectionExtraList);
	}

	function reloadNotesDropdowns()
	{
		// Event drop down
		if(eventDropDown != null)
		{
			eventsList = [];
			var eventFiles:Array<String> = loadFileList('custom_events/', ['.txt']);
			for (file in eventFiles)
			{
				var desc:String = Paths.getTextFromFile('custom_events/$file.txt');
				eventsList.push([file, desc]);
			}

			// (one of the mod's own with the name of one of these takes its place: it's the one that's done)
			var ownNames:Array<String> = [for (event in eventsList) event[0]];
			var at:Int = 0;
			for (event in defaultEvents)
			{
				if(ownNames.contains(event[0])) continue;
				eventsList.insert(at, event);
				at++;
			}
			
			var displayEventsList:Array<String> = [];
			for (id => data in eventsList)
			{
				if(id > 0)
					displayEventsList[id] = '$id. ${data[0]}';
				else
					displayEventsList.push('');
			}

			var lastSelected:String = eventDropDown.selectedLabel;
			eventDropDown.list = displayEventsList;
			eventDropDown.selectedLabel = lastSelected;
		}

		// Note type drop down
		if(noteTypeDropDown != null)
		{
			var exts:Array<String> = ['.txt'];
			#if LUA_ALLOWED exts.push('.lua'); #end
			#if HSCRIPT_ALLOWED exts.push('.hx'); #end
			noteTypes = loadFileList('custom_notetypes/', exts);
			for (id => noteType in Note.defaultNoteTypes)
				if(!noteTypes.contains(noteType))
					noteTypes.insert(id, noteType);

			if(Song.chartPath != null && Song.chartPath.length > 0)
			{
				var parentFolder:String = Song.chartPath.replace('\\', '/');
				parentFolder = parentFolder.substr(0, parentFolder.lastIndexOf('/')+1);
				var notetypeFile:Array<String> = CoolUtil.coolTextFile(parentFolder + 'notetypes.txt');
				if(notetypeFile.length > 0)
				{
					for (ntTyp in notetypeFile)
					{
						var name:String = ntTyp.trim();
						if(!noteTypes.contains(name))
							noteTypes.push(name);
					}
				}
			}
			
			var displayNoteTypes:Array<String> = noteTypes.copy();
			for (id => key in displayNoteTypes)
			{
				if(id == 0) continue;
				displayNoteTypes[id] = '$id. $key';
			}
			
			var lastSelected:String = noteTypeDropDown.selectedLabel;
			noteTypeDropDown.list = displayNoteTypes;
			noteTypeDropDown.selectedLabel = lastSelected;
		}
	}

	function pasteCopiedNotesToSection(?canCopyNotes:Bool = true, ?canCopyEvents:Bool = true, ?showMessage:Bool = true) //Used on "Paste Section" and "Copy Last Section" buttons
	{
		var curSectionTime:Null<Float> = cachedSectionTimes[curSec];
		if(curSectionTime == null)
		{
			showOutput('ERROR: Unknown section??', true);
			return [];
		}

		var pushedNotes:Array<MetaNote> = [];
		var nts:Array<MetaNote> = [];
		var evs:Array<EventMetaNote> = [];
		if(canCopyNotes && copiedNotes.length > 0)
		{
			for (note in copiedNotes)
			{
				if(note == null) continue;
				var dataCopy:Array<Dynamic> = makeNoteDataCopy(note, false);
				dataCopy[0] += curSectionTime;

				var createdNote = createNote(dataCopy);
				notes.push(createdNote);
				pushedNotes.push(createdNote);
				nts.push(createdNote);
			}
			notes.sort(PlayState.sortByTime);
		}

		if(canCopyEvents && copiedEvents.length > 0)
		{
			for (event in copiedEvents)
			{
				if(event == null) continue;
				var dataCopy:Array<Dynamic> = makeNoteDataCopy(event, true);
				dataCopy[0] += curSectionTime;

				var createdEvent = createEvent(dataCopy);
				events.push(createdEvent);
				pushedNotes.push(createdEvent);
				evs.push(createdEvent);
			}
			events.sort(PlayState.sortByTime);
		}
		loadSection();
		
		if(showMessage)
		{
			if(nts.length == 0 && evs.length == 0)
			{
				showOutput('Nothing to paste!', true);
				return [];
			}

			var str:String = '';
			if(nts.length > 0) str += 'Notes Added: ${nts.length}';
			if(evs.length > 0)
			{
				if(str.length > 0) str += '\n';
				str += 'Events Added: ${evs.length}';
			}

			if(str.length > 0) showOutput(str);
		}
		addUndoAction(ADD_NOTE, {notes: nts, events: evs});
		return pushedNotes;
	}

	var songNameInputText:PsychUIInputText;
	var allowVocalsCheckBox:PsychUICheckBox;

	var bpmStepper:PsychUINumericStepper;
	var scrollSpeedStepper:PsychUINumericStepper;
	var audioOffsetStepper:PsychUINumericStepper;

	var stageDropDown:PsychUIDropDownMenu;
	var playerDropDown:PsychUIDropDownMenu;
	var opponentDropDown:PsychUIDropDownMenu;
	var girlfriendDropDown:PsychUIDropDownMenu;
	
	function addSongTab()
	{
		var tab_group = mainBox.getTab('Song').menu;
		var objX = 10;
		var objY = 25;

		songNameInputText = new PsychUIInputText(objX, objY, 100, 'None', 8);
		songNameInputText.onChange = function(old:String, cur:String) PlayState.SONG.song = cur;

		allowVocalsCheckBox = new PsychUICheckBox(objX, objY + 20, 'Allow Vocals', 80, function()
		{
			PlayState.SONG.needsVoices = allowVocalsCheckBox.checked;
			reloadSongAudio();
		});
		var reloadAudioButton:PsychUIButton = new PsychUIButton(objX + 120, objY, 'Reload Audio', function() reloadSongAudio(true), 80);
		var reloadChartButton = new PsychUIButton(objX + 205, objY, 'Reload Chart', onReloadChart, 80);


		#if mac
		var reloadJsonButton:PsychUIButton = new PsychUIButton(objX + 205, objY + 22, 'Reload JSON', function()
		{
			var cur = Paths.formatToSongPath(songNameInputText.text);
			var curdiff = Highscore.formatSong(cur, PlayState.storyDifficulty);
			var diff = false;
			var loadedChart:SwagSong = try {
				diff = true;
				Song.getChart(curdiff, cur);
			} catch (e) {
				diff = false;
				Song.getChart(cur, cur);
			}
			if(loadedChart == null || !Reflect.hasField(loadedChart, 'song')) //Check if chart is ACTUALLY a chart and valid
			{
				showOutput('Error: File loaded is not a Psych Engine/FNF 0.2.x.x chart.', true);
				return;
			}

			var func:Void->Void = function()
			{
				loadChart(loadedChart);
				Song.chartPath = diff ? curdiff : cur;
				reloadNotesDropdowns();
				prepareReload();
				showOutput('Opened chart "${diff ? curdiff : cur}" successfully!');
			}
					
			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
			else func();
		}, 80);
		#end

		objY += 65;
		//(x:Float = 0, y:Float = 0, step:Float = 1, defValue:Float = 0, min:Float = -999, max:Float = 999, decimals:Int = 0, ?wid:Int = 60, ?isPercent:Bool = false)
		bpmStepper = new PsychUINumericStepper(objX, objY, 1, 1, 1, 400, 3);
		bpmStepper.onValueChange = function()
		{
			if(sameValue(bpmStepper, PlayState.SONG.bpm)) return;
			var oldTimes:Array<Float> = cachedSectionTimes.copy();
			PlayState.SONG.bpm = bpmStepper.value;
			adaptNotesToNewTimes(oldTimes);
		};

		scrollSpeedStepper = new PsychUINumericStepper(objX + 90, objY, 0.1, 1, 0.1, 10, 2);
		scrollSpeedStepper.onValueChange = function() if(!sameValue(scrollSpeedStepper, PlayState.SONG.speed)) PlayState.SONG.speed = scrollSpeedStepper.value;

		audioOffsetStepper = new PsychUINumericStepper(objX + 180, objY, 1, 0, -500, 500, 0);
		audioOffsetStepper.onValueChange = function()
		{
			PlayState.SONG.offset = audioOffsetStepper.value;
			Conductor.offset = audioOffsetStepper.value;
			updateWaveform();
		};

		tab_group.add(new FlxText(songNameInputText.x, songNameInputText.y - 15, 80, 'Song Name:'));
		tab_group.add(songNameInputText);
		tab_group.add(allowVocalsCheckBox);
		tab_group.add(reloadAudioButton);
		tab_group.add(reloadChartButton);
		#if mac
		tab_group.add(reloadJsonButton);
		#end

		// Find characters
		var characters:Array<String> = [];
		//
		
		objY += 40;
		playerDropDown = new PsychUIDropDownMenu(objX, objY, [''], function(id:Int, character:String)
		{
			PlayState.SONG.player1 = character;
			updateJsonData();
			updateHeads(true);
			reloadSongAudio();
			trace('selected $character');
		});
		stageDropDown = new PsychUIDropDownMenu(objX + 140, objY, [''], function(id:Int, stage:String)
		{
			PlayState.SONG.stage = stage;
			StageData.loadDirectory(PlayState.SONG);
			trace('selected $stage');
			refreshExtrasTab(); //(where an extra character is placed depends on the stage)
		});
		
		opponentDropDown = new PsychUIDropDownMenu(objX, objY + 40, [''], function(id:Int, character:String)
		{
			PlayState.SONG.player2 = character;
			updateJsonData();
			updateHeads(true);
			reloadSongAudio();
			trace('selected $character');
		});
		
		girlfriendDropDown = new PsychUIDropDownMenu(objX, objY + 80, [''], function(id:Int, character:String)
		{
			PlayState.SONG.gfVersion = character;
			trace('selected $character');
		});
		
		tab_group.add(new FlxText(bpmStepper.x, bpmStepper.y - 15, 50, 'BPM:'));
		tab_group.add(new FlxText(scrollSpeedStepper.x, scrollSpeedStepper.y - 15, 80, 'Scroll Speed:'));
		tab_group.add(new FlxText(audioOffsetStepper.x, audioOffsetStepper.y - 15, 100, 'Audio Offset (ms):'));
		tab_group.add(bpmStepper);
		tab_group.add(scrollSpeedStepper);
		tab_group.add(audioOffsetStepper);

		//dropdowns
		tab_group.add(new FlxText(stageDropDown.x, stageDropDown.y - 15, 80, 'Stage:'));
		tab_group.add(new FlxText(playerDropDown.x, playerDropDown.y - 15, 80, 'Player:'));
		tab_group.add(new FlxText(opponentDropDown.x, opponentDropDown.y - 15, 80, 'Opponent:'));
		tab_group.add(new FlxText(girlfriendDropDown.x, girlfriendDropDown.y - 15, 80, 'Girlfriend:'));
		// arrows per side (Shaggy's 6 and 9 key songs...): the notes keep their side and their column, as far as there are columns
		keyCountStepper = new PsychUINumericStepper(objX + 140, objY + 80, 1, GRID_COLUMNS_PER_PLAYER, backend.ExtraKeys.MIN, backend.ExtraKeys.MAX, 0);
		keyCountStepper.onValueChange = function()
		{
			var count:Int = Std.int(keyCountStepper.value);
			if(count == GRID_COLUMNS_PER_PLAYER) return;
			updateChartData();
			var old:Int = GRID_COLUMNS_PER_PLAYER;
			for (section in PlayState.SONG.notes)
			{
				for (note in section.sectionNotes)
				{
					var data:Int = Std.int(note[1]);
					if(data < 0 || data >= old * 2) continue; //(events, and the fields of extra characters)
					var side:Int = Math.floor(data / old);
					var column:Int = Std.int(Math.min(data % old, count - 1));
					note[1] = side * count + column;
				}
			}
			Reflect.setField(PlayState.SONG, 'keyCount', count);
			if(Reflect.hasField(PlayState.SONG, 'mania')) Reflect.deleteField(PlayState.SONG, 'mania');
			reopenTab = mainBox.selectedName;
			flixel.addons.transition.FlxTransitionableState.skipNextTransIn = true;
			flixel.addons.transition.FlxTransitionableState.skipNextTransOut = true;
			MusicBeatState.switchState(new ChartingState(false));
		};
		tab_group.add(new FlxText(keyCountStepper.x, keyCountStepper.y - 15, 120, 'Arrows per side:'));
		tab_group.add(keyCountStepper);

		tab_group.add(stageDropDown);
		tab_group.add(girlfriendDropDown);
		tab_group.add(opponentDropDown);
		tab_group.add(playerDropDown);
	}
	var keyCountStepper:PsychUINumericStepper;

	function onReloadChart():Void
	{
		var func:Void->Void = function()
			{
				// the ones from a V-Slice song are read from its files again
				#if MODS_ALLOWED
				if(PolymodCompat.isVSliceChart(PlayState.SONG))
				{
					var reloadedChart:SwagSong = null;
					try
					{
						reloadedChart = PolymodCompat.reloadChart(PlayState.SONG);
					}
					catch(e:Exception)
					{
						trace(e.stack);
					}

					if(reloadedChart == null)
					{
						showOutput('Error: The V-Slice song this chart came from could not be read again!', true);
						return;
					}

					loadChart(reloadedChart);
					reloadNotesDropdowns();
					prepareReload();
					showOutput('Chart reloaded successfully from the V-Slice files!');
					return;
				}
				#end

				if(Song.chartPath == null)
				{
					showOutput('You must save/load a Chart first to Reload it!', true);
					return;
				}
	
				if(FileSystem.exists(Song.chartPath))
				{
					try
					{
						var reloadedChart:SwagSong = Song.parseJSON(File.getContent(Song.chartPath), null, 'psych_v1', Song.chartPath);
						if(reloadedChart == null || reloadedChart.notes == null)
						{
							showOutput('Error: File loaded is not a Psych Engine/FNF 0.2.x.x chart.', true);
							return;
						}
						loadChart(reloadedChart);
						reloadNotesDropdowns();
						prepareReload();
						showOutput('Chart reloaded successfully!');
					}
					catch(e:Exception)
					{
						showOutput('Error: ${e.message}', true);
						trace(e.stack);
					}
				}
				else showOutput('You must save/load a Chart first to Reload it!', true);
			}

			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress will be lost', func));
			else func();
	}

	function addFileTab()
	{
		var tab = upperBox.getTab('File');
		var tab_group = tab.menu;
		var btnX = tab.x - upperBox.x;
		var btnY = 1;
		var btnWid = Std.int(Math.max(tab.width, 210)); //(wider than its tab: "Open Codename Engine Chart..." and "Preview as Opponent" fit)

		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  New', function()
		{
			var func:Void->Void = function()
			{
				openNewChart();
				reloadNotesDropdowns();
				prepareReload();
			}

			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Are you sure you want to start over?', func));
			else func();
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Open Chart...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open(function()
			{
				try
				{
					var filePath:String = fileDialog.path.replace('\\', '/');
					var loadedChart:SwagSong = Song.parseJSON(fileDialog.data, filePath.substr(filePath.lastIndexOf('/')), 'psych_v1', filePath);
					var fromCodename:Bool = backend.CodenameChart.lastWasCodename;
					if(loadedChart == null || !Reflect.hasField(loadedChart, 'song') || loadedChart.notes == null) //Check if chart is ACTUALLY a chart and valid
					{
						showOutput('Error: File loaded is not a Psych Engine/FNF 0.2.x.x chart.', true);
						return;
					}

					var func:Void->Void = function()
					{
						loadChart(loadedChart);
						Song.chartPath = fileDialog.path;
						if(fromCodename) Song.chartPath = null; //(saving asks where: not over the Codename file)
						codenameSaveName = fromCodename ? codenameNameFor(loadedChart.song, fileDialog.path) : null;
						reloadNotesDropdowns();
						prepareReload();
						showOutput(fromCodename ? 'Opened the Codename Engine chart "${fileDialog.path}": saving makes a Psych chart (it asks where)'
							: 'Opened chart "${Song.chartPath}" successfully!');
					}
					
					if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
					else func();
				}
				catch(e:Exception)
				{
					showOutput('Error: ${e.message}', true);
					trace(e.stack);
				}
			});
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		// A Codename Engine chart ("songs/<song>/charts/<difficulty>.json"), turned into a Psych one with its strumlines as fields of
		// their own; "Save" then suggests "<song>-<difficulty>.json"
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Open Codename Engine Chart...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open(function()
			{
				try
				{
					var filePath:String = fileDialog.path.replace('\\', '/');
					var loadedChart:SwagSong = Song.parseJSON(fileDialog.data, filePath.substr(filePath.lastIndexOf('/')), 'psych_v1', filePath);
					if(loadedChart == null || !backend.CodenameChart.lastWasCodename)
					{
						showOutput('Error: that is not a Codename Engine chart (a Psych one opens with "Open Chart...").', true);
						return;
					}

					var func:Void->Void = function()
					{
						loadChart(loadedChart);
						Song.chartPath = null; //(saving asks where: not over the Codename file)
						codenameSaveName = codenameNameFor(loadedChart.song, filePath);
						reloadNotesDropdowns();
						showOutput('Converted the Codename Engine chart to a Psych one: "Save" asks where (as "$codenameSaveName")');
						prepareReload();
					}

					if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
					else func();
				}
				catch(e:Exception)
				{
					showOutput('Error: ${e.message}', true);
					trace(e.stack);
				}
			});
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Open Autosave...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			if(!FileSystem.exists('backups/'))
			{
				showOutput('The "backups" folder does not exist.', true);
				return;
			}
			
			var fileList:Array<String> = FileSystem.readDirectory('backups/').filter((file:String) -> file.endsWith('.$BACKUP_EXT'));
			if(fileList.length < 1)
			{
				showOutput('No autosave files found.', true);
				return;
			}

			fileList.sort((a:String, b:String) -> (a.toUpperCase() < b.toUpperCase()) ? 1 : -1); //Sort alphabetically descending
			var maxItems:Int = Std.int(Math.min(5, fileList.length));
			var radioGrp:PsychUIRadioGroup = new PsychUIRadioGroup(0, 0, fileList, 25, maxItems, false, 240);
			radioGrp.checked = 0;

			var hei:Float = radioGrp.height + 160;
			openSubState(new BasePrompt(420, hei, 'Choose an Autosave',
				function(state:BasePrompt) {
					upperBox.isMinimized = true;
					upperBox.bg.visible = false;

					var btn:PsychUIButton = new PsychUIButton(state.bg.x + state.bg.width - 40, state.bg.y, 'X', state.close, 40);
					btn.cameras = state.cameras;
					state.add(btn);

					radioGrp.screenCenter(X);
					radioGrp.y = state.bg.y + 80;
					radioGrp.cameras = state.cameras;
					state.add(radioGrp);

					var btn:PsychUIButton = new PsychUIButton(0, radioGrp.y + radioGrp.height + 20, 'Load', function()
					{
						var autosaveName:String = fileList[radioGrp.checked];
						var path:String = 'backups/$autosaveName';
						state.close();

						if(FileSystem.exists(path))
						{
							try
							{
								var loadedChart:SwagSong = Song.parseJSON(File.getContent(path), autosaveName, null);
								if(loadedChart == null || loadedChart.notes == null || !Reflect.hasField(loadedChart, '__original_path'))
								{
									showOutput('Error: File loaded is not a valid Psych Engine autosave.', true);
									return;
	
								}
	
								var originalPath:String = Reflect.field(loadedChart, '__original_path');
								Reflect.deleteField(loadedChart, '__original_path');
	
								var func:Void->Void = function()
								{
									Song.chartPath = (originalPath != null && FileSystem.exists(originalPath)) ? originalPath : null; //(a new chart, or a V-Slice song's, has none)
									loadChart(loadedChart);
									reloadNotesDropdowns();
									prepareReload();
	
									showOutput('Opened autosave "$autosaveName" successfully!');
								}
								
								if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Warning: Any unsaved progress\nwill be lost.', func));
								else func();
							}
							catch(e:Exception)
							{
								showOutput('Error on loading autosave: ${e.message}', true);
							}
						}
						else showOutput('Error! Autosave file selected could not be found, huh??', true);
					});
					btn.cameras = state.cameras;
					btn.screenCenter(X);
					state.add(btn);
				}
			));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		if(SHOW_EVENT_COLUMN)
		{
			btnY += 20;
			var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Open Events...', function()
			{
				if(!fileDialog.completed) return;
				upperBox.isMinimized = true;
				upperBox.bg.visible = false;
	
				fileDialog.open(function()
				{
					try
					{
						var filePath:String = fileDialog.path.replace('\\', '/');
						var eventsFile:SwagSong = Song.parseJSON(fileDialog.data, filePath.substr(filePath.lastIndexOf('/')), 'psych_v1', filePath);
						if(eventsFile == null || Reflect.hasField(eventsFile, 'scrollSpeed') || eventsFile.events == null)
						{
							showOutput('Error: File loaded is not a Psych Engine chart/events file.', true);
							return;
						}
	
						var loadedEvents:Array<Dynamic> = eventsFile.events;
						if(loadedEvents.length < 1)
						{
							showOutput('Events file loaded is empty.', true);
							return;
						}
	
						openSubState(new BasePrompt('Events Found! Choose an action.',
							function(state:BasePrompt)
							{
								var btnY = 390;
								var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Replace All', function()
								{
									for (event in events)
									{
										if(event != null)
										{
											event.destroy();
											selectedNotes.remove(event);
										}
									}
									clearUndo();
									events = [];
	
									for (event in loadedEvents)
										events.push(createEvent(event));
									events.sort(PlayState.sortByTime);
	
									softReloadNotes();
									state.close();
									showOutput('Events loaded successfully!');
								});
								btn.normalStyle.bgColor = FlxColor.RED;
								btn.normalStyle.textColor = FlxColor.WHITE;
								btn.screenCenter(X);
								btn.x -= 125;
								btn.cameras = state.cameras;
								state.add(btn);
								
								var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Add', function()
								{
									var added:Array<EventMetaNote> = [for (event in loadedEvents) createEvent(event)];
									for (event in added) events.push(event);
									events.sort(PlayState.sortByTime);
									addUndoAction(ADD_NOTE, {events: added});
	
									softReloadNotes();
									state.close();
									showOutput('Events added successfully!');
								});
								btn.screenCenter(X);
								btn.cameras = state.cameras;
								state.add(btn);
						
								var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Cancel', state.close);
								btn.screenCenter(X);
								btn.x += 125;
								btn.cameras = state.cameras;
								state.add(btn);
							}
						));
					}
					catch(e:Exception)
					{
						showOutput('Error: ${e.message}', true);
						trace(e.stack);
					}
				});
			}, btnWid);
			btn.text.alignment = LEFT;
			tab_group.add(btn);
		}

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			saveChart();
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save as...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			saveChart(false);
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		if(SHOW_EVENT_COLUMN)
		{
			btnY += 20;
			var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save Events...', function()
			{
				if(!fileDialog.completed) return;
				upperBox.isMinimized = true;
	
				updateChartData();
				fileDialog.save('events.json', PsychJsonPrinter.print({events: PlayState.SONG.events, format: 'psych_v1'}, ['events']),
					function() showOutput('Events saved successfully to: ${fileDialog.path}'), null,
					function() showOutput('Error on saving events!', true));
			}, btnWid);
			btn.text.alignment = LEFT;
			tab_group.add(btn);
		}

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Reload Chart', onReloadChart, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
		
		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Save (V-Slice)...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.openDirectory('Save V-Slice Chart/Metadata JSONs', function()
			{
				try
				{
					var path:String = fileDialog.path.replace('\\', '/');

					var chartName:String = Paths.formatToSongPath(PlayState.SONG.song) + '.json';
					chartName = chartName.substring(chartName.lastIndexOf('/')+1, chartName.lastIndexOf('.'));

					var chartFile:String = '$path/$chartName-chart.json';
					var metadataFile:String = '$path/$chartName-metadata.json';

					updateChartData();
					var pack:VSlicePackage = VSlice.export(PlayState.SONG);

					ClientPrefs.toggleVolumeKeys(false);
					openSubState(new BasePrompt('Metadata',
						function(state:BasePrompt)
						{
							var btnX = 640;
							var btnY = 400;
							var btn:PsychUIButton = new PsychUIButton(btnX, btnY, 'Save', function()
							{
								overwriteSavedSomething = false;
								overwriteCheck(chartFile, '$chartName-chart.json', PsychJsonPrinter.print(pack.chart, ['events', 'notes', 'scrollSpeed']), function()
								{
									overwriteCheck(metadataFile, '$chartName-metadata.json', PsychJsonPrinter.print(pack.metadata, ['characters', 'difficulties', 'timeChanges']), function()
									{
										if(overwriteSavedSomething)
											showOutput('Files saved successfully to: $path!');
									});
								});
								state.close();
							});
							btn.normalStyle.bgColor = FlxColor.GREEN;
							btn.normalStyle.textColor = FlxColor.WHITE;
							btn.cameras = state.cameras;
							state.add(btn);
							
							var btn:PsychUIButton = new PsychUIButton(btnX + 100, btnY, 'Cancel', state.close);
							btn.cameras = state.cameras;
							state.add(btn);
							
							var textX = FlxG.width/2 - 155;
							var textY = 360;
							var artistInput:PsychUIInputText = new PsychUIInputText(textX, textY, 120, pack.metadata.artist, 8);
							artistInput.cameras = state.cameras;
							artistInput.onChange = function(old:String, cur:String) pack.metadata.artist = cur;

							var charterInput:PsychUIInputText = new PsychUIInputText(textX + 190, textY, 120, pack.metadata.charter, 8);
							charterInput.cameras = state.cameras;
							charterInput.onChange = function(old:String, cur:String) pack.metadata.charter = cur;
							
							var artistTxt:FlxText = new FlxText(artistInput.x, artistInput.y - 15, 100, 'Artist/Composer:');
							artistTxt.cameras = state.cameras;
							var charterTxt:FlxText = new FlxText(charterInput.x, charterInput.y - 15, 100, 'Charter:');
							charterTxt.cameras = state.cameras;
							state.add(artistTxt);
							state.add(charterTxt);
							state.add(artistInput);
							state.add(charterInput);
						}
					));

					//trace(pack.chart);
					//trace(pack.metadata);
					//trace(chartName, chartFile, metadataFile);
				}
				catch(e:Exception)
				{
					showOutput('Error: ${e.message}', true);
					trace(e.stack);
				}
			});
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Psych to V-Slice...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open('song.json', 'Open a Psych Engine Chart JSON', function()
			{
				var filePath:String = fileDialog.path.replace('\\', '/');
				var loadedChart:SwagSong = null;
				var pack:VSlicePackage = null;
				try
				{
					loadedChart = Song.parseJSON(fileDialog.data, filePath.substr(filePath.lastIndexOf('/')), 'psych_v1', filePath);
					if(loadedChart != null && Reflect.hasField(loadedChart, 'song') && loadedChart.notes != null) pack = VSlice.export(loadedChart);
				}
				catch(e:Dynamic) trace('Not a chart: $e');
				if(pack == null) //Check if chart is ACTUALLY a chart and valid
				{
					showOutput('Error: File loaded is not a Psych Engine 0.x.x/FNF 0.2.x.x chart.', true);
					return;
				}

				if(pack.chart == null || pack.metadata == null)
				{
					showOutput('Error: Chart loaded is invalid.', true);
					return;
				}

				ClientPrefs.toggleVolumeKeys(false);
				openSubState(new BasePrompt('Metadata',
					function(state:BasePrompt)
					{
						var songName:String = Paths.formatToSongPath(pack.metadata.songName);
						var parentFolder:String = filePath.substring(0, filePath.lastIndexOf('/')+1);
						var artistInput, charterInput, difficultiesInput:PsychUIInputText = null;

						var btnX = 640;
						var btnY = 400;
						var btn:PsychUIButton = new PsychUIButton(btnX, btnY, 'Save', function()
						{
							try
							{
								var diffs:Array<String> = pack.metadata.playData.difficulties;
								if(diffs != null && diffs.length > 0)
								{
									var diffsFound:Array<String> = [];
									var defaultDiff:String = Paths.formatToSongPath(Difficulty.getDefault());
									for (diff in diffs)
									{
										var diffPostfix:String = (diff != defaultDiff) ? '-$diff' : '';
										var chartToFind:String = parentFolder + songName + diffPostfix + '.json';
										if(FileSystem.exists(chartToFind))
										{
											var diffChart:SwagSong = Song.parseJSON(File.getContent(chartToFind), songName + diffPostfix, 'psych_v1', chartToFind);
											if(diffChart != null)
											{
												var subpack:VSlicePackage = VSlice.export(diffChart);
												var	diffSpeed:Null<Float> = subpack.chart.scrollSpeed.get(diff);
												var diffNotes:Array<VSliceNote> = subpack.chart.notes.get(diff);
												if(diffSpeed != null && diffNotes != null)
												{
													pack.chart.scrollSpeed.set(diff, diffSpeed);
													pack.chart.notes.set(diff, diffNotes);
												}
												//trace(diff, diffSpeed, diffNotes.length);
											}
										}
										else trace('File not found: $chartToFind');
									}
									
									var chartToFind:String = parentFolder + 'events.json';
									if(FileSystem.exists(chartToFind))
									{
										var eventsChart:SwagSong = Song.parseJSON(File.getContent(chartToFind), 'events', 'psych_v1', chartToFind);
										if(eventsChart != null)
										{
											var subpack:VSlicePackage = VSlice.export(eventsChart);
											if(subpack.chart.events != null && subpack.chart.events.length > 0)
											{
												for (event in subpack.chart.events)
												{
													if(event == null) continue;
													pack.chart.events.push(event);
												}
											}
											@:privateAccess pack.chart.events.sort(VSlice.sortByTime);
										}
									}

									fileDialog.openDirectory('Save V-Slice Chart/Metadata JSONs', function()
									{
										overwriteSavedSomething = false;
										var path:String = fileDialog.path.replace('\\', '/');
										if(path.endsWith('/')) path = path.substr(0, path.length-1);
										overwriteCheck('$path/$songName-chart.json', '$songName-chart.json', PsychJsonPrinter.print(pack.chart, ['events', 'notes', 'scrollSpeed']), function()
										{
											overwriteCheck('$path/$songName-metadata.json', '$songName-metadata.json', PsychJsonPrinter.print(pack.metadata, ['characters', 'difficulties', 'timeChanges']), function()
											{
												if(overwriteSavedSomething)
													showOutput('Files saved successfully to: $path!');
											});
										});
									});
								}
								else showOutput('Error: You need atleast one difficulty to export.', true);
							}
							catch(e:Exception)
							{
								showOutput('Error: ${e.message}', true);
								trace(e.stack);
							}
							state.close();
						});
						btn.normalStyle.bgColor = FlxColor.GREEN;
						btn.normalStyle.textColor = FlxColor.WHITE;
						btn.cameras = state.cameras;
						state.add(btn);
						
						var btn:PsychUIButton = new PsychUIButton(btnX + 100, btnY, 'Cancel', state.close);
						btn.cameras = state.cameras;
						state.add(btn);
						
						var textX = FlxG.width/2 - 180;
						var textY = 360;
						artistInput = new PsychUIInputText(textX, textY, 120, pack.metadata.artist, 8);
						artistInput.cameras = state.cameras;
						artistInput.onChange = function(old:String, cur:String) pack.metadata.artist = cur;
	
						charterInput = new PsychUIInputText(textX + 150, textY, 120, pack.metadata.charter, 8);
						charterInput.cameras = state.cameras;
						charterInput.onChange = function(old:String, cur:String) pack.metadata.charter = cur;

						var diffs:Array<String> = pack.metadata.playData.difficulties;
						if(diffs == null || diffs.length < 0) pack.metadata.playData.difficulties = diffs = ['easy', 'normal', 'hard'];
						difficultiesInput = new PsychUIInputText(textX, textY + 42, 160, diffs.join(', '), 8);
						difficultiesInput.cameras = state.cameras;
						difficultiesInput.forceCase = LOWER_CASE;
						difficultiesInput.onChange = function(old:String, cur:String)
						{
							pack.metadata.playData.difficulties = cur.split(',');

							var diffs:Array<String> = pack.metadata.playData.difficulties;
							for (num => diff in diffs)
								diffs[num] = Paths.formatToSongPath(diff);

							while(diffs.contains('')) //Clear invalids cuz people might be stupid
								diffs.remove('');
						}
						
						var artistTxt:FlxText = new FlxText(artistInput.x, artistInput.y - 15, 100, 'Artist/Composer:');
						artistTxt.cameras = state.cameras;
						var charterTxt:FlxText = new FlxText(charterInput.x, charterInput.y - 15, 100, 'Charter:');
						charterTxt.cameras = state.cameras;
						var difficultiesTxt:FlxText = new FlxText(difficultiesInput.x, difficultiesInput.y - 15, 100, 'Difficulties:');
						difficultiesTxt.cameras = state.cameras;
						state.add(artistTxt);
						state.add(charterTxt);
						state.add(difficultiesTxt);
						state.add(artistInput);
						state.add(charterInput);
						state.add(difficultiesInput);
					}
				));
			});
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  V-Slice to Psych...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open('chart.json', 'Open a V-Slice Chart file', function()
			{
				var chart:VSliceChart = null;
				try chart = cast Json.parse(fileDialog.data) catch(e:Dynamic) trace('Not a chart: $e');
				if(chart == null || chart.version == null || chart.notes == null || chart.scrollSpeed == null)
				{
					showOutput('Error: File loaded is not a valid FNF V-Slice chart.', true);
					return;
				}

				fileDialog.open('metadata.json', 'Open a V-Slice Metadata file', function()
				{
					var metadata:VSliceMetadata = null;
					try metadata = cast Json.parse(fileDialog.data) catch(e:Dynamic) trace('Not a metadata: $e');
					if(metadata == null || metadata.version == null || metadata.playData == null || metadata.songName == null ||
						metadata.playData.difficulties == null || metadata.timeChanges == null || metadata.timeChanges.length < 1)
					{
						showOutput('Error: File loaded is not a valid FNF V-Slice metadata.', true);
						return;
					}

					try
					{
						var pack:PsychPackage = VSlice.convertToPsych(chart, metadata);
						if(pack.difficulties != null)
						{
							fileDialog.openDirectory('Save Converted Psych JSONs', function()
							{
								var path:String = fileDialog.path.replace('\\', '/');
								if(!path.endsWith('/')) path += '/';

								var diffs:Array<String> = metadata.playData.difficulties.copy();
								var defaultDiff:String = Paths.formatToSongPath(Difficulty.getDefault());
								function nextChart()
								{
									while(diffs.length > 0)
									{
										var diffName:String = diffs[0];
										diffs.remove(diffName);
										if(!pack.difficulties.exists(diffName)) continue;
		
										var diffPostfix:String = (diffName != defaultDiff) ? '-$diffName' : '';
										var chartData:SwagSong = pack.difficulties.get(diffName);
										var chartName:String = Paths.formatToSongPath(chartData.song) + diffPostfix + '.json';
										overwriteCheck(path + chartName, chartName, PsychJsonPrinter.print(chartData, ['sectionNotes', 'events']), nextChart, true);
										return;
									}
	
									if(pack.events != null)
									{
										overwriteCheck(path + 'events.json', 'events.json', PsychJsonPrinter.print(pack.events, ['events']), function()
										{
											if(overwriteSavedSomething)
												showOutput('Files saved successfully to: ${fileDialog.path}!');
										}, true);
									}
									else if(overwriteSavedSomething)
										showOutput('Files saved successfully to: ${fileDialog.path}!');
								}
								
								overwriteSavedSomething = false;
								nextChart();
							});
						}
						else showOutput('Error: No difficulties found.');
					}
					catch(e:Exception)
					{
						showOutput('Error: ${e.message}', true);
						trace(e.stack);
					}
				});
			});
		},btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
		
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Update (Legacy)...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			fileDialog.open(function()
			{
				var oldSong = PlayState.SONG;
				try
				{
					var filePath:String = fileDialog.path.replace('\\', '/');
					filePath = filePath.substring(filePath.lastIndexOf('/')+1, filePath.lastIndexOf('.'));

					var loadedChart:SwagSong = Song.parseJSON(fileDialog.data, filePath, '', filePath);
					if(loadedChart == null || !Reflect.hasField(loadedChart, 'song')) //Check if chart is ACTUALLY a chart and valid
					{
						showOutput('Error: File loaded is not a Psych Engine 0.x.x/FNF 0.2.x.x chart.', true);
						return;
					}

					var fmt:String = loadedChart.format;
					if(fmt == null || fmt.length < 1)
						fmt = loadedChart.format = 'unknown';

					if(!fmt.startsWith('psych_v1'))
					{
						loadedChart.format = 'psych_v1_convert';
						Song.convert(loadedChart);
						File.saveContent(fileDialog.path, PsychJsonPrinter.print(loadedChart, ['sectionNotes', 'events']));
						showOutput('Updated "$filePath" from format "$fmt" to "psych_v1" successfully!');
					}
					else showOutput('Chart is already up-to-date! Format: "$fmt"', true);
				}
				catch(e:Exception)
				{
					showOutput('Error: ${e.message}', true);
					trace(e.stack);
				}
			});
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Preview (F12)', () -> openEditorPlayState(), btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Preview as Opponent (Shift+F12)', () -> openEditorPlayState(true), btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
		
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Playtest (Enter)', goToPlayState, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Exit', function()
		{
			PlayState.chartingMode = false;
			MusicBeatState.switchState(new states.editors.MasterEditorMenu());
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
			FlxG.mouse.visible = false;
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);
	}

	var lockedEvents:Bool = false;
	function addEditTab()
	{
		var tab = upperBox.getTab('Edit');
		var tab_group = tab.menu;
		var btnX = tab.x - upperBox.x;
		var btnY = 1;
		var btnWid = Std.int(tab.width);

		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Undo', undo, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Redo', redo, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Select All', function()
		{
			selectSection();
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		if(SHOW_EVENT_COLUMN)
		{
			btnY++;
			btnY += 20;
			var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Lock Events', btnWid);
			btn.onClick = function()
			{
				lockedEvents = !lockedEvents;
				if(lockedEvents) btn.text.text = '  Unlock Events';
				else btn.text.text = '  Lock Events';
				eventLockOverlay.visible = lockedEvents;
	
				if(selectedNotes.length >= 1)
				{
					var sel = selectedNotes;
					var onlyNotes = selectedNotes.filter((note:MetaNote) -> !note.isEvent);
					resetSelectedNotes();
					selectedNotes = onlyNotes;
					addUndoAction(SELECT_NOTE, {old: sel, current: selectedNotes.copy()});
					if(selectedNotes.length == 1) onSelectNote();
				}
				softReloadNotes();
			};
			btn.text.alignment = LEFT;
			tab_group.add(btn);
		}
		
		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Autosave Settings...', btnWid);
		btn.onClick = function()
		{
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;
			openSubState(new BasePrompt(400, 160, 'Autosave Settings',
				function(state:BasePrompt)
				{
					var btn:PsychUIButton = new PsychUIButton(state.bg.x + state.bg.width - 40, state.bg.y, 'X', state.close, 40);
					btn.cameras = state.cameras;
					state.add(btn);

					var checkbox:PsychUICheckBox = null;
					var timeStepper:PsychUINumericStepper = null;

					timeStepper = new PsychUINumericStepper(state.bg.x + 50, state.bg.y + 90, 1, autoSaveCap, 1, 30, 0);
					timeStepper.onValueChange = function() {
						autoSaveTime = 0;
						checkbox.checked = true;
						autoSaveCap = chartEditorSave.data.autoSave = Std.int(timeStepper.value);
					};
					timeStepper.cameras = state.cameras;

					checkbox = new PsychUICheckBox(timeStepper.x + 80, timeStepper.y, 'Enabled', 60, function() {
						autoSaveTime = 0;
						autoSaveCap = chartEditorSave.data.autoSave = checkbox.checked ? Std.int(timeStepper.value) : 0;
					});
					checkbox.checked = (autoSaveCap > 0);
					checkbox.cameras = state.cameras;
					
					var maxFileStepper:PsychUINumericStepper = new PsychUINumericStepper(checkbox.x + 140, checkbox.y, 1, backupLimit, 0, 50, 0);
					maxFileStepper.onValueChange = function() {
						autoSaveTime = 0;
						checkbox.checked = true;
						chartEditorSave.data.backupLimit = backupLimit = Std.int(maxFileStepper.value);
					};
					maxFileStepper.cameras = state.cameras;

					var txt1:FlxText = new FlxText(timeStepper.x, timeStepper.y - 15, 100, 'Time (in minutes):');
					txt1.cameras = state.cameras;
					var txt2:FlxText = new FlxText(maxFileStepper.x, maxFileStepper.y - 15, 100, 'File Limit:');
					txt2.cameras = state.cameras;

					state.add(txt1);
					state.add(txt2);
					state.add(checkbox);
					state.add(timeStepper);
					state.add(maxFileStepper);
				}
			));

		};
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Clear All Notes', function()
		{
			var func:Void->Void = function()
			{
				resetSelectedNotes();
				addUndoAction(DELETE_NOTE, {notes: notes.copy()});
				notes = [];
				loadSection();
			}

			if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Delete all Notes in the song?', func));
			else func();
		}, btnWid);
		btn.normalStyle.bgColor = FlxColor.RED;
		btn.normalStyle.textColor = FlxColor.WHITE;
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		if(SHOW_EVENT_COLUMN)
		{
			btnY += 20;
			var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Clear All Events', function()
			{
				var func:Void->Void = function()
				{
					resetSelectedNotes();
					addUndoAction(DELETE_NOTE, {events: events.copy()});
					events = [];
					loadSection();
				}
	
				if(!ignoreProgressCheckBox.checked) openSubState(new Prompt('Delete all Events in the song?', func));
				else func();
			}, btnWid);
			btn.normalStyle.bgColor = FlxColor.RED;
			btn.normalStyle.textColor = FlxColor.WHITE;
			btn.text.alignment = LEFT;
			tab_group.add(btn);
		}
	}

	var showLastGridButton:PsychUIButton;
	var showNextGridButton:PsychUIButton;
	var noteTypeLabelsButton:PsychUIButton;
	var vortexEditorButton:PsychUIButton;
	function addViewTab()
	{
		var tab = upperBox.getTab('View');
		var tab_group = tab.menu;
		var btnX = tab.x - upperBox.x;
		var btnY = 1;
		var btnWid = Std.int(tab.width);

		if(chartEditorSave.data.waveformEnabled != null)
			waveformEnabled = chartEditorSave.data.waveformEnabled;
		if(chartEditorSave.data.waveformTarget != null)
			waveformTarget = chartEditorSave.data.waveformTarget;
		if(chartEditorSave.data.waveformColor != null)
			waveformSprite.color = CoolUtil.colorFromString(chartEditorSave.data.waveformColor);

		showLastGridButton = new PsychUIButton(btnX, btnY, '', function()
		{
			showPreviousSection = !showPreviousSection;
			updateGridVisibility();
		}, btnWid);
		showLastGridButton.text.alignment = LEFT;
		tab_group.add(showLastGridButton);

		btnY += 20;
		showNextGridButton = new PsychUIButton(btnX, btnY, '', function()
		{
			showNextSection = !showNextSection;
			updateGridVisibility();
		}, btnWid);
		showNextGridButton.text.alignment = LEFT;
		tab_group.add(showNextGridButton);

		btnY++;
		btnY += 20;
		noteTypeLabelsButton = new PsychUIButton(btnX, btnY, '', function()
		{
			showNoteTypeLabels = !showNoteTypeLabels;
			updateGridVisibility();
		}, btnWid);
		noteTypeLabelsButton.text.alignment = LEFT;
		tab_group.add(noteTypeLabelsButton);

		btnY++;
		btnY += 20;
		vortexEditorButton = new PsychUIButton(btnX, btnY, vortexEnabled ? '  Vortex Editor ON' : '  Vortex Editor OFF', function()
		{
			vortexEnabled = !vortexEnabled;
			chartEditorSave.data.vortex = vortexEnabled;
			vortexIndicator.visible = strumLineNotes.visible = strumLineNotes.active = vortexEnabled;
			vortexEditorButton.text.text = vortexEnabled ? '  Vortex Editor ON' : '  Vortex Editor OFF';

			for (note in strumLineNotes)
			{
				note.playAnim('static');
				note.resetAnim = 0;
			}
			prevGridBg.vortexLineEnabled = gridBg.vortexLineEnabled = nextGridBg.vortexLineEnabled = vortexEnabled;
		}, btnWid);
		vortexEditorButton.text.alignment = LEFT;
		tab_group.add(vortexEditorButton);
		
		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Waveform...', function()
		{
			ClientPrefs.toggleVolumeKeys(false);
			openSubState(new BasePrompt(320, 200, 'Waveform Settings',
				function(state:BasePrompt) {
					upperBox.isMinimized = true;
					upperBox.bg.visible = false;

					var btn:PsychUIButton = new PsychUIButton(state.bg.x + state.bg.width - 40, state.bg.y, 'X', state.close, 40);
					btn.cameras = state.cameras;
					state.add(btn);

					var check:PsychUICheckBox = new PsychUICheckBox(state.bg.x + 40, state.bg.y + 80, 'Enabled', 60);
					check.onClick = function()
					{
						chartEditorSave.data.waveformEnabled = waveformEnabled = check.checked;
						updateWaveform();
					};
					check.cameras = state.cameras;
					check.checked = waveformEnabled;
					state.add(check);

					var waveformC:String = '0000FF';
					if(chartEditorSave.data.waveformColor != null)
						waveformC = chartEditorSave.data.waveformColor;

					var input:PsychUIInputText = new PsychUIInputText(check.x, check.y + 50, 60, waveformC, 10);
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.waveformColor = cur;
						waveformSprite.color = CoolUtil.colorFromString(cur);
						for (wave in extraWaveforms) wave.color = waveformSprite.color;
					}
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.cameras = state.cameras;
					input.forceCase = UPPER_CASE;

					var options:Array<WaveformTarget> = [INST, PLAYER, OPPONENT];
					var radioGrp:PsychUIRadioGroup = new PsychUIRadioGroup(check.x + 120, check.y, ['Instrumental', 'Main Vocals', 'Opponent Vocals']);
					radioGrp.cameras = state.cameras;
					radioGrp.onClick = function()
					{
						waveformTarget = chartEditorSave.data.waveformTarget = options[radioGrp.checked];
						updateWaveform();
					};
					radioGrp.checked = options.indexOf(waveformTarget);
					state.add(radioGrp);

					var txt1:FlxText = new FlxText(input.x, input.y - 15, 80, 'Color (Hex):');
					txt1.cameras = state.cameras;
					state.add(txt1);
					state.add(input);
					if(extraWaveforms.length > 0)
					{
						var extrasText:FlxText = new FlxText(state.bg.x + 10, state.bg.y + state.bg.height - 34, state.bg.width - 20,
							Language.getPhrase('editor_waveform_extras', "Extra characters' own vocals are always on their columns."));
						extrasText.alignment = CENTER;
						extrasText.cameras = state.cameras;
						state.add(extrasText);
					}
				}
			));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Go to...', function()
		{
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;
			openSubState(new BasePrompt(420, 200, 'Go to Time/Section:',
				function(state:BasePrompt)
				{
					var curTime:Float = Conductor.songPosition;
					var currentSec:Int = curSec;

					var timeStepper:PsychUINumericStepper = new PsychUINumericStepper(state.bg.x + 100, state.bg.y + 90, 1, Math.floor(curTime)/1000, 0, FlxG.sound.music.length/1000 - 0.01, 2, 80);
					timeStepper.cameras = state.cameras;
					var sectionStepper:PsychUINumericStepper = new PsychUINumericStepper(timeStepper.x + 160, timeStepper.y, 1, currentSec, 0, PlayState.SONG.notes.length - 1, 0);
					sectionStepper.cameras = state.cameras;

					var txt1:FlxText = new FlxText(timeStepper.x, timeStepper.y - 15, 100, 'Time (in seconds):');
					var txt2:FlxText = new FlxText(sectionStepper.x, sectionStepper.y - 15, 100, 'Section:');
					txt1.cameras = state.cameras;
					txt2.cameras = state.cameras;
					state.add(txt1);
					state.add(txt2);
					state.add(timeStepper);
					state.add(sectionStepper);

					var timeTxt:FlxText = new FlxText(15, state.bg.y + state.bg.height - 75, 230, '', 16);
					timeTxt.alignment = CENTER;
					timeTxt.screenCenter(X);
					timeTxt.cameras = state.cameras;
					state.add(timeTxt);
					function updateTime()
					{
						var tm:String = FlxStringUtil.formatTime(curTime / 1000, true);
						var ln:String = FlxStringUtil.formatTime(FlxG.sound.music.length / 1000, true);
						timeTxt.text = '$tm / $ln';
					}
					updateTime();

					timeStepper.onValueChange = function()
					{
						curTime = timeStepper.value * 1000;
						for (i => time in cachedSectionTimes)
						{
							if(time <= curTime)
								currentSec = i;
							else break;
						}
						updateTime();
					};
					sectionStepper.onValueChange = function()
					{
						currentSec = Std.int(sectionStepper.value);
						curTime = cachedSectionTimes[currentSec] + (currentSec > 0 ? 0.000001 : 0);
						updateTime();
					};

					var btn:PsychUIButton = new PsychUIButton(0, timeTxt.y + 30, 'Go To', function()
					{
						curSec = currentSec;
						FlxG.sound.music.time = FlxMath.bound(curTime, 0, FlxG.sound.music.length - 1);
						loadSection();
						state.close();
					});
					btn.cameras = state.cameras;
					btn.screenCenter(X);
					btn.x -= 60;
					state.add(btn);

					var btn:PsychUIButton = new PsychUIButton(0, btn.y, 'Cancel', state.close);
					btn.cameras = state.cameras;
					btn.screenCenter(X);
					btn.x += 60;
					state.add(btn);
				}
			));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY++;
		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Theme...', function()
		{
			if(!fileDialog.completed) return;
			upperBox.isMinimized = true;
			upperBox.bg.visible = false;

			openSubState(new BasePrompt(500, 260, 'Chart Editor Theme',
				function(state:BasePrompt)
				{
					var btn:PsychUIButton = new PsychUIButton(state.bg.x + state.bg.width - 40, state.bg.y, 'X', state.close, 40);
					btn.cameras = state.cameras;
					state.add(btn);

					var btnY = 320;
					// (Vortex is the editor's own)
					var picks:Array<{label:String, theme:ChartingTheme}> = [{label: 'Vortex', theme: VORTEX}, {label: 'Light', theme: LIGHT}];
					for (num => pick in picks)
					{
						var btn:PsychUIButton = new PsychUIButton(0, btnY, pick.label, changeTheme.bind(pick.theme));
						btn.screenCenter(X);
						btn.x += (num - 0.5) * 90;
						btn.cameras = state.cameras;
						state.add(btn);
					}

					btnY += 60;
					var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Custom', changeTheme.bind(CUSTOM));
					btn.screenCenter(X);
					btn.x -= 180;
					btn.cameras = state.cameras;
					state.add(btn);

					var customBgC:String = '303030';
					if(chartEditorSave.data.customBgColor != null)
						customBgC = chartEditorSave.data.customBgColor;

					var input:PsychUIInputText = new PsychUIInputText(0, btnY, 80, customBgC, 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x -= 60;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customBgColor = cur;
						changeTheme(CUSTOM);
					}

					var txt:FlxText = new FlxText(input.x, input.y - 15, 120, 'BG Color:');
					txt.cameras = state.cameras;
					state.add(txt);
					state.add(input);

					var customGridC:Array<String> = ['DFDFDF', 'BFBFBF'];
					if(chartEditorSave.data.customGridColors != null && chartEditorSave.data.customGridColors.length > 1)
						customGridC = chartEditorSave.data.customGridColors;

					var input:PsychUIInputText = new PsychUIInputText(0, btnY, 80, customGridC[0], 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x += 60;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customGridColors[0] = cur;
						changeTheme(CUSTOM);
					}

					var txt:FlxText = new FlxText(input.x, input.y - 15, 120, 'Grid Colors:');
					txt.cameras = state.cameras;
					state.add(txt);
					state.add(input);

					var input:PsychUIInputText = new PsychUIInputText(0, btnY + 30, 80, customGridC[1], 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x += 60;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customGridColors[1] = cur;
						changeTheme(CUSTOM);
					}
					state.add(input);

					var customGridOtherC:Array<String> = ['5F5F5F', '4A4A4A'];
					if(chartEditorSave.data.customNextGridColors != null && chartEditorSave.data.customNextGridColors.length > 1)
						customGridOtherC = chartEditorSave.data.customNextGridColors;

					var input:PsychUIInputText = new PsychUIInputText(0, btnY, 80, customGridOtherC[0], 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x += 180;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customNextGridColors[0] = cur;
						changeTheme(CUSTOM);
					}

					var txt:FlxText = new FlxText(input.x, input.y - 15, 120, 'Next Grid Colors:');
					txt.cameras = state.cameras;
					state.add(txt);
					state.add(input);

					var input:PsychUIInputText = new PsychUIInputText(0, btnY + 30, 80, customGridOtherC[1], 10);
					input.maxLength = 6;
					input.filterMode = ONLY_HEXADECIMAL;
					input.forceCase = UPPER_CASE;
					input.screenCenter(X);
					input.x += 180;
					input.cameras = state.cameras;
					input.onChange = function(old:String, cur:String)
					{
						chartEditorSave.data.customNextGridColors[1] = cur;
						changeTheme(CUSTOM);
					}
					state.add(input);
				}
			));
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var btn:PsychUIButton = new PsychUIButton(btnX, btnY, '  Reset UI Boxes', function()
		{
			mainBox.setPosition(mainBoxPosition.x, mainBoxPosition.y);
			infoBox.setPosition(infoBoxPosition.x, infoBoxPosition.y);
			UIEvent(PsychUIBox.DROP_EVENT, btn); //to force a save
		}, btnWid);
		btn.text.alignment = LEFT;
		tab_group.add(btn);

		btnY += 20;
		var viewButton:PsychUIButton = new PsychUIButton(btnX, btnY, '  Reset Chart View', resetChartView, btnWid);
		viewButton.text.alignment = LEFT;
		tab_group.add(viewButton);

		btnY += 20;
		var musicButton:PsychUIButton = null;
		musicButton = new PsychUIButton(btnX, btnY, EditorMusic.enabled ? '  Editor Music ON' : '  Editor Music OFF', function()
		{
			EditorMusic.enabled = !EditorMusic.enabled;
			musicButton.text.text = EditorMusic.enabled ? '  Editor Music ON' : '  Editor Music OFF';
		}, btnWid);
		musicButton.text.alignment = LEFT;
		tab_group.add(musicButton);
	}

	function updateChartData()
	{
		for (secNum => section in PlayState.SONG.notes)
			PlayState.SONG.notes[secNum].sectionNotes = [];

		notes.sort(PlayState.sortByTime);
		// (the ones being moved, or that were just pasted, aren't on the lists until they're let go: they're the chart's too)
		var songNotes:Array<MetaNote> = notes;
		var songEvents:Array<MetaNote> = cast events;
		if(isMovingNotes && movingNotes.length > 0)
		{
			songNotes = notes.concat([for (note in movingNotes.members) if(note != null && !note.isEvent) note]);
			songEvents = songEvents.concat([for (note in movingNotes.members) if(note != null && note.isEvent) note]);
			songNotes.sort(PlayState.sortByTime);
		}
		var noteSec:Int = 0;

		for (note in songNotes)
		{
			if(note == null) continue;

			// (up to the last section: a note can be past its end)
			while(noteSec < PlayState.SONG.notes.length - 1 && cachedSectionTimes[noteSec + 1] <= note.strumTime) noteSec++;

			var arr:Array<Dynamic> = PlayState.SONG.notes[noteSec].sectionNotes;
			//trace('Added note with time ${note.songData[0]} at section $noteSec');
			arr.push(note.songData);
		}

		songEvents.sort(PlayState.sortByTime);
		PlayState.SONG.events = [for (event in songEvents) if(event != null) event.songData];
	}

	function saveChart(canQuickSave:Bool = true)
	{
		updateChartData();

		// A chart that came from a V-Slice song is saved back to the V-Slice files it came from, never as a Psych chart in the middle of them.
		// "Save as" still makes a Psych chart out of it, wherever it's told to, which doesn't become the chart being edited
		#if MODS_ALLOWED
		var fromVSlice:Bool = PolymodCompat.isVSliceChart(PlayState.SONG);
		if(fromVSlice && canQuickSave)
		{
			var result = PolymodCompat.saveChart(PlayState.SONG);
			showOutput(result.message, result.error);
			return;
		}
		#else
		var fromVSlice:Bool = false;
		#end

		var songToSave:SwagSong = PlayState.SONG;
		if(fromVSlice)
		{
			// without what ties it to the mod it came from
			songToSave = Reflect.copy(PlayState.SONG);
			Reflect.deleteField(songToSave, 'vslice');
		}

		var chartData:String = PsychJsonPrinter.print(songToSave, ['sectionNotes', 'events']);
		if(canQuickSave && Song.chartPath != null)
		{
			// (written next to it first: a write that fails half way leaves the chart as it was)
			var failed:String = CoolUtil.saveFilesTogether([{path: Song.chartPath, text: chartData}]);
			if(failed != null) showOutput('Error on saving chart, it was left as it was: $failed', true);
			else showOutput('Chart saved successfully to: ${Song.chartPath}');
		}
		else
		{
			var chartName:String = Paths.formatToSongPath(PlayState.SONG.song) + '.json';
			if(Song.chartPath != null)
			{
				chartName = Song.chartPath.replace('\\', '/');
				chartName = chartName.substr(chartName.lastIndexOf('/') + 1).trim();
			}
			else if(codenameSaveName != null) chartName = codenameSaveName;
			fileDialog.save(chartName, chartData,
				function()
				{
					var newPath:String = fileDialog.path;
					if(fromVSlice)
					{
						showOutput('Exported as a Psych chart to: $newPath (the song being edited is still the V-Slice one)');
						return;
					}

					Song.chartPath = newPath.replace('\\', '/');
					codenameSaveName = null;
					reloadNotesDropdowns();
					showOutput('Chart saved successfully to: $newPath');

				}, null, function() showOutput('Error on saving chart!', true));
		}
	}
	
	inline function getCurChartSection()
	{
		return PlayState.SONG.notes != null ? PlayState.SONG.notes[curSec] : null;
	}

	function updateNotesRGB()
	{
		PlayState.SONG.disableNoteRGB = noRGBCheckBox.checked;

		for (note in notes)
		{
			if(note == null) continue;

			note.rgbShader.enabled = !noRGBCheckBox.checked;
			if(note.rgbShader.enabled)
			{
				var data = backend.NoteTypesConfig.loadNoteTypeData(note.noteType);
				if(data == null || data.length < 1) continue;

				for (line in data)
				{
					var prop:String = line.property.join('.');
					if(prop == 'rgbShader.enabled')
						note.rgbShader.enabled = line.value;
				}
			}
		}

		for (note in strumLineNotes)
			note.rgbShader.enabled = !noRGBCheckBox.checked;
	}

	function updateGridVisibility()
	{
		showLastGridButton.text.text = showPreviousSection	? '  Hide Prev. Sections' :  '  Show Prev. Sections';
		showNextGridButton.text.text = showNextSection		? '  Hide Next Sections' :  '  Show Next Sections';
		updateShownSections(true);
		
		noteTypeLabelsButton.text.text = showNoteTypeLabels ? '  Hide Note Labels' : '  Show Note Labels';
		for (num => text in MetaNote.noteTypeTexts)
			text.visible = showNoteTypeLabels;
		softReloadNotes();
	}

	function adaptNotesToNewTimes(oldTimes:Array<Float>)
	{
		stopMovingNotes();
		clearUndo();
		setSongPlaying(false);
		var gridLerp:Float = FlxMath.bound((scrollY + FlxG.height/2 - gridBg.y) / gridBg.height, 0.000001, 0.999999);
		notes.sort(PlayState.sortByTime);
		updateChartData(); //(the sections that have notes are kept, as they are now)
		var oldCrochets:Array<Float> = cachedSectionCrochets.copy();
		_cacheSections(false);

		var noteSec:Int = 0;
		var oldNextSectionTime:Float = oldTimes[noteSec + 1];
		var oldCurSectionTime:Float = oldTimes[noteSec];
		var nextSectionTime:Float = cachedSectionTimes[noteSec + 1];
		var curSectionTime:Float = cachedSectionTimes[noteSec];

		for (num => note in notes)
		{
			if(note == null) continue;
			if(note.strumTime <= 0)
			{
				note.updateSustainToStepCrochet(cachedSectionCrochets[0] / 4, oldCrochets[0] / 4);
				continue;
			}

			while(noteSec + 2 < oldTimes.length && noteSec + 2 < cachedSectionTimes.length && oldTimes[noteSec + 1] <= note.strumTime)
			{
				noteSec++;
				oldNextSectionTime = oldTimes[noteSec + 1];
				oldCurSectionTime = oldTimes[noteSec];
				nextSectionTime = cachedSectionTimes[noteSec + 1];
				curSectionTime = cachedSectionTimes[noteSec];
				//trace('changed section: $noteSec, $oldNextSectionTime, $oldCurSectionTime, $nextSectionTime, $curSectionTime');
			}

			var shouldBound:Bool = (note.strumTime >= oldCurSectionTime && note.strumTime < oldNextSectionTime);
			var strumTime:Float = note.strumTime;

			var ratio:Float = (nextSectionTime - curSectionTime) / (oldNextSectionTime - oldCurSectionTime);
			var adaptedStrumTime:Float = ((note.strumTime - oldCurSectionTime) * ratio) + curSectionTime;
			note.setStrumTime(adaptedStrumTime);
			if(shouldBound)
				note.setStrumTime(FlxMath.bound(note.strumTime, curSectionTime, nextSectionTime - 0.000001));

			positionNoteYOnTime(note, noteSec);
			note.updateSustainToStepCrochet(cachedSectionCrochets[noteSec] / 4, oldCrochets[noteSec] / 4);
		}
		
		for (event in events)
		{
			var secNum:Int = sectionAtTime(event.strumTime);
			positionNoteYOnTime(event, secNum);
		}
		
		var time:Float = FlxMath.remapToRange(gridLerp, 0, 1, cachedSectionTimes[curSec], cachedSectionTimes[curSec + 1]);
		if(Math.isNaN(time))
		{
			time = 0;
			curSec = 0;
		}
		
		if(FlxG.sound.music != null && time >= FlxG.sound.music.length)
		{
			time = FlxG.sound.music.length - 1;
			curSec = sectionAtTime(time); //(the chart can go on after the audio)
		}
		if(FlxG.sound.music != null) FlxG.sound.music.time = time;
		Conductor.songPosition = time;
		forceDataUpdate = true;
		loadSection();
	}

	public function UIEvent(id:String, sender:Dynamic)
	{
		//trace(id, sender);
		switch(id)
		{
			case PsychUIButton.CLICK_EVENT, PsychUIDropDownMenu.CLICK_EVENT:
				ignoreClickForThisFrame = true;

			case PsychUIBox.CLICK_EVENT:
				ignoreClickForThisFrame = true;
				if(sender == upperBox) updateUpperBoxBg();

			case PsychUIBox.MINIMIZE_EVENT:
				if(sender == upperBox)
				{
					upperBox.bg.visible = !upperBox.isMinimized;
					updateUpperBoxBg();
				}

			case PsychUIBox.DROP_EVENT:
				chartEditorSave.data.mainBoxPosition = [mainBox.x, mainBox.y];
				chartEditorSave.data.infoBoxPosition = [infoBox.x, infoBox.y];
		}
	}

	function updateUpperBoxBg()
	{
		if(upperBox.selectedTab != null)
		{
			var menu = upperBox.selectedTab.menu;
			upperBox.bg.x = upperBox.x + upperBox.selectedIndex * (upperBox.width/upperBox.tabs.length);
			upperBox.bg.setGraphicSize(menu.width, menu.height + 21);
			upperBox.bg.updateHitbox();
		}
	}

	// (`asOpponent`: playing the opponent's notes, see EditorPlayState.asOpponent)
	function openEditorPlayState(?asOpponent:Bool = false)
	{
		if(FlxG.sound.music == null)
		{
			showOutput('Load a valid song to preview!', true);
			return;
		}
		setSongPlaying(false);
		stopMovingNotes();
		editorMusic.stop();
		chartEditorSave.flush(); //just in case a random crash happens before loading

		openSubState(new EditorPlayState(cast notes, [vocals, opponentVocals].concat([for (voice in extraVoices) voice.sound]), asOpponent));
		upperBox.isMinimized = true;
		upperBox.visible = mainBox.visible = infoBox.visible = false;
	}

	function goToPlayState()
	{
		persistentUpdate = false;
		FlxG.mouse.visible = false;
		chartEditorSave.flush();

		setSongPlaying(false);
		updateChartData();
		StageData.loadDirectory(PlayState.SONG);
		LoadingState.loadAndSwitchState(new PlayState());
		ClientPrefs.toggleVolumeKeys(true);
	}
	
	override function openSubState(SubState:FlxSubState)
	{
		if(!persistentUpdate) setSongPlaying(false);
		super.openSubState(SubState);
	}

	override function closeSubState()
	{
		ClientPrefs.toggleVolumeKeys(true);
		super.closeSubState();
		upperBox.isMinimized = true;
		upperBox.visible = mainBox.visible = infoBox.visible = true;
		upperBox.bg.visible = false;
		updateAudioVolume();
	}

	override function destroy()
	{
		Note.globalRgbShaders = [];
		backend.NoteTypesConfig.clearNoteTypesData();

		for (num => text in MetaNote.noteTypeTexts)
			text.destroy();

		MetaNote.noteTypeTexts = [];
		fileDialog.destroy();
		super.destroy();
	}

	function loadFileList(mainFolder:String, ?optionalList:String = null, ?fileTypes:Array<String> = null)
	{
		if(fileTypes == null) fileTypes = ['.json'];

		var fileList:Array<String> = [];
		if(optionalList != null)
		{
			for (file in Mods.mergeAllTextsNamed(optionalList))
			{
				file = file.trim();
				if(file.length > 0 && !fileList.contains(file))
					fileList.push(file);
			}
		}

		for (directory in Mods.directoriesWithFile(Paths.getSharedPath(), mainFolder))
		{
			for (file in FileSystem.readDirectory(directory))
			{
				var path = haxe.io.Path.join([directory, file.trim()]);
				if (!FileSystem.isDirectory(path) && !file.startsWith('readme.'))
				{
					for (fileType in fileTypes)
					{
						var fileToCheck:String = file.substr(0, file.length - fileType.length);
						if(fileToCheck.length > 0 && path.endsWith(fileType) && !fileList.contains(fileToCheck))
						{
							fileList.push(fileToCheck);
							break;
						}
					}
				}
			}
		}
		return fileList;
	}
	
	function loadCharacterFile(char:String, isPlayer:Bool = false):CharacterFile
	{
		if(char != null)
		{
			try
			{
				var path:String = Paths.getPath('characters/' + char + '.json', TEXT);
				#if MODS_ALLOWED
				// (a V-Slice character, as the song finds it: of its mod, of the base game or of another mod, see objects.Character)
				var vslice:Dynamic = PolymodCompat.getSongCharacterFile(char, isPlayer, path);
				if(vslice != null)
				{
					var size:Dynamic = vslice.vsliceIcon;
					if(size != null && vslice.healthicon != null) HealthIcon.useVSliceSize(vslice.healthicon, size.isPixel == true, size.scale);
					return cast vslice;
				}
				var unparsedJson = File.getContent(path);
				#else
				var unparsedJson = Assets.getText(path);
				#end
				return cast Json.parse(unparsedJson);
			}
			catch (e:Dynamic) {}
		}
		return null;
	}
	
	var overwriteSavedSomething:Bool = false;
	function overwriteCheck(savePath:String, overwriteName:String, saveData:String, continueFunc:Void->Void = null, ?continueOnCancel:Bool = false)
	{
		if(FileSystem.exists(savePath))
		{
			var answered:Bool = false; //(closing the question calls "Cancel" after "OK" too: the next file was asked twice, and one was skipped)
			openSubState(new Prompt('Overwrite: "$overwriteName"?', function()
			{
				answered = true;
				overwriteSavedSomething = true;
				File.saveContent(savePath, saveData);
				if(continueFunc != null) continueFunc();
			},
			continueOnCancel ? (function() if(!answered && continueFunc != null) continueFunc()) : null));
		}
		else
		{
			overwriteSavedSomething = true;
			File.saveContent(savePath, saveData);
			if(continueFunc != null) continueFunc();
		}
	}

	// Undo/Redo stuff
	var undoActions:Array<UndoStruct> = [];
	var currentUndo:Int = 0;
	function clearUndo():Void
	{
		undoActions = [];
		currentUndo = 0; //(redoing one that isn't there anymore closed the game)
	}

	function addUndoAction(action:UndoAction, data:Dynamic)
	{
		function destroyFromArr(arr:Array<MetaNote>)
		{
			if(arr == null || arr.length < 1) return;

			for (note in arr)
				if(note != null)
					note.destroy();
		}

		//trace('pushed action: $action');
		if(currentUndo > 0) undoActions = undoActions.slice(currentUndo);
		currentUndo = 0;
		undoActions.insert(0, {action: action, data: data});
		while(undoActions.length > 15)
		{
			var lastAction:UndoStruct = undoActions.pop();
			if(lastAction != null)
			{
				switch(lastAction.action)
				{
					case DELETE_NOTE:
						destroyFromArr(lastAction.data.notes);
						destroyFromArr(lastAction.data.events);
					case MOVE_NOTE:
						destroyFromArr(lastAction.data.originalNotes);
						destroyFromArr(lastAction.data.originalEvents);
					default:
				}
			}
		}
	}

	function undo()
	{
		if(isMovingNotes || currentUndo >= undoActions.length)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.4);
			return;
		}

		var action:UndoStruct = undoActions[currentUndo];
		switch(action.action)
		{
			case ADD_NOTE:
				actionRemoveNotes(action.data.notes, action.data.events);

			case DELETE_NOTE:
				actionPushNotes(action.data.notes, action.data.events);

			case MOVE_NOTE:
				actionRemoveNotes(action.data.movedNotes, action.data.movedEvents);
				actionPushNotes(action.data.originalNotes, action.data.originalEvents);
				onSelectNote();

			case SELECT_NOTE:
				resetSelectedNotes();
				selectedNotes = action.data.old.copy();
				if(lockedEvents) selectedNotes = selectedNotes.filter((note:MetaNote) -> !note.isEvent);
				onSelectNote();
		}
		showOutput('Undo #${currentUndo+1}: ${action.action}');
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		currentUndo++;
	}
	function redo()
	{
		if(isMovingNotes || currentUndo < 1)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.4);
			return;
		}

		currentUndo--;
		var action:UndoStruct = undoActions[currentUndo];
		switch(action.action)
		{
			case ADD_NOTE:
				actionPushNotes(action.data.notes, action.data.events);

			case DELETE_NOTE:
				actionRemoveNotes(action.data.notes, action.data.events);

			case MOVE_NOTE:
				actionRemoveNotes(action.data.originalNotes, action.data.originalEvents);
				actionPushNotes(action.data.movedNotes, action.data.movedEvents);
				onSelectNote();

			case SELECT_NOTE:
				resetSelectedNotes();
				selectedNotes = action.data.current.copy();
				if(lockedEvents) selectedNotes = selectedNotes.filter((note:MetaNote) -> !note.isEvent);
				onSelectNote();
		}
		showOutput('Redo #${currentUndo+1}: ${action.action}');
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
	}

	function actionPushNotes(dataNotes:Array<MetaNote>, dataEvents:Array<EventMetaNote>)
	{
		resetSelectedNotes();
		if(dataNotes != null && dataNotes.length > 0)
		{
			for (note in dataNotes)
			{
				if(note != null && !notes.contains(note))
				{
					notes.push(note);
					selectedNotes.push(note);
				}
			}
			notes.sort(PlayState.sortByTime);
		}
		if(dataEvents != null && dataEvents.length > 0)
		{
			for (event in dataEvents)
			{
				if(event != null && !events.contains(event))
				{
					events.push(event);
					selectedNotes.push(event);
				}
			}
			events.sort(PlayState.sortByTime);
		}
		softReloadNotes();
		forceDataUpdate = true;
	}

	function actionRemoveNotes(dataNotes:Array<MetaNote>, dataEvents:Array<EventMetaNote>)
	{
		if(dataNotes != null && dataNotes.length > 0)
		{
			for (note in dataNotes)
			{
				if(note != null)
				{
					notes.remove(note);
					selectedNotes.remove(note);

					if(note.exists)
					{
						note.colorTransform.redMultiplier = note.colorTransform.greenMultiplier = note.colorTransform.blueMultiplier = 1;
						if(note.animation.curAnim != null) note.animation.curAnim.curFrame = 0;
					}
				}

			}
		}
		if(dataEvents != null && dataEvents.length > 0)
		{
			for (event in dataEvents)
			{
				if(event != null)
				{
					trace(events.remove(event));
					selectedNotes.remove(event);

					if(event.exists)
					{
						event.colorTransform.redMultiplier = event.colorTransform.greenMultiplier = event.colorTransform.blueMultiplier = 1;
						if(event.animation.curAnim != null) event.animation.curAnim.curFrame = 0;
					}
				}
			}
		}
		softReloadNotes();
		forceDataUpdate = true; //(the "Selected" count is written again)
	}

	function actionReplaceNotes(oldNote:MetaNote, newNote:MetaNote)
	{
		for (act in undoActions)
		{
			for (field in Reflect.fields(act.data))
			{
				var fld:Array<MetaNote> = cast Reflect.field(act.data, field);
				if(fld != null && fld.length > 0)
					for (num => actNote in fld)
						if(actNote == oldNote)
							fld[num] = newNote;
			}
		}
	}

	// Ported from the old chart editor
	var wavData:Array<Array<Array<Float>>> = [[[0], [0]], [[0], [0]]];
	function updateWaveform() {
		#if (lime_cffi && !macro)
		if(curSec < 0 || curSec >= cachedSectionTimes.length || !waveformEnabled)
		{
			waveformSprite.visible = false;
			for (wave in extraWaveforms) wave.visible = false;
			return;
		}

		drawWaveform(waveformSprite, switch(waveformTarget)
		{
			case INST:
				FlxG.sound.music;
			case PLAYER:
				vocals;
			case OPPONENT:
				opponentVocals;
			default:
				null;
		}, GRID_COLUMNS_PER_PLAYER * GRID_PLAYERS);

		// (each extra character's own vocals on its field, whatever is shown on the main ones)
		for (num => wave in extraWaveforms)
		{
			var voice:FlxSound = (num < extraColumns.length) ? extraVoiceOf(extraColumns[num].tag) : null;
			wave.color = waveformSprite.color;
			if(voice != null) drawWaveform(wave, voice, GRID_COLUMNS_PER_PLAYER);
			else wave.visible = false;
		}
		#else
		waveformSprite.visible = false;
		#end
	}

	#if (lime_cffi && !macro)
	function drawWaveform(sprite:FlxSprite, sound:FlxSound, columns:Int):Void
	{
		sprite.visible = true;
		sprite.y = gridBg.y;
		var width:Int = Std.int(GRID_SIZE * columns);
		var height:Int = Std.int(gridBg.height);
		if(Std.int(sprite.height) != height && sprite.pixels != null)
		{
			sprite.pixels.dispose();
			sprite.pixels.disposeImage();
			sprite.makeGraphic(width, height, 0x00FFFFFF, sprite != waveformSprite);
		}
		sprite.pixels.fillRect(new Rectangle(0, 0, width, height), 0x00FFFFFF);

		wavData[0][0].resize(0);
		wavData[0][1].resize(0);
		wavData[1][0].resize(0);
		wavData[1][1].resize(0);

		@:privateAccess
		if (sound != null && sound._sound != null && sound._sound.__buffer != null)
		{
			var bytes:Bytes = sound._sound.__buffer.data.toBytes();
			wavData = waveformData(sound._sound.__buffer, bytes, cachedSectionTimes[curSec] - Conductor.offset, cachedSectionTimes[curSec+1] - Conductor.offset, 1, wavData, height);
		}

		// Draws
		var gSize:Int = width;
		var hSize:Int = Std.int(gSize / 2);
		var size:Float = 1;

		var leftLength:Int = (wavData[0][0].length > wavData[0][1].length ? wavData[0][0].length : wavData[0][1].length);
		var rightLength:Int = (wavData[1][0].length > wavData[1][1].length ? wavData[1][0].length : wavData[1][1].length);

		var length:Int = leftLength > rightLength ? leftLength : rightLength;

		for (index in 0...length)
		{
			var lmin:Float = FlxMath.bound(((index < wavData[0][0].length && index >= 0) ? wavData[0][0][index] : 0) * (gSize / 1.12), -hSize, hSize) / 2;
			var lmax:Float = FlxMath.bound(((index < wavData[0][1].length && index >= 0) ? wavData[0][1][index] : 0) * (gSize / 1.12), -hSize, hSize) / 2;

			var rmin:Float = FlxMath.bound(((index < wavData[1][0].length && index >= 0) ? wavData[1][0][index] : 0) * (gSize / 1.12), -hSize, hSize) / 2;
			var rmax:Float = FlxMath.bound(((index < wavData[1][1].length && index >= 0) ? wavData[1][1][index] : 0) * (gSize / 1.12), -hSize, hSize) / 2;

			sprite.pixels.fillRect(new Rectangle(hSize - (lmin + rmin), index * size, (lmin + rmin) + (lmax + rmax), size), FlxColor.WHITE);
		}
	}
	#end

	function waveformData(buffer:AudioBuffer, bytes:Bytes, time:Float, endTime:Float, multiply:Float = 1, ?array:Array<Array<Array<Float>>>, ?steps:Float):Array<Array<Array<Float>>>
	{
		#if (lime_cffi && !macro)
		if (buffer == null || buffer.data == null) return [[[0], [0]], [[0], [0]]];

		var khz:Float = (buffer.sampleRate / 1000);
		var channels:Int = buffer.channels;

		var index:Int = Std.int(time * khz);

		var samples:Float = ((endTime - time) * khz);

		if (steps == null) steps = 1280;

		var samplesPerRow:Float = samples / steps;
		var samplesPerRowI:Int = Std.int(samplesPerRow);

		var gotIndex:Int = 0;

		var lmin:Float = 0;
		var lmax:Float = 0;

		var rmin:Float = 0;
		var rmax:Float = 0;

		var rows:Float = 0;

		var simpleSample:Bool = true;//samples > 17200;
		var v1:Bool = false;

		if (array == null) array = [[[0], [0]], [[0], [0]]];

		while (index < (bytes.length - 1)) {
			if (index >= 0) {
				var byte:Int = bytes.getUInt16(index * channels * 2);

				if (byte > 65535 / 2) byte -= 65535;

				var sample:Float = (byte / 65535);

				// (without the braces the "else" was the inner "if"'s: the left side of the wave was never drawn)
				if (sample > 0) {
					if (sample > lmax) lmax = sample;
				} else if (sample < 0) {
					if (sample < lmin) lmin = sample;
				}

				if (channels >= 2) {
					byte = bytes.getUInt16((index * channels * 2) + 2);

					if (byte > 65535 / 2) byte -= 65535;

					sample = (byte / 65535);

					if (sample > 0) {
						if (sample > rmax) rmax = sample;
					} else if (sample < 0) {
						if (sample < rmin) rmin = sample;
					}
				}
			}

			v1 = samplesPerRowI > 0 ? (index % samplesPerRowI == 0) : false;
			while (simpleSample ? v1 : rows >= samplesPerRow) {
				v1 = false;
				rows -= samplesPerRow;

				gotIndex++;

				var lRMin:Float = Math.abs(lmin) * multiply;
				var lRMax:Float = lmax * multiply;

				var rRMin:Float = Math.abs(rmin) * multiply;
				var rRMax:Float = rmax * multiply;

				if (gotIndex > array[0][0].length) array[0][0].push(lRMin);
					else array[0][0][gotIndex - 1] = array[0][0][gotIndex - 1] + lRMin;

				if (gotIndex > array[0][1].length) array[0][1].push(lRMax);
					else array[0][1][gotIndex - 1] = array[0][1][gotIndex - 1] + lRMax;

				if (channels >= 2)
				{
					if (gotIndex > array[1][0].length) array[1][0].push(rRMin);
						else array[1][0][gotIndex - 1] = array[1][0][gotIndex - 1] + rRMin;

					if (gotIndex > array[1][1].length) array[1][1].push(rRMax);
						else array[1][1][gotIndex - 1] = array[1][1][gotIndex - 1] + rRMax;
				}
				else
				{
					if (gotIndex > array[1][0].length) array[1][0].push(lRMin);
						else array[1][0][gotIndex - 1] = array[1][0][gotIndex - 1] + lRMin;

					if (gotIndex > array[1][1].length) array[1][1].push(lRMax);
						else array[1][1][gotIndex - 1] = array[1][1][gotIndex - 1] + lRMax;
				}

				lmin = 0;
				lmax = 0;

				rmin = 0;
				rmax = 0;
			}

			index++;
			rows++;
			if(gotIndex > steps) break;
		}

		return array;
		#else
		return [[[0], [0]], [[0], [0]]];
		#end
	}
}
