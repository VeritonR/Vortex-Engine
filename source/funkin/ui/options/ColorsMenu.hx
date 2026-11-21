package funkin.ui.options;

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

import funkin.data.notestyle.NoteStyleRegistry;
import flixel.addons.effects.chainable.FlxEffectSprite;
import flixel.addons.effects.chainable.FlxOutlineEffect;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.util.FlxColor;
import funkin.ui.Page;
import funkin.play.notes.NoteSprite;

class ColorsMenu extends Page<OptionsState.OptionsMenuPageName>
{
  var curSelected:Int = 0;
  // VORTEX ENGINE: the notes are the engine's (V-Slice's NoteSprite is one here, the facade's isn't a sprite)
  var grpNotes:FlxTypedGroup<objects.Note>;

  public function new()
  {
    super();

    grpNotes = new FlxTypedGroup<objects.Note>();
    add(grpNotes);

    for (i in 0...4)
    {
      var note:objects.Note = new objects.Note(0, i, null, false, true);

      note.x = (100 * i) + i;
      note.screenCenter(flixel.util.FlxAxes.Y);

      var _effectSpr:FlxEffectSprite = new FlxEffectSprite(note, [
        new FlxOutlineEffect(FlxOutlineMode.FAST, FlxColor.WHITE, 4, 1)
      ]);
      add(_effectSpr);
      _effectSpr.y = 0;
      _effectSpr.x = i * 130;
      _effectSpr.scale.x = _effectSpr.scale.y = 0.7;
      // _effectSpr.setGraphicSize();
      _effectSpr.height = note.height;
      _effectSpr.width = note.width;

      // _effectSpr.updateHitbox();

      grpNotes.add(note);
    }
  }

  override function update(elapsed:Float)
  {
    if (controls.UI_RIGHT_P) curSelected += 1;
    if (controls.UI_LEFT_P) curSelected -= 1;

    if (curSelected < 0) curSelected = grpNotes.members.length - 1;
    if (curSelected >= grpNotes.members.length) curSelected = 0;

    if (controls.UI_UP)
    {
      // grpNotes.members[curSelected].colorSwap.update(elapsed * 0.3);
      // Note.arrowColors[curSelected] += elapsed * 0.3;
    }

    if (controls.UI_DOWN)
    {
      // grpNotes.members[curSelected].colorSwap.update(-elapsed * 0.3);
      // Note.arrowColors[curSelected] += -elapsed * 0.3;
    }

    super.update(elapsed);
  }
}
