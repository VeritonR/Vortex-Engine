package funkin.graphics;

import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFrame;
import flixel.math.FlxMatrix;
import flxanimate.animate.FlxElement;
import flxanimate.animate.FlxKeyFrame;
import flxanimate.animate.FlxLayer;
import flxanimate.animate.FlxSymbol;
import flxanimate.animate.FlxTimeline;
import flxanimate.PsychFlxAnimate;
import openfl.display.BitmapData;
import openfl.geom.Rectangle;

/** A script can keep the original timeline and install a new one on the same symbol. */
@:keep
class ScriptSymbol
{
	public var source(default, null):FlxSymbol;
	public var name(get, never):String;
	function get_name():String return source.name;
	public var timeline(default, set):ScriptTimeline;

	var atlas:PsychFlxAnimate;

	public function new(atlas:PsychFlxAnimate, symbol:FlxSymbol)
	{
		source = symbol;
		this.atlas = atlas;
		var existing = Std.downcast(symbol.timeline, ScriptTimeline);
		@:bypassAccessor timeline = existing != null ? existing : new ScriptTimeline(symbol.timeline, atlas, symbol.name);
	}

	function set_timeline(value:ScriptTimeline):ScriptTimeline
	{
		if(value == null) return timeline;
		if(atlas != null)
		{
			if(value.parent != null && value.parent != atlas) atlas.borrowSymbols(value.parent);
			atlas.symbolsChanged();
		}
		@:privateAccess value._parent = source;
		@:privateAccess source.timeline = value;
		return timeline = value;
	}
}

/** Layers and frames stay native so edits are seen by the atlas renderer. */
@:keep
class ScriptTimeline extends FlxTimeline
{
	// What the atlas of a timeline is kept as, for what's on it to be measured (see `atlasOf()`)
	static inline var ATLAS:String = 'vortex atlas';

	public var parent:PsychFlxAnimate;
	public var name:String;
	public var frameCount:Int;
	public var currentFrame:Int = 0;
	public var layers(get, never):Array<FlxLayer>;
	function get_layers():Array<FlxLayer> return getList();
	public var _bounds(get, set):Rectangle;
	var bounds:Rectangle;
	function get__bounds():Rectangle return bounds != null ? bounds : getWholeBounds(false);
	function set__bounds(value:Rectangle):Rectangle return bounds = value;

	public function new(?source:FlxTimeline, ?parent:PsychFlxAnimate, ?name:String)
	{
		super();
		this.parent = parent;
		this.name = name;
		// A view of an existing timeline must not reparent or duplicate its layers.
		if(source != null)
		{
			@:privateAccess _layers = source.getList();
			#if HSCRIPT_ALLOWED
			if(parent != null) hxc.HxcRuntime.setExtra(source, ATLAS, parent);
			#end
		}
		frameCount = totalFrames;
	}

	/** The atlas something on a frame is of. Null if no script asked for its symbol. */
	public static function atlasOf(element:FlxElement):PsychFlxAnimate
	{
		var frame:FlxKeyFrame = (element != null) ? @:privateAccess element._parent : null;
		var layer:FlxLayer = (frame != null) ? @:privateAccess frame._parent : null;
		var timeline:FlxTimeline = (layer != null) ? @:privateAccess layer._parent : null;
		if(timeline == null) return null;
		var own:ScriptTimeline = Std.downcast(timeline, ScriptTimeline);
		if(own != null) return own.parent;
		#if HSCRIPT_ALLOWED
		return hxc.HxcRuntime.getExtra(timeline, ATLAS);
		#else
		return null;
		#end
	}

	public function getLayer(which:Dynamic):FlxLayer
	{
		if(which == null) return null;
		if(Std.isOfType(which, Int)) return layers[which];
		return get(Std.string(which));
	}

	public function getWholeBounds(ignoreInvisible:Bool = false, ?result:Rectangle):Rectangle
	{
		if(result == null) result = new Rectangle();
		if(parent == null || parent.anim == null) return result;
		var box = [Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY];
		var identity = new FlxMatrix();
		for (i in 0...frameCount) for (layer in layers)
			if(layer.visible && !layer.type.match(Clipper)) @:privateAccess parent.addLayerBounds(layer, i, identity, box, 0);
		if(box[0] <= box[2] && box[1] <= box[3]) result.setTo(box[0], box[1], box[2] - box[0], box[3] - box[1]);
		return bounds = result;
	}

	public function draw(target:ScriptRenderTexture, matrix:FlxMatrix, ?color:openfl.geom.ColorTransform, ?blend:Dynamic,
			antialiasing:Bool = true, ?shader:Dynamic):Void
	{
		if(parent != null && target != null) target.drawTimeline(parent, this, currentFrame, matrix, color, antialiasing);
	}
}

@:keep
class ScriptLayer extends FlxLayer
{
	public var frames(get, never):Array<FlxKeyFrame>;
	function get_frames():Array<FlxKeyFrame> return @:privateAccess _keyframes;
	public var frameIndices:Array<Int> = [];
	public var owner:ScriptTimeline;
	public function new(timeline:ScriptTimeline, ?name:String)
	{
		super(name);
		owner = timeline;
		@:privateAccess _parent = timeline;
	}
	public function getFrameAtIndex(index:Int):FlxKeyFrame
		return index >= 0 && index < frameIndices.length ? frames[frameIndices[index]] : get(index);
}

@:keep
class ScriptFrame extends FlxKeyFrame
{
	public var elements(get, never):Array<FlxElement>;
	function get_elements():Array<FlxElement> return getList();
	public function new(layer:ScriptLayer, index:Int = 0, duration:Int = 1)
	{
		super(index, duration);
		@:privateAccess _parent = layer;
	}
}

/** One lookup slot per instance, even when the frame changes on every beat. */
@:keep
@:access(flxanimate.animate.FlxKeyFrame)
@:access(flixel.graphics.frames.FlxFramesCollection)
class ScriptAtlasInstance extends FlxElement
{
	static var nextId:Int = 0;
	var slot:String;
	var atlas:PsychFlxAnimate;
	public var frame(default, set):FlxFrame;
	public function new()
	{
		super();
		slot = 'vortex instance ' + nextId++;
	}
	function set_frame(value:FlxFrame):FlxFrame
	{
		if(atlas == null)
		{
			var layer:ScriptLayer = @:privateAccess _parent != null ? Std.downcast(_parent._parent, ScriptLayer) : null;
			if(layer != null) atlas = layer.owner.parent;
		}
		if(atlas != null && atlas.frames != null)
		{
			if(value != null) atlas.frames.framesByName.set(slot, value);
			else atlas.frames.framesByName.remove(slot);
			bitmap = value != null ? slot : null;
		}
		return frame = value;
	}
	override public function destroy():Void
	{
		if(atlas != null && atlas.frames != null && atlas.frames.framesByName != null) atlas.frames.framesByName.remove(slot);
		atlas = null;
		@:bypassAccessor frame = null;
		super.destroy();
	}
}

/** Offscreen bitmap capture for scripts that bake atlas frames once and replay them later. */
@:keep
class ScriptRenderTexture
{
	public var graphic:FlxGraphic;
	public var _bitmaps:Map<Int, BitmapData> = [];
	public var _currentBitmap:BitmapData;
	var width:Int;
	var height:Int;

	public function new(width:Int, height:Int) init(width, height);
	public function init(width:Int, height:Int):Void
	{
		if(width < 1 || height < 1 || width > 8192 || height > 8192 || width * height > 16777216)
			throw 'Invalid render texture size ' + width + 'x' + height;
		this.width = width;
		this.height = height;
		_currentBitmap = null;
		graphic = null;
	}

	public function drawToCamera(callback:Dynamic):Void
	{
		if(_currentBitmap == null) _currentBitmap = new BitmapData(width, height, true, 0);
		callback(this, new FlxMatrix());
	}

	public function drawTimeline(atlas:PsychFlxAnimate, timeline:FlxTimeline, index:Int, transform:FlxMatrix,
			color:openfl.geom.ColorTransform, smooth:Bool, depth:Int = 0):Void
	{
		if(depth > 30 || _currentBitmap == null) return;
		var layers = timeline.getList();
		for (i in 0...layers.length)
		{
			var layer = layers[layers.length - 1 - i];
			if(!layer.visible || layer.type.match(Clipper)) continue;
			var key = layer.get(index);
			if(key == null) continue;
			for (item in key.getList())
			{
				if(!item.visible) continue;
				var m = new FlxMatrix();
				m.copyFrom(item.matrix);
				m.concat(transform);
				if(item.bitmap != null)
				{
					var part = atlas.frames.getByName(item.bitmap);
					if(part == null || part.parent == null || part.parent.bitmap == null) continue;
					// Adobe sheets can store the tile's position in sourceSize. Allocate
					// the upright tile explicitly, or paint() crops it at that position.
					var rotated = part.angle != flixel.graphics.frames.FlxFrame.FlxFrameAngle.ANGLE_0;
					var w = Std.int(rotated ? part.frame.height : part.frame.width);
					var h = Std.int(rotated ? part.frame.width : part.frame.height);
					if(w < 1 || h < 1) continue;
					var pixels = paint(part, new BitmapData(w, h, true, 0));
					_currentBitmap.draw(pixels, m, color, null, null, smooth);
					pixels.dispose();
				}
				else if(item.symbol != null)
				{
					var child = atlas.anim.symbolDictionary.get(item.symbol.name);
					if(child == null || child.length == 0) continue;
					var first = item.symbol.firstFrame;
					var next = first + index - key.index;
					var at = switch(item.symbol.loop)
					{
						case SingleFrame: first;
						case PlayOnce: Std.int(Math.min(next, child.length - 1));
						default: next % child.length;
					}
					drawTimeline(atlas, child.timeline, at, m, color, smooth, depth + 1);
				}
			}
		}
	}

	static function paint(part:FlxFrame, onto:BitmapData):BitmapData
	{
		try { part.paint(onto); }
		catch(e:Dynamic) {}
		return onto;
	}

	public function render():Void
	{
		if(_currentBitmap == null) _currentBitmap = new BitmapData(width, height, true, 0);
		_bitmaps.set(0, _currentBitmap);
		graphic = FlxGraphic.fromBitmapData(_currentBitmap, false, null, false);
	}
}
