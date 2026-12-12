package funkin.data.song;

import funkin.data.song.SongData.SongMetadata;
import funkin.data.song.SongData.SongChartData;
import funkin.data.song.migrator.SongData_v2_0_0.SongMetadata_v2_0_0;
import funkin.data.song.migrator.SongData_v2_1_0.SongMetadata_v2_1_0;
import funkin.data.song.migrator.SongDataMigrator;
import funkin.util.VersionUtil;
import thx.semver.Version;

/**
 * Where V-Slice scripts ask about the songs: the one being played, and the ones of the V-Slice mods that are on and of the base game
 * (scripts of menus open them with `LoadingState.loadPlayState()`). Also reads the data files music can come with.
 */
class SongRegistry
{
	public static var instance:SongRegistry = new SongRegistry();
	public static function get_instance():SongRegistry return instance;

	// (the versions of V-Slice's song files it reads)
	public static final SONG_METADATA_VERSION:String = '2.2.9';
	public static final SONG_METADATA_VERSION_RULE:String = '2.2.x';
	public static final SONG_CHART_DATA_VERSION:String = '2.0.0';
	public static final SONG_CHART_DATA_VERSION_RULE:String = '2.0.x';
	public static final SONG_MUSIC_DATA_VERSION:String = '2.0.0';
	public static final SONG_MUSIC_DATA_VERSION_RULE:String = '2.0.x';
	public static var DEFAULT_GENERATEDBY(get, never):String;
	static function get_DEFAULT_GENERATEDBY():String return 'Vortex Engine';

	public function new() {}

	/**
	 * The song with that id, null if there's none: the one being played is the one PlayState has, the others are found on the mods.
	 */
	public function fetchEntry(id:String, ?params:Dynamic):funkin.play.song.Song
	{
		if(id == null) return null;

		var variation:String = params != null && params.variation != null ? params.variation : 'default';
		var game:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(game != null && game.currentSong != null && game.currentSong.variation == variation
			&& backend.Paths.formatToSongPath(game.currentSong.id) == backend.Paths.formatToSongPath(id))
			return game.currentSong;

		#if HSCRIPT_ALLOWED
		var scripted = backend.VSliceScripts.registeredSong(id, variation);
		if(scripted != null) return scripted;
		#end

		#if MODS_ALLOWED
		for (mod in backend.PolymodCompat.songMods())
		{
			var data:backend.PolymodCompat.VSliceSong = backend.PolymodCompat.getSong(mod, id);
			if(data == null) continue;

			var song:funkin.play.song.Song = new funkin.play.song.Song(data.id);
			song.songName = data.name;
			return song;
		}
		#end
		return null;
	}

	public function hasEntry(id:String):Bool
	{
		return fetchEntry(id) != null;
	}

	public function listEntryIds():Array<String>
	{
		var ids:Array<String> = [];
		var game:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(game != null && game.currentSong != null) ids.push(game.currentSong.id);

		#if MODS_ALLOWED
		for (mod in backend.PolymodCompat.songMods())
			for (song in backend.PolymodCompat.listSongs(mod))
				if(!ids.contains(song.id)) ids.push(song.id);
		#end
		return ids;
	}

	public function listAllDifficulties(characterId:String):Array<String>
	{
		var player = funkin.data.freeplay.player.PlayerRegistry.instance.fetchEntry(characterId);
		var result:Array<String> = [];
		if(player != null)
		{
			for (id in listEntryIds())
			{
				var song = fetchEntry(id);
				if(song == null) continue;
				for (difficulty in song.listDifficulties(null, song.getVariationsByCharacter(player)))
					if(!result.contains(difficulty)) result.push(difficulty);
			}
		}
		if(result.length == 0) return funkin.util.Constants.DEFAULT_DIFFICULTY_LIST.copy();
		result.sort(funkin.util.SortUtil.defaultsThenAlphabetically.bind(funkin.util.Constants.DEFAULT_DIFFICULTY_LIST_FULL));
		return result;
	}

	/**
	 * The data file of a music ("music/(id)/(id)-metadata.json"): its name, its artist and mostly its tempo (`timeChanges`),
	 * which scripts give to a Conductor of their own to do things on the beat of a cutscene's music. Null if there's none.
	 */
	public function parseMusicData(id:String, ?variation:String):Dynamic
	{
		if(id == null) return null;

		var suffix:String = (variation != null && variation.length > 0 && variation != 'default') ? '-$variation' : '';
		for (key in ['music/$id/$id-metadata$suffix.json', 'music/$id-metadata$suffix.json'])
		{
			var raw:String = backend.Paths.getTextFromFile(key);
			if(raw == null) continue;

			try
			{
				if(raw.fastCodeAt(0) == 0xFEFF) raw = raw.substr(1);
				return haxe.Json.parse(raw);
			}
			catch(e:Dynamic)
			{
				trace('Could not read "$key": $e');
			}
		}
		return null;
	}

	static function metadataText(id:String, variation:String):String
	{
		#if MODS_ALLOWED
		if(id == null) return null;
		var suffix = variation == null || variation == 'default' ? '' : '-' + variation;
		return songFileText('data/songs/$id/$id-metadata$suffix.json');
		#else
		return null;
		#end
	}

	#if MODS_ALLOWED
	// Where each song file was found, in the first mod that has it ("" for nowhere). Scripts ask about files of mixes that may not
	// be there over and over (one asks for every song of every week, for each mix, each time a key is pressed): each was a look
	// through every mod and its libraries, and the game stood still for seconds
	static var located:Map<String, String> = [];

	/**
	 * Forgets where the songs' files were found (the mods changed).
	 */
	public static function forgetFiles():Void
		located = [];

	static function songFileText(key:String):String
	{
		var path:String = located.get(key);
		if(path == null)
		{
			path = '';
			for (mod in backend.PolymodCompat.songMods())
			{
				var found = backend.PolymodCompat.findFile(mod, key);
				if(found != null)
				{
					path = found;
					break;
				}
			}
			located.set(key, path);
		}
		if(path.length < 1) return null;
		try
		{
			var text = sys.io.File.getContent(path);
			if(text.fastCodeAt(0) == 0xFEFF) text = text.substr(1);
			return backend.PolymodMerge.applyToPath(path, text);
		}
		catch(e:Dynamic) {}
		return null;
	}
	#end

	public function fetchEntryMetadataVersion(id:String, ?variation:String):Null<Version>
	{
		return VersionUtil.getVersionFromJSON(metadataText(id, variation));
	}

	public function parseEntryMetadata(id:String, ?variation:String):Null<SongMetadata>
	{
		return parseEntryMetadataRaw(metadataText(id, variation), id, variation);
	}

	public function parseEntryMetadataRaw(contents:String, ?fileName:String = 'raw', ?variation:String):Null<SongMetadata>
	{
		if(contents == null) return null;
		var parser = new json2object.JsonParser<SongMetadata>();
		parser.ignoreUnknownVariables = true;
		parser.fromJson(contents, fileName);
		if(parser.errors.length > 0) return null;
		parser.value.variation = variation == null ? 'default' : variation;
		return parser.value;
	}

	public function parseEntryMetadataWithMigration(id:String, variation:String, version:Version):Null<SongMetadata>
	{
		return parseEntryMetadataRawWithMigration(metadataText(id, variation), id, version, variation);
	}

	public function parseEntryMetadataRawWithMigration(contents:String, ?fileName:String = 'raw', version:Version, ?variation:String):Null<SongMetadata>
	{
		if(contents == null) return null;
		if(VersionUtil.validateVersion(version, SONG_METADATA_VERSION_RULE))
			return parseEntryMetadataRaw(contents, fileName, variation);
		if(VersionUtil.validateVersion(version, '2.1.x'))
		{
			var parser = new json2object.JsonParser<SongMetadata_v2_1_0>();
			parser.ignoreUnknownVariables = true;
			parser.fromJson(contents, fileName);
			return parser.errors.length == 0 ? SongDataMigrator.migrate_SongMetadata_v2_1_0(parser.value) : null;
		}
		if(VersionUtil.validateVersion(version, '2.0.x'))
		{
			var parser = new json2object.JsonParser<SongMetadata_v2_0_0>();
			parser.ignoreUnknownVariables = true;
			parser.fromJson(contents, fileName);
			return parser.errors.length == 0 ? SongDataMigrator.migrate_SongMetadata_v2_0_0(parser.value) : null;
		}
		throw 'Unsupported song metadata version for "$fileName": $version';
	}

	// ------------------------------------------------------------------------------------------
	// Charts ("data/songs/(id)/(id)-chart.json"), read the way V-Slice's registry does: the song's mod first, then the others and the base game's
	// ------------------------------------------------------------------------------------------

	static function chartText(id:String, variation:String):String
	{
		#if MODS_ALLOWED
		if(id == null) return null;
		var suffix = variation == null || variation == 'default' ? '' : '-' + variation;
		return songFileText('data/songs/$id/$id-chart$suffix.json');
		#else
		return null;
		#end
	}

	/**
	 * A chart file read straight into its classes, a few times quicker than json2object's reader (a chart of thousands of notes took
	 * it about 40 milliseconds). Null for anything that isn't plainly a chart of V-Slice's format, which json2object's reader goes
	 * through instead, with what it says about it.
	 */
	static function quickChart(contents:String):SongChartData
	{
		try
		{
			var raw:Dynamic = haxe.Json.parse(contents);
			if(raw == null || !Std.isOfType(raw.version, String) || !Std.isOfType(raw.events, Array) || raw.scrollSpeed == null
				|| raw.notes == null || Std.isOfType(raw.notes, Array) || !Std.isOfType(raw.generatedBy, String)) return null;

			var scrollSpeed:Map<String, Float> = [];
			for (diff in Reflect.fields(raw.scrollSpeed))
			{
				var speed:Dynamic = Reflect.field(raw.scrollSpeed, diff);
				if(!Std.isOfType(speed, Float)) return null;
				scrollSpeed.set(diff, speed);
			}

			var events:Array<funkin.data.song.SongData.SongEventData> = [];
			for (event in (raw.events:Array<Dynamic>))
			{
				if(event == null || !Std.isOfType(event.t, Float) || !Std.isOfType(event.e, String)) return null;
				events.push(new funkin.data.song.SongData.SongEventData(event.t, event.e, event.v));
			}

			var notes:Map<String, Array<funkin.data.song.SongData.SongNoteData>> = [];
			for (diff in Reflect.fields(raw.notes))
			{
				var list:Dynamic = Reflect.field(raw.notes, diff);
				if(!Std.isOfType(list, Array)) return null;
				var parsed:Array<funkin.data.song.SongData.SongNoteData> = [];
				for (note in (list:Array<Dynamic>))
				{
					if(note == null || !Std.isOfType(note.t, Float) || !Std.isOfType(note.d, Int)) return null;
					var length:Float = Std.isOfType(note.l, Float) ? note.l : 0;
					var kind:String = Std.isOfType(note.k, String) ? note.k : '';
					var params:Array<Dynamic> = Std.isOfType(note.p, Array) ? note.p : null;
					parsed.push(new funkin.data.song.SongData.SongNoteData(note.t, note.d, length, kind, params));
				}
				notes.set(diff, parsed);
			}

			var chart:SongChartData = new SongChartData(scrollSpeed, events, notes);
			chart.version = Std.string(raw.version);
			chart.generatedBy = raw.generatedBy;
			return chart;
		}
		catch(e:Dynamic) {}
		return null;
	}

	public function fetchEntryChartVersion(id:String, ?variation:String):Null<Version>
	{
		return VersionUtil.getVersionFromJSON(chartText(id, variation));
	}

	public function parseEntryChartData(id:String, ?variation:String):Null<SongChartData>
	{
		return parseEntryChartDataRaw(chartText(id, variation), id, variation);
	}

	public function parseEntryChartDataRaw(contents:String, ?fileName:String = 'raw', ?variation:String):Null<SongChartData>
	{
		if(contents == null) return null;
		var quick:SongChartData = quickChart(contents);
		if(quick != null)
		{
			quick.variation = variation == null ? 'default' : variation;
			return quick;
		}
		var parser = new json2object.JsonParser<SongChartData>();
		parser.ignoreUnknownVariables = true;
		parser.fromJson(contents, fileName);
		if(parser.errors.length > 0)
		{
			trace('Could not read the chart "$fileName": ' + [for (error in parser.errors) json2object.ErrorUtils.convertError(error)].join(', '));
			return null;
		}
		parser.value.variation = variation == null ? 'default' : variation;
		return parser.value;
	}

	public function parseEntryChartDataWithMigration(id:String, ?variation:String, version:Version):Null<SongChartData>
	{
		return parseEntryChartDataRawWithMigration(chartText(id, variation), id, version, variation);
	}

	public function parseEntryChartDataRawWithMigration(contents:String, ?fileName:String = 'raw', version:Version, ?variation:String):Null<SongChartData>
	{
		if(version == null || VersionUtil.validateVersion(version, SONG_CHART_DATA_VERSION_RULE))
			return parseEntryChartDataRaw(contents, fileName, variation);
		throw 'Chart entry $fileName:$variation does not support migration to version $SONG_CHART_DATA_VERSION_RULE.';
	}

	// (V-Slice's registries read a song's data file with these: for songs it's their metadata)
	public function parseEntryData(id:String):Null<SongMetadata> return parseEntryMetadata(id);
	public function parseEntryDataRaw(contents:String, ?fileName:String):Null<SongMetadata> return parseEntryMetadataRaw(contents, fileName);

	/**
	 * If the song (or that variation of it, with `params.variation`) has a script of its own.
	 */
	public function isScriptedEntry(id:String, ?params:Dynamic):Bool
		return getScriptedEntryClassName(id, params) != null;

	public function getScriptedEntryClassName(id:String, ?params:Dynamic):Null<String>
	{
		#if HSCRIPT_ALLOWED
		var variation:String = (params != null && params.variation != null) ? Std.string(params.variation) : 'default';
		return backend.VSliceScripts.songScriptClassName(id, variation);
		#else
		return null;
		#end
	}

	/**
	 * The songs of the base game, and the ones of the mods.
	 */
	public function listBaseGameEntryIds():Array<String>
	{
		#if MODS_ALLOWED
		return [for (song in backend.PolymodCompat.listSongs(backend.PolymodCompat.BASE_MOD)) song.id];
		#else
		return [];
		#end
	}

	public function listModdedEntryIds():Array<String>
	{
		var base:Array<String> = listBaseGameEntryIds();
		return [for (id in listEntryIds()) if(!base.contains(id)) id];
	}

	/**
	 * Reads the songs again (V-Slice's hot reload): what was read of their files is forgotten.
	 */
	public function loadEntries():Void
	{
		backend.PolymodCompat.clearCache();
	}

	public function parseMusicDataRaw(contents:String, ?fileName:String):Dynamic
	{
		try
		{
			return haxe.Json.parse(contents);
		}
		catch(e:Dynamic) {}
		return null;
	}
}
