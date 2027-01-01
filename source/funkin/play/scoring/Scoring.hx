package funkin.play.scoring;

/**
 * V-Slice's scoring rules, for the scripts that work something out with them (a rank to show on the HUD, the score of a note).
 * The game itself is scored by the engine: these only answer what V-Slice would say.
 */
class Scoring
{
	// (V-Slice's values of its older scoring systems)
	public static final LEGACY_HIT_WINDOW:Float = (10 / 60) * 1000; // 166.67 ms hit window (10 frames at 60fps)
	public static final LEGACY_SICK_THRESHOLD:Float = 0.2;
	public static final LEGACY_GOOD_THRESHOLD:Float = 0.75;
	public static final LEGACY_BAD_THRESHOLD:Float = 0.9;
	public static final LEGACY_SHIT_THRESHOLD:Float = 1.0;
	public static final LEGACY_SICK_SCORE:Int = 350;
	public static final LEGACY_GOOD_SCORE:Int = 200;
	public static final LEGACY_BAD_SCORE:Int = 100;
	public static final LEGACY_SHIT_SCORE:Int = 50;
	public static final LEGACY_MISS_SCORE:Int = -10;
	public static final WEEK7_HIT_WINDOW:Float = LEGACY_HIT_WINDOW;
	public static final WEEK7_BAD_THRESHOLD:Float = 0.8; // 80% of the hit window, or ~125ms
	public static final WEEK7_GOOD_THRESHOLD:Float = 0.55; // 55% of the hit window, or ~91ms
	public static final WEEK7_SICK_THRESHOLD:Float = 0.2; // 20% of the hit window, or ~33ms
	public static final WEEK7_MISS_SCORE:Int = -10;
	public static final WEEK7_SHIT_SCORE:Int = 50;
	public static final WEEK7_BAD_SCORE:Int = 100;
	public static final WEEK7_GOOD_SCORE:Int = 200;
	public static final WEEK7_SICK_SCORE:Int = 350;

	public static var PBOT1_MAX_SCORE:Int = 500;
	public static var PBOT1_SCORING_OFFSET:Float = 54.99;
	public static var PBOT1_SCORING_SLOPE:Float = 0.080;
	public static var PBOT1_MIN_SCORE:Float = 9.0;
	public static var PBOT1_MISS_SCORE:Int = -100;
	public static var PBOT1_PERFECT_THRESHOLD:Float = 5.0;
	public static var PBOT1_MISS_THRESHOLD:Float = 160.0;
	public static var PBOT1_KILLER_THRESHOLD:Float = 12.5;
	public static var PBOT1_SICK_THRESHOLD:Float = 45.0;
	public static var PBOT1_GOOD_THRESHOLD:Float = 90.0;
	public static var PBOT1_BAD_THRESHOLD:Float = 135.0;
	public static var PBOT1_SHIT_THRESHOLD:Float = 160.0;

	/**
	 * The score of a note hit that many milliseconds away from its time (the "PBOT1" system, the one V-Slice uses).
	 */
	public static function scoreNote(msTiming:Float, ?scoringSystem:Dynamic):Int
	{
		var timing:Float = Math.abs(msTiming);
		if(timing > PBOT1_MISS_THRESHOLD) return PBOT1_MISS_SCORE;
		if(timing < PBOT1_PERFECT_THRESHOLD) return PBOT1_MAX_SCORE;

		var factor:Float = 1.0 - (1.0 / (1.0 + Math.exp(-PBOT1_SCORING_SLOPE * (timing - PBOT1_SCORING_OFFSET))));
		return Std.int(PBOT1_MAX_SCORE * factor + PBOT1_MIN_SCORE);
	}

	/**
	 * The judgement of a note hit that many milliseconds away from its time: "sick", "good", "bad", "shit" or "miss".
	 */
	public static function judgeNote(msTiming:Float, ?scoringSystem:Dynamic):String
	{
		var timing:Float = Math.abs(msTiming);
		if(timing <= PBOT1_SICK_THRESHOLD) return 'sick';
		if(timing <= PBOT1_GOOD_THRESHOLD) return 'good';
		if(timing <= PBOT1_BAD_THRESHOLD) return 'bad';
		if(timing <= PBOT1_SHIT_THRESHOLD) return 'shit';
		return 'miss';
	}

	public static function getMissScore(?scoringSystem:Dynamic):Int
	{
		return PBOT1_MISS_SCORE;
	}

	/**
	 * The rank of a play, out of what it has on `tallies` (sick, good, missed and totalNotes): one of the names of `ScoringRank`,
	 * null if no notes were played.
	 */
	public static function calculateRank(scoreData:Dynamic):String
	{
		var tallies:Dynamic = (scoreData != null) ? scoreData.tallies : null;
		if(tallies == null) return null;

		// (copied: the ones of the song being played are properties, and read straight from a Dynamic those are always null)
		var counted = backend.Highscore.copyTallies(tallies);
		var rank = backend.FreeplayData.FreeplayRank.fromTallies(counted.sick, counted.good, counted.missed, counted.totalNotes);
		if(rank == null) return null;

		return switch(rank)
		{
			case PERFECT_GOLD: ScoringRank.PERFECT_GOLD;
			case PERFECT: ScoringRank.PERFECT;
			case EXCELLENT: ScoringRank.EXCELLENT;
			case GREAT: ScoringRank.GREAT;
			case GOOD: ScoringRank.GOOD;
			default: ScoringRank.SHIT;
		}
	}

	/**
	 * How much of a song was cleared, from 0 to 1: the Sicks and the Goods minus the misses, out of all the notes.
	 */
	public static function tallyCompletion(?tallies:Dynamic):Float
	{
		if(tallies == null) return 0;
		var counted = backend.Highscore.copyTallies(tallies); //(see calculateRank())
		return backend.FreeplayData.FreeplayRank.getCompletion(counted.sick, counted.good, counted.missed, counted.totalNotes);
	}
}

/**
 * The ranks, by the names V-Slice gives them.
 */
class ScoringRank
{
	public static var PERFECT_GOLD:String = 'PERFECT_GOLD';
	public static var PERFECT:String = 'PERFECT';
	public static var EXCELLENT:String = 'EXCELLENT';
	public static var GREAT:String = 'GREAT';
	public static var GOOD:String = 'GOOD';
	public static var SHIT:String = 'SHIT';

	/**
	 * What V-Slice's ranks have (`rank.getFreeplayRankIconAsset()`...): here a rank is its name, scripts get these on it (see `hxc.HxcInterp.get()`).
	 */
	public static final METHODS:Array<String> = ['getMusicDelay', 'getBFDelay', 'getFlashDelay', 'getHighscoreDelay', 'getFreeplayRankIconAsset',
		'getHorTextAsset', 'getVerTextAsset', 'getRankingFreeplayColor'];

	public static function method(rank:String, name:String):Dynamic
	{
		return switch(name)
		{
			case 'getMusicDelay': () -> getMusicDelay(rank);
			case 'getBFDelay': () -> getBFDelay(rank);
			case 'getFlashDelay': () -> getFlashDelay(rank);
			case 'getHighscoreDelay': () -> getHighscoreDelay(rank);
			case 'getFreeplayRankIconAsset': () -> getFreeplayRankIconAsset(rank);
			case 'getHorTextAsset': () -> getHorTextAsset(rank);
			case 'getVerTextAsset': () -> getVerTextAsset(rank);
			case 'getRankingFreeplayColor': () -> getRankingFreeplayColor(rank);
			default: null;
		}
	}

	public static function getMusicDelay(rank:String):Float
	{
		return switch(rank)
		{
			case 'PERFECT_GOLD' | 'PERFECT': 95 / 24;
			case 'EXCELLENT': 0;
			case 'GREAT': 5 / 24;
			case 'GOOD': 3 / 24;
			default: 2 / 24;
		}
	}

	public static function getBFDelay(rank:String):Float
		return (rank == 'EXCELLENT') ? 97 / 24 : 95 / 24;

	public static function getFlashDelay(rank:String):Float
	{
		return switch(rank)
		{
			case 'PERFECT_GOLD' | 'PERFECT': 129 / 24;
			case 'EXCELLENT': 122 / 24;
			case 'GREAT': 109 / 24;
			case 'GOOD': 107 / 24;
			default: 186 / 24;
		}
	}

	public static function getHighscoreDelay(rank:String):Float
	{
		return switch(rank)
		{
			case 'PERFECT_GOLD' | 'PERFECT' | 'EXCELLENT': 140 / 24;
			case 'GREAT': 129 / 24;
			case 'GOOD': 127 / 24;
			default: 207 / 24;
		}
	}

	public static function getFreeplayRankIconAsset(rank:String):String
	{
		return switch(rank)
		{
			case 'PERFECT_GOLD': 'PERFECTSICK';
			case 'PERFECT' | 'EXCELLENT' | 'GREAT' | 'GOOD': rank;
			default: 'LOSS';
		}
	}

	// (the name on the results screen's images: PERFECT_GOLD is PERFECT there, SHIT is LOSS)
	static function textName(rank:String):String
	{
		return switch(rank)
		{
			case 'PERFECT_GOLD' | 'PERFECT': 'PERFECT';
			case 'EXCELLENT' | 'GREAT' | 'GOOD': rank;
			default: 'LOSS';
		}
	}

	public static function getHorTextAsset(rank:String):String return 'resultScreen/rankText/rankScroll' + textName(rank);
	public static function getVerTextAsset(rank:String):String return 'resultScreen/rankText/rankText' + textName(rank);

	public static function getRankingFreeplayColor(rank:String):FlxColor
	{
		return switch(rank)
		{
			case 'GOOD': 0xFFEF8764;
			case 'GREAT': 0xFFEAF6FF;
			case 'EXCELLENT': 0xFFFDCB42;
			case 'PERFECT': 0xFFFF58B4;
			case 'PERFECT_GOLD': 0xFFFFB619;
			default: 0xFF6044FF;
		}
	}
}

// (V-Slice's, for scripts: see the import of it on V-Slice)
/**
 * Which system to use when scoring and judging notes.
 */
enum abstract ScoringSystem(String)
{
	/**
	 * The scoring system used in versions of the game Week 6 and older.
	 * Scores the player based on judgement, represented by a step function.
	 */
	public var LEGACY;

	/**
	 * The scoring system used in Week 7. It has tighter scoring windows than Legacy.
	 * Scores the player based on judgement, represented by a step function.
	 */
	public var WEEK7;

	/**
	 * Points Based On Timing scoring system, version 1
	 * Scores the player based on the offset based on timing, represented by a sigmoid function.
	 */
	public var PBOT1;
}
