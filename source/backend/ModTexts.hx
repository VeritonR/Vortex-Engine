package backend;

#if sys
import flixel.system.frontEnds.AssetFrontEnd.FlxAssetType;

using StringTools;

/**
 * Lets Flixel read the texts of a mod by where they are ("mods/thing/images/sheet.xml"), not only the ones the game comes with: what
 * scripts give to `FlxAtlasFrames.fromSparrow()`, `loadSparrow()` and `FlxG.assets.getText()`, as on V-Slice.
 */
class ModTexts
{
	static final TEXTS:Array<String> = ['.xml', '.json', '.txt'];

	public static function init():Void
	{
		var assets = FlxG.assets;
		var exists = assets.exists;
		var getAssetUnsafe = assets.getAssetUnsafe;
		assets.exists = function(id:String, ?type:FlxAssetType):Bool
			return exists(id, type) || ((type == null || type == TEXT) && isModText(id));
		assets.getAssetUnsafe = function(id:String, type:FlxAssetType, useCache:Bool = true):Null<Any>
		{
			if(type == TEXT && !exists(id, type) && isModText(id)) return sys.io.File.getContent(MobileStorage.realPath(id));
			return getAssetUnsafe(id, type, useCache);
		}
	}

	// (an .xml can also be given as what it has inside: its end isn't one of these)
	static function isModText(id:String):Bool
	{
		if(id == null) return false;
		for (end in TEXTS)
			if(id.endsWith(end)) return MobileStorage.exists(id);
		return false;
	}
}
#end
