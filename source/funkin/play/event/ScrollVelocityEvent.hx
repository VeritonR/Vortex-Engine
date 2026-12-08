package funkin.play.event;

import funkin.data.event.SongEventSchema;
import funkin.data.song.SongData.SongEventData;

/**
 * V-Slice 0.9's "ScrollVelocity" event: changes how fast the notes move toward the strums, without changing the spacing. It does
 * nothing when it's reached: the whole song's are read when it starts (see `funkin.play.notes.ScrollVelocityTimeline` and
 * `states.PlayState.velocityLanes`).
 */
class ScrollVelocityEvent extends SongEvent
{
	public function new(?_:Dynamic)
	{
		super('ScrollVelocity', {processOldEvents: true});
	}

	public static final DEFAULT_VELOCITY:Float = 1;
	public static final DEFAULT_DURATION:Float = 4.0;
	public static final DEFAULT_STRUMLINE:String = 'both';
	public static final DEFAULT_COLUMN:String = 'all';
	public static final DEFAULT_NON_DESTRUCTIVE:Bool = false;
	public static final COLUMNS:Array<String> = ['left', 'down', 'up', 'right'];

	override public function handleEvent(data:SongEventData):Void {}

	override public function getTitle():String return 'Scroll Velocity';

	override public function getEventSchema():Dynamic
	{
		var fields:Array<Dynamic> = [
			{name: 'velocity', title: 'Velocity', defaultValue: DEFAULT_VELOCITY, min: -10, step: 0.1, type: 'float', units: 'x'},
			{name: 'duration', title: 'Duration', defaultValue: DEFAULT_DURATION, min: 0, step: 0.5, type: 'float', units: 'steps'},
			{
				name: 'ease', title: 'Easing Type', defaultValue: SongEvent.DEFAULT_EASE, type: 'enum',
				keys: ['Linear' => 'linear', 'Instant' => 'INSTANT', 'Sine' => 'sine', 'Quad' => 'quad', 'Cube' => 'cube', 'Quart' => 'quart',
					'Quint' => 'quint', 'Expo' => 'expo', 'Smooth Step' => 'smoothStep', 'Smoother Step' => 'smootherStep', 'Elastic' => 'elastic',
					'Back' => 'back', 'Bounce' => 'bounce', 'Circ ' => 'circ']
			},
			{name: 'easeDir', title: 'Easing Direction', defaultValue: SongEvent.DEFAULT_EASE_DIR, type: 'enum', keys: ['In' => 'In', 'Out' => 'Out', 'In/Out' => 'InOut']},
			{
				name: 'advanced', title: 'Advanced', type: 'frame', collapsible: true,
				children: ([
					{name: 'useStart', title: 'Use Start Velocity', defaultValue: false, type: 'bool'},
					{name: 'startVelocity', title: 'Start Velocity', defaultValue: DEFAULT_VELOCITY, min: -10, step: 0.1, type: 'float', units: 'x'},
					{name: 'strumline', title: 'Target Strumline', defaultValue: DEFAULT_STRUMLINE, type: 'enum', keys: ['Both' => 'both', 'Player' => 'player', 'Opponent' => 'opponent']},
					{name: 'column', title: 'Target Column', defaultValue: DEFAULT_COLUMN, type: 'enum', keys: ['All' => 'all', 'Left' => 'left', 'Down' => 'down', 'Up' => 'up', 'Right' => 'right']},
					{name: 'nonDestructive', title: 'Non-destructive', defaultValue: DEFAULT_NON_DESTRUCTIVE, type: 'bool'}
				]:Array<Dynamic>)
			}
		];
		return new SongEventSchema(fields);
	}
}
