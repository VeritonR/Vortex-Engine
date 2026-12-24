package funkin.ui.debug.asseteditor;

/**
 * V-Slice 0.9's asset editor. The engine has editors of its own: it's here for the scripts that check if it's the screen they're on
 * (`Std.isOfType(event.targetState, AssetEditorState)`), which it never is.
 */
@:keep
class AssetEditorState extends flixel.FlxState
{
	public static var instance:AssetEditorState = null;
}
