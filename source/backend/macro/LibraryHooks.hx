package backend.macro;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * Small things changed on the libraries' own classes when the game is built: what every script can call directly, in any language, and
 * fixes. No copy of their files to keep up with each version (the ones that need it are in "fixes"). Turned on in `hxc.ScriptTypesMacro`.
 */
class LibraryHooks
{
	// OpenFL's functions that change an image's pixels, and the ones that only read them
	static final WRITES:Array<String> = ['applyFilter', 'colorTransform', 'copyChannel', 'copyPixels', 'draw', 'fillRect', 'floodFill', 'merge', 'noise',
		'paletteMap', 'perlinNoise', 'scroll', 'setPixel', 'setPixel32', 'setPixels', 'setVector', 'threshold'];
	static final READS:Array<String> = ['clone', 'compare', 'encode', 'getColorBoundsRect', 'getPixel', 'getPixel32', 'getPixels', 'getVector', 'histogram', 'hitTest'];

	/** `BitmapData`: an image that's only on the graphics card gets its pixels back when they're needed (see backend.GPUImages). */
	public static macro function buildBitmapData():Array<Field>
	{
		var fields = Context.getBuildFields();
		if(Context.defined('macro')) return fields;
		var found:Int = 0;
		for (field in fields) switch (field.kind)
		{
			case FFun(fn) if(fn.expr != null && (WRITES.contains(field.name) || READS.contains(field.name))):
				found++;
				var before:Array<Expr> = [];
				if(WRITES.contains(field.name)) before.push(macro if(gpuFile != null) backend.GPUImages.bringBack(this, true));
				else before.push(macro if(!readable && gpuFile != null) backend.GPUImages.bringBack(this, false));
				for (arg in fn.args) switch (arg.type)
				{
					case TPath({name: 'BitmapData'}):
						var other = macro $i{arg.name};
						before.push(macro if($other != null && !$other.readable && $other.gpuFile != null) backend.GPUImages.bringBack($other, false));
					// (drawn on a picture that's on the graphics card, the image is there too)
					case TPath({name: 'IBitmapDrawable'}):
						before.push(macro if(readable) backend.GPUImages.bringBackDrawn($i{arg.name}));
					default:
				}
				before.push(fn.expr);
				fn.expr = macro $b{before};
			default:
		}
		if(found != WRITES.length + READS.length) Context.warning('GPU Caching: $found of ${WRITES.length + READS.length} functions of BitmapData found', Context.currentPos());

		var added = macro class Added {
			/** The file it can be read from again, for one that's only on the graphics card (see backend.GPUImages). */
			@:noCompletion public var gpuFile:String = null;
		};
		return fields.concat(added.fields);
	}

	/** `Window`: what a script does to its size (see backend.WindowKeeper). */
	public static macro function buildWindow():Array<Field>
	{
		var fields = Context.getBuildFields();
		if(Context.defined('macro')) return fields;
		for (field in fields) switch (field.kind)
		{
			case FFun(fn) if(fn.expr != null && field.name == 'resize'):
				fn.expr = macro { if(!backend.WindowKeeper.resizing(this, $i{fn.args[0].name}, $i{fn.args[1].name})) return; ${fn.expr}; };
			case FFun(fn) if(fn.expr != null && field.name == 'move'):
				fn.expr = macro { if(!backend.WindowKeeper.moving(this)) return; ${fn.expr}; };
			default:
		}
		return fields;
	}

	/**
	 * Changes every expression `change` gives something for (null leaves it as it is), in the library's function. A library's new version
	 * can write that part another way: the build stops there, since without the change the game would be wrong without any notice.
	 */
	static function patch(fields:Array<Field>, name:String, change:Expr->Null<Expr>):Void
	{
		var found:Int = 0;
		function look(expr:Expr):Expr
		{
			var changed:Null<Expr> = change(expr);
			if(changed == null) return haxe.macro.ExprTools.map(expr, look);
			found++;
			return changed;
		}
		for (field in fields) if(field.name == name) switch (field.kind)
		{
			case FFun(fn) if(fn.expr != null): fn.expr = look(fn.expr);
			default:
		}
		if(found != 1) Context.error('LibraryHooks: what it changes on ${Context.getLocalClass()}.$name() is there $found times, not once. '
			+ 'The library is another version? See "fixes/README.md"', Context.currentPos());
	}

	/** `FlxSprite`: see backend.FaintSprites, backend.ScreenCover and backend.RotatedCameras. */
	public static macro function buildSprite():Array<Field>
	{
		var fields = Context.getBuildFields();
		if(Context.defined('macro')) return fields;

		// One that can't be seen is drawn only the first times, for its image to be ready
		patch(fields, 'draw', function(expr) return switch (expr)
		{
			case macro if(isSimpleRender(camera)) $simple else $complex: macro { if(faint) _faintDraws++; $expr; };
			default: null;
		});
		patch(fields, 'draw', function(expr) return switch (expr)
		{
			case macro for (camera in $cameras) $body:
				macro {
					final faint:Bool = alpha <= backend.FaintSprites.LIMIT && backend.FaintSprites.isUnseen(colorTransform, blend, shader != null);
					if(faint)
					{
						if(_faintGraphic != _frame.parent)
						{
							_faintGraphic = _frame.parent;
							_faintDraws = 0;
						}
						else if(_faintDraws >= backend.FaintSprites.DRAWS) return;
					}
					$expr;
				};
			default: null;
		});
		// With the Widescreen option, what covers the game covers the window, and the corners of a turned camera
		patch(fields, 'drawFrameComplex', function(expr) return switch (expr)
		{
			case macro camera.drawPixels($a{_}):
				macro {
					if(backend.ScreenCover.active) backend.ScreenCover.fit(this, frame, camera, matrix);
					if(backend.RotatedCameras.active) backend.RotatedCameras.cover(this, frame, camera, matrix);
					$expr;
				};
			default: null;
		});
		// What's kept outside of the screen isn't seen on the corners of a turned camera
		patch(fields, 'isOnScreen', function(expr) return switch (expr)
		{
			case macro return camera.containsRect($bounds):
				macro {
					if(!camera.containsRect($bounds)) return false;
					return !backend.RotatedCameras.active || !backend.RotatedCameras.hides(this, camera);
				};
			default: null;
		});

		var added = macro class Added {
			// The image already drawn with an alpha that can't be seen, and how many times
			@:noCompletion var _faintGraphic:flixel.graphics.FlxGraphic = null;
			@:noCompletion var _faintDraws:Int = 0;
		};
		return fields.concat(added.fields);
	}

	/** `FlxText`: with the Widescreen option, a text that stays on the screen is where it would be without it (see backend.ScreenCover). */
	public static macro function buildText():Array<Field>
	{
		var fields = Context.getBuildFields();
		if(Context.defined('macro')) return fields;
		patch(fields, 'drawComplex', function(expr) return switch (expr)
		{
			case macro camera.drawPixels($a{_}):
				macro { if(backend.ScreenCover.active) backend.ScreenCover.keepInPlace(this, camera, _matrix); $expr; };
			default: null;
		});
		return fields;
	}

	/**
	 * `FlxPointer`, what the mouse and the touches check sprites with: one that asked for it (`DynamicHitbox.useDynamicHitbox()`) is only
	 * touched where it's seen. And `screenX`/`screenY`, always 0 on flixel 6, give what flixel 5 gave: Psych mods' scripts read them.
	 */
	public static macro function buildPointer():Array<Field>
	{
		var fields = Context.getBuildFields();
		if(Context.defined('macro')) return fields;
		patch(fields, 'overlaps', function(expr) return switch (expr)
		{
			case macro return object.overlapsPoint($point, true, camera):
				macro return object.overlapsPoint($point, true, camera) && backend.DynamicHitbox.allows(object, $point, camera);
			default: null;
		});

		var found:Int = 0;
		for (field in fields) if(field.name == 'screenX' || field.name == 'screenY') switch (field.kind)
		{
			case FProp('default', 'never', type, _):
				field.kind = FProp('get', 'never', type);
				found++;
			default:
		}
		if(found != 2) Context.error('LibraryHooks: screenX and screenY of FlxPointer changed. See "fixes/README.md"', Context.currentPos());

		var added = macro class Added {
			function get_screenX():Int
				return (flixel.FlxG.camera == null) ? gameX : Std.int(getScreenPosition(flixel.FlxG.camera, _screenPoint).x);

			function get_screenY():Int
				return (flixel.FlxG.camera == null) ? gameY : Std.int(getScreenPosition(flixel.FlxG.camera, _screenPoint).y);

			var _screenPoint:flixel.math.FlxPoint = flixel.math.FlxPoint.get();
		};
		for (field in added.fields) field.meta = [{name: ':haxe.warning', params: [macro '-WDeprecated'], pos: field.pos}];
		return fields.concat(added.fields);
	}

	/**
	 * `OpenGLRenderer`: the Subtract blend takes only the colors away. OpenFL's took the opacity too, and where something opaque was drawn
	 * this way the picture under it was left see-through: black, and there again under anything see-through.
	 */
	public static macro function buildRenderer():Array<Field>
	{
		var fields = Context.getBuildFields();
		if(Context.defined('macro')) return fields;
		var subtract:Bool = false;
		patch(fields, '__setBlendMode', function(expr) return switch (expr.expr)
		{
			case ESwitch(value, cases, other) if(!subtract):
				subtract = true;
				var changed:Int = 0;
				function look(expr:Expr):Expr return switch (expr)
				{
					case macro __context3D.setBlendFactors(ONE, ONE):
						changed++;
						macro __context3D.setBlendFactorsSeparate(ONE, ONE, ZERO, ONE);
					default: haxe.macro.ExprTools.map(expr, look);
				}
				for (one in cases) if(one.values.length == 1 && haxe.macro.ExprTools.toString(one.values[0]) == 'SUBTRACT') one.expr = look(one.expr);
				(changed == 1) ? {expr: ESwitch(value, cases, other), pos: expr.pos} : null;
			default: null;
		});
		return fields;
	}

	/**
	 * `GlowFilter` and `DropShadowFilter`, without the graphics card: their strength isn't given to lime, which did nothing with it until
	 * 8.4. V-Slice's own lime doesn't use it either: its glows and its mods' were made by how they look without it (the names of Freeplay
	 * ask for 210, a solid border with it).
	 */
	public static macro function buildGlow():Array<Field>
	{
		var fields = Context.getBuildFields();
		if(Context.defined('macro')) return fields;
		patch(fields, '__applyFilter', function(expr) return switch (expr)
		{
			case macro ImageDataUtil.gaussianBlur($a{args}) if(haxe.macro.ExprTools.toString(args[args.length - 1]) == '__strength'):
				macro ImageDataUtil.gaussianBlur($a{args.slice(0, -1)});
			default: null;
		});
		return fields;
	}

	/** linc_luajit's `Convert`, what turns values into Lua's and back. */
	public static macro function buildLuaConvert():Array<Field>
	{
		var fields = Context.getBuildFields();
		if(Context.defined('macro')) return fields;

		// A value Lua can't have (an object of the game) pushed nothing, and what came after used whatever was there before it
		patch(fields, 'toLua', function(expr) return switch (expr)
		{
			case macro if(enableUnsupportedTraces) $traced: macro { $expr; Lua.pushnil(l); };
			default: null;
		});
		// A function was taken from the top of the stack, which is another value when it isn't the last one
		patch(fields, 'fromLua', function(expr) return switch (expr)
		{
			case macro LuaL.ref(l, Lua.LUA_REGISTRYINDEX): macro { Lua.pushvalue(l, v); $expr; };
			default: null;
		});
		// {[0] = 1} has nowhere to go in a list
		patch(fields, 'toHaxeObj', function(expr) return switch (expr)
		{
			case macro v[index] = fromLua(l, -1): macro if(index >= 0) $expr;
			default: null;
		});

		// A structure with itself inside never ended: it stops after some levels
		for (field in fields) if(field.name == 'toLua')
		{
			field.name = 'pushValue';
			field.access = [AStatic];
		}
		var added = macro class Added {
			static var depth:Int = 0;
			static inline final MAX_DEPTH:Int = 16;

			/** Pushes the value, or nil (and returns false) if it's one Lua can't have: an object of the game, a function... */
			public static function toLua(l:State, val:Any):Bool
			{
				if(depth >= MAX_DEPTH)
				{
					Lua.pushnil(l);
					return false;
				}
				depth++;
				var done:Bool = false;
				try done = pushValue(l, val)
				catch(e:haxe.Exception)
				{
					depth--;
					throw e;
				}
				depth--;
				return done;
			}
		};
		return fields.concat(added.fields);
	}
}
#end
