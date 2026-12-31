package backend;

import openfl.utils.Assets;

import haxe.Json;

typedef ModsList = {
	enabled:Array<String>,
	disabled:Array<String>,
	all:Array<String>
};

class Mods
{
	static public var currentModDirectory:String = '';
	public static final ignoreModFolders:Array<String> = [
		'characters',
		'custom_events',
		'custom_notetypes',
		'data',
		'songs',
		'music',
		'sounds',
		'shaders',
		'videos',
		'images',
		'stages',
		'weeks',
		'fonts',
		'scripts',
		'achievements'
	];

	private static var globalMods:Array<String> = [];

	inline public static function getGlobalMods()
		return globalMods;

	inline public static function pushGlobalMods() // prob a better way to do this but idc
	{
		globalMods = [];
		#if sys MobileStorage.forgetFolders(); #end
		for(mod in parseList().enabled)
		{
			var pack:Dynamic = getPack(mod);
			if(pack != null && pack.runsGlobally) globalMods.push(mod);
		}
		return globalMods;
	}

	inline public static function getModDirectories():Array<String>
	{
		var list:Array<String> = [];
		#if MODS_ALLOWED
		var modsFolder:String = Paths.mods();
		if(FileSystem.exists(modsFolder)) {
			for (folder in FileSystem.readDirectory(modsFolder))
			{
				var path = haxe.io.Path.join([modsFolder, folder]);
				// (not the hidden ones, like the other player's skin of an online match, see backend.OnlineSkin)
				if (FileSystem.isDirectory(path) && !ignoreModFolders.contains(folder.toLowerCase()) && !folder.startsWith('.') && !list.contains(folder))
					list.push(folder);
			}
		}
		#end
		return list;
	}
	
	inline public static function mergeAllTextsNamed(path:String, ?defaultDirectory:String = null, allowDuplicates:Bool = false)
	{
		if(defaultDirectory == null) defaultDirectory = Paths.getSharedPath();
		defaultDirectory = defaultDirectory.trim();
		if(!defaultDirectory.endsWith('/')) defaultDirectory += '/';
		if(!defaultDirectory.startsWith('assets/')) defaultDirectory = 'assets/$defaultDirectory';

		var mergedList:Array<String> = [];
		var paths:Array<String> = directoriesWithFile(defaultDirectory, path);

		var defaultPath:String = defaultDirectory + path;
		if(paths.contains(defaultPath))
		{
			paths.remove(defaultPath);
			paths.insert(0, defaultPath);
		}

		for (file in paths)
		{
			var list:Array<String> = CoolUtil.coolTextFile(file);
			for (value in list)
				if((allowDuplicates || !mergedList.contains(value)) && value.length > 0)
					mergedList.push(value);
		}

		#if MODS_ALLOWED
		// the lines V-Slice mods add to the file, which they keep on their "_append" folder
		for (value in PolymodMerge.getAppendedLines(path))
			if(allowDuplicates || !mergedList.contains(value))
				mergedList.push(value);
		#end
		return mergedList;
	}

	inline public static function directoriesWithFile(path:String, fileToFind:String, mods:Bool = true)
	{
		var foldersToCheck:Array<String> = [];
		//Main folder
		if(FileSystem.exists(path + fileToFind))
			foldersToCheck.push(path + fileToFind);

		// Week folder
		if(Paths.currentLevel != null && Paths.currentLevel != path)
		{
			var pth:String = Paths.getFolderPath(fileToFind, Paths.currentLevel);
			if(!foldersToCheck.contains(pth) && FileSystem.exists(pth))
				foldersToCheck.push(pth);
		}

		#if MODS_ALLOWED
		if(mods)
		{
			// Global mods first
			for(mod in Mods.getGlobalMods())
			{
				var folder:String = Paths.mods(mod + '/' + fileToFind);
				if(FileSystem.exists(folder) && !foldersToCheck.contains(folder)) foldersToCheck.push(folder);
			}

			// Then "PsychEngine/mods/" main folder
			var folder:String = Paths.mods(fileToFind);
			if(FileSystem.exists(folder) && !foldersToCheck.contains(folder)) foldersToCheck.push(Paths.mods(fileToFind));

			// And lastly, the loaded mod's folder
			if(Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0)
			{
				var folder:String = Paths.mods(Mods.currentModDirectory + '/' + fileToFind);
				if(FileSystem.exists(folder) && !foldersToCheck.contains(folder)) foldersToCheck.push(folder);
			}
		}
		#end
		return foldersToCheck;
	}

	public static function getPack(?folder:String = null):Dynamic
	{
		#if MODS_ALLOWED
		if(folder == null) folder = Mods.currentModDirectory;

		var path = Paths.mods(folder + '/pack.json');
		if(FileSystem.exists(path)) {
			try {
				#if sys
				var rawJson:String = File.getContent(path);
				#else
				var rawJson:String = Assets.getText(path);
				#end
				if(rawJson != null && rawJson.length > 0) return tjson.TJSON.parse(rawJson);
			} catch(e:Dynamic) {
				trace('Invalid mod metadata: $path | $e');
			}
		}
		return PolymodCompat.getPack(folder); // V-Slice mods have a "_polymod_meta.json" instead
		#end
		return null;
	}

	public static var updatedOnState:Bool = false;
	inline public static function parseList():ModsList {
		if(!updatedOnState) updateModList();
		var list:ModsList = {enabled: [], disabled: [], all: []};

		#if MODS_ALLOWED
		try {
			for (mod in CoolUtil.listFromString(readList()))
			{
				//trace('Mod: $mod');
				if(mod.trim().length < 1) continue;

				var dat = mod.split("|");
				list.all.push(dat[0]);
				if (dat[1] == "1")
					list.enabled.push(dat[0]);
				else
					list.disabled.push(dat[0]);
			}
		} catch(e) {
			trace(e);
		}
		#end
		return list;
	}
	
	// The list, when it couldn't be written to the file (one that can only be read, a folder with no permission): the game didn't open
	static var unsavedList:String = null;

	/** What's in modsList.txt, '' with none. */
	public static function readList():String
	{
		#if MODS_ALLOWED
		if(unsavedList != null) return unsavedList;
		if(!FileSystem.exists('modsList.txt')) return '';
		var text:String = File.getContent('modsList.txt');
		// (Windows' Notepad can leave a mark at the start of the file: the first mod was taken for one that isn't there, and it went
		// to the end of the list, turned on)
		return (text.length > 0 && text.charCodeAt(0) == 0xFEFF) ? text.substr(1) : text;
		#else
		return '';
		#end
	}

	/** Writes modsList.txt. If it can't be, false, and the game goes on with that list until it's closed. */
	public static function saveList(text:String):Bool
	{
		#if MODS_ALLOWED
		try
		{
			File.saveContent('modsList.txt', text);
			unsavedList = null;
			return true;
		}
		catch(e:Dynamic) trace('Could not save modsList.txt: $e');
		unsavedList = text;
		#end
		return false;
	}

	private static function updateModList()
	{
		#if MODS_ALLOWED
		PolymodCompat.refresh(true);

		// Find all that are already ordered
		var list:Array<Array<Dynamic>> = [];
		var added:Array<String> = [];
		var previous:String = null;
		var folders:Array<String> = getModDirectories();
		try {
			previous = readList();
			for (mod in CoolUtil.listFromString(previous))
			{
				var dat:Array<String> = mod.split("|");
				var folder:String = dat[0];
				// (a folder that only changed from "mymod" to "MyMod" is the same one: it was on the list twice)
				if(!folders.contains(folder))
					for (real in folders)
						if(real.toLowerCase() == folder.toLowerCase())
						{
							folder = real;
							break;
						}
				if(folder.trim().length > 0 && FileSystem.exists(Paths.mods(folder)) && FileSystem.isDirectory(Paths.mods(folder)) && !added.contains(folder))
				{
					added.push(folder);
					list.push([folder, (dat[1] == "1")]);
				}
			}
		} catch(e) {
			trace(e);
		}
		
		// Scan for folders that aren't on modsList.txt yet
		for (folder in folders)
		{
			if(folder.trim().length > 0 && FileSystem.exists(Paths.mods(folder)) && FileSystem.isDirectory(Paths.mods(folder)) &&
			!ignoreModFolders.contains(folder.toLowerCase()) && !added.contains(folder))
			{
				added.push(folder);
				list.push([folder, true]); //i like it false by default. -bb //Well, i like it True! -Shadow Mario (2022)
				//Shadow Mario (2023): What the fuck was bb thinking
			}
		}

		// Now save file
		var fileStr:String = '';
		for (values in list)
		{
			if(fileStr.length > 0) fileStr += '\n';
			fileStr += values[0] + '|' + (values[1] ? '1' : '0');
		}

		// (a list that couldn't be read isn't written over)
		if(previous == null) unsavedList = fileStr;
		else if(fileStr != previous) saveList(fileStr);
		updatedOnState = true;
		//trace('Saved modsList.txt');
		#end
	}

	/**
	 * Goes back to the mod the menus are of (the first one of the list, unless the player chose another: see `menuMod()`).
	 */
	public static function loadTopMod()
		Mods.currentModDirectory = menuMod();

	public static inline final FIRST_MOD:String = 'First Mod';
	public static inline final NO_MOD:String = 'None';

	/**
	 * The folder of the mod whose menus are used, '' if it's none: the "Menus From" option. One that was turned off or deleted leaves
	 * them to the first of the list.
	 */
	public static function menuMod():String
	{
		#if MODS_ALLOWED
		var chosen:String = (ClientPrefs.data != null) ? ClientPrefs.data.menusFrom : FIRST_MOD;
		if(chosen == NO_MOD) return '';
		var list:Array<String> = Mods.parseList().enabled;
		if(chosen != null && chosen != FIRST_MOD && list.contains(chosen)) return chosen;
		if(list != null && list[0] != null) return list[0];
		#end
		return '';
	}

	/**
	 * If the player said whose menus they want, instead of leaving them to the first mod of the list.
	 */
	public static function menusChosen():Bool
	{
		#if MODS_ALLOWED
		var chosen:String = (ClientPrefs.data != null) ? ClientPrefs.data.menusFrom : FIRST_MOD;
		return chosen == NO_MOD || (chosen != null && chosen != FIRST_MOD && Mods.parseList().enabled.contains(chosen));
		#else
		return false;
		#end
	}

	// What a mod can change on the menus by being the one they're of
	static final MENU_FILES:Array<String> = ['states', 'images/mainmenu', 'images/menuBG.png', 'images/menuDesat.png', 'images/logoBumpin.png',
		'images/gfDanceTitle.png', 'images/gfDanceTitle.json', 'music/freakyMenu.ogg'];

	/**
	 * What the "Menus From" option can be: the mods that are on and have something for the menus.
	 */
	public static function menuChoices():Array<String>
	{
		var choices:Array<String> = [FIRST_MOD, NO_MOD];
		#if MODS_ALLOWED
		var chosen:String = ClientPrefs.data.menusFrom;
		for (mod in Mods.parseList().enabled)
		{
			if(choices.contains(mod)) continue;
			if(mod == chosen) choices.push(mod);
			else for (file in MENU_FILES)
			{
				if(!FileSystem.exists(Paths.mods(mod + '/' + file))) continue;
				choices.push(mod);
				break;
			}
			// (a V-Slice mod with a title screen, a main menu or a Freeplay of its own)
			#if HSCRIPT_ALLOWED
			if(!choices.contains(mod) && PolymodCompat.isPolymod(mod) && VSliceScripts.hasOwnMenus(mod)) choices.push(mod);
			#end
		}
		// (turned off for now: still what was chosen)
		if(!choices.contains(chosen))
		{
			if(FileSystem.exists(Paths.mods(chosen))) choices.push(chosen);
			else ClientPrefs.data.menusFrom = FIRST_MOD;
		}
		#end
		return choices;
	}
}