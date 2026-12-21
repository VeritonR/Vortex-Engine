package funkin.audio.visualize;

#if funkin.vis
import funkin.vis.dsp.SpectralAnalyzer;

/**
 * The `SpectralAnalyzer` V-Slice scripts make for a visualizer of their own. The library's reads outside the audio when the song is at
 * its very end (or its sound is already gone), which stopped the script that draws with it: here it gives empty bars then, like
 * the engine's own speakers (see `states.stages.objects.ABotSpeaker.canRead()`).
 */
@:keep
class ScriptAnalyzer extends SpectralAnalyzer
{
	var bandCount:Int;

	public function new(source:lime.media.AudioSource, barCount:Int, maxDelta:Float = 0.01, peakHold:Int = 30)
	{
		super(source, barCount, maxDelta, peakHold);
		bandCount = barCount;
	}

	override public function getLevels(?levels:Array<Bar>):Array<Bar>
	{
		if(states.stages.objects.ABotSpeaker.canRead(this)) return super.getLevels(levels);

		if(levels == null) levels = [];
		levels.resize(bandCount);
		for (i in 0...bandCount) levels[i] = {value: 0, peak: 0};
		return levels;
	}
}
#end
