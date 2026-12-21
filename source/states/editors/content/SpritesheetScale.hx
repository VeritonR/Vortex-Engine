package states.editors.content;

import openfl.display.BitmapData;
import openfl.geom.Matrix;

/**
 * A copy of a spritesheet (its image and its .xml) at another size, for the menus of V-Slice that have no size for one: the
 * Character Select editor's "Copy at this size".
 */
class SpritesheetScale
{
	/**
	 * The image made bigger or smaller (smoothed) and its .xml with every position and size times `scale`. Null if it can't be read.
	 */
	public static function scale(pngPath:String, xml:String, scale:Float):{png:haxe.io.Bytes, xml:String}
	{
		#if sys
		if(scale <= 0) return null;
		var source:BitmapData = BitmapData.fromFile(backend.MobileStorage.forLime(pngPath));
		if(source == null) return null;

		var made:BitmapData = new BitmapData(Std.int(Math.max(1, Math.ceil(source.width * scale))), Std.int(Math.max(1, Math.ceil(source.height * scale))), true, 0);
		var matrix:Matrix = new Matrix();
		matrix.scale(scale, scale);
		made.draw(source, matrix, null, null, null, true);
		var png:haxe.io.Bytes = made.encode(made.rect, new openfl.display.PNGEncoderOptions());
		source.dispose();
		made.dispose();
		return {png: png, xml: scaleXml(xml, scale, haxe.io.Path.withoutDirectory(haxe.io.Path.withoutExtension(pngPath)))};
		#else
		return null;
		#end
	}

	static final FIELDS:Array<String> = ['x', 'y', 'width', 'height', 'frameX', 'frameY', 'frameWidth', 'frameHeight'];

	/**
	 * The .xml of a spritesheet with its frames' positions and sizes times `scale` (whole pixels, like the image).
	 */
	public static function scaleXml(xml:String, scale:Float, ?name:String):String
	{
		var root:Xml = Xml.parse(xml);
		var atlas:Xml = root.firstElement();
		if(atlas == null) return xml;
		var image:String = atlas.get('imagePath');
		if(image != null && name != null) atlas.set('imagePath', haxe.io.Path.withoutDirectory(image).replace(haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(image)), name + '-' + Std.string(Math.round(scale * 100))));
		for (frame in atlas.elementsNamed('SubTexture'))
			for (field in FIELDS)
			{
				var value:Float = frame.exists(field) ? Std.parseFloat(frame.get(field)) : Math.NaN;
				if(!Math.isNaN(value)) frame.set(field, Std.string(Math.round(value * scale)));
			}
		return haxe.xml.Printer.print(root, true);
	}
}
