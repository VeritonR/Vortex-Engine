package states.editors.content;

import backend.OrderedJson;

import states.editors.MasterEditorMenu;
import states.editors.content.Prompt;

/**
 * An editor of one kind of file of a mod (a dialogue, a dialogue portrait, a note splash): the mod and its files on lists at the top,
 * "Save" writing the file it was opened from, "Save As...", undoing, and what's missing for it to work on the "File" tab.
 *
 * Each editor says where its files are (`root`, `namesIn()`), how one is read (`complete()`), shows it (`shown()`) and tells when
 * something was changed (`changed = true`): a step to undo is the whole file, taken when the mouse and the fields are let go of.
 */
class ModFileEditor extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	public static inline final NONE:String = '(none)';
	public static inline final MODS_FOLDER:String = '(the mods folder)';
	public static inline final THE_GAME:String = '(the game)';
	static inline final BAR_HEIGHT:Int = 40;
	static inline final MAX_HISTORY:Int = 100;

	/** What the files are called on the messages. */
	var kind:String = 'file';
	/** Where they are, inside a mod or the game's "shared" folder. */
	var root:String = 'data/';
	/** The order a new file has its fields in. */
	var order:Array<String> = [];

	/** The file being edited, with everything it had, also what the editor doesn't know. */
	var file:Dynamic = null;
	/** Its name from `root` on, without ".json". */
	var fileName:String = '';
	/** The mod it's in, whose images and sounds are used: a mod's folder, '' (the mods folder) or THE_GAME. */
	var place:String = '';
	/** Where "Save" writes it. Null: the game's own files aren't written over, it asks where. */
	var folder:String = null;
	var openedPath:String = null;

	/** Something may have changed since the last step. */
	var changed:Bool = false;
	var history:Array<{name:String, data:String}> = [];
	var historyAt:Int = 0;
	var savedAt:Int = 0; //(-1: what's on the file can't be gone back to anymore)

	/** The camera the lists and the boxes are on, if it isn't the usual one. */
	var uiCamera:FlxCamera = null;
	var fileDialog:FileDialogHandler = new FileDialogHandler();

	// ---- what each editor has of its own

	function namesIn(place:String):Array<String> return filesIn(folderOf(place), '.json');
	function newFile():Dynamic return {};
	function newName():String return 'new';
	/** Gives a file what it may not have, or says why it isn't one. */
	function complete(data:Dynamic):String return null;
	/** Another file is open, or this one changed all at once (undoing). */
	function shown():Void {}
	/** What won't work. */
	function check():Array<String> return [];
	/** The keys of the editor, when nothing is being written and CTRL isn't held. */
	function keys(elapsed:Float):Void {}
	/** The file was written. */
	function wasSaved():Void {}

	function load(path:String):Dynamic
	{
		var text:String = File.getContent(path);
		if(text.charCodeAt(0) == 0xFEFF) text = text.substr(1);
		// (some of the game's readers take comments and commas that aren't really allowed)
		return try OrderedJson.parse(text) catch(e:Dynamic) tjson.TJSON.parse(text);
	}

	// ---- the files there are

	function folderOf(place:String):String
	{
		if(place == THE_GAME) return Paths.getSharedPath(root);
		return Paths.mods((place.length > 0) ? '$place/$root' : root);
	}

	function places():Array<String>
	{
		var list:Array<String> = [];
		#if MODS_ALLOWED
		for (mod in Mods.getModDirectories())
			if(!backend.PolymodCompat.isPolymod(mod) || FileSystem.exists(folderOf(mod))) list.push(mod);
		#end
		list.push(MODS_FOLDER);
		list.push(THE_GAME);
		return list;
	}

	function modFolder():String return (place == THE_GAME) ? '' : place;

	static function filesIn(from:String, end:String):Array<String>
	{
		if(!FileSystem.exists(from) || !FileSystem.isDirectory(from)) return [];
		var names:Array<String> = [for (file in FileSystem.readDirectory(from)) if(file.toLowerCase().endsWith(end)) file.substr(0, file.length - end.length)];
		names.sort(function(a, b) return Reflect.compare(a.toLowerCase(), b.toLowerCase()));
		return names;
	}

	/** The files of a folder, the mod's first and then the game's. */
	function namesEverywhere(inside:String, end:String):Array<String>
	{
		var names:Array<String> = [];
		var folders:Array<String> = [Paths.getSharedPath(inside)];
		#if MODS_ALLOWED
		folders.unshift(Paths.mods(inside));
		if(modFolder().length > 0) folders.unshift(Paths.mods('${modFolder()}/$inside'));
		#end
		for (from in folders) for (name in filesIn(from, end)) if(!names.contains(name)) names.push(name);
		return names;
	}

	/** The prefixes an animation can have on a spritesheet: the names of its frames without the four digits at their end, in order. */
	static function prefixesOf(sprite:FlxSprite):Array<String>
	{
		var list:Array<String> = [];
		if(sprite == null || sprite.frames == null) return list;
		for (frame in sprite.frames.frames)
		{
			if(frame.name == null) continue;
			// ("note splash red 10003" is the frame 3 of "note splash red 1")
			var prefix:String = ~/[0-9]{4}$/.replace(frame.name, '');
			if(prefix == frame.name) prefix = ~/[0-9]+$/.replace(frame.name, '');
			if(prefix.length > 0 && !list.contains(prefix)) list.push(prefix);
		}
		return list;
	}

	// ---- opening

	/** The first file of the mod being used, or one of the game's (`fallback`) or a new one if it has none. */
	function openFirst(fallback:String = null):Void
	{
		var mod:String = (Mods.currentModDirectory != null) ? Mods.currentModDirectory : '';
		if(!places().contains(mod)) mod = '';
		if(namesIn(mod).length > 0 && openPlace(mod) == null) return;
		if(fallback != null && mod.length < 1 && open(folderOf(THE_GAME) + fallback + '.json') == null) return;
		startNew(mod);
	}

	/** The first file of a mod that isn't broken, or a new one if it has none. */
	function openPlace(where:String):String
	{
		var problem:String = null;
		for (name in namesIn(where))
		{
			var found:String = open(folderOf(where) + '$name.json');
			if(found == null) return null;
			if(problem == null) problem = found;
		}
		if(problem == null) startNew(where);
		return problem;
	}

	function startNew(where:String):Void
	{
		place = where;
		folder = (where == THE_GAME) ? null : folderOf(where);
		openedPath = null;
		Mods.currentModDirectory = modFolder();
		var taken:Array<String> = namesIn(where);
		var number:Int = 1;
		var first:String = newName();
		fileName = first;
		while(taken.contains(fileName)) fileName = '$first-${++number}';
		var data:Dynamic = newFile();
		complete(data);
		begin(OrderedJson.ordered(data, order));
	}

	/** Gives what's wrong with the file, and the one that was open stays. */
	function open(path:String):String
	{
		path = path.replace('\\', '/');
		var here:String = Sys.getCwd().replace('\\', '/');
		if(path.startsWith(here)) path = path.substr(here.length);

		var before = {name: fileName, folder: folder, place: place, path: openedPath};
		openedPath = path;
		place = '';
		folder = haxe.io.Path.addTrailingSlash(haxe.io.Path.directory(path));
		for (where in places())
		{
			if(where == MODS_FOLDER) where = '';
			var from:String = folderOf(where);
			if(!path.startsWith(from)) continue;
			place = where;
			folder = from;
		}
		fileName = haxe.io.Path.withoutExtension(path.substr(folder.length));
		Mods.currentModDirectory = modFolder();

		var data:Dynamic = null;
		var problem:String = null;
		try data = load(path) catch(e:Dynamic) problem = 'Could not read "$path": $e';
		if(problem == null)
		{
			problem = (data == null || !Reflect.isObject(data) || Std.isOfType(data, String) || Std.isOfType(data, Array)) ? '' : complete(data);
			if(problem != null) problem = '"$path" is not a $kind' + (problem.length > 0 ? ': $problem' : '');
		}
		if(problem != null)
		{
			fileName = before.name;
			folder = before.folder;
			place = before.place;
			openedPath = before.path;
			Mods.currentModDirectory = modFolder();
			return problem;
		}
		if(place == THE_GAME) folder = null;
		begin(data);
		return null;
	}

	function begin(data:Dynamic):Void
	{
		file = data;
		history = [{name: fileName, data: OrderedJson.stringify(file, '\t')}];
		historyAt = savedAt = 0;
		changed = false;
	}

	// ---- undoing

	function isUnsaved():Bool
	{
		if(changed) record();
		return historyAt != savedAt;
	}

	function record():Void
	{
		changed = false;
		var data:String = OrderedJson.stringify(file, '\t');
		if(history[historyAt].name == fileName && history[historyAt].data == data) return;

		if(savedAt > historyAt) savedAt = -1;
		history.resize(historyAt + 1);
		history.push({name: fileName, data: data});
		if(history.length > MAX_HISTORY)
		{
			history.shift();
			if(savedAt > -1) savedAt--;
		}
		historyAt = history.length - 1;
	}

	function undo(redo:Bool = false):Bool
	{
		if(changed) record();
		var to:Int = historyAt + (redo ? 1 : -1);
		if(to < 0 || to >= history.length)
		{
			showOutput(redo ? 'Nothing to redo' : 'Nothing to undo', true);
			return false;
		}
		historyAt = to;
		fileName = history[to].name;
		file = OrderedJson.parse(history[to].data);
		showFile();
		showOutput(redo ? 'Redone' : 'Undone');
		return true;
	}

	// ---- saving

	function path():String return (folder != null) ? '$folder$fileName.json' : null;

	/** Why the name can't be a file's, null if it can. */
	function nameProblem():String
	{
		if(fileName.length < 1) return 'Write the name of the file first (File tab)';
		if(~/[\\:*?"<>|]/.match(fileName)) return 'The name of the file cannot have any of these: \\ : * ? " < > |';
		for (part in fileName.split('/')) if(part.trim().length < 1 || part.trim() == '..' || part.trim() == '.') return 'The name of the file is not a good one: "$fileName"';
		return null;
	}

	function save(replace:Bool = false):Void
	{
		if(!fileDialog.completed) return;
		if(changed) record();
		var problem:String = nameProblem();
		if(problem != null)
		{
			showOutput(problem, true);
			return;
		}
		if(folder == null)
		{
			saveAs();
			return;
		}

		var before:String = openedPath;
		if(!replace && path() != before && FileSystem.exists(path()))
		{
			openSubState(new Prompt('There already is a "$fileName",\nreplace it with this one?', function() save(true), null, 'Replace'));
			return;
		}
		problem = write();
		if(problem != null)
		{
			showOutput('Error on saving: $problem', true);
			return;
		}
		showWhere();
		showOutput('Saved to $openedPath' + ((before != null && before != openedPath && FileSystem.exists(before)) ? '\n($before is still there)' : ''));
	}

	function write():String
	{
		var to:String = haxe.io.Path.directory(path());
		try if(!FileSystem.exists(to)) FileSystem.createDirectory(to) catch(e:Dynamic) return Std.string(e);
		var problem:String = CoolUtil.saveFilesTogether([{path: path(), text: OrderedJson.stringify(file, '\t')}]);
		if(problem != null) return problem;
		openedPath = path();
		savedAt = historyAt;
		wasSaved();
		return null;
	}

	function saveAs():Void
	{
		if(!fileDialog.completed) return;
		if(changed) record();
		// (only the last part: the window doesn't take a folder on the name)
		fileDialog.save(haxe.io.Path.withoutDirectory(fileName) + '.json', OrderedJson.stringify(file, '\t'), function()
		{
			var path:String = fileDialog.path;
			// (it lets a name be written without it, and the game wouldn't find the file)
			if(!path.toLowerCase().endsWith('.json') && !FileSystem.exists('$path.json'))
			{
				FileSystem.rename(path, '$path.json');
				path += '.json';
			}
			var problem:String = open(path);
			wasSaved();
			if(problem == null) showFile();
			showOutput((problem != null) ? problem : 'Saved to $openedPath', problem != null);
		}, null, function() showOutput('Error on saving', true));
	}

	function openFile():Void
	{
		if(!fileDialog.completed) return;
		ifNotLost(function() fileDialog.open(null, 'Open a $kind', null, function() opened(open(fileDialog.path)), null,
			function() showOutput('Could not open the file', true)));
	}

	function opened(problem:String):Void
	{
		if(problem == null) showFile();
		else
		{
			showWhere();
			showOutput(problem, true);
		}
	}

	// Something takes away what's being edited: asks first if it wasn't saved
	function ifNotLost(action:Void->Void, ?stay:Void->Void):Void
	{
		if(!isUnsaved()) action();
		else openSubState(new Prompt("There's unsaved progress,\nare you sure you want to lose it?", action, stay, 'Continue'));
	}

	// ---- the screen

	var fileDropDown:PsychUIDropDownMenu;
	var placeDropDown:PsychUIDropDownMenu;
	var saveButton:PsychUIButton;
	var outputTxt:FlxText;
	var outputTime:Float = 0;

	function addUI<T:FlxSprite>(part:T):T
	{
		if(uiCamera != null) part.cameras = [uiCamera];
		part.scrollFactor.set();
		add(part);
		return part;
	}

	function textOf(x:Float, y:Float, width:Float, size:Int = 16):FlxText
	{
		var text:FlxText = new FlxText(x, y, width, '', size);
		text.setFormat(Paths.font('vcr.ttf'), size, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		return addUI(text);
	}

	// (added last: its lists open over everything else)
	function addBar():Void
	{
		add(fileDialog);
		var bar:FlxSprite = new FlxSprite().makeGraphic(1, 1, ChartEditorStyle.INK);
		bar.scale.set(FlxG.width, BAR_HEIGHT);
		bar.updateHitbox();
		bar.alpha = 0.85;
		addUI(bar);

		outputTxt = textOf(200, 680, FlxG.width - 400);
		outputTxt.alignment = CENTER;
		outputTxt.alpha = 0;

		addUI(new FlxText(10, 13, 40, 'Mod:'));
		addUI(new FlxText(252, 13, 40, 'File:'));
		var x:Float = 540;
		function button(label:String, width:Int, click:Void->Void):PsychUIButton
		{
			var made:PsychUIButton = new PsychUIButton(x, 10, label, click, width);
			x += width + 5;
			return addUI(made);
		}
		button('New', 50, function() ifNotLost(function()
		{
			startNew(place == THE_GAME ? '' : place);
			showFile();
		}));
		button('Open File...', 80, openFile);
		saveButton = button('Save', 60, function() save());
		saveButton.normalStyle.bgColor = FlxColor.GREEN;
		saveButton.normalStyle.textColor = FlxColor.WHITE;
		button('Save As...', 75, saveAs);
		button('Undo', 50, function() undo());
		button('Redo', 50, function() undo(true));

		fileDropDown = addUI(new PsychUIDropDownMenu(285, 10, [''], function(_, name:String)
			ifNotLost(function() opened(open(folderOf(place) + '$name.json')), showWhere), 225));
		placeDropDown = addUI(new PsychUIDropDownMenu(42, 10, places(), function(_, where:String)
			ifNotLost(function() opened(openPlace(where == MODS_FOLDER ? '' : where)), showWhere), 180));
	}

	function showWhere():Void
	{
		var names:Array<String> = namesIn(place);
		fileDropDown.list = names;
		var known:String = null;
		if(openedPath != null && openedPath.startsWith(folderOf(place))) known = haxe.io.Path.withoutExtension(openedPath.substr(folderOf(place).length));
		fileDropDown.selectedLabel = known;
		placeDropDown.selectedLabel = (place.length > 0) ? place : MODS_FOLDER;
	}

	function showFile():Void
	{
		PsychUIInputText.focusOn = null;
		if(nameInput != null) nameInput.text = fileName;
		checkedFor = null;
		showWhere();
		shown();
	}

	function showOutput(text:String, isError:Bool = false):Void
	{
		outputTxt.text = text;
		outputTxt.y = FlxG.height - 12 - outputTxt.height;
		outputTxt.color = isError ? 0xFFFF7080 : FlxColor.WHITE;
		outputTime = 5;
		FlxG.sound.play(Paths.sound(isError ? 'cancelMenu' : 'scrollMenu'), 0.4);
	}

	// What a field says is on its list even if it isn't one of the options, so it's seen and kept
	static function fill(dropDown:PsychUIDropDownMenu, options:Array<String>, picked:String, withNone:Bool = false):Void
	{
		options = options.copy();
		if(withNone)
		{
			options.unshift(NONE);
			if(picked == null || picked.length < 1) picked = NONE;
		}
		if(picked != null && picked.length > 0 && !options.contains(picked)) options.insert(withNone ? 1 : 0, picked);
		if(options.join('\n') != dropDown.list.join('\n')) dropDown.list = options;
		dropDown.selectedLabel = picked;
	}

	static inline function picked(label:String):String return (label == NONE) ? '' : label;

	// ---- the "File" tab

	var fileBox:PsychUIBox;
	var nameInput:PsychUIInputText;
	var nameNote:FlxText;
	var checkText:FlxText;
	var checkedFor:String = null;

	function addFileTab(box:PsychUIBox, note:String):Void
	{
		fileBox = box;
		var width:Int = Std.int(box.bg.width) - 20;
		var tab = box.getTab('File').menu;
		tab.add(new FlxText(10, 8, width, 'Name of the file:'));
		nameInput = new PsychUIInputText(10, 23, width - 5, '', 8);
		nameInput.onChange = function(_, text:String)
		{
			fileName = text.trim();
			if(fileName.toLowerCase().endsWith('.json')) fileName = fileName.substr(0, fileName.length - 5);
			changed = true;
		}
		nameNote = new FlxText(10, 45, width, note);
		tab.add(nameNote);
		checkText = new FlxText(10, nameNote.y - tab.y + nameNote.height + 8, width, '');
		tab.add(checkText);
		tab.add(nameInput);
	}

	function showCheck():Void
	{
		var now:String = fileName + OrderedJson.stringify(file);
		if(now == checkedFor) return;
		checkedFor = now;
		var found:Array<String> = check();
		var problem:String = nameProblem();
		if(problem != null) found.unshift(problem);
		if(found.length > 14) found = found.slice(0, 14).concat(['and ${found.length - 14} more']);
		checkText.text = (found.length < 1) ? 'Everything it needs was found.' : '- ' + found.join('\n- ');
		checkText.color = (found.length < 1) ? 0xFF8FD8A0 : 0xFFFFC27A;
	}

	// ------------------------------------------------------------------------------------------

	public function UIEvent(id:String, sender:Dynamic) {}

	override function update(elapsed:Float)
	{
		var typing:Bool = (PsychUIInputText.focusOn != null);
		ClientPrefs.toggleVolumeKeys(!typing);
		// (what's being written or held is one step to undo, once it's done)
		if(changed && !typing && !FlxG.mouse.pressed && !FlxG.mouse.pressedRight && !FlxG.keys.pressed.ANY) record();
		saveButton.label = (changed || historyAt != savedAt) ? 'Save *' : 'Save';
		if(outputTime > 0) outputTime -= elapsed;
		outputTxt.alpha = FlxMath.bound(outputTime, 0, 1);
		if(fileBox != null && fileBox.selectedName == 'File' && !fileBox.isMinimized) showCheck();

		if(!typing)
		{
			if(FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.S)
			{
				if(FlxG.keys.pressed.SHIFT) saveAs();
				else save();
			}
			else if(FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.Z) undo(FlxG.keys.pressed.SHIFT);
			else if(FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.Y) undo(true);
			else if(FlxG.keys.justPressed.ESCAPE) leave();
			else keys(elapsed);
		}
		super.update(elapsed);
	}

	function leave():Void
	{
		if(isUnsaved()) openSubState(new ExitConfirmationPrompt());
		else
		{
			FlxG.mouse.visible = false;
			MusicBeatState.switchState(new MasterEditorMenu());
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
		}
	}

	override function destroy()
	{
		ClientPrefs.toggleVolumeKeys(true);
		super.destroy();
	}
}
