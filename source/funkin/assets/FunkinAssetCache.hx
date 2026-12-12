package funkin.assets;

/** The 0.9 singleton shares the host cache used by Assets.cache. */
@:keep
class FunkinAssetCache extends funkin.Assets.AssetCache
{
	public static var instance(get, never):FunkinAssetCache;
	static function get_instance():FunkinAssetCache return cast funkin.Assets.cache;

	public function preparePurgeCache():Void stageEntries();

	public function purgeCache(garbageCollect:Bool = false):Void
	{
		purgeEntries();
		#if cpp
		if(garbageCollect) cpp.vm.Gc.run(false);
		#end
	}
}
