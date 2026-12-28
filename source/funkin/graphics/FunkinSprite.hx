package funkin.graphics;

import flixel.graphics.FlxGraphic;

#if HSCRIPT_ALLOWED
import hxc.HxcInstance;
import hxc.HxcRuntime.IHxcScripted;
#end

/**
 * How a texture atlas is loaded (`loadTextureAtlas(path, library, settings)`), like V-Slice's. The engine reads `applyStageMatrix`
 * and `useRenderTexture`; the rest is for V-Slice's own atlas library.
 */
typedef AtlasSpriteSettings =
{
	@:optional var swfMode:Bool;
	@:optional var cacheOnLoad:Bool;
	@:optional var filterQuality:Dynamic;
	@:optional var spritemaps:Array<Dynamic>;
	@:optional var metadataJson:String;
	@:optional var cacheKey:String;
	@:optional var uniqueInCache:Bool;
	@:optional var onSymbolCreate:Dynamic->Void;
	@:optional var applyStageMatrix:Bool;
	@:optional var useRenderTexture:Bool;
}

/**
 * V-Slice's sprite class: a regular sprite with a layer and shortcuts to load things.
 *
 * Scripts can also extend it (`class MySprite extends FunkinSprite`), what they override of `update`, `draw`, `destroy`, `kill` and `revive`
 * is run by the engine like on a real class.
 */
class FunkinSprite extends FlxSprite #if HSCRIPT_ALLOWED implements IHxcScripted #end
{
	#if HSCRIPT_ALLOWED
	public var __hxc:HxcInstance = null;
	#end

	/**
	 * @param simpleGraphic 	An image for the sprite, like the regular ones take: what `Paths.image()` gives.
	 * @param atlasSettings 	When it's a texture atlas, its settings (V-Slice's: compiled scripts pass all four).
	 */
	public function new(?x:Float = 0, ?y:Float = 0, ?simpleGraphic:Dynamic, ?atlasSettings:Dynamic)
	{
		super(x, y);
		zIndex = 0;
		antialiasing = ClientPrefs.data.antialiasing;

		if(Std.isOfType(simpleGraphic, FlxGraphic) || Std.isOfType(simpleGraphic, openfl.display.BitmapData)) loadGraphic(simpleGraphic);
		else if(Std.isOfType(simpleGraphic, String))
		{
			// (V-Slice's FlxAtlasSprite, which is this class here, takes the folder of a texture atlas:
			// `new FlxAtlasSprite(x, y, Paths.animateAtlas('lyric'))`, YOURSELF's lyrics)
			var key:String = simpleGraphic;
			if(backend.Paths.fileExists('images/$key/Animation.json', TEXT)) loadTextureAtlas(key, null, atlasSettings);
			else loadTexture(key);
		}
	}

	// ------------------------------------------------------------------------------------------
	// Making and loading
	// ------------------------------------------------------------------------------------------

	override public function clone():FunkinSprite
	{
		var copy = new FunkinSprite(x, y);
		copy.frames = frames;
		copy.scale.copyFrom(scale);
		copy.updateHitbox();
		return copy;
	}

	public static function create(x:Float = 0, y:Float = 0, key:String):FunkinSprite
	{
		var sprite:FunkinSprite = new FunkinSprite(x, y);
		sprite.loadTexture(key);
		return sprite;
	}

	/**
	 * Makes a texture atlas, out of its folder inside the images folder. They're a class of their own here: see `objects.AtlasSprite`.
	 */
	public static function createTextureAtlas(x:Float = 0, y:Float = 0, path:String, ?library:Dynamic, ?settings:Dynamic):objects.AtlasSprite
	{
		// (0.9 took the library out: `createTextureAtlas(x, y, key, settings)`, and 0.8's `(x, y, key, library, settings)` still works)
		if(library != null && !Std.isOfType(library, String) && settings == null)
		{
			settings = library;
			library = null;
		}
		var sprite:objects.AtlasSprite = new objects.AtlasSprite(x, y);
		sprite.loadTextureAtlas(path, library, settings);
		return sprite;
	}

	public static function createSparrow(x:Float = 0, y:Float = 0, key:String):FunkinSprite
	{
		var sprite:FunkinSprite = new FunkinSprite(x, y);
		sprite.loadSparrow(key);
		return sprite;
	}

	public static function createPacker(x:Float = 0, y:Float = 0, key:String):FunkinSprite
	{
		var sprite:FunkinSprite = new FunkinSprite(x, y);
		sprite.loadPacker(key);
		return sprite;
	}

	// The cache of older V-Slice versions, which moved to `FunkinMemory` (Twinsomnia's stages load their images with these)
	public static function isTextureCached(key:String):Bool return funkin.FunkinMemory.isTextureCached(key);
	public static function cacheTexture(key:Dynamic):Void funkin.FunkinMemory.cacheTexture(key);
	public static function permanentCacheTexture(key:Dynamic):Void funkin.FunkinMemory.permanentCacheTexture(key);
	public static function cacheSparrow(key:Dynamic):Void funkin.FunkinMemory.cacheTexture(key);
	public static function cachePacker(key:Dynamic):Void funkin.FunkinMemory.cacheTexture(key);
	public static function preparePurgeCache():Void funkin.FunkinMemory.preparePurgeTextureCache();
	public static function purgeCache():Void funkin.FunkinMemory.purgeCache();

	public function loadTexture(key:String):FunkinSprite
	{
		var graphic:FlxGraphic = funkin.Paths.image(key);
		var empty:Bool = (this.graphic == null);
		if(graphic != null) loadGraphic(graphic);
		if(empty) fitMenuPicture(this);
		return this;
	}

	static inline final MENU_PICTURE_WIDTH:Int = 1286; //(V-Slice's)

	/**
	 * The backgrounds of the engine's menus are wider than V-Slice's, for wide windows. A sprite a script makes with one of them shows the
	 * middle (the right of the engine's own drawing, see backend.MenuPicture), the size of V-Slice's: scripts stretch it to a width, and the whole one didn't reach the top and the bottom of the screen.
	 * (The menus' own sprites, which scripts give another picture and then theirs back, keep the whole one. Mods' pictures aren't touched)
	 */
	public static function fitMenuPicture(sprite:FlxSprite):Void
	{
		var graphic:FlxGraphic = sprite.graphic;
		if(graphic == null || graphic.key == null || graphic.width <= MENU_PICTURE_WIDTH || sprite.frameWidth != graphic.width) return;
		if(!backend.MenuPicture.isGames(graphic)) return;
		var left:Int = graphic.width - MENU_PICTURE_WIDTH;
		if(!backend.MenuPicture.isEngines(graphic)) left = Std.int(left / 2);
		sprite.frames = flixel.graphics.frames.FlxImageFrame.fromRectangle(graphic,
			flixel.math.FlxRect.get(left, 0, MENU_PICTURE_WIDTH, graphic.height));
	}

	public function loadSparrow(key:String, modId:String = ''):FunkinSprite
	{
		// (`modId`, 0.9: the atlas of that mod)
		var sparrow = funkin.Paths.getSparrowAtlas(key, null, modId);
		if(sparrow != null) frames = sparrow;
		return this;
	}

	public function loadPacker(key:String, modId:String = ''):FunkinSprite
	{
		var packer = funkin.Paths.getPackerAtlas(key, null, modId);
		if(packer != null) frames = packer;
		return this;
	}

	// ------------------------------------------------------------------------------------------
	// Texture atlases
	// ------------------------------------------------------------------------------------------

	/**
	 * The texture atlas the sprite shows, once it loaded one. On V-Slice any sprite can be a texture atlas; here those are a class of their own
	 * (`objects.AtlasSprite`), which this sprite keeps and draws in its place, where it is and with its scale, colors, shader and the rest.
	 * To scripts its animations are the sprite's own `animation` and `anim` (see backend.VSliceScripts.setupRuntime()).
	 */
	public var atlas(default, null):objects.AtlasSprite = null;

	/**
	 * If it's a texture atlas (V-Slice's sprites are flixel-animate's, which says it like this).
	 */
	public var isAnimate(get, never):Bool;
	function get_isAnimate():Bool return atlas != null;

	/**
	 * Its texture atlas' "applyStageMatrix" (see `objects.AtlasSprite.applyStageMatrix`), which V-Slice's sprites have themselves.
	 */
	public var applyStageMatrix(get, set):Bool;
	function get_applyStageMatrix():Bool return atlas != null && atlas.applyStageMatrix;
	function set_applyStageMatrix(value:Bool):Bool
	{
		if(atlas != null) atlas.applyStageMatrix = value;
		return value;
	}

	/**
	 * If the texture atlas is drawn whole on a texture of its own before going on the screen (see `PsychFlxAnimate.useRenderTexture`).
	 * One of V-Slice's atlas settings, which its scripts and its shaders also turn on by themselves.
	 */
	public var useRenderTexture:Bool = false;

	// Size of what the atlas shows, without the sprite's scale
	var atlasWidth:Float = 0;
	var atlasHeight:Float = 0;

	/**
	 * What plays the sprite's animations. V-Slice's sprites have it under this name as well.
	 */
	public var anim(get, never):Dynamic;
	function get_anim():Dynamic return (atlas != null) ? atlas.player : animation;

	/**
	 * Makes the sprite a texture atlas, out of its folder inside of the images one.
	 */
	public function loadTextureAtlas(path:String, ?library:Dynamic, ?settings:Dynamic, modId:String = ''):FunkinSprite
	{
		if(path == null) return this;
		// (as `createTextureAtlas()`: settings where the library was)
		if(library != null && !Std.isOfType(library, String) && settings == null)
		{
			settings = library;
			library = null;
		}

		if(atlas == null) atlas = new objects.AtlasSprite();
		// (`modId`, 0.9: the atlas of that mod)
		funkin.Paths.fromMod(modId, () -> atlas.loadTextureAtlas(path, library, settings));
		if(settings != null && Reflect.field(settings, 'useRenderTexture') == true) useRenderTexture = true;
		if(atlas.loaded)
		{
			atlasWidth = atlas.width;
			atlasHeight = atlas.height;
			updateHitbox();
		}
		return this;
	}

	/**
	 * Name of the main symbol of the sprite's texture atlas, the one that has its whole timeline.
	 */
	public function getDefaultSymbol():String
	{
		return (atlas != null) ? atlas.defaultSymbol : '';
	}

	override function updateHitbox():Void
	{
		if(atlas == null || !atlas.loaded)
		{
			super.updateHitbox();
			return;
		}

		// the same a regular sprite does, with the size of what the atlas shows as its frame
		width = Math.abs(scale.x) * atlasWidth;
		height = Math.abs(scale.y) * atlasHeight;

		// (the ones placed like on their file grow from the sprite's position, there's nothing to make up for)
		if(atlas.applyStageMatrix) offset.set(0, 0);
		else offset.set(-0.5 * (width - atlasWidth), -0.5 * (height - atlasHeight));
	}

	function drawAtlas():Void
	{
		if(!atlas.loaded) return;

		atlas.x = x - offset.x;
		atlas.y = y - offset.y;
		atlas.scale.copyFrom(scale);
		atlas.scrollFactor.copyFrom(scrollFactor);
		atlas.angle = angle;
		atlas.alpha = alpha;
		atlas.color = color;
		atlas.flipX = flipX;
		atlas.flipY = flipY;
		atlas.shader = shader;
		atlas.useRenderTexture = useRenderTexture;
		atlas.blend = blend;
		atlas.antialiasing = antialiasing;
		@:privateAccess atlas._cameras = _cameras;
		atlas.draw();
	}

	public function makeSolidColor(width:Int, height:Int, color:FlxColor = FlxColor.WHITE):FunkinSprite
	{
		// (like V-Slice's: a 2x2 graphic scaled to half the size. Scripts that change the scale afterwards count on it, their
		// "scale.y = FlxG.height / 2" covering the whole screen)
		frames = solidColorGraphic(color).imageFrame;
		scale.set(width / 2.0, height / 2.0);
		updateHitbox();
		return this;
	}

	/**
	 * The 2x2 graphic of a color `makeSolidColor()` uses, shared by every sprite of that color as on V-Slice.
	 */
	public static function solidColorGraphic(color:FlxColor):flixel.graphics.FlxGraphic
	{
		return FlxG.bitmap.create(2, 2, color, false, 'solid#${color.toHexString(true, false)}');
	}

	// ------------------------------------------------------------------------------------------
	// Animations
	// ------------------------------------------------------------------------------------------

	public function hasAnimation(name:String):Bool
	{
		return (atlas != null) ? atlas.player.exists(name) : animation.exists(name);
	}

	public function getCurrentAnimation():String
	{
		if(atlas != null) return atlas.player.name;
		return (animation.curAnim != null) ? animation.curAnim.name : '';
	}

	public function isAnimationFinished():Bool
	{
		if(atlas != null) return atlas.player.finished;
		return animation.curAnim == null || animation.curAnim.finished;
	}

	public function playAnimation(name:String, restart:Bool = false, ignoreOther:Bool = false, reversed:Bool = false):Void
	{
		if(atlas != null)
		{
			if(atlas.player.exists(name)) atlas.player.play(name, restart, reversed);
		}
		else if(animation.exists(name)) animation.play(name, restart, reversed);
	}

	// ------------------------------------------------------------------------------------------
	// What scripts can override
	// ------------------------------------------------------------------------------------------

	// Runs the script's version of a function, returns false if there's no script or it doesn't have one
	function callScript(name:String, ?args:Array<Dynamic>):Bool
	{
		#if HSCRIPT_ALLOWED
		if(__hxc != null && __hxc.hasMethod(name) && !__hxc.inSuperCall(name))
		{
			__hxc.call(name, args);
			return true;
		}
		#end
		return false;
	}

	override function update(elapsed:Float):Void
	{
		if(!callScript('update', [elapsed])) __super_update(elapsed);
	}

	override function draw():Void
	{
		if(!callScript('draw')) __super_draw();
	}

	override function destroy():Void
	{
		if(!callScript('destroy')) __super_destroy();
	}

	override function kill():Void
	{
		if(!callScript('kill')) super.kill();
	}

	override function revive():Void
	{
		if(!callScript('revive')) super.revive();
	}

	// What `super.update(elapsed)` and the others run when called from a script
	public function __super_update(elapsed:Float):Void
	{
		super.update(elapsed);
		if(atlas != null) atlas.update(elapsed);
		if(effects != null)
			for (effect in effects)
				if(effect != null) effect.update(elapsed);
	}

	public function __super_draw():Void
	{
		if(atlas != null)
		{
			drawAtlas();
			return;
		}

		if(filters != null && filters.length > 0 && frame != null)
		{
			drawFiltered();
			return;
		}

		// Blend modes the game can't draw by itself (overlay, hue...) are done by the cameras, like V-Slice's do with every sprite
		// (backend.CameraBlend): drawn on a camera of their own, then mixed with what's under them. VS Vamp's flash of blood is overlay
		var mode:Int = (blend != null) ? cast blend : -1;
		if(mode < 0 || !backend.CameraBlend.supports(mode))
		{
			super.draw();
			return;
		}

		@:privateAccess var keptCameras:Array<flixel.FlxCamera> = _cameras;
		var keptBlend = blend;
		var layers:Array<{camera:flixel.FlxCamera, layer:flixel.FlxCamera}> = [];
		for (camera in cameras)
			if(camera != null && camera.visible && camera.exists)
				layers.push({camera: camera, layer: backend.CameraBlend.layerFor(camera)});

		blend = null;
		cameras = [for (pair in layers) pair.layer];
		super.draw();
		@:privateAccess _cameras = keptCameras;
		blend = keptBlend;

		for (pair in layers)
			backend.CameraBlend.blend(pair.camera, pair.layer, mode);
	}

	/**
	 * The texture atlases V-Slice's `Paths.getAnimateAtlas()` gave, by their frames: a sprite given those frames loads the atlas whole, its
	 * animations too, like V-Slice's sprites given an atlas' frames (`sprite.frames = Paths.getAnimateAtlas(key)`).
	 */
	public static var atlasesOfFrames:haxe.ds.ObjectMap<Dynamic, Dynamic> = new haxe.ds.ObjectMap();

	override function set_frames(value:flixel.graphics.frames.FlxFramesCollection):flixel.graphics.frames.FlxFramesCollection
	{
		var source:Dynamic = (value != null) ? atlasesOfFrames.get(value) : null;
		if(source != null)
		{
			loadTextureAtlas(source.key, source.library, source.settings);
			return value;
		}
		return super.set_frames(value);
	}

	public function __super_destroy():Void
	{
		if(effects != null)
			for (effect in effects)
				if(effect != null) effect.destroy();
		clearFiltered();
		atlas = flixel.util.FlxDestroyUtil.destroy(atlas);
		super.destroy();
	}
	public function __super_kill():Void super.kill();
	public function __super_revive():Void super.revive();

	// ------------------------------------------------------------------------------------------
	// More of V-Slice's functions
	// ------------------------------------------------------------------------------------------

	public function getDefaultAtlasSettings():Dynamic
	{
		return {swfMode: false, cacheOnLoad: false, filterQuality: 1, applyStageMatrix: false, useRenderTexture: false};
	}

	public function getSymbolElements(symbol:String):Array<Dynamic>
	{
		return (atlas != null) ? cast atlas.getSymbolElements(symbol) : [];
	}

	public function getFirstElement(symbol:String):Dynamic
	{
		return (atlas != null) ? atlas.getFirstElement(symbol) : null;
	}

	public function scaleElement(element:Dynamic, scale:Float, positionOffset:Float = 0, scaleEverything:Bool = false):Void
	{
		if(atlas != null && element != null) atlas.scaleElement(element, scale, positionOffset, scaleEverything);
	}

	// The frames of the atlas' symbols with something on their name, for things to be put on them (see `SpriteElement`)
	public function getFramesWithKeyword(keyword:String):Array<Dynamic>
	{
		return (atlas != null) ? cast atlas.getFramesWithKeyword(keyword) : [];
	}

	/**
	 * Swaps the image a symbol of the texture atlas shows, wherever it is (null puts the original back). It's given an image, a bitmap
	 * or the path of a file.
	 */
	public function replaceSymbolGraphic(symbol:String, ?graphic:Dynamic, ?adjustScale:Bool = true):Void
	{
		if(atlas == null) return;

		var image:FlxGraphic = null;
		if(Std.isOfType(graphic, FlxGraphic)) image = graphic;
		else if(Std.isOfType(graphic, openfl.display.BitmapData)) image = FlxG.bitmap.add(cast(graphic, openfl.display.BitmapData));
		else if(Std.isOfType(graphic, String))
		{
			image = FlxG.bitmap.get(graphic);
			if(image == null)
			{
				var bitmap:openfl.display.BitmapData = funkin.Assets.getBitmapData(graphic);
				if(bitmap != null) image = FlxG.bitmap.add(bitmap, false, graphic);
			}
		}
		if(graphic != null && image == null) return;

		atlas.replaceSymbolGraphic(symbol, image, adjustScale != false);
	}

	/**
	 * A frame label of the texture atlas (V-Slice's), from the symbol it's playing: its `name`, the frame it starts on (`index`) and how
	 * many frames it lasts (`duration`). Null if there's none, or it isn't a texture atlas.
	 */
	public function getFrameLabel(name:String, ?timeline:Dynamic):Dynamic
	{
		if(atlas == null || name == null || atlas.anim == null) return null;
		// (the symbol playing, then the main one, where the labels of the timeline are)
		var symbols:Array<Dynamic> = [];
		try symbols.push(atlas.anim.curSymbol) catch(e:Dynamic) {}
		if(atlas.anim.symbolDictionary != null) symbols.push(atlas.anim.symbolDictionary.get(atlas.defaultSymbol));
		for (symbol in symbols)
		{
			if(symbol == null) continue;
			var labels:Array<Dynamic> = null;
			try labels = symbol.getFrameLabels() catch(e:Dynamic) {}
			if(labels != null) for (label in labels) if(label != null && label.name == name) return label;
		}
		return null;
	}

	/**
	 * A texture of the graphics card as what the sprite shows (V-Slice's), copied to an image first.
	 */
	public function loadTextureBase(input:openfl.display3D.textures.TextureBase):FunkinSprite
	{
		var bitmap:openfl.display.BitmapData = (input != null) ? funkin.graphics.framebuffer.FixedBitmapData.fromTexture(input) : null;
		if(bitmap == null)
		{
			FlxG.log.warn('loadTextureBase - input resulted in null bitmap! $input');
			return null;
		}
		return loadBitmapData(bitmap);
	}

	// ------------------------------------------------------------------------------------------
	// Filters (V-Slice's: blur, glow, shadow... of OpenFL, on the sprite alone)
	// ------------------------------------------------------------------------------------------

	/**
	 * Filters of OpenFL drawn on the sprite (V-Slice's). Here its picture is filtered on an image of its own every frame, with room around
	 * it for what the filters spread out (a glow, a blur), and drawn in its place: on the regular sprites, not on texture atlases.
	 */
	public var filters(default, set):Array<openfl.filters.BitmapFilter> = null;
	function set_filters(value:Array<openfl.filters.BitmapFilter>):Array<openfl.filters.BitmapFilter>
	{
		filters = value;
		if(value == null || value.length < 1) clearFiltered();
		return value;
	}

	public var filtered:Bool = false;
	public var filterOffsets:Array<Float> = [0, 0];
	var filteredSprite:FlxSprite;
	var filterRenderer:funkin.graphics.framebuffer.FunkinFilterRenderer;

	function clearFiltered():Void
	{
		filteredSprite = flixel.util.FlxDestroyUtil.destroy(filteredSprite);
		if(filterRenderer != null) filterRenderer.destroy();
		filterRenderer = null;
		filtered = false;
	}

	function drawFiltered():Void
	{
		if(filterRenderer == null) filterRenderer = new funkin.graphics.framebuffer.FunkinFilterRenderer(this);
		filterRenderer.applyFilters();
		if(!filtered) return;
		if(filteredSprite == null) filteredSprite = new FlxSprite();
		if(filteredSprite.graphic != filterRenderer.graphic) filteredSprite.loadGraphic(filterRenderer.graphic);
		var left = -filterOffsets[0];
		var top = -filterOffsets[1];

		// (the frame's flips are on its picture already)
		var sprite:FlxSprite = filteredSprite;
		sprite.setPosition(x, y);
		sprite.offset.set(offset.x + left, offset.y + top);
		sprite.origin.set(origin.x + left, origin.y + top);
		sprite.scale.copyFrom(scale);
		sprite.scrollFactor.copyFrom(scrollFactor);
		sprite.angle = angle;
		sprite.alpha = alpha;
		sprite.color = color;
		sprite.blend = blend;
		sprite.shader = shader;
		sprite.antialiasing = antialiasing;
		@:privateAccess sprite._cameras = _cameras;
		sprite.draw();
	}

	public function getFrameLabelList():Array<String>
	{
		return (atlas != null) ? atlas.player.getFrameLabelNames() : [];
	}

	public function listAnimations():Array<String>
	{
		if(atlas != null) return atlas.player.getNameList();
		return (animation != null) ? animation.getNameList() : [];
	}

	public function isAnimationDynamic(id:String):Bool
	{
		if(atlas != null) return atlas.player.hasAnimation(id);

		var data = (animation != null) ? animation.getByName(id) : null;
		return data != null && data.numFrames > 1;
	}

	/**
	 * An image that's already loaded as what the sprite shows.
	 */
	public function loadBitmapData(input:openfl.display.BitmapData, cache:Bool = true):FunkinSprite
	{
		if(input != null) loadGraphic(flixel.graphics.FlxGraphic.fromBitmapData(input, false, null, cache));
		return this;
	}

	// (V-Slice loads it on another thread and shows it when it's ready, here it's there right away. 0.8 gives the image's key, 0.9 its
	// whole path: `Paths.image('x')`)
	public function loadTextureAsync(key:Dynamic, fade:Bool = false):lime.app.Future<FlxGraphic>
	{
		var graphic:FlxGraphic = null;
		if(Std.isOfType(key, String)) loadTexture(key);
		else
		{
			graphic = funkin.assets.Assets.getFlxGraphic(key);
			if(graphic != null) loadGraphic(graphic);
		}
		if(fade)
		{
			alpha = 0;
			FlxTween.tween(this, {alpha: 1}, 0.25);
		}
		return lime.app.Future.withValue((graphic != null) ? graphic : this.graphic);
	}

	// (0.9's ways of loading an atlas on another thread: here they're loaded right away, and the future is already done)
	public function loadAtlasAsync(key:String, renderType:String = 'animateatlas', ?settings:Dynamic, modId:String = ''):lime.app.Future<FunkinSprite>
	{
		return switch((renderType != null) ? renderType.toLowerCase() : 'animateatlas')
		{
			case 'sparrow': loadSparrowAsync(key, modId);
			case 'packer': loadPackerAsync(key, modId);
			default: loadTextureAtlasAsync(key, settings, modId);
		}
	}

	public function loadTextureAtlasAsync(key:String, ?settings:Dynamic, modId:String = ''):lime.app.Future<FunkinSprite>
	{
		if(key == null) return cast lime.app.Future.withError('Null path specified for loadTextureAtlasAsync()!');
		return lime.app.Future.withValue(loadTextureAtlas(key, null, settings, modId));
	}

	public function loadSparrowAsync(key:String, modId:String = ''):lime.app.Future<FunkinSprite>
		return lime.app.Future.withValue(loadSparrow(key, modId));

	public function loadPackerAsync(key:String, modId:String = ''):lime.app.Future<FunkinSprite>
		return lime.app.Future.withValue(loadPacker(key, modId));

	/**
	 * How many frames an animation has (0.9), 0 when there's no such animation.
	 */
	public function getAnimationLength(name:String):Int
	{
		// (a texture atlas tells the frames of the animation it's playing)
		if(atlas != null) return (atlas.player.exists(name)) ? atlas.player.numFrames : 0;
		var found:flixel.animation.FlxAnimation = animation.getByName(name);
		return (found != null) ? found.numFrames : 0;
	}

	// ------------------------------------------------------------------------------------------
	// 0.9's effects and virtual camera
	// ------------------------------------------------------------------------------------------

	/**
	 * Things that change the sprite every frame (0.9: `FloatEffect` makes it float up and down), each one running or not.
	 */
	public var effects(default, set):Null<Array<funkin.graphics.effects.FunkinEffect>> = null;
	function set_effects(value:Null<Array<funkin.graphics.effects.FunkinEffect>>):Null<Array<funkin.graphics.effects.FunkinEffect>>
	{
		if(effects != value && value != null)
		{
			effects = value;
			for (effect in effects)
				if(effect != null && effect.parentSprite == null) effect.parentSprite = this;
		}
		return value;
	}

	/**
	 * 0.9 draws the sprite on a texture of its own first with this on. The engine draws it as it is.
	 */
	public var forceRenderTexture:Bool = false;

	public function getFirstEffect(id:String):Null<funkin.graphics.effects.FunkinEffect>
	{
		if(effects != null)
			for (effect in effects)
				if(effect != null && effect.id == id) return effect;
		return null;
	}

	public function stopAllEffects():Void
	{
		if(effects != null)
			for (effect in effects)
				if(effect != null && effect.active) effect.stop();
	}

	public function runAllEffects():Void
	{
		if(effects != null)
			for (effect in effects)
				if(effect != null && !effect.active) effect.run();
	}

	/**
	 * The point of a virtual camera it's drawn from (0.9's camera editor), null for the real one.
	 */
	public var vcamPoint:Null<flixel.math.FlxPoint> = null;

	override function getScreenPosition(?result:flixel.math.FlxPoint, ?camera:flixel.FlxCamera):flixel.math.FlxPoint
	{
		if(vcamPoint == null) return super.getScreenPosition(result, camera);
		if(result == null) result = flixel.math.FlxPoint.get();
		if(camera == null) camera = FlxG.camera;
		result.set(x, y);
		if(pixelPerfectPosition) result.floor();
		return result.subtract((vcamPoint.x * scrollFactor.x) + camera.scroll.x, (vcamPoint.y * scrollFactor.y) + camera.scroll.y);
	}
}
