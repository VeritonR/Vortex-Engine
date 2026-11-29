package funkin.graphics.framebuffer;

import openfl.display.BitmapData;

/**
 * V-Slice's image to draw the screen on, which fixes a problem of the library when drawing things that are on the game's window.
 * Here it's a regular image: scripts use it as the type of what they keep a copy of the screen in.
 */
class FixedBitmapData extends BitmapData
{
	/**
	 * @param useGPU 	Taken for compatibility, the image is always one that can be read and drawn on.
	 */
	public static function create(width:Int, height:Int, useGPU:Bool = true):FixedBitmapData
	{
		return new FixedBitmapData((width < 1) ? 1 : width, (height < 1) ? 1 : height, true, 0);
	}

	/**
	 * An image that is the given GPU texture (it can't have its pixels read).
	 */
	@:access(openfl.display3D.textures.TextureBase)
	@:access(openfl.display.BitmapData)
	public static function fromTexture(texture:openfl.display3D.textures.TextureBase):FixedBitmapData
	{
		var bitmapData:FixedBitmapData = new FixedBitmapData(texture.__width, texture.__height, true, 0);
		bitmapData.readable = false;
		bitmapData.__texture = texture;
		bitmapData.__textureContext = texture.__textureContext;
		bitmapData.image = null;
		return bitmapData;
	}
}

/**
 * V-Slice's functions for images of what's on the screen.
 */
class BitmapDataUtil
{
	/**
	 * Draws what the cameras are showing on an image, one over the other.
	 */
	public static function drawCameraScreens(bitmap:BitmapData, cameras:Array<FlxCamera>):BitmapData
	{
		bitmap.fillRect(bitmap.rect, 0);
		for (camera in cameras)
			if(camera != null)
				drawCameraScreen(bitmap, camera, false, camera.filters != null && camera.filters.length > 0);
		return bitmap;
	}

	/**
	 * Draws what a camera is showing on an image.
	 *
	 * @param drawFlashSprite 	If the camera's filters are drawn as well.
	 */
	public static function drawCameraScreen(bitmap:BitmapData, camera:FlxCamera, clearBitmap:Bool = true, drawFlashSprite:Bool = false):BitmapData
	{
		if(clearBitmap) bitmap.fillRect(bitmap.rect, 0);

		try
		{
			@:privateAccess camera.render();
			bitmap.draw(drawFlashSprite ? camera.flashSprite : camera.canvas, new openfl.geom.Matrix(1, 0, 0, 1, camera.flashSprite.x, camera.flashSprite.y));
		}
		catch(e:Dynamic)
		{
			trace('Could not draw a camera on an image: $e');
		}
		return bitmap;
	}

	public static function applyFilter(bitmap:BitmapData, filter:openfl.filters.BitmapFilter):BitmapData
	{
		if(bitmap != null && filter != null && bitmap.readable) bitmap.applyFilter(bitmap, bitmap.rect, new openfl.geom.Point(), filter);
		return bitmap;
	}

	/**
	 * Changes the size of an image, like V-Slice's: one on the graphics card gets a new empty texture of that size, one that can be read
	 * has its pixels stretched to it (V-Slice's are drawn on again after).
	 */
	@:access(openfl.display.BitmapData)
	public static function resize(bitmap:BitmapData, width:Int, height:Int):Void
	{
		if(bitmap == null || width < 1 || height < 1 || (bitmap.width == width && bitmap.height == height)) return;

		if(bitmap.readable && bitmap.image != null) bitmap.image.resize(width, height);
		bitmap.__resize(width, height);
		if(!bitmap.readable && bitmap.__texture != null) resizeTexture(bitmap.__texture, width, height);
	}

	@:access(openfl.display3D.textures.TextureBase)
	@:access(openfl.display3D.Context3D)
	public static function resizeTexture(texture:openfl.display3D.textures.TextureBase, width:Int, height:Int):Void
	{
		if(texture == null || (texture.__width == width && texture.__height == height)) return;

		var context:openfl.display3D.Context3D = texture.__context;
		if(context == null) return;
		texture.__width = width;
		texture.__height = height;

		context.__bindGLTexture2D(texture.__textureID);
		context.gl.texImage2D(context.gl.TEXTURE_2D, 0, texture.__internalFormat, width, height, 0, texture.__format, context.gl.UNSIGNED_BYTE, null);
		context.__bindGLTexture2D(null);
	}

	public static function copy(source:BitmapData, destination:BitmapData):Void
	{
		if(source == null || destination == null) return;

		destination.fillRect(destination.rect, 0);
		destination.draw(source);
	}
}
