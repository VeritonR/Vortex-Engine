package backend;

#if sys
import sys.FileSystem;
import sys.io.File;

/**
 * Puts the files received online in their place (see ModTransfer): a whole mod, or some files of one that's here already, with the old
 * ones kept in "mods_backup". All of them or none: if one can't be put there, the ones before it go back.
 *
 * The game (or the phone) can be closed in the middle of it too. What's being done to a mod that was here is written in `JOURNAL` before
 * anything is touched, and `recover()` puts the mod back the way it was the next time the game opens.
 */
#if cpp
@:build(backend.macro.NativeCode.include(['backend/native/vortex_disk.cpp']))
#end
class ModInstall
{
	static inline var JOURNAL:String = ModTransfer.BACKUP + 'unfinished.txt';

	public final folder:String;
	final temp:String;
	final target:String;
	final files:Array<String>;
	final removed:Array<String>;
	var moved:Array<{src:String, dst:String}> = [];

	/** `files`, written in `temp`, go to the mod. With `removed` the mod is here already: those are taken out of it. */
	public function new(folder:String, temp:String, files:Array<String>, removed:Array<String>)
	{
		this.folder = folder;
		this.temp = temp;
		this.files = files;
		this.removed = removed;
		target = Paths.mods(folder);
	}

	/** Moves the files. Can take a moment on a phone: on a thread of its own. False if it couldn't (everything's the way it was). */
	public function place():Bool
	{
		try
		{
			if(removed == null) move(temp, target); //(a single step: it's there whole or it isn't)
			else update();
		}
		catch(e:Dynamic)
		{
			trace('Could not install "$folder": $e');
			undo();
			return false;
		}
		deleteFolder(temp);
		return true;
	}

	function update():Void
	{
		if(!FileSystem.exists(target) || !FileSystem.isDirectory(target)) throw 'Missing mod';
		if(FileSystem.exists(JOURNAL)) throw 'Another update has to be undone first (when the game opens)';
		var base:String = ModTransfer.BACKUP + folder + ' ' + DateTools.format(Date.now(), '%Y-%m-%d %H-%M-%S');
		var backup:String = base;
		var serial:Int = 0;
		while(FileSystem.exists(backup)) backup = base + '-' + (++serial);

		// "R path": there's one here, to be put back. "N path": there's none, the new one would have to go
		var lines:Array<String> = [folder, backup.substr(ModTransfer.BACKUP.length), temp];
		for (rel in files.concat(removed))
		{
			var here:Bool = FileSystem.exists(target + '/' + rel);
			if(here && FileSystem.isDirectory(target + '/' + rel)) throw 'Expected a file';
			lines.push((here ? 'R ' : 'N ') + rel);
		}
		if(!FileSystem.exists(ModTransfer.BACKUP)) FileSystem.createDirectory(ModTransfer.BACKUP);
		File.saveContent(JOURNAL, lines.join('\n') + '\n.');

		for (rel in files)
		{
			if(FileSystem.exists(target + '/' + rel)) move(target + '/' + rel, backup + '/' + rel);
			move(temp + '/' + rel, target + '/' + rel);
		}
		for (rel in removed)
			if(FileSystem.exists(target + '/' + rel)) move(target + '/' + rel, backup + '/' + rel);
		insist(function() FileSystem.deleteFile(JOURNAL));
	}

	/** Test runs: the next moves that fail before one works. */
	public static var failMoves:Int = 0;

	/**
	 * Does something with a file, again and again for a moment if it fails: on Windows an antivirus looks into what was just written, and
	 * a folder can't be moved while it does.
	 */
	public static function insist(action:Void->Void, seconds:Float = 3):Void
	{
		var until:Float = haxe.Timer.stamp() + seconds;
		while(true)
		{
			try
			{
				if(failMoves > 0 && failMoves-- > 0) throw 'Could not rename (test)';
				action();
				return;
			}
			catch(e:Dynamic)
			{
				if(haxe.Timer.stamp() >= until) throw e;
				Sys.sleep(0.05);
			}
		}
	}

	function move(src:String, dst:String):Void
	{
		if(FileSystem.exists(dst)) throw 'Destination already exists';
		makeFolderFor(dst);
		// (a file missing isn't one that's busy)
		if(!FileSystem.exists(src)) throw 'Missing file';
		insist(function() FileSystem.rename(src, dst));
		moved.push({src: src, dst: dst});
	}

	/** Everything goes back where it was, the last one first. */
	public function undo():Void
	{
		var whole:Bool = true;
		while(moved.length > 0)
		{
			var step = moved.pop();
			try insist(function() FileSystem.rename(step.dst, step.src), 1)
			catch(e:Dynamic)
			{
				whole = false;
				trace('Restore failed: $e');
			}
		}
		// (if something couldn't go back, it's tried again when the game opens)
		if(!whole) return;
		try if(FileSystem.exists(JOURNAL)) FileSystem.deleteFile(JOURNAL) catch(e:Dynamic) {}
		deleteFolder(temp);
	}

	/**
	 * When the game opens: a mod whose update was cut in the middle goes back to what it was, and what was being received is deleted.
	 */
	public static function recover():Void
	{
		try
		{
			if(FileSystem.exists(JOURNAL))
			{
				restore(File.getContent(JOURNAL).split('\n'));
				FileSystem.deleteFile(JOURNAL);
			}
			// (while a journal is there its files are needed to know what was moved)
			deleteFolder(ModTransfer.INCOMING);
		}
		catch(e:Dynamic) trace('Could not undo an unfinished mod update: $e');
	}

	static function restore(lines:Array<String>):Void
	{
		// (cut while it was being written: nothing had been moved yet)
		if(lines.length < 4 || lines[lines.length - 1] != '.') return;
		var folder:String = lines[0], backup:String = lines[1], temp:String = lines[2];
		if(!ModTransfer.validFolder(folder) || !ModTransfer.validFolder(backup) || !temp.startsWith(ModTransfer.INCOMING)
			|| ModTransfer.safePath(temp) == null) return;
		trace('The update of the mod "$folder" was cut in the middle: putting its files back');
		var target:String = Paths.mods(folder) + '/';
		for (line in lines.slice(3, lines.length - 1))
		{
			var rel:String = ModTransfer.safePath(line.substr(2));
			if(rel == null) continue;
			var kept:String = ModTransfer.BACKUP + backup + '/' + rel;
			if(line.startsWith('R '))
			{
				if(!FileSystem.exists(kept)) continue; //(it hadn't been touched)
				if(FileSystem.exists(target + rel)) FileSystem.deleteFile(target + rel);
				FileSystem.rename(kept, target + rel);
			}
			else if(FileSystem.exists(target + rel) && !FileSystem.exists(temp + '/' + rel)) FileSystem.deleteFile(target + rel);
		}
	}

	/** The space left where the mods go, in bytes (-1: the system doesn't say). */
	public static function freeSpace():Float
	{
		#if cpp
		return untyped __cpp__('vortex_disk::freeSpace({0})', '.');
		#else
		return -1;
		#end
	}

	public static function makeFolderFor(file:String):Void
	{
		var dir:String = haxe.io.Path.directory(file);
		if(dir.length > 0 && !FileSystem.exists(dir)) FileSystem.createDirectory(dir);
	}

	/** Deletes a folder of what's being received (nothing if it's not there, or if something in it can't be). */
	public static function deleteFolder(path:String):Void
	{
		try
		{
			if(!FileSystem.exists(path)) return;
			for (name in FileSystem.readDirectory(path))
			{
				var full:String = haxe.io.Path.addTrailingSlash(path) + name;
				if(FileSystem.isDirectory(full)) deleteFolder(full);
				else FileSystem.deleteFile(full);
			}
			FileSystem.deleteDirectory(haxe.io.Path.removeTrailingSlashes(path));
		}
		catch(e:Dynamic) {}
	}
}
#end
