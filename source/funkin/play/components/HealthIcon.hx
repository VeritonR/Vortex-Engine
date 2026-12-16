package funkin.play.components;

/**
 * V-Slice's health icon: the engine's own (`objects.HealthIcon`), made like V-Slice makes one. The compiled scripts of mods extend it
 * (an icon of their own in the place of the player's), and those need a class by this name: an icon's picture isn't turned for the
 * player's side (`flipX` does it, `initHealthIcon()` turns the player's), and it puts itself by the health bar every frame
 * (`updatePosition()`, while `autoUpdate`), like V-Slice's.
 *
 * The scripts in text (.hxc) get `objects.HealthIcon` itself by this name (see `backend.VSliceScripts`), the one the song's icons are.
 */
class HealthIcon extends objects.HealthIcon
{
	/**
	 * How far an icon goes over the middle of the health bar (V-Slice's).
	 */
	public static final POSITION_OFFSET:Int = 26;

	/**
	 * The side it's on: 0 the player's, 1 the opponent's (V-Slice's).
	 */
	public var playerId:Int = 0;

	public function new(char:Null<String>, playerId:Int = 0)
	{
		super((char != null) ? char : 'face', false);
		this.playerId = playerId;
		placesItself();
	}

	override function onPlayerSide():Bool return playerId == 0;
}

// (V-Slice's, for scripts: see the import of it on V-Slice)
/**
 * The current state of the health
 */
enum abstract HealthIconState(String) to String from String
{
	/**
	 * Indicates the health icon is in the default animation.
	 * Plays as long as health is between 20% and 80%.
	 */
	public var Idle = 'idle';

	/**
	 * Indicates the health icon is playing the Winning animation.
	 * Plays as long as health is above 80%.
	 */
	public var Winning = 'winning';

	/**
	 * Indicates the health icon is playing the Losing animation.
	 * Plays as long as health is below 20%.
	 */
	public var Losing = 'losing';

	/**
	 * Indicates that the health icon is transitioning between `idle` and `winning`.
	 * The next animation will play once the current animation finishes.
	 */
	public var ToWinning = 'toWinning';

	/**
	 * Indicates that the health icon is transitioning between `idle` and `losing`.
	 * The next animation will play once the current animation finishes.
	 */
	public var ToLosing = 'toLosing';

	/**
	 * Indicates that the health icon is transitioning between `winning` and `idle`.
	 * The next animation will play once the current animation finishes.
	 */
	public var FromWinning = 'fromWinning';

	/**
	 * Indicates that the health icon is transitioning between `losing` and `idle`.
	 * The next animation will play once the current animation finishes.
	 */
	public var FromLosing = 'fromLosing';
}
