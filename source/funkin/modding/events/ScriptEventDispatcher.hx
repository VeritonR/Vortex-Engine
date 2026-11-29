package funkin.modding.events;

/**
 * Sends an event to one object (`ScriptEventDispatcher.callEvent(stage, new ScriptEvent(CREATE))`): to its script, if it has one.
 */
class ScriptEventDispatcher
{
	public static function callEvent(target:Dynamic, event:ScriptEvent):Void
	{
		#if HSCRIPT_ALLOWED
		if(target == null || event == null) return;
		backend.VSliceScripts.sendEvent(target, event);
		#end
	}

	/**
	 * Sends an event to each of a list of objects, in order.
	 */
	public static function callEventOnAllTargets(targets:Dynamic, event:ScriptEvent):Void
	{
		if(targets == null || event == null) return;
		if(Std.isOfType(targets, Array))
		{
			for (target in (targets:Array<Dynamic>)) callEvent(target, event);
			return;
		}
		var iterator:Iterator<Dynamic> = (Reflect.field(targets, 'hasNext') != null) ? targets : targets.iterator();
		for (target in iterator) callEvent(target, event);
	}
}
