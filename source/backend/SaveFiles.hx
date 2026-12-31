package backend;

import flixel.util.FlxSave;
#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Opens the game's saves without trusting that the file is whole.
 *
 * A save is written over the old one: with the game (or the phone, or the computer's power) cut in the middle of it, half a file is
 * left. On a computer flixel then gives a save with no data and the game stopped before its first screen, every time, until the file
 * was deleted by hand; on a phone everything was lost without a word. The last one that was whole is kept beside it
 * ("funkin.sol.bak", from when the game was opened) and takes its place, and the broken one stays as "funkin.sol.broken".
 */
class SaveFiles
{
	static var checked:Map<String, Bool> = [];

	/** Like `save.bind()`, in the game's save folder. After it `save.data` is never null. */
	public static function bind(save:FlxSave, name:String, ?path:String):Bool
	{
		if(path == null) path = CoolUtil.getSavePath();
		#if sys
		var id:String = path + '/' + name;
		if(!checked.exists(id))
		{
			checked.set(id, true);
			try check(fileOf(name, path)) catch(e:Dynamic) trace('Could not check the save "$name": $e');
		}
		#end

		var bound:Bool = save.bind(name, path, function(raw, error):Null<Any> return cast {});
		if(save.data == null) @:privateAccess save.data = {};
		return bound;
	}

	#if sys
	static function check(file:String):Void
	{
		var backup:String = file + '.bak';
		if(FileSystem.exists(file))
		{
			var text:String = File.getContent(file);
			if(isWhole(text))
			{
				if(!FileSystem.exists(backup) || File.getContent(backup) != text) File.saveContent(backup, text);
				return;
			}
			if(text.length > 0) File.saveContent(file + '.broken', text);
		}
		else return; //(deleted by the player, to start again)

		if(FileSystem.exists(backup) && isWhole(File.getContent(backup)))
		{
			trace('The save "$file" was broken: back to how it was the last time the game opened');
			File.copy(backup, file);
		}
		else
		{
			trace('The save "$file" was broken and there is no copy of it: starting a new one');
			FileSystem.deleteFile(file);
		}
	}

	static function isWhole(text:String):Bool
	{
		if(text == null || text.length < 1) return false;
		try
		{
			var reader = new haxe.Unserializer(text);
			reader.setResolver(cast {resolveEnum: Type.resolveEnum, resolveClass: resolveClass});
			return reader.unserialize() != null;
		}
		catch(e:Dynamic) {}
		return false;
	}

	static function resolveClass(name:String):Class<Dynamic>
		return FlxSave.resolveFlixelClasses(name);

	// Where flixel has it (OpenFL's own place on a phone)
	static function fileOf(name:String, path:String):String
	{
		#if mobile
		return haxe.io.Path.normalize(lime.system.System.applicationStorageDirectory + '/' + path + '/' + name + '.sol');
		#else
		return haxe.io.Path.normalize(lime.system.System.applicationStorageDirectory + '/../../../' + path + '/' + name + '.sol');
		#end
	}
	#end
}
