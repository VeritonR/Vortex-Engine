package backend;

import openfl.display.Bitmap;
import openfl.display.BitmapData;
import lime.graphics.Image;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.MouseEvent;

/**
 * The screenshot key ("F3" by default, see the Controls menu): a picture of the game as the window shows it goes to the gallery
 * ("captures", beside the executable), with V-Slice's feedback:
 * a white flash (with the Flashing Lights option on), its camera sound, and the picture small at the top left for a moment
 * (clicking it opens the folder).
 */
class Screenshots extends Sprite
{
	public static var instance(default, null):Screenshots;

	/**
	 * Relative to the game's working directory, also its writable data folder on mobile.
	 */
	public static inline var FOLDER:String = 'captures/';
	#if sys
	var writer:sys.thread.FixedThreadPool;
	var finished = new sys.thread.Deque<Void->Void>();
	var captureId:Int = 0;
	#end

	static inline var PREVIEW_DELAY:Float = 0.25;
	static inline var PREVIEW_FADE_IN:Float = 0.3;
	static inline var PREVIEW_STAY:Float = 1.25;
	static inline var PREVIEW_FADE_OUT:Float = 0.3;
	static inline var FLASH_TIME:Float = 0.15;

	var flash:Bitmap;
	var preview:Sprite;
	var outline:Bitmap;
	var picture:Bitmap;

	var flashTime:Float = 0;
	var previewTime:Float = -1;
	var lastTime:Float = 0;
	var waitFrames:Int = 0;

	public static function init():Void
	{
		if(instance != null || FlxG.stage == null) return;
		#if sys
		try ensureFolder() catch(e:Dynamic) trace('Screenshot folder: $e');
		#end
		instance = new Screenshots();
		FlxG.stage.addChild(instance);
	}

	public function new()
	{
		super();

		flash = new Bitmap(new BitmapData(1, 1, false, 0xFFFFFFFF));
		flash.alpha = 0;
		addChild(flash);

		preview = new Sprite();
		preview.alpha = 0;
		preview.visible = false;
		preview.buttonMode = true;
		outline = new Bitmap(new BitmapData(1, 1, false, 0xFFFFFFFF));
		preview.addChild(outline);
		picture = new Bitmap();
		picture.smoothing = true;
		preview.addChild(picture);
		preview.addEventListener(MouseEvent.MOUSE_DOWN, function(_) if(preview.visible && preview.alpha > 0.1) openFolder());
		addChild(preview);

		mouseEnabled = false;
		addEventListener(Event.ENTER_FRAME, onFrame);
		lastTime = haxe.Timer.stamp();
	}

	function onFrame(_):Void
	{
		var now:Float = haxe.Timer.stamp();
		var elapsed:Float = Math.min(now - lastTime, 0.5);
		lastTime = now;
		#if sys
		var done = finished.pop(false);
		while(done != null)
		{
			done();
			done = finished.pop(false);
		}
		#end

		// The key hides the last preview and the flash first, and the picture is taken once a frame was drawn without them
		// (what's read is the window's last finished picture)
		if(waitFrames > 0)
		{
			if(--waitFrames == 0) take();
		}
		// (not while something is being typed: an editor's text field or the chat, where the key may be a letter)
		else if(FlxG.keys != null && FlxG.keys.enabled && backend.ui.PsychUIInputText.focusOn == null && !OnlineChat.typing
			&& FlxG.keys.anyJustPressed(ClientPrefs.keyBinds.get('screenshot')))
		{
			hidePreview();
			flashTime = 0;
			flash.alpha = 0;
			waitFrames = 2;
		}

		var width:Float = FlxG.stage.stageWidth;
		var height:Float = FlxG.stage.stageHeight;

		if(flashTime > 0)
		{
			flashTime -= elapsed;
			flash.width = width;
			flash.height = height;
			flash.alpha = Math.max(0, flashTime / FLASH_TIME);
		}
		else flash.alpha = 0;

		if(previewTime >= 0)
		{
			previewTime += elapsed;
			var t:Float = previewTime - PREVIEW_DELAY;
			var alpha:Float = 0;
			var offset:Float = -10;
			if(t >= 0 && t < PREVIEW_FADE_IN)
			{
				var progress:Float = 1 - Math.pow(1 - t / PREVIEW_FADE_IN, 4); //(quart out)
				alpha = progress;
				offset = -10 * (1 - progress);
			}
			else if(t >= PREVIEW_FADE_IN && t < PREVIEW_FADE_IN + PREVIEW_STAY)
			{
				alpha = 1;
				offset = 0;
			}
			else if(t >= PREVIEW_FADE_IN + PREVIEW_STAY)
			{
				var progress:Float = Math.min(1, (t - PREVIEW_FADE_IN - PREVIEW_STAY) / PREVIEW_FADE_OUT);
				alpha = 1 - progress;
				offset = 10 * progress;
				if(progress >= 1) hidePreview();
			}
			// (lighter while the mouse is over it: it can be clicked)
			if(preview.hitTestPoint(FlxG.stage.mouseX, FlxG.stage.mouseY)) alpha *= 0.6;
			preview.alpha = alpha;
			preview.y = offset;
		}
	}

	/**
	 * Takes a picture now: saved in the gallery, with the flash, the sound and the preview.
	 */
	public function take():Void
	{
		var frame:Image = null;
		var bound:Dynamic = null;
		try
		{
			// (the window's own picture: an image drawn off the screen can leave its framebuffer bound, see backend.DirectPlay)
			try
			{
				bound = lime.graphics.opengl.GL.getParameter(lime.graphics.opengl.GL.FRAMEBUFFER_BINDING);
				lime.graphics.opengl.GL.bindFramebuffer(lime.graphics.opengl.GL.FRAMEBUFFER, null);
			}
			catch(e:Dynamic) {}
			frame = FlxG.stage.window.readPixels();
		}
		catch(e:Dynamic)
		{
			trace('Screenshot: the window could not be read ($e)');
		}
		if(bound != null) try lime.graphics.opengl.GL.bindFramebuffer(lime.graphics.opengl.GL.FRAMEBUFFER, bound) catch(e:Dynamic) {}
		if(frame == null) return;
		#if sys
		if(writer == null)
		{
			writer = new sys.thread.FixedThreadPool(1);
			lime.app.Application.current.onExit.add(function(_) {
				var drained = new sys.thread.Lock();
				writer.run(drained.release);
				writer.shutdown();
				drained.wait();
			});
		}
		var id = ++captureId;
		var name = fileName();
		writer.run(function() {
			try
			{
				var path = save(frame, name);
				finished.add(function() {
					var gallery = Std.downcast(FlxG.state, states.GalleryState);
					if(gallery != null) gallery.addCapture(path);
				});
				trace('Screenshot saved: $path');
				frame.resize(Std.int(Math.max(1, frame.width / 5)), Std.int(Math.max(1, frame.height / 5)));
				finished.add(function() {
					if(id == captureId && waitFrames == 0) showPreview(BitmapData.fromImage(frame));
				});
			}
			catch(e:Dynamic) trace('Screenshot: $e');
		});
		#else
		showPreview(BitmapData.fromImage(frame));
		#end
		if(ClientPrefs.data.flashing) flashTime = FLASH_TIME;
		try FlxG.sound.play(Paths.sound('screenshot')) catch(e:Dynamic) {}
	}

	#if sys
	static function ensureFolder():Void
	{
		if(!sys.FileSystem.exists(FOLDER)) sys.FileSystem.createDirectory(FOLDER);
	}

	static function save(frame:Image, name:String):String
	{
		ensureFolder();
		var base = FOLDER + name;
		var path = base + '.png';
		var index = 1;
		while(sys.FileSystem.exists(path) || sys.FileSystem.exists(path + '.part')) path = base + '-' + (index++) + '.png';
		var bytes = frame.encode(PNG);
		if(bytes == null) throw 'PNG encoding failed';
		try
		{
			sys.io.File.saveBytes(path + '.part', bytes);
			sys.FileSystem.rename(path + '.part', path);
		}
		catch(e:Dynamic)
		{
			if(sys.FileSystem.exists(path + '.part')) sys.FileSystem.deleteFile(path + '.part');
			throw e;
		}
		return path;
	}
	#end

	static function fileName():String
	{
		var where:String = 'Vortex Engine';
		if(states.PlayState.SONG != null && Std.isOfType(FlxG.state, states.PlayState)) where = states.PlayState.SONG.song;
		where = ~/[\\\/:*?"<>|]/g.replace(where, ' ').trim();
		if(where.length < 1) where = 'Vortex Engine';

		var date:Date = Date.now();
		inline function two(value:Int):String return (value < 10 ? '0' : '') + value;
		var stamp:String = '${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())} ${two(date.getHours())}h${two(date.getMinutes())}m${two(date.getSeconds())}s';
		return '$where $stamp';
	}

	function showPreview(bitmap:BitmapData):Void
	{
		// the picture at the top left, a fifth of the window, with a white edge
		if(picture.bitmapData != null) picture.bitmapData.dispose();
		picture.bitmapData = bitmap;
		picture.smoothing = true;
		var width:Float = FlxG.stage.stageWidth / 5;
		var height:Float = FlxG.stage.stageHeight / 5;
		outline.x = 5;
		outline.y = 5;
		outline.width = width + 10;
		outline.height = height + 10;
		picture.x = outline.x + 5;
		picture.y = outline.y + 5;
		picture.width = width;
		picture.height = height;
		preview.visible = true;
		preview.alpha = 0;
		previewTime = 0;
		// (over everything that's on the stage, the chat included)
		if(parent != null) parent.setChildIndex(this, parent.numChildren - 1);
	}

	function hidePreview():Void
	{
		previewTime = -1;
		preview.visible = false;
		preview.alpha = 0;
	}

	static function openFolder():Void
	{
		#if (sys && !mobile)
		try
		{
			ensureFolder();
			var full:String = sys.FileSystem.fullPath(FOLDER);
			// (no "\" at the end: Windows reads a "\" before the closing quote as a quote, and Explorer then opens Documents)
			while(full.endsWith('/') || full.endsWith('\\')) full = full.substr(0, full.length - 1);
			#if windows Sys.command('explorer', [full.split('/').join('\\')]);
			#elseif mac Sys.command('open', [full]);
			#else Sys.command('xdg-open', [full]); #end
		}
		catch(e:Dynamic) {}
		#end
	}
}
