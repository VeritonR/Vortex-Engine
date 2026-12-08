package funkin.modding.compat;

/**
 * V-Slice 0.9's helper for the sound paths of older mods.
 */
class Sound
{
	public static function cleanupSoundPath(path:String):String return funkin.Paths.stripLibrary(path);
}
