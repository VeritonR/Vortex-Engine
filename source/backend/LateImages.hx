package backend;

import flixel.util.FlxSave;

typedef LateImage =
{
	/** Its name, as the loading screen takes it (inside of `images`, with no extension). **/
	var name:String;

	/** How many times in a row the song was played to the end without asking for it. **/
	var missed:Int;
}

/**
 * The images each song asked for after its loading screen (a script that makes a sprite in the middle of the song, or while the song's
 * screen is being made), remembered for the next time it's opened: the loading screen reads them with the rest, on its threads.
 *
 * What a chart, a stage and its characters show can be known before the song opens (see `states.LoadingState`), what a script shows
 * can't. Reading a big image takes a second or more on a phone, with the song already playing.
 *
 * Kept by song, mod, difficulty and player, in a save of its own. An image the song stopped asking for leaves the list.
 */
class LateImages
{
	static inline var MOST_SONGS:Int = 200;
	static inline var MOST_IMAGES:Int = 150; //(per song)
	static inline var FORGET_AFTER:Int = 3;

	/** If a song's screen is on, with its images being noted. **/
	public static var watching(default, null):Bool = false;

	static var save:FlxSave = null;
	static var songs:Map<String, Array<LateImage>> = null;
	static var order:Array<String> = []; //(the last one played at the end)

	static var preparedSong:Dynamic = null;
	static var current:String = null;
	static var known:Map<String, LateImage> = new Map();
	static var asked:Map<String, Bool> = new Map();
	static var changed:Bool = false;

	/**
	 * A song is about to be loaded: the images it asked for late the other times.
	 */
	public static function of(song:Dynamic):Array<String>
	{
		stop();
		if(song == null) return [];
		preparedSong = song;
		current = keyOf(song);
		read();
		var list:Array<LateImage> = songs.get(current);
		return (list != null) ? [for (image in list) image.name] : [];
	}

	/** The song's screen is being made: what it asks for is noted from now on. **/
	public static function start(song:Dynamic):Void
	{
		stop();
		if(song == null) return;
		if(preparedSong != song || current == null) current = keyOf(song);
		preparedSong = song;
		read();
		known.clear();
		asked.clear();
		var list:Array<LateImage> = songs.get(current);
		if(list != null) for (image in list) known.set(image.name, image);
		watching = true;
	}

	/**
	 * The song asked for an image (`key`, as `Paths.image()` names it). `fromDisk` if it had to be read there and then, `anywhere` if its
	 * pixels may be only on the graphics card: the loading screen would put them there, so one that can't be isn't its to read.
	 */
	public static function ask(key:String, fromDisk:Bool, anywhere:Bool):Void
	{
		if(!watching || !StringTools.startsWith(key, 'images/') || !StringTools.endsWith(key, '.png')) return;
		// (not the pause menu's, the game over's...; the transition the song opens with doesn't count)
		if(FlxG.state != null && FlxG.state.subState != null && !Std.isOfType(FlxG.state.subState, CustomFadeTransition)) return;

		var name:String = key.substring(7, key.length - 4);
		if(!anywhere)
		{
			var image:LateImage = known.get(name);
			if(image != null) forget(image);
			asked.remove(name);
			return;
		}
		if(asked.exists(name)) return;
		if(known.exists(name)) asked.set(name, true);
		else if(fromDisk)
		{
			var list:Array<LateImage> = songs.get(current);
			if(list == null) songs.set(current, list = []);
			if(list.length >= MOST_IMAGES) return;
			var image:LateImage = {name: name, missed: 0};
			list.push(image);
			known.set(name, image);
			asked.set(name, true);
			changed = true;
		}
	}

	/** The song was played to its end: an image it didn't ask for this time may not be its anymore. **/
	public static function finished():Void
	{
		if(!watching) return;
		for (name => image in known.copy())
		{
			if(asked.exists(name))
			{
				if(image.missed == 0) continue;
				image.missed = 0;
			}
			else if(++image.missed >= FORGET_AFTER) forget(image);
			changed = true;
		}
		watching = false;
	}

	/** The song's screen is going away. **/
	public static function stop():Void
	{
		watching = false;
		if(!changed) return;
		changed = false;

		order.remove(current);
		order.push(current);
		while(order.length > MOST_SONGS) songs.remove(order.shift());
		save.data.songs = [for (key in order) if(songs.exists(key)) {song: key, images: songs.get(key)}];
		save.flush();
	}

	static function forget(image:LateImage):Void
	{
		known.remove(image.name);
		var list:Array<LateImage> = songs.get(current);
		if(list != null) list.remove(image);
		changed = true;
	}

	static function keyOf(song:Dynamic):String
	{
		return [Mods.currentModDirectory, Std.string(states.PlayState.storyDifficulty), Std.string(song.song), Std.string(song.player1)].join('|');
	}

	static function read():Void
	{
		if(songs != null) return;
		songs = new Map();
		order = [];
		save = new FlxSave();
		save.bind('song_images', CoolUtil.getSavePath());
		try
		{
			var kept:Array<Dynamic> = save.data.songs;
			if(kept != null) for (entry in kept)
			{
				var images:Array<LateImage> = [for (image in (entry.images : Array<Dynamic>)) if(image.name != null) {name: Std.string(image.name), missed: Std.int(image.missed)}];
				songs.set(Std.string(entry.song), images);
				order.push(Std.string(entry.song));
			}
		}
		catch(e:Dynamic)
		{
			trace('The images of the songs couldn\'t be read, starting again: $e');
			songs = new Map();
			order = [];
		}
	}
}
