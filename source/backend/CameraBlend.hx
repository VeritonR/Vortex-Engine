package backend;

import flixel.FlxCamera;
import flixel.graphics.FlxGraphic;
import flixel.graphics.frames.FlxFrame;
import flixel.graphics.tile.FlxDrawBaseItem;
import openfl.Lib;
import openfl.display.BitmapData;
import openfl.display.OpenGLRenderer;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;

/**
 * Blend modes the game can't draw by itself (overlay, hard light, difference, invert), done the way V-Slice's cameras do them
 * (`funkin.graphics.FunkinCamera`, with its "customBlend" shader): what's blended is drawn on a camera of its own (`layerFor()`),
 * then that and what the camera it goes on had so far are put on textures, mixed by the shader and drawn back on it as one picture.
 */
@:access(openfl.display.BitmapData)
@:access(openfl.display.OpenGLRenderer)
@:access(openfl.display.DisplayObject)
@:access(openfl.display.DisplayObjectRenderer)
@:access(openfl.geom.ColorTransform)
@:access(flixel.FlxCamera)
@:access(openfl.display3D.textures.TextureBase)
class CameraBlend
{
	/**
	 * The ones done here, by their number in `openfl.display.BlendMode`: difference, hard light, invert, overlay, and the ones of
	 * V-Slice's version of OpenFL (color dodge, color burn, soft light, exclusion, hue, saturation, color and luminosity). Darken too, like
	 * V-Slice's `FunkinCamera`: the graphics card's takes transparent pixels as black. And lighten on phones, which don't have it.
	 */
	public static final MODES:Array<Int> = [2, #if !desktop 8, #end 3, 5, 6, 11, 15, 16, 17, 18, 19, 20, 21, 22];

	public static function supports(mode:Int):Bool
	{
		return FlxG.renderTile && MODES.contains(mode) && shaderCode() != null;
	}

	// ------------------------------------------------------------------------------------------
	// The cameras the blended things are drawn on
	// ------------------------------------------------------------------------------------------

	static var layers:haxe.ds.ObjectMap<FlxCamera, FlxCamera> = null;
	static var copies:haxe.ds.ObjectMap<FlxCamera, FlxCamera> = null;

	/**
	 * A camera that sees the same as `camera` (its size, zoom and scroll), empty, to draw what's blended on it.
	 */
	public static function layerFor(camera:FlxCamera):FlxCamera
	{
		if(layers == null)
		{
			layers = new haxe.ds.ObjectMap();
			copies = new haxe.ds.ObjectMap();
			FlxG.signals.preStateSwitch.add(clear);
		}
		return mirror(camera, layers);
	}

	static function mirror(camera:FlxCamera, cameras:haxe.ds.ObjectMap<FlxCamera, FlxCamera>):FlxCamera
	{
		// (made with the camera's own starting zoom: where a camera's corner is depends on it, and a mirror made at another one put the
		// copy of what's behind somewhere else than what's blended on a zoomed camera, a square of the wrong picture around it)
		var layer:FlxCamera = cameras.get(camera);
		if(layer != null && layer.initialZoom != camera.initialZoom)
		{
			cameras.remove(camera);
			layer.destroy();
			layer = null;
		}
		if(layer == null)
		{
			layer = new FlxCamera(0, 0, camera.width, camera.height, camera.initialZoom);
			layer.bgColor = 0;
			cameras.set(camera, layer);
		}
		if(layer.width != camera.width || layer.height != camera.height) layer.setSize(camera.width, camera.height);
		layer.updateFlashOffset();
		layer.zoom = camera.zoom;
		layer.updateFlashSpritePosition();
		layer.scroll.copyFrom(camera.scroll);
		layer.pixelPerfectRender = camera.pixelPerfectRender;
		layer.antialiasing = camera.antialiasing;
		layer.clearDrawStack();
		layer.canvas.graphics.clear();
		return layer;
	}

	static function clear():Void
	{
		if(layers == null) return;
		for (layer in layers) layer.destroy();
		for (copy in copies) copy.destroy();
		for (set in textures) if(set != null) set.dispose();
		textures.resize(0);
		lastBlends = new haxe.ds.ObjectMap();
		idleFrames = 0;
		keepCount = 0;
		texturesUsed = 0;
		layers = new haxe.ds.ObjectMap();
		copies = new haxe.ds.ObjectMap();
	}

	// ------------------------------------------------------------------------------------------
	// Mixing them
	// ------------------------------------------------------------------------------------------

	// The textures of each time something was blended on this frame: what's drawn reads them until the frame is shown, so the next
	// one can't use them again (it'd be drawing on a texture that's being read)
	static var textures:Array<BlendTextures> = [];
	static var texturesUsed:Int = 0;
	static var idleFrames:Int = 0;

	// A brief full-screen effect can otherwise keep several large pairs until the song ends, and small ones after it would go on
	// clearing whole-screen textures (slow on a phone). Every so many frames the ones past what was used are freed, and the ones that
	// were much bigger than needed too: they're made again at the right size.
	static inline final WATCHED_FRAMES:Int = 180;
	static var keepCount:Int = 0;
	static function beginFrame():Void
	{
		frameNumber++;
		if(texturesUsed > keepCount) keepCount = texturesUsed;
		if(textures.length > 0 && ++idleFrames >= WATCHED_FRAMES)
		{
			while(textures.length > keepCount)
			{
				var unused = textures.pop();
				if(unused != null) unused.dispose();
			}
			for (i in 0...textures.length)
			{
				var set:BlendTextures = textures[i];
				if(set == null) continue;
				if(roundUp(set.neededWidth) * roundUp(set.neededHeight) * 2 < set.width * set.height)
				{
					set.dispose();
					textures[i] = null;
				}
				set.neededWidth = set.neededHeight = 0;
			}
			idleFrames = 0;
			keepCount = 0;
		}
		texturesUsed = 0;
	}
	static inline function roundUp(size:Int):Int return Math.ceil(size / 128) * 128;

	static var countingFrames:Bool = false;
	static var frameNumber:Int = 0;

	// The last thing blended on each camera: its texture has the camera as it was then, so the next one only adds what came after.
	// Without it each blend drew the whole camera again: three of them over a stage were most of what a song's frame took.
	static var lastBlends:haxe.ds.ObjectMap<FlxCamera, LastBlend> = new haxe.ds.ObjectMap();

	// If the last blend's picture of the camera is from this frame and has all of that area of it
	static function isReusable(last:LastBlend, camera:FlxCamera, left:Int, top:Int, width:Int, height:Int):Bool
	{
		if(last.frame != frameNumber || last.item == null) return false;
		if(left < last.left || top < last.top || left + width > last.left + last.width || top + height > last.top + last.height) return false;
		if(last.scaleX != camera.scaleX * FlxG.scaleMode.scale.x || last.scaleY != camera.scaleY * FlxG.scaleMode.scale.y) return false;

		// (what was drawn is still there: nothing emptied the camera in the middle of the frame)
		var item = camera._headOfDrawStack;
		for (i in 1...last.items)
		{
			if(item == null) return false;
			item = item.next;
		}
		return item == last.item;
	}

	/**
	 * Puts what was drawn on `layer` on `camera`, blended with what's on it so far.
	 *
	 * Only the area of what's blended is mixed: that part of the camera is put on a texture, mixed with what's blended by the shader
	 * and drawn over it again (where nothing is blended the mix is the camera itself, which is left as it was).
	 */
	public static function blend(camera:FlxCamera, layer:FlxCamera, mode:Int):Void
	{
		if(shaderCode() == null || layer._headOfDrawStack == null) return;

		if(!countingFrames)
		{
			countingFrames = true;
			FlxG.signals.preDraw.add(beginFrame);
		}

		// at the size the window shows the camera at, not to lose any detail
		var scaleX:Float = FlxG.scaleMode.scale.x;
		var scaleY:Float = FlxG.scaleMode.scale.y;
		var cameraWidth:Float = camera.width * scaleX;
		var cameraHeight:Float = camera.height * scaleY;

		// where what's blended is on the camera, in the window's pixels from the camera's corner
		layer.render();
		layer.flashSprite.__update(false, true);
		var bounds = layer.canvas.getBounds(layer.flashSprite);
		var left:Int = Std.int(Math.max(0, Math.floor(bounds.x + layer._flashOffset.x) - 2));
		var top:Int = Std.int(Math.max(0, Math.floor(bounds.y + layer._flashOffset.y) - 2));
		var right:Int = Std.int(Math.min(Math.ceil(cameraWidth), Math.ceil(bounds.right + layer._flashOffset.x) + 2));
		var bottom:Int = Std.int(Math.min(Math.ceil(cameraHeight), Math.ceil(bounds.bottom + layer._flashOffset.y) + 2));
		var width:Int = right - left;
		var height:Int = bottom - top;
		if(width < 1 || height < 1)
		{
			layer.clearDrawStack();
			layer.canvas.graphics.clear();
			return;
		}

		// What's put on the textures can be more than that: all that was blended on this camera on the last frame, for the ones that come
		// after this one to go on from its picture
		var last:LastBlend = lastBlends.get(camera);
		if(last == null) lastBlends.set(camera, last = new LastBlend());
		var ownLeft:Int = left, ownTop:Int = top, ownWidth:Int = width, ownHeight:Int = height;
		last.count(frameNumber, left, top, right, bottom);
		if(last.blends < last.blendsBefore && last.worthSharing)
		{
			left = Std.int(Math.min(left, Math.max(0, last.areaBefore[0])));
			top = Std.int(Math.min(top, Math.max(0, last.areaBefore[1])));
			width = Std.int(Math.max(right, Math.min(Math.ceil(cameraWidth), last.areaBefore[2]))) - left;
			height = Std.int(Math.max(bottom, Math.min(Math.ceil(cameraHeight), last.areaBefore[3]))) - top;
		}
		var reused:Bool = isReusable(last, camera, left, top, width, height);
		if(!reused && isReusable(last, camera, ownLeft, ownTop, ownWidth, ownHeight))
		{
			left = ownLeft;
			top = ownTop;
			width = ownWidth;
			height = ownHeight;
			reused = true;
		}

		var set:BlendTextures = textures[texturesUsed];
		if(set == null || set.width < width || set.height < height)
		{
			if(set != null) set.dispose();
			// (a bit bigger than needed, not to make them again each time what's blended grows a little)
			// No need to round beyond the viewport, even for a full-screen blend.
			set = new BlendTextures(Std.int(Math.min(roundUp(width), Math.ceil(cameraWidth))),
				Std.int(Math.min(roundUp(height), Math.ceil(cameraHeight))));
			if(set.background == null || set.source == null)
			{
				set.dispose();
				textures[texturesUsed] = null;
				return;
			}
			textures[texturesUsed] = set;
		}
		if(width > set.neededWidth) set.neededWidth = width;
		if(height > set.neededHeight) set.neededHeight = height;
		texturesUsed++;

		// What the camera has so far, drawn again on a camera of its own (the camera's own drawing is left alone, it's done at the end of
		// the frame like always, with the blend going over that area after it)
		var lastItem:FlxDrawBaseItem<Dynamic> = null;
		var items:Int = 0;
		if(camera._headOfDrawStack == null && camera.bgColor.alpha == 0)
		{
			// This slot can stay transparent across frames until a camera actually draws into it.
			if(!set.emptyBackground) capture(camera, set.background, left, top, true);
			set.emptyBackground = true;
		}
		else
		{
			set.emptyBackground = false;
			var copy:FlxCamera = mirror(camera, copies);
			var item:FlxDrawBaseItem<Dynamic> = camera._headOfDrawStack;
			if(reused)
			{
				// (pixel by pixel, over nothing: it's the same picture)
				copy.drawPixels(partOf(last.set.backgroundGraphic, left - last.left, top - last.top, width, height), null,
					viewMatrix(set.matrix, camera, left, top), null, null, false, null);
				copy._headOfDrawStack.render(copy);
				lastItem = last.item;
				items = last.items;
				item = lastItem.next;
			}
			else copy.fill(camera.bgColor.to24Bit(), camera.useBgAlphaBlending, camera.bgColor.alphaFloat);
			while(item != null)
			{
				item.render(copy);
				lastItem = item;
				items++;
				item = item.next;
			}
			capture(copy, set.background, left, top);
			copy.clearDrawStack();
			copy.canvas.graphics.clear();
		}
		capture(layer, set.source, left, top, false, true);
		layer.clearDrawStack();
		layer.canvas.graphics.clear();

		if(set.mode != mode)
		{
			set.shader.setInt('blendMode', mode);
			set.mode = mode;
		}

		last.frame = frameNumber;
		last.continued = reused;
		last.set = set;
		last.item = lastItem;
		last.items = items;
		last.left = left;
		last.top = top;
		last.width = width;
		last.height = height;
		last.scaleX = camera.scaleX * scaleX;
		last.scaleY = camera.scaleY * scaleY;

		camera.drawPixels(partOf(set.graphic, ownLeft - left, ownTop - top, ownWidth, ownHeight), null, viewMatrix(set.matrix, camera, ownLeft, ownTop), null, null, camera.antialiasing, set.shader);
	}

	static function partOf(graphic:FlxGraphic, x:Int, y:Int, width:Int, height:Int):FlxFrame
	{
		var frame:FlxFrame = graphic.imageFrame.frame;
		var part = frame.frame;
		if(part.x != x || part.y != y || part.width != width || part.height != height)
		{
			frame.frame = part.set(x, y, width, height);
			frame.sourceSize.set(width, height);
		}
		return frame;
	}

	// From a texture's pixels to the camera's view: the window's scale and the zoom undone, from where the view starts
	static function viewMatrix(matrix:flixel.math.FlxMatrix, camera:FlxCamera, left:Int, top:Int):flixel.math.FlxMatrix
	{
		var scaleX:Float = camera.scaleX * FlxG.scaleMode.scale.x;
		var scaleY:Float = camera.scaleY * FlxG.scaleMode.scale.y;
		matrix.identity();
		matrix.scale(1 / scaleX, 1 / scaleY);
		matrix.translate(0.5 * camera.width * (1 - camera.initialZoom / camera.scaleX) + left / scaleX,
			0.5 * camera.height * (1 - camera.initialZoom / camera.scaleY) + top / scaleY);
		return matrix;
	}

	// ------------------------------------------------------------------------------------------
	// Drawing a camera on a texture (V-Slice's `BitmapDataUtil.drawCameraScreen()`)
	// ------------------------------------------------------------------------------------------

	static var _renderer:OpenGLRenderer = null;

	// Draws what was drawn on the camera so far (`render()` already done) on a texture, from that point of it in the window's pixels
	@:allow(render3d.Sprite3D)
	@:access(openfl.display3D.Context3D)
	static function capture(camera:FlxCamera, target:BitmapData, left:Float, top:Float, empty:Bool = false, updated:Bool = false):Void
	{
		if(_renderer == null)
		{
			_renderer = new OpenGLRenderer(FlxG.stage.context3D);
			_renderer.__worldTransform = new Matrix();
			_renderer.__worldColorTransform = new ColorTransform();
		}
		var renderer:OpenGLRenderer = _renderer;

		// Bind once for both the clear and the draw. A first capture no longer needs a dummy draw to create the framebuffer.
		var context = renderer.__context3D;
		var previous = context.__state.renderToTexture;
		var depth = context.__state.renderToTextureDepthStencil;
		var samples = context.__state.renderToTextureAntiAlias;
		var surface = context.__state.renderToTextureSurfaceSelector;
		// Flixel draws flat graphics into these canvases. Keep stencil support for custom display lists.
		var needsStencil = !empty && (camera.canvas.numChildren > 0 || camera.canvas.mask != null);
		context.setRenderToTexture(target.getTexture(context), needsStencil);
		context.clear(0, 0, 0, 0, 0, 0, openfl.display3D.Context3DClearMask.COLOR);
		if(!empty)
		{
			// The blend layer was already updated to measure its bounds.
			if(!updated) camera.flashSprite.__update(false, true);
			renderer.__cleanup();
			renderer.setShader(renderer.__defaultShader);
			renderer.__allowSmoothing = camera.antialiasing;
			renderer.__pixelRatio = Lib.current.stage.window.scale;
			renderer.__worldAlpha = 1 / camera.flashSprite.__worldAlpha;
			renderer.__worldTransform.copyFrom(camera.flashSprite.__renderTransform);
			renderer.__worldTransform.invert();
			renderer.__worldTransform.translate(camera._flashOffset.x - left, camera._flashOffset.y - top);
			renderer.__worldColorTransform.__copyFrom(camera.flashSprite.__worldColorTransform);
			renderer.__worldColorTransform.__invert();
			renderer.__setRenderTarget(target);
			renderer.__render(camera.canvas);
		}
		if(previous != null) context.setRenderToTexture(previous, depth, samples, surface);
		else context.setRenderToBackBuffer();

		// each renderer remembers what it last set on the graphics context and skips setting it again (see `PsychFlxAnimate.renderFilter()`)
		forgetState(renderer);
		forgetState(Std.downcast(FlxG.stage.__renderer, OpenGLRenderer));
	}

	static function forgetState(target:OpenGLRenderer):Void
	{
		if(target == null) return;
		target.__blendMode = null;
		target.__currentShader = null;
		target.__currentShaderBuffer = null;
		target.__currentGraphicsShader = null;
		target.__currentDisplayShader = null;
	}

	// ------------------------------------------------------------------------------------------
	// The shader: V-Slice's, with the picture of what's blended as the one it's drawing
	// ------------------------------------------------------------------------------------------

	static var _shaderCode:String = null;
	static var shaderMissing:Bool = false;

	// (each blend of a frame has a shader of its own: OpenFL only reads what textures a shader has when the frame is shown)
	@:allow(backend.BlendTextures)
	static function shaderCode():String
	{
		if(_shaderCode != null || shaderMissing) return _shaderCode;

		var code:String = shaders.VSliceShaders.VSliceShaderSource.get('customBlend');
		if(code == null || code.indexOf('screenCoord') < 0)
		{
			shaderMissing = true;
			return null;
		}

		// (V-Slice's samples what's blended where it is on the screen, here it's the picture being drawn: the same place)
		code = code.split('flixel_texture2D(sourceSwag, screenCoord)').join('flixel_texture2D(bitmap, openfl_TextureCoordv)');
		_shaderCode = code;
		return _shaderCode;
	}
}

private class LastBlend
{
	public var frame:Int = -1;
	/** If it went on from the one before it. */
	public var continued:Bool = false;
	public var set:BlendTextures;
	/** The last thing of the camera that's on it, and how many there are. */
	public var item:FlxDrawBaseItem<Dynamic>;
	public var items:Int = 0;
	public var left:Int = 0;
	public var top:Int = 0;
	public var width:Int = 0;
	public var height:Int = 0;
	public var scaleX:Float = 1;
	public var scaleY:Float = 1;

	/** How many were blended on the camera so far on this frame and on the last one, and the area all of those of the last one took. */
	public var blends:Int = 0;
	public var blendsBefore:Int = 0;
	public var areaBefore:Array<Int> = [0, 0, 0, 0]; //(left, top, right, bottom)
	var area:Array<Int> = [0, 0, 0, 0];
	var countedFrame:Int = -1;
	var pixels:Float = 0;

	/** If drawing the camera once on that whole area is less than on each one's own: two small ones on opposite corners aren't. */
	public var worthSharing:Bool = false;

	public function new() {}

	public function count(frameNumber:Int, left:Int, top:Int, right:Int, bottom:Int):Void
	{
		if(frameNumber != countedFrame)
		{
			blendsBefore = (countedFrame == frameNumber - 1) ? blends : 0;
			var old:Array<Int> = areaBefore;
			areaBefore = area;
			worthSharing = (area[2] - area[0]) * (area[3] - area[1]) < pixels;
			pixels = 0;
			area = old;
			area[0] = left;
			area[1] = top;
			area[2] = right;
			area[3] = bottom;
			blends = 0;
			countedFrame = frameNumber;
		}
		blends++;
		pixels += (right - left) * (bottom - top);
		if(left < area[0]) area[0] = left;
		if(top < area[1]) area[1] = top;
		if(right > area[2]) area[2] = right;
		if(bottom > area[3]) area[3] = bottom;
	}
}

/**
 * The two textures a blend is made with: what the camera had, and what's blended on it (also as a graphic, to be drawn).
 */
private class BlendTextures
{
	public var width:Int;
	public var height:Int;
	/** The most that was used of it lately. */
	public var neededWidth:Int = 0;
	public var neededHeight:Int = 0;
	public var background:BitmapData;
	public var source:BitmapData;
	public var graphic:FlxGraphic;
	public var backgroundGraphic:FlxGraphic; //(for the next blend, see CameraBlend.reusable())
	public var emptyBackground:Bool = false;
	public var mode:Int = -1;
	public final matrix = new flixel.math.FlxMatrix();
	public var shader:shaders.ErrorHandledShader.ErrorHandledRuntimeShader;

	public function new(width:Int, height:Int)
	{
		this.width = width;
		this.height = height;
		background = GpuBitmap.create(width, height);
		if(background == null) return;
		source = GpuBitmap.create(width, height);
		if(source == null) return;

		graphic = makeGraphic(source);
		backgroundGraphic = makeGraphic(background);
		shader = new shaders.ErrorHandledShader.ErrorHandledRuntimeShader('customBlend', CameraBlend.shaderCode());
		// OpenFL needs both samplers bound. Each belongs to this slot for its entire lifetime.
		shader.setSampler2D('sourceSwag', source);
		shader.setSampler2D('backgroundSwag', background);
	}

	static function makeGraphic(bitmap:BitmapData):FlxGraphic
	{
		var made:FlxGraphic = FlxGraphic.fromBitmapData(bitmap, false, null, false);
		made.persist = true;
		made.destroyOnNoUse = false;
		return made;
	}

	@:access(openfl.display.BitmapData)
	public function dispose():Void
	{
		// These render targets are owned here. BitmapData.dispose() only drops its texture reference.
		for (bitmap in [background, source])
			if(bitmap != null && bitmap.__texture != null) bitmap.__texture.dispose();
		for (made in [graphic, backgroundGraphic])
		{
			if(made == null) continue;
			made.persist = false;
			made.destroy();
		}
		graphic = backgroundGraphic = null;
		for (texture in [background, source])
			if(texture != null) texture.dispose();
		background = source = null;
	}
}
