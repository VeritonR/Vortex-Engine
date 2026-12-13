package states.editors;

// Some menu scripts open their engine's editor picker as a substate. Vortex
// has the same entry point as a full screen, so use its existing navigation.
@:keep
class EditorPickerSubstate extends flixel.FlxSubState
{
	override function create():Void
	{
		super.create();
		FlxTransitionableState.skipNextTransIn = true;
		MusicBeatState.switchState(new MasterEditorMenu());
	}
}
