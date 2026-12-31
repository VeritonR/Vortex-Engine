package backend;

class Highscore
{
	public static var songTallies:Map<String, Dynamic> = [];
	public static var weekTallies:Map<String, Dynamic> = [];
	public static var weekScores:Map<String, Int> = new Map();
	public static var songScores:Map<String, Int> = new Map<String, Int>();
	public static var songRating:Map<String, Float> = new Map<String, Float>();

	// V-Slice's rank of each song (see backend.FreeplayData.FreeplayRank) and the "clear" percentage it was got with.
	// They're the best ones the song ever had, which isn't always from the play with the best score
	public static var songRanks:Map<String, Int> = new Map<String, Int>();
	public static var songClears:Map<String, Int> = new Map<String, Int>();

	/**
	 * Keeps the rank of a play if it's better than the one the song had.
	 */
	public static function saveRank(song:String, diff:Int, rank:Int, clear:Int):Void
	{
		if(song == null) return;
		adoptOld(song, diff);

		var daSong:String = formatSong(song, diff);
		if(songRanks.exists(daSong))
		{
			var oldRank:Int = songRanks.get(daSong);
			var oldClear:Int = songClears.exists(daSong) ? songClears.get(daSong) : 0;
			if(rank < oldRank || (rank == oldRank && clear <= oldClear)) return;
		}

		songRanks.set(daSong, rank);
		songClears.set(daSong, clear);
		FlxG.save.data.songRanks = songRanks;
		FlxG.save.data.songClears = songClears;
		FlxG.save.flush();
	}

	public static function resetSong(song:String, diff:Int = 0):Void
	{
		var daSong:String = formatSong(song, diff);
		setScore(daSong, 0);
		setRating(daSong, 0);

		if(songRanks.remove(daSong) || songClears.remove(daSong))
		{
			songClears.remove(daSong);
			FlxG.save.data.songRanks = songRanks;
			FlxG.save.data.songClears = songClears;
			FlxG.save.flush();
		}
	}

	public static function resetWeek(week:String, diff:Int = 0):Void
	{
		var daWeek:String = formatSong(week, diff);
		setWeekScore(daWeek, 0);
	}

	public static function saveScore(song:String, score:Int = 0, ?diff:Int = 0, ?rating:Float = -1, ?tallies:Dynamic):Void
	{
		if(song == null) return;
		adoptOld(song, diff);
		var daSong:String = formatSong(song, diff);
		if(tallies != null)
		{
			funkin.save.Save.storeSongResult(daSong, {score: score, tallies: tallies, accuracy: rating >= 0 ? rating : null}, false);
			return;
		}

		if(!songScores.exists(daSong) || songScores.get(daSong) < score)
		{
			setScore(daSong, score, songTallies.get(daSong));
			if(rating >= 0) setRating(daSong, rating);
		}
	}

	public static function saveWeekScore(week:String, score:Int = 0, ?diff:Int = 0, ?tallies:Dynamic):Void
	{
		var daWeek:String = formatSong(week, diff);

		var old = weekScores.get(daWeek);
		if(old == null || old < score || (old == 0 && score == 0 && tallies != null && !weekTallies.exists(daWeek)))
			setWeekScore(daWeek, score, tallies);
	}

	// Scripts may pass a live Tallies object with getters backed by PlayState. Only the nine integers belong in the save.
	public static function copyTallies(source:Dynamic):states.ResultsState.ResultsTallies
	{
		function count(field:String):Int
		{
			var value:Dynamic = source != null ? Reflect.getProperty(source, field) : null;
			return Std.isOfType(value, Float) ? Std.int(value) : 0;
		}
		return {sick: count('sick'), good: count('good'), bad: count('bad'), shit: count('shit'), missed: count('missed'),
			combo: count('combo'), maxCombo: count('maxCombo'), totalNotesHit: count('totalNotesHit'), totalNotes: count('totalNotes')};
	}

	/**
	 * YOU SHOULD FORMAT SONG WITH formatSong() BEFORE TOSSING IN SONG VARIABLE
	 */
	public static function setScore(song:String, score:Int, ?tallies:Dynamic):Void
	{
		// Reminder that I don't need to format this song, it should come formatted!
		songScores.set(song, score);
		if(tallies == null) songTallies.remove(song); else songTallies.set(song, copyTallies(tallies));
		FlxG.save.data.songTallies = songTallies;
		FlxG.save.data.songScores = songScores;
		FlxG.save.flush();
	}
	public static function setWeekScore(week:String, score:Int, ?tallies:Dynamic):Void
	{
		// Reminder that I don't need to format this song, it should come formatted!
		weekScores.set(week, score);
		if(tallies == null) weekTallies.remove(week); else weekTallies.set(week, copyTallies(tallies));
		FlxG.save.data.weekTallies = weekTallies;
		FlxG.save.data.weekScores = weekScores;
		FlxG.save.flush();
	}

	static function setRating(song:String, rating:Float):Void
	{
		// Reminder that I don't need to format this song, it should come formatted!
		songRating.set(song, rating);
		FlxG.save.data.songRating = songRating;
		FlxG.save.flush();
	}

	public static function formatSong(song:String, diff:Int):String
	{
		return Paths.formatToSongPath(song) + Difficulty.getFilePath(diff);
	}

	/**
	 * The name the scores of a song are kept under, for the songs of V-Slice mods that have charts for more than one player:
	 * each mix ("variation") has its own scores, like on V-Slice. The default charts and the Erect ones stay under the song's own name
	 * (their difficulties already tell them apart), the others get the variation after it: "bopeebo-pico".
	 */
	public static function scoreName(song:String, ?variation:String, ?mod:String):String
	{
		var name:String = (variation == null || variation.length < 1 || variation == 'default' || variation == 'erect') ? song : '$song-$variation';
		// (a mod's songs have their own scores: two mods with a song of the same name each showed the other's rank. The game's own,
		// and the base game's V-Slice songs, keep the plain name)
		#if MODS_ALLOWED
		if(mod != null && mod.length > 0 && mod != PolymodCompat.BASE_MOD) name = '$mod$MOD_SEPARATOR$name';
		#end
		return name;
	}

	// Between the mod and the song on the name of a mod's scores ("Sonic Mod@you-cant-run")
	public static inline final MOD_SEPARATOR:String = '@';

	/**
	 * The name a song's scores are read from: its mod's own, or, before that mod's song was ever played, the plain name the scores
	 * were kept under before they were kept by mod, when that's sure to be that song's (no other mod has a song by that name).
	 *
	 * @param hasRecord 	If there are scores under a name.
	 */
	public static function readName(name:String, hasRecord:String->Bool):String
	{
		var at:Int = (name != null) ? name.indexOf(MOD_SEPARATOR) : -1;
		if(at < 0 || hasRecord(name)) return name;
		var plain:String = name.substr(at + 1);
		return (hasRecord(plain) && !sharedName(plain)) ? plain : name;
	}

	// The first time a mod's song is played, it keeps the scores it had from before they were kept by mod (when they're sure to be
	// its, see `readName()`): a worse run doesn't take the place of the best one
	static function adoptOld(song:String, diff:Int):Void
	{
		var from:String = readName(song, (name) -> songScores.exists(formatSong(name, diff)) || songRanks.exists(formatSong(name, diff)));
		if(from == song) return;
		copyRecord(formatSong(from, diff), formatSong(song, diff));
	}

	@:allow(funkin.save.Save)
	static function copyRecord(old:String, daSong:String):Void
	{
		if(songTallies.exists(old)) songTallies.set(daSong, Reflect.copy(songTallies.get(old)));
		FlxG.save.data.songTallies = songTallies;
		if(songScores.exists(old)) songScores.set(daSong, songScores.get(old));
		if(songRating.exists(old)) songRating.set(daSong, songRating.get(old));
		if(songRanks.exists(old)) songRanks.set(daSong, songRanks.get(old));
		if(songClears.exists(old)) songClears.set(daSong, songClears.get(old));
		FlxG.save.data.songScores = songScores;
		FlxG.save.data.songRating = songRating;
		FlxG.save.data.songRanks = songRanks;
		FlxG.save.data.songClears = songClears;
		FlxG.save.flush();
	}

	/**
	 * A song's name on the name of its scores, without its mod's (see `scoreName()`).
	 */
	public static function songOfScoreName(name:String):String
	{
		var at:Int = (name != null) ? name.indexOf(MOD_SEPARATOR) : -1;
		return (at < 0) ? name : name.substr(at + 1);
	}

	// If more than one installed mod has a song by that name (or that name without its mix, "bopeebo-pico": "bopeebo")
	static var sharedNames:Map<String, Bool> = [];
	static function sharedName(name:String):Bool
	{
		#if MODS_ALLOWED
		var key:String = Paths.formatToSongPath(name);
		if(sharedNames.exists(key)) return sharedNames.get(key);

		var candidates:Array<String> = [key];
		var dash:Int = key.lastIndexOf('-');
		if(dash > 0) candidates.push(key.substr(0, dash));
		var count:Int = 0;
		for (mod in Mods.getModDirectories())
		{
			for (song in candidates)
			{
				if(FileSystem.exists(Paths.mods('$mod/data/songs/$song')) || FileSystem.exists(Paths.mods('$mod/data/$song'))
					|| FileSystem.exists(Paths.mods('$mod/${VSliceLayout.SONGS}/$song'))
					|| FileSystem.exists(Paths.mods('$mod/songs/$song')))
				{
					count++;
					break;
				}
			}
		}
		sharedNames.set(key, count > 1);
		return count > 1;
		#else
		return false;
		#end
	}

	public static function getScore(song:String, diff:Int):Int
	{
		song = readName(song, (name) -> songScores.exists(formatSong(name, diff)));
		var daSong:String = formatSong(song, diff);
		// (only read: a 0 was written for each song looked at for the first time, the whole save to the disk each one)
		return songScores.exists(daSong) ? songScores.get(daSong) : 0;
	}

	public static function getRating(song:String, diff:Int):Float
	{
		song = readName(song, (name) -> songScores.exists(formatSong(name, diff)));
		var daSong:String = formatSong(song, diff);
		return songRating.exists(daSong) ? songRating.get(daSong) : 0;
	}

	public static function getWeekScore(week:String, diff:Int):Int
	{
		var daWeek:String = formatSong(week, diff);
		return weekScores.exists(daWeek) ? weekScores.get(daWeek) : 0;
	}

	public static function load():Void
	{
		songTallies = FlxG.save.data.songTallies != null ? FlxG.save.data.songTallies : new Map<String, Dynamic>();
		weekTallies = FlxG.save.data.weekTallies != null ? FlxG.save.data.weekTallies : new Map<String, Dynamic>();
		if (FlxG.save.data.weekScores != null)
			weekScores = FlxG.save.data.weekScores;

		if (FlxG.save.data.songScores != null)
			songScores = FlxG.save.data.songScores;

		if (FlxG.save.data.songRating != null)
			songRating = FlxG.save.data.songRating;

		if (FlxG.save.data.songRanks != null)
			songRanks = FlxG.save.data.songRanks;

		if (FlxG.save.data.songClears != null)
			songClears = FlxG.save.data.songClears;
	}
}