package backend;

#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Where V-Slice 0.9 keeps each kind of file, next to where 0.8 did.
 *
 * 0.9 moved everything: a song's chart, metadata, audio, scripts and art are all in "gameplay/songs/<id>/", a character's data,
 * images, icon and script in "gameplay/characters/<id>/", and `Paths.image('x')` is "assets/x.png", with no "images" folder.
 * The 0.9 base game still reads mods made the old way (its `funkin.modding.compat.Paths` and `RegistryData`), and so does the engine.
 *
 * The engine asks for files by their 0.8 place ("data/characters/hex.json", "images/gameplay/characters/hex/hex.png" for a 0.9
 * script's `Paths.image('gameplay/characters/hex/hex')`): `newKeys()` gives where a 0.9 mod has that file. Mods made for 0.9 also ask
 * for the base game's files by their new place ("gameplay/notestyles/funkin/popup/sick"), and the engine has those where 0.8 had
 * them: `baseFile()` finds them, with the table made out of 0.9's list of moved files (see art/build_vslice09_paths.hxml).
 */
class VSliceLayout
{
	/**
	 * The 0.8 folder of each kind of data, the 0.9 one, and if every entry has a folder of its own there
	 * ("gameplay/characters/bf/bf.json") or is a file of the folder ("ui/story-mode/levels/week1.json"). From the registries of 0.9.
	 */
	public static final DATA_FOLDERS:Array<DataFolder> = [
		{old: 'data/characters', now: 'gameplay/characters', nested: true},
		{old: 'data/stages', now: 'gameplay/stages', nested: true},
		{old: 'data/notestyles', now: 'gameplay/notestyles', nested: true},
		{old: 'data/players', now: 'gameplay/playable-characters', nested: true},
		{old: 'data/dialogue/conversations', now: 'gameplay/dialogue/conversations', nested: true},
		{old: 'data/dialogue/boxes', now: 'gameplay/dialogue/boxes', nested: true},
		{old: 'data/dialogue/speakers', now: 'gameplay/dialogue/speakers', nested: true},
		{old: 'data/ui/freeplay/styles', now: 'ui/freeplay/styles', nested: true},
		{old: 'data/levels', now: 'ui/story-mode/levels', nested: false},
		{old: 'data/ui/freeplay/albums', now: 'ui/freeplay/albums', nested: false},
		{old: 'data/stickerpacks', now: 'ui/loading/stickers/stickerpacks', nested: false}
	];

	/** The folder of the songs on 0.9: chart, metadata, audio and the rest of each song in "gameplay/songs/<id>/". */
	public static inline final SONGS:String = 'gameplay/songs';

	// The folders a file of the engine is asked for by ("images/thing.png"), which 0.9 doesn't have: its files go from "assets/" on
	static final MEDIA_FOLDERS:Array<String> = ['images/', 'sounds/', 'music/', 'data/', 'shaders/', 'videos/', 'fonts/'];

	/**
	 * The places a file asked for by its 0.8 path can be on a mod made for 0.9, the best first. Empty when there's none.
	 *
	 * "data/characters/hex.json" is "gameplay/characters/hex/hex.json", "data/songs/lan/lan-chart.json" and "songs/lan/Inst.ogg" are
	 * in "gameplay/songs/lan/", "images/icons/icon-hex.png" is in the character's folder, and the rest of "images/x" (what a 0.9 script's
	 * `Paths.image('x')` becomes) is "x".
	 */
	public static function newKeys(key:String):Array<String>
	{
		var keys:Array<String> = [];
		if(key == null || key.length < 1) return keys;
		key = key.replace('\\', '/');

		for (folder in DATA_FOLDERS)
		{
			if(!key.startsWith(folder.old + '/')) continue;
			var rest:String = key.substr(folder.old.length + 1);
			if(folder.nested && rest.indexOf('/') < 0 && rest.toLowerCase().endsWith('.json'))
			{
				var id:String = rest.substr(0, rest.length - '.json'.length);
				keys.push('${folder.now}/$id/$rest');
			}
			else keys.push('${folder.now}/$rest');
			return keys;
		}

		if(key.startsWith('data/songs/')) keys.push(SONGS + '/' + key.substr('data/songs/'.length));
		else if(key.startsWith('songs/')) keys.push(SONGS + '/' + key.substr('songs/'.length));
		else if(key.startsWith('images/icons/icon-'))
		{
			// "images/icons/icon-hex.png" (and its ".xml", when it's animated) is "gameplay/characters/hex/icon-hex.png"
			var file:String = key.substr('images/icons/'.length);
			var dot:Int = file.lastIndexOf('.');
			var id:String = file.substring('icon-'.length, (dot > -1) ? dot : file.length);
			if(id.length > 0 && id.indexOf('/') < 0) keys.push('gameplay/characters/$id/$file');
		}

		for (folder in MEDIA_FOLDERS)
		{
			if(!key.startsWith(folder)) continue;
			var rest:String = key.substr(folder.length);
			if(rest.length > 0 && !keys.contains(rest)) keys.push(rest);
			break;
		}

		// a file of the base game a 0.9 mod puts in its place on 0.9 ("data/introText.txt" is "ui/title/intro-text.txt"), from the
		// table of the base game's files turned around
		var moved:Array<String> = baseKeysOf(key);
		if(moved != null) for (newKey in moved) if(!keys.contains(newKey)) keys.push(newKey);
		return keys;
	}

	static var reversed:Map<String, Array<String>> = null;

	/**
	 * The 0.9 places of a file of the base game asked for by its 0.8 place ("images/gfDanceTitle.png" or "shared/images/..."), null
	 * when it didn't move (see `baseFile()`).
	 */
	public static function baseKeysOf(key:String):Array<String>
	{
		if(reversed == null)
		{
			if(table == null) table = readTable();
			reversed = [];
			for (newKey => engineFile in table)
			{
				var old:String = engineFile.startsWith('assets/') ? engineFile.substr('assets/'.length) : engineFile;
				if(old.startsWith('vslice/')) old = old.substr('vslice/'.length);
				if(old.startsWith('shared/')) old = old.substr('shared/'.length);
				old = old.toLowerCase();
				if(!reversed.exists(old)) reversed.set(old, []);
				reversed.get(old).push(newKey);
			}
		}
		key = key.toLowerCase();
		if(key.startsWith('shared/')) key = key.substr('shared/'.length);
		return reversed.get(key);
	}

	/**
	 * The ids of a kind of data in a folder of a mod (its root or one of its libraries), on both layouts, 0.9's first like its
	 * `RegistryData.listEntryIds()` does. `old` is the 0.8 folder: "data/characters".
	 */
	public static function listIds(root:String, old:String):Array<String>
	{
		var ids:Array<String> = [];
		#if sys
		root = haxe.io.Path.addTrailingSlash(root);
		var folder:DataFolder = dataFolder(old);
		if(folder != null)
		{
			var path:String = root + folder.now;
			if(FileSystem.exists(path) && FileSystem.isDirectory(path))
			{
				for (entry in FileSystem.readDirectory(path))
				{
					var id:String = null;
					if(folder.nested)
					{
						// (an entry is a folder with a file named like it: the others are the art of the ones that have one)
						if(FileSystem.exists('$path/$entry/$entry.json') && !FileSystem.isDirectory('$path/$entry/$entry.json')) id = entry;
					}
					else if(entry.toLowerCase().endsWith('.json')) id = entry.substr(0, entry.length - 5);
					if(id != null && !ids.contains(id)) ids.push(id);
				}
			}
		}

		var path:String = root + old;
		if(FileSystem.exists(path) && FileSystem.isDirectory(path))
			for (file in FileSystem.readDirectory(path))
			{
				if(!file.toLowerCase().endsWith('.json')) continue;
				var id:String = file.substr(0, file.length - 5);
				// (0.9 leaves the atlas files of the folders out of the list)
				if(id == 'Animation' || id.startsWith('spritemap')) continue;
				if(!ids.contains(id)) ids.push(id);
			}
		#end
		return ids;
	}

	/**
	 * The song folders of a mod's folder, with where each one's data is: "gameplay/songs/<id>/" on 0.9, "data/songs/<id>/" on 0.8
	 * (whose audio is in "songs/<id>/"). 0.9's first, a song on both is the 0.9 one.
	 */
	public static function songFolders(root:String):Array<{id:String, folder:String}>
	{
		var found:Array<{id:String, folder:String}> = [];
		#if sys
		root = haxe.io.Path.addTrailingSlash(root);
		var seen:Array<String> = [];
		for (parent in [SONGS, 'data/songs'])
		{
			var path:String = root + parent + '/';
			if(!FileSystem.exists(path) || !FileSystem.isDirectory(path)) continue;
			for (id in FileSystem.readDirectory(path))
			{
				var lower:String = id.toLowerCase();
				if(seen.contains(lower) || !FileSystem.isDirectory(path + id)) continue;
				seen.push(lower);
				found.push({id: id, folder: path + id + '/'});
			}
		}
		#end
		return found;
	}

	/**
	 * The entries of a 0.9 data folder whose entries have a folder of their own: the folders with a file named like them
	 * ("gameplay/dialogue/speakers/senpai/senpai.json").
	 */
	public static function nestedIds(folder:String):Array<String>
	{
		var ids:Array<String> = [];
		#if sys
		folder = haxe.io.Path.addTrailingSlash(folder);
		if(!FileSystem.exists(folder) || !FileSystem.isDirectory(folder)) return ids;
		for (entry in FileSystem.readDirectory(folder))
			if(FileSystem.exists('$folder$entry/$entry.json') && !ids.contains(entry)) ids.push(entry);
		#end
		return ids;
	}

	/** If a mod's folder has songs, on either layout. */
	public static function hasSongs(root:String):Bool
	{
		#if sys
		root = haxe.io.Path.addTrailingSlash(root);
		return FileSystem.exists(root + SONGS) || FileSystem.exists(root + 'data/songs');
		#else
		return false;
		#end
	}

	public static function dataFolder(old:String):DataFolder
	{
		for (folder in DATA_FOLDERS) if(folder.old == old) return folder;
		return null;
	}

	// ------------------------------------------------------------------------------------------
	// Images named in a data file
	// ------------------------------------------------------------------------------------------

	/**
	 * The image a data file names, which since 0.9 can be told from the folder of the data itself: the "stalker" of
	 * "gameplay/characters/stalker/stalker.json" is "gameplay/characters/stalker/stalker", and "../shared/x" goes up one folder
	 * (V-Slice's `Paths.formatRelative()`). As it's written when that's a file, like V-Slice, and when neither is.
	 *
	 * @param file 		What the data says, "library:" and all.
	 * @param folder 	The 0.9 folder of the data ("gameplay/characters/stalker").
	 * @param atlas 	If it's a texture atlas (a folder with an "Animation.json") instead of a picture.
	 */
	public static function relative(file:String, folder:String, atlas:Bool = false):String
	{
		var name:String = VSliceConvert.stripLibrary(file);
		if(name.length < 1 || name.startsWith('#') || imageThere(name, atlas)) return name;

		var rest:String = name;
		while(rest.startsWith('../'))
		{
			rest = rest.substr(3);
			var up:Int = folder.lastIndexOf('/');
			folder = (up > -1) ? folder.substr(0, up) : '';
		}
		var near:String = (folder.length > 0) ? '$folder/$rest' : rest;
		return imageThere(near, atlas) ? near : name;
	}

	static function imageThere(image:String, atlas:Bool):Bool
	{
		var path:String = atlas ? Paths.getPath('images/$image/Animation.json', TEXT) : Paths.getPath('images/$image.png', IMAGE);
		#if sys
		if(FileSystem.exists(path)) return true;
		#end
		return openfl.utils.Assets.exists(path);
	}

	// ------------------------------------------------------------------------------------------
	// The base game's files asked for by their 0.9 place
	// ------------------------------------------------------------------------------------------

	/** The table of the base game's files: their 0.9 place ("gameplay/notestyles/funkin/popup/sick.png") and the engine's file of it. */
	public static inline final TABLE:String = 'assets/compat/vslice-0.9-paths.txt';

	static var table:Map<String, String> = null;

	/**
	 * The engine's file of a base game file asked for by its 0.9 place, which is where 0.8 had it ("gameplay/characters/bf/bf.png"
	 * is "assets/shared/images/characters/BOYFRIEND.png"). Null when the base game has no such file, or the engine doesn't have it.
	 * Takes the key the engine looks for as well ("images/gameplay/...", see `newKeys()`).
	 */
	public static function baseFile(key:String):String
	{
		if(key == null) return null;
		if(table == null) table = readTable();
		var path:String = table.get(key.replace('\\', '/'));
		if(path == null)
			for (newKey in newKeys(key))
			{
				path = table.get(newKey);
				if(path != null) break;
			}
		return path;
	}

	/**
	 * The base game's files inside of a folder by its 0.9 place ("ui/freeplay/dj/bf/cartoons/"), by their 0.9 places too, the ones
	 * inside of its folders as well when `nested`.
	 */
	public static function baseFilesIn(folder:String, nested:Bool = false):Array<String>
	{
		var files:Array<String> = [];
		if(folder == null) return files;
		if(table == null) table = readTable();
		folder = haxe.io.Path.addTrailingSlash(folder.replace('\\', '/'));
		for (key in table.keys())
			if(key.startsWith(folder) && (nested || key.indexOf('/', folder.length) < 0)) files.push(key);
		files.sort(function(a, b) return a < b ? -1 : (a > b ? 1 : 0));
		return files;
	}

	static function readTable():Map<String, String>
	{
		var read:Map<String, String> = [];
		#if sys
		var path:String = MobileStorage.realPath(TABLE);
		if(!FileSystem.exists(path)) return read;
		for (line in File.getContent(path).split('\n'))
		{
			var tab:Int = line.indexOf('\t');
			if(tab < 1) continue;
			read.set(line.substr(0, tab), line.substr(tab + 1).trim());
		}
		#end
		return read;
	}
}

typedef DataFolder =
{
	var old:String;
	var now:String;
	var nested:Bool;
}
