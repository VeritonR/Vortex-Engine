package funkin.play;

/**
 * What V-Slice knows about the week being played, read from Psych's PlayState.
 */
class PlayStatePlaylist
{
	public static var isStoryMode(get, set):Bool;
	static function get_isStoryMode():Bool return states.PlayState.isStoryMode;
	static function set_isStoryMode(value:Bool):Bool return states.PlayState.isStoryMode = value;

	/**
	 * Songs of the week still to be played. On V-Slice they're the ones after the song being played (empty on its last one, which scripts
	 * check, and a script can put others there for the week to go on with: `playlistSongIds = ['final-stretch']`), while the engine's
	 * list has the song being played first. During a song scripts get a list of the ones after it, which goes back into the engine's
	 * when the song is over (`keepUpcoming()`). On the menus it's the engine's list, which is the same thing there.
	 */
	public static var playlistSongIds(get, set):Array<String>;
	static function get_playlistSongIds():Array<String>
	{
		if(!duringSong()) return states.PlayState.storyPlaylist;
		var list:Array<String> = states.PlayState.storyPlaylist;
		if(list == null) list = states.PlayState.storyPlaylist = [];
		if(upcoming == null || upcomingOf != list || upcomingHead != list[0])
		{
			upcoming = list.slice(1);
			upcomingOf = list;
			upcomingHead = list[0];
		}
		return upcoming;
	}
	static function set_playlistSongIds(value:Array<String>):Array<String>
	{
		if(!duringSong()) return states.PlayState.storyPlaylist = value;
		get_playlistSongIds();
		upcoming = (value != null) ? value : [];
		return upcoming;
	}

	// (the list scripts were given during the song, and the engine's list it came from)
	static var upcoming:Array<String> = null;
	static var upcomingOf:Array<String> = null;
	static var upcomingHead:String = null;

	static function duringSong():Bool
		return states.PlayState.instance != null && flixel.FlxG.state == states.PlayState.instance;

	/**
	 * The engine's list again from what the scripts left on theirs, with `first` as the song being played (the engine takes it out when
	 * it's over, or it's the one a script opens next). Called when a song ends and when a script opens another one during a song.
	 */
	public static function keepUpcoming(?first:String):Void
	{
		var list:Array<String> = states.PlayState.storyPlaylist;
		if(list == null) list = [];
		var after:Array<String> = (upcoming != null && upcomingOf == list && upcomingHead == list[0]) ? upcoming.copy() : list.slice(1);
		if(first == null) first = list[0];
		states.PlayState.storyPlaylist = (first != null) ? [first].concat(after) : after;
		upcoming = null;
		upcomingOf = null;
		upcomingHead = null;
	}

	public static var campaignScore(get, set):Int;
	static function get_campaignScore():Int return states.PlayState.campaignScore;
	static function set_campaignScore(value:Int):Int return states.PlayState.campaignScore = value;

	/**
	 * The week of the song. On V-Slice it's the last week picked on Story Mode, which Freeplay doesn't clear: scripts look it up even
	 * when the song isn't being played in one (`LevelRegistry.instance.fetchEntry(campaignId).getSongs()`), checking `isStoryMode` after.
	 * A script that starts a week by itself gives it the name it wants ("bonusweekpico"), kept until the game starts another one.
	 */
	public static var campaignId(get, set):String;
	static function set_campaignId(value:String):String return givenId = value;
	static var givenId:String = null;

	/**
	 * A week (or a song) picked on the engine's own menus: the name and difficulty a script had given the last one are forgotten.
	 */
	public static function forgetGiven():Void
	{
		givenId = null;
		givenDifficulty = null;
	}

	static function get_campaignId():String
	{
		if(givenId != null) return givenId;

		// the weeks of V-Slice mods are "(mod)/levels/(level)" (or the level's title), and "(mod)/songs/(song)" on Freeplay
		var week:String = backend.WeekData.getWeekFileName();
		if(week == null) return null;
		var levels:Int = week.lastIndexOf('/levels/');
		if(levels > -1) return week.substr(levels + '/levels/'.length);

		var registry = funkin.data.story.level.LevelRegistry.instance;
		var data:backend.WeekData = backend.WeekData.getCurrentWeek();
		if(data != null && data.weekName != null && registry.hasEntry(data.weekName)) return data.weekName; //(Freeplay's: the song's level)

		// the level the song is in, if the mod has levels at all
		var song:String = (states.PlayState.SONG != null) ? Paths.formatToSongPath(states.PlayState.SONG.song) : null;
		var ids:Array<String> = registry.listEntryIds();
		if(ids.length < 1) return (week.indexOf('/songs/') > -1) ? null : week;
		for (id in ids)
		{
			var level = registry.fetchEntry(id);
			if(level != null && song != null && [for (other in level.getSongs()) Paths.formatToSongPath(other)].contains(song)) return id;
		}
		return null;
	}

	public static var campaignTitle(get, set):String;
	static function set_campaignTitle(value:String):String return states.PlayState.campaignTitle = value;
	static function get_campaignTitle():String
	{
		if(states.PlayState.campaignTitle != null && states.PlayState.campaignTitle.length > 0) return states.PlayState.campaignTitle;
		var week:backend.WeekData = backend.WeekData.getCurrentWeek();
		return (week != null && week.storyName != null) ? week.storyName : 'UNKNOWN';
	}

	/**
	 * The difficulty of the week. A script that starts a week by itself says which one was picked on its menu
	 * (`campaignDifficulty = currentDifficultyId`) and opens the song with it, before the engine knows it.
	 */
	public static var campaignDifficulty(get, set):String;
	static function set_campaignDifficulty(value:String):String return givenDifficulty = value;
	static var givenDifficulty:String = null;
	static function get_campaignDifficulty():String
	{
		if(givenDifficulty != null) return givenDifficulty;
		return Paths.formatToSongPath(Difficulty.getString(null, false));
	}

	/**
	 * Back to no week: not Story Mode, no songs left, no score (V-Slice's menus call it before Freeplay starts a song).
	 */
	public static function reset():Void
	{
		states.PlayState.isStoryMode = false;
		states.PlayState.storyPlaylist = [];
		states.PlayState.campaignScore = 0;
		states.PlayState.campaignMisses = 0;
		states.PlayState.campaignTitle = null;
		givenId = null;
		givenDifficulty = null;
	}
}
