package backend;

#if sys
import sys.FileSystem;
import sys.io.File;
import sys.thread.Mutex;
#end
import haxe.crypto.Md5;

/**
 * Online: keeps a match fair, so neither player can change the mod or the song to make it easier for themselves (or harder for
 * the other one).
 *
 *  1. Before a song of a mod, the host sends the MD5 of the mod's files that change how it's played (charts, scripts, data: see
 *     `CHECKED`). The other player compares it with their own; when it's not the same they say which files they have, the host
 *     works out which ones are different and offers its own (see `OnlineRoomState` and `ModTransfer.sendFiles()`): only those
 *     files go, and the old ones are kept in "mods_backup". Without the same files the match doesn't start.
 *  2. When the song is loaded, both send the MD5 of its chart ("PLAYER_READY|chart") and of the scripts running in it
 *     ("GUARD_SCRIPTS|md5 path|..."). Another chart: both go back to the lobby. Other scripts: both see which ones.
 *  3. During the song (`update()`), what a script could change to help its player is put back, and the other player is told
 *     ("GUARD_CAUGHT|what"): botplay, practice mode, a song speed only one of them has, misses taken away.
 */
class OnlineGuard
{
	/** The kinds of files of a mod that are compared: what changes how a song is played. */
	public static final CHECKED:Array<String> = ['json', 'lua', 'hx', 'hxc', 'hscript', 'hxs'];
	/** Folders of a mod that aren't looked in: images, sounds and videos (the ".json" files there are animations). */
	static final SKIPPED:Array<String> = ['images', 'sounds', 'music', 'videos', 'fonts', 'shaders'];

	// ------------------------------------------------------------------------------------------
	// The mod's files
	// ------------------------------------------------------------------------------------------

	#if sys
	// (a file's MD5 is only worked out again when its size or its date change)
	static var known:Map<String, {size:Float, time:Float, md5:String}> = [];
	static var knownMutex:Mutex = new Mutex();

	/**
	 * The files of a mod that change how it's played, each one as "md5 path" (the path inside the mod's folder, with "/"),
	 * sorted by path. Can take a moment on a big mod the first time: call it on a thread of its own.
	 */
	public static function manifest(folder:String):Array<String>
	{
		var list:Array<String> = [];
		if(!ModTransfer.validFolder(folder)) return list;
		var root:String = Paths.mods(folder);
		if(!FileSystem.exists(root) || !FileSystem.isDirectory(root)) return list;

		function walk(relative:String)
		{
			var dir:String = (relative.length > 0) ? root + '/' + relative : root;
			for (name in FileSystem.readDirectory(dir))
			{
				if(name.startsWith('.')) continue;
				var rel:String = (relative.length > 0) ? relative + '/' + name : name;
				var full:String = root + '/' + rel;
				if(FileSystem.isDirectory(full))
				{
					if(relative.length > 0 || !SKIPPED.contains(name.toLowerCase())) walk(rel);
				}
				else if(CHECKED.contains(haxe.io.Path.extension(name).toLowerCase()))
				{
					var md5:String = fileMd5(full);
					if(md5 != null) list.push(md5 + ' ' + rel);
				}
			}
		}
		try walk('') catch(e:Dynamic) trace('[ONLINE] Could not read the mod "$folder": $e');
		list.sort(byPath);
		return list;
	}

	public static function fileMd5(full:String):String
	{
		try
		{
			var stat = FileSystem.stat(full);
			var size:Float = stat.size;
			var time:Float = stat.mtime.getTime();
			knownMutex.acquire();
			var last = known.get(full);
			knownMutex.release();
			if(last != null && last.size == size && last.time == time) return last.md5;

			var md5:String = Md5.make(File.getBytes(full)).toHex();
			knownMutex.acquire();
			known.set(full, {size: size, time: time, md5: md5});
			knownMutex.release();
			return md5;
		}
		catch(e:Dynamic)
		{
			return null;
		}
	}
	#end

	static function byPath(a:String, b:String):Int
	{
		var pa:String = a.substr(33), pb:String = b.substr(33);
		return (pa < pb) ? -1 : ((pa > pb) ? 1 : 0);
	}

	/** One MD5 for a whole list (two lists with the same files and the same contents have the same one). */
	public static function digest(list:Array<String>):String
		return Md5.encode(list.join('\n'));

	/**
	 * What the other player needs to have the same files as `mine`: the ones they don't have or that are different (`send`),
	 * and the ones only they have (`remove`). Paths only.
	 */
	public static function differences(mine:Array<String>, theirs:Array<String>):{send:Array<String>, remove:Array<String>}
	{
		var theirMd5:Map<String, String> = [];
		for (entry in theirs) if(entry.length > 33) theirMd5.set(entry.substr(33), entry.substr(0, 32));
		var send:Array<String> = [];
		var mine_:Map<String, Bool> = [];
		for (entry in mine)
		{
			if(entry.length <= 33) continue;
			var path:String = entry.substr(33);
			mine_.set(path, true);
			if(theirMd5.get(path) != entry.substr(0, 32)) send.push(path);
		}
		var remove:Array<String> = [for (path in theirMd5.keys()) if(!mine_.exists(path)) path];
		remove.sort((a, b) -> (a < b) ? -1 : ((a > b) ? 1 : 0));
		return {send: send, remove: remove};
	}

	/** A short list of file names for a message on the screen ("a.lua, b.json and 3 more"). */
	public static function shortList(paths:Array<String>, most:Int = 4):String
	{
		var names:Array<String> = [for (i in 0...Std.int(Math.min(most, paths.length))) paths[i]];
		var text:String = names.join(', ');
		if(paths.length > most) text += ' ' + Language.getPhrase('online_guard_more', '(and {1} more)', [paths.length - most]);
		return text;
	}

	// ------------------------------------------------------------------------------------------
	// The song: its chart and its scripts
	// ------------------------------------------------------------------------------------------

	/** The MD5 of the song's chart as it was read (its notes and events), before anything of the match changes it. */
	public static var chart(default, null):String = null;

	static var game:states.PlayState = null;
	static var myScripts:Array<String> = null;
	static var theirScripts:Array<String> = null;
	static var scriptsCompared:Bool = false;
	static var chartCompared:Bool = false;

	/** The misses the game counted in this song (a script can lower `songMisses`, not this). */
	public static var misses:Int = 0;
	static var caught:Map<String, Bool> = [];
	static var otherRate:Float = 1;
	static var sentRate:Float = 1;
	static var rateTime:Float = 0;

	/** What was found in this song, for the results: "botplay", "practice", "speed", "misses", "scripts". */
	public static var found(default, null):Array<String> = [];
	/** The same, for what the other player was caught doing. */
	public static var foundOther(default, null):Array<String> = [];

	static var lines:Array<String> = [];
	static var linesTime:Float = 0;

	/**
	 * A song starts online: what's checked starts over, and the chart's MD5 is worked out.
	 */
	public static function start(playState:states.PlayState):Void
	{
		game = playState;
		myScripts = theirScripts = null;
		scriptsCompared = chartCompared = false;
		misses = 0;
		caught = [];
		otherRate = sentRate = 1;
		rateTime = 0;
		found = [];
		foundOther = [];
		lines = [];
		chart = chartMd5(states.PlayState.SONG);
	}

	/** Online and in a song. */
	public static inline function active():Bool
		return game != null && game == states.PlayState.instance && NetworkManager.connected;

	static function chartMd5(song:backend.Song.SwagSong):String
	{
		if(song == null || song.notes == null) return null;
		var buf:StringBuf = new StringBuf();
		for (section in song.notes)
		{
			if(section == null || section.sectionNotes == null) continue;
			for (note in section.sectionNotes)
			{
				var data:Array<Dynamic> = note;
				if(data == null || data.length < 2) continue;
				buf.add(roundTime(data[0]));
				buf.add(',');
				buf.add(Std.int(data[1]));
				buf.add(',');
				buf.add(roundTime(data[2]));
				buf.add(',');
				buf.add((data.length > 3 && data[3] != null) ? Std.string(data[3]) : '');
				buf.add(';');
			}
		}
		buf.add('|');
		if(song.events != null)
			for (event in song.events)
			{
				var data:Array<Dynamic> = event;
				if(data == null || data.length < 2) continue;
				buf.add(roundTime(data[0]));
				var list:Array<Dynamic> = data[1];
				if(list != null)
					for (sub in list)
					{
						var values:Array<Dynamic> = sub;
						if(values == null) continue;
						for (value in values) { buf.add(','); buf.add(Std.string(value)); }
					}
				buf.add(';');
			}
		return Md5.encode(buf.toString());
	}

	// (times as whole tenths of a millisecond: the same text on every computer)
	static function roundTime(value:Dynamic):Int
	{
		var num:Float = (value == null) ? 0 : Std.parseFloat(Std.string(value));
		return Math.isNaN(num) ? 0 : Math.round(num * 10);
	}

	/**
	 * The scripts running in the song, each one as "md5 path" (the path from the game's folder: "mods/..." or "assets/...").
	 */
	public static function runningScripts():Array<String>
	{
		var list:Array<String> = [];
		if(game == null) return list;
		var paths:Array<String> = [];
		#if LUA_ALLOWED
		for (script in game.luaArray) if(script != null && !script.closed) paths.push(script.scriptName);
		#end
		#if HSCRIPT_ALLOWED
		for (script in game.hscriptArray) if(script != null) paths.push(script.origin);
		#end
		#if sys
		for (path in paths)
		{
			if(path == null || path.length < 1) continue;
			var md5:String = FileSystem.exists(path) ? fileMd5(path) : null;
			var shown:String = path.replace('\\', '/');
			for (start in ['mods/', 'assets/'])
			{
				var at:Int = shown.indexOf(start);
				if(at > 0) { shown = shown.substr(at); break; }
			}
			var entry:String = (md5 != null ? md5 : '00000000000000000000000000000000') + ' ' + shown;
			if(!list.contains(entry)) list.push(entry);
		}
		#end
		list.sort(byPath);
		return list;
	}

	/**
	 * Sent before "PLAYER_READY": the scripts this player has running.
	 */
	public static function sendScripts():Void
	{
		if(myScripts == null) myScripts = runningScripts();
		NetworkManager.send('GUARD_SCRIPTS|' + myScripts.join('|'));
		compareScripts();
	}

	/**
	 * The other player's "PLAYER_READY|chart": false if their chart isn't the same (then both go back to the lobby).
	 * An older version of the game sends no MD5: nothing to compare.
	 */
	public static function sameChart(theirChart:String):Bool
	{
		if(chartCompared || theirChart == null || theirChart.length != 32 || chart == null) return true;
		chartCompared = true;
		if(theirChart == chart) return true;
		NetworkManager.log('the charts are not the same: ' + chart + ' / ' + theirChart);
		return false;
	}

	/**
	 * A message of the other player about this: true if it was one.
	 */
	public static function message(data:Array<String>):Bool
	{
		switch(data[0])
		{
			case 'GUARD_SCRIPTS':
				theirScripts = [for (i in 1...data.length) if(data[i].length > 33) data[i]];
				compareScripts();
			case 'GUARD_CAUGHT':
				var what:String = (data.length > 1) ? data[1] : '';
				if(!foundOther.contains(what)) foundOther.push(what);
				NetworkManager.log('the other player was caught: ' + what);
				show(Language.getPhrase('online_guard_other_' + what, otherText(what), [NetworkManager.opponentNickname]), true);
			case 'GUARD_RATE':
				var rate:Float = Std.parseFloat(data[1]);
				if(!Math.isNaN(rate) && rate > 0) otherRate = rate;
			default:
				return false;
		}
		return true;
	}

	static function otherText(what:String):String
	{
		return switch(what)
		{
			case 'botplay': "{1} turned Botplay on. It was turned off.";
			case 'practice': "{1} turned Practice Mode on. It was turned off.";
			case 'speed': "{1} changed the song's speed. It went back to normal.";
			case 'misses': "{1}'s misses were taken away. They were put back.";
			default: "{1} changed something that isn't allowed online.";
		}
	}

	static function myText(what:String):String
	{
		return switch(what)
		{
			case 'botplay': "Botplay can't be used online: it was turned off.";
			case 'practice': "Practice Mode can't be used online: it was turned off.";
			case 'speed': "The song's speed can't be changed only for you online: it went back to normal.";
			case 'misses': "Misses can't be taken away online: they were put back.";
			default: "That can't be changed online.";
		}
	}

	static function compareScripts():Void
	{
		if(scriptsCompared || myScripts == null || theirScripts == null) return;
		scriptsCompared = true;
		var mineOnly:Array<String> = [];
		var theirsOnly:Array<String> = [];
		for (entry in myScripts) if(!theirScripts.contains(entry)) mineOnly.push(fileName(entry));
		for (entry in theirScripts) if(!myScripts.contains(entry)) theirsOnly.push(fileName(entry));
		if(mineOnly.length < 1 && theirsOnly.length < 1) return;

		NetworkManager.log('scripts only here: ' + mineOnly.join(', ') + ' / only there: ' + theirsOnly.join(', '));
		if(!found.contains('scripts')) found.push('scripts');
		var text:String = Language.getPhrase('online_guard_scripts', "Scripts that aren't the same in both games:");
		if(theirsOnly.length > 0) text += '\n' + NetworkManager.opponentNickname + ': ' + shortList(theirsOnly, 3);
		if(mineOnly.length > 0) text += '\n' + Language.getPhrase('online_guard_you', 'You') + ': ' + shortList(mineOnly, 3);
		show(text, false, 8);
	}

	// (a script's path, without "mods/": "Mod/scripts/a.lua")
	static function fileName(entry:String):String
	{
		var path:String = entry.substr(33);
		if(path.startsWith('mods/')) path = path.substr(5);
		return path;
	}

	// ------------------------------------------------------------------------------------------
	// During the song
	// ------------------------------------------------------------------------------------------

	/**
	 * Each frame of an online song (not paused): what a script could have changed to help its player is put back.
	 */
	public static function update(elapsed:Float):Void
	{
		if(!active()) return;

		// Botplay (on only in test runs, for both players)
		var botplay:Bool = NetworkManager.testBotplay;
		if(game.cpuControlled != botplay)
		{
			game.cpuControlled = botplay;
			if(game.botplayTxt != null) game.botplayTxt.visible = botplay;
			report('botplay');
		}

		if(game.practiceMode)
		{
			game.practiceMode = false;
			report('practice');
		}

		// Misses can't go down
		if(game.songMisses < misses)
		{
			game.songMisses = misses;
			game.RecalculateRating();
			report('misses');
		}

		// The song's speed: a mod's script changes it for both players at the same moment; only one of them having another speed
		// for more than a second is a script of their own
		var rate:Float = game.playbackRate;
		if(Math.abs(rate - sentRate) > 0.001)
		{
			sentRate = rate;
			NetworkManager.send('GUARD_RATE|' + rate);
		}
		if(Math.abs(rate - otherRate) > 0.001 && Math.abs(rate - 1) > 0.001 && Math.abs(otherRate - 1) < 0.001)
		{
			rateTime += elapsed;
			if(rateTime > 1)
			{
				rateTime = 0;
				game.playbackRate = 1;
				report('speed');
			}
		}
		else rateTime = 0;

		if(lines.length > 0)
		{
			linesTime -= elapsed;
			if(linesTime <= 0) lines = [];
		}
	}

	static function report(what:String):Void
	{
		if(caught.exists(what)) return;
		caught.set(what, true);
		if(!found.contains(what)) found.push(what);
		NetworkManager.log('caught: ' + what);
		NetworkManager.send('GUARD_CAUGHT|' + what);
		show(Language.getPhrase('online_guard_' + what, myText(what)), true);
	}

	// A notice on the screen (with the others of the last seconds)
	static function show(text:String, warning:Bool, seconds:Float = 6):Void
	{
		if(!active()) return;
		if(!lines.contains(text)) lines.push(text);
		while(lines.length > 4) lines.shift();
		linesTime = seconds;
		game.showOnlineNotice(lines.join('\n'), seconds - 1);
	}
}
