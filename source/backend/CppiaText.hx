package backend;

import haxe.io.Bytes;
import haxe.io.BytesBuffer;

/**
 * Two drawing calls in the 0.9 SDK have a trailing optional argument. When it
 * is the SDK default, the official libraries perform the same operation with
 * one fewer argument. hxcpp checks the arity even for a literal null.
 */
class CppiaText
{
	var bytes:Bytes;
	var pos = 0;

	function new(bytes:Bytes) this.bytes = bytes;

	public static function forHost(data:Bytes):Bytes
	{
		if(data.length < 6 || data.getString(0, 5) != 'CPPIA') return data;
		return new CppiaText(data).adapt();
	}

	// Only read the names we need. CPPIA strings are byte-counted and may contain newlines.
	function number():Int
	{
		while(pos < bytes.length && bytes.get(pos) <= 32) pos++;
		var start = pos;
		var value = 0;
		while(pos < bytes.length)
		{
			var digit = bytes.get(pos) - 48;
			if(digit < 0 || digit > 9) break;
			if(value > (bytes.length - digit) / 10) throw 'Invalid CPPIA length at byte $start';
			value = value * 10 + digit;
			pos++;
		}
		if(pos == start) throw 'Expected a CPPIA length at byte $start';
		return value;
	}

	function indexes(names:Array<String>):Map<String, Int>
	{
		var found:Map<String, Int> = [];
		var count = number();
		for(i in 0...count)
		{
			var length = number();
			if(pos >= bytes.length || bytes.get(pos++) != 32 || length > bytes.length - pos)
				throw 'Invalid CPPIA string at byte $pos';
			for(name in names)
				if(name.length == length && bytes.getString(pos, length) == name) found.set(name, i);
			pos += length;
		}
		return found;
	}

	function adapt():Bytes
	{
		pos = 5;
		var fields = indexes(['drawTriangles', 'fromTexture']);
		if(!fields.keys().hasNext()) return bytes;
		var types = indexes(['flixel.FlxCamera', 'openfl.display.BitmapData']);
		var calls = [];
		// Haxe writes numeric IDs and counts separated by spaces (e.g. CALLSTATIC 11  33 2).
		if(types.exists('flixel.FlxCamera') && fields.exists('drawTriangles'))
			calls.push('CALLMEMBER[ ]+' + types['flixel.FlxCamera'] + '[ ]+' + fields['drawTriangles'] + '[ ]+12');
		if(types.exists('openfl.display.BitmapData') && fields.exists('fromTexture'))
			calls.push('CALLSTATIC[ ]+' + types['openfl.display.BitmapData'] + '[ ]+' + fields['fromTexture'] + '[ ]+2');
		if(calls.length == 0) return bytes;

		// Resource data is binary even in text modules. Leave that entire section untouched.
		var end = pos;
		while(end < bytes.length && !(bytes.get(end) == 10 && end + 10 < bytes.length
			&& bytes.get(end + 1) == 82 && bytes.getString(end + 1, 10) == 'RESOURCES ')) end++;
		var code = bytes.getString(pos, end - pos);
		var call = new EReg('^[0-9]+\t[0-9]+(\t+)(?:' + calls.join('|') + ')[ \t]*\r?$', 'm');
		var instruction = ~/^[0-9]+\t[0-9]+(\t+)([^ \t\r]+)[ \t\r]*$/;
		var location = ~/^[0-9]+\t[0-9]+(\t+)/;
		var edits:Array<{at:Int, length:Int, value:String}> = [];
		var search = 0;
		while(call.matchSub(code, search))
		{
			var range = call.matchedPos();
			var depth = call.matched(1).length;
			var line = call.matched(0);
			var triangles = line.indexOf('CALLMEMBER') >= 0;
			var argc = triangles ? 12 : 2;
			var remaining = argc + (triangles ? 1 : 0);
			search = range.pos + range.len;
			var start = search + 1;
			while(start < code.length)
			{
				var next = code.indexOf('\n', start);
				if(next < 0) next = code.length;
				var arg = code.substring(start, next);
				if(location.match(arg))
				{
					var indent = location.matched(1).length;
					if(indent <= depth) break;
					if(indent == depth + 1 && --remaining == 0)
					{
						if(instruction.match(arg) && (instruction.matched(2) == 'NULL'
							|| (!triangles && instruction.matched(2) == 'true')))
						{
							var at = range.pos + line.lastIndexOf(Std.string(argc));
							edits.push({at:at, length:Std.string(argc).length, value:Std.string(argc - 1)});
							edits.push({at:start, length:next - start + (next < code.length ? 1 : 0), value:''});
						}
						break;
					}
				}
				else if(arg.length > 0 && arg.charCodeAt(0) > 32) break;
				start = next + 1;
			}
		}
		if(edits.length == 0) return bytes;
		edits.sort((a, b) -> a.at - b.at);
		var out = new StringBuf();
		var copied = 0;
		for(edit in edits)
		{
			out.addSub(code, copied, edit.at - copied);
			out.add(edit.value);
			copied = edit.at + edit.length;
		}
		out.addSub(code, copied, code.length - copied);
		var result = new BytesBuffer();
		result.addBytes(bytes, 0, pos);
		result.add(Bytes.ofString(out.toString()));
		result.addBytes(bytes, end, bytes.length - end);
		return result.getBytes();
	}
}
