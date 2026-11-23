package options;

import backend.TouchControls.TouchNotes;
import flixel.FlxCamera;
import openfl.display.Bitmap;
import openfl.geom.Rectangle;

private typedef EditorButton = {bg:FlxSprite, label:FlxText, run:Void->Void}

/**
 * Where the buttons of the "Buttons" touch controls go (Options > Mobile Options > Touch Controls, ENTER or a touch on "Buttons"):
 * the buttons are shown where a song puts them, and dragging one moves its whole column (the left one or the right one). Their size
 * is changed with the buttons in the middle of the screen. Used with a finger or the mouse; it's saved when it's closed.
 */
class TouchButtonsEditorSubState extends MusicBeatSubstate
{
	static inline final COUNT:Int = 4; //(the columns move the same way with any number of arrows)
	static inline final STEP_OF_SIZE:Float = 0.05;
	static inline final SMALLEST:Float = 0.6;
	static inline final BIGGEST:Float = 1.6;

	var cam:FlxCamera;
	var mouseBefore:Bool;
	var holder:openfl.display.Sprite = new openfl.display.Sprite();
	var previews:Array<Bitmap> = [];
	var place:Rectangle = new Rectangle();

	var buttons:Array<EditorButton> = [];
	var sizeText:FlxText;

	var dragging:Int = -1; //(the column being dragged: 0 left, 1 right)
	var dragStartX:Float = 0;
	var dragStartY:Float = 0;
	var movedBefore:Array<Float> = null;

	override function create()
	{
		mouseBefore = FlxG.mouse.visible;
		FlxG.mouse.visible = true;

		// (a camera of its own, over the menus)
		cam = new FlxCamera();
		cam.bgColor = 0xC0101018;
		FlxG.cameras.add(cam, false);
		cameras = [cam];

		var title:FlxText = new FlxText(0, 40, FlxG.width, Language.getPhrase('touch_buttons_editor_title', 'Drag the buttons to move them'), 32);
		title.setFormat(Paths.font('vcr.ttf'), 32, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		title.borderSize = 2;
		add(title);

		sizeText = new FlxText(0, 200, FlxG.width, '', 28);
		sizeText.setFormat(Paths.font('vcr.ttf'), 28, FlxColor.WHITE, CENTER, OUTLINE, FlxColor.BLACK);
		sizeText.borderSize = 2;
		add(sizeText);

		var middle:Float = FlxG.width / 2;
		makeButton('-', middle - 170, 250, 90, () -> changeSize(-STEP_OF_SIZE));
		makeButton('+', middle + 80, 250, 90, () -> changeSize(STEP_OF_SIZE));
		makeButton(Language.getPhrase('touch_buttons_editor_reset', 'Reset'), middle - 170, 340, 160, reset);
		makeButton(Language.getPhrase('touch_buttons_editor_done', 'Done'), middle + 10, 340, 160, close);
		refreshSize();

		for (i in 0...COUNT)
		{
			var preview:Bitmap = new Bitmap(TouchNotes.buttonGraphic(i), AUTO, true);
			holder.addChild(preview);
			previews.push(preview);
		}
		if(FlxG.game.parent != null) FlxG.game.parent.addChild(holder);
		placePreviews();
		super.create();
	}

	function makeButton(text:String, x:Float, y:Float, width:Int, run:Void->Void):Void
	{
		var bg:FlxSprite = new FlxSprite(x, y).makeGraphic(width, 70, 0xFF2E2E3A);
		add(bg);
		var label:FlxText = new FlxText(x, y + 18, width, text, 30);
		label.setFormat(Paths.font('vcr.ttf'), 30, FlxColor.WHITE, CENTER);
		add(label);
		buttons.push({bg: bg, label: label, run: run});
	}

	function refreshSize():Void
	{
		sizeText.text = Language.getPhrase('touch_buttons_editor_size', 'Size: {1}%', [Math.round(ClientPrefs.data.touchButtonSize * 100)]);
	}

	function changeSize(by:Float):Void
	{
		var size:Float = Math.round((ClientPrefs.data.touchButtonSize + by) * 100) / 100;
		ClientPrefs.data.touchButtonSize = Math.max(SMALLEST, Math.min(BIGGEST, size));
		refreshSize();
	}

	function reset():Void
	{
		ClientPrefs.data.touchButtonsLeft = [0, 0];
		ClientPrefs.data.touchButtonsRight = [0, 0];
		ClientPrefs.data.touchButtonSize = 1;
		refreshSize();
	}

	// The buttons where a song puts them, in the window's pixels
	function placePreviews():Void
	{
		var width:Float = FlxG.stage.stageWidth;
		var height:Float = FlxG.stage.stageHeight;
		var scale:Float = FlxG.scaleMode.scale.y;
		for (i => preview in previews)
		{
			TouchNotes.buttonPlace(i, COUNT, width, height, scale, place);
			preview.x = place.x;
			preview.y = place.y;
			preview.width = place.width;
			preview.height = place.height;
			preview.alpha = (dragging == columnOf(i)) ? 1 : 0.7;
		}
	}

	inline function columnOf(i:Int):Int return (i < Math.ceil(COUNT / 2)) ? 0 : 1;

	inline function movedOf(column:Int):Array<Float> return (column == 0) ? ClientPrefs.data.touchButtonsLeft : ClientPrefs.data.touchButtonsRight;

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		var windowX:Float = FlxG.stage.mouseX;
		var windowY:Float = FlxG.stage.mouseY;
		if(FlxG.mouse.justPressed)
		{
			var mouse = FlxG.mouse.getScreenPosition(cam);
			var picked:EditorButton = null;
			for (button in buttons)
				if(mouse.x >= button.bg.x && mouse.x <= button.bg.x + button.bg.width && mouse.y >= button.bg.y && mouse.y <= button.bg.y + button.bg.height)
					picked = button;
			mouse.put();
			if(picked != null)
			{
				FlxG.sound.play(Paths.sound('scrollMenu'));
				picked.run();
				return;
			}
			for (i => preview in previews)
			{
				// (the circle, and a bit past it: a finger isn't precise)
				var radius:Float = preview.width / 2;
				var dx:Float = windowX - (preview.x + radius);
				var dy:Float = windowY - (preview.y + radius);
				if(dx * dx + dy * dy > radius * radius * 1.3) continue;
				dragging = columnOf(i);
				dragStartX = windowX;
				dragStartY = windowY;
				movedBefore = movedOf(dragging).copy();
				break;
			}
		}

		if(dragging >= 0)
		{
			if(FlxG.mouse.pressed) moveColumn(windowX, windowY);
			else dragging = -1;
		}

		for (button in buttons)
		{
			var mouse = FlxG.mouse.getScreenPosition(cam);
			var over:Bool = mouse.x >= button.bg.x && mouse.x <= button.bg.x + button.bg.width && mouse.y >= button.bg.y && mouse.y <= button.bg.y + button.bg.height;
			mouse.put();
			button.bg.color = (over && FlxG.mouse.pressed) ? 0xFF8A8AA8 : (over ? 0xFFB8B8D0 : FlxColor.WHITE);
		}

		if(controls.BACK)
		{
			close();
			return;
		}
		placePreviews();
	}

	// The column dragged follows the finger, kept on the screen: what's kept is how far it really moved (so dragging it back from
	// the edge brings it back right away)
	function moveColumn(windowX:Float, windowY:Float):Void
	{
		var scale:Float = FlxG.scaleMode.scale.y;
		if(scale <= 0) return;
		var width:Float = FlxG.stage.stageWidth;
		var height:Float = FlxG.stage.stageHeight;
		var first:Int = (dragging == 0) ? 0 : COUNT - 1;

		var moved:Array<Float> = movedOf(dragging);
		moved[0] = 0;
		moved[1] = 0;
		var home:Rectangle = TouchNotes.buttonPlace(first, COUNT, width, height, scale, new Rectangle());
		moved[0] = movedBefore[0] + (windowX - dragStartX) / scale;
		moved[1] = movedBefore[1] + (windowY - dragStartY) / scale;
		TouchNotes.buttonPlace(first, COUNT, width, height, scale, place);
		moved[0] = Math.round((place.x - home.x) / scale);
		moved[1] = Math.round((place.y - home.y) / scale);
	}

	override function close()
	{
		ClientPrefs.saveSettings();
		super.close();
	}

	override function destroy()
	{
		if(holder.parent != null) holder.parent.removeChild(holder);
		for (preview in previews)
			if(preview.bitmapData != null) preview.bitmapData.dispose();
		FlxG.mouse.visible = mouseBefore;
		if(cam != null && FlxG.cameras.list.contains(cam)) FlxG.cameras.remove(cam);
		super.destroy();
	}
}
