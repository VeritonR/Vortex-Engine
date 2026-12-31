package options;

import backend.ExtraKeys;
import backend.InputFormatter;
import flixel.addons.display.FlxBackdrop;
import flixel.addons.display.FlxGridOverlay;
import objects.AttachedSprite;
import objects.Note;

import flixel.input.keyboard.FlxKey;
import flixel.input.gamepad.FlxGamepad;
import flixel.input.gamepad.FlxGamepadInputID;
import flixel.input.gamepad.FlxGamepadManager;

/**
 * The keys and controller buttons of everything. The first line picks how many arrows the notes under it are for: 4, the usual ones,
 * or another number, for the songs with more or fewer (see `backend.ExtraKeys`; they were on a menu of their own, "Extra Keys").
 */
class ControlsSubState extends MusicBeatSubstate
{
	var curSelected:Int = 0;
	var curAlt:Bool = false;

	//Show on gamepad - Display name - Save file key - Rebind display name
	var options:Array<Dynamic> = [];

	// The notes', for the number of arrows picked (controllers only have buttons for 4)
	var noteCount:Int = 4;
	static inline final COUNT_ROW:String = 'note_count'; //(the line that picks it, which has no keys)

	function noteOptions():Array<Dynamic>
	{
		var list:Array<Dynamic> = [[true, 'NOTES'], [false, 'Arrows', COUNT_ROW, 'Arrows']];
		if(!onKeyboardMode || noteCount == 4)
			return list.concat([
				[true, 'Left', 'note_left', 'Note Left'],
				[true, 'Down', 'note_down', 'Note Down'],
				[true, 'Up', 'note_up', 'Note Up'],
				[true, 'Right', 'note_right', 'Note Right']
			]);
		for (i => action in ExtraKeys.actions(noteCount))
			list.push([false, Language.getPhrase('controls_note_number', 'Note {1}', [i + 1]), action, actionName(action)]);
		return list;
	}

	static final OTHER_OPTIONS:Array<Dynamic> = [
		[true],
		[true, 'UI'],
		[true, 'Left', 'ui_left', 'UI Left'],
		[true, 'Down', 'ui_down', 'UI Down'],
		[true, 'Up', 'ui_up', 'UI Up'],
		[true, 'Right', 'ui_right', 'UI Right'],
		[true],
		[true, 'Reset', 'reset', 'Reset'],
		[true, 'Accept', 'accept', 'Accept'],
		[true, 'Back', 'back', 'Back'],
		[true, 'Pause', 'pause', 'Pause'],
		[false],
		[false, 'VOLUME'],
		[false, 'Mute', 'volume_mute', 'Volume Mute'],
		[false, 'Up', 'volume_up', 'Volume Up'],
		[false, 'Down', 'volume_down', 'Volume Down'],
		[false],
		[false, 'DEBUG'],
		[false, 'Key 1', 'debug_1', 'Debug Key #1'],
		[false, 'Key 2', 'debug_2', 'Debug Key #2'],
		[false],
		[false, 'ONLINE'],
		[false, 'Chat', 'chat', 'Online Chat'],
		[false],
		[false, 'OTHER'],
		[false, 'Screenshot', 'screenshot', 'Screenshot'],
		[false, 'Tutorial', 'tutorial', 'Tutorial'],
		[true],
		[true],
		[true, defaultKey]
	];
	var curOptions:Array<Int>;
	var curOptionsValid:Array<Int>;
	static inline final defaultKey:String = 'Reset to Default Keys';

	var bg:FlxSprite;
	var grpDisplay:FlxTypedGroup<Alphabet>;
	var grpBlacks:FlxTypedGroup<AttachedSprite>;
	var grpOptions:FlxTypedGroup<Alphabet>;
	var grpBinds:FlxTypedGroup<Alphabet>;
	var grpArrows:FlxTypedGroup<Note>; //(what each note's line is for)
	var notesHint:FlxText;
	var selectSpr:AttachedSprite;

	// (the picture behind it: the options' gray for the keyboard, a bit of their pink for a controller)
	var gamepadColor:FlxColor = 0xFF5A3A4A;
	var keyboardColor:FlxColor = states.editors.content.ChartEditorStyle.BACKGROUND;
	var onKeyboardMode:Bool = true;
	
	var controllerSpr:FlxSprite;
	
	public function new()
	{
		super();

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Controls Menu", null);
		#end

		// The engine's dark look, the options menu's (see `DarkMenu`): the list on a dark panel, the keys on light caps
		bg = DarkMenu.addBackground(this).picture;
		bg.color = keyboardColor;
		DarkMenu.addPanel(this, 170, -2, 960, FlxG.height + 4);

		grpDisplay = new FlxTypedGroup<Alphabet>();
		add(grpDisplay);
		grpOptions = new FlxTypedGroup<Alphabet>();
		add(grpOptions);
		grpBlacks = new FlxTypedGroup<AttachedSprite>();
		add(grpBlacks);
		selectSpr = new AttachedSprite();
		selectSpr.makeGraphic(250, 78, states.editors.content.ChartEditorStyle.ACCENT_SOFT);
		selectSpr.copyAlpha = false;
		selectSpr.alpha = 1;
		add(selectSpr);
		grpBinds = new FlxTypedGroup<Alphabet>();
		add(grpBinds);
		grpArrows = new FlxTypedGroup<Note>();
		add(grpArrows);

		controllerSpr = new FlxSprite(50, 40).loadGraphic(Paths.image('controllertype'), true, 82, 60);
		controllerSpr.antialiasing = ClientPrefs.data.antialiasing;
		controllerSpr.animation.add('keyboard', [0], 1, false);
		controllerSpr.animation.add('gamepad', [1], 1, false);
		add(controllerSpr);

		// (its lines are black: made light for the dark background)
		controllerSpr.setColorTransform(1, 1, 1, 1, 200, 196, 190, 0);
		add(DarkMenu.makeText(41, 108, 100, 'CTRL', 18, states.editors.content.ChartEditorStyle.MUTED, CENTER));

		notesHint = DarkMenu.makeText(1134, 108, 142, Language.getPhrase('controls_notes_hint', 'LEFT/RIGHT:\nhow many arrows\n\nR: default\nkeys of these'), 16,
			states.editors.content.ChartEditorStyle.MUTED, CENTER);
		add(notesHint);

		createTexts();
	}

	var lastID:Int = 0;
	function createTexts()
	{
		options = noteOptions().concat(OTHER_OPTIONS);
		curOptions = [];
		curOptionsValid = [];
		grpDisplay.forEachAlive(function(text:Alphabet) text.destroy());
		grpBlacks.forEachAlive(function(black:AttachedSprite) black.destroy());
		grpOptions.forEachAlive(function(text:Alphabet) text.destroy());
		grpBinds.forEachAlive(function(text:Alphabet) text.destroy());
		grpDisplay.clear();
		grpBlacks.clear();
		grpOptions.clear();
		grpBinds.clear();
		grpArrows.forEachAlive(function(note:Note) note.destroy());
		grpArrows.clear();

		var myID:Int = 0;
		for (i => option in options)
		{
			if(onKeyboardMode || option[0])
			{
				if(option.length > 1)
				{
					var isCentered:Bool = (option.length < 3);
					var isDefaultKey:Bool = (option[1] == defaultKey);
					var isDisplayKey:Bool = (isCentered && !isDefaultKey);

					var str:String = option[1];
					var keyStr:String = option[2];
					if(isDefaultKey) str = Language.getPhrase(str);
					// (the names of the groups in the dark look's pink: the thin letters they had are black, lost on the dark panel)
					var text:Alphabet = new Alphabet(475, 300, !isDisplayKey ? Language.getPhrase('key_$keyStr', str) : Language.getPhrase('keygroup_$str', str), true);
					if(isDisplayKey) text.color = states.editors.content.ChartEditorStyle.ACCENT_SOFT;
					text.isMenuItem = true;
					text.changeX = false;
					text.distancePerItem.y = 60;
					text.targetY = myID;
					text.ID = myID;
					lastID = myID;

					if(!isDisplayKey)
					{
						text.alignment = RIGHT;
						grpOptions.add(text);
						curOptions.push(i);
						curOptionsValid.push(myID);
					}
					else grpDisplay.add(text);

					if(isCentered) addCenteredText(text, option, myID);
					else addKeyText(text, option, myID);

					text.snapToPosition();
					text.y += FlxG.height * 2;
				}
				myID++;
			}
		}
		addArrows();
		updateText();
	}

	// The arrow of each note, next to its name: with 6 or 9 of them their numbers alone say little
	function addArrows():Void
	{
		var keysBefore:Int = ExtraKeys.keyCount;
		var uiBefore:String = PlayState.stageUI;
		var colorsBefore = Note.globalRgbShaders;
		ExtraKeys.setKeyCount(onKeyboardMode ? noteCount : 4);
		PlayState.stageUI = 'normal';
		Note.globalRgbShaders = [];
		try
		{
			var actions:Array<String> = ExtraKeys.actions();
			for (row => index in curOptions)
			{
				var column:Int = actions.indexOf(options[index][2]);
				if(column < 0) continue;
				var note:Note = new Note(0, column, null, false, true);
				note.rgbShader.enabled = true;
				note.setGraphicSize(56);
				note.updateHitbox();
				note.ID = row;
				grpArrows.add(note);
			}
		}
		catch(e:Dynamic) trace('The notes of the Controls menu could not be made: $e');
		ExtraKeys.setKeyCount(keysBefore);
		PlayState.stageUI = uiBefore;
		Note.globalRgbShaders = colorsBefore;
		placeArrows();
	}

	function placeArrows():Void
	{
		for (note in grpArrows)
		{
			var line:Alphabet = grpOptions.members[note.ID];
			if(line == null) continue;
			note.setPosition(512 - note.width / 2, line.y + 33 - note.height / 2);
			note.alpha = line.alpha;
		}
	}

	inline function onCountRow():Bool
		return options[curOptions[curSelected]][2] == COUNT_ROW;

	inline function onNoteRow():Bool
		return onKeyboardMode && ExtraKeys.actions(noteCount).contains(options[curOptions[curSelected]][2]);

	// Another number of arrows: the notes' lines change under it, already in their place
	function changeCount(change:Int):Void
	{
		noteCount = FlxMath.wrap(noteCount + change, ExtraKeys.MIN, ExtraKeys.MAX);
		refreshTexts();
	}

	function refreshTexts():Void
	{
		createTexts();
		for (group in [grpDisplay, grpOptions, grpBinds])
			for (text in group) text.snapToPosition();
		placeArrows();
	}

	function addCenteredText(text:Alphabet, option:Array<Dynamic>, id:Int)
	{
		text.alignment = LEFT;
		text.screenCenter(X);
		text.y -= 55;
		text.startPosition.y -= 55;
	}
	function addKeyText(text:Alphabet, option:Array<Dynamic>, id:Int)
	{
		var isCount:Bool = (option[2] == COUNT_ROW);
		var keys:Array<Null<FlxKey>> = ClientPrefs.keyBinds.get(option[2]);
		if(keys == null && onKeyboardMode && !isCount)
			keys = ClientPrefs.defaultKeys.get(option[2]).copy();

		var gmpds:Array<Null<FlxGamepadInputID>> = ClientPrefs.gamepadBinds.get(option[2]);
		if(gmpds == null && !onKeyboardMode && !isCount)
			gmpds = ClientPrefs.defaultButtons.get(option[2]).copy();

		for (n in 0...2)
		{
			var key:String = null;
			if(isCount) //(its number takes the place of both keys)
				key = (n == 0) ? '< $noteCount >' : '';
			else if(onKeyboardMode)
				key = InputFormatter.getKeyName((keys[n] != null) ? keys[n] : NONE);
			else
				key = InputFormatter.getGamepadName((gmpds[n] != null) ? gmpds[n] : NONE);

			var attach:Alphabet = new Alphabet(560 + n * 300, 248, key, false);
			attach.isMenuItem = true;
			attach.changeX = false;
			attach.distancePerItem.y = 60;
			attach.targetY = text.targetY;
			attach.ID = Math.floor(grpBinds.length / 2);
			attach.snapToPosition();
			attach.y += FlxG.height * 2;
			grpBinds.add(attach);

			playstationCheck(attach);
			attach.scaleX = Math.min(1, 230 / attach.width);
			if(isCount) attach.x = 550 + (COUNT_W - attach.width) / 2;
			//attach.text = key;

			// spawn black bars at the right of the key name
			var black:AttachedSprite = new AttachedSprite();
			black.makeGraphic((isCount && n == 0) ? COUNT_W : 250, 78, states.editors.content.ChartEditorStyle.MUTED);
			black.visible = !(isCount && n == 1);
			black.alphaMult = 0.9;
			black.sprTracker = text;
			black.yAdd = -6;
			black.xAdd = 75 + n * 300;
			grpBlacks.add(black);
		}
	}

	static inline final COUNT_W:Int = 550; //(both keys' caps and the space between them)

	function playstationCheck(alpha:Alphabet)
	{
		if(onKeyboardMode) return;

		var gamepad:FlxGamepad = FlxG.gamepads.firstActive;
		var model:FlxGamepadModel = gamepad != null ? gamepad.detectedModel : UNKNOWN;
		var letter = alpha.letters[0];
		if(model == PS4)
		{
			switch(alpha.text)
			{
				case '[', ']': //Square and Triangle respectively
					letter.image = 'alphabet_playstation';
					letter.updateHitbox();
					
					letter.offset.x += 4;
					letter.offset.y -= 5;
			}
		}
	}

	function updateBind(num:Int, text:String)
	{
		var bind:Alphabet = grpBinds.members[num];
		var attach:Alphabet = new Alphabet(350 + (num % 2) * 300, 248, text, false);
		attach.isMenuItem = true;
		attach.changeX = false;
		attach.distancePerItem.y = 60;
		attach.targetY = bind.targetY;
		attach.ID = bind.ID;
		attach.x = bind.x;
		attach.y = bind.y;
		
		playstationCheck(attach);
		attach.scaleX = Math.min(1, 230 / attach.width);
		//attach.text = text;

		bind.kill();
		grpBinds.remove(bind);
		grpBinds.insert(num, attach);
		bind.destroy();
	}

	var binding:Bool = false;
	var holdingEsc:Float = 0;
	var bindingBlack:FlxSprite;
	var bindingText:FlxText;
	var bindingText2:FlxText;

	var timeForMoving:Float = 0.1;
	override function update(elapsed:Float)
	{
		if(timeForMoving > 0) //Fix controller bug
		{
			timeForMoving = Math.max(0, timeForMoving - elapsed);
			super.update(elapsed);
			return;
		}

		// A mod can open this screen directly even when the engine hides its link.
		if(backend.TouchControls.justPressed('back'))
		{
			if(binding) closeBinding();
			else close();
			return;
		}
		if(!binding)
		{
			if(FlxG.keys.justPressed.ESCAPE || FlxG.gamepads.anyJustPressed(B))
			{
				close();
				return;
			}
			if(FlxG.keys.justPressed.CONTROL || FlxG.gamepads.anyJustPressed(LEFT_SHOULDER) || FlxG.gamepads.anyJustPressed(RIGHT_SHOULDER)) swapMode();

			if(FlxG.keys.justPressed.LEFT || FlxG.keys.justPressed.RIGHT || FlxG.gamepads.anyJustPressed(DPAD_LEFT) || FlxG.gamepads.anyJustPressed(DPAD_RIGHT) ||
				FlxG.gamepads.anyJustPressed(LEFT_STICK_DIGITAL_LEFT) || FlxG.gamepads.anyJustPressed(LEFT_STICK_DIGITAL_RIGHT))
			{
				if(onCountRow()) changeCount((FlxG.keys.justPressed.LEFT || FlxG.gamepads.anyJustPressed(DPAD_LEFT) || FlxG.gamepads.anyJustPressed(LEFT_STICK_DIGITAL_LEFT)) ? -1 : 1);
				else updateAlt(true);
			}

			if(FlxG.keys.justPressed.R && (onCountRow() || onNoteRow()))
			{
				for (action in ExtraKeys.actions(noteCount)) ClientPrefs.keyBinds.set(action, ClientPrefs.defaultKeys.get(action).copy());
				refreshTexts();
				FlxG.sound.play(Paths.sound('cancelMenu'));
			}

			if(FlxG.keys.justPressed.UP || FlxG.gamepads.anyJustPressed(DPAD_UP) || FlxG.gamepads.anyJustPressed(LEFT_STICK_DIGITAL_UP)) updateText(-1);
			else if(FlxG.keys.justPressed.DOWN || FlxG.gamepads.anyJustPressed(DPAD_DOWN) || FlxG.gamepads.anyJustPressed(LEFT_STICK_DIGITAL_DOWN)) updateText(1);

			if(FlxG.keys.justPressed.ENTER || FlxG.gamepads.anyJustPressed(START) || FlxG.gamepads.anyJustPressed(A))
			{
				if(onCountRow()) changeCount(1);
				else if(options[curOptions[curSelected]][1] != defaultKey)
				{
					bindingBlack = new FlxSprite().makeGraphic(1, 1, states.editors.content.ChartEditorStyle.INK);
					bindingBlack.scale.set(FlxG.width, FlxG.height);
					bindingBlack.updateHitbox();
					bindingBlack.alpha = 0;
					FlxTween.tween(bindingBlack, {alpha: 0.85}, 0.35, {ease: FlxEase.linear});
					add(bindingBlack);

					bindingText = DarkMenu.makeText(0, 200, FlxG.width, Language.getPhrase('controls_rebinding', 'Rebinding {1}', [options[curOptions[curSelected]][3]]), 48, null, CENTER);
					add(bindingText);

					bindingText2 = DarkMenu.makeText(0, 340, FlxG.width, Language.getPhrase('controls_rebinding2', 'Hold ESC to Cancel\nHold Backspace to Delete'), 28,
						states.editors.content.ChartEditorStyle.MUTED, CENTER);
					add(bindingText2);

					binding = true;
					holdingEsc = 0;
					ClientPrefs.toggleVolumeKeys(false);
					FlxG.sound.play(Paths.sound('scrollMenu'));
				}
				else
				{
					// Reset to Default
					ClientPrefs.resetKeys(!onKeyboardMode);
					ClientPrefs.reloadVolumeKeys();
					var lastSel:Int = curSelected;
					createTexts();
					curSelected = lastSel;
					updateText();
					FlxG.sound.play(Paths.sound('cancelMenu'));
				}
			}
		}
		else
		{
			var altNum:Int = curAlt ? 1 : 0;
			var curOption:Array<Dynamic> = options[curOptions[curSelected]];
			if(FlxG.keys.pressed.ESCAPE || FlxG.gamepads.anyPressed(B))
			{
				holdingEsc += elapsed;
				if(holdingEsc > 0.5)
				{
					FlxG.sound.play(Paths.sound('cancelMenu'));
					closeBinding();
				}
			}
			else if (FlxG.keys.pressed.BACKSPACE || FlxG.gamepads.anyPressed(BACK))
			{
				holdingEsc += elapsed;
				if(holdingEsc > 0.5)
				{
					if (onKeyboardMode)
						ClientPrefs.keyBinds.get(curOption[2])[altNum] = NONE;
					else
						ClientPrefs.gamepadBinds.get(curOption[2])[altNum] = NONE;
					ClientPrefs.clearInvalidKeys(curOption[2]);
					updateBind(Math.floor(curSelected * 2) + altNum, onKeyboardMode ? InputFormatter.getKeyName(NONE) : InputFormatter.getGamepadName(NONE));
					FlxG.sound.play(Paths.sound('cancelMenu'));
					closeBinding();
				}
			}
			else
			{
				holdingEsc = 0;
				var changed:Bool = false;
				var curKeys:Array<FlxKey> = ClientPrefs.keyBinds.get(curOption[2]);
				var curButtons:Array<FlxGamepadInputID> = ClientPrefs.gamepadBinds.get(curOption[2]);

				if(onKeyboardMode)
				{
					if(FlxG.keys.justPressed.ANY || FlxG.keys.justReleased.ANY)
					{
						var keyPressed:Int = FlxG.keys.firstJustPressed();
						var keyReleased:Int = FlxG.keys.firstJustReleased();
						if (keyPressed > -1 && keyPressed != FlxKey.ESCAPE && keyPressed != FlxKey.BACKSPACE)
						{
							curKeys[altNum] = keyPressed;
							changed = true;
						}
						else if (keyReleased > -1 && (keyReleased == FlxKey.ESCAPE || keyReleased == FlxKey.BACKSPACE))
						{
							curKeys[altNum] = keyReleased;
							changed = true;
						}
					}
				}
				else if(FlxG.gamepads.anyJustPressed(ANY) || FlxG.gamepads.anyJustPressed(LEFT_TRIGGER) || FlxG.gamepads.anyJustPressed(RIGHT_TRIGGER) || FlxG.gamepads.anyJustReleased(ANY))
				{
					var keyPressed:Null<FlxGamepadInputID> = NONE;
					var keyReleased:Null<FlxGamepadInputID> = NONE;
					if(FlxG.gamepads.anyJustPressed(LEFT_TRIGGER)) keyPressed = LEFT_TRIGGER; //it wasnt working for some reason
					else if(FlxG.gamepads.anyJustPressed(RIGHT_TRIGGER)) keyPressed = RIGHT_TRIGGER; //it wasnt working for some reason
					else
					{
						for (i in 0...FlxG.gamepads.numActiveGamepads)
						{
							var gamepad:FlxGamepad = FlxG.gamepads.getByID(i);
							if(gamepad != null)
							{
								keyPressed = gamepad.firstJustPressedID();
								keyReleased = gamepad.firstJustReleasedID();

								if(keyPressed == null) keyPressed = NONE;
								if(keyReleased == null) keyReleased = NONE;
								if(keyPressed != NONE || keyReleased != NONE) break;
							}
						}
					}

					if (keyPressed != NONE && keyPressed != FlxGamepadInputID.BACK && keyPressed != FlxGamepadInputID.B)
					{
						curButtons[altNum] = keyPressed;
						changed = true;
					}
					else if (keyReleased != NONE && (keyReleased == FlxGamepadInputID.BACK || keyReleased == FlxGamepadInputID.B))
					{
						curButtons[altNum] = keyReleased;
						changed = true;
					}
				}

				if(changed)
				{
					if (onKeyboardMode)
					{
						if(curKeys[altNum] == curKeys[1 - altNum])
							curKeys[1 - altNum] = FlxKey.NONE;
					}
					else
					{
						if(curButtons[altNum] == curButtons[1 - altNum])
							curButtons[1 - altNum] = FlxGamepadInputID.NONE;
					}

					var option:String = options[curOptions[curSelected]][2];
					ClientPrefs.clearInvalidKeys(option);
					for (n in 0...2)
					{
						var key:String = null;
						if(onKeyboardMode)
						{
							var savKey:Array<Null<FlxKey>> = ClientPrefs.keyBinds.get(option);
							key = InputFormatter.getKeyName(savKey[n] != null ? savKey[n] : NONE);
						}
						else
						{
							var savKey:Array<Null<FlxGamepadInputID>> = ClientPrefs.gamepadBinds.get(option);
							key = InputFormatter.getGamepadName(savKey[n] != null ? savKey[n] : NONE);
						}
						updateBind(Math.floor(curSelected * 2) + n, key);
					}
					FlxG.sound.play(Paths.sound('confirmMenu'));
					closeBinding();
					if(onKeyboardMode) warnConflicts(option);
				}
			}
		}
		updateConflictWarning(elapsed);
		super.update(elapsed);
		placeArrows();
	}

	// ------------------------------------------------------------------------------------------
	// Two actions on the same key
	// ------------------------------------------------------------------------------------------

	/**
	 * What works during a song: one of these on the same key as another is done along with it (a note key that's also the chat's
	 * opens the chat at every note). The menus' keys aren't counted: they're the same as the notes' on purpose.
	 */
	public static final SONG_ACTIONS:Array<String> = ['note_left', 'note_down', 'note_up', 'note_right', 'reset', 'pause', 'chat', 'screenshot',
		'volume_mute', 'volume_up', 'volume_down', 'debug_1', 'debug_2'];

	static final ACTION_NAMES:Map<String, String> = ['note_left' => 'Note Left', 'note_down' => 'Note Down', 'note_up' => 'Note Up',
		'note_right' => 'Note Right', 'reset' => 'Reset', 'pause' => 'Pause', 'chat' => 'Online Chat', 'screenshot' => 'Screenshot', 'volume_mute' => 'Volume Mute',
		'volume_up' => 'Volume Up', 'volume_down' => 'Volume Down', 'debug_1' => 'Debug Key #1', 'debug_2' => 'Debug Key #2'];

	/**
	 * The other actions that work during a song with one of the keys of `action` (keyboard).
	 */
	public static function conflictsOf(action:String):Array<String>
	{
		var found:Array<String> = [];
		var keys:Array<FlxKey> = ClientPrefs.keyBinds.get(action);
		var extra:Int = extraCountOf(action);
		if(keys == null || (extra < 1 && !SONG_ACTIONS.contains(action))) return found;

		// (a note of a song with another number of arrows: the notes of that number, which are the ones played then)
		var others:Array<String> = SONG_ACTIONS;
		if(extra > 0) others = ExtraKeys.actions(extra).concat(SONG_ACTIONS.filter(other -> !other.startsWith('note_')));
		for (other in others)
		{
			if(other == action) continue;
			var otherKeys:Array<FlxKey> = ClientPrefs.keyBinds.get(other);
			if(otherKeys == null) continue;
			for (key in keys)
				if(key != NONE && otherKeys.contains(key) && !found.contains(other))
					found.push(other);
		}
		return found;
	}

	/**
	 * An action's name as the warning shows it ("Note Left", "Online Chat"...).
	 */
	public static function actionName(action:String):String
	{
		var extra:Int = extraCountOf(action);
		if(extra > 0)
			return Language.getPhrase('controls_extra_note', 'Note {1} ({2} arrows)', [ExtraKeys.actions(extra).indexOf(action) + 1, extra]);
		var english:String = ACTION_NAMES.exists(action) ? ACTION_NAMES.get(action) : action;
		return Language.getPhrase('controls_action_$action', english);
	}

	// How many arrows the songs of a note's key have ("ek6_0": 6), 0 for what isn't one of those
	static function extraCountOf(action:String):Int
	{
		for (count in ExtraKeys.MIN...ExtraKeys.MAX + 1)
			if(count != 4 && ExtraKeys.actions(count).contains(action)) return count;
		return 0;
	}

	var conflictBox:FlxSprite;
	var conflictText:FlxText;
	var conflictTime:Float = 0;

	function warnConflicts(action:String)
	{
		var others:Array<String> = conflictsOf(action);
		if(others.length < 1) return;

		var key:String = '';
		for (k in ClientPrefs.keyBinds.get(action))
		{
			if(k == NONE) continue;
			for (other in others)
				if(ClientPrefs.keyBinds.get(other).contains(k)) key = InputFormatter.getKeyName(k);
		}

		if(conflictBox == null)
		{
			conflictBox = new FlxSprite().makeGraphic(1, 1, states.editors.content.ChartEditorStyle.INK);
			conflictBox.scale.set(FlxG.width - 200, 170);
			conflictBox.updateHitbox();
			conflictBox.screenCenter();
			add(conflictBox);
			conflictText = new FlxText(120, 0, FlxG.width - 240, '', 28);
			conflictText.setFormat(Paths.font('vcr.ttf'), 28, states.editors.content.ChartEditorStyle.ACCENT_SOFT, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			add(conflictText);
		}
		conflictText.text = Language.getPhrase('controls_conflict', 'WARNING: the key {1} is also used by {2}!\nDuring a song both happen at once.\nChange one of them.',
			[key, [for (other in others) actionName(other)].join(', ')]);
		conflictText.screenCenter(Y);
		conflictTime = 5;
		conflictBox.alpha = 0.75;
		conflictText.alpha = 1;
		FlxG.sound.play(Paths.sound('cancelMenu'));
	}

	function updateConflictWarning(elapsed:Float)
	{
		if(conflictTime <= 0 || conflictBox == null) return;
		conflictTime -= elapsed;
		var fade:Float = FlxMath.bound(conflictTime / 0.5, 0, 1);
		conflictBox.alpha = 0.75 * fade;
		conflictText.alpha = fade;
	}

	function closeBinding()
	{
		binding = false;
		bindingBlack.destroy();
		remove(bindingBlack);

		bindingText.destroy();
		remove(bindingText);

		bindingText2.destroy();
		remove(bindingText2);
		ClientPrefs.reloadVolumeKeys();
	}

	function updateText(?change:Int = 0)
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, curOptions.length - 1);

		var num:Int = curOptionsValid[curSelected];
		var addNum:Int = 0;
		if(num < 3) addNum = 3 - num;
		else if(num > lastID - 4) addNum = (lastID - 4) - num;

		grpDisplay.forEachAlive(function(item:Alphabet) {
			item.targetY = item.ID - num - addNum;
		});

		grpOptions.forEachAlive(function(item:Alphabet)
		{
			item.targetY = item.ID - num - addNum;
			item.alpha = (item.ID - num == 0) ? 1 : 0.6;
		});
		grpBinds.forEachAlive(function(item:Alphabet)
		{
			var parent:Alphabet = grpOptions.members[item.ID];
			item.targetY = parent.targetY;
			item.alpha = parent.alpha;
		});

		updateAlt();
		FlxG.sound.play(Paths.sound('scrollMenu'));
	}

	function swapMode()
	{
		FlxTween.cancelTweensOf(bg);
		FlxTween.color(bg, 0.5, bg.color, onKeyboardMode ? gamepadColor : keyboardColor, {ease: FlxEase.linear});
		onKeyboardMode = !onKeyboardMode;

		curSelected = 0;
		curAlt = false;
		controllerSpr.animation.play(onKeyboardMode ? 'keyboard' : 'gamepad');
		createTexts();
	}

	function updateAlt(?doSwap:Bool = false)
	{
		if(doSwap)
		{
			curAlt = !curAlt;
			FlxG.sound.play(Paths.sound('scrollMenu'));
		}
		selectSpr.sprTracker = grpBlacks.members[Math.floor(curSelected * 2) + ((curAlt && !onCountRow()) ? 1 : 0)];
		selectSpr.visible = (selectSpr.sprTracker != null);
		var width:Int = onCountRow() ? COUNT_W : 250;
		if(selectSpr.width != width)
		{
			selectSpr.setGraphicSize(width, 78);
			selectSpr.updateHitbox();
		}
		notesHint.visible = onCountRow() || onNoteRow();
	}
}
