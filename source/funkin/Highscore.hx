package funkin;

/**
 * V-Slice's count of how the song being played is going: `Highscore.tallies.combo`, `Highscore.tallies.missed`...
 * Here those numbers are PlayState's own, this gives them the names scripts know: what a script writes on them is the game's too,
 * like on V-Slice (a song whose script hits the notes itself counts its hits, its combo and its misses there: VS Fliqpy's 8 keys).
 */
class Highscore
{
	public static var tallies(get, never):Tallies;
	static var liveTallies:Tallies = null;
	static function get_tallies():Tallies
	{
		var game:states.PlayState = states.PlayState.instance;
		if(game == null) return new Tallies(false);
		if(liveTallies == null || liveTallies.game != game) liveTallies = Tallies.of(game);
		return liveTallies;
	}

	/**
	 * The ones of the songs of the week already played, on Story Mode (V-Slice adds each song's when it ends): empty outside of it.
	 */
	public static var talliesLevel(get, never):Tallies;
	static function get_talliesLevel():Tallies
	{
		var result:Tallies = new Tallies(false);
		var week = states.PlayState.campaignTallies;
		if(!states.PlayState.isStoryMode || week == null) return result;

		result.sick = week.sick;
		result.good = week.good;
		result.bad = week.bad;
		result.shit = week.shit;
		result.missed = week.missed;
		result.combo = week.combo;
		result.maxCombo = week.maxCombo;
		result.totalNotesHit = week.totalNotesHit;
		result.totalNotes = week.totalNotes;
		result.score = states.PlayState.campaignScore;
		return result;
	}

	public static function combineTallies(newTally:Tallies, baseTally:Tallies):Tallies
	{
		var combined:Tallies = new Tallies(false);
		combined.missed = newTally.missed + baseTally.missed;
		combined.shit = newTally.shit + baseTally.shit;
		combined.bad = newTally.bad + baseTally.bad;
		combined.good = newTally.good + baseTally.good;
		combined.sick = newTally.sick + baseTally.sick;
		combined.totalNotes = newTally.totalNotes + baseTally.totalNotes;
		combined.totalNotesHit = newTally.totalNotesHit + baseTally.totalNotesHit;
		combined.score = newTally.score + baseTally.score;
		combined.combo = newTally.combo;
		combined.maxCombo = Std.int(Math.max(newTally.maxCombo, baseTally.maxCombo));
		return combined;
	}
}

class Tallies
{
	/**
	 * The song whose numbers these are, read and written as they are (`Highscore.tallies`). Null for a copy of them.
	 */
	public var game(default, null):states.PlayState = null;

	public var combo(get, set):Int;
	public var missed(get, set):Int;
	public var shit(get, set):Int;
	public var bad(get, set):Int;
	public var good(get, set):Int;
	public var sick(get, set):Int;
	public var totalNotes(get, set):Int;
	public var totalNotesHit(get, set):Int;
	public var maxCombo(get, set):Int;
	public var score(get, set):Int;
	public var isNewHighscore:Bool = false;

	var _combo:Int = 0;
	var _missed:Int = 0;
	var _shit:Int = 0;
	var _bad:Int = 0;
	var _good:Int = 0;
	var _sick:Int = 0;
	var _totalNotes:Int = 0;
	var _totalNotesHit:Int = 0;
	var _maxCombo:Int = 0;
	var _score:Int = 0;

	public static function of(game:states.PlayState):Tallies
	{
		var tallies:Tallies = new Tallies(false);
		tallies.game = game;
		return tallies;
	}

	function get_combo():Int return (game != null) ? game.combo : _combo;
	function set_combo(value:Int):Int
	{
		if(game == null) return _combo = value;
		game.combo = value;
		if(value > game.maxCombo) game.maxCombo = value;
		return value;
	}
	function get_maxCombo():Int return (game != null) ? Std.int(Math.max(game.maxCombo, game.combo)) : _maxCombo;
	function set_maxCombo(value:Int):Int return (game != null) ? (game.maxCombo = value) : (_maxCombo = value);
	function get_missed():Int return (game != null) ? game.songMisses : _missed;
	function set_missed(value:Int):Int return (game != null) ? (game.songMisses = value) : (_missed = value);
	function get_score():Int return (game != null) ? game.songScore : _score;
	function set_score(value:Int):Int return (game != null) ? (game.songScore = value) : (_score = value);
	function get_totalNotesHit():Int return (game != null) ? game.songHits : _totalNotesHit;
	function set_totalNotesHit(value:Int):Int return (game != null) ? (game.songHits = value) : (_totalNotesHit = value);
	// (the notes the whole song has for the player, since its start, like on V-Slice)
	function get_totalNotes():Int return (game != null) ? game.totalPlayerNotes : _totalNotes;
	function set_totalNotes(value:Int):Int
	{
		if(game == null) return _totalNotes = value;
		game.scriptedTotalNotes = true;
		return game.totalPlayerNotes = value;
	}

	// (with the notes being hit for the player nothing is counted, like on V-Slice: Psych still counts the ratings then,
	// and scripts that work out an accuracy with them would be dividing by the zero notes the rest says were hit)
	function ratingHits(name:String):Int
	{
		if(game.cpuControlled) return 0;
		for (rating in game.ratingsData) if(rating.name == name) return rating.hits;
		return 0;
	}
	function setRatingHits(name:String, value:Int):Int
	{
		for (rating in game.ratingsData) if(rating.name == name) rating.hits = value;
		return value;
	}
	function get_sick():Int return (game != null) ? ratingHits('sick') : _sick;
	function set_sick(value:Int):Int return (game != null) ? setRatingHits('sick', value) : (_sick = value);
	function get_good():Int return (game != null) ? ratingHits('good') : _good;
	function set_good(value:Int):Int return (game != null) ? setRatingHits('good', value) : (_good = value);
	function get_bad():Int return (game != null) ? ratingHits('bad') : _bad;
	function set_bad(value:Int):Int return (game != null) ? setRatingHits('bad', value) : (_bad = value);
	function get_shit():Int return (game != null) ? ratingHits('shit') : _shit;
	function set_shit(value:Int):Int return (game != null) ? setRatingHits('shit', value) : (_shit = value);

	/**
	 * @param current 	If it starts with the numbers of the song being played.
	 */
	public function new(current:Bool = true)
	{
		var game:states.PlayState = current ? states.PlayState.instance : null;
		if(game == null) return;

		combo = game.combo;
		missed = game.songMisses;
		score = game.songScore;
		totalNotesHit = game.songHits;
		totalNotes = game.totalPlayerNotes;
		maxCombo = Std.int(Math.max(game.combo, game.maxCombo));

		// (with the notes being hit for the player nothing is counted, like on V-Slice: Psych still counts the ratings then,
		// and scripts that work out an accuracy with them would be dividing by the zero notes the rest says were hit)
		if(game.cpuControlled) return;

		for (rating in game.ratingsData)
		{
			switch(rating.name)
			{
				case 'sick': sick = rating.hits;
				case 'good': good = rating.hits;
				case 'bad': bad = rating.hits;
				case 'shit': shit = rating.hits;
			}
		}
	}
}
