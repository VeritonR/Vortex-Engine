package backend;

#if sys
import sys.io.FileOutput;

/** Files belonging to one accepted offer, written only inside its staging directory. */
class IncomingFiles
{
	public static inline var MAX_FILES = 100000;
	public final files:Array<String> = [];
	public var failed(default, null):Bool = false;
	public var received(default, null):Float = 0;
	public var writing(default, null):Bool = false;
	final root:String;
	final bytes:Float;
	final count:Int;
	final allowed:Map<String, Bool>;
	final seen:Map<String, Bool> = [];
	var remaining:Float;
	var output:FileOutput;
	/** Programs that came with a mod: they're counted, and not written (see `ModTransfer.refused()`). */
	public var ignored(default, null):Int = 0;
	var ignoring:Bool = false;

	/** The player didn't want the scripts: one coming anyway isn't what they accepted. */
	final noScripts:Bool;

	public function new(root:String, bytes:Float, count:Int, ?paths:Array<String>, noScripts:Bool = false)
	{
		this.noScripts = noScripts;
		this.root = root;
		this.bytes = bytes;
		this.count = count;
		allowed = paths == null ? null : [];
		if (paths != null)
			for (path in paths)
			{
				var rel = ModTransfer.safePath(path);
				if (rel == null || allowed.exists(rel)) failed = true;
				else allowed.set(rel, true);
			}
	}

	public function begin(path:String, size:Float, ?extensions:Array<String>):Void
	{
		if (writing) {
			failed = true;
			close();
		}
		writing = true;
		ignoring = false;
		if (failed) return;
		var rel = ModTransfer.safePath(path);
		if (rel == null || seen.exists(rel) || files.length + ignored >= count || files.length >= MAX_FILES
			|| !Math.isFinite(size) || size < 0 || size != Math.ffloor(size) || size > bytes - received
			|| (allowed != null && !allowed.exists(rel)) || (noScripts && ModTransfer.isScript(rel))
			|| (extensions != null && !extensions.contains(haxe.io.Path.extension(rel).toLowerCase())))
		{
			failed = true;
			return;
		}
		if (ModTransfer.refused(rel))
		{
			ignoring = true;
			ignored++;
			remaining = size;
			seen.set(rel, true);
			return;
		}
		try
		{
			var full = root + '/' + rel;
			var dir = haxe.io.Path.directory(full);
			if (!sys.FileSystem.exists(dir)) sys.FileSystem.createDirectory(dir);
			if (sys.FileSystem.exists(full)) throw 'Duplicate file';
			output = sys.io.File.write(full, true);
			remaining = size;
			seen.set(rel, true);
			files.push(rel);
		}
		catch (_:Dynamic) failed = true;
	}

	public function write(block:haxe.io.Bytes, length:Int):Void
	{
		if (failed) return;
		if ((output == null && !ignoring) || length < 0 || length > remaining) {
			failed = true;
			return;
		}
		if (ignoring) {
			remaining -= length;
			received += length;
			return;
		}
		try {
			output.writeFullBytes(block, 0, length);
			remaining -= length;
			received += length;
		} catch (_:Dynamic) failed = true;
	}

	public function close():Void
	{
		writing = false;
		if (ignoring && remaining != 0) failed = true;
		ignoring = false;
		if (output == null) return;
		if (remaining != 0) failed = true;
		try output.flush() catch (_:Dynamic) failed = true;
		try output.close() catch (_:Dynamic) failed = true;
		output = null;
	}

	public function complete():Bool
	{
		if (writing) {
			close();
			return false;
		}
		return !failed && files.length + ignored == count && received == bytes;
	}
}
#end
