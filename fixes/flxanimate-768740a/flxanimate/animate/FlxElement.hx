package flxanimate.animate;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.math.FlxMath;
import flixel.util.FlxDestroyUtil.IFlxDestroyable;
import flixel.FlxObject;
import flxanimate.geom.FlxMatrix3D;
import flixel.math.FlxPoint;
import flxanimate.data.AnimationData;
import flixel.math.FlxMatrix;
import openfl.geom.ColorTransform;
import flixel.util.FlxDestroyUtil;

@:access(flxanimate.animate.SymbolParameters)
class FlxElement extends FlxObject implements IFlxDestroyable
{
	@:allow(flxanimate.animate.FlxKeyFrame)
	var _parent:FlxKeyFrame;
	/**
	 * All the other parameters that are exclusive to the symbol (instance, type, symbol name, etc.)
	 */
	public var symbol(default, null):SymbolParameters = null;
	/**
	 * The name of the bitmap itself.
	 */
	public var bitmap(default, set):String;
	/**
	 * The matrix that the symbol or bitmap has.
	 * **WARNING** The positions here are constant, so if you use `x` or `y`, this will concatenate to the matrix,
	 * not replace it!
	 */
	public var matrix(default, set):FlxMatrix;

	// VORTEX ENGINE: what the element is drawn with, made the first time it's drawn. An atlas has an element for each thing on each of its
	// keyframes (V-Slice's LE SSERAFIM characters have 14 thousand), most never drawn, and they all had these: the garbage collector
	// goes through every object there is each time it runs, and stops the game for it (115 ms on that song, every 10 seconds)
	@:allow(flxanimate.FlxAnimate)
	var _matrix(get, null):FlxMatrix;
	var _matrixMade:FlxMatrix = null;
	function get__matrix():FlxMatrix
	{
		if (_matrixMade == null) _matrixMade = new FlxMatrix();
		return _matrixMade;
	}

	@:allow(flxanimate.FlxAnimate)
	var _color(get, null):ColorTransform;
	var _colorMade:ColorTransform = null;
	function get__color():ColorTransform
	{
		if (_colorMade == null) _colorMade = new ColorTransform();
		return _colorMade;
	}

	@:allow(flxanimate.FlxAnimate)
	var _scrollF:FlxPoint;



	/**
	 * Creates a new `FlxElement` instance.
	 * @param name the name of the element. `WARNING:` this name is dynamic, in other words, this name can used for the limb or the symbol!
	 * @param symbol the symbol settings, ignore this if you want to add a limb.
	 * @param matrix the matrix of the element.
	 */
	public function new(?bitmap:String = null, ?symbol:SymbolParameters = null, ?matrix:FlxMatrix = null)
	{
		super();
		this.bitmap = bitmap;
		this.symbol = symbol;
		if (symbol != null)
			symbol._parent = this;
		this.matrix = (matrix == null) ? new FlxMatrix() : matrix;

	}

	// VORTEX ENGINE: an element doesn't move by itself, it's placed by its matrix: none of the points `FlxObject` makes for that
	// (velocity, acceleration, drag, the last position...), which were six objects more on each of them (see `_matrix`)
	override function initVars():Void
	{
		flixelType = OBJECT;
		pixelPerfectPosition = FlxObject.defaultPixelPerfectPosition;
		// (the two `FlxObject` makes for its checks, which an element never runs, go back to their pools: the next element takes them)
		_point = FlxDestroyUtil.put(_point);
		_rect = FlxDestroyUtil.put(_rect);
	}

	// VORTEX ENGINE: the names of the atlas, one text for each name. Each element had its own copies of them, as they were read from
	// the file (the name of a symbol is on every keyframe that has it), and each is an object more for the garbage collector
	static var names:Map<String, String> = [];

	static function named(name:String):String
	{
		if (name == null) return null;
		var known:String = names.get(name);
		if (known != null) return known;
		names.set(name, name);
		return name;
	}

	override public function update(elapsed:Float):Void {}

	override public function toString()
	{
		return '{matrix: $matrix, bitmap: $bitmap}';
	}
	override public function destroy()
	{
		super.destroy();
		_parent = null;
		if (symbol != null)
			symbol.destroy();
		bitmap = null;
		matrix = null;
	}

	function set_bitmap(value:String)
	{
		if (value != bitmap && symbol != null && symbol.cacheAsBitmap)
			symbol._renderDirty = true;

		return bitmap = value;
	}
	function set_matrix(value:FlxMatrix)
	{
		(value == null) ? matrix.identity() : matrix = value;

		return value;
	}

	public function updateRender(elapsed:Float, curFrame:Int, dictionary:Map<String, FlxSymbol>, ?swfRender:Bool = false)
	{
		update(elapsed);

		if (symbol != null && dictionary.exists(symbol.name))
		{
			var length = dictionary[symbol.name].length;
			var curFF = curFrame + symbol.firstFrame;

			curFF = switch (symbol.loop)
			{
				case Loop: curFF % length;
				case PlayOnce: cast FlxMath.bound(curFF, 0, length - 1);
				default: symbol.firstFrame;
			}

			if (symbol.type == MovieClip)
				curFF = 0;


			symbol.update(curFF);
			@:privateAccess
			if (symbol._renderDirty && _parent != null && _parent._cacheAsBitmap)
			{
				// VORTEX ENGINE: one with filters or a blend mode of its own still has its picture to be made. Taken as done here, it was
				// never made, and a symbol with a filter inside of a layer with another one wasn't shown
				if (!symbol.cacheAsBitmap) symbol._renderDirty = false;
				_parent._renderDirty = true;
			}
			dictionary[symbol.name].updateRender(elapsed, curFF, dictionary, swfRender);
		}
	}
	// Adobe's object form has the same row-major order as its 16-value array.
	static final matrixFields = ['m00', 'm01', 'm02', 'm03', 'm10', 'm11', 'm12', 'm13',
		'm20', 'm21', 'm22', 'm23', 'm30', 'm31', 'm32', 'm33'];

	static function readObjectMatrix(matrix:Dynamic):Array<Float>
	{
		var fields = Reflect.fields(matrix);
		if (fields.length == matrixFields.length)
		{
			var values:Array<Float> = [];
			for (name in matrixFields)
			{
				var value:Dynamic = Reflect.field(matrix, name);
				if (value == null) break;
				values.push(value);
			}
			if (values.length == matrixFields.length) return values;
		}

		// Other exporters number their fields differently. Keep flxanimate's numeric ordering.
		fields.sort((a, b) -> Std.parseInt(a.substring(1)) - Std.parseInt(b.substring(1)));
		return [for (field in fields) Reflect.field(matrix, field)];
	}

	/**
	 * The filters of a symbol or a keyframe. The "Better Texture Atlas" exporter (what V-Slice's atlases are made with) writes them as a
	 * list, each with its name in it, and the library only knew the older format, one field for each: it saw no filter at all in the list.
	 * The values are used like V-Slice's flixel-animate does (`FilterJson.toBitmapFilter()`).
	 */
	public static function readFilters(json:Dynamic):Array<openfl.filters.BitmapFilter>
	{
		if (!(json is Array)) return AnimationData.fromFilterJson(json);

		var filters:Array<openfl.filters.BitmapFilter> = [];
		for (entry in (cast json : Array<Dynamic>))
		{
			if (entry == null) continue;

			inline function get(short:String, long:String):Dynamic
			{
				var value:Dynamic = Reflect.field(entry, short);
				return (value != null) ? value : Reflect.field(entry, long);
			}
			inline function number(short:String, long:String, byDefault:Float):Float
			{
				var value:Dynamic = get(short, long);
				return (value is Float) ? value : byDefault;
			}
			inline function color(short:String, long:String):Int
			{
				var value:Dynamic = get(short, long);
				return (value is String) ? @:privateAccess AnimationData.colorFromString(value) : 0;
			}

			var blurX:Float = number("BLX", "blurX", 4);
			var blurY:Float = number("BLY", "blurY", 4);
			var quality:Int = Std.int(number("Q", "quality", 1));
			var strength:Float = number("STR", "strength", 1);
			var distance:Float = number("D", "distance", 4);
			var angle:Float = number("AL", "angle", 45);
			var alpha:Float = number("A", "alpha", 1);
			var inner:Bool = (get("IN", "inner") == true);
			var knockout:Bool = (get("KK", "knockout") == true);

			switch (Std.string(get("N", "name")))
			{
				case "BLF", "blurFilter":
					filters.push(new openfl.filters.BlurFilter(blurX, blurY, quality));
				case "GF", "glowFilter":
					filters.push(new openfl.filters.GlowFilter(color("C", "color"), alpha, blurX, blurY, strength / 100, quality, inner, knockout));
				case "DSF", "dropShadowFilter":
					filters.push(new openfl.filters.DropShadowFilter(distance, angle, color("C", "color"), alpha, blurX, blurY, strength, quality, inner,
						knockout, get("HO", "hideObject") == true));
				case "ACF", "adjustColorFilter":
					filters.push(new openfl.filters.ColorMatrixFilter(adjustColorMatrix(number("BRT", "brightness", 0), number("H", "hue", 0),
						number("CT", "contrast", 0), number("SAT", "saturation", 0))));
				default:
			}
		}
		return (filters.length > 0) ? filters : null;
	}

	// flixel-animate's "adjust color": brightness, then contrast, saturation and hue
	static function adjustColorMatrix(brightness:Float, hue:Float, contrast:Float, saturation:Float):Array<Float>
	{
		final r:Float = 0.3086;
		final g:Float = 0.6094;
		final b:Float = 0.0820;
		var c:Float = contrast / 100 + 1;
		var s:Float = saturation / 100 + 1;
		var cos:Float = Math.cos(hue * Math.PI / 180);
		var sin:Float = Math.sin(hue * Math.PI / 180);

		var matrix:Array<Float> = [
			r + cos * (1 - r) - sin * r, g - cos * g - sin * g, b - cos * b + sin * (1 - b), 0, 0,
			r - cos * r + sin * 0.143, g + cos * (1 - g) + sin * 0.140, b - cos * b - sin * 0.283, 0, 0,
			r - cos * r - sin * (1 - r), g - cos * g + sin * g, b + cos * (1 - b) + sin * b, 0, 0,
			0, 0, 0, 1, 0
		];
		for (column in 0...3)
		{
			var gray:Float = matrix[column] * r + matrix[column + 5] * g + matrix[column + 10] * b;
			for (row in 0...3)
				matrix[row * 5 + column] = (gray * (1 - s) + matrix[row * 5 + column] * s) * c;
		}
		for (row in 0...3) matrix[row * 5 + 4] = 128 * (1 - c) + brightness;
		return matrix;
	}

	public static function fromJSON(element:Element)
	{
		var si = element.SI;
		var symbol = si != null;
		var params:SymbolParameters = null;

		if (symbol)
		{
			params = new SymbolParameters();
			params.instance = named(si.IN);

			params.type = switch (si.ST)
			{
				case movieclip, "movieclip": MovieClip;
				case button, "button": Button;
				default: Graphic;
			}

			if (StringTools.contains(params.instance, "_bl"))
			{
				var _bl = params.instance.indexOf("_bl");

				if (_bl != -1)
					_bl += 3;

				var end = params.instance.indexOf("_", _bl);

				params.blendMode = cast Std.parseInt(
					params.instance.substring(_bl, end)
				);

				params.instance = named(params.instance.substring(end + 1));
			}

			var loopValue = si.LP;

			var lp:LoopType = (loopValue == null)
				? loop
				: loopValue.split("R")[0];

			params.loop = switch (lp)
			{
				case playonce, "playonce": PlayOnce;
				case singleframe, "singleframe": SingleFrame;
				default: Loop;
			}

			params.reverse = (loopValue == null)
				? false
				: StringTools.contains(loopValue, "R");

			params.firstFrame = si.FF ?? 0;
			params.colorEffect = AnimationData.fromColorJson(si.C);
			params.name = named(si.SN);

			var trp = si.TRP;

			// FlxAnim copies the stage pivot with copyFrom(), which releases weak points.
			// Keep the point SymbolParameters already owns for the lifetime of this symbol.
			params.transformationPoint.set(trp.x, trp.y);
			params.filters = readFilters(si.F);
		}

		var asi = symbol ? null : element.ASI;
		var m3d = symbol ? si.M3D : asi.M3D;

		var m:Array<Float>;

		// Avoid reflection when the matrix is already an array.
		if (m3d is Array)
		{
			m = cast m3d;
		}
		else
		{
			m = readObjectMatrix(m3d);
		}

		if (!symbol && m3d == null)
		{
			m[0] = m[5] = 1;
			m[1] = m[4] = m[12] = m[13] = 0;
		}

		var bitmap = symbol ? si.bitmap : null;
		var pos = symbol ? bitmap.POS : asi.POS;

		if (pos == null)
			pos = {x: 0, y: 0};

		return new FlxElement(
			named(symbol ? bitmap.N : asi.N),
			params,
			new FlxMatrix(
				m[0],
				m[1],
				m[4],
				m[5],
				m[12] + pos.x,
				m[13] + pos.y
			)
		);
	}
}
