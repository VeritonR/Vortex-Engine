package funkin.data.stickers;

import funkin.ui.transition.stickers.StickerPack;

/**
 * Where the sticker packs come from: a script's own pack for an id if one says it's that id, the pack's file if not.
 */
class StickerRegistry
{
	public static final STICKER_DATA_VERSION:String = '1.0.0';
	public static final STICKER_DATA_VERSION_RULE:String = '1.0.x';

	public static var instance(get, never):StickerRegistry;
	static var _instance:StickerRegistry = null;
	static function get_instance():StickerRegistry
	{
		if(_instance == null) _instance = new StickerRegistry();
		return _instance;
	}

	function new() {}

	/**
	 * A sticker pack, null if there's no such pack.
	 */
	/**
	 * The default sticker pack (V-Slice's).
	 */
	public function fetchDefault():StickerPack
		return fetchEntry(backend.StickerTransition.DEFAULT_PACK);

	/**
	 * A sticker pack's file read from its text (V-Slice's).
	 */
	public function parseEntryDataRaw(contents:String, ?fileName:String):Dynamic
	{
		if(contents == null) return null;
		try return haxe.Json.parse(contents) catch(e:Dynamic) {}
		return null;
	}

	public function fetchEntry(id:String, ?params:Dynamic):StickerPack
	{
		if(id == null || id.length < 1) return null;

		#if HSCRIPT_ALLOWED
		var scripted:StickerPack = backend.VSliceScripts.makeStickerPackScript(id);
		if(scripted != null) return scripted;
		#end
		return hasEntry(id) ? new StickerPack(id) : null;
	}

	public function hasEntry(id:String):Bool
	{
		return parseEntryData(id) != null;
	}

	public function parseEntryData(id:String):Dynamic
	{
		if(id == null) return null;
		var raw:String = Paths.getTextFromFile('data/stickerpacks/$id.json');
		if(raw == null) return null;
		if(raw.fastCodeAt(0) == 0xFEFF) raw = raw.substr(1);
		try
		{
			return haxe.Json.parse(raw);
		}
		catch(e:Dynamic)
		{
			trace('The sticker pack "$id" could not be read: $e');
			return null;
		}
	}

	public function parseEntryDataWithMigration(id:String, ?version:Dynamic):Dynamic return parseEntryData(id);
}
