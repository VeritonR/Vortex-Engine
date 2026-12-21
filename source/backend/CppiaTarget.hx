package backend;

/**
 * Picks which compiled scripts (.cppia) belong to the platform the game runs on, like Polymod's `PolymodCPPIATarget` (V-Slice 0.9):
 * a mod can ship "menu.windows.cppia", "menu.mobile.cppia" and "menu.cppia", and only the one that fits best is loaded.
 * The last part of the name before ".cppia" is a tag when it's one of `KNOWN_TAGS` (in any case): the platform's own first, then
 * "desktop"/"mobile", then the file with no tag. A file for another platform is left out even when it's the only one.
 */
class CppiaTarget
{
	public static final KNOWN_TAGS:Array<String> = ['windows', 'macos', 'mac', 'linux', 'android', 'ios', 'switch', 'desktop', 'mobile'];

	static final EXTENSION:String = '.cppia';

	/**
	 * The tags that fit this platform, closest first.
	 */
	public static final tags:Array<String> =
		#if android ['android', 'mobile']
		#elseif ios ['ios', 'mobile']
		#elseif windows ['windows', 'desktop']
		#elseif mac ['macos', 'mac', 'desktop']
		#elseif linux ['linux', 'desktop']
		#else []
		#end;

	/**
	 * Keeps one compiled script per name, the one that fits this platform best (the first of them on a tie), in the order the
	 * names first show up with a file that fits.
	 */
	public static function select(paths:Array<String>):Array<String>
	{
		var best:Map<String, String> = [];
		var scores:Map<String, Int> = [];
		var order:Array<String> = [];
		for(path in paths)
		{
			var parts = split(path);
			var score:Int = rank(parts.tag);
			if(score < 0) continue;

			if(!best.exists(parts.base)) order.push(parts.base);
			else if(score >= scores.get(parts.base)) continue;

			best.set(parts.base, path);
			scores.set(parts.base, score);
		}
		return [for(base in order) best.get(base)];
	}

	/**
	 * How closely a tag fits this platform: lower is closer, -1 doesn't fit at all.
	 */
	public static function rank(tag:Null<String>):Int
		return (tag == null) ? tags.length : tags.indexOf(tag);

	/**
	 * A path split in the name its other platforms share and the tag it has (null if it has none).
	 */
	public static function split(path:String):{base:String, tag:Null<String>}
	{
		// (the extension as it's written: the folder search takes ".CPPIA" too)
		var ext:String = (path.length > EXTENSION.length && path.toLowerCase().endsWith(EXTENSION)) ? path.substr(path.length - EXTENSION.length) : '';
		var stem:String = path.substr(0, path.length - ext.length);
		var dot:Int = stem.lastIndexOf('.');
		if(dot <= 0 || dot < stem.lastIndexOf('/') || dot < stem.lastIndexOf('\\')) return {base: path, tag: null};

		var tag:String = stem.substr(dot + 1).toLowerCase();
		if(!KNOWN_TAGS.contains(tag)) return {base: path, tag: null};
		return {base: stem.substr(0, dot) + ext, tag: tag};
	}
}
