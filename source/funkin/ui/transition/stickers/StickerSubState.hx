package funkin.ui.transition.stickers;

import flixel.FlxState;

/**
 * What V-Slice scripts go to another screen with, with the stickers covering the way (IndieCross' game overs):
 *
 *     openSubState(new StickerSubState({targetState: (sticker) -> FreeplayState.build(null, sticker), stickerPack: 'standard-bf'}));
 *
 * The engine has its own sticker transition (`backend.StickerTransition`), with the same sticker packs: this hands it the screen and
 * the pack. Without a screen it goes to Freeplay, like V-Slice's.
 */
class StickerSubState extends backend.MusicBeatSubstate
{
	var targetState:Dynamic = null;
	var stickerPackId:String = null;
	var started:Bool = false;

	public function new(?params:Dynamic)
	{
		super();
		if(params != null)
		{
			targetState = Reflect.field(params, 'targetState');
			stickerPackId = Reflect.field(params, 'stickerPack');
		}
	}

	override function create():Void
	{
		super.create();
		start();
	}

	function start():Void
	{
		if(started) return;
		started = true;

		var target:FlxState = null;
		if(targetState != null)
		{
			var made:Dynamic = Reflect.isFunction(targetState) ? Reflect.callMethod(null, targetState, [this]) : targetState;
			target = Std.downcast(made, FlxState);
		}
		if(target == null) target = new states.FreeplayState();

		backend.StickerTransition.prepare((stickerPackId != null && stickerPackId.length > 0) ? stickerPackId : null);
		backend.StickerTransition.switchState(target);
	}
}

/**
 * V-Slice's layer that draws the stickers above the game while the screens change (its stickers stay on screen between two states).
 * The engine's own transition (`backend.StickerTransition`) has its own; this is V-Slice's, for scripts that make one.
 */
@:access(flixel.FlxCamera)
@:access(openfl.display.DisplayObject)
class StickerTransitionSprite extends openfl.display.Sprite
{
	public var stickersCamera:FlxCamera;
	public var grpStickers:flixel.group.FlxGroup.FlxTypedGroup<StickerSprite>;

	public function new():Void
	{
		super();
		visible = false;
		stickersCamera = new FlxCamera();
		stickersCamera.bgColor = 0x00000000;
		addChild(stickersCamera.flashSprite);
		FlxG.signals.gameResized.add((_, _) -> this.onResize());
		scrollRect = new openfl.geom.Rectangle();
		onResize();
	}

	public function update(elapsed:Float):Void
	{
		stickersCamera.visible = visible;
		if (!visible) return;
		if (grpStickers != null) grpStickers.update(elapsed);
		stickersCamera.update(elapsed);

		stickersCamera.clearDrawStack();
		if (stickersCamera.canvas != null) stickersCamera.canvas.graphics.clear();

		if (grpStickers != null) grpStickers.draw();

		stickersCamera.render();
	}

	public function insert():Void
	{
		FlxG.addChildBelowMouse(this, 1);

		visible = true;
		onResize();
	}

	public function clear():Void
	{
		FlxG.removeChild(this);
		visible = false;
		grpStickers = null;
		stickersCamera.clearDrawStack();
		if (stickersCamera.canvas != null) stickersCamera.canvas.graphics.clear();
	}

	public function onResize():Void
	{
		x = y = 0;
		scaleX = 1;
		scaleY = 1;

		// Adjusting camera and container cropping to the game resolution
		__scrollRect.setTo(0, 0, FlxG.camera._scrollRect.scrollRect.width, FlxG.camera._scrollRect.scrollRect.height);

		stickersCamera.onResize();
		stickersCamera._scrollRect.scrollRect = scrollRect;
	}

	public function setupStickers(group:flixel.group.FlxGroup.FlxTypedGroup<StickerSprite>):Void
	{
		grpStickers = group;
		grpStickers.camera = stickersCamera;
	}
}
