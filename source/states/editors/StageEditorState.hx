package states.editors;

import backend.StageData;
import backend.PsychCamera;
import objects.Character;
import objects.ExtraCharacter;
import psychlua.LuaUtils;

import flixel.FlxObject;
import flixel.addons.display.FlxBackdrop;
import flixel.addons.display.FlxGridOverlay;
import flixel.math.FlxRect;
import flixel.util.FlxDestroyUtil;

import openfl.utils.Assets;

import openfl.display.Sprite;

import openfl.net.FileReference;

import openfl.events.Event;
import openfl.events.IOErrorEvent;

import psychlua.ModchartSprite;
import flash.net.FileFilter;

import states.editors.content.FileDialogHandler;
import states.editors.content.Prompt;
import states.editors.content.PreloadListSubState;
import states.editors.content.EditorMusic;
import states.editors.content.EditorMouse;

class StageEditorState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	final minZoom = 0.1;
	final maxZoom = 2;

	var gf:Character;
	var dad:Character;
	var boyfriend:Character;
	var stageJson:StageFile;

	var camGame:FlxCamera;
	public var camHUD:FlxCamera;

	var UI_stagebox:PsychUIBox;
	var UI_box:PsychUIBox;
	var spriteList_box:PsychUIBox;
	var stageSprites:Array<StageEditorMetaSprite> = [];
	/** Opened from the chart editor, to place the extra character with this tag: leaving goes back to it. */
	var chartTag:String = null;
	/** The file it was opened from or saved to. Null: none of a mod's yet, "Save" asks for one. */
	public var stagePath:String = null;
	public function new(stageToLoad:String = 'stage', cachedJson:StageFile = null, chartTag:String = null, stagePath:String = null)
	{
		this.stagePath = stagePath;
		this.chartTag = chartTag;
		lastLoadedStage = stageToLoad;
		stageJson = cachedJson;
		super();
	}

	var lastLoadedStage:String;
	var camFollow:FlxObject = new FlxObject(0, 0, 1, 1);

	var helpBg:FlxSprite;
	var helpTexts:FlxSpriteGroup;
	var posPanel:FlxSpriteGroup;
	var posXStepper:PsychUINumericStepper;
	var posYStepper:PsychUINumericStepper;
	var outputTxt:FlxText;

	var animationEditor:StageEditorAnimationSubstate;
	/** Set it to true when something changes: it's also what makes a step to undo (see `recordChange()`). */
	public var unsavedProgress(default, set):Bool = false;
	function set_unsavedProgress(value:Bool):Bool
	{
		if(value) recordPending = true;
		return unsavedProgress = value;
	}
	var fileDialog:FileDialogHandler = new FileDialogHandler();
	
	var selectionSprites:FlxSpriteGroup = new FlxSpriteGroup();
	override function create()
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

		camGame = initPsychCamera();
		camHUD = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		FlxG.cameras.add(camHUD, false);

		#if DISCORD_ALLOWED
		DiscordClient.changePresence('Stage Editor', 'Stage: ' + lastLoadedStage);
		#end

		var opened:Bool = (stageJson == null); //(else it's the one being edited, made again for another library)
		if(opened)
		{
			stageJson = StageData.getStageFile(lastLoadedStage);
			stagePath = findStagePath();
		}
		FlxG.camera.follow(null, LOCKON, 0);

		loadJsonAssetDirectory();
		gf = new Character(0, 0, shownCharacter('gf'));
		gf.visible = !(stageJson.hide_girlfriend);
		gf.scrollFactor.set(0.95, 0.95);
		dad = new Character(0, 0, shownCharacter('dad'));
		boyfriend = new Character(0, 0, shownCharacter('boyfriend'), true);

		for (i in 0...4)
		{
			var spr:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.LIME);
			spr.alpha = 0.8;
			selectionSprites.add(spr);
		}

		FlxG.camera.zoom = stageJson.defaultZoom;
		repositionGirlfriend();
		repositionDad();
		repositionBoyfriend();
		var point = focusOnTarget('boyfriend');
		FlxG.camera.scroll.set(point.x - FlxG.width/2, point.y - FlxG.height/2);

		screenUI();
		spriteCreatePopup();
		editorUI();
		
		add(camFollow);
		add(fileDialog);
		updateSpriteList();
		startHistory(opened);

		addHelpScreen();
		FlxG.mouse.visible = true;
		animationEditor = new StageEditorAnimationSubstate();

		// V-Slice's stage editor plays its music right away, getting louder slowly. The characters dance to it
		editorMusic = new EditorMusic(1, 10);
		editorMusic.onBeat = function(beat:Int)
		{
			for (char in [gf, dad, boyfriend])
				if(char != null && char.danceEveryNumBeats > 0 && beat % char.danceEveryNumBeats == 0 && !char.getAnimationName().startsWith('sing'))
					char.dance();
		};
		add(editorMusic);

		states.editors.content.ChartEditorStyle.styleEditor(this); //(the editors' look)
		super.create();
	}

	// Who is shown on a spot ("gf", "dad" or "boyfriend"): the chart's when it was opened from one, else what the stage remembers
	function shownCharacter(spot:String):String
	{
		if(chartTag != null && PlayState.SONG != null)
		{
			var id:String = switch(spot) { case 'gf': PlayState.SONG.gfVersion; case 'dad': PlayState.SONG.player2; default: PlayState.SONG.player1; }
			if(Character.characterExists(id)) return id;
		}
		return rememberedCharacter(spot);
	}

	function rememberedCharacter(spot:String):String
	{
		var id:String = (stageJson._editorMeta != null) ? Reflect.field(stageJson._editorMeta, spot) : null;
		return (id != null && id.length > 0) ? id : (spot == 'boyfriend' ? 'bf' : spot);
	}

	// The file of the stage in a mod. The game's own ones aren't written over, and a V-Slice stage isn't a file of this format
	function findStagePath():String
	{
		#if MODS_ALLOWED
		if(stageJson != null && stageJson.vslice != null) return null;
		var path:String = Paths.getPath('stages/$lastLoadedStage.json', TEXT, null, true);
		if(path != null && path.startsWith(Paths.mods()) && FileSystem.exists(path)) return path;
		#end
		return null;
	}

	function loadJsonAssetDirectory()
	{
		var directory:String = 'shared';
		var weekDir:String = stageJson.directory;
		if (weekDir != null && weekDir.length > 0 && weekDir != '') directory = weekDir;

		Paths.setCurrentLevel(directory);
		trace('Setting asset folder to ' + directory);
	}

	var showSelectionQuad:Bool = true;
	function addHelpScreen()
	{
		#if FLX_DEBUG
		var btn = 'F3';
		#else
		var btn = 'F2';
		#end

		var str:Array<String> = ["E/Q/Mouse Wheel - Camera Zoom In/Out",
			"J/K/L/I/Middle Click - Move Camera",
			"R - Reset Camera Zoom",
			"Click - Select, Click and Drag - Move it (W/S - Previous/Next Object)",
			"Arrow Keys/Mouse & Right Click - Move Object",
			"Ctrl + Z/Y - Undo/Redo",
			"Ctrl + S - Save, Ctrl + Shift + S - Save As",
			"Ctrl + D - Duplicate, Delete - Delete Object",
			"Page Up/Down - Bring Object Forward/Send it Back",
			"H - Hide/Show Object (only here)",
			"",
			'$btn - Toggle HUD',
			"F12 - Toggle Selection Rectangle",
			"Hold Shift - Move Objects and Camera 4x faster",
			"Hold Control - Move Objects pixel-by-pixel and Camera 4x slower"
		];

		helpBg = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		helpBg.scale.set(FlxG.width, FlxG.height);
		helpBg.updateHitbox();
		helpBg.alpha = 0.6;
		helpBg.cameras = [camHUD];
		helpBg.active = helpBg.visible = false;
		add(helpBg);

		helpTexts = new FlxSpriteGroup();
		helpTexts.cameras = [camHUD];
		for (i => txt in str)
		{
			if(txt.length < 1) continue;

			var helpText:FlxText = new FlxText(0, 0, 680, txt, 16);
			helpText.setFormat(null, 16, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
			helpText.borderColor = FlxColor.BLACK;
			helpText.scrollFactor.set();
			helpText.borderSize = 1;
			helpText.screenCenter();
			add(helpText);
			helpText.y += ((i - str.length/2) * 30) + 16;
			helpText.active = false;
			helpTexts.add(helpText);
		}
		helpTexts.active = helpTexts.visible = false;
		add(helpTexts);
	}

	function updateSpriteList()
	{
		for (spr in stageSprites)
			if(!spr.isCharacter()) spr.sprite = FlxDestroyUtil.destroy(spr.sprite);

		stageSprites = [];
		dragSprite = null;
		dragExtra = false;
		if(stageJson.objects != null)
			for (data in stageJson.objects)
			{
				var meta:StageEditorMetaSprite = (data != null) ? makeMeta(data) : null;
				if(meta != null) stageSprites.push(meta);
			}

		for (character in ['gf', 'dad', 'boyfriend'])
			if(!hasCharacter(character))
				stageSprites.push(new StageEditorMetaSprite({type: character}, Reflect.field(this, character)));

		updateSpriteListRadio();
	}

	function hasCharacter(type:String):Bool
	{
		for (spr in stageSprites) if(spr.type == type) return true;
		return false;
	}

	// One at a time: objects with the same name are all here. One that can't be shown (its image is missing, it's a kind from
	// another engine) keeps its place on the list and its data on the file
	function makeMeta(data:Dynamic):StageEditorMetaSprite
	{
		var type:String = data.type;
		if(type != null && StageData.reservedNames.contains(type))
		{
			type = type.replace('Group', '');
			return hasCharacter(type) ? null : new StageEditorMetaSprite(data, Reflect.field(this, type), type);
		}

		if(data.name == null) data.name = findUnoccupiedName();
		var sprite:FlxSprite = null;
		try
		{
			for (made in StageData.addObjectsToState([data], null, null, null, null, true)) sprite = made;
		}
		catch(e:Dynamic) trace('Could not show the object "${data.name}": $e');
		if(sprite == null)
		{
			sprite = new ModchartSprite(data.x != null ? data.x : 0, data.y != null ? data.y : 0);
			sprite.makeGraphic(1, 1, FlxColor.TRANSPARENT);
		}
		return new StageEditorMetaSprite(data, sprite);
	}

	var spriteListRadioGroup:PsychUIRadioGroup;
	var focusRadioGroup:PsychUIRadioGroup;

	function screenUI()
	{
		var lowQualityCheckbox:PsychUICheckBox = null;
		var highQualityCheckbox:PsychUICheckBox = null;
		function visibilityFilterUpdate()
		{
			curFilters = 0;
			if(lowQualityCheckbox.checked) curFilters |= LOW_QUALITY;
			if(highQualityCheckbox.checked) curFilters |= HIGH_QUALITY;
		}

		spriteList_box = new PsychUIBox(25, 40, 250, 200, ['Sprite List']);
		spriteList_box.scrollFactor.set();
		spriteList_box.cameras = [camHUD];
		add(spriteList_box);
		addSpriteListBox();

		var bg:FlxSprite = new FlxSprite(0, FlxG.height - 60).makeGraphic(1, 1, FlxColor.BLACK);
		bg.cameras = [camHUD];
		bg.alpha = 0.4;
		bg.scale.set(FlxG.width, FlxG.height - bg.y);
		bg.updateHitbox();
		add(bg);
		
		var tipText:FlxText = new FlxText(0, FlxG.height - 44, 300, 'Press F1 for Help', 20);
		tipText.alignment = CENTER;
		tipText.cameras = [camHUD];
		tipText.scrollFactor.set();
		tipText.screenCenter(X);
		tipText.active = false;
		add(tipText);

		var targetTxt:FlxText = new FlxText(30, FlxG.height - 52, 300, 'Camera Target', 16);
		targetTxt.alignment = CENTER;
		targetTxt.cameras = [camHUD];
		targetTxt.scrollFactor.set();
		targetTxt.active = false;
		add(targetTxt);

		focusRadioGroup = new PsychUIRadioGroup(targetTxt.x, FlxG.height - 24, ['dad', 'boyfriend', 'gf'], 10, 0, true);
		focusRadioGroup.onClick = function() {
			extraFocus = false;
			//trace('Changed focus to $target');
			var point = focusOnTarget(focusRadioGroup.labels[focusRadioGroup.checked]);
			camFollow.setPosition(point.x, point.y);
			FlxG.camera.target = camFollow;
		}
		focusRadioGroup.radios[0].label = 'Opponent';
		focusRadioGroup.radios[1].label = 'Boyfriend';
		focusRadioGroup.radios[2].label = 'Girlfriend';

		for (radio in focusRadioGroup.radios)
			radio.text.size = 11;
		
		focusRadioGroup.cameras = [camHUD];
		add(focusRadioGroup);

		lowQualityCheckbox = new PsychUICheckBox(FlxG.width - 240, FlxG.height - 36, 'Can see Low Quality Sprites?', 90);
		lowQualityCheckbox.cameras = [camHUD];
		lowQualityCheckbox.onClick = visibilityFilterUpdate;
		lowQualityCheckbox.checked = false;
		add(lowQualityCheckbox);

		highQualityCheckbox = new PsychUICheckBox(FlxG.width - 120, FlxG.height - 36, 'Can see High Quality Sprites?', 90);
		highQualityCheckbox.cameras = [camHUD];
		highQualityCheckbox.onClick = visibilityFilterUpdate;
		highQualityCheckbox.checked = true;
		add(highQualityCheckbox);
		overlayUI = [bg, lowQualityCheckbox, highQualityCheckbox];
		visibilityFilterUpdate();

		// Where what's selected is, to see it and to write it
		posPanel = new FlxSpriteGroup(FlxG.width / 2 - 125, 44);
		var posBg:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		posBg.alpha = 0.6;
		posBg.scale.set(250, 28);
		posBg.updateHitbox();
		posPanel.add(posBg);
		posPanel.add(new FlxText(8, 8, 20, 'X:'));
		posPanel.add(new FlxText(130, 8, 20, 'Y:'));
		posXStepper = new PsychUINumericStepper(26, 6, 5, 0, -100000, 100000, 2, 90);
		posYStepper = new PsychUINumericStepper(148, 6, 5, 0, -100000, 100000, 2, 90);
		posXStepper.onValueChange = posYStepper.onValueChange = function()
		{
			if(picked == null) return;
			var char:Character = picked.isCharacter() ? cast picked.sprite : null;
			setSpritePosition(picked, posXStepper.value + (char != null ? char.positionArray[0] : 0), posYStepper.value + (char != null ? char.positionArray[1] : 0));
			_updateCamera();
		};
		posPanel.add(posXStepper);
		posPanel.add(posYStepper);
		posPanel.cameras = [camHUD];
		posPanel.visible = posPanel.active = false;
		add(posPanel);

		outputTxt = new FlxText(0, 0, 800, '', 24);
		outputTxt.alignment = CENTER;
		outputTxt.borderStyle = OUTLINE_FAST;
		outputTxt.borderSize = 1;
		outputTxt.cameras = [camHUD];
		outputTxt.screenCenter();
		outputTxt.alpha = 0;
		add(outputTxt);
	}

	function addSpriteListBox()
	{
		var tab_group = spriteList_box.getTab('Sprite List').menu;
		spriteListRadioGroup = new PsychUIRadioGroup(10, 10, [], 25, 18, false, 200);
		spriteListRadioGroup.cameras = [camHUD];
		spriteListRadioGroup.onClick = function() {
			selectSprite(stageSprites[stageSprites.length - 1 - (spriteListRadioGroup.curScroll + spriteListRadioGroup.checked)], false);
		}
		tab_group.add(spriteListRadioGroup);
		
		var buttonX = spriteList_box.x + spriteList_box.width - 10;
		var buttonY = spriteListRadioGroup.y - 30;
		var buttonMoveUp:PsychUIButton = new PsychUIButton(buttonX, buttonY, 'Move Up', function() moveSelected(1));
		buttonMoveUp.cameras = [camHUD];
		tab_group.add(buttonMoveUp);

		var buttonMoveDown:PsychUIButton = new PsychUIButton(buttonX, buttonY + 30, 'Move Down', function() moveSelected(-1));
		buttonMoveDown.cameras = [camHUD];
		tab_group.add(buttonMoveDown);
		
		var buttonCreate:PsychUIButton = new PsychUIButton(buttonX, buttonY + 60, 'New', function() createPopup.visible = createPopup.active = true);
		buttonCreate.cameras = [camHUD];
		buttonCreate.normalStyle.bgColor = FlxColor.GREEN;
		buttonCreate.normalStyle.textColor = FlxColor.WHITE;
		tab_group.add(buttonCreate);

		var buttonDuplicate:PsychUIButton = new PsychUIButton(buttonX, buttonY + 90, 'Duplicate', duplicateSelected);
		buttonDuplicate.cameras = [camHUD];
		buttonDuplicate.normalStyle.bgColor = FlxColor.BLUE;
		buttonDuplicate.normalStyle.textColor = FlxColor.WHITE;
		tab_group.add(buttonDuplicate);
	
		var buttonDelete:PsychUIButton = new PsychUIButton(buttonX, buttonY + 120, 'Delete', deleteSelected);
		buttonDelete.cameras = [camHUD];
		buttonDelete.normalStyle.bgColor = FlxColor.RED;
		buttonDelete.normalStyle.textColor = FlxColor.WHITE;
		tab_group.add(buttonDelete);

		listButtons = [buttonMoveUp, buttonMoveDown, buttonCreate, buttonDuplicate, buttonDelete];
	}

	var listButtons:Array<FlxSprite> = [];
	var overlayUI:Array<FlxSprite> = [];

	// Forward (1) or back (-1) among the objects, which are drawn from the first to the last
	function moveSelected(by:Int):Void
	{
		var index:Int = stageSprites.indexOf(picked);
		if(index < 0) return;
		var to:Int = Std.int(FlxMath.bound(index + by, 0, stageSprites.length - 1));
		if(to == index) return;

		stageSprites.remove(picked);
		stageSprites.insert(to, picked);
		updateSpriteListRadio();
		unsavedProgress = true;
	}

	function duplicateSelected():Void
	{
		var spr:StageEditorMetaSprite = getSelected();
		if(spr == null) return;

		var data:Dynamic = haxe.Json.parse(haxe.Json.stringify(spr.formatToJson()));
		data.name = findUnoccupiedName('${spr.name}_copy');
		var copy:StageEditorMetaSprite = makeMeta(data);
		if(copy != null) insertMeta(copy);
	}

	function deleteSelected():Void
	{
		var spr:StageEditorMetaSprite = getSelected();
		if(spr == null) return;

		var index:Int = stageSprites.indexOf(spr);
		stageSprites.remove(spr);
		picked = null;
		spr.sprite = FlxDestroyUtil.destroy(spr.sprite);
		updateSpriteListRadio();
		selectSprite(stageSprites[Std.int(Math.min(index, stageSprites.length - 1))]);
		unsavedProgress = true;
	}

	// Out of the way to work on what's behind it. Not saved
	function hideSelected():Void
	{
		if(picked == null) return;
		picked.visible = !picked.visible;
		updateSpriteListRadio();
	}

	function showOutput(txt:String, isError:Bool = false)
	{
		outputTxt.color = isError ? FlxColor.RED : FlxColor.WHITE;
		outputTxt.text = txt;
		outputTime = 3;
		
		if(isError) FlxG.sound.play(Paths.sound('cancelMenu'), 0.4);
		else FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
	}

	var createPopup:FlxSpriteGroup;
	function findUnoccupiedName(prefix = 'sprite')
	{
		var num:Int = 1;
		var name:String = 'unnamed';
		while(true)
		{
			var cantUseName:Bool = false;
			
			name = prefix + num;
			for (basic in stageSprites)
			{
				if(basic.name == name)
				{
					cantUseName = true;
					break;
				}
			}
			
			if(cantUseName)
			{
				num++;
				continue;
			}
			break;
		}
		return name;
	}

	// In front of the one selected, or of everything
	function insertMeta(meta:StageEditorMetaSprite):Void
	{
		var index:Int = stageSprites.indexOf(picked);
		stageSprites.insert(index < 0 ? stageSprites.length : index + 1, meta);
		createPopup.visible = createPopup.active = false;
		updateSpriteListRadio();
		selectSprite(meta);
		unsavedProgress = true;
	}

	function spriteCreatePopup()
	{
		createPopup = new FlxSpriteGroup();
		createPopup.cameras = [camHUD];
		
		var bg:FlxSprite = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		bg.alpha = 0.6;
		bg.scale.set(300, 240);
		bg.updateHitbox();
		bg.screenCenter();
		createPopup.add(bg);

		var txt:FlxText = new FlxText(0, bg.y + 10, 180, 'New Sprite', 24);
		txt.screenCenter(X);
		txt.alignment = CENTER;
		createPopup.add(txt);

		var btnY = 320;
		var btn:PsychUIButton = new PsychUIButton(0, btnY, 'No Animation', function() loadImage('sprite'));
		btn.screenCenter(X);
		createPopup.add(btn);

		btnY += 50;
		var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Animated', function() loadImage('animatedSprite'));
		btn.screenCenter(X);
		createPopup.add(btn);

		btnY += 50;
		var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Solid Color', function() {
			var meta:StageEditorMetaSprite = new StageEditorMetaSprite({type: 'square', scale: [200, 200], name: findUnoccupiedName()}, new ModchartSprite());
			meta.sprite.makeGraphic(1, 1, FlxColor.WHITE);
			meta.sprite.scale.set(200, 200);
			meta.sprite.updateHitbox();
			meta.sprite.screenCenter();
			insertMeta(meta);
		});
		btn.screenCenter(X);
		createPopup.add(btn);
		add(createPopup);
		createPopup.visible = createPopup.active = false;
	}
	
	function updateSpriteListRadio()
	{
		if(picked != null && !stageSprites.contains(picked)) picked = null;

		var nameList:Array<String> = [];
		for (spr in stageSprites)
		{
			var label:String = switch(spr.type)
			{
				case 'gf': '- Girlfriend -';
				case 'boyfriend': '- Boyfriend -';
				case 'dad': '- Opponent -';
				default: spr.name;
			}
			// (the girlfriend is hidden by the stage's own option too)
			if(!spr.visible && (spr.type != 'gf' || stageJson.hide_girlfriend != true)) label += ' (hidden)';
			nameList.push(label);
		}
		nameList.reverse();
		spriteListRadioGroup.labels = nameList;
		showPickedOnList(true);

		final maxNum:Int = 19;
		spriteList_box.resize(250, Std.int(Math.min(maxNum, spriteListRadioGroup.labels.length) * 25 + 35));
	}

	// The list only has the objects that fit: which one is selected is `picked`, and the list shows it if it's one of them
	var listScroll:Int = 0;
	function showPickedOnList(reveal:Bool = false):Void
	{
		var list:PsychUIRadioGroup = spriteListRadioGroup;
		var index:Int = (picked != null) ? stageSprites.length - 1 - stageSprites.indexOf(picked) : -1;
		if(reveal && index > -1)
		{
			if(index < list.curScroll) list.curScroll = index;
			else if(index >= list.curScroll + list.maxItems) list.curScroll = index - list.maxItems + 1;
		}

		var at:Int = index - list.curScroll;
		if(index < 0 || at < 0 || at >= list.radios.length) at = -1;
		if(reveal || list.checked != at || list.curScroll != listScroll) list.checked = at;
		listScroll = list.curScroll;
	}

	function editorUI()
	{
		UI_box = new PsychUIBox(FlxG.width - 225, 10, 200, 400, ['Meta', 'Data', 'Object', 'Extras']);
		UI_box.cameras = [camHUD];
		UI_box.scrollFactor.set();
		add(UI_box);
		UI_box.selectedName = 'Data';

		UI_stagebox = new PsychUIBox(FlxG.width - 275, 25, 250, 130, ['Stage']);
		UI_stagebox.cameras = [camHUD];
		UI_stagebox.scrollFactor.set();
		add(UI_stagebox);
		UI_box.y += UI_stagebox.y + UI_stagebox.height;

		addDataTab();
		addObjectTab();
		addMetaTab();
		addExtraTab();
		addStageTab();
		if(chartTag != null) UI_box.selectedName = 'Extras';
	}

	// Only stage anchors are saved. A preview is never added to the stage's object list.
	var extraList:PsychUIDropDownMenu;
	var extraTag:PsychUIInputText;
	var extraPreviewList:PsychUIDropDownMenu;
	var extraPreview:Character;
	var extraPlace:ExtraPosition;
	var extraSteps:Array<PsychUINumericStepper> = [];
	var extraFocus:Bool = false;
	var extraBehind:PsychUICheckBox;

	function addExtraTab():Void
	{
		var tab = UI_box.getTab('Extras').menu;
		tab.add(new FlxText(10, 9, 180, Language.getPhrase('stage_extra_tags', 'Stage tags')));
		extraList = new PsychUIDropDownMenu(10, 25, [''], (i, tag) -> selectExtraPlace(tag), 150);
		tab.add(new FlxText(10, 58, 180, Language.getPhrase('stage_extra_new', 'New chart tag')));
		extraTag = new PsychUIInputText(10, 74, 168);
		tab.add(extraTag);
		tab.add(new PsychUIButton(10, 102, Language.getPhrase('stage_extra_add', 'Add'), addExtraPlace));
		tab.add(new PsychUIButton(100, 102, Language.getPhrase('stage_extra_remove', 'Remove'), removeExtraPlace));
		tab.add(new FlxText(10, 136, 180, Language.getPhrase('stage_extra_xy', 'Position X / Y')));
		tab.add(new FlxText(10, 184, 180, Language.getPhrase('stage_extra_cam', 'Camera X / Y')));
		for(i in 0...4)
		{
			var step = new PsychUINumericStepper(10 + (i % 2) * 90, 152 + Std.int(i / 2) * 48, 10, 0, -100000, 100000, 2, 52);
			step.onValueChange = editExtraPlace;
			extraSteps.push(step);
			tab.add(step);
		}
		tab.add(new FlxText(10, 232, 180, Language.getPhrase('stage_extra_preview', 'Preview character')));
		extraPreviewList = new PsychUIDropDownMenu(10, 248, oppDropdown.list.copy(), function(i, id) {
			if(extraPlace != null) previewExtra(id);
		}, 150);
		tab.add(new PsychUIButton(10, 278, Language.getPhrase('stage_extra_focus', 'Focus camera'), focusExtra, 170));
		extraBehind = new PsychUICheckBox(10, 306, Language.getPhrase('stage_extra_behind', 'Behind the main character'), 150, function()
		{
			if(extraPlace == null) return;
			extraPlace.behind = extraBehind.checked;
			editExtraPlace();
		});
		tab.add(extraBehind);
		tab.add(new FlxText(10, 332, 178, Language.getPhrase('stage_extra_hint', "The chart's extra characters are on the list. Saved with the stage, by tag.")));
		tab.add(extraPreviewList);
		tab.add(extraList);
		reloadExtraPlaces(chartTag);
	}

	function reloadExtraPlaces(?tag:String):Void
	{
		var tags:Array<String> = [];
		if(stageJson.vslice == null && Std.isOfType(stageJson.extraPositions, Array))
			for(place in stageJson.extraPositions)
				if(place != null && place.tag != null) tags.push(place.tag);
		// (the ones of the chart being edited are there too, where they stand now: moving one gives it a place on this stage)
		if(stageJson.vslice == null)
			for(entry in ExtraCharacter.listOf(PlayState.SONG))
				if(!tags.contains(entry.tag)) tags.push(entry.tag);
		extraList.list = tags.length > 0 ? tags : [''];
		extraTag.text = '';
		selectExtraPlace(tag != null ? tag : tags[0]);
	}

	function selectExtraPlace(tag:String):Void
	{
		extraFocus = false;
		extraPlace = (tag == null || tag.length < 1) ? null : StageData.extraPosition(stageJson, tag);
		if(extraPlace == null && chartExtra(tag) != null) extraPlace = newExtraPlace(tag);
		extraList.selectedLabel = extraPlace != null ? tag : '';
		var values:Array<Null<Float>> = extraPlace == null ? [0, 0, 0, 0] :
			[extraPlace.x + chartOffset(tag, 0), extraPlace.y + chartOffset(tag, 1), StageData.cameraOffset(extraPlace, 0), StageData.cameraOffset(extraPlace, 1)];
		for(i => step in extraSteps)
		{
			step.active = extraPlace != null;
			step.value = values[i] != null && Math.isFinite(values[i]) ? values[i] : 0;
		}
		extraPreviewList.active = extraBehind.active = extraPlace != null;
		extraBehind.checked = extraPlace != null && standsBehind();
		extraPreview = FlxDestroyUtil.destroy(extraPreview);
		if(extraPlace == null) { extraPreviewList.selectedLabel = ''; return; }
		var id = dad.curCharacter;
		var entry = chartExtra(tag);
		if(entry != null && Character.characterExists(entry.character)) id = entry.character;
		// Loading a stage should not also load another character unless this tab is opened.
		if(!extraPreviewList.list.contains(id)) extraPreviewList.list = extraPreviewList.list.concat([id]);
		extraPreviewList.selectedLabel = id;
	}

	// What the chart being edited says about an extra character (null: it has none with that tag)
	function chartExtra(tag:String):ExtraCharacterFile
	{
		if(tag != null)
			for(entry in ExtraCharacter.listOf(PlayState.SONG))
				if(entry.tag == tag) return entry;
		return null;
	}

	// The song adds what its chart moves the character to the place the stage gives it. The fields show both together, where it
	// really stands, and only the stage's part is saved
	function chartOffset(tag:String, axis:Int):Float
	{
		var entry = chartExtra(tag);
		var value:Null<Float> = entry == null ? null : (axis == 0 ? entry.x : entry.y);
		return value != null && Math.isFinite(value) ? value : 0;
	}

	// The main character it stands next to, as the song does it (with no girlfriend: the opponent)
	function extraMain(tag:String):String
	{
		var entry = chartExtra(tag);
		if(entry != null && entry.side == 'player') return 'boyfriend';
		return (entry != null && entry.side == 'gf' && !stageJson.hide_girlfriend) ? 'gf' : 'dad';
	}

	// Where it stands with no place of its own. It's not on the stage until it's changed or added
	function newExtraPlace(tag:String):ExtraPosition
	{
		var base = switch(extraMain(tag)) { case 'boyfriend': stageJson.boyfriend; case 'gf': stageJson.girlfriend; default: stageJson.opponent; }
		return {tag: tag, x: base[0], y: base[1], camera: [0, 0]};
	}

	function standsBehind():Bool
	{
		if(extraPlace.behind != null) return extraPlace.behind == true;
		var entry = chartExtra(extraPlace.tag);
		return entry != null && entry.behind == true;
	}

	function previewExtra(id:String):Void
	{
		if(id == null || id.length == 0 || extraPlace == null) return;
		extraPreview = FlxDestroyUtil.destroy(extraPreview);
		extraPreview = new Character(0, 0, id, extraMain(extraPlace.tag) == 'boyfriend');
		positionExtraPreview();
	}

	function positionExtraPreview():Void
	{
		if(extraPreview == null || extraPlace == null) return;
		extraPreview.setPosition(extraSteps[0].value + extraPreview.positionArray[0], extraSteps[1].value + extraPreview.positionArray[1]);
		if(extraFocus) focusExtra();
	}

	function focusExtra():Void
	{
		if(extraPreview == null) return;
		extraFocus = true;
		focusRadioGroup.checked = -1;
		var point = ExtraCharacter.cameraPoint(extraPreview, extraPlace);
		camFollow.setPosition(point.x, point.y);
		point.put();
		FlxG.camera.target = camFollow;
	}

	function addExtraPlace():Void
	{
		var tag = extraTag.text.trim();
		if(stageJson.vslice != null) { showOutput(Language.getPhrase('stage_extra_psych', 'Only available on Psych stages.'), true); return; }
		if(!ExtraCharacter.validTag(tag) || StageData.extraPosition(stageJson, tag) != null)
		{
			showOutput(Language.getPhrase('stage_extra_invalid', 'Enter a unique, valid chart tag.'), true);
			return;
		}
		keepExtraPlace(newExtraPlace(tag));
		reloadExtraPlaces(tag);
	}

	function keepExtraPlace(place:ExtraPosition):Void
	{
		if(!Std.isOfType(stageJson.extraPositions, Array)) stageJson.extraPositions = [];
		if(!stageJson.extraPositions.contains(place)) stageJson.extraPositions.push(place);
		unsavedProgress = true;
	}

	function removeExtraPlace():Void
	{
		if(extraPlace == null || !Std.isOfType(stageJson.extraPositions, Array) || !stageJson.extraPositions.contains(extraPlace)) return;
		stageJson.extraPositions.remove(extraPlace);
		if(stageJson.extraPositions.length == 0) Reflect.deleteField(stageJson, 'extraPositions');
		unsavedProgress = true;
		reloadExtraPlaces();
	}

	function editExtraPlace():Void
	{
		if(extraPlace == null) return;
		extraPlace.x = extraSteps[0].value - chartOffset(extraPlace.tag, 0);
		extraPlace.y = extraSteps[1].value - chartOffset(extraPlace.tag, 1);
		extraPlace.camera = [extraSteps[2].value, extraSteps[3].value];
		keepExtraPlace(extraPlace);
		positionExtraPreview();
	}

	var directoryDropDown:PsychUIDropDownMenu;
	var uiInputText:PsychUIInputText;
	var hideGirlfriendCheckbox:PsychUICheckBox;
	var zoomStepper:PsychUINumericStepper;
	var cameraSpeedStepper:PsychUINumericStepper;
	var camDadStepperX:PsychUINumericStepper;
	var camDadStepperY:PsychUINumericStepper;
	var camGfStepperX:PsychUINumericStepper;
	var camGfStepperY:PsychUINumericStepper;
	var camBfStepperX:PsychUINumericStepper;
	var camBfStepperY:PsychUINumericStepper;

	function addDataTab()
	{
		var tab_group = UI_box.getTab('Data').menu;

		var objX = 10;
		var objY = 20;
		tab_group.add(new FlxText(objX, objY - 18, 150, 'Compiled Assets:'));

		var folderList:Array<String> = [''];
		#if sys
		for (folder in FileSystem.readDirectory('assets/'))
			if(FileSystem.isDirectory('assets/$folder') && folder != 'shared' && !Mods.ignoreModFolders.contains(folder))
				folderList.push(folder);
		#end

		directoryDropDown = new PsychUIDropDownMenu(objX, objY, folderList, function(sel:Int, selected:String) {
			if(recordPending) recordChange();
			stageJson.directory = selected;
			saveObjectsToJson();
			FlxTransitionableState.skipNextTransIn = FlxTransitionableState.skipNextTransOut = true;
			MusicBeatState.switchState(new StageEditorState(lastLoadedStage, stageJson, chartTag, stagePath));
		});
		directoryDropDown.selectedLabel = stageJson.directory;

		objY += 50;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'UI Style:'));
		uiInputText = new PsychUIInputText(objX, objY, 100, stageJson.stageUI != null ? stageJson.stageUI : '', 8);
		uiInputText.onChange = function(old:String, cur:String) stageJson.stageUI = uiInputText.text;

		objY += 30;
		hideGirlfriendCheckbox = new PsychUICheckBox(objX, objY, 'Hide Girlfriend?', 100);
		hideGirlfriendCheckbox.onClick = function()
		{
			stageJson.hide_girlfriend = hideGirlfriendCheckbox.checked;
			gf.visible = !hideGirlfriendCheckbox.checked;
			if(focusRadioGroup.checked > -1)
			{
				var point = focusOnTarget(focusRadioGroup.labels[focusRadioGroup.checked]);
				camFollow.setPosition(point.x, point.y);
			}
		};
		hideGirlfriendCheckbox.checked = !gf.visible;

		objY += 50;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Camera Offsets:'));

		objY += 20;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Opponent:'));

		var cx:Float = 0;
		var cy:Float = 0;
		if(stageJson.camera_opponent != null && stageJson.camera_opponent.length > 1)
		{
			cx = stageJson.camera_opponent[0];
			cy = stageJson.camera_opponent[1];
		}
		camDadStepperX = new PsychUINumericStepper(objX, objY, 50, cx, -10000, 10000, 0);
		camDadStepperY = new PsychUINumericStepper(objX + 80, objY, 50, cy, -10000, 10000, 0);
		camDadStepperX.onValueChange = camDadStepperY.onValueChange = function() {
			if(stageJson.camera_opponent == null) stageJson.camera_opponent = [0, 0];
			stageJson.camera_opponent[0] = camDadStepperX.value;
			stageJson.camera_opponent[1] = camDadStepperY.value;
			_updateCamera();
		};

		objY += 40;
		var cx:Float = 0;
		var cy:Float = 0;
		if(stageJson.camera_girlfriend != null && stageJson.camera_girlfriend.length > 1)
		{
			cx = stageJson.camera_girlfriend[0];
			cy = stageJson.camera_girlfriend[1];
		}
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Girlfriend:'));
		camGfStepperX = new PsychUINumericStepper(objX, objY, 50, cx, -10000, 10000, 0);
		camGfStepperY = new PsychUINumericStepper(objX + 80, objY, 50, cy, -10000, 10000, 0);
		camGfStepperX.onValueChange = camGfStepperY.onValueChange = function() {
			if(stageJson.camera_girlfriend == null) stageJson.camera_girlfriend = [0, 0];
			stageJson.camera_girlfriend[0] = camGfStepperX.value;
			stageJson.camera_girlfriend[1] = camGfStepperY.value;
			_updateCamera();
		};

		objY += 40;
		var cx:Float = 0;
		var cy:Float = 0;
		if(stageJson.camera_boyfriend != null && stageJson.camera_boyfriend.length > 1)
		{
			cx = stageJson.camera_boyfriend[0];
			cy = stageJson.camera_boyfriend[1];
		}
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Boyfriend:'));
		camBfStepperX = new PsychUINumericStepper(objX, objY, 50, cx, -10000, 10000, 0);
		camBfStepperY = new PsychUINumericStepper(objX + 80, objY, 50, cy, -10000, 10000, 0);
		camBfStepperX.onValueChange = camBfStepperY.onValueChange = function() {
			if(stageJson.camera_boyfriend == null) stageJson.camera_boyfriend = [0, 0];
			stageJson.camera_boyfriend[0] = camBfStepperX.value;
			stageJson.camera_boyfriend[1] = camBfStepperY.value;
			_updateCamera();
		};

		objY += 50;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Camera Data:'));
		objY += 20;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Zoom:'));
		zoomStepper = new PsychUINumericStepper(objX, objY, 0.05, stageJson.defaultZoom, minZoom, maxZoom, 2);
		zoomStepper.onValueChange = function() {
			stageJson.defaultZoom = zoomStepper.value;
			FlxG.camera.zoom = stageJson.defaultZoom;
		};

		tab_group.add(new FlxText(objX + 80, objY - 18, 100, 'Speed:'));
		cameraSpeedStepper = new PsychUINumericStepper(objX + 80, objY, 0.1, stageJson.camera_speed != null ? stageJson.camera_speed : 1, 0, 10, 2);
		cameraSpeedStepper.onValueChange = function() {
			stageJson.camera_speed = cameraSpeedStepper.value;
			FlxG.camera.followLerp = 0.04 * stageJson.camera_speed;
		};
		FlxG.camera.followLerp = 0.04 * cameraSpeedStepper.value;

		tab_group.add(hideGirlfriendCheckbox);
		tab_group.add(camDadStepperX);
		tab_group.add(camDadStepperY);
		tab_group.add(camGfStepperX);
		tab_group.add(camGfStepperY);
		tab_group.add(camBfStepperX);
		tab_group.add(camBfStepperY);
		tab_group.add(zoomStepper);
		tab_group.add(cameraSpeedStepper);
		
		tab_group.add(uiInputText);
		tab_group.add(directoryDropDown);
	}
	
	function _updateCamera()
	{
		if(focusRadioGroup.checked > -1)
		{
			var point = focusOnTarget(focusRadioGroup.labels[focusRadioGroup.checked]);
			camFollow.setPosition(point.x, point.y);
		}
	}

	var colorInputText:PsychUIInputText;
	var nameInputText:PsychUIInputText;
	var imgTxt:FlxText;

	var scaleStepperX:PsychUINumericStepper;
	var scaleStepperY:PsychUINumericStepper;
	var scrollStepperX:PsychUINumericStepper;
	var scrollStepperY:PsychUINumericStepper;
	var angleStepper:PsychUINumericStepper;
	var alphaStepper:PsychUINumericStepper;

	var antialiasingCheckbox:PsychUICheckBox;
	var flipXCheckBox:PsychUICheckBox;
	var flipYCheckBox:PsychUICheckBox;
	var lowQualityCheckbox:PsychUICheckBox;
	var highQualityCheckbox:PsychUICheckBox;

	/** What's selected: one of the stage's objects, or a character. */
	var picked:StageEditorMetaSprite = null;
	function getSelected(blockReserved:Bool = true)
		return (picked != null && (!blockReserved || !picked.isCharacter())) ? picked : null;

	function addObjectTab()
	{
		var tab_group = UI_box.getTab('Object').menu;

		var objX = 10;
		var objY = 30;
		tab_group.add(new FlxText(objX, objY - 18, 150, 'Name (for Lua/HScript):'));
		nameInputText = new PsychUIInputText(objX, objY, 120, '', 8);
		nameInputText.customFilterPattern = ~/[^a-zA-Z0-9_\-]*/g;
		nameInputText.onChange = function(old:String, cur:String) {
			// change name
			var selected = getSelected();
			if(selected != null)
			{
				var changedName:String = nameInputText.text;
				if(changedName.length < 1)
				{
					showOutput('Sprite name cannot be empty!', true);
					return;
				}
				
				if(StageData.reservedNames.contains(changedName))
				{
					showOutput('To avoid conflicts, this name cannot be used!', true);
					return;
				}

				for (basic in stageSprites)
				{
					if (selected != basic && basic.name == changedName)
					{
						showOutput('Name "$changedName" is already in use!', true);
						return;
					}
				}

				selected.name = changedName;
				updateSpriteListRadio();
				outputTime = 0;
				outputTxt.alpha = 0;
			}
		};
		tab_group.add(nameInputText);

		objY += 35;
		imgTxt = new FlxText(objX, objY - 15, 200, 'Image: ', 8);
		var imgButton:PsychUIButton = new PsychUIButton(objX, objY, 'Change Image', function() {
			trace('attempt to load image');
			loadImage();
		});
		tab_group.add(imgButton);
		tab_group.add(imgTxt);
		
		var animationsButton:PsychUIButton = new PsychUIButton(objX + 90, objY, 'Animations', function() {
			var selected = getSelected();
			if(selected == null)
				return;

			if(selected.type != 'animatedSprite')
			{
				showOutput('Only Animated Sprites can hold Animation data.', true);
				return;
			}

			destroySubStates = false;
			persistentDraw = false;
			animationEditor.target = selected;
			unsavedProgress = true;
			openSubState(animationEditor);
		});
		tab_group.add(animationsButton);
		
		objY += 45;
		tab_group.add(new FlxText(objX, objY - 18, 80, 'Color:'));
		colorInputText = new PsychUIInputText(objX, objY, 80, 'FFFFFF', 8);
		colorInputText.filterMode = ONLY_ALPHANUMERIC;
		colorInputText.onChange = function(old:String, cur:String) {
			// change color
			var selected = getSelected();
			if(selected != null)
				selected.color = colorInputText.text;
		};
		tab_group.add(colorInputText);

		// (each one on its own: the other's number can be out of what its field takes, and was changed to fit)
		objY += 45;
		tab_group.add(new FlxText(objX, objY - 18, 100, 'Scale (X/Y):'));
		scaleStepperX = new PsychUINumericStepper(objX, objY, 0.05, 1, 0.01, 100, 2);
		scaleStepperY = new PsychUINumericStepper(objX + 80, objY, 0.05, 1, 0.01, 100, 2);
		scaleStepperX.onValueChange = function() if(getSelected() != null) getSelected().setScale(scaleStepperX.value, null);
		scaleStepperY.onValueChange = function() if(getSelected() != null) getSelected().setScale(null, scaleStepperY.value);
		tab_group.add(scaleStepperX);
		tab_group.add(scaleStepperY);

		objY += 40;
		tab_group.add(new FlxText(objX, objY - 18, 150, 'Scroll Factor (X/Y):'));
		scrollStepperX = new PsychUINumericStepper(objX, objY, 0.05, 1, -10, 10, 2);
		scrollStepperY = new PsychUINumericStepper(objX + 80, objY, 0.05, 1, -10, 10, 2);
		scrollStepperX.onValueChange = function() if(getSelected() != null) getSelected().setScrollFactor(scrollStepperX.value, null);
		scrollStepperY.onValueChange = function() if(getSelected() != null) getSelected().setScrollFactor(null, scrollStepperY.value);
		tab_group.add(scrollStepperX);
		tab_group.add(scrollStepperY);
		
		objY += 40;
		tab_group.add(new FlxText(objX, objY - 18, 80, 'Opacity:'));
		alphaStepper = new PsychUINumericStepper(objX, objY, 0.1, 1, 0, 1, 2, true);
		alphaStepper.onValueChange = function() {
			// alpha/opacity
			var selected = getSelected();
			if(selected != null)
				selected.alpha = alphaStepper.value;
		};
		tab_group.add(alphaStepper);

		antialiasingCheckbox = new PsychUICheckBox(objX + 90, objY, 'Anti-Aliasing', 80);
		antialiasingCheckbox.onClick = function()
		{
			// antialiasing
			var selected = getSelected();
			if(selected != null)
			{
				if(selected.type != 'square')
					selected.antialiasing = antialiasingCheckbox.checked;
				else
				{
					antialiasingCheckbox.checked = false;
					selected.antialiasing = false;
				}
			}
		};
		tab_group.add(antialiasingCheckbox);

		objY += 40;
		tab_group.add(new FlxText(objX, objY - 18, 80, 'Angle:'));
		angleStepper = new PsychUINumericStepper(objX, objY, 5, 0, -360, 360, 2);
		angleStepper.onValueChange = function() {
			// alpha/opacity
			var selected = getSelected();
			if(selected != null)
				selected.angle = angleStepper.value;
		};
		tab_group.add(angleStepper);

		function updateFlip()
		{
			//flip X and flip Y
			var selected = getSelected();
			if(selected != null)
			{
				if(selected.type != 'square')
				{
					selected.flipX = flipXCheckBox.checked;
					selected.flipY = flipYCheckBox.checked;
				}
				else
				{
					flipXCheckBox.checked = flipYCheckBox.checked = false;
					selected.flipX = selected.flipY = false;
				}
			}
		}

		objY += 25;
		flipXCheckBox = new PsychUICheckBox(objX, objY, 'Flip X', 60);
		flipXCheckBox.onClick = updateFlip;
		flipYCheckBox = new PsychUICheckBox(objX + 90, objY, 'Flip Y', 60);
		flipYCheckBox.onClick = updateFlip;
		tab_group.add(flipXCheckBox);
		tab_group.add(flipYCheckBox);

		objY += 45;
		function recalcFilter()
		{
			// low and/or high quality
			var selected = getSelected();
			if(selected != null)
			{
				var filt = 0;
				if(lowQualityCheckbox.checked) filt |= LOW_QUALITY;
				if(highQualityCheckbox.checked) filt |= HIGH_QUALITY;
				selected.filters = filt;
			}
		};
		tab_group.add(new FlxText(objX + 60, objY - 18, 100, 'Visible in:'));
		lowQualityCheckbox = new PsychUICheckBox(objX, objY, 'Low Quality', 70);
		highQualityCheckbox = new PsychUICheckBox(objX + 90, objY, 'High Quality', 70);
		lowQualityCheckbox.onClick = recalcFilter;
		highQualityCheckbox.onClick = recalcFilter;
		tab_group.add(lowQualityCheckbox);
		tab_group.add(highQualityCheckbox);
	}

	var oppDropdown:PsychUIDropDownMenu;
	var gfDropdown:PsychUIDropDownMenu;
	var plDropdown:PsychUIDropDownMenu;
	function addMetaTab()
	{
		var tab_group = UI_box.getTab('Meta').menu;

		var characterList = Mods.mergeAllTextsNamed('data/characterList.txt');
		var foldersToCheck:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), 'characters/');
		for (folder in foldersToCheck)
			for (file in FileSystem.readDirectory(folder))
				if(file.toLowerCase().endsWith('.json'))
				{
					var charToCheck:String = file.substr(0, file.length - 5);
					if(!characterList.contains(charToCheck))
						characterList.push(charToCheck);
				}

		#if MODS_ALLOWED
		for (id in backend.PolymodCompat.listDataIds('characters')) if(!characterList.contains(id)) characterList.push(id);
		#end

		if(characterList.length < 1) characterList.push(''); //Prevents crash
		
		var objX = 10;
		var objY = 20;

		var openPreloadButton:PsychUIButton = new PsychUIButton(objX, objY, 'Preload List', function() {
			var lockedList:Array<String> = [];
			var currentMap:Map<String, LoadFilters> = [];
			for (spr in stageSprites)
			{
				if(spr == null || StageData.reservedNames.contains(spr.type)) continue;

				switch(spr.type)
				{
					case 'sprite', 'animatedSprite':
						if(spr.image != null && spr.image.length > 0 && !lockedList.contains(spr.image))
							lockedList.push(spr.image);
				}
			}

			if(stageJson.preload != null)
			{
				for (field in Reflect.fields(stageJson.preload))
				{
					if(!currentMap.exists(field) && !lockedList.contains(field))
						currentMap.set(field, Reflect.field(stageJson.preload, field));
				}
			}

			destroySubStates = true;
			openSubState(new PreloadListSubState(function(newSave:Map<String, LoadFilters>)
			{
				var len:Int = 0;
				for (name in newSave.keys())
					len++;

				stageJson.preload = {};
				for (key => value in newSave)
				{
					Reflect.setField(stageJson.preload, key, value);
				}
				unsavedProgress = true;
				showOutput('Saved new Preload List with $len files/folders!');
			}, lockedList, currentMap));
		});

		function setMetaData(data:String, char:String)
		{
			if(stageJson._editorMeta == null) stageJson._editorMeta = {dad: dad.curCharacter, gf: gf.curCharacter, boyfriend: boyfriend.curCharacter};
			Reflect.setField(stageJson._editorMeta, data, char);
			unsavedProgress = true;
		}

		objY += 60;
		oppDropdown = new PsychUIDropDownMenu(objX, objY, characterList, function(sel:Int, selected:String)
		{
			if(selected == null || selected.length < 1) return;
			dad.changeCharacter(selected);
			setMetaData('dad', selected);
			repositionDad();
		});
		oppDropdown.selectedLabel = dad.curCharacter;

		objY += 60;
		gfDropdown = new PsychUIDropDownMenu(objX, objY, characterList, function(sel:Int, selected:String)
		{
			if(selected == null || selected.length < 1) return;
			gf.changeCharacter(selected);
			setMetaData('gf', selected);
			repositionGirlfriend();
		});
		gfDropdown.selectedLabel = gf.curCharacter;

		objY += 60;
		plDropdown = new PsychUIDropDownMenu(objX, objY, characterList, function(sel:Int, selected:String)
		{
			if(selected == null || selected.length < 1) return;
			boyfriend.changeCharacter(selected);
			setMetaData('boyfriend', selected);
			repositionBoyfriend();
		});
		plDropdown.selectedLabel = boyfriend.curCharacter;

		tab_group.add(openPreloadButton);
		tab_group.add(new FlxText(plDropdown.x, plDropdown.y - 18, 100, 'Player:'));
		tab_group.add(plDropdown);
		tab_group.add(new FlxText(gfDropdown.x, gfDropdown.y - 18, 100, 'Girlfriend:'));
		tab_group.add(gfDropdown);
		tab_group.add(new FlxText(oppDropdown.x, oppDropdown.y - 18, 100, 'Opponent:'));
		tab_group.add(oppDropdown);
	}

	var stageDropDown:PsychUIDropDownMenu;
	function addStageTab()
	{
		var tab_group = UI_stagebox.getTab('Stage').menu;
		var reloadStage:PsychUIButton = new PsychUIButton(140, 10, 'Reload', function() ifNotLost(function()
		{
			#if MODS_ALLOWED
			if(stagePath != null && FileSystem.exists(stagePath))
			{
				openStage(lastLoadedStage, cast tjson.TJSON.parse(File.getContent(stagePath)), stagePath);
				return;
			}
			#end
			openStage(lastLoadedStage, StageData.getStageFile(lastLoadedStage));
		}));

		// (with a name of its own: saving it would offer to write over the stage that was open)
		var dummyStage:PsychUIButton = new PsychUIButton(140, 40, 'Load Template', function() ifNotLost(function() openStage('new-stage', StageData.dummy())));
		dummyStage.normalStyle.bgColor = FlxColor.RED;
		dummyStage.normalStyle.textColor = FlxColor.WHITE;

		stageDropDown = new PsychUIDropDownMenu(10, 30, [''], function(sel:Int, selected:String)
		{
			var characterPath:String = 'stages/$selected.json';
			var path:String = Paths.getPath(characterPath, TEXT, null, true);
			#if MODS_ALLOWED
			if (FileSystem.exists(path))
			#else
			if (Assets.exists(path))
			#end
				ifNotLost(function() openStage(selected, StageData.getStageFile(selected)));
			else
			{
				FlxG.sound.play(Paths.sound('cancelMenu'));
				reloadStageDropDown();
			}
		});
		reloadStageDropDown();

		saveButton = new PsychUIButton(10, 70, 'Save', function() saveData());
		saveButton.normalStyle.bgColor = FlxColor.GREEN;
		saveButton.normalStyle.textColor = FlxColor.WHITE;
		tab_group.add(saveButton);
		tab_group.add(new PsychUIButton(140, 70, 'Save As...', function() saveData(true)));

		tab_group.add(new FlxText(stageDropDown.x, stageDropDown.y - 18, 60, 'Stage:'));
		tab_group.add(reloadStage);
		tab_group.add(dummyStage);
		tab_group.add(stageDropDown);
	}
	
	var saveButton:PsychUIButton;

	// Something that takes away what's being edited: asks first if it wasn't saved
	function ifNotLost(action:Void->Void):Void
	{
		if(recordPending) recordChange();
		if(!unsavedProgress) action();
		else openSubState(new Prompt("There's unsaved progress,\nare you sure you want to lose it?", action, reloadStageDropDown, 'Continue'));
	}

	function openStage(name:String, json:StageFile, ?path:String):Void
	{
		lastLoadedStage = name;
		stageJson = json;
		stagePath = (path != null) ? path : findStagePath();
		#if DISCORD_ALLOWED
		DiscordClient.changePresence('Stage Editor', 'Stage: ' + lastLoadedStage);
		#end

		picked = null;
		loadJsonAssetDirectory(); //(before its images are looked for)
		updateSpriteList();
		updateStageDataUI();
		updateSelectedUI();
		reloadCharacters();
		reloadStageDropDown();
		startHistory();
	}

	function updateStageDataUI(?extraTag:String)
	{
		reloadExtraPlaces(extraTag);
		//input texts
		uiInputText.text = (stageJson.stageUI != null ? stageJson.stageUI : '');
		//checkboxes
		hideGirlfriendCheckbox.checked = (stageJson.hide_girlfriend);
		gf.visible = !hideGirlfriendCheckbox.checked;
		//steppers
		zoomStepper.value = FlxG.camera.zoom = stageJson.defaultZoom;
		
		if(stageJson.camera_speed != null) cameraSpeedStepper.value = stageJson.camera_speed;
		else cameraSpeedStepper.value = 1;
		FlxG.camera.followLerp = 0.04 * cameraSpeedStepper.value;

		if(stageJson.camera_opponent != null && stageJson.camera_opponent.length > 1)
		{
			camDadStepperX.value = stageJson.camera_opponent[0];
			camDadStepperY.value = stageJson.camera_opponent[1];
		}
		else camDadStepperX.value = camDadStepperY.value = 0;

		if(stageJson.camera_girlfriend != null && stageJson.camera_girlfriend.length > 1)
		{
			camGfStepperX.value = stageJson.camera_girlfriend[0];
			camGfStepperY.value = stageJson.camera_girlfriend[1];
		}
		else camGfStepperX.value = camGfStepperY.value = 0;

		if(stageJson.camera_boyfriend != null && stageJson.camera_boyfriend.length > 1)
		{
			camBfStepperX.value = stageJson.camera_boyfriend[0];
			camBfStepperY.value = stageJson.camera_boyfriend[1];
		}
		else camBfStepperX.value = camBfStepperY.value = 0;

		if(focusRadioGroup.checked > -1)
		{
			var point = focusOnTarget(focusRadioGroup.labels[focusRadioGroup.checked]);
			camFollow.setPosition(point.x, point.y);
		}
	}

	// (a character's is the one of its spot on the stage, without the offset of its own file)
	function showPosition():Void
	{
		var char:Character = picked.isCharacter() ? cast picked.sprite : null;
		posXStepper.value = picked.x - (char != null ? char.positionArray[0] : 0);
		posYStepper.value = picked.y - (char != null ? char.positionArray[1] : 0);
	}

	function updateSelectedUI()
	{
		posPanel.visible = posPanel.active = (picked != null && UI_box.visible);
		if(picked == null) return;
		showPosition();

		var selected = getSelected();
		if(selected == null) return;

		// Texts/Input Texts
		colorInputText.text = selected.color;
		nameInputText.text = selected.name;
		imgTxt.text = 'Image: ' + selected.image;

		// Steppers
		if (selected.type != 'square')
		{
			scaleStepperX.decimals = scaleStepperY.decimals = 2;
			scaleStepperX.max = scaleStepperY.max = 100;
			scaleStepperX.min = scaleStepperY.min = 0.01;
			scaleStepperX.step = scaleStepperY.step = 0.05;
		}
		else
		{
			scaleStepperX.decimals = scaleStepperY.decimals = 0;
			scaleStepperX.max = scaleStepperY.max = 100000;
			scaleStepperX.min = scaleStepperY.min = 1;
			scaleStepperX.step = scaleStepperY.step = 10;
		}
		scaleStepperX.value = selected.scale[0];
		scaleStepperY.value = selected.scale[1];
		scrollStepperX.value = selected.scroll[0];
		scrollStepperY.value = selected.scroll[1];
		angleStepper.value = selected.angle;
		alphaStepper.value = selected.alpha;

		// Checkboxes
		antialiasingCheckbox.checked = selected.antialiasing;
		flipXCheckBox.checked = selected.flipX;
		flipYCheckBox.checked = selected.flipY;
		lowQualityCheckbox.checked = (selected.filters & LOW_QUALITY) == LOW_QUALITY;
		highQualityCheckbox.checked = (selected.filters & HIGH_QUALITY) == HIGH_QUALITY;
	}

	function reloadCharacters()
	{
		gf.changeCharacter(shownCharacter('gf'));
		dad.changeCharacter(shownCharacter('dad'));
		boyfriend.changeCharacter(shownCharacter('boyfriend'));
		repositionGirlfriend();
		repositionDad();
		repositionBoyfriend();

		focusRadioGroup.checked = -1;
		FlxG.camera.target = null;
		var point = focusOnTarget('boyfriend');
		FlxG.camera.scroll.set(point.x - FlxG.width/2, point.y - FlxG.height/2);
		FlxG.camera.zoom = stageJson.defaultZoom;
		oppDropdown.selectedLabel = dad.curCharacter;
		gfDropdown.selectedLabel = gf.curCharacter;
		plDropdown.selectedLabel = boyfriend.curCharacter;
	}
	
	function reloadStageDropDown()
	{
		var stageList:Array<String> = [];
		var foldersToCheck:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), 'stages/');
		for (folder in foldersToCheck)
			for (file in FileSystem.readDirectory(folder))
				if(file.toLowerCase().endsWith('.json'))
				{
					var stageToCheck:String = file.substr(0, file.length - '.json'.length);
					if(!stageList.contains(stageToCheck))
						stageList.push(stageToCheck);
				}

		if(stageList.length < 1) stageList.push('');
		stageDropDown.list = stageList;
		stageDropDown.selectedLabel = lastLoadedStage;
		directoryDropDown.selectedLabel = stageJson.directory;
	}

	function checkUIOnObject()
	{
		if(UI_box.selectedName == 'Object' && getSelected() == null) UI_box.selectedName = 'Data';
	}

	public function UIEvent(id:String, sender:Dynamic)
	{
		switch(id)
		{
			case PsychUIRadioGroup.CLICK_EVENT, PsychUIBox.CLICK_EVENT:
				if(sender == spriteListRadioGroup || sender == UI_box)
					checkUIOnObject();
				
			case PsychUICheckBox.CLICK_EVENT:
				unsavedProgress = true;

			case PsychUIInputText.CHANGE_EVENT, PsychUINumericStepper.CHANGE_EVENT:
				unsavedProgress = true;
		}
	}

	var outputTime:Float = 0;
	override function update(elapsed:Float)
	{
		// (what's being moved or written is one step to undo, once it's done)
		if(recordPending && !FlxG.mouse.pressed && !FlxG.mouse.pressedRight && PsychUIInputText.focusOn == null
			&& !FlxG.keys.anyPressed([LEFT, RIGHT, UP, DOWN])) recordChange();
		// (before the buttons and lists get the click: what it does can take them from under the mouse)
		var onUI:Bool = mouseOnUI();

		if(createPopup.visible && (FlxG.mouse.justPressedRight || (FlxG.mouse.justPressed && !FlxG.mouse.overlaps(createPopup, camHUD))))
			createPopup.visible = createPopup.active = false;

		if(UI_box.selectedName == 'Extras' && extraPlace != null)
		{
			if(extraPreview == null) previewExtra(extraPreviewList.selectedLabel);
			if(extraPreview != null) extraPreview.update(elapsed);
		}
		for (basic in stageSprites)
			basic.update(curFilters, elapsed);

		super.update(elapsed);
		
		outputTime = Math.max(0, outputTime - elapsed);
		outputTxt.alpha = outputTime;

		if(PsychUIInputText.focusOn != null) return;

		showPickedOnList();
		if(FlxG.keys.justPressed.ESCAPE && (createPopup.visible || helpBg.visible))
		{
			createPopup.visible = createPopup.active = false;
			helpBg.visible = helpTexts.visible = false;
			return;
		}
		if(FlxG.keys.justPressed.F1)
			helpBg.visible = helpTexts.visible = !helpBg.visible;
		if(helpBg.visible) return;

		if(FlxG.keys.justPressed.ESCAPE)
		{
			if(recordPending) recordChange();
			if(chartTag != null)
			{
				if(!unsavedProgress) backToChart();
				else openSubState(new Prompt("There's unsaved progress,\nare you sure you want to exit?", backToChart, 'Exit'));
			}
			else if(!unsavedProgress)
			{
				MusicBeatState.switchState(new states.editors.MasterEditorMenu());
				FlxG.sound.playMusic(Paths.music('freakyMenu'));
			}
			else openSubState(new ExitConfirmationPrompt());
			return;
		}

		var ctrl:Bool = FlxG.keys.pressed.CONTROL;
		if(ctrl)
		{
			if(FlxG.keys.justPressed.S)
			{
				saveData(FlxG.keys.pressed.SHIFT);
				return;
			}
			if(FlxG.keys.justPressed.D) duplicateSelected();
		}
		else if(FlxG.keys.justPressed.W || FlxG.keys.justPressed.S)
		{
			// (the list goes from the front to the back)
			var index:Int = (picked != null) ? stageSprites.indexOf(picked) : (FlxG.keys.justPressed.W ? -1 : stageSprites.length);
			selectSprite(stageSprites[FlxMath.wrap(index + (FlxG.keys.justPressed.W ? 1 : -1), 0, stageSprites.length - 1)]);
		}
		else if(FlxG.keys.justPressed.H) hideSelected();
		if(FlxG.keys.justPressed.DELETE) deleteSelected();
		if(FlxG.keys.justPressed.PAGEUP) moveSelected(1);
		if(FlxG.keys.justPressed.PAGEDOWN) moveSelected(-1);

		#if FLX_DEBUG
		if(FlxG.keys.justPressed.F3)
		#else
		if(FlxG.keys.justPressed.F2)
		#end
		{
			UI_box.visible = !UI_box.visible;
			UI_box.active = !UI_box.active;

			var objs = [UI_stagebox, spriteListRadioGroup, spriteList_box];
			for (obj in objs)
			{
				obj.visible = UI_box.visible;
				if(!(obj is FlxText)) obj.active = UI_box.active;
			}
			spriteListRadioGroup.updateRadioItems();
			showPickedOnList(true);
			posPanel.visible = posPanel.active = (UI_box.visible && picked != null);
		}
		
		if(FlxG.keys.justPressed.F12)
			showSelectionQuad = !showSelectionQuad;
		
		var shiftMult:Float = 1;
		var ctrlMult:Float = 1;
		if(FlxG.keys.pressed.SHIFT) shiftMult = 4;
		if(FlxG.keys.pressed.CONTROL) ctrlMult = 0.25;

		// CAMERA CONTROLS
		var camX:Float = 0;
		var camY:Float = 0;
		var camMove:Float = elapsed * 500 * shiftMult * ctrlMult;
		if (FlxG.keys.pressed.J) camX -= camMove;
		if (FlxG.keys.pressed.K) camY += camMove;
		if (FlxG.keys.pressed.L) camX += camMove;
		if (FlxG.keys.pressed.I) camY -= camMove;

		if(camX != 0 || camY != 0)
		{
			FlxG.camera.scroll.x += camX;
			FlxG.camera.scroll.y += camY;
			if(FlxG.camera.target != null) FlxG.camera.target = null;
			if(focusRadioGroup.checked > -1) focusRadioGroup.checked = -1;
		}

		var lastZoom = FlxG.camera.zoom;
		if(FlxG.keys.justPressed.R && !FlxG.keys.pressed.CONTROL)
			FlxG.camera.zoom = stageJson.defaultZoom;
		else if (FlxG.keys.pressed.E && FlxG.camera.zoom < maxZoom)
			FlxG.camera.zoom = Math.min(maxZoom, FlxG.camera.zoom + elapsed * FlxG.camera.zoom * shiftMult * ctrlMult);
		else if (FlxG.keys.pressed.Q && FlxG.camera.zoom > minZoom)
			FlxG.camera.zoom = Math.max(minZoom, FlxG.camera.zoom - elapsed * FlxG.camera.zoom * shiftMult * ctrlMult);
		
		// MOUSE: the wheel zooms where it is, the middle button moves the camera, a click selects what's under it and a drag moves it
		if(!onUI && EditorMouse.cameraControls(FlxG.camera, minZoom, maxZoom))
		{
			if(FlxG.camera.target != null) FlxG.camera.target = null;
			if(focusRadioGroup.checked > -1) focusRadioGroup.checked = -1;
		}
		// (on the Extras tab, the extra character is what's moved)
		var movesExtra:Bool = (UI_box.visible && UI_box.selectedName == 'Extras' && extraPlace != null);
		if(FlxG.mouse.justPressed && !onUI)
		{
			dragMoved = false;
			dragStartMouse.set(FlxG.mouse.screenX, FlxG.mouse.screenY);
			if(movesExtra && extraPreview != null && FlxG.mouse.overlaps(extraPreview, FlxG.camera))
			{
				dragExtra = true;
				dragStartPos.set(extraSteps[0].value, extraSteps[1].value);
			}
			else
			{
				var clicked:StageEditorMetaSprite = spriteAtMouse();
				if(clicked != null)
				{
					selectSprite(clicked);
					dragSprite = clicked;
					dragStartPos.set(clicked.x, clicked.y);
				}
			}
		}
		if(dragExtra)
		{
			if(!FlxG.mouse.pressed || !movesExtra) dragExtra = false;
			else
			{
				var diffX:Float = (FlxG.mouse.screenX - dragStartMouse.x) / FlxG.camera.zoom;
				var diffY:Float = (FlxG.mouse.screenY - dragStartMouse.y) / FlxG.camera.zoom;
				if(!dragMoved && (Math.abs(diffX) > 3 || Math.abs(diffY) > 3)) dragMoved = true;
				if(dragMoved) placeExtra(Math.round(dragStartPos.x + diffX), Math.round(dragStartPos.y + diffY));
			}
		}
		else if(dragSprite != null)
		{
			if(FlxG.mouse.pressed)
			{
				var diffX:Float = (FlxG.mouse.screenX - dragStartMouse.x) / FlxG.camera.zoom;
				var diffY:Float = (FlxG.mouse.screenY - dragStartMouse.y) / FlxG.camera.zoom;
				if(!dragMoved && (Math.abs(diffX) > 3 || Math.abs(diffY) > 3)) dragMoved = true;
				if(dragMoved) setSpritePosition(dragSprite, Math.round(dragStartPos.x + diffX), Math.round(dragStartPos.y + diffY));
			}
			else dragSprite = null;
		}

		if(FlxG.keys.pressed.CONTROL && (FlxG.keys.justPressed.Z || FlxG.keys.justPressed.Y))
		{
			var redo:Bool = FlxG.keys.justPressed.Y || FlxG.keys.pressed.SHIFT;
			undoMove(redo);
			return;
		}

		// SPRITE X/Y
		var shiftMult:Float = 1;
		var ctrlMult:Float = 1;
		if(FlxG.keys.pressed.SHIFT) shiftMult = 4;
		if(FlxG.keys.pressed.CONTROL) ctrlMult = 0.2;

		var moveX:Float = 0;
		var moveY:Float = 0;
		// (held, it goes on)
		var steps:Int = FlxG.keys.anyJustPressed([LEFT, RIGHT, UP, DOWN]) ? 1 : 0;
		if(FlxG.keys.anyPressed([LEFT, RIGHT, UP, DOWN]))
		{
			arrowsHeld += elapsed;
			while(arrowsHeld > ARROWS_WAIT + ARROWS_EVERY)
			{
				arrowsHeld -= ARROWS_EVERY;
				steps++;
			}
		}
		else arrowsHeld = 0;
		if(steps > 0)
		{
			moveX = ((FlxG.keys.pressed.RIGHT ? 1 : 0) - (FlxG.keys.pressed.LEFT ? 1 : 0)) * 5 * shiftMult * ctrlMult * steps;
			moveY = ((FlxG.keys.pressed.DOWN ? 1 : 0) - (FlxG.keys.pressed.UP ? 1 : 0)) * 5 * shiftMult * ctrlMult * steps;
		}

		if(FlxG.mouse.pressedRight && !onUI && (FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0))
		{
			moveX += FlxG.mouse.deltaScreenX * ctrlMult;
			moveY += FlxG.mouse.deltaScreenY * ctrlMult;
		}

		if(moveX != 0 || moveY != 0)
		{
			if(movesExtra) placeExtra(Math.round(extraSteps[0].value + moveX), Math.round(extraSteps[1].value + moveY));
			else if(picked != null)
			{
				setSpritePosition(picked, Math.round(picked.x + moveX), Math.round(picked.y + moveY));
				_updateCamera();
			}
		}
	}

	static inline final ARROWS_WAIT:Float = 0.4;
	static inline final ARROWS_EVERY:Float = 1 / 30;
	var arrowsHeld:Float = 0;

	function placeExtra(x:Float, y:Float):Void
	{
		extraSteps[0].value = x;
		extraSteps[1].value = y;
		editExtraPlace();
	}

	// The chart, the place on the song and the tab it was left on are still there
	function backToChart():Void
	{
		ChartingState.reopenTab = 'Extras';
		LoadingState.loadAndSwitchState(new ChartingState(false), false);
	}

	// ------------------------------------------------------------------------------------------
	// Moving things with the mouse

	var editorMusic:EditorMusic;
	var dragSprite:StageEditorMetaSprite = null;
	var dragMoved:Bool = false;
	var dragStartMouse:FlxPoint = FlxPoint.get();
	var dragStartPos:FlxPoint = FlxPoint.get();
	var dragExtra:Bool = false;

	function selectSprite(spr:StageEditorMetaSprite, reveal:Bool = true):Void
	{
		picked = stageSprites.contains(spr) ? spr : null;
		showPickedOnList(reveal);
		checkUIOnObject();
		updateSelectedUI();
	}

	// What's drawn on top under the mouse: on its pixels for images, on its box for the rest
	function spriteAtMouse():StageEditorMetaSprite
	{
		var index:Int = stageSprites.length;
		while(--index >= 0)
		{
			var spr:StageEditorMetaSprite = stageSprites[index];
			if(spr == null || spr.sprite == null || !spr.visible || spr.sprite.alpha < 0.05) continue;
			if((curFilters & spr.filters) == 0 && !StageData.reservedNames.contains(spr.type)) continue;

			var sprite:FlxSprite = spr.sprite;
			if(!FlxG.mouse.overlaps(sprite, FlxG.camera)) continue;

			var isImage:Bool = !Std.isOfType(sprite, Character) && sprite.frames != null && sprite.angle == 0;
			if(isImage)
			{
				var point:FlxPoint = FlxG.mouse.getWorldPosition(FlxG.camera);
				var onPixel:Bool = sprite.pixelsOverlapPoint(point, 0x10, FlxG.camera);
				point.put();
				if(!onPixel) continue;
			}
			return spr;
		}
		return null;
	}

	function mouseOnUI():Bool
	{
		// (an open list hangs out of its box)
		if(createPopup.visible || Std.isOfType(PsychUIInputText.focusOn, PsychUIDropDownMenu)) return true;
		@:privateAccess
		if(backend.Tutorial.instance != null && backend.Tutorial.instance.buttonHover) return true;

		for (box in [UI_box, UI_stagebox, spriteList_box])
			if(box != null && box.visible && FlxG.mouse.overlaps(box.bg, camHUD))
				return true;
		if(spriteList_box.visible)
			for (button in listButtons)
				if(FlxG.mouse.overlaps(button, camHUD)) return true;
		if(posPanel.visible && FlxG.mouse.overlaps(posPanel, camHUD)) return true;
		for (part in overlayUI)
			if(FlxG.mouse.overlaps(part, camHUD)) return true;
		return FlxG.mouse.overlaps(focusRadioGroup, camHUD);
	}

	// Moves an object (a character: also where the stage puts it) and shows where it is
	function setSpritePosition(spr:StageEditorMetaSprite, x:Float, y:Float):Void
	{
		spr.x = x;
		spr.y = y;
		if(spr.isCharacter())
		{
			var char:Character = cast spr.sprite;
			var spot:Array<Dynamic> = switch(spr.type) { case 'boyfriend': stageJson.boyfriend; case 'gf': stageJson.girlfriend; default: stageJson.opponent; }
			spot[0] = x - char.positionArray[0];
			spot[1] = y - char.positionArray[1];
		}
		if(spr == picked) showPosition();
		unsavedProgress = true;
	}

	// ------------------------------------------------------------------------------------------
	// Undoing: a step is the whole stage as it would be saved, so everything that can be changed can be undone the same way

	static inline final MAX_HISTORY:Int = 100;
	var history:Array<String> = [];
	var historyAt:Int = 0;
	var savedAt:Int = 0; //(the step that is on the file, -1: none)
	var recordPending:Bool = false;

	function currentState():String
	{
		saveObjectsToJson();
		return haxe.Json.stringify(stageJson);
	}

	function startHistory(saved:Bool = true):Void
	{
		history = [currentState()];
		historyAt = 0;
		savedAt = saved ? 0 : -1;
		historyMoved();
	}

	function historyMoved():Void
	{
		recordPending = false;
		@:bypassAccessor unsavedProgress = (historyAt != savedAt);
		if(saveButton != null) saveButton.label = unsavedProgress ? 'Save *' : 'Save';
	}

	function recordChange():Void
	{
		var now:String = currentState();
		if(now != history[historyAt])
		{
			if(savedAt > historyAt) savedAt = -1;
			history.resize(historyAt + 1);
			history.push(now);
			if(history.length > MAX_HISTORY)
			{
				history.shift();
				if(savedAt > -1) savedAt--;
			}
			historyAt = history.length - 1;
		}
		historyMoved();
	}

	function undoMove(redo:Bool):Void
	{
		if(recordPending) recordChange();
		var to:Int = historyAt + (redo ? 1 : -1);
		if(to < 0 || to >= history.length)
		{
			showOutput(redo ? 'Nothing to redo' : 'Nothing to undo', true);
			return;
		}
		historyAt = to;
		restoreState(history[to]);
		history[to] = currentState(); //(the same, with its fields in the order they will be compared in)
		historyMoved();
		showOutput(redo ? 'Redone' : 'Undone');
	}

	// The stage as it was, with the view, what's selected and what's hidden left as they are
	function restoreState(state:String):Void
	{
		var nameOf = function(spr:StageEditorMetaSprite) return spr.isCharacter() ? spr.type : spr.name;
		var pickedName:String = (picked != null) ? nameOf(picked) : null;
		var hidden:Array<String> = [for (spr in stageSprites) if(!spr.visible && spr.type != 'gf') nameOf(spr)];
		var remembered:Array<String> = [for (spot in ['gf', 'dad', 'boyfriend']) rememberedCharacter(spot)];
		var scrollX:Float = FlxG.camera.scroll.x, scrollY:Float = FlxG.camera.scroll.y, zoom:Float = FlxG.camera.zoom;
		var tag:String = (extraPlace != null) ? extraPlace.tag : null;

		stageJson = haxe.Json.parse(state);
		for (num => spot in ['gf', 'dad', 'boyfriend'])
			if(rememberedCharacter(spot) != remembered[num])
			{
				var char:Character = Reflect.field(this, spot);
				char.changeCharacter(rememberedCharacter(spot));
			}
		oppDropdown.selectedLabel = dad.curCharacter;
		gfDropdown.selectedLabel = gf.curCharacter;
		plDropdown.selectedLabel = boyfriend.curCharacter;
		repositionGirlfriend();
		repositionDad();
		repositionBoyfriend();

		picked = null;
		updateSpriteList();
		updateStageDataUI(tag);
		for (spr in stageSprites)
		{
			if(hidden.contains(nameOf(spr))) spr.visible = false;
			if(nameOf(spr) == pickedName) picked = spr;
		}
		updateSpriteListRadio();
		selectSprite(picked);

		FlxG.camera.zoom = zoom;
		FlxG.camera.scroll.set(scrollX, scrollY);
	}

	var curFilters:LoadFilters = (LOW_QUALITY)|(HIGH_QUALITY);
	override function draw()
	{
		if(persistentDraw || subState == null)
		{

			// (the extra character is next to the main one of its side, behind it or in front, like in the song)
			var extra:Character = (UI_box.selectedName == 'Extras' && extraPlace != null) ? extraPreview : null;
			var extraNextTo:String = (extra != null) ? extraMain(extraPlace.tag) : null;
			var behind:Bool = (extra != null && standsBehind());
			for (basic in stageSprites)
			{
				var here:Bool = (extra != null && basic.type == extraNextTo);
				if(here && behind) extra.draw();
				if(basic.visible) basic.draw(curFilters);
				if(here && !behind) extra.draw();
			}

			if(showSelectionQuad)
			{
				if(extra != null) drawDebugOnCamera(extra);
				else if(picked != null) drawDebugOnCamera(picked.sprite);
			}
		}

		super.draw();
	}

	function focusOnTarget(target:String)
	{
		var focusPoint:FlxPoint = FlxPoint.weak(0, 0);
		switch(target)
		{
			case 'boyfriend':
				focusPoint.x += boyfriend.getMidpoint().x - boyfriend.cameraPosition[0] - 100;
				focusPoint.y += boyfriend.getMidpoint().y + boyfriend.cameraPosition[1] - 100;
				if(stageJson.camera_boyfriend != null && stageJson.camera_boyfriend.length > 1)
				{
					focusPoint.x += stageJson.camera_boyfriend[0];
					focusPoint.y += stageJson.camera_boyfriend[1];
				}
			case 'dad':
				focusPoint.x += dad.getMidpoint().x + dad.cameraPosition[0] + 150;
				focusPoint.y += dad.getMidpoint().y + dad.cameraPosition[1] - 100;
				if(stageJson.camera_opponent != null && stageJson.camera_opponent.length > 1)
				{
					focusPoint.x += stageJson.camera_opponent[0];
					focusPoint.y += stageJson.camera_opponent[1];
				}
			case 'gf':
				if(gf.visible)
				{
					focusPoint.x += gf.getMidpoint().x + gf.cameraPosition[0];
					focusPoint.y += gf.getMidpoint().y + gf.cameraPosition[1];
				}

				if(stageJson.camera_girlfriend != null && stageJson.camera_girlfriend.length > 1)
				{
					focusPoint.x += stageJson.camera_girlfriend[0];
					focusPoint.y += stageJson.camera_girlfriend[1];
				}
		}
		return focusPoint;
	}

	function repositionGirlfriend()
	{
		gf.setPosition(stageJson.girlfriend[0], stageJson.girlfriend[1]);
		gf.x += gf.positionArray[0];
		gf.y += gf.positionArray[1];
	}
	function repositionDad()
	{
		dad.setPosition(stageJson.opponent[0], stageJson.opponent[1]);
		dad.x += dad.positionArray[0];
		dad.y += dad.positionArray[1];
	}
	function repositionBoyfriend()
	{
		boyfriend.setPosition(stageJson.boyfriend[0], stageJson.boyfriend[1]);
		boyfriend.x += boyfriend.positionArray[0];
		boyfriend.y += boyfriend.positionArray[1];
	}
	
	public function drawDebugOnCamera(spr:FlxSprite):Void
	{
		if (spr == null || !spr.isOnScreen(FlxG.camera))
			return;

		@:privateAccess
		var lineSize:Int = Std.int(Math.max(2, Math.floor(3 / FlxG.camera.zoom)));

		// (it's scaled from its origin, not from its corner)
		var sprX:Float = spr.x - spr.offset.x + spr.origin.x * (1 - spr.scale.x);
		var sprY:Float = spr.y - spr.offset.y + spr.origin.y * (1 - spr.scale.y);
		var sprWidth:Int = Std.int(spr.frameWidth * spr.scale.x);
		var sprHeight:Int = Std.int(spr.frameHeight * spr.scale.y);
		for (num => sel in selectionSprites.members)
		{
			sel.x = sprX;
			sel.y = sprY;
			switch(num)
			{
				case 0: //Top
					sel.setGraphicSize(sprWidth, lineSize);
				case 1: //Bottom
					sel.setGraphicSize(sprWidth, lineSize);
					sel.y += sprHeight - lineSize;
				case 2: //Left
					sel.setGraphicSize(lineSize, sprHeight);
				case 3: //Right
					sel.setGraphicSize(lineSize, sprHeight);
					sel.x += sprWidth - lineSize;
			}
			sel.updateHitbox();
			sel.scrollFactor.set(spr.scrollFactor.x, spr.scrollFactor.y);
		}
		selectionSprites.draw();
	}

	// save

	function saveObjectsToJson()
	{
		stageJson.objects = [];
		for (basic in stageSprites)
			stageJson.objects.push(basic.formatToJson());
	}

	function saveData(asNew:Bool = false)
	{
		if(_file != null || !fileDialog.completed) return;
		if(recordPending) recordChange();

		var fromVSlice:Bool = (stageJson.vslice != null);
		#if MODS_ALLOWED
		if(fromVSlice) backend.PolymodCompat.warnPsychExport('stage');
		#end

		saveObjectsToJson();
		var data:String = haxe.Json.stringify(stageJson, '\t');
		#if sys
		if(!asNew && stagePath != null && !fromVSlice)
		{
			// (written next to it first: a write that fails half way leaves the stage as it was)
			var failed:String = CoolUtil.saveFilesTogether([{path: stagePath, text: data}]);
			if(failed != null) showOutput('Error on saving stage, it was left as it was: $failed', true);
			else stageSaved(stagePath);
			return;
		}
		#end
		fileDialog.save('$lastLoadedStage.json', data, function() stageSaved(fileDialog.path), null, function() showOutput('Error on saving stage!', true));
	}

	function stageSaved(path:String):Void
	{
		if(path != null)
		{
			path = path.replace('\\', '/');
			#if sys
			// (the window lets a name be written without it, and the game wouldn't find the stage)
			if(!path.toLowerCase().endsWith('.json') && !FileSystem.exists('$path.json'))
			{
				FileSystem.rename(path, '$path.json');
				path += '.json';
			}
			var here:String = Sys.getCwd().replace('\\', '/');
			if(path.startsWith(here)) path = path.substr(here.length);
			#end
			if(stageJson.vslice == null)
			{
				stagePath = path;
				lastLoadedStage = haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(path));
				reloadStageDropDown();
			}
		}
		savedAt = historyAt;
		historyMoved();
		showOutput('Stage saved to: $path');
	}

	var _file:FileReference;
	var _makeNewSprite = null;
	public function loadImage(onNewSprite:String = null) {
		if(_file != null) return;

		_makeNewSprite = onNewSprite;
		_file = new FileReference();
		_file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onLoadComplete);
		_file.addEventListener(Event.CANCEL, onLoadCancel);
		_file.addEventListener(IOErrorEvent.IO_ERROR, onLoadError);

		final filters = [new FileFilter('PNG (Image)', '*.png'), new FileFilter('XML (Sparrow)', '*.xml'), new FileFilter('JSON (Aseprite)', '*.json'), new FileFilter('TXT (Packer)', '*.txt')];
		_file.browse(#if !mac filters #else [] #end);
	}
	
	private function onLoadComplete(_):Void
	{
		if(_file == null) return;
		_file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onLoadComplete);
		_file.removeEventListener(Event.CANCEL, onLoadCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onLoadError);

		#if sys
		var fullPath:String = null;
		@:privateAccess
		if(_file.__path != null) fullPath = _file.__path;

		function loadSprite(imageToLoad:String)
		{
			if(_makeNewSprite != null)
			{
				if(_makeNewSprite == 'animatedSprite' && !Paths.fileExists('images/$imageToLoad.xml', TEXT) &&
					!Paths.fileExists('images/$imageToLoad.json', TEXT) && !Paths.fileExists('images/$imageToLoad.txt', TEXT))
				{
					showOutput('No Animation file found with the same name of the image!', true);
					_makeNewSprite = null;
					_file = null;
					return;
				}
				insertMeta(new StageEditorMetaSprite({type: _makeNewSprite, name: findUnoccupiedName()}, new ModchartSprite()));
			}
			var selected = getSelected();
			tryLoadImage(selected, imageToLoad);
			
			if(_makeNewSprite != null)
			{
				selected.sprite.x = Math.round(FlxG.camera.scroll.x + FlxG.width/2 - selected.sprite.width/2);
				selected.sprite.y = Math.round(FlxG.camera.scroll.y + FlxG.height/2 - selected.sprite.height/2);
				updateSelectedUI();
			}
			_makeNewSprite = null;
		}
		_file = null;

		if(fullPath != null)
		{
			fullPath = fullPath.replace('\\', '/');
			var exePath = Sys.getCwd().replace('\\', '/');
			if(fullPath.startsWith(exePath))
			{
				fullPath = fullPath.substr(exePath.length);
				if((fullPath.startsWith('assets/') #if MODS_ALLOWED || fullPath.startsWith('mods/') #end) && fullPath.contains('/images/'))
				{
					loadSprite(fullPath.substring(fullPath.indexOf('/images/') + '/images/'.length, fullPath.lastIndexOf('.')));
					//trace('Inside Psych Engine Folder');
					return;
				}
			}

			createPopup.visible = createPopup.active = false;
			#if MODS_ALLOWED
			var modFolder:String = (Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0) ? Paths.mods('${Mods.currentModDirectory}/images/') : Paths.mods('images/');
			openSubState(new BasePrompt(480, 160, 'This file is not inside Psych Engine.', function(state:BasePrompt)
			{
				var txt:FlxText = new FlxText(0, state.bg.y + 60, 460, 'Copy to: "$modFolder"?', 11);
				txt.alignment = CENTER;
				txt.screenCenter(X);
				txt.cameras = state.cameras;
				state.add(txt);
				
				var btnY = 390;
				var btn:PsychUIButton = new PsychUIButton(0, btnY, 'OK', function() {
					var fileName:String = fullPath.substring(fullPath.lastIndexOf('/') + 1, fullPath.lastIndexOf('.'));
					var pathNoExt:String = fullPath.substring(0, fullPath.lastIndexOf('.'));
					function saveFile(ext:String)
					{
						var p1:String = '$pathNoExt.$ext';
						var p2:String = modFolder + '$fileName.$ext';
						trace(p1, p2);
						if(FileSystem.exists(p1))
							File.saveBytes(p2, File.getBytes(p1));
					}

					FileSystem.createDirectory(modFolder);
					saveFile('png');
					saveFile('xml');
					saveFile('txt');
					saveFile('json');
					loadSprite(fileName);
					state.close();
				});
				btn.normalStyle.bgColor = FlxColor.GREEN;
				btn.normalStyle.textColor = FlxColor.WHITE;
				btn.screenCenter(X);
				btn.x -= 100;
				btn.cameras = state.cameras;
				state.add(btn);

				var btn:PsychUIButton = new PsychUIButton(0, btnY, 'Cancel', function()
				{
					_makeNewSprite = null;
					state.close();
				});
				btn.screenCenter(X);
				btn.x += 100;
				btn.cameras = state.cameras;
				state.add(btn);
			}));
			#else
			showOutput('ERROR! File cannot be used, move it to "assets" and recompile.', true);
			#end
		}
		_file = null;
		#else
		trace('File couldn\'t be loaded! You aren\'t on Desktop, are you?');
		#end
	}

	function tryLoadImage(spr:StageEditorMetaSprite, imgPath:String)
	{
		if(spr == null || (spr.type != 'sprite' && spr.type != 'animatedSprite') || imgPath == null) return;

		spr.image = imgPath;
		unsavedProgress = true;
		updateSelectedUI();
	}

	/**
		* Called when the save file dialog is cancelled.
		*/
	private function onLoadCancel(_):Void
	{
		if(_file == null) return;
		_file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onLoadComplete);
		_file.removeEventListener(Event.CANCEL, onLoadCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onLoadError);
		_file = null;
		
		if(_makeNewSprite != null)
		{
			createPopup.visible = createPopup.active = false;
			_makeNewSprite = null;
		}
		trace('Cancelled file loading.');
	}

	/**
		* Called if there is an error while saving the gameplay recording.
		*/
	private function onLoadError(_):Void
	{
		if(_file == null) return;
		_file.removeEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onLoadComplete);
		_file.removeEventListener(Event.CANCEL, onLoadCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onLoadError);
		_file = null;

		if(_makeNewSprite != null)
		{
			createPopup.visible = createPopup.active = false;
			_makeNewSprite = null;
		}
		trace('Problem loading file');
	}

	override function destroy()
	{
		destroySubStates = true;
		extraPreview = FlxDestroyUtil.destroy(extraPreview);
		animationEditor.destroy();
		super.destroy();
	}
}

class StageEditorMetaSprite
{
	public var sprite:FlxSprite;
	public var visible(get, set):Bool;
	function get_visible() return sprite.visible;
	function set_visible(v:Bool) return (sprite.visible = v);

	// basic variables for all types
	public var type:String;

	// variables for all types that aren't Character
	public var name:String;
	public var filters:LoadFilters = (LOW_QUALITY)|(HIGH_QUALITY);
	public var x(get, set):Float;
	public var y(get, set):Float;
	public var alpha(get, set):Float;
	public var angle(get, set):Float;
	function get_x() return sprite.x;
	function set_x(v:Float) return (sprite.x = v);
	function get_y() return sprite.y;
	function set_y(v:Float) return (sprite.y = v);
	function get_alpha() return sprite.alpha;
	function set_alpha(v:Float) return (sprite.alpha = v);
	function get_angle() return sprite.angle;
	function set_angle(v:Float) return (sprite.angle = v);

	public var color(default, set):String = 'FFFFFF';
	function set_color(v:String)
	{
		sprite.color = CoolUtil.colorFromString(v);
		return (color = v);
	}
	public var image(default, set):String = 'unknown';
	function set_image(v:String)
	{
		try
		{
			switch(type)
			{
				case 'sprite':
					sprite.loadGraphic(Paths.image(v));
				case 'animatedSprite':
					// (other frames take the animations away: they're made again with the new image's)
					sprite.frames = Paths.getAtlas(v);
					if(animations != null)
						for (anim in animations) addAnimation(anim);
					if(firstAnimation != null && sprite.animation.exists(firstAnimation)) cast(sprite, ModchartSprite).playAnim(firstAnimation, true);
			}
		}
		catch (e:Dynamic) {}
		sprite.updateHitbox();
		return (image = v);
	}

	public var scroll:Array<Float> = [1, 1];
	public function setScrollFactor(scrX:Null<Float> = null, scrY:Null<Float> = null)
	{
		scroll[0] = (scrX != null ? scrX : scroll[0]);
		scroll[1] = (scrY != null ? scrY : scroll[1]);
		sprite.scrollFactor.set(scroll[0], scroll[1]);
	}

	public var scale:Array<Float> = [1, 1];
	public var antialiasing(default, set):Bool = true;
	function set_antialiasing(v:Bool)
	{
		sprite.antialiasing = (v && ClientPrefs.data.antialiasing);
		return (antialiasing = v);
	}

	public function setScale(wid:Null<Float> = null, hei:Null<Float> = null)
	{
		scale[0] = (wid != null ? wid : scale[0]);
		scale[1] = (hei != null ? hei : scale[1]);
		sprite.scale.set(scale[0], scale[1]);
		sprite.updateHitbox();
	}
	
	public var flipX(get, set):Bool;
	public var flipY(get, set):Bool;
	function get_flipX() return sprite.flipX;
	function set_flipX(v:Bool) return (sprite.flipX = (v && type != 'square'));
	function get_flipY() return sprite.flipY;
	function set_flipY(v:Bool) return (sprite.flipY = (v && type != 'square'));

	// "animatedSprite" only variables
	public var firstAnimation:String;
	public var animations:Array<AnimArray>;

	/** Its data as it was on the file: what this editor knows nothing about is saved back as it was. */
	var raw:Dynamic;

	public function isCharacter():Bool
		return StageData.reservedNames.contains(type);

	public function new(data:Dynamic, spr:FlxSprite, ?type:String)
	{
		this.sprite = spr;
		if(data == null) return;

		this.raw = data;
		this.type = (type != null) ? type : data.type;
		this.name = data.name;
		switch(this.type)
		{
			case 'sprite', 'square', 'animatedSprite', 'atlas':
				for (v in ['name', 'image', 'scale', 'scroll', 'color', 'filters', 'antialiasing'])
				{
					var dat:Dynamic = Reflect.field(data, v);
					if(dat != null) Reflect.setField(this, v, dat);
				}

				if(this.type == 'animatedSprite')
				{
					this.animations = data.animations;
					this.firstAnimation = data.firstAnimation;
				}
		}
	}

	public function addAnimation(anim:AnimArray):Void
	{
		var flipX:Bool = (Reflect.field(anim, 'flipX') == true);
		var flipY:Bool = (Reflect.field(anim, 'flipY') == true);
		if(anim.indices != null && anim.indices.length > 0)
			sprite.animation.addByIndices(anim.anim, anim.name, anim.indices, '', anim.fps, anim.loop, flipX, flipY);
		else
			sprite.animation.addByPrefix(anim.anim, anim.name, anim.fps, anim.loop, flipX, flipY);
	}

	public function formatToJson()
	{
		var obj:Dynamic = (raw != null) ? Reflect.copy(raw) : {};
		if(raw == null) obj.type = type;
		switch(type)
		{
			case 'square', 'sprite', 'animatedSprite', 'atlas':
				obj.name = name;
				obj.x = x;
				obj.y = y;
				obj.scale = scale;
				obj.scroll = scroll;
				obj.alpha = alpha;
				obj.angle = angle;
				obj.color = color;
				obj.filters = filters;

				if(type != 'square')
				{
					obj.flipX = flipX;
					obj.flipY = flipY;
					obj.image = image;
					obj.antialiasing = antialiasing;
					if(type == 'animatedSprite')
					{
						obj.animations = animations;
						obj.firstAnimation = firstAnimation;
					}
				}
		}
		return obj;
	}

	public function update(curFilters:LoadFilters, elapsed:Float)
	{
		if((curFilters & filters) != 0 || StageData.reservedNames.contains(type))
			sprite.update(elapsed);
	}

	public function draw(curFilters:LoadFilters)
	{
		if((curFilters & filters) != 0 || StageData.reservedNames.contains(type))
			sprite.draw();
	}
}

class StageEditorAnimationSubstate extends MusicBeatSubstate {
	var bg:FlxSprite;
	var originalZoom:Float;
	var originalCamPoint:FlxPoint;
	var originalPosition:FlxPoint;
	var originalCamTarget:FlxObject;
	var originalAlpha:Float = 1;
	public var target:StageEditorMetaSprite;
	
	var curAnim:Int = 0;
	var animsTxtGroup:FlxTypedGroup<FlxText>;

	var UI_animationbox:PsychUIBox;
	var camHUD:FlxCamera = cast(FlxG.state, StageEditorState).camHUD;
	public function new()
	{
		super();

		var grid:FlxBackdrop = new FlxBackdrop(FlxGridOverlay.createGrid(50, 50, 100, 100, true, 0xFFAAAAAA, 0xFF666666));
		add(grid);
		
		animsTxtGroup = new FlxTypedGroup<FlxText>();
		animsTxtGroup.cameras = [camHUD];
		add(animsTxtGroup);
		
		UI_animationbox = new PsychUIBox(FlxG.width - 320, 20, 300, 250, ['Animations']);
		UI_animationbox.cameras = [camHUD];
		UI_animationbox.scrollFactor.set();
		add(UI_animationbox);
		addAnimationsUI();
		states.editors.content.ChartEditorStyle.styleEditor(UI_animationbox); //(the editors' look)

		openCallback = function()
		{
			curAnim = 0;
			originalZoom = FlxG.camera.zoom;
			originalCamPoint = FlxPoint.weak(FlxG.camera.scroll.x, FlxG.camera.scroll.y);
			originalPosition = FlxPoint.weak(target.x, target.y);
			originalCamTarget = FlxG.camera.target;
			originalAlpha = target.alpha;
			FlxG.camera.zoom = 0.5;
			FlxG.camera.scroll.set(0, 0);

			target.alpha = 1;
			target.sprite.screenCenter();
			add(target.sprite);
			reloadAnimList();
			trace('Opened substate');
		};

		closeCallback = function()
		{
			FlxG.camera.zoom = originalZoom;
			FlxG.camera.scroll.set(originalCamPoint.x, originalCamPoint.y);
			FlxG.camera.target = originalCamTarget;

			target.x = originalPosition.x;
			target.y = originalPosition.y;
			target.alpha = originalAlpha;
			remove(target.sprite);

			if(target.animations.length > 0)
			{
				if(target.firstAnimation == null) target.firstAnimation = target.animations[0].anim;
				playAnim(target.firstAnimation);
			}
			cast(FlxG.state, StageEditorState).unsavedProgress = true;
		};
	}

	var animationDropDown:PsychUIDropDownMenu;
	var animationInputText:PsychUIInputText;
	var animationNameInputText:PsychUIInputText;
	var animationIndicesInputText:PsychUIInputText;
	var animationFramerate:PsychUINumericStepper;
	var animationLoopCheckBox:PsychUICheckBox;
	var mainAnimTxt:FlxText;
	function addAnimationsUI()
	{
		var tab_group = UI_animationbox.getTab('Animations').menu;

		animationInputText = new PsychUIInputText(15, 85, 80, '', 8);
		animationNameInputText = new PsychUIInputText(animationInputText.x, animationInputText.y + 35, 150, '', 8);
		animationIndicesInputText = new PsychUIInputText(animationNameInputText.x, animationNameInputText.y + 40, 250, '', 8);
		animationFramerate = new PsychUINumericStepper(animationInputText.x + 170, animationInputText.y, 1, 24, 0, 240, 0);
		animationLoopCheckBox = new PsychUICheckBox(animationNameInputText.x + 170, animationNameInputText.y - 1, 'Should it Loop?', 100);

		animationDropDown = new PsychUIDropDownMenu(15, animationInputText.y - 55, [''], function(selectedAnimation:Int, pressed:String) {
			var anim:AnimArray = target.animations[selectedAnimation];
			if(anim == null) return;

			animationInputText.text = anim.anim;
			animationNameInputText.text = anim.name;
			animationLoopCheckBox.checked = anim.loop;
			animationFramerate.value = anim.fps;

			animationIndicesInputText.text = (anim.indices != null) ? anim.indices.join(',') : '';
		});

		mainAnimTxt = new FlxText(160, animationDropDown.y - 18, 0, 'Main Anim.: ');
		var initAnimButton:PsychUIButton = new PsychUIButton(160, animationDropDown.y, 'Main Animation', function() {
			var anim:AnimArray = target.animations[curAnim];
			if(anim == null) return;

			mainAnimTxt.text = 'Main Anim.: ${anim.anim}';
			target.firstAnimation = anim.anim;
		});
		tab_group.add(mainAnimTxt);
		tab_group.add(initAnimButton);

		var addUpdateButton:PsychUIButton = new PsychUIButton(40, animationIndicesInputText.y + 35, 'Add/Update', function() {
			if(animationInputText.text == '') return;

			var indices:Array<Int> = [];
			for (part in animationIndicesInputText.text.split(','))
			{
				var index:Null<Int> = Std.parseInt(part.trim());
				if(index != null && index > -1) indices.push(index);
			}

			// (one that was there keeps its place, its offsets and anything else its data has)
			var at:Int = -1;
			for (num => anim in target.animations) if(anim.anim == animationInputText.text) at = num;
			var addedAnim:AnimArray = (at > -1) ? Reflect.copy(target.animations[at]) : cast {offsets: null};
			addedAnim.anim = animationInputText.text;
			addedAnim.name = animationNameInputText.text;
			addedAnim.fps = Math.round(animationFramerate.value);
			addedAnim.loop = animationLoopCheckBox.checked;
			addedAnim.indices = indices;

			if(at > -1)
			{
				target.sprite.animation.remove(addedAnim.anim);
				target.animations[at] = addedAnim;
			}
			else at = target.animations.push(addedAnim) - 1;
			target.addAnimation(addedAnim);

			reloadAnimList();
			playAnim(addedAnim.anim, true);

			curAnim = at;
			updateTextColors();
			trace('Added/Updated animation: ' + animationInputText.text);
		});

		var removeButton:PsychUIButton = new PsychUIButton(160, animationIndicesInputText.y + 35, 'Remove', function()
		{
			for (anim in target.animations)
			{
				if(animationInputText.text == anim.anim)
				{
					var targetSprite:ModchartSprite = cast (target.sprite, ModchartSprite);
					var resetAnim:Bool = false;
					if(targetSprite.animation.curAnim != null && anim.anim == targetSprite.animation.curAnim.name) resetAnim = true;

					if(targetSprite.animOffsets.exists(anim.anim))
						targetSprite.animOffsets.remove(anim.anim);

					target.animations.remove(anim);
					targetSprite.animation.remove(anim.anim);

					if(resetAnim && target.animations.length > 0)
					{
						curAnim = FlxMath.wrap(curAnim, 0, target.animations.length-1);
						playAnim(target.animations[curAnim].anim, true);
						updateTextColors();
					}
					else if(target.animations.length < 1)
						target.sprite.animation.curAnim = null;

					trace('Removed animation: ' + animationInputText.text);
					reloadAnimList();
					break;
				}
			}
		});

		tab_group.add(new FlxText(animationDropDown.x, animationDropDown.y - 18, 0, 'Animations:'));
		tab_group.add(new FlxText(animationInputText.x, animationInputText.y - 18, 0, 'Animation name:'));
		tab_group.add(new FlxText(animationFramerate.x, animationFramerate.y - 18, 0, 'Framerate:'));
		tab_group.add(new FlxText(animationNameInputText.x, animationNameInputText.y - 18, 0, 'Animation Symbol Name/Tag:'));
		tab_group.add(new FlxText(animationIndicesInputText.x, animationIndicesInputText.y - 18, 0, 'ADVANCED - Animation Indices:'));

		tab_group.add(animationInputText);
		tab_group.add(animationNameInputText);
		tab_group.add(animationIndicesInputText);
		tab_group.add(animationFramerate);
		tab_group.add(animationLoopCheckBox);
		tab_group.add(addUpdateButton);
		tab_group.add(removeButton);
		tab_group.add(animationDropDown);
	}

	function reloadAnimList()
	{
		if(target.animations == null) target.animations = [];
		else if(target.animations.length > 0) playAnim(target.animations[0].anim, true);
		curAnim = 0;

		for (text in animsTxtGroup)
			text.kill();

		var spr:ModchartSprite = cast (target.sprite, ModchartSprite);
		if(target.animations.length > 0)
		{
			if(target.firstAnimation == null || !target.sprite.animation.exists(target.firstAnimation))
				target.firstAnimation = target.animations[0].anim;

			mainAnimTxt.text = 'Main Anim.: ${target.firstAnimation}';
		}
		else
		{
			target.firstAnimation = null;
			mainAnimTxt.text = '(No Main Animation)';
		}

		for (num => anim in target.animations)
		{
			var text:FlxText = animsTxtGroup.recycle(FlxText);
			text.x = 10;
			text.y = 32 + (20 * num);
			text.fieldWidth = 800;
			text.fieldHeight = 20;
			if(anim.offsets != null)
				text.text = '${anim.anim}: ${spr.animOffsets.get(anim.anim)}';
			else
				text.text = '${anim.anim}: No offsets';
			if(!spr.animation.exists(anim.anim)) text.text += ' (no frames named "${anim.name}")';

			text.setFormat(null, 16, FlxColor.WHITE, LEFT, OUTLINE_FAST, FlxColor.BLACK);
			text.scrollFactor.set();
			text.borderSize = 1;
			animsTxtGroup.add(text);
		}
		updateTextColors();
		reloadAnimationDropDown();
	}
	
	function reloadAnimationDropDown() {
		var animList:Array<String> = [];
		for (anim in target.animations) animList.push(anim.anim);
		if(animList.length < 1) animList.push('NO ANIMATIONS'); //Prevents crash

		animationDropDown.list = animList;
	}

	inline function updateTextColors()
	{
		for (num => text in animsTxtGroup)
		{
			text.color = FlxColor.WHITE;
			if(num == curAnim) text.color = FlxColor.LIME;
		}
	}

	function playAnim(name:String, force:Bool = false)
	{
		var spr:ModchartSprite = cast (target.sprite, ModchartSprite);
		spr.playAnim(name, force);
		if(!spr.animOffsets.exists(name)) spr.updateHitbox();
	}
	
	final minZoom = 0.25;
	final maxZoom = 2;
	var holdingArrowsTime:Float = 0;
	var holdingArrowsElapsed:Float = 0;
	var holdingFrameTime:Float = 0;
	var holdingFrameElapsed:Float = 0;
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		
		if(PsychUIInputText.focusOn != null) return;

		// ANIMATION SCROLLING
		if(target.animations.length > 1)
		{
			var changedAnim:Bool = false;
			if(FlxG.keys.justPressed.W && (changedAnim = true)) curAnim--;
			else if(FlxG.keys.justPressed.S && (changedAnim = true)) curAnim++;
			else if(FlxG.keys.justPressed.SPACE) changedAnim = true;

			if(changedAnim)
			{
				curAnim = FlxMath.wrap(curAnim, 0, target.animations.length-1);
				playAnim(target.animations[curAnim].anim, true);
				updateTextColors();
			}
		}

		var shiftMult:Float = 1;
		var ctrlMult:Float = 1;
		var shiftMultBig:Float = 1;
		if(FlxG.keys.pressed.SHIFT)
		{
			shiftMult = 4;
			shiftMultBig = 10;
		}
		if(FlxG.keys.pressed.CONTROL) ctrlMult = 0.25;

		// OFFSET
		if(target.sprite.animation.curAnim != null)
		{
			var spr:ModchartSprite = cast (target.sprite, ModchartSprite);
			var anim:String = spr.animation.curAnim.name;
			var changedOffset = false;
			var moveKeysP = [FlxG.keys.justPressed.LEFT, FlxG.keys.justPressed.RIGHT, FlxG.keys.justPressed.UP, FlxG.keys.justPressed.DOWN];
			var moveKeys = [FlxG.keys.pressed.LEFT, FlxG.keys.pressed.RIGHT, FlxG.keys.pressed.UP, FlxG.keys.pressed.DOWN];
			if(moveKeysP.contains(true))
			{
				if(spr.animOffsets.get(anim) != null)
				{
					spr.offset.x += ((moveKeysP[0] ? 1 : 0) - (moveKeysP[1] ? 1 : 0)) * shiftMultBig;
					spr.offset.y += ((moveKeysP[2] ? 1 : 0) - (moveKeysP[3] ? 1 : 0)) * shiftMultBig;
				}
				else spr.offset.x = spr.offset.y = 0;
				changedOffset = true;
			}
	
			if(moveKeys.contains(true))
			{
				holdingArrowsTime += elapsed;
				if(holdingArrowsTime > 0.6)
				{
					holdingArrowsElapsed += elapsed;
					while(holdingArrowsElapsed > (1/60))
					{
						if(spr.animOffsets.get(anim) != null)
						{
							spr.offset.x += ((moveKeys[0] ? 1 : 0) - (moveKeys[1] ? 1 : 0)) * shiftMultBig;
							spr.offset.y += ((moveKeys[2] ? 1 : 0) - (moveKeys[3] ? 1 : 0)) * shiftMultBig;
						}
						else spr.offset.x = spr.offset.y = 0;
						holdingArrowsElapsed -= (1/60);
						changedOffset = true;
					}
				}
			}
			else holdingArrowsTime = 0;
	
			if(FlxG.mouse.pressedRight && (FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0))
			{
				spr.offset.x -= FlxG.mouse.deltaScreenX;
				spr.offset.y -= FlxG.mouse.deltaScreenY;
				changedOffset = true;
			}

			if (FlxG.keys.justPressed.R && FlxG.keys.pressed.CONTROL)
			{
				target.animations[curAnim].offsets = null;
				spr.animOffsets.remove(anim);
				spr.updateHitbox();
				animsTxtGroup.members[curAnim].text = '${anim}: No offsets';
			}
			
			if(changedOffset)
			{
				var offX = Math.round(spr.offset.x);
				var offY = Math.round(spr.offset.y);

				spr.addOffset(anim, offX, offY);
				target.animations[curAnim].offsets = [offX, offY];
				animsTxtGroup.members[curAnim].text = '${anim}: ${spr.animOffsets.get(anim)}';
			}
		}
		else
		{
			holdingArrowsTime = 0;
			holdingArrowsElapsed = 0;
		}

		// CAMERA CONTROLS
		var camX:Float = 0;
		var camY:Float = 0;
		var camMove:Float = elapsed * 500 * shiftMult * ctrlMult;
		if (FlxG.keys.pressed.J) camX -= camMove;
		if (FlxG.keys.pressed.K) camY += camMove;
		if (FlxG.keys.pressed.L) camX += camMove;
		if (FlxG.keys.pressed.I) camY -= camMove;

		if(camX != 0 || camY != 0)
		{
			FlxG.camera.scroll.x += camX;
			FlxG.camera.scroll.y += camY;
		}

		var lastZoom = FlxG.camera.zoom;
		if(FlxG.keys.justPressed.R && !FlxG.keys.pressed.CONTROL)
			FlxG.camera.zoom = 0.5;
		else if (FlxG.keys.pressed.E && FlxG.camera.zoom < maxZoom)
			FlxG.camera.zoom = Math.min(maxZoom, FlxG.camera.zoom + elapsed * FlxG.camera.zoom * shiftMult * ctrlMult);
		else if (FlxG.keys.pressed.Q && FlxG.camera.zoom > minZoom)
			FlxG.camera.zoom = Math.max(minZoom, FlxG.camera.zoom - elapsed * FlxG.camera.zoom * shiftMult * ctrlMult);

		if(FlxG.keys.justPressed.ESCAPE)
		{
			persistentDraw = true;
			close();
		}
	}
}
