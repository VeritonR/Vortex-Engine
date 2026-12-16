package funkin.effects;

// (V-Slice's own imports, from its funkin/import.hx: this file is V-Slice's)
#if !macro
import funkin.util.Constants;
import funkin.Assets;
import funkin.Paths;
import funkin.Preferences;
import flixel.FlxG;
import haxe.ds.Option;

using Lambda;
using StringTools;
using thx.Arrays;
using funkin.util.tools.ArraySortTools;
using funkin.util.tools.ArrayTools;
using funkin.util.tools.FloatTools;
using funkin.util.tools.Int64Tools;
using funkin.util.tools.IntTools;
using funkin.util.tools.IteratorTools;
using funkin.util.tools.MapTools;
using funkin.util.tools.SongEventDataArrayTools;
using funkin.util.tools.SongNoteDataArrayTools;
using funkin.util.tools.StringTools;
using funkin.util.AnsiUtil;
#end

import flixel.FlxObject;
import flixel.util.FlxDestroyUtil.IFlxDestroyable;
import flixel.util.FlxPool;
import flixel.util.FlxTimer;
import flixel.math.FlxPoint;
import flixel.util.FlxAxes;
import flixel.tweens.FlxEase.EaseFunction;
import flixel.math.FlxMath;

/**
 * pretty much a copy of FlxFlicker geared towards making sprites
 * shake around at a set interval and slow down over time.
 */
class IntervalShake implements IFlxDestroyable
{
  static var _pool:FlxPool<IntervalShake> = new FlxPool<IntervalShake>(IntervalShake.new);

  /**
   * Internal map for looking up which objects are currently shaking and getting their shake data.
   */
  // (what shakes is anything with an x, a y and a width: a sprite, or the whole stage, which V-Slice's scripts shake and which here
  // isn't a sprite but moves what's on it like V-Slice's group, see Stage.x)
  static var _boundObjects:haxe.ds.ObjectMap<Dynamic, IntervalShake> = new haxe.ds.ObjectMap<Dynamic, IntervalShake>();

  /**
   * An effect that shakes the sprite on a set interval and a starting intensity that goes down over time.
   *
   * @param   Object               The object to shake.
   * @param   Duration             How long to shake for (in seconds). `0` means "forever".
   * @param   Interval             In what interval to update the shake position. Set to `FlxG.elapsed` if `<= 0`!
   * @param   StartIntensity       The starting intensity of the shake.
   * @param   EndIntensity         The ending intensity of the shake.
   * @param   Ease                 Control the easing of the intensity over the shake.
   * @param   CompletionCallback   Callback on shake completion
   * @param   ProgressCallback     Callback on each shake interval
   * @return The `IntervalShake` object. `IntervalShake`s are pooled internally, so beware of storing references.
   */
  public static function shake(Object:Dynamic, Duration:Float = 1, Interval:Float = 0.04, StartIntensity:Float = 0, EndIntensity:Float = 0,
      Ease:EaseFunction, ?CompletionCallback:IntervalShake->Void, ?ProgressCallback:IntervalShake->Void):IntervalShake
  {
    if (isShaking(Object))
    {
      // if (ForceRestart)
      // {
      //   stopShaking(Object);
      // }
      // else
      // {
      // Ignore this call if object is already flickering.
      return _boundObjects.get(Object);
      // }
    }

    if (Interval <= 0)
    {
      Interval = FlxG.elapsed;
    }

    var shake:IntervalShake = _pool.get();
    shake.start(Object, Duration, Interval, StartIntensity, EndIntensity, Ease, CompletionCallback, ProgressCallback);
    _boundObjects.set(Object, shake);
    return shake;
  }

  /**
   * Returns whether the object is shaking or not.
   *
   * @param   Object The object to test.
   */
  public static function isShaking(Object:Dynamic):Bool
  {
    return Object != null && _boundObjects.exists(Object);
  }

  /**
   * Stops shaking the object.
   *
   * @param   Object The object to stop shaking.
   */
  public static function stopShaking(Object:Dynamic):Void
  {
    var boundShake:IntervalShake = (Object != null) ? _boundObjects.get(Object) : null;
    if (boundShake != null)
    {
      boundShake.stop();
    }
  }

  /**
   * The shaking object.
   */
  public var object(default, null):Dynamic;

  /**
   * The shaking timer. You can check how many seconds has passed since shaking started etc.
   */
  public var timer(default, null):FlxTimer;

  /**
   * The starting intensity of the shake.
   */
  public var startIntensity(default, null):Float;

  /**
   * The ending intensity of the shake.
   */
  public var endIntensity(default, null):Float;

  /**
   * How long to shake for (in seconds). `0` means "forever".
   */
  public var duration(default, null):Float;

  /**
   * The interval of the shake.
   */
  public var interval(default, null):Float;

  /**
   * Defines on what axes to `shake()`. Default value is `XY` / both.
   */
  public var axes(default, null):FlxAxes;

  /**
   * Defines the initial position of the object at the beginning of the shake effect.
   */
  public var initialOffset(default, null):FlxPoint;

  /**
   * The callback that will be triggered after the shake has completed.
   */
  public var completionCallback(default, null):IntervalShake->Void;

  /**
   * The callback that will be triggered every time the object shakes.
   */
  public var progressCallback(default, null):IntervalShake->Void;

  /**
   * The easing of the intensity over the shake.
   */
  public var ease(default, null):EaseFunction;

  /**
   * Nullifies the references to prepare object for reuse and avoid memory leaks.
   */
  public function destroy():Void
  {
    object = null;
    timer = null;
    ease = null;
    completionCallback = null;
    progressCallback = null;
  }

  /**
   * Starts shaking behavior.
   */
  function start(Object:Dynamic, Duration:Float = 1, Interval:Float = 0.04, StartIntensity:Float = 0, EndIntensity:Float = 0, Ease:EaseFunction,
      ?CompletionCallback:IntervalShake->Void, ?ProgressCallback:IntervalShake->Void):Void
  {
    object = Object;
    duration = Duration;
    interval = Interval;
    completionCallback = CompletionCallback;
    startIntensity = StartIntensity;
    endIntensity = EndIntensity;
    initialOffset = new FlxPoint(read(Object, 'x'), read(Object, 'y'));
    ease = Ease;
    axes = FlxAxes.XY;
    _secondsSinceStart = 0;
    timer = new FlxTimer().start(interval, shakeProgress, Std.int(duration / interval));
  }

  /**
   * Prematurely ends shaking.
   */
  public function stop():Void
  {
    timer.cancel();
    // object.visible = true;
    place(initialOffset.x, initialOffset.y);
    release();
  }

  /**
   * Unbinds the object from shaking and releases it into pool for reuse.
   */
  function release():Void
  {
    _boundObjects.remove(object);
    _pool.put(this);
  }

  // (through its accessors: a group's or the stage's x moves what's on it, which a plain field set skips)
  static function read(object:Dynamic, field:String):Float
  {
    var value:Dynamic = Reflect.getProperty(object, field);
    return (value == null) ? 0 : value;
  }

  static inline function write(object:Dynamic, field:String, value:Float):Void
    Reflect.setProperty(object, field, value);

  function place(x:Float, y:Float):Void
  {
    write(object, 'x', x);
    write(object, 'y', y);
  }

  public var _secondsSinceStart(default, null):Float = 0;
  public var scale(default, null):Float = 0;

  /**
   * Just a helper function for shake() to update object's position.
   */
  function shakeProgress(timer:FlxTimer):Void
  {
    _secondsSinceStart += interval;
    scale = _secondsSinceStart / duration;
    if (ease != null)
    {
      scale = 1 - ease(scale);
      // trace(scale);
    }

    var curIntensity:Float = 0;
    curIntensity = FlxMath.lerp(endIntensity, startIntensity, scale);

    var width:Float = read(object, 'width');
    if (axes.x) write(object, 'x', initialOffset.x + FlxG.random.float((-curIntensity) * width, (curIntensity) * width));
    if (axes.y) write(object, 'y', initialOffset.y + FlxG.random.float((-curIntensity) * width, (curIntensity) * width));

    // object.visible = !object.visible;

    if (progressCallback != null) progressCallback(this);

    if (timer.loops > 0 && timer.loopsLeft == 0)
    {
      place(initialOffset.x, initialOffset.y);
      if (completionCallback != null)
      {
        completionCallback(this);
      }

      if (this.timer == timer) release();
    }
  }

  /**
   * Internal constructor. Use static methods.
   */
  @:keep
  function new()
  {
  }
}
