package flxanimate;

import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.util.FlxDestroyUtil;
import flixel.system.FlxAssets.FlxGraphicAsset;
import flxanimate.frames.FlxAnimateFrames;
import flxanimate.data.AnimationData;
import flixel.math.FlxMatrix;
import flxanimate.FlxAnimate as OriginalFlxAnimate;
import flxanimate.animate.FlxElement;
import flxanimate.animate.FlxKeyFrame;
import flxanimate.animate.FlxLayer;
import flxanimate.animate.FlxSymbol;
import flixel.math.FlxRect;
import flxanimate.display.FlxAnimateFilterRenderer;
import flxanimate.interfaces.IFilterable;

import openfl.display.BitmapData;
import openfl.filters.BitmapFilter;
import openfl.geom.ColorTransform;
import openfl.geom.Point;
import openfl.geom.Rectangle;
import openfl.utils.Assets as OpenFlAssets;
import openfl.display.GraphicsShader;

class PsychFlxAnimate extends OriginalFlxAnimate
{
	/**
	 * Blend modes of atlases made with the "Better Texture Atlas" exporter (most of the V-Slice ones).
	 * Blended symbols are rendered to a bitmap first, turn this off if they ever look wrong or get too heavy.
	 */
	public static var atlasBlendModes:Bool = true;

	/**
	 * If a symbol with a blend mode that's a single image is drawn straight with it (see `isDirectBlend()`), instead of on a bitmap first.
	 */
	public static var directBlendModes:Bool = true;

	// OpenFL's blend modes its GPU renderer has: add, lighten, multiply, screen and subtract (`OpenGLRenderer.__setBlendMode()`). Not darken,
	// which the renderer has too but takes the transparent pixels as black (the smaller color of the two, and theirs is 0): what was
	// around a darkened shape came out as a black box, behind the Dad's fingers on Boyfriend's Freeplay DJ. It's done by the cameras,
	// like V-Slice does (`FunkinCamera`), and so is lighten on phones, which their graphics cards don't have
	static final DRAWN_BLEND_MODES:Array<Int> = [0, #if desktop 8, #end 9, 12, 14];

	// What the instances with a blend mode `backend.CameraBlend` does start with, before its number
	static inline var CAMERA_BLEND:String = '_cbm';

	/**
	 * Loads a texture atlas from its folder, same as the original function but it also looks on the file system (mods)
	 * and supports the newer atlas formats and atlases split in more than one spritemap.
	 */
	override public function loadAtlas(Path:String)
	{
		var folder:String = haxe.io.Path.removeTrailingSlashes(Path);

		var animation:String = _getText('$folder/Animation.json');
		if(animation == null)
		{
			super.loadAtlas(Path); //.zip files or wrong paths, let the library handle it
			return;
		}

		var loaded:Bool = false;
		for (i in 0...10)
		{
			var name:String = (i == 0) ? 'spritemap' : 'spritemap$i';
			var spritemap:String = _getText('$folder/$name.json');
			if(spritemap == null)
			{
				if(loaded) break;
				continue;
			}

			var image:FlxGraphic = _getGraphic('$folder/$name.png');
			if(image == null) continue;

			if(!loaded)
			{
				loadAtlasEx(image, spritemap, animation);
				loaded = true;
			}
			else addSpriteMap(image, spritemap);
		}

		if(!loaded) FlxG.log.error('No spritemap found in the texture atlas folder: "$Path"');
	}

	public function loadAtlasEx(img:FlxGraphicAsset, pathOrStr:String = null, myJson:Dynamic = null)
	{
		var animJson:AnimAtlas = null;
		if(myJson is String)
		{
			var trimmed:String = pathOrStr.trim();
			trimmed = trimmed.substr(trimmed.length - 5).toLowerCase();

			if(trimmed == '.json') myJson = File.getContent(myJson); //is a path
			animJson = cast haxe.Json.parse(_removeBOM(myJson));
		}
		else animJson = cast myJson;

		var isXml:Null<Bool> = null;
		var myData:Dynamic = pathOrStr;

		var trimmed:String = pathOrStr.trim();
		trimmed = trimmed.substr(trimmed.length - 5).toLowerCase();

		if(trimmed == '.json') //Path is json
		{
			myData = File.getContent(pathOrStr);
			isXml = false;
		}
		else if (trimmed.substr(1) == '.xml') //Path is xml
		{
			myData = File.getContent(pathOrStr);
			isXml = true;
		}
		myData = _removeBOM(myData);

		// Automatic if everything else fails
		switch(isXml)
		{
			case true:
				myData = Xml.parse(myData);
			case false:
				myData = haxe.Json.parse(myData);
			case null:
				try
				{
					myData = haxe.Json.parse(myData);
					isXml = false;
					//trace('JSON parsed successfully!');
				}
				catch(e)
				{
					myData = Xml.parse(myData);
					isXml = true;
					//trace('XML parsed successfully!');
				}
		}

		anim._loadAtlas(cast normalizeAtlas(animJson));
		foldColorFilters();
		if(!isXml) frames = FlxAnimateFrames.fromSpriteMap(cast normalizeSpriteMap(myData), img);
		else frames = FlxAnimateFrames.fromSparrow(cast myData, img);
		// Placing an atlas by its bounds must not overwrite the file's stage pivot.
		origin.copyFrom(anim.curInstance.symbol.transformationPoint);
	}

	public function loadAtlasParsed(img:FlxGraphicAsset, spriteMap:Dynamic, animation:Dynamic)
	{
		var normalized = normalizeAtlas(animation);
		anim._loadAtlas(cast normalized);
		foldColorFilters();
		frames = FlxAnimateFrames.fromSpriteMap(
			cast normalizeSpriteMap(spriteMap), img
		);

		origin.copyFrom(anim.curInstance.symbol.transformationPoint);
	}

	/**
	 * Adds the sprites of another spritemap (spritemap2, spritemap3...) of an atlas that's already loaded.
	 */
	public function addSpriteMap(img:FlxGraphicAsset, spritemap:String)
	{
		addParsedSpriteMap(img, haxe.Json.parse(_removeBOM(spritemap)));
	}

	public function addParsedSpriteMap(img:FlxGraphicAsset, spriteMap:Dynamic)
	{
		var extraFrames:FlxAtlasFrames = FlxAnimateFrames.fromSpriteMap(cast normalizeSpriteMap(spriteMap), img);
		if(extraFrames == null) return;

		var curFrames:FlxAtlasFrames = cast frames;
		if(curFrames == null)
		{
			frames = extraFrames;
			return;
		}

		// the frames could be cached and shared with other sprites, so they're merged into a new collection
		var merged:FlxAtlasFrames = new FlxAtlasFrames(curFrames.parent);
		merged.addAtlas(curFrames, true);
		merged.addAtlas(extraFrames, true);
		frames = merged;
	}

	/**
	 * Makes atlases exported in newer formats readable by the library, changing the parsed "Animation.json" in place.
	 *
	 * The "Better Texture Atlas" exporter writes 2D matrices (MX or Matrix) instead of 3D ones (M3D), leaves out empty instance names
	 * and has the blend mode as a value of its own (B), the library only knows about the first of each.
	 */
	public static function normalizeAtlas(atlas:Dynamic):Dynamic
	{
		if(atlas == null) return null;

		var animation:Dynamic = _field(atlas, 'AN', 'ANIMATION');
		if(animation != null)
		{
			// (some exporters only write where it's put, which is all V-Slice reads of it: the library wants everything, and the atlas
			// didn't load at all)
			var stage:Dynamic = _field(_field(animation, 'STI', 'StageInstance'), 'SI', 'SYMBOL_Instance');
			if(stage != null && _field(stage, 'SN', 'SYMBOL_name') == null) Reflect.setField(stage, 'SN', _field(animation, 'SN', 'SYMBOL_name'));
			_normalizeElement(_field(animation, 'STI', 'StageInstance'));
			_normalizeTimeline(_field(animation, 'TL', 'TIMELINE'));
		}

		var dictionary:Dynamic = _field(atlas, 'SD', 'SYMBOL_DICTIONARY');
		if(dictionary != null)
		{
			var symbols:Array<Dynamic> = _field(dictionary, 'S', 'Symbols');
			if(symbols != null)
				for (symbol in symbols)
					_normalizeTimeline(_field(symbol, 'TL', 'TIMELINE'));
		}
		return atlas;
	}

	/**
	 * Same for a parsed spritemap: some exporters put its "meta" inside of "ATLAS", where the library doesn't look for it (and the
	 * image is given to it anyway, the name in there is only used without one).
	 */
	public static function normalizeSpriteMap(spritemap:Dynamic):Dynamic
	{
		if(spritemap == null || Reflect.field(spritemap, 'meta') != null) return spritemap;

		var atlas:Dynamic = Reflect.field(spritemap, 'ATLAS');
		var meta:Dynamic = (atlas != null) ? Reflect.field(atlas, 'meta') : null;
		Reflect.setField(spritemap, 'meta', (meta != null) ? meta : {image: ''});
		return spritemap;
	}

	static function _normalizeTimeline(timeline:Dynamic)
	{
		var layers:Array<Dynamic> = _field(timeline, 'L', 'LAYERS');
		if(layers == null) return;

		for (layer in layers)
		{
			var keyFrames:Array<Dynamic> = _field(layer, 'FR', 'Frames');
			if(keyFrames == null) continue;

			for (keyFrame in keyFrames)
			{
				var elements:Array<Dynamic> = _field(keyFrame, 'E', 'elements');
				if(elements == null) continue;

				for (element in elements)
					_normalizeElement(element);
			}
		}
	}

	static function _normalizeElement(element:Dynamic)
	{
		if(element == null) return;

		var sprite:Dynamic = _field(element, 'ASI', 'ATLAS_SPRITE_instance');
		if(sprite != null) _normalizeMatrix(sprite);

		var symbol:Dynamic = _field(element, 'SI', 'SYMBOL_Instance');
		if(symbol == null) return;

		_normalizeMatrix(symbol);
		if(_field(symbol, 'TRP', 'transformationPoint') == null) Reflect.setField(symbol, 'TRP', {x: 0, y: 0});

		var hasLongNames:Bool = Reflect.hasField(symbol, 'SYMBOL_name');
		var instanceField:String = hasLongNames ? 'Instance_Name' : 'IN';

		var instance:String = Reflect.field(symbol, instanceField);
		if(instance == null) instance = '';

		// the library takes blend modes from instances named "_bl(number)_(name)", with the same numbers the exporter uses (10 is normal).
		// Only the ones the game can draw: the library would render the others' symbols to a bitmap of their own first, where they come
		// out empty. Overlay and the rest that only a shader can do are marked to be done here instead (see `CAMERA_BLEND`)
		var blend:Dynamic = Reflect.field(symbol, 'B');
		if(atlasBlendModes && blend != null && Std.isOfType(blend, Int) && !instance.contains('_bl') && !instance.startsWith(CAMERA_BLEND))
		{
			if(DRAWN_BLEND_MODES.contains(blend)) instance = '_bl${blend}_$instance';
			else if(backend.CameraBlend.MODES.contains(blend)) instance = '$CAMERA_BLEND${blend}_$instance';
		}

		Reflect.setField(symbol, instanceField, instance);
	}

	// [a, b, c, d, tx, ty] to the 4x4 matrix the library expects
	static function _normalizeMatrix(object:Dynamic)
	{
		if(Reflect.hasField(object, 'M3D') || Reflect.hasField(object, 'Matrix3D')) return;

		var matrix:Array<Float> = _field(object, 'MX', 'Matrix');
		if(!(matrix is Array) || matrix.length != 6) return;

		Reflect.setField(object, 'M3D', [
			matrix[0], matrix[1], 0, 0,
			matrix[2], matrix[3], 0, 0,
			0, 0, 1, 0,
			matrix[4], matrix[5], 0, 1
		]);
	}

	inline static function _field(object:Dynamic, shortName:String, longName:String):Dynamic
	{
		return (object == null) ? null : (Reflect.hasField(object, shortName) ? Reflect.field(object, shortName) : Reflect.field(object, longName));
	}

	/**
	 * Adds an animation out of a frame label of the atlas' main timeline, which is how V-Slice atlases have their animations.
	 * Returns false if there's no label with that name.
	 *
	 * @param indices 	Optional, frames to use counting from the label's first frame.
	 */
	public function addAnimByFrameLabel(name:String, label:String, frameRate:Float = 0, looped:Bool = false, ?indices:Array<Int>):Bool
	{
		if(anim.stageInstance == null || anim.symbolDictionary == null) return false;

		var mainName:String = anim.stageInstance.symbol.name;
		var mainSymbol = anim.symbolDictionary.get(mainName);
		if(mainSymbol == null) return false;

		var labelFrames:Array<Int> = [];
		for (keyFrame in findFrameLabel(label))
			for (index in keyFrame.getFrameIndices())
				labelFrames.push(index);
		if(labelFrames.length < 1) return false;

		if(indices != null && indices.length > 0)
			labelFrames = [for (i in indices) if(i >= 0 && i < labelFrames.length) labelFrames[i]];
		if(labelFrames.length < 1) return false;

		// the library creates a symbol with the animation's name, it's given another one so it can't replace a symbol of the atlas
		var symbolName:String = '__label_$name';
		anim.addBySymbolIndices(symbolName, mainName, labelFrames, frameRate, looped);
		@:privateAccess
		{
			var added = anim.animsMap.get(symbolName);
			if(added == null) return false;

			// keeps the art where it is when the main timeline is played as a whole
			if(added.instance.matrix != null && anim.stageInstance.matrix != null && labelsOnDocument)
				copyStageMatrix(added.instance.matrix);

			anim.animsMap.remove(symbolName);
			anim.animsMap.set(name, added);
		}
		animationSources.set(name, mainName);
		if(!_labelAnimations.contains(name)) _labelAnimations.push(name);
		return true;
	}

	// ------------------------------------------------------------------------------------------
	// Timelines and the area they take
	// ------------------------------------------------------------------------------------------

	/**
	 * The timeline each animation plays frames of, for the ones made out of only some of its frames: the library gives those a timeline of their own.
	 * The ones added with `addAnimByFrameLabel()` are put here by it, the others by whoever adds them.
	 */
	public var animationSources:Map<String, String> = [];

	var _labelAnimations:Array<String> = [];

	/**
	 * Name of the timeline an animation plays. Null if there's no such animation.
	 */
	public function getAnimationSource(name:String):String
	{
		if(animationSources.exists(name)) return animationSources.get(name);

		@:privateAccess
		var added = (anim.animsMap != null) ? anim.animsMap.get(name) : null;
		return (added != null && added.instance != null && added.instance.symbol != null) ? added.instance.symbol.name : null;
	}

	/**
	 * V-Slice 0.8's texture atlas library (flixel-animate) puts the atlas' place on its file ("applyStageMatrix") after the sprite's
	 * origin is taken away, and gives it back after: a stage matrix that scales or turns the art does it around the origin. The origin
	 * is the middle of the sprite's size, which for an atlas placed by its file is the area its main timeline takes there
	 * (V-Slice's Richard: 1920x1080 made 0.6 times smaller, 1152x648, the origin at 576,324).
	 * A matrix that only moves the art (most of them) puts it in the same place either way; one that scales it doesn't
	 * (Character Select's Richard, made 0.6 times smaller, ended up up and to the left of where V-Slice has him).
	 */
	public var stageAroundOrigin:Bool = false;
	var _stageOrigin:FlxPoint = null;

	function copyStageMatrix(target:FlxMatrix):Void
	{
		var stage:FlxMatrix = anim.stageInstance.matrix;
		target.copyFrom(stage);
		if(!stageAroundOrigin || anim.stageInstance.symbol == null) return;

		if(_stageOrigin == null)
		{
			var box:FlxRect = getTimelineBounds(anim.stageInstance.symbol.name, stage);
			_stageOrigin = FlxPoint.get(box.width / 2, box.height / 2);
			box.put();
		}
		var originX:Float = _stageOrigin.x;
		var originY:Float = _stageOrigin.y;
		target.tx += originX - (stage.a * originX + stage.c * originY);
		target.ty += originY - (stage.b * originX + stage.d * originY);
	}

	/**
	 * If the animations made out of frame labels are drawn where the atlas' file puts its main timeline (the place it has on Adobe Animate's stage),
	 * which is how they're added. V-Slice only does that when asked to ("applyStageMatrix"): without it they're the timeline as it is.
	 */
	public var labelsOnDocument(default, set):Bool = true;
	function set_labelsOnDocument(value:Bool):Bool
	{
		labelsOnDocument = value;
		if(anim == null) return value;

		@:privateAccess
		for (name in _labelAnimations)
		{
			var added = (anim.animsMap != null) ? anim.animsMap.get(name) : null;
			if(added == null || added.instance == null || added.instance.matrix == null) continue;

			if(value && anim.stageInstance != null && anim.stageInstance.matrix != null) copyStageMatrix(added.instance.matrix);
			else added.instance.matrix.identity();
		}
		_boxes = [];
		return value;
	}

	/**
	 * The area a timeline of the atlas takes from its first frame to its last one, on its own coordinates.
	 * It's the box V-Slice gives to a sprite that's playing it: the sprite's position is the corner of that box, and when flipped
	 * the art is mirrored inside of it. Layers that are masks aren't part of it, only what's seen through them.
	 *
	 * @param matrix   Something the timeline is seen through, like the placement of the animation that plays it.
	 * @param frame    Only this frame of it.
	 */
	public function getTimelineBounds(symbolName:String, ?matrix:FlxMatrix, ?frame:Null<Int>):FlxRect
	{
		var result:FlxRect = FlxRect.get();
		var symbol:FlxSymbol = (anim != null && anim.symbolDictionary != null) ? anim.symbolDictionary.get(symbolName) : null;
		if(symbol == null) return result;

		var seenThrough:FlxMatrix = new FlxMatrix();
		if(matrix != null) seenThrough.copyFrom(matrix);

		var bounds:Array<Float> = [Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY];
		if(frame != null) addFrameBounds(symbolName, frame, seenThrough, bounds, 0);
		else
		{
			for (i in 0...symbol.length)
				addFrameBounds(symbolName, i, seenThrough, bounds, 0);
		}

		if(bounds[0] > bounds[2] || bounds[1] > bounds[3]) return result; //nothing on it
		return result.set(bounds[0], bounds[1], bounds[2] - bounds[0], bounds[3] - bounds[1]);
	}

	var _boxes:Map<String, FlxRect> = [];
	var _wholeBox:FlxRect = null;

	/**
	 * Which atlas' files this one was made from, set by `Paths.loadAnimateAtlas()` (null if it doesn't know): atlases made from the
	 * same files have the same boxes, and one works it out for all of them (see `getWholeBox()`).
	 */
	public var atlasKey:String = null;
	// (unless a script changed its symbols, see `forEachSymbol()`)
	var _ownSymbols:Bool = false;
	// The boxes of the main timelines already worked out, by `atlasKey` (cleared with the memory, `Paths.clearStoredMemory()`)
	static var _sharedWholeBoxes:Map<String, FlxRect> = [];

	public static function forgetSharedBoxes():Void
		_sharedWholeBoxes.clear();

	/**
	 * Gives each symbol of the atlas to a function, the way V-Slice does it as an atlas is loaded (the "onSymbolCreate" of its settings):
	 * scripts use it to hide layers, like the hat the base game's Monster only wears on Christmas.
	 * What the function gets has the symbol's `name` and its `timeline`, with `forEachLayer()`, `getLayer()` and the `layers` themselves.
	 */
	public function forEachSymbol(callback:Dynamic):Void
	{
		if(callback == null || anim == null || anim.symbolDictionary == null) return;

		for (name => symbol in anim.symbolDictionary)
		{
			if(symbol == null || symbol.timeline == null) continue;

			var layers = symbol.timeline.getList();
			var timeline:Dynamic = {
				name: name,
				layers: layers,
				forEachLayer: function(each:Dynamic)
				{
					for (layer in layers)
						if(layer != null) each(layer);
				},
				getLayer: function(which:Dynamic):Dynamic
				{
					if(Std.isOfType(which, Int)) return layers[which];
					for (layer in layers)
						if(layer != null && layer.name == which)
							return layer;
					return null;
				}
			};
			callback({name: name, timeline: timeline});
		}

		// (the area the atlas takes can be another now)
		_boxes = [];
		_wholeBox = null;
		_ownSymbols = true;
	}

	/**
	 * The box of the atlas' main timeline, as it is on the file. Kept after the first time, not to be changed.
	 */
	public function getWholeBox():FlxRect
	{
		if(_wholeBox == null)
		{
			var hasTimeline:Bool = (anim != null && anim.stageInstance != null && anim.stageInstance.symbol != null);
			// It takes going through the whole timeline: a long one is a while (the LE SSERAFIM singers' lip syncs, 8 thousand frames
			// each, 90 ms), and four singers have the same one
			var key:String = (hasTimeline && atlasKey != null && !_ownSymbols) ? atlasKey + '|' + anim.stageInstance.symbol.name : null;
			var shared:FlxRect = (key != null) ? _sharedWholeBoxes.get(key) : null;
			if(shared != null) _wholeBox = FlxRect.get(shared.x, shared.y, shared.width, shared.height);
			else
			{
				_wholeBox = hasTimeline ? getTimelineBounds(anim.stageInstance.symbol.name) : FlxRect.get();
				if(key != null) _sharedWholeBoxes.set(key, FlxRect.get(_wholeBox.x, _wholeBox.y, _wholeBox.width, _wholeBox.height));
			}
		}
		return _wholeBox;
	}

	/**
	 * The box of the timeline an animation plays (see `getTimelineBounds()`), where the animation draws it: from the atlas' position.
	 * Kept after the first time, as it takes going through the whole timeline. Null if there's no such animation.
	 */
	public function getAnimationBox(name:String):FlxRect
	{
		if(name == null || anim == null) return null;

		@:privateAccess
		var added = (anim.animsMap != null) ? anim.animsMap.get(name) : null;
		if(added == null || added.instance == null) return null;

		var source:String = getAnimationSource(name);
		if(source == null) return null;

		var matrix:FlxMatrix = added.instance.matrix;
		var key:String = (matrix != null) ? '$source|${matrix.a}|${matrix.b}|${matrix.c}|${matrix.d}|${matrix.tx}|${matrix.ty}' : source;
		var box:FlxRect = _boxes.get(key);
		if(box == null)
		{
			box = getTimelineBounds(source, matrix);
			_boxes.set(key, box);
		}
		return box;
	}

	// Adds what a symbol shows on one of its frames to the bounds, seen through a matrix
	function addFrameBounds(symbolName:String, frame:Int, matrix:FlxMatrix, bounds:Array<Float>, depth:Int):Void
	{
		var symbol:FlxSymbol = anim.symbolDictionary.get(symbolName);
		if(symbol == null || depth > 30) return;

		for (layer in symbol.timeline.getList())
		{
			if(layer.type != null && layer.type.match(Clipper)) continue; //masks aren't drawn, they only cut what's under them
			if(!layer.visible) continue; //(what a script hid doesn't count either, like on V-Slice)

			var layerBounds:Array<Float> = [Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY];
			addLayerBounds(layer, frame, matrix, layerBounds, depth);
			if(layerBounds[0] > layerBounds[2] || layerBounds[1] > layerBounds[3]) continue;

			// A masked layer only takes the area it has in common with its mask, when the mask has something on that frame
			// (flixel-animate's `Timeline.maskBounds()`: the same rule the drawing follows)
			if(layer.type != null && layer.type.getName() == 'Clipped')
			{
				var clipper:FlxLayer = symbol.timeline.get(layer.type.getParameters()[0]);
				if(clipper != null)
				{
					var maskBounds:Array<Float> = [Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY];
					addLayerBounds(clipper, frame, matrix, maskBounds, depth);
					if(maskBounds[0] < maskBounds[2] && maskBounds[1] < maskBounds[3])
					{
						layerBounds[0] = Math.max(layerBounds[0], maskBounds[0]);
						layerBounds[1] = Math.max(layerBounds[1], maskBounds[1]);
						layerBounds[2] = Math.min(layerBounds[2], maskBounds[2]);
						layerBounds[3] = Math.min(layerBounds[3], maskBounds[3]);
						if(layerBounds[0] >= layerBounds[2] || layerBounds[1] >= layerBounds[3]) continue;
					}
				}
			}

			if(layerBounds[0] < bounds[0]) bounds[0] = layerBounds[0];
			if(layerBounds[1] < bounds[1]) bounds[1] = layerBounds[1];
			if(layerBounds[2] > bounds[2]) bounds[2] = layerBounds[2];
			if(layerBounds[3] > bounds[3]) bounds[3] = layerBounds[3];
		}
	}

	// The keyframe a layer is on at a frame. Searched by halves when its keyframes are in order (they are on the files): the box of a
	// whole timeline asks for every frame, and going through the keyframes for each was the square of their count (the LE SSERAFIM
	// singers' lip syncs, 8 thousand keyframes on one layer: 67 million steps, 90 ms)
	var _layersInOrder:haxe.ds.ObjectMap<FlxLayer, Bool> = new haxe.ds.ObjectMap();

	function keyFrameAt(layer:FlxLayer, frame:Int):FlxKeyFrame
	{
		var list:Array<FlxKeyFrame> = @:privateAccess layer._keyframes;
		if(list == null) return null;

		var inOrder:Null<Bool> = _layersInOrder.get(layer);
		if(inOrder == null)
		{
			inOrder = true;
			for (i in 1...list.length)
				if(list[i] == null || list[i - 1] == null || list[i].index < list[i - 1].index + list[i - 1].duration) { inOrder = false; break; }
			_layersInOrder.set(layer, inOrder);
		}

		if(inOrder)
		{
			var low:Int = 0;
			var high:Int = list.length - 1;
			while(low <= high)
			{
				var middle:Int = (low + high) >> 1;
				var candidate:FlxKeyFrame = list[middle];
				if(frame < candidate.index) high = middle - 1;
				else if(frame >= candidate.index + candidate.duration) low = middle + 1;
				else return candidate;
			}
			return null;
		}

		for (candidate in list)
			if(candidate != null && candidate.index <= frame && frame < candidate.index + candidate.duration)
				return candidate;
		return null;
	}

	// Expand by a transformed rectangle without allocating four points for each piece.
	static function includeBox(bounds:Array<Float>, m:FlxMatrix, left:Float, top:Float, right:Float, bottom:Float):Void
	{
		for (i in 0...4)
		{
			var x = (i & 1) == 0 ? left : right;
			var y = i < 2 ? top : bottom;
			var px = x * m.a + y * m.c + m.tx;
			var py = x * m.b + y * m.d + m.ty;
			if(px < bounds[0]) bounds[0] = px;
			if(py < bounds[1]) bounds[1] = py;
			if(px > bounds[2]) bounds[2] = px;
			if(py > bounds[3]) bounds[3] = py;
		}
	}

	// What one layer of a symbol shows on a frame
	function addLayerBounds(layer:FlxLayer, frame:Int, matrix:FlxMatrix, bounds:Array<Float>, depth:Int):Void
	{
		{
			var keyFrame = keyFrameAt(layer, frame);
			if(keyFrame == null) return;

			for (element in keyFrame.getList()) addElementBounds(element, frame - keyFrame.index, matrix, bounds, depth);
		}
	}

	// One thing of a frame: a picture, or another symbol (`passed`: how many frames its keyframe has been there for)
	function addElementBounds(element:FlxElement, passed:Int, matrix:FlxMatrix, bounds:Array<Float>, depth:Int):Void
	{
		var elementMatrix:FlxMatrix = new FlxMatrix();
		if(element.matrix != null) elementMatrix.copyFrom(element.matrix);
		elementMatrix.concat(matrix);

		if(element.bitmap != null)
		{
			var limb = (frames != null) ? frames.getByName(element.bitmap) : null;
			if(limb == null) return;

			// Not its "sourceSize": for the sprites of a texture atlas the library fills that with where they are on the image.
			// The ones that are rotated on the image are drawn the right way up
			var rotated:Bool = (limb.angle != flixel.graphics.frames.FlxFrame.FlxFrameAngle.ANGLE_0);
			var limbWidth:Float = rotated ? limb.frame.height : limb.frame.width;
			var limbHeight:Float = rotated ? limb.frame.width : limb.frame.height;
			includeBox(bounds, elementMatrix, 0, 0, limbWidth, limbHeight);
			return;
		}

		if(element.symbol == null || element.symbol.name == null) return;

		var child:FlxSymbol = anim.symbolDictionary.get(element.symbol.name);
		if(child == null) return;

		// the frame of the symbol that's shown on this frame of its parent
		var length:Int = child.length;
		var childFrame:Int = 0;
		if(element.symbol.type != MovieClip && element.symbol.type != Button)
		{
			childFrame = switch(element.symbol.loop)
			{
				case SingleFrame: element.symbol.firstFrame;
				case PlayOnce: Std.int(Math.min(element.symbol.firstFrame + passed, length - 1));
				default: (length > 0) ? (element.symbol.firstFrame + passed) % length : 0;
			}
		}
		// (a movie clip with a blur or a glow takes the space it spreads to as well, like flixel-animate's: V-Slice places a character by the
		// size of its whole atlas, and one with a wide blur on a single animation stood far from its place)
		if(element.symbol.type == MovieClip && element.symbol.filters != null && element.symbol.filters.length > 0)
		{
			var own = [Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY];
			addSymbolBounds(element.symbol.name, childFrame, elementMatrix, own, depth);
			if(own[0] > own[2] || own[1] > own[3]) return;
			addFilterSpread(own, element.symbol.filters);
			includeBox(bounds, _identity, own[0], own[1], own[2], own[3]);
			return;
		}
		addSymbolBounds(element.symbol.name, childFrame, elementMatrix, bounds, depth);
	}

	static final _identity:FlxMatrix = new FlxMatrix();

	// How much further than the picture its filters go (flixel-animate's `FilterRenderer.expandFilterBounds()`)
	static function addFilterSpread(box:Array<Float>, filters:Array<BitmapFilter>):Void
	{
		for (filter in filters)
		{
			var left:Float = 0;
			var top:Float = 0;
			var right:Float = 0;
			var bottom:Float = 0;
			if(Std.isOfType(filter, openfl.filters.BlurFilter))
			{
				var blur:openfl.filters.BlurFilter = cast filter;
				left = right = Math.ceil(Math.max(0, blur.blurX));
				top = bottom = Math.ceil(Math.max(0, blur.blurY));
			}
			else if(Std.isOfType(filter, openfl.filters.GlowFilter))
			{
				var glow:openfl.filters.GlowFilter = cast filter;
				if(glow.inner) continue;
				left = right = Math.ceil(Math.max(0, glow.blurX));
				top = bottom = Math.ceil(Math.max(0, glow.blurY));
			}
			else if(Std.isOfType(filter, openfl.filters.DropShadowFilter))
			{
				var shadow:openfl.filters.DropShadowFilter = cast filter;
				var x:Int = Std.int(shadow.distance * Math.cos(shadow.angle * Math.PI / 180));
				var y:Int = Std.int(shadow.distance * Math.sin(shadow.angle * Math.PI / 180));
				left = Math.ceil(Math.max(0, -x) + shadow.blurX);
				right = Math.ceil(Math.max(0, x) + shadow.blurX);
				top = Math.ceil(Math.max(0, -y) + shadow.blurY);
				bottom = Math.ceil(Math.max(0, y) + shadow.blurY);
			}
			box[0] -= left;
			box[1] -= top;
			box[2] += right;
			box[3] += bottom;
		}
	}

	// What a symbol shows on one of its frames, where the thing that has it puts it
	function addSymbolBounds(name:String, childFrame:Int, elementMatrix:FlxMatrix, bounds:Array<Float>, depth:Int):Void
	{
		// flixel-animate's Timeline.getBounds transforms the child frame's combined box.
		// Translation and axis-aligned scaling give the same result directly on its pieces.
		if(elementMatrix.b == 0 && elementMatrix.c == 0)
			addFrameBounds(name, childFrame, elementMatrix, bounds, depth + 1);
		else
		{
			var local = [Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY];
			addFrameBounds(name, childFrame, new FlxMatrix(), local, depth + 1);
			if(local[0] < local[2] && local[1] < local[3])
				includeBox(bounds, elementMatrix, local[0], local[1], local[2], local[3]);
		}
	}

	/**
	 * The area one thing of a frame takes, on the coordinates of the symbol it's in (flixel-animate's `element.getBounds()`).
	 */
	public function getElementBounds(element:FlxElement, frame:Int, ?rect:FlxRect, ?matrix:FlxMatrix):FlxRect
	{
		if(rect == null) rect = FlxRect.get();
		var box:Array<Float> = [Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY];
		addElementBounds(element, frame, (matrix != null) ? matrix : new FlxMatrix(), box, 0);
		if(box[0] > box[2] || box[1] > box[3]) return rect.set();
		return rect.set(box[0], box[1], box[2] - box[0], box[3] - box[1]);
	}

	// ------------------------------------------------------------------------------------------
	// Symbols of another atlas
	// ------------------------------------------------------------------------------------------

	/**
	 * The atlases a script added to this one (`library.addAtlas()`), see `backend.VSliceScripts.AtlasLibrary`.
	 */
	public var addedCollections:Array<Dynamic> = [];

	static var _lentCount:Int = 0;
	// What goes before the names of this atlas' symbols and pictures once another one uses them, so they aren't mistaken for its own
	var _lentAs:String = null;
	// The names this atlas got that way, its own ones and the ones of others
	var _lentSymbols:Array<String> = [];
	var _lentPictures:Array<String> = [];

	/**
	 * Lets this atlas draw the symbols of another one, for a script that gives a symbol of this one the timeline of a symbol of that
	 * one (a character whose mirrored body is on an atlas of its own). A timeline only has the names of what's on it, which this
	 * atlas doesn't have, or has for something else: on the other one they get names nobody else has, which both atlases know then.
	 */
	public function borrowSymbols(other:PsychFlxAnimate):Void
	{
		if(other == null || other == this || other.anim == null || other.anim.symbolDictionary == null || other.frames == null) return;
		if(anim == null || anim.symbolDictionary == null || frames == null) return;
		if(_wholeBox == null) getWholeBox(); //(V-Slice's is the one the atlas was loaded with)

		if(other._lentAs == null)
		{
			other._lentAs = 'vortex atlas ' + (++_lentCount) + ': ';
			var own:Array<{name:String, symbol:FlxSymbol}> = [for (name => symbol in other.anim.symbolDictionary) {name: name, symbol: symbol}];
			for (item in own)
			{
				if(item.symbol == null || other._lentSymbols.contains(item.name)) continue;
				other.anim.symbolDictionary.set(other._lentAs + item.name, item.symbol);
				other._lentSymbols.push(other._lentAs + item.name);
			}
			for (item in own)
			{
				if(item.symbol == null || item.symbol.timeline == null) continue;
				for (layer in item.symbol.timeline.getList())
				{
					var keyFrames:Array<FlxKeyFrame> = @:privateAccess layer._keyframes;
					if(keyFrames == null) continue;
					for (keyFrame in keyFrames) for (element in keyFrame.getList()) other.nameForOthers(element);
				}
			}
		}

		for (name in other._lentSymbols)
		{
			if(anim.symbolDictionary.exists(name)) continue;
			anim.symbolDictionary.set(name, other.anim.symbolDictionary.get(name));
			_lentSymbols.push(name);
		}
		@:privateAccess
		for (name in other._lentPictures)
		{
			if(frames.framesByName.exists(name)) continue;
			frames.framesByName.set(name, other.frames.framesByName.get(name));
			_lentPictures.push(name);
		}
	}

	function nameForOthers(element:FlxElement):Void
	{
		if(element == null) return;
		if(element.bitmap != null)
		{
			if(element.bitmap.startsWith(_lentAs)) return;
			var name:String = _lentAs + element.bitmap;
			@:privateAccess
			if(!frames.framesByName.exists(name))
			{
				var picture = frames.framesByName.get(element.bitmap);
				if(picture == null) return;
				frames.framesByName.set(name, picture);
				_lentPictures.push(name);
			}
			element.bitmap = name;
		}
		else if(element.symbol != null && element.symbol.name != null && anim.symbolDictionary.exists(_lentAs + element.symbol.name))
			element.symbol.name = _lentAs + element.symbol.name;
	}

	/**
	 * A script gave another timeline to one of the symbols: what was known of what's on them can be another now.
	 */
	public function symbolsChanged():Void
	{
		_singleImages = [];
		_ownSymbols = true;
	}

	// (each symbol is destroyed by the atlas it's of, once)
	function returnSymbols():Void
	{
		if(anim != null && anim.symbolDictionary != null)
		{
			for (name in _lentSymbols) anim.symbolDictionary.remove(name);
			var swapped:Array<String> = [];
			for (name => symbol in anim.symbolDictionary)
			{
				var timeline = (symbol != null) ? Std.downcast(symbol.timeline, funkin.graphics.ScriptTimeline) : null;
				if(timeline != null && timeline.parent != null && timeline.parent != this) swapped.push(name);
			}
			for (name in swapped) anim.symbolDictionary.remove(name);
		}
		@:privateAccess
		if(frames != null && frames.framesByName != null)
			for (name in _lentPictures) frames.framesByName.remove(name);
		_lentSymbols = [];
		_lentPictures = [];
		addedCollections = [];
	}

	// ------------------------------------------------------------------------------------------
	// Sprites put inside of the atlas
	// ------------------------------------------------------------------------------------------

	/**
	 * Every keyframe of the symbols that have something on their name, for things to be added to them: see `funkin.graphics.SpriteElement`.
	 */
	public function getFramesWithKeyword(keyword:String):Array<FlxKeyFrame>
	{
		var found:Array<FlxKeyFrame> = [];
		if(anim == null || anim.symbolDictionary == null || keyword == null || keyword.length < 1) return found;

		for (name => symbol in anim.symbolDictionary)
		{
			if(symbol == null || symbol.timeline == null || name.indexOf(keyword) < 0) continue;

			for (layer in symbol.timeline.getList())
			{
				@:privateAccess
				for (keyFrame in layer._keyframes)
					found.push(keyFrame);
			}
		}
		return found;
	}

	var _symbolCameras:Array<FlxCamera> = null;
	var _symbolDepth:Int = 0;

	@:access(flxanimate.animate.SymbolParameters)
	override function parseElement(instance:FlxElement, m:FlxMatrix, colorFilter:ColorTransform, ?filterInstance:{?instance:FlxElement} = null,
		?cameras:Array<FlxCamera> = null, ?scrollFactor:FlxPoint = null)
	{
		if(blendLayers == null && filterInstance == null)
		{
			var mode:Int = cameraBlendOf(instance);
			if(mode > -1 && backend.CameraBlend.supports(mode))
			{
				drawBlended(instance, m, colorFilter, (cameras != null) ? cameras : this.cameras, scrollFactor, mode);
				return;
			}
		}

		var placed:funkin.graphics.SpriteElement = Std.downcast(instance, funkin.graphics.SpriteElement);
		if(placed == null)
		{
			// the atlas itself, when it goes on a texture first (see `useRenderTexture`)
			if(!_drawingWhole && filterInstance == null && instance != null && instance == anim.curInstance && instance.visible
				&& instance.symbol != null && wantsRenderTexture() && drawWhole(instance, m, colorFilter, cameras))
			{
				return;
			}

			// a symbol with a blend mode that is just one image: drawn straight with that blend mode. The library would draw it on a
			// bitmap of its own first, again each time it moves, the size it's shown at (Pico's Freeplay flashes cover the screen, and
			// the game went at a few frames a second while they were on)
			// (also while the whole atlas goes on its texture: the library would render the symbol on a bitmap of its own there too, and
			// put it back in the wrong place - Darnell's lighter glow and Sky's red eyes in Manifest showed up away from them)
			if(directBlendModes && directBlend == null && (filterInstance == null || isWholePass(filterInstance)) && instance != null
				&& instance.visible && isDirectBlend(instance))
			{
				directBlend = instance.symbol.blendMode;
				var skipFilters:Bool = anim.metadata.skipFilters;
				anim.metadata.skipFilters = true; //(what makes the library skip that bitmap; there's nothing else under it it would skip)
				super.parseElement(instance, m, colorFilter, filterInstance, cameras, scrollFactor);
				anim.metadata.skipFilters = skipFilters;
				directBlend = null;
				return;
			}

			// (what gathers the pieces of a symbol with filters is used only until its picture is made: the library made a camera for each)
			var symbol = (instance != null && instance.bitmap == null) ? instance.symbol : null;
			if(symbol != null && symbol.cacheAsBitmap)
			{
				if(symbol._filterFrame != null) symbol._shownAt = FlxG.game.ticks;
				if(symbol._renderDirty && (filterInstance == null || filterInstance.instance != instance))
				{
					if(_symbolCameras == null) _symbolCameras = [];
					if(_symbolCameras.length <= _symbolDepth) _symbolCameras.push(new FlxCamera(0, 0, 0, 0, 1));
					symbol._filterCamera = filterCamera = _symbolCameras[_symbolDepth];
					_symbolDepth++;
					super.parseElement(instance, m, colorFilter, filterInstance, cameras, scrollFactor);
					_symbolDepth--;
					symbol._filterCamera = filterCamera = null;
					return;
				}
			}

			super.parseElement(instance, m, colorFilter, filterInstance, cameras, scrollFactor);
			return;
		}

		if(placed.visible && placed.sprite != null) drawPlacedSprite(placed, m, colorFilter, filterInstance != null, (cameras != null) ? cameras : this.cameras);
	}

	// While a symbol with one of those blend modes is drawn: the cameras its pieces go on instead of each camera
	var blendLayers:haxe.ds.ObjectMap<FlxCamera, FlxCamera> = null;

	// If what's being drawn is the whole atlas going on its own texture (see `drawWhole()`), not a bitmap the library makes for a filter
	function isWholePass(filterInstance:{?instance:FlxElement}):Bool
		return _drawingWhole && filterInstance != null && filterInstance.instance == anim.curInstance;

	// The blend mode the images of the symbol being drawn straight get (see `isDirectBlend()`)
	var directBlend:openfl.display.BlendMode = null;
	var _singleImages:Map<String, Bool> = [];

	@:privateAccess
	function isDirectBlend(instance:FlxElement):Bool
	{
		var params = instance.symbol;
		if(params == null || params.blendMode == null || params.blendMode == NORMAL || @:privateAccess params._cacheAsBitmap) return false;
		if(params.filters != null && params.filters.length > 0) return false;
		return isSingleImage(params.name, 0);
	}

	// If a symbol is never more than one image at a time, with nothing that blends, filters or masks in it
	@:privateAccess
	function isSingleImage(name:String, depth:Int):Bool
	{
		if(name == null || depth > 8) return false;
		if(depth == 0 && _singleImages.exists(name)) return _singleImages.get(name);

		var single:Bool = false;
		var symbol = anim.symbolDictionary.get(name);
		if(symbol != null && symbol.timeline != null)
		{
			var layers = symbol.timeline.getList();
			single = (layers.length == 1);
			if(single)
			{
				var layer = layers[0];
				if(layer.type != Normal || @:privateAccess layer._clipper != null) single = false;
				else
				{
					for (keyFrame in @:privateAccess layer._keyframes)
					{
						var elements = keyFrame.getList();
						if(elements.length > 1 || (keyFrame.filters != null && keyFrame.filters.length > 0)) { single = false; break; }
						for (element in elements)
						{
							if(element.bitmap != null) continue;
							var inner = element.symbol;
							if(inner == null || (inner.blendMode != null && inner.blendMode != NORMAL) || @:privateAccess inner._cacheAsBitmap
								|| (inner.filters != null && inner.filters.length > 0) || !isSingleImage(inner.name, depth + 1))
							{
								single = false;
								break;
							}
						}
						if(!single) break;
					}
				}
			}
		}
		if(depth == 0) _singleImages.set(name, single);
		return single;
	}

	// The blend mode of an instance that `backend.CameraBlend` does, -1 if it has none of those
	static function cameraBlendOf(instance:FlxElement):Int
	{
		if(instance == null || instance.symbol == null || instance.symbol.instance == null) return -1;

		var name:String = instance.symbol.instance;
		if(!name.startsWith(CAMERA_BLEND)) return -1;
		var end:Int = name.indexOf('_', CAMERA_BLEND.length);
		var mode:Null<Int> = Std.parseInt(name.substring(CAMERA_BLEND.length, (end > -1) ? end : name.length));
		return (mode != null) ? mode : -1;
	}

	// The symbol is drawn on cameras of its own that see the same, then put on each camera blended with what it has
	function drawBlended(instance:FlxElement, m:FlxMatrix, colorFilter:ColorTransform, cameras:Array<FlxCamera>, scrollFactor:FlxPoint, mode:Int):Void
	{
		blendLayers = new haxe.ds.ObjectMap();
		for (camera in cameras)
			if(camera != null && camera.visible && camera.exists)
				blendLayers.set(camera, backend.CameraBlend.layerFor(camera));

		parseElement(instance, m, colorFilter, null, cameras, scrollFactor);

		var layers = blendLayers;
		blendLayers = null;
		for (camera => layer in layers)
			backend.CameraBlend.blend(camera, layer, mode);
	}

	/**
	 * Draws a sprite that was put on one of the atlas' frames, as part of the atlas: on the coordinates of the symbol the frame is of
	 * (`parent` is what takes those to where the symbol is being drawn), and from there like any sprite is drawn on the screen.
	 * Its corner is at its position minus its offset, it's scaled and turned around its origin and mirrored inside of its own size.
	 *
	 * The details are the ones of V-Slice's library (flixel-animate's `FlxSpriteElement`), where the sprite isn't made part of the
	 * symbol: it draws itself as it would anywhere else, only somewhere else and turned.
	 * - Its position is taken through everything the symbol went through to where that ends up on the screen.
	 * - Its angle gets the angle the symbol ends up with added to it. It isn't scaled, skewed or mirrored by the symbol or by the atlas:
	 *   a mirrored symbol counts as one turned around, and the scripts of the LE SSERAFIM characters whose mouth is on a mirrored face
	 *   turn it by about 180 degrees to have it upright again.
	 * - A texture atlas counts as a sprite the size of its whole timeline, with its corner where that area starts, and its origin is
	 *   the middle of the first image of its spritesheet (what the sprite had as a frame when it was loaded).
	 */
	function drawPlacedSprite(placed:funkin.graphics.SpriteElement, parent:FlxMatrix, color:ColorTransform, filterin:Bool, cameras:Array<FlxCamera>):Void
	{
		var sprite:FlxSprite = Std.downcast(placed.sprite, FlxSprite);
		if(sprite == null || !sprite.visible || sprite.alpha <= 0) return;

		// the atlas it shows, when it's one
		var inner:PsychFlxAnimate = Std.downcast(sprite, PsychFlxAnimate);
		var wrapper:funkin.graphics.FunkinSprite = Std.downcast(sprite, funkin.graphics.FunkinSprite);
		if(inner == null && wrapper != null) inner = wrapper.atlas;
		var character:objects.Character = Std.downcast(sprite, objects.Character);
		if(character != null && character.isAnimateAtlas) inner = character.atlas; //(one drawn in another's hand)
		if(inner == this) return;

		var boxX:Float = 0;
		var boxY:Float = 0;
		var boxWidth:Float = sprite.frameWidth;
		var boxHeight:Float = sprite.frameHeight;
		var pivotX:Float = sprite.origin.x;
		var pivotY:Float = sprite.origin.y;
		var innerSymbol:String = null;
		if(inner != null)
		{
			if(inner.anim == null || inner.anim.curInstance == null || inner.anim.curInstance.symbol == null || inner.anim.stageInstance == null) return;

			innerSymbol = inner.anim.curInstance.symbol.name;
			var box:FlxRect = inner.getWholeBox();
			boxX = box.x;
			boxY = box.y;
			boxWidth = box.width;
			boxHeight = box.height;

			pivotX = boxWidth * 0.5;
			pivotY = boxHeight * 0.5;
			if(character != null)
			{
				// (a character keeps the corner and the origin of its own, see Character.copyAtlasValues())
				var place = character.placedInAtlas(box);
				boxX = place.x;
				boxY = place.y;
				boxWidth = place.width;
				boxHeight = place.height;
				place.put();
				pivotX = sprite.origin.x;
				pivotY = sprite.origin.y;
			}
			var first = (character == null && inner.frames != null && inner.frames.frames != null) ? inner.frames.frames[0] : null;
			if(first != null && first.frame != null)
			{
				var turned:Bool = (first.angle != flixel.graphics.frames.FlxFrame.FlxFrameAngle.ANGLE_0);
				pivotX = (turned ? first.frame.height : first.frame.width) * 0.5;
				pivotY = (turned ? first.frame.width : first.frame.height) * 0.5;
			}
		}
		else if(sprite.frame == null) return;

		// What the atlas still does to everything it draws after `parent` (see `drawLimb()`): scaled and turned around its origin.
		// The sprite has to come out as if none of it was done to it, so it's undone here beforehand
		var own:FlxMatrix = new FlxMatrix();
		if(!filterin)
		{
			own.scale(scale.x, scale.y);
			if(bakedRotationAngle <= 0 && angle != 0) own.rotate(angle * Math.PI / 180);
		}

		var whole:FlxMatrix = new FlxMatrix();
		whole.copyFrom(parent);
		whole.tx = whole.ty = 0;
		whole.concat(own);
		var symbolAngle:Float = Math.atan2(whole.b, whole.a);

		var undone:FlxMatrix = new FlxMatrix();
		undone.copyFrom(own);
		if(undone.a * undone.d - undone.b * undone.c == 0) return;
		undone.invert();

		// (a V-Slice character's animations move it without moving it here: the library takes that out of its place, and the scripts that
		// put one in another's hand make up for it)
		var moved:flixel.math.FlxPoint = (character != null && character.isVSlice) ? character.vsliceOffset : sprite.offset;

		var local:FlxMatrix = new FlxMatrix();
		local.translate(-boxX, -boxY);
		if(sprite.flipX)
		{
			local.scale(-1, 1);
			local.translate(boxWidth, 0);
		}
		if(sprite.flipY)
		{
			local.scale(1, -1);
			local.translate(0, boxHeight);
		}
		local.translate(-pivotX, -pivotY);
		local.scale(sprite.scale.x, sprite.scale.y);
		local.rotate(sprite.angle * Math.PI / 180 + symbolAngle);
		local.translate(pivotX - moved.x, pivotY - moved.y);
		local.concat(undone);
		local.translate(parent.a * sprite.x + parent.c * sprite.y + parent.tx, parent.b * sprite.x + parent.d * sprite.y + parent.ty);

		// (its own alpha and colors, on top of the atlas')
		var tinted:ColorTransform = color;
		var ownColor:ColorTransform = sprite.colorTransform;
		if(sprite.alpha < 1 || (ownColor != null && (ownColor.redMultiplier != 1 || ownColor.greenMultiplier != 1 || ownColor.blueMultiplier != 1
			|| ownColor.redOffset != 0 || ownColor.greenOffset != 0 || ownColor.blueOffset != 0 || ownColor.alphaOffset != 0)))
		{
			tinted = new ColorTransform();
			if(ownColor != null)
			{
				tinted.redMultiplier = ownColor.redMultiplier;
				tinted.greenMultiplier = ownColor.greenMultiplier;
				tinted.blueMultiplier = ownColor.blueMultiplier;
				tinted.redOffset = ownColor.redOffset;
				tinted.greenOffset = ownColor.greenOffset;
				tinted.blueOffset = ownColor.blueOffset;
				tinted.alphaOffset = ownColor.alphaOffset;
			}
			tinted.alphaMultiplier = sprite.alpha;
			if(color != null) tinted.concat(color);
		}

		if(inner == null)
		{
			drawLimb(sprite.frame, local, tinted, filterin, cameras);
			return;
		}

		var instanceMatrix:FlxMatrix = inner.anim.curInstance.matrix;
		if(instanceMatrix != null)
		{
			var placedWhole:FlxMatrix = new FlxMatrix();
			placedWhole.copyFrom(instanceMatrix);
			placedWhole.concat(local);
			local = placedWhole;
		}
		drawOtherTimeline(inner, innerSymbol, inner.anim.curFrame, local, tinted, filterin, cameras, 0);
	}

	// What a symbol of another atlas shows on one of its frames, drawn by this one (where, how and with what this one is drawn).
	// Only the pieces themselves: the masks, filters and colors that atlas has on its symbols are left out
	function drawOtherTimeline(other:PsychFlxAnimate, symbolName:String, frame:Int, matrix:FlxMatrix, color:ColorTransform, filterin:Bool,
		cameras:Array<FlxCamera>, depth:Int):Void
	{
		var symbol:FlxSymbol = other.anim.symbolDictionary.get(symbolName);
		if(symbol == null || depth > 30) return;

		// (the layers of a timeline are listed from the front one to the back one)
		var layers = symbol.timeline.getList();
		var index:Int = layers.length;
		while(--index >= 0)
		{
			var layer = layers[index];
			if(layer == null || !layer.visible || (layer.type != null && layer.type.match(Clipper))) continue;

			var keyFrame:FlxKeyFrame = null;
			@:privateAccess
			for (candidate in layer._keyframes)
			{
				if(candidate.index <= frame && frame < candidate.index + candidate.duration)
				{
					keyFrame = candidate;
					break;
				}
			}
			if(keyFrame == null) continue;

			for (element in keyFrame.getList())
			{
				if(element == null || !element.visible) continue;

				var elementMatrix:FlxMatrix = new FlxMatrix();
				if(element.matrix != null) elementMatrix.copyFrom(element.matrix);
				elementMatrix.concat(matrix);

				if(element.bitmap != null)
				{
					var limb = (other.frames != null) ? other.frames.getByName(element.bitmap) : null;
					if(limb != null) drawLimb(limb, elementMatrix, color, filterin, cameras);
					continue;
				}

				if(element.symbol == null || element.symbol.name == null) continue;

				var child:FlxSymbol = other.anim.symbolDictionary.get(element.symbol.name);
				if(child == null) continue;

				var length:Int = child.length;
				var passed:Int = frame - keyFrame.index;
				var childFrame:Int = 0;
				if(element.symbol.type != MovieClip && element.symbol.type != Button)
				{
					childFrame = switch(element.symbol.loop)
					{
						case SingleFrame: element.symbol.firstFrame;
						case PlayOnce: Std.int(Math.min(element.symbol.firstFrame + passed, length - 1));
						default: (length > 0) ? (element.symbol.firstFrame + passed) % length : 0;
					}
				}
				drawOtherTimeline(other, element.symbol.name, childFrame, elementMatrix, color, filterin, cameras, depth + 1);
			}
		}
	}

	/**
	 * What the art is mirrored inside of when the sprite is flipped, counted from the atlas' position.
	 * The library uses the size of whatever it drew last, which makes flipped art move around as its frames change size:
	 * with these it's always the same place (V-Slice's sprites are mirrored inside of their box). Null leaves it to the library.
	 */
	public var flipWidth:Null<Float> = null;
	public var flipHeight:Null<Float> = null;

	/**
	 * Tells if the atlas has a symbol whose name starts with this, like `anim.addBySymbol()` looks for them.
	 */
	public function hasSymbol(prefix:String):Bool
	{
		if(anim.symbolDictionary == null) return false;

		for (name in anim.symbolDictionary.keys())
			if(name.startsWith(prefix))
				return true;
		return false;
	}

	/**
	 * What to give `anim.addBySymbol()` for a symbol: the library takes the first symbol whose name starts with what it's given,
	 * in no particular order ("Sky DJ" could be "Sky DJ fucked"). When there's one with exactly that name it's that one, like on
	 * V-Slice: the slash at the end makes the library look for that exact name.
	 */
	public static function symbolQuery(target:flxanimate.animate.FlxAnim, name:String):String
	{
		if(name == null || target == null || target.symbolDictionary == null || name.endsWith('\\')) return name;
		return target.symbolDictionary.exists(name) ? name + '\\' : name;
	}

	public function hasFrameLabel(label:String):Bool
	{
		return findFrameLabel(label).length > 0;
	}

	/**
	 * The keyframes of the main timeline that have a label, the way V-Slice's library looks for them (flixel-animate's
	 * `findFrameLabelIndices()`): spaces at the end of the label's name on the file don't count (the base game has an "up " that's asked for
	 * as "up"), and all of the frames with that label on the first layer that has it are the animation.
	 */
	public function findFrameLabel(label:String):Array<FlxKeyFrame>
	{
		var found:Array<FlxKeyFrame> = [];
		if(label == null || anim == null || anim.stageInstance == null || anim.symbolDictionary == null) return found;

		var mainSymbol = anim.symbolDictionary.get(anim.stageInstance.symbol.name);
		if(mainSymbol == null || mainSymbol.timeline == null) return found;

		for (layer in mainSymbol.timeline.getList())
		{
			if(layer == null) continue;

			@:privateAccess
			for (keyFrame in layer._keyframes)
				if(keyFrame != null && keyFrame.name != null && keyFrame.name.rtrim() == label)
					found.push(keyFrame);

			if(found.length > 0) break;
		}
		return found;
	}

	// Masked layers and the keyframe their bitmap was last made for
	var _maskedLayers:Map<FlxLayer, FlxKeyFrame> = [];

	/**
	 * Masked layers ("clipped" ones on Adobe Animate, like the static inside of the locked character on Character Select).
	 *
	 * The library's own masking expects the mask and the masked layer to have the same size and position,
	 * and only draws the mask again when it thinks it changed, so the layer is clipped here instead:
	 * the mask is always drawn again along with the layer, and the layer is cut by it pixel by pixel.
	 */
	override function renderFilter(filterInstance:IFilterable, filters:Array<BitmapFilter>, renderer:FlxAnimateFilterRenderer, ?mask:FlxCamera)
	{
		// The library draws these with a renderer of its own. It shares the game's graphics context with the one that draws the screen,
		// but each of them remembers what it last set there (shader, blend mode) and skips setting it again: after the first time,
		// what this one remembers is what the other left behind, and everything it draws comes out empty or blended wrong.
		// Both are made to forget, this one before drawing and the screen's after it
		@:privateAccess _forgetRendererState(renderer.renderer);
		// (with the test tool's --perf: how many of these each frame has, a texture drawn on apart from the screen each time)
		if(backend.FrameProfile.enabled)
		{
			var symbol:flxanimate.animate.SymbolParameters = Std.downcast(filterInstance, flxanimate.animate.SymbolParameters);
			var layer:FlxLayer = Std.downcast(filterInstance, FlxLayer);
			backend.FrameProfile.count('        atlas drawn on a bitmap: ' + ((symbol != null) ? symbol.name : (layer != null) ? 'layer ' + layer.name : '?'));
		}
		// (the screen's last clip is still set, the size of the window: what went past it on a texture was lost)
		var context = @:privateAccess renderer.renderer.__context3D;
		var clip:Rectangle = null;
		if(context != null)
		{
			clip = @:privateAccess (context.__state.scissorEnabled ? context.__state.scissorRectangle.clone() : null);
			context.setScissorRectangle(null);
		}
		_stepsTaken.resize(0);
		_renderFilter(filterInstance, filters, renderer, mask);
		if(clip != null) context.setScissorRectangle(clip);
		@:privateAccess _forgetRendererState(Std.downcast(FlxG.stage.__renderer, openfl.display.OpenGLRenderer));
	}

	@:access(openfl.display.OpenGLRenderer)
	@:access(openfl.display.DisplayObjectRenderer)
	static function _forgetRendererState(target:openfl.display.OpenGLRenderer)
	{
		if(target == null) return;

		target.__blendMode = null;
		target.__currentShader = null;
		target.__currentShaderBuffer = null;
		target.__currentGraphicsShader = null;
		target.__currentDisplayShader = null;
	}

	function _renderFilter(filterInstance:IFilterable, filters:Array<BitmapFilter>, renderer:FlxAnimateFilterRenderer, ?mask:FlxCamera)
	{
		var layer:FlxLayer = Std.downcast(filterInstance, FlxLayer);
		var clipper:FlxLayer = null;
		@:privateAccess
		if(layer != null && layer.type != null && layer.type.getName() == 'Clipped')
		{
			clipper = layer._clipper;
			if(clipper == null && layer._parent != null)
			{
				// drawn before the atlas had the chance to link them
				clipper = layer._parent.get(layer.type.getParameters()[0]);
				if(clipper != null)
				{
					clipper._correctClip = true;
					layer._clipper = clipper;
					if(layer._currFrame != null) clipper._setCurFrame(layer._currFrame.index);
				}
			}
		}

		if(masksOnCPU == null) masksOnCPU = backend.DirectPlay.has('cpumasks');
		if(clipper == null && filtersOnGPU(filterInstance, filters, renderer)) return;
		if(clipper == null || (masksOnCPU && filters != null && filters.length > 0))
		{
			super.renderFilter(filterInstance, filters, renderer, mask);
			return;
		}

		@:privateAccess
		{
			// The mask's frame for the one the layer is on (found here: the library's own count of it gets lost once the mask's frames are over).
			// A mask with no frame there, or with a frame that has nothing on it, isn't masking anything and the layer is shown whole
			// (what V-Slice's library does: flixel-animate's `FilterRenderer.maskFrame()`). Characters come out from behind things
			// that way, masked while they're behind and then not at all
			var maskFrame:FlxKeyFrame = null;
			if(layer._currFrame != null)
			{
				for (candidate in clipper._keyframes)
				{
					if(candidate.index <= layer._currFrame.index && layer._currFrame.index < candidate.index + candidate.duration)
					{
						maskFrame = candidate;
						break;
					}
				}
			}
			if(maskFrame != null && maskFrame.getList().length < 1) maskFrame = null;
			var unmasked:Bool = (maskFrame == null);

			if(clipper._filterCamera == null) clipper._filterCamera = new FlxCamera();
			mask = clipper._filterCamera;
			mask.clearDrawStack();
			mask.canvas.graphics.clear();
			if(maskFrame != null)
			{
				renderLayer(maskFrame, new FlxMatrix(), new ColorTransform(), {instance: null}, [mask]);
				maskFrame._renderDirty = false;
			}

			var content:FlxCamera = filterInstance._filterCamera;
			content.render();
			mask.render();

			// Both were drawn with their symbol's coordinates, the bounds tell where each bitmap's top left corner is at
			var contentBounds:Rectangle = content.canvas.getBounds(null);
			var maskBounds:Rectangle = mask.canvas.getBounds(null);
			if(maskBounds.width < 1 || maskBounds.height < 1) unmasked = true;

			// (its filters go first, and what they add around it is cut by the mask too)
			var spread:Rectangle = masksOnCPU ? new Rectangle() : filterSpread(filters);
			if(contentBounds.width >= 1 && contentBounds.height >= 1)
				contentBounds.setTo(contentBounds.x + spread.x, contentBounds.y + spread.y, contentBounds.width + spread.width, contentBounds.height + spread.height);

			// On the graphics card, like V-Slice (flixel-animate's mask shader): the layer and its mask are drawn on bitmaps there and the
			// layer is cut by a shader, nothing is read back. It was read back to be cut pixel by pixel, twice each time a masked layer
			// moved, with a new bitmap for the mask: phones waited for the graphics card on every frame (Le Sserafim's Girlfriend has 9 of
			// these) and stuttered. The CPU way is kept for a renderer without OpenGL
			if(!maskOnGPU(filterInstance, renderer, content, mask, contentBounds, maskBounds, unmasked, filters, spread))
			{
				if(contentBounds.width >= 1 && contentBounds.height >= 1)
				{
					filterInstance.updateBitmaps(contentBounds);

					if(unmasked)
					{
						var contentBitmap:BitmapData = renderer.graphicstoBitmapData(content.canvas.graphics, filterInstance._bmp1);
						if(contentBitmap != null)
						{
							var target:BitmapData = filterInstance._filterFrame.parent.bitmap;
							target.fillRect(target.rect, 0);
							target.copyPixels(contentBitmap, new Rectangle(0, 0, Math.ceil(contentBounds.width), Math.ceil(contentBounds.height)), new Point(0, 0));
						}
					}

					// only the area where they overlap can be visible
					var visibleArea:Rectangle = contentBounds.intersection(maskBounds);
					if(!unmasked && visibleArea.width >= 1 && visibleArea.height >= 1)
					{
						var contentBitmap:BitmapData = renderer.graphicstoBitmapData(content.canvas.graphics, filterInstance._bmp1);
						var maskBitmap:BitmapData = renderer.graphicstoBitmapData(mask.canvas.graphics);
						if(contentBitmap != null && maskBitmap != null)
						{
							var source:Rectangle = new Rectangle(Math.round(visibleArea.x - contentBounds.x), Math.round(visibleArea.y - contentBounds.y),
								Math.floor(visibleArea.width), Math.floor(visibleArea.height));

							// for lime the alpha point is what gets added to a source pixel's position to find its pixel on the mask
							var maskOffset:Point = new Point(Math.round(contentBounds.x - maskBounds.x), Math.round(contentBounds.y - maskBounds.y));

							var target:BitmapData = filterInstance._filterFrame.parent.bitmap;
							target.copyPixels(contentBitmap, source, new Point(source.x, source.y), maskBitmap, maskOffset, false);
						}
						if(maskBitmap != null) maskBitmap.dispose();
					}
				}
				else if(filterInstance._filterFrame != null)
				{
					// nothing to show, clears what was there before
					var target:BitmapData = filterInstance._filterFrame.parent.bitmap;
					target.fillRect(target.rect, 0);
				}

			}

			filterInstance._filterMatrix.translate(contentBounds.x, contentBounds.y);

			content.clearDrawStack();
			content.canvas.graphics.clear();
			mask.clearDrawStack();
			mask.canvas.graphics.clear();

			_maskedLayers.set(layer, layer._currFrame);
		}
	}

	/**
	 * The library's `renderFilter()` for what has filters or a blend mode, without reading anything back from the graphics card: its own
	 * read the picture back twice for each one, each time it moved, and sent it there again. The game waits for the card to finish all it
	 * was asked for each time it reads: a scarecrow far back on a stage, with a filter that's barely seen, had a phone at 15 frames a second.
	 *
	 * What's drawn is the same. The picture is drawn right where the filters need it, and goes from one bitmap to another with each step
	 * of them, ending on the one that's shown.
	 */
	@:access(openfl.display.DisplayObject)
	@:access(openfl.display.OpenGLRenderer)
	@:access(flixel.FlxCamera)
	@:access(openfl.display.Graphics)
	@:access(flxanimate.display.FlxAnimateFilterRenderer)
	function filtersOnGPU(filterInstance:IFilterable, filters:Array<BitmapFilter>, renderer:FlxAnimateFilterRenderer):Bool
	{
		if(masksOnCPU || renderer == null || renderer.renderer == null || renderer.renderer.__context3D == null) return false;

		var content:FlxCamera = filterInstance._filterCamera;
		content.render();
		var bounds:Rectangle = content.canvas.getBounds(null);
		if(bounds.width <= 0 || bounds.height <= 0 || content.canvas.graphics.__bounds == null)
		{
			if(filterInstance._filterFrame != null) clearOnGPU(renderer, filterInstance._filterFrame.parent.bitmap);
		}
		else
		{
			var spread:Rectangle = filterSpread(filters);
			var target:BitmapData = pictureFor(filterInstance, bounds.width + spread.width, bounds.height + spread.height);
			drawFiltered(renderer, content.canvas.graphics, filters, spread, target);

			var place:Rectangle = new Rectangle();
			content.canvas.__getBounds(place, filterInstance._filterMatrix);
			filterInstance._filterMatrix.translate(Math.round(place.x + spread.x), Math.round(place.y + spread.y));
		}
		content.clearDrawStack();
		content.canvas.graphics.clear();
		return true;
	}

	// How far those filters go past what they're on: where it starts (`x`, `y`) and how much bigger it gets
	@:access(openfl.filters.BitmapFilter)
	@:access(openfl.geom.Rectangle)
	static function filterSpread(filters:Array<BitmapFilter>):Rectangle
	{
		var spread:Rectangle = new Rectangle();
		if(filters != null)
			for (filter in filters)
				spread.__expand(-filter.__leftExtension, -filter.__topExtension, filter.__leftExtension + filter.__rightExtension,
					filter.__topExtension + filter.__bottomExtension);
		return spread;
	}

	// Draws something with those filters on `target`
	@:access(openfl.display.OpenGLRenderer)
	@:access(openfl.filters.BitmapFilter)
	@:access(openfl.display.BitmapData)
	@:access(flxanimate.display.FlxAnimateFilterRenderer)
	static function drawFiltered(renderer:FlxAnimateFilterRenderer, graphics:openfl.display.Graphics, filters:Array<BitmapFilter>, spread:Rectangle, target:BitmapData):Void
	{
		var passes:Int = 0;
		var keepsPicture:Bool = false;
		if(filters != null)
		{
			for (filter in filters)
			{
				passes += filter.__numShaderPasses;
				if(filter.__preserveObject) keepsPicture = true;
			}
		}

		// (all the same size: some filters read two of them at the same place)
		var other:BitmapData = (passes > 0) ? stepPicture(target.width, target.height) : null;
		var kept:BitmapData = keepsPicture ? stepPicture(target.width, target.height) : null;

		var current:BitmapData = (passes % 2 == 0) ? target : other;
		drawOnGPU(renderer, graphics, current, Math.abs(spread.x), Math.abs(spread.y));
		if(passes < 1) return;

		var gl = renderer.renderer;
		for (filter in filters)
		{
			if(filter.__preserveObject)
			{
				gl.__setBlendMode(NORMAL);
				gl.__setRenderTarget(kept);
				gl.__renderFilterPass(current, gl.__defaultDisplayShader, filter.__smooth);
			}
			for (pass in 0...filter.__numShaderPasses)
			{
				var next:BitmapData = (current == target) ? other : target;
				gl.__setBlendMode(filter.__shaderBlendMode);
				gl.__setRenderTarget(next);
				gl.__renderFilterPass(current, filter.__initShader(gl, pass, filter.__preserveObject ? kept : null), filter.__smooth);
				current = next;
			}
			filter.__renderDirty = false;
		}
		gl.__setBlendMode(NORMAL);
		if(backend.FrameProfile.enabled) backend.FrameProfile.amount('        filter steps', passes);
	}

	// ------------------------------------------------------------------------------------------
	// The pictures filters, blends and masks are made on. They're only on the graphics card: each one had a copy in the RAM too, and
	// each keyframe with a filter had three of its own, kept until the song ended
	// ------------------------------------------------------------------------------------------

	static inline var STEPS_KEPT:Int = 6;
	static var _steps:Array<BitmapData> = [];
	static var _stepsTaken:Array<BitmapData> = [];
	static var _toFree:Array<FlxGraphic> = [];
	static var _freeing:Bool = false;

	static function makePicture(width:Int, height:Int):BitmapData
	{
		var picture = backend.GpuBitmap.create(width, height);
		return picture != null ? picture : new BitmapData(width, height, true, 0);
	}

	// One that's needed only until the filters being made are done, any atlas uses it again
	@:access(openfl.display.BitmapData)
	static function stepPicture(width:Int, height:Int):BitmapData
	{
		var found:BitmapData = null;
		for (picture in _steps)
			if(picture.width == width && picture.height == height && !_stepsTaken.contains(picture)) { found = picture; break; }

		if(found != null) _steps.remove(found);
		else
		{
			if(!_freeing) startFreeing();
			if(_steps.length >= STEPS_KEPT)
				for (picture in _steps)
					if(!_stepsTaken.contains(picture)) { _steps.remove(picture); freePicture(picture); break; }
			found = makePicture(width, height);
		}
		_steps.push(found);
		_stepsTaken.push(found);
		return found;
	}

	@:access(openfl.display.BitmapData)
	static function freePicture(picture:BitmapData):Void
	{
		if(picture.__texture != null) picture.__texture.dispose();
		picture.dispose();
	}

	static function startFreeing():Void
	{
		_freeing = true;
		// (what's drawn is only sent to the graphics card at the end of the frame: until then it may still be waiting there)
		FlxG.signals.preDraw.add(function()
		{
			if(_toFree.length < 1) return;
			for (graphic in _toFree)
			{
				if(graphic.bitmap != null) freePicture(graphic.bitmap);
				graphic.destroy();
			}
			_toFree.resize(0);
		});
		FlxG.signals.preStateSwitch.add(function()
		{
			for (picture in _steps) freePicture(picture);
			_steps.resize(0);
			_stepsTaken.resize(0);
		});
	}

	// The one something with filters is shown with, made bigger when it doesn't fit
	@:access(flixel.graphics.frames.FlxFrame)
	@:access(flxanimate.animate.SymbolParameters)
	function pictureFor(filterInstance:IFilterable, width:Float, height:Float):BitmapData
	{
		var frame = filterInstance._filterFrame;
		var last:BitmapData = (frame != null && frame.parent != null) ? frame.parent.bitmap : null;
		if(last != null && last.width >= width && last.height >= height) return last;

		if(last != null)
		{
			// (it's of something that changes size: with room to spare, not to make another each time it grows)
			width = Math.max(width * 1.25, last.width);
			height = Math.max(height * 1.25, last.height);
			_toFree.push(frame.parent);
		}
		if(!_freeing) startFreeing();

		var limit:Int = backend.TextureQuality.maxTextureSize();
		var wide:Int = Std.int(Math.max(1, Math.min(limit, Math.ceil(width / 32) * 32)));
		var tall:Int = Std.int(Math.max(1, Math.min(limit, Math.ceil(height / 32) * 32)));
		var graphic:FlxGraphic = FlxGraphic.fromBitmapData(makePicture(wide, tall), false, null, false);
		graphic.persist = true;
		graphic.destroyOnNoUse = false;

		if(frame == null) frame = new flixel.graphics.frames.FlxFrame(null);
		frame.parent = graphic;
		frame.frame = new FlxRect(0, 0, wide, tall);
		frame.sourceSize.set(wide, tall);
		frame.cacheFrameMatrix();
		filterInstance._filterFrame = frame;

		var symbol:flxanimate.animate.SymbolParameters = Std.downcast(filterInstance, flxanimate.animate.SymbolParameters);
		if(symbol != null) keepWithin(symbol);
		return graphic.bitmap;
	}

	// Each keyframe of a symbol has a picture of its own. The ones that aren't on the screen are let go when they add up to too much,
	// and are made again if they come back
	static inline var PICTURES_LIMIT:Int = #if mobile 32 #else 96 #end * 1024 * 1024;
	var _pictures:Array<flxanimate.animate.SymbolParameters> = [];

	@:access(flxanimate.animate.SymbolParameters)
	function keepWithin(symbol:flxanimate.animate.SymbolParameters):Void
	{
		symbol._shownAt = FlxG.game.ticks;
		if(!_pictures.contains(symbol)) _pictures.push(symbol);

		inline function sizeOf(kept:flxanimate.animate.SymbolParameters):Int
			return (kept._filterFrame != null && kept._filterFrame.parent != null) ? kept._filterFrame.parent.width * kept._filterFrame.parent.height * 4 : 0;

		var total:Int = 0;
		for (kept in _pictures) total += sizeOf(kept);
		var i:Int = 0;
		while(total > PICTURES_LIMIT && i < _pictures.length)
		{
			var kept = _pictures[i];
			if(kept == symbol || kept._shownAt == FlxG.game.ticks) { i++; continue; }
			total -= sizeOf(kept);
			if(kept._filterFrame != null)
			{
				_toFree.push(kept._filterFrame.parent);
				kept._filterFrame = null;
				kept._renderDirty = true;
			}
			_pictures.splice(i, 1);
		}
	}

	/**
	 * Filters that only make the colors brighter or change their contrast ("Adjust Color" with no hue or saturation), turned into the
	 * color of what has them: the same look, with nothing drawn on a bitmap of its own first. Done once, when the atlas is loaded.
	 */
	@:access(flxanimate.animate.FlxKeyFrame)
	@:access(flxanimate.animate.SymbolParameters)
	@:access(flxanimate.animate.FlxLayer)
	@:access(flxanimate.animate.FlxElement)
	@:access(flxanimate.effects.FlxColorEffect)
	function foldColorFilters():Void
	{
		if(masksOnCPU == null) masksOnCPU = backend.DirectPlay.has('cpumasks');
		if(anim == null || anim.symbolDictionary == null || masksOnCPU) return;

		var plain:Map<String, Bool> = [];
		for (symbol in anim.symbolDictionary)
		{
			if(symbol == null || symbol.timeline == null) continue;
			for (layer in symbol.timeline.getList())
			{
				if(layer._keyframes == null) continue;
				for (keyFrame in layer._keyframes)
				{
					if(keyFrame.filters != null && layer.type == Normal)
					{
						var color:ColorTransform = colorOfFilters(keyFrame.filters);
						if(color != null && isSolid(keyFrame.colorEffect) && isPlainFrame(keyFrame, plain, 0))
						{
							keyFrame.colorEffect = addToEffect(keyFrame.colorEffect, color);
							keyFrame.filters = null;
							keyFrame._cacheAsBitmap = false;
						}
					}
					for (element in keyFrame._elements)
					{
						var inside = element.symbol;
						if(inside == null || inside.filters == null) continue;
						var color:ColorTransform = colorOfFilters(inside.filters);
						if(color == null || !isSolid(inside.colorEffect) || !isPlainSymbol(inside.name, plain, 0)) continue;
						inside.colorEffect = addToEffect(inside.colorEffect, color);
						inside.filters = null;
					}
				}
			}
		}
	}

	// What those filters do to a color, null if it's more than that
	static function colorOfFilters(filters:Array<BitmapFilter>):ColorTransform
	{
		var all:ColorTransform = new ColorTransform();
		for (filter in filters)
		{
			var colors:openfl.filters.ColorMatrixFilter = Std.downcast(filter, openfl.filters.ColorMatrixFilter);
			var m:Array<Float> = (colors != null) ? colors.matrix : null;
			if(m == null || m.length < 20) return null;
			for (row in 0...4)
				for (column in 0...4)
					if(row != column && Math.abs(m[row * 5 + column]) > 0.0001) return null;

			var next:ColorTransform = new ColorTransform(m[0], m[6], m[12], m[18], m[4], m[9], m[14], m[19]);
			next.concat(all);
			all = next;
		}
		return all;
	}

	// (what's see-through was made one picture by the filter first, its pieces would show through one another)
	static function isSolid(effect:flxanimate.effects.FlxColorEffect):Bool
	{
		if(effect == null) return true;
		var color:ColorTransform = @:privateAccess effect.__create();
		return color == null || (color.alphaMultiplier >= 1 && color.alphaOffset >= 0);
	}

	static function addToEffect(effect:flxanimate.effects.FlxColorEffect, color:ColorTransform):flxanimate.effects.FlxColorEffect
	{
		var all:ColorTransform = new ColorTransform();
		if(effect != null) all.concat(@:privateAccess effect.__create());
		all.concat(color);
		return new flxanimate.effects.FlxAdvanced(all);
	}

	// If nothing in a symbol blends, masks or has other filters: then coloring its pieces is the same as coloring it whole
	function isPlainSymbol(name:String, known:Map<String, Bool>, depth:Int):Bool
	{
		if(name == null || depth > 24) return false;
		if(known.exists(name)) return known.get(name);

		var plain:Bool = true;
		var symbol = anim.symbolDictionary.get(name);
		if(symbol != null && symbol.timeline != null)
		{
			for (layer in symbol.timeline.getList())
			{
				if(layer.type != Normal) plain = false;
				else if(@:privateAccess layer._keyframes != null)
				{
					for (keyFrame in @:privateAccess layer._keyframes)
						if((keyFrame.filters != null && colorOfFilters(keyFrame.filters) == null) || !isPlainFrame(keyFrame, known, depth)) { plain = false; break; }
				}
				if(!plain) break;
			}
		}
		known.set(name, plain);
		return plain;
	}

	@:access(flxanimate.animate.FlxKeyFrame)
	@:access(flxanimate.animate.SymbolParameters)
	@:access(flxanimate.animate.FlxLayer)
	@:access(flxanimate.animate.FlxElement)
	@:access(flxanimate.effects.FlxColorEffect)
	function isPlainFrame(keyFrame:FlxKeyFrame, known:Map<String, Bool>, depth:Int):Bool
	{
		for (element in keyFrame._elements)
		{
			var inside = element.symbol;
			if(inside == null) continue;
			if((inside.blendMode != null && inside.blendMode != NORMAL) || cameraBlendOf(element) > -1 || inside._cacheAsBitmap
				|| (inside.filters != null && colorOfFilters(inside.filters) == null) || !isPlainSymbol(inside.name, known, depth + 1)) return false;
		}
		return true;
	}

	// The masked layer's look made on the graphics card (see `_renderFilter()`). False when it can't be done there
	@:access(openfl.display.OpenGLRenderer)
	@:access(openfl.display3D.Context3D)
	@:access(openfl.display.BitmapData)
	@:access(openfl.display.Graphics)
	@:access(flxanimate.display.FlxAnimateFilterRenderer)
	function maskOnGPU(filterInstance:IFilterable, renderer:FlxAnimateFilterRenderer, content:FlxCamera, mask:FlxCamera,
		contentBounds:Rectangle, maskBounds:Rectangle, unmasked:Bool, filters:Array<BitmapFilter>, spread:Rectangle):Bool
	{
		if(masksOnCPU || renderer == null || renderer.renderer == null || renderer.renderer.__context3D == null) return false;

		if(contentBounds.width < 1 || contentBounds.height < 1)
		{
			if(filterInstance._filterFrame != null) clearOnGPU(renderer, filterInstance._filterFrame.parent.bitmap);
			return true;
		}

		var target:BitmapData = pictureFor(filterInstance, contentBounds.width, contentBounds.height);

		var visibleArea:Rectangle = contentBounds.intersection(maskBounds);
		if(unmasked)
		{
			drawFiltered(renderer, content.canvas.graphics, filters, spread, target);
		}
		else if(visibleArea.width >= 1 && visibleArea.height >= 1)
		{
			var layerBitmap:BitmapData = stepPicture(target.width, target.height);
			var maskBitmap:BitmapData = stepPicture(Math.ceil(maskBounds.width / 64) * 64, Math.ceil(maskBounds.height / 64) * 64);
			drawFiltered(renderer, content.canvas.graphics, filters, spread, layerBitmap);
			drawOnGPU(renderer, mask.canvas.graphics, maskBitmap);

			if(maskShader == null) maskShader = new AtlasMaskShader();
			maskShader.setup(layerBitmap, maskBitmap, Math.round(contentBounds.x - maskBounds.x), Math.round(contentBounds.y - maskBounds.y));
			var gl = renderer.renderer;
			gl.setShader(gl.__defaultShader);
			gl.__setRenderTarget(target);
			target.getTexture(gl.__context3D);
			layerBitmap.__renderTransform.identity();
			gl.__renderFilterPass(layerBitmap, maskShader, false);
			maskShader.maskBitmap.input = null;
			keepTexture(target);
		}
		else clearOnGPU(renderer, target);
		return true;
	}

	static var maskShader:AtlasMaskShader = null;
	static var masksOnCPU:Null<Bool> = null;
	// Draws what a camera has on a bitmap on the graphics card, cleared first, at its top left corner (graphicstoBitmapData() without
	// reading it back)
	@:access(openfl.display.OpenGLRenderer)
	@:access(openfl.display3D.Context3D)
	@:access(openfl.display.BitmapData)
	@:access(openfl.display.Graphics)
	@:access(openfl.display.DisplayObject)
	@:access(openfl.geom.ColorTransform)
	@:access(openfl.display._internal.Context3DGraphics)
	@:access(flxanimate.display.FlxAnimateFilterRenderer)
	static function drawOnGPU(renderer:FlxAnimateFilterRenderer, gfx:openfl.display.Graphics, target:BitmapData, atX:Float = 0, atY:Float = 0):Void
	{
		var gl = renderer.renderer;
		var context = gl.__context3D;
		gl.__setBlendMode(NORMAL);
		gl.__worldAlpha = 1;
		gl.__worldColorTransform.__identity();
		gl.__worldTransform.identity();
		var cacheRTT = context.__state.renderToTexture;
		var cacheRTTDepthStencil = context.__state.renderToTextureDepthStencil;
		var cacheRTTAntiAlias = context.__state.renderToTextureAntiAlias;
		var cacheRTTSurfaceSelector = context.__state.renderToTextureSurfaceSelector;

		gl.__setRenderTarget(target);
		context.setRenderToTexture(target.getTexture(context));
		context.clear(0, 0, 0, 0, 0, 0, openfl.display3D.Context3DClearMask.COLOR);
		if(gfx != null && gfx.__bounds != null)
		{
			var bounds:Rectangle = gfx.__owner.getBounds(null);
			gl.__worldTransform.translate(atX - bounds.x, atY - bounds.y);
			openfl.display._internal.Context3DGraphics.render(gfx, gl);
			gl.__worldTransform.identity();
		}

		if(cacheRTT != null) context.setRenderToTexture(cacheRTT, cacheRTTDepthStencil, cacheRTTAntiAlias, cacheRTTSurfaceSelector);
		else context.setRenderToBackBuffer();
		keepTexture(target);
	}

	@:access(openfl.display.OpenGLRenderer)
	@:access(openfl.display3D.Context3D)
	@:access(flxanimate.display.FlxAnimateFilterRenderer)
	static function clearOnGPU(renderer:FlxAnimateFilterRenderer, target:BitmapData):Void
	{
		if(target != null) drawOnGPU(renderer, null, target);
	}

	// (what's on the graphics card is the bitmap's picture now: its copy in the RAM, empty, isn't sent over it)
	@:access(openfl.display.BitmapData)
	static inline function keepTexture(bitmap:BitmapData):Void
	{
		if(bitmap.image != null) bitmap.__textureVersion = bitmap.image.version;
	}

	// What's drawn to be kept as a bitmap (masked layers, symbols with filters or blend modes) gets the sprite's shader
	// when that bitmap is put on the screen. Drawing it with the shader as well would use it twice
	override function drawLimb(limb:flixel.graphics.frames.FlxFrame, _matrix:FlxMatrix, ?colorTransform:ColorTransform = null, filterin:Bool = false,
		?blendMode:openfl.display.BlendMode, ?scrollFactor:FlxPoint = null, cameras:Array<FlxCamera> = null)
	{
		if(directBlend != null && (!filterin || _drawingWhole) && (blendMode == null || blendMode == NORMAL)) blendMode = directBlend;

		if(blendLayers != null && !filterin)
		{
			// (on the camera of its own each camera has, which sees the same: everything is worked out for the camera it goes on)
			cameras = [for (camera in ((cameras != null) ? cameras : this.cameras)) blendLayers.exists(camera) ? blendLayers.get(camera) : camera];
		}

		_faintLimb = !filterin && blendLayers == null && backend.FaintSprites.isUnseen(colorTransform, blendMode, shader != null);
		if(!_faintLimb && !filterin) _faintSettled = false;
		if(!filterin || shader == null)
		{
			super.drawLimb(limb, _matrix, colorTransform, filterin, blendMode, scrollFactor, cameras);
			return;
		}

		var kept = shader;
		shader = null;
		super.drawLimb(limb, _matrix, colorTransform, filterin, blendMode, scrollFactor, cameras);
		shader = kept;
	}

	// The images (pages of the atlas) already drawn with an alpha that can't be seen, and how many times (see backend.FaintSprites)
	var _faintLimb:Bool = false;
	var _faintPages:Map<flixel.graphics.FlxGraphic, Int> = null;

	// (the limb is still measured, for the sprite's size: only its drawing is skipped)
	override function limbOnScreen(limb:flixel.graphics.frames.FlxFrame, m:FlxMatrix, ?Camera:FlxCamera = null)
	{
		var seen:Bool = super.limbOnScreen(limb, m, Camera);
		if(!_faintLimb) return seen;

		if(_faintPages == null) _faintPages = [];
		var draws:Int = _faintPages.exists(limb.parent) ? _faintPages.get(limb.parent) : 0;
		if(draws >= backend.FaintSprites.DRAWS) return false;
		_faintSettled = false;
		if(seen) _faintPages.set(limb.parent, draws + 1);
		return seen;
	}

	// How it was the last time it was gone through without being seen
	var _faintSettled:Bool = false;
	var _faintInstance:FlxElement = null;
	var _faintFrame:Int = -1;
	var _faintCameras:Array<FlxCamera> = null;
	var _faintPlace:Array<Float> = null;

	/**
	 * If it can't be seen, everything of it was already drawn once, and it's as it was the last time: going through its tens of pieces
	 * again would only give the size it already has.
	 */
	function isFaintAsBefore():Bool
	{
		if(!(alpha <= backend.FaintSprites.LIMIT) || blendLayers != null || !backend.FaintSprites.isUnseen(colorTransform, directBlend, shader != null))
		{
			_faintSettled = false;
			return false;
		}

		if(_faintPlace == null) _faintPlace = [for (i in 0...6) Math.NaN];
		var mirrored:Float = (flipX ? 1 : 0) + (flipY ? 2 : 0);
		if(_faintSettled && _faintInstance == anim.curInstance && _faintFrame == anim.curFrame && _faintCameras == _cameras && _faintPlace[0] == x
			&& _faintPlace[1] == y && _faintPlace[2] == scale.x && _faintPlace[3] == scale.y && _faintPlace[4] == angle && _faintPlace[5] == mirrored)
			return true;

		_faintInstance = anim.curInstance;
		_faintFrame = anim.curFrame;
		_faintCameras = _cameras;
		_faintPlace[0] = x;
		_faintPlace[1] = y;
		_faintPlace[2] = scale.x;
		_faintPlace[3] = scale.y;
		_faintPlace[4] = angle;
		_faintPlace[5] = mirrored;
		_faintSettled = true; //(until one of its pieces says it isn't, see `limbOnScreen()`)
		return false;
	}

	var _walkedInstance:FlxElement = null;
	var _walkedFrame:Int = -1;
	var _walkedSymbol:String = null;

	// (with the test tool's --perf: the walk through the timeline timed apart from the rest of the animation's update)
	override public function updateAnimation(elapsed:Float)
	{
		if(anim == null) return;
		@:privateAccess
		{
			// (FlxAnim.update(), in two timed parts. While it plays, every symbol and layer is gone through only when the animation is on
			// another frame: at 60 frames a second it's still on the same one more than half of the time, and nothing there had changed)
			var began:Float = haxe.Timer.stamp();
			var instance:FlxElement = anim.curInstance;
			var frame:Int = anim.curFrame;
			if(instance != null && (!anim.isPlaying || anim.finished || instance != _walkedInstance || frame != _walkedFrame || instance.symbol == null
				|| instance.symbol.name != _walkedSymbol))
			{
				_walkedInstance = instance;
				_walkedFrame = frame;
				_walkedSymbol = (instance.symbol != null) ? instance.symbol.name : null;
				anim.curInstance.updateRender(elapsed * anim.timeScale #if (flixel >= "5.5.0") * FlxG.animationTimeScale #end, anim.curFrame, anim.symbolDictionary, anim.swfRender);
			}
			backend.FrameProfile.since('        atlas timeline walk', began);
			began = haxe.Timer.stamp();
			if(anim.frameDelay != 0 && anim.isPlaying && !anim.finished)
			{
				anim._tick += elapsed;
				while(anim._tick > anim.frameDelay)
				{
					(anim.reversed) ? anim.curFrame-- : anim.curFrame++;
					anim.curSymbol.fireCallbacks();
					anim.onFrame.dispatch(anim.curFrame);
					anim._tick -= anim.frameDelay;
				}
				if(anim.loopType != flxanimate.data.AnimationData.Loop.SingleFrame && anim.curFrame == (anim.reversed ? 0 : anim.length - 1))
				{
					if(anim.loopType == flxanimate.data.AnimationData.Loop.PlayOnce) anim.pause();
					anim.onComplete.dispatch();
				}
			}
			backend.FrameProfile.since('        atlas frames and callbacks', began);
		}
	}

	// (under a video, see backend.VideoCover: its pieces, tens of them, were all worked out before each one saw that its camera is off)
	function onVisibleCamera():Bool
	{
		for (camera in cameras) if(camera != null && camera.exists && camera.visible) return true;
		return false;
	}

	override function draw()
	{
		if(anim.curInstance == null || anim.curSymbol == null) return;
		if(backend.VideoCover.drawing && !onVisibleCamera()) return;
		if(isFaintAsBefore()) return;

		// A masked layer keeps a single bitmap for all of its keyframes, and the library only makes it again for the keyframes
		// it flagged while updating. Flagging every keyframe but the one the bitmap was made for makes sure it's never shown on another one
		@:privateAccess
		for (layer => rendered in _maskedLayers)
		{
			if(layer._keyframes == null) continue;

			for (keyFrame in layer._keyframes)
				if(keyFrame != rendered)
					keyFrame._renderDirty = true;
		}

		if(flipWidth == null && flipHeight == null)
		{
			super.draw();
			return;
		}

		// The library's own, with the size given for mirroring
		_matrix.identity();
		if(flipX)
		{
			_matrix.a *= -1;
			_matrix.tx += (flipWidth != null) ? flipWidth : width;
		}
		if(flipY)
		{
			_matrix.d *= -1;
			_matrix.ty += (flipHeight != null) ? flipHeight : height;
		}

		_flashRect.setEmpty();
		parseElement(anim.curInstance, _matrix, colorTransform, cameras, scrollFactor);

		width = _flashRect.width;
		height = _flashRect.height;
		frameWidth = Math.round(width);
		frameHeight = Math.round(height);

		relativeX = _flashRect.x - x;
		relativeY = _flashRect.y - y;
	}

	/**
	 * Draws another moment of the atlas than the one it's on, which it goes back to right after (see `objects.AtlasGhost`).
	 */
	public function drawPose(instance:FlxElement, frame:Int, ?paint:objects.GhostPaint):Void
	{
		if(anim == null || instance == null) return;

		// (as one image, on textures of its own: the atlas's is the one of what it's showing)
		var ownGraphic:FlxGraphic = _wholeGraphic;
		var ownFrame:flixel.graphics.frames.FlxFrame = wholeFrame;
		if(paint != null)
		{
			_wholeGraphic = paint.wholeGraphic;
			wholeFrame = paint.wholeFrame;
			_ghostPaint = paint;
		}

		var shown:FlxElement = anim.curInstance;
		var shownFrame:Int = anim.curFrame;

		anim.curInstance = instance;
		var lastFrame:Int = anim.curFrame;
		anim.curFrame = frame;
		instance.updateRender(0, anim.curFrame, anim.symbolDictionary, anim.swfRender);
		draw();

		anim.curFrame = lastFrame;
		anim.curInstance = shown;
		anim.curFrame = shownFrame;
		if(shown != null) shown.updateRender(0, shownFrame, anim.symbolDictionary, anim.swfRender);

		if(paint != null)
		{
			paint.wholeGraphic = _wholeGraphic;
			paint.wholeFrame = wholeFrame;
			_wholeGraphic = ownGraphic;
			wholeFrame = ownFrame;
			_ghostPaint = null;
		}
	}
	var _ghostPaint:objects.GhostPaint = null;

	// ------------------------------------------------------------------------------------------
	// The whole atlas on a texture of its own
	// ------------------------------------------------------------------------------------------

	/**
	 * Draws the atlas on a texture of its own first, and that texture on the screen as if it was a single image.
	 *
	 * Each piece of an atlas is drawn by itself otherwise, and what's done to the sprite is done to every piece: a shader that lights
	 * the edges of a character lights the edges of each arm, eye and strand of hair, and a see-through sprite shows its pieces
	 * through one another. It's what V-Slice's library has under the same name (`FlxAnimate.useRenderTexture`), and with its rule:
	 * only while the sprite has something that needs it (a shader, or not being fully opaque).
	 */
	public var useRenderTexture:Bool = false;

	/**
	 * The part of that texture the atlas was last drawn on, null if it never was.
	 */
	public var wholeFrame(default, null):flixel.graphics.frames.FlxFrame = null;

	// (bigger than this and it's drawn piece by piece, as if it was off)
	static inline var WHOLE_MAX_SIZE:Int = 4096;

	var _wholeCamera:FlxCamera = null;
	var _wholeGraphic:FlxGraphic = null;
	var _wholeMatrix:FlxMatrix = new FlxMatrix();
	var _drawingWhole:Bool = false;

	inline function wantsRenderTexture():Bool
	{
		return useRenderTexture && (shader != null || alpha < 1);
	}

	/**
	 * Draws an instance of the atlas (the one on the screen) on the texture, and the texture where the instance would have been.
	 * False if it couldn't be done, and so nothing was drawn.
	 */
	function drawWhole(instance:FlxElement, m:FlxMatrix, color:ColorTransform, cameras:Array<FlxCamera>):Bool
	{
		if(cameras == null) cameras = this.cameras;
		if(_wholeCamera == null) _wholeCamera = new FlxCamera(0, 0, 0, 0, 1);

		// Its pieces, as they are on the symbol's own coordinates (what's set on the sprite is for the texture as a whole)
		@:privateAccess _wholeCamera.clearDrawStack();
		_wholeCamera.canvas.graphics.clear();

		_wholeMatrix.identity();
		_drawingWhole = true;
		super.parseElement(instance, _wholeMatrix, new ColorTransform(), {instance: instance}, [_wholeCamera]);
		_drawingWhole = false;

		@:privateAccess _wholeCamera.render();
		var bounds:Rectangle = _wholeCamera.canvas.getBounds(null);
		var wide:Int = Math.ceil(bounds.width);
		var tall:Int = Math.ceil(bounds.height);

		var drawn:Bool = (wide >= 1 && tall >= 1 && wide <= WHOLE_MAX_SIZE && tall <= WHOLE_MAX_SIZE);
		if(drawn)
		{
			// (with room to spare: the size changes on every frame of an animation, and a texture isn't cheap to make)
			if(_wholeGraphic == null || _wholeGraphic.bitmap == null || _wholeGraphic.width < wide || _wholeGraphic.height < tall)
			{
				var newWidth:Int = Std.int(Math.min(WHOLE_MAX_SIZE, Math.max(Math.ceil(wide * 1.25), (_wholeGraphic != null) ? _wholeGraphic.width : 0)));
				var newHeight:Int = Std.int(Math.min(WHOLE_MAX_SIZE, Math.max(Math.ceil(tall * 1.25), (_wholeGraphic != null) ? _wholeGraphic.height : 0)));

				_wholeGraphic = FlxDestroyUtil.destroy(_wholeGraphic);
				_wholeGraphic = FlxGraphic.fromBitmapData(makePicture(newWidth, newHeight), false, null, false);
				_wholeGraphic.persist = true;
				_wholeGraphic.destroyOnNoUse = false;
				wholeFrame = null;
			}
			drawn = _renderWhole(_wholeCamera.canvas.graphics, _wholeGraphic.bitmap, bounds);
		}

		@:privateAccess _wholeCamera.clearDrawStack();
		_wholeCamera.canvas.graphics.clear();
		if(!drawn) return (wide < 1 || tall < 1); //(nothing to show is not a failure)

		@:privateAccess
		{
			if(wholeFrame == null) wholeFrame = new flixel.graphics.frames.FlxFrame(_wholeGraphic);
			if(wholeFrame.frame == null || wholeFrame.frame.width != wide || wholeFrame.frame.height != tall)
			{
				wholeFrame.frame = new FlxRect(0, 0, wide, tall);
				wholeFrame.sourceSize.set(wide, tall);
				wholeFrame.cacheFrameMatrix();
			}
		}

		var tint:ColorTransform = new ColorTransform();
		@:privateAccess
		{
			tint.__copyFrom(color);
			if(instance.symbol.colorEffect != null) tint.concat(instance.symbol.colorEffect.c_Transform);
		}

		_wholeMatrix.setTo(1, 0, 0, 1, bounds.x, bounds.y);
		_wholeMatrix.concat(m);
		var painted:flixel.graphics.frames.FlxFrame = (_ghostPaint != null && shader != null) ? _ghostPaint.paint(wholeFrame, shader, antialiasing) : null;
		if(painted != null)
		{
			var kept = shader;
			shader = null;
			drawLimb(painted, _wholeMatrix, tint, false, instance.symbol.blendMode, cameras);
			shader = kept;
			return true;
		}
		drawLimb(wholeFrame, _wholeMatrix, tint, false, instance.symbol.blendMode, cameras);
		return true;
	}

	/**
	 * Draws what the atlas shows right now on a bitmap's texture (for `stamp()`, which on V-Slice can take an atlas): `prepare` is
	 * given the size of what it shows and returns the bitmap to draw on, from the top left of that. False if nothing was drawn.
	 */
	public function renderCurrent(prepare:Int->Int->BitmapData):Bool
	{
		if(anim == null || anim.curInstance == null || anim.curInstance.symbol == null) return false;
		if(_wholeCamera == null) _wholeCamera = new FlxCamera(0, 0, 0, 0, 1);

		@:privateAccess _wholeCamera.clearDrawStack();
		_wholeCamera.canvas.graphics.clear();
		_wholeMatrix.identity();
		_drawingWhole = true;
		super.parseElement(anim.curInstance, _wholeMatrix, new ColorTransform(), {instance: anim.curInstance}, [_wholeCamera]);
		_drawingWhole = false;
		@:privateAccess _wholeCamera.render();

		var bounds:Rectangle = _wholeCamera.canvas.getBounds(null);
		var wide:Int = Math.ceil(bounds.width);
		var tall:Int = Math.ceil(bounds.height);
		var drawn:Bool = false;
		if(wide >= 1 && tall >= 1 && wide <= WHOLE_MAX_SIZE && tall <= WHOLE_MAX_SIZE)
		{
			var target:BitmapData = prepare(wide, tall);
			if(target != null) drawn = _renderWhole(_wholeCamera.canvas.graphics, target, bounds);
		}

		@:privateAccess _wholeCamera.clearDrawStack();
		_wholeCamera.canvas.graphics.clear();
		return drawn;
	}

	function _renderWhole(graphics:openfl.display.Graphics, target:BitmapData, bounds:Rectangle, atX:Float = 0, atY:Float = 0, clear:Bool = true):Bool
		return _renderWith(@:privateAccess renderer.renderer, graphics, target, bounds, atX, atY, clear);

	/** The same, for what isn't an atlas (see `objects.GhostPaint`). */
	static function renderOn(graphics:openfl.display.Graphics, target:BitmapData, bounds:Rectangle):Bool
	{
		if(_sharedRenderer == null) _sharedRenderer = new flxanimate.display.FlxAnimateFilterRenderer();
		return _renderWith(@:privateAccess _sharedRenderer.renderer, graphics, target, bounds, 0, 0, true);
	}
	static var _sharedRenderer:flxanimate.display.FlxAnimateFilterRenderer = null;

	// What a camera had drawn on it, on a bitmap's texture: the texture only, the bitmap's own pixels are left as they were
	// (reading them back from the graphics card on every frame is what makes the library's own way of doing this slow)
	@:access(openfl.display.OpenGLRenderer)
	@:access(openfl.display3D.Context3D)
	@:access(openfl.display.Graphics)
	@:access(openfl.display.BitmapData)
	@:access(openfl.geom.ColorTransform)
	@:access(flxanimate.display.FlxAnimateFilterRenderer)
	@:access(openfl.display.Stage)
	@:access(openfl.display._internal.Context3DGraphics)
	static function _renderWith(drawer:openfl.display.OpenGLRenderer, graphics:openfl.display.Graphics, target:BitmapData, bounds:Rectangle, atX:Float, atY:Float, clear:Bool):Bool
	{
		if(drawer == null || graphics.__bounds == null) return false;

		var context = drawer.__context3D;
		var texture = target.getTexture(context);
		if(context == null || texture == null) return false;

		var lastTarget = context.__state.renderToTexture;
		var lastDepthStencil = context.__state.renderToTextureDepthStencil;
		var lastAntiAlias = context.__state.renderToTextureAntiAlias;
		var lastSurface = context.__state.renderToTextureSurfaceSelector;
		// (the screen's last clip is still set, the size of the window: what went past it on the texture was lost)
		var lastScissor:Rectangle = context.__state.scissorEnabled ? context.__state.scissorRectangle.clone() : null;
		context.setScissorRectangle(null);

		// (see `renderFilter()`)
		_forgetRendererState(drawer);

		drawer.__setBlendMode(NORMAL);
		drawer.__worldAlpha = 1;
		drawer.__worldColorTransform.__identity();
		drawer.__worldTransform.identity();
		drawer.__worldTransform.translate(atX - bounds.x, atY - bounds.y);

		drawer.__setRenderTarget(target);
		context.setRenderToTexture(texture);
		if(clear) context.clear(0, 0, 0, 0, 1, 0, openfl.display3D.Context3DClearMask.COLOR);
		openfl.display._internal.Context3DGraphics.render(graphics, drawer);

		drawer.__worldTransform.identity();

		if(lastTarget != null) context.setRenderToTexture(lastTarget, lastDepthStencil, lastAntiAlias, lastSurface);
		else context.setRenderToBackBuffer();
		context.setScissorRectangle(lastScissor);

		_forgetRendererState(Std.downcast(FlxG.stage.__renderer, openfl.display.OpenGLRenderer));
		return true;
	}

	override function destroy()
	{
		returnSymbols();
		_maskedLayers = [];
		_pictures = [];
		_symbolCameras = FlxDestroyUtil.destroyArray(_symbolCameras);
		wholeFrame = null;
		_wholeGraphic = FlxDestroyUtil.destroy(_wholeGraphic);
		_wholeCamera = FlxDestroyUtil.destroy(_wholeCamera);

		try
		{
			super.destroy();
		}
		catch(e:haxe.Exception)
		{
			anim.curInstance = FlxDestroyUtil.destroy(anim.curInstance);
			anim.stageInstance = FlxDestroyUtil.destroy(anim.stageInstance);
			//anim.metadata = FlxDestroyUtil.destroy(anim.metadata);
			if(anim.metadata != null) anim.metadata.destroy(); //(none when no atlas was loaded: a spritesheet DJ)
			anim.symbolDictionary = null;
		}
	}

	function _removeBOM(str:String) //Removes BOM byte order indicator
	{
		if (str.charCodeAt(0) == 0xFEFF) str = str.substr(1); //myData = myData.substr(2);
		return str;
	}

	function _getText(path:String):String
	{
		#if sys
		if(FileSystem.exists(path)) return File.getContent(path);
		#end
		return OpenFlAssets.exists(path, TEXT) ? OpenFlAssets.getText(path) : null;
	}

	function _getGraphic(path:String):FlxGraphic
	{
		path = backend.ClassicBF.file(path);
		var graphic:FlxGraphic = FlxG.bitmap.get(path);
		if(graphic != null) return graphic;

		var bitmap:BitmapData = null;
		#if sys
		// (the spritemaps of a mod made for phones are ".astc" images, see backend.AstcDecoder)
		var astc:String = backend.AstcDecoder.astcOf(path);
		var dds:String = backend.DdsDecoder.ddsOf(path); //(or ".dds" ones, see backend.DdsDecoder)
		if(FileSystem.exists(path)) bitmap = backend.AstcDecoder.bitmapFromAnyFile(path, true);
		else if(astc != null && FileSystem.exists(astc)) bitmap = backend.AstcDecoder.bitmapFromFile(astc, true);
		else if(dds != null && FileSystem.exists(dds)) bitmap = backend.DdsDecoder.bitmapFromFile(dds);
		else
		#end
		if(OpenFlAssets.exists(path, IMAGE)) bitmap = OpenFlAssets.getBitmapData(path);

		// (an ".astc" spritemap that went to the graphics card as it is: sent there again if the phone throws away what was on it)
		// (the Texture Quality option, and smaller than the graphics card's limit: V-Slice's spritemaps are often 8192 pixels)
		// (and GPU Caching: these are the biggest images of a mod)
		if(bitmap != null)
		{
			var onCard:Bool = @:privateAccess (bitmap.image == null && bitmap.__texture != null);
			if(onCard || backend.TextureQuality.lighten(bitmap) || backend.Paths.onlyOnGPU(bitmap))
			{
				var file:String = path;
				#if sys
				if(!FileSystem.exists(path)) file = (astc != null && FileSystem.exists(astc)) ? astc : (dds != null && FileSystem.exists(dds)) ? dds : path;
				#end
				backend.Paths.keepOnGPU(path, file, bitmap);
			}
		}
		return (bitmap != null) ? FlxGraphic.fromBitmapData(bitmap, false, path) : null;
	}

	public function pauseAnimation()
	{
		if(anim.curInstance == null || anim.curSymbol == null) return;
		anim.pause();
	}
	public function resumeAnimation()
	{
		if(anim.curInstance == null || anim.curSymbol == null) return;
		anim.play();
	}
	// ------------------------------------------------------------------------------------------
	// An atlas as a spritesheet
	// ------------------------------------------------------------------------------------------

	static var bakedSheets:Map<String, FlxAtlasFrames> = [];

	/**
	 * If these frames are an atlas made into a spritesheet by `bakeLabels()`: their pictures are named after the atlas' frame labels,
	 * and an animation of a label takes the pictures of that label only ("Left Confirm" is not "Left Confirm Hold").
	 */
	public static function isBaked(frames:flixel.graphics.frames.FlxFramesCollection):Bool
	{
		if(frames == null) return false;
		for (baked in bakedSheets) if(baked == frames) return true;
		return false;
	}

	/**
	 * The names of the pictures of a frame label of a sheet made by `bakeLabels()`, in order.
	 */
	public static function bakedLabelFrames(frames:flixel.graphics.frames.FlxFramesCollection, label:String):Array<String>
	{
		var names:Array<String> = [];
		if(frames == null || label == null) return names;
		for (frame in frames.frames)
		{
			var name:String = frame.name;
			if(name != null && name.length == label.length + 4 && StringTools.startsWith(name, label) && Std.parseInt(name.substr(label.length)) != null)
				names.push(name);
		}
		names.sort(function(a, b) return (a < b) ? -1 : ((a > b) ? 1 : 0));
		return names;
	}

	/**
	 * Draws every frame of the main timeline of an atlas on one texture, as the pictures of a spritesheet named after the frame labels
	 * they're under ("Left Static0000", "Left Confirm0003"...), all of the same size with the atlas' coordinates kept: like the
	 * spritesheet the atlas would have been exported as. V-Slice 0.9's note styles can have receptors (and other parts) that are
	 * atlases ("renderType": "animateatlas"), and what the engine has for them plays spritesheets. Made once for each atlas.
	 * Null if it can't be done (no frame labels, nothing drawn, too big, or no graphics card renderer).
	 */
	public static function bakeLabels(folder:String):FlxAtlasFrames
	{
		var key:String = folder + #if MODS_ALLOWED '|' + Mods.currentModDirectory + #end '';
		var cached:FlxAtlasFrames = bakedSheets.get(key);
		if(cached != null && cached.parent != null && cached.parent.bitmap != null) return cached;

		var sprite:PsychFlxAnimate = new PsychFlxAnimate();
		var result:FlxAtlasFrames = null;
		try
		{
			Paths.loadAnimateAtlas(sprite, folder);
			result = sprite._bakeLabels();
		}
		catch(e:Dynamic)
		{
			trace('Couldn\'t make the atlas "$folder" a spritesheet: $e');
			result = null;
		}
		sprite.destroy();

		if(result != null) bakedSheets.set(key, result);
		return result;
	}

	function _bakeFrame(instance:FlxElement, frame:Int):Rectangle
	{
		@:privateAccess _wholeCamera.clearDrawStack();
		_wholeCamera.canvas.graphics.clear();
		instance.updateRender(0, frame, anim.symbolDictionary, anim.swfRender);
		_wholeMatrix.identity();
		_drawingWhole = true;
		super.parseElement(instance, _wholeMatrix, new ColorTransform(), {instance: instance}, [_wholeCamera]);
		_drawingWhole = false;
		@:privateAccess _wholeCamera.render();
		return _wholeCamera.canvas.getBounds(null);
	}

	function _bakeLabels():FlxAtlasFrames
	{
		if(anim == null || anim.stageInstance == null || anim.symbolDictionary == null) return null;
		var main:FlxSymbol = anim.symbolDictionary.get(anim.stageInstance.symbol.name);
		if(main == null || main.timeline == null) return null;

		// The labels and their frames, on every layer
		var labels:Array<{name:String, index:Int, duration:Int}> = [];
		for (layer in main.timeline.getList())
		{
			@:privateAccess
			for (keyframe in layer._keyframes)
				if(keyframe.name != null && keyframe.name.length > 0)
					labels.push({name: keyframe.name, index: keyframe.index, duration: Std.int(Math.max(1, keyframe.duration))});
		}
		if(labels.length < 1) return null;

		if(_wholeCamera == null) _wholeCamera = new FlxCamera(0, 0, 0, 0, 1);
		var instance:FlxElement = anim.stageInstance;
		anim.curInstance = instance;

		// (each frame is drawn on the camera first, where it is on the atlas' coordinates, to know its size and place: see `_bakeFrame()`)

		var length:Int = main.length;
		var bounds:Array<Rectangle> = [];
		var minX:Float = Math.POSITIVE_INFINITY, minY:Float = Math.POSITIVE_INFINITY;
		var maxX:Float = Math.NEGATIVE_INFINITY, maxY:Float = Math.NEGATIVE_INFINITY;
		for (frame in 0...length)
		{
			var rect:Rectangle = _bakeFrame(instance, frame).clone();
			bounds.push(rect);
			if(rect.width < 1 || rect.height < 1) continue;
			minX = Math.min(minX, rect.x);
			minY = Math.min(minY, rect.y);
			maxX = Math.max(maxX, rect.right);
			maxY = Math.max(maxY, rect.bottom);
		}
		if(minX > maxX || minY > maxY) return null;

		// Their places on the texture, in rows
		var places:Array<Point> = [];
		var rowX:Int = 0, rowY:Int = 0, rowTall:Int = 0, wide:Int = 1;
		for (rect in bounds)
		{
			var w:Int = Math.ceil(rect.width) + 2;
			var h:Int = Math.ceil(rect.height) + 2;
			if(rowX + w > WHOLE_MAX_SIZE)
			{
				rowX = 0;
				rowY += rowTall;
				rowTall = 0;
			}
			places.push(new Point(rowX + 1, rowY + 1));
			rowX += w;
			rowTall = Std.int(Math.max(rowTall, h));
			wide = Std.int(Math.max(wide, rowX));
		}
		var tall:Int = rowY + rowTall;
		if(tall > WHOLE_MAX_SIZE || tall < 1) return null;

		var graphic:FlxGraphic = FlxGraphic.fromBitmapData(new BitmapData(wide, tall, true, 0), false, null, false);
		graphic.persist = true;
		graphic.destroyOnNoUse = false;
		for (frame in 0...length)
		{
			var rect:Rectangle = bounds[frame];
			if(rect.width < 1 || rect.height < 1) continue;
			_bakeFrame(instance, frame);
			var drawn:Bool = _renderWhole(_wholeCamera.canvas.graphics, graphic.bitmap, rect, places[frame].x, places[frame].y, frame == 0);
			if(!drawn)
			{
				@:privateAccess _wholeCamera.clearDrawStack();
				_wholeCamera.canvas.graphics.clear();
				graphic.destroy();
				return null;
			}
		}
		@:privateAccess _wholeCamera.clearDrawStack();
		_wholeCamera.canvas.graphics.clear();

		var frames:FlxAtlasFrames = new FlxAtlasFrames(graphic);
		var size:flixel.math.FlxPoint = flixel.math.FlxPoint.get(Math.ceil(maxX - minX), Math.ceil(maxY - minY));
		var empty:FlxRect = FlxRect.get(0, 0, 1, 1);
		for (label in labels)
		{
			for (i in 0...label.duration)
			{
				var frame:Int = label.index + i;
				if(frame >= length) break;
				var rect:Rectangle = bounds[frame];
				var name:String = label.name + StringTools.lpad(Std.string(i), '0', 4);
				if(rect.width < 1 || rect.height < 1)
				{
					frames.addAtlasFrame(empty.copyTo(FlxRect.get()), size.clone(), flixel.math.FlxPoint.get(), name);
					continue;
				}
				var region:FlxRect = FlxRect.get(places[frame].x, places[frame].y, Math.ceil(rect.width), Math.ceil(rect.height));
				frames.addAtlasFrame(region, size.clone(), flixel.math.FlxPoint.get(rect.x - minX, rect.y - minY), name);
			}
		}
		size.put();
		empty.put();
		return frames;
	}
}

/**
 * Cuts a masked layer of a texture atlas by its mask on the graphics card (V-Slice's way, flixel-animate's `MaskShader`): what's
 * drawn keeps the mask's transparency at each pixel, and nothing where the mask has nothing. See `PsychFlxAnimate.renderFilter()`.
 */
class AtlasMaskShader extends GraphicsShader
{
	@:glFragmentSource('
		#pragma header

		uniform sampler2D maskBitmap;
		uniform vec2 maskUVOffset;
		uniform vec2 maskUVScale;

		void main()
		{
			vec2 maskCoord = (openfl_TextureCoordv * maskUVScale) + maskUVOffset;
			if (maskCoord.x < 0.0 || maskCoord.y < 0.0 || maskCoord.x > 1.0 || maskCoord.y > 1.0)
			{
				gl_FragColor = vec4(0.0);
				return;
			}
			float maskAlpha = texture2D(maskBitmap, maskCoord).a;
			if (maskAlpha <= 0.0)
			{
				gl_FragColor = vec4(0.0);
				return;
			}
			gl_FragColor = texture2D(bitmap, openfl_TextureCoordv) * maskAlpha;
		}
	')
	public function new()
	{
		super();
		maskUVOffset.value = [0, 0];
		maskUVScale.value = [1, 1];
	}

	/**
	 * For `content` (the masked layer's bitmap) cut by `mask`, whose top left corner is `offsetX`, `offsetY` pixels up and left of
	 * the content's.
	 */
	public function setup(content:BitmapData, mask:BitmapData, offsetX:Float, offsetY:Float):AtlasMaskShader
	{
		maskBitmap.input = mask;
		maskBitmap.filter = NEAREST;
		maskUVOffset.value[0] = offsetX / mask.width;
		maskUVOffset.value[1] = offsetY / mask.height;
		maskUVScale.value[0] = content.width / mask.width;
		maskUVScale.value[1] = content.height / mask.height;
		return this;
	}
}
