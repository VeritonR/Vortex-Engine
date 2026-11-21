package funkin.ui;

/**
 * The buttons of a `Prompt` (V-Slice's, in its own module here so scripts find it by `funkin.ui.ButtonStyle` too).
 */
enum ButtonStyle
{
	Ok;
	Yes_No;
	Custom(yes:String, no:Null<String>);
	None;
}
