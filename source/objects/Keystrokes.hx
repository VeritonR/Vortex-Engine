package objects;

import backend.ExtraKeys;
import backend.InputFormatter;
import flixel.group.FlxSpriteGroup;
import flixel.input.keyboard.FlxKey;
import flixel.util.FlxSpriteUtil;

/**
 * The keys the player presses, shown on the screen during a song (the "Keystrokes" option): a box for each arrow with the key it's on,
 * lit in the arrow's color while it's held, and how many keys per second are being pressed.
 *
 * "WASD": the 4 keys laid out like W A S D (up on top, left down right under it). "DFJK": all of them in a row, in the order of the
 * arrows; songs with more or fewer than 4 arrows always use this one. "Custom": each key where the player put it, for each number of
 * arrows (see options.KeystrokesEditorSubState).
 */
class Keystrokes extends FlxSpriteGroup
{
	static inline var MAX_SIZE:Int = 50;
	static inline var MAX_WIDTH:Float = 320; //(a row of many keys gets smaller boxes, to stay clear of the health bar)
	static inline var KPS_WIDTH:Int = 110;
	static inline var KPS_HEIGHT:Int = 22;

	var SIZE:Int = 50;
	var GAP:Int = 6;

	var boxes:Array<FlxSprite> = [];
	var fills:Array<FlxSprite> = [];
	var labels:Array<FlxText> = [];
	var kpsText:FlxText;
	var wasPressed:Array<Bool> = [];
	var presses:Array<Float> = []; //(when each press of the last second was)
	var time:Float = 0;

	// ------------------------------------------------------------------------------------------
	// "Custom": a list of numbers for each number of arrows, the x and y on the screen of each key, then the ones of the keys per second
	// ------------------------------------------------------------------------------------------

	static inline function rowSize(count:Int):Int
		return (count > 0) ? Std.int(Math.min(MAX_SIZE, (MAX_WIDTH + 6) / count - 6)) : MAX_SIZE;

	static inline function rowGap(size:Int):Int
		return Std.int(Math.max(3, size * 0.12));

	/**
	 * Where the keys are until they're moved: in a row, in the corner the other styles use.
	 */
	public static function defaultSpots(count:Int):Array<Float>
	{
		var size:Int = rowSize(count);
		var gap:Int = rowGap(size);
		var top:Float = ClientPrefs.data.downScroll ? 20 : FlxG.height - (size + gap + KPS_HEIGHT) - 20;
		var spots:Array<Float> = [];
		for (i in 0...count)
		{
			spots.push(20 + i * (size + gap));
			spots.push(top);
		}
		spots.push(20 + (count * (size + gap) - gap - KPS_WIDTH) / 2);
		spots.push(top + size + gap);
		return spots;
	}

	/**
	 * Where the player put the keys of that number of arrows.
	 */
	public static function customSpots(count:Int):Array<Float>
	{
		var all:Array<Array<Float>> = ClientPrefs.data.keystrokesLayouts;
		var saved:Array<Float> = (all != null && count < all.length) ? all[count] : null;
		return (saved != null && saved.length == (count + 1) * 2) ? saved.copy() : defaultSpots(count);
	}

	/**
	 * Keeps where the keys of that number of arrows are. Null goes back to where they start.
	 */
	public static function saveSpots(count:Int, spots:Array<Float>):Void
	{
		if(ClientPrefs.data.keystrokesLayouts == null) ClientPrefs.data.keystrokesLayouts = [];
		var all:Array<Array<Float>> = ClientPrefs.data.keystrokesLayouts;
		while(all.length <= ExtraKeys.MAX) all.push([]);
		all[count] = (spots != null) ? spots.copy() : [];
	}

	// ------------------------------------------------------------------------------------------

	/**
	 * @param zoom 	How big a "Custom" layout is shown (the preview of the options has the whole screen in a small one).
	 */
	public function new(style:String, actions:Array<String>, zoom:Float = 1)
	{
		super();
		var count:Int = actions.length;
		var wasd:Bool = (style == 'WASD' && count == 4);
		var custom:Bool = (style == 'Custom');
		if(!wasd && count > 0)
		{
			SIZE = rowSize(count);
			GAP = rowGap(SIZE);
		}

		// where each column's box goes: WASD has the up arrow (column 2) on top of the down one
		var places:Array<Float> = [];
		var width:Float = 0;
		if(custom)
		{
			places = [for (spot in customSpots(count)) spot * zoom];
			SIZE = Std.int(Math.max(10, SIZE * zoom));
		}
		else if(wasd)
		{
			for (spot in [0, 1, 1, 1, 1, 0, 2, 1]) places.push(spot * (SIZE + GAP));
			width = 3 * (SIZE + GAP) - GAP;
		}
		else
		{
			for (i in 0...count)
			{
				places.push(i * (SIZE + GAP));
				places.push(0);
			}
			width = count * (SIZE + GAP) - GAP;
		}

		for (i in 0...count)
		{
			var x:Float = places[i * 2];
			var y:Float = places[i * 2 + 1];

			// the box: a dark rounded square with a light outline, and its color under it while held
			var fill:FlxSprite = new FlxSprite(x, y).makeGraphic(SIZE, SIZE, FlxColor.TRANSPARENT, true);
			FlxSpriteUtil.drawRoundRect(fill, 0, 0, SIZE, SIZE, SIZE * 0.28, SIZE * 0.28, FlxColor.WHITE);
			var colors:Array<FlxColor> = ExtraKeys.rgbOf(i, false);
			fill.color = (colors != null) ? colors[0] : FlxColor.WHITE;
			fill.alpha = 0;
			add(fill);
			fills.push(fill);

			var box:FlxSprite = new FlxSprite(x, y).makeGraphic(SIZE, SIZE, FlxColor.TRANSPARENT, true);
			FlxSpriteUtil.drawRoundRect(box, 1, 1, SIZE - 2, SIZE - 2, SIZE * 0.28, SIZE * 0.28, 0x66000000, {thickness: 2, color: 0xCCFFFFFF});
			add(box);
			boxes.push(box);

			var textSize:Int = Std.int(Math.max(10, SIZE * 0.36));
			var label:FlxText = new FlxText(x, y + SIZE / 2 - 11, SIZE, keyName(actions[i]), textSize);
			label.setFormat(Paths.font('vcr.ttf'), textSize, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
			label.borderSize = (zoom < 1) ? 1 : 1.5;
			if(label.text.length > 3) label.size = Std.int(Math.max(8, textSize * 0.65)); //("SPACE", "SHIFT"...)
			label.y = y + (SIZE - label.height) / 2;
			add(label);
			labels.push(label);

			wasPressed.push(false);
		}

		var rows:Int = wasd ? 2 : 1;
		var kpsSize:Int = (zoom < 1) ? 10 : 16;
		if(custom)
		{
			// (small, the text would need more room than its share of the screen)
			width = Math.max(KPS_WIDTH * zoom, 60);
			kpsText = new FlxText(places[count * 2] + (KPS_WIDTH * zoom - width) / 2, places[count * 2 + 1], width, '0 KPS', kpsSize);
		}
		else kpsText = new FlxText(0, rows * (SIZE + GAP), width, '0 KPS', kpsSize);
		kpsText.setFormat(Paths.font('vcr.ttf'), kpsSize, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		kpsText.borderSize = (zoom < 1) ? 1 : 1.5;
		add(kpsText);
	}

	// The first key of an action, as it's written in the Controls menu
	static function keyName(action:String):String
	{
		var binds:Array<FlxKey> = ClientPrefs.keyBinds.get(action);
		if(binds != null)
			for (key in binds)
				if(key != NONE) return InputFormatter.getKeyName(key);
		return '-';
	}

	// ------------------------------------------------------------------------------------------
	// What the editor moves: each key by its column, and after them (index = how many keys there are) the keys per second
	// ------------------------------------------------------------------------------------------

	public function placeItem(index:Int, x:Float, y:Float):Void
	{
		if(index >= boxes.length)
		{
			kpsText.setPosition(x, y);
			return;
		}
		fills[index].setPosition(x, y);
		boxes[index].setPosition(x, y);
		labels[index].setPosition(x, y + (SIZE - labels[index].height) / 2);
	}

	public inline function itemWidth(index:Int):Float
		return (index >= boxes.length) ? kpsText.width : SIZE;

	public inline function itemHeight(index:Int):Float
		return (index >= boxes.length) ? kpsText.height : SIZE;

	// ------------------------------------------------------------------------------------------

	/**
	 * Which columns are held now.
	 */
	public function setPressed(pressed:Array<Bool>, elapsed:Float):Void
	{
		time += elapsed;
		for (i in 0...fills.length)
		{
			var held:Bool = (i < pressed.length && pressed[i] == true);
			if(held && !wasPressed[i]) presses.push(time);
			wasPressed[i] = held;

			// (lights up at once, fades out a bit slower)
			var target:Float = held ? 0.9 : 0;
			fills[i].alpha = held ? target : Math.max(0, fills[i].alpha - elapsed * 6);
			var scale:Float = held ? 0.92 : 1;
			for (part in [fills[i], boxes[i], labels[i]])
				part.scale.set(FlxMath.lerp(part.scale.x, scale, Math.min(1, elapsed * 20)), FlxMath.lerp(part.scale.y, scale, Math.min(1, elapsed * 20)));
			labels[i].color = held ? FlxColor.BLACK : FlxColor.WHITE;
			labels[i].borderColor = held ? FlxColor.WHITE : FlxColor.BLACK;
		}
		while(presses.length > 0 && time - presses[0] > 1) presses.shift();
		var text:String = presses.length + ' KPS';
		if(kpsText.text != text) kpsText.text = text;
	}
}
