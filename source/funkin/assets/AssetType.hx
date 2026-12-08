package funkin.assets;

/**
 * V-Slice 0.9's kinds of files (`funkin.assets.Assets.AssetType`): names, like on 0.9 (an `enum abstract` of String there).
 * Its scripts give them to `funkin.assets.Assets` (`Assets.listInPath(path, AssetType.IMAGE)`) and their `queryAssets()`.
 */
class AssetType
{
	public static final IMAGE:String = 'IMAGE';
	public static final SOUND:String = 'SOUND';
	public static final MUSIC:String = 'MUSIC';
	public static final VIDEO:String = 'VIDEO';
	public static final TEXT:String = 'TEXT';
	public static final JSON:String = 'JSON';
	public static final SHADER:String = 'SHADER';
	public static final SCRIPT:String = 'SCRIPT';
	public static final SCRIPTED_CLASS:String = 'SCRIPTED_CLASS';
	public static final CHART:String = 'CHART';
	public static final STAGE:String = 'STAGE';
	public static final MOD:String = 'MOD';
	public static final XML:String = 'XML';
	public static final FONT:String = 'FONT';
	public static final MOVIE_CLIP:String = 'MOVIE_CLIP';
	public static final UNKNOWN:String = 'UNKNOWN';

	/** The kind of a file by its extension (or its whole name), like 0.9's `AssetsUtil.guessTypeByExtension()`. */
	public static function byExtension(ext:String):String
	{
		if(ext == null) return UNKNOWN;
		ext = ext.toLowerCase();
		var dot:Int = ext.lastIndexOf('.');
		if(dot > -1) ext = ext.substr(dot + 1);
		return switch(ext)
		{
			case 'png', 'jpg', 'jpeg', 'webp', 'astc', 'dds': IMAGE;
			case 'ogg', 'mp3', 'wav': SOUND;
			case 'mp4', 'webm', 'mov', 'mkv': VIDEO;
			case 'txt', 'md', 'srt', 'csv': TEXT;
			case 'json': JSON;
			case 'frag', 'vert': SHADER;
			case 'hx': SCRIPT;
			case 'hxc': SCRIPTED_CLASS;
			case 'fnfc': CHART;
			case 'fnfs': STAGE;
			case 'fnfmod': MOD;
			case 'xml': XML;
			case 'ttf', 'otf': FONT;
			case 'swf': MOVIE_CLIP;
			default: UNKNOWN;
		}
	}

	public static function fromLimeAssetType(?value:Dynamic):String return fromName(value);
	public static function fromOpenFLAssetType(?value:Dynamic):String return fromName(value);
	public static function fromFlxAssetType(?value:Dynamic):String return fromName(value);

	static function fromName(value:Dynamic):String
	{
		if(value == null) return null;
		var name:String = Std.string(value).toUpperCase();
		return switch(name)
		{
			case 'BINARY': UNKNOWN;
			case 'BITMAP', 'BITMAPDATA', 'IMAGE': IMAGE;
			default: name;
		}
	}
}
