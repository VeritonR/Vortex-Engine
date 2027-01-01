package hxc;

#if HSCRIPT_ALLOWED
import crowplexus.hscript.Parser;

/**
 * The library's parser with what it reads wrong put right, for every kind of script (Psych's .hx, `runHaxeCode` and V-Slice's .hxc).
 */
class ScriptParser extends Parser
{
	public function new()
	{
		super();
		allowTypes = true;
		allowJSON = true;
		allowMetadata = true;
	}

	// `1e3`, a number with an exponent and no point, came out as infinity: it divided by the digits after the point, which are none.
	// It's read again from the text
	override function _token():Token
	{
		var start:Int = (this.char < 0) ? readPos : readPos - 1;
		var read:Token = super._token();
		switch(read)
		{
			case TConst(CFloat(value)) if(!Math.isFinite(value)):
				var end:Int = (this.char < 0) ? readPos : readPos - 1;
				var number:Float = Std.parseFloat(StringTools.replace(StringTools.trim(input.substring(start, end)), '_', ''));
				if(Math.isFinite(number)) return TConst(CFloat(number));
			default:
		}
		return read;
	}
}
#end
