package states.editors;

import backend.OrderedJson;
import backend.WeekData;

import lime.system.Clipboard;

import objects.HealthIcon;
import objects.MenuCharacter;
import objects.MenuItem;

import states.editors.MasterEditorMenu;
import states.editors.content.FileDialogHandler;
import states.editors.content.Prompt;

/**
 * The week being edited, the same one on the two screens of the editor (how it looks on Story Mode, and on Freeplay): its data, the file
 * it's from and the changes that can be undone.
 */
class WeekEdit
{
	public static inline final MODS_FOLDER:String = '(the mods folder)';
	public static inline final THE_GAME:String = '(the game)';
	public static final NEW_COLOR:Array<Int> = [146, 113, 253];
	static final ORDER:Array<String> = ['songs', 'weekCharacters', 'weekBackground', 'weekBefore', 'storyName', 'weekName', 'startUnlocked',
		'hiddenUntilUnlocked', 'hideStoryMode', 'hideFreeplay', 'difficulties'];

	public static var file:WeekFile = null;
	/** Its file's name, without ".json": also the name of its title's picture and of its score. */
	public static var name:String = 'new-week';
	/** The folder "Save" writes it in. Null: the game's own weeks aren't written over, it asks where. */
	public static var folder:String = null;
	/** The file it was opened from or saved to last. */
	public static var openedPath:String = null;
	/** The mod its pictures and songs are looked for in: a mod's folder, '' (the mods folder) or THE_GAME. */
	public static var place:String = '';
	/** Going from a screen of the editor to the other one: the week stays. */
	public static var goingOn:Bool = false;

	static inline final MAX_HISTORY:Int = 100;
	static var history:Array<{name:String, data:String}> = [];
	static var historyAt:Int = 0;
	static var savedAt:Int = 0; //(-1: what's on the file can't be gone back to anymore)
	/** Something may have changed since the last step. */
	public static var changed:Bool = false;

	public static var unsaved(get, never):Bool;
	static function get_unsaved():Bool
	{
		if(changed) record();
		return historyAt != savedAt;
	}

	// ---- the files there are

	public static function weeksFolder(place:String):String
	{
		if(place == THE_GAME) return Paths.getSharedPath('weeks/');
		return (place.length > 0) ? Paths.mods('$place/weeks/') : Paths.mods('weeks/');
	}

	/** The mods a week can be in. A V-Slice mod has levels instead (it's only here if it has weeks too). */
	public static function places():Array<String>
	{
		var list:Array<String> = [];
		#if MODS_ALLOWED
		for (mod in Mods.getModDirectories())
			if(!backend.PolymodCompat.isPolymod(mod) || FileSystem.exists(weeksFolder(mod))) list.push(mod);
		#end
		list.push(MODS_FOLDER);
		list.push(THE_GAME);
		return list;
	}

	/** The weeks of a mod, in the order the menus have them: the ones on its "weekList.txt", then the rest. */
	public static function weeksOf(place:String):Array<String>
	{
		var names:Array<String> = [];
		var from:String = weeksFolder(place);
		if(!FileSystem.exists(from)) return names;

		for (week in listFileOf(from))
			if(!names.contains(week) && FileSystem.exists('$from$week.json')) names.push(week);
		for (file in FileSystem.readDirectory(from))
			if(file.toLowerCase().endsWith('.json') && !names.contains(file.substr(0, file.length - 5))) names.push(file.substr(0, file.length - 5));
		return names;
	}

	static function listFileOf(from:String):Array<String>
	{
		if(!FileSystem.exists('${from}weekList.txt')) return [];
		return [for (line in File.getContent('${from}weekList.txt').split('\n')) if(line.trim().length > 0) line.trim()];
	}

	/** Puts the week before or after another one on the menus: what "weekList.txt" is for. Gives what went wrong. */
	public static function moveOnList(by:Int):String
	{
		if(folder == null) return 'Only the weeks of a mod can be put in order';
		var names:Array<String> = weeksOf(place);
		var at:Int = names.indexOf(name);
		if(at < 0) return 'Save the week first';
		if(at + by < 0 || at + by >= names.length) return 'It is already the ${by < 0 ? "first" : "last"} one';

		names.remove(name);
		names.insert(at + by, name);
		// (what the file has and isn't here now stays on it)
		for (other in listFileOf(folder)) if(!names.contains(other)) names.push(other);
		return CoolUtil.saveFilesTogether([{path: '${folder}weekList.txt', text: names.join('\n')}]);
	}

	// ---- opening

	/** The first week of a mod, or a new one if it has none. */
	public static function openPlace(where:String):String
	{
		var weeks:Array<String> = weeksOf(where);
		if(weeks.length > 0) return open(weeksFolder(where) + weeks[0] + '.json');
		startNew(where);
		return null;
	}

	public static function startNew(where:String):Void
	{
		place = where;
		folder = (where == THE_GAME) ? null : weeksFolder(where);
		openedPath = null;
		// (one the game has already would be hidden by the game's)
		var taken:Array<String> = weeksOf(where).concat(weeksOf(THE_GAME));
		var number:Int = 1;
		name = 'new-week';
		while(taken.contains(name)) name = 'new-week-${++number}';
		begin(WeekData.createWeekFile());
	}

	/** Gives what's wrong with the file, and the week that was open stays. */
	public static function open(path:String):String
	{
		path = path.replace('\\', '/');
		var here:String = Sys.getCwd().replace('\\', '/');
		if(path.startsWith(here)) path = path.substr(here.length);

		var data:Dynamic = null;
		try
		{
			var text:String = File.getContent(path);
			if(text.charCodeAt(0) == 0xFEFF) text = text.substr(1);
			// (the game reads them with TJSON, which takes comments and commas that aren't really allowed)
			try data = OrderedJson.parse(text) catch(e:Dynamic) data = tjson.TJSON.parse(text);
		}
		catch(e:Dynamic) return 'Could not read "$path": $e';
		if(data == null || !Reflect.isObject(data) || Std.isOfType(data, String) || !Std.isOfType(data.songs, Array)) return '"$path" is not a week';

		openedPath = path;
		name = haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(path));
		folder = haxe.io.Path.addTrailingSlash(haxe.io.Path.directory(path));
		place = '';
		if(folder == weeksFolder(THE_GAME))
		{
			place = THE_GAME;
			folder = null;
		}
		#if MODS_ALLOWED
		else for (mod in Mods.getModDirectories()) if(folder == weeksFolder(mod)) place = mod;
		#end
		begin(data);
		return null;
	}

	static function begin(data:Dynamic):Void
	{
		file = complete(data);
		if(openedPath == null) OrderedJson.ordered(file, ORDER);
		Mods.currentModDirectory = modFolder();
		history = [{name: name, data: OrderedJson.stringify(file, '\t')}];
		historyAt = savedAt = 0;
		changed = false;
	}

	public static function modFolder():String return (place == THE_GAME) ? '' : place;

	/** What a file made by hand may not have. */
	static function complete(data:Dynamic):Dynamic
	{
		WeekData.fillBlanks(data);
		for (field in ['weekBackground', 'storyName', 'weekName', 'difficulties'])
			if(Reflect.field(data, field) == null) Reflect.setField(data, field, '');
		for (field in ['startUnlocked', 'hiddenUntilUnlocked', 'hideStoryMode', 'hideFreeplay'])
			if(Reflect.field(data, field) == null) Reflect.setField(data, field, false);
		return data;
	}

	// ---- undoing: a step is the whole week

	public static function record():Void
	{
		changed = false;
		var data:String = OrderedJson.stringify(file, '\t');
		if(history[historyAt].name == name && history[historyAt].data == data) return;

		if(savedAt > historyAt) savedAt = -1;
		history.resize(historyAt + 1);
		history.push({name: name, data: data});
		if(history.length > MAX_HISTORY)
		{
			history.shift();
			if(savedAt > -1) savedAt--;
		}
		historyAt = history.length - 1;
	}

	public static function undo(redo:Bool):Bool
	{
		if(changed) record();
		var to:Int = historyAt + (redo ? 1 : -1);
		if(to < 0 || to >= history.length) return false;
		historyAt = to;
		name = history[to].name;
		file = OrderedJson.parse(history[to].data);
		return true;
	}

	// ---- saving

	public static inline function path():String return (folder != null) ? '$folder$name.json' : null;

	/** Why the name can't be a file's, null if it can. */
	public static function nameProblem():String
	{
		if(name.length < 1) return 'Write the name of the file of the week first (Week File)';
		return ~/[\/\\:*?"<>|]/.match(name) ? 'The name of the file cannot have any of these: / \\ : * ? " < > |' : null;
	}

	public static function text():String
	{
		if(changed) record();
		return OrderedJson.stringify(file, '\t');
	}

	/** Writes it where it goes, and gives what went wrong. */
	public static function write():String
	{
		var data:String = text();
		try if(!FileSystem.exists(folder)) FileSystem.createDirectory(folder) catch(e:Dynamic) return Std.string(e);
		var problem:String = CoolUtil.saveFilesTogether([{path: path(), text: data}]);
		if(problem == null) savedTo(path());
		return problem;
	}

	public static function savedTo(path:String):Void
	{
		var steps = history, at:Int = historyAt;
		if(path.replace('\\', '/') != openedPath && open(path) == null)
		{
			history = steps;
			historyAt = at;
			history[at] = {name: name, data: OrderedJson.stringify(file, '\t')};
		}
		savedAt = historyAt;
	}

	// ---- songs

	/**
	 * The songs of a text ("Bopeebo, Fresh") with the icons and colors they had on `before`: by their names, so adding one before the
	 * others or changing their order doesn't give them each other's. One with a new name takes the ones of the one it's in the place of.
	 */
	public static function songsFromText(text:String, before:Array<Dynamic>):Array<Dynamic>
	{
		var names:Array<String> = [for (part in text.split(',')) if(part.trim().length > 0) part.trim()];
		var left:Array<Dynamic> = before.copy();
		var songs:Array<Dynamic> = [];
		for (song in names)
		{
			var same:Dynamic = null;
			for (old in left) if(same == null && old[0] == song) same = old;
			if(same != null) left.remove(same);
			songs.push(same);
		}
		// (as many new names as songs that aren't there anymore: they were renamed)
		var renamed:Bool = (left.length > 0 && left.length >= songs.filter(function(song) return song == null).length);
		return [for (num => song in songs)
		{
			var made:Array<Dynamic> = (song != null) ? song : ((renamed && left.length > 0) ? left.shift() : ['', 'face', NEW_COLOR]);
			made = made.copy();
			made[0] = names[num];
			made[2] = (made[2]:Array<Dynamic>).copy();
			made;
		}];
	}

	// ---- what won't work

	/** What the menus or the songs of the week will miss. */
	public static function check():Array<String>
	{
		var found:Array<String> = [];
		var problem:String = nameProblem();
		if(problem != null) found.push(problem);

		// (the first one found is the one shown, and the game's are looked at before the mods')
		if(place != THE_GAME && weeksOf(THE_GAME).contains(name))
			found.push('The game has a "$name" too and shows that one instead: change Week File');
		else if(place != THE_GAME)
		{
			#if MODS_ALLOWED
			for (mod in Mods.parseList().enabled)
				if(mod != place && FileSystem.exists(weeksFolder(mod) + '$name.json'))
				{
					found.push('"$mod" has a "$name" too: only one of them is shown');
					break;
				}
			#end
		}

		if(file.songs.length < 1) found.push('It has no songs');
		if(!file.hideStoryMode)
		{
			if(!Paths.fileExists('images/storymenu/$name.png', IMAGE)) found.push('No title: images/storymenu/$name.png');
			if(file.weekBackground.length > 0 && !Paths.fileExists('images/menubackgrounds/menu_${file.weekBackground}.png', IMAGE))
				found.push('No background: images/menubackgrounds/menu_${file.weekBackground}.png');
			for (char in file.weekCharacters)
				if(char != null && char.length > 0 && !Paths.fileExists('images/menucharacters/$char.json', TEXT))
					found.push('No menu character: images/menucharacters/$char.json');
		}
		if(!file.startUnlocked && file.weekBefore.length > 0)
		{
			if(file.weekBefore == name) found.push('It waits for itself to be finished: it can never be unlocked');
			else if(!weeksOf(place).contains(file.weekBefore) && !weeksOf(THE_GAME).contains(file.weekBefore) && !weeksOf('').contains(file.weekBefore))
				found.push('It is unlocked by "${file.weekBefore}", a week that is not in this mod');
		}

		var difficulties:Array<String> = difficultyList();
		var seen:Array<String> = [];
		for (song in file.songs)
		{
			var key:String = Paths.formatToSongPath(song[0]);
			if(seen.contains(key)) found.push('${song[0]} is there twice');
			seen.push(key);
			var icon:String = song[1];
			if(!Paths.fileExists('images/icons/$icon.png', IMAGE) && !Paths.fileExists('images/icons/icon-$icon.png', IMAGE))
				found.push('${song[0]}: no icon "$icon"');
			// (a V-Slice or Codename Engine song has its charts somewhere else)
			if(Paths.fileExists('$key/charts', TEXT, false, 'songs') #if MODS_ALLOWED || backend.PolymodCompat.isPolymod(modFolder()) #end) continue;
			if(!Paths.fileExists('$key/Inst.ogg', SOUND, false, 'songs')) found.push('${song[0]}: no songs/$key/Inst.ogg');
			var missing:Array<String> = [];
			for (difficulty in difficulties)
			{
				var end:String = Paths.formatToSongPath(difficulty);
				end = (end == Paths.formatToSongPath(Difficulty.getDefault())) ? '' : '-$end';
				if(!Paths.fileExists('data/$key/$key$end.json', TEXT)) missing.push(difficulty);
			}
			if(missing.length > 0) found.push('${song[0]}: no chart for ${missing.join(", ")}');
		}
		return found;
	}

	public static function difficultyList():Array<String>
	{
		var list:Array<String> = [for (one in file.difficulties.split(',')) if(one.trim().length > 0) one.trim()];
		return (list.length > 0) ? list : Difficulty.defaultList.copy();
	}
}

/**
 * What the two screens of the editor have in common: the mod and week lists at the top, the buttons at the bottom, saving and undoing.
 */
class WeekEditorBase extends MusicBeatState implements PsychUIEventHandler.PsychUIEvent
{
	public static inline final NONE:String = '(none)';
	static inline final BUTTONS_Y:Float = 690;

	var UI_box:PsychUIBox;
	var placeDropDown:PsychUIDropDownMenu;
	var weekDropDown:PsychUIDropDownMenu;
	var saveButton:PsychUIButton;
	var outputTxt:FlxText;
	var outputTime:Float = 0;
	var fileDialog:FileDialogHandler = new FileDialogHandler();

	public function new(weekFile:WeekFile = null)
	{
		super();
		if(WeekEdit.goingOn && WeekEdit.file != null && weekFile == null)
		{
			WeekEdit.goingOn = false;
			return;
		}
		WeekEdit.goingOn = false;
		var mod:String = (Mods.currentModDirectory != null) ? Mods.currentModDirectory : '';
		if(!WeekEdit.places().contains(mod)) mod = ''; //(a V-Slice mod, which has levels)
		if(weekFile != null)
		{
			WeekEdit.startNew(mod);
			WeekEdit.file = weekFile;
			WeekData.fillBlanks(weekFile);
			WeekEdit.changed = true;
		}
		else if(WeekEdit.openPlace(mod) != null) WeekEdit.startNew(mod);
	}

	// (added last: the lists open over everything else)
	function addCommonUI(otherScreen:String, goThere:Void->Void):Void
	{
		add(fileDialog);
		var x:Float = 415;
		function button(label:String, click:Void->Void, color:FlxColor = FlxColor.TRANSPARENT):PsychUIButton
		{
			var made:PsychUIButton = new PsychUIButton(x, BUTTONS_Y, label, click);
			if(color != FlxColor.TRANSPARENT)
			{
				made.normalStyle.bgColor = color;
				made.normalStyle.textColor = FlxColor.WHITE;
			}
			add(made);
			x += 90;
			return made;
		}
		button('New Week', function() ifNotLost(function()
		{
			WeekEdit.startNew(WeekEdit.place == WeekEdit.THE_GAME ? '' : WeekEdit.place);
			weekOpened();
		}));
		button('Open File...', loadWeek);
		saveButton = button('Save', function() saveWeek(), FlxColor.GREEN);
		button('Save As...', saveWeekAs);
		button(otherScreen, function()
		{
			if(WeekEdit.changed) WeekEdit.record();
			WeekEdit.goingOn = true;
			goThere();
		});

		outputTxt = new FlxText(300, 658, 680, '', 16);
		outputTxt.setFormat(Paths.font('vcr.ttf'), 16, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		outputTxt.alpha = 0;
		add(outputTxt);

		add(new FlxText(10, 21, 40, 'Mod:'));
		add(new FlxText(250, 21, 40, 'Week:'));
		weekDropDown = new PsychUIDropDownMenu(288, 18, [''], function(_, week:String)
			ifNotLost(function() opened(WeekEdit.open(WeekEdit.weeksFolder(WeekEdit.place) + '$week.json')), showWhere), 140);
		placeDropDown = new PsychUIDropDownMenu(42, 18, WeekEdit.places(), function(_, place:String)
			ifNotLost(function() opened(WeekEdit.openPlace(place == WeekEdit.MODS_FOLDER ? '' : place)), showWhere), 180);
		add(new PsychUIButton(458, 18, 'Up', function() moveOnList(-1), 40));
		add(new PsychUIButton(503, 18, 'Down', function() moveOnList(1), 45));
		add(weekDropDown);
		add(placeDropDown);
		showWhere();
	}

	function showWhere():Void
	{
		weekDropDown.list = WeekEdit.weeksOf(WeekEdit.place);
		weekDropDown.selectedLabel = (WeekEdit.openedPath != null) ? haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(WeekEdit.openedPath)) : null;
		placeDropDown.selectedLabel = (WeekEdit.place.length > 0) ? WeekEdit.place : WeekEdit.MODS_FOLDER;
		#if DISCORD_ALLOWED
		DiscordClient.changePresence("Week Editor", "Editing: " + WeekEdit.name);
		#end
	}

	function moveOnList(by:Int):Void
	{
		var problem:String = WeekEdit.moveOnList(by);
		showWhere();
		if(problem != null) showOutput(problem, true);
		else
		{
			var names:Array<String> = WeekEdit.weeksOf(WeekEdit.place);
			showOutput('Now number ${names.indexOf(WeekEdit.name) + 1} of ${names.length} (weekList.txt saved)');
		}
	}

	function opened(problem:String):Void
	{
		if(problem != null)
		{
			showWhere();
			showOutput(problem, true);
		}
		else weekOpened();
	}

	// Another week, or the same one as it was before (undoing): the screens show it
	function weekOpened():Void showWhere();

	// Something takes away what's being edited: asks first if it wasn't saved
	function ifNotLost(action:Void->Void, ?stay:Void->Void):Void
	{
		if(!WeekEdit.unsaved) action();
		else openSubState(new Prompt("There's unsaved progress,\nare you sure you want to lose it?", action, stay, 'Continue'));
	}

	public function loadWeek():Void
	{
		if(!fileDialog.completed) return;
		ifNotLost(function() fileDialog.open(null, 'Open a week', null, function() opened(WeekEdit.open(fileDialog.path)), null,
			function() showOutput('Could not open the file', true)));
	}

	public function saveWeek(replace:Bool = false):Void
	{
		if(!fileDialog.completed) return;
		var problem:String = WeekEdit.nameProblem();
		if(problem != null)
		{
			showOutput(problem, true);
			return;
		}
		if(WeekEdit.folder == null)
		{
			saveWeekAs();
			return;
		}

		var before:String = WeekEdit.openedPath;
		if(!replace && WeekEdit.path() != before && FileSystem.exists(WeekEdit.path()))
		{
			openSubState(new Prompt('There already is a "${WeekEdit.name}" week,\nreplace it with this one?', function() saveWeek(true), null, 'Replace'));
			return;
		}
		problem = WeekEdit.write();
		if(problem != null)
		{
			showOutput('Error on saving the week: $problem', true);
			return;
		}
		showWhere();
		showOutput('Saved to ${WeekEdit.openedPath}' + ((before != null && before != WeekEdit.openedPath) ? '\n($before is still there)' : ''));
	}

	public function saveWeekAs():Void
	{
		if(!fileDialog.completed) return;
		fileDialog.save('${WeekEdit.name}.json', WeekEdit.text(), function()
		{
			var path:String = fileDialog.path;
			// (the window lets a name be written without it, and the game wouldn't find the week)
			if(!path.toLowerCase().endsWith('.json') && !FileSystem.exists('$path.json'))
			{
				FileSystem.rename(path, '$path.json');
				path += '.json';
			}
			WeekEdit.savedTo(path);
			weekOpened();
			showOutput('Saved to ${WeekEdit.openedPath}');
		}, null, function() showOutput('Error on saving the week', true));
	}

	function showOutput(text:String, isError:Bool = false):Void
	{
		outputTxt.text = text;
		outputTxt.y = 676 - outputTxt.height;
		outputTxt.color = isError ? 0xFFFF7080 : FlxColor.WHITE;
		outputTime = 5;
		FlxG.sound.play(Paths.sound(isError ? 'cancelMenu' : 'scrollMenu'), 0.4);
	}

	public function UIEvent(id:String, sender:Dynamic) {}

	override function update(elapsed:Float)
	{
		var typing:Bool = (PsychUIInputText.focusOn != null);
		ClientPrefs.toggleVolumeKeys(!typing);
		// (what's being written or held is one step to undo, once it's done)
		if(WeekEdit.changed && !typing && !FlxG.mouse.pressed) WeekEdit.record();
		saveButton.label = (WeekEdit.changed || WeekEdit.unsaved) ? 'Save *' : 'Save';
		if(outputTime > 0) outputTime -= elapsed;
		outputTxt.alpha = FlxMath.bound(outputTime, 0, 1);

		if(!typing)
		{
			if(FlxG.keys.pressed.CONTROL)
			{
				if(FlxG.keys.justPressed.S)
				{
					if(FlxG.keys.pressed.SHIFT) saveWeekAs();
					else saveWeek();
				}
				else if(FlxG.keys.justPressed.Z || FlxG.keys.justPressed.Y)
				{
					var redo:Bool = FlxG.keys.justPressed.Y;
					if(WeekEdit.undo(redo))
					{
						weekOpened();
						showOutput(redo ? 'Redone' : 'Undone');
					}
					else showOutput(redo ? 'Nothing to redo' : 'Nothing to undo', true);
				}
			}
			else if(FlxG.keys.justPressed.ESCAPE)
			{
				if(!WeekEdit.unsaved)
				{
					MusicBeatState.switchState(new MasterEditorMenu());
					FlxG.sound.playMusic(Paths.music('freakyMenu'));
				}
				else openSubState(new ExitConfirmationPrompt());
			}
		}
		super.update(elapsed);
	}
}

/** The week as Story Mode shows it. */
class WeekEditorState extends WeekEditorBase
{
	var txtWeekTitle:FlxText;
	var bgSprite:FlxSprite;
	var lock:FlxSprite;
	var txtTracklist:FlxText;
	var txtDifficulties:FlxText;
	var grpWeekCharacters:FlxTypedGroup<MenuCharacter>;
	var weekThing:MenuItem;
	var missingFileText:FlxText;

	override function create()
	{
		add(new states.editors.content.EditorMusic(1, 10));
		txtWeekTitle = new FlxText(FlxG.width * 0.7, 10, 0, "", 32);
		txtWeekTitle.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, RIGHT);
		txtWeekTitle.alpha = 0.7;

		var bgYellow:FlxSprite = new FlxSprite(0, 56).makeGraphic(FlxG.width, 386, 0xFFF9CF51);
		bgSprite = new FlxSprite(0, 56);
		bgSprite.antialiasing = ClientPrefs.data.antialiasing;

		weekThing = new MenuItem(0, 480, '', false);
		add(weekThing);

		lock = new FlxSprite();
		lock.frames = Paths.getSparrowAtlas('campaign_menu_UI_assets');
		lock.animation.addByPrefix('lock', 'lock');
		lock.animation.play('lock');
		lock.antialiasing = ClientPrefs.data.antialiasing;
		add(lock);

		missingFileText = new FlxText(340, 500, 520, "");
		missingFileText.setFormat(Paths.font("vcr.ttf"), 20, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		missingFileText.borderSize = 2;
		add(missingFileText);

		txtDifficulties = new FlxText(340, 600, 520, "");
		txtDifficulties.setFormat(Paths.font("vcr.ttf"), 20, FlxColor.GRAY, CENTER);
		add(txtDifficulties);

		grpWeekCharacters = new FlxTypedGroup<MenuCharacter>();
		for (char in 0...3)
		{
			var weekCharacterThing:MenuCharacter = new MenuCharacter((FlxG.width * 0.25) * (1 + char) - 150, '');
			weekCharacterThing.y += 70;
			grpWeekCharacters.add(weekCharacterThing);
		}

		add(bgYellow);
		add(bgSprite);
		add(grpWeekCharacters);

		var tracksSprite:FlxSprite = new FlxSprite(FlxG.width * 0.07, bgSprite.y + 435).loadGraphic(Paths.image('Menu_Tracks'));
		tracksSprite.antialiasing = ClientPrefs.data.antialiasing;
		add(tracksSprite);

		txtTracklist = new FlxText(FlxG.width * 0.05, tracksSprite.y + 60, 0, "", 32);
		txtTracklist.alignment = CENTER;
		txtTracklist.font = Paths.font("vcr.ttf");
		txtTracklist.color = 0xFFe55777;
		add(txtTracklist);
		add(txtWeekTitle);

		// (over the black part: the characters and the background are seen whole)
		UI_box = new PsychUIBox(FlxG.width - 375, 447, 370, 268, ['Week', 'Other', 'Check']);
		UI_box.scrollFactor.set();
		add(UI_box);
		addWeekUI();
		addOtherUI();
		checkText = new FlxText(10, 8, 350, '', 8);
		UI_box.getTab('Check').menu.add(checkText);
		addCommonUI('Freeplay...', function() MusicBeatState.switchState(new WeekEditorFreeplayState()));

		weekOpened();
		FlxG.mouse.visible = true;
		states.editors.content.ChartEditorStyle.styleEditor(this); //(the editors' look)
		super.create();
	}

	var songsInputText:PsychUIInputText;
	var displayNameInputText:PsychUIInputText;
	var weekNameInputText:PsychUIInputText;
	var weekFileInputText:PsychUIInputText;
	var characterDropDowns:Array<PsychUIDropDownMenu> = [];
	var backgroundDropDown:PsychUIDropDownMenu;
	var hideCheckbox:PsychUICheckBox;
	var hideFreeplayCheckbox:PsychUICheckBox;

	function addWeekUI()
	{
		var tab_group = UI_box.getTab('Week').menu;
		function label(over:FlxSprite, text:String) tab_group.add(new FlxText(over.x - tab_group.x, over.y - tab_group.y - 15, 0, text));

		for (num in 0...3)
			characterDropDowns.push(new PsychUIDropDownMenu(10 + 118 * num, 22, [''], function(_, char:String)
			{
				WeekEdit.file.weekCharacters[num] = (char == WeekEditorBase.NONE) ? '' : char;
				WeekEdit.changed = true;
				updateText();
			}, 90));
		backgroundDropDown = new PsychUIDropDownMenu(10, 62, [''], function(_, name:String)
		{
			WeekEdit.file.weekBackground = (name == WeekEditorBase.NONE) ? '' : name;
			WeekEdit.changed = true;
			reloadBG();
		}, 150);
		weekFileInputText = new PsychUIInputText(195, 62, 165, '', 8);
		songsInputText = new PsychUIInputText(10, 102, 350, '', 8);
		displayNameInputText = new PsychUIInputText(10, 142, 350, '', 8);
		weekNameInputText = new PsychUIInputText(10, 182, 350, '', 8);

		hideCheckbox = new PsychUICheckBox(10, 212, "Hide from Story Mode", 130, function()
		{
			WeekEdit.file.hideStoryMode = hideCheckbox.checked;
			WeekEdit.changed = true;
		});
		hideFreeplayCheckbox = new PsychUICheckBox(195, 212, "Hide from Freeplay", 130, function()
		{
			WeekEdit.file.hideFreeplay = hideFreeplayCheckbox.checked;
			WeekEdit.changed = true;
		});

		label(songsInputText, 'Songs (separated by commas):');
		label(characterDropDowns[0], 'Opponent:');
		label(characterDropDowns[1], 'Boyfriend:');
		label(characterDropDowns[2], 'Girlfriend:');
		label(backgroundDropDown, 'Background:');
		label(weekFileInputText, 'Week File (and its title\'s picture):');
		label(displayNameInputText, 'Display Name (top right corner):');
		label(weekNameInputText, 'Week Name (for the Reset Score menu):');

		for (field in [songsInputText, displayNameInputText, weekNameInputText, weekFileInputText]) tab_group.add(field);
		tab_group.add(hideCheckbox);
		tab_group.add(hideFreeplayCheckbox);
		tab_group.add(backgroundDropDown);
		for (field in characterDropDowns) tab_group.add(field);
	}

	var weekBeforeDropDown:PsychUIDropDownMenu;
	var difficultiesInputText:PsychUIInputText;
	var lockedCheckbox:PsychUICheckBox;
	var hiddenUntilUnlockCheckbox:PsychUICheckBox;

	function addOtherUI()
	{
		var tab_group = UI_box.getTab('Other').menu;

		lockedCheckbox = new PsychUICheckBox(10, 12, "Week starts Locked", 130, function()
		{
			WeekEdit.file.startUnlocked = !lockedCheckbox.checked;
			WeekEdit.changed = true;
			showLock();
		});
		hiddenUntilUnlockCheckbox = new PsychUICheckBox(195, 12, "Hidden until Unlocked", 130, function()
		{
			WeekEdit.file.hiddenUntilUnlocked = hiddenUntilUnlockCheckbox.checked;
			WeekEdit.changed = true;
		});
		weekBeforeDropDown = new PsychUIDropDownMenu(10, 57, [''], function(_, week:String)
		{
			WeekEdit.file.weekBefore = (week == WeekEditorBase.NONE) ? '' : week;
			WeekEdit.changed = true;
		}, 200);
		difficultiesInputText = new PsychUIInputText(10, 102, 350, '', 8);

		tab_group.add(new FlxText(10, 42, 0, 'Unlocked by finishing the week:'));
		tab_group.add(new FlxText(10, 87, 0, 'Difficulties (separated by commas):'));
		tab_group.add(new FlxText(10, 124, 350, 'Empty: Easy, Normal, Hard'));
		tab_group.add(difficultiesInputText);
		tab_group.add(hiddenUntilUnlockCheckbox);
		tab_group.add(lockedCheckbox);
		tab_group.add(weekBeforeDropDown);
	}

	function showLock():Void
	{
		lock.visible = lockedCheckbox.checked;
		lock.setPosition(weekThing.visible ? weekThing.x + weekThing.width + 10 : 820, weekThing.y);
		hiddenUntilUnlockCheckbox.alpha = lockedCheckbox.checked ? 1 : 0.4;
	}

	// The files of a folder of images, the mod's and the game's, by the names a week has for them
	static function filesOf(folder:String, start:String, end:String):Array<String>
	{
		var names:Array<String> = [];
		var folders:Array<String> = [Paths.getSharedPath('images/$folder/')];
		#if MODS_ALLOWED
		folders.unshift(Paths.mods('images/$folder/'));
		if(WeekEdit.modFolder().length > 0) folders.unshift(Paths.mods('${WeekEdit.modFolder()}/images/$folder/'));
		#end
		for (path in folders)
			if(FileSystem.exists(path))
				for (file in FileSystem.readDirectory(path))
				{
					if(!file.startsWith(start) || !file.endsWith(end)) continue;
					var name:String = file.substring(start.length, file.length - end.length);
					if(!names.contains(name)) names.push(name);
				}
		return names;
	}

	// (what the week says is on the list even if it isn't one of the options, so it's seen and kept)
	static function fill(dropDown:PsychUIDropDownMenu, options:Array<String>, picked:String):Void
	{
		options = [WeekEditorBase.NONE].concat(options);
		if(picked == null || picked.length < 1) picked = WeekEditorBase.NONE;
		if(!options.contains(picked)) options.insert(1, picked);
		dropDown.list = options;
		dropDown.selectedLabel = picked;
	}

	override function weekOpened():Void
	{
		super.weekOpened();
		var file:WeekFile = WeekEdit.file;
		songsBefore = null;
		songsInputText.text = [for (song in file.songs) song[0]].join(', ');
		displayNameInputText.text = file.storyName;
		weekNameInputText.text = file.weekName;
		weekFileInputText.text = WeekEdit.name;
		difficultiesInputText.text = file.difficulties;

		var characters:Array<String> = filesOf('menucharacters', '', '.json');
		for (num => dropDown in characterDropDowns) fill(dropDown, characters, file.weekCharacters[num]);
		fill(backgroundDropDown, filesOf('menubackgrounds', 'menu_', '.png'), file.weekBackground);
		var weeks:Array<String> = WeekEdit.weeksOf(WeekEdit.place);
		for (week in WeekEdit.weeksOf(WeekEdit.THE_GAME)) if(!weeks.contains(week)) weeks.push(week);
		weeks.remove(WeekEdit.name);
		fill(weekBeforeDropDown, weeks, file.weekBefore);

		hideCheckbox.checked = file.hideStoryMode;
		hideFreeplayCheckbox.checked = file.hideFreeplay;
		lockedCheckbox.checked = !file.startUnlocked;
		hiddenUntilUnlockCheckbox.checked = file.hiddenUntilUnlocked;

		// (a character of the same name can be another mod's)
		for (char in grpWeekCharacters) char.character = null;
		reloadBG();
		reloadWeekThing();
		updateText();
		checkedFor = null;
	}

	function updateText()
	{
		for (i => char in grpWeekCharacters.members) char.changeCharacter(WeekEdit.file.weekCharacters[i]);

		txtTracklist.text = [for (song in WeekEdit.file.songs) song[0]].join('\n').toUpperCase();
		txtTracklist.screenCenter(X);
		txtTracklist.x -= FlxG.width * 0.35;

		txtWeekTitle.text = WeekEdit.file.storyName.toUpperCase();
		txtWeekTitle.x = FlxG.width - (txtWeekTitle.width + 10);

		txtDifficulties.text = WeekEdit.difficultyList().join('  /  ').toUpperCase();
	}

	function reloadBG()
	{
		var assetName:String = 'menubackgrounds/menu_' + WeekEdit.file.weekBackground;
		bgSprite.visible = (WeekEdit.file.weekBackground.length > 0 && Paths.fileExists('images/$assetName.png', IMAGE));
		if(bgSprite.visible) bgSprite.loadGraphic(Paths.image(assetName));
	}

	function reloadWeekThing()
	{
		var assetName:String = 'storymenu/' + WeekEdit.name;
		weekThing.visible = (WeekEdit.name.length > 0 && Paths.fileExists('images/$assetName.png', IMAGE));
		missingFileText.visible = !weekThing.visible;
		if(weekThing.visible)
		{
			weekThing.loadGraphic(Paths.image(assetName));
			weekThing.screenCenter(X);
		}
		else missingFileText.text = 'No picture for its title:\nimages/storymenu/${WeekEdit.name}.png';
		showLock();
	}

	var songsBefore:Array<Dynamic> = null; //(as they were when the field was picked: their icons aren't lost while it's being written)
	override function UIEvent(id:String, sender:Dynamic)
	{
		if(id != PsychUIInputText.CHANGE_EVENT) return;

		if(sender == weekFileInputText)
		{
			WeekEdit.name = weekFileInputText.text.trim();
			reloadWeekThing();
		}
		else if(sender == displayNameInputText) WeekEdit.file.storyName = displayNameInputText.text.trim();
		else if(sender == weekNameInputText) WeekEdit.file.weekName = weekNameInputText.text.trim();
		else if(sender == difficultiesInputText) WeekEdit.file.difficulties = difficultiesInputText.text.trim();
		else if(sender == songsInputText)
		{
			if(songsBefore == null) songsBefore = WeekEdit.file.songs;
			WeekEdit.file.songs = WeekEdit.songsFromText(songsInputText.text, songsBefore);
		}
		else return;
		WeekEdit.changed = true;
		updateText();
	}

	var checkText:FlxText;
	var checkedFor:String = null;
	override function update(elapsed:Float)
	{
		if(songsBefore != null && PsychUIInputText.focusOn != songsInputText) songsBefore = null;
		super.update(elapsed);

		if(UI_box.selectedName == 'Check')
		{
			var now:String = WeekEdit.name + WeekEdit.text();
			if(now == checkedFor) return;
			checkedFor = now;
			var found:Array<String> = WeekEdit.check();
			if(found.length > 20) found = found.slice(0, 20).concat(['and ${found.length - 20} more']);
			checkText.text = (found.length < 1) ? 'Everything the week needs was found.' : '- ' + found.join('\n- ');
			checkText.color = (found.length < 1) ? 0xFF8FD8A0 : 0xFFFFC27A;
		}
	}
}

/** The songs of the week as Freeplay shows them. */
class WeekEditorFreeplayState extends WeekEditorBase
{
	var bg:FlxSprite;
	private var grpSongs:FlxTypedGroup<Alphabet>;
	private var iconArray:Array<HealthIcon> = [];
	var grpIcons:FlxTypedGroup<HealthIcon>;

	var curSelected = 0;

	override function create()
	{
		add(new states.editors.content.EditorMusic(1, 10));
		bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		add(bg);

		grpSongs = new FlxTypedGroup<Alphabet>();
		add(grpSongs);
		grpIcons = new FlxTypedGroup<HealthIcon>();
		add(grpIcons);

		for (bar in [[0, 56], [682, 38]])
		{
			var black:FlxSprite = new FlxSprite(0, bar[0]).makeGraphic(FlxG.width, bar[1], FlxColor.BLACK);
			black.alpha = 0.6;
			add(black);
		}

		UI_box = new PsychUIBox(FlxG.width - 275, 390, 265, 280, ['Song']);
		UI_box.scrollFactor.set();
		addSongUI();
		add(UI_box);
		addCommonUI('Story Mode...', function() MusicBeatState.switchState(new WeekEditorState()));

		weekOpened();
		FlxG.mouse.visible = true;
		states.editors.content.ChartEditorStyle.styleEditor(this); //(the editors' look)
		super.create();
	}

	var nameInputText:PsychUIInputText;
	var iconInputText:PsychUIInputText;
	var bgColorStepperR:PsychUINumericStepper;
	var bgColorStepperG:PsychUINumericStepper;
	var bgColorStepperB:PsychUINumericStepper;
	var hideFreeplayCheckbox:PsychUICheckBox;

	function addSongUI()
	{
		var tab_group = UI_box.getTab('Song').menu;

		nameInputText = new PsychUIInputText(10, 25, 245, '', 8);
		iconInputText = new PsychUIInputText(10, 65, 120, '', 8);
		bgColorStepperR = new PsychUINumericStepper(10, 105, 20, 255, 0, 255, 0);
		bgColorStepperG = new PsychUINumericStepper(85, 105, 20, 255, 0, 255, 0);
		bgColorStepperB = new PsychUINumericStepper(160, 105, 20, 255, 0, 255, 0);

		hideFreeplayCheckbox = new PsychUICheckBox(10, 225, "Hide Week from Freeplay", 180, function()
		{
			WeekEdit.file.hideFreeplay = hideFreeplayCheckbox.checked;
			WeekEdit.changed = true;
		});

		tab_group.add(new FlxText(10, 8, 0, 'Song:'));
		tab_group.add(new FlxText(10, 48, 0, 'Icon:'));
		tab_group.add(new FlxText(10, 88, 0, 'Background Color R/G/B:'));
		tab_group.add(nameInputText);
		tab_group.add(iconInputText);
		tab_group.add(new PsychUIButton(145, 64, 'Color from Icon', colorFromIcon, 110));
		tab_group.add(bgColorStepperR);
		tab_group.add(bgColorStepperG);
		tab_group.add(bgColorStepperB);
		tab_group.add(new PsychUIButton(10, 130, "Copy Color", function() if(hasSong()) Clipboard.text = colorOf(curSelected).join(','), 118));
		tab_group.add(new PsychUIButton(137, 130, "Paste Color", function() pasteColor(Clipboard.text), 118));

		var remove:PsychUIButton = new PsychUIButton(137, 165, 'Remove Song', removeSong, 118);
		remove.normalStyle.bgColor = FlxColor.RED;
		remove.normalStyle.textColor = FlxColor.WHITE;
		tab_group.add(new PsychUIButton(10, 165, 'Add Song', addSong, 118));
		tab_group.add(remove);
		tab_group.add(new PsychUIButton(10, 193, 'Move Up', function() moveSong(-1), 118));
		tab_group.add(new PsychUIButton(137, 193, 'Move Down', function() moveSong(1), 118));
		tab_group.add(hideFreeplayCheckbox);
	}

	inline function hasSong():Bool return curSelected < WeekEdit.file.songs.length;
	inline function colorOf(num:Int):Array<Dynamic> return WeekEdit.file.songs[num][2];

	override function weekOpened():Void
	{
		super.weekOpened();
		hideFreeplayCheckbox.checked = WeekEdit.file.hideFreeplay;
		reloadSongs();
	}

	function reloadSongs():Void
	{
		for (item in grpSongs.members.copy()) item.destroy();
		for (icon in iconArray) icon.destroy();
		grpSongs.clear();
		grpIcons.clear();
		iconArray = [];

		for (i => song in WeekEdit.file.songs)
		{
			var songText:Alphabet = new Alphabet(90, 320, song[0], true);
			songText.isMenuItem = true;
			grpSongs.add(songText);
			fitSong(songText);

			var icon:HealthIcon = new HealthIcon(song[1]);
			icon.sprTracker = songText;
			iconArray.push(icon);
			grpIcons.add(icon);
		}
		curSelected = Std.int(FlxMath.bound(curSelected, 0, Math.max(0, WeekEdit.file.songs.length - 1)));
		changeSelection();
		for (item in grpSongs) item.snapToPosition();
	}

	// (the box is to its right, with the icon before it)
	function fitSong(songText:Alphabet):Void
	{
		songText.scaleX = 1;
		songText.scaleX = Math.min(1, 700 / Math.max(1, songText.width));
	}

	public function addSong():Void
	{
		var at:Int = hasSong() ? curSelected + 1 : 0;
		var color:Array<Dynamic> = hasSong() ? colorOf(curSelected).copy() : cast WeekEdit.NEW_COLOR.copy();
		WeekEdit.file.songs.insert(at, ['New Song', hasSong() ? WeekEdit.file.songs[curSelected][1] : 'face', color]);
		curSelected = at;
		WeekEdit.changed = true;
		reloadSongs();
	}

	public function removeSong():Void
	{
		if(!hasSong()) return;
		WeekEdit.file.songs.splice(curSelected, 1);
		WeekEdit.changed = true;
		reloadSongs();
	}

	public function moveSong(by:Int):Void
	{
		var songs:Array<Dynamic> = WeekEdit.file.songs;
		if(!hasSong() || curSelected + by < 0 || curSelected + by >= songs.length) return;
		var song:Dynamic = songs[curSelected];
		songs.splice(curSelected, 1);
		curSelected += by;
		songs.insert(curSelected, song);
		WeekEdit.changed = true;
		reloadSongs();
	}

	function colorFromIcon():Void
	{
		if(!hasSong()) return;
		var color:FlxColor = FlxColor.fromInt(CoolUtil.dominantColor(iconArray[curSelected]));
		setColor(color.red, color.green, color.blue);
	}

	// "146,113,253", what "Copy Color" gives, or a "#9271FD"
	public function pasteColor(text:String):Void
	{
		if(text == null || !hasSong()) return;
		text = text.trim();
		if(~/^(#|0x)?[0-9a-fA-F]{6}$/.match(text))
		{
			var color:FlxColor = CoolUtil.colorFromString(text);
			setColor(color.red, color.green, color.blue);
			return;
		}
		var parts:Array<Null<Int>> = [for (part in text.split(',')) Std.parseInt(part.trim())];
		if(parts.length < 3 || parts.slice(0, 3).contains(null)) showOutput('What was copied is not a color', true);
		else setColor(parts[0], parts[1], parts[2]);
	}

	function setColor(r:Int, g:Int, b:Int):Void
	{
		bgColorStepperR.value = r;
		bgColorStepperG.value = g;
		bgColorStepperB.value = b;
		updateBG();
	}

	override function UIEvent(id:String, sender:Dynamic)
	{
		if(!hasSong()) return;
		var song:Array<Dynamic> = WeekEdit.file.songs[curSelected];
		if(id == PsychUIInputText.CHANGE_EVENT)
		{
			if(sender == iconInputText)
			{
				song[1] = iconInputText.text.trim();
				iconArray[curSelected].changeIcon(song[1]);
				WeekEdit.changed = true;
			}
			else if(sender == nameInputText)
			{
				// (the songs are written with commas between them on the other screen)
				song[0] = nameInputText.text.replace(',', '').trim();
				grpSongs.members[curSelected].text = song[0];
				fitSong(grpSongs.members[curSelected]);
				changeAlpha();
				WeekEdit.changed = true;
			}
		}
		else if(id == PsychUINumericStepper.CHANGE_EVENT && (sender == bgColorStepperR || sender == bgColorStepperG || sender == bgColorStepperB))
			updateBG();
	}

	function updateBG()
	{
		var color:Array<Dynamic> = colorOf(curSelected);
		for (num => stepper in [bgColorStepperR, bgColorStepperG, bgColorStepperB])
			if(color[num] != Math.round(stepper.value))
			{
				color[num] = Math.round(stepper.value);
				WeekEdit.changed = true;
			}
		bg.color = FlxColor.fromRGB(color[0], color[1], color[2]);
	}

	function changeAlpha():Void
	{
		for (num => item in grpSongs.members)
		{
			item.targetY = num - curSelected;
			item.alpha = iconArray[num].alpha = (num == curSelected) ? 1 : 0.6;
		}
	}

	function changeSelection(change:Int = 0)
	{
		if(!hasSong())
		{
			nameInputText.text = iconInputText.text = '';
			bg.color = FlxColor.WHITE;
			return;
		}
		if(change != 0) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		curSelected = FlxMath.wrap(curSelected + change, 0, WeekEdit.file.songs.length - 1);
		changeAlpha();
		nameInputText.text = WeekEdit.file.songs[curSelected][0];
		iconInputText.text = WeekEdit.file.songs[curSelected][1];

		var colors:Array<Dynamic> = colorOf(curSelected);
		bgColorStepperR.value = Math.round(colors[0]);
		bgColorStepperG.value = Math.round(colors[1]);
		bgColorStepperB.value = Math.round(colors[2]);
		bg.color = FlxColor.fromRGB(Math.round(colors[0]), Math.round(colors[1]), Math.round(colors[2]));
	}

	override function update(elapsed:Float)
	{
		var typing:Bool = (PsychUIInputText.focusOn != null);
		super.update(elapsed);
		if(typing || PsychUIInputText.focusOn != null || subState != null) return;

		if(FlxG.keys.justPressed.PAGEUP) moveSong(-1);
		else if(FlxG.keys.justPressed.PAGEDOWN) moveSong(1);
		else if(controls.UI_UP_P || FlxG.mouse.wheel > 0) changeSelection(-1);
		else if(controls.UI_DOWN_P || FlxG.mouse.wheel < 0) changeSelection(1);
		else if(FlxG.mouse.justPressed && FlxG.mouse.y > 56 && FlxG.mouse.y < 682 && !FlxG.mouse.overlaps(UI_box.bg))
		{
			for (num => item in grpSongs.members)
				if(num != curSelected && (FlxG.mouse.overlaps(item) || FlxG.mouse.overlaps(iconArray[num])))
				{
					changeSelection(num - curSelected);
					break;
				}
		}
	}
}
