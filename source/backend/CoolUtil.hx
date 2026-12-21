package backend;

import openfl.utils.Assets;
import lime.utils.Assets as LimeAssets;

class CoolUtil
{
	/**
	 * The latest version of Vortex Engine known so far: this one until GitHub answers (see backend.UpdateChecker, it doesn't wait for it).
	 */
	public static function checkForUpdates(url:String = null):String {
		backend.UpdateChecker.start();
		return (backend.UpdateChecker.latest != null) ? backend.UpdateChecker.latest : states.MainMenuState.vortexEngineVersion;
	}
	inline public static function quantize(f:Float, snap:Float){
		// changed so this actually works lol
		var m:Float = Math.fround(f * snap);
		//trace(snap);
		return (m / snap);
	}

	inline public static function capitalize(text:String)
		return text.charAt(0).toUpperCase() + text.substr(1).toLowerCase();

	inline public static function coolTextFile(path:String):Array<String>
	{
		var daList:String = null;
		#if (sys && MODS_ALLOWED)
		if(FileSystem.exists(path)) daList = File.getContent(path);
		#else
		if(Assets.exists(path)) daList = Assets.getText(path);
		#end
		return daList != null ? listFromString(daList) : [];
	}

	/**
	 * The text with each of the characters of `dashed` changed to "-" and the ones of `removed` taken out. What the engine did with
	 * regular expressions in what's called all the time (song names made into file names, the keys of the translations): on C++ each one
	 * made is a native object the garbage collector finishes off one at a time, and passing by Freeplay's songs quickly made thousands
	 * of them, the collection stopped the game for 100 to 300 ms. Safe on any thread, nothing is kept.
	 */
	public static function swapChars(text:String, dashed:String, removed:String):String
	{
		if(text == null) return text;
		var buf:StringBuf = null;
		var start:Int = 0;
		for (i in 0...text.length)
		{
			var c:Int = StringTools.fastCodeAt(text, i);
			var dash:Bool = hasChar(dashed, c);
			if(!dash && !hasChar(removed, c)) continue;

			if(buf == null) buf = new StringBuf();
			if(i > start) buf.addSub(text, start, i - start);
			if(dash) buf.add('-');
			start = i + 1;
		}
		if(buf == null) return text;
		if(text.length > start) buf.addSub(text, start, text.length - start);
		return buf.toString();
	}

	static function hasChar(chars:String, c:Int):Bool
	{
		for (i in 0...chars.length)
			if(StringTools.fastCodeAt(chars, i) == c) return true;
		return false;
	}

	inline public static function colorFromString(color:String):FlxColor
	{
		var color:String = swapChars(color, '', '\t\n\r').trim();
		if(color.startsWith('0x')) color = color.substring(color.length - 6);

		var colorNum:Null<FlxColor> = parseColor(color, true);
		return colorNum != null ? colorNum : FlxColor.WHITE;
	}

	/**
	 * A color from its text: "#FF0000", "#80FF0000" (with its alpha first), "0xFFFF0000", a name ("red"), and with `bare` "FF0000"
	 * too. Like flixel's `FlxColor.fromString()`, but with 8 digits right: on C++ (Windows, Android) `Std.parseInt` stops hex numbers
	 * at 0x7FFFFFFF, so every color with an alpha of 80 or more came out half see-through (old mods' full-screen images faded to
	 * "FFFFFFFF": Vs Mario's blue screen and jumpscares). Null if it isn't a color.
	 */
	public static function parseColor(text:String, bare:Bool = false):Null<FlxColor>
	{
		if(text == null) return null;
		var str:String = text.trim();
		var digits:String = null;
		if(str.startsWith('#')) digits = str.substr(1);
		else if(str.startsWith('0x') || str.startsWith('0X')) digits = str.substr(2);
		else if(bare) digits = str;

		if(digits != null && (digits.length == 6 || digits.length == 8))
		{
			var value:Int = 0;
			var valid:Bool = true;
			for (i in 0...digits.length)
			{
				var code:Int = digits.charCodeAt(i);
				var digit:Int = (code >= '0'.code && code <= '9'.code) ? code - '0'.code
					: ((code >= 'a'.code && code <= 'f'.code) ? code - 'a'.code + 10
					: ((code >= 'A'.code && code <= 'F'.code) ? code - 'A'.code + 10 : -1));
				if(digit < 0)
				{
					valid = false;
					break;
				}
				value = (value << 4) | digit;
			}
			if(valid) return (digits.length == 6) ? (value | 0xFF000000) : value;
		}
		return FlxColor.fromString(str);
	}

	inline public static function listFromString(string:String):Array<String>
	{
		var daList:Array<String> = [];
		daList = string.trim().split('\n');

		for (i in 0...daList.length)
			daList[i] = daList[i].trim();

		return daList;
	}

	public static function floorDecimal(value:Float, decimals:Int):Float
	{
		if(decimals < 1)
			return Math.floor(value);

		return Math.floor(value * Math.pow(10, decimals)) / Math.pow(10, decimals);
	}

	inline public static function dominantColor(sprite:flixel.FlxSprite):Int
	{
		var countByColor:Map<Int, Int> = [];
		var pixels:openfl.display.BitmapData = Paths.readablePixels(sprite.graphic);
		if(pixels == null) return FlxColor.BLACK;
		for(col in 0...sprite.frameWidth)
		{
			for(row in 0...sprite.frameHeight)
			{
				var colorOfThisPixel:FlxColor = pixels.getPixel32(col, row);
				if(colorOfThisPixel.alphaFloat > 0.05)
				{
					colorOfThisPixel = FlxColor.fromRGB(colorOfThisPixel.red, colorOfThisPixel.green, colorOfThisPixel.blue, 255);
					var count:Int = countByColor.exists(colorOfThisPixel) ? countByColor[colorOfThisPixel] : 0;
					countByColor[colorOfThisPixel] = count + 1;
				}
			}
		}

		var maxCount = 0;
		var maxKey:Int = 0; //after the loop this will store the max color
		countByColor[FlxColor.BLACK] = 0;
		for(key => count in countByColor)
		{
			if(count >= maxCount)
			{
				maxCount = count;
				maxKey = key;
			}
		}
		countByColor = [];
		return maxKey;
	}

	inline public static function numberArray(max:Int, ?min = 0):Array<Int>
	{
		var dumbArray:Array<Int> = [];
		for (i in min...max) dumbArray.push(i);

		return dumbArray;
	}

	inline public static function browserLoad(site:String) {
		#if linux
		Sys.command('/usr/bin/xdg-open', [site]);
		#else
		FlxG.openURL(site);
		#end
	}

	inline public static function openFolder(folder:String, absolute:Bool = false) {
		#if mobile
		trace('Folders can only be opened on computers: $folder'); //(phones have no file explorer to open: it'd run a program that isn't there)
		#elseif sys
			if(!absolute) folder =  Sys.getCwd() + '$folder';

			folder = folder.replace('/', '\\');
			if(folder.endsWith('/')) folder.substr(0, folder.length - 1);

			#if linux
			var command:String = '/usr/bin/xdg-open';
			#else
			var command:String = 'explorer.exe';
			#end
			Sys.command(command, [folder]);
			trace('$command $folder');
		#else
			FlxG.error("Platform is not supported for CoolUtil.openFolder");
		#end
	}

	/**
		Helper Function to Fix Save Files for Flixel 5

		-- EDIT: [November 29, 2023] --

		this function is used to get the save path, period.
		since newer flixel versions are being enforced anyways.
		@crowplexus
	**/
	@:access(flixel.util.FlxSave.validate)
	public static function getSavePath():String {
		final company:String = FlxG.stage.application.meta.get('company');

		#if sys
		// (for testing: "--savefolder=Name" on the command line gives the game a save folder of its own for that run,
		// which is how to see what someone who never opened the game gets. See backend.DirectPlay)
		for (arg in Sys.args())
			if(arg.startsWith('--savefolder=') && arg.length > 13)
				return '${company}/${flixel.util.FlxSave.validate(arg.substr(13))}';
		#end
		// #if (flixel < "5.0.0") return company; #else
		return '${company}/${flixel.util.FlxSave.validate(FlxG.stage.application.meta.get('file'))}';
		// #end
	}

	public static function setTextBorderFromString(text:FlxText, border:String)
	{
		switch(border.toLowerCase().trim())
		{
			case 'shadow':
				text.borderStyle = SHADOW;
			case 'outline':
				text.borderStyle = OUTLINE;
			case 'outline_fast', 'outlinefast':
				text.borderStyle = OUTLINE_FAST;
			default:
				text.borderStyle = NONE;
		}
	}

	#if sys
	/**
	 * Writes some files all or none: what they will have is written next to them first, then they are changed one at a time, and
	 * if one of them can't be, the ones changed before it get back what they had.
	 *
	 * @return Null if all of them were written, or what went wrong.
	 */
	/** For the tests: saveFilesTogether() fails when it gets to changing the file of this number (from 0), as a full disk would. */
	@:noCompletion public static var failSavingAt:Int = -1;

	public static function saveFilesTogether(files:Array<{path:String, text:String}>):String
	{
		var before:Array<haxe.io.Bytes> = [];
		var made:Array<String> = [];
		var done:Int = -1; //(-1: none was touched yet)
		var problem:String = null;
		try
		{
			for (file in files)
			{
				before.push(sys.FileSystem.exists(file.path) ? sys.io.File.getBytes(file.path) : null);
				var next:String = file.path + '.vortex-new';
				made.push(next);
				sys.io.File.saveContent(next, file.text);
				if(sys.io.File.getContent(next) != file.text) throw 'Could not write "$next"';
			}
			// (all of them could be written in the same folders, so the disk isn't full and they aren't read only there)
			done = 0;
			for (num => file in files)
			{
				if(num == failSavingAt) throw 'Could not write "${file.path}" (on purpose, for a test)';
				sys.io.File.saveContent(file.path, file.text);
				done = num + 1;
			}
		}
		catch(e:Dynamic)
		{
			problem = Std.string(e);
			trace('Error writing files: $problem');
			// (the one that failed may have been written in part, so it gets what it had too)
			if(done > -1) for (num in 0...Std.int(Math.min(done + 1, files.length)))
			{
				if(num >= before.length) break;
				try
				{
					if(before[num] != null) sys.io.File.saveBytes(files[num].path, before[num]);
					else if(sys.FileSystem.exists(files[num].path)) sys.FileSystem.deleteFile(files[num].path);
				}
				catch(e:Dynamic) trace('Could not put "${files[num].path}" back: $e');
			}
		}
		for (next in made)
			try {if(sys.FileSystem.exists(next)) sys.FileSystem.deleteFile(next);} catch(e:Dynamic) {}
		return problem;
	}
	#end
}
