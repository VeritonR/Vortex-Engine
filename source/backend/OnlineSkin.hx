package backend;

#if sys
import sys.FileSystem;
import sys.io.File;
import sys.thread.Thread;
#end
import objects.Character;
import objects.HealthIcon;

/**
 * A character and where it's from: `folder` is a mod's folder, '' for the game's own (Psych) characters or `PolymodCompat.BASE_MOD`
 * for the V-Slice base game's.
 */
typedef SkinChoice = {id:String, folder:String};

/**
 * Online: the character each player picks to play with (their "skin"), in the place of the song's own on their side.
 *
 * The one picked is kept on the save and checked when it's read (a mod that's gone: the song's own again). In a match, each player
 * tells the other theirs, and the files of it the other doesn't have are sent to them: only images and data (`SENT`), never scripts,
 * which would run on the other player's computer. They're kept in `mods/.online_skin` (hidden from the mods' lists, see
 * `Mods.getModDirectories()`), a folder made like the mod's, so the character is read the same way as on the computer it came from.
 *
 *  - "SKIN_OFFER|id|folder|bytes|md5 path|...": the skin and its files (`SKIN_NONE`: the song's own). The other one has them all the
 *    same ("SKIN_OK"), or asks for them ("SKIN_WANT")
 *  - "SKIN_FILE|path|size", its bytes in blocks like a mod's ("MOD_BIN|length", see ModTransfer), "SKIN_FILE_END", and "SKIN_DONE"
 *  - "SKIN_OK" once they're there
 */
class OnlineSkin
{
	/** The folder (inside "mods") of the other player's skin, while it's being received and once it's there. */
	public static inline var RECEIVED:String = '.online_skin';
	static inline var INCOMING:String = '.online_skin_incoming';
	/** The only kinds of files of a skin that are sent. */
	public static final SENT:Array<String> = ['png', 'xml', 'txt', 'json', 'astc', 'dds', 'jpg', 'jpeg'];
	/** The most a skin's files can have (more than that and it's played with the song's own). */
	public static inline var MAX_BYTES:Float = 64 * 1024 * 1024;

	// ------------------------------------------------------------------------------------------
	// The player's choice
	// ------------------------------------------------------------------------------------------

	/**
	 * The skin kept on the save, null for the song's own. One that isn't there anymore (its mod was taken out or turned off) is null too.
	 */
	/** Test runs (DirectPlay's "--onlineskin=FOLDER/ID"): the skin picked, instead of the saved one. */
	public static var testSkin:SkinChoice = null;

	public static function saved():SkinChoice
	{
		if(testSkin != null) return available(testSkin) ? testSkin : null;
		var kept:Dynamic = FlxG.save.data.onlineSkin;
		if(kept == null || !Std.isOfType(kept, String)) return null;
		var parts:Array<String> = (kept:String).split('|');
		if(parts.length < 2) return null;
		var choice:SkinChoice = {folder: parts[0], id: parts[1]};
		return available(choice) ? choice : null;
	}

	public static function save(choice:SkinChoice):Void
	{
		FlxG.save.data.onlineSkin = (choice != null) ? choice.folder + '|' + choice.id : null;
		FlxG.save.flush();
	}

	/**
	 * If the character is there: its mod is on (or it's one of the game's) and has it.
	 */
	public static function available(choice:SkinChoice):Bool
	{
		if(!validId(choice)) return false;
		#if MODS_ALLOWED
		if(!isBase(choice.folder) && (!ModTransfer.validFolder(choice.folder) || !Mods.parseList().enabled.contains(choice.folder))) return false;
		#end
		var exists:Bool = false;
		inFolder(choice.folder, function() exists = Character.characterExists(choice.id));
		return exists;
	}

	/** If its name can be a character's (what the other player sends could be a path to somewhere else, or a book). */
	public static function validId(choice:SkinChoice):Bool
		return choice != null && choice.id != null && choice.id.length <= 120 && ModTransfer.safePath(choice.id) != null;

	/** If it's one of the game's own: everyone has it, nothing has to be sent. */
	public static function isBase(folder:String):Bool
		return folder == null || folder.length < 1 #if MODS_ALLOWED || folder == PolymodCompat.BASE_MOD #end;

	public static function same(a:SkinChoice, b:SkinChoice):Bool
		return (a == null && b == null) || (a != null && b != null && a.id == b.id && a.folder == b.folder);

	/**
	 * Does something with the mod's folder of a skin as the current one (where its files are looked for), and puts the last one back.
	 */
	public static function inFolder(folder:String, action:Void->Void):Void
	{
		#if MODS_ALLOWED
		var before:String = Mods.currentModDirectory;
		Mods.currentModDirectory = (folder != null) ? folder : '';
		try action() catch(e:Dynamic) { Mods.currentModDirectory = before; throw e; }
		Mods.currentModDirectory = before;
		#else
		action();
		#end
	}

	/** How it's written on the screen: its name, and its mod's. */
	public static function label(choice:SkinChoice):String
	{
		if(choice == null) return Language.getPhrase('online_skin_default_short', 'Default');
		if(isBase(choice.folder)) return choice.id;
		return choice.id + ' (' + choice.folder + ')';
	}

	// ------------------------------------------------------------------------------------------
	// Every character there is
	// ------------------------------------------------------------------------------------------

	/**
	 * The characters that can be picked: the game's (Psych and V-Slice's base game), then each mod's that's on, by the mod's order.
	 * Each with the name of its health icon. The characters that are only a death animation aren't there.
	 */
	public static function catalog():Array<{choice:SkinChoice, icon:String}>
	{
		var list:Array<{choice:SkinChoice, icon:String}> = [];
		#if sys
		var seen:Map<String, Bool> = [];
		function addFrom(dir:String, folder:String, vslice:Bool)
		{
			if(!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;
			var names:Array<String> = FileSystem.readDirectory(dir);
			names.sort(function(a, b) return (a.toLowerCase() < b.toLowerCase()) ? -1 : ((a.toLowerCase() > b.toLowerCase()) ? 1 : 0));
			for (name in names)
			{
				// (a V-Slice 0.9 mod's characters have a folder each: "gameplay/characters/hex/hex.json", see VSliceLayout)
				var file:String = name;
				if(vslice && FileSystem.isDirectory('$dir/$name') && FileSystem.exists('$dir/$name/$name.json')) file = '$name/$name.json';
				if(!file.toLowerCase().endsWith('.json')) continue;
				var id:String = file.substr(file.lastIndexOf('/') + 1);
				id = id.substr(0, id.length - 5);
				if(id.endsWith('-dead') || seen.exists(folder + '|' + id)) continue;
				seen.set(folder + '|' + id, true);
				list.push({choice: {id: id, folder: folder}, icon: iconOf(dir + '/' + file, id, vslice)});
			}
		}
		addFrom('assets/shared/characters', '', false);
		#if MODS_ALLOWED
		addFrom(PolymodCompat.BASE_FOLDER + '/data/characters', PolymodCompat.BASE_MOD, true);
		for (folder in Mods.parseList().enabled)
		{
			if(!ModTransfer.validFolder(folder)) continue;
			addFrom(Paths.mods(folder + '/characters'), folder, false);
			if(PolymodCompat.isPolymod(folder))
			{
				addFrom(Paths.mods(folder + '/data/characters'), folder, true);
				addFrom(Paths.mods(folder + '/' + VSliceLayout.dataFolder('data/characters').now), folder, true);
			}
		}
		#end
		#end
		return list;
	}

	// The name of the health icon a character's file says it has (its own name if it doesn't say)
	static function iconOf(path:String, id:String, vslice:Bool):String
	{
		#if sys
		try
		{
			var json:Dynamic = haxe.Json.parse(File.getContent(path));
			if(vslice)
			{
				var icon:Dynamic = Reflect.field(json, 'healthIcon');
				if(icon != null && Reflect.field(icon, 'id') != null) return Std.string(Reflect.field(icon, 'id'));
				return id;
			}
			var icon:Dynamic = Reflect.field(json, 'healthicon');
			if(icon != null) return Std.string(icon);
		}
		catch(e:Dynamic) {}
		#end
		return id;
	}

	// ------------------------------------------------------------------------------------------
	// The match
	// ------------------------------------------------------------------------------------------

	/**
	 * The skins of the match being opened, by side ("bf", "dad"): which character, and the mod's folder it's read from (the other
	 * player's can be `RECEIVED`). A side that isn't there plays with the song's own.
	 */
	public static var sides:Map<String, SkinChoice> = [];

	/** The skin of a side in the match being played, null for the song's own. */
	public static function forSide(side:String):SkinChoice
		return backend.NetworkManager.connected ? sides.get(side) : null;

	/**
	 * Makes a character of a side: the skin's, if that side has one (and it can be made), the song's own if not.
	 */
	public static function makeCharacter(side:String, songCharacter:String, isPlayer:Bool):Character
	{
		var skin:SkinChoice = forSide(side);
		if(skin != null)
		{
			var made:Character = null;
			try
			{
				inFolder(skin.folder, function() made = new Character(0, 0, skin.id, isPlayer));
			}
			catch(e:Dynamic)
			{
				trace('[ONLINE] The skin "${skin.id}" could not be made: $e');
			}
			if(made != null && !made.missingCharacter) return made;
			if(made != null) made.destroy();
			trace('[ONLINE] The skin "${skin.id}" of ${skin.folder} is not there: the song\'s own character plays');
			sides.remove(side);
		}
		return new Character(0, 0, songCharacter, isPlayer);
	}

	/** A side's health icon, read from its skin's folder if it has one. */
	public static function makeIcon(side:String, icon:String, isPlayer:Bool):HealthIcon
	{
		var skin:SkinChoice = forSide(side);
		var made:HealthIcon = null;
		inFolder(skin != null ? skin.folder : #if MODS_ALLOWED Mods.currentModDirectory #else '' #end, function() made = new HealthIcon(icon, isPlayer));
		return made;
	}

	// ------------------------------------------------------------------------------------------
	// A skin's files
	// ------------------------------------------------------------------------------------------

	#if sys
	/**
	 * The files of the skin's mod it's made of (paths inside the mod's folder, with "/"), found by making the character and its icon
	 * and seeing which files of the mod were read for them (whatever the kind of character: Psych, V-Slice, atlases...). Only the kinds
	 * of files in `SENT`. On the game's thread (it makes a character).
	 */
	public static function filesOf(choice:SkinChoice):Array<String>
	{
		if(choice == null || isBase(choice.folder)) return [];
		var root:String = Paths.mods(choice.folder) + '/';
		// (making the character takes a moment: the same skin is played with for many rounds. Not if one of its files changed)
		var last = lastFiles;
		if(last != null && same(last.choice, choice) && last.stamp == stampOf(root, last.files)) return last.files;
		Paths.recordedFiles = [];
		try
		{
			inFolder(choice.folder, function() {
				var character:Character = new Character(0, 0, choice.id, true);
				var icon:HealthIcon = new HealthIcon(character.healthIcon, true);
				icon.destroy();
				character.destroy();
			});
		}
		catch(e:Dynamic)
		{
			trace('[ONLINE] The skin "${choice.id}" could not be made to see its files: $e');
		}
		var read:Array<String> = Paths.recordedFiles;
		Paths.recordedFiles = null;

		var files:Array<String> = [];
		function keep(full:String)
		{
			full = full.replace('\\', '/');
			if(!full.startsWith(root) || !FileSystem.exists(full) || FileSystem.isDirectory(full)) return;
			var relative:String = full.substr(root.length);
			var dot:Int = relative.lastIndexOf('.');
			if(dot < 0 || !SENT.contains(relative.substr(dot + 1).toLowerCase())) return;
			if(ModTransfer.safePath(relative) == null || files.contains(relative)) return;
			files.push(relative);
		}
		for (full in read)
		{
			full = full.replace('\\', '/');
			keep(full);
			var dot:Int = full.lastIndexOf('.');
			if(dot < 0) continue;
			// (an image's sheet next to it, read some other way)
			for (sheet in ['.xml', '.txt', '.json']) keep(full.substr(0, dot) + sheet);
			// (a texture atlas: the whole folder, its other pages too)
			var dir:String = full.substr(0, full.lastIndexOf('/'));
			if(FileSystem.exists(dir + '/Animation.json'))
				for (name in FileSystem.readDirectory(dir)) keep(dir + '/' + name);
		}
		// (a V-Slice mod's: what says it's one, so its characters are read the V-Slice way there too)
		if(PolymodCompat.isPolymod(choice.folder)) keep(root + '_polymod_meta.json');
		if(files.length > 0) lastFiles = {choice: choice, files: files, stamp: stampOf(root, files)};
		return files;
	}

	static var lastFiles:{choice:SkinChoice, files:Array<String>, stamp:String} = null;
	static function stampOf(root:String, files:Array<String>):String
	{
		var stamp:StringBuf = new StringBuf();
		for (file in files)
		{
			var stat = try FileSystem.stat(root + file) catch(e:Dynamic) null;
			stamp.add(stat != null ? stat.size + ':' + stat.mtime.getTime() + ' ' : '- ');
		}
		return stamp.toString();
	}

	/** "md5 path" of each file (inside the mod's folder), and how big they are in all. */
	public static function manifest(folder:String, files:Array<String>):{lines:Array<String>, bytes:Float}
	{
		var root:String = Paths.mods(folder) + '/';
		var lines:Array<String> = [];
		var bytes:Float = 0;
		for (file in files)
		{
			try
			{
				if (ModTransfer.safePath(file) != file || !SENT.contains(haxe.io.Path.extension(file).toLowerCase())
					|| ModTransfer.fileSize(root + file) > MAX_BYTES - bytes) break;
				var md5:String = OnlineGuard.fileMd5(root + file); //(kept while the file is the same: only the first match reads it)
				if (md5 == null) break;
				bytes += ModTransfer.fileSize(root + file);
				lines.push(md5 + ' ' + file);
			}
			catch(e:Dynamic) {}
		}
		return {lines: lines, bytes: bytes};
	}

	/**
	 * If this computer has the same files of a skin, in the same mod: then the other player's skin is read from there.
	 */
	public static function haveSame(folder:String, lines:Array<String>):Bool
	{
		if(isBase(folder)) return true;
		if(!ModTransfer.validFolder(folder) || !FileSystem.exists(Paths.mods(folder))) return false;
		var files:Array<String> = [];
		for (line in lines) {
			if (line.length <= 33 || line.charAt(32) != ' ') return false;
			files.push(line.substr(33));
		}
		var mine:Array<String> = manifest(folder, files).lines;
		if(mine.length != lines.length) return false;
		for (i in 0...lines.length) if(mine[i] != lines[i]) return false;
		return true;
	}

	// ------------------------------------------------------------------------------------------
	// Sending (on a thread of its own)
	// ------------------------------------------------------------------------------------------

	/** Goes up as the files of a skin go or come: while it does, a slow connection isn't one that stopped. */
	public static var moved(default, null):Float = 0;

	public static function send(folder:String, files:Array<String>):Void
	{
		var ticket:Int = NetworkManager.startFiles();
		Thread.create(function() {
			var root:String = Paths.mods(folder) + '/';
			var buffer:haxe.io.Bytes = haxe.io.Bytes.alloc(64 * 1024);
			var input:sys.io.FileInput = null;
			try
			{
				var going:Bool = true;
				for (file in files)
				{
					going = NetworkManager.sendFile(ticket, 'SKIN_FILE|$file|${ModTransfer.fileSize(root + file)}');
					input = File.read(root + file, true);
					while(going)
					{
						var read:Int = 0;
						try read = input.readBytes(buffer, 0, buffer.length) catch(e:haxe.io.Eof) break;
						if(read <= 0) break;
						going = NetworkManager.sendFile(ticket, 'MOD_BIN|$read', buffer, read);
						moved += read;
					}
					input.close();
					input = null;
					if(!going || !NetworkManager.sendFile(ticket, 'SKIN_FILE_END')) return;
				}
				NetworkManager.sendFile(ticket, 'SKIN_DONE');
			}
			catch(e:Dynamic)
			{
				if (input != null) try input.close() catch (_:Dynamic) {}
				trace('[ONLINE] Could not send the skin: $e');
				NetworkManager.sendFile(ticket, 'SKIN_FAILED');
			}
		});
	}

	// ------------------------------------------------------------------------------------------
	// Receiving (on the network's thread, see NetworkManager)
	// ------------------------------------------------------------------------------------------

	/** If the blocks that come ("MOD_BIN") are a skin's file's (between "SKIN_FILE" and "SKIN_FILE_END"). */
	public static var writing(get, never):Bool;
	static var batch:IncomingFiles;
	static function get_writing():Bool {
		var current = batch;
		return current != null && current.writing;
	}

	public static function startReceiving(bytes:Float, lines:Array<String>):Bool
	{
		if (batch != null || !Math.isFinite(bytes) || bytes < 0 || bytes > MAX_BYTES
			|| lines.length < 1 || lines.length > IncomingFiles.MAX_FILES) return false;
		var paths = [];
		for (line in lines) {
			if (line.length <= 33 || line.charAt(32) != ' ') return false;
			paths.push(line.substr(33));
		}
		var root = Paths.mods(INCOMING);
		var next = new IncomingFiles(root, bytes, lines.length, paths);
		if (next.failed) return false;
		try {
			deleteFolder(root);
			FileSystem.createDirectory(root);
		} catch (_:Dynamic) return false;
		batch = next;
		return true;
	}

	public static function beginFile(path:String, size:Float):Void
	{
		var current = batch;
		if (current != null) current.begin(path, size, SENT);
	}

	public static function writeBlock(bytes:haxe.io.Bytes, length:Int):Void
	{
		var current = batch;
		if (current == null) return;
		current.write(bytes, length);
		moved += length;
	}

	public static function closeFile():Void
	{
		var current = batch;
		if (current != null) current.close();
	}

	public static function cancelReceiving():Void
	{
		var current = batch;
		if (current == null) return;
		batch = null;
		current.close();
		try deleteFolder(Paths.mods(INCOMING)) catch (_:Dynamic) {}
	}

	public static function finishReceiving():Bool
	{
		var current = batch;
		if (current == null || !current.complete()) {
			cancelReceiving();
			return false;
		}
		batch = null;
		try
		{
			deleteFolder(Paths.mods(RECEIVED));
			ModInstall.insist(function() FileSystem.rename(Paths.mods(INCOMING), Paths.mods(RECEIVED)), 0.5);
		}
		catch(e:Dynamic)
		{
			trace('[ONLINE] The other player\'s skin could not be kept: $e');
			try deleteFolder(Paths.mods(INCOMING)) catch(e:Dynamic) {}
			return false;
		}
		#if MODS_ALLOWED
		PolymodCompat.refresh(); //(a V-Slice mod's skin is read like the mod it came from)
		#end
		return true;
	}

	/** The other player's skin is gone (a new match, or the game closing the connection). */
	public static function clearReceived():Void
	{
		cancelReceiving();
		var had:Bool = FileSystem.exists(Paths.mods(RECEIVED));
		try deleteFolder(Paths.mods(INCOMING)) catch(e:Dynamic) {}
		try deleteFolder(Paths.mods(RECEIVED)) catch(e:Dynamic) {}
		#if MODS_ALLOWED
		if(had) PolymodCompat.refresh();
		#end
	}

	static function deleteFolder(path:String):Void
	{
		if(!FileSystem.exists(path)) return;
		for (name in FileSystem.readDirectory(path))
		{
			var full:String = path + '/' + name;
			if(FileSystem.isDirectory(full)) deleteFolder(full);
			else FileSystem.deleteFile(full);
		}
		FileSystem.deleteDirectory(path);
	}
	#end
}
