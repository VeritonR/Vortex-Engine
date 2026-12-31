package objects;

import flixel.system.FlxAssets.FlxSoundAsset;
import flixel.system.ui.FlxSoundTray;
import openfl.display.Bitmap;
import openfl.display.BitmapData;
import openfl.display.Shape;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.text.TextFormatAlign;
import states.editors.content.ChartEditorStyle as Style;

/**
 * The volume, shown on the top of the screen when it changes: 20 blocks of 5% each (flixel's has ten), the last one lit
 * only in part when the volume is between two of them. The same size on any window. The keys are read by `backend.VolumeKeys`.
 */
class VolumeBar extends FlxSoundTray
{
	static inline var BLOCKS:Int = 20;
	static inline var BLOCK:Int = 12;
	static inline var SPACE:Int = 3;
	static inline var WIDTH:Int = MARGIN * 2 + BLOCKS * (BLOCK + SPACE) - SPACE;
	static inline var HEIGHT:Int = 58;
	static inline var MARGIN:Int = 16;
	static inline var TOP:Float = 31.5;
	static inline var THICK:Int = 12;
	/** How thick the black lines around the blocks and the number are. */
	static inline var LINE:Float = 1.6;
	static inline var GAP:Int = 10;

	var blocks:Array<Shape> = [];
	// (the number, white, over 8 black ones around it: its line)
	var number:Array<TextField> = [];
	// (its size, for a window 720 high)
	var size:Float = 1;
	var shown:String = null;
	var shownVolume:Float = -1;

	public function new()
	{
		super();
		removeChildren();
		_bars = [];

		// images/volumeBar.png, with "VOLUME" on it, drawn 3 times bigger. A copy of its own: the game frees its pictures between screens
		var picture:BitmapData = null;
		var path:String = Paths.getSharedPath('images/volumeBar.png');
		#if sys
		try picture = BitmapData.fromFile(backend.MobileStorage.forLime(path)) catch(e:Dynamic) trace('VolumeBar: $e');
		#else
		picture = openfl.utils.Assets.getBitmapData(path, false);
		#end
		if(picture != null)
		{
			var bitmap:Bitmap = new Bitmap(picture, null, true);
			bitmap.width = WIDTH;
			bitmap.height = HEIGHT;
			addChild(bitmap);
		}

		var back:Shape = new Shape();
		back.graphics.beginFill(0x000000);
		for (i in 0...BLOCKS) back.graphics.drawRoundRect(MARGIN + i * (BLOCK + SPACE) - LINE, TOP - LINE, BLOCK + LINE * 2, THICK + LINE * 2, 5, 5);
		back.graphics.beginFill(Style.EDGE);
		for (i in 0...BLOCKS) back.graphics.drawRect(MARGIN + i * (BLOCK + SPACE), TOP, BLOCK, THICK);
		back.graphics.endFill();
		addChild(back);

		// (drawn once: only how wide each one is changes)
		for (i in 0...BLOCKS)
		{
			var block:Shape = new Shape();
			block.graphics.beginFill(0xFFFFFF);
			block.graphics.drawRect(0, 0, BLOCK, THICK);
			block.graphics.endFill();
			block.x = MARGIN + i * (BLOCK + SPACE);
			block.y = TOP;
			addChild(block);
			blocks.push(block);
		}

		for (i in 0...8) number.push(makeText(0x000000, Math.cos(i * Math.PI / 4) * LINE, Math.sin(i * Math.PI / 4) * LINE));
		_label = makeText(0xFFFFFF, 0, 0);
		number.push(_label);

		screenCenter();
		y = hiddenY();
		visible = false;
	}

	function makeText(color:Int, moveX:Float, moveY:Float):TextField
	{
		var text:TextField = new TextField();
		var font:openfl.text.Font = openfl.utils.Assets.getFont(Paths.font('YoureGone-Regular.otf'));
		text.defaultTextFormat = new TextFormat((font != null) ? font.fontName : '_sans', 18, color, null, null, null, null, null, TextFormatAlign.RIGHT);
		text.embedFonts = (font != null);
		text.selectable = false;
		text.mouseEnabled = false;
		text.x = MARGIN + moveX;
		text.y = 5 + moveY;
		text.width = WIDTH - MARGIN * 2;
		text.height = 26;
		addChild(text);
		return text;
	}

	inline function hiddenY():Float return -(HEIGHT + 4) * size;

	override public function update(ms:Float):Void
	{
		var elapsed:Float = Math.min(ms / 1000, 0.1);
		if(_timer > 0) _timer -= elapsed;

		var target:Float = (_timer > 0) ? GAP * size : hiddenY();
		y = FlxMath.lerp(target, y, Math.exp(-elapsed * 14));
		if(_timer > 0 || y > hiddenY() + size) return;

		visible = false;
		active = false;
		#if FLX_SAVE
		if(FlxG.save.isBound)
		{
			keep();
			FlxG.save.flush();
		}
		#end
	}

	// (written on the file when the bar leaves, or by the game closing before that)
	function keep():Void
	{
		#if FLX_SAVE
		if(!FlxG.save.isBound) return;
		FlxG.save.data.mute = FlxG.sound.muted;
		FlxG.save.data.volume = FlxG.sound.volume;
		#end
	}

	override public function showAnim(volume:Float, ?sound:FlxSoundAsset, duration = 1.0, label = "VOLUME"):Void
	{
		if(sound != null) FlxG.sound.play(FlxG.assets.getSoundAddExt(sound));

		if(!visible)
		{
			screenCenter();
			y = hiddenY();
		}
		_timer = duration;
		visible = true;
		active = true;
		keep();

		// ("VOLUME" is on the picture: only what a script says instead of it is written)
		var text:String = (label != 'VOLUME') ? label : FlxG.sound.muted ? Language.getPhrase('volume_muted', 'MUTED') : Math.round(volume * 100) + '%';
		if(shown == text && shownVolume == volume) return;
		if(shown != text) for (field in number) field.text = text;
		shown = text;
		shownVolume = volume;
		for (i => block in blocks)
		{
			var lit:Float = FlxMath.bound(volume * BLOCKS - i, 0, 1);
			block.visible = lit > 0.01;
			block.scaleX = lit;
		}
	}

	override public function screenCenter():Void
	{
		// (called by flixel's own constructor too, and each time the window changes its size)
		var stage = openfl.Lib.current.stage;
		size = Math.min(stage.stageWidth / 1280, stage.stageHeight / 720);
		scaleX = scaleY = size;
		x = (stage.stageWidth - WIDTH * size) / 2 - FlxG.game.x;
	}
}
