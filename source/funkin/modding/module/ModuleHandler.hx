package funkin.modding.module;

/**
 * Lets scripts reach the modules of the mod being played.
 */
class ModuleHandler
{
	public static function clearModuleCache():Void
	{
		backend.VSliceScripts.clearModuleCache();
	}

	public static function getModule(moduleId:String):Module
	{
		return backend.VSliceScripts.getModule(moduleId);
	}

	public static function addToModuleCache(module:Module):Void
		backend.VSliceScripts.addModule(module);

	public static function reorderModuleCache():Void
		backend.VSliceScripts.sortModules();

	public static function activateModule(moduleId:String):Void
	{
		var module:Module = getModule(moduleId);
		if(module != null) module.active = true;
	}

	public static function deactivateModule(moduleId:String):Void
	{
		var module:Module = getModule(moduleId);
		if(module != null) module.active = false;
	}

	public static function callEvent(event:funkin.modding.events.ScriptEvent):Void
	{
		backend.VSliceScripts.dispatchToModules(event);
	}

	// (V-Slice's after a hot reload: here the modules are made again by the next screen, and get CREATE then)
	public static function loadModuleCache():Void {}
	public static function callOnCreate():Void {}
	public static function buildModuleCallbacks():Void {}
}
