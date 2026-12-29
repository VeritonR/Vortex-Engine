package render3d;

import flixel.FlxSprite;
import lime.graphics.opengl.GLTexture;
import lime.utils.Float32Array;
import render3d.Math3D;
import render3d.Mesh3D;
import render3d.Node3D;

/**
 * A 2D sprite of the game standing in a 3D scene: a character, a Lua sprite, anything with frames. It shows the sprite's current
 * frame the way the game draws it (its animation, offsets, scale, flip, color and alpha), standing on the node's position by the
 * middle of its feet (the bottom of its hitbox), `pixelSize` scene units for each of its pixels.
 *
 * - `billboard`: "y" turns it around to face the camera while it stands straight (characters), "full" faces the camera fully,
 *   "none" keeps the node's own rotation (a poster on a wall).
 * - `lit`: lights and shadows fall on it (off: its colors as they are, like in 2D).
 * - `updateSprite`: the scene plays the sprite's animation itself, for a sprite that isn't on the screen (made by a script and not
 *   added to it).
 */
class Sprite3D extends Node3D
{
	public var sprite:FlxSprite;
	public var billboard:String = 'y';
	public var pixelSize:Float = 0.01;
	public var lit:Bool = false;
	public var updateSprite:Bool = false;
	/** Where it stands on the sprite: 0.5, 1 is the middle of the bottom of its hitbox (its feet), 0.5, 0.5 its middle. */
	public var anchorX:Float = 0.5;
	public var anchorY:Float = 1;

	public var material(default, null):Material3D;

	/** The quad's matrix this frame (worked out by the scene, in the scene's space). */
	public var quadMatrix(default, null):Float32Array = Mat4.create();

	public function new(sprite:FlxSprite, ?name:String)
	{
		super(name);
		this.sprite = sprite;
		castShadows = true;
		material = new Material3D('sprite');
		material.alphaMode = 'BLEND';
		material.doubleSided = true;
		material.unlit = true;
		material.premultipliedTexture = true;
		material.metallic = 0;
		material.roughness = 1;
	}

	override public function update(elapsed:Float):Void
	{
		if(updateSprite && sprite != null && sprite.exists && sprite.active) sprite.update(elapsed);
		super.update(elapsed);
	}

	/**
	 * Draws the sprite on a texture of its own, as the game draws it, and shows that: what isn't one picture of a spritesheet can't
	 * be shown from its frames (texture atlas characters, made of many pieces), and a sprite's shader is drawn with it that way.
	 * Texture atlases always are; others when this is on.
	 */
	public var snapshot:Bool = false;

	/**
	 * For those drawn on their texture: they stand on the bottom of what's drawn of them the first time (their feet, in the pose
	 * they start in) instead of on the bottom of their box. A texture atlas' box is the size of everything its animations draw,
	 * which goes below its feet (V-Slice's Darnell floated over the floor). Off: on the box, like the others.
	 */
	public var standOnArt:Bool = true;
	var feet:Null<Float> = null;

	// What was drawn of it this frame, on its own texture: where (around its feet, in pixels) and how big the texture is
	var shotTexture:openfl.display3D.textures.RectangleTexture = null;
	var shotBitmap:openfl.display.BitmapData = null;
	var shotWidth:Int = 0;
	var shotHeight:Int = 0;
	var shotReady:Bool = false;
	var shotLeft:Float = 0;
	var shotTop:Float = 0;
	var shotRight:Float = 0;
	var shotBottom:Float = 0;
	// (one camera draws them all, as big as the biggest one needs: it's only made again when it grows)
	static var shotSize:Int = 1024;

	/** If it's drawn from a texture of its own (see `snapshot`). */
	public function needsSnapshot():Bool
	{
		if(sprite == null) return false;
		return snapshot || atlasOf(sprite) != null || sprite.frame == null;
	}

	// The texture atlas a sprite is drawn with, if it's one
	static function atlasOf(sprite:FlxSprite):Dynamic
	{
		#if flxanimate
		var character:objects.Character = Std.downcast(sprite, objects.Character);
		if(character != null) return character.isAnimateAtlas ? character.atlas : null;
		var animate:flxanimate.FlxAnimate = Std.downcast(sprite, flxanimate.FlxAnimate);
		if(animate != null) return animate;
		var funkin:funkin.graphics.FunkinSprite = Std.downcast(sprite, funkin.graphics.FunkinSprite);
		if(funkin != null && funkin.atlas != null) return funkin.atlas;
		#end
		return null;
	}

	static var shotCamera:flixel.FlxCamera = null;
	static var shotCameras:Array<flixel.FlxCamera> = [null];

	/**
	 * Draws the sprite on its texture, before the scene is drawn (OpenFL draws it, which can't happen while the scene has the
	 * graphics card). Called by the scene each frame for the ones that need it.
	 */
	@:access(flixel.FlxCamera)
	public function capture():Void
	{
		shotReady = false;
		if(sprite == null || !sprite.exists || sprite.alpha <= 0 || !GL3D.available()) return;

		// a camera only for this, that's never shown, big enough for the sprite to fit with its feet in the middle
		var size:Int = shotSize;
		if(shotCamera == null || shotCamera.width != size)
		{
			if(shotCamera != null) shotCamera.destroy();
			shotCamera = new flixel.FlxCamera(0, 0, size, size);
			shotCamera.bgColor = flixel.util.FlxColor.TRANSPARENT;
		}
		var camera:flixel.FlxCamera = shotCamera;
		var anchorScreenX:Float = sprite.x + sprite.width * anchorX;
		var anchorScreenY:Float = sprite.y + sprite.height * anchorY;
		camera.scroll.set(anchorScreenX - size / 2, anchorScreenY - size / 2);

		var lastCameras = sprite.cameras;
		var lastVisible:Bool = sprite.visible;
		var lastScrollX:Float = sprite.scrollFactor.x, lastScrollY:Float = sprite.scrollFactor.y;
		shotCameras[0] = camera;
		sprite.cameras = shotCameras;
		sprite.visible = true;
		sprite.scrollFactor.set(1, 1);
		var bounds:flixel.math.FlxRect = null;
		try
		{
			var atlas:Dynamic = atlasOf(sprite);
			if(atlas == null) bounds = sprite.getScreenBounds(null, camera);
			sprite.draw();
			#if flxanimate
			if(atlas != null)
			{
				var drawn:openfl.geom.Rectangle = @:privateAccess (atlas:flxanimate.FlxAnimate)._flashRect;
				if(drawn != null) bounds = flixel.math.FlxRect.get(drawn.x, drawn.y, drawn.width, drawn.height);
			}
			#end
			camera.render();
		}
		catch(e:Dynamic)
		{
			trace('[3D] A sprite could not be drawn for its 3D copy: $e');
		}
		sprite.cameras = lastCameras;
		sprite.visible = lastVisible;
		sprite.scrollFactor.set(lastScrollX, lastScrollY);

		if(bounds != null && bounds.width > 0 && bounds.height > 0)
		{
			// (a sprite reaching past the camera gets a bigger one from the next frame)
			var half:Float = size / 2;
			var needed:Float = Math.max(Math.max(Math.abs(bounds.x - half), Math.abs(bounds.right - half)),
				Math.max(Math.abs(bounds.y - half), Math.abs(bounds.bottom - half)));
			if(needed * 2 + 64 > shotSize && shotSize < GL3D.maxTextureSize())
				shotSize = Std.int(Math.min(GL3D.maxTextureSize(), Math.pow(2, Math.ceil(Math.log(needed * 2 + 64) / Math.log(2)))));

			// (only what's inside of the camera was drawn)
			var left:Float = Math.max(0, Math.floor(bounds.x));
			var top:Float = Math.max(0, Math.floor(bounds.y));
			var right:Float = Math.min(size, Math.ceil(bounds.right));
			var bottom:Float = Math.min(size, Math.ceil(bounds.bottom));
			if(right > left && bottom > top && makeShotTexture(Std.int(right - left), Std.int(bottom - top)))
			{
				backend.CameraBlend.capture(camera, shotBitmap, left, top);
				shotLeft = left - half;
				shotTop = top - half;
				shotRight = right - half;
				shotBottom = bottom - half;
				shotReady = true;
				if(feet == null) feet = shotBottom;
			}
			bounds.put();
		}
		camera.clearDrawStack();
		camera.canvas.graphics.clear();
	}

	// (made bigger as needed, never smaller: a new texture every frame would be slow)
	function makeShotTexture(width:Int, height:Int):Bool
	{
		if(shotTexture != null && width <= shotWidth && height <= shotHeight) return true;
		var newWidth:Int = Std.int(Math.ceil(Math.max(width, shotWidth) / 64) * 64);
		var newHeight:Int = Std.int(Math.ceil(Math.max(height, shotHeight) / 64) * 64);
		disposeShot();
		shotWidth = newWidth;
		shotHeight = newHeight;
		shotTexture = FlxG.stage.context3D.createRectangleTexture(shotWidth, shotHeight, BGRA, false);
		if(shotTexture == null) return false;
		shotBitmap = backend.GpuBitmap.wrap(shotTexture);
		return true;
	}

	function disposeShot():Void
	{
		if(shotTexture != null) shotTexture.dispose();
		if(shotBitmap != null) shotBitmap.dispose();
		shotBitmap = null;
		shotTexture = null;
	}

	/**
	 * Gets it ready to be drawn this frame: the texture and part of it the sprite shows, and where the quad goes. False when
	 * there's nothing to draw.
	 */
	public function prepare(camera:Camera3D):Bool
	{
		if(sprite == null || !sprite.exists || sprite.alpha <= 0) return false;
		material.unlit = !lit;
		if(needsSnapshot()) return shotReady && prepareShot(camera);

		var frame = sprite.frame;
		if(frame == null || frame.parent == null || frame.parent.bitmap == null) return false;

		var texture:GLTexture = textureOf(frame.parent.bitmap, sprite.antialiasing);
		if(texture == null) return false;
		material.baseTexture = texture;

		// the color and alpha the sprite is drawn with
		var color:flixel.util.FlxColor = sprite.color;
		material.red = Math.pow(color.redFloat, 2.2);
		material.green = Math.pow(color.greenFloat, 2.2);
		material.blue = Math.pow(color.blueFloat, 2.2);
		material.alpha = sprite.alpha;

		// the part of the texture: the frame, mirrored with the sprite
		var flip:Bool = sprite.flipX != frame.flipX;
		var uv = frame.uv;
		material.uvOffsetX = flip ? uv.right : uv.left;
		material.uvScaleX = flip ? (uv.left - uv.right) : (uv.right - uv.left);
		material.uvOffsetY = uv.top;
		material.uvScaleY = uv.bottom - uv.top;

		// where its picture is drawn, in the sprite's own pixels: the frame's box, scaled around its origin, moved by its offset
		var fw:Float = sprite.frameWidth;
		var left:Float = frame.offset.x;
		var right:Float = left + frame.frame.width;
		var top:Float = frame.offset.y;
		var bottom:Float = top + frame.frame.height;
		if(flip)
		{
			var mirrored:Float = fw - right;
			right = fw - left;
			left = mirrored;
		}
		var ox:Float = sprite.origin.x, oy:Float = sprite.origin.y;
		var sx:Float = sprite.scale.x, sy:Float = sprite.scale.y;
		inline function screenX(px:Float):Float return sprite.x - sprite.offset.x + ox + (px - ox) * sx;
		inline function screenY(py:Float):Float return sprite.y - sprite.offset.y + oy + (py - oy) * sy;
		var anchorScreenX:Float = sprite.x + sprite.width * anchorX;
		var anchorScreenY:Float = sprite.y + sprite.height * anchorY;

		// (scene units, up being up)
		placeQuad(camera, (screenX(left) - anchorScreenX) * pixelSize, (screenX(right) - anchorScreenX) * pixelSize,
			(anchorScreenY - screenY(bottom)) * pixelSize, (anchorScreenY - screenY(top)) * pixelSize);
		return true;
	}

	function prepareShot(camera:Camera3D):Bool
	{
		var texture:GLTexture = GL3D.prepareOpenFLTexture(shotTexture, sprite.antialiasing);
		if(texture == null) return false;
		material.baseTexture = texture;
		// (its color and alpha are in the picture already)
		material.red = material.green = material.blue = 1;
		material.alpha = 1;
		material.uvOffsetX = 0;
		material.uvOffsetY = 0;
		material.uvScaleX = (shotRight - shotLeft) / shotWidth;
		material.uvScaleY = (shotBottom - shotTop) / shotHeight;
		var lift:Float = (standOnArt && feet != null && anchorY >= 1) ? feet : 0;
		placeQuad(camera, shotLeft * pixelSize, shotRight * pixelSize, -(shotBottom - lift) * pixelSize, -(shotTop - lift) * pixelSize);
		return true;
	}

	// The quad from these sides (scene units around the node, up being up), turned to the camera as asked
	function placeQuad(camera:Camera3D, qLeft:Float, qRight:Float, qBottom:Float, qTop:Float):Void
	{
		var base:Float32Array = tempBase;
		var px:Float = worldX, py:Float = worldY, pz:Float = worldZ;
		switch(billboard)
		{
			case 'y':
				var yaw:Float = Math.atan2(camera.worldX - px, camera.worldZ - pz);
				turn.set(0, Math.sin(yaw / 2), 0, Math.cos(yaw / 2));
				Mat4.compose(base, px, py, pz, turn.x, turn.y, turn.z, turn.w, scaleX, scaleY, scaleZ);
			case 'full':
				Node3D.quatFromMatrix(camera.worldMatrix, turn);
				Mat4.compose(base, px, py, pz, turn.x, turn.y, turn.z, turn.w, scaleX, scaleY, scaleZ);
			default:
				Mat4.copy(worldMatrix, base);
		}
		// the unit quad (0 to 1 both ways) stretched over that part
		var rect:Float32Array = tempRect;
		Mat4.identity(rect);
		rect[0] = qRight - qLeft;
		rect[5] = qTop - qBottom;
		rect[12] = qLeft;
		rect[13] = qBottom;
		Mat4.multiply(base, rect, quadMatrix);
	}

	static var tempBase:Float32Array = Mat4.create();
	static var tempRect:Float32Array = Mat4.create();
	static var turn:Quat = new Quat();

	@:access(openfl.display.BitmapData)
	@:access(openfl.display3D.textures.TextureBase)
	static function textureOf(bitmap:openfl.display.BitmapData, smooth:Bool):GLTexture
	{
		return GL3D.prepareOpenFLTexture(bitmap.getTexture(FlxG.stage.context3D), smooth);
	}

	// ------------------------------------------------------------------------------------------
	// The quad all of them are drawn with
	// ------------------------------------------------------------------------------------------

	static var _quad:Primitive3D = null;

	public static function quad():Primitive3D
	{
		if(_quad != null) return _quad;
		_quad = new Primitive3D();
		_quad.upload(new Float32Array([0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0]), new Float32Array([0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1]),
			new Float32Array([0, 1, 1, 1, 1, 0, 0, 0]), null, null, null, null, [0, 1, 2, 0, 2, 3]);
		return _quad;
	}

	/** (the graphics context was made again) */
	public static function forgetQuad():Void _quad = null;

	override public function destroy():Void
	{
		super.destroy();
		disposeShot();
		sprite = null;
	}
}
