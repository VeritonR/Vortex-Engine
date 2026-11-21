package funkin.ui.debug.charting.util;

/**
 * V-Slice's lists of the chart editor's dropdowns. Before 0.5 its note kinds were a map on this class (`NOTE_KINDS`), and mods of then
 * add their own kinds to it from a module (Twinsomnia's). The engine's chart editor is Psych's: the map is kept for those scripts.
 */
class ChartEditorDropdowns
{
	public static var NOTE_KINDS:Map<String, String> = [
		'' => 'Default',
		'~CUSTOM~' => 'Custom',
		'mom' => 'Mom Sings (Week 5)',
		'ugh' => 'Ugh (Week 7)',
		'hehPrettyGood' => 'Heh, Pretty Good (Week 7)'
	];

	public static function lookupNoteKind(noteKindId:String):{id:String, text:String}
	{
		if(noteKindId == null) return {id: '', text: 'Default'};
		var text:String = NOTE_KINDS.get(noteKindId);
		return {id: noteKindId, text: (text != null) ? text : 'Unknown'};
	}
}
