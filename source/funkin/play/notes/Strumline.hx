package funkin.play.notes;

import objects.StrumNote;

/**
 * One side's receptors as V-Slice scripts know them, around the group Psych keeps them on.
 */
class Strumline
{
	public var isPlayer(default, set):Bool;
	// (which side this is stays: on V-Slice a script turns it off for the botplay it gives, which the engine does by itself when
	// `PlayState.isBotPlayMode` is set; the side was how this strumline finds its notes)
	function set_isPlayer(value:Bool):Bool
	{
		if(!sideSet)
		{
			sideSet = true;
			isPlayer = value;
		}
		return isPlayer;
	}
	var sideSet:Bool = false;

	/**
	 * V-Slice's: the phone vibrating on the notes (scripts that hit notes themselves ask it to: VS Fliqpy's own Bot Play).
	 */
	public var noteVibrations:NoteVibrationsHandler = new NoteVibrationsHandler();

	var game(get, never):states.PlayState;
	inline function get_game():states.PlayState
		return detached ? null : states.PlayState.instance;

	// A script's new line is independent until it explicitly replaces a chart side.
	var detached:Bool = false;
	@:allow(funkin.play.PlayState)
	var display:ScriptStrumlineGroup;

	function releaseDisplay():Void
	{
		if(display == null) return;
		var state = states.PlayState.instance;
		if(state != null && state.members != null && state.members.contains(display)) state.remove(display, true);
		if(display.members != null) display.destroy();
		display = null;
	}

	// Scripts can replace a side with a subclass, even in botplay. The chart
	// side owns the receptors and notes independently of who controls them.
	@:allow(funkin.play.PlayState)
	function attachToSide(player:Bool):Void
	{
		releaseDisplay();
		placeX = placeY = null;
		askedX = middleHome = null;
		middleShift = 0;
		@:bypassAccessor isPlayer = player;
		detached = false;
		_noteData = null;
		noteDataOf = null;
	}

	public function destroy():Void
	{
		releaseDisplay();
		detached = true;
		_noteData = null;
		noteDataOf = null;
		onNoteIncoming.removeAll();
	}

	var hidden:Bool = false;
	var alphas:Array<Null<Float>> = [];
	// The receptors `visible = false` hid. Only they come back with `visible = true`: the countdown applies it again, and it showed
	// the ones a script hid by itself (`for (part in opponentStrumline.members) part.visible = false`, the LE SSERAFIM stage's)
	var hidHere:Array<Bool> = [];

	public function new(isPlayer:Dynamic, ?playerOfStyle:Dynamic, ?speed:Float)
	{
		if(Std.isOfType(isPlayer, Bool)) this.isPlayer = isPlayer;
		else
		{
			// (V-Slice's own arguments: a note style, then if it's the player's)
			detached = true;
			this.isPlayer = (playerOfStyle == true);
			currentStyle = Std.downcast(isPlayer, funkin.play.notes.notestyle.NoteStyle);
			ownSpeed = speed;
			if(states.PlayState.instance != null)
			{
				display = new ScriptStrumlineGroup(this);
				styleReceptors();
				placeX = placeY = 0;
				display.receptors.setPlace(0, 0);
				for(i => strum in strums)
				{
					strum.setPosition(i * NOTE_SPACING + MIDDLE_X - strum.width / 2, MIDDLE_Y - strum.height / 2);
					strum.setHome();
				}
			}
		}
	}

	/**
	 * A note of this side was hit (V-Slice's): its receptor lights up and the note goes away, or stays see-through and grey.
	 * Its long note goes on, held like one the player hit (V-Slice's `holdNoteSprite.hitNote`): scripts that call off the player's
	 * hits to score them their own way hit the notes with this, and the trails went away with the notes at once.
	 */
	public function hitNote(sprite:Dynamic, removeNote:Bool = true):Void
	{
		var note:objects.Note = noteOf(sprite);
		if(display != null)
		{
			display.hit(note, removeNote);
			return;
		}
		if(note == null || game == null) return;
		playConfirm(note.noteData);

		// (a hit a script calls off after this is still a hit, see `VSliceScripts.onNoteHitPre()`: the trail is held from now on)
		if(!note.isSustainNote)
		{
			note.extraData.set('vsliceHitByScript', true);
			note.wasGoodHit = true;
		}

		if(removeNote) killPieces(note, false);
		else note.multAlpha = 0.5;
	}

	/**
	 * V-Slice's: if the side shows splashes and hold covers.
	 */
	public var showNotesplash:Bool = true;

	/**
	 * V-Slice's hold cover for a script to place itself. The engine's covers come by themselves while a long note is held (they follow
	 * their receptor wherever scripts move it), so there's none to give: scripts that make their own check for null, like V-Slice's.
	 */
	public function constructNoteHoldCover():NoteHoldCover
		return null;

	/**
	 * The notes this side plays are only these (V-Slice's, which makes the strumline's notes out of them): the others of its side
	 * go away. Mods give some notes of a side to someone else this way.
	 */
	public function applyNoteData(data:Array<Dynamic>):Void
	{
		if(display != null && data != null)
		{
			display.clearNotes();
			_noteData = [for(item in data) if(item != null) cast item];
			haxe.ds.ArraySort.sort(_noteData, (a, b) -> Reflect.compare(a.time, b.time));
			return;
		}
		if(game == null || data == null) return;
		var wanted:Map<String, Bool> = [];
		for (item in data)
		{
			if(item == null) continue;
			var time:Dynamic = Reflect.field(item, 'time');
			if(time == null) time = Reflect.field(item, 't');
			var direction:Dynamic = Reflect.field(item, 'data');
			if(direction == null) direction = Reflect.field(item, 'd');
			if(time != null && direction != null) wanted.set(noteKey(time, Std.int(direction) % backend.ExtraKeys.keyCount), true);
		}
		var gone:Array<objects.Note> = [];
		for (list in [game.unspawnNotes, (game.notes != null) ? game.notes.members : []])
			for (note in list)
				if(note != null && !note.isSustainNote && note.mustPress == isPlayer && !wanted.exists(noteKey(note.strumTime, note.noteData)))
					gone.push(note);
		for (note in gone) killNote(note);
	}

	/**
	 * V-Slice's: every note of this side on the song, in order of time (the ones still to come and the ones on the screen). Scripts
	 * look ahead in it for notes of a kind (VS Fliqpy sends its soldiers a few seconds before theirs come). Each one is the `noteData`
	 * of its note's `NoteSprite`.
	 */
	public var noteData(get, set):Array<funkin.data.song.SongData.SongNoteData>;
	var _noteData:Array<funkin.data.song.SongData.SongNoteData> = null;
	var noteDataOf:states.PlayState = null;

	function get_noteData():Array<funkin.data.song.SongData.SongNoteData>
	{
		if(game == null) return (_noteData != null) ? _noteData : (_noteData = []);
		if(_noteData == null || noteDataOf != game)
		{
			noteDataOf = game;
			var notes:Array<objects.Note> = [];
			for (list in [(game.notes != null) ? game.notes.members : [], game.unspawnNotes])
				for (note in list)
					if(note != null && note.exists && !note.isSustainNote && note.mustPress == isPlayer && !note.extraData.exists('vsliceKilled'))
						notes.push(note);
			haxe.ds.ArraySort.sort(notes, function(a:objects.Note, b:objects.Note):Int
				return (a.strumTime < b.strumTime) ? -1 : ((a.strumTime > b.strumTime) ? 1 : 0));
			_noteData = [for (note in notes) NoteSprite.get(note).noteData];
		}
		return _noteData;
	}

	/**
	 * Like on V-Slice, where the notes are made from this list as they come: the ones a script takes out of it that aren't on the
	 * screen yet don't come anymore.
	 */
	function set_noteData(value:Array<funkin.data.song.SongData.SongNoteData>):Array<funkin.data.song.SongData.SongNoteData>
	{
		if(value == null) value = [];
		if(game != null)
		{
			var kept:Map<String, Bool> = [];
			for (item in value)
				if(item != null) kept.set(noteKey(item.time, item.data % backend.ExtraKeys.keyCount), true);
			var gone:Array<objects.Note> = [];
			for (note in game.unspawnNotes)
				if(note != null && !note.isSustainNote && note.mustPress == isPlayer && !kept.exists(noteKey(note.strumTime, note.noteData)))
					gone.push(note);
			for (note in gone)
				for (piece in [note].concat(note.tail))
					game.unspawnNotes.remove(piece);
		}
		noteDataOf = game;
		return _noteData = value;
	}

	/**
	 * V-Slice's: where the first note of `noteData` that isn't on the screen yet is.
	 */
	public var nextNoteIndex(get, set):Int;
	function get_nextNoteIndex():Int
	{
		if(display != null) return display.next;
		var list = noteData;
		if(game == null) return list.length;
		var next:Float = Math.POSITIVE_INFINITY;
		for (note in game.unspawnNotes)
		{
			if(note != null && !note.isSustainNote && note.mustPress == isPlayer)
			{
				next = note.strumTime;
				break;
			}
		}
		var low:Int = 0;
		var high:Int = list.length;
		while(low < high)
		{
			var middle:Int = (low + high) >> 1;
			if(list[middle].time < next) low = middle + 1;
			else high = middle;
		}
		return low;
	}
	// (here the notes come by themselves when it's their time: it can't be moved)
	function set_nextNoteIndex(value:Int):Int
	{
		if(display != null) display.next = Std.int(Math.max(0, Math.min(noteData.length, value)));
		return value;
	}

	static inline function noteKey(time:Float, direction:Int):String
		return Math.round(time * 10) + ':' + direction;

	static function noteOf(sprite:Dynamic):objects.Note
	{
		var note:objects.Note = Std.downcast(sprite, objects.Note);
		if(note != null) return note;
		var facade:NoteSprite = Std.downcast(sprite, NoteSprite);
		return (facade != null) ? facade.note : null;
	}

	/**
	 * The receptors themselves.
	 */
	public var strumlineNotes(get, never):FlxTypedGroup<StrumNote>;
	function get_strumlineNotes():FlxTypedGroup<StrumNote>
		return display != null ? display.receptors : (game == null) ? null : (isPlayer ? game.playerStrums : game.opponentStrums);

	// (the receptors, for the engine's own use)
	var strums(get, never):Array<StrumNote>;
	function get_strums():Array<StrumNote>
		return (strumlineNotes != null) ? strumlineNotes.members : [];

	/**
	 * V-Slice's strumline is a group of groups (its background, the receptors, the long notes, the notes, the hold covers and the
	 * splashes, in that order), and scripts hide a whole side by going through them: `for (part in opponentStrumline.members)
	 * part.visible = false` takes its notes off the screen too, not only its receptors (Blazin, the LE SSERAFIM stage...).
	 * Each one here does what its own does: the receptors' hides the receptors, the notes' the notes...
	 * Each part is the same object as its field's (`strumlineNotes`, `notes`, `holdNotes`...), like on V-Slice: scripts tell the parts
	 * apart with them (`part.visible = part == strumline.notes || part == strumline.strumlineNotes`).
	 */
	public var members(get, never):Array<Dynamic>;
	function get_members():Array<Dynamic>
	{
		if(holdNotesVwoosh == null)
		{
			holdNotesVwoosh = new NoteList([]);
			notesVwoosh = new NoteList([]);
		}
		return [background, strumlineNotes, holdNotes, holdNotesVwoosh, notes, notesVwoosh, noteHoldCovers, noteSplashes];
	}

	// (V-Slice's groups of the notes that fly off when the song is restarted from the chart editor, which here aren't kept apart)
	var holdNotesVwoosh:NoteList = null;
	var notesVwoosh:NoteList = null;

	/**
	 * Goes through the parts of the strumline, like V-Slice's (a sprite group of them, see `members`): the receptors, the long notes,
	 * the notes, the hold covers, the splashes and the background. With `recurse`, through what's in each of them too.
	 */
	public function forEach(callback:Dynamic->Void, recurse:Bool = false):Void
	{
		for (part in members)
		{
			if(part == null) continue;
			if(recurse && Std.isOfType(part, NoteList)) (part:NoteList).forEach(callback, true);
			else if(recurse && Std.isOfType(part, flixel.group.FlxGroup)) (cast part:flixel.group.FlxGroup).forEach(callback, true);
			callback(part);
		}
	}

	public function forEachAlive(callback:Dynamic->Void, recurse:Bool = false):Void
		forEach(callback, recurse);

	public function forEachExists(callback:Dynamic->Void, recurse:Bool = false):Void
		forEach(callback, recurse);

	/**
	 * This side's notes that are on the screen, in a list that's used like the group V-Slice has them in.
	 */
	public var notes(get, never):Dynamic;
	var notesPart:NoteList = null;
	function get_notes():Dynamic
	{
		if(display != null) return display.heads;
		var found:Array<Dynamic> = [];
		if(game != null && game.notes != null)
			for (note in game.notes.members)
				if(note != null && !note.isSustainNote && note.mustPress == isPlayer)
					found.push(NoteSprite.get(note));
		if(notesPart != null)
		{
			notesPart.members = found;
			return notesPart;
		}
		return notesPart = new NoteList(found, () -> noteAlpha, function(value:Float)
		{
			noteAlpha = value;
			applyNoteAlpha(false);
		});
	}

	// V-Slice keeps the notes, the long notes, the splashes and the sparks of a side in a group each, and scripts fade them one by one.
	// Psych's notes take the alpha of their receptor times one of their own, which is what the groups' alphas are here
	var noteAlpha:Float = 1;
	var holdAlpha:Float = 1;

	// The group of this side's receptors, which has how this side's splashes and hold covers look (see objects.StrumGroup)
	var side(get, never):objects.StrumGroup;
	function get_side():objects.StrumGroup return Std.downcast(strumlineNotes, objects.StrumGroup);

	function applyNoteAlpha(sustains:Bool):Void
	{
		if(hidden || game == null || game.notes == null) return;

		for (note in game.notes.members)
			if(note != null && note.mustPress == isPlayer && note.isSustainNote == sustains)
				note.multAlpha = sustains ? holdAlpha : noteAlpha;
	}

	/**
	 * Takes a note off the screen, its long note with it (V-Slice's `killNote()`). Scripts do it with the notes whose hit they
	 * cancelled to have someone else sing them: they aren't hit, missed or seen anymore.
	 */
	public function killNote(sprite:Dynamic):Void
	{
		if(display != null)
		{
			display.discard(noteOf(sprite));
			return;
		}
		var note:objects.Note = Std.downcast(sprite, objects.Note);
		if(note == null)
		{
			var facade:NoteSprite = Std.downcast(sprite, NoteSprite);
			if(facade != null) note = facade.note;
		}
		killPieces(note, true);
	}

	// A note taken away, with its long note or (when it was hit, see `hitNote()`) without it
	function killPieces(note:objects.Note, withTail:Bool):Void
	{
		if(note == null || game == null) return;
		#if HSCRIPT_ALLOWED
		if(note == backend.VSliceScripts.protectedNote) return; //(being hit by the one playing: it goes away as a hit, its long note stays)
		#end

		var pieces:Array<objects.Note> = withTail ? [note].concat(note.tail) : [note];
		for (piece in pieces)
		{
			if(piece == null) continue;
			piece.extraData.set('vsliceKilled', true);
			piece.ignoreNote = true;
			piece.hitCausesMiss = false;
			piece.multAlpha = 0;
		}

		// (taken out of the game after this frame: it's being gone through by whatever hit it right now)
		var playState:states.PlayState = game;
		FlxG.signals.postUpdate.addOnce(function()
		{
			if(states.PlayState.instance != playState || playState.notes == null) return;
			for (piece in pieces)
				if(piece != null && piece.exists && playState.notes.members.contains(piece))
					playState.invalidateNote(piece);
		});
	}

	/**
	 * A note of this side that just showed up: it gets the alpha its group was left with.
	 */
	public function noteSpawned(note:objects.Note):Void
	{
		if(note == null || note.extraData.exists('vsliceKilled')) return;

		if(hidden) note.multAlpha = 0;
		else if(note.isSustainNote && holdAlpha != 1) note.multAlpha = holdAlpha;
		else if(!note.isSustainNote && noteAlpha != 1) note.multAlpha = noteAlpha;

		if(!note.isSustainNote) noteBuilt(note);
	}

	/**
	 * The splashes of the notes that were hit just right. They're all on one group here, the ones of both sides.
	 */
	public var noteSplashes(get, never):Dynamic;
	var splashesPart:NoteList = null;
	function get_noteSplashes():Dynamic
	{
		// (Psych has both sides' in one group: this side's are the ones of its receptors)
		var mine:objects.StrumGroup = side;
		var found:Array<Dynamic> = [];
		if(game != null && game.grpNoteSplashes != null)
			for (splash in game.grpNoteSplashes.members)
				if(splash != null && (mine == null || objects.StrumGroup.sideOf(splash.babyArrow) == mine)) found.push(splash);
		if(splashesPart != null)
		{
			splashesPart.members = found;
			return splashesPart;
		}

		splashesPart = new NoteList(found, () -> (side != null) ? side.splashesAlpha : 1, function(value:Float)
		{
			if(side != null) side.splashesAlpha = value;
		});
		splashesPart.readVisible = () -> side == null || side.splashesVisible;
		splashesPart.writeVisible = function(value:Bool)
		{
			if(side != null) side.splashesVisible = value;
		};
		return splashesPart;
	}

	/**
	 * The sparks on the receptors while a long note is held, like the splashes.
	 */
	public var noteHoldCovers(get, never):Dynamic;
	var coversPart:NoteList = null;
	function get_noteHoldCovers():Dynamic
	{
		var mine:objects.StrumGroup = side;
		var found:Array<Dynamic> = [];
		if(game != null && game.grpHoldCovers != null)
			for (cover in game.grpHoldCovers.members)
				if(cover != null && (mine == null || objects.StrumGroup.sideOf(cover.strum) == mine)) found.push(cover);
		if(coversPart != null)
		{
			coversPart.members = found;
			return coversPart;
		}

		coversPart = new NoteList(found, () -> (side != null) ? side.coversAlpha : 1, function(value:Float)
		{
			if(side != null) side.coversAlpha = value;
		});
		coversPart.readVisible = () -> side == null || side.coversVisible;
		coversPart.writeVisible = function(value:Bool)
		{
			if(side != null) side.coversVisible = value;
		};
		return coversPart;
	}

	/**
	 * V-Slice 0.9's dark background behind the strumline (its scripts hide it: `strumline.background.visible = false`): here the
	 * lanes of the "Lane Underlay" option on this side, when it has them. Its `alpha` is how dark they are.
	 */
	public var background(get, never):NoteList;
	var backgroundPart:NoteList = null;
	function get_background():NoteList
	{
		if(backgroundPart == null)
		{
			backgroundPart = new NoteList([], () -> (backgroundLanes() != null) ? game.laneUnderlayAlpha : 1, function(value:Float)
			{
				if(backgroundLanes() != null) game.laneUnderlayAlpha = value;
			});
			backgroundPart.readVisible = () -> backgroundLanes() != null && (backgroundMine ? game.showLaneUnderlay : game.showOtherLanes);
			backgroundPart.writeVisible = function(value:Bool)
			{
				if(backgroundLanes() == null) return;
				if(backgroundMine) game.showLaneUnderlay = value;
				else game.showOtherLanes = value;
			};
		}
		var lanes:FlxTypedGroup<FlxSprite> = backgroundLanes();
		backgroundPart.members = (lanes != null) ? [for (lane in lanes.members) lane] : [];
		return backgroundPart;
	}

	// The lanes of this side, null when it has none (see `background`): the played side's or the other's
	var backgroundMine:Bool = false;
	function backgroundLanes():FlxTypedGroup<FlxSprite>
	{
		var first:StrumNote = (game != null && strums.length > 0) ? strums[0] : null;
		if(first == null) return null;
		backgroundMine = game.playableStrums.members.contains(first);
		if(!backgroundMine && !game.otherStrums.members.contains(first)) return null;
		return backgroundMine ? game.laneUnderlays : game.otherLanes;
	}

	// Psych's notes follow the alpha of their receptor, so hiding a side is done with it and the notes go along
	public var visible(get, set):Bool;
	function get_visible():Bool return !hidden;
	function set_visible(value:Bool):Bool
	{
		hidden = !value;
		apply();
		return value;
	}

	/**
	 * The receptors are only made when the countdown starts, what was asked before that is done again then.
	 */
	public function apply():Void
	{
		if(scalePending && strums.length > 0) strumlineScaleChanged(strumlineScale);

		// the notes that are already on the screen go along
		if(game != null && game.notes != null)
			for (note in game.notes.members)
				if(note != null && note.mustPress == isPlayer && (note.multAlpha == 0) != hidden)
					note.multAlpha = hidden ? 0 : (note.isSustainNote ? holdAlpha : noteAlpha);

		for (i => strum in strums)
		{
			if(strum == null) continue;

			if(hidden)
			{
				// the receptors fade in when the countdown starts, which would bring the notes back.
				// Caught in the middle of that their alpha isn't the one to go back to later
				FlxTween.cancelTweensOf(strum, ['alpha']);

				if(strum.visible)
				{
					alphas[i] = (strum.alpha > 0.3) ? strum.alpha : 1;
					hidHere[i] = true;
				}
				strum.visible = false;
				strum.alpha = 0;
			}
			else if(hidHere[i] == true)
			{
				hidHere[i] = false;
				strum.visible = true;
				strum.alpha = (alphas[i] != null) ? alphas[i] : 1;
			}
		}
	}

	// The engine's options make one side see-through (middlescroll) or hide it: the scripts' alpha is on top of that, like on V-Slice
	// (which has neither) a strumline at 1 is one that looks the way the player has it
	public var alpha(get, set):Float;
	function get_alpha():Float
	{
		var alpha:Float = (strums.length > 0 && strums[0] != null) ? strums[0].alpha : 1;
		var base:Float = baseAlpha();
		return (base > 0) ? alpha / base : alpha;
	}
	function set_alpha(value:Float):Float
	{
		var base:Float = baseAlpha();
		for (strum in strums)
			if(strum != null) strum.alpha = value * base;
		return value;
	}
	inline function baseAlpha():Float return (game != null) ? game.strumAlphaFor(isPlayer ? 1 : 0) : 1;

	/**
	 * Where the strumline is, like V-Slice's: a place of its own, that scripts move the receptors from (`Constants.STRUMLINE_X_OFFSET`...).
	 * Moving one receptor doesn't move it (scripts spread them out to make room for a lane of their own, and put things in that room
	 * from here). It's worked out from where the receptors are the first time it's needed: the middle of each, where it'd be on V-Slice.
	 */
	public var x(get, set):Float;
	var placeX:Null<Float> = null;
	function get_x():Float
	{
		if(scriptSum && usesMiddlescroll)
		{
			readInSum = true;
			return vsliceX;
		}
		touchPlace();
		if(placeX == null) placeX = averagePlace(true);
		return (placeX != null) ? placeX : 0;
	}
	function set_x(value:Float):Float
	{
		if(placeMiddlescroll(value)) return value;

		var change:Float = value - x;
		for (strum in strums)
			if(strum != null)
			{
				strum.x += change;
				strum.moveHome(change, 0); //(its notes go with the whole strumline, like V-Slice's group)
			}
		if(strums.length > 0)
		{
			placeX = value;
			movePartsX(change);
		}
		return value;
	}

	// What else is in V-Slice's group and goes with it: the receptors' own place, and the notes a script put somewhere else on it
	function movePartsX(change:Float):Void
	{
		if(change == 0) return;
		var group:objects.StrumGroup = Std.downcast(strumlineNotes, objects.StrumGroup);
		if(group != null) group.movedWithLine(change, 0);
		for (note in sideNotes())
		{
			if(!note.copyX) note.x += change;
			for (piece in note.tail)
				if(piece != null && piece.exists && !piece.copyX) piece.x += change;
		}
	}

	/*
	 * Middlescroll is the engine's, V-Slice has none: its mods' scripts expect the player's receptors on the right (688) and the other
	 * side's on the left (48), and work out from there where they take them. What the option already moved isn't moved again:
	 * - A script's sums with the place (`line.x = line.x * 2 - 1240`, `line.x -= 320`, `{x: line.x + 50}`) are done with V-Slice's numbers
	 *   (`vsliceX`), see HxcInterp. Reading it for anything else (a sprite next to the receptors) gives where they really are.
	 * - Taken to any of the usual places (the right, the middle, the left), or between them, the played side stays in the middle and the
	 *   other one at the sides. The small movements (a shake) are kept, and what leaves the screen on V-Slice leaves it here.
	 */
	public static var scriptSum:Bool = false; //a script is working out where a strumline goes
	public static var readInSum:Bool = false; //and read the place of one for that
	static inline final FINE:Float = 40; //how far from an usual place a movement is a small one

	public var usesMiddlescroll(get, never):Bool;
	function get_usesMiddlescroll():Bool return ClientPrefs.data.middleScroll && display == null && strums.length > 0 && game != null;

	/**
	 * Where the strumline is for V-Slice's scripts: where it'd be without Middlescroll.
	 */
	public var vsliceX(get, never):Float;
	function get_vsliceX():Float return !usesMiddlescroll ? x : ((askedX != null) ? askedX : vsliceStart());

	var askedX:Null<Float> = null; //the last place a script asked for, in V-Slice's numbers
	var middleHome:Null<Float> = null;
	var middleShift:Float = 0; //how far from its place of Middlescroll it is
	var middleTween:flixel.tweens.misc.VarTween = null;
	var middleTweenFrom:Float = 0;

	inline function playedSide():Bool return isPlayer != game.playAsOpponent;
	function vsliceStart():Float return (playedSide() ? FlxG.width / 2 : 0) + funkin.util.Constants.STRUMLINE_X_OFFSET;

	/**
	 * The strumline's place for a script with receptors of its own (see `middlescrolled()`): its place on V-Slice, and how far it went.
	 */
	public var ownReceptorsX(get, never):Float;
	function get_ownReceptorsX():Float return usesMiddlescroll ? vsliceStart() + middleShift : x;

	/**
	 * How far from its place on V-Slice Middlescroll has one of the song's receptors, 0 for any other.
	 */
	public static function middlescrolled(strum:StrumNote):Float
	{
		var state = states.PlayState.instance;
		var facade = funkin.play.PlayState.instance;
		if(state == null || facade == null || state.totalColumns != KEY_COUNT || Math.isNaN(strum.homeX) || backend.TouchControls.touchLayout()) return 0;

		for (line in [facade.playerStrumline, facade.opponentStrumline])
		{
			if(line == null || !line.usesMiddlescroll) continue;
			var index:Int = line.strums.indexOf(strum);
			if(index < 0) continue;
			// (by how much the line really went from its place, not by the place the last script asked for: one that read where it is on the
			// screen to move it a bit asks for that place)
			return strum.homeX - line.laneShift(index, line.middleShift) + strum.width / 2 - startingMiddle(index, line.isPlayer);
		}
		return 0;
	}

	/**
	 * A script's `line.x += change` with Middlescroll: the place it asks for, in V-Slice's numbers. One that measured where a receptor is on
	 * the screen to take it to the usual place asks for no movement: it's in its place already (keeping the script's fine adjustment).
	 */
	public function vsliceMoved(change:Float):Float
	{
		if(Math.abs(change) > NOTE_SPACING)
		{
			var side:Float = playedSide() ? FlxG.width / 2 : 0;
			var classicStart:Float = side + states.PlayState.STRUM_X + objects.StrumNote.COLUMN_OFFSET + backend.ExtraKeys.sideShift();
			var fromClassic:Float = x + change - classicStart;
			var fromVSlice:Float = x + change - vsliceStart();
			var offset:Float = Math.abs(fromClassic) < Math.abs(fromVSlice) ? fromClassic : fromVSlice;
			if(Math.abs(offset) < NOTE_SPACING / 2) return vsliceStart() + offset;
		}
		return vsliceX + change;
	}

	// How far from its place of Middlescroll a strumline goes when a script takes it to that place of V-Slice
	function middleShiftFor(place:Float):Float
	{
		if(Math.abs(place - middleHome) < 0.5) return 0; //(where it is, read before by a script to put it back later)

		var left:Float = funkin.util.Constants.STRUMLINE_X_OFFSET;
		var right:Float = FlxG.width / 2 + left;
		var size:Float = KEY_COUNT * NOTE_SPACING;
		if(place > right + FINE)
		{
			if(place >= FlxG.width) return place - middleHome;
			return FINE + (place - right - FINE) * (FlxG.width - middleHome - FINE) / (FlxG.width - right - FINE);
		}
		if(place < left - FINE)
		{
			if(place <= -size) return place - middleHome;
			return -FINE + (place - left + FINE) * (middleHome + size - FINE) / (left + size - FINE);
		}

		var nearest:Float = place - left;
		for (usual in [(FlxG.width - size) / 2, right])
			if(Math.abs(place - usual) < Math.abs(nearest)) nearest = place - usual;
		if(Math.abs(nearest) <= FINE) return nearest;
		var rest:Float = Math.max(0, FINE * 2 - Math.abs(nearest)); //(no jump when it goes on)
		return (nearest < 0) ? -rest : rest;
	}

	// The tween that is moving the strumline there, if it's one: it goes straight from where it is to where it ends
	function tweenTo(place:Float):flixel.tweens.misc.VarTween
	{
		@:privateAccess for (tween in FlxTween.globalManager._tweens)
		{
			var moving:flixel.tweens.misc.VarTween = Std.downcast(tween, flixel.tweens.misc.VarTween);
			if(moving == null || !moving.active || moving._object != this || moving._propertyInfos == null) continue;
			for (info in moving._propertyInfos)
				if(info.object == this && info.field == 'x' && Math.abs(info.startValue + info.range * moving.scale - place) < 0.01) return moving;
		}
		return null;
	}

	function placeMiddlescroll(value:Float):Bool
	{
		if(!usesMiddlescroll) return false;
		if(middleHome == null) middleHome = x;

		var shift:Float;
		var tween:flixel.tweens.misc.VarTween = tweenTo(value);
		if(tween != null)
		{
			if(tween != middleTween) middleTweenFrom = middleShift;
			var end:Float = value;
			@:privateAccess for (info in tween._propertyInfos)
				if(info.field == 'x') end = info.startValue + info.range;
			shift = middleTweenFrom + (middleShiftFor(end) - middleTweenFrom) * tween.scale;
		}
		else shift = middleShiftFor(value);
		middleTween = tween;

		// (moved by the difference: the gaps a script made between the receptors stay)
		for (index => strum in strums)
		{
			if(strum == null) continue;
			var change:Float = laneShift(index, shift) - laneShift(index, middleShift);
			strum.x += change;
			strum.moveHome(change, 0);
		}
		movePartsX(shift - middleShift);
		middleShift = shift;
		askedX = value;
		placeX = middleHome + shift;
		return true;
	}

	// The side that isn't played is split in two, at both sides of the played one: when it goes away each half leaves by its own side
	function laneShift(index:Int, shift:Float):Float
	{
		if(playedSide() || Math.abs(shift) <= FINE) return shift;
		var secondHalf:Bool = index >= strums.length / 2;
		if(secondHalf == (shift > 0)) return shift;
		return (shift > 0 ? FINE * 2 : -FINE * 2) - shift;
	}

	// Some scripts swap the two sides by copying each receptor's saved position.
	// With split lanes that would put the player's outer arrows beyond the screen.
	// Only undo a complete exchange, retaining each lane's own motion and extra gaps.
	public static function keepMiddleLanes(state:states.PlayState):Void
	{
		var player = state.playableStrums;
		var other = state.otherStrums;
		if(player == null || other == null || player.length == 0 || player.length != other.length) return;
		for(i in 0...player.length)
		{
			var p = player.members[i];
			var o = other.members[i];
			if(p == null || o == null || Math.isNaN(p.homeX) || Math.isNaN(o.homeX)
				|| Math.abs(p.homeX - o.homeX) <= NOTE_SPACING
				|| Math.abs(p.x - o.homeX) > NOTE_SPACING / 2 + 0.01 || Math.abs(o.x - p.homeX) > NOTE_SPACING / 2 + 0.01) return;
		}
		for(i in 0...player.length)
		{
			var p = player.members[i];
			var o = other.members[i];
			p.x += p.homeX - o.homeX;
			o.x += o.homeX - p.homeX;
		}
	}

	public var y(get, set):Float;
	var placeY:Null<Float> = null;
	function get_y():Float
	{
		if(placeY == null) placeY = averagePlace(false);
		return (placeY != null) ? placeY : 0;
	}
	function set_y(value:Float):Float
	{
		var change:Float = value - y;
		for (strum in strums)
			if(strum != null)
			{
				strum.y += change;
				strum.moveHome(0, change);
			}
		if(strums.length > 0)
		{
			placeY = value;
			var group:objects.StrumGroup = Std.downcast(strumlineNotes, objects.StrumGroup);
			if(group != null) group.movedWithLine(0, change);
		}
		return value;
	}

	// The place the receptors' middles say the strumline is at (the average of them, so receptors spread out evenly don't change it)
	function averagePlace(horizontal:Bool):Null<Float>
	{
		var total:Float = 0;
		var count:Int = 0;
		for (index => strum in strums)
		{
			if(strum == null) continue;
			total += horizontal ? (strum.x + strum.width / 2 - index * NOTE_SPACING - MIDDLE_X) : (strum.y + strum.height / 2 - MIDDLE_Y);
			count++;
		}
		return (count > 0) ? total / count : null;
	}

	/**
	 * Takes the side's notes off the screen and puts its receptors back at rest (V-Slice's, which mods call when a song starts
	 * or restarts: IndieCross' Burning in Hell and Final Stretch). The notes still to come aren't touched, like on V-Slice.
	 */
	public function clean():Void
	{
		if(display != null)
		{
			display.clearNotes();
			for(i in 0...strums.length) playStatic(i);
			return;
		}
		if(game == null) return;
		if(game.notes != null)
			for (note in [for (note in game.notes.members) if(note != null && note.mustPress == isPlayer) note])
				killNote(note);
		for (i in 0...strums.length) playStatic(i);
	}

	/**
	 * If the key of that direction is held (V-Slice's): only the side that's being played has keys.
	 */
	@:access(states.PlayState)
	public function isKeyHeld(direction:Dynamic):Bool
	{
		var held:Array<Int> = scriptKeys.get(directionIndex(direction));
		if(held != null && held.length > 0) return true;
		if(game == null || game.keysArray == null || isPlayer == game.playAsOpponent) return false;
		var key:String = game.keysArray[Std.int(direction) % game.keysArray.length];
		return key != null && game.controls.pressed(key);
	}

	/**
	 * Moves the strumline there, receptors and all (V-Slice's is a sprite group: Hypno's Lullaby's Missingno throws the receptors around).
	 */
	public function setPosition(x:Float = 0, y:Float = 0):Void
	{
		this.x = x;
		this.y = y;
	}

	/**
	 * Puts the strumline in the middle of the screen (V-Slice's is a sprite group, which has it: stage scripts center the player's
	 * with `screenCenter(X)` when the countdown starts, and what they do after that, the camera and their cutscene, was cut short).
	 */
	public function screenCenter(axes:flixel.util.FlxAxes = XY):Strumline
	{
		if(axes.x) x = (FlxG.width - width) / 2;
		if(axes.y) y = (FlxG.height - height) / 2;
		return this;
	}

	public function getByIndex(index:Int):StrumNote
	{
		return strums[index];
	}

	public static final KEY_COUNT:Int = 4;
	public static final DIRECTIONS:Array<Int> = [0, 1, 2, 3];
	public static final STRUMLINE_SIZE:Int = 104;
	public static final NOTE_SPACING:Int = 112;
	public static final NUDGE:Float = 2.0;
	public static final INITIAL_OFFSET:Float = -0.275 * STRUMLINE_SIZE;

	// V-Slice's receptor is 235x230 at 0.7 (its first frame) from `INITIAL_OFFSET` to the right of its place: where its middle is.
	// (after the values it's made from: the static values are set in the order they're written, before them it's 0)
	static final MIDDLE_X:Float = INITIAL_OFFSET + 235 * 0.7 / 2;
	static final MIDDLE_Y:Float = 230 * 0.7 / 2;

	/**
	 * Where the middle of a side's receptor is when a song starts, on V-Slice.
	 */
	public static function startingMiddle(index:Int, player:Bool):Float
		return (player ? FlxG.width / 2 : 0) + funkin.util.Constants.STRUMLINE_X_OFFSET + index * NOTE_SPACING + MIDDLE_X;

	public var width(get, never):Float;
	function get_width():Float
	{
		touchPlace();
		return KEY_COUNT * NOTE_SPACING * noteSpacingScale * strumlineScale.x; //(V-Slice's)
	}

	/*
	 * With the touch controls' layout, which is V-Slice's for phones (`PlayState.initNoteHitbox()`), the strumline is what it is there:
	 * its place, scale and note spacing (see backend.TouchControls.layoutStrums()). Scripts place their own things from them: VS Vamp's
	 * extra note, between the two middle receptors, was put a receptor to the left of them, as if the receptors were the computer's.
	 */
	var touchPlaced:Dynamic = null;
	function touchPlace():Void
	{
		var group:objects.StrumGroup = Std.downcast(strumlineNotes, objects.StrumGroup);
		var layout = (group != null) ? group.touchLayout : null;
		if(layout == null || layout == touchPlaced) return;
		touchPlaced = layout;
		setScaleQuietly(layout.scale);
		noteSpacingScale = layout.spacing;
		placeX = layout.left;
	}

	public var height(get, never):Float;
	function get_height():Float
	{
		var top:Float = Math.POSITIVE_INFINITY;
		var bottom:Float = Math.NEGATIVE_INFINITY;
		for (strum in strums)
		{
			if(strum == null) continue;
			top = Math.min(top, strum.y);
			bottom = Math.max(bottom, strum.y + strum.height);
		}
		return (bottom > top) ? bottom - top : STRUMLINE_SIZE;
	}

	/**
	 * Called with each note of this side when it shows up, for scripts to change it.
	 */
	public var onNoteIncoming(default, null):flixel.util.FlxSignal.FlxTypedSignal<NoteSprite->Void> = new flixel.util.FlxSignal.FlxTypedSignal<NoteSprite->Void>();

	public var length(get, never):Int;
	function get_length():Int return strums.length;


	// The receptor of a direction: 0 to 3, or its name
	public function getByDirection(direction:Dynamic):StrumNote
	{
		var index:Int = Std.isOfType(direction, Int) ? direction : ['left', 'down', 'up', 'right'].indexOf(Std.string(direction).toLowerCase());
		return (index >= 0) ? strums[index % KEY_COUNT] : null;
	}

	public var isDownscroll(get, never):Bool;
	function get_isDownscroll():Bool return ClientPrefs.data.downScroll;

	// (V-Slice has one for each side, Psych a single one for the song)
	// A side given a speed of its own keeps it: its notes go that fast and the other side's stay at the song's (YOURSELF slows down
	// only the opponent's, which made the player's notes slow too when this was the song's speed). Each of its notes has the side's
	// part of it in `multSpeed`, on top of the one the note had
	public var scrollSpeed(get, set):Float;
	var ownSpeed:Null<Float> = null;
	function get_scrollSpeed():Float
	{
		var state = display != null ? states.PlayState.instance : game;
		return ownSpeed != null ? ownSpeed : (state != null ? state.songSpeed : 1);
	}
	function set_scrollSpeed(value:Float):Float
	{
		ownSpeed = value;
		applyOwnSpeed();
		return value;
	}

	public var hasOwnSpeed(get, never):Bool;
	function get_hasOwnSpeed():Bool return ownSpeed != null;

	/**
	 * This side goes back to the song's speed, and follows it from then on.
	 */
	public function clearOwnSpeed():Void
	{
		if(ownSpeed == null) return;
		if(game != null) giveSpeed(1);
		ownSpeed = null;
	}

	/**
	 * Gives this side's notes its own speed again (after the song's speed changed).
	 */
	public function applyOwnSpeed():Void
	{
		if(game == null || ownSpeed == null || game.songSpeed <= 0) return;
		giveSpeed(ownSpeed / game.songSpeed);
	}

	// (times the song's)
	function giveSpeed(ratio:Float):Void
	{
		var group:FlxTypedGroup<StrumNote> = strumlineNotes;
		function apply(note:objects.Note):Void
		{
			if(note == null || note.strumOwner != null || (note.mustPress ? game.playerStrums : game.opponentStrums) != group) return;
			var base:Dynamic = note.extraData.get('sideSpeedBase');
			if(base == null)
			{
				base = note.multSpeed;
				note.extraData.set('sideSpeedBase', base);
			}
			var wanted:Float = base * ratio;
			if(note.multSpeed != wanted) note.multSpeed = wanted;
		}
		if(game.notes != null) for (note in game.notes.members) apply(note);
		if(game.unspawnNotes != null) for (note in game.unspawnNotes) apply(note);
	}

	/**
	 * The long notes of this side that are on the screen, like `notes`.
	 */
	/**
	 * This side's long notes on the screen, one for each whole hold like on V-Slice (Psych makes them out of many pieces).
	 */
	public var holdNotes(get, never):Dynamic;
	var holdNotesPart:NoteList = null;
	function get_holdNotes():Dynamic
	{
		if(display != null) return display.holds;
		// (by the side of the chart, like the health scripts get: with Play as Opponent "the opponent's" receptors are the computer's,
		// but its long notes are the dad's, which a mod drains Boyfriend's health with while they're held. See funkin.play.PlayState.health)
		var side:Bool = (game != null && game.playAsOpponent) ? !isPlayer : isPlayer;
		var found:Array<SustainTrail> = [];
		if(game != null && game.notes != null)
			for (note in game.notes.members)
				if(note != null && note.isSustainNote && note.mustPress == side && note.parent != null)
				{
					var trail:SustainTrail = SustainTrail.get(note.parent);
					if(!found.contains(trail)) found.push(trail);
				}
		if(holdNotesPart != null)
		{
			holdNotesPart.members = found;
			return holdNotesPart;
		}
		return holdNotesPart = new NoteList(found, () -> holdAlpha, function(value:Float)
		{
			holdAlpha = value;
			applyNoteAlpha(true);
		});
	}

	/**
	 * The cameras the receptors are seen on (the HUD's). Psych's group of one side's receptors isn't drawn itself, they're drawn
	 * as part of the notes' group: its own cameras would be the default ones, the game's.
	 */
	public var cameras(get, set):Array<FlxCamera>;
	var customCameras:Array<FlxCamera> = null;
	function get_cameras():Array<FlxCamera>
	{
		if(customCameras != null) return customCameras;
		if(game != null && game.noteGroup != null) return game.noteGroup.cameras;
		return (game != null) ? [game.camHUD] : [];
	}
	function set_cameras(value:Array<FlxCamera>):Array<FlxCamera>
	{
		customCameras = value;
		if(display != null) display.cameras = value;
		for (strum in strums)
			if(strum != null)
			{
				strum.cameras = value;
				strum.notesFollowView = (value != null); //(on V-Slice the notes are inside of the strumline, they go where it goes)
			}
		return value;
	}

	/**
	 * How much the receptors (and their notes) move with the camera, like on V-Slice, where the strumline is a group of sprites:
	 * `scrollFactor.set(1, 1)` on a camera that follows the stage (YOURSELF's opponent side, on the stage behind the characters).
	 */
	public var scrollFactor(get, never):flixel.math.FlxPoint;
	var _scrollFactor:flixel.math.FlxPoint.FlxCallbackPoint = null;
	function get_scrollFactor():flixel.math.FlxPoint
	{
		if(_scrollFactor == null)
		{
			var first:StrumNote = (strums.length > 0) ? strums[0] : null;
			var ready:Bool = false;
			_scrollFactor = new flixel.math.FlxPoint.FlxCallbackPoint(function(point:flixel.math.FlxPoint)
			{
				if(ready) for (strum in strums)
					if(strum != null)
					{
						strum.scrollFactor.copyFrom(point);
						strum.notesFollowView = true;
					}
			});
			if(first != null) _scrollFactor.set(first.scrollFactor.x, first.scrollFactor.y);
			ready = true;
		}
		return _scrollFactor;
	}

	/**
	 * The size of the receptors, like V-Slice's group: what's set here is each receptor's scale.
	 */
	public var scale(get, never):flixel.math.FlxPoint;
	var _scale:flixel.math.FlxPoint.FlxCallbackPoint = null;
	function get_scale():flixel.math.FlxPoint
	{
		if(_scale == null)
		{
			var ready:Bool = false;
			_scale = new flixel.math.FlxPoint.FlxCallbackPoint(function(point:flixel.math.FlxPoint)
			{
				if(ready) for (strum in strums)
					if(strum != null) strum.scale.copyFrom(point);
			});
			_scale.set(1, 1);
			ready = true;
		}
		return _scale;
	}

	public var zIndex(default, set):Int = 0;
	function set_zIndex(value:Int):Int
	{
		if(display != null) display.zIndex = value;
		return zIndex = value;
	}

	// What the receptors do when the keys are used
	public function playStatic(direction:Dynamic):Void playOn(direction, 'static');
	public function playPress(direction:Dynamic):Void playOn(direction, 'pressed');
	public function playConfirm(direction:Dynamic):Void playOn(direction, 'confirm');
	public function holdConfirm(direction:Dynamic):Void playOn(direction, 'confirm');

	function playOn(direction:Dynamic, animation:String):Void
	{
		var strum:StrumNote = getByDirection(direction);
		if(strum != null) strum.playAnim(animation, true);
	}

	/**
	 * The receptors showing up one after the other, like when the countdown starts.
	 */
	public function fadeInArrows():Void
	{
		for (i => strum in strums)
		{
			if(strum == null) continue;

			FlxTween.cancelTweensOf(strum, ['alpha', 'y']);
			var restY:Float = strum.y;
			strum.y -= 10;
			strum.alpha = 0;
			FlxTween.tween(strum, {y: restY, alpha: baseAlpha()}, 1, {ease: FlxEase.circOut, startDelay: 0.5 + (0.2 * i)});
		}
	}

	public function fadeOutArrows():Void
	{
		for (strum in strums)
		{
			if(strum == null) continue;

			FlxTween.cancelTweensOf(strum, ['alpha']);
			FlxTween.tween(strum, {alpha: 0}, 0.5, {ease: FlxEase.circOut});
		}
	}

	// ------------------------------------------------------------------------------------------
	// Where the receptors go, and what's played on them
	// ------------------------------------------------------------------------------------------

	/**
	 * How far apart the receptors are, times `NOTE_SPACING` (see `setNoteSpacing()`).
	 */
	public var noteSpacingScale(default, null):Float = 1;

	/**
	 * V-Slice's size of the strumline: changing it (a script's tween, on its `x` and `y`) resizes the receptors and spaces them again,
	 * and the notes that come in after take it (see `strumlineScaleCallback()`, which scripts' own strumlines replace to have the notes
	 * on the screen and the long notes go along). The touch layout's own size stays, like its place (see `touchPlace()`).
	 */
	public var strumlineScale(get, null):FlxPoint;
	function get_strumlineScale():FlxPoint
	{
		if(strumlineScale == null)
		{
			strumlineScale = new flixel.math.FlxPoint.FlxCallbackPoint(strumlineScaleChanged);
			setScaleQuietly(1);
		}
		return strumlineScale;
	}
	var scalePending:Bool = false;
	var settingScale:Bool = false;

	function strumlineScaleChanged(scale:FlxPoint):Void
	{
		if(settingScale) return;
		if(touchPlaced != null || backend.TouchControls.touchLayout())
		{
			if(touchPlaced != null) setScaleQuietly(touchPlaced.scale);
			return;
		}
		// (the receptors are only made when the countdown starts: see `apply()`)
		scalePending = strums.length == 0;
		if(scalePending) return;
		if(placeX == null) placeX = averagePlace(true); //(its place is worked out from receptors that aren't spaced out yet)
		if(placeY == null) placeY = averagePlace(false);

		#if HSCRIPT_ALLOWED
		if(backend.VSliceScripts.callOverride(this, 'strumlineScaleCallback', [scale])) return;
		#end
		strumlineScaleCallback(scale);
	}

	function setScaleQuietly(value:Float):Void
	{
		settingScale = true;
		strumlineScale.set(value, value);
		settingScale = false;
	}

	/**
	 * V-Slice's: what's done when `strumlineScale` changes. The notes on the screen keep the size they came in with.
	 */
	@:keep function strumlineScaleCallback(scale:FlxPoint):Void
	{
		for (strum in strums)
		{
			if(strum == null) continue;
			var look:Float = (strum.lookScale > 0) ? strum.lookScale : 0.7;
			strum.scale.set(look * scale.x, look * scale.y);
		}
		setNoteSpacing(noteSpacingScale);
	}

	/**
	 * V-Slice's: a note and a long note are made with the look and the size they have on this strumline. The engine makes them itself:
	 * these give them the size, and a script's version of them (`override function buildHoldNoteSprite()`) is done when they come in.
	 */
	@:keep public function buildNoteSprite(data:funkin.data.song.SongData.SongNoteData):NoteSprite
	{
		var note:objects.Note = (building != null) ? building : noteFor(data);
		if(note == null) return null;
		if(note.touchScale == 1 && !note.touchMiniMode) note.setLineSize(strumlineScale.x, strumlineScale.y);
		return NoteSprite.get(note);
	}

	@:keep public function buildHoldNoteSprite(data:funkin.data.song.SongData.SongNoteData):SustainTrail
	{
		var note:objects.Note = (building != null) ? building : noteFor(data);
		return (note != null) ? SustainTrail.get(note) : null;
	}

	/**
	 * The strumline of the song a note is on.
	 */
	public static function ofNote(note:objects.Note):Strumline
	{
		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(facade == null || note == null) return null;
		return note.mustPress ? facade.chartPlayerStrumline : facade.chartOpponentStrumline;
	}

	// The note that's coming in, while its size is being given
	var building:objects.Note = null;

	@:allow(funkin.play.notes.ScriptStrumlineGroup)
	function noteBuilt(note:objects.Note):Void
	{
		var sprite:NoteSprite = NoteSprite.get(note);
		building = note;
		sprite.parentStrumline = this;
		if(!runsOverride('buildNoteSprite', sprite.noteData)) buildNoteSprite(sprite.noteData);
		if(note.tail != null && note.tail.length > 0)
		{
			SustainTrail.get(note).parentStrumline = this;
			runsOverride('buildHoldNoteSprite', sprite.noteData);
		}
		building = null;
	}

	inline function runsOverride(name:String, data:funkin.data.song.SongData.SongNoteData):Bool
		return #if HSCRIPT_ALLOWED backend.VSliceScripts.callOverride(this, name, [data]) #else false #end;

	/**
	 * Where V-Slice puts a note (or a long note) that wide on this strumline: a script that puts one there has it where the engine does.
	 */
	@:allow(funkin.play.notes.NoteSprite)
	@:allow(funkin.play.notes.SustainTrail)
	function isLanePlace(x:Float, direction:Int, width:Float, hold:Bool):Bool
	{
		var place:Float = this.x + getXPos(direction) + (STRUMLINE_SIZE - width) / 2;
		if(!hold) place -= NUDGE;
		return Math.abs(x - place) < 1;
	}

	public var ghostTapTimer:Float = 0;

	/**
	 * V-Slice's phone layout for the side that isn't played (scripts call it on phones for their own strumlines): the receptors at
	 * that size, its notes not seen. The engine's touch layout already has it that way (see backend.TouchControls), so with it this
	 * only keeps the size; without it, the receptors take it, from the look's own size.
	 */
	/**
	 * V-Slice's: if a script places this strumline's notes itself. Their height is left to it, like there (the side's receptors say
	 * so to the notes, see `objects.StrumNote.notesPlacedByScript`).
	 */
	public var customPositionData(get, set):Bool;
	var _customPositionData:Bool = false;
	function get_customPositionData():Bool return _customPositionData;
	function set_customPositionData(value:Bool):Bool
	{
		_customPositionData = value;
		for (strum in strums) if(strum != null) strum.notesPlacedByScript = value;
		return value;
	}

	/**
	 * V-Slice's: how long before its time each note of this strumline comes in, in milliseconds, instead of the game's own (when
	 * `useCustomRenderDistance` is on). See `states.PlayState`'s notes coming in.
	 */
	public var customRenderDistanceMs:Float = 0.0;
	public var useCustomRenderDistance:Bool = false;

	/**
	 * The song's conductor (V-Slice's strumlines can be given another one; the song's is the only one here).
	 */
	public var conductorInUse(get, set):funkin.Conductor;
	function get_conductorInUse():funkin.Conductor return funkin.Conductor.instance;
	function set_conductorInUse(value:funkin.Conductor):funkin.Conductor return funkin.Conductor.instance;

	// (V-Slice's own steps of a strumline, which the song does for it here)
	public function onBeatHit():Void {}
	public function handleSkippedNotes():Void {}

	public function enterMiniMode(scale:Float = 1):Void
	{
		// (the touch layout keeps the receptors' size: the scale scripts read stays the one they have, see touchPlace())
		if(backend.TouchControls.touchLayout()) return;
		strumlineScale.set(scale, scale);
	}

	// ------------------------------------------------------------------------------------------
	// V-Slice's ways of going through the side's notes
	// ------------------------------------------------------------------------------------------

	// The side's notes on the screen (not their long notes' pieces)
	function sideNotes():Array<objects.Note>
	{
		if(display != null) return [for(sprite in display.heads.members) if(sprite.note.alive) sprite.note];
		var found:Array<objects.Note> = [];
		if(game != null && game.notes != null)
			for (note in game.notes.members)
				if(note != null && note.exists && note.alive && !note.isSustainNote && note.mustPress == isPlayer) found.push(note);
		return found;
	}

	/**
	 * The notes of the side that can be hit right now.
	 */
	public function getNotesMayHit():Array<NoteSprite>
		return [for (note in sideNotes()) if(note.canBeHit && !note.wasGoodHit && !note.tooLate) NoteSprite.get(note)];

	/**
	 * The notes of the side on the screen that weren't hit.
	 */
	public function getNotesOnScreen():Array<NoteSprite>
		return [for (note in sideNotes()) if(!note.wasGoodHit) NoteSprite.get(note)];

	/**
	 * The long notes of the side being held or let go.
	 */
	public function getHoldNotesHitOrMissed():Array<SustainTrail>
	{
		var found:Array<SustainTrail> = [];
		if(game == null || game.notes == null) return found;
		for (note in game.notes.members)
		{
			if(note == null || !note.exists || note.isSustainNote || note.mustPress != isPlayer || note.sustainLength <= 0) continue;
			var trail:SustainTrail = SustainTrail.get(note);
			if(trail != null && (trail.hitNote || trail.missedNote)) found.push(trail);
		}
		return found;
	}

	/**
	 * If tapping now isn't a miss: no note to hit, no long note going and no note hit just before.
	 */
	public function mayGhostTap():Bool
		return getNotesMayHit().length == 0 && getHoldNotesHitOrMissed().length == 0 && ghostTapTimer <= 0;

	/**
	 * The note of one of the side's `noteData`, or its long note (null if it isn't on the screen, or has no long note).
	 */
	public function getNoteSprite(target:funkin.data.song.SongData.SongNoteData):NoteSprite
	{
		var note:objects.Note = noteFor(target);
		return (note != null) ? NoteSprite.get(note) : null;
	}

	public function getHoldNoteSprite(target:funkin.data.song.SongData.SongNoteData):SustainTrail
	{
		if(target == null || target.length <= 0) return null;
		var note:objects.Note = noteFor(target);
		return (note != null) ? SustainTrail.get(note) : null;
	}

	function noteFor(target:funkin.data.song.SongData.SongNoteData):objects.Note
	{
		if(display != null)
			for(sprite in display.heads.members) if(sprite.noteData == target) return sprite.note;
		if(target == null || game == null) return null;
		for (list in [(game.notes != null) ? game.notes.members : [], game.unspawnNotes])
			for (note in list)
				if(note != null && !note.isSustainNote && note.mustPress == isPlayer && NoteSprite.get(note).noteData == target) return note;
		return null;
	}

	/**
	 * Adds a note to the side, which comes when its time does (`spawnNote` of the song: its long note too).
	 */
	public function addNoteData(note:funkin.data.song.SongData.SongNoteData, sort:Bool = true):Void
	{
		if(display != null && note != null)
		{
			var index = noteData.length;
			if(sort) while(index > display.next && noteData[index-1].time > note.time) index--;
			noteData.insert(index, note);
			return;
		}
		if(note == null || game == null) return;
		var kind:String = (note.kind != null && note.kind.length > 0 && note.kind != 'normal') ? backend.VSliceConvert.psychNoteType(note.kind) : '';
		var made:objects.Note = game.spawnNote(note.time, note.data % backend.ExtraKeys.keyCount, isPlayer, note.length, kind);
		if(made != null) NoteSprite.get(made).noteData = note;
		_noteData = null;
	}

	// Keys scripts say are held, for each direction (V-Slice's `pressKey()` and `releaseKey()`: `isKeyHeld()` goes by them too)
	var scriptKeys:Map<Int, Array<Int>> = [];

	public function pressKey(direction:Dynamic, keyCode:Int = 0):Void
	{
		var index:Int = directionIndex(direction);
		if(!scriptKeys.exists(index)) scriptKeys.set(index, []);
		scriptKeys.get(index).push(keyCode);
	}

	public function releaseKey(direction:Dynamic, ?keyCode:Int):Void
	{
		var held:Array<Int> = scriptKeys.get(directionIndex(direction));
		if(held == null) return;
		if(keyCode == null) held.resize(0);
		else held.remove(keyCode);
	}

	/**
	 * If the receptor of a direction is lit up by a hit.
	 */
	public function isConfirm(direction:Dynamic):Bool
	{
		var strum:StrumNote = getByDirection(direction);
		return strum != null && strum.animation.curAnim != null && strum.animation.curAnim.name.startsWith('confirm');
	}

	public function fadeOutArrow(index:Int, arrow:FlxSprite):Void
	{
		if(arrow != null) FlxTween.tween(arrow, {y: arrow.y - 10, alpha: 0}, 0.5, {ease: FlxEase.circIn});
	}

	/**
	 * Back to the chart's speed, or to the one given.
	 */
	public function resetScrollSpeed(?newScrollSpeed:Float):Void
	{
		scrollSpeed = (newScrollSpeed != null) ? newScrollSpeed : ((game != null) ? game.songSpeed : 1.0);
	}

	/**
	 * V-Slice 0.9's: the number of pixels a note moves per millisecond at a scroll speed (negative going up).
	 */
	public static function scrollRate(scrollSpeed:Float, downscroll:Bool = false):Float
	{
		return funkin.util.Constants.PIXELS_PER_MS * scrollSpeed * (downscroll ? -1 : 1);
	}

	/**
	 * V-Slice 0.9's: the Y of a note, given its origin, distance from the strumline and scroll rate.
	 */
	public static function noteY(originY:Float, distance:Float, rate:Float, yOffset:Float):Float
	{
		return originY + distance * rate + yOffset;
	}

	/**
	 * V-Slice 0.9's: the lanes of its columns with the song's "ScrollVelocity" events (the engine's, see `states.PlayState.velocityLanes`).
	 * Scripts can give it lanes of their own.
	 */
	public var velocityLanes(get, set):Array<ScrollVelocityLane>;
	var ownLanes:Array<ScrollVelocityLane> = null;
	function get_velocityLanes():Array<ScrollVelocityLane>
	{
		if(ownLanes != null) return ownLanes;
		var lanes:Array<Array<ScrollVelocityLane>> = states.PlayState.velocityLanes;
		return (lanes != null && !detached) ? lanes[isPlayer ? 1 : 0] : [];
	}
	function set_velocityLanes(value:Array<ScrollVelocityLane>):Array<ScrollVelocityLane>
	{
		ownLanes = value;
		if(!detached && value != null)
		{
			// (on the engine's notes, which read the song's)
			var lanes:Array<Array<ScrollVelocityLane>> = states.PlayState.velocityLanes;
			if(lanes == null) lanes = states.PlayState.velocityLanes = [null, null];
			lanes[isPlayer ? 1 : 0] = value;
			states.PlayState.velocityLanesChanged();
		}
		return value;
	}

	/**
	 * V-Slice 0.9's: how far a note of a column is from the strumline, in ms of the song (times `scrollRate()` for pixels).
	 */
	public function noteDistance(direction:Int, strumTime:Float):Float
	{
		var lanes:Array<ScrollVelocityLane> = velocityLanes;
		var lane:ScrollVelocityLane = (lanes != null && direction >= 0 && direction < lanes.length) ? lanes[direction] : null;
		return (lane != null) ? lane.distance(strumTime) : strumTime - backend.Conductor.songPosition;
	}

	/**
	 * V-Slice's: how long before its time a note shows up, in ms. The engine's notes come by themselves, this is for scripts that
	 * work out when one is gone.
	 */
	public var renderDistanceMs(get, never):Float;
	function get_renderDistanceMs():Float
	{
		if(useCustomRenderDistance) return customRenderDistanceMs;
		return FlxG.height / funkin.util.Constants.PIXELS_PER_MS / ((scrollSpeed < 1 && scrollSpeed > 0) ? scrollSpeed : 1);
	}
	/** V-Slice's: a long note being held is put on its receptor. Its pieces here go there by themselves. */
	public function updateClippedHoldNote(holdNote:Dynamic):Void {}

	/** V-Slice's: the notes are moved. The engine moves them all on its own, scripts have `@patch` for around it. */
	public function updateNotes():Void {}

	// (V-Slice's: its group sorted by `zIndex`. The receptors are the engine's)
	public function refresh():Void {}

	/**
	 * The side's notes on the screen fly off it and go away (V-Slice does it when a song restarts).
	 */
	public function vwooshNotes():Void
	{
		var away:Float = isDownscroll ? -FlxG.height : FlxG.height;
		for (note in sideNotes())
		{
			FlxTween.cancelTweensOf(note, ['offsetY']);
			FlxTween.tween(note, {offsetY: note.offsetY + away}, 0.5, {ease: FlxEase.expoIn, onComplete: (_) -> killNote(note)});
		}
	}

	/**
	 * The side's notes on the screen come in from a little away from their place.
	 */
	public function vwooshInNotes():Void
	{
		for (note in sideNotes())
		{
			FlxTween.cancelTweensOf(note, ['offsetY']);
			note.offsetY = isDownscroll ? -200 : 200;
			FlxTween.tween(note, {offsetY: 0}, 0.5, {ease: FlxEase.expoOut});
		}
	}

	function directionIndex(direction:Dynamic):Int
	{
		var index:Int = Std.isOfType(direction, Int) ? direction : ['left', 'down', 'up', 'right'].indexOf(Std.string(direction).toLowerCase());
		return (index >= 0) ? index % KEY_COUNT : 0;
	}

	/**
	 * Where the receptor of a direction goes, from the receptors' place (`strumlineNotes.x`), like V-Slice's.
	 */
	public function getXPos(direction:Dynamic):Float
	{
		touchPlace();
		var index:Int = directionIndex(direction);
		// (V-Slice's phones move the first half to the left twice as much as the second half to the right, for the thumbs)
		var gap:Float = (touchPlaced != null) ? touchPlaced.gap : 0;
		return ((index < KEY_COUNT / 2) ? -gap * 2 : gap) + index * NOTE_SPACING * noteSpacingScale * strumlineScale.x;
	}

	/**
	 * Puts the receptors that many times `NOTE_SPACING` apart, from their place.
	 */
	public function setNoteSpacing(multiplier:Float = 1):Void
	{
		noteSpacingScale = multiplier;

		var group:objects.StrumGroup = Std.downcast(strumlineNotes, objects.StrumGroup);
		if(group == null) return;
		var splitLanes:Bool = display == null && game != null && ClientPrefs.data.middleScroll && isPlayer == game.playAsOpponent;
		for (index => strum in strums)
		{
			if(strum == null) continue;
			var beforeX:Float = strum.x;
			var beforeY:Float = strum.y;
			// (the side Middlescroll splits in two stays at both sides of the screen)
			if(!splitLanes) strum.x = group.x + getXPos(index) + INITIAL_OFFSET;
			strum.y = group.y;
			if(noteStyle != null)
			{
				var offsets:Array<Float> = noteStyle.getStrumlineOffsets();
				if(!splitLanes) strum.x += offsets[0];
				strum.y += offsets[1];
			}
			strum.moveHome(strum.x - beforeX, strum.y - beforeY); //(on V-Slice the notes are spaced that way too)
		}
	}

	/**
	 * A splash on the receptor of a direction, of the side's note style.
	 */
	public function playNoteSplash(direction:Dynamic):Void
	{
		var strum:StrumNote = getByDirection(direction);
		if(strum == null || game == null || !showNotesplash) return;
		if(noteStyle != null && !noteStyle.isNoteSplashEnabled()) return;

		game.spawnNoteSplash(strum.psychX, strum.psychY, strum.noteDirection, null, strum, (noteStyle != null) ? noteStyle.getSplashTexture() : null);
	}

	/**
	 * The cover of a long note being held, on its receptor.
	 */
	public function playNoteHoldCover(holdNote:Dynamic):Void
	{
		var trail:SustainTrail = Std.downcast(holdNote, SustainTrail);
		var state = display != null ? states.PlayState.instance : game;
		if(trail == null || state == null || state.grpHoldCovers == null || !showNotesplash) return;
		state.grpHoldCovers.noteHit(trail.parentNote, getByDirection(trail.noteDirection), isPlayer);
	}

	// ------------------------------------------------------------------------------------------
	// The side's note style
	// ------------------------------------------------------------------------------------------

	/**
	 * The note style of this side's receptors, notes and splashes: the song's, until a script gives it another one (V-Slice's mods
	 * change it in the middle of a song), which gives them its look.
	 */
	public var noteStyle(get, set):funkin.play.notes.notestyle.NoteStyle;
	var currentStyle:funkin.play.notes.notestyle.NoteStyle = null;
	function get_noteStyle():funkin.play.notes.notestyle.NoteStyle
	{
		if(currentStyle == null) currentStyle = songStyle();
		return currentStyle;
	}
	function set_noteStyle(value:funkin.play.notes.notestyle.NoteStyle):funkin.play.notes.notestyle.NoteStyle
	{
		if(value == null || value == currentStyle) return value;
		if(appliedStyle == null) appliedStyle = noteStyle;
		currentStyle = value;
		styleChangedAt = haxe.Timer.stamp();
		// (the receptors and the notes take its look a moment later, if it's still this one: on V-Slice the field only changes what's
		// made from then on, and VS Fliqpy gives the player's side Pico's style for a moment on each of his notes, for its splash, and
		// back 0.01 seconds later. Everything on the screen flashed. What's read from it, like the splashes, has it right away)
		if(!lookPending)
		{
			lookPending = true;
			var frames:Int = 0;
			var later:Void->Void = null;
			later = function()
			{
				// (once it stayed the same for three frames and a twentieth of a second: at a high frame rate 0.01 seconds is several
				// frames, Pico's notes come 59 milliseconds apart, and the frame his first one was hit on took 74 ms to load its look)
				if(++frames < 3 || haxe.Timer.stamp() - styleChangedAt < 0.05) return;
				FlxG.signals.postUpdate.remove(later);
				lookPending = false;
				if(game == null || FlxG.state != game) return; //(the song is over)
				if(currentStyle != appliedStyle) applyNoteStyle();
			};
			FlxG.signals.postUpdate.add(later);
		}
		return value;
	}
	var appliedStyle:funkin.play.notes.notestyle.NoteStyle = null; //(the one the receptors and notes have)
	var lookPending:Bool = false;
	var styleChangedAt:Float = 0;

	static function songStyle():funkin.play.notes.notestyle.NoteStyle
	{
		var song:backend.Song.SwagSong = states.PlayState.SONG;
		var id:String = (song != null && song.vslice != null && song.vslice.noteStyle != null) ? Std.string(song.vslice.noteStyle) : 'funkin';
		var style:funkin.play.notes.notestyle.NoteStyle = funkin.data.notestyle.NoteStyleRegistry.instance.fetchEntry(id);
		if(style == null) style = funkin.data.notestyle.NoteStyleRegistry.instance.fetchEntry('funkin');
		return style;
	}

	/**
	 * Gives the side's receptors, its notes (the ones on the screen and the ones to come) and their splashes the look of its note style.
	 * What the style draws like the base game's style keeps the engine's own look.
	 */
	public function applyNoteStyle():Void
	{
		appliedStyle = noteStyle;
		styleReceptors();

		var style:funkin.play.notes.notestyle.NoteStyle = noteStyle;
		if(game == null || style == null) return;

		if(game.grpHoldCovers != null) game.grpHoldCovers.setNoteStyle(isPlayer, style.id);

		var ownNotes:Bool = style.usesEngineLook('note');
		var ownHolds:Bool = style.usesEngineLook('holdNote');
		var splash:String = style.getSplashTexture();
		var splashes:Bool = style.isNoteSplashEnabled();
		for (list in [game.unspawnNotes, (game.notes != null) ? game.notes.members : []])
		{
			for (note in list)
			{
				if(note == null || note.mustPress != isPlayer) continue;

				note.noteSplashData.texture = splash; //(null is the engine's own)

				// (only the splashes a style turned off are turned on again by another)
				if(!splashes && !note.noteSplashData.disabled)
				{
					note.noteSplashData.disabled = true;
					note.extraData.set('styleNoSplash', true);
				}
				else if(splashes && note.extraData.exists('styleNoSplash'))
				{
					note.noteSplashData.disabled = false;
					note.extraData.remove('styleNoSplash');
				}

				// notes of a kind that has a style of its own keep it
				#if HSCRIPT_ALLOWED
				if(backend.VSliceScripts.hasKindStyle(note)) continue;
				#end

				if(note.isSustainNote ? ownHolds : ownNotes) note.restoreEngineLook();
				else style.applyToNote(note);
			}
		}
	}

	/**
	 * Gives the side's receptors the look of its note style.
	 */
	public function styleReceptors():Void
	{
		var style:funkin.play.notes.notestyle.NoteStyle = noteStyle;
		if(style == null) return;

		var own:Bool = style.usesEngineLook('noteStrumline');
		for (strum in strums)
		{
			if(strum == null) continue;
			var beforeX:Float = strum.x;
			var beforeY:Float = strum.y;
			if(own) strum.restoreEngineLook();
			else style.applyToStrum(strum);
			strum.moveHome(strum.x - beforeX, strum.y - beforeY); //(a look that sits somewhere else on its receptor)
		}
	}

	public function toString():String
	{
		return 'Strumline(' + (isPlayer ? 'player' : 'opponent') + ')';
	}
}

/**
 * A list of notes scripts can use like the group V-Slice keeps them in: `members`, `length`, `for (note in list)`, `forEach()`
 * and an `alpha` for all of them (which is kept by whoever made the list). A strumline's are made once and filled again every time
 * they're asked for, so they're the same objects: scripts compare them (see `Strumline.members`).
 */
@:keep
class NoteList
{
	// FlxTypedSpriteGroup exposes its member list through group.members too.
	public var group(get, never):NoteList;
	function get_group():NoteList return this;

	public var members:Array<Dynamic>;
	public var length(get, never):Int;
	function get_length():Int return members.length;

	var readAlpha:Void->Float;
	var writeAlpha:Float->Void;

	public function new(members:Array<Dynamic>, ?readAlpha:Void->Float, ?writeAlpha:Float->Void)
	{
		this.members = members;
		this.readAlpha = readAlpha;
		this.writeAlpha = writeAlpha;
	}

	public var alpha(get, set):Float;
	function get_alpha():Float return (readAlpha != null) ? readAlpha() : 1;
	function set_alpha(value:Float):Float
	{
		if(writeAlpha != null) writeAlpha(value);
		return value;
	}

	// (a list can have a visibility of its own instead of going by its alpha, like the receptors')
	public var readVisible:Void->Bool = null;
	public var writeVisible:Bool->Void = null;

	public var visible(get, set):Bool;
	function get_visible():Bool return (readVisible != null) ? readVisible() : alpha > 0;
	function set_visible(value:Bool):Bool
	{
		if(writeVisible != null) writeVisible(value);
		else alpha = value ? 1 : 0;
		return value;
	}

	public function iterator():Iterator<Dynamic>
	{
		return members.iterator();
	}

	public function forEach(func:Dynamic->Void, recurse:Bool = false):Void
	{
		for (member in members)
			if(member != null)
				func(member);
	}

	public function forEachAlive(func:Dynamic->Void, recurse:Bool = false):Void
	{
		forEach(func, recurse);
	}

	/**
	 * Takes the splashes and the hold covers of the list off the screen (scripts do it before changing the note style, for new ones
	 * to be made). The notes themselves are left alone.
	 */
	public function clear():Void
	{
		for (member in members)
			if(Std.isOfType(member, flixel.FlxBasic))
				cast(member, flixel.FlxBasic).kill();
	}
}
