package funkin.play.notes.notekind;

/**
 * Lets scripts reach the note kinds of the mod being played.
 */
class NoteKindManager
{
	/**
	 * V-Slice's list of the note kinds, by name: the mod's scripted ones, and the ones its scripts make and put on it
	 * (`noteKinds.set("alt", new NoteKind("alt", ...))`, for a kind with its own singing animations).
	 */
	public static var noteKinds:NoteKindList = new NoteKindList();

	public static function getNoteKind(?noteKind:String):NoteKind
	{
		return (noteKind != null) ? backend.VSliceScripts.getNoteKind(noteKind) : null;
	}

	public static function getNoteStyleId(noteKind:String, ?suffix:String):String
	{
		var kind:NoteKind = getNoteKind(noteKind);
		var id:String = (kind != null) ? kind.noteStyleId : null;

		// the kind's version of a style of its own, when there's one ("(kind's style)-(suffix)")
		if(id != null && suffix != null && suffix.length > 0 && funkin.data.notestyle.NoteStyleRegistry.instance.hasEntry('$id-$suffix'))
			id = '$id-$suffix';
		return id;
	}

	/**
	 * The note style of a note kind, null for the kinds that don't have one.
	 */
	public static function getNoteStyle(noteKind:String, ?suffix:String):funkin.play.notes.notestyle.NoteStyle
	{
		var id:String = getNoteStyleId(noteKind, suffix);
		return (id != null) ? funkin.data.notestyle.NoteStyleRegistry.instance.fetchEntry(id) : null;
	}
}

/**
 * What V-Slice's `Map<String, NoteKind>` of the note kinds does, over the engine's own (see `NoteKindManager.noteKinds`).
 */
class NoteKindList
{
	public function new() {}

	public function get(kind:String):NoteKind return backend.VSliceScripts.getNoteKind(kind);
	public function exists(kind:String):Bool return get(kind) != null;
	public function set(kind:String, value:NoteKind):Void backend.VSliceScripts.setNoteKind(kind, value);
	public function remove(kind:String):Bool return backend.VSliceScripts.removeNoteKind(kind);
	public function keys():Iterator<String> return backend.VSliceScripts.noteKindNames().iterator();
	public function iterator():Iterator<NoteKind> return [for (name in backend.VSliceScripts.noteKindNames()) get(name)].iterator();
	public function keyValueIterator():KeyValueIterator<String, NoteKind>
		return [for (name in backend.VSliceScripts.noteKindNames()) {key: name, value: get(name)}].iterator();
	public function copy():Map<String, NoteKind> return [for (name in backend.VSliceScripts.noteKindNames()) name => get(name)];
	public function toString():String return Std.string(backend.VSliceScripts.noteKindNames());
}
