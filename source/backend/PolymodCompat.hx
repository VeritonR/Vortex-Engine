package backend;

#if MODS_ALLOWED
import haxe.Json;

import backend.PlayableCharacters;
import backend.Song;
import backend.StageData;
import backend.WeekData;

typedef VSliceVariation =
{
	var id:String; //"default", "erect", "pico"...
	var chartPath:String;
	var metadataPath:String;
	var metadata:Dynamic;
	var difficulties:Array<String>;
}

typedef VSliceSong =
{
	var id:String; //Name of the song's folder
	var name:String; //Name used by the menus, always turns into the folder name with Paths.formatToSongPath()
	var icon:String;
	var variations:Array<VSliceVariation>; //The default one is always the first
}

typedef PolymodWeek =
{
	var name:String;
	var file:WeekFile;
}

// (see PolymodCompat.dataStamps: "ready" once a thread got the dates of the files, ~0.1 ms each on Windows)
typedef DataStamps =
{
	var context:String;
	var files:Array<{path:String, exists:Bool, stamp:String}>;
	var ready:Bool;
}

typedef PolymodData =
{
	var songs:Map<String, VSliceSong>; //Key is the formatted folder name
	var weeks:Array<PolymodWeek>;
}

/**
 * Lets mods made for V-Slice (Polymod) be used from Psych's own "mods" folder.
 *
 * A mod folder counts as a Polymod one when it has a "_polymod_meta.json" file.
 * The data needed to play its songs is read here: charts, audio, stages and characters,
 * everything gets converted to Psych's formats on load by `VSliceConvert`. Its scripts (.hxc) are run by `VSliceScripts`.
 */
class PolymodCompat
{
	public static inline final META_FILE:String = '_polymod_meta.json';

	/**
	 * What the base game has that Psych's format doesn't (the Erect remixes, the Pico and Boyfriend mixes, the LE SSERAFIM week)
	 * comes with the engine in V-Slice's own format, and is played by this same class. It isn't a mod: it's inside of the game's assets,
	 * it's always on and the mods menu doesn't list it. `BASE_MOD` is the name it goes by wherever a mod's folder name would be:
	 * `Mods.currentModDirectory`, the `folder` of its weeks... `Paths.mods()` leads from that name to where it really is.
	 */
	public static inline final BASE_MOD:String = 'base_game_vslice';
	public static inline final BASE_FOLDER:String = 'assets/vslice';

	// Id of that content on its own "_polymod_meta.json". A mod folder with the same id is a copy of it, and is left alone
	static inline final BASE_ID:String = 'funkin-vslice-base';

	/**
	 * Name to show for a mod folder: the base game's own content has no folder there.
	 */
	public static function getDisplayName(mod:String):String
	{
		return (mod == BASE_MOD) ? 'Base game (V-Slice content)' : mod;
	}
	public static inline final ICON_FILE:String = '_polymod_icon.png';

	// Polymod mods mirror the base game's asset libraries: what isn't on the mod's root is inside one of these
	// ("videos" is one too: a mod's videos are in "videos/videos", the folder of the library and then the one every video is asked from)
	static final libraryFolders:Array<String> = ['shared', 'week1', 'week2', 'week3', 'week4', 'week5', 'week6', 'week7', 'weekend1', 'tutorial', 'sserafim', 'videos'];
	static final defaultColor:Array<Int> = [146, 113, 253];

	// Mod folder -> library folders found inside of it.
	// Always replaced as a whole, so the loading threads can read it at any time
	static var mods:Map<String, Array<String>> = null;
	// Only the generated base pack is fixed. Mods may create new files while running.
	static var baseLibraries:Map<String, Array<String>> = null;
	static var modIds:Map<String, String> = [];
	static var modNeeds:Map<String, Array<String>> = [];
	static var dataCache:Map<String, PolymodData> = [];

	/**
	 * What `getData()` read of each mod (its files and folders, with their dates and sizes) and what else it depended on, so that
	 * `clearCache(true)` keeps a mod's songs and weeks while none of that changed. Opening Freeplay read every V-Slice mod's metadata,
	 * levels and characters again each time (~0.25 s with ~45 mods on a computer), only to find what it had found before.
	 */
	static var dataStamps:Map<String, DataStamps> = [];
	static var noting:Array<{path:String, exists:Bool, stamp:String}> = null;
	static var baseWeekSongs:Array<String> = null;
	static var contextNow:String = null;

	/**
	 * Looks for the Polymod mods inside the mods folder again.
	 */
	public static function refresh(reuseBase:Bool = false):Void
	{
		var found:Map<String, Array<String>> = [];
		var ids:Map<String, String> = [];
		var needs:Map<String, Array<String>> = [];

		// the base game's own
		var basePath:String = BASE_FOLDER + '/';
		var hasBase:Bool = FileSystem.exists(basePath + META_FILE);
		if(hasBase) found.set(BASE_MOD, [for (library in libraryFolders) if(FileSystem.exists(basePath + library) && FileSystem.isDirectory(basePath + library)) library]);

		var modsFolder:String = Paths.mods();
		if(FileSystem.exists(modsFolder))
		{
			for (folder in FileSystem.readDirectory(modsFolder))
			{
				var path:String = modsFolder + folder + '/';
				if(!FileSystem.exists(path + META_FILE)) continue;

				// (a copy of the base game's content that was left on the mods folder would show every one of its songs twice)
				var dependencies:Array<String> = [];
				var id = readMetaId(path + META_FILE, dependencies);
				if(dependencies.length > 0) needs.set(folder, dependencies);
				if(hasBase && id == BASE_ID) continue;
				if(id != null) ids.set(folder, id);

				found.set(folder, [for (library in libraryFolders) if(FileSystem.exists(path + library) && FileSystem.isDirectory(path + library)) library]);
			}
		}
		// State changes still rescan external mods. Only the generated pack has a fixed layout.
		var previous = mods == null ? null : mods.get(BASE_MOD);
		var libraries = found.get(BASE_MOD);
		if(!reuseBase || baseLibraries == null || previous == null || libraries == null || previous.join('/') != libraries.join('/'))
			baseLibraries = indexBaseLibraries(libraries);
		mods = found;
		modIds = ids;
		modNeeds = needs;
		reskinsReady = false;
		PolymodMerge.clearCache();
		#if sys MobileStorage.forgetFolders(); #end
		#if HSCRIPT_ALLOWED funkin.data.song.SongRegistry.forgetFiles(); #end
	}

	// The id a mod gives itself on its "_polymod_meta.json". It's read as it is, not with parseFile(): that one also looks for what
	// other mods add to the file (PolymodMerge), which needs the list of mods refresh() is still making and would start it all over, forever
	static function readMetaId(path:String, dependencies:Array<String>):String
	{
		try
		{
			var raw:String = File.getContent(path);
			if(raw.fastCodeAt(0) == 0xFEFF) raw = raw.substr(1); //UTF-8 BOM

			var meta:Dynamic = null;
			try
			{
				meta = Json.parse(raw);
			}
			catch(e:Dynamic)
			{
				meta = tjson.TJSON.parse(raw);
			}
			if(meta == null) return null;
			for(field in ['dependencies', 'optionalDependencies'])
			{
				var entries:Dynamic = Reflect.field(meta, field);
				if(entries != null && Type.typeof(entries) == TObject)
					for(id in Reflect.fields(entries)) if(!dependencies.contains(id)) dependencies.push(id);
			}
			return (meta.id != null) ? Std.string(meta.id) : null;
		}
		catch(e:Dynamic) {}
		return null;
	}

	/** The id of a V-Slice mod, what other mods call it by: its folder's name when it says none. */
	public static function idOf(folder:String):String
	{
		if(mods == null) refresh();
		var id:String = modIds.get(folder);
		return (id != null) ? id : folder;
	}

	public static function folderForModId(id:String):String
	{
		if(mods == null) refresh();
		if(id == BASE_ID && mods.exists(BASE_MOD)) return BASE_MOD;
		for(folder in Mods.parseList().enabled)
			if(modIds.get(folder) == id) return folder;
		return null;
	}

	/**
	 * Forgets the songs and weeks that were read, so changes made to the files show up without restarting.
	 */
	public static function clearCache(keepUnchanged:Bool = false):Void
	{
		#if HSCRIPT_ALLOWED funkin.data.story.level.LevelRegistry.instance.clearCache(); #end
		contextNow = null;
		baseWeekSongs = null;
		if(!keepUnchanged)
		{
			baseLibraries = null; // Full lookup until the next refresh after a hot reload.
			reskinsReady = false;
			reskinnedBy = null;
		}
		var kept:Map<String, PolymodData> = [];
		if(keepUnchanged)
		{
			var context:String = dataContext();
			for (mod => data in dataCache)
				if(isUnchanged(mod, context))
					kept.set(mod, data);
		}
		for (mod in [for (key in dataStamps.keys()) key])
			if(!kept.exists(mod)) dataStamps.remove(mod);
		dataCache = kept;
		otherModFiles = [];
		chartFiles = [];
		PolymodMerge.clearCache();
		#if HSCRIPT_ALLOWED funkin.data.song.SongRegistry.forgetFiles(); #end
	}

	// What `findInOtherMods()` found for each mod and file ("" for nothing): looked for once, it's asked about over and over
	static var otherModFiles:Map<String, String> = [];

	/**
	 * A file of another enabled V-Slice mod, for a V-Slice mod's song that uses something only another mod has (Whitty's songs made
	 * for Spooky Mix's character, its character file and its images): on V-Slice the files of every enabled mod are there at once.
	 * Only after the song's own mod and the base game's. Null if no other one has it.
	 */
	public static function findInOtherMods(key:String):String
	{
		var mod:String = Mods.currentModDirectory;
		if(!isPolymod(mod) || key == null) return null;

		var cacheKey:String = mod + '|' + key;
		var cached:String = otherModFiles.get(cacheKey);
		if(cached != null) return (cached.length > 0) ? cached : null;

		var found:String = null;
		for (other in Mods.parseList().enabled)
		{
			if(other == mod || other == BASE_MOD || !isPolymod(other)) continue;
			found = findFile(other, key);
			if(found != null) break;
		}
		otherModFiles.set(cacheKey, (found != null) ? found : '');
		return found;
	}

	/**
	 * The other enabled V-Slice mod a character of the current mod's song comes from (see `findInOtherMods()`), null if it's the
	 * song's own mod's or the base game's.
	 */
	public static function characterModElsewhere(char:String):String
	{
		var mod:String = Mods.currentModDirectory;
		if(!isPolymod(mod) || char == null || char.length < 1) return null;
		var key:String = 'data/characters/$char.json';
		if(findFile(mod, key) != null || findFile(BASE_MOD, key) != null) return null;

		var path:String = findInOtherMods(key);
		if(path == null) return null;
		var owner:String = modOfPath(path);
		borrowFrom(owner);
		return owner;
	}

	public static function isPolymod(mod:String):Bool
	{
		if(mods == null) refresh();
		return mod != null && mod.length > 0 && mods.exists(mod);
	}

	// A missing HUD sprite otherwise probes every week for PNG, ASTC and DDS, again
	// for each layout. Index just the first component below the media folders and
	// the library roots. Keep library order and verify actual files on lookup.
	static function indexBaseLibraries(libraries:Array<String>):Map<String, Array<String>>
	{
		if(libraries == null) return null;
		var index:Map<String, Array<String>> = [];
		function remember(key:String, library:String):Void
		{
			key = key.toLowerCase();
			var list = index.get(key);
			if(list == null) index.set(key, [library]);
			else if(list[list.length - 1] != library) list.push(library);
		}
		try
		{
			for(library in libraries)
			{
				var root = '$BASE_FOLDER/$library';
				for(entry in FileSystem.readDirectory(root))
				{
					remember(entry, library);
					switch(entry.toLowerCase())
					{
						case 'images', 'sounds', 'music':
							for(child in FileSystem.readDirectory('$root/$entry')) remember('$entry/$child', library);
						default:
					}
				}
			}
		}
		catch(e:Dynamic) return null; // Use the full lookup if a directory could not be read.
		return index;
	}

	/**
	 * Looks for a file inside the mod's library folders, like "shared/images/characters/bf.png" for "images/characters/bf.png".
	 * Returns null if it's not there or if the mod isn't a Polymod one.
	 */
	public static function findInLibraries(mod:String, key:String):String
	{
		if(mods == null) refresh();

		var libraries:Array<String> = (mod != null) ? mods.get(mod) : null;
		var index = baseLibraries;
		if(mod == BASE_MOD && index != null && key.length > 0 && !key.startsWith('/') && !key.startsWith('.')
			&& !key.contains('\\') && !key.contains('//') && !key.contains('/.'))
		{
			var slash = key.indexOf('/');
			var prefix = (slash < 0 ? key : key.substr(0, slash)).toLowerCase();
			if(slash >= 0 && slash + 1 < key.length && (prefix == 'images' || prefix == 'sounds' || prefix == 'music'))
			{
				var end = key.indexOf('/', slash + 1);
				prefix = (end < 0 ? key : key.substr(0, end)).toLowerCase();
			}
			libraries = index.get(prefix);
		}
		if(libraries == null) return null;

		// The library of the stage being played comes first, like on V-Slice: more than one can have a file with the same name
		// ("erect/bg.png" is on the libraries of two weeks). There it's only that one and "shared", here the others are looked at too
		var level:String = Paths.currentLevel;
		var looked:String = null;
		if(level != null && libraries.contains(level))
		{
			var path:String = Paths.mods('$mod/$level/$key');
			if(MobileStorage.exists(path)) return path;
			looked = level;
		}

		for (library in libraries)
		{
			if(library == looked) continue; //(only the one that was already looked at: a stage of "shared" used to leave "shared" out here)

			var path:String = Paths.mods('$mod/$library/$key');
			if(MobileStorage.exists(path)) return path;
		}
		return null;
	}

	/**
	 * Looks for a file on the mod's root and then inside its libraries, then where a mod made for V-Slice 0.9 has it (see
	 * `VSliceLayout.newKeys()`: "data/characters/hex.json" is "gameplay/characters/hex/hex.json"). Returns null if it doesn't exist.
	 */
	public static function findFile(mod:String, key:String):String
	{
		if(mod == BASE_MOD)
		{
			var changed:String = findInReskins(key);
			if(changed != null) return changed;
		}
		var path:String = Paths.mods('$mod/$key');
		var found:String = MobileStorage.exists(path) ? path : findInLibraries(mod, key);
		if(found == null) found = Paths.inNewLayout(mod, key);
		if(Paths.recordedFiles != null && found != null) Paths.recordedFiles.push(found);
		return found;
	}

	// ------------------------------------------------------------------------------------------
	// Mods that change the base game
	// ------------------------------------------------------------------------------------------

	// The files of the enabled V-Slice mods without songs, by where they're asked for (in lowercase, without their library) -> the mods
	// that have each one, in the order of the list. Null when there's no mod like that.
	// Listed once: asking for a picture only looks for its name here, it doesn't go through the mods' folders
	static var reskins:Map<String, Array<String>> = null;
	static var reskinsReady:Bool = false;
	static var reskinnedBy:String = null;

	// (scripts are loaded on their own, and what changes a file of the game is PolymodMerge's. Levels are weeks of their own here)
	static final NOT_RESKINS:Array<String> = ['scripts', '_merge', '_append', 'songs', 'data/songs', 'gameplay/songs', 'data/levels', 'ui/story-mode/levels'];
	// What's only of the menus, for the "Menus From" option
	static final MENU_PICTURES:Array<String> = ['images/gfdancetitle', 'images/logobumpin', 'images/titleenter', 'images/menubg', 'images/menudesat',
		'images/mainmenu/', 'images/storymenu/', 'images/freeplay/', 'images/charselect/', 'music/freakymenu'];

	static function readReskins():Map<String, Array<String>>
	{
		if(mods == null) refresh();
		if(reskinsReady) return reskins;

		var enabled:Array<String> = [for (mod in Mods.parseList().enabled) if(mod != BASE_MOD && isPolymod(mod)) mod];
		var now:String = enabled.join('|');
		if(now != reskinnedBy)
		{
			var found:Map<String, Array<String>> = [];
			for (mod in enabled)
				if(!modHasSongs(mod)) listReskin(found, mod, Paths.mods(mod), '');
			reskins = found.keys().hasNext() ? found : null; //(only put in place once it's whole: the loading threads read it too)
			reskinnedBy = now;
		}
		reskinsReady = true;
		return reskins;
	}

	static function listReskin(found:Map<String, Array<String>>, mod:String, folder:String, key:String):Void
	{
		for (file in FileSystem.readDirectory(folder))
		{
			var path:String = '$folder/$file';
			var place:String = (key + file).toLowerCase();
			if(FileSystem.isDirectory(path))
			{
				if(!NOT_RESKINS.contains(place)) listReskin(found, mod, path, place + '/');
				continue;
			}
			if(key.length < 1) continue; //(the mod's own metadata and icon)

			var places:Array<String> = [place];
			var slash:Int = place.indexOf('/');
			if(libraryFolders.contains(place.substr(0, slash))) places.push(place.substr(slash + 1));
			for (name in places)
			{
				if(!found.exists(name)) found.set(name, []);
				if(!found.get(name).contains(mod)) found.get(name).push(mod);
			}
		}
	}

	/** If a V-Slice mod has songs of its own, on any of its libraries. */
	static function modHasSongs(mod:String):Bool
	{
		if(VSliceLayout.hasSongs(Paths.mods(mod))) return true;
		for (library in mods.get(mod))
			if(FileSystem.exists(Paths.mods('$mod/$library/data/songs'))) return true;
		return false;
	}

	/**
	 * A file of the base game that an enabled V-Slice mod without songs has another version of: what a reskin is. On V-Slice a mod's
	 * file takes the place of the game's on every song and menu. Here each song looks for files on its own mod, so nobody ever looked
	 * at a mod like that. It goes after the song's mod and before the base game. Null when no mod has it.
	 */
	public static function findInReskins(key:String):String
	{
		var files:Map<String, Array<String>> = readReskins();
		if(files == null || key == null) return null;

		var place:String = key.toLowerCase();
		var owners:Array<String> = files.get(place);
		if(owners == null)
			for (newKey in VSliceLayout.newKeys(key))
			{
				owners = files.get(newKey.toLowerCase());
				if(owners != null) break;
			}
		if(owners == null) return null;

		// ("Menus From: None" is for the menus to be the engine's)
		if(ClientPrefs.data.menusFrom == Mods.NO_MOD)
			for (menu in MENU_PICTURES) if(place.startsWith(menu)) return null;

		for (owner in owners)
		{
			var found:String = findFile(owner, key);
			if(found != null) return found;
		}
		return null;
	}

	/**
	 * The base game's character of a reskin (see `findInReskins()`), for the songs that aren't V-Slice's. `psychPath` is the
	 * engine's own file of it: when the song's mod has another picture for that one, the mod's is the one that's used.
	 */
	static function getReskinCharacterFile(char:String, isPlayer:Bool, psychPath:String):Dynamic
	{
		var path:String = findInReskins('data/characters/$char.json');
		if(path == null) return null;

		if(psychPath != null)
		{
			var owners:Array<String> = Mods.getGlobalMods().copy();
			if(Mods.currentModDirectory != null && Mods.currentModDirectory.length > 0) owners.push(Mods.currentModDirectory);
			var psych:Dynamic = (owners.length > 0) ? parseFile(psychPath) : null;
			if(psych != null && psych.image != null)
				for (image in Std.string(psych.image).split(','))
					for (owner in owners)
						if(FileSystem.exists(Paths.mods('$owner/images/${image.trim()}.png')) || FileSystem.exists(Paths.mods('$owner/images/${image.trim()}/Animation.json')))
							return null;
		}
		return VSliceConvert.convertCharacter(parseFile(path), char, isPlayer);
	}

	/**
	 * The song's mod, enabled add-ons targeting it, and the dependencies of those mods.
	 * Follow dependencies down only: sharing a library doesn't make two song packs related.
	 */
	public static function relatedSongMods(current:String, song:SwagSong):Map<String, Bool>
	{
		if(mods == null) refresh();
		var byId:Map<String, String> = [];
		var related:Map<String, Bool> = [];
		var pending = [current];
		var target = current == BASE_MOD ? BASE_ID : modIds.get(current);
		if(target == null) target = current;
		for(folder in Mods.parseList().enabled)
		{
			if(!isPolymod(folder)) continue;
			var id = modIds.get(folder);
			if(id == null) id = folder;
			if(!byId.exists(id)) byId.set(id, folder);
			var needs = modNeeds.get(folder);
			if(needs != null && needs.contains(target)) pending.push(folder);
		}
		var source = findChartSource(song);
		if(source != null)
			for(path in [source.variation.chartPath, source.variation.metadataPath])
				for(owner in PolymodMerge.patchOwners(path)) pending.push(owner);
		while(pending.length > 0)
		{
			var owner = pending.pop();
			if(related.exists(owner)) continue;
			related.set(owner, true);
			var needs = modNeeds.get(owner);
			if(needs != null) for(id in needs) if(byId.exists(id)) pending.push(byId.get(id));
		}
		related.set(BASE_MOD, true);
		return related;
	}

	public static function utilityMods():Array<String>
		return songScriptMods(null).shared;

	/**
	 * Mods without songs can also contribute shared events and note kinds. Other mods supply global modules only.
	 */
	public static function songScriptMods(current:String):{shared:Array<String>, isolated:Array<String>}
	{
		var shared:Array<String> = [];
		var isolated:Array<String> = [];
		if(mods == null) refresh();
		for (mod in Mods.parseList().enabled)
		{
			if(mod == current || mod == BASE_MOD || !isPolymod(mod)) continue;

			var hasSongs:Bool = modHasSongs(mod);
			// (a mod made for 0.9 keeps its scripts anywhere: "gameplay/scripts", "ui/scripts")
			var hasScripts:Bool = FileSystem.exists(Paths.mods('$mod/scripts')) || FileSystem.exists(Paths.mods('$mod/gameplay/scripts'))
				|| FileSystem.exists(Paths.mods('$mod/ui/scripts'));
			if(!hasSongs && hasScripts) shared.push(mod);
			else isolated.push(mod);
		}
		return {shared: shared, isolated: isolated};
	}

	/**
	 * The names of the V-Slice files of a kind ("characters", "stages") the current mod has, with the base game's ones after them,
	 * for the editors' lists. Empty if the current mod isn't a V-Slice one.
	 */
	/**
	 * The V-Slice characters of the current mod and of the base game, with the mod each is from, the current mod's first (the Character
	 * Editor's list, which only had the ones in Psych's "characters" folders).
	 */
	public static function listCharacters():Array<{id:String, mod:String}>
	{
		var owners:Array<String> = [];
		var current:String = Mods.currentModDirectory;
		if(isPolymod(current) && current != BASE_MOD) owners.push(current);
		owners.push(BASE_MOD);

		var list:Array<{id:String, mod:String}> = [];
		var seen:Array<String> = [];
		for (owner in owners)
		{
			if(!isPolymod(owner)) continue;

			var found:Array<String> = [];
			var roots:Array<String> = [Paths.mods(owner)];
			for (library in mods.get(owner)) roots.push(Paths.mods('$owner/$library'));
			for (root in roots)
				for (id in VSliceLayout.listIds(root, 'data/characters'))
					if(!found.contains(id)) found.push(id);
			found.sort(Reflect.compare);
			for (id in found)
			{
				if(seen.contains(id)) continue;
				seen.push(id);
				list.push({id: id, mod: owner});
			}
		}
		return list;
	}

	// (kept while the same screen is open, see `MobileStorage.searches`: scripts ask for these lists on every frame)
	static var listedIds:Map<String, Array<String>> = [];
	static var listedAt:Int = -1;

	public static function listDataIds(kind:String, ?owners:Array<String>):Array<String>
	{
		if(!MobileStorage.keepsSearches()) return readDataIds(kind, owners);
		if(listedAt != MobileStorage.searches)
		{
			listedAt = MobileStorage.searches;
			listedIds.clear();
		}
		var key:String = kind + '|' + (owners != null ? owners.join('|') : 'of ' + Mods.currentModDirectory);
		var ids:Array<String> = listedIds.get(key);
		if(ids == null)
		{
			ids = readDataIds(kind, owners);
			listedIds.set(key, ids);
		}
		return ids.copy();
	}

	static function readDataIds(kind:String, owners:Array<String>):Array<String>
	{
		var ids:Array<String> = [];
		if(owners == null)
		{
			var mod = Mods.currentModDirectory;
			if(!isPolymod(mod)) return ids;
			owners = (mod == BASE_MOD) ? [mod] : [mod, BASE_MOD];
		}
		for (owner in owners)
		{
			if(!isPolymod(owner)) continue;

			var found:Array<String> = [];
			var roots:Array<String> = [Paths.mods(owner)];
			for (library in mods.get(owner)) roots.push(Paths.mods('$owner/$library'));
			for (root in roots)
				for (id in VSliceLayout.listIds(root, 'data/$kind'))
					if(!ids.contains(id) && !found.contains(id)) found.push(id);
			found.sort(Reflect.compare);
			ids = ids.concat(found);
		}
		return ids;
	}

	/**
	 * Same data a "pack.json" would have, taken from the mod's metadata.
	 */
	public static function getPack(mod:String):Dynamic
	{
		if(!isPolymod(mod)) return null;

		var meta:Dynamic = parseFile(Paths.mods('$mod/$META_FILE'));
		if(meta == null) return null;

		var description:String = VSliceConvert.str(meta.description, '');
		var authors:Array<String> = [];
		for (contributor in VSliceConvert.list(meta.contributors))
		{
			var name:String = VSliceConvert.str(contributor.name, '');
			if(name.length > 0) authors.push(name);
		}

		if(authors.length > 0)
		{
			if(description.length > 0) description += '\n';
			description += 'By: ' + authors.join(', ');
		}

		return {
			name: VSliceConvert.str(meta.title, mod),
			description: description,
			restart: false,
			runsGlobally: false
		};
	}

	// ------------------------------------------------------------------------------------------
	// Weeks
	// ------------------------------------------------------------------------------------------

	/**
	 * Weeks made out of the mod's levels (Story Mode) and one for each of its songs (Freeplay),
	 * so every song can have its own list of difficulties.
	 */
	// The base game's levels, in the order V-Slice puts them (`LevelRegistry.listBaseGameEntryIds()`)
	@:allow(funkin.data.story.level.LevelRegistry)
	static final BASE_LEVELS:Array<String> = ['tutorial', 'week1', 'week2', 'week3', 'week4', 'week5', 'week6', 'week7', 'weekend1', 'sserafim'];

	public static function levelWeekName(mod:String, levelId:String, data:Dynamic):String
	{
		var title = VSliceConvert.stripLibrary(VSliceConvert.str(data.titleAsset, ''));
		if(title.startsWith('storymenu/') && title.length > 'storymenu/'.length) return title.substr('storymenu/'.length);
		return '$mod/levels/$levelId';
	}

	// "date:size" of a file or folder, "-" when it isn't there (a folder's date changes when something is added to it or taken out)
	static function stampOf(path:String, existed:Bool = false):String
	{
		#if sys
		// (a file that was there is only asked about: on phones looking for one that isn't is what's slow)
		if(!existed && !FileSystem.exists(path)) return '-';
		try
		{
			var stat = FileSystem.stat(path);
			return stat.mtime.getTime() + ':' + stat.size;
		}
		catch(e:Dynamic) {}
		return '-';
		#else
		return '';
		#end
	}

	// (only which ones: their dates are asked for on another thread, see stampLater())
	static inline function note(path:String, exists:Bool = false):Void
	{
		if(noting != null && path != null) noting.push({path: path, exists: exists, stamp: null});
	}

	/**
	 * Gets the dates and sizes of the files the mods' songs and weeks were just read from, on a thread of its own: asking for them was
	 * ~80 ms more on the first time Freeplay was opened. A mod whose dates aren't there yet when it's asked about again is read again.
	 */
	public static function stampLater():Void
	{
		#if sys
		var waiting:Array<DataStamps> = [for (stamps in dataStamps) if(!stamps.ready) stamps];
		if(waiting.length < 1) return;
		sys.thread.Thread.create(function()
		{
			for (stamps in waiting)
			{
				for (file in stamps.files) file.stamp = stampOf(file.path, file.exists);
				stamps.ready = true;
			}
		});
		#end
	}

	// What getData() depends on besides the mod's own files: the mods turned on (where files are looked for), the player picked on
	// Character Select (the songs and difficulties shown for it), the Freeplay style and the order of the base game's weeks
	static function dataContext():String
	{
		if(contextNow != null) return contextNow;
		var player:PlayableCharacter = PlayableCharacters.getCurrent();
		var playerText:String = (player != null) ? player.id + '/' + (player.ownedChars != null ? player.ownedChars.join(',') : '') + '/' + player.showUnownedChars : '';
		return contextNow = Mods.parseList().enabled.join('|') + '#' + playerText + '#' + ClientPrefs.data.freeplayStyle + '#' + baseSongOrder().join(',');
	}

	static function isUnchanged(mod:String, context:String):Bool
	{
		var stamps = dataStamps.get(mod);
		if(stamps == null || !stamps.ready || stamps.context != context) return false;
		for (file in stamps.files)
			if(stampOf(file.path, file.stamp != '-') != file.stamp)
				return false;
		return true;
	}

	public static function getWeeks(mod:String):Array<PolymodWeek>
	{
		return isPolymod(mod) ? getData(mod).weeks : [];
	}

	static function getData(mod:String):PolymodData
	{
		var data:PolymodData = dataCache.get(mod);
		if(data != null) return data;

		data = {songs: [], weeks: []};
		dataCache.set(mod, data);

		var outerNoting = noting;
		noting = [];
		var context:String = dataContext();
		try
		{
			readData(mod, data);
		}
		catch(e:Dynamic)
		{
			dataCache.remove(mod);
			dataStamps.remove(mod);

			noting = outerNoting;
			throw e;
		}
		dataStamps.set(mod, {context: context, files: noting, ready: false});
		noting = outerNoting;
		return data;
	}

	static function readData(mod:String, data:PolymodData):Void
	{

		// Songs
		var songOrder:Array<String> = [];
		var iconCache:Map<String, String> = [];

		// (on 0.9 a song's chart, metadata and audio are in "gameplay/songs/<id>/", on 0.8 its data was in "data/songs/<id>/")
		{
			var root:String = haxe.io.Path.addTrailingSlash(Paths.mods(mod));
			note(root + VSliceLayout.SONGS);
			note(root + 'data/songs');
			for (entry in VSliceLayout.songFolders(Paths.mods(mod)))
			{
				var id:String = entry.id;
				var songFolder:String = entry.folder;
				note(songFolder, true); //(its files added, renamed or taken out)

				var variations:Array<VSliceVariation> = [];
				var prefix:String = '$id-metadata'.toLowerCase();
				for (file in FileSystem.readDirectory(songFolder))
				{
					var lowerFile:String = file.toLowerCase();
					if(!lowerFile.startsWith(prefix) || !lowerFile.endsWith('.json')) continue;

					// "song-metadata.json" is the default variation, "song-metadata-erect.json" the erect one
					var suffix:String = file.substring(prefix.length, file.length - '.json'.length);
					if(suffix.length > 0 && !suffix.startsWith('-')) continue;

					var chartPath:String = songFolder + '$id-chart$suffix.json';
					if(!FileSystem.exists(chartPath)) continue;

					note(songFolder + file, true);
					var metadata:Dynamic = readSongMetadata(songFolder + file);
					if(metadata == null || metadata.playData == null) continue;

					var difficulties:Array<String> = [for (diff in VSliceConvert.list(metadata.playData.difficulties)) Std.string(diff)];
					if(difficulties.length < 1) continue;

					var variation:VSliceVariation = {
						id: (suffix.length > 0) ? suffix.substr(1) : 'default',
						chartPath: chartPath,
						metadataPath: songFolder + file,
						metadata: metadata,
						difficulties: difficulties
					};

					if(suffix.length < 1) variations.unshift(variation);
					else variations.push(variation);
				}
				// Only the variations the song's own metadata lists ("songVariations") are part of it, like on V-Slice (`Song.new()`):
				// files of others in its folder are left out, they can be unfinished or meant for something else
				if(variations.length > 0 && variations[0].id == 'default')
				{
					var listed:Array<String> = [for (name in VSliceConvert.list(variations[0].metadata.playData.songVariations)) Std.string(name).toLowerCase()];
					variations = [for (variation in variations) if(variation.id == 'default' || listed.contains(variation.id.toLowerCase())) variation];
				}
				if(variations.length < 1) continue;

				var key:String = Paths.formatToSongPath(id);
				var metadata:Dynamic = variations[0].metadata;

				// the menus use the song's name to find its files, so it can only be shown if it leads to the folder
				var name:String = VSliceConvert.str(metadata.songName, id);
				if(Paths.formatToSongPath(name) != key) name = id;

				var opponent:String = 'face';
				if(metadata.playData.characters != null) opponent = VSliceConvert.str(metadata.playData.characters.opponent, 'face');
				if(!iconCache.exists(opponent)) iconCache.set(opponent, getCharacterIcon(mod, opponent));

				data.songs.set(key, {id: id, name: name, icon: iconCache.get(opponent), variations: variations});
				songOrder.push(key);
			}
		}

		// Levels, each one is a Story Mode week
		var songColors:Map<String, Array<Int>> = [];
		var songLevels:Map<String, String> = [];
		var songLabels:Map<String, String> = []; //(what Freeplay writes as the song's week)
		var levelSongOrder:Array<String> = []; //(the songs in the order of the levels, which is the one of V-Slice's Freeplay)

		// (on 0.9 they're in "ui/story-mode/levels", on 0.8 in "data/levels")
		var levelsFolder = VSliceLayout.dataFolder('data/levels');
		if(levelsFolder != null) note(haxe.io.Path.addTrailingSlash(Paths.mods(mod)) + levelsFolder.now);
		note(haxe.io.Path.addTrailingSlash(Paths.mods(mod)) + 'data/levels');
		var levelIds:Array<String> = VSliceLayout.listIds(Paths.mods(mod), 'data/levels');
		if(levelIds.length > 0)
		{
			// in V-Slice's order (`LevelRegistry.listSortedLevelIds()`): the base game's weeks first, then the rest alphabetically
			var levelFiles:Array<String> = [for (id in levelIds) '$id.json'];
			levelFiles.sort(function(a:String, b:String):Int
			{
				var idA:String = a.substr(0, a.length - '.json'.length);
				var idB:String = b.substr(0, b.length - '.json'.length);
				if(idA == idB) return 0;
				var baseA:Int = BASE_LEVELS.indexOf(idA);
				var baseB:Int = BASE_LEVELS.indexOf(idB);
				if(baseA > -1 && baseB > -1) return baseA - baseB;
				if(baseA > -1) return -1;
				if(baseB > -1) return 1;
				idA = idA.toUpperCase();
				idB = idB.toUpperCase();
				return (idA == idB) ? 0 : ((idA > idB) ? 1 : -1);
			});
			for (file in levelFiles)
			{
				if(!file.toLowerCase().endsWith('.json')) continue;

				var levelPath:String = findFile(mod, 'data/levels/$file');
				note(levelPath, true);
				var level:Dynamic = (levelPath != null) ? parseFile(levelPath) : null;
				if(level == null) continue;

				var color:Array<Int> = parseColor(VSliceConvert.str(level.background, ''));
				var levelId:String = file.substr(0, file.length - '.json'.length);

				var songs:Array<VSliceSong> = [];
				for (songId in VSliceConvert.list(level.songs))
				{
					var key:String = Paths.formatToSongPath(Std.string(songId));
					var song:VSliceSong = data.songs.get(key);
					if(song == null) continue; //base game songs or ones from other mods

					songs.push(song);
					if(!levelSongOrder.contains(key)) levelSongOrder.push(key);
					if(!songColors.exists(key)) songColors.set(key, color);
					if(songLevels.exists(key)) continue;
					songLevels.set(key, levelId);
					songLabels.set(key, VSliceConvert.str((level.capsule != null) ? level.capsule.name : null, levelId));
				}
				if(songs.length < 1) continue;

				// only the difficulties every song of the level has, like the base game does
				var difficulties:Array<String> = songs[0].variations[0].difficulties.copy();
				for (song in songs)
					difficulties = difficulties.filter((diff) -> song.variations[0].difficulties.contains(diff));
				if(difficulties.length < 1) difficulties = songs[0].variations[0].difficulties.copy();

				// Story Mode loads "storymenu/(week name)" as the week's image, which matches where V-Slice keeps the level titles
				var weekName = levelWeekName(mod, levelId, level);

				var levelName:String = VSliceConvert.str(level.name, levelId);
				var weekFile:WeekFile = makeWeek([for (song in songs) ([song.name, song.icon, color] : Array<Dynamic>)], levelName, difficulties, true);
				weekFile.vsliceLevel = level;
				weekFile.vsliceLevelId = levelId;
				data.weeks.push({name: weekName, file: weekFile});
			}
		}

		// Freeplay. On the V-Slice one each song gets the difficulties of the variations made for the player picked on Character Select,
		// and the songs with nothing for that player aren't there. Everywhere else (the online room's list) every song shows up, with the
		// difficulties of all of its variations. The standard Freeplay keeps the picked character's ones itself (FreeplayState.songIsFor())
		var everyVariation:Bool = (ClientPrefs.data.freeplayStyle != 'V-Slice');
		// Songs of the base game without a level here (the V-Slice content of the base game, whose weeks are the engine's, and mods that only
		// add a variation to them, a Girlfriend mix of every song): in the order of the base game's weeks, which are V-Slice's levels, where
		// V-Slice shows them. They were in the order of their folders, alphabetical. A mod's own songs stay as they were, after those
		songOrder = inBaseWeekOrder(songOrder);

		// The songs come in the order of the levels they're on, like on V-Slice (the songs of a week used to be spread over the whole
		// list, in the order of their folders). The ones no level has, which V-Slice doesn't show, go after those
		// (but a mix of a song from another mod isn't there without that mod: the song itself is the other one's)
		for (key in songOrder)
			if(!levelSongOrder.contains(key) && hasMainSong(data.songs.get(key), key))
				levelSongOrder.push(key);
		for (key in levelSongOrder)
		{
			var song:VSliceSong = data.songs.get(key);

			var difficulties:Array<String> = [];
			for (variation in (everyVariation ? song.variations : getPlayableVariations(song)))
				for (diff in variation.difficulties)
					if(!difficulties.contains(diff))
						difficulties.push(diff);
			if(difficulties.length < 1) continue; //nothing for this player

			// the week's name is what the V-Slice Freeplay shows under the song: the level it's from
			var color:Array<Int> = songColors.exists(key) ? songColors.get(key) : defaultColor;
			var week:WeekFile = makeWeek([([song.name, song.icon, color] : Array<Dynamic>)], song.name, difficulties, false);
			if(songLabels.exists(key)) week.weekName = songLabels.get(key);
			// (a mix of one of the base game's songs is on the base game's level, like the song)
			baseSongOrder();
			week.vsliceSongLevel = songLevels.exists(key) ? songLevels.get(key) : baseSongLevels.get(key.replace('-', ''));
			data.weeks.push({name: '$mod/songs/${song.id}', file: week});
		}
	}

	// If a song's main file ("song-metadata.json") is on its mod, on the base game or on another mod that's on. A mod can have only a
	// mix of a song of someone else's ("song-metadata-mix.json"): V-Slice has no song to put it on until the other mod is there too
	static function hasMainSong(song:VSliceSong, key:String):Bool
	{
		for (variation in song.variations)
			if(variation.id == 'default') return true;

		baseSongOrder();
		if(baseSongLevels.exists(key.replace('-', ''))) return true;

		var file:String = 'data/songs/${song.id}/${song.id}-metadata.json';
		if(findFile(BASE_MOD, file) != null) return true;
		for (mod in Mods.parseList().enabled)
			if(isPolymod(mod) && findFile(mod, file) != null) return true;
		return false;
	}

	// Songs (by their key) in the order of the base game's weeks, the ones that aren't on any after them as they were
	static function inBaseWeekOrder(keys:Array<String>):Array<String>
	{
		var order:Array<String> = [];
		for (name in baseSongOrder())
		{
			for (key in keys)
				if((key == name || key.replace('-', '') == name.replace('-', '')) && !order.contains(key))
					order.push(key);
		}
		for (key in keys)
			if(!order.contains(key))
				order.push(key);
		return order;
	}

	// The songs of the base game's weeks in their order ("Dad Battle" is the folder "dadbattle"): read once until the cache is cleared,
	// they were read again for each mod
	static var baseSongLevels:Map<String, String> = []; //(the base game's level each is from, by its key without dashes)
	static function baseSongOrder():Array<String>
	{
		if(baseWeekSongs != null) return baseWeekSongs;
		baseWeekSongs = [];
		for (week in BASE_LEVELS)
		{
			var path:String = Paths.getSharedPath('weeks/$week.json');
			if(!FileSystem.exists(path)) continue;
			var file:Dynamic = parseFile(path);
			var songs:Array<Dynamic> = (file != null) ? file.songs : null;
			if(songs == null) continue;
			for (song in songs)
			{
				var key:String = Paths.formatToSongPath(Std.string(song[0]));
				baseWeekSongs.push(key);
				baseSongLevels.set(key.replace('-', ''), week);
			}
		}
		return baseWeekSongs;
	}

	/**
	 * A song can have charts for different players ("song-chart-pico.json" for Pico), which are told apart by the character that plays them.
	 * Same rule as V-Slice: the ones played by a character of the picked player, plus the ones that belong to nobody if that player shows those.
	 */
	public static function getPlayableVariations(song:VSliceSong):Array<VSliceVariation>
	{
		var player:PlayableCharacter = PlayableCharacters.getCurrent();
		return song.variations.filter(function(variation:VSliceVariation)
		{
			var characters:Dynamic = variation.metadata.playData.characters;
			return PlayableCharacters.shouldShowCharacter(player, (characters != null) ? VSliceConvert.str(characters.player, 'bf') : 'bf');
		});
	}

	static function makeWeek(songs:Array<Dynamic>, name:String, difficulties:Array<String>, storyMode:Bool):WeekFile
	{
		return {
			songs: songs,
			weekCharacters: ['', '', ''],
			weekBackground: '',
			weekBefore: '',
			storyName: name,
			weekName: name,
			startUnlocked: true,
			hiddenUntilUnlocked: false,
			hideStoryMode: !storyMode,
			hideFreeplay: storyMode,
			difficulties: [for (diff in VSliceConvert.sortDifficulties(difficulties)) VSliceConvert.difficultyDisplayName(diff)].join(', ')
		};
	}

	static function getCharacterIcon(mod:String, char:String):String
	{
		var path:String = findFile(mod, 'data/characters/$char.json');
		if(path != null) note(path, true);
		else note(Paths.mods('$mod/data/characters/$char.json'));
		if(path != null)
		{
			var data:Dynamic = parseFile(path);
			if(data != null && data.healthIcon != null) return VSliceConvert.str(data.healthIcon.id, char);
		}
		return char;
	}

	// "#F9CF51" -> [249, 207, 81]
	static function parseColor(color:String):Array<Int>
	{
		if(color.startsWith('#')) color = color.substr(1);
		if(color.length < 6) return defaultColor;

		var value:Null<Int> = Std.parseInt('0x' + color.substr(color.length - 6));
		if(value == null) return defaultColor;
		return [(value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF];
	}

	// ------------------------------------------------------------------------------------------
	// Songs
	// ------------------------------------------------------------------------------------------

	/**
	 * Loads a chart of the current mod the same way `Song.getChart()` is asked for one ("song-hard" from the "song" folder).
	 * Returns null when the current mod isn't a Polymod one or doesn't have that song and difficulty.
	 */
	public static function getChart(jsonInput:String, folder:String):SwagSong
	{
		var mod:String = Mods.currentModDirectory;
		if(!isPolymod(mod)) return null;

		var key:String = Paths.formatToSongPath(folder);
		var songData:VSliceSong = getData(mod).songs.get(key);
		if(songData == null) return null;

		// "song" is the Normal chart, anything else has the difficulty after the song's name
		var input:String = Paths.formatToSongPath(jsonInput);
		if(!input.startsWith(key)) return null;

		var difficulty:String = input.substr(key.length);
		if(difficulty.startsWith('-')) difficulty = difficulty.substr(1);
		if(difficulty.length < 1) difficulty = Paths.formatToSongPath(Difficulty.getDefault());

		// Story Mode always plays the default charts, Freeplay the ones of the picked player.
		// Variations can repeat difficulty names (both the default and the Pico one have "hard"), so the order matters
		var variations:Array<VSliceVariation> = songData.variations;
		if(!PlayState.isStoryMode)
		{
			var playable:Array<VSliceVariation> = getPlayableVariations(songData);
			variations = playable.concat(variations.filter((curVariation) -> !playable.contains(curVariation)));
		}
		// (or the one a script asked for, see `playlistVariation`)
		if(playlistVariation != null)
		{
			var asked:Array<VSliceVariation> = variations.filter((curVariation) -> curVariation.id == playlistVariation);
			variations = asked.concat(variations.filter((curVariation) -> !asked.contains(curVariation)));
		}

		var variation:VSliceVariation = null;
		var difficultyId:String = null;
		for (curVariation in variations)
		{
			for (diff in curVariation.difficulties)
			{
				if(Paths.formatToSongPath(diff) == difficulty)
				{
					variation = curVariation;
					difficultyId = diff;
					break;
				}
			}
			if(variation != null) break;
		}
		if(variation == null) return null;

		return buildChart(mod, songData, variation, difficultyId, variation.metadata, parseFile(variation.chartPath));
	}

	/**
	 * The variation a V-Slice script asked for (`LoadingState.loadPlayState({targetVariation: 'pico'})`): played before any other the
	 * song has, and kept for the next songs of a Story Mode week, like V-Slice's playlist carries it from song to song (the songs
	 * without it play their usual chart). Null when a song or a week is picked on the menus.
	 */
	public static var playlistVariation:String = null;

	/**
	 * The difficulties of a variation of one of a mod's songs, as the menus show them ("Normal"), null if it doesn't have it.
	 */
	public static function variationDifficulties(mod:String, song:String, variation:String):Array<String>
	{
		if(!isPolymod(mod) || song == null || variation == null) return null;
		var songData:VSliceSong = getData(mod).songs.get(Paths.formatToSongPath(song));
		if(songData == null) return null;
		for (cur in songData.variations)
			if(cur.id == variation) return [for (diff in VSliceConvert.sortDifficulties(cur.difficulties)) VSliceConvert.difficultyDisplayName(diff)];
		return null;
	}

	/**
	 * If one of a mod's songs has a variation.
	 */
	public static function hasVariation(mod:String, song:String, variation:String):Bool
	{
		if(!isPolymod(mod) || song == null || variation == null) return false;
		var songData:VSliceSong = getData(mod).songs.get(Paths.formatToSongPath(song));
		if(songData == null) return false;
		for (cur in songData.variations)
			if(cur.id == variation) return true;
		return false;
	}

	/**
	 * Id of the variation a difficulty of one of the mod's songs is played with outside of Story Mode: the same pick `getChart()` makes.
	 * Null if the mod isn't a V-Slice one or doesn't have that song.
	 *
	 * @param difficulty 	Name of the difficulty, the way it's on the song's files.
	 */
	public static function getVariationId(mod:String, song:String, difficulty:String):String
	{
		if(!isPolymod(mod) || song == null || difficulty == null) return null;

		var songData:VSliceSong = getData(mod).songs.get(Paths.formatToSongPath(song));
		if(songData == null) return null;

		var wanted:String = Paths.formatToSongPath(difficulty);
		var playable:Array<VSliceVariation> = getPlayableVariations(songData);
		for (variation in playable.concat(songData.variations.filter((cur) -> !playable.contains(cur))))
			for (diff in variation.difficulties)
				if(Paths.formatToSongPath(diff) == wanted)
					return variation.id;
		return null;
	}

	// A difficulty of a song's variation as a Psych chart, with what the engine needs to know about where it came from
	static function buildChart(mod:String, songData:VSliceSong, variation:VSliceVariation, difficultyId:String, metadata:Dynamic, chart:Dynamic):SwagSong
	{
		var key:String = Paths.formatToSongPath(songData.id);
		var song:SwagSong = cast VSliceConvert.convertChart(metadata, chart, difficultyId);
		if(song == null) return null;

		// from here on the engine finds everything by the song's name
		song.song = songData.name;
		Reflect.setField(song, 'displayName', VSliceConvert.str(metadata.songName, songData.name)); //the one that's shown

		// stages the mod doesn't have come from the base game: V-Slice's own, with the places, layers and names of things its scripts
		// and characters are made for. The engine's version of it, which goes by another name, when the V-Slice content doesn't have it
		var stageFile:String = 'data/stages/${song.stage}.json';
		var modHasIt:Bool = (mod != BASE_MOD && findFile(mod, stageFile) != null);
		var baseHasIt:Bool = (findFile(BASE_MOD, stageFile) != null);
		// A stage that's nowhere: V-Slice says so and leaves the characters and the background out. The mod's stage with the song's own
		// name is the one that was meant (`missingStage`: the one the file asks for, see VSliceScripts.load())
		var missingStage:String = null;
		if(!modHasIt && !baseHasIt)
		{
			var wanted:String = song.stage;
			song.stage = VSliceConvert.psychStageName(wanted);
			if(song.stage == wanted && mod != BASE_MOD && !StageData.HARDCODED_STAGES.contains(wanted)
				&& findFile(mod, 'stages/$wanted.json') == null && findFile(mod, 'stages/$wanted.lua') == null)
			{
				missingStage = wanted;
				for (id in [songData.id, key])
					if(findFile(mod, 'data/stages/$id.json') != null)
					{
						song.stage = id;
						break;
					}
			}
		}

		var audioFolder:String = 'songs/${songData.id}/';
		var audio = VSliceConvert.resolveAudio(metadata, variation.id, (file) -> findFile(mod, '$audioFolder$file.${Paths.SOUND_EXT}') != null);

		// the kinds of events the chart has, as V-Slice calls them (some are converted to Psych's own, with other names)
		var eventKinds:Array<String> = [];
		for (event in VSliceConvert.list((chart != null) ? chart.events : null))
		{
			var kind:String = (event != null) ? VSliceConvert.str(event.e, '') : '';
			if(kind.length > 0 && !eventKinds.contains(kind)) eventKinds.push(kind);
		}

		// Paths.inst() and Paths.voices() read the file names from here, they're relative to the "songs" folder
		song.vslice = {
			key: key,
			timeChanges: metadata.timeChanges,
			eventKinds: eventKinds,
			// the events' values as they're written, which Psych's events only keep as two texts (scripts get these, see VSliceScripts)
			eventValues: [for (event in VSliceConvert.list((chart != null) ? chart.events : null)) if(event != null) {t: event.t, e: event.e, v: event.v}],
			mod: mod,
			missingStage: missingStage,
			variation: variation.id,
			noteStyle: VSliceConvert.str(metadata.playData.noteStyle, 'funkin'),
			noGirlfriend: (song.gfVersion == null || song.gfVersion.length < 1),

			// what scripts read from the chart
			difficulty: difficultyId,
			album: VSliceConvert.str(metadata.playData.album, 'volume1'),
			stickerPack: VSliceConvert.str(metadata.playData.stickerPack, null),
			loadingScreen: VSliceConvert.str(metadata.playData.loadingScreen, null), //(0.9)
			artist: VSliceConvert.str(metadata.artist, 'Unknown'),
			charter: VSliceConvert.str(metadata.charter, 'Unknown'),
			characters: metadata.playData.characters,

			inst: '${songData.id}/${audio.inst}',
			playerVoices: (audio.playerVoices != null) ? '${songData.id}/${audio.playerVoices}' : null,
			opponentVoices: (audio.opponentVoices != null) ? '${songData.id}/${audio.opponentVoices}' : null,
			voices: (audio.voices != null) ? '${songData.id}/${audio.voices}' : null,
			// (more tracks for a side, see VSliceConvert.resolveAudio(): played along with its first one, see states.PlayState)
			extraPlayerVoices: [for (file in audio.extraPlayerVoices) '${songData.id}/$file'],
			extraOpponentVoices: [for (file in audio.extraOpponentVoices) '${songData.id}/$file']
		};
		return song;
	}

	// The variation and the difficulty a chart made by getChart() is from, null if they aren't there anymore
	static function findChartSource(song:SwagSong):{mod:String, songData:VSliceSong, variation:VSliceVariation, difficultyId:String}
	{
		var info:Dynamic = (song != null) ? song.vslice : null;
		if(info == null || info.mod == null || info.key == null || !isPolymod(info.mod)) return null;

		var songData:VSliceSong = getData(info.mod).songs.get(info.key);
		if(songData == null) return null;

		for (variation in songData.variations)
		{
			if(variation.id != info.variation) continue;

			for (diff in variation.difficulties)
				if(diff == info.difficulty)
					return {mod: info.mod, songData: songData, variation: variation, difficultyId: diff};
		}
		return null;
	}

	/**
	 * The notes one of the difficulties of a V-Slice song has on its chart file, the way they're written there (`t`, `d`, `l`, `k` and `p`).
	 * It doesn't have to be one of the difficulties that are played: the base game keeps the times of what happens on some stages
	 * on one called "picospeaker". Null if the song isn't a V-Slice one or its file doesn't have that difficulty.
	 *
	 * @param song 			The chart being played, to know which song and mod it is.
	 * @param variationId 	Variation whose file is read, the one being played if not given.
	 */
	public static function getChartNotes(song:SwagSong, difficultyId:String, ?variationId:String):Array<Dynamic>
	{
		var info:Dynamic = (song != null) ? song.vslice : null;
		if(info == null || info.mod == null || info.key == null || difficultyId == null || !isPolymod(info.mod)) return null;

		var songData:VSliceSong = getData(info.mod).songs.get(info.key);
		if(songData == null) return null;

		if(variationId == null || variationId.length < 1) variationId = info.variation;
		for (variation in songData.variations)
		{
			if(variation.id != variationId) continue;

			var chart:Dynamic = parseFile(variation.chartPath);
			var notes:Dynamic = (chart != null && chart.notes != null) ? Reflect.field(chart.notes, difficultyId) : null;
			return Std.isOfType(notes, Array) ? notes : null;
		}
		return null;
	}

	/**
	 * A V-Slice song by its id (its folder's name) and the mod it's in: the one being played if it's that one, otherwise the first of
	 * the mods songs can come from that has it (see `songMods()`). Null if none has it.
	 */
	public static function findSong(id:String):{mod:String, song:VSliceSong}
	{
		if(id == null) return null;
		var key:String = Paths.formatToSongPath(id);

		var info:Dynamic = (PlayState.SONG != null) ? PlayState.SONG.vslice : null;
		if(info != null && info.mod != null && info.key == key && isPolymod(info.mod))
		{
			var playing:VSliceSong = getData(info.mod).songs.get(key);
			if(playing != null) return {mod: info.mod, song: playing};
		}
		for (mod in songMods())
		{
			var found:VSliceSong = getData(mod).songs.get(key);
			if(found != null) return {mod: mod, song: found};
		}
		return null;
	}

	/**
	 * The chart file of a variation, as it's written there (`notes`, `events`, `scrollSpeed`). Read once and kept.
	 */
	public static function readVariationChart(variation:VSliceVariation):Dynamic
	{
		if(variation == null || variation.chartPath == null) return null;
		if(!chartFiles.exists(variation.chartPath)) chartFiles.set(variation.chartPath, parseFile(variation.chartPath));
		return chartFiles.get(variation.chartPath);
	}
	static var chartFiles:Map<String, Dynamic> = [];

	/**
	 * If a chart was made out of the V-Slice files of a mod, which is where its changes have to be saved to.
	 * One that was read from a Psych chart file (`Song.chartPath`) is that file's, whatever it says about where it first came from.
	 */
	public static function isVSliceChart(song:SwagSong):Bool
	{
		return song != null && song.vslice != null && song.vslice.mod != null && song.vslice.key != null && Song.chartPath == null;
	}

	static var warnedExports:Map<String, Bool> = [];

	/**
	 * Tells who's using an editor that what's being saved isn't what the game loads, once for each kind of thing.
	 * The editors work with what V-Slice files were converted to, and save Psych files: the game keeps reading the V-Slice ones.
	 *
	 * @param kind 	What's being saved: "character" or "stage".
	 */
	public static function warnPsychExport(kind:String):Void
	{
		if(warnedExports.exists(kind)) return;
		warnedExports.set(kind, true);

		lime.app.Application.current.window.alert('This $kind comes from a V-Slice mod.\n\n'
			+ 'What is saved here is a Psych Engine file made out of it, which the game does not use: '
			+ 'while the mod has the V-Slice file of this $kind, that is the one that gets loaded.\n\n'
			+ 'To really change it, edit the V-Slice file of the mod.', 'V-Slice $kind');
	}

	/**
	 * Reads a chart made by getChart() from its files again: the same song, variation and difficulty. Null if they can't be found anymore.
	 */
	public static function reloadChart(song:SwagSong):SwagSong
	{
		clearCache();

		var source = findChartSource(song);
		if(source == null) return null;

		return buildChart(source.mod, source.songData, source.variation, source.difficultyId, source.variation.metadata, parseFile(source.variation.chartPath));
	}

	// Files that were already copied to the backups folder since the game was opened
	static var backedUp:Map<String, Bool> = [];

	/**
	 * Saves the changes made to a chart that came from a V-Slice song to the files it came from: the song's "chart" file
	 * (its notes on that difficulty, its speed, the events) and its "metadata" file (BPM, characters, stage, name).
	 *
	 * Only what was really changed is written (see `VSliceConvert.updateChart()`), nothing is ever saved as a Psych chart.
	 * The first time a file is about to be changed its original goes to the "backups" folder, next to the game.
	 *
	 * @return A message about what was done, and if it's an error.
	 */
	public static function saveChart(song:SwagSong):{message:String, error:Bool}
	{
		try
		{
			clearCache();

			var source = findChartSource(song);
			if(source == null) return {message: 'The V-Slice song this chart came from was not found anymore!', error: true};

			var chartPath:String = source.variation.chartPath;
			var metadataPath:String = source.variation.metadataPath;

			// as they are on the disk right now, and as they were loaded to be edited: with what other mods add to them (`_merge`,
			// see PolymodMerge). The changes are worked out on the second one, but only written on the first: what the other mods add
			// is theirs and stays out of the file
			var chartText:String = readText(chartPath);
			var metadataText:String = readText(metadataPath);
			var chart:Dynamic = parseText(PolymodMerge.applyToPath(chartPath, chartText));
			var original:Dynamic = parseText(PolymodMerge.applyToPath(metadataPath, metadataText));
			var metadata:Dynamic = migrateMetadata(original, metadataPath);
			if(chart == null || metadata == null) return {message: 'Could not read the V-Slice files of the song!', error: true};

			var fresh:SwagSong = buildChart(source.mod, source.songData, source.variation, source.difficultyId, metadata, chart);
			if(fresh == null) return {message: 'The song\'s files do not have the difficulty "${source.difficultyId}" anymore!', error: true};

			var priorPlayer:String = metadata.playData != null && metadata.playData.characters != null ? metadata.playData.characters.player : null;
			var result = VSliceConvert.updateChart(metadata, chart, source.difficultyId, fresh, song);
			if(!result.chartChanged && !result.metadataChanged) return {message: 'Nothing was changed, the V-Slice files were left as they are.', error: false};

			var chartOut:String = result.chartChanged ? printChart(chart) : null;
			if(result.metadataChanged && original != metadata) metadata = legacyEditorMetadata(original, metadata, priorPlayer, result.changes);
			var metadataOut:String = result.metadataChanged ? printMetadata(metadata) : null;

			var patchedBy:Array<String> = [];
			for (owner in PolymodMerge.patchOwners(chartPath).concat(PolymodMerge.patchOwners(metadataPath)))
				if(!patchedBy.contains(owner)) patchedBy.push(owner);
			if(patchedBy.length > 0)
			{
				// the same changes made again on the files without what the other mods add
				var rawChart:Dynamic = parseText(chartText);
				var rawOriginal:Dynamic = parseText(metadataText);
				var rawMetadata:Dynamic = migrateMetadata(rawOriginal, metadataPath);
				var rawPlayer:String = (rawMetadata != null && rawMetadata.playData != null && rawMetadata.playData.characters != null) ? rawMetadata.playData.characters.player : null;
				var rawResult = (rawChart != null && rawMetadata != null) ? VSliceConvert.updateChart(rawMetadata, rawChart, source.difficultyId, fresh, song) : null;
				if(rawResult != null)
				{
					chartOut = rawResult.chartChanged ? printChart(rawChart) : null;
					if(rawResult.metadataChanged && rawOriginal != rawMetadata) rawMetadata = legacyEditorMetadata(rawOriginal, rawMetadata, rawPlayer, rawResult.changes);
					metadataOut = rawResult.metadataChanged ? printMetadata(rawMetadata) : null;
				}

				// only if, with what the others add put on top again, they are what was edited: otherwise the change can't be told
				// apart from what the other mods add (like a note one of them adds, moved), and nothing is saved
				var chartAfter:Dynamic = parseText(PolymodMerge.applyToPath(chartPath, (chartOut != null) ? chartOut : chartText));
				var metadataAfter:Dynamic = parseText(PolymodMerge.applyToPath(metadataPath, (metadataOut != null) ? metadataOut : metadataText));
				if(rawResult == null || !sameJson(chartAfter, chart) || !sameJson(metadataAfter, metadata))
					return {message: 'Not saved: these V-Slice files are also changed by ' + patchedBy.join(', ') + ' (with "_merge"), and the changes ('
						+ result.changes.join(', ') + ') could not be put apart from theirs. The files were left as they are.', error: true};
				if(chartOut == null && metadataOut == null)
					return {message: 'Nothing was changed, the V-Slice files were left as they are.', error: false};
			}

			var writes:Array<{path:String, text:String}> = [];
			if(chartOut != null) writes.push({path: chartPath, text: chartOut});
			if(metadataOut != null) writes.push({path: metadataPath, text: metadataOut});
			for (write in writes) backupFile(write.path);
			var failed:String = CoolUtil.saveFilesTogether(writes);
			if(failed != null) return {message: 'Error saving the V-Slice files, they were left as they were: $failed', error: true};
			var saved:Array<String> = [for (write in writes) haxe.io.Path.withoutDirectory(write.path)];

			clearCache();
			return {message: 'Saved to the V-Slice files of "${source.mod}": ' + saved.join(' and ') + ' (' + result.changes.join(', ') + ')', error: false};
		}
		catch(e:Dynamic)
		{
			trace('Error saving a V-Slice chart: $e');
			return {message: 'Error saving the V-Slice files: $e', error: true};
		}
	}

	static function printChart(chart:Dynamic):String
		return states.editors.content.PsychJsonPrinter.print(chart, ['events', 'notes', 'scrollSpeed']);

	static function printMetadata(metadata:Dynamic):String
		return states.editors.content.PsychJsonPrinter.print(metadata, ['characters', 'difficulties', 'timeChanges']);

	// A file's text, without the UTF-8 BOM
	static function readText(path:String):String
	{
		try
		{
			var raw:String = File.getContent(path);
			if(raw != null && raw.fastCodeAt(0) == 0xFEFF) raw = raw.substr(1);
			return raw;
		}
		catch(e:Dynamic)
		{
			trace('Could not read "$path": $e');
		}
		return null;
	}

	static function parseText(raw:String):Dynamic
	{
		if(raw == null) return null;
		try
		{
			return Json.parse(raw);
		}
		catch(e:Dynamic)
		{
			try
			{
				return tjson.TJSON.parse(raw); //more forgiving with hand written files
			}
			catch(e:Dynamic) {}
		}
		return null;
	}

	/**
	 * If two parsed JSON values are the same (the order of the fields doesn't matter, 1 and 1.0 are the same number).
	 */
	public static function sameJson(a:Dynamic, b:Dynamic):Bool
	{
		if(a == null || b == null) return a == b;
		if(isNumber(a) || isNumber(b)) return isNumber(a) && isNumber(b) && Math.abs((a:Float) - (b:Float)) < 0.0000001;
		if(Std.isOfType(a, String) || Std.isOfType(a, Bool)) return a == b;
		if(Std.isOfType(a, Array))
		{
			if(!Std.isOfType(b, Array)) return false;
			var first:Array<Dynamic> = a;
			var second:Array<Dynamic> = b;
			if(first.length != second.length) return false;
			for (i in 0...first.length) if(!sameJson(first[i], second[i])) return false;
			return true;
		}
		if(Std.isOfType(b, Array) || Std.isOfType(b, String) || Std.isOfType(b, Bool)) return false;
		var fields:Array<String> = Reflect.fields(a);
		if(fields.length != Reflect.fields(b).length) return false;
		for (field in fields)
			if(!Reflect.hasField(b, field) || !sameJson(Reflect.field(a, field), Reflect.field(b, field))) return false;
		return true;
	}

	static inline function isNumber(value:Dynamic):Bool
		return Std.isOfType(value, Int) || Std.isOfType(value, Float);

	static function backupFile(path:String):Void
	{
		if(backedUp.exists(path) || !FileSystem.exists(path)) return;

		if(!FileSystem.isDirectory('backups')) FileSystem.createDirectory('backups');

		var name:String = haxe.io.Path.withoutDirectory(path);
		var extension:Int = name.lastIndexOf('.');
		var stamp:String = DateTools.format(Date.now(), '_%Y-%m-%d_%H-%M-%S');
		File.copy(path, 'backups/' + ((extension > 0) ? name.substr(0, extension) + stamp + name.substr(extension) : name + stamp));
		backedUp.set(path, true);
	}

	/**
	 * A song of a Polymod mod by the name the menus use for it, null if the mod doesn't have it.
	 */
	public static function getSong(mod:String, name:String):VSliceSong
	{
		return isPolymod(mod) ? getData(mod).songs.get(Paths.formatToSongPath(name)) : null;
	}

	/**
	 * The songs of a Polymod mod, by the name the menus use for them.
	 */
	public static function listSongs(mod:String):Array<VSliceSong>
	{
		return isPolymod(mod) ? [for (song in getData(mod).songs) song] : [];
	}

	/**
	 * The V-Slice mods the songs scripts ask about can come from: the current one first, then the others that are on, then the base
	 * game's content (on V-Slice they're all on top of each other).
	 */
	public static function songMods():Array<String>
	{
		var list:Array<String> = [];
		var current:String = Mods.currentModDirectory;
		if(isPolymod(current)) list.push(current);
		for (mod in Mods.parseList().enabled)
			if(!list.contains(mod) && isPolymod(mod))
				list.push(mod);
		if(!list.contains(BASE_MOD) && isPolymod(BASE_MOD)) list.push(BASE_MOD);
		return list;
	}

	/**
	 * Instrumental of one of the song's variations, relative to the "songs" folder and without extension ("bopeebo/Inst-erect").
	 */
	public static function getVariationInst(mod:String, song:VSliceSong, variation:VSliceVariation):String
	{
		var audioFolder:String = 'songs/${song.id}/';
		var audio = VSliceConvert.resolveAudio(variation.metadata, variation.id, (file) -> findFile(mod, '$audioFolder$file.${Paths.SOUND_EXT}') != null);
		return '${song.id}/${audio.inst}';
	}

	/**
	 * Audio file names of the loaded song (PlayState.SONG) if it came from a V-Slice chart and it's the given song, null otherwise.
	 */
	public static function getSongAudio(song:String):Dynamic
	{
		var data:Dynamic = (PlayState.SONG != null) ? PlayState.SONG.vslice : null;
		if(data == null || data.mod != Mods.currentModDirectory || data.key != Paths.formatToSongPath(song)) return null;
		return data;
	}

	/**
	 * The instrumentals the player can pick for a variation, by their ids, its own one first ('' is "Inst.ogg"): V-Slice's
	 * `altInstrumentals`, or the ones the song's script gives for the difficulty. Only the ones whose file is there, empty when
	 * there's nothing to pick.
	 */
	public static function getInstrumentals(mod:String, song:VSliceSong, variation:VSliceVariation, ?difficulty:String):Array<String>
	{
		if(song == null || variation == null || variation.metadata == null || variation.metadata.playData == null) return [];
		var characters:Dynamic = variation.metadata.playData.characters;
		if(characters == null) return [];
		var others:Array<Dynamic> = null;
		#if HSCRIPT_ALLOWED
		if(difficulty != null) others = VSliceScripts.altInstrumentals(song.id, difficulty, variation.id);
		#end
		if(others == null) others = VSliceConvert.list(characters.altInstrumentals);
		if(others.length < 1) return [];

		var ids:Array<String> = [VSliceConvert.str(characters.instrumental, '')];
		for (other in others)
		{
			var id:String = VSliceConvert.str(other, '');
			if(!ids.contains(id) && findInstrumental(mod, song.id, id) != null) ids.push(id);
		}
		return (ids.length > 1) ? ids : [];
	}

	static function findInstrumental(mod:String, songId:String, id:String):String
	{
		var name:String = '$songId/' + ((id != null && id.length > 0) ? 'Inst-$id' : 'Inst');
		return (findFile(mod, 'songs/$name.${Paths.SOUND_EXT}') != null) ? name : null;
	}

	/**
	 * Has a loaded song played with another of its instrumentals (`Inst-(id).ogg`, "Inst.ogg" with ''). Returns false if it isn't there.
	 */
	public static function setInstrumental(song:SwagSong, id:String):Bool
	{
		var info:Dynamic = (song != null) ? song.vslice : null;
		if(info == null || info.mod == null || info.inst == null) return false;
		var inst:String = info.inst;
		var found:String = findInstrumental(info.mod, inst.substr(0, inst.lastIndexOf('/')), id);
		if(found == null) return false;
		info.inst = found;
		info.instrumental = (id != null) ? id : '';
		return true;
	}

	// ------------------------------------------------------------------------------------------
	// Stages and Characters
	// ------------------------------------------------------------------------------------------

	/**
	 * The base game's stages the engine also has its own version of (Psych's "stage", "spooky", "tank"...), made in code, with the
	 * effects of the engine's base weeks: Psych's songs play on those. V-Slice's songs play on V-Slice's, from the engine's V-Slice
	 * content. They played on the engine's before, where Girlfriend was in front of week 4's car and the characters were out of place.
	 */
	public static final ENGINE_OWN_STAGES:Array<String> = ['mainStage', 'spookyMansion', 'phillyTrain', 'limoRide', 'mallXmas', 'mallEvil',
		'school', 'schoolEvil', 'tankmanBattlefield', 'phillyStreets', 'phillyBlazin'];

	public static inline function isEngineOwnStage(stage:String):Bool return ENGINE_OWN_STAGES.contains(stage);

	static var stagePlaces:Map<String, Dynamic> = [];

	/**
	 * Where V-Slice has the characters of one of those stages: `boyfriend`, `opponent` and `girlfriend`, the bottom center of each
	 * one. The engine's versions only say where a top left corner goes, and each of Psych's characters has the rest in its own file:
	 * it's where a V-Slice character stands on them. Null for the others, for a mod's own version of one, and for Blazin's, where
	 * V-Slice makes the characters bigger.
	 */
	public static function placesOnEngineStage(stage:String):Dynamic
	{
		var id:String = VSliceConvert.vsliceStageName(stage);
		if(!isEngineOwnStage(id) || id == 'phillyBlazin') return null;
		if(!Paths.getPath('stages/$stage.json', TEXT).replace('\\', '/').startsWith('assets/')) return null;

		if(!stagePlaces.exists(id))
		{
			var path:String = findFile(BASE_MOD, 'data/stages/$id.json');
			stagePlaces.set(id, (path != null) ? VSliceConvert.convertStage(parseFile(path)) : null);
		}
		return stagePlaces.get(id);
	}

	/** The named things with an image of a base game's stage, from V-Slice's file of it (see `Stage.getNamedProp()`). */
	public static function baseStageProps(stage:String):Array<{name:String, image:String}>
	{
		var path:String = isEngineOwnStage(stage) ? findFile(BASE_MOD, 'data/stages/$stage.json') : null;
		var data:Dynamic = (path != null) ? parseFile(path) : null;
		var props:Array<Dynamic> = (data != null) ? data.props : null;
		if(props == null) return [];
		var found:Array<{name:String, image:String}> = [];
		for (prop in props)
		{
			if(prop.name == null || prop.assetPath == null) continue;
			var image:String = Std.string(prop.assetPath);
			if(image.startsWith('#')) continue; //(a color)
			found.push({name: Std.string(prop.name), image: image.substr(image.indexOf(':') + 1)});
		}
		return found;
	}

	/**
	 * Loads a V-Slice stage of the current mod as a Psych one, returns null if there's none with that name.
	 */
	public static function getStageFile(stage:String):StageFile
	{
		var mod:String = Mods.currentModDirectory;
		if(!isPolymod(mod) || stage == null) return null;

		var path:String = (mod != BASE_MOD) ? findFile(mod, 'data/stages/$stage.json') : null;
		var own:Bool = (path == null); //(not one of a mod's, with other things in it)
		if(path == null) path = findFile(BASE_MOD, 'data/stages/$stage.json'); //(one of the base game's)
		if(path == null) return null;

		// the UI style and the girlfriend being there or not depend on the song on V-Slice, not on the stage
		var song:SwagSong = PlayState.SONG;
		var songData:Dynamic = (song != null && song.stage == stage) ? song.vslice : null;

		var pixelUI:Bool = (songData != null && songData.noteStyle == 'pixel');
		var noGirlfriend:Bool = (songData != null && songData.noGirlfriend == true);
		return cast VSliceConvert.convertStage(parseFile(path), pixelUI, noGirlfriend, own ? VSliceConvert.stageDetails(stage) : null, stage);
	}

	/**
	 * Loads a V-Slice character of the current mod as a Psych character file, returns null if there's none with that name.
	 */
	public static function getCharacterFile(char:String, isPlayer:Bool, ?owner:String):Dynamic
	{
		var mod:String = owner != null ? owner : Mods.currentModDirectory;
		if(!isPolymod(mod) || char == null || char.length < 1) return null;

		var path:String = findFile(mod, 'data/characters/$char.json');
		return (path != null) ? VSliceConvert.convertCharacter(parseFile(path), char, isPlayer) : null;
	}

	/**
	 * A character of V-Slice's base game (the engine's own V-Slice content), for the songs of the mods that use one there isn't
	 * another version of: on V-Slice the mods are on top of the base game, which has them all. Null if it doesn't have it either.
	 */
	public static function getBaseCharacterFile(char:String, isPlayer:Bool):Dynamic
	{
		var mod:String = Mods.currentModDirectory;
		if(!isPolymod(mod) || mod == BASE_MOD || char == null || char.length < 1) return null;

		var path:String = findFile(BASE_MOD, 'data/characters/$char.json');
		return (path != null) ? VSliceConvert.convertCharacter(parseFile(path), char, isPlayer) : null;
	}

	/**
	 * A character only another enabled V-Slice mod has (see `findInOtherMods()`), null if none does.
	 */
	public static function getOtherModCharacterFile(char:String, isPlayer:Bool):Dynamic
	{
		var path:String = findInOtherMods('data/characters/$char.json');
		if(path == null) return null;
		borrowFrom(modOfPath(path));
		return VSliceConvert.convertCharacter(parseFile(path), char, isPlayer);
	}

	// The other mods the current mod's song took a character from: their images and sounds are found too (`findInBorrowedMods()`),
	// the other mods' aren't (the ratings of one ended up on the songs of every other one)
	static var borrowedMods:Array<String> = [];
	static var borrowedFor:String = null;

	static function borrowFrom(owner:String):Void
	{
		if(owner == null) return;
		if(borrowedFor != Mods.currentModDirectory)
		{
			borrowedFor = Mods.currentModDirectory;
			borrowedMods = [];
		}
		if(borrowedMods.contains(owner)) return;
		borrowedMods.push(owner);
		#if sys MobileStorage.forgetFolders(); #end //(what wasn't found may be this one's)
	}

	/**
	 * A file of one of the mods the current mod's song took a character from (see `getOtherModCharacterFile()`). Null otherwise.
	 */
	public static function findInChangingMods(key:String):String
	{
		if(key == null) return null;
		for (mod in PolymodMerge.getChangingMods())
		{
			if(mod == Mods.currentModDirectory) continue;
			var found:String = findFile(mod, key);
			if(found != null) return found;
		}
		return null;
	}

	public static function findInBorrowedMods(key:String):String
	{
		if(borrowedFor != Mods.currentModDirectory || borrowedMods.length < 1 || key == null) return null;
		for (owner in borrowedMods)
		{
			var found:String = findFile(owner, key);
			if(found != null) return found;
		}
		return null;
	}

	// The mod a path inside the mods folder belongs to
	static function modOfPath(path:String):String
	{
		var root:String = Paths.mods().replace('\\', '/');
		var rest:String = path.replace('\\', '/');
		if(!rest.startsWith(root)) return null;
		rest = rest.substr(root.length);
		var end:Int = rest.indexOf('/');
		return (end > 0) ? rest.substr(0, end) : null;
	}

	/**
	 * The V-Slice file of a character of the current mod's song, in V-Slice's order: the mod's own; then the base game's, which the
	 * mod is made on top of (its scripts and the base game's are made for those: Nene's A-Bot is placed by the V-Slice Nene), before
	 * the engine's own Psych version; and another enabled mod's when nothing else has it. A Psych file of the character in the mods
	 * folder (`psychPath`, a mod's own) goes before the base game's. Null when the character is a Psych one.
	 */
	public static function getSongCharacterFile(char:String, isPlayer:Bool, psychPath:String):Dynamic
	{
		var file:Dynamic = getCharacterFile(char, isPlayer);
		if(file != null) return file;
		if(char == null || char.length < 1) return null;
		var helper = Paths.scriptModDirectory;
		var ownVSlice = isPolymod(Mods.currentModDirectory);

		var psychExists:Bool = (psychPath != null && FileSystem.exists(psychPath));
		if(psychExists && !psychPath.replace('\\', '/').startsWith('assets/')) return null;

		// A global module can spawn a character from its own mod even on a Psych stage.
		if(helper != null && helper != Mods.currentModDirectory)
		{
			file = getCharacterFile(char, isPlayer, helper);
			if(file != null) return file;
		}
		if(!ownVSlice) return getReskinCharacterFile(char, isPlayer, psychExists ? psychPath : null);
		file = getBaseCharacterFile(char, isPlayer);
		if(file != null) return file;
		return psychExists ? null : getOtherModCharacterFile(char, isPlayer);
	}

	// ------------------------------------------------------------------------------------------

	// Keep the raw JSON's extra fields for editors, and expose the current schema to the chart converter.
	static function readSongMetadata(path:String):Dynamic return migrateMetadata(parseFile(path), path);

	static function legacyEditorMetadata(original:Dynamic, edited:Dynamic, priorPlayer:String, changes:Array<String>):Dynamic
	{
		var chars:Dynamic = edited.playData.characters;
		var older:Dynamic = original.playData.playableChars;
		if(older != null && (changes.contains('player') || changes.contains('opponent') || changes.contains('girlfriend')))
		{
			// Renaming one of several playable entries can change which entry 2.0 selects.
			// The current schema can express the chosen player unambiguously and keeps the old map as extra data.
			if(changes.contains('player') && Reflect.fields(older).length > 1) return edited;
			var entry = priorPlayer == null ? null : Reflect.field(older, priorPlayer);
			if(entry == null) entry = {g: chars.girlfriend, o: chars.opponent, i: chars.instrumental};
			if(changes.contains('girlfriend')) Reflect.setField(entry, 'g', chars.girlfriend);
			if(changes.contains('opponent')) Reflect.setField(entry, 'o', chars.opponent);
			if(changes.contains('player') && priorPlayer != null) Reflect.deleteField(older, priorPlayer);
			Reflect.setField(older, chars.player, entry);
		}
		if(changes.contains('BPM')) original.timeChanges = edited.timeChanges;
		if(changes.contains('stage')) original.playData.stage = edited.playData.stage;
		if(changes.contains('song name')) original.songName = edited.songName;
		// In 2.1 the characters object already uses the current layout.
		return original;
	}

	static function migrateMetadata(raw:Dynamic, path:String):Dynamic
	{
		#if HSCRIPT_ALLOWED
		if(raw == null || raw.playData == null || !Std.isOfType(raw.version, String)) return raw;
		var version:String = raw.version;
		if(!StringTools.startsWith(version, '2.0.') && !StringTools.startsWith(version, '2.1.')) return raw;
		var metadata:funkin.data.song.SongData.SongMetadata;
		try metadata = funkin.data.song.SongRegistry.instance.parseEntryMetadataRawWithMigration(Json.stringify(raw), path, version)
		catch(e:Dynamic) {return raw;}
		if(metadata == null) return raw;
		raw = Reflect.copy(raw);
		raw.playData = Reflect.copy(raw.playData);
		raw.version = funkin.data.song.SongRegistry.SONG_METADATA_VERSION;
		raw.charter = metadata.charter;
		var play:Dynamic = raw.playData;
		play.noteStyle = metadata.playData.noteStyle;
		play.ratings = {};
		Reflect.setField(play.ratings, 'default', 1);
		play.album = null;
		if(StringTools.startsWith(version, '2.0.'))
		{
			var characters = metadata.playData.characters;
			play.characters = {player: characters.player, girlfriend: characters.girlfriend, opponent: characters.opponent,
				instrumental: characters.instrumental, playerVocals: characters.playerVocals, opponentVocals: characters.opponentVocals};
		}
		#end
		return raw;
	}

	static function parseFile(path:String):Dynamic
	{
		try
		{
			var raw:String = File.getContent(path);
			if(raw.fastCodeAt(0) == 0xFEFF) raw = raw.substr(1); //UTF-8 BOM
			raw = PolymodMerge.applyToPath(path, raw); //what other mods add to the file, see PolymodMerge

			try
			{
				return Json.parse(raw);
			}
			catch(e:Dynamic)
			{
				return tjson.TJSON.parse(raw); //more forgiving with hand written files
			}
		}
		catch(e:Dynamic)
		{
			trace('Could not read "$path": $e');
		}
		return null;
	}
}
#end
