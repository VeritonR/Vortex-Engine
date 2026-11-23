package funkin.mobile.input;

import flixel.input.actions.FlxActionInput;
import flixel.math.FlxPoint;
import funkin.mobile.ui.FunkinHitbox;

/**
 * V-Slice's controls for phones. The engine's touch controls are its own (`backend.TouchControls`); a `FunkinHitbox` that a script
 * makes is linked to them here, so its hints press the notes like the engine's.
 */
class ControlsHandler
{
	// (false on a phone, which is played by touching it, like V-Slice's there: mods show their things for phones then. A computer, or a
	// phone with the Computer Interface option, has a keyboard to them)
	public static var usingExternalInputDevice(get, never):Bool;
	static function get_usingExternalInputDevice():Bool return !backend.TouchControls.phoneInterface();
	public static var hasExternalInputDevice(get, never):Bool;
	static function get_hasExternalInputDevice():Bool return !backend.TouchControls.phoneInterface();
	public static var lastInputDevice:Dynamic = null;

	static var linked:Array<HitboxTouchArea> = [];

	/**
	 * Makes the hints of the hitbox press the note keys of their direction.
	 */
	public static function setupHitbox(controls:Dynamic, hitbox:FunkinHitbox, cachedInput:Array<FlxActionInput>):Void
	{
		if(hitbox == null) return;
		var area:HitboxTouchArea = new HitboxTouchArea(hitbox, cachedInput);
		linked.push(area);
		backend.TouchControls.add(area);
	}

	/**
	 * Unlinks the hitbox that `setupHitbox()` linked with these inputs.
	 */
	public static function removeCachedInput(controls:Dynamic, cachedInput:Array<FlxActionInput>):Void
	{
		for (area in linked.copy())
		{
			if(area.cachedInput != cachedInput) continue;
			linked.remove(area);
			backend.TouchControls.remove(area);
		}
	}
}

private class HitboxTouchArea implements backend.TouchControls.TouchArea
{
	static final BINDS:Array<String> = ['note_left', 'note_down', 'note_up', 'note_right'];

	public var hitbox:FunkinHitbox;
	public var cachedInput:Array<FlxActionInput>;

	public function new(hitbox:FunkinHitbox, cachedInput:Array<FlxActionInput>)
	{
		this.hitbox = hitbox;
		this.cachedInput = cachedInput;
	}

	public function touch(points:Array<FlxPoint>, held:Map<String, Bool>):Void
	{
		if(hitbox == null || hitbox.members == null || !hitbox.exists || !hitbox.active) return;
		for (hint in hitbox.members)
		{
			if(hint == null || !hint.exists || !hint.pressed) continue;
			var direction:Int = @:privateAccess hint.noteDirection;
			held.set(BINDS[((direction % 4) + 4) % 4], true);
		}
	}
}
