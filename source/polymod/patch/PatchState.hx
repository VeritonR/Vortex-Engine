package polymod.patch;

#if HSCRIPT_ALLOWED
/**
 * What a script's `@patch` gets when the function it's on runs (Polymod's, V-Slice 0.9): see `hxc.HxcPatches`.
 */
@:keep
@:allow(hxc.HxcPatches)
class PatchState
{
	/** The object the function was called on, null for a static function. */
	public var instance(default, null):Dynamic;

	/** What the function is given. A prefix can change it. */
	public var args:Array<Dynamic>;

	/** What the function gives back. A postfix can change it. */
	public var result:Dynamic = null;

	/** A prefix makes it true for the function itself not to run (the postfixes still do). */
	public var skip:Bool = false;

	/** If the function itself ran. */
	public var ranOriginal(default, null):Bool = false;

	/** The class the patched function is of, and its name. */
	public var className(default, null):String;
	public var field(default, null):String;

	/** The id of the mod whose prefix or postfix is running. */
	public var owner(default, null):String = null;

	var slot:hxc.HxcPatches.PatchSlot;

	function new(slot:hxc.HxcPatches.PatchSlot, instance:Dynamic, args:Array<Dynamic>)
	{
		this.slot = slot;
		this.instance = instance;
		this.args = args;
		className = slot.className;
		field = slot.field;
	}
}
#end
