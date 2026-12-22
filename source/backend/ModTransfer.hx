package backend;

#if sys
import sys.FileSystem;
import sys.io.File;
import sys.thread.Thread;
#end

/**
 * Online: the host sends a mod the other player doesn't have, after they accept it.
 *
 *  1. The host, before opening a song of a mod: "HAS_SONG|song|folder". The other one answers "HAS_SONG_OK" or "HAS_SONG_MISSING|folder|disabled"
 *  2. Missing: the host measures the mod's folder and offers it: "MOD_OFFER|folder|bytes|files"
 *  3. The other player sees what it is and how big, with a warning (mods can have scripts), and answers "MOD_ACCEPT" or "MOD_DECLINE"
 *  4. Accepted: each file goes as "MOD_FILE|path|size", its bytes in blocks ("MOD_BIN|length" and the raw bytes right after the line),
 *     "MOD_FILE_END", and once they're all there "MOD_DONE|folder"
 *  5. The other player puts it in "mods" (it's written in "mods_incoming" first, and only moved there once it's whole), turns it on,
 *     and answers "MOD_INSTALLED|folder": then the host opens the song like always
 *
 * The files are only written inside the mod's own folder: a path with ".." or that starts at a drive is refused. Programs (".exe",
 * ".dll"...) are never sent nor kept: no mod needs them.
 *
 * A mod both have, with files that aren't the same (see OnlineGuard): the host offers only those, "MOD_SYNC_OFFER|folder|bytes|count|
 * paths...", the first `count` paths to be sent and the rest to be taken away. Accepted ("MOD_SYNC_ACCEPT"), they go like above;
 * when they're all there, the other player's own copies of them are moved to "mods_backup" and the new ones take their place.
 *
 * Right before either offer comes "MOD_OFFER_INFO|folder|scripts|bytes of the scripts|paths..." (the paths only for a whole mod that isn't
 * huge), for the other player to see what they'd be taking. Scripts run on their computer, so they can take everything else and leave
 * them ("MOD_ACCEPT|folder|noscripts"). Older games don't know that message, and don't send it: then it's all or nothing.
 */
class ModTransfer
{
	public static inline var INCOMING:String = 'mods_incoming/';
	public static inline var BACKUP:String = 'mods_backup/';
	static inline var BLOCK:Int = 64 * 1024; //(small: the game's own messages wait for a block to go)
	/** The most files whose names are told before sending a whole mod. */
	static inline var MOST_LISTED:Int = 20000;
	/** The kinds of files of a mod that are run by the game. */
	public static final SCRIPTS:Array<String> = ['lua', 'hx', 'hxc', 'hxs', 'hscript', 'cppia'];
	/** Programs, or what starts one: nothing the game reads. */
	static final REFUSED:Array<String> = ['exe', 'dll', 'com', 'scr', 'pif', 'cpl', 'msi', 'bat', 'cmd', 'ps1', 'psm1', 'vbs', 'vbe', 'wsf', 'hta', 'jar', 'lnk',
		'url', 'reg', 'inf', 'sh', 'so', 'dylib', 'ndll', 'hdll', 'apk'];

	public static function isScript(path:String):Bool
		return SCRIPTS.contains(haxe.io.Path.extension(path).toLowerCase());

	public static function refused(path:String):Bool
		return REFUSED.contains(haxe.io.Path.extension(path).toLowerCase());

	// The one receiving
	public static var receiving(default, null):Bool = false;
	public static var receivedBytes(default, null):Float = 0;
	public static var expectedBytes(default, null):Float = 0;
	public static var receivingFolder(default, null):String = null;
	public static var receiveFailed(default, null):Bool = false;
	// only some files of a mod that's here: the ones to take away from it (null: a whole mod)
	static var syncRemoved:Array<String> = null;
	#if sys
	static var batch:IncomingFiles;
	// (each one is received in a folder of its own: the last one can still be being deleted)
	static var incoming:String = null;
	static var serial:Int = 0;
	#end

	// The one sending
	public static var sending(default, null):Bool = false;
	public static var sentBytes(default, null):Float = 0;
	public static var totalBytes(default, null):Float = 0;
	static var ticket:Int = -1;

	/**
	 * A folder name that's only a folder of "mods" (not a path to somewhere else).
	 */
	public static function validFolder(folder:String):Bool
	{
		if(folder == null || folder.length < 1 || folder.length > 120) return false;
		if(folder.indexOf('/') > -1 || folder.indexOf('\\') > -1 || folder.indexOf(':') > -1 || folder.indexOf('|') > -1) return false;
		return folder != '.' && folder != '..' && !folder.startsWith('.') && windowsName(folder);
	}

	// A name Windows keeps as it is: it takes the dots and spaces off the end of a name ("mod." would be "mod", and "..." nothing),
	// doesn't take some characters, and some names are devices ("CON", "NUL", "COM1"...), not files
	static function windowsName(name:String):Bool
	{
		if(name.endsWith('.') || name.endsWith(' ')) return false;
		for (i in 0...name.length)
		{
			var code:Int = name.charCodeAt(i);
			if(code < 32 || '<>"?*'.indexOf(name.charAt(i)) > -1) return false;
		}
		var base:String = name.split('.')[0].toUpperCase();
		if(['CON', 'PRN', 'AUX', 'NUL'].contains(base)) return false;
		if(base.length == 4 && (base.startsWith('COM') || base.startsWith('LPT')) && base.charCodeAt(3) >= 48 && base.charCodeAt(3) <= 57) return false;
		return true;
	}

	public static inline var MAX_BYTES:Float = 8.0 * 1024 * 1024 * 1024;

	/**
	 * A path inside a mod's folder, with "/": null if it would go out of it.
	 */
	public static function safePath(path:String):String
	{
		if(path == null || path.length < 1 || path.length > 400) return null;
		path = path.replace('\\', '/');
		if(path.startsWith('/') || path.indexOf(':') > -1 || path.indexOf('|') > -1) return null;
		for (part in path.split('/'))
			if(part == '..' || part == '.' || part.length < 1 || !windowsName(part)) return null;
		return path;
	}

	#if sys
	/**
	 * How big a file is (past 2 GB too).
	 */
	public static function fileSize(path:String):Float
	{
		var size:Float = FileSystem.stat(path).size;
		return size < 0 ? size + 4294967296.0 : size;
	}

	/**
	 * The files of a mod's folder that are sent (paths inside it, with "/"), how big it is in all, and how much of it is scripts.
	 */
	public static function measure(folder:String):{files:Array<String>, bytes:Float, scripts:Int, scriptBytes:Float}
	{
		var root:String = Paths.mods(folder);
		var files:Array<String> = [];
		var bytes:Float = 0.0;
		var scripts:Int = 0;
		var scriptBytes:Float = 0.0;
		function walk(relative:String)
		{
			var dir:String = (relative.length > 0) ? root + '/' + relative : root;
			for (name in FileSystem.readDirectory(dir))
			{
				if(name.startsWith('.')) continue; //(".git" and the like: not the mod)
				var rel:String = (relative.length > 0) ? relative + '/' + name : name;
				var full:String = root + '/' + rel;
				if(FileSystem.isDirectory(full)) walk(rel);
				else if(safePath(rel) != null && !refused(rel))
				{
					var size:Float = fileSize(full);
					files.push(rel);
					bytes += size;
					if(isScript(rel))
					{
						scripts++;
						scriptBytes += size;
					}
				}
			}
		}
		if(FileSystem.exists(root) && FileSystem.isDirectory(root)) walk('');
		return {files: files, bytes: bytes, scripts: scripts, scriptBytes: scriptBytes};
	}

	// ------------------------------------------------------------------------------------------
	// Sending (the host)
	// ------------------------------------------------------------------------------------------

	/**
	 * Measures the mod on a thread of its own and offers it to the other player.
	 */
	public static function offer(folder:String):Void
	{
		var session = NetworkManager.session;
		Thread.create(function() {
			try {
				var info = measure(folder);
				if (session != NetworkManager.session) return;
				NetworkManager.send('MOD_OFFER_INFO|' + folder + '|' + info.scripts + '|' + info.scriptBytes
					+ (info.files.length <= MOST_LISTED ? '|' + info.files.join('|') : ''));
				NetworkManager.send('MOD_OFFER|' + folder + '|' + info.bytes + '|' + info.files.length);
			} catch (_:Dynamic) {
				if (session == NetworkManager.session) NetworkManager.send('MOD_FAILED|$folder');
			}
		});
	}

	/**
	 * Offers some files of a mod both have (`send`), and to take out the ones only the other one has (`remove`).
	 */
	public static function offerFiles(folder:String, send:Array<String>, remove:Array<String>):Void
	{
		var bytes:Float = 0;
		var scripts:Int = 0;
		var scriptBytes:Float = 0;
		for (file in send)
		{
			var size:Float = 0;
			try size = fileSize(Paths.mods(folder) + '/' + file) catch(e:Dynamic) {}
			bytes += size;
			if(isScript(file)) scriptBytes += size;
		}
		for (file in send.concat(remove)) if(isScript(file)) scripts++;
		NetworkManager.send('MOD_OFFER_INFO|' + folder + '|' + scripts + '|' + scriptBytes);
		NetworkManager.send('MOD_SYNC_OFFER|' + folder + '|' + bytes + '|' + send.length + '|' + send.concat(remove).join('|'));
	}

	/**
	 * Sends every file of the mod, or only `files`, on a thread of its own. `scripts`: false to leave the scripts out.
	 */
	public static function sendFiles(folder:String, files:Array<String>, scripts:Bool = true):Void
	{
		if (!validFolder(folder)) return;
		var mine:Int = ticket = NetworkManager.startFiles();
		sending = true;
		sentBytes = totalBytes = 0;
		Thread.create(function() {
			var input:sys.io.FileInput = null;
			try {
				var root = Paths.mods(folder) + '/';
				var buffer = haxe.io.Bytes.alloc(BLOCK);
				var list = files == null ? measure(folder).files : files;
				if (!scripts) list = list.filter(file -> !isScript(file));
				var total:Float = 0;
				for (file in list) {
					if (safePath(file) == null) throw 'Invalid file name';
					total += fileSize(root + file);
				}
				if (mine == ticket) totalBytes = total;
				var going:Bool = true;
				for (file in list) {
					var size = fileSize(root + file);
					input = File.read(root + file, true);
					going = NetworkManager.sendFile(mine, 'MOD_FILE|$file|$size');
					while (going) {
						var read = 0;
						try read = input.readBytes(buffer, 0, BLOCK) catch (_:haxe.io.Eof) break;
						if (read <= 0) break;
						going = NetworkManager.sendFile(mine, 'MOD_BIN|$read', buffer, read);
						if (going && mine == ticket) sentBytes += read;
					}
					input.close();
					input = null;
					if (!going || !NetworkManager.sendFile(mine, 'MOD_FILE_END')) { going = false; break; }
				}
				if (going) NetworkManager.sendFile(mine, 'MOD_DONE|$folder');
			} catch (e:Dynamic) {
				if (input != null) try input.close() catch (_:Dynamic) {}
				trace('Could not send the mod "$folder": $e');
				if (mine == ticket) NetworkManager.send('MOD_FAILED|$folder');
			}
			if (mine == ticket) sending = false;
		});
	}

	/** Whatever was being sent stops (the round was called off). */
	public static function cancelSending():Void
	{
		if (!sending) return;
		ticket = -1;
		sending = false;
		NetworkManager.cancelFiles();
	}

	// ------------------------------------------------------------------------------------------
	// Receiving (on the network's thread, see NetworkManager)
	// ------------------------------------------------------------------------------------------

	/**
	 * The other player accepted it: what's coming, to write it in "mods_incoming".
	 */
	public static function startReceiving(folder:String, bytes:Float, count:Int, ?paths:Array<String>, noScripts:Bool = false):Bool
	{
		return count > 0 && startBatch(folder, bytes, count, paths, null, noScripts);
	}

	/** If there's no room for what's coming (with some left for the game itself). */
	public static function lacksSpace(bytes:Float):Bool
	{
		var free:Float = ModInstall.freeSpace();
		return free >= 0 && free < bytes + SPARE_SPACE;
	}
	public static inline var SPARE_SPACE:Float = 200.0 * 1024 * 1024;

	public static function startSync(folder:String, bytes:Float, removed:Array<String>, changed:Array<String>):Bool
	{
		if (removed == null || changed == null || removed.length + changed.length > IncomingFiles.MAX_FILES) return false;
		var paths:Map<String, Bool> = [];
		for (path in changed.concat(removed)) {
			var safe = safePath(path);
			if (safe == null || paths.exists(safe)) return false;
			paths.set(safe, true);
		}
		return startBatch(folder, bytes, changed.length, changed, [for (path in removed) safePath(path)]);
	}

	static function startBatch(folder:String, bytes:Float, count:Int, paths:Array<String>, removed:Array<String>, noScripts:Bool = false):Bool
	{
		if (batch != null || !validFolder(folder) || folder == PolymodCompat.BASE_MOD
			|| !Math.isFinite(bytes) || bytes < 0 || bytes > MAX_BYTES || bytes != Math.ffloor(bytes)
			|| count > IncomingFiles.MAX_FILES || lacksSpace(bytes)) return false;
		var temp = INCOMING + (++serial) + '/' + folder;
		var next = new IncomingFiles(temp, bytes, count, paths, noScripts);
		if (next.failed) return false;
		try {
			var target = Paths.mods(folder);
			if (removed == null ? FileSystem.exists(target) : (!FileSystem.exists(target) || !FileSystem.isDirectory(target))) return false;
			ModInstall.deleteFolder(temp);
			FileSystem.createDirectory(temp);
		} catch (_:Dynamic) return false;
		receivingFolder = folder;
		expectedBytes = bytes;
		receivedBytes = 0;
		receiveFailed = false;
		syncRemoved = removed;
		incoming = temp;
		batch = next;
		receiving = true;
		return true;
	}

	public static function beginFile(path:String, size:Float):Void
	{
		var current = batch;
		if (current != null) current.begin(path, size);
	}

	public static function writeBlock(bytes:haxe.io.Bytes, length:Int):Void
	{
		var current = batch;
		if (current == null) return;
		current.write(bytes, length);
		receivedBytes = current.received;
	}

	public static function closeFile():Void
	{
		var current = batch;
		if (current != null) current.close();
	}

	/**
	 * Everything came: what's left is to put it in its place (`ModInstall.place()`) and turn the mod on (`enable()`). Null if what came isn't
	 * what was accepted.
	 */
	public static function takeReceived(folder:String):ModInstall
	{
		var current = batch;
		if (current == null) return null;
		if (folder != receivingFolder || !current.complete()) {
			receiveFailed = true;
			cancelReceiving();
			return null;
		}
		batch = null;
		receiving = false;
		return new ModInstall(folder, incoming, current.files, syncRemoved);
	}

	/** All of it at once, right here (the room does the slow part on another thread). */
	public static function finishReceiving(folder:String):Bool
	{
		var install = takeReceived(folder);
		return install != null && install.place() && activate(install);
	}

	/** Turns on a mod that was just put in its place. If it can't be, the mod goes back to what it was. */
	public static function activate(install:ModInstall):Bool
	{
		try enable(install.folder) catch (e:Dynamic) {
			trace('Could not turn on "${install.folder}": $e');
			install.undo();
			receiveFailed = true;
			return false;
		}
		return true;
	}

	public static function cancelReceiving():Void
	{
		var current = batch;
		if (current == null) return;
		batch = null;
		receiving = false;
		current.close();
		// (thousands of files, on a big mod)
		var temp = incoming;
		Thread.create(function() ModInstall.deleteFolder(temp));
	}

	/**
	 * Turns a mod of the mods folder on (at the top of the list, like a new one) and reads the mods again.
	 */
	public static function enable(folder:String):Void
	{
		var previous = FileSystem.exists('modsList.txt') ? File.getContent('modsList.txt') : null;
		var lines:Array<String> = previous != null ? previous.replace('\r', '').split('\n') : [];
		var kept:Array<String> = [for (line in lines) if(line.trim().length > 0 && line.split('|')[0] != folder) line];
		kept.unshift('$folder|1');
		try {
			File.saveContent('modsList.txt', kept.join('\n'));
			Mods.parseList();
			Mods.loadTopMod();
			WeekData.reloadWeekFiles(false);
		} catch (e:Dynamic) {
			if (previous != null) File.saveContent('modsList.txt', previous);
			else if (FileSystem.exists('modsList.txt')) FileSystem.deleteFile('modsList.txt');
			throw e;
		}
	}

	/**
	 * If a mod is in the mods folder but turned off.
	 */
	public static function isDisabled(folder:String):Bool
	{
		return validFolder(folder) && FileSystem.exists(Paths.mods(folder)) && Mods.parseList().disabled.contains(folder);
	}
	#end
}
