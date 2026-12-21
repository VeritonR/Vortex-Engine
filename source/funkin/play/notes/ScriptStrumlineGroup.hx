package funkin.play.notes;

import flixel.group.FlxGroup;
import funkin.data.song.SongData.SongNoteData;
import funkin.play.notes.Strumline.NoteList;
import funkin.util.Constants;
import objects.Note;
import objects.StrumGroup;
import objects.StrumNote;

/**
 * A strumline added to PlayState by a script. As in V-Slice's updateNotes,
 * the line queues chart data and renders only nearby notes. The script
 * decides when to hit them and which character sings.
 */
class ScriptStrumlineGroup extends FlxGroup
{
	final line:Strumline;
	public final receptors = new StrumGroup();
	final pieces = new FlxTypedGroup<Note>();
	public final heads:NoteList;
	public final holds:NoteList;
	public var next:Int = 0;
	var headAlpha:Float = 1;
	var holdAlpha:Float = 1;

	public function new(line:Strumline)
	{
		super();
		this.line = line;
		heads = new NoteList([], () -> headAlpha, value -> setAlpha(false, value));
		holds = new NoteList([], () -> holdAlpha, value -> setAlpha(true, value));
		for(i in 0...Strumline.KEY_COUNT)
		{
			var receptor = new StrumNote(0, 0, i, line.isPlayer ? 1 : 0);
			receptor.downScroll = line.isDownscroll;
			receptors.add(receptor);
		}
		add(receptors);
		pieces.active = false; // Psych's Note.update would automatically hit opponent notes.
		add(pieces);
	}

	function setAlpha(sustain:Bool, value:Float):Void
	{
		if(sustain) holdAlpha = value;
		else headAlpha = value;
		for(piece in pieces.members)
			if(piece != null && piece.isSustainNote == sustain) piece.multAlpha = value;
	}

	public function clearNotes():Void
	{
		next = 0;
		for(piece in pieces.members) if(piece != null) piece.destroy();
		pieces.clear();
		heads.members.resize(0);
		holds.members.resize(0);
	}

	public function hit(note:Note, remove:Bool):Void
	{
		if(note == null || !note.alive || !pieces.members.contains(note)) return;
		var receptor = receptors.members[note.noteData];
		receptor.playAnim('confirm', true);
		receptor.resetAnim = 0.15;
		note.wasGoodHit = note.hitByOpponent = true;
		if(remove) note.kill();
		else note.multAlpha = 0.5;
	}

	public function discard(note:Note):Void
	{
		if(note == null || !pieces.members.contains(note)) return;
		note.kill();
		for(piece in note.tail) piece.kill();
	}

	function spawn(state:states.PlayState, data:SongNoteData):Void
	{
		var column = data.getDirection();
		if(column < 0 || column >= backend.ExtraKeys.keyCount) return;
		// Chart data already has the player's note offset.
		var made = state.buildNotePieces(data.time - ClientPrefs.data.noteOffset, column, line.isPlayer, data.length, '');
		var head = made[0];
		var sprite = NoteSprite.get(head);
		sprite.noteData = data;
		heads.members.push(sprite);
		if(head.tail.length > 0) holds.members.push(SustainTrail.get(head));
		var style = line.noteStyle;
		for(piece in made)
		{
			if(style != null && !style.usesEngineLook(piece.isSustainNote ? 'holdNote' : 'note')) style.applyToNote(piece);
			if(!piece.isSustainNote || holdAlpha != 1) piece.multAlpha = piece.isSustainNote ? holdAlpha : headAlpha;
			pieces.add(piece);
		}
		line.noteBuilt(head);
		line.onNoteIncoming.dispatch(sprite);
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		var state = states.PlayState.instance;
		if(state == null) return;
		var now = backend.Conductor.songPosition;
		var speed = line.scrollSpeed;
		var ahead = line.useCustomRenderDistance ? line.customRenderDistanceMs
			: FlxG.height / Constants.PIXELS_PER_MS / (speed > 0 && speed < 1 ? speed : 1);
		var data = line.noteData;
		while(next < data.length)
		{
			var item = data[next];
			if(item != null && item.time > now + ahead) break;
			next++;
			if(item != null && item.time >= now - Constants.HIT_WINDOW_MS) spawn(state, item);
		}

		var beat = 60000 / states.PlayState.SONG.bpm;
		var index = heads.members.length;
		while(index > 0)
		{
			var sprite:NoteSprite = heads.members[--index];
			var head = sprite.note;
			var receptor = receptors.members[head.noteData];
			if(head.alive)
			{
				head.followStrumNote(receptor, beat, speed / state.playbackRate);
				if(now > head.strumTime + ahead) head.kill();
			}
			var held = head.wasGoodHit;
			var ended = now >= head.strumTime + head.sustainLength;
			for(piece in head.tail)
			{
				if(!piece.alive) continue;
				if(held && (ended || now > piece.strumTime + backend.Conductor.stepCrochet)) piece.kill();
				else
				{
					piece.followStrumNote(receptor, beat, speed / state.playbackRate);
					if(held)
					{
						receptor.resetAnim = 0.15;
						piece.wasGoodHit = true;
						piece.clipToStrumNote(receptor);
					}
				}
			}
			if(head.alive || (!ended && head.tail.length > 0 && head.tail[head.tail.length-1].alive)) continue;
			heads.members.splice(index, 1);
			if(head.tail.length > 0)
			{
				holds.members.remove(SustainTrail.get(head));
				for(piece in head.tail)
				{
					pieces.remove(piece);
					piece.destroy();
				}
			}
			pieces.remove(head);
			head.destroy();
		}
	}
}
