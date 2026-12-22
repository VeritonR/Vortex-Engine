package states.editors;

import backend.OrderedJson;

import objects.Note;
import objects.NoteSplash;
import objects.StrumNote;

import flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup;

import states.editors.content.ChartEditorStyle;
import states.editors.content.ModFileEditor;

/**
 * The splashes of the notes: "images/noteSplashes/(name).json", beside the spritesheet of the same name. One that has no .json yet (or
 * only the .txt of Psych 0.7) is opened as the game shows it, and saving gives it one.
 */
@:access(objects.NoteSplash)
class NoteSplashEditorState extends ModFileEditor
{
	static final ANIM_ORDER:Array<String> = ['name', 'noteData', 'prefix', 'indices', 'offsets', 'fps'];
	static final COLUMNS:Array<String> = ['left', 'down', 'up', 'right'];

	var strums:FlxTypedSpriteGroup<StrumNote> = new FlxTypedSpriteGroup();
	var splashes:FlxTypedSpriteGroup<NoteSplash> = new FlxTypedSpriteGroup();
	/** The animation that's picked, stopped on one of its frames: what's moved with the mouse and the arrows. */
	var still:NoteSplash;
	var curText:FlxText;

	var curAnim:String = null;
	var anim(get, never):Dynamic; //(null: none is picked)
	inline function get_anim():Dynamic return (curAnim != null) ? Reflect.field(file.animations, curAnim) : null;

	/** The name of the image, for the game: `splashSkin` of a song, or the option of the player. */
	var skin(get, never):String;
	inline function get_skin():String return 'noteSplashes/$fileName';

	public function new()
	{
		super();
		kind = 'note splash';
		root = 'images/noteSplashes/';
		order = ['animations', 'scale', 'allowRGB', 'allowPixel', 'rgb'];
	}

	override function create()
	{
		NoteSplash.configs.clear();
		openFirst('noteSplashes' + NoteSplash.getSplashSkinPostfix());
		add(new states.editors.content.EditorMusic(1, 10));

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.scrollFactor.set();
		bg.color = 0xFF505050;
		add(bg);

		for (i in 0...4)
		{
			var babyArrow:StrumNote = new StrumNote(200 + Note.swagWidth * 1.4 * i, 0, i, 1);
			babyArrow.screenCenter(Y);
			babyArrow.playAnim('static');
			strums.add(babyArrow);
		}
		add(strums);
		add(splashes);
		still = new NoteSplash(0, 0, skin);
		still.inEditor = true;
		still.visible = false;
		add(still);

		curText = textOf(10, 50, 900, 24);
		textOf(10, 82, 900).text = 'Click on an arrow - Play its splash    Space - Play the picked one    W/S - Pick another
Drag it / Arrow keys - Move it (Shift: 10x faster)
Ctrl+C / Ctrl+V / Ctrl+R - Copy, paste and reset its offset';

		UI_box = new PsychUIBox(FlxG.width - 310, 50, 300, 330, ['Animation', 'Skin', 'File']);
		UI_box.scrollFactor.set();
		add(UI_box);
		addAnimationTab();
		addSkinTab();
		addFileTab(UI_box, 'The image of the splash goes in the same folder of the mod, "images/noteSplashes", with its .xml and this name.\nA song uses it with its name on the chart editor: noteSplashes/(this name)');
		addBar();

		showFile();
		FlxG.mouse.visible = true;
		ChartEditorStyle.styleEditor(this); //(the editors' look)
		#if DISCORD_ALLOWED
		DiscordClient.changePresence('Note Splash Editor');
		#end
		super.create();
	}

	// ---- files

	// (every spritesheet there is, with a .json or not)
	override function namesIn(place:String):Array<String>
	{
		var from:String = folderOf(place);
		var names:Array<String> = ModFileEditor.filesIn(from, '.json');
		var sheets:Array<String> = ModFileEditor.filesIn(from, '.xml');
		for (name in ModFileEditor.filesIn(from, '.png')) if(sheets.contains(name) && !names.contains(name)) names.push(name);
		return names;
	}

	override function newName():String return 'my-splash';
	override function newFile():Dynamic return {animations: {}, scale: 1, allowRGB: true, allowPixel: true, rgb: null};

	override function load(path:String):Dynamic
	{
		if(FileSystem.exists(path)) return super.load(path);
		return madeByGame();
	}

	// What the game makes of an image without a .json: the usual names of its animations, and the .txt of Psych 0.7
	function madeByGame():Dynamic
	{
		NoteSplash.configs.clear();
		var made:NoteSplash = new NoteSplash(0, 0, skin);
		var data:Dynamic = OrderedJson.ordered(newFile(), order);
		if(made.texture == skin) //(otherwise it's another one's)
		{
			data.scale = made.config.scale;
			data.allowRGB = made.config.allowRGB;
			var list = [for (one in made.config.animations) one];
			list.sort(function(a, b) return a.noteData - b.noteData);
			for (one in list) Reflect.setField(data.animations, one.name, newAnim(one.name, one.noteData, one.prefix, one.offsets.copy(), one.fps.copy()));
			OrderedJson.ordered(data.animations, [for (one in list) one.name]);
		}
		made.destroy();
		NoteSplash.configs.clear();
		return data;
	}

	static function newAnim(name:String, noteData:Int, prefix:String, offsets:Array<Float>, fps:Array<Int>):Dynamic
		return OrderedJson.ordered({name: name, noteData: noteData, prefix: prefix, indices: [], offsets: offsets, fps: fps}, ANIM_ORDER);

	override function complete(data:Dynamic):String
	{
		if(data.animations == null || !Reflect.isObject(data.animations)) return 'it has no "animations"';
		NoteSplash.configOf(data); //(gives its animations what they don't have)
		if(data.scale == null) data.scale = 1;
		for (field in ['allowRGB', 'allowPixel']) if(Reflect.field(data, field) == null) Reflect.setField(data, field, false);
		return null;
	}

	override function wasSaved():Void NoteSplash.configs.clear();

	/** Its animations, by their numbers. */
	function names():Array<String>
	{
		var list:Array<String> = OrderedJson.fieldsOf(file.animations);
		var places:Array<String> = list.copy();
		list.sort(function(a, b)
		{
			var by:Int = numberOf(a) - numberOf(b);
			return (by != 0) ? by : places.indexOf(a) - places.indexOf(b);
		});
		return list;
	}
	inline function numberOf(name:String):Int return Std.int(Reflect.field(file.animations, name).noteData);

	// ---- the fields

	var UI_box:PsychUIBox;
	var animDropDown:PsychUIDropDownMenu;
	var nameInputText:PsychUIInputText;
	var dataStepper:PsychUINumericStepper;
	var columnText:FlxText;
	var prefixDropDown:PsychUIDropDownMenu;
	var indicesInput:PsychUIInputText;
	var minFps:PsychUINumericStepper;
	var maxFps:PsychUINumericStepper;
	var offsetX:PsychUINumericStepper;
	var offsetY:PsychUINumericStepper;

	function addAnimationTab():Void
	{
		var tab = UI_box.getTab('Animation').menu;
		function label(x:Float, y:Float, text:String):FlxText return cast tab.add(new FlxText(x, y, 0, text));

		label(10, 8, 'Animation:');
		animDropDown = new PsychUIDropDownMenu(10, 23, [''], function(_, name:String) select(name), 130);
		tab.add(new PsychUIButton(170, 23, 'Add', addAnim, 55));
		tab.add(new PsychUIButton(232, 23, 'Remove', removeAnim, 58));

		label(10, 52, 'Its name:');
		nameInputText = new PsychUIInputText(10, 67, 135, '', 8);
		nameInputText.onChange = function(_, text:String) rename(text.trim());
		label(160, 52, 'Number (note data):');
		dataStepper = new PsychUINumericStepper(160, 67, 1, 0, 0, 999, 0, 62);
		columnText = label(228, 70, '');
		dataStepper.onValueChange = function()
		{
			change('noteData', Std.int(dataStepper.value));
			ModFileEditor.fill(animDropDown, names(), curAnim);
		}

		label(10, 96, 'Prefix in the .xml:');
		prefixDropDown = new PsychUIDropDownMenu(10, 111, [''], function(_, name:String) change('prefix', ModFileEditor.picked(name)), 255);

		label(10, 140, 'Only these frames (optional, "0,1,2,3"):');
		indicesInput = new PsychUIInputText(10, 155, 280, '', 8);
		indicesInput.onChange = function(_, text:String)
		{
			var list:Array<Int> = [];
			for (part in text.split(','))
			{
				var number:Null<Int> = Std.parseInt(part.trim());
				if(number != null) list.push(number);
			}
			change('indices', list);
		}

		label(10, 184, 'Slowest and fastest FPS:');
		minFps = new PsychUINumericStepper(10, 199, 1, 22, 1, 120, 0, 66);
		maxFps = new PsychUINumericStepper(78, 199, 1, 26, 1, 120, 0, 66);
		minFps.onValueChange = maxFps.onValueChange = function() change('fps', [Std.int(minFps.value), Std.int(maxFps.value)]);
		label(155, 184, 'Offset (X, Y):');
		offsetX = new PsychUINumericStepper(155, 199, 1, 0, -9999, 9999, 0, 66);
		offsetY = new PsychUINumericStepper(223, 199, 1, 0, -9999, 9999, 0, 66);
		offsetX.onValueChange = offsetY.onValueChange = function() change('offsets', [offsetX.value, offsetY.value]);

		tab.add(new PsychUIButton(10, 232, 'Play', function() play(curAnim), 55));
		tab.add(new PsychUIButton(70, 232, 'This offset on all', offsetToAll, 105));
		tab.add(new PsychUIButton(180, 232, 'This FPS on all', fpsToAll, 110));
		var auto:PsychUIButton = new PsychUIButton(10, 260, 'Make the animations from the image', fromImage, 280);
		tab.add(auto);

		for (field in [nameInputText, indicesInput]) tab.add(field);
		for (field in [dataStepper, minFps, maxFps, offsetX, offsetY]) tab.add(field);
		tab.add(prefixDropDown);
		tab.add(animDropDown);
	}

	var scaleStepper:PsychUINumericStepper;
	var allowRGBCheck:PsychUICheckBox;
	var allowPixelCheck:PsychUICheckBox;
	var colorChecks:Array<PsychUICheckBox> = [];
	var colorSteppers:Array<Array<PsychUINumericStepper>> = [];

	function addSkinTab():Void
	{
		var tab = UI_box.getTab('Skin').menu;
		function label(x:Float, y:Float, text:String, width:Float = 0) tab.add(new FlxText(x, y, width, text));

		label(10, 8, 'Scale:');
		scaleStepper = new PsychUINumericStepper(10, 23, 0.05, 1, 0.05, 10, 2, 75);
		scaleStepper.onValueChange = function()
		{
			if(file.scale == scaleStepper.value) return;
			file.scale = scaleStepper.value;
			edited();
		}
		allowRGBCheck = new PsychUICheckBox(110, 8, 'Painted with the note\'s colors', 170, function()
		{
			file.allowRGB = allowRGBCheck.checked;
			edited();
		});
		allowPixelCheck = new PsychUICheckBox(110, 30, 'Pixelated on pixel stages', 170, function()
		{
			file.allowPixel = allowPixelCheck.checked;
			edited();
		});
		tab.add(allowRGBCheck);
		tab.add(allowPixelCheck);

		label(10, 62, 'The red, green and blue of the image are painted with the colors of the note. One can have a color of its own (R, G, B):', 280);
		for (num => name in ['Red', 'Green', 'Blue'])
		{
			var y:Float = 100 + num * 45;
			var check:PsychUICheckBox = new PsychUICheckBox(10, y, '$name is always this color:', 200, function() setColors());
			var steppers:Array<PsychUINumericStepper> = [for (part in 0...3) new PsychUINumericStepper(10 + part * 80, y + 20, 5, 0, 0, 255, 0, 72)];
			for (stepper in steppers)
			{
				stepper.onValueChange = function() if(check.checked) setColors();
				tab.add(stepper);
			}
			tab.add(check);
			colorChecks.push(check);
			colorSteppers.push(steppers);
		}
		tab.add(scaleStepper);
	}

	function setColors():Void
	{
		var colors:Array<Dynamic> = [for (num => check in colorChecks) check.checked
			? OrderedJson.ordered({r: Std.int(colorSteppers[num][0].value), g: Std.int(colorSteppers[num][1].value), b: Std.int(colorSteppers[num][2].value)}, ['r', 'g', 'b']) : null];
		var any:Bool = false;
		for (color in colors) if(color != null) any = true;
		if(!any) colors = null;
		if(OrderedJson.stringify(colors) == OrderedJson.stringify(file.rgb)) return;
		file.rgb = colors;
		edited();
	}

	// Something of the animation that's picked was changed (the fields say so too when they're only let go of)
	function change(field:String, value:Dynamic):Void
	{
		if(anim == null || OrderedJson.stringify(Reflect.field(anim, field)) == OrderedJson.stringify(value)) return;
		Reflect.setField(anim, field, value);
		// (some files have another name inside, and the game goes by that one: two animations were taken for the same)
		anim.name = curAnim;
		edited();
	}

	function edited():Void
	{
		changed = true;
		showOffset();
		showStill();
	}

	function rename(name:String):Void
	{
		if(anim == null || name.length < 1 || name == curAnim || Reflect.hasField(file.animations, name)) return;
		var made:Dynamic = {};
		var order:Array<String> = [for (one in OrderedJson.fieldsOf(file.animations)) (one == curAnim) ? name : one];
		for (one in names()) Reflect.setField(made, (one == curAnim) ? name : one, Reflect.field(file.animations, one));
		file.animations = OrderedJson.ordered(made, order);
		curAnim = name;
		anim.name = name;
		ModFileEditor.fill(animDropDown, names(), curAnim);
		edited();
	}

	function addAnim():Void
	{
		// (the next number nobody has, named like the game's: "purple", "blue"... and then "purple2")
		var used:Array<Int> = [for (one in names()) Reflect.field(file.animations, one).noteData];
		var data:Int = 0;
		while(used.contains(data)) data++;
		var turn:Int = Std.int(data / 4);
		var name:String = Note.colArray[data % 4] + ((turn > 0) ? '${turn + 1}' : '');
		while(Reflect.hasField(file.animations, name)) name += '-new';
		var like:Dynamic = anim;
		Reflect.setField(file.animations, name, newAnim(name, data, '', (like != null) ? like.offsets.copy() : [0, 0], (like != null) ? like.fps.copy() : [22, 26]));
		changed = true;
		select(name);
	}

	function removeAnim():Void
	{
		if(anim == null) return;
		var at:Int = names().indexOf(curAnim);
		Reflect.deleteField(file.animations, curAnim);
		changed = true;
		var left:Array<String> = names();
		select((left.length > 0) ? left[Std.int(Math.min(at, left.length - 1))] : null);
	}

	function offsetToAll():Void
	{
		if(anim == null) return;
		for (one in names()) Reflect.field(file.animations, one).offsets = anim.offsets.copy();
		edited();
		showOutput('Every animation has the offset of "$curAnim" now');
	}

	function fpsToAll():Void
	{
		if(anim == null) return;
		for (one in names()) Reflect.field(file.animations, one).fps = anim.fps.copy();
		edited();
		showOutput('Every animation has the FPS of "$curAnim" now');
	}

	/**
	 * The animations of the image, by the color or the side their names have ("splash blue 1", "splash blue 2", "hit left"): the first
	 * one of each is the usual one, and the others the ones the game picks from at random. The ones it had keep their offsets and FPS.
	 */
	function fromImage():Void
	{
		var sets:Array<Array<String>> = [for (column in 0...4) []];
		for (prefix in prefixes())
			for (column in 0...4)
			{
				var words:Array<String> = prefix.toLowerCase().split(' ').join('_').split('-').join('_').split('_');
				if(words.contains(Note.colArray[column]) || words.contains(COLUMNS[column]))
				{
					sets[column].push(prefix);
					break;
				}
			}
		var turns:Int = sets[0].length;
		for (list in sets)
		{
			list.sort(Reflect.compare);
			turns = Std.int(Math.min(turns, list.length));
		}
		if(turns < 1)
		{
			showOutput('The names on the .xml do not say which arrow each one is for\n(purple, blue, green and red, or left, down, up and right)', true);
			return;
		}

		var before:Dynamic = file.animations;
		var made:Dynamic = {};
		var order:Array<String> = [];
		for (turn in 0...turns)
			for (column in 0...4)
			{
				var name:String = Note.colArray[column] + ((turn > 0) ? '${turn + 1}' : '');
				var old:Dynamic = Reflect.field(before, name);
				if(old == null) old = anim;
				var one:Dynamic = newAnim(name, turn * 4 + column, sets[column][turn], (old != null) ? old.offsets.copy() : [0, 0], (old != null) ? old.fps.copy() : [22, 26]);
				Reflect.setField(made, name, one);
				order.push(name);
			}
		file.animations = OrderedJson.ordered(made, order);
		changed = true;
		select(order[0]);
		showOutput('${order.length} animations made: ${turns} for each arrow');
	}

	// ---- how it looks

	function prefixes():Array<String> return (still.texture == skin) ? ModFileEditor.prefixesOf(still) : [];

	var shownSkin:String = null;
	override function shown():Void
	{
		NoteSplash.configs.clear();
		shownSkin = skin;
		still.loadSplash(skin);
		for (splash in splashes.members.copy())
		{
			splashes.remove(splash, true);
			splash.destroy();
		}

		scaleStepper.value = file.scale;
		allowRGBCheck.checked = (file.allowRGB == true);
		allowPixelCheck.checked = (file.allowPixel == true);
		for (num => check in colorChecks)
		{
			var color:Dynamic = (file.rgb != null) ? file.rgb[num] : null;
			check.checked = (color != null);
			for (part => field in ['r', 'g', 'b'])
			{
				var value:Null<Float> = (color != null) ? Reflect.field(color, field) : null;
				colorSteppers[num][part].value = (value != null) ? value : 0;
			}
		}
		select((anim != null) ? curAnim : names()[0]);
	}

	function select(name:String):Void
	{
		curAnim = name;
		ModFileEditor.fill(animDropDown, names(), curAnim);
		ModFileEditor.fill(prefixDropDown, prefixes(), (anim != null) ? anim.prefix : '', true);
		nameInputText.text = (curAnim != null) ? curAnim : '';
		dataStepper.value = (anim != null) ? anim.noteData : 0;
		indicesInput.text = (anim != null && anim.indices != null) ? (anim.indices:Array<Dynamic>).join(',') : '';
		var fps:Array<Int> = (anim != null) ? anim.fps : [22, 26];
		minFps.value = fps[0];
		maxFps.value = fps[1];
		showOffset();
		showStill();
	}

	function showOffset():Void
	{
		var offsets:Array<Float> = (anim != null) ? anim.offsets : [0, 0];
		offsetX.value = offsets[0];
		offsetY.value = offsets[1];
		var data:Int = (anim != null) ? anim.noteData : 0;
		columnText.text = (anim != null && data >= 0) ? COLUMNS[data % 4] : '';
		curText.text = (anim != null) ? 'Animation: $curAnim ($data)' : 'No animations yet: "Add" makes one';
	}

	// The game picks one of the sets of four at random, from how many there are
	function give(splash:NoteSplash):Void
	{
		splash.inEditor = true;
		splash.config = NoteSplash.configOf(file);
		var count:Int = 0;
		for (one in splash.config.animations) if(one.noteData % 4 == 0) count++;
		splash.maxAnims = count;
	}

	function showStill():Void
	{
		still.visible = (anim != null && still.texture == skin);
		if(!still.visible) return;
		give(still);
		if(!still.animation.exists(anim.name))
		{
			still.visible = false;
			return;
		}
		putSplash(still, anim.name, anim.noteData);
		still.animation.curAnim.curFrame = Std.int(still.animation.curAnim.numFrames / 3);
		still.animation.curAnim.pause();
		still.alpha = 0.7;
	}

	function putSplash(splash:NoteSplash, name:String, noteData:Int):Void
	{
		splash.revive();
		splash.babyArrow = strums.members[(noteData < 0) ? 0 : noteData % 4];
		splash.spawnSplashNote(0, 0, noteData, null, false);
		// (two with the same number: the game only has the last one, but this is the one that's picked)
		if(splash.animation.curAnim == null || splash.animation.curAnim.name != name)
		{
			splash.animation.play(name, true);
			var offsets:Array<Float> = anim.offsets;
			splash.offset.set(10 + offsets[0], 10 + offsets[1]);
		}
	}

	function newSplash():NoteSplash
	{
		// (one that's done is used again)
		var splash:NoteSplash = splashes.getFirstDead();
		if(splash == null)
		{
			splash = new NoteSplash(0, 0, skin);
			splashes.add(splash);
		}
		splash.revive();
		give(splash);
		return splash;
	}

	function play(name:String):Void
	{
		if(anim == null) return;
		if(!still.visible)
		{
			showOutput('"$curAnim" has nothing to play: pick its prefix', true);
			return;
		}
		var splash:NoteSplash = newSplash();
		putSplash(splash, anim.name, anim.noteData);
		splash.alpha = 1;
	}

	// ---- what won't work

	override function check():Array<String>
	{
		var found:Array<String> = [];
		if(!Paths.fileExists('images/$skin.png', IMAGE)) found.push('No image: images/$skin.png');
		if(!Paths.fileExists('images/$skin.xml', TEXT)) found.push('No .xml: images/$skin.xml');
		var list:Array<String> = names();
		if(list.length < 1) return found.concat(['It has no animations']);

		var frames:Array<String> = (still.texture == skin && still.frames != null) ? [for (frame in still.frames.frames) if(frame.name != null) frame.name] : [];
		var numbers:Map<Int, String> = [];
		for (name in list)
		{
			var one:Dynamic = Reflect.field(file.animations, name);
			var prefix:String = one.prefix;
			if(prefix.length < 1) found.push('"$name" has no prefix');
			else if(frames.length > 0 && !Lambda.exists(frames, function(frame) return frame.startsWith(prefix))) found.push('"$name": the .xml has no "$prefix"');
			if(numbers.exists(one.noteData)) found.push('"$name" and "${numbers.get(one.noteData)}" have the same number, ${one.noteData}: only one is used');
			numbers.set(one.noteData, name);
			if(one.name != name) found.push('"$name" is called "${one.name}" inside, and the game goes by that one: changing anything of it here fixes it');
		}
		var turns:Int = 0;
		for (number in numbers.keys()) if(number >= 0) turns = Std.int(Math.max(turns, Std.int(number / 4) + 1));
		for (number in 0...turns * 4) if(!numbers.exists(number)) found.push('No animation has the number $number (${COLUMNS[number % 4]})');
		return found;
	}

	// ------------------------------------------------------------------------------------------

	var copiedOffset:Array<Float> = [0, 0];
	var holdTime:Float = 0;
	var dragging:Array<Float> = null; //(what's left of the pixels moved)

	function moveOffset(x:Float, y:Float):Void
	{
		if(anim == null || (x == 0 && y == 0)) return;
		change('offsets', [anim.offsets[0] + x, anim.offsets[1] + y]);
	}

	override function keys(elapsed:Float):Void
	{
		var just = FlxG.keys.justPressed, held = FlxG.keys.pressed;
		if(held.CONTROL)
		{
			if(anim == null) return;
			if(just.C)
			{
				copiedOffset = anim.offsets.copy();
				showOutput('Offset copied: ' + copiedOffset.join(', '));
			}
			else if(just.V) change('offsets', copiedOffset.copy());
			else if(just.R) change('offsets', [0, 0]);
			return;
		}

		var by:Int = held.SHIFT ? 10 : 1;
		var x:Int = (held.LEFT ? 1 : 0) - (held.RIGHT ? 1 : 0);
		var y:Int = (held.UP ? 1 : 0) - (held.DOWN ? 1 : 0);
		if(just.LEFT || just.RIGHT || just.UP || just.DOWN) moveOffset(((just.LEFT || just.RIGHT) ? x : 0) * by, ((just.UP || just.DOWN) ? y : 0) * by);
		if(x == 0 && y == 0) holdTime = 0;
		else
		{
			holdTime += elapsed;
			// (held for a while: 60 times each second)
			var times:Int = 0;
			while(holdTime > 0.6 + 1 / 60)
			{
				holdTime -= 1 / 60;
				times++;
			}
			moveOffset(x * by * times, y * by * times);
		}

		var list:Array<String> = names();
		var turn:Int = (just.S ? 1 : 0) - (just.W ? 1 : 0);
		if(turn != 0 && list.length > 0) select(list[FlxMath.wrap(list.indexOf(curAnim) + turn, 0, list.length - 1)]);
		if(just.SPACE) play(curAnim);
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);

		// (the name of the file is the image's)
		if(shownSkin != skin && PsychUIInputText.focusOn != nameInput)
		{
			shownSkin = skin;
			NoteSplash.configs.clear();
			still.loadSplash(skin);
			select(curAnim);
		}

		var onUI:Bool = FlxG.mouse.overlaps(UI_box.bg) || FlxG.mouse.y < ModFileEditor.BAR_HEIGHT || PsychUIInputText.focusOn != null;
		if(FlxG.mouse.justPressed) dragging = (!onUI && still.visible && FlxG.mouse.overlaps(still)) ? [0, 0] : null;
		else if(!FlxG.mouse.pressed) dragging = null;
		if(dragging != null)
		{
			dragging[0] += FlxG.mouse.deltaScreenX;
			dragging[1] += FlxG.mouse.deltaScreenY;
			var x:Int = Std.int(dragging[0]), y:Int = Std.int(dragging[1]);
			dragging[0] -= x;
			dragging[1] -= y;
			moveOffset(-x, -y);
		}

		for (num => strum in strums.members)
		{
			if(onUI || !FlxG.mouse.overlaps(strum))
			{
				if(strum.animation.curAnim.name != 'static') strum.playAnim('static');
			}
			else if(FlxG.mouse.justPressed)
			{
				strum.playAnim('confirm', true);
				if(names().length < 1 || still.texture != skin) continue;
				var splash:NoteSplash = newSplash();
				splash.babyArrow = strum;
				splash.spawnSplashNote(0, 0, num);
				splash.alpha = 1;
			}
			else if(strum.animation.curAnim.name == 'static') strum.playAnim('pressed');
		}
	}

	override function destroy():Void
	{
		NoteSplash.configs.clear();
		super.destroy();
	}
}
