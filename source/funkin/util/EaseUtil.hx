package funkin.util;

/**
 * V-Slice's extra easing functions, for the scripts that use them (0.9's, which added the ones with a base ease, `backOut` and `bezier`).
 */
class EaseUtil
{
	/**
	 * An ease that goes in steps instead of smoothly, like the fades of the pixel stages. Over another ease when it's given.
	 */
	public static function stepped(steps:Int, ?ease:Float->Float):Float->Float
	{
		if(ease == null) ease = (t:Float) -> t;
		return function(t:Float):Float return Math.floor(ease(t) * steps) / steps;
	}

	/**
	 * `stepped()` with a step for each frame of a framerate, over a duration in seconds.
	 */
	public static function steppedFPS(duration:Float, fps:Int, ?ease:Float->Float):Float->Float
	{
		return stepped(Math.round(duration * fps), ease);
	}

	/**
	 * Steps in time instead of in value: the ease is followed as if it was only updated `fps` times a second.
	 */
	public static function steppedTime(duration:Float, fps:Float, ?ease:Float->Float):Float->Float
	{
		if(ease == null) ease = (t:Float) -> t;
		var steps:Float = Math.max(1, Math.round(duration * fps));
		return (t:Float) -> ease(Math.floor(t * steps) / steps);
	}

	public static function backOut(overshoot:Float = 1.70158):Float->Float
	{
		return (t:Float) -> MathUtil.easeOutBack(t, overshoot);
	}

	public static function backInOut(overshoot:Float = 1.70158):Float->Float
	{
		return (t:Float) ->
		{
			if(t <= 0.0) return 0.0;
			if(t >= 1.0) return 1.0;
			return t < 0.5 ? MathUtil.easeInBack(t * 2, overshoot) / 2 : 0.5 + MathUtil.easeOutBack(t * 2 - 1, overshoot) / 2;
		};
	}

	/**
	 * A cubic bezier ease, like CSS's `cubic-bezier(x1, y1, x2, y2)`.
	 */
	public static function bezier(x1:Float, y1:Float, x2:Float, y2:Float):Float->Float
	{
		return (t:Float) ->
		{
			if(t <= 0.0) return 0.0;
			if(t >= 1.0) return 1.0;
			return BezierUtil.calcCubicBezierY(BezierUtil.solveCubicBezierX(t, x1, x2), y1, y2);
		}
	}
}
