package funkin.mobile.ui;

import flixel.FlxG;
import flixel.group.FlxGroup;
import flixel.util.FlxColor;
import funkin.graphics.FunkinCamera;

/**
 * What V-Slice's `MusicBeatState` and `MusicBeatSubState` do for their touch controls (`addHitbox()`, `addBackButton()`), shared by
 * the engine's two bases, which have the same fields (`hitbox`, `backButton`, `camControls`).
 */
class StateTouchParts
{
	public static function camera(current:Null<FunkinCamera>):FunkinCamera
	{
		if(current != null) return current;
		var made:FunkinCamera = new FunkinCamera('camControls');
		FlxG.cameras.add(made, false);
		made.bgColor = 0x0;
		return made;
	}

	public static function hitbox(group:FlxGroup, old:Null<FunkinHitbox>, camControls:FunkinCamera, visible:Bool, initInput:Bool,
			?schemeOverride:String, ?directionsOverride:Array<Int>, ?colorsOverride:Array<FlxColor>):FunkinHitbox
	{
		if(old != null)
		{
			old.kill();
			group.remove(old);
			old.destroy();
		}
		var made:FunkinHitbox = new FunkinHitbox(schemeOverride, true, directionsOverride, colorsOverride);
		made.cameras = [camControls];
		made.visible = visible;
		group.add(made);
		if(initInput) funkin.mobile.input.PreciseInputHandler.initializeHitbox(made);
		return made;
	}

	public static function backButton(group:FlxGroup, old:Null<FunkinBackButton>, camControls:FunkinCamera, xPos:Float, yPos:Float,
			color:FlxColor, confirmCallback:Void->Void, restOpacity:Float, instant:Bool):FunkinBackButton
	{
		if(old != null) group.remove(old);
		var made:FunkinBackButton = new FunkinBackButton(xPos, yPos, color, confirmCallback, restOpacity, instant);
		made.cameras = [camControls];
		group.add(made);
		return made;
	}

	public static function removeCamera(camControls:Null<FunkinCamera>):Void
	{
		if(camControls != null && FlxG.cameras.list.contains(camControls)) FlxG.cameras.remove(camControls);
	}
}
