package funkin.save;

/**
 * The part of V-Slice's save file scripts use, kept on the engine's own save.
 */
class Save
{
	/**
	 * Where V-Slice keeps its save (flixel's FlxSave): the engine's.
	 */
	// (V-Slice's versions of its save data)
	public static final SAVE_DATA_VERSION:thx.semver.Version = '2.1.1';
	public static final SAVE_DATA_VERSION_RULE:thx.semver.VersionRule = '>=2.1.0 <2.2.0';

	public static var system(get, never):flixel.util.FlxSave;
	static function get_system():flixel.util.FlxSave return FlxG.save;

	public static var instance(get, never):Save;
	static var _instance:Save = null;
	static function get_instance():Save
	{
		if(_instance == null) _instance = new Save();
		return _instance;
	}

	/**
	 * Where mods keep their own options, they stay saved between sessions.
	 */
	public var modOptions(get, never):Map<String, Dynamic>;
	var _modOptions:Map<String, Dynamic> = null;
	function get_modOptions():Map<String, Dynamic>
	{
		if(_modOptions == null)
		{
			_modOptions = new Map<String, Dynamic>();
			watchExit();

			// saved as a structure, which survives whatever the save file goes through
			var saved:Dynamic = FlxG.save.data.vsliceModOptions;
			if(saved != null)
				for (field in Reflect.fields(saved))
					_modOptions.set(field, Reflect.field(saved, field));
		}
		return _modOptions;
	}

	function new() {}

	public function flush():Void
	{
		keepModOptions();
		FlxG.save.flush();
	}

	/**
	 * Puts the mods' options in the engine's save, for its next flush. On V-Slice they're part of the save, and every time it's
	 * written they go with it: mods change them and never save them themselves. Here they go whenever the engine saves its
	 * settings, and when the game closes.
	 */
	public static function keepModOptions():Void
	{
		if(_instance == null || _instance._modOptions == null) return;

		var saved:Dynamic = {};
		for (key => value in _instance._modOptions)
			Reflect.setField(saved, key, value);
		FlxG.save.data.vsliceModOptions = saved;
	}

	static var watchingExit:Bool = false;

	// (once, when the options are first read: written to the save when the game closes)
	static function watchExit():Void
	{
		if(watchingExit || lime.app.Application.current == null) return;
		watchingExit = true;
		lime.app.Application.current.onExit.add(function(_)
		{
			if(_instance == null || _instance._modOptions == null) return;
			keepModOptions();
			FlxG.save.flush();
		});
	}

	public function getModOptions(modId:String):Dynamic
	{
		var options:Dynamic = modOptions.get(modId);
		if(options == null)
		{
			options = {};
			modOptions.set(modId, options);
		}
		return options;
	}

	public function setModOptions(modId:String, options:Dynamic):Void
	{
		modOptions.set(modId, options);
		flush();
	}

	/**
	 * If a week was finished. V-Slice's levels are Psych's weeks here, with the same name.
	 */
	public function hasBeatenLevel(levelId:String, ?difficultyList:Array<String>):Bool
	{
		#if UNLOCK_EVERYTHING
		return true;
		#else
		if(levelId == null) return false;
		var week = funkin.data.story.level.LevelRegistry.instance.weekName(levelId);
		var difficulties = difficultyList == null ? funkin.util.Constants.DEFAULT_DIFFICULTY_LIST : difficultyList;
		for (difficulty in difficulties)
			if(levelScore(week, difficulty) != null) return true;
		// Older saves can have just the completion flag, with no record of which difficulty was played.
		return difficultyList == null && states.StoryMenuState.weekCompleted.get(week) == true;
		#end
	}

	public function hasBeatenSong(songId:String, ?difficultyList:Array<String>, ?variation:String):Bool
	{
		if(difficultyList == null) difficultyList = funkin.util.Constants.DEFAULT_DIFFICULTY_LIST;
		for (difficulty in difficultyList)
			if(getSongScore(songId, difficulty, variation) != null) return true;
		return false;
	}

	/**
	 * The best score of a song on a difficulty, null if it was never played: `{score, tallies, accuracy}`. Older records have no saved tallies.
	 */
	public function getSongScore(songId:String, difficultyId:String = 'normal', ?variation:String):Dynamic
	{
		var key:String = backend.FreeplayData.readKey(scoreNameOf(songId, variation), difficultyId);
		if(!backend.Highscore.songScores.exists(key) || (backend.Highscore.songScores.get(key) <= 0 && !backend.Highscore.songTallies.exists(key))) return null;

		var accuracy:Float = backend.Highscore.songRating.exists(key) ? backend.Highscore.songRating.get(key) : 0;
		return {score: backend.Highscore.songScores.get(key), tallies: backend.Highscore.copyTallies(backend.Highscore.songTallies.get(key)), accuracy: accuracy};
	}

	/**
	 * If a song was ever played (0.9): on a difficulty, or on any of the usual ones of its variation when none is given.
	 */
	public function hasSongScore(songId:String, ?difficultyId:String, ?variation:String):Bool
	{
		if(variation == null || variation.length < 1) variation = 'default';
		if(difficultyId != null && difficultyId.length > 0) return getSongScore(songId, difficultyId, variation) != null;
		var difficulties:Array<String> = (variation == 'erect') ? ['erect', 'nightmare'] : ['easy', 'normal', 'hard'];
		for (difficulty in difficulties)
			if(getSongScore(songId, difficulty, variation) != null) return true;
		return false;
	}

	/**
	 * The best score of a week on a difficulty, null if it was never finished (see getSongScore()).
	 */
	public function getLevelScore(levelId:String, difficultyId:String = 'normal'):Dynamic
	{
		if(levelId == null) return null;
		return levelScore(funkin.data.story.level.LevelRegistry.instance.weekName(levelId), difficultyId);
	}

	static function levelScore(week:String, difficultyId:String):Dynamic
	{
		var key = backend.FreeplayData.getScoreKey(week, difficultyId);
		if(!backend.Highscore.weekScores.exists(key) || (backend.Highscore.weekScores.get(key) <= 0 && !backend.Highscore.weekTallies.exists(key))) return null;
		return {score: backend.Highscore.weekScores.get(key), tallies: backend.Highscore.copyTallies(backend.Highscore.weekTallies.get(key))};
	}

	// ------------------------------------------------------------------------------------------
	// Scores and ranks written by scripts (`{score, tallies, accuracy}`, like V-Slice's), kept with the engine's own
	// ------------------------------------------------------------------------------------------

	static final RANK_NAMES:Array<String> = ['SHIT', 'GOOD', 'GREAT', 'EXCELLENT', 'PERFECT', 'PERFECT_GOLD'];

	static function songKey(songId:String, difficultyId:String, ?variation:String):String
		return backend.FreeplayData.getScoreKey(scoreNameOf(songId, variation), (difficultyId != null) ? difficultyId : 'normal');

	/**
	 * The rank of the best play of a song (`ScoringRank`'s names: "PERFECT_GOLD"... "SHIT"), null if it has none.
	 */
	public function getSongRank(songId:String, difficultyId:String = 'normal', ?variation:String):Null<String>
	{
		var rank:Null<Int> = backend.FreeplayData.getRank(scoreNameOf(songId, variation), difficultyId);
		return (rank != null) ? RANK_NAMES[rank] : null;
	}

	// The rank of a score, out of its tallies
	static function rankOf(score:Dynamic):Null<Int>
	{
		return score != null && score.tallies != null ? rankOfTallies(backend.Highscore.copyTallies(score.tallies)) : null;
	}

	static function rankOfTallies(tallies:Dynamic):Null<Int>
	{
		if(tallies == null) return null;
		return backend.FreeplayData.FreeplayRank.fromTallies(Std.int(num(tallies.sick)), Std.int(num(tallies.good)), Std.int(num(tallies.missed)), Std.int(num(tallies.totalNotes)));
	}

	static inline function num(value:Dynamic):Float
		return (value != null && Std.isOfType(value, Float)) ? value : 0;

	public function isSongHighScore(songId:String, difficultyId:String = 'normal', score:Dynamic):Bool
	{
		var old:Dynamic = getSongScore(songId, difficultyId);
		return score != null && (old == null || num(score.score) > num(old.score));
	}

	public function isSongHighRank(songId:String, difficultyId:String = 'normal', score:Dynamic):Bool
	{
		var rank:Null<Int> = rankOf(score);
		if(rank == null) return false;
		var old:Null<Int> = backend.FreeplayData.getRank(scoreNameOf(songId, null), difficultyId);
		return old == null || rank > old;
	}

	public function isLevelHighScore(levelId:String, difficultyId:String = 'normal', score:Dynamic):Bool
	{
		var old:Dynamic = getLevelScore(levelId, difficultyId);
		return score != null && (old == null || num(score.score) > num(old.score));
	}

	public function setSongScore(songId:String, difficultyId:String, score:Dynamic):Void
	{
		if(songId != null && score != null) storeSongResult(songKey(songId, difficultyId), score, true);
	}

	public function applySongRank(songId:String, difficultyId:String, newScoreData:Dynamic):Void
	{
		if(songId == null || rankOf(newScoreData) == null) return;
		var key = songKey(songId, difficultyId);
		var old = backend.FreeplayData.readKey(scoreNameOf(songId, null), difficultyId);
		if(key != old) backend.Highscore.copyRecord(old, key);
		storeSongResult(key, newScoreData, false);
	}

	static function completion(t:Dynamic):Float
		return backend.FreeplayData.FreeplayRank.getCompletion(Std.int(num(t.sick)), Std.int(num(t.good)), Std.int(num(t.missed)), Std.int(num(t.totalNotes)));

	// A direct script write replaces the record. At song end V-Slice compares score and rank independently.
	@:allow(backend.Highscore)
	static function storeSongResult(key:String, result:Dynamic, replace:Bool):Void
	{
		var tallies:Dynamic = result.tallies != null ? backend.Highscore.copyTallies(result.tallies) : null;
		var rank = rankOfTallies(tallies);
		if(!replace && rank == null) return;
		var score = Std.int(num(result.score));
		var oldScore = backend.Highscore.songScores.get(key);
		var oldRank = backend.Highscore.songRanks.get(key);
		var keepScore = !replace && oldScore != null && oldScore > score;
		if(!replace && oldRank != null)
		{
			var previous = backend.Highscore.songTallies.get(key);
			var oldClear = backend.Highscore.songClears.get(key);
			var previousCompletion = previous != null ? completion(previous) : (oldClear != null ? oldClear / 100 : 0);
			if(oldRank > rank || previousCompletion > completion(tallies))
			{
				if(keepScore || oldScore == score) return;
				tallies = previous;
				rank = oldRank;
			}
		}
		if(rank == null)
		{
			backend.Highscore.songRanks.remove(key);
			backend.Highscore.songClears.remove(key);
		}
		else
		{
			backend.Highscore.songRanks.set(key, rank);
			if(tallies != null) backend.Highscore.songClears.set(key, Math.floor(completion(tallies) * 100));
		}
		if(!keepScore && result.accuracy != null)
		{
			backend.Highscore.songRating.set(key, num(result.accuracy));
			FlxG.save.data.songRating = backend.Highscore.songRating;
		}
		FlxG.save.data.songRanks = backend.Highscore.songRanks;
		FlxG.save.data.songClears = backend.Highscore.songClears;
		backend.Highscore.setScore(key, keepScore ? oldScore : score, tallies);
	}

	public function setLevelScore(levelId:String, difficultyId:String, score:Dynamic):Void
	{
		if(levelId == null || score == null) return;
		var week:String = funkin.data.story.level.LevelRegistry.instance.weekName(levelId);
		var key = backend.FreeplayData.getScoreKey(week, (difficultyId != null) ? difficultyId : 'normal');
		backend.Highscore.setWeekScore(key, Std.int(num(score.score)), score.tallies);
	}

	/**
	 * Puts a song of the current mod on Freeplay's favorites, or takes it off (`"song"` or V-Slice's `"song:variation"`).
	 */
	public function favoriteSong(id:String):Void
	{
		if(id != null && !isSongFavorited(id)) backend.FreeplayData.toggleFavorite(favoriteKeyOf(id));
	}

	public function unfavoriteSong(id:String):Void
	{
		if(id == null) return;
		var name:String = ':' + Paths.formatToSongPath(id.split(':')[0]);
		var favorites:Array<String> = FlxG.save.data.freeplayFavorites;
		if(favorites == null) return;
		for (key in favorites.copy())
			if(key != null && (key.endsWith(name) || key.indexOf(name + '-') > -1)) backend.FreeplayData.toggleFavorite(key);
	}

	static function favoriteKeyOf(id:String):String
		return #if MODS_ALLOWED backend.Mods.currentModDirectory + #end ':' + Paths.formatToSongPath(id.split(':')[0]);

	// The name of a song's scores, the current mod's song's (see `backend.Highscore.scoreName()`)
	static function scoreNameOf(songId:String, variation:String):String
		return backend.Highscore.scoreName(songId, variation, #if MODS_ALLOWED backend.Mods.currentModDirectory #else null #end);

	/**
	 * If a song is one of Freeplay's favorites, on any of the mods that have it.
	 */
	public function isSongFavorited(id:String):Bool
	{
		var name:String = ':' + Paths.formatToSongPath((id != null) ? id.split(':')[0] : ''); //(V-Slice's are "song:variation")
		var favorites:Array<String> = FlxG.save.data.freeplayFavorites;
		if(favorites != null)
			for (key in favorites)
				if(key != null && (key.endsWith(name) || key.indexOf(name + '-') > -1)) return true;
		return false;
	}

	/**
	 * If a player can be picked on Character Select.
	 */
	public function isCharacterUnlocked(characterId:String):Bool
	{
		var player:backend.PlayableCharacters.PlayableCharacter = backend.PlayableCharacters.get(characterId);
		return player == null || player.unlocked;
	}

	/**
	 * The players Character Select has shown already (the new ones get a spotlight there): `charactersSeen.value`.
	 */
	public var charactersSeen(get, never):Dynamic;
	function get_charactersSeen():Dynamic return {value: seenCharacters()};

	/**
	 * If Character Select's introduction was seen already (V-Slice's "unlocks.oldChar"): `oldChar.value`.
	 */
	public var oldChar(get, never):SaveProperty<Bool>;
	var _oldChar:SaveProperty<Bool> = null;
	function get_oldChar():SaveProperty<Bool>
	{
		if(_oldChar == null)
			_oldChar = new SaveProperty<Bool>(false, () -> FlxG.save.data.vsliceOldChar == true, (value:Bool) -> FlxG.save.data.vsliceOldChar = value);
		return _oldChar;
	}

	/**
	 * V-Slice erases its whole save here. The engine's save (scores, options, controls) isn't a mod's to erase: only what V-Slice's
	 * mods kept in it goes (their options and what Character Select has seen).
	 */
	public static function clearData():Void
	{
		if(_instance != null) _instance._modOptions = new Map<String, Dynamic>();
		for (field in ['vsliceModOptions', 'vsliceCharactersSeen', 'vsliceCharactersLocked', 'vsliceOldChar'])
			Reflect.deleteField(FlxG.save.data, field);
		FlxG.save.flush();
	}

	public function addCharacterSeen(character:String):Void
	{
		var seen:Array<String> = seenCharacters();
		if(seen.contains(character)) return;
		seen.push(character);
		FlxG.save.flush();
	}

	/**
	 * Vortex only: a player its script had locked, for it to be a new one when the script unlocks it (see `PlayableCharacters.isNew()`).
	 */
	public function addCharacterLocked(character:String):Void
	{
		var locked:Array<String> = FlxG.save.data.vsliceCharactersLocked;
		if(locked == null) FlxG.save.data.vsliceCharactersLocked = locked = [];
		if(locked.contains(character)) return;
		locked.push(character);
		FlxG.save.flush();
	}

	public function wasCharacterLocked(character:String):Bool
	{
		var locked:Array<String> = FlxG.save.data.vsliceCharactersLocked;
		return locked != null && locked.contains(character);
	}

	function seenCharacters():Array<String>
	{
		var seen:Array<String> = FlxG.save.data.vsliceCharactersSeen;
		if(seen == null) FlxG.save.data.vsliceCharactersSeen = seen = ['bf'];
		return seen;
	}
}
