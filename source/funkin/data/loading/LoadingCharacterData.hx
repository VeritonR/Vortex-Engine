package funkin.data.loading;

/**
 * A character of the loading screen: "ui/loading/characters/ID/ID.json" on V-Slice 0.9 mods, and the same inside of "images" on Psych ones.
 */
typedef LoadingCharacterData =
{
	/** How far it is from the right and from the bottom of the screen. */
	var offsets:Array<Float>;
	var scale:Float;

	/** How often it's the one picked, next to the others' (the game's own have 400 each). 0 is never. */
	var weight:Float;

	/** "sparrow" (the default), "packer" or "animateatlas". */
	@:optional var renderType:String;
	@:optional var atlasSettings:Dynamic;

	/** Not smoothed. */
	@:optional var isPixel:Null<Bool>;
}
