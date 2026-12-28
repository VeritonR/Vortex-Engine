package funkin.data.story.level;

import funkin.ui.story.Level;

/**
 * Where V-Slice scripts ask about the weeks ("levels"): `LevelRegistry.instance.fetchEntry('week1').getSongs()`.
 * They're read from the level files of the mod being played.
 */
class LevelRegistry
{
	// (V-Slice's versions of the files it reads)
	public static final LEVEL_DATA_VERSION:String = '1.0.3';
	public static final LEVEL_DATA_VERSION_RULE:String = '>=1.0.0 <1.1.0';

	public static var instance:LevelRegistry = new LevelRegistry();
	public static function get_instance():LevelRegistry return instance;

	public function new() {}

	var entries:Map<String, Level> = [];

	@:allow(backend.VSliceScripts)
	@:allow(backend.PolymodCompat)
	function clearCache():Void
	{
		entries = [];
		sourcesAt = -1;
	}

	#if MODS_ALLOWED
	static function levelMods():Array<String>
	{
		var mods = backend.PolymodCompat.songMods();
		if(mods.remove(backend.PolymodCompat.BASE_MOD)) mods.push(backend.PolymodCompat.BASE_MOD);
		return mods;
	}

	// (kept while the same screen is open, see `MobileStorage.searches`: going through the levels looked for each on every mod)
	static var sources:Map<String, {path:String, owner:String, nativeWeek:Bool}> = [];
	static var sourcesAt:Int = -1;

	static function findSource(id:String):{path:String, owner:String, nativeWeek:Bool}
	{
		if(!backend.MobileStorage.keepsSearches()) return searchSource(id);
		if(sourcesAt != backend.MobileStorage.searches)
		{
			sourcesAt = backend.MobileStorage.searches;
			sources.clear();
		}
		var key:String = backend.Mods.currentModDirectory + '|' + id;
		if(sources.exists(key)) return sources.get(key);
		var source = searchSource(id);
		sources.set(key, source);
		return source;
	}

	static function searchSource(id:String):{path:String, owner:String, nativeWeek:Bool}
	{
		if(id == null || id.length == 0 || id.indexOf('/') >= 0 || id.indexOf('\\') >= 0) return null;
		for (mod in levelMods())
		{
			var path = backend.PolymodCompat.findFile(mod, 'data/levels/$id.json');
			if(path != null) return {path: path, owner: mod, nativeWeek: false};
		}
		var base = backend.PolymodCompat.BASE_MOD;
		var path = backend.Paths.mods('$base/registry/levels/$id.json');
		return sys.FileSystem.exists(path) ? {path: path, owner: base, nativeWeek: true} : null;
	}
	#end

	public function hasEntry(id:String):Bool
	{
		#if MODS_ALLOWED
		return findSource(id) != null;
		#else
		return false;
		#end
	}

	public function fetchEntry(id:String, ?params:Dynamic):Level
	{
		#if MODS_ALLOWED
		var source = findSource(id);
		if(source == null) return null;
		if(entries.exists(source.path)) return entries.get(source.path);
		var data:Dynamic;
		try
		{
			var raw = sys.io.File.getContent(source.path);
			if(raw.fastCodeAt(0) == 0xFEFF) raw = raw.substr(1);
			data = haxe.Json.parse(backend.PolymodMerge.apply('data/levels/$id.json', raw));
		}
		catch(e:Dynamic) {return null;}
		if(data == null) return null;
		// A level's script can look its own data up during construction.
		var plain = new Level(id);
		plain._data = Level.dataWithDefaults(data);
		entries.set(source.path, plain);
		var level = new funkin.ui.story.Level.LevelScript(id, data).level;
		entries.set(source.path, level);
		return level;
		#else
		return null;
		#end
	}

	@:allow(funkin.save.Save)
	function weekName(id:String):String
	{
		#if MODS_ALLOWED
		var source = findSource(id);
		if(source != null && !source.nativeWeek)
		{
			var entry = fetchEntry(id);
			if(entry != null) return backend.PolymodCompat.levelWeekName(source.owner, id, entry._data);
		}
		#end
		return id;
	}

	public function listEntryIds():Array<String>
	{
		#if MODS_ALLOWED
		var ids = backend.PolymodCompat.listDataIds('levels', levelMods());
		for (id in listBaseGameEntryIds())
			if(!ids.contains(id) && hasEntry(id)) ids.push(id);
		return ids;
		#else
		return [];
		#end
	}

	public function listBaseGameEntryIds():Array<String>
	{
		#if MODS_ALLOWED
		return backend.PolymodCompat.BASE_LEVELS.copy();
		#else
		return [];
		#end
	}

	public function listModdedEntryIds():Array<String>
	{
		var base = listBaseGameEntryIds();
		return [for (id in listEntryIds()) if(!base.contains(id)) id];
	}

	/**
	 * The tutorial's level (0.9), which there always is.
	 */
	public function fetchDefault():Level
	{
		var level:Level = fetchEntry('tutorial');
		if(level == null) throw 'Default level was null! This should not happen!';
		return level;
	}

	/**
	 * The level a song is on (0.9), null when it's on none. A song on more than one is on the last one listed, like on V-Slice.
	 */
	public function fetchEntryBySongId(songId:String):Level
	{
		if(songId == null) return null;
		var found:String = null;
		for (id in listEntryIds())
		{
			var level:Level = fetchEntry(id);
			if(level != null && level.getSongs().contains(songId)) found = id;
		}
		return (found != null) ? fetchEntry(found) : null;
	}

	public function listSortedLevelIds():Array<String>
	{
		var ids = listEntryIds();
		ids.sort(funkin.util.SortUtil.defaultsThenAlphabetically.bind(listBaseGameEntryIds()));
		return ids;
	}
}
