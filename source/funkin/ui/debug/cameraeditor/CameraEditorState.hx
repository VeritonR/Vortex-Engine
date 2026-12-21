package funkin.ui.debug.cameraeditor;

/**
 * V-Slice 0.9's camera editor. The engine doesn't have it: it's here for the scripts that check if it's the screen they're on
 * (`Std.isOfType(FlxG.state, CameraEditorState)`, `CameraEditorState.instance != null`), which it never is.
 */
class CameraEditorState extends flixel.FlxState
{
	public static var instance:CameraEditorState = null;

	/**
	 * The editor's camera box (`cameraRect.setFocusPoint(x, y, instant)`), never there.
	 */
	public var cameraRect:Dynamic = null;

	/**
	 * V-Slice 0.9's: what the editor was opened with (`CameraEditorParams`).
	 */
	public var params:Dynamic = null;

	public function new(?params:Dynamic)
	{
		super();
		this.params = params;
	}
}
