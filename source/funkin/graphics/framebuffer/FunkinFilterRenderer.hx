package funkin.graphics.framebuffer;

import flixel.graphics.FlxGraphic;
import funkin.graphics.FunkinSprite;
import openfl.display.BitmapData;
import openfl.geom.Point;

/** The expanded frame used by both the sprite draw path and compiled mod renderers. */
class FunkinFilterRenderer
{
	public var graphicKey:String = '';
	public var graphic(default, null):FlxGraphic;
	var parent:FunkinSprite;

	public function new(parent:FunkinSprite) this.parent = parent;

	public function applyFilters(?textureToUse:BitmapData):Void
	{
		if(parent == null) return;
		parent.filtered = false;
		var filters = parent.filters;
		if(filters == null || filters.length == 0) return;
		if(textureToUse == null)
		{
			if(parent.frame == null || parent.frame.frame == null) return;
			parent.dirty = true;
			@:privateAccess parent.updateFramePixels();
			textureToUse = parent.framePixels;
		}
		if(textureToUse == null) return;
		var left = 0, right = 0, top = 0, bottom = 0;
		for(filter in filters)
		{
			if(filter == null) continue;
			@:privateAccess
			{
				left = Std.int(Math.max(left, filter.__leftExtension));
				right = Std.int(Math.max(right, filter.__rightExtension));
				top = Std.int(Math.max(top, filter.__topExtension));
				bottom = Std.int(Math.max(bottom, filter.__bottomExtension));
			}
		}
		var width = textureToUse.width + left + right;
		var height = textureToUse.height + top + bottom;
		if(graphic == null || graphic.width != width || graphic.height != height)
		{
			if(graphic != null) graphic.destroy();
			graphic = FlxGraphic.fromBitmapData(new BitmapData(width, height, true, 0), false, graphicKey == '' ? null : graphicKey, false);
			graphic.destroyOnNoUse = false;
		}
		var bitmap = graphic.bitmap;
		bitmap.fillRect(bitmap.rect, 0);
		bitmap.copyPixels(textureToUse, textureToUse.rect, new Point(left, top));
		for(filter in filters)
			if(filter != null) bitmap.applyFilter(bitmap, bitmap.rect, new Point(), filter);
		parent.filterOffsets[0] = -left;
		parent.filterOffsets[1] = -top;
		parent.filtered = true;
	}

	public function destroy():Void
	{
		if(graphic != null) graphic.destroy();
		graphic = null;
		parent = null;
	}
}
