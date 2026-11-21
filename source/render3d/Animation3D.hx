package render3d;

import lime.utils.Float32Array;
import render3d.Math3D;

/**
 * What an animation changes on one node: its position, rotation, scale or morph weights, at times (seconds).
 */
class AnimationChannel3D
{
	public static inline var TRANSLATION:Int = 0;
	public static inline var ROTATION:Int = 1;
	public static inline var SCALE:Int = 2;
	public static inline var WEIGHTS:Int = 3;

	public static inline var LINEAR:Int = 0;
	public static inline var STEP:Int = 1;
	public static inline var CUBIC:Int = 2;

	/** The node, by its index in the model (`Model3D.nodes`). */
	public var node:Int;
	public var path:Int;
	public var interpolation:Int = LINEAR;
	public var times:Float32Array;
	/** For each time, `width` values (3 for positions and scales, 4 for rotations, one per morph target); 3 times that for CUBIC. */
	public var values:Float32Array;
	public var width:Int;

	public function new(node:Int, path:Int, times:Float32Array, values:Float32Array, width:Int, interpolation:Int)
	{
		this.node = node;
		this.path = path;
		this.times = times;
		this.values = values;
		this.width = width;
		this.interpolation = interpolation;
	}

	var lastKey:Int = 0;

	/**
	 * The values at that time, in `out`.
	 */
	public function sample(time:Float, out:Array<Float>):Void
	{
		var count:Int = times.length;
		if(count == 0) return;
		var stride:Int = (interpolation == CUBIC) ? width * 3 : width;
		var middle:Int = (interpolation == CUBIC) ? width : 0;
		if(count == 1 || time <= times[0])
		{
			for (i in 0...width) out[i] = values[middle + i];
			return;
		}
		if(time >= times[count - 1])
		{
			for (i in 0...width) out[i] = values[(count - 1) * stride + middle + i];
			return;
		}

		// (most frames go forward a little from the last key found)
		var key:Int = lastKey;
		if(key >= count - 1 || times[key] > time) key = 0;
		while(key < count - 2 && times[key + 1] <= time) key++;
		lastKey = key;

		var t0:Float = times[key], t1:Float = times[key + 1];
		var span:Float = t1 - t0;
		var t:Float = (span > 0) ? (time - t0) / span : 0;
		var a:Int = key * stride, b:Int = (key + 1) * stride;

		switch(interpolation)
		{
			case STEP:
				for (i in 0...width) out[i] = values[a + i];
			case CUBIC:
				// (glTF's: in-tangent, value, out-tangent for each key)
				var t2:Float = t * t, t3:Float = t2 * t;
				var h00:Float = 2 * t3 - 3 * t2 + 1, h10:Float = t3 - 2 * t2 + t;
				var h01:Float = -2 * t3 + 3 * t2, h11:Float = t3 - t2;
				for (i in 0...width)
				{
					var p0:Float = values[a + width + i];
					var m0:Float = values[a + width * 2 + i] * span;
					var p1:Float = values[b + width + i];
					var m1:Float = values[b + i] * span;
					out[i] = h00 * p0 + h10 * m0 + h01 * p1 + h11 * m1;
				}
				if(path == ROTATION) normalize4(out);
			default:
				if(path == ROTATION)
				{
					qa.set(values[a], values[a + 1], values[a + 2], values[a + 3]);
					qb.set(values[b], values[b + 1], values[b + 2], values[b + 3]);
					qa.slerp(qa, qb, t);
					out[0] = qa.x; out[1] = qa.y; out[2] = qa.z; out[3] = qa.w;
				}
				else for (i in 0...width) out[i] = values[a + i] + (values[b + i] - values[a + i]) * t;
		}
	}

	static var qa:Quat = new Quat();
	static var qb:Quat = new Quat();

	static function normalize4(v:Array<Float>):Void
	{
		var len:Float = Math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2] + v[3] * v[3]);
		if(len > 0) for (i in 0...4) v[i] /= len;
	}
}

/**
 * An animation of a model ("Walk", "Idle"...): its channels and how long it is.
 */
class AnimationClip3D
{
	public var name:String;
	public var duration:Float = 0;
	public var channels:Array<AnimationChannel3D> = [];

	public function new(name:String)
	{
		this.name = name;
	}

	public function addChannel(channel:AnimationChannel3D):Void
	{
		channels.push(channel);
		if(channel.times.length > 0 && channel.times[channel.times.length - 1] > duration) duration = channel.times[channel.times.length - 1];
	}
}

/**
 * An animation being played: where it is, how fast, and how much of it shows.
 */
class AnimationState3D
{
	public var clip:AnimationClip3D;
	public var time:Float = 0;
	public var speed:Float = 1;
	public var loop:Bool = true;
	public var weight:Float = 1;
	public var finished:Bool = false;
	/** For a layer: the nodes it moves (by name), null for all of them. */
	public var mask:Map<String, Bool> = null;

	public function new(clip:AnimationClip3D)
	{
		this.clip = clip;
	}
}

/**
 * Plays a model's animations: one at a time on its base (`play()`, going from one to the next over `fade` seconds), and layers on
 * top of it (`playLayer()`), each with its weight and, if given, only on some of the bones (the arms waving while the legs walk).
 */
class Animator3D
{
	public var model(default, null):Model3D;

	/** The one playing on the base, null when none. */
	public var current(default, null):AnimationState3D = null;
	public var paused:Bool = false;
	/** How fast everything plays (multiplies each animation's own speed). */
	public var timeScale:Float = 1;

	/** Called with the animation's name when one that doesn't loop ends, and when one that loops goes around. */
	public var onFinish:String->Void = null;
	public var onLoop:String->Void = null;

	var fadingOut:Array<AnimationState3D> = [];
	var fadeDuration:Float = 0;
	var fadeTime:Float = 0;
	var layers:Map<String, AnimationState3D> = [];
	var layerOrder:Array<String> = [];

	public function new(model:Model3D)
	{
		this.model = model;
	}

	public var name(get, never):String;
	function get_name():String return (current != null) ? current.clip.name : null;

	public var time(get, set):Float;
	function get_time():Float return (current != null) ? current.time : 0;
	function set_time(v:Float):Float
	{
		if(current != null) current.time = v;
		return v;
	}

	public var finished(get, never):Bool;
	function get_finished():Bool return current == null || current.finished;

	/**
	 * Plays an animation on the base. `fade` seconds go from the one before to this one; `force` starts it again if it's playing.
	 * False when the model has no animation by that name.
	 */
	public function play(name:String, loop:Bool = true, fade:Float = 0.2, speed:Float = 1, force:Bool = false, startTime:Float = 0):Bool
	{
		var clip:AnimationClip3D = model.getAnimation(name);
		if(clip == null) return false;
		if(current != null && current.clip == clip && !force && !current.finished)
		{
			current.loop = loop;
			current.speed = speed;
			return true;
		}
		if(current != null && fade > 0)
		{
			current.weight = 1;
			fadingOut.push(current);
		}
		else fadingOut = [];
		current = new AnimationState3D(clip);
		current.loop = loop;
		current.speed = speed;
		current.time = startTime;
		fadeDuration = Math.max(0, fade);
		fadeTime = 0;
		paused = false;
		return true;
	}

	/**
	 * Stops the base's animation; the model goes back to how it's made (its rest pose) unless `keepPose`.
	 */
	public function stop(keepPose:Bool = false):Void
	{
		current = null;
		fadingOut = [];
		if(!keepPose) model.resetPose();
	}

	/**
	 * An animation on a layer of its own over the base, with that weight (0 to 1). `bones` limits it to those nodes and the ones
	 * under them (by name), null for the whole model.
	 */
	public function playLayer(layer:String, name:String, weight:Float = 1, loop:Bool = true, speed:Float = 1, ?bones:Array<String>):Bool
	{
		var clip:AnimationClip3D = model.getAnimation(name);
		if(clip == null) return false;
		var state:AnimationState3D = new AnimationState3D(clip);
		state.weight = weight;
		state.loop = loop;
		state.speed = speed;
		if(bones != null && bones.length > 0)
		{
			state.mask = [];
			for (bone in bones)
			{
				var node:Node3D = model.getNode(bone);
				if(node != null) node.forEach(function(n) state.mask.set(n.name, true));
			}
		}
		layers.set(layer, state);
		if(!layerOrder.contains(layer)) layerOrder.push(layer);
		return true;
	}

	public function setLayerWeight(layer:String, weight:Float):Void
	{
		var state:AnimationState3D = layers.get(layer);
		if(state != null) state.weight = weight;
	}

	public function stopLayer(layer:String):Void
	{
		layers.remove(layer);
		layerOrder.remove(layer);
	}

	public function hasLayer(layer:String):Bool return layers.exists(layer);

	// ------------------------------------------------------------------------------------------

	public function update(elapsed:Float):Void
	{
		if(current == null && layerOrder.length == 0) return;
		var step:Float = paused ? 0 : elapsed * timeScale;

		if(current != null) advance(current, step, true);
		for (state in fadingOut) advance(state, step, false);
		for (layer in layerOrder)
		{
			var state:AnimationState3D = layers.get(layer);
			if(state != null) advance(state, step, false);
		}

		var blend:Float = 1;
		if(fadeDuration > 0 && fadingOut.length > 0)
		{
			fadeTime += step;
			blend = Math.min(1, fadeTime / fadeDuration);
			if(blend >= 1) fadingOut = [];
		}
		else fadingOut = [];

		model.resetAnimatedNodes();
		var first:Bool = true;
		for (state in fadingOut)
		{
			apply(state, 1);
			first = false;
		}
		if(current != null) apply(current, first ? 1 : blend);
		for (layer in layerOrder)
		{
			var state:AnimationState3D = layers.get(layer);
			if(state != null && state.weight > 0) apply(state, Math.min(1, state.weight));
		}
	}

	function advance(state:AnimationState3D, step:Float, isBase:Bool):Void
	{
		if(state.finished) return;
		state.time += step * state.speed;
		var duration:Float = state.clip.duration;
		if(duration <= 0) return;
		if(state.time >= duration || state.time < 0)
		{
			if(state.loop)
			{
				state.time = state.time % duration;
				if(state.time < 0) state.time += duration;
				if(isBase && onLoop != null) onLoop(state.clip.name);
			}
			else
			{
				state.time = (state.time < 0) ? 0 : duration;
				state.finished = true;
				if(isBase && onFinish != null) onFinish(state.clip.name);
			}
		}
	}

	static var sampled:Array<Float> = [for (i in 0...64) 0];
	static var blended:Quat = new Quat();

	function apply(state:AnimationState3D, weight:Float):Void
	{
		if(weight <= 0) return;
		for (channel in state.clip.channels)
		{
			var node:Node3D = model.nodes[channel.node];
			if(node == null) continue;
			if(state.mask != null && !state.mask.exists(node.name)) continue;
			if(channel.width > sampled.length) sampled = [for (i in 0...channel.width) 0];
			channel.sample(state.time, sampled);
			switch(channel.path)
			{
				case AnimationChannel3D.TRANSLATION:
					node.x += (sampled[0] - node.x) * weight;
					node.y += (sampled[1] - node.y) * weight;
					node.z += (sampled[2] - node.z) * weight;
				case AnimationChannel3D.ROTATION:
					if(weight >= 1) node.rotation.set(sampled[0], sampled[1], sampled[2], sampled[3]);
					else
					{
						blended.set(sampled[0], sampled[1], sampled[2], sampled[3]);
						node.rotation.slerp(node.rotation, blended, weight);
					}
				case AnimationChannel3D.SCALE:
					node.scaleX += (sampled[0] - node.scaleX) * weight;
					node.scaleY += (sampled[1] - node.scaleY) * weight;
					node.scaleZ += (sampled[2] - node.scaleZ) * weight;
				case AnimationChannel3D.WEIGHTS:
					if(node.morphWeights == null) node.morphWeights = [for (i in 0...channel.width) 0];
					for (i in 0...channel.width)
					{
						var old:Float = (i < node.morphWeights.length) ? node.morphWeights[i] : 0;
						node.morphWeights[i] = old + (sampled[i] - old) * weight;
					}
			}
		}
	}
}
