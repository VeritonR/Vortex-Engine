import sys.FileSystem;
import sys.io.File;

using StringTools;

/**
 * Makes the table of the base game's files asked for by their V-Slice 0.9 place (see backend.VSliceLayout.baseFile()).
 *
 * V-Slice 0.9 moved the files of the base game ("images/characters/BOYFRIEND.png" is "gameplay/characters/bf/bf.png"), and keeps a
 * list of every moved file in its `funkin.modding.compat.Paths` (old place => new place) to read mods made the old way. Mods made for
 * 0.9 ask for them by the new place, and the engine has them where 0.8 did. This turns the list around: for each new place, the file
 * of the engine it is (its V-Slice base content first, "assets/vslice", then the engine's own), with the capital letters of the real
 * file (phones tell them apart). The files the engine doesn't have are left out.
 *
 * The list of 0.9 has some mistakes (its "gameplay/dialogue/boxes/roses/click.ogg" is the old "week6/sounds/pixelText.ogg", but
 * the list says "textboxClick"). Given the folder of 0.9's own files, a file of the engine with the same bytes as the 0.9 one wins
 * over the names, out of all the files the list points to. The files of 0.9 the list doesn't have at all (Character Select's
 * players, the Freeplay icons) get the engine's file with the same bytes too, when there's one.
 *
 * It runs with Haxe itself. From the engine's folder:
 *
 *   haxe art/build_vslice09_paths.hxml <0.9's compat/Paths.hx> <engine folder> [0.9's assets folder] [--dry]
 *   haxe art/build_vslice09_paths.hxml "F:/Funkin-0.9/source/funkin/modding/compat/Paths.hx" "F:/Vortex Engine" "F:/Funkin-0.9/assets"
 */
class BuildVSlice09Paths
{
	static inline final OUTPUT:String = 'assets/base_game/compat/vslice-0.9-paths.txt';

	static var ENGINE:String;

	static function main()
	{
		var all:Array<String> = Sys.args();
		var args:Array<String> = [for (a in all) if (!a.startsWith('--')) a];
		if (args.length < 2) Tools.fail('Usage: haxe art/build_vslice09_paths.hxml <0.9 compat/Paths.hx> <engine folder> [0.9 assets folder] [--dry]');
		var newAssets:String = (args.length > 2) ? Tools.full(args[2]).replace('\\', '/') : null;
		var source:String = Tools.full(args[0]);
		ENGINE = Tools.full(args[1]).replace('\\', '/');
		if (ENGINE.endsWith('/')) ENGINE = ENGINE.substr(0, ENGINE.length - 1);

		// "'assets/images/x.png' => 'assets/gameplay/x.png'," inside of `PATHS`
		var text:String = Tools.readText(source);
		var start:Int = text.indexOf('static final PATHS');
		if (start < 0) Tools.fail('No PATHS table in $source');
		var end:Int = text.indexOf('];', start);
		var entry:EReg = ~/'assets\/([^']+)'\s*=>\s*'assets\/([^']+)'/g;
		var olds:Map<String, Array<String>> = [];
		var order:Array<String> = [];
		var pos:Int = start;
		while (entry.matchSub(text, pos, end - pos))
		{
			var old:String = entry.matched(1);
			var now:String = entry.matched(2);
			if (!olds.exists(now))
			{
				olds.set(now, []);
				order.push(now);
			}
			olds.get(now).push(old);
			var matched = entry.matchedPos();
			pos = matched.pos + matched.len;
		}

		var lines:Array<String> = [];
		var missing:Int = 0;
		var byContent:Int = 0;
		order.sort(Tools.compare);

		// every file of the engine the list points to, for the check of the bytes
		var pointed:Array<String> = [];
		if (newAssets != null)
		{
			for (now in order) for (file in candidates(olds.get(now))) if (!pointed.contains(file)) pointed.push(file);
		}

		for (now in order)
		{
			var found:String = null;
			if (newAssets != null && Tools.isFile('$newAssets/$now'))
			{
				// (the one with the same bytes: the ones this entry names first, then any other the list points to)
				var named:Array<String> = candidates(olds.get(now));
				found = sameBytes('$newAssets/$now', named);
				if (found == null) found = sameBytes('$newAssets/$now', [for (file in pointed) if (!named.contains(file)) file]);
				if (found != null && found != named[0]) byContent++;
			}
			// the V-Slice base content first (what V-Slice mods get from the base game), then the engine's own files
			for (old in olds.get(now)) if (found == null) found = runtimeFile('vslice/$old');
			for (old in olds.get(now))
			{
				if (found == null) found = runtimeFile(old);
				if (found == null && !old.startsWith('shared/')) found = runtimeFile('shared/$old');
			}
			// (the engine keeps some under a place of its own: "music/freakyMenu.ogg", with no folder. The one with the same bytes)
			if (found == null && newAssets != null && Tools.isFile('$newAssets/$now') && Tools.fileSize('$newAssets/$now') >= MIN_UNLISTED_SIZE)
				found = sameBytes('$newAssets/$now', engineFilesOfSize(Tools.fileSize('$newAssets/$now')));
			if (found == null)
			{
				missing++;
				continue;
			}
			lines.push('$now\tassets/$found');
		}

		Sys.println('${order.length} files moved by 0.9, ${lines.length} found in the engine, $missing not, $byContent picked by their bytes');

		// 0.9's own files its list forgot (Character Select's "ui/character-select/characters/bf/" is the old "charSelect/bfChill/"):
		// the engine's file with the same bytes, when there's one
		if (newAssets != null)
		{
			var listed:Map<String, Bool> = [for (now in order) now => true];
			var added:Int = 0;
			for (now in Tools.filesIn(newAssets))
			{
				if (listed.exists(now) || now.startsWith('.') || now.startsWith('exclude/') || Tools.fileSize('$newAssets/$now') < MIN_UNLISTED_SIZE) continue;
				var found:String = sameBytes('$newAssets/$now', engineFilesOfSize(Tools.fileSize('$newAssets/$now')));
				if (found == null) continue;
				lines.push('$now\tassets/$found');
				added++;
			}
			lines.sort(Tools.compare);
			Sys.println('$added more files of 0.9 that its list does not have, found by their bytes');
		}
		if (all.contains('--dry')) return;
		var output:String = '$ENGINE/$OUTPUT';
		Tools.makeFolderOf(output);
		File.saveContent(output, lines.join('\n') + '\n');
		Sys.println('Saved $OUTPUT');
	}

	// The engine's files these old places are, in the order a pick by name looks at them (see main())
	static function candidates(oldPaths:Array<String>):Array<String>
	{
		var found:Array<String> = [];
		inline function add(file:String) if (file != null && !found.contains(file)) found.push(file);
		for (old in oldPaths) add(runtimeFile('vslice/$old'));
		for (old in oldPaths)
		{
			add(runtimeFile(old));
			if (!old.startsWith('shared/')) add(runtimeFile('shared/$old'));
		}
		return found;
	}

	// (small files are too alike to tell apart by their bytes: an empty "spritemap", a one-line text)
	static inline final MIN_UNLISTED_SIZE:Float = 256;

	/**
	 * The folders of the engine's files and where each one ends up in the game's "assets" folder (see Project.xml), the V-Slice base
	 * content ("base_game/vslice") first.
	 */
	static final ENGINE_FOLDERS:Array<{folder:String, runtime:String}> = [
		{folder: 'assets/base_game/vslice', runtime: 'vslice/'},
		{folder: 'assets/base_game', runtime: ''},
		{folder: 'assets/week_assets', runtime: ''},
		{folder: 'assets/translations', runtime: ''},
		{folder: 'assets/shared', runtime: 'shared/'},
		{folder: 'assets/secrets', runtime: 'shared/'},
		{folder: 'assets/fonts', runtime: 'fonts/'},
		{folder: 'assets/songs', runtime: 'songs/'},
		{folder: 'assets/videos', runtime: 'videos/'}
	];

	static var bySize:Map<String, Array<String>> = null;

	// Every file of the engine with that size, as the game's "assets" folder has it ("shared/images/x.png")
	static function engineFilesOfSize(size:Float):Array<String>
	{
		if (bySize == null)
		{
			bySize = [];
			for (source in ENGINE_FOLDERS)
			{
				var root:String = '$ENGINE/${source.folder}';
				if (!Tools.isDir(root)) continue;
				for (rel in Tools.filesIn(root))
				{
					if (source.folder == 'assets/base_game' && rel.startsWith('vslice/')) continue; //(above, first)
					var runtime:String = source.runtime + rel;
					if (engineFiles.exists(runtime)) continue;
					engineFiles.set(runtime, '$root/$rel');
					var key:String = Std.string(original('$root/$rel').size);
					if (!bySize.exists(key)) bySize.set(key, []);
					bySize.get(key).push(runtime);
				}
			}
		}
		var found:Array<String> = bySize.get(Std.string(size));
		return (found != null) ? found : [];
	}

	static var engineFiles:Map<String, String> = [];
	static var known:Map<String, {hash:String, size:Float}> = [];

	// (as it was before it was made smaller, see CompactAssets: that's what 0.9 has)
	static function original(file:String):{hash:String, size:Float}
	{
		if (!known.exists(file)) known.set(file, CompactAssets.originalOf(file));
		return known.get(file);
	}

	// The first of these engine files ("shared/images/x.png") with the same bytes as that file, null if none
	static function sameBytes(file:String, engine:Array<String>):String
	{
		var size:Float = Tools.fileSize(file);
		var hash:String = null;
		for (runtime in engine)
		{
			var real:String = engineFiles.get(runtime);
			if (real == null || original(real).size != size) continue;
			if (hash == null) hash = Tools.md5(file);
			if (original(real).hash == hash)
			{
				// (the pictures of the Classic BF Skin option are the base game's own: the file is the one they take the place of)
				var classic:Int = runtime.indexOf('classicBF/');
				return (classic > -1) ? runtime.substr(classic + 'classicBF/'.length) : runtime;
			}
		}
		return null;
	}

	/**
	 * The file of the game's "assets" folder this is ("shared/images/x.png"), with its real capital letters, if the engine has it:
	 * the folders of the engine's own files that end up there (see Project.xml). Null if it doesn't.
	 */
	static function runtimeFile(path:String):String
	{
		var sources:Array<String> = ['assets', 'assets/week_assets', 'assets/base_game', 'assets/translations'];
		if (path.startsWith('shared/')) sources.push('assets/secrets:shared/');
		for (sourceFolder in sources)
		{
			var folder:String = sourceFolder;
			var rest:String = path;
			var colon:Int = sourceFolder.indexOf(':');
			if (colon > -1)
			{
				// (a folder put in the place of another one: "assets/secrets" is "assets/shared")
				folder = sourceFolder.substr(0, colon);
				var prefix:String = sourceFolder.substr(colon + 1);
				rest = path.substr(prefix.length);
			}
			var real:String = realCase('$ENGINE/$folder', rest);
			if (real != null)
			{
				var runtime:String = path.substr(0, path.length - rest.length) + real;
				engineFiles.set(runtime, '$ENGINE/$folder/$real');
				return runtime;
			}
		}
		return null;
	}

	static var listings:Map<String, Array<String>> = [];

	// The path inside of a folder with the capital letters of the real files (Windows doesn't tell them apart), null if it isn't there
	static function realCase(folder:String, path:String):String
	{
		var here:String = folder;
		var parts:Array<String> = [];
		for (part in path.split('/'))
		{
			var names:Array<String> = listings.get(here);
			if (names == null)
			{
				names = (FileSystem.exists(here) && FileSystem.isDirectory(here)) ? FileSystem.readDirectory(here) : [];
				listings.set(here, names);
			}
			var name:String = null;
			for (n in names) if (n == part) name = n;
			if (name == null) for (n in names) if (n.toLowerCase() == part.toLowerCase()) name = n;
			if (name == null) return null;
			parts.push(name);
			here += '/' + name;
		}
		return FileSystem.isDirectory(here) ? null : parts.join('/');
	}
}
