package backend;

import openfl.display.BitmapData;
import openfl.display3D.textures.TextureBase;

/** Internal render targets only. The caller clears the texture before its first use and owns its lifetime. */
@:access(openfl.display.BitmapData)
@:access(openfl.display3D.textures.TextureBase)
class GpuBitmap
{
	public static function create(width:Int, height:Int):BitmapData
	{
		var context = FlxG.stage.context3D;
		if(context == null) return null;
		// In OpenFL 9.5.2 the last argument forces depth and stencil storage immediately.
		// The first setRenderToTexture call can request them if this pass actually needs them.
		return wrap(context.createRectangleTexture(width, height, BGRA, false));
	}

	// OpenFL 9.5.2's BitmapData.fromTexture first allocates a full image, then immediately drops it.
	public static function wrap(texture:TextureBase):BitmapData
	{
		if(texture == null) return null;
		var bitmap = new BitmapData(0, 0, true, 0);
		attach(bitmap, texture);
		return bitmap;
	}

	@:allow(funkin.graphics.framebuffer.FixedBitmapData)
	static function attach(bitmap:BitmapData, texture:TextureBase):Void
	{
		bitmap.__resize(texture.__width, texture.__height);
		bitmap.__isValid = true;
		bitmap.readable = false;
		bitmap.__texture = texture;
		bitmap.__textureContext = texture.__textureContext;
	}
}
