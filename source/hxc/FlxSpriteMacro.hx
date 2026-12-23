package hxc;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * V-Slice builds flixel with fields of its own on every sprite (its `funkin.util.macro.FlxMacro`): where a sprite is inside of a
 * `FunkinGroup` (`localX`, `localY`, `localAngle`, `localScale`, `localAlpha`, `localVisible`). The group places its sprites with
 * them, and scripts set them. Added the same way here.
 */
class FlxSpriteMacro
{
	// Flixel 6.1.2 dispatches onFinish after the legacy finishCallback. Psych scripts can
	// destroy the sprite in that callback, which disposes onFinish and clears _sprite.
	public static macro function buildAnimationController():Array<Field>
	{
		var fields = Context.getBuildFields();
		for (field in fields) if (field.name == 'fireFinishCallback') switch (field.kind)
		{
			case FFun(fn):
				fn.expr = haxe.macro.ExprTools.map(fn.expr, function(expr) return switch (expr)
				{
					case macro onFinish.dispatch($name): macro if (_sprite != null) onFinish.dispatch($name);
					default: expr;
				});
			default:
		}
		return fields;
	}

	// Compiled SDK shaders call the native methods directly, outside HXC's memberExtras.
	// Also: compiled as soon as it's made, not on the frame it's first drawn (see shaders.ShaderCompile)
	public static macro function buildRuntimeShader():Array<Field>
	{
		var fields = Context.getBuildFields();
		for (field in fields) switch (field.kind)
		{
			case FFun(fn) if (fn.expr != null && field.name == 'new'):
				fn.expr = macro { ${fn.expr}; shaders.ShaderCompile.made(this); };
			// What flixel puts on the code is put once for each code, not for each shader (see shaders.ShaderCode)
			case FFun(fn) if (fn.expr != null && (field.name == 'set_glFragmentSource' || field.name == 'set_glVertexSource')):
				var vertex:Bool = (field.name == 'set_glVertexSource');
				function once(expr:Expr):Expr return switch (expr)
				{
					case macro value = $complete:
						macro {
							var ready:String = shaders.ShaderCode.ready(value, $v{vertex});
							value = (ready != null) ? ready : shaders.ShaderCode.keepReady(value, $complete, $v{vertex});
						};
					default: haxe.macro.ExprTools.map(expr, once);
				}
				fn.expr = once(fn.expr);
			default:
		}
		// The same as OpenFL's own, which reads each code once (see "fixes/openfl-9.5.2")
		fields = [for (field in fields) if (field.name != '__processGLData') field];
		var aliases = macro class Aliases {
			@:keep public function getBitmapData(name:String):openfl.display.BitmapData return getSampler2D(name);
			@:keep public function setBitmapData(name:String, image:openfl.display.BitmapData):Void setSampler2D(name, image);
		};
		for(alias in aliases.fields)
			if(!Lambda.exists(fields, field -> field.name == alias.name)) fields.push(alias);
		return fields;
	}

	public static macro function buildBasic():Array<Field>
	{
		var fields = Context.getBuildFields();
		// Both script formats must see the same layer. Null preserves the original
		// order of Psych objects that have never been assigned a layer.
		fields.push({name:'zIndex', access:[APublic], kind:FVar(macro :Null<Int>), pos:Context.currentPos()});
		return fields;
	}

	public static macro function build():Array<Field>
	{
		var pos:Position = Context.currentPos();
		var fields:Array<Field> = Context.getBuildFields();
		var toAdd:Array<{name:String, kind:FieldType}> = [
			{name: 'localX', kind: FVar(macro :Float, macro 0)},
			{name: 'localY', kind: FVar(macro :Float, macro 0)},
			{name: 'localAngle', kind: FVar(macro :Float, macro 0)},
			{name: 'localScale', kind: FVar(macro :flixel.math.FlxPoint, macro new flixel.math.FlxPoint(1, 1))},
			{name: 'localAlpha', kind: FVar(macro :Float, macro 1)},
			{name: 'localVisible', kind: FVar(macro :Bool, macro true)}
		];
		for (added in toAdd)
		{
			if(Lambda.exists(fields, function(field) return field.name == added.name)) continue;
			fields.push({name: added.name, access: [APublic], kind: added.kind, pos: pos});
		}
		return fields;
	}

	/**
	 * Flixel 5's `camera.setFilters([...])`, which flixel 6 took out (it only gave the list to `filters`). Psych mods' scripts call
	 * it on their cameras all the time (`game.camGame.setFilters([new ShaderFilter(shader)])`). Also flixel 5's `_filters`, the list
	 * itself, which flixel 6 renamed `filters`: some scripts set it straight (`game.camGame._filters = [...]`).
	 * And V-Slice's `scrollAngle` (its flixel has it), which turns what a camera shows, see `backend.RotatedCameras`.
	 */
	public static macro function buildCamera():Array<Field>
	{
		var fields:Array<Field> = Context.getBuildFields();
		if(Lambda.exists(fields, function(field) return field.name == 'setFilters')) return fields;

		// A camera's background that can't be seen (the HUD's and every camera over the game have one with no opacity) isn't drawn.
		// Flixel fills it on every frame anyway, and OpenFL draws it: a rectangle the size of the screen for each of those cameras, that
		// costs a phone's graphics card as much as one that's seen. It's still filled where its size matters: a camera with effects,
		// or a game with them (OpenFL draws those on a picture as big as what's on it)
		for (field in fields) switch (field.kind)
		{
			case FFun(fn) if (fn.expr != null && field.name == 'fill'):
				fn.expr = macro
				{
					if (!FlxG.renderBlit && FxAlpha <= 0 && graphics == null && !(filtersEnabled && filters != null && filters.length > 0)
						&& @:privateAccess (FlxG.game == null || FlxG.game._filters == null || FlxG.game._filters.length == 0))
						return;
					${fn.expr};
				};
			// The Anti-Aliasing option turned off is off for everything that's drawn, also what a mod's script smooths by itself. Here and
			// not on the sprites: what a script reads from them stays what it set, and turning it off shows right away
			case FFun(fn) if (fn.expr != null && (field.name == 'startQuadBatch' || field.name == 'startTrianglesBatch' || field.name == 'getNewDrawTrianglesItem')):
				for (arg in fn.args) if (arg.name == 'smooth' || arg.name == 'smoothing')
				{
					var smooth:Expr = macro $i{arg.name};
					fn.expr = macro { if ($smooth && !backend.ClientPrefs.data.antialiasing) $smooth = false; ${fn.expr}; };
				}
			default:
		}

		var extra = macro class Extra
		{
			public function setFilters(filters:Array<openfl.filters.BitmapFilter>):Void
			{
				this.filters = filters;
			}

			/**
			 * V-Slice's (its flixel's): turns what the camera shows around its middle, in degrees, the camera itself staying where it is
			 * (`angle` turns all of it: its effects, its shaders). V-Slice scripts turn the game upside down with it.
			 */
			public var scrollAngle:Float = 0;

			@:noCompletion public var _filters(get, set):Array<openfl.filters.BitmapFilter>;
			@:noCompletion function get__filters():Array<openfl.filters.BitmapFilter> return this.filters;
			@:noCompletion function set__filters(value:Array<openfl.filters.BitmapFilter>):Array<openfl.filters.BitmapFilter> return this.filters = value;
		};
		return fields.concat(extra.fields);
	}

	/**
	 * Flixel 5's kinds of tween on FlxTween itself (`type: FlxTween.PINGPONG`), which flixel 6 took out: they're FlxTweenType's.
	 */
	public static macro function buildTween():Array<Field>
	{
		var pos:Position = Context.currentPos();
		var fields:Array<Field> = Context.getBuildFields();
		for (kind in [{name: 'PERSIST', value: 1}, {name: 'LOOPING', value: 2}, {name: 'PINGPONG', value: 4}, {name: 'ONESHOT', value: 8}, {name: 'BACKWARD', value: 16}])
		{
			if(Lambda.exists(fields, function(field) return field.name == kind.name)) continue;
			var value:Int = kind.value;
			// (not inline: scripts read them while the game runs)
			fields.push({name: kind.name, access: [APublic, AStatic], pos: pos, meta: [{name: ':keep', pos: pos}],
				kind: FVar(macro :flixel.tweens.FlxTween.FlxTweenType, macro $v{value})});
		}
		return fields;
	}
}
#end
