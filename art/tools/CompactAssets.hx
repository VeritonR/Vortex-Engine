package;

import haxe.io.Bytes;
import sys.FileSystem;
import sys.io.File;
import sys.io.FileSeek;
import sys.io.Process;

using StringTools;

/**
 * Makes the game smaller to download. The songs and pictures in the engine's `assets` folder already went through it, so every
 * build has them small without needing anything. After adding new ones there:
 *
 *   haxe -cp art/tools --run CompactAssets --assets
 *
 * The exports and the APK's script use it too, on the copies they give out, for what was added and not made smaller yet.
 *
 *   - songs and sounds (.ogg) with far more quality than anyone hears (over MIN_KBPS) are written again at Vorbis' quality 6, about
 *     190 kbps. The others aren't touched. One is only used if it has exactly the same length, or the notes would be off
 *   - pictures (.png) are packed better by oxipng, without losing anything: the same pixels, in the same format
 *
 * It needs ffmpeg (songs) and oxipng (pictures), in the PATH or in art/tools/bin. Without one of them its part is skipped, with a
 * warning. What was done is kept in export/compact-cache, so only the first time takes minutes: that folder can be deleted.
 *
 * On a copy of the game's files: haxe -cp art/tools --run CompactAssets <folder>
 */
class CompactAssets
{
	/** Songs below this aren't touched: there's little to win, and writing them again only takes quality away. */
	static final MIN_KBPS:Float = 230;

	static final OGG_QUALITY:String = '6';

	/**
	 * What a Vorbis file of that quality says it is, in its start (stereo, 44100 Hz). A song that says this or less isn't written
	 * again, whatever its real size: it may have gone through here already, and each time takes some quality away.
	 */
	static final OGG_NOMINAL:Int = 192000;

	// (part of the name of what's in the cache: another one when the settings change)
	static final OGG_KEY:String = 'q6';
	static final PNG_KEY:String = 'o2';

	/** The engine's own files that went through here, one on each line: the MD5 and the size of what it was, and the MD5 of what it is now. */
	static final LIST:String = 'art/tools/compacted.txt';

	static var cache:String;
	static var work:String;

	static function main()
	{
		var args:Array<String> = Sys.args();
		if (args.length == 1 && args[0] == '--assets')
		{
			run(Tools.engineRoot() + '/assets', true);
			return;
		}
		if (args.length != 1 || !Tools.isDir(args[0]))
			Tools.fail('Say which folder: haxe -cp art/tools --run CompactAssets <a copy of the game\'s files, or --assets for the engine\'s own>');
		run(Tools.full(args[0]));
	}

	/** `ownFiles`: it's meant for the engine's own files (they're in Git), not a copy of them. */
	public static function run(folder:String, ownFiles:Bool = false)
	{
		var root:String = Tools.engineRoot();
		if (!ownFiles) for (own in ['$root/assets', '$root/example_mods', '$root/export/release/windows/bin'])
			if (Tools.samePath(folder, own) || Tools.inside(folder, own) || Tools.inside(own, folder))
				Tools.fail('"$folder" has the engine\'s own files, not a copy of them (for the assets folder, use --assets)');

		cache = '$root/export/compact-cache';
		work = '$cache/work';
		if (Tools.isDir(work)) Tools.deleteFolder(work); //(left by one that was stopped)
		FileSystem.createDirectory(work);

		var songs:Array<String> = [];
		var pictures:Array<String> = [];
		for (file in Tools.filesIn(folder))
		{
			var low:String = file.toLowerCase();
			if (low.endsWith('.ogg')) songs.push('$folder/$file');
			else if (low.endsWith('.png')) pictures.push('$folder/$file');
		}
		songs = songs.filter(file -> {
			var info = oggInfo(file);
			return info != null && info.kbps >= MIN_KBPS && (info.nominal <= 0 || info.nominal > OGG_NOMINAL);
		});

		compact('songs', songs, 'ogg', OGG_KEY, 'ffmpeg', '-version', 6, makeSongs, sameSong);
		compact('pictures', pictures, 'png', PNG_KEY, 'oxipng', '--version', 40, makePictures, samePicture);
		Tools.deleteFolder(work);
		if (ownFiles) saveList();
	}

	static var originals:Map<String, {hash:String, size:Float}> = null;
	static var changedNow:Map<String, {hash:String, size:Float}> = [];

	/** What a file of the engine was before it went through here (the same as it is now, if it didn't). */
	public static function originalOf(file:String):{hash:String, size:Float}
	{
		if (originals == null) originals = readList();
		var hash:String = Tools.md5(file);
		return originals.exists(hash) ? originals.get(hash) : {hash: hash, size: Tools.fileSize(file)};
	}

	/** If a file of the engine is the same as another (one of V-Slice's), or what this tool made out of it. */
	public static function sameFile(ours:String, original:String):Bool
	{
		var hash:String = Tools.md5(original);
		return originalOf(ours).hash == hash || Tools.md5(ours) == hash;
	}

	// (by the MD5 of what each one is now)
	static function readList():Map<String, {hash:String, size:Float}>
	{
		var list:Map<String, {hash:String, size:Float}> = [];
		var file:String = Tools.engineRoot() + '/$LIST';
		if (Tools.isFile(file))
			for (line in Tools.readText(file).split('\n'))
			{
				var parts:Array<String> = line.trim().split(' ');
				if (parts.length == 3) list.set(parts[2], {hash: parts[0], size: Std.parseFloat(parts[1])});
			}
		return list;
	}

	static function saveList()
	{
		var list = readList();
		for (made => was in changedNow) list.set(made, was);
		var lines:Array<String> = [for (made => was in list) '${was.hash} ${Std.string(was.size)} $made'];
		lines.sort(Tools.compare);
		File.saveContent(Tools.engineRoot() + '/$LIST', lines.join('\n') + '\n');
	}

	static function compact(what:String, files:Array<String>, ext:String, key:String, program:String, versionFlag:String, atOnce:Int,
		make:(program:String, names:Array<String>, sources:Array<String>)->Void, same:(a:String, b:String)->Bool)
	{
		if (files.length == 0) return;
		var tool:String = find(program, versionFlag);
		if (tool == null)
		{
			Sys.println('WARNING: $program was not found, so the $what stay at their full size (see "Smaller files" in docs/BUILDING.md)');
			return;
		}

		// what was already done before comes from the cache
		var hashes:Map<String, String> = [];
		var missing:Array<String> = [];
		var sourceOf:Map<String, String> = [];
		for (file in files)
		{
			var hash:String = Tools.md5(file) + '-$key.$ext';
			hashes.set(file, hash);
			if (sourceOf.exists(hash) || FileSystem.exists('$cache/$hash') || FileSystem.exists('$cache/$hash.same')) continue;
			sourceOf.set(hash, file);
			missing.push(hash);
		}
		var done:Int = 0;
		while (done < missing.length)
		{
			var names:Array<String> = missing.slice(done, done + atOnce);
			make(tool, names, [for (name in names) sourceOf[name]]);
			for (name in names)
			{
				var made:String = '$work/$name';
				var source:String = sourceOf[name];
				if (Tools.isFile(made) && Tools.fileSize(made) < Tools.fileSize(source) && same(source, made)) FileSystem.rename(made, '$cache/$name');
				else
				{
					// (nothing to win, or it couldn't be made: the file stays as it is)
					if (FileSystem.exists(made)) FileSystem.deleteFile(made);
					File.saveContent('$cache/$name.same', '');
				}
			}
			done += names.length;
			Sys.println('  $what: $done of ${missing.length}');
		}

		var before:Float = 0;
		var after:Float = 0;
		var changed:Int = 0;
		for (file in files)
		{
			var size:Float = Tools.fileSize(file);
			before += size;
			var ready:String = '$cache/${hashes[file]}';
			if (FileSystem.exists(ready))
			{
				File.copy(ready, file);
				changedNow.set(Tools.md5(ready), {hash: hashes[file].substr(0, 32), size: size});
				changed++;
			}
			after += Tools.fileSize(file);
		}
		Sys.println('Smaller $what: $changed of ${files.length}, ${Tools.mb(before)} to ${Tools.mb(after)}');
	}

	static function makeSongs(ffmpeg:String, names:Array<String>, sources:Array<String>)
	{
		// (each ffmpeg uses one core: several at the same time)
		var running:Array<Process> = [for (i in 0...names.length)
			new Process(ffmpeg, ['-v', 'error', '-nostdin', '-y', '-i', sources[i], '-vn', '-c:a', 'libvorbis', '-q:a', OGG_QUALITY, '$work/${names[i]}'])];
		for (i in 0...running.length)
		{
			var errors:String = running[i].stderr.readAll().toString().trim();
			if (running[i].exitCode() != 0)
			{
				Sys.println('  not changed (${Tools.baseName(sources[i])}): $errors');
				if (FileSystem.exists('$work/${names[i]}')) FileSystem.deleteFile('$work/${names[i]}');
			}
			running[i].close();
		}
	}

	static function makePictures(oxipng:String, names:Array<String>, sources:Array<String>)
	{
		for (i in 0...names.length) File.copy(sources[i], '$work/${names[i]}');
		// (--nx: the colors stay in the format they had, so the game reads them exactly as before)
		Sys.command(oxipng, ['-q', '-o', '2', '--nx', '--strip', 'safe'].concat([for (name in names) '$work/$name']));
	}

	static function sameSong(a:String, b:String):Bool
	{
		var one = oggInfo(a);
		var other = oggInfo(b);
		return one != null && other != null && one.samples == other.samples && one.rate == other.rate && one.channels == other.channels;
	}

	// (the size, the bits and the kind of color, from the start of the file; oxipng checks the rest by itself)
	static function samePicture(a:String, b:String):Bool
	{
		var one:Bytes = readPart(a, 0, 26);
		var other:Bytes = readPart(b, 0, 26);
		return one.length == 26 && one.compare(other) == 0;
	}

	/** The length and quality of a Vorbis file, from its first and last pages, or null when it isn't one. */
	static function oggInfo(file:String):Null<{samples:Float, rate:Int, channels:Int, kbps:Float, nominal:Int}>
	{
		var size:Float = Tools.fileSize(file);
		var head:Bytes = readPart(file, 0, 64);
		if (head.length < 64 || head.getString(0, 4) != 'OggS' || head.get(28) != 1 || head.getString(29, 6) != 'vorbis') return null;
		var channels:Int = head.get(39);
		var rate:Int = head.getInt32(40);

		var tail:Bytes = readPart(file, Std.int(Math.max(0, size - 70000)), 70000); //(a page is 65307 bytes at most)
		var at:Int = tail.length - 14;
		while (at >= 0 && !(tail.get(at) == 'O'.code && tail.get(at + 1) == 'g'.code && tail.get(at + 2) == 'g'.code && tail.get(at + 3) == 'S'.code)) at--;
		if (at < 0 || rate <= 0) return null;
		var low:Float = tail.getInt32(at + 6);
		if (low < 0) low += 4294967296.0;
		var samples:Float = low + tail.getInt32(at + 10) * 4294967296.0;
		if (samples <= 0) return null;
		return {samples: samples, rate: rate, channels: channels, kbps: size * 8 / (samples / rate) / 1000, nominal: head.getInt32(48)};
	}

	static function readPart(file:String, from:Int, length:Int):Bytes
	{
		var input = File.read(file, true);
		input.seek(from, FileSeek.SeekBegin);
		var buffer:Bytes = Bytes.alloc(length);
		var got:Int = 0;
		try
		{
			while (got < length) got += input.readBytes(buffer, got, length - got);
		}
		catch (e:haxe.io.Eof) {}
		input.close();
		return buffer.sub(0, got);
	}

	static function find(program:String, versionFlag:String):String
	{
		var own:String = Tools.engineRoot() + '/art/tools/bin/' + program + (Sys.systemName() == 'Windows' ? '.exe' : '');
		for (path in [own, program])
		{
			if (path == own && !Tools.isFile(own)) continue;
			try
			{
				var test:Process = new Process(path, [versionFlag]);
				test.stdout.readAll();
				var code:Int = test.exitCode();
				test.close();
				if (code == 0) return path;
			}
			catch (e:Dynamic) {}
		}
		return null;
	}
}
