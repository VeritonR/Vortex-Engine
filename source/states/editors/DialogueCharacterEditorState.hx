package states.editors;

import backend.OrderedJson;

import objects.TypedAlphabet;

import cutscenes.DialogueBoxPsych;
import cutscenes.DialogueCharacter;

import states.editors.content.ChartEditorStyle;
import states.editors.content.ModFileEditor;

/** The characters of the dialogues: "images/dialogue/(name).json", with their spritesheet beside it. */
class DialogueCharacterEditorState extends ModFileEditor
{
	static final ANIM_ORDER:Array<String> = ['anim', 'loop_name', 'loop_offsets', 'idle_name', 'idle_offsets'];
	static inline final DEFAULT_TEXT:String = 'Lorem ipsum dolor sit amet';

	static inline final TIP_TEXT_MAIN:String = 'W/S - Expression
Space - Type the text again
H - Hide the speech bubble';
	static inline final TIP_TEXT_OFFSET:String = 'Click and drag / Arrow keys - Move the idle animation (blue)
Right click and drag / WASD - Move the talking one (red)
Hold Shift to move them 10x faster
H - See only one of them';
	static inline final TIP_TEXT_CAMERA:String = '
IJKL / Middle click - Move the camera (Shift: faster)
Q/E / Mouse wheel - Zoom    R - Reset the camera';

	var camGame:FlxCamera;
	var camHUD:FlxCamera;

	var mainGroup:FlxSpriteGroup;
	var hudGroup:FlxSpriteGroup;
	var character:DialogueCharacter;
	var ghostLoop:DialogueCharacter;
	var ghostIdle:DialogueCharacter;
	var box:FlxSprite;
	var daText:TypedAlphabet;

	var tipText:FlxText;
	var animText:FlxText;

	var curAnim:Int = 0;
	var animations(get, never):Array<Dynamic>;
	inline function get_animations():Array<Dynamic> return file.animations;
	var anim(get, never):Dynamic; //(null: it has none)
	inline function get_anim():Dynamic return animations[curAnim];

	public function new()
	{
		super();
		kind = 'dialogue character';
		root = 'images/dialogue/';
		order = ['image', 'dialogue_pos', 'position', 'scale', 'no_antialiasing', 'animations'];
	}

	override function create()
	{
		openFirst('bf');
		camGame = initPsychCamera();
		camGame.bgColor = FlxColor.fromHSL(0, 0, 0.5);
		camHUD = new FlxCamera();
		camHUD.bgColor.alpha = 0;
		FlxG.cameras.add(camHUD, false);
		uiCamera = camHUD;

		add(new states.editors.content.EditorMusic(1, 10));

		mainGroup = new FlxSpriteGroup();
		mainGroup.cameras = [camGame];
		hudGroup = new FlxSpriteGroup();
		hudGroup.cameras = [camGame];
		add(mainGroup);
		add(hudGroup);

		character = new DialogueCharacter();
		ghostLoop = new DialogueCharacter();
		ghostLoop.color = FlxColor.RED;
		ghostIdle = new DialogueCharacter();
		ghostIdle.color = FlxColor.BLUE;
		ghostLoop.isGhost = ghostIdle.isGhost = true;
		for (char in [character, ghostLoop, ghostIdle])
		{
			char.scrollFactor.set();
			mainGroup.add(char);
		}

		box = new FlxSprite(70, 370);
		box.antialiasing = ClientPrefs.data.antialiasing;
		box.frames = Paths.getSparrowAtlas('speech_bubble');
		box.scrollFactor.set();
		box.animation.addByPrefix('normal', 'speech bubble normal', 24);
		box.animation.addByPrefix('center', 'speech bubble middle', 24);
		box.animation.play('normal', true);
		box.setGraphicSize(Std.int(box.width * 0.9));
		box.updateHitbox();
		hudGroup.add(box);

		daText = new TypedAlphabet(DialogueBoxPsych.DEFAULT_TEXT_X, DialogueBoxPsych.DEFAULT_TEXT_Y, '', 0.05, false);
		daText.setScale(0.7);
		daText.text = DEFAULT_TEXT;
		hudGroup.add(daText);

		animText = textOf(10, 50, 565, 24);
		tipText = textOf(10, 110, 565);

		UI_box = new PsychUIBox(580, 50, 300, 260, ['Character', 'Animations', 'File']);
		UI_box.scrollFactor.set();
		UI_box.cameras = [camHUD];
		addCharacterTab();
		addAnimationsTab();
		add(UI_box);
		addFileTab(UI_box, 'It is the name of the character on the Dialogue editor. Its image goes in the same folder of the mod, "images/dialogue", with its .xml');
		addBar();

		showFile();
		FlxG.mouse.visible = true;
		ChartEditorStyle.styleEditor(this); //(the editors' look)
		super.create();
	}

	// ---- files

	override function newName():String return 'my-character';
	override function newFile():Dynamic
		return {image: '', dialogue_pos: 'right', no_antialiasing: false, animations: [], position: [0, 0], scale: 1};

	override function complete(data:Dynamic):String
	{
		if(openedPath != null && data.image == null && data.animations == null) return 'it has no image and no animations';
		DialogueCharacter.complete(data);
		return null;
	}

	// ---- the fields

	var UI_box:PsychUIBox;
	var imageDropDown:PsychUIDropDownMenu;
	var sideRadio:PsychUIRadioGroup;
	var scaleStepper:PsychUINumericStepper;
	var xStepper:PsychUINumericStepper;
	var yStepper:PsychUINumericStepper;
	var noAntialiasingCheckbox:PsychUICheckBox;

	static final SIDES:Array<String> = ['left', 'center', 'right'];

	function addCharacterTab():Void
	{
		var tab = UI_box.getTab('Character').menu;
		function label(x:Float, y:Float, text:String, width:Float = 0) tab.add(new FlxText(x, y, width, text));

		label(10, 8, 'Image (the ones in "images/dialogue"):');
		imageDropDown = new PsychUIDropDownMenu(10, 23, [''], function(_, name:String)
		{
			file.image = ModFileEditor.picked(name);
			changed = true;
			reloadCharacter();
		}, 255);

		label(10, 55, 'Side of the screen:');
		sideRadio = new PsychUIRadioGroup(10, 75, ['Left', 'Center', 'Right'], 25);
		sideRadio.onClick = function()
		{
			file.dialogue_pos = SIDES[sideRadio.checked];
			changed = true;
			reloadCharacter();
		}

		label(130, 55, 'Position (X, Y):');
		xStepper = new PsychUINumericStepper(130, 70, 10, 0, -2000, 2000, 0, 75);
		yStepper = new PsychUINumericStepper(215, 70, 10, 0, -2000, 2000, 0, 75);
		xStepper.onValueChange = yStepper.onValueChange = function()
		{
			if(file.position[0] == xStepper.value && file.position[1] == yStepper.value) return;
			file.position = [xStepper.value, yStepper.value];
			changed = true;
			reloadCharacter();
		}
		label(130, 100, 'Scale:');
		scaleStepper = new PsychUINumericStepper(130, 115, 0.05, 1, 0.1, 10, 2, 75);
		scaleStepper.onValueChange = function()
		{
			if(file.scale == scaleStepper.value) return;
			file.scale = scaleStepper.value;
			changed = true;
			reloadCharacter();
		}
		noAntialiasingCheckbox = new PsychUICheckBox(10, 165, 'No antialiasing (pixel art)', 200, function()
		{
			file.no_antialiasing = noAntialiasingCheckbox.checked;
			changed = true;
			reloadCharacter();
		});

		tab.add(sideRadio);
		tab.add(xStepper);
		tab.add(yStepper);
		tab.add(scaleStepper);
		tab.add(noAntialiasingCheckbox);
		tab.add(imageDropDown);
	}

	var animationDropDown:PsychUIDropDownMenu;
	var animationInputText:PsychUIInputText;
	var loopDropDown:PsychUIDropDownMenu;
	var idleDropDown:PsychUIDropDownMenu;
	var loopX:PsychUINumericStepper;
	var loopY:PsychUINumericStepper;
	var idleX:PsychUINumericStepper;
	var idleY:PsychUINumericStepper;

	function addAnimationsTab():Void
	{
		var tab = UI_box.getTab('Animations').menu;
		function label(x:Float, y:Float, text:String) tab.add(new FlxText(x, y, 0, text));

		label(10, 8, 'Expression:');
		animationDropDown = new PsychUIDropDownMenu(10, 23, [''], function(at:Int, _) selectAnim(at), 130);
		tab.add(new PsychUIButton(170, 23, 'Add', addAnim, 55));
		tab.add(new PsychUIButton(232, 23, 'Remove', removeAnim, 58));

		label(10, 52, 'Its name:');
		animationInputText = new PsychUIInputText(10, 67, 150, '', 8);
		animationInputText.onChange = function(_, text:String)
		{
			if(anim == null) return;
			text = text.trim();
			// (two with the same name: the game only has the last one)
			if(text.length < 1 || indexOf(text) > -1) return;
			anim.anim = text;
			changed = true;
			showAnimations();
			reloadCharacter();
		}

		label(10, 96, 'While it talks (prefix in the .xml):');
		loopDropDown = new PsychUIDropDownMenu(10, 111, [''], function(_, name:String) setPrefix('loop_name', name), 255);
		label(10, 140, 'When it is done talking (prefix in the .xml):');
		idleDropDown = new PsychUIDropDownMenu(10, 155, [''], function(_, name:String) setPrefix('idle_name', name), 255);

		function offsets(x:Float, field:String):Array<PsychUINumericStepper>
		{
			var pair:Array<PsychUINumericStepper> = [for (num in 0...2) new PsychUINumericStepper(x + 68 * num, 200, 1, 0, -9999, 9999, 0, 66)];
			for (stepper in pair)
			{
				stepper.onValueChange = function()
				{
					if(anim == null) return;
					var now:Array<Float> = Reflect.field(anim, field);
					if(now[0] == pair[0].value && now[1] == pair[1].value) return;
					Reflect.setField(anim, field, [pair[0].value, pair[1].value]);
					changed = true;
					showOffsets();
				}
				tab.add(stepper);
			}
			return pair;
		}
		label(10, 185, 'Offset, talking (red):');
		label(155, 185, 'Offset, idle (blue):');
		var pair = offsets(10, 'loop_offsets');
		loopX = pair[0];
		loopY = pair[1];
		pair = offsets(155, 'idle_offsets');
		idleX = pair[0];
		idleY = pair[1];

		tab.add(animationInputText);
		tab.add(idleDropDown);
		tab.add(loopDropDown);
		tab.add(animationDropDown);
	}

	function indexOf(name:String):Int
	{
		for (num => one in animations) if(one.anim == name) return num;
		return -1;
	}

	function addAnim():Void
	{
		// (a dialogue starts with "talk", so it's the first one to have)
		var name:String = (animations.length < 1) ? 'talk' : 'new';
		var number:Int = 1;
		while(indexOf(name) > -1) name = 'new${++number}';
		var made:Dynamic = {anim: name, loop_name: '', loop_offsets: [0, 0], idle_name: '', idle_offsets: [0, 0]};
		animations.push(OrderedJson.ordered(made, ANIM_ORDER));
		changed = true;
		curAnim = animations.length - 1;
		reloadCharacter();
		showAnimations();
	}

	function removeAnim():Void
	{
		if(anim == null) return;
		animations.splice(curAnim, 1);
		changed = true;
		curAnim = Std.int(Math.max(0, Math.min(curAnim, animations.length - 1)));
		reloadCharacter();
		showAnimations();
	}

	function setPrefix(field:String, name:String):Void
	{
		if(anim == null)
		{
			showAnimations();
			showOutput('Add an expression first', true);
			return;
		}
		Reflect.setField(anim, field, ModFileEditor.picked(name));
		changed = true;
		reloadCharacter();
	}

	function selectAnim(at:Int):Void
	{
		curAnim = (animations.length > 0) ? FlxMath.wrap(at, 0, animations.length - 1) : 0;
		showAnimations();
		playAnims();
	}

	// ---- how it looks

	override function shown():Void
	{
		curAnim = Std.int(Math.max(0, Math.min(curAnim, animations.length - 1)));
		var from:String = 'images/dialogue/';
		var images:Array<String> = namesEverywhere(from, '.png');
		var sheets:Array<String> = namesEverywhere(from, '.xml');
		ModFileEditor.fill(imageDropDown, images.filter(function(name) return sheets.contains(name)), file.image, true);
		sideRadio.checked = SIDES.indexOf(file.dialogue_pos);
		xStepper.value = file.position[0];
		yStepper.value = file.position[1];
		scaleStepper.value = file.scale;
		noAntialiasingCheckbox.checked = (file.no_antialiasing == true);
		reloadCharacter();
		showAnimations();
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Dialogue Character Editor", "Editing: " + fileName);
		#end
	}

	// The fields of the expression that's picked
	function showAnimations():Void
	{
		ModFileEditor.fill(animationDropDown, [for (one in animations) one.anim], (anim != null) ? anim.anim : null);
		if(PsychUIInputText.focusOn != animationInputText) animationInputText.text = (anim != null) ? anim.anim : '';
		var prefixes:Array<String> = ModFileEditor.prefixesOf(character);
		if(character.jsonFile.image.length < 1) prefixes = [];
		ModFileEditor.fill(loopDropDown, prefixes, (anim != null) ? anim.loop_name : '', true);
		ModFileEditor.fill(idleDropDown, prefixes, (anim != null) ? anim.idle_name : '', true);
		showOffsets();
		showAnimText();
	}

	function showAnimText():Void
		animText.text = (anim != null) ? 'Expression: ${anim.anim} (${curAnim + 1} of ${animations.length})' : 'No expressions yet: add one on the Animations tab';

	function showOffsets():Void
	{
		var loop:Array<Float> = (anim != null) ? anim.loop_offsets : [0, 0];
		var idle:Array<Float> = (anim != null) ? anim.idle_offsets : [0, 0];
		loopX.value = loop[0];
		loopY.value = loop[1];
		idleX.value = idle[0];
		idleY.value = idle[1];
		// (one with no talking animation has the idle one on both)
		var both:Bool = (anim != null && (anim.loop_name == '' || anim.loop_name == anim.idle_name));
		if(both) loop = idle;
		ghostLoop.offset.set(loop[0], loop[1]);
		ghostIdle.offset.set(idle[0], idle[1]);
	}

	function reloadCharacter():Void
	{
		for (char in [character, ghostLoop, ghostIdle])
		{
			char.jsonFile = file;
			char.loadImage();
			char.reloadAnimations();
			char.antialiasing = ClientPrefs.data.antialiasing && file.no_antialiasing != true;
			DialogueBoxPsych.placeCharacter(char);
			char.x += mainGroup.x;
			char.y += mainGroup.y;
		}
		var center:Bool = (file.dialogue_pos == 'center');
		box.flipX = (file.dialogue_pos == 'left');
		box.animation.play(center ? 'center' : 'normal', true);
		DialogueBoxPsych.updateBoxOffsets(box);
		playAnims();
	}

	function playAnims():Void
	{
		showAnimText();
		if(anim == null) return;
		character.playAnim(anim.anim, daText.finishedText);
		ghostLoop.playAnim(anim.anim);
		ghostIdle.playAnim(anim.anim, true);
	}

	// ---- what won't work

	override function check():Array<String>
	{
		var found:Array<String> = [];
		if(fileName.contains('/')) found.push('The name has a folder on it: a dialogue has to call it "$fileName"');
		if(file.image.length < 1) return found.concat(['It has no image']);
		if(!Paths.fileExists('images/dialogue/${file.image}.png', IMAGE)) found.push('No image: images/dialogue/${file.image}.png');
		if(!Paths.fileExists('images/dialogue/${file.image}.xml', TEXT)) found.push('No .xml: images/dialogue/${file.image}.xml');
		if(animations.length < 1) found.push('It has no expressions: it is not seen on the dialogues');
		else if(indexOf('talk') < 0) found.push('It has no "talk", the expression new lines start with');

		var prefixes:Array<String> = [for (frame in character.frames.frames) if(frame.name != null) frame.name];
		var seen:Array<String> = [];
		for (one in animations)
		{
			if(seen.contains(one.anim)) found.push('There are two "${one.anim}"');
			seen.push(one.anim);
			if(one.loop_name.length < 1 && one.idle_name.length < 1) found.push('"${one.anim}" has no animation of the image');
			for (prefix in [one.loop_name, one.idle_name])
				if(prefix.length > 0 && !Lambda.exists(prefixes, function(name) return name.startsWith(prefix)))
					found.push('"${one.anim}": the .xml has no "$prefix"');
		}
		return found;
	}

	// ------------------------------------------------------------------------------------------

	var shownTab:String = null;
	var currentGhosts:Int = 0;
	function showTab():Void
	{
		var offsets:Bool = (UI_box.selectedName == 'Animations');
		hudGroup.visible = !offsets;
		character.visible = !offsets;
		ghostLoop.visible = offsets && currentGhosts != 1;
		ghostIdle.visible = offsets && currentGhosts != 2;
		ghostLoop.alpha = (currentGhosts == 2) ? 1 : 0.6;
		ghostIdle.alpha = (currentGhosts == 1) ? 1 : 0.6;
		tipText.text = (offsets ? TIP_TEXT_OFFSET : TIP_TEXT_MAIN) + TIP_TEXT_CAMERA;
	}

	function onUI():Bool return FlxG.mouse.overlaps(UI_box.bg, camHUD) || FlxG.mouse.getPositionInCameraView(camHUD).y < ModFileEditor.BAR_HEIGHT;

	var dragging:Array<Float> = null; //(what's left of the pixels moved)
	override function keys(elapsed:Float):Void
	{
		if(FlxG.mouse.justPressed || FlxG.mouse.justPressedRight) dragging = onUI() ? null : [0, 0];
		else if(!FlxG.mouse.pressed && !FlxG.mouse.pressedRight) dragging = null;
		if(!onUI())
		{
			if(FlxG.mouse.wheel != 0) camGame.zoom = FlxMath.bound(camGame.zoom * Math.pow(1.1, FlxG.mouse.wheel), 0.1, 1);
			if(FlxG.mouse.pressedMiddle)
			{
				mainGroup.x += FlxG.mouse.deltaScreenX / camGame.zoom;
				mainGroup.y += FlxG.mouse.deltaScreenY / camGame.zoom;
			}
		}
		if(UI_box.selectedName == 'Animations' && anim != null && dragging != null && (FlxG.mouse.deltaScreenX != 0 || FlxG.mouse.deltaScreenY != 0))
		{
			dragging[0] += FlxG.mouse.deltaScreenX / camGame.zoom;
			dragging[1] += FlxG.mouse.deltaScreenY / camGame.zoom;
			var x:Int = Std.int(dragging[0]), y:Int = Std.int(dragging[1]);
			dragging[0] -= x;
			dragging[1] -= y;
			moveOffset(FlxG.mouse.pressed ? 'idle_offsets' : 'loop_offsets', -x, -y);
		}
		if(FlxG.keys.pressed.CONTROL) return;

		var just = FlxG.keys.justPressed, held = FlxG.keys.pressed;
		function axis(less:Bool, more:Bool):Int return (more ? 1 : 0) - (less ? 1 : 0);

		var speed:Float = (held.SHIFT ? 1200 : 300) * elapsed;
		mainGroup.x += axis(held.L, held.J) * speed;
		mainGroup.y += axis(held.K, held.I) * speed;
		camGame.zoom = FlxMath.bound(camGame.zoom * (1 + axis(held.Q, held.E) * elapsed), 0.1, 1);
		if(just.R)
		{
			camGame.zoom = 1;
			mainGroup.setPosition(0, 0);
		}

		if(UI_box.selectedName == 'Animations')
		{
			var by:Int = held.SHIFT ? 10 : 1;
			moveOffset('loop_offsets', axis(just.D, just.A) * by, axis(just.S, just.W) * by);
			moveOffset('idle_offsets', axis(just.RIGHT, just.LEFT) * by, axis(just.DOWN, just.UP) * by);
			if(just.H)
			{
				currentGhosts = (currentGhosts + 1) % 3;
				showTab();
			}
		}
		else
		{
			var turn:Int = axis(just.W, just.S);
			if(turn != 0) selectAnim(curAnim + turn);
			if(just.H) hudGroup.visible = !hudGroup.visible;
			if(just.SPACE)
			{
				daText.resetDialogue();
				playAnims();
			}
		}
	}

	function moveOffset(field:String, x:Float, y:Float):Void
	{
		if(anim == null || (x == 0 && y == 0)) return;
		var now:Array<Float> = Reflect.field(anim, field);
		Reflect.setField(anim, field, [now[0] + x, now[1] + y]);
		changed = true;
		showOffsets();
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if(UI_box.selectedName != shownTab)
		{
			shownTab = UI_box.selectedName;
			currentGhosts = 0;
			showTab();
			if(shownTab != 'Animations')
			{
				daText.resetDialogue();
				playAnims();
			}
		}
		hudGroup.setPosition(mainGroup.x, mainGroup.y);

		if(character.animation.curAnim != null)
		{
			if(daText.finishedText)
			{
				if(character.animationIsLoop()) character.playAnim(character.animation.curAnim.name, true);
			}
			else if(character.animation.curAnim.finished) character.animation.curAnim.restart();
		}
	}
}
