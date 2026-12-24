package backend;

import lime.utils.Assets;
import openfl.utils.Assets as OpenFlAssets;
import haxe.Json;

typedef WeekFile =
{
	// JSON variables
	var songs:Array<Dynamic>;
	var weekCharacters:Array<String>;
	var weekBackground:String;
	var weekBefore:String;
	var storyName:String;
	var weekName:String;
	var startUnlocked:Bool;
	var hiddenUntilUnlocked:Bool;
	var hideStoryMode:Bool;
	var hideFreeplay:Bool;
	var difficulties:String;

	// (weeks made out of a V-Slice level: its file and id, for Story Mode to show it like V-Slice does)
	@:optional var vsliceLevel:Dynamic;
	@:optional var vsliceLevelId:String;
	@:optional var vsliceSongLevel:String; //(on the week Freeplay gives each V-Slice song: the id of the level the song is from)
}

class WeekData {
	public static var weeksLoaded:Map<String, WeekData> = new Map<String, WeekData>();
	public static var weeksList:Array<String> = [];
	public var folder:String = '';

	// JSON variables
	public var songs:Array<Dynamic>;
	public var weekCharacters:Array<String>;
	public var weekBackground:String;
	public var weekBefore:String;
	public var storyName:String;
	public var weekName:String;
	public var startUnlocked:Bool;
	public var hiddenUntilUnlocked:Bool;
	public var hideStoryMode:Bool;
	public var hideFreeplay:Bool;
	public var difficulties:String;

	/**
	 * The V-Slice level the week was made out of (its file as it's written, and its id), null for the others.
	 */
	public var vsliceLevel:Dynamic = null;
	public var vsliceLevelId:String = null;
	public var vsliceSongLevel:String = null;

	public var fileName:String;

	public static function createWeekFile():WeekFile {
		var weekFile:WeekFile = {
			songs: [["Bopeebo", "face", [146, 113, 253]], ["Fresh", "face", [146, 113, 253]], ["Dad Battle", "face", [146, 113, 253]]],
			#if BASE_GAME_FILES
			weekCharacters: ['dad', 'bf', 'gf'],
			#else
			weekCharacters: ['bf', 'bf', 'gf'],
			#end
			weekBackground: 'stage',
			weekBefore: 'tutorial',
			storyName: 'Your New Week',
			weekName: 'Custom Week',
			startUnlocked: true,
			hiddenUntilUnlocked: false,
			hideStoryMode: false,
			hideFreeplay: false,
			difficulties: ''
		};
		return weekFile;
	}

	// HELP: Is there any way to convert a WeekFile to WeekData without having to put all variables there manually? I'm kind of a noob in haxe lmao
	public function new(weekFile:WeekFile, fileName:String) {
		// here ya go - MiguelItsOut
		for (field in Reflect.fields(weekFile))
			if(Reflect.fields(this).contains(field)) // Reflect.hasField() won't fucking work :/
				Reflect.setProperty(this, field, Reflect.getProperty(weekFile, field));

		this.fileName = fileName;
	}

	public static function reloadWeekFiles(isStoryMode:Null<Bool> = false)
	{
		var weekProfileLast:Float = haxe.Timer.stamp();

		function profileWeeks(label:String):Void
		{
			var now:Float = haxe.Timer.stamp();

			trace('[Vortex Weeks] $label: ${Std.int((now - weekProfileLast) * 1000)}ms');

			weekProfileLast = now;
		}

		weeksList = [];
		weeksLoaded.clear();
		#if MODS_ALLOWED
		var directories:Array<String> = [Paths.mods(), Paths.getSharedPath()];
		var originalLength:Int = directories.length;

		for (mod in Mods.parseList().enabled)
			directories.push(Paths.mods(mod + '/'));
		#else
		var directories:Array<String> = [Paths.getSharedPath()];
		var originalLength:Int = directories.length;
		#end

		var sexList:Array<String> = CoolUtil.coolTextFile(Paths.getSharedPath('weeks/weekList.txt'));
		for (i in 0...sexList.length) {
			for (j in 0...directories.length) {
				var fileToCheck:String = directories[j] + 'weeks/' + sexList[i] + '.json';
				if(!weeksLoaded.exists(sexList[i])) {
					var week:WeekFile = getWeekFile(fileToCheck);
					if(week != null) {
						var weekFile:WeekData = new WeekData(week, sexList[i]);

						#if MODS_ALLOWED
						if(j >= originalLength) {
							weekFile.folder = directories[j].substring(Paths.mods().length, directories[j].length-1);
						}
						#end

						if(weekFile != null && (isStoryMode == null || (isStoryMode && !weekFile.hideStoryMode) || (!isStoryMode && !weekFile.hideFreeplay))) {
							weeksLoaded.set(sexList[i], weekFile);
							weeksList.push(sexList[i]);
						}
					}
				}
			}
		}

		#if MODS_ALLOWED
		// Polymod (V-Slice) content doesn't have week files, its weeks come from the levels and songs it has,
		// and the songs shown depend on the player picked on Character Select
		PlayableCharacters.clearCache();
		PolymodCompat.clearCache(true); //(what didn't change on the files is kept)

		// The base game's own comes first: the Erect remixes, the Pico mixes and the weeks Psych's format doesn't have
		addPolymodWeeks(PolymodCompat.BASE_MOD, isStoryMode);

		for (i in 0...directories.length) {
			var directory:String = directories[i] + 'weeks/';
			if(FileSystem.exists(directory)) {
				var listOfWeeks:Array<String> = CoolUtil.coolTextFile(directory + 'weekList.txt');
				for (daWeek in listOfWeeks)
				{
					var path:String = directory + daWeek + '.json';
					if(FileSystem.exists(path))
					{
						addWeek(daWeek, path, directories[i], i, originalLength, isStoryMode);
					}
				}

				for (file in FileSystem.readDirectory(directory))
				{
					var path = haxe.io.Path.join([directory, file]);
					if (!FileSystem.isDirectory(path) && file.endsWith('.json'))
					{
						addWeek(file.substr(0, file.length - 5), path, directories[i], i, originalLength, isStoryMode);
					}
				}
			}
		}

		for (mod in Mods.parseList().enabled)
			addPolymodWeeks(mod, isStoryMode);
		PolymodCompat.stampLater();
		#end
	}

	#if MODS_ALLOWED
	static function addPolymodWeeks(mod:String, isStoryMode:Null<Bool>):Void
	{
		for (week in PolymodCompat.getWeeks(mod))
		{
			if(weeksLoaded.exists(week.name)) continue;

			var weekFile:WeekData = new WeekData(week.file, week.name);
			weekFile.folder = mod;
			if(isStoryMode == null || (isStoryMode && !weekFile.hideStoryMode) || (!isStoryMode && !weekFile.hideFreeplay))
			{
				weeksLoaded.set(week.name, weekFile);
				weeksList.push(week.name);
			}
		}
	}
	#end

	private static function addWeek(weekToCheck:String, path:String, directory:String, i:Int, originalLength:Int, isStoryMode:Null<Bool>)
	{
		if(!weeksLoaded.exists(weekToCheck))
		{
			var week:WeekFile = getWeekFile(path);
			if(week != null)
			{
				var weekFile:WeekData = new WeekData(week, weekToCheck);
				if(i >= originalLength)
				{
					#if MODS_ALLOWED
					weekFile.folder = directory.substring(Paths.mods().length, directory.length-1);
					#end
				}
				if(isStoryMode == null || (isStoryMode && !weekFile.hideStoryMode) || (!isStoryMode && !weekFile.hideFreeplay))
				{
					weeksLoaded.set(weekToCheck, weekFile);
					weeksList.push(weekToCheck);
				}
			}
		}
	}

	private static function getWeekFile(path:String):WeekFile {
		var rawJson:String = null;
		#if MODS_ALLOWED
		if(FileSystem.exists(path)) {
			rawJson = File.getContent(path);
		}
		#else
		if(OpenFlAssets.exists(path)) {
			rawJson = Assets.getText(path);
		}
		#end

		if(rawJson != null && rawJson.length > 0) {
			// (a file with a mistake in it leaves its week out, instead of every menu that reads the weeks)
			try
			{
				var week:Dynamic = tjson.TJSON.parse(rawJson);
				if(week != null && Std.isOfType(week.songs, Array)) return cast fillBlanks(week);
				trace('"$path" is not a week');
			}
			catch(e:Dynamic) trace('Could not read the week "$path": $e');
		}
		return null;
	}

	/**
	 * What the menus need of a week that its file may not have: they stopped working for every week when one had a song with no color
	 * or was locked with no `weekBefore`.
	 */
	public static function fillBlanks(week:Dynamic):Dynamic
	{
		var songs:Array<Dynamic> = week.songs;
		week.songs = [for (song in songs) if(Std.isOfType(song, Array) && song[0] != null) song];
		for (song in (week.songs:Array<Dynamic>))
		{
			song[0] = Std.string(song[0]);
			if(song[1] == null) song[1] = 'face';
			if(!Std.isOfType(song[2], Array) || song[2].length < 3) song[2] = [146, 113, 253];
		}
		if(!Std.isOfType(week.weekCharacters, Array)) week.weekCharacters = [];
		while(week.weekCharacters.length < 3) week.weekCharacters.push('');
		if(week.weekBefore == null) week.weekBefore = '';
		return week;
	}

	//   FUNCTIONS YOU WILL PROBABLY NEVER NEED TO USE

	//To use on PlayState.hx or Highscore stuff
	public static function getWeekFileName():String {
		return weeksList[PlayState.storyWeek];
	}

	//Used on LoadingState, nothing really too relevant
	public static function getCurrentWeek():WeekData {
		return weeksLoaded.get(weeksList[PlayState.storyWeek]);
	}

	public static function setDirectoryFromWeek(?data:WeekData = null) {
		Mods.currentModDirectory = '';
		if(data != null && data.folder != null && data.folder.length > 0) {
			Mods.currentModDirectory = data.folder;
		}
	}
}
