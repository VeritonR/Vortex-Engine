package debug;

import flixel.FlxG;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.system.System;

/**
	The FPS class provides an easy-to-use monitor to display
	the current frame rate of an OpenFL project
**/
class FPSCounter extends TextField
{
	/**
		The current frame rate, expressed using frames-per-second
	**/
	public var currentFPS(default, null):Int;

	/**
		The current memory usage (WARNING: this is NOT your total program memory usage, rather it shows the garbage collector memory)
	**/
	public var memoryMegas(get, never):Float;

	/**
		The Detailed look: the lowest, average and highest FPS, and how much of the computer the game is using
	**/
	public var detailed(default, set):Bool = false;

	@:noCompletion private var times:Array<Float>;

	public function new(x:Float = 10, y:Float = 10, color:Int = 0x000000)
	{
		super();

		this.x = x;
		this.y = y;

		currentFPS = 0;
		selectable = false;
		mouseEnabled = false;
		defaultTextFormat = new TextFormat("_sans", 14, color);
		autoSize = LEFT;
		multiline = true;
		text = "FPS: ";

		times = [];
	}

	var deltaTimeout:Float = 0.0;
	var detailedAt:Float = 0;

	// How long the game's own work takes on each frame (milliseconds, smoothed): its logic and sending what's drawn to the
	// graphics card. A frame that takes much longer than both is waiting for the graphics card
	var updateTime:Float = 0;
	var drawTime:Float = 0;
	var startedAt:Float = 0;
	var watching:Bool = false;

	function watch():Void
	{
		if(watching || FlxG.signals == null) return;
		watching = true;
		FlxG.signals.preUpdate.add(() -> startedAt = haxe.Timer.stamp());
		FlxG.signals.postUpdate.add(() -> updateTime = updateTime * 0.9 + (haxe.Timer.stamp() - startedAt) * 100);
		FlxG.signals.preDraw.add(() -> startedAt = haxe.Timer.stamp());
		FlxG.signals.postDraw.add(() -> drawTime = drawTime * 0.9 + (haxe.Timer.stamp() - startedAt) * 100);

		// (each screen and song is measured on its own, without the wait of loading it)
		FlxG.signals.postStateSwitch.add(resetStats);
		FlxG.signals.focusGained.add(resetStats);
		FlxG.signals.focusLost.add(() -> unfocused = true);
	}

	// The lowest is the slowest single frame, so that one stutter shows. The highest is the most frames in a whole second,
	// since one frame that came out early would read as far more than the game really reached
	var lowestFPS:Float = 0;
	var highestFPS:Float = 0;
	var statFrames:Int = 0;
	var statTime:Float = 0;
	var statsFrom:Float = 0;
	var lastFrame:Float = 0;
	var unfocused:Bool = false;

	function resetStats():Void
	{
		unfocused = false;
		lowestFPS = highestFPS = statTime = 0;
		statFrames = 0;
		statsFrom = haxe.Timer.stamp() * 1000 + 1000;
	}

	function set_detailed(value:Bool):Bool
	{
		if(detailed == value) return value;
		detailed = value;
		ProcessStats.watch(value);
		resetStats();
		updateText();
		return value;
	}

	function countFrame(now:Float):Void
	{
		final frameTime:Float = now - lastFrame;
		lastFrame = now;
		if(!detailed || unfocused || now < statsFrom || frameTime <= 0) return;

		final fps:Float = 1000 / frameTime;
		if(statFrames == 0 || fps < lowestFPS) lowestFPS = fps;
		statFrames++;
		statTime += frameTime;
	}

	// Event Handlers
	private override function __enterFrame(deltaTime:Float):Void
	{
		watch();
		final now:Float = haxe.Timer.stamp() * 1000;
		times.push(now);
		while (times[0] < now - 1000) times.shift();
		countFrame(now);
		// prevents the overlay from updating every frame, why would you need to anyways @crowplexus
		if (deltaTimeout < 50) {
			deltaTimeout += deltaTime;
			return;
		}

		currentFPS = times.length < FlxG.updateFramerate ? times.length : FlxG.updateFramerate;		
		if(detailed && !unfocused && now >= statsFrom && currentFPS > highestFPS) highestFPS = currentFPS;
		deltaTimeout = 0.0;

		// (the Detailed look has something different every time, and each one is drawn by the processor and sent to the graphics card
		// again: about 18 times a second it was part of what made a phone slow while it was on)
		if(detailed && now - detailedAt < 250) return;
		detailedAt = now;
		updateText();
	}

	public dynamic function updateText():Void { // so people can override it in hscript
		text = detailed ? detailedText() : 'FPS: ${currentFPS}';

		// (readable on a phone's screen, where the window has many more pixels than the game)
		if(stage != null) scaleX = scaleY = Math.max(1, stage.stageHeight / 720);
		#if mobile
		x = 104 * scaleX; //(right of the menus' back button, see backend.TouchMenus)
		#end

		textColor = 0xFFFFFFFF;
		if (currentFPS < FlxG.drawFramerate * 0.5)
			textColor = 0xFFFF0000;
	}

	function detailedText():String
	{
		// (nothing measured yet, right after a screen opens: what's there now is the best answer)
		final average:Float = (statTime > 0) ? Math.min(statFrames * 1000 / statTime, FlxG.updateFramerate) : currentFPS;
		final lowest:Float = (statFrames > 0) ? Math.min(lowestFPS, average) : currentFPS;
		final highest:Float = Math.max(highestFPS, average);

		ProcessStats.update();
		var usage:String = 'CPU: ${Math.round(ProcessStats.cpu)}%';
		if(ProcessStats.hasGPUStats)
		{
			final gpu:Int = ProcessStats.gpu();
			final vram:Float = ProcessStats.vram();
			usage += ' | GPU: ' + (gpu < 0 ? 'N/A' : '$gpu%');
			usage += '\nVRAM: ' + (vram < 0 ? 'N/A' : flixel.util.FlxStringUtil.formatBytes(vram));
		}

		return 'FPS: ${currentFPS} | ${Math.round(lowest)} / ${Math.round(average)} / ${Math.round(highest)}'
		+ '\n$usage'
		+ '\nMemory: ${flixel.util.FlxStringUtil.formatBytes(memoryMegas)}'
		+ '\nLogic: ${Math.round(updateTime * 10) / 10} ms / Drawing: ${Math.round(drawTime * 10) / 10} ms';
	}

	inline function get_memoryMegas():Float
		return cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE);
}
