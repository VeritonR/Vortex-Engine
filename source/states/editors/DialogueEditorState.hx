package states.editors;

import backend.OrderedJson;

import objects.TypedAlphabet;

import cutscenes.DialogueBoxPsych;
import cutscenes.DialogueCharacter;

import states.editors.content.ChartEditorStyle;
import states.editors.content.ModFileEditor;

/** The dialogues of the songs: "data/(song)/dialogue.json", started by a script with `startDialogue('dialogue')`. */
class DialogueEditorState extends ModFileEditor
{
	static final LINE_ORDER:Array<String> = ['portrait', 'expression', 'text', 'boxState', 'speed', 'sound'];
	/** How many rows of text the box has room for. */
	static inline final MAX_ROWS:Int = 4;
	static inline final DEFAULT_TEXT:String = 'coolswag';

	var character:DialogueCharacter;
	var box:FlxSprite;
	var daText:TypedAlphabet;

	var selectedText:FlxText;
	var animText:FlxText;
	var warnText:FlxText;

	var curSelected:Int = 0;
	var lines(get, never):Array<Dynamic>;
	inline function get_lines():Array<Dynamic> return file.dialogue;
	var line(get, never):Dynamic;
	inline function get_line():Dynamic return lines[curSelected];

	public function new()
	{
		super();
		kind = 'dialogue';
		root = 'data/';
		order = ['dialogue'];
	}

	override function create()
	{
		openFirst();
		add(new states.editors.content.EditorMusic(1, 10));
		FlxG.camera.bgColor = FlxColor.fromHSL(0, 0, 0.5);

		character = new DialogueCharacter();
		character.scrollFactor.set();
		add(character);

		box = new FlxSprite(70, 370);
		box.antialiasing = ClientPrefs.data.antialiasing;
		box.frames = Paths.getSparrowAtlas('speech_bubble');
		box.scrollFactor.set();
		box.animation.addByPrefix('normal', 'speech bubble normal', 24);
		box.animation.addByPrefix('angry', 'AHH speech bubble', 24);
		box.animation.addByPrefix('center', 'speech bubble middle', 24);
		box.animation.addByPrefix('center-angry', 'AHH Speech Bubble middle', 24);
		box.animation.play('normal', true);
		box.setGraphicSize(Std.int(box.width * 0.9));
		box.updateHitbox();
		add(box);

		daText = new TypedAlphabet(DialogueBoxPsych.DEFAULT_TEXT_X, DialogueBoxPsych.DEFAULT_TEXT_Y, '');
		daText.setScale(0.7);
		add(daText);

		selectedText = textOf(10, 50, 540, 24);
		animText = textOf(10, 78, 540, 24);
		textOf(10, 130, 540).text = 'A/D - Line    W/S - Expression\nP - Add a line    O - Remove it\nSpace - Type it again';
		warnText = textOf(10, 190, 540);
		warnText.color = 0xFFFFC27A;

		UI_box = new PsychUIBox(560, 50, 300, 300, ['Line', 'File']);
		UI_box.scrollFactor.set();
		add(UI_box);
		addLineTab();
		addFileTab(UI_box, 'Write it as "song/dialogue": it goes to the folder of the song, inside "data".\nA script of the song starts it: startDialogue("dialogue", "music")');
		addBar();

		showFile();
		FlxG.mouse.visible = true;
		ChartEditorStyle.styleEditor(this); //(the editors' look)
		super.create();
	}

	// ---- files

	/** The ones in the folders of the songs, by "song/file". Only the start of each file is read: the charts are there too. */
	override function namesIn(place:String):Array<String>
	{
		var from:String = folderOf(place);
		if(found.exists(from)) return found.get(from);
		var names:Array<String> = [];
		if(FileSystem.exists(from))
			for (song in FileSystem.readDirectory(from))
				for (name in ModFileEditor.filesIn('$from$song/', '.json'))
					if(looksLikeOne('$from$song/$name.json')) names.push('$song/$name');
		found.set(from, names);
		return names;
	}
	var found:Map<String, Array<String>> = [];

	static function looksLikeOne(path:String):Bool
	{
		var start:String = '';
		try
		{
			var input = File.read(path, true);
			var bytes = haxe.io.Bytes.alloc(2048);
			var read:Int = try input.readBytes(bytes, 0, 2048) catch(e:haxe.io.Eof) 0;
			input.close();
			start = bytes.getString(0, read);
		}
		catch(e:Dynamic) return false;
		return start.contains('"dialogue"') && (start.contains('"portrait"') || start.contains('"boxState"') || start.contains('"expression"'));
	}

	override function wasSaved():Void found.clear();
	override function newName():String return 'my-song/dialogue';
	override function newFile():Dynamic return {dialogue: [newLine()]};

	static function newLine():Dynamic
		return {portrait: DialogueCharacter.DEFAULT_CHARACTER, expression: 'talk', text: DEFAULT_TEXT, boxState: 'normal', speed: 0.05, sound: ''};

	override function complete(data:Dynamic):String
	{
		if(!Std.isOfType(data.dialogue, Array)) return 'it has no lines';
		var list:Array<Dynamic> = [for (line in (data.dialogue:Array<Dynamic>)) if(line != null) line];
		for (line in list) if(line.speaker != null) return 'it is a V-Slice conversation, and this one makes Psych\'s';
		if(list.length < 1) list.push(newLine());
		for (line in list)
		{
			if(line.portrait == null) line.portrait = DialogueCharacter.DEFAULT_CHARACTER;
			if(line.expression == null) line.expression = '';
			if(line.text == null) line.text = '';
			if(line.boxState == null) line.boxState = 'normal';
			if(line.speed == null || Math.isNaN(line.speed)) line.speed = 0.05;
			if(line.sound == null) line.sound = '';
			if(openedPath == null) OrderedJson.ordered(line, LINE_ORDER);
		}
		data.dialogue = list;
		return null;
	}

	// ---- the fields

	var UI_box:PsychUIBox;
	var lineDropDown:PsychUIDropDownMenu;
	var characterDropDown:PsychUIDropDownMenu;
	var expressionDropDown:PsychUIDropDownMenu;
	var lineInputText:PsychUIInputText;
	var angryCheckbox:PsychUICheckBox;
	var speedStepper:PsychUINumericStepper;
	var soundDropDown:PsychUIDropDownMenu;

	function addLineTab():Void
	{
		var tab = UI_box.getTab('Line').menu;
		function label(x:Float, y:Float, text:String) tab.add(new FlxText(x, y, 0, text));

		label(10, 6, 'Line:');
		lineDropDown = new PsychUIDropDownMenu(10, 21, [''], function(at:Int, _) select(at), 255);

		tab.add(new PsychUIButton(10, 47, 'Add', function() addLine(), 50));
		tab.add(new PsychUIButton(65, 47, 'Copy', function() addLine(true), 50));
		tab.add(new PsychUIButton(120, 47, 'Remove', removeLine, 55));
		tab.add(new PsychUIButton(180, 47, 'Up', function() moveLine(-1), 50));
		tab.add(new PsychUIButton(235, 47, 'Down', function() moveLine(1), 50));

		label(10, 74, 'Character:');
		characterDropDown = new PsychUIDropDownMenu(10, 89, [''], function(_, name:String)
		{
			line.portrait = name;
			changed = true;
			showCharacter();
			// (the other character may not have the expression of the one before)
			if(!character.dialogueAnimations.exists(line.expression) && character.jsonFile.animations.length > 0)
				setExpression(character.jsonFile.animations[0].anim);
			reloadText(false);
		}, 115);
		label(155, 74, 'Expression:');
		expressionDropDown = new PsychUIDropDownMenu(155, 89, [''], function(_, name:String) setExpression(name), 110);

		label(10, 114, 'Seconds for each letter:');
		speedStepper = new PsychUINumericStepper(10, 129, 0.005, 0.05, 0, 0.5, 3, 80);
		speedStepper.onValueChange = function()
		{
			if(line.speed == speedStepper.value) return;
			line.speed = speedStepper.value;
			changed = true;
			reloadText(false);
		}
		angryCheckbox = new PsychUICheckBox(155, 129, 'Angry box', 100, function()
		{
			line.boxState = angryCheckbox.checked ? 'angry' : 'normal';
			changed = true;
			updateTextBox();
		});

		label(10, 154, 'Sound of the letters:');
		soundDropDown = new PsychUIDropDownMenu(10, 169, [''], function(_, name:String)
		{
			line.sound = ModFileEditor.picked(name);
			changed = true;
			reloadText(false);
		}, 255);

		label(10, 194, 'Text (Shift + Enter: another row):');
		lineInputText = new PsychUIInputText(10, 209, 280, '', 8);
		lineInputText.onChange = function(_, text:String)
		{
			line.text = text;
			changed = true;
			reloadText(true);
		}
		lineInputText.onPressEnter = function(e)
		{
			if(e.shiftKey)
			{
				var at:Int = lineInputText.caretIndex;
				lineInputText.text = lineInputText.text.substr(0, at) + '\n' + lineInputText.text.substr(at);
				lineInputText.caretIndex = at + 1;
				lineInputText.onChange(null, lineInputText.text);
			}
			else PsychUIInputText.focusOn = null;
		};

		var play:PsychUIButton = new PsychUIButton(10, 238, 'Play from this line', playIt, 280);
		play.normalStyle.bgColor = FlxColor.GREEN;
		play.normalStyle.textColor = FlxColor.WHITE;
		tab.add(play);

		tab.add(lineInputText);
		tab.add(soundDropDown);
		tab.add(speedStepper);
		tab.add(angryCheckbox);
		tab.add(expressionDropDown);
		tab.add(characterDropDown);
		tab.add(lineDropDown);
	}

	function addLine(same:Bool = false):Void
	{
		var made:Dynamic = newLine();
		// (the next line is usually the same person's or the one's before: it starts like this one)
		for (field in LINE_ORDER) if(same || field != 'text') Reflect.setField(made, field, Reflect.field(line, field));
		lines.insert(curSelected + 1, OrderedJson.ordered(made, LINE_ORDER));
		changed = true;
		select(curSelected + 1);
	}

	function removeLine():Void
	{
		lines.splice(curSelected, 1);
		if(lines.length < 1) lines.push(OrderedJson.ordered(newLine(), LINE_ORDER));
		changed = true;
		select(Std.int(Math.min(curSelected, lines.length - 1)));
	}

	function moveLine(by:Int):Void
	{
		var to:Int = curSelected + by;
		if(to < 0 || to >= lines.length) return;
		var moved:Dynamic = line;
		lines.splice(curSelected, 1);
		lines.insert(to, moved);
		changed = true;
		select(to);
	}

	function setExpression(name:String):Void
	{
		line.expression = name;
		changed = true;
		showExpression();
	}

	// ---- how it looks

	override function shown():Void
	{
		ModFileEditor.fill(characterDropDown, namesEverywhere('images/dialogue/', '.json'), null);
		ModFileEditor.fill(soundDropDown, namesEverywhere('sounds/', '.${Paths.SOUND_EXT}'), null, true);
		select(Std.int(Math.min(curSelected, lines.length - 1)));
	}

	function select(at:Int):Void
	{
		curSelected = FlxMath.wrap(at, 0, lines.length - 1);
		lineInputText.text = line.text;
		angryCheckbox.checked = (line.boxState == 'angry');
		speedStepper.value = line.speed;
		ModFileEditor.fill(characterDropDown, characterDropDown.list, line.portrait);
		ModFileEditor.fill(soundDropDown, [for (name in soundDropDown.list) if(name != ModFileEditor.NONE) name], line.sound, true);
		showCharacter();
		reloadText(false);
	}

	function showLines():Void
	{
		var names:Array<String> = [for (num => one in lines) '${num + 1}. ${one.portrait}: ' + Std.string(one.text).replace('\n', ' ').substr(0, 40)];
		if(names.join('\n') != lineDropDown.list.join('\n')) lineDropDown.list = names;
		lineDropDown.selectedIndex = curSelected;
		selectedText.text = 'Line ${curSelected + 1} of ${lines.length}';
	}

	function showCharacter():Void
	{
		character.curCharacter = line.portrait;
		character.reloadCharacterJson(line.portrait);
		character.loadImage();
		character.reloadAnimations();
		character.antialiasing = ClientPrefs.data.antialiasing && character.jsonFile.no_antialiasing != true;
		DialogueBoxPsych.placeCharacter(character);
		ModFileEditor.fill(expressionDropDown, [for (anim in character.jsonFile.animations) anim.anim], line.expression);
		showExpression();
		updateTextBox();
	}

	function showExpression():Void
	{
		expressionDropDown.selectedLabel = line.expression;
		var names:Array<String> = [for (anim in character.jsonFile.animations) anim.anim];
		var at:Int = names.indexOf(line.expression);
		if(names.length < 1) animText.text = '"${line.portrait}" has no expressions';
		else if(at < 0) animText.text = '"${line.portrait}" has no "${line.expression}": the game picks any of them';
		else animText.text = 'Expression: ${line.expression} (${at + 1} of ${names.length})';
		character.playAnim(line.expression, daText.finishedText);
		characterAnimSpeed();
	}

	function updateTextBox():Void
	{
		var anim:String = (line.boxState == 'angry') ? 'angry' : 'normal';
		box.flipX = (character.jsonFile.dialogue_pos == 'left');
		if(character.jsonFile.dialogue_pos == 'center') anim = (anim == 'angry') ? 'center-angry' : 'center';
		box.animation.play(anim, true);
		DialogueBoxPsych.updateBoxOffsets(box);
	}

	function reloadText(skipDialogue:Bool):Void
	{
		var text:String = line.text;
		daText.delay = line.speed;
		// (like in the game: with none written, it's the usual one)
		daText.sound = (Std.string(line.sound).trim().length > 0) ? line.sound : 'dialogue';
		daText.text = (text.length > 0) ? text : ' ';
		daText.y = DialogueBoxPsych.DEFAULT_TEXT_Y;
		if(daText.rows > 2) daText.y -= DialogueBoxPsych.LONG_TEXT_ADD;
		if(skipDialogue)
		{
			daText.showCharacterUpTo(daText.letters.length - 1); //(without its sound for each key pressed)
			daText.finishedText = true;
		}
		else showExpression();

		warnText.text = (daText.rows > MAX_ROWS) ? 'This text has ${daText.rows} rows and the box has room for $MAX_ROWS: put the rest on another line' : '';
		showLines();

		#if DISCORD_ALLOWED
		var rpcText:String = (text.length > 0) ? text : '(Empty)';
		if(rpcText.length < 3) rpcText += '   '; //Fixes a bug on RPC that triggers an error when the text is too short
		DiscordClient.changePresence("Dialogue Editor", rpcText);
		#end
	}

	function characterAnimSpeed():Void
	{
		if(character.animation.curAnim == null) return;
		var rate:Float = 24 - (((line.speed - 0.05) / 5) * 480);
		character.animation.curAnim.frameRate = FlxMath.bound(rate, 12, 48);
	}

	function playIt():Void
	{
		persistentDraw = false;
		openSubState(new DialoguePreview([for (at in curSelected...lines.length) lines[at]]));
	}

	override function closeSubState():Void
	{
		super.closeSubState();
		persistentDraw = true;
	}

	// ---- what won't work

	override function check():Array<String>
	{
		var found:Array<String> = [];
		if(fileName.split('/').length != 2) found.push('It has to be in the folder of a song ("song/dialogue"), where startDialogue() looks for it');
		var known:Map<String, Array<String>> = [];
		for (num => one in lines)
		{
			var name:String = one.portrait;
			if(!known.exists(name))
			{
				known.set(name, null);
				var text:String = Paths.fileExists('images/dialogue/$name.json', TEXT) ? Paths.getTextFromFile('images/dialogue/$name.json') : null;
				if(text == null) found.push('No character: images/dialogue/$name.json (the game shows "${DialogueCharacter.DEFAULT_CHARACTER}")');
				else
				{
					var data = try DialogueCharacter.complete(haxe.Json.parse(text)) catch(e:Dynamic) null;
					if(data == null) found.push('images/dialogue/$name.json has a mistake');
					else known.set(name, [for (anim in data.animations) anim.anim]);
				}
			}
			var expressions:Array<String> = known.get(name);
			if(expressions != null && !expressions.contains(one.expression)) found.push('Line ${num + 1}: "$name" has no "${one.expression}"');
			var sound:String = Std.string(one.sound).trim();
			if(sound.length > 0 && !Paths.fileExists('sounds/$sound.${Paths.SOUND_EXT}', SOUND)) found.push('Line ${num + 1}: no sounds/$sound.${Paths.SOUND_EXT}');
			if(Std.string(one.text).trim().length < 1) found.push('Line ${num + 1} has no text');
		}
		return found;
	}

	// ------------------------------------------------------------------------------------------

	override function keys(elapsed:Float):Void
	{
		if(FlxG.keys.pressed.CONTROL) return;
		if(FlxG.keys.justPressed.SPACE) reloadText(false);

		var names:Array<String> = [for (anim in character.jsonFile.animations) anim.anim];
		var turn:Int = (FlxG.keys.justPressed.S ? 1 : 0) - (FlxG.keys.justPressed.W ? 1 : 0);
		if(turn != 0 && names.length > 0)
			setExpression(names[FlxMath.wrap(Std.int(Math.max(0, names.indexOf(line.expression))) + turn, 0, names.length - 1)]);

		if(FlxG.keys.justPressed.A) select(curSelected - 1);
		if(FlxG.keys.justPressed.D) select(curSelected + 1);
		if(FlxG.keys.justPressed.O) removeLine();
		else if(FlxG.keys.justPressed.P) addLine();
	}

	override function update(elapsed:Float):Void
	{
		if(character.animation.curAnim != null && character.animation.curAnim.finished)
		{
			if(!daText.finishedText) character.animation.curAnim.restart();
			else if(character.animationIsLoop()) character.playAnim(character.animation.curAnim.name, true);
		}
		super.update(elapsed);
	}
}

/** The dialogue the way the game shows it, over the editor. */
class DialoguePreview extends MusicBeatSubstate
{
	var lines:Array<Dynamic>;

	public function new(lines:Array<Dynamic>)
	{
		super();
		this.lines = lines;
	}

	override function create():Void
	{
		super.create();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
		var talk:DialogueBoxPsych = new DialogueBoxPsych({dialogue: [for (line in lines) Reflect.copy(line)]});
		talk.isPreview = true;
		talk.scrollFactor.set();
		talk.finishThing = close;
		add(talk);
	}
}
