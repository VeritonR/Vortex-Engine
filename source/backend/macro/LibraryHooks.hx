package backend.macro;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/**
 * Small things added to the libraries' own classes when the game is built, for what every script can call directly, in any language:
 * no copy of their files to keep up with each version. Turned on in `hxc.ScriptTypesMacro`.
 */
class LibraryHooks
{
	// OpenFL's functions that change an image's pixels, and the ones that only read them
	static final WRITES:Array<String> = ['applyFilter', 'colorTransform', 'copyChannel', 'copyPixels', 'draw', 'fillRect', 'floodFill', 'merge', 'noise',
		'paletteMap', 'perlinNoise', 'scroll', 'setPixel', 'setPixel32', 'setPixels', 'setVector', 'threshold'];
	static final READS:Array<String> = ['clone', 'compare', 'encode', 'getColorBoundsRect', 'getPixel', 'getPixel32', 'getPixels', 'getVector', 'histogram', 'hitTest'];

	/** `BitmapData`: an image that's only on the graphics card gets its pixels back when they're needed (see backend.GPUImages). */
	public static macro function buildBitmapData():Array<Field>
	{
		var fields = Context.getBuildFields();
		if(Context.defined('macro')) return fields;
		var found:Int = 0;
		for (field in fields) switch (field.kind)
		{
			case FFun(fn) if(fn.expr != null && (WRITES.contains(field.name) || READS.contains(field.name))):
				found++;
				var before:Array<Expr> = [];
				if(WRITES.contains(field.name)) before.push(macro if(gpuFile != null) backend.GPUImages.bringBack(this, true));
				else before.push(macro if(!readable && gpuFile != null) backend.GPUImages.bringBack(this, false));
				for (arg in fn.args) switch (arg.type)
				{
					case TPath({name: 'BitmapData'}):
						var other = macro $i{arg.name};
						before.push(macro if($other != null && !$other.readable && $other.gpuFile != null) backend.GPUImages.bringBack($other, false));
					// (drawn on a picture that's on the graphics card, the image is there too)
					case TPath({name: 'IBitmapDrawable'}):
						before.push(macro if(readable) backend.GPUImages.bringBackDrawn($i{arg.name}));
					default:
				}
				before.push(fn.expr);
				fn.expr = macro $b{before};
			default:
		}
		if(found != WRITES.length + READS.length) Context.warning('GPU Caching: $found of ${WRITES.length + READS.length} functions of BitmapData found', Context.currentPos());

		var added = macro class Added {
			/** The file it can be read from again, for one that's only on the graphics card (see backend.GPUImages). */
			@:noCompletion public var gpuFile:String = null;
		};
		return fields.concat(added.fields);
	}

	/** `Window`: what a script does to its size (see backend.WindowKeeper). */
	public static macro function buildWindow():Array<Field>
	{
		var fields = Context.getBuildFields();
		if(Context.defined('macro')) return fields;
		for (field in fields) switch (field.kind)
		{
			case FFun(fn) if(fn.expr != null && field.name == 'resize'):
				fn.expr = macro { if(!backend.WindowKeeper.resizing(this, $i{fn.args[0].name}, $i{fn.args[1].name})) return; ${fn.expr}; };
			case FFun(fn) if(fn.expr != null && field.name == 'move'):
				fn.expr = macro { if(!backend.WindowKeeper.moving(this)) return; ${fn.expr}; };
			default:
		}
		return fields;
	}
}
#end
