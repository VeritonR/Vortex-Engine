package funkin.play;

/**
 * The results screen with the name V-Slice scripts know it by, so `Std.isOfType(event.targetState, ResultState)` works for them.
 * Everything it does is on `states.ResultsState`.
 */
class ResultState extends states.ResultsState
{
	/**
	 * If the song was played from the chart editor (V-Slice's).
	 */
	public var isChartingMode(get, never):Bool;
	function get_isChartingMode():Bool return states.PlayState.chartingMode;
}
