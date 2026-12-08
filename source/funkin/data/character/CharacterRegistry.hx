package funkin.data.character;

import objects.Character;

/**
 * V-Slice 0.9's registry of characters (in 0.8 the `CharacterDataParser`, which is still here): `CharacterRegistry.instance`.
 * Its characters are the engine's, made out of the mod's character files, see `CharacterDataParser`.
 */
class CharacterRegistry
{
	public static final CHARACTER_DATA_VERSION:String = CharacterDataParser.CHARACTER_DATA_VERSION;
	public static final CHARACTER_DATA_VERSION_RULE:String = CharacterDataParser.CHARACTER_DATA_VERSION_RULE;

	public static var instance(get, never):CharacterRegistry;
	static var _instance:CharacterRegistry = null;
	static function get_instance():CharacterRegistry
	{
		if(_instance == null) _instance = new CharacterRegistry();
		return _instance;
	}

	public final registryId:String = 'characters';

	public function new() {}

	/** Makes a character, not placed anywhere yet (`stage.addCharacter(character, type)` does that). Null if there's no such one. */
	public function fetchEntry(id:String, ?params:Dynamic):Character return CharacterDataParser.fetchCharacter(id);

	/** What a character's file has, as it's written. */
	public function fetchCharacterData(charId:String):Dynamic return CharacterDataParser.parseCharacterData(charId);
	public function parseEntryData(id:String):Dynamic return CharacterDataParser.parseCharacterData(id);
	public function parseEntryDataWithMigration(id:String, ?version:Dynamic):Dynamic return CharacterDataParser.parseCharacterData(id);

	public function listEntryIds():Array<String> return CharacterDataParser.listCharacterIds();
	public function listBaseCharacterIds():Array<String> return listEntryIds();
	public function hasEntry(id:String):Bool return id != null && listEntryIds().contains(id);
	public function countEntries():Int return listEntryIds().length;

	// (0.9's characters with variations, "bf-pixel" of "bf": each one is a character of its own here)
	public function getBaseCharacterId(charId:String):String return charId;
	public function getVariationName(charId:String):String return null;
	public function getCharacterVariations(charId:String):Array<Dynamic> return [];

	// (scripted characters are attached to the engine's own, see VSliceScripts.attachCharacterScript())
	public function isScriptedEntry(id:String, ?params:Dynamic):Bool return false;
	public function getScriptedEntryClassName(id:String, ?params:Dynamic):String return null;

	/** The files a character uses, for loading them ahead of time: the engine loads them when the character is made. */
	public function queryAssets(type:Dynamic, entryId:String, ?params:Dynamic):Array<Dynamic> return [];

	public function loadEntries():Void {}
	public function loadEntriesAsync():lime.app.Future<Dynamic> return lime.app.Future.withValue(null);
	public function clearEntries():Void {}

	public static function getCharPixelIconAsset(char:String):flixel.graphics.frames.FlxFrame return CharacterDataParser.getCharPixelIconAsset(char);
}
