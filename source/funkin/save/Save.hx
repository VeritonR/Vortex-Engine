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
	 * The best score of a song on a difficulty, null if it was never played: `{score, tallies, accuracy}`. The engine keeps
	 * the score and the accuracy, not how many of each rating the play had (the tallies are all 0).
	 */
	public function getSongScore(songId:String, difficultyId:String = 'normal', ?variation:String):Dynamic
	{
		var key:String = backend.FreeplayData.readKey(scoreNameOf(songId, variation), difficultyId);
		if(!backend.Highscore.songScores.exists(key) || backend.Highscore.songScores.get(key) <= 0) return null;

		var accuracy:Float = backend.Highscore.songRating.exists(key) ? backend.Highscore.songRating.get(key) : 0;
		return {score: backend.Highscore.songScores.get(key), tallies: emptyTallies(), accuracy: accuracy};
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
		if(!backend.Highscore.weekScores.exists(key) || backend.Highscore.weekScores.get(key) <= 0) return null;
		return {score: backend.Highscore.weekScores.get(key), tallies: emptyTallies()};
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
		var tallies:Dynamic = (score != null) ? score.tallies : null;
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

	/**
	 * Keeps a score as the song's (its rank too, if it's better), like the end of a song does.
	 */
	public function setSongScore(songId:String, difficultyId:String, score:Dynamic):Void
	{
		if(songId == null || score == null) return;
		var key:String = songKey(songId, difficultyId);
		backend.Highscore.songScores.set(key, Std.int(num(score.score)));
		FlxG.save.data.songScores = backend.Highscore.songScores;
		if(score.accuracy != null)
		{
			backend.Highscore.songRating.set(key, num(score.accuracy));
			FlxG.save.data.songRating = backend.Highscore.songRating;
		}
		applySongRank(songId, difficultyId, score);
		FlxG.save.flush();
	}

	public function applySongRank(songId:String, difficultyId:String, newScoreData:Dynamic):Void
	{
		var rank:Null<Int> = rankOf(newScoreData);
		if(songId == null || rank == null) return;
		var key:String = songKey(songId, difficultyId);
		var tallies:Dynamic = newScoreData.tallies;
		var clear:Int = Std.int(backend.FreeplayData.FreeplayRank.getCompletion(Std.int(num(tallies.sick)), Std.int(num(tallies.good)), Std.int(num(tallies.missed)), Std.int(num(tallies.totalNotes))) * 100);
		if(backend.Highscore.songRanks.exists(key))
		{
			var oldRank:Int = backend.Highscore.songRanks.get(key);
			var oldClear:Int = backend.Highscore.songClears.exists(key) ? backend.Highscore.songClears.get(key) : 0;
			if(rank < oldRank || (rank == oldRank && clear <= oldClear)) return;
		}
		backend.Highscore.songRanks.set(key, rank);
		backend.Highscore.songClears.set(key, clear);
		FlxG.save.data.songRanks = backend.Highscore.songRanks;
		FlxG.save.data.songClears = backend.Highscore.songClears;
		FlxG.save.flush();
	}

	public function setLevelScore(levelId:String, difficultyId:String, score:Dynamic):Void
	{
		if(levelId == null || score == null) return;
		var week:String = funkin.data.story.level.LevelRegistry.instance.weekName(levelId);
		backend.Highscore.weekScores.set(backend.FreeplayData.getScoreKey(week, (difficultyId != null) ? difficultyId : 'normal'), Std.int(num(score.score)));
		FlxG.save.data.weekScores = backend.Highscore.weekScores;
		FlxG.save.flush();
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

	static function emptyTallies():Dynamic
		return {sick: 0, good: 0, bad: 0, shit: 0, missed: 0, combo: 0, maxCombo: 0, totalNotesHit: 0, totalNotes: 0};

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
		for (field in ['vsliceModOptions', 'vsliceCharactersSeen', 'vsliceOldChar'])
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

	function seenCharacters():Array<String>
	{
		var seen:Array<String> = FlxG.save.data.vsliceCharactersSeen;
		if(seen == null) FlxG.save.data.vsliceCharactersSeen = seen = ['bf'];
		return seen;
	}
}
