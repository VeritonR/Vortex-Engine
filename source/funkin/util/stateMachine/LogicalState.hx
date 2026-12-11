package funkin.util.stateMachine;

// (V-Slice's own imports, from its funkin/import.hx: this file is V-Slice's)
#if !macro
import funkin.util.Constants;
import funkin.Assets;
import funkin.Paths;
import funkin.Preferences;
import flixel.FlxG;
import haxe.ds.Option;

using Lambda;
using StringTools;
using thx.Arrays;
using funkin.util.tools.ArraySortTools;
using funkin.util.tools.ArrayTools;
using funkin.util.tools.FloatTools;
using funkin.util.tools.Int64Tools;
using funkin.util.tools.IntTools;
using funkin.util.tools.IteratorTools;
using funkin.util.tools.MapTools;
using funkin.util.tools.SongEventDataArrayTools;
using funkin.util.tools.SongNoteDataArrayTools;
using funkin.util.tools.StringTools;
using funkin.util.AnsiUtil;
#end

/**
 * Class defining a state of action.
 * It's not the same as the usual states which are graphical containers.
 */
@:nullSafety
class LogicalState
{
  /**
   * An id of the state.
   */
  public var id:String;

  /**
   * The parent state machine of the state.
   * Used to ensure that both states on transition are from the same machine.
   */
  public var parent:StateMachine;

  /**
   * A list of transitions the state is allowed to transition into.
   * Any state is allowed if null.
   */
  public var validTransitions:Null<Array<String>>;

  public function new(id:String, parent:StateMachine, ?validTransitions:Array<String>)
  {
    this.id = id;
    this.parent = parent;
    this.validTransitions = validTransitions;
  }

  /**
   * Whether the state can transition into the given state.
   * @param state The state to transition into.
   */
  public function canTransition(state:LogicalState):Bool
  {
    if (state == null || state.parent != parent) return false;

    if (validTransitions != null && validTransitions != [])
    {
      if (validTransitions.contains(state.id))
      {
        return true;
      }

      return false;
    }

    return true;
  }
}
