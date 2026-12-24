package hxc;

#if HSCRIPT_ALLOWED
import crowplexus.hscript.Expr;
import crowplexus.hscript.Tools;
import hxc.HxcInstance;
import hxc.HxcRuntime;
import polymod.patch.PatchState;

using StringTools;

/**
 * V-Slice 0.9's `@patch` (Polymod's): a script class that runs something around a function of the game, its own or another mod's.
 *
 * `@patch("funkin.audio.FunkinSound", "playMusicTrack")` on a class with a static `prefix(state)` (before it) or `postfix(state)`
 * (after it), see `PatchState`. Prefixes run by `@patchPriority(n)`, the highest first, then in the order of the mods, with
 * `@patchBefore("mod")` and `@patchAfter("mod")` over that. One that fails is left out until the scripts are loaded again.
 *
 * On V-Slice every function of the game is made to look for its patches. The functions here are the engine's versions of those
 * classes, which scripts call and the engine mostly doesn't: the patches run on what scripts call (see `HxcInterp.fcall()`), and where
 * the engine does what V-Slice does with that function itself (hitting a note, moving them, the menus' music: see `find()`).
 */
class HxcPatches
{
	/** If there's any, for what runs all the time to ask first. */
	public static var any(default, null):Bool = false;

	// Name of the function => name of its class => its patches
	static var slots:Map<String, Map<String, PatchSlot>> = [];

	// The ones each mod declares, for the mods whose scripts aren't loaded again for each song
	static var declared:Map<String, Array<PatchEntry>> = [];

	/** The scripts are about to be loaded again: none is on anymore. */
	public static function clear():Void
	{
		any = false;
		slots = [];
	}

	/** Forgets what the mods declared too. */
	public static function forget():Void
	{
		clear();
		declared = [];
	}

	/** The scripts of a mod were loaded: the patches on them are put on. `id` is what other mods call it. */
	public static function register(mod:String, id:String, classes:Array<HxcClass>):Void
	{
		var found:Array<PatchEntry> = [];
		for (cls in classes) read(cls, id, found);
		declared.set(mod, found);
		use(mod);
	}

	/** Puts on the patches a mod declared when its scripts were loaded before. */
	public static function use(mod:String):Void
	{
		var entries:Array<PatchEntry> = declared.get(mod);
		if(entries == null) return;
		for (entry in entries)
		{
			var byClass:Map<String, PatchSlot> = slots.get(entry.field);
			if(byClass == null) slots.set(entry.field, byClass = []);
			var slot:PatchSlot = byClass.get(entry.className);
			if(slot == null) byClass.set(entry.className, slot = new PatchSlot(entry.className, entry.field));
			if(slot.entries.contains(entry)) continue;
			entry.enabled = true;
			slot.add(entry);
			any = true;
		}
	}

	static function read(cls:HxcClass, owner:String, found:Array<PatchEntry>):Void
	{
		if(cls == null || cls.decl == null || cls.decl.meta == null || cls.decl.meta.length < 1) return;

		var targets:Array<Array<Dynamic>> = [];
		var priority:Int = 0;
		var before:Array<String> = [];
		var after:Array<String> = [];
		for (meta in cls.decl.meta)
		{
			var values:Array<Dynamic> = (meta.params != null) ? [for (param in meta.params) constant(param)] : [];
			switch(meta.name)
			{
				case 'patch', ':patch': targets.push(values);
				case 'patchPriority', ':patchPriority': if(values[0] != null) priority = Std.int(values[0]);
				case 'patchBefore', ':patchBefore': before = [for (value in values) Std.string(value)];
				case 'patchAfter', ':patchAfter': after = [for (value in values) Std.string(value)];
				default:
			}
		}
		if(targets.length < 1) return;

		var prefix:Bool = hasStaticFunction(cls, 'prefix');
		var postfix:Bool = hasStaticFunction(cls, 'postfix');
		if(!prefix && !postfix)
		{
			HxcRuntime.onError('The class "${cls.name}" has a @patch, but no static prefix or postfix function');
			return;
		}
		for (target in targets)
		{
			if(target.length < 2 || target[0] == null || target[1] == null)
			{
				HxcRuntime.onError('The class "${cls.name}" has a @patch without the names of a class and of its function');
				continue;
			}

			// (by the engine's own name of the class, which can be somewhere else than V-Slice's)
			var name:String = Std.string(target[0]);
			var type:Dynamic = HxcRuntime.resolveImport(name);
			if(type == null || !Std.isOfType(type, Class))
			{
				HxcRuntime.onError('The class "${cls.name}" has a @patch on "$name", which this engine does not have');
				continue;
			}
			found.push({cls: cls, owner: owner, className: Type.getClassName(type), field: Std.string(target[1]), prefix: prefix, postfix: postfix,
				priority: priority, before: before, after: after, enabled: true});
		}
	}

	static function hasStaticFunction(cls:HxcClass, name:String):Bool
	{
		for (field in cls.decl.fields)
			if(field.name == name && field.access.contains(AStatic) && field.kind.match(KFunction(_))) return true;
		return false;
	}

	static function constant(e:Expr):Dynamic
	{
		return switch(Tools.expr(e))
		{
			case EConst(CInt(value)): value;
			case EConst(CFloat(value)): value;
			case EConst(CString(value)): value;
			case EUnop('-', true, inner): -constant(inner);
			default: null;
		}
	}

	/** The patches of a function by the engine's name of its class, null when it has none. */
	public static function find(className:String, field:String):PatchSlot
	{
		if(!any) return null;
		var byClass:Map<String, PatchSlot> = slots.get(field);
		return (byClass != null) ? byClass.get(className) : null;
	}

	/** The patches of a function a script calls: of an object (its class or one it extends) or of a class. */
	public static function ofCall(object:Dynamic, field:String):PatchSlot
	{
		var byClass:Map<String, PatchSlot> = slots.get(field);
		if(byClass == null || object == null) return null;
		if(Std.isOfType(object, Class)) return byClass.get(Type.getClassName(object));

		// (a script's own version of it isn't the game's: that one's runs when the script calls "super")
		if(Std.isOfType(object, HxcSuper)) object = cast(object, HxcSuper).instance.base;
		else
		{
			var script:HxcInstance = HxcRuntime.getInstance(object);
			if(script != null && script.hasMethod(field)) return null;
		}
		var cls:Class<Dynamic> = (object != null) ? Type.getClass(object) : null;
		while(cls != null)
		{
			var slot:PatchSlot = byClass.get(Type.getClassName(cls));
			if(slot != null) return slot;
			cls = Type.getSuperClass(cls);
		}
		return null;
	}

	/** A function with its patches around it. */
	public static function run(slot:PatchSlot, instance:Dynamic, args:Array<Dynamic>, original:Array<Dynamic>->Dynamic):Dynamic
	{
		var state:PatchState = begin(slot, instance, args);
		if(!state.skip) state.result = original(state.args);
		return end(state);
	}

	/** The two halves of `run()`, for what the engine does in between isn't a function of its own. */
	public static function begin(slot:PatchSlot, instance:Dynamic, args:Array<Dynamic>):PatchState
	{
		var state:PatchState = new PatchState(slot, instance, args);
		for (entry in slot.entries)
			if(entry.prefix) call(entry, state, 'prefix');
		state.owner = null;
		return state;
	}

	public static function end(state:PatchState):Dynamic
	{
		state.ranOriginal = !state.skip;
		for (entry in state.slot.entries)
			if(entry.postfix) call(entry, state, 'postfix');
		state.owner = null;
		return state.result;
	}

	static function call(entry:PatchEntry, state:PatchState, name:String):Void
	{
		if(!entry.enabled) return;
		state.owner = entry.owner;
		try
		{
			var func:Dynamic = entry.cls.getStatic(name);
			Reflect.callMethod(null, func, [state]);
		}
		catch(e:Dynamic)
		{
			entry.enabled = false;
			HxcRuntime.onError('The $name of "${entry.cls.name}" on ${state.className}.${state.field} failed, it is left out from now on: ' + HxcRuntime.describeError(e));
		}
	}
}

/** The patches of a function, in the order they run. */
class PatchSlot
{
	public var className(default, null):String;
	public var field(default, null):String;
	public var entries(default, null):Array<PatchEntry> = [];

	public function new(className:String, field:String)
	{
		this.className = className;
		this.field = field;
	}

	/** (They come in the order of the mods and of their classes, which is kept for the ones with the same priority) */
	@:allow(hxc.HxcPatches)
	function add(entry:PatchEntry):Void
	{
		var list:Array<PatchEntry> = entries.copy();
		list.push(entry);
		haxe.ds.ArraySort.sort(list, (a, b) -> b.priority - a.priority);

		// what "before" and "after" say of the other mods goes over that
		entries = [];
		while(list.length > 0)
		{
			var next:PatchEntry = null;
			for (item in list)
			{
				var waits:Bool = false;
				for (other in list)
					if(other != item && other.owner != item.owner && (other.before.contains(item.owner) || item.after.contains(other.owner))) waits = true;
				if(waits) continue;
				next = item;
				break;
			}
			if(next == null) next = list[0]; //(rules that contradict each other)
			list.remove(next);
			entries.push(next);
		}
	}
}

typedef PatchEntry =
{
	var cls:HxcClass;
	var owner:String;
	var className:String;
	var field:String;
	var prefix:Bool;
	var postfix:Bool;
	var priority:Int;
	var before:Array<String>;
	var after:Array<String>;
	var enabled:Bool;
}
#end
