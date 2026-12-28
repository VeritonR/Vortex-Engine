package funkin.modding;

/**
 * What V-Slice scripts ask about the mods that are installed. Here those are the V-Slice mods inside of the engine's "mods" folder,
 * with what their "_polymod_meta.json" says.
 */
class PolymodHandler
{
	public static var API_VERSION:String = '0.8.0';

	/**
	 * Where the mods are, for the scripts that read files of theirs (`PolymodHandler.MOD_FOLDER + '/' + metadata.dirName`).
	 */
	public static final MOD_FOLDER:String = 'mods';

	public static var modFileSystem:ModFileSystem = new ModFileSystem();

	public static var loadedModDirs(get, never):Array<String>;
	static function get_loadedModDirs():Array<String> return [for (metadata in getEnabledMods()) metadata.dirName];

	public static var loadedModIds(get, never):Array<String>;
	static function get_loadedModIds():Array<String> return [for (metadata in getEnabledMods()) metadata.id];

	/**
	 * The V-Slice mods that are turned on.
	 */
	public static function getEnabledMods():Array<Dynamic>
	{
		#if MODS_ALLOWED
		return readMetadata(backend.Mods.parseList().enabled);
		#else
		return [];
		#end
	}

	static function readMetadata(dirs:Array<String>):Array<Dynamic>
	{
		var found:Array<Dynamic> = [];
		for (mod in dirs)
		{
			var metadata:Dynamic = modFileSystem.getMetadata(mod);
			if(metadata != null) found.push(metadata);
		}
		return found;
	}

	// (`force`, 0.9: read the mods folder again. Here it's read every time)
	public static function getAllMods(force:Bool = false):Array<Dynamic> return readMetadata(backend.Mods.getModDirectories());
	public static function getAllModIds():Array<String> return [for (metadata in getAllMods()) metadata.id];
	public static function getAllModDirs():Array<String> return [for (metadata in getAllMods()) metadata.dirName];

	/**
	 * V-Slice's "hot reload": what was read of the mods' files is forgotten, so changes made to them show up. The modules get DESTROY and
	 * are made again (and get CREATE) on the next screen, like after V-Slice's. Mods are read from their files as they're needed, so
	 * there's nothing else to load again.
	 */
	public static function forceReloadAssets():Void
	{
		funkin.modding.module.ModuleHandler.clearModuleCache();
		backend.PolymodCompat.clearCache();
		funkin.data.notestyle.NoteStyleRegistry.instance.clearCache();
		funkin.Assets.forgetFiles();
		modFileSystem = new ModFileSystem();
	}
}

class ModFileSystem
{
	var cache:Map<String, Dynamic> = [];

	public function new() {}

	/**
	 * What a mod says about itself, by the name of its folder. Null if it isn't a V-Slice mod.
	 */
	public function getMetadata(dirName:String):Dynamic
	{
		#if MODS_ALLOWED
		if(!backend.PolymodCompat.isPolymod(dirName)) return null;
		if(cache.exists(dirName)) return cache.get(dirName);

		var raw:Dynamic = null;
		try
		{
			raw = haxe.Json.parse(sys.io.File.getContent(backend.Paths.mods('$dirName/${backend.PolymodCompat.META_FILE}')));
		}
		catch(e:Dynamic) {}
		if(raw == null) return null;

		var metadata:Dynamic = {
			id: (raw.id != null) ? raw.id : dirName,
			dirName: dirName,
			modPath: backend.Paths.mods(dirName),
			title: (raw.title != null) ? raw.title : dirName,
			description: (raw.description != null) ? raw.description : '',
			author: raw.author,
			contributors: (raw.contributors != null) ? raw.contributors : [],
			homepage: raw.homepage,
			// (versions, like V-Slice's metadata has them: `Version.toString(metadata.modVersion)`)
			apiVersion: version((raw.api_version != null) ? Std.string(raw.api_version) : API_VERSION_FALLBACK),
			modVersion: version((raw.mod_version != null) ? Std.string(raw.mod_version) : '1.0.0'),
			license: raw.license,
			dependencies: (raw.dependencies != null) ? raw.dependencies : {},
			optionalDependencies: (raw.optionalDependencies != null) ? raw.optionalDependencies : {}
		};
		cache.set(dirName, metadata);
		return metadata;
		#else
		return null;
		#end
	}

	static inline var API_VERSION_FALLBACK:String = '0.8.0';

	// A version out of its text ("1.2.0"); one that isn't written right is 1.0.0
	static function version(text:String):thx.semver.Version
	{
		try
		{
			return thx.semver.Version.stringToVersion(StringTools.trim(text));
		}
		catch(e:Dynamic) {}
		return thx.semver.Version.stringToVersion('1.0.0');
	}

	/**
	 * The same, by the id the mod gave itself.
	 */
	public function getMetadataById(id:String):Dynamic
	{
		#if MODS_ALLOWED
		for (mod in backend.Mods.parseList().enabled)
		{
			var metadata:Dynamic = getMetadata(mod);
			if(metadata != null && metadata.id == id) return metadata;
		}
		#end
		return null;
	}
}
