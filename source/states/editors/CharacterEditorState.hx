package states.editors;

import flixel.graphics.FlxGraphic;

import flixel.util.FlxDestroyUtil;

import openfl.net.FileReference;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.utils.Assets;

import objects.Character;
import objects.HealthIcon;
import objects.Bar;

import states.editors.content.Prompt;
import states.editors.content.PsychJsonPrinter;

class CharacterEditorState extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	var character:Character;
	var ghost:FlxSprite;
	var animateGhost:Character; //(the ghost of a texture atlas)
	var cameraFollowPointer:FlxSprite;
	var isAnimateSprite:Bool = false;

	var silhouettes:FlxSpriteGroup;
	var dadPosition = FlxPoint.weak();
	var bfPosition = FlxPoint.weak();

	var helpBg:FlxSprite;
	var helpTexts:FlxSpriteGroup;
	var cameraZoomText:FlxText;
	var frameAdvanceText:FlxText;

	var healthBar:Bar;
	var healthIcon:HealthIcon;

	var copiedOffset:Array<Float> = [0, 0];
	var _char:String = null;
	var _goToPlayState:Bool = true;

	var anims = null;
	var animsTxt:FlxText;
	var curAnim = 0;

	private var camEditor:FlxCamera;
	private var camHUD:FlxCamera;

	var UI_box:PsychUIBox;
	var UI_characterbox:PsychUIBox;

	var unsavedProgress:Bool = false;

	#if sys
	var previousDrawEnd:Float = 0;
	var updateSeconds:Float = 0;
	var reportedStalls:Int = 0;

	override function onFocus():Void
	{
		super.onFocus();
		previousDrawEnd = updateSeconds = 0;
	}

	override function draw():Void
	{
		var start = haxe.Timer.stamp();
		super.draw();
		var end = haxe.Timer.stamp();
		if(previousDrawEnd != 0 && end - previousDrawEnd >= 1 && reportedStalls < 3)
		{
			reportedStalls++;
			backend.StepLog.add('Character editor slow frame: ' + Std.int((end - previousDrawEnd) * 1000)
				+ ' ms, state update ' + Std.int(updateSeconds * 1000) + ' ms, state draw ' + Std.int((end - start) * 1000)
				+ ' ms, character ' + _char + ', tab ' + UI_box.selectedName);
			end = haxe.Timer.stamp();
		}
		previousDrawEnd = end;
		updateSeconds = 0;
	}
	#end

	var selectedFormat:FlxTextFormat = new FlxTextFormat(FlxColor.LIME);

	public function new(char:String = null, goToPlayState:Bool = true)
	{
		this._char = char;
		this._goToPlayState = goToPlayState;
		if(this._char == null) this._char = Character.DEFAULT_CHARACTER;

		super();
	}

	function restoreModDirectory():Void
	{
		#if MODS_ALLOWED
		if(startingModDirectory != null) Mods.currentModDirectory = startingModDirectory;
		#end
	}

	override function destroy():Void
	{
		restoreModDirectory();
		super.destroy();
	}

	override function create()
	{
		#if MODS_ALLOWED startingModDirectory = Mods.currentModDirectory; #end
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();

		FlxG.sound.music.stop();
		camEditor = initPsychCamera();

		add(new states.editors.content.EditorMusic(1, 10));

		camHUD = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		FlxG.cameras.add(camHUD, false);

		loadBG();

		silhouettes = new FlxSpriteGroup();
		add(silhouettes);

		var dad:FlxSprite = new FlxSprite(dadPosition.x, dadPosition.y).loadGraphic(Paths.image('editors/silhouetteDad'));
		dad.antialiasing = ClientPrefs.data.antialiasing;
		dad.active = false;
		dad.offset.set(-4, 1);
		silhouettes.add(dad);

		var boyfriend:FlxSprite = new FlxSprite(bfPosition.x, bfPosition.y + 350).loadGraphic(Paths.image('editors/silhouetteBF'));
		boyfriend.antialiasing = ClientPrefs.data.antialiasing;
		boyfriend.active = false;
		boyfriend.offset.set(-6, 2);
		silhouettes.add(boyfriend);

		silhouettes.alpha = 0.25;

		ghost = new FlxSprite();
		ghost.visible = false;
		ghost.alpha = ghostAlpha;
		add(ghost);
		
		animsTxt = new FlxText(38, 32, 400, ''); //(right of the tab of the list of characters)
		animsTxt.setFormat(null, 16, FlxColor.WHITE, LEFT, OUTLINE_FAST, FlxColor.BLACK);
		animsTxt.scrollFactor.set();
		animsTxt.borderSize = 1;
		animsTxt.cameras = [camHUD];

		addCharacter();

		// (a white cross, the one flixel 5's debugger had: flixel 6 keeps it only in debug builds)
		cameraFollowPointer = new FlxSprite().makeGraphic(11, 11, FlxColor.TRANSPARENT, true, 'characterEditorCross');
		cameraFollowPointer.pixels.fillRect(new openfl.geom.Rectangle(5, 0, 1, 11), FlxColor.WHITE);
		cameraFollowPointer.pixels.fillRect(new openfl.geom.Rectangle(0, 5, 11, 1), FlxColor.WHITE);
		cameraFollowPointer.setGraphicSize(40, 40);
		cameraFollowPointer.updateHitbox();

		healthBar = new Bar(30, FlxG.height - 75);
		healthBar.scrollFactor.set();
		healthBar.cameras = [camHUD];

		healthIcon = new HealthIcon(character.healthIcon, false, false);
		healthIcon.y = FlxG.height - 150;
		healthIcon.cameras = [camHUD];

		add(cameraFollowPointer);
		add(healthBar);
		add(healthIcon);
		add(animsTxt);

		var tipText:FlxText = new FlxText(FlxG.width - 300, FlxG.height - 24, 300, "Press F1 for Help", 20);
		tipText.cameras = [camHUD];
		tipText.setFormat(null, 16, FlxColor.WHITE, RIGHT, OUTLINE_FAST, FlxColor.BLACK);
		tipText.borderColor = FlxColor.BLACK;
		tipText.scrollFactor.set();
		tipText.borderSize = 1;
		tipText.active = false;
		add(tipText);

		cameraZoomText = new FlxText(0, 50, 200, 'Zoom: 1x');
		cameraZoomText.setFormat(null, 16, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
		cameraZoomText.scrollFactor.set();
		cameraZoomText.borderSize = 1;
		cameraZoomText.screenCenter(X);
		cameraZoomText.cameras = [camHUD];
		add(cameraZoomText);

		frameAdvanceText = new FlxText(0, 75, 350, '');
		frameAdvanceText.setFormat(null, 16, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
		frameAdvanceText.scrollFactor.set();
		frameAdvanceText.borderSize = 1;
		frameAdvanceText.screenCenter(X);
		frameAdvanceText.cameras = [camHUD];
		add(frameAdvanceText);

		addHelpScreen();
		FlxG.mouse.visible = true;
		FlxG.camera.zoom = 1;

		makeUIMenu();

		// the list of characters on the left of the screen, opened by its tab or Ctrl + F
		charPanel = new states.editors.content.CharacterPickerPanel(camHUD);
		#if MODS_ALLOWED
		charPanel.describe = function(name:String):String
		{
			var mod:String = vsliceOwners.get(name);
			return (mod == null) ? null : ((mod == backend.PolymodCompat.BASE_MOD) ? 'V-Slice' : mod);
		};
		#end
		charPanel.onTabPressed = openCharacterPanel;
		charPanel.onPick = loadCharacterNamed;
		add(charPanel);

		// (the windows opened over a screen and the fade between screens are drawn on the last camera: that was the list's one, hidden
		// with the panel closed, so the question about the unsaved changes couldn't be seen and the editor looked frozen)
		var camOther:FlxCamera = new FlxCamera();
		camOther.bgColor.alpha = 0;
		FlxG.cameras.add(camOther, false);

		updatePointerPos();
		updateHealthBar();
		character.finishAnimation();

		if(ClientPrefs.data.cacheOnGPU) Paths.clearUnusedMemory();

		states.editors.content.ChartEditorStyle.styleEditor(this); //(the editors' look)
		super.create();
	}

	function addHelpScreen()
	{
		var str:Array<String> = ["CAMERA",
		"E/Q/Mouse Wheel - Camera Zoom In/Out",
		"J/K/L/I/Middle Click - Move Camera",
		"R - Reset Camera Zoom",
		"",
		"CHARACTER",
		"Ctrl + R - Reset Current Offset",
		"Ctrl + C - Copy Current Offset",
		"Ctrl + V - Paste Copied Offset on Current Animation",
		"Ctrl + Z/Y - Undo/Redo Offset Changes",
		"Ctrl + F / the tab on the left - List of Characters (type to search, drag to scroll)",
		"W/S - Previous/Next Animation",
		"Space - Replay Animation",
		"Arrow Keys/Mouse & Right Click - Move Offset",
		"A/D - Frame Advance (Back/Forward)",
		"",
		"OTHER",
		"F12 - Toggle Silhouettes",
		"Hold Shift - Move Offsets 10x faster and Camera 4x faster",
		"Hold Control - Move camera 4x slower"];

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

			var helpText:FlxText = new FlxText(0, 0, 600, txt, 16);
			helpText.setFormat(null, 16, FlxColor.WHITE, CENTER, OUTLINE_FAST, FlxColor.BLACK);
			helpText.borderColor = FlxColor.BLACK;
			helpText.scrollFactor.set();
			helpText.borderSize = 1;
			helpText.screenCenter();
			add(helpText);
			helpText.y += ((i - str.length/2) * 32) + 16;
			helpText.active = false;
			helpTexts.add(helpText);
		}
		helpTexts.active = helpTexts.visible = false;
		add(helpTexts);
	}

	function addCharacter(reload:Bool = false)
	{
		var pos:Int = -1;
		if(character != null)
		{
			pos = members.indexOf(character);
			remove(character);
			character.destroy();
		}

		var isPlayer = (reload ? character.isPlayer : !predictCharacterIsNotPlayer(_char));
		#if MODS_ALLOWED
		// (a V-Slice character of another mod is loaded from its own, the others with the mod the editor was opened with)
		if(characterList.length < 1) collectCharacters(); //(the first one is loaded before the list is made)
		var owner:String = vsliceOwners.get(_char);
		Mods.currentModDirectory = (owner != null) ? owner : startingModDirectory;
		#end
		character = new Character(0, 0, _char, isPlayer);
		if(!reload && character.editorIsPlayer != null && isPlayer != character.editorIsPlayer)
		{
			character.isPlayer = !character.isPlayer;
			character.flipX = (character.originalFlipX != character.isPlayer);
			if(check_player != null) check_player.checked = character.isPlayer;
		}
		character.debugMode = true;
		character.missingCharacter = false;
		loadedImage = character.imageFile;
		completeAnimations();

		// (the changes of the one before aren't this one's: Ctrl + Z put its offsets here)
		offsetUndos = [];
		offsetRedos = [];
		offsetChangeAnim = null;
		unsavedProgress = false;

		if(pos > -1) insert(pos, character);
		else add(character);
		updateCharacterPositions();
		reloadAnimList();
		if(healthBar != null && healthIcon != null) updateHealthBar();
	}

	function makeUIMenu()
	{
		UI_box = new PsychUIBox(FlxG.width - 275, 25, 250, 120, ['Ghost', 'Settings']);
		UI_box.scrollFactor.set();
		UI_box.cameras = [camHUD];

		UI_characterbox = new PsychUIBox(UI_box.x - 100, UI_box.y + UI_box.height + 10, 350, 280, ['Animations', 'Character']);
		UI_characterbox.scrollFactor.set();
		UI_characterbox.cameras = [camHUD];
		add(UI_characterbox);
		add(UI_box);

		addGhostUI();
		addSettingsUI();
		addAnimationsUI();
		addCharacterUI();
		reloadCharacterOptions(); //(the scale and the sing length of the first character were shown as 1 and 4, whatever it has)

		UI_box.selectedName = 'Settings';
		UI_characterbox.selectedName = 'Character';
	}

	var ghostAlpha:Float = 0.6;
	var highlightTheGhost:Void->Void;
	function addGhostUI()
	{
		var tab_group = UI_box.getTab('Ghost').menu;

		//var hideGhostButton:PsychUIButton = null;
		var makeGhostButton:PsychUIButton = new PsychUIButton(25, 15, "Make Ghost", function() {
			var anim = anims[curAnim];
			if(!character.isAnimationNull())
			{
				var myAnim = anims[curAnim];
				if(!character.isAnimateAtlas)
				{
					ghost.frames = character.frames; //(its frames were put on the image's own, which every sprite with that image shows)
					ghost.animation.copyFrom(character.animation);
					ghost.animation.play(character.animation.curAnim.name, true, false, character.animation.curAnim.curFrame);
					ghost.animation.pause();
				}
				else if(myAnim != null)
				{
					// (one more character with the same data: the ghost showed nothing for the animations V-Slice's atlases have as frame labels)
					if(animateGhost == null)
					{
						animateGhost = new Character(0, 0, _char, character.isPlayer);
						animateGhost.debugMode = true;
						animateGhost.active = false;
						insert(members.indexOf(ghost), animateGhost);
					}
					animateGhost.missingCharacter = false;
					animateGhost.isVSlice = character.isVSlice;
					animateGhost.isPlayer = character.isPlayer;
					animateGhost.reloadFile(haxe.Json.parse(haxe.Json.stringify(characterFile(loadedImage, true))));
					animateGhost.playAnim(myAnim.anim, true, false, character.atlas.anim.curFrame);
					animateGhost.animPaused = true;
				}
				
				var spr:FlxSprite = !character.isAnimateAtlas ? ghost : animateGhost;
				if(spr != null)
				{
					highlightTheGhost();
					spr.setPosition(character.x, character.y);
					spr.antialiasing = character.antialiasing;
					spr.flipX = character.flipX;
					spr.alpha = ghostAlpha;

					if(spr == ghost)
					{
						spr.scale.set(character.scale.x, character.scale.y);
						spr.updateHitbox();
						spr.origin.copyFrom(character.origin); //(a scaled character grows from the middle of its first frame, not this one's)
					}
					spr.offset.set(character.offset.x, character.offset.y);
					spr.visible = true;

					var otherSpr:FlxSprite = (spr == animateGhost) ? ghost : animateGhost;
					if(otherSpr != null) otherSpr.visible = false;
				}
				/*hideGhostButton.active = true;
				hideGhostButton.alpha = 1;*/
				trace('created ghost image');
			}
		});

		/*hideGhostButton = new PsychUIButton(20 + makeGhostButton.width, makeGhostButton.y, "Hide Ghost", function() {
			ghost.visible = false;
			hideGhostButton.active = false;
			hideGhostButton.alpha = 0.6;
		});
		hideGhostButton.active = false;
		hideGhostButton.alpha = 0.6;*/

		var highlightGhost:PsychUICheckBox = new PsychUICheckBox(20 + makeGhostButton.x + makeGhostButton.width, makeGhostButton.y, "Highlight Ghost", 100);
		highlightTheGhost = highlightGhost.onClick = function()
		{
			var value = highlightGhost.checked ? 125 : 0;
			ghost.colorTransform.redOffset = value;
			ghost.colorTransform.greenOffset = value;
			ghost.colorTransform.blueOffset = value;
			if(animateGhost != null)
			{
				animateGhost.colorTransform.redOffset = value;
				animateGhost.colorTransform.greenOffset = value;
				animateGhost.colorTransform.blueOffset = value;
			}
		};

		var ghostAlphaSlider:PsychUISlider = new PsychUISlider(15, makeGhostButton.y + 25, function(v:Float)
		{
			ghostAlpha = v;
			ghost.alpha = ghostAlpha;
			if(animateGhost != null) animateGhost.alpha = ghostAlpha;

		}, ghostAlpha, 0, 1);
		ghostAlphaSlider.label = 'Opacity:';

		tab_group.add(makeGhostButton);
		//tab_group.add(hideGhostButton);
		tab_group.add(highlightGhost);
		tab_group.add(ghostAlphaSlider);
	}

	var check_player:PsychUICheckBox;
	var charDropDown:PsychUIDropDownMenu;
	function addSettingsUI()
	{
		var tab_group = UI_box.getTab('Settings').menu;

		check_player = new PsychUICheckBox(10, 60, "Playable Character", 100);
		check_player.checked = character.isPlayer;
		check_player.onClick = function()
		{
			character.isPlayer = !character.isPlayer;
			character.flipX = !character.flipX;
			updateCharacterPositions();
			updatePointerPos(false);
		};

		var reloadCharacter:PsychUIButton = new PsychUIButton(140, 20, "Reload Char", function()
		{
			addCharacter(true);
			updatePointerPos();
			reloadCharacterOptions();
			reloadCharacterDropDown();
		});

		var templateCharacter:PsychUIButton = new PsychUIButton(140, 50, "Load Template", function()
		{
			final _template:CharacterFile =
			{
				animations: [
					newAnim('idle', 'BF idle dance'),
					newAnim('singLEFT', 'BF NOTE LEFT0'),
					newAnim('singDOWN', 'BF NOTE DOWN0'),
					newAnim('singUP', 'BF NOTE UP0'),
					newAnim('singRIGHT', 'BF NOTE RIGHT0')
				],
				no_antialiasing: false,
				flip_x: false,
				healthicon: 'face',
				image: 'characters/BOYFRIEND',
				sing_duration: 4,
				scale: 1,
				healthbar_colors: [161, 161, 161],
				camera_position: [0, 0],
				position: [0, 0],
				vocals_file: null
			};

			character.isVSlice = false;
			character.reloadFile(_template);
			loadedImage = character.imageFile;
			character.missingCharacter = false;
			character.color = FlxColor.WHITE;
			character.alpha = 1;
			offsetUndos = [];
			offsetRedos = [];
			offsetChangeAnim = null;
			unsavedProgress = true;
			reloadAnimList();
			reloadCharacterOptions();
			updateCharacterPositions();
			updatePointerPos();
			reloadCharacterDropDown();
			updateHealthBar();
		});
		templateCharacter.normalStyle.bgColor = FlxColor.RED;
		templateCharacter.normalStyle.textColor = FlxColor.WHITE;


		charDropDown = new PsychUIDropDownMenu(10, 30, [''], function(index:Int, intended:String) loadCharacterNamed(intended));
		reloadCharacterDropDown();
		charDropDown.selectedLabel = _char;

		tab_group.add(new FlxText(charDropDown.x, charDropDown.y - 18, 80, 'Character:'));
		tab_group.add(check_player);
		tab_group.add(reloadCharacter);
		tab_group.add(templateCharacter);
		tab_group.add(charDropDown);
	}

	var charPanel:states.editors.content.CharacterPickerPanel;

	function openCharacterPanel():Void
	{
		reloadCharacterDropDown(); //(the characters there are now)
		charPanel.open(characterList, _char);
	}

	// Loads a character of the list by its name (from the list on the left or the one in Settings)
	function loadCharacterNamed(intended:String):Void
	{
		if(intended == null || intended.length < 1) return;

		if(unsavedProgress && intended != _char)
		{
			openSubState(new Prompt('There\'s unsaved progress,\nload another character anyway?', function()
			{
				unsavedProgress = false;
				loadCharacterNamed(intended);
			}, reloadCharacterDropDown, 'Load'));
			return;
		}

		#if MODS_ALLOWED
		restoreModDirectory(); //(looked for with the mod the editor was opened with, the last V-Slice one shown may be of another)
		#end
		var characterPath:String = 'characters/$intended.json';
		var path:String = Paths.getPath(characterPath, TEXT, null, true);
		#if MODS_ALLOWED
		// (or a V-Slice one, which has no file there: it was refused with the cancel sound)
		if (FileSystem.exists(path) || vsliceOwners.exists(intended))
		#else
		if (Assets.exists(path))
		#end
		{
			_char = intended;
			check_player.checked = character.isPlayer;
			addCharacter();
			reloadCharacterOptions();
			reloadCharacterDropDown();
			updatePointerPos();
		}
		else
		{
			reloadCharacterDropDown();
			FlxG.sound.play(Paths.sound('cancelMenu'));
		}
	}

	var animationDropDown:PsychUIDropDownMenu;
	var animationInputText:PsychUIInputText;
	var animationNameInputText:PsychUIInputText;
	var animationIndicesInputText:PsychUIInputText;
	var animationFramerate:PsychUINumericStepper;
	var animationLoopCheckBox:PsychUICheckBox;
	function addAnimationsUI()
	{
		var tab_group = UI_characterbox.getTab('Animations').menu;

		animationInputText = new PsychUIInputText(15, 85, 80, '', 8);
		animationNameInputText = new PsychUIInputText(animationInputText.x, animationInputText.y + 35, 150, '', 8);
		animationIndicesInputText = new PsychUIInputText(animationNameInputText.x, animationNameInputText.y + 40, 250, '', 8);
		animationFramerate = new PsychUINumericStepper(animationInputText.x + 170, animationInputText.y, 1, 24, 0, 240, 0);
		animationLoopCheckBox = new PsychUICheckBox(animationNameInputText.x + 170, animationNameInputText.y - 1, "Should it Loop?", 100);

		animationDropDown = new PsychUIDropDownMenu(15, animationInputText.y - 55, [''], function(selectedAnimation:Int, pressed:String) {
			showAnimationFields(character.animationsArray[selectedAnimation]);
		});

		var addUpdateButton:PsychUIButton = new PsychUIButton(70, animationIndicesInputText.y + 60, "Add/Update", function() {
			var name:String = animationInputText.text.trim();
			if(name.length < 1)
			{
				showNotice('The animation needs a name');
				return;
			}

			var indicesText:String = animationIndicesInputText.text.trim();
			var indices:Array<Int> = [];
			if(indicesText.length > 0)
			{
				var indicesStr:Array<String> = animationIndicesInputText.text.trim().split(',');
				if(indicesStr.length > 0)
				{
					for (ind in indicesStr)
					{
						ind = ind.trim();
						if(ind.length < 1) continue; //(a comma at the end was one more frame 0)
						if(ind.contains('-'))
						{
							var splitIndices:Array<String> = ind.split('-');
							var indexStart:Int = Std.parseInt(splitIndices[0]);
							if(Math.isNaN(indexStart) || indexStart < 0) indexStart = 0;
	
							var indexEnd:Int = Std.parseInt(splitIndices[1]);
							if(Math.isNaN(indexEnd) || indexEnd < indexStart) indexEnd = indexStart;
	
							for (index in indexStart...indexEnd+1)
								indices.push(index);
						}
						else
						{
							var index:Int = Std.parseInt(ind);
							if(!Math.isNaN(index) && index > -1)
								indices.push(index);
						}
					}
				}
			}

			// (an animation that's there is changed on its place, with what else it has: it went to the end of the list)
			var list:Array<AnimArray> = character.animationsArray;
			var index:Int = -1;
			for (i => anim in list) if(index < 0 && anim.anim == name) index = i;

			var symbol:String = animationNameInputText.text;
			var addedAnim:AnimArray = (index < 0) ? newAnim(name, symbol) : Reflect.copy(list[index]);
			if(addedAnim.name != symbol) Reflect.deleteField(addedAnim, 'frameLabel'); //(of a V-Slice character)
			addedAnim.name = symbol;
			addedAnim.fps = Math.round(animationFramerate.value);
			addedAnim.loop = animationLoopCheckBox.checked;
			addedAnim.indices = indices;
			if(index < 0) index = list.push(addedAnim) - 1;
			else list[index] = addedAnim;

			unsavedProgress = true;
			reloadCharacterImage();
			reloadAnimList(index);
			if(!animationFound()) showNotice('Nothing called "$symbol" on the image');
			trace('Added/Updated animation: $name');
		});

		var removeButton:PsychUIButton = new PsychUIButton(180, animationIndicesInputText.y + 60, "Remove", function() {
			var list:Array<AnimArray> = character.animationsArray;
			for (i => anim in list)
				if(animationInputText.text == anim.anim)
				{
					list.remove(anim);
					unsavedProgress = true;
					reloadCharacterImage();
					reloadAnimList((i < curAnim) ? curAnim - 1 : curAnim);
					trace('Removed animation: ' + anim.anim);
					break;
				}
		});
		reloadAnimList();
		animationDropDown.selectedLabel = anims[0] != null ? anims[0].anim : '';

		tab_group.add(new FlxText(animationDropDown.x, animationDropDown.y - 18, 100, 'Animations:'));
		tab_group.add(new FlxText(animationInputText.x, animationInputText.y - 18, 100, 'Animation name:'));
		tab_group.add(new FlxText(animationFramerate.x, animationFramerate.y - 18, 100, 'Framerate:'));
		tab_group.add(new FlxText(animationNameInputText.x, animationNameInputText.y - 18, 150, 'Animation Symbol Name/Tag:'));
		tab_group.add(new FlxText(animationIndicesInputText.x, animationIndicesInputText.y - 18, 170, 'ADVANCED - Animation Indices:'));

		tab_group.add(animationInputText);
		tab_group.add(animationNameInputText);
		tab_group.add(animationIndicesInputText);
		tab_group.add(animationFramerate);
		tab_group.add(animationLoopCheckBox);
		tab_group.add(addUpdateButton);
		tab_group.add(removeButton);
		tab_group.add(animationDropDown);
	}

	var imageInputText:PsychUIInputText;
	var healthIconInputText:PsychUIInputText;
	var vocalsInputText:PsychUIInputText;

	var singDurationStepper:PsychUINumericStepper;
	var scaleStepper:PsychUINumericStepper;
	var positionXStepper:PsychUINumericStepper;
	var positionYStepper:PsychUINumericStepper;
	var positionCameraXStepper:PsychUINumericStepper;
	var positionCameraYStepper:PsychUINumericStepper;

	var flipXCheckBox:PsychUICheckBox;
	var noAntialiasingCheckBox:PsychUICheckBox;

	var healthColorStepperR:PsychUINumericStepper;
	var healthColorStepperG:PsychUINumericStepper;
	var healthColorStepperB:PsychUINumericStepper;
	function addCharacterUI()
	{
		var tab_group = UI_characterbox.getTab('Character').menu;

		imageInputText = new PsychUIInputText(15, 30, 200, character.imageFile, 8);
		var reloadImage:PsychUIButton = new PsychUIButton(imageInputText.x + 210, imageInputText.y - 3, "Reload Image", function()
		{
			if(!imageExists(imageInputText.text))
			{
				showNotice('Image not found: ' + imageInputText.text);
				return;
			}
			character.imageFile = imageInputText.text;
			loadedImage = character.imageFile;
			reloadCharacterImage();
			updatePointerPos(false);
			unsavedProgress = true;
		});

		var decideIconColor:PsychUIButton = new PsychUIButton(reloadImage.x, reloadImage.y + 30, "Get Icon Color", function()
			{
				var coolColor:FlxColor = FlxColor.fromInt(CoolUtil.dominantColor(healthIcon));
				character.healthColorArray[0] = coolColor.red;
				character.healthColorArray[1] = coolColor.green;
				character.healthColorArray[2] = coolColor.blue;
				updateHealthBar();
				unsavedProgress = true;
			});

		healthIconInputText = new PsychUIInputText(15, imageInputText.y + 35, 75, healthIcon.getCharacter(), 8);

		vocalsInputText = new PsychUIInputText(15, healthIconInputText.y + 35, 75, character.vocalsFile != null ? character.vocalsFile : '', 8);

		singDurationStepper = new PsychUINumericStepper(15, vocalsInputText.y + 45, 0.1, 4, 0, 999, 1);

		scaleStepper = new PsychUINumericStepper(15, singDurationStepper.y + 40, 0.1, 1, 0.05, 10, 2);

		flipXCheckBox = new PsychUICheckBox(singDurationStepper.x + 80, singDurationStepper.y, "Flip X", 50);
		flipXCheckBox.checked = character.flipX;
		if(character.isPlayer) flipXCheckBox.checked = !flipXCheckBox.checked;
		flipXCheckBox.onClick = function() {
			character.originalFlipX = !character.originalFlipX;
			character.flipX = (character.originalFlipX != character.isPlayer);
		};

		noAntialiasingCheckBox = new PsychUICheckBox(flipXCheckBox.x, flipXCheckBox.y + 40, "No Antialiasing", 80);
		noAntialiasingCheckBox.checked = character.noAntialiasing;
		noAntialiasingCheckBox.onClick = function() {
			character.antialiasing = false;
			if(!noAntialiasingCheckBox.checked && ClientPrefs.data.antialiasing) {
				character.antialiasing = true;
			}
			character.noAntialiasing = noAntialiasingCheckBox.checked;
		};

		positionXStepper = new PsychUINumericStepper(flipXCheckBox.x + 110, flipXCheckBox.y, 10, character.positionArray[0], -9000, 9000, 0);
		positionYStepper = new PsychUINumericStepper(positionXStepper.x + 70, positionXStepper.y, 10, character.positionArray[1], -9000, 9000, 0);

		positionCameraXStepper = new PsychUINumericStepper(positionXStepper.x, positionXStepper.y + 40, 10, character.cameraPosition[0], -9000, 9000, 0);
		positionCameraYStepper = new PsychUINumericStepper(positionYStepper.x, positionYStepper.y + 40, 10, character.cameraPosition[1], -9000, 9000, 0);

		var saveCharacterButton:PsychUIButton = new PsychUIButton(reloadImage.x, noAntialiasingCheckBox.y + 40, "Save Character", function() {
			saveCharacter();
		});

		healthColorStepperR = new PsychUINumericStepper(singDurationStepper.x, saveCharacterButton.y, 20, character.healthColorArray[0], 0, 255, 0);
		healthColorStepperG = new PsychUINumericStepper(singDurationStepper.x + 65, saveCharacterButton.y, 20, character.healthColorArray[1], 0, 255, 0);
		healthColorStepperB = new PsychUINumericStepper(singDurationStepper.x + 130, saveCharacterButton.y, 20, character.healthColorArray[2], 0, 255, 0);

		tab_group.add(new FlxText(15, imageInputText.y - 18, 100, 'Image file name:'));
		tab_group.add(new FlxText(15, healthIconInputText.y - 18, 100, 'Health icon name:'));
		tab_group.add(new FlxText(15, vocalsInputText.y - 18, 100, 'Vocals File Postfix:'));
		tab_group.add(new FlxText(15, singDurationStepper.y - 18, 120, 'Sing Animation length:'));
		tab_group.add(new FlxText(15, scaleStepper.y - 18, 100, 'Scale:'));
		tab_group.add(new FlxText(positionXStepper.x, positionXStepper.y - 18, 100, 'Character X/Y:'));
		tab_group.add(new FlxText(positionCameraXStepper.x, positionCameraXStepper.y - 18, 100, 'Camera X/Y:'));
		tab_group.add(new FlxText(healthColorStepperR.x, healthColorStepperR.y - 18, 100, 'Health Bar R/G/B:'));
		tab_group.add(imageInputText);
		tab_group.add(reloadImage);
		tab_group.add(decideIconColor);
		tab_group.add(healthIconInputText);
		tab_group.add(vocalsInputText);
		tab_group.add(singDurationStepper);
		tab_group.add(scaleStepper);
		tab_group.add(flipXCheckBox);
		tab_group.add(noAntialiasingCheckBox);
		tab_group.add(positionXStepper);
		tab_group.add(positionYStepper);
		tab_group.add(positionCameraXStepper);
		tab_group.add(positionCameraYStepper);
		tab_group.add(healthColorStepperR);
		tab_group.add(healthColorStepperG);
		tab_group.add(healthColorStepperB);
		tab_group.add(saveCharacterButton);
	}

	public function UIEvent(id:String, sender:Dynamic) {
		//trace(id, sender);
		if(id == PsychUICheckBox.CLICK_EVENT)
			unsavedProgress = true;

		if(id == PsychUIInputText.CHANGE_EVENT)
		{
			if(sender == healthIconInputText) {
				var lastIcon = healthIcon.getCharacter();
				healthIcon.changeIcon(healthIconInputText.text, false);
				character.healthIcon = healthIconInputText.text;
				if(lastIcon != healthIcon.getCharacter()) updatePresence();
				unsavedProgress = true;
			}
			else if(sender == vocalsInputText)
			{
				character.vocalsFile = vocalsInputText.text;
				unsavedProgress = true;
			}
			else if(sender == imageInputText)
			{
				character.imageFile = imageInputText.text;
				unsavedProgress = true;
			}
		}
		else if(id == PsychUINumericStepper.CHANGE_EVENT)
		{
			// (a field that was only clicked on says so too: what the character has isn't changed by it, nor rounded to what the field shows)
			var current:Null<Float> = stepperValue(sender);
			if(current != null && FlxMath.roundDecimal(current, sender.decimals) == sender.value) return;

			if (sender == scaleStepper)
			{
				character.jsonScale = scaleStepper.value;
				reloadCharacterImage();
				updatePointerPos(false);
				unsavedProgress = true;
			}
			else if(sender == positionXStepper)
			{
				character.positionArray[0] = positionXStepper.value;
				updateCharacterPositions();
				unsavedProgress = true;
			}
			else if(sender == positionYStepper)
			{
				character.positionArray[1] = positionYStepper.value;
				updateCharacterPositions();
				unsavedProgress = true;
			}
			else if(sender == singDurationStepper)
			{
				character.singDuration = singDurationStepper.value;
				unsavedProgress = true;
			}
			else if(sender == positionCameraXStepper)
			{
				character.cameraPosition[0] = positionCameraXStepper.value;
				updatePointerPos();
				unsavedProgress = true;
			}
			else if(sender == positionCameraYStepper)
			{
				character.cameraPosition[1] = positionCameraYStepper.value;
				updatePointerPos();
				unsavedProgress = true;
			}
			else if(sender == healthColorStepperR)
			{
				character.healthColorArray[0] = Math.round(healthColorStepperR.value);
				updateHealthBar();
				unsavedProgress = true;
			}
			else if(sender == healthColorStepperG)
			{
				character.healthColorArray[1] = Math.round(healthColorStepperG.value);
				updateHealthBar();
				unsavedProgress = true;
			}
			else if(sender == healthColorStepperB)
			{
				character.healthColorArray[2] = Math.round(healthColorStepperB.value);
				updateHealthBar();
				unsavedProgress = true;
			}
		}
	}

	// The image the character shows: the field's may be half written
	var loadedImage:String = '';

	function imageExists(image:String):Bool
	{
		if(Paths.fileExists('images/$image/Animation.json', TEXT)) return true;
		try
		{
			for (one in image.split(',')) if(Paths.getAtlas(one.trim()) == null) return false;
		}
		catch(e:Dynamic) return false;
		return true;
	}

	/**
	 * Makes the character again with what's on the editor, the way the game loads its file: its size, the place the camera looks at,
	 * the offsets and what each kind of character has (frame labels, more than one atlas, mirrored animations) are what the song has.
	 */
	function reloadCharacterImage()
	{
		var playing:String = character.getAnimationName();
		var frame:Int = 0;
		var paused:Bool = false;
		if(!character.isAnimationNull())
		{
			frame = character.isAnimateAtlas ? character.atlas.anim.curFrame : character.animation.curAnim.curFrame;
			paused = character.animPaused;
		}

		var typed:String = character.imageFile;
		var json:Dynamic = characterFile(loadedImage, true);
		if(character.fileData != null && character.fileData.image != loadedImage) Reflect.deleteField(json, 'vsliceAtlas'); //(of the image before)

		character.reloadFile(json);
		character.imageFile = typed;
		character.color = FlxColor.WHITE;
		character.alpha = 1;
		anims = character.animationsArray;

		if(playing != null && character.hasAnimation(playing))
		{
			character.playAnim(playing, true, false, paused ? frame : 0);
			if(paused) character.animPaused = true;
		}
	}

	// What the character has of a number field
	function stepperValue(stepper:Dynamic):Null<Float>
	{
		if(stepper == scaleStepper) return character.jsonScale;
		if(stepper == singDurationStepper) return character.singDuration;
		if(stepper == positionXStepper) return character.positionArray[0];
		if(stepper == positionYStepper) return character.positionArray[1];
		if(stepper == positionCameraXStepper) return character.cameraPosition[0];
		if(stepper == positionCameraYStepper) return character.cameraPosition[1];
		if(stepper == healthColorStepperR) return character.healthColorArray[0];
		if(stepper == healthColorStepperG) return character.healthColorArray[1];
		if(stepper == healthColorStepperB) return character.healthColorArray[2];
		return null;
	}

	function reloadCharacterOptions() {
		if(UI_characterbox == null) return;

		check_player.checked = character.isPlayer;
		imageInputText.text = character.imageFile;
		healthIconInputText.text = character.healthIcon;
		vocalsInputText.text = character.vocalsFile != null ? character.vocalsFile : '';
		singDurationStepper.value = character.singDuration;
		scaleStepper.value = character.jsonScale;
		flipXCheckBox.checked = character.originalFlipX;
		noAntialiasingCheckBox.checked = character.noAntialiasing;
		positionXStepper.value = character.positionArray[0];
		positionYStepper.value = character.positionArray[1];
		positionCameraXStepper.value = character.cameraPosition[0];
		positionCameraYStepper.value = character.cameraPosition[1];
		reloadAnimationDropDown();
		updateHealthBar();
	}

	var draggingOffset:Bool = false;
	var holdingArrowsTime:Float = 0;
	var holdingArrowsElapsed:Float = 0;
	var holdingFrameTime:Float = 0;
	var holdingFrameElapsed:Float = 0;

	// The offset changes that can be undone (Ctrl + Z) and redone (Ctrl + Y), of any animation
	var offsetUndos:Array<{anim:String, from:Array<Float>, to:Array<Float>}> = [];
	var offsetRedos:Array<{anim:String, from:Array<Float>, to:Array<Float>}> = [];
	var offsetChangeAnim:String = null;
	var offsetChangeFrom:Array<Float> = null;

	function commitOffsetChange():Void
	{
		if(offsetChangeAnim == null) return;

		var name:String = offsetChangeAnim;
		offsetChangeAnim = null;
		var anim = Lambda.find(anims, (one) -> one.anim == name);
		if(anim == null || anim.offsets == null) return;

		var to:Array<Float> = [anim.offsets[0], anim.offsets[1]];
		if(to[0] == offsetChangeFrom[0] && to[1] == offsetChangeFrom[1]) return;
		unsavedProgress = true;
		offsetUndos.push({anim: name, from: offsetChangeFrom, to: to});
		if(offsetUndos.length > 100) offsetUndos.shift();
		offsetRedos = [];
	}

	function undoOffsetChange(redo:Bool):Void
	{
		var change = redo ? offsetRedos.pop() : offsetUndos.pop();
		if(change == null) return;
		(redo ? offsetUndos : offsetRedos).push(change);

		var index:Int = -1;
		for (i => anim in anims) if(anim.anim == change.anim) index = i;
		if(index < 0 || anims[index].offsets == null) return;

		var offsets:Array<Float> = redo ? change.to : change.from;
		if(curAnim != index)
		{
			curAnim = index;
			character.playAnim(change.anim, true);
		}
		setOffsets(anims[index], offsets[0], offsets[1]);
		unsavedProgress = true;
	}

	// Gives an animation its offsets, and moves the character if it's the one playing
	function setOffsets(anim:AnimArray, x:Float, y:Float):Void
	{
		anim.offsets[0] = Std.int(x);
		anim.offsets[1] = Std.int(y);
		character.addOffset(anim.anim, anim.offsets[0], anim.offsets[1]);
		if(character.getAnimationName() == anim.anim) character.applyAnimationOffsets(anim.anim);
		updateText();
	}

	override function update(elapsed:Float)
	{
		#if sys var start = haxe.Timer.stamp(); #end
		updateEditor(elapsed);
		#if sys updateSeconds += haxe.Timer.stamp() - start; #end
	}

	function updateEditor(elapsed:Float):Void
	{
		super.update(elapsed);

		// (ESCAPE closes the list of characters first, even while its search field has the keys)
		if(charPanel.isOpen && FlxG.keys.justPressed.ESCAPE)
		{
			charPanel.close();
			return;
		}
		if(PsychUIInputText.focusOn != null)
		{
			ClientPrefs.toggleVolumeKeys(false);
			return;
		}
		ClientPrefs.toggleVolumeKeys(true);

		var shiftMult:Float = 1;
		var ctrlMult:Float = 1;
		var shiftMultBig:Float = 1;
		if(FlxG.keys.pressed.SHIFT)
		{
			shiftMult = 4;
			shiftMultBig = 10;
		}
		if(FlxG.keys.pressed.CONTROL) ctrlMult = 0.25;

		// CAMERA CONTROLS
		if (FlxG.keys.pressed.J) FlxG.camera.scroll.x -= elapsed * 500 * shiftMult * ctrlMult;
		if (FlxG.keys.pressed.K) FlxG.camera.scroll.y += elapsed * 500 * shiftMult * ctrlMult;
		if (FlxG.keys.pressed.L) FlxG.camera.scroll.x += elapsed * 500 * shiftMult * ctrlMult;
		if (FlxG.keys.pressed.I) FlxG.camera.scroll.y -= elapsed * 500 * shiftMult * ctrlMult;

		var lastZoom = FlxG.camera.zoom;
		if(FlxG.keys.justPressed.R && !FlxG.keys.pressed.CONTROL) FlxG.camera.zoom = 1;
		else if (FlxG.keys.pressed.E && FlxG.camera.zoom < 3) {
			FlxG.camera.zoom += elapsed * FlxG.camera.zoom * shiftMult * ctrlMult;
			if(FlxG.camera.zoom > 3) FlxG.camera.zoom = 3;
		}
		else if (FlxG.keys.pressed.Q && FlxG.camera.zoom > 0.1) {
			FlxG.camera.zoom -= elapsed * FlxG.camera.zoom * shiftMult * ctrlMult;
			if(FlxG.camera.zoom < 0.1) FlxG.camera.zoom = 0.1;
		}

		var onPanel:Bool = charPanel.mouseOver();
		var onUI:Bool = onPanel || FlxG.mouse.overlaps(UI_box.bg, camHUD) || FlxG.mouse.overlaps(UI_characterbox.bg, camHUD);
		if(!onUI) states.editors.content.EditorMouse.cameraControls(FlxG.camera, 0.1, 3);

		if(lastZoom != FlxG.camera.zoom) cameraZoomText.text = 'Zoom: ' + FlxMath.roundDecimal(FlxG.camera.zoom, 2) + 'x';

		// CHARACTER CONTROLS
		var changedAnim:Bool = false;
		if(anims.length > 1)
		{
			if(FlxG.keys.justPressed.W && (changedAnim = true)) curAnim--;
			else if(FlxG.keys.justPressed.S && (changedAnim = true)) curAnim++;

			if(changedAnim)
			{
				curAnim = FlxMath.wrap(curAnim, 0, anims.length-1);
				character.playAnim(anims[curAnim].anim, true);
				updateText();
			}
		}

		// (counted on the animation's own offsets: the sprite's has more in it, what the scale moves it by)
		var anim = anims[curAnim];
		var changedOffset = false;
		var offsetBefore:Array<Float> = (anim != null) ? [anim.offsets[0], anim.offsets[1]] : [0, 0];
		var offset:Array<Float> = offsetBefore.copy();
		var moveKeysP = [FlxG.keys.justPressed.LEFT, FlxG.keys.justPressed.RIGHT, FlxG.keys.justPressed.UP, FlxG.keys.justPressed.DOWN];
		var moveKeys = [FlxG.keys.pressed.LEFT, FlxG.keys.pressed.RIGHT, FlxG.keys.pressed.UP, FlxG.keys.pressed.DOWN];
		if(moveKeysP.contains(true))
		{
			offset[0] += ((moveKeysP[0] ? 1 : 0) - (moveKeysP[1] ? 1 : 0)) * shiftMultBig;
			offset[1] += ((moveKeysP[2] ? 1 : 0) - (moveKeysP[3] ? 1 : 0)) * shiftMultBig;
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
					offset[0] += ((moveKeys[0] ? 1 : 0) - (moveKeys[1] ? 1 : 0)) * shiftMultBig;
					offset[1] += ((moveKeys[2] ? 1 : 0) - (moveKeys[3] ? 1 : 0)) * shiftMultBig;
					holdingArrowsElapsed -= (1/60);
					changedOffset = true;
				}
			}
		}
		else holdingArrowsTime = 0;

		if(FlxG.mouse.justPressedRight) draggingOffset = !onUI; //(not when it starts on a window)
		else if(draggingOffset && FlxG.mouse.pressedRight && (FlxG.mouse.deltaViewX != 0 || FlxG.mouse.deltaViewY != 0))
		{
			offset[0] -= FlxG.mouse.deltaViewX;
			offset[1] -= FlxG.mouse.deltaViewY;
			changedOffset = true;
		}

		if(FlxG.keys.pressed.CONTROL)
		{
			if(FlxG.keys.justPressed.F)
			{
				if(charPanel.isOpen) charPanel.close();
				else openCharacterPanel();
			}
			else if(FlxG.keys.justPressed.C)
			{
				copiedOffset = offset.copy();
			}
			else if(FlxG.keys.justPressed.V)
			{
				offset = copiedOffset.copy();
				changedOffset = true;
			}
			else if(FlxG.keys.justPressed.R)
			{
				offset = [0, 0];
				changedOffset = true;
			}
			else if(FlxG.keys.justPressed.Z || FlxG.keys.justPressed.Y)
			{
				commitOffsetChange();
				undoOffsetChange(FlxG.keys.justPressed.Y || FlxG.keys.pressed.SHIFT);
			}
		}

		if(changedOffset && anim != null)
		{
			setOffsets(anim, offset[0], offset[1]);

			// (one step to undo for each move: a key press, or all of a drag or of a held key)
			if(offsetChangeAnim == null)
			{
				offsetChangeAnim = anim.anim;
				offsetChangeFrom = offsetBefore;
			}
		}
		if(offsetChangeAnim != null && !moveKeys.contains(true) && !FlxG.mouse.pressedRight)
			commitOffsetChange();

		var txt = 'ERROR: No Animation Found';
		var clr = FlxColor.RED;
		if(animationFound())
		{
			if(FlxG.keys.pressed.A || FlxG.keys.pressed.D)
			{
				holdingFrameTime += elapsed;
				if(holdingFrameTime > 0.5) holdingFrameElapsed += elapsed;
			}
			else holdingFrameTime = 0;

			if(FlxG.keys.justPressed.SPACE)
				character.playAnim(character.getAnimationName(), true);

			var frames:Int = -1;
			var length:Int = -1;
			if(!character.isAnimateAtlas && character.animation.curAnim != null)
			{
				frames = character.animation.curAnim.curFrame;
				length = character.animation.curAnim.numFrames;
			}
			else if(character.isAnimateAtlas && character.atlas.anim != null)
			{
				frames = character.atlas.anim.curFrame;
				length = character.atlas.anim.length;
			}

			if(length >= 0)
			{
				if(FlxG.keys.justPressed.A || FlxG.keys.justPressed.D || holdingFrameTime > 0.5)
				{
					var isLeft = false;
					if((holdingFrameTime > 0.5 && FlxG.keys.pressed.A) || FlxG.keys.justPressed.A) isLeft = true;
					character.animPaused = true;
	
					if(holdingFrameTime <= 0.5 || holdingFrameElapsed > 0.1)
					{
						frames = FlxMath.wrap(frames + Std.int(isLeft ? -shiftMult : shiftMult), 0, length-1);
						if(!character.isAnimateAtlas) character.animation.curAnim.curFrame = frames;
						else character.atlas.anim.curFrame = frames;
						holdingFrameElapsed -= 0.1;
					}
				}
	
				txt = 'Frames: ( $frames / ${length-1} )';
				//if(character.animation.curAnim.paused) txt += ' - PAUSED';
				clr = FlxColor.WHITE;
			}
		}
		if(noticeTime > 0)
		{
			noticeTime -= elapsed;
			txt = notice;
			clr = FlxColor.RED;
		}
		if(txt != frameAdvanceText.text) frameAdvanceText.text = txt;
		frameAdvanceText.color = clr;

		// OTHER CONTROLS
		if(FlxG.keys.justPressed.F12)
			silhouettes.visible = !silhouettes.visible;

		if(FlxG.keys.justPressed.F1 || (helpBg.visible && FlxG.keys.justPressed.ESCAPE))
		{
			charPanel.close();
			helpBg.visible = !helpBg.visible;
			helpTexts.visible = helpBg.visible;
		}
		else if(FlxG.keys.justPressed.ESCAPE)
		{
			if(!_goToPlayState)
			{
				if(!unsavedProgress)
				{
					restoreModDirectory();
					MusicBeatState.switchState(new states.editors.MasterEditorMenu());
					FlxG.sound.playMusic(Paths.music('freakyMenu'));
				}
				else openSubState(new ExitConfirmationPrompt());
			}
			else if(unsavedProgress)
				openSubState(new Prompt('There\'s unsaved progress,\nare you sure you want to exit?', returnToSong, 'Exit'));
			else returnToSong();
			return;
		}
	}

	function returnToSong():Void
	{
		FlxG.mouse.visible = false;
		restoreModDirectory();
		MusicBeatState.switchState(new PlayState());
	}

	final assetFolder = 'week1';  //load from assets/week1/
	inline function loadBG()
	{
		var lastLoaded = Paths.currentLevel;
		Paths.currentLevel = assetFolder;

		/////////////
		// bg data //
		/////////////
		#if !BASE_GAME_FILES
		camEditor.bgColor = 0xFF666666;
		#else
		var bg:BGSprite = new BGSprite('stageback', -600, -200, 0.9, 0.9);
		add(bg);

		var stageFront:BGSprite = new BGSprite('stagefront', -650, 600, 0.9, 0.9);
		stageFront.setGraphicSize(Std.int(stageFront.width * 1.1));
		stageFront.updateHitbox();
		add(stageFront);
		#end

		dadPosition.set(100, 100);
		bfPosition.set(770, 100);
		/////////////

		Paths.currentLevel = lastLoaded;
	}

	inline function updatePointerPos(?snap:Bool = true)
	{
		if(character == null || cameraFollowPointer == null) return;

		var offX:Float = 0;
		var offY:Float = 0;
		if(!character.isPlayer)
		{
			offX = character.getMidpoint().x + 150 + character.cameraPosition[0];
			offY = character.getMidpoint().y - 100 + character.cameraPosition[1];
		}
		else
		{
			offX = character.getMidpoint().x - 100 - character.cameraPosition[0];
			offY = character.getMidpoint().y - 100 + character.cameraPosition[1];
		}
		// (its middle is the place the camera looks at: that was its corner, 20 pixels away)
		cameraFollowPointer.setPosition(offX - cameraFollowPointer.width / 2, offY - cameraFollowPointer.height / 2);

		if(snap)
		{
			FlxG.camera.scroll.x = cameraFollowPointer.getMidpoint().x - FlxG.width/2;
			FlxG.camera.scroll.y = cameraFollowPointer.getMidpoint().y - FlxG.height/2;
		}
	}

	inline function updateHealthBar()
	{
		healthColorStepperR.value = character.healthColorArray[0];
		healthColorStepperG.value = character.healthColorArray[1];
		healthColorStepperB.value = character.healthColorArray[2];
		healthBar.leftBar.color = healthBar.rightBar.color = FlxColor.fromRGB(character.healthColorArray[0], character.healthColorArray[1], character.healthColorArray[2]);
		healthIcon.changeIcon(character.healthIcon, false);
		updatePresence();
	}

	inline function updatePresence() {
		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence("Character Editor", "Character: " + _char, healthIcon.getCharacter());
		#end
	}

	function reloadAnimList(select:Int = 0)
	{
		anims = character.animationsArray;
		curAnim = Std.int(Math.max(0, Math.min(select, anims.length - 1)));
		if(anims.length > 0) character.playAnim(anims[curAnim].anim, true);

		updateText();
		if(animationDropDown != null) reloadAnimationDropDown();
	}

	// If the character has what the selected animation asks for (its image may have nothing with that name)
	function animationFound():Bool
	{
		var anim:AnimArray = anims[curAnim];
		if(anim == null || character.isAnimationNull()) return false;
		return character.isAnimateAtlas ? character.atlas.anim.getByName(anim.anim) != null : character.animation.exists(anim.anim);
	}

	// What an old or handmade file can leave out: with no offsets an animation couldn't be moved, with no indices picking it crashed
	function completeAnimations():Void
	{
		if(character.animationsArray == null) character.animationsArray = [];
		for (anim in character.animationsArray)
		{
			if(anim.offsets == null || anim.offsets.length < 2) anim.offsets = [0, 0];
			if(anim.indices == null) anim.indices = [];
		}
	}

	function showAnimationFields(anim:AnimArray):Void
	{
		if(anim == null) return;
		animationInputText.text = anim.anim;
		animationNameInputText.text = anim.name;
		animationLoopCheckBox.checked = anim.loop;
		animationFramerate.value = anim.fps;
		animationIndicesInputText.text = anim.indices.join(',');
	}

	// A message in the place of the frame's number, for a few seconds
	var notice:String = null;
	var noticeTime:Float = 0;
	function showNotice(text:String):Void
	{
		notice = text;
		noticeTime = 3;
		FlxG.sound.play(Paths.sound('cancelMenu'));
	}

	inline function updateText()
	{
		animsTxt.removeFormat(selectedFormat);

		var intendText:String = '';
		for (num => anim in anims)
		{
			if(num > 0) intendText += '\n';

			if(num == curAnim)
			{
				var n:Int = intendText.length;
				intendText += anim.anim + ": " + anim.offsets;
				animsTxt.addFormat(selectedFormat, n, intendText.length);
			}
			else intendText += anim.anim + ": " + anim.offsets;
		}
		animsTxt.text = intendText;
	}

	inline function updateCharacterPositions()
	{
		if((character != null && !character.isPlayer) || (character == null && predictCharacterIsNotPlayer(_char))) character.setPosition(dadPosition.x, dadPosition.y);
		else character.setPosition(bfPosition.x, bfPosition.y);

		character.x += character.positionArray[0];
		character.y += character.positionArray[1];
		updatePointerPos(false);
	}

	inline function predictCharacterIsNotPlayer(name:String)
	{
		return (name != 'bf' && !name.startsWith('bf-') && !name.endsWith('-player') && !name.endsWith('-playable') && !name.endsWith('-dead')) ||
				name.endsWith('-opponent') || name.startsWith('gf-') || name.endsWith('-gf') || name == 'gf';
	}

	inline function newAnim(anim:String, name:String):AnimArray
	{
		return {
			offsets: [0, 0],
			loop: false,
			fps: 24,
			anim: anim,
			indices: [],
			name: name
		};
	}

	var characterList:Array<String> = [];

	// The V-Slice characters on the list, by the mod each one is from: the editor goes to that mod to load one (its images are there).
	// The mod the editor was opened with is put back when it's left
	var vsliceOwners:Map<String, String> = [];
	var startingModDirectory:String = null;

	function reloadCharacterDropDown() {
		collectCharacters();
		if(characterList.length < 1) characterList.push('');
		charDropDown.list = characterList;
		charDropDown.selectedLabel = _char;
	}

	function collectCharacters():Void {
		characterList = Mods.mergeAllTextsNamed('data/characterList.txt');
		var foldersToCheck:Array<String> = Mods.directoriesWithFile(Paths.getSharedPath(), 'characters/');
		for (folder in foldersToCheck)
			for (file in FileSystem.readDirectory(folder))
				if(file.toLowerCase().endsWith('.json'))
				{
					var charToCheck:String = file.substr(0, file.length - 5);
					if(!characterList.contains(charToCheck))
						characterList.push(charToCheck);
				}

		// (only the ones that can be opened: the game's list had "pico-player", which has no file, and picking it did nothing)
		#if MODS_ALLOWED
		var listMod:String = Mods.currentModDirectory;
		restoreModDirectory();
		characterList = [for (name in characterList) if(name.length > 0 && FileSystem.exists(Paths.getPath('characters/$name.json', TEXT, null, true))) name];
		Mods.currentModDirectory = listMod;
		#else
		characterList = [for (name in characterList) if(name.length > 0 && Assets.exists(Paths.getPath('characters/$name.json', TEXT))) name];
		#end

		// and the V-Slice ones, which are in "data/characters" (a mod's Girlfriend as a player, "gfplayer", wasn't there): the ones of the
		// mod the editor was opened with (the song's, or the one picked on the editors' menu) and of the base game
		#if MODS_ALLOWED
		vsliceOwners.clear();
		var oldMod:String = Mods.currentModDirectory;
		Mods.currentModDirectory = startingModDirectory;
		var entries = backend.PolymodCompat.listCharacters();
		Mods.currentModDirectory = oldMod;
		for (entry in entries)
		{
			if(characterList.contains(entry.id)) continue;
			characterList.push(entry.id);
			vsliceOwners.set(entry.id, entry.mod);
		}
		#end
	}

	function reloadAnimationDropDown() {
		var animList:Array<String> = [];
		for (anim in anims) animList.push(anim.anim);
		if(animList.length < 1) animList.push('NO ANIMATIONS'); //Prevents crash

		animationDropDown.list = animList;
		animationDropDown.selectedLabel = animList[Std.int(Math.max(0, curAnim))];
		showAnimationFields(anims[curAnim]); //(they kept the ones of the character before, "Add/Update" gave them to this one)
	}

	// save
	var _file:FileReference;
	function savedAs(saved:String):Void
	{
		#if MODS_ALLOWED
		// saved with another name: that's the character being edited from now on (the next save offered to replace the first one)
		if(saved != null && saved.toLowerCase().endsWith('.json')) saved = saved.substr(0, saved.length - 5);
		if(saved != null && saved.length > 0 && saved != _char && FileSystem.exists(Paths.getPath('characters/$saved.json', TEXT, null, true)))
		{
			_char = saved;
			reloadCharacterDropDown();
			updatePresence();
		}
		#end
		unsavedProgress = false;
	}

	function onSaveComplete(_):Void
	{
		if(_file == null) return;
		savedAs(_file.name);
		_file.removeEventListener(Event.COMPLETE, onSaveComplete);
		_file.removeEventListener(Event.CANCEL, onSaveCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		_file = null;
		FlxG.log.notice("Successfully saved file.");
	}

	/**
		* Called when the save file dialog is cancelled.
		*/
	function onSaveCancel(_):Void
	{
		if(_file == null) return;
		_file.removeEventListener(Event.COMPLETE, onSaveComplete);
		_file.removeEventListener(Event.CANCEL, onSaveCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		_file = null;
	}

	/**
		* Called if there is an error while saving the gameplay recording.
		*/
	function onSaveError(_):Void
	{
		if(_file == null) return;
		_file.removeEventListener(Event.COMPLETE, onSaveComplete);
		_file.removeEventListener(Event.CANCEL, onSaveCancel);
		_file.removeEventListener(IOErrorEvent.IO_ERROR, onSaveError);
		_file = null;
		FlxG.log.error("Problem saving file");
	}

	function saveCharacter() {
		if(_file != null) return;

		#if MODS_ALLOWED
		if(character != null && character.isVSlice) backend.PolymodCompat.warnPsychExport('character');
		#end

		var data:String = PsychJsonPrinter.print(characterFile(character.imageFile, !character.isVSlice), ['offsets', 'position', 'healthbar_colors', 'camera_position', 'indices']);

		if (data.length > 0)
		{
			if(backend.DirectPlay.editorSave('$_char.json', data)) return savedAs('$_char.json'); //(a test run)

			_file = new FileReference();
			_file.addEventListener(#if desktop Event.SELECT #else Event.COMPLETE #end, onSaveComplete);
			_file.addEventListener(Event.CANCEL, onSaveCancel);
			_file.addEventListener(IOErrorEvent.IO_ERROR, onSaveError);
			_file.save(data, '$_char.json');
		}
	}

	/**
	 * The character's file with what's on the editor.
	 *
	 * @param others	With what the file it was loaded from has besides (fields of a script or of another engine), which saving threw away.
	 */
	function characterFile(image:String, others:Bool):Dynamic
	{
		var json:Dynamic = {
			"animations": character.animationsArray,
			"image": image,
			"scale": character.jsonScale,
			"sing_duration": character.singDuration,
			"healthicon": character.healthIcon,

			"position":	character.positionArray,
			"camera_position": character.cameraPosition,

			"flip_x": character.originalFlipX,
			"no_antialiasing": character.noAntialiasing,
			"healthbar_colors": character.healthColorArray,
			"vocals_file": character.vocalsFile,
			"_editor_isPlayer": character.isPlayer
		};

		if(others && character.fileData != null)
			for (field in Reflect.fields(character.fileData))
				if(!Reflect.hasField(json, field)) Reflect.setField(json, field, Reflect.field(character.fileData, field));
		return json;
	}
}
