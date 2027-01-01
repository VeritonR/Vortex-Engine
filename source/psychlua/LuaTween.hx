package psychlua;

import flixel.math.FlxPoint;
import flixel.tweens.FlxTween;
import flixel.tweens.misc.ColorTween;
import flixel.tweens.misc.VarTween;

/**
 * The tweens of Lua scripts, and of HScript's (`FlxTween.tween` in a script, see HScript.CustomInterp). Flixel's stop the game when they start on something that doesn't have that property (`doTweenAlpha` on a
 * group, a name with a typo), or when a sprite is removed with one still going: that happens out of the script's call, so its error
 * isn't the script's anymore. These say what's wrong like the other Lua errors, and go on as if there was nothing to move: what the
 * script waits for at the end of the tween still happens.
 */
class LuaTween
{
	/**
	 * Like `FlxTween.tween`. `owner` is the object it belongs to, when `object` is something of it (`sprite.scale`).
	 * `say` is what tells what's wrong, for a script that isn't Lua: its `health` is the game's own, too.
	 */
	public static function tween(owner:Dynamic, object:Dynamic, values:Dynamic, duration:Float, ?options:TweenOptions, ?say:String->Void):FlxTween
	{
		@:privateAccess
		{
			var made:LuaVarTween = new LuaVarTween(options, FlxTween.globalManager);
			made.owner = owner;
			made.say = say;
			made.tween(object, values, duration);
			return FlxTween.globalManager.add(made);
		}
	}

	/**
	 * Like `FlxTween.color`.
	 */
	public static function color(object:Dynamic, duration:Float, from:FlxColor, to:FlxColor, ?options:TweenOptions):FlxTween
	{
		@:privateAccess
		{
			var made:LuaColorTween = new LuaColorTween(options, FlxTween.globalManager);
			made.tween(duration, from, to, Std.downcast(object, FlxSprite));
			return FlxTween.globalManager.add(made);
		}
	}

	/**
	 * If that object was destroyed. A point of one goes back to be used by others, which would be moved instead.
	 */
	public static function isGone(object:Dynamic):Bool
	{
		if(Std.isOfType(object, FlxSprite)) return (object:FlxSprite).scale == null;
		if(Std.isOfType(object, FlxCamera)) return (object:FlxCamera).flashSprite == null;
		if(Std.isOfType(object, FlxBasePoint)) return @:privateAccess (object:FlxBasePoint)._inPool;
		return false;
	}
}

private class LuaVarTween extends VarTween
{
	public var owner:Dynamic;
	public var say:String->Void;

	override function initializeVars():Void
	{
		for (fieldPath in Reflect.fields(_properties))
		{
			var target:Dynamic = _object;
			var path:Array<String> = fieldPath.split('.');
			var field:String = path.pop();
			for (component in path)
			{
				target = Reflect.getProperty(target, component);
				if(target == null || !Reflect.isObject(target))
				{
					target = null;
					break;
				}
			}
			if(target == null)
			{
				report(fieldPath);
				continue;
			}
			// (the health as scripts see it: Boyfriend's, see LuaUtils.flipsHealth())
			if(field == 'health' && target == PlayState.instance && say == null) target = new ScriptHealth();
			_propertyInfos.push({object: target, field: field, startValue: Math.NaN, range: Reflect.field(_properties, fieldPath)});
		}
		keepGoing();
	}

	override function setStartValues():Void
	{
		for (info in _propertyInfos.copy())
		{
			var value:Dynamic = Reflect.getProperty(info.object, info.field);
			if(!Std.isOfType(value, Float) && !Std.isOfType(value, Bool))
			{
				report(info.field);
				_propertyInfos.remove(info);
				continue;
			}
			var start:Float = value;
			if(Math.isNaN(start)) start = 0;
			info.startValue = start;
			info.range = info.range - start;
		}
		keepGoing();
	}

	override function update(elapsed:Float):Void
	{
		if(_propertyInfos != null && (LuaTween.isGone(owner) || LuaTween.isGone(_object)))
		{
			owner = null;
			_object = null;
			_propertyInfos = [];
			keepGoing();
		}
		super.update(elapsed);
	}

	override public function destroy():Void
	{
		super.destroy();
		owner = null;
		say = null;
	}

	// (with nothing to move it only counts the time)
	function keepGoing():Void
	{
		if(_propertyInfos.length < 1) _propertyInfos.push({object: {value: 0.0}, field: 'value', startValue: 0, range: 0});
	}

	function report(field:String):Void
	{
		var message:String = 'Tween: the object has no number called "$field"';
		if(say != null) say(message);
		else FunkinLua.luaTrace(message, false, false, FlxColor.RED);
	}
}

private class LuaColorTween extends ColorTween
{
	override function update(elapsed:Float):Void
	{
		if(sprite != null && LuaTween.isGone(sprite)) @:bypassAccessor sprite = null;
		super.update(elapsed);
	}
}

private class ScriptHealth
{
	public var health(get, set):Float;
	public function new() {}
	function get_health():Float return LuaUtils.getVarInArray(PlayState.instance, 'health');
	function set_health(value:Float):Float return LuaUtils.setVarInArray(PlayState.instance, 'health', value);
}
