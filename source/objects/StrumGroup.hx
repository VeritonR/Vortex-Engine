package objects;

/**
 * The group a side's receptors are kept in. It's flixel's own, with what the group V-Slice keeps its receptors in has and flixel's
 * doesn't (V-Slice's is a sprite group): an `alpha` for all of them at once, a place (`x`, `y`) that moves them all, and a `visible`
 * that shows or hides all of them.
 */
@:keep
class StrumGroup extends FlxTypedGroup<StrumNote>
{
	/** V-Slice's is a sprite group, which has what's in it here too (`strumline.strumlineNotes.group.members`): this same one. */
	public var group(get, never):StrumGroup;
	function get_group():StrumGroup return this;

	/**
	 * Like on a sprite group, it shows or hides all of a side's receptors (the group itself isn't drawn: the one all of them are drawn
	 * from is `states.PlayState.strumLineNotes`, which stays flixel's). V-Slice scripts hide a side's receptors with it.
	 */
	override function set_visible(value:Bool):Bool
	{
		var game:states.PlayState = states.PlayState.instance;
		if(game != null && game.strumLineNotes != this && members != null)
			for (strum in members)
				if(strum != null) strum.visible = value;
		return super.set_visible(value);
	}

	/**
	 * How the splashes and the hold covers of this side's receptors look. On V-Slice each side has them in groups of its own, which
	 * scripts hide or fade (`strumline.noteHoldCovers.visible = false`), the ones that come later too. Here both sides' are in one
	 * group (Psych's), and each one goes by the side of its receptor when it's drawn (see `drawsAs()`).
	 */
	public var splashesVisible:Bool = true;
	/**
	 * Where the touch layout put the side, the way V-Slice's phones have it (`PlayState.initNoteHitbox()`): its strumline's place, the
	 * receptors' scale, how far apart they are (times `Strumline.NOTE_SPACING` and the scale) and the room left for the thumbs. Null
	 * without it. See backend.TouchControls.layoutStrums() and funkin.play.notes.Strumline.
	 */
	public var touchLayout:{left:Float, scale:Float, spacing:Float, gap:Float} = null;
	public var splashesAlpha:Float = 1;
	public var coversVisible:Bool = true;
	public var coversAlpha:Float = 1;

	/**
	 * The group of the side a receptor is on (the player's or the opponent's), null for any other.
	 */
	public static function sideOf(strum:StrumNote):StrumGroup
	{
		var game:states.PlayState = states.PlayState.instance;
		if(strum == null || game == null) return null;
		for (group in [game.playerStrums, game.opponentStrums])
			if(group != null && group.members != null && group.members.contains(strum))
				return Std.downcast(group, StrumGroup);
		return null;
	}

	/**
	 * How much of a splash or a hold cover of the receptor to draw: 0 for none, 1 as it is.
	 */
	public static function drawsAs(strum:StrumNote, splash:Bool):Float
	{
		var side:StrumGroup = sideOf(strum);
		if(side == null) return 1;
		if(!(splash ? side.splashesVisible : side.coversVisible)) return 0;
		return splash ? side.splashesAlpha : side.coversAlpha;
	}
	public var alpha(get, set):Float;

	function get_alpha():Float
	{
		for (strum in members)
			if(strum != null)
				return strum.alpha;
		return 1;
	}

	function set_alpha(value:Float):Float
	{
		for (strum in members)
			if(strum != null)
				strum.alpha = value;
		return value;
	}

	/**
	 * Where the group is. On V-Slice the receptors are put in their group at its corner, and the group where its strumline is: this
	 * starts at the place of the strumline of its side (see `funkin.play.notes.Strumline`), and moving it moves the receptors.
	 * Moving a receptor by itself doesn't move it, like on a sprite group.
	 */
	public var x(get, set):Float;
	var placeX:Null<Float> = null;

	function get_x():Float
	{
		if(placeX == null) placeX = startingPlace(true);
		return placeX;
	}

	function set_x(value:Float):Float
	{
		var change:Float = value - x;
		for (strum in members)
			if(strum != null)
				strum.x += change;
		placeX = value;
		return value;
	}

	public var y(get, set):Float;
	var placeY:Null<Float> = null;

	function get_y():Float
	{
		if(placeY == null) placeY = startingPlace(false);
		return placeY;
	}

	function set_y(value:Float):Float
	{
		var change:Float = value - y;
		for (strum in members)
			if(strum != null)
				strum.y += change;
		placeY = value;
		return value;
	}

	// Its strumline moved, with the receptors: the group's place goes with it (see funkin.play.notes.Strumline)
	public function movedWithLine(changeX:Float, changeY:Float):Void
	{
		if(placeX != null) placeX += changeX;
		if(placeY != null) placeY += changeY;
	}

	public function setPlace(x:Float, y:Float):Void
	{
		placeX = x;
		placeY = y;
	}

	/**
	 * A receptor a V-Slice script made (`funkin.play.notes.StrumlineNote`) is put where the group is, like on a sprite group, and is
	 * drawn with the others: in the place of the one the script took out of the group, when it did.
	 */
	override public function add(strum:StrumNote):StrumNote
	{
		// (the group all receptors are drawn from is one of these too, it only keeps them)
		var game:states.PlayState = states.PlayState.instance;
		var drawn:FlxTypedGroup<StrumNote> = (game != null) ? game.strumLineNotes : null;
		if(strum == null || members.contains(strum) || drawn == this || !Std.isOfType(strum, funkin.play.notes.StrumlineNote)) return super.add(strum);

		strum.x += x + splitLane(game, strum);
		strum.y += y;

		if(drawn != null && !drawn.members.contains(strum))
			drawn.add(strum); //(in the place the one taken out left)
		return super.add(strum);
	}

	/**
	 * A receptor V-Slice scripts take out of the group isn't drawn anymore either. Its place is left for the one they put in.
	 */
	override public function remove(strum:StrumNote, splice:Bool = false):StrumNote
	{
		#if HSCRIPT_ALLOWED
		var game:states.PlayState = states.PlayState.instance;
		if(backend.VSliceScripts.active && strum != null && game != null && game.strumLineNotes != null && game.strumLineNotes != this && members.contains(strum))
		{
			if(ClientPrefs.data.middleScroll) get_x(); //(worked out from all of them, before one is missing)
			game.strumLineNotes.remove(strum, splice);
		}
		#end
		return super.remove(strum, splice);
	}

	// Middlescroll splits the receptors of the side that isn't played in two (see PlayState.generateStaticArrows()): the ones a script puts
	// in their place, next to each other for V-Slice, were all under the played side's
	function splitLane(game:states.PlayState, strum:StrumNote):Float
	{
		if(!ClientPrefs.data.middleScroll || game == null || this != game.otherStrums || game.totalColumns != 4 || @:privateAccess game.middleSpread
			|| backend.TouchControls.touchLayout()) return 0;
		var half:Float = (FlxG.width / 2 + 25) / 2;
		return (@:privateAccess strum.noteData < 2) ? -half : half;
	}

	// The place of the strumline this group is the receptors of, the corner of its first receptor for a group that isn't one
	function startingPlace(horizontal:Bool):Float
	{
		var facade:funkin.play.PlayState = funkin.play.PlayState.instance;
		if(facade != null)
		{
			for (line in [facade.playerStrumline, facade.opponentStrumline])
				if(line != null && line.strumlineNotes == this)
					return horizontal ? line.x : line.y;
		}

		for (strum in members)
			if(strum != null)
				return horizontal ? strum.x : strum.y;
		return 0;
	}
}
