package hxc;

#if HSCRIPT_ALLOWED
import crowplexus.hscript.Expr;
import crowplexus.hscript.Interp;
import crowplexus.hscript.Printer;
import crowplexus.hscript.Tools;

#if sys
import sys.FileSystem;
import sys.io.File;
#end
import hxc.ScriptStandIns;

using StringTools;

/**
 * Objects made by the engine that a script class can be attached to have this, so their script is found right away.
 */
interface IHxcScripted
{
	var __hxc:HxcInstance;
}

/**
 * For the classes scripts extend whose scripts get attached to an object of another class (V-Slice's characters, attached to Psych's):
 * an object of the class the script extends is made as well, to hold what that class has and the other object doesn't.
 * It's told which object the script was attached to.
 */
interface IHxcMixin
{
	function attachTo(target:Dynamic):Void;
}

/**
 * Runs the scripted classes of V-Slice mods (.hxc files).
 *
 * On V-Slice a script is a class that extends one of the game's: `class MyModule extends Module`, `class MyNote extends ScriptedNoteKind`...
 * The library the engine uses for HScript only reads classes, it doesn't run them, that part is done here:
 * - `HxcClass` is a class of a script file, `HxcInstance` an object made out of one.
 * - Each instance has an object of the engine's class it extends (its "base"), made when the script calls `super(...)`.
 *   What the script declares comes first, everything else goes to the base, and `super.something()` always goes to it.
 * - To the scripts and to the engine the base *is* the object, `HxcRuntime.getInstance()` finds the script attached to it.
 */
class HxcRuntime
{
	/**
	 * Every script class that was loaded, by name.
	 */
	public static var classes:Map<String, HxcClass> = [];
	static var shadowedClasses:Array<HxcClass> = [];

	/**
	 * What scripts can use without importing, like on Haxe itself.
	 */
	public static var globals:Map<String, Dynamic> = makeGlobals();

	/**
	 * Imports that don't lead to a class of the same name: abstracts, and things the engine has somewhere else.
	 * The value can be the class itself or the path of another one.
	 */
	public static var customImports:Map<String, Dynamic> = [
		'flixel.math.FlxPoint' => 'flixel.math.FlxBasePoint',
		'haxe.Json' => 'hxc.HxcJson',
		'haxe.Reflect' => 'Reflect', //(it has no such place in Haxe, but scripts import it from there)
		'flixel.system.FlxAssets.FlxShader' => 'flixel.graphics.tile.FlxGraphicsShader'
	];

	/**
	 * Classes that are only there to make script classes (V-Slice's `ScriptedFlxSprite.init('MyClass')` and such), by name, and the class
	 * a script class really extends when it extends one of them: `class MyMenu extends ScriptedMusicBeatSubState` is a substate.
	 */
	public static var extendedThrough:Map<String, Class<Dynamic>> = [];

	/**
	 * Classes of the engine that take other values than V-Slice's version of them when they're made, by name: what makes one out of
	 * V-Slice's values, or null to leave them to the class itself.
	 */
	public static var constructors:Map<String, Array<Dynamic>->Dynamic> = [];

	/**
	 * The folder of the mod whose script is making something with one of `constructors`, while it does (empty when not known).
	 */
	public static var constructingMod:String = '';

	/**
	 * What scripts find by name when they use something they didn't import, after everything else was tried.
	 */
	public static var fallbacks:Map<String, Dynamic> = [];

	/**
	 * Classes that stand for an object of the engine, with V-Slice's names for its things (what `PlayState.instance` is for scripts, for one),
	 * and how to get that object out of one of them. What scripts ask of them that they don't have is asked of the object:
	 * everything the engine's own has is there for scripts too, like on V-Slice where they're one and the same.
	 */
	public static var standIns:Map<String, Dynamic->Dynamic> = [];

	/**
	 * For the stand-ins of `standIns` that have it: the names the class they stand for has on V-Slice. Only what has one of these names
	 * is asked of the engine's object, anything else doesn't exist for scripts, like on V-Slice. The engine's object has things of its own
	 * with names V-Slice's doesn't use (`strumLineNotes`...), which scripts written for both kinds of engines check for to do what they do
	 * on the other kind.
	 */
	public static var standInNames:Map<String, Map<String, Bool>> = [];

	/**
	 * For the stand-ins of `standIns`: the class of the engine's object they stand for, which counts as one of them when scripts
	 * check what something is (`FlxG.state is PlayState` is the engine's PlayState there, the stand-in is only what scripts are given).
	 */
	public static var standInTypes:Map<String, Class<Dynamic>> = [];

	/**
	 * Static variables of the libraries that V-Slice's scripts can change and can't be changed through reflection here (`FlxG.width`,
	 * which the library only lets itself change), by the name of the class and then of the variable: what changes them.
	 */
	public static var staticSetters:Map<String, Map<String, Dynamic->Void>> = [];

	/**
	 * While this is on, a class that has the name of one that's already loaded takes its place without it being reported:
	 * the scripts of a mod are loaded over the ones of the base game, and replacing those is how mods change them.
	 */
	public static var quietReplace:Bool = false;

	/**
	 * For the classes of the libraries that scripts extend and override functions of: by the name of the class, a class of the engine
	 * that extends it and sends those functions to the script (see `IHxcScripted`). It's what gets made when a script class that extends
	 * the first one is made; whatever else makes that class gets the real one.
	 */
	public static var scriptedBases:Map<String, Class<Dynamic>> = [
		'flixel.FlxSprite' => funkin.graphics.FunkinSprite,
		'flixel.group.FlxTypedSpriteGroup' => funkin.graphics.ScriptedSpriteGroup,
		'flixel.group.FlxTypedGroup' => funkin.graphics.ScriptedGroup,

		// menus of the mods' own
		'flixel.FlxState' => funkin.ui.ScriptedState,
		'flixel.addons.transition.FlxTransitionableState' => funkin.ui.ScriptedState,
		'backend.MusicBeatState' => funkin.ui.ScriptedState,
		'flixel.FlxSubState' => funkin.ui.ScriptedState.ScriptedSubState,
		'backend.MusicBeatSubstate' => funkin.ui.ScriptedState.ScriptedSubState
	];

	/**
	 * The object something stands for, when it's the one that has a member and not the stand-in. Null otherwise.
	 */
	public static function getStoodFor(object:Dynamic, name:String):Dynamic
	{
		if(object == null || !Reflect.isObject(object) || Std.isOfType(object, String)) return null;

		var cls:Class<Dynamic> = Type.getClass(object);
		if(cls == null) return null;

		var className:String = Type.getClassName(cls);
		var getter:Dynamic->Dynamic = standIns.get(className);
		if(getter == null || hasNativeField(object, name)) return null;

		var names:Map<String, Bool> = standInNames.get(className);
		if(names != null && !names.exists(name)) return null;

		var real:Dynamic = getter(object);
		return (real != null && hasNativeField(real, name)) ? real : null;
	}

	/**
	 * If two things are the same one for scripts. A stand-in and the engine's object it stands for are, like on V-Slice where there's only
	 * one: `FlxG.state != PlayState.instance` is how scripts check if a song is what's on the screen.
	 */
	public static function isSame(a:Dynamic, b:Dynamic):Bool
	{
		if(a == b) return true;
		if(a == null || b == null || Std.isOfType(a, String) || Std.isOfType(b, String)) return false;
		if(!Reflect.isObject(a) || !Reflect.isObject(b)) return false;
		return standsFor(a, b) || standsFor(b, a);
	}

	static function standsFor(stand:Dynamic, real:Dynamic):Bool
	{
		var cls:Class<Dynamic> = Type.getClass(stand);
		var getter:Dynamic->Dynamic = (cls != null) ? standIns.get(Type.getClassName(cls)) : null;
		return getter != null && getter(stand) == real;
	}

	/**
	 * Classes scripts extend without importing them (they're on the same package as the "Scripted" ones on V-Slice).
	 */
	public static var defaultBases:Map<String, String> = [];

	/**
	 * Called with every error of a script, they never get to crash the game.
	 */
	public static dynamic function onError(message:String):Void
	{
		trace('[HXC] $message');
	}

	/**
	 * Static functions V-Slice's version of a library has and the engine's doesn't (`FlxTimer.wait()`), by the name of the class and then of the function.
	 */
	public static var staticExtras:Map<String, Map<String, Dynamic>> = [];

	/**
	 * The same for functions of objects, these receive the object before what the script gave them.
	 */
	public static var memberExtras:Map<String, Map<String, Dynamic>> = [];

	/**
	 * Functions of the libraries' objects scripts get another version of, by the name of the function and then of the class.
	 * Like the ones of `memberExtras`, they receive the object before what the script gave them.
	 */
	public static var memberReplacements:Map<String, Map<String, Dynamic>> = [];

	/**
	 * The same for the static functions of the libraries' classes: by the name of the function and then of the class.
	 * They receive the class before what the script gave them.
	 */
	public static var staticReplacements:Map<String, Map<String, Dynamic>> = [];

	/**
	 * Things of the engine's objects that are something else to scripts, by their name and then by the name of the class (or of one it extends).
	 * Each one is a function that receives the object and returns what the script gets, or null for what the object really has there.
	 */
	public static var memberGetters:Map<String, Map<String, Dynamic>> = [];

	// The ones each class ends up with, by name and class (null for none). To be emptied when one is added later
	public static var foundGetters:Map<String, Map<String, Dynamic>> = [];

	/**
	 * Asked for what an object doesn't have before giving up on it, for the things that are somewhere else on the engine's version of a class.
	 */
	public static dynamic function resolveMissing(object:Dynamic, name:String):Dynamic
	{
		return null;
	}

	static var importCache:Map<String, Dynamic> = [];

	// Enums (and such) declared on the scripts, by their whole path ("funkin.play.character.NeneState"): other files import them
	// like they would import the engine's
	static var scriptTypes:Map<String, Dynamic> = [];

	// Files that import something not found yet: it can be declared on a file that's loaded after them
	static var waitingModules:Array<HxcModule> = [];

	// What each script file was read into, by its path. Kept for as long as the file's text doesn't change
	static var parseCache:Map<String, hxc.HxcMerge.ParsedScript> = [];
	static var attached:haxe.ds.ObjectMap<Dynamic, HxcInstance> = new haxe.ds.ObjectMap();
	static var attachedCount:Int = 0;
	static var reportedErrors:Map<String, Bool> = [];

	// What scripts put on objects of the engine that don't have a variable for it, see setExtra()
	static var extraFields:haxe.ds.ObjectMap<Dynamic, Map<String, Dynamic>> = new haxe.ds.ObjectMap();
	static var extraCount:Int = 0;
	static var classFields:Map<String, Map<String, Bool>> = [];

	/**
	 * What the "is" operator of scripts answers: if a value is of a class, the classes made by scripts included
	 * (an object made from one of those, or from one that extends it).
	 */
	public static function isOfType(value:Dynamic, type:Dynamic):Bool
	{
		if(value == null || type == null) return false;

		if(type == HScriptedClass) return getInstance(value) != null;
		if(Std.isOfType(type, HxcClass))
		{
			var instance:HxcInstance = getInstance(value);
			return instance != null && instance.cls != null && instance.cls.getChain().contains(cast type);
		}

		// (the song's screen isn't V-Slice's PlayState to scripts until the song's scripts start: on V-Slice it has its `PlayState.instance`
		// from the moment it's made, and modules check `FlxG.state is PlayState` to read `PlayState.instance.currentSong` right after)
		if(type == funkin.play.PlayState && funkin.play.PlayState.instance == null && Std.isOfType(value, states.PlayState)) return false;

		try
		{
			if(Std.isOfType(value, type)) return true;
			var stoodFor:Class<Dynamic> = Std.isOfType(type, Class) ? standInTypes.get(Type.getClassName(type)) : null;
			return stoodFor != null && Std.isOfType(value, stoodFor);
		}
		catch(e:Dynamic) {}
		return false;
	}

	static function makeGlobals():Map<String, Dynamic>
	{
		var list:Map<String, Dynamic> = [
			'Std' => Std,
			'Math' => Math,
			'StringTools' => ScriptStringTools, //(Haxe's, without inline functions scripts couldn't call)
			'Reflect' => Reflect,
			'Type' => Type,
			'Lambda' => Lambda,
			'Date' => Date,
			'Json' => HxcJson,
			'String' => String,
			'Int' => Int,
			'Float' => Float,
			'Bool' => Bool,
			'Array' => Array,
			'Dynamic' => Dynamic,
			'Map' => haxe.ds.StringMap,
			'StringMap' => haxe.ds.StringMap,
			'IntMap' => haxe.ds.IntMap,
			'ObjectMap' => haxe.ds.ObjectMap,
			'true' => true,
			'false' => false
		];
		list.set('null', null);
		list.set(HxcParser.IS_FUNCTION, isOfType);
		list.set('trace', Reflect.makeVarArgs(function(values:Array<Dynamic>) trace(values.join(', '))));
		return list;
	}

	// ------------------------------------------------------------------------------------------
	// Loading
	// ------------------------------------------------------------------------------------------

	/**
	 * Forgets every class and instance, to be called before loading the scripts of another mod.
	 */
	public static function clear():Void
	{
		var kept:Array<KeptObject> = keptObjects();
		narrowWorlds(classes);
		HxcInterp.forgetDefaults();
		classes = [];
		scriptTypes = [];
		waitingModules = [];
		packageImports = [];
		attached = new haxe.ds.ObjectMap();
		attachedCount = 0;
		reportedErrors = [];
		extraFields = new haxe.ds.ObjectMap();
		extraCount = 0;

		for (item in kept)
		{
			if(item.instance != null) attach(item.object, item.instance);
			if(item.extra != null)
			{
				extraFields.set(item.object, item.extra);
				extraCount++;
			}
		}
	}

	/**
	 * The scripts that outlive `clear()` (the modules, which last from one screen to the next like on V-Slice). What they keep in their
	 * variables stays theirs: a scripted shader a module made (`ScriptedFlxRuntimeShader.init()`) was forgotten as a script object when
	 * the next menu loaded the scripts again, and calling its functions failed from then on.
	 */
	public static var keptScripts:Void->Array<HxcInstance> = null;

	// What those keep (in their variables and the lists there, and what those objects keep in turn), with the script of each and the
	// variables scripts gave it
	static function keptObjects():Array<KeptObject>
	{
		var result:Array<KeptObject> = [];
		if(keptScripts == null || (attachedCount < 1 && extraCount < 1)) return result;

		var seen:haxe.ds.ObjectMap<Dynamic, Bool> = new haxe.ds.ObjectMap();
		var queue:Array<HxcInstance> = [];
		function keep(object:Dynamic):Void
		{
			// (by their class: `Std.isOfType()` isn't right on what scripts keep, with the shaders made by scripts it was true for String and Array)
			if(object == null || !Reflect.isObject(object) || Type.getClass(object) == String || seen.exists(object)) return;
			var instance:HxcInstance = (attachedCount > 0) ? attached.get(object) : null;
			var extra:Map<String, Dynamic> = (extraCount > 0) ? extraFields.get(object) : null;
			if(instance == null && extra == null) return;

			seen.set(object, true);
			result.push({object: object, instance: instance, extra: extra});
			if(instance != null) queue.push(instance);
		}

		for (script in keptScripts())
		{
			if(script == null) continue;
			if(script.base != null) keep(script.base);
			queue.push(script);
		}

		var visited:haxe.ds.ObjectMap<HxcInstance, Bool> = new haxe.ds.ObjectMap();
		while(queue.length > 0)
		{
			var script:HxcInstance = queue.pop();
			if(visited.exists(script)) continue;
			visited.set(script, true);
			@:privateAccess
			for (name => value in script.fields) //(by key and value: going through the values alone gave nulls here)
			{
				if(Type.getClass(value) == Array)
				{
					var list:Array<Dynamic> = value;
					for (item in list) keep(item);
				}
				else keep(value);
			}
		}
		return result;
	}

	// The scripts' objects outlive the loading of their files (a mod keeps one in ModStore, from one screen to the next): each file
	// keeps the classes there were when it was loaded, to find its own mod's when they aren't loaded (see `HxcModule.world`). That
	// was every class loaded then: on the menus every mod's, and one module kept that way kept all of them, with the trees of their
	// code, which the garbage collector went through every time while songs were played (~45 ms each time, with 17 mods, instead of
	// ~5). Once they're let go of, each file keeps only the classes of its own mod.
	static function narrowWorlds(old:Map<String, HxcClass>):Void
	{
		if(old == null) return;
		var byMod:Map<String, Map<String, HxcClass>> = [];
		var loaded = shadowedClasses;
		shadowedClasses = [];
		for (cls in old) loaded.push(cls);
		for (cls in loaded)
		{
			if(cls == null || cls.module == null) continue;
			var mod:String = modOfPath(cls.module.path);
			var own:Map<String, HxcClass> = byMod.get(mod);
			if(own == null) byMod.set(mod, own = []);
			own.set(cls.name, cls);
		}
		for (cls in loaded)
			if(cls != null && cls.module != null && cls.module.world == old)
				cls.module.world = byMod.get(modOfPath(cls.module.path));
	}

	// If a class that's already there is kept instead of another one of the same name: when both are of one mod, V-Slice has the one of the
	// first file it reads, going through the mod's folders in order, and leaves the other out ("has already been defined"). A mod with
	// an old copy of its scripts in "scripts/scripts" ran those here, the last ones read
	static function staysOver(first:HxcClass, second:HxcClass):Bool
	{
		if(first.module == null || second.module == null || first.compiled != null || first.fullName != second.fullName) return false;
		var mod:String = modOfPath(first.module.path);
		if(mod.length < 1 || mod != modOfPath(second.module.path)) return false;

		var a:Array<String> = first.module.path.toLowerCase().split('/');
		var b:Array<String> = second.module.path.toLowerCase().split('/');
		for (i in 0...a.length)
		{
			if(i >= b.length) return false;
			if(a[i] != b[i]) return a[i] < b[i];
		}
		return false;
	}

	// The folder of the mod a file is in ("mods/YOURSELF/scripts/x.hx": "YOURSELF"), empty for the game's own
	public static function modOfPath(path:String):String
	{
		if(path == null) return '';
		var clean:String = path.split(String.fromCharCode(92)).join('/');
		var at:Int = clean.indexOf('mods/');
		if(at < 0) return '';
		var rest:String = clean.substr(at + 5);
		var slash:Int = rest.indexOf('/');
		return (slash < 0) ? rest : rest.substr(0, slash);
	}

	#if sys
	/**
	 * Loads every .hxc file inside a folder and the folders inside of it, returns how many classes were found.
	 */
	public static function loadFolder(folder:String):Int
	{
		return loadFiles(findFiles(folder));
	}

	// Import declarations apply to the entire package. Always evaluate the original paths
	// in discovery order, even when the file contents were read ahead of time.
	public static function loadFiles(files:Array<String>, ?sources:Map<String, String>):Int
	{
		var count:Int = 0;
		for (path in files) if(isImportFile(path)) loadFile(path, sources);
		for (path in files) if(!isImportFile(path)) count += loadFile(path, sources);
		return count;
	}

	/**
	 * If a file is one of V-Slice's "import.hx" (or "import.hxc"): the imports and `using`s of every script of its package and the
	 * ones inside it, not a script of its own (Polymod's, see `packageImports`).
	 */
	public static function isImportFile(path:String):Bool
	{
		var name:String = haxe.io.Path.withoutDirectory(path).toLowerCase();
		return name == 'import.hx' || name == 'import.hxc';
	}

	/**
	 * The script files inside a folder and the folders inside of it: the .hxc files, and the .hx ones that have a class (V-Slice reads
	 * .hx files as scripts too since 0.8.4, see `isClassScript()`).
	 *
	 * @param skip 	Folders right inside this one to leave out.
	 */
	public static function findFiles(folder:String, ?skip:Array<String>, ?found:Array<String>, ?compiled:Array<String>):Array<String>
	{
		if(found == null) found = [];
		var prefix = haxe.io.Path.addTrailingSlash(folder);
		for (file in backend.Native.ScriptDirectory.entries(prefix))
		{
			if(file.endsWith('/'))
			{
				var sub = file.substr(0, file.length - 1);
				if(skip == null || !skip.contains(sub)) findFiles(prefix + sub, null, found, compiled);
				continue;
			}
			var path:String = prefix + file;
			var lower:String = file.toLowerCase();
			if(lower.endsWith('.hxc') || lower.endsWith('.hx'))
			{
				if(lower.endsWith('.hxc') || isClassScript(path) || isImportFile(path)) found.push(path);
			}
			else if(compiled != null && lower.endsWith('.cppia')) compiled.push(path);
		}
		return found;
	}

	/**
	 * If a .hx file is a script of V-Slice's kind: one with a class (`class SillyBilly extends Song`). V-Slice reads every .hx file of a
	 * mod as one since 0.8.4 (YOURSELF's are all .hx). Psych's own HScript files are .hx too, and have none: they're left to Psych.
	 * ("import.hx" is V-Slice's file of the imports a package shares, not a script of its own)
	 */
	public static function isClassScript(path:String):Bool
	{
		var name:String = haxe.io.Path.withoutDirectory(path).toLowerCase();
		if(name == 'import.hx' || name == 'import.hxc') return false;
		if(name.endsWith('.hxc')) return true;
		if(!name.endsWith('.hx')) return false;

		var known:Null<Bool> = classScriptCache.get(path);
		if(known != null) return known;
		var result:Bool = false;
		try
		{
			result = CLASS_LINE.match(File.getContent(path));
		}
		catch(e:Dynamic) {}
		classScriptCache.set(path, result);
		return result;
	}
	static var classScriptCache:Map<String, Bool> = [];
	static final CLASS_LINE:EReg = ~/(^|\n)[ \t]*(@:[^\n]*\s+)*((public|private|final|abstract)\s+)*class\s+[A-Za-z_]/;

	/**
	 * Loads one .hxc file, returns how many classes it had.
	 */
	public static function loadFile(path:String, ?sources:Map<String, String>):Int
	{
		try
		{
			var code = sources == null ? null : sources.get(path);
			return loadSource(code == null ? File.getContent(path) : code, path);
		}
		catch(e:Dynamic)
		{
			onError('Could not read "$path": $e');
		}
		return 0;
	}
	#end

	/**
	 * Reads the classes of a script file from its text, returns how many it had.
	 */
	/**
	 * If one of the scripts read so far has that text in it.
	 */
	public static function loadedCodeMentions(text:String):Bool
	{
		for (parsed in parseCache)
			if(parsed != null && parsed.code != null && parsed.code.indexOf(text) > -1) return true;
		return false;
	}

	/**
	 * Starts noting which files are read, for `forgetUnusedParses()`.
	 */
	public static function trackParses():Void
		usedParses = [];

	/**
	 * Lets go of what was kept of the files that weren't read since `trackParses()`. What's kept of a file read (the tree of its code)
	 * is a lot of small things the garbage collector goes through every time it runs: every mod's scripts that the menus read made each
	 * collection take ~45 ms instead of ~5 (about 650 files), while a song was played. A song keeps only its own: the menus read the
	 * rest again when they're back (~0.2 s on a computer, once).
	 */
	public static function forgetUnusedParses():Void
	{
		if(usedParses == null) return;
		for (origin in [for (key in parseCache.keys()) key])
			if(!usedParses.exists(origin)) parseCache.remove(origin);
		usedParses = null;
	}
	static var usedParses:Map<String, Bool> = null;

	// A script file read, null when it can't be
	static function parse(code:String, origin:String):hxc.HxcMerge.ParsedScript
	{
		if(code.fastCodeAt(0) == 0xFEFF) code = code.substr(1); //UTF-8 BOM
		if(usedParses != null) usedParses.set(origin, true);

		// Scripts are loaded again for every song (and for some menus), reading one is the slow part and gives the same thing every time
		var parsed = parseCache.get(origin);
		var defines:String = HxcParser.definesKey();
		if(parsed == null || parsed.code != code || parsed.defines != defines)
		{
			var parser:HxcParser = new HxcParser();
			try
			{
				parsed = {code: code, decls: parser.parseModule(HxcParser.expandStrings(code), origin), usings: parser.usings, moduleExprs: parser.moduleExprs, defines: defines,
					swapped: parser.swappedLines};
			}
			catch(e:Dynamic)
			{
				parseCache.remove(origin);
				if(!unreadable(origin, code, e)) onError('Could not parse "$origin": ' + describeError(e));
				return null;
			}
			parseCache.set(origin, parsed);
		}
		if(onSwapped != null && parsed.swapped != null && parsed.swapped.length > 0) onSwapped(origin, code, parsed.swapped);
		return parsed;
	}

	/**
	 * What's told of a file with a mistake that keeps it from being read, before `onError`: its path, its text and the message. True
	 * if it was dealt with.
	 */
	public static var onUnreadable:String->String->String->Bool = null;
	/**
	 * What's told of a file that was only read because the engine takes "=<" for "<=": its path, its text and the lines.
	 */
	public static var onSwapped:String->String->Array<Int>->Void = null;
	static function unreadable(origin:String, code:String, error:Dynamic):Bool
	{
		if(onUnreadable == null) return false;
		var message:String = describeError(error);
		#if hscriptPos
		// (the line itself, to see the mistake without opening the file)
		if(Std.isOfType(error, Error))
		{
			var line:String = code.split('\n')[cast(error, Error).line - 1];
			if(line != null && line.trim().length > 0) message += ' -> ' + line.trim().substr(0, 160);
		}
		#end
		return onUnreadable(origin, code, message);
	}

	#if sys
	static function parseFile(path:String):hxc.HxcMerge.ParsedScript
	{
		try
		{
			return parse(File.getContent(path), path);
		}
		catch(e:Dynamic)
		{
			onError('Could not read "$path": $e');
		}
		return null;
	}
	#end

	/**
	 * The mods with scripts that number the receptors from 0 to 7 like the chart numbers its notes, the opponent's and then
	 * Boyfriend's (`(i < 4 ? game.opponentStrumline : game.playerStrumline).getByIndex(i % 4)`): ports of Psych's songs do. Those go
	 * by the sides of the chart all over, so with Play as Opponent they're given them as they are.
	 */
	public static final chartLaneMods:Map<String, Bool> = [];
	static final CHART_LANES:EReg = ~/(<\s*(4|[\w.]*KEY_COUNT)\s*\)?\s*\?\s*[\w.]*opponentStrumline\s*:\s*[\w.]*playerStrumline)|((>=\s*(4|[\w.]*KEY_COUNT)|>\s*3)\s*\)?\s*\?\s*[\w.]*playerStrumline\s*:\s*[\w.]*opponentStrumline)/;

	public static function loadSource(code:String, origin:String):Int
	{
		if(code != null && code.indexOf('opponentStrumline') > -1 && CHART_LANES.match(code))
		{
			var mod:String = modOfPath(origin);
			if(mod.length > 0) chartLaneMods.set(mod, true);
		}

		var parsed = parse(code, origin);
		if(parsed == null) return 0;
		#if sys
		// (with what the "_merge" files of the mods change on it)
		parsed = HxcMerge.apply(origin, parsed, parseFile);
		code = parsed.code;
		#end
		var decls:Array<ModuleDecl> = parsed.decls;

		var module:HxcModule = new HxcModule(origin);
		module.usings = parsed.usings.copy();

		// Two imports that end in the same name (`import funkin.play.stage.Stage;` and `import openfl.display.Stage;`): V-Slice 0.8's Polymod
		// keeps the first one and leaves the other out, 0.9's goes by the last one. Each mod gets its version's.
		var firstImportStays:Bool = backend.VSliceScripts.madeBefore09(modOfPath(origin));
		var importedFrom:Map<String, String> = [];

		for (decl in decls)
		{
			switch(decl)
			{
				case DImport(path, everything, alias):
					// (whole packages can't be listed at runtime: what the script asks for is looked for in them when it's used, see
					// HxcInterp.fromWildcards())
					if(everything == true)
					{
						module.wildcards.push(path.join('.'));
						continue;
					}

					var fullPath:String = path.join('.');
					var name:String = (alias != null && alias.length > 0) ? alias : path[path.length - 1];
					var value:Dynamic = resolveImport(fullPath);
					if(value == null) value = scriptType(fullPath);
					if(value == null) value = importField(path);
					if(value != null)
					{
						if(firstImportStays && importedFrom.exists(name)) continue;
						importedFrom.set(name, fullPath);
						module.imports.set(name, value);
					}
					else
					{
						if(isNameUsed(code, name)) module.missingImports.push(fullPath);
						else module.unusedImports.push(fullPath); //lots of scripts import things they never touch, those can't break anything
						if(!waitingModules.contains(module)) waitingModules.push(module);
						module.importNames.set(fullPath, name);
					}

				case DPackage(path):
					// (the parser gives an empty one for each enum it put in `moduleExprs`: the file's package stays)
					if(path != null && path.length > 0) module.pack = path.join('.');

				case DClass(classDecl):
					var cls:HxcClass = new HxcClass(classDecl, module);
					var previous = classes.get(cls.name);
					if(previous != null && staysOver(previous, cls))
					{
						shadowedClasses.push(cls);
						continue;
					}
					module.classes.push(cls);
					if(previous != null)
					{
						shadowedClasses.push(previous);
						if(!quietReplace) onError('The class "${cls.name}" of "$origin" replaces the one of "${previous.module.path}"');
					}
					classes.set(cls.name, cls);

				default:
			}
		}

		// An "import.hx": what it imports goes to the scripts of its package (and the ones inside it) loaded after it
		#if sys
		if(isImportFile(origin))
		{
			packageImports.push(module);
			// (and to the ones loaded before it: mods keep these anywhere, V-Slice reads them before the scripts. A mod's own "source" folder
			// had them, read after its "scripts" one)
			var done:Array<HxcModule> = [];
			for (cls in classes)
			{
				if(cls == null || cls.module == null || done.contains(cls.module)) continue;
				done.push(cls.module);
				applyPackageImport(module, cls.module);
			}
			return 0;
		}
		#end
		applyPackageImports(module);

		// Enums declared on the file are visible to its classes like something they imported
		if(parsed.moduleExprs.length > 0)
		{
			try
			{
				var interp:Interp = new Interp();
				var builtIn:Array<String> = [for (name in interp.variables.keys()) name];
				for (expr in parsed.moduleExprs)
					interp.execute(expr);

				var declared:Bool = false;
				for (name => value in interp.variables)
					if(!builtIn.contains(name))
					{
						module.imports.set(name, value);
						scriptTypes.set((module.pack != null ? module.pack + '.' : '') + name, value);
						declared = true;
					}
				if(declared) resolveWaiting();
			}
			catch(e:Dynamic)
			{
				onError('Error on "$origin": ' + describeError(e));
			}
		}
		return module.classes.length;
	}

	/**
	 * V-Slice's "import.hx" files (Polymod's): each one's imports and `using`s are given to every script whose package starts with the
	 * file's (all of them for a file without a package). Mods put `using StringTools;` and the classes they use everywhere there instead
	 * of in each script (`text.contains("a")` failed in all of their scripts without it). Forgotten with the classes, see `clear()`.
	 */
	static var packageImports:Array<HxcModule> = [];

	static function applyPackageImports(module:HxcModule):Void
	{
		if(packageImports.length < 1) return;
		for (shared in packageImports) applyPackageImport(shared, module);
	}

	static function applyPackageImport(shared:HxcModule, module:HxcModule):Void
	{
		var pack:String = (module.pack != null) ? module.pack : '';
		{
			var key:String = (shared.pack != null) ? shared.pack : '';
			if(key.length > 0 && !pack.startsWith(key)) return;

			// (the script's own come first)
			for (name => value in shared.imports)
				if(!module.imports.exists(name)) module.imports.set(name, value);
			for (path => name in shared.importNames)
				if(!module.imports.exists(name) && !module.importNames.exists(path))
				{
					module.importNames.set(path, name);
					module.unusedImports.push(path);
					if(!waitingModules.contains(module)) waitingModules.push(module);
				}
			for (name in shared.usings)
				if(!module.usings.contains(name)) module.usings.push(name);
		}
	}

	// A type declared on a script, by the path another one imports it with (also "package.File.Type")
	static function scriptType(path:String):Dynamic
	{
		if(scriptTypes.exists(path)) return scriptTypes.get(path);

		var parts:Array<String> = path.split('.');
		if(parts.length > 2)
		{
			var type:String = parts.pop();
			parts.pop();
			parts.push(type);
			return scriptTypes.get(parts.join('.'));
		}
		return null;
	}

	/** A script's type by its whole path (see HxcInterp.byPath()): its enums and typedefs, and its classes. */
	public static function scriptTypeByPath(path:String):Dynamic
	{
		var found:Dynamic = scriptType(path);
		if(found != null) return found;
		var name:String = path.substr(path.lastIndexOf('.') + 1);
		var cls:HxcClass = classes.get(name);
		return (cls != null && cls.fullName == path) ? cls : null;
	}

	/**
	 * A static field imported by itself (`import flixel.math.FlxMath.roundDecimal;`, with `as` another name), Haxe's field import:
	 * its value (a function of the class, mostly). Null if the path isn't one of a type's field.
	 */
	static function importField(path:Array<String>):Dynamic
	{
		if(path.length < 2) return null;
		var owner:String = path.slice(0, path.length - 1).join('.');
		var type:Dynamic = resolveImport(owner);
		if(type == null) type = scriptTypeByPath(owner);
		return (type != null) ? staticField(type, path[path.length - 1]) : null;
	}

	static function staticField(type:Dynamic, name:String):Dynamic
	{
		if(Std.isOfType(type, HxcClass))
		{
			var cls:HxcClass = cast type;
			return cls.hasStatic(name) ? cls.getStatic(name) : null;
		}
		if(type == TypeOnly) return null;
		try
		{
			var value:Dynamic = Reflect.getProperty(type, name);
			if(value != null) return value;
		}
		catch(e:Dynamic) {}
		return null;
	}

	/**
	 * What a name is in a package imported whole (`import flixel.math.*;` and `FlxRect`), or a static field of a class imported that way
	 * (`import flixel.math.FlxMath.*;` and `roundDecimal`). Null if it has nothing by that name.
	 */
	public static function importWildcard(pack:String, name:String):Dynamic
	{
		var first:Int = name.charCodeAt(0);
		if(first >= 'A'.code && first <= 'Z'.code)
		{
			var found:Dynamic = resolveImport(pack + '.' + name);
			if(found == null) found = scriptTypeByPath(pack + '.' + name);
			if(found != null) return found;
		}
		var type:Dynamic = resolveImport(pack);
		if(type == null) type = scriptTypeByPath(pack);
		return (type != null && !Std.isOfType(type, String)) ? staticField(type, name) : null;
	}

	// Gives the files loaded before a script that declares types what they import of it
	static function resolveWaiting():Void
	{
		for (module in waitingModules.copy())
		{
			for (list in [module.missingImports, module.unusedImports])
				for (path in list.copy())
				{
					var value:Dynamic = scriptType(path);
					if(value == null) continue;

					var name:String = module.importNames.exists(path) ? module.importNames.get(path) : path.split('.').pop();
					module.imports.set(name, value);
					list.remove(path);
				}
			if(module.missingImports.length == 0 && module.unusedImports.length == 0) waitingModules.remove(module);
		}
	}

	/**
	 * Finds what a script is importing: a class, an enum, or one of the custom imports. Null if there's no such thing on the engine.
	 */
	public static function resolveImport(path:String):Dynamic
	{
		if(funkin.modding.CppiaScripts.managed(path)) return funkin.modding.CppiaScripts.resolve(path);
		if(importCache.exists(path)) return importCache.get(path);

		var result:Dynamic = null;
		if(customImports.exists(path))
		{
			result = customImports.get(path);
			if(Std.isOfType(result, String)) result = resolveType(result);
		}
		if(result == null) result = resolveType(path);

		// "package.File.Type", for types declared on the file of another one
		if(result == null)
		{
			var parts:Array<String> = path.split('.');
			if(parts.length > 2)
			{
				var type:String = parts.pop();
				parts.pop();
				parts.push(type);

				var shortPath:String = parts.join('.');
				if(customImports.exists(shortPath))
				{
					result = customImports.get(shortPath);
					if(Std.isOfType(result, String)) result = resolveType(result);
				}
				if(result == null) result = resolveType(shortPath);
			}
		}

		// an abstract or a typedef (see hxc.ScriptTypesMacro), and V-Slice's typedefs the engine has nothing of its own for
		if(result == null) result = builtType(path);

		// one of the classes scripts have without importing them (`Assets`, `Paths`, `FlxG`...), imported by its name alone: V-Slice
		// takes `import Assets;` as its own `Assets` (a subtitle event of a mod reported it as an import that isn't supported)
		if(result == null && path.indexOf('.') < 0 && fallbacks.exists(path)) result = fallbacks.get(path);

		if(result != null) importCache.set(path, result);
		return result;
	}

	// The abstracts and typedefs scripts can import, by their path: what each one is (see hxc.ScriptTypesMacro)
	static var scriptTypeList:Map<String, String> = null;

	static function builtType(path:String):Dynamic
	{
		if(scriptTypeList == null)
		{
			scriptTypeList = [];
			var made:Class<Dynamic> = Type.resolveClass('hxc.ScriptTypes');
			var list:Array<String> = (made != null) ? Reflect.callMethod(made, Reflect.field(made, 'list'), []) : null;
			if(list != null)
			{
				var i:Int = 0;
				while(i + 1 < list.length)
				{
					scriptTypeList.set(list[i], list[i + 1]);
					i += 2;
				}
			}
			for (name in VSliceTypes.TYPE_ONLY)
				if(!scriptTypeList.exists(name)) scriptTypeList.set(name, 'type');
		}

		var found:String = scriptTypeList.get(path);
		if(found == null) return null;
		if(found.startsWith('class:')) return Type.resolveClass(found.substr(6));
		if(found.startsWith('enum:')) return Type.resolveEnum(found.substr(5));
		return TypeOnly;
	}

	static function resolveType(path:String):Dynamic
	{
		var cls:Dynamic = Type.resolveClass(path);
		return (cls != null) ? cls : Type.resolveEnum(path);
	}

	// If a name shows up on a script's code besides the line that imports it ("import some.package.Name;" has a dot before the name)
	static function isNameUsed(code:String, name:String):Bool
	{
		var position:Int = code.indexOf(name);
		while(position > -1)
		{
			var before:Int = (position > 0) ? code.fastCodeAt(position - 1) : ' '.code;
			var after:Int = (position + name.length < code.length) ? code.fastCodeAt(position + name.length) : ' '.code;
			if(!isNameChar(before) && !isNameChar(after) && before != '.'.code) return true;

			position = code.indexOf(name, position + name.length);
		}
		return false;
	}

	static inline function isNameChar(char:Int):Bool
	{
		return (char >= 'a'.code && char <= 'z'.code) || (char >= 'A'.code && char <= 'Z'.code) || (char >= '0'.code && char <= '9'.code) || char == '_'.code;
	}

	// ------------------------------------------------------------------------------------------
	// Instances
	// ------------------------------------------------------------------------------------------

	/**
	 * Script classes that extend an engine's class, directly or through other script classes.
	 * The compiled classes of the mods (.cppia) are in it too, like Polymod lists them with the others (`listScriptClasses()`): what the
	 * engine makes of a V-Slice script class (a song's, a stage's, a character's, a module...) it makes of a compiled one the same way.
	 */
	public static function listSubclasses(base:Class<Dynamic>):Array<HxcClass>
	{
		var found:Array<HxcClass> = [for (cls in classes) if(cls.isSubclassOf(base)) cls];
		for (cls in compiledSubclasses(base))
			if(!Lambda.exists(found, (other) -> other.fullName == cls.fullName)) found.push(cls);
		found.sort((a, b) -> (a.name < b.name) ? -1 : ((a.name > b.name) ? 1 : 0));
		return found;
	}

	// The classes that stand for the compiled ones, by their names (see `HxcClass.wrapping()`)
	static var compiledClasses:Map<String, HxcClass> = [];

	static function compiledSubclasses(base:Class<Dynamic>):Array<HxcClass>
	{
		var found:Array<HxcClass> = [];
		for (name in funkin.modding.CppiaScripts.list())
		{
			var compiled:Class<Dynamic> = funkin.modding.CppiaScripts.resolve(name);
			var parent:Class<Dynamic> = (compiled != null) ? Type.getSuperClass(compiled) : null;
			while(parent != null && parent != base) parent = Type.getSuperClass(parent);
			if(parent == null) continue;

			var cls:HxcClass = compiledClasses.get(name);
			if(cls == null || cls.compiled != compiled)
			{
				cls = HxcClass.wrapping(compiled, funkin.modding.CppiaScripts.origin(name));
				compiledClasses.set(name, cls);
			}
			found.push(cls);
		}
		return found;
	}

	/**
	 * Makes an object out of a script class, null if it couldn't be made.
	 *
	 * @param presetBase 	Object of the engine to attach the script to instead of making a new one when it calls `super()`.
	 */
	public static function instantiate(cls:HxcClass, ?args:Array<Dynamic>, ?presetBase:Dynamic, withMixin:Bool = false):HxcInstance
	{
		try
		{
			return new HxcInstance(cls, (args != null) ? args : [], presetBase, withMixin);
		}
		catch(e:Dynamic)
		{
			reportError(cls.name, 'new', e);
		}
		return null;
	}

	// What `kindOf()` gives. Classes themselves are KIND_STRUCTURE
	public static inline final KIND_INT:Int = cpp.ObjectType.vtInt;
	public static inline final KIND_FLOAT:Int = cpp.ObjectType.vtFloat;
	public static inline final KIND_STRING:Int = cpp.ObjectType.vtString;
	public static inline final KIND_STRUCTURE:Int = cpp.ObjectType.vtObject;
	public static inline final KIND_OBJECT:Int = cpp.ObjectType.vtClass; //(of a class)

	/**
	 * What kind of value something is, the way hxcpp has it: a lot faster than asking `Std.isOfType()` about each kind. It isn't null.
	 */
	public static inline function kindOf(value:Dynamic):Int
	{
		return untyped value.__GetType();
	}

	/**
	 * The script attached to an object, null if it has none.
	 */
	public static function getInstance(object:Dynamic):HxcInstance
	{
		if(object == null) return null;
		var kind:Int = kindOf(object);
		if(kind != KIND_OBJECT) return (attachedCount > 0 && Reflect.isObject(object) && kind != KIND_STRING) ? attached.get(object) : null;
		if(Std.isOfType(object, HxcInstance)) return object;
		if(Std.isOfType(object, IHxcScripted)) return cast(object, IHxcScripted).__hxc;
		return (attachedCount > 0) ? attached.get(object) : null;
	}

	@:allow(hxc.HxcInstance)
	static function attach(object:Dynamic, instance:HxcInstance):Void
	{
		if(object == null) return;

		if(funkin.modding.CppiaScripts.exists(Type.getClassName(Type.getClass(object))) && Reflect.hasField(object, '_asc'))
			Reflect.setField(object, '_asc', instance);
		if(Std.isOfType(object, IHxcScripted)) cast(object, IHxcScripted).__hxc = instance;
		else
		{
			attached.set(object, instance);
			attachedCount++;
		}
	}

	/**
	 * Calls a function of an object, the one of its script if it has it. Errors are reported instead of thrown.
	 */
	public static function call(object:Dynamic, name:String, ?args:Array<Dynamic>):Dynamic
	{
		if(object == null) return null;
		if(args == null) args = [];

		var instance:HxcInstance = getInstance(object);
		if(instance != null) return instance.call(name, args);

		var func:Dynamic = Reflect.field(object, name);
		return Reflect.isFunction(func) ? Reflect.callMethod(object, func, args) : null;
	}

	// ------------------------------------------------------------------------------------------
	// Variables that only exist for scripts
	// ------------------------------------------------------------------------------------------

	/**
	 * If an object of the engine has a variable (or a function) with that name.
	 * V-Slice gives things like `zIndex` to every object, scripts set them on whatever they make.
	 */
	public static function hasNativeField(object:Dynamic, name:String):Bool
	{
		var cls:Class<Dynamic> = Type.getClass(object);
		if(cls == null) return true; //structures and classes themselves take anything

		var className:String = Type.getClassName(cls);
		var fields:Map<String, Bool> = classFields.get(className);
		if(fields == null)
		{
			fields = [];
			for (field in Type.getInstanceFields(cls))
			{
				fields.set(field, true);
				// (a property is here by its name too, for no text to be made each time one is asked for)
				if(StringTools.startsWith(field, 'get_') || StringTools.startsWith(field, 'set_')) fields.set(field.substr(4), true);
			}
			classFields.set(className, fields);
		}
		return fields.exists(name);
	}

	/**
	 * Keeps a value for an object under a name it has no variable for.
	 */
	public static function setExtra(object:Dynamic, name:String, value:Dynamic):Void
	{
		var values:Map<String, Dynamic> = extraFields.get(object);
		if(values == null)
		{
			values = [];
			extraFields.set(object, values);
			extraCount++;
		}
		values.set(name, value);
	}

	public static function getExtra(object:Dynamic, name:String):Dynamic
	{
		if(extraCount < 1 || object == null || !Reflect.isObject(object) || Std.isOfType(object, String)) return null;

		var values:Map<String, Dynamic> = extraFields.get(object);
		return (values != null) ? values.get(name) : null;
	}

	/**
	 * A variable of an object as scripts see it: its own, or what a script kept for it with that name.
	 */
	public static function getValue(object:Dynamic, name:String):Dynamic
	{
		if(object == null || name == null) return null; //(a name that is null closes the game in C++)

		var instance:HxcInstance = getInstance(object);
		if(instance != null) return instance.getField(name);

		var value:Dynamic = null;
		try
		{
			value = Reflect.getProperty(object, name);
		}
		catch(e:Dynamic) {}
		return (value != null) ? value : getExtra(object, name);
	}

	/**
	 * Reads something of an object the way scripts do. See `memberGetters`.
	 */
	public static function readMember(object:Dynamic, name:String):Dynamic
	{
		var byClass:Map<String, Dynamic> = memberGetters.get(name);
		if(byClass != null && object != null && !Std.isOfType(object, String))
		{
			var cls:Class<Dynamic> = Type.getClass(object);
			if(cls != null)
			{
				// (looked for once for each class: `offset` is asked for on every receptor and note of a modchart, all the time)
				var found:Map<String, Dynamic> = foundGetters.get(name);
				if(found == null) foundGetters.set(name, found = []);
				var own:String = Type.getClassName(cls);
				var getter:Dynamic = found.get(own);
				if(getter == null && !found.exists(own))
				{
					while(getter == null && cls != null)
					{
						getter = byClass.get(Type.getClassName(cls));
						cls = Type.getSuperClass(cls);
					}
					found.set(own, getter);
				}
				if(getter != null)
				{
					var value:Dynamic = getter(object);
					if(value != null) return value;
				}
			}
		}
		return Reflect.getProperty(object, name);
	}

	/**
	 * The version scripts get of a function of an object, null if it's the object's own. See `memberReplacements`.
	 */
	public static function getReplacement(object:Dynamic, name:String):Dynamic
	{
		if(object == null) return null;
		if(kindOf(object) == KIND_STRUCTURE && Std.isOfType(object, Class))
		{
			var statics:Map<String, Dynamic> = staticReplacements.get(name);
			return (statics != null) ? statics.get(Type.getClassName(object)) : null;
		}

		var byClass:Map<String, Dynamic> = memberReplacements.get(name);
		if(byClass == null || object == null || Std.isOfType(object, String)) return null;

		var cls:Class<Dynamic> = Type.getClass(object);
		while(cls != null)
		{
			var func:Dynamic = byClass.get(Type.getClassName(cls));
			if(func != null) return func;
			cls = Type.getSuperClass(cls);
		}
		return null;
	}

	/**
	 * Something a script asked an object or a class of a library for that it doesn't have, see `staticExtras` and `memberExtras`.
	 */
	public static function getLibraryExtra(object:Dynamic, name:String):Dynamic
	{
		if(object == null || Std.isOfType(object, String)) return null;

		if(Std.isOfType(object, Class))
		{
			var functions:Map<String, Dynamic> = staticExtras.get(Type.getClassName(object));
			return (functions != null) ? functions.get(name) : null;
		}

		var found:Dynamic = resolveMissing(object, name);
		if(found != null) return found;

		var cls:Class<Dynamic> = Type.getClass(object);
		while(cls != null)
		{
			var functions:Map<String, Dynamic> = memberExtras.get(Type.getClassName(cls));
			if(functions != null && functions.exists(name))
			{
				var func:Dynamic = functions.get(name);
				return Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic return Reflect.callMethod(null, func, [object].concat(args)));
			}
			cls = Type.getSuperClass(cls);
		}
		return null;
	}

	// ------------------------------------------------------------------------------------------
	// Errors
	// ------------------------------------------------------------------------------------------

	public static function describeError(error:Dynamic):String
	{
		#if hscriptPos
		if(Std.isOfType(error, Error)) return Printer.errorToString(error, true);
		#end
		return Std.string(error);
	}

	/**
	 * The files of the scripts that are left out of this song (see `backend.VSliceScripts.restOthers()`), null if there are none. What
	 * they gave the game before the song (a function on `FlxG.signals.postUpdate`, a key's) does nothing until it's over.
	 */
	public static var resting:Map<String, Bool> = null;

	/**
	 * While true, errors of scripts are only traced: for what the engine calls on scripts in a way V-Slice never does, where an error
	 * says nothing about the mod.
	 */
	public static var quietErrors:Bool = false;
	public static var errorCount(default, null):Int = 0;

	/**
	 * Reports an error of a script, each different one only once: something broken on an update would be reported every frame.
	 */
	public static function reportError(className:String, funcName:String, error:Dynamic):Void
	{
		errorCount++;
		var message:String = '$className.$funcName(): ' + describeError(error);
		// (an error is reported once, but it happens every time: on phones each one is slow, see backend.FrameProfile)
		backend.FrameProfile.count('script error: ' + message.substr(0, 140));
		if(quietErrors)
		{
			trace('(not reported) ' + message);
			return;
		}
		if(reportedErrors.exists(message)) return;

		reportedErrors.set(message, true);
		onError(message);
	}
}

/**
 * A script file: what it imports and the classes it has.
 */
class HxcModule
{
	public var path:String;
	public var pack:String = null; //(its `package`, null without one)
	public var imports:Map<String, Dynamic> = [];
	public var missingImports:Array<String> = [];
	public var unusedImports:Array<String> = []; //missing as well, but the script never uses them
	public var importNames:Map<String, String> = []; //the names the missing ones are imported as
	public var usings:Array<String> = [];
	public var wildcards:Array<String> = []; //the packages it imports whole (`import flixel.math.*;`), and classes whose static fields it does
	public var classes:Array<HxcClass> = [];

	/**
	 * The classes there were when the file was loaded (HxcRuntime.classes at that moment). Objects of a script outlive the loading
	 * of others: a mod's object kept somewhere every mod reaches (V-Slice's ModStore) is still used on another mod's song, where its
	 * mod's scripts aren't loaded. It still finds the classes of its own mod in here.
	 */
	public var world:Map<String, HxcClass>;

	/** The folder of its mod, empty for the game's own. */
	public var mod(default, null):String;

	public function new(path:String)
	{
		this.path = path;
		mod = HxcRuntime.modOfPath(path);
		world = HxcRuntime.classes;
	}
}

/**
 * A class of a script file.
 */
class HxcClass
{
	public var name:String;
	public var module:HxcModule;
	public var decl:ClassDecl;

	/**
	 * The name with the package of its file, the way Polymod knows it.
	 */
	public var fullName(get, never):String;
	function get_fullName():String
		return (module != null && module.pack != null) ? module.pack + '.' + name : name;

	/**
	 * Name of the class it extends, null if it doesn't extend anything.
	 */
	public var superName:String = null;

	/**
	 * For a compiled class of a mod (.cppia): that class. This one is a class with nothing of its own that extends it, so the engine
	 * makes and calls it like any script class (see `HxcRuntime.listSubclasses()`). Null for the classes of script files.
	 */
	public var compiled(default, null):Class<Dynamic> = null;

	// (the name a compiled class is extended by here: no script class can have it, see `getParent()`)
	static inline final COMPILED_PARENT:String = ' compiled';

	public static function wrapping(compiled:Class<Dynamic>, path:String):HxcClass
	{
		var fullName:String = Type.getClassName(compiled);
		var dot:Int = fullName.lastIndexOf('.');
		var module:HxcModule = new HxcModule((path != null) ? path : fullName);
		if(dot > -1) module.pack = fullName.substr(0, dot);
		module.world = [];
		module.imports.set(COMPILED_PARENT, compiled);

		var cls:HxcClass = new HxcClass({name: fullName.substr(dot + 1), params: {}, meta: [], isPrivate: false, extend: null, implement: [],
			fields: [], isExtern: false}, module);
		cls.compiled = compiled;
		cls.superName = cls.superPath = COMPILED_PARENT;
		module.classes.push(cls);
		return cls;
	}

	var superPath:String = null;
	var statics:Map<String, Dynamic> = null;
	var staticInterp:HxcInterp = null;
	// static variables with a getter or a setter (`public static var save(get, never):FlxSave;`), and the ones being run
	var staticProperties:Map<String, VarDecl> = [];
	var inStaticAccessor:Map<String, Bool> = [];

	public function new(decl:ClassDecl, module:HxcModule)
	{
		this.decl = decl;
		this.module = module;
		this.name = decl.name;

		switch(decl.extend)
		{
			case CTPath(path):
				superName = (path.sub != null) ? path.sub : path.name;
				superPath = path.pack.concat([path.name]).join('.');
				if(path.sub != null) superPath += '.' + path.sub;
			default:
		}
	}

	/**
	 * What the class gives first to `super()` in its constructor, when it extends one of the engine's classes itself and it's a string
	 * written as it is: `super('spookyMansion')`. It's how V-Slice scripts of stages, characters, dialogue boxes... say which one they're
	 * for, read here from the code without making one. Null when it can't be known like that (no constructor of its own, an id that
	 * comes from somewhere else, a class that extends another script's).
	 */
	public function constructorId():String
	{
		if(constructorIdRead) return constructorIdValue;
		constructorIdRead = true;
		if(getParent() != null) return null;

		for (field in decl.fields)
		{
			if(field.name != 'new' || field.access.contains(AStatic)) continue;
			switch(field.kind)
			{
				case KFunction(func):
					var seen:Bool = false;
					function look(e:Expr):Void
					{
						if(e == null || seen) return;
						switch(Tools.expr(e))
						{
							case ECall(target, params):
								switch(Tools.expr(target))
								{
									case EIdent('super'):
										// (the first call to it is the one: whatever it's given)
										seen = true;
										if(params.length > 0)
											switch(Tools.expr(params[0]))
											{
												case EConst(CString(value)): constructorIdValue = value;
												default:
											}
										return;
									default:
								}
							default:
						}
						Tools.iter(e, look);
					}
					look(func.expr);
				default:
			}
		}
		return constructorIdValue;
	}
	var constructorIdRead:Bool = false;
	var constructorIdValue:String = null;

	/**
	 * The script class this one extends, null if it extends one of the engine's.
	 */
	public function getParent():HxcClass
	{
		if(superName == null) return null;

		var parent:HxcClass = module.world.get(superName);
		if(parent == null && module.world != HxcRuntime.classes) parent = HxcRuntime.classes.get(superName);
		return (parent != this) ? parent : null;
	}

	/**
	 * This class and the script classes it extends, starting from this one.
	 */
	public function getChain():Array<HxcClass>
	{
		var chain:Array<HxcClass> = [];
		var cls:HxcClass = this;
		while(cls != null && !chain.contains(cls))
		{
			chain.push(cls);
			cls = cls.getParent();
		}
		return chain;
	}

	/**
	 * The engine's class at the end of what this one extends, null if there's none or it doesn't exist here.
	 */
	public function getNativeSuper():Class<Dynamic>
	{
		var chain:Array<HxcClass> = getChain();
		var root:HxcClass = chain[chain.length - 1];
		if(root.superName == null) return null;

		var found:Dynamic = root.module.imports.get(root.superName);
		if(found == null && root.superPath != root.superName) found = HxcRuntime.resolveImport(root.superPath);
		if(found == null && HxcRuntime.defaultBases.exists(root.superName)) found = HxcRuntime.resolveImport(HxcRuntime.defaultBases.get(root.superName));
		if(!Std.isOfType(found, Class)) return null;

		var through:Class<Dynamic> = HxcRuntime.extendedThrough.get(Type.getClassName(found));
		return (through != null) ? through : found;
	}

	public function isSubclassOf(base:Class<Dynamic>):Bool
	{
		var cls:Class<Dynamic> = getNativeSuper();
		while(cls != null)
		{
			if(cls == base) return true;
			cls = Type.getSuperClass(cls);
		}
		return false;
	}

	// Static variables and functions are made the first time one is needed
	function initStatics():Void
	{
		if(statics != null) return;

		statics = [];
		staticInterp = new HxcInterp(this, null);
		for (field in decl.fields)
		{
			if(!field.access.contains(AStatic)) continue;

			try
			{
				switch(field.kind)
				{
					case KFunction(func): statics.set(field.name, staticInterp.makeFunction(func, 0, field.name));
					case KVar(decl):
						if(decl.get == 'get' || decl.set == 'set') staticProperties.set(field.name, decl);
						var empty:Dynamic = FlowInterp.typedEmptyMap(decl.expr, decl.type); //(`static var list:Map<String, Int> = [];`)
						statics.set(field.name, (empty != null) ? empty : ((decl.expr != null) ? staticInterp.evaluate(decl.expr) : null));
				}
			}
			catch(e:Dynamic)
			{
				statics.set(field.name, null);
				HxcRuntime.reportError(name, field.name, e);
			}
		}
	}

	public function hasStatic(field:String):Bool
	{
		initStatics();
		return statics.exists(field);
	}

	/**
	 * A static variable of the class. A property's goes through its getter (`get_save()`), like Haxe does, except inside of its
	 * own getter or setter, where the name is the variable.
	 */
	public function getStatic(field:String):Dynamic
	{
		initStatics();
		var property:VarDecl = staticProperties.get(field);
		if(property != null && property.get == 'get')
		{
			var value:Dynamic = callStaticAccessor(field, 'get_' + field, []);
			if(value != NO_ACCESSOR) return value;
		}
		return statics.get(field);
	}

	public function setStatic(field:String, value:Dynamic):Void
	{
		initStatics();
		var property:VarDecl = staticProperties.get(field);
		if(property != null && property.set == 'set' && callStaticAccessor(field, 'set_' + field, [value]) != NO_ACCESSOR) return;
		statics.set(field, value);
	}

	static final NO_ACCESSOR:Dynamic = {};

	// (inside of either accessor of a property, its name is the variable itself, as on Haxe)
	function callStaticAccessor(field:String, name:String, args:Array<Dynamic>):Dynamic
	{
		var accessor:Dynamic = statics.get(name);
		if(accessor == null || !Reflect.isFunction(accessor) || inStaticAccessor.exists(field)) return NO_ACCESSOR;

		inStaticAccessor.set(field, true);
		var value:Dynamic = null;
		try
		{
			value = Reflect.callMethod(null, accessor, args);
		}
		catch(e:Dynamic)
		{
			inStaticAccessor.remove(field);
			throw e;
		}
		inStaticAccessor.remove(field);
		return value;
	}

	/**
	 * The static variables of the class that are plain values (true or false, numbers, texts), for them to be given back to the class
	 * when it's loaded again (see `restoreStatics()`).
	 */
	public function plainStatics():Map<String, Dynamic>
	{
		var found:Map<String, Dynamic> = [];
		if(statics == null) return found;

		for (field in decl.fields)
		{
			if(!field.access.contains(AStatic) || !field.kind.match(KVar(_))) continue;
			var value:Dynamic = statics.get(field.name);
			if(Std.isOfType(value, Bool) || Std.isOfType(value, Float) || Std.isOfType(value, String)) found.set(field.name, value);
		}
		return found;
	}

	public function restoreStatics(values:Map<String, Dynamic>):Void
	{
		initStatics();
		for (name => value in values)
			if(statics.exists(name))
				statics.set(name, value);
	}

	public function toString():String
	{
		return 'HxcClass($name)';
	}
}
// (see `HxcRuntime.keptObjects()`)
typedef KeptObject = {object:Dynamic, instance:HxcInstance, extra:Map<String, Dynamic>};
#end
