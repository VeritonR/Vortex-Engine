package funkin.ui.options;

import funkin.ui.Page;

/**
 * V-Slice's page of the options to measure the input offset (tapping to a beat), for the scripts that import it or look at it on the
 * options' pages. The engine measures the offsets on its own screen (Options > Note Offset): `openCalibration()` opens it.
 * What V-Slice's page keeps of the taps (`addDifference()`, `getAverage()`, `getConsistency()`) works the same.
 */
class OffsetMenu extends Page<OptionsState.OptionsMenuPageName>
{
  static final BPM:Int = 100;

  public var differences(default, null):Array<Float> = [];

  public var msPerBeat(get, never):Float;
  function get_msPerBeat():Float return 60000 / BPM;

  public function new()
  {
    super();
  }

  /**
   * Opens the engine's screen to measure the offsets.
   */
  public function openCalibration():Void
  {
    MusicBeatState.switchState(new options.NoteOffsetState());
  }

  public function exitCalibration(cancel:Bool):Void
  {
    if (cancel) differences = [];
  }

  public function handleMobileExit():Void exitCalibration(true);

  public function addDifference(ms:Float):Void
  {
    differences.push(ms);
    if (differences.length > 32) differences.shift();
  }

  /**
   * The average of the differences between the taps and the beats.
   */
  public function getAverage():Float
  {
    if (differences.length == 0) return 0;
    var total:Float = 0;
    for (ms in differences) total += ms;
    return total / differences.length;
  }

  /**
   * How close the taps were to each other, from 0 to 100 (100: always the same difference).
   */
  public function getConsistency():Float
  {
    if (differences.length < 2) return 100;
    var average:Float = getAverage();
    var variance:Float = 0;
    for (ms in differences) variance += (ms - average) * (ms - average);
    var deviation:Float = Math.sqrt(variance / differences.length);
    return Math.max(0, 100 - deviation);
  }
}
