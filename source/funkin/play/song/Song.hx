package funkin.play.song;

import funkin.data.song.SongData.SongEventData;
import funkin.data.song.SongData.SongNoteData;
import funkin.data.song.SongData.SongOffsets;
import funkin.data.song.SongData.SongTimeChange;

/**
 * What V-Slice song scripts extend. The script whose id is the one of the song being played receives its events,
 * the one made for the variation being played (`super('song', {variation: 'erect'})`) if there is one.
 *
 * What V-Slice's songs know about their variations, difficulties and audio is read from the song's V-Slice files (its metadata and chart
 * of each variation), of the mod being played or of the first other one that has the song.
 */
class Song extends funkin.modding.ScriptedBase
{
	/**
	 * What a song's scripts load first (0.9 calls it to cache them, a script's own calls this one and adds its things). Nothing
	 * here: the engine loads things as they're used.
	 */
	public static function queryAssets(type:Dynamic, entryId:String, ?params:Dynamic):Array<Dynamic> return [];

	// (V-Slice's defaults for what a song's file leaves out)
	public static final DEFAULT_SONGNAME:String = 'Unknown';
	public static final DEFAULT_ARTIST:String = 'Unknown';
	public static final DEFAULT_TIMEFORMAT:String = 'ms';
	public static final DEFAULT_DIVISIONS:Null<Int> = null;
	public static final DEFAULT_LOOPED:Bool = false;
	public static final DEFAULT_STAGE:String = 'mainStage';
	public static final DEFAULT_SCROLLSPEED:Float = 1.0;

	// (V-Slice's order of difficulties and variations: these first, the rest alphabetically)
	static final DIFFICULTY_ORDER:Array<String> = ['easy', 'normal', 'hard', 'erect', 'nightmare'];
	static final VARIATION_ORDER:Array<String> = ['default', 'erect', 'pico', 'bf'];

	public var id(default, null):String;
	public var variation(default, null):String = 'default';

	/**
	 * Name shown on the menus, filled in for the song being played.
	 */
	public var songName:String = null;

	/**
	 * If the song's scores count (V-Slice's: false for one made by a script that isn't a real song).
	 */
	public var validScore:Bool = true;
	public var songArtist:String = null;
	public var charter:String = null;

	public function new(id:String, ?params:Dynamic)
	{
		this.id = id;
		if(params != null && params.variation != null) variation = params.variation;
	}

	/**
	 * V-Slice 0.9's: where the song is (`songState.is(SongState.Ending)`, `songState.currentStateId`): before the countdown,
	 * in it, playing or ending. Read from the song being played, see `SongStateMachine`.
	 */
	public var songState(get, never):SongStateMachine;
	var _songState:SongStateMachine = null;
	function get_songState():SongStateMachine
	{
		if(_songState == null) _songState = new SongStateMachine();
		return _songState;
	}

	/**
	 * If the song gets the "new" sticker on V-Slice's Freeplay, scripts say so by overriding it. Nothing here shows it yet.
	 */
	public function isSongNew(currentDifficulty:String, currentVariation:String):Bool
	{
		return false;
	}

	public function listAltInstrumentalIds(difficultyId:String, variationId:String):Array<String>
	{
		var difficulty:SongDifficulty = getDifficulty(difficultyId, variationId);
		if(difficulty == null || difficulty.characters == null || !Std.isOfType(difficulty.characters.altInstrumentals, Array)) return [];
		var list:Array<Dynamic> = difficulty.characters.altInstrumentals;
		return [for (inst in list) Std.string(inst)];
	}

	public function isDiscordRPCAnonymous():Bool
	{
		return false;
	}

	// ------------------------------------------------------------------------------------------
	// The song's files
	// ------------------------------------------------------------------------------------------

	/**
	 * A song made of the metadata and charts given instead of its files (V-Slice's, which its chart editor plays with): a new one of
	 * the song's script class if it has one and `includeScript`, its scores not counting unless `validScore`.
	 */
	public static function buildRaw(songId:String, metadata:Array<funkin.data.song.SongData.SongMetadata>, variation:String,
			charts:Map<String, funkin.data.song.SongData.SongChartData>, includeScript:Bool = true, validScore:Bool = false):Song
	{
		var result:Song = null;
		#if HSCRIPT_ALLOWED
		if(includeScript) result = backend.VSliceScripts.newSongScript(songId, variation);
		#end
		if(result == null) result = new Song(songId, {variation: variation});
		result.useRawData(metadata, charts);
		result.validScore = validScore;
		return result;
	}

	#if MODS_ALLOWED
	// (a song made by `buildRaw`: its data as it would be written on its files, read instead of them)
	var rawSong:backend.PolymodCompat.VSliceSong = null;
	var rawCharts:Map<String, Dynamic> = null;
	#end

	function useRawData(metadata:Array<funkin.data.song.SongData.SongMetadata>, charts:Map<String, funkin.data.song.SongData.SongChartData>):Void
	{
		#if MODS_ALLOWED
		var variations:Array<backend.PolymodCompat.VSliceVariation> = [];
		if(metadata != null)
		{
			for (meta in metadata)
			{
				if(meta == null) continue;
				var raw:Dynamic = haxe.Json.parse(meta.serialize(false));
				var variationId:String = (meta.variation != null && meta.variation.length > 0) ? meta.variation : 'default';
				var listed:Array<String> = metadataDifficulties(raw);
				variations.push({id: variationId, chartPath: null, metadataPath: null, metadata: raw, difficulties: listed});
			}
		}
		// (the default one first, like the files')
		variations.sort(function(a, b) return (a.id == 'default' ? 0 : 1) - (b.id == 'default' ? 0 : 1));

		var first:Dynamic = (variations.length > 0) ? variations[0].metadata : null;
		var opponent:Dynamic = (first != null && first.playData != null && first.playData.characters != null) ? first.playData.characters.opponent : null;
		rawSong = {id: id, name: (first != null && first.songName != null) ? first.songName : id, icon: (opponent != null) ? Std.string(opponent) : null,
			variations: variations};
		if(first != null && first.songName != null) songName = first.songName;

		rawCharts = [];
		if(charts != null)
			for (variationId => chart in charts)
				if(chart != null) rawCharts.set((variationId != null && variationId.length > 0) ? variationId : 'default', haxe.Json.parse(chart.serialize(false)));
		_difficulties = null;
		#end
	}

	#if MODS_ALLOWED
	// (the song's V-Slice data, found again each time: the mod being played can change)
	function songData():backend.PolymodCompat.VSliceSong
	{
		if(rawSong != null) return rawSong;
		var found = backend.PolymodCompat.findSong(id);
		return (found != null) ? found.song : null;
	}

	function variationData(?variationId:String):backend.PolymodCompat.VSliceVariation
	{
		var data = songData();
		if(data == null) return null;
		if(variationId == null || variationId.length < 1) variationId = 'default';
		for (variation in data.variations)
			if(variation.id == variationId) return variation;
		return null;
	}
	#end

	// The ones played if a variation isn't given: the one being played if it's this song, the default one otherwise
	function playedVariation():String
	{
		var chart = states.PlayState.SONG;
		if(chart != null && chart.vslice != null && chart.vslice.key == backend.Paths.formatToSongPath(id) && chart.vslice.variation != null)
			return chart.vslice.variation;
		return 'default';
	}

	function playedDifficulty():String
	{
		var chart = states.PlayState.SONG;
		if(chart != null && chart.vslice != null && chart.vslice.key == backend.Paths.formatToSongPath(id) && chart.vslice.difficulty != null)
			return chart.vslice.difficulty;
		return null;
	}

	/**
	 * The ids of the song's variations ("default", "erect", "pico"...).
	 */
	public var variations(get, never):Array<String>;
	function get_variations():Array<String>
	{
		#if MODS_ALLOWED
		var data = songData();
		if(data != null) return [for (variation in data.variations) variation.id];
		#end
		return ['default'];
	}

	/**
	 * Every difficulty of the song by variation, like V-Slice's: `difficulties.get('default').get('hard')` (YOURSELF's character
	 * changes read the characters of the one being played this way). Made the first time it's asked for.
	 */
	public var difficulties(get, never):Map<String, Map<String, SongDifficulty>>;
	var _difficulties:Map<String, Map<String, SongDifficulty>> = null;
	function get_difficulties():Map<String, Map<String, SongDifficulty>>
	{
		if(_difficulties != null) return _difficulties;
		_difficulties = new Map();
		for (variationId in variations)
		{
			var byId:Map<String, SongDifficulty> = new Map();
			for (diffId in listDifficulties(variationId, null, true, true))
			{
				var found:SongDifficulty = getDifficulty(diffId, variationId);
				if(found != null) byId.set(diffId, found);
			}
			_difficulties.set(variationId, byId);
		}
		return _difficulties;
	}

	/**
	 * V-Slice's metadata of each variation, by the variation's id (`_metadata.get('erect').playData.previewStart`): song scripts read
	 * what their file says from it. `_data` is the default variation's.
	 */
	public var _metadata(get, never):Map<String, Dynamic>;
	function get__metadata():Map<String, Dynamic>
	{
		var found:Map<String, Dynamic> = new Map();
		#if MODS_ALLOWED
		var data = songData();
		if(data != null)
			for (variation in data.variations)
				if(variation.metadata != null) found.set((variation.id != null) ? variation.id : 'default', withVariations(variation.metadata));
		#end
		return found;
	}

	// (a file with no list of variations has an empty one for the scripts. On a copy: the file's own is what the editors save)
	static function withVariations(metadata:Dynamic):Dynamic
	{
		if(metadata.playData == null || metadata.playData.songVariations != null) return metadata;
		metadata = Reflect.copy(metadata);
		metadata.playData = Reflect.copy(metadata.playData);
		metadata.playData.songVariations = [];
		return metadata;
	}

	public var _data(get, never):Dynamic;
	function get__data():Dynamic return _metadata.get('default');

	/**
	 * The metadata files of the song's variations, as they're written.
	 */
	public function getRawMetadata():Array<Dynamic>
	{
		#if MODS_ALLOWED
		var data = songData();
		if(data != null) return [for (variation in data.variations) if(variation.metadata != null) variation.metadata];
		#end
		return [];
	}

	static function metadataDifficulties(metadata:Dynamic):Array<String>
	{
		var list:Dynamic = (metadata != null && metadata.playData != null) ? metadata.playData.difficulties : null;
		return Std.isOfType(list, Array) ? [for (diff in (list:Array<Dynamic>)) if(diff != null) Std.string(diff)] : [];
	}

	static function sortBy(list:Array<String>, order:Array<String>):Array<String>
	{
		list.sort(function(a, b)
		{
			var ia:Int = order.indexOf(a), ib:Int = order.indexOf(b);
			if(ia >= 0 && ib >= 0) return ia - ib;
			if(ia >= 0) return -1;
			if(ib >= 0) return 1;
			return (a < b) ? -1 : ((a > b) ? 1 : 0);
		});
		return list;
	}

	/**
	 * The difficulties of one or more variations of the song, as their metadata lists them (V-Slice's).
	 */
	public function listDifficulties(?variationId:String, ?variationIds:Array<String>, showLocked:Bool = false, showHidden:Bool = false):Array<String>
	{
		if(variationIds == null) variationIds = [];
		if(variationId != null) variationIds.push(variationId);
		if(variationIds.length == 0) return [];

		var found:Array<String> = [];
		#if MODS_ALLOWED
		for (id in variationIds)
		{
			var variation = variationData(id);
			if(variation == null) continue;
			for (diff in metadataDifficulties(variation.metadata))
				if(!found.contains(diff)) found.push(diff);
		}
		#end
		return sortBy(found, DIFFICULTY_ORDER);
	}

	/**
	 * The difficulties with the variation after them ("easy", "normal-pico"...), the way V-Slice named them before 0.5.
	 */
	public function listSuffixedDifficulties(variationIds:Array<String>, ?showLocked:Bool, ?showHidden:Bool):Array<String>
	{
		var result:Array<String> = [];
		for (variation in variationIds)
			for (diff in listDifficulties(variation, null, showLocked == true, showHidden == true))
				result.push((variation != 'default' && variation != 'erect') ? '$diff-$variation' : diff);
		return sortBy(result, DIFFICULTY_ORDER);
	}

	/**
	 * If one of the variations has that difficulty on its chart file (the ones the metadata doesn't list, like "picospeaker", too).
	 */
	public function hasDifficulty(diffId:String, ?variationId:String, ?variationIds:Array<String>):Bool
	{
		if(variationIds == null) variationIds = [];
		if(variationId != null) variationIds.push(variationId);
		for (id in variationIds)
			if(getDifficulty(diffId, id) != null) return true;
		return false;
	}

	public function isDifficultyVisible(diffId:String, variationId:String):Bool
	{
		#if MODS_ALLOWED
		var variation = variationData(variationId);
		return variation != null && metadataDifficulties(variation.metadata).contains(diffId);
		#else
		return false;
		#end
	}

	/**
	 * The variations whose player is one of the character's (Character Select's), all of them without one.
	 */
	public function getVariationsByCharacter(?char:funkin.ui.freeplay.charselect.PlayableCharacter):Array<String>
	{
		var result:Array<String> = [];
		#if MODS_ALLOWED
		var data = songData();
		if(data != null)
		{
			for (variation in data.variations)
			{
				if(char == null)
				{
					result.push(variation.id);
					continue;
				}
				var metadata:Dynamic = variation.metadata;
				var player:Dynamic = (metadata != null && metadata.playData != null && metadata.playData.characters != null) ? metadata.playData.characters.player : null;
				if(player != null && char.shouldShowCharacter(Std.string(player))) result.push(variation.id);
			}
		}
		#end
		if(result.length == 0 && char == null) result.push('default');
		return sortBy(result, VARIATION_ORDER);
	}

	public function getVariationsByCharacterId(?charId:String):Array<String>
	{
		var player = (charId != null) ? funkin.data.freeplay.player.PlayerRegistry.instance.fetchEntry(charId) : null;
		return getVariationsByCharacter(player);
	}

	/**
	 * The first of the variations (the character's, if it's given one) that has the difficulty.
	 */
	public function getFirstValidVariation(?diffId:String, ?currentCharacter:funkin.ui.freeplay.charselect.PlayableCharacter,
			?possibleVariations:Array<String>):Null<String>
	{
		if(possibleVariations == null) possibleVariations = getVariationsByCharacter(currentCharacter);
		if(diffId == null) diffId = listDifficulties(null, possibleVariations)[0];
		for (variationId in possibleVariations)
			if(getDifficulty(diffId, variationId) != null) return variationId;
		return null;
	}

	/**
	 * Each difficulty's album, by the difficulty.
	 */
	public function listAlbums(variation:String):Map<String, String>
	{
		var result:Map<String, String> = [];
		for (variationId in variations)
		{
			for (diff in listDifficulties(variationId))
			{
				var difficulty:SongDifficulty = getDifficulty(diff, variationId);
				if(difficulty != null && difficulty.album != null) result.set(diff, difficulty.album);
			}
		}
		return result;
	}

	public function getStickerPackId(diffId:String, variation:String):Null<String>
	{
		var difficulty:SongDifficulty = getDifficulty(diffId, variation);
		return (difficulty != null) ? difficulty.stickerPack : null;
	}

	/**
	 * The loading screen the song asks for (0.9's metadata `loadingScreen`), "default" when it doesn't. Scripted songs can give a
	 * `TransitionType` instead.
	 */
	public function getLoadingScreenType(diffId:String, variation:String, ?fadeIn:Dynamic, ?fadeOut:Dynamic):Dynamic
	{
		var difficulty:SongDifficulty = getDifficulty(diffId, variation);
		return (difficulty != null && difficulty.loadingScreen != null) ? difficulty.loadingScreen : 'default';
	}

	public function getAlbumId(diffId:String, variation:String):String
	{
		var difficulty:SongDifficulty = getDifficulty(diffId, variation);
		return (difficulty != null && difficulty.album != null) ? difficulty.album : '';
	}

	/**
	 * The instrumental a difficulty plays when no other one was picked: its metadata's `instrumental` ("" for "Inst.ogg").
	 */
	public function getBaseInstrumentalId(difficultyId:String, variationId:String):String
	{
		var difficulty:SongDifficulty = getDifficulty(difficultyId, variationId);
		if(difficulty == null || difficulty.characters == null || difficulty.characters.instrumental == null) return '';
		return Std.string(difficulty.characters.instrumental);
	}

	// (charts are read from their files each time they're asked for: nothing to load ahead or let go of)
	public function cacheCharts(force:Bool = false):Void {}
	public function clearCharts():Void {}

	/**
	 * A difficulty of the song, as it's on its chart file, with what V-Slice fills in from the variation's metadata. It doesn't have
	 * to be one the metadata lists: the base game keeps when things happen on some of its stages on a difficulty called "picospeaker".
	 * Null if the song doesn't have it.
	 *
	 * @param variations 	Variations to look in, the first one that has it.
	 */
	public function getDifficulty(?diffId:String, ?variation:String, ?variations:Array<String>):SongDifficulty
	{
		#if MODS_ALLOWED
		if(variations == null) variations = [(variation != null && variation.length > 0) ? variation : playedVariation()];
		if(diffId == null) diffId = playedDifficulty();
		if(diffId == null) diffId = listDifficulties(null, variations.copy())[0];
		if(diffId == null) return null;

		for (variationId in variations)
		{
			var found:SongDifficulty = readDifficulty(diffId, variationId);
			if(found != null) return found;
		}
		#end
		return null;
	}

	#if MODS_ALLOWED
	function readDifficulty(diffId:String, variationId:String):SongDifficulty
	{
		var variation = variationData(variationId);
		var file:Dynamic = (rawCharts != null) ? ((variation != null) ? rawCharts.get(variation.id) : null)
			: backend.PolymodCompat.readVariationChart(variation);
		var raw:Dynamic = (file != null && file.notes != null) ? Reflect.field(file.notes, diffId) : null;
		if(!Std.isOfType(raw, Array)) return null;

		var notes:Array<SongNoteData> = [];
		for (note in (raw:Array<Dynamic>))
		{
			if(note == null || note.t == null) continue;
			var kind:String = (note.k != null) ? Std.string(note.k) : '';
			notes.push(new SongNoteData(note.t, (note.d != null) ? Std.int(note.d) : 0, (note.l != null) ? note.l : 0, kind,
				Std.isOfType(note.p, Array) ? note.p : null));
		}
		var difficulty:SongDifficulty = new SongDifficulty(this, diffId, variation.id, notes);

		var metadata:Dynamic = variation.metadata;
		if(metadata != null)
		{
			if(metadata.songName != null) difficulty.songName = metadata.songName;
			if(metadata.artist != null) difficulty.songArtist = metadata.artist;
			difficulty.charter = metadata.charter;
			if(metadata.timeFormat != null) difficulty.timeFormat = metadata.timeFormat;
			difficulty.divisions = metadata.divisions;
			difficulty.looped = (metadata.looped == true);
			if(metadata.generatedBy != null) difficulty.generatedBy = metadata.generatedBy;
			difficulty.offsets = readOffsets(metadata.offsets);
			difficulty.timeChanges = readTimeChanges(metadata.timeChanges);
			if(metadata.playData != null)
			{
				var play:Dynamic = metadata.playData;
				if(play.stage != null) difficulty.stage = play.stage;
				if(play.noteStyle != null) difficulty.noteStyle = play.noteStyle;
				difficulty.characters = SongDifficulty.readCharacters(play.characters);
				difficulty.album = play.album;
				difficulty.stickerPack = play.stickerPack;
				difficulty.loadingScreen = play.loadingScreen;
				difficulty.discordRPCImage = play.discordRPCImage;
				if(play.ratings != null && Reflect.hasField(play.ratings, diffId))
					difficulty.difficultyRating = Std.int(Reflect.field(play.ratings, diffId));
			}
		}

		if(file.scrollSpeed != null && Reflect.hasField(file.scrollSpeed, diffId)) difficulty.scrollSpeed = Reflect.field(file.scrollSpeed, diffId);
		else if(file.scrollSpeed != null && Reflect.hasField(file.scrollSpeed, 'default')) difficulty.scrollSpeed = Reflect.field(file.scrollSpeed, 'default');
		if(Std.isOfType(file.events, Array))
		{
			difficulty.events = [for (event in (file.events:Array<Dynamic>)) if(event != null && event.t != null)
				new SongEventData(event.t, (event.e != null) ? Std.string(event.e) : '', event.v)];
		}
		return difficulty;
	}
	#end

	static function readOffsets(raw:Dynamic):SongOffsets
	{
		if(raw == null) return new SongOffsets();

		var altInstrumentals:Map<String, Float> = [];
		if(raw.altInstrumentals != null)
			for (key in Reflect.fields(raw.altInstrumentals)) altInstrumentals.set(key, Reflect.field(raw.altInstrumentals, key));

		var vocals:Map<String, Float> = [];
		if(raw.vocals != null)
			for (key in Reflect.fields(raw.vocals)) vocals.set(key, Reflect.field(raw.vocals, key));

		var altVocals:Map<String, Map<String, Float>> = [];
		if(raw.altVocals != null)
		{
			for (inst in Reflect.fields(raw.altVocals))
			{
				var byChar:Map<String, Float> = [];
				var entry:Dynamic = Reflect.field(raw.altVocals, inst);
				if(entry != null) for (key in Reflect.fields(entry)) byChar.set(key, Reflect.field(entry, key));
				altVocals.set(inst, byChar);
			}
		}
		return new SongOffsets((raw.instrumental != null) ? raw.instrumental : 0, altInstrumentals, vocals, altVocals);
	}

	static function readTimeChanges(raw:Dynamic):Array<SongTimeChange>
	{
		if(!Std.isOfType(raw, Array)) return [];
		return [for (change in (raw:Array<Dynamic>)) if(change != null)
			new SongTimeChange((change.t != null) ? change.t : 0, (change.bpm != null) ? change.bpm : 100, (change.n != null) ? change.n : 4,
				(change.d != null) ? change.d : 4, (change.b != null) ? change.b : 0, Std.isOfType(change.bt, Array) ? change.bt : null)];
	}

	public function toString():String
	{
		return 'Song($id)';
	}
}

/**
 * V-Slice 0.9's states of a song (an `enum abstract` of texts there).
 */
class SongState
{
	public static final Idle:String = 'Idle';
	public static final Starting:String = 'Starting';
	public static final Playing:String = 'Playing';
	public static final Ending:String = 'Ending';
}

/**
 * The state a song is in (0.9's `song.songState`). On V-Slice the song moves itself from one to the other as its events come; here
 * it's what the engine's song is doing: before the countdown (or in a cutscene before it) it's `Idle`, in the countdown `Starting`,
 * then `Playing`, and `Ending` once it ended (or while the cutscene of its end plays). Asking it to change does nothing.
 */
class SongStateMachine
{
	public static final stateList:Array<String> = [SongState.Idle, SongState.Starting, SongState.Playing, SongState.Ending];

	public var id:String = 'Song';

	public function new() {}

	public var currentStateId(get, never):String;
	function get_currentStateId():String
	{
		var game:states.PlayState = states.PlayState.instance;
		if(game == null) return SongState.Idle;
		if(game.endingSong || (funkin.play.PlayState.instance != null && funkin.play.PlayState.instance.songEndCutscene)) return SongState.Ending;
		if(game.startingSong) return @:privateAccess game.startedCountdown ? SongState.Starting : SongState.Idle;
		return SongState.Playing;
	}

	/** (0.9 has the state as an object with its id; here it's only the id.) */
	public var currentState(get, never):String;
	function get_currentState():String return currentStateId;

	public function is(state:String):Bool return currentStateId == state;
	public function transition(state:String):Bool return is(state);
	public function canTransition(state:String):Bool return stateList.contains(state);
}

/**
 * One of the difficulties of a song: its notes and events, what its variation's metadata says, and its audio, the way V-Slice
 * scripts use them.
 */
class SongDifficulty
{
	public var song(default, null):Song;
	public var difficulty(default, null):String;
	public var variation(default, null):String;
	public var notes:Array<SongNoteData>;
	public var events:Array<SongEventData> = [];

	// (what V-Slice reads from the variation's metadata)
	public var songName:String = Song.DEFAULT_SONGNAME;
	public var songArtist:String = Song.DEFAULT_ARTIST;
	public var charter:String = null;
	public var timeFormat:String = Song.DEFAULT_TIMEFORMAT;
	public var divisions:Null<Int> = null;
	public var looped:Bool = false;
	public var generatedBy:String = 'Vortex Engine';
	public var offsets:SongOffsets = new SongOffsets();
	public var timeChanges:Array<SongTimeChange> = [];
	public var stage:String = Song.DEFAULT_STAGE;
	public var noteStyle:String = 'funkin';
	public var characters:Dynamic = null;
	public var scrollSpeed:Float = Song.DEFAULT_SCROLLSPEED;
	public var difficultyRating:Int = 0;
	public var album:Null<String> = null;
	public var stickerPack:Null<String> = null;
	public var loadingScreen:Null<String> = null;
	public var discordRPCImage:Null<String> = null;

	/**
	 * (`notes`: V-Slice 0.9 makes one with three arguments, its notes put later)
	 */
	public function new(song:Song, difficulty:String, variation:String, ?notes:Array<SongNoteData>)
	{
		this.song = song;
		this.difficulty = difficulty;
		this.variation = variation;
		this.notes = notes;
	}

	public function clearChart():Void
	{
		notes = null;
	}

	public function getStartingBPM():Float
	{
		return (timeChanges.length > 0) ? timeChanges[0].bpm : 0;
	}

	public function getEvents():Array<SongEventData>
	{
		return events;
	}

	// ------------------------------------------------------------------------------------------
	// Audio
	// ------------------------------------------------------------------------------------------

	// (the variation's suffix of the audio files: "-erect", nothing for the default one)
	function variationSuffix():String
		return (variation != null && variation != '' && variation != 'default') ? '-$variation' : '';

	/**
	 * The instrumental: one of the alternate ones if it's given one of them, the difficulty's own otherwise. A loaded sound (where
	 * V-Slice gives its path), which `FunkinSound.load()` takes.
	 */
	public function getInstPath(instrumental:String = ''):openfl.media.Sound
	{
		if(characters == null) return funkin.Paths.inst(song.id);

		var alts:Array<Dynamic> = Std.isOfType(characters.altInstrumentals, Array) ? characters.altInstrumentals : [];
		if(instrumental != null && instrumental != '' && alts.contains(instrumental)) return funkin.Paths.inst(song.id, '-$instrumental');

		var own:String = (characters.instrumental != null) ? Std.string(characters.instrumental) : '';
		return (own != '') ? funkin.Paths.inst(song.id, '-$own') : funkin.Paths.inst(song.id);
	}

	// (sounds are loaded when they're asked for and kept by the game: "caching" one is loading it)
	public function cacheInst(instrumental:String = ''):Void
	{
		getInstPath(instrumental);
	}

	/**
	 * Plays an instrumental as the music (`instId` "erect" is "Inst-erect.ogg").
	 */
	public function playInst(?volume:Dynamic, instId:String = '', looped:Bool = false):Void
	{
		// (0.9's is `playInst(instId)`, at full volume and not looped; 0.8's `(volume, instId, looped)`)
		if(Std.isOfType(volume, String))
		{
			instId = volume;
			volume = null;
		}
		if(volume == null) volume = 1.0;
		var suffix:String = (instId != null && instId != '') ? '-$instId' : '';
		var sound:openfl.media.Sound = (suffix != '') ? funkin.Paths.inst(song.id, suffix) : getInstPath();
		if(sound == null) return;

		var music:funkin.audio.FunkinSound = funkin.audio.FunkinSound.load(sound, volume, looped, false, true, false, null, null, true);
		if(music == null) return;
		if(FlxG.sound.music != null && FlxG.sound.music != music) FlxG.sound.music.stop();
		FlxG.sound.music = music;
		// (the music is updated by the sound system itself, not as one more of the list: it would be updated twice)
		FlxG.sound.list.remove(music);
	}

	public function cacheVocals():Void
	{
		buildVoiceList();
	}

	/**
	 * The vocal tracks of both sides (the player's, then the opponent's), or the single "Voices" track of songs with one.
	 */
	public function buildVoiceList():Array<openfl.media.Sound>
	{
		var result:Array<openfl.media.Sound> = buildPlayerVoiceList().concat(buildOpponentVoiceList());
		if(result.length == 0)
		{
			var single:openfl.media.Sound = funkin.Paths.voices(song.id, variationSuffix());
			if(single == null) single = funkin.Paths.voices(song.id, '');
			if(single != null) result.push(single);
		}
		return result;
	}

	public function buildPlayerVoiceList():Array<openfl.media.Sound>
		return sideVoices(true);

	public function buildOpponentVoiceList():Array<openfl.media.Sound>
		return sideVoices(false);

	/**
	 * The characters of a song's metadata with V-Slice's values for what it doesn't have (`SongCharacterData`): a song without a
	 * girlfriend has "" there, not null, which scripts use as it is (as the key of a map, `[girlfriend => ...]`).
	 */
	public static function readCharacters(data:Dynamic):Dynamic
	{
		if(data == null) return null;
		var full:Dynamic = Reflect.copy(data);
		for (name in ['player', 'girlfriend', 'opponent', 'instrumental'])
			if(Reflect.field(full, name) == null) Reflect.setField(full, name, '');
		if(full.altInstrumentals == null) full.altInstrumentals = [];
		return full;
	}

	// V-Slice's: the metadata's list of voices if all of them are there, otherwise the character's ("Voices-bf-car-erect", then
	// "Voices-bf-erect" taking the last part of its name off, and the same without the variation)
	function sideVoices(player:Bool):Array<openfl.media.Sound>
	{
		if(characters == null) return [];
		var suffix:String = variationSuffix();

		var listed:Dynamic = player ? characters.playerVocals : characters.opponentVocals;
		if(Std.isOfType(listed, Array))
		{
			var sounds:Array<openfl.media.Sound> = [];
			var all:Bool = true;
			for (id in (listed:Array<Dynamic>))
			{
				var sound:openfl.media.Sound = funkin.Paths.voices(song.id, '-$id$suffix');
				if(sound == null) all = false;
				else sounds.push(sound);
			}
			if(all && sounds.length > 0) return sounds;
		}

		var charId:Dynamic = player ? characters.player : characters.opponent;
		if(charId == null) return [];
		for (withSuffix in [suffix, ''])
		{
			var id:String = Std.string(charId);
			while (id != '')
			{
				var sound:openfl.media.Sound = funkin.Paths.voices(song.id, '-$id$withSuffix');
				if(sound != null) return [sound];
				id = id.split('-').slice(0, -1).join('-');
			}
			if(withSuffix == '') break;
		}
		return [];
	}

	/**
	 * The vocals of both sides as one thing, which a script can give to the song (`PlayState.instance.vocals = ...buildVocals()`).
	 */
	public function buildVocals(?instId:String = ''):funkin.audio.VoicesGroup
	{
		var result:funkin.audio.VoicesGroup = new funkin.audio.VoicesGroup();

		for (sound in buildPlayerVoiceList())
			result.addPlayerVoice(funkin.audio.FunkinSound.load(sound, 1.0, false, false, false, false, null, null, true));
		for (sound in buildOpponentVoiceList())
			result.addOpponentVoice(funkin.audio.FunkinSound.load(sound, 1.0, false, false, false, false, null, null, true));

		if(result.members.length == 0)
		{
			var single:openfl.media.Sound = funkin.Paths.voices(song.id, variationSuffix());
			if(single != null) result.addPlayerVoice(funkin.audio.FunkinSound.load(single, 1.0, false, false, false, false, null, null, true));
		}

		if(result.members.length == 1)
		{
			result.legacyVoiceSystem = true;
			result.legacyVoiceUsesPlayer = result.getPlayerVoice(0) != null;
		}

		var inst:String = (instId != null && instId != '') ? instId : null;
		if(characters != null)
		{
			result.playerVoicesOffset = offsets.getVocalOffset(Std.string(characters.player), inst);
			result.opponentVoicesOffset = offsets.getVocalOffset(Std.string(characters.opponent), inst);
		}
		return result;
	}

	public function toString():String
	{
		return 'SongDifficulty($difficulty, $variation)';
	}
}
