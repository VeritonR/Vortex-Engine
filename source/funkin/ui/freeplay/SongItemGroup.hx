package funkin.ui.freeplay;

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

import flixel.FlxCamera;
import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import funkin.graphics.shaders.GaussianBlurShader;
import openfl.filters.GlowFilter;

/**
 * A FlxTypedGroup for capsules that does drawing in batches. This prevents memory leaks due to too many assets being rendered.
 */
@:nullSafety
class SongItemGroup extends FlxTypedGroup<SongMenuItem>
{
  var rankBlurredShader:GaussianBlurShader = new GaussianBlurShader(1);
  var favIconBlurredShader:GaussianBlurShader = new GaussianBlurShader(1.2);
  var weekTextFilter:GlowFilter = new GlowFilter(0xFF1A1C24, 1, 5, 5, 3.13, 1, true, true);

  override function recycle(?cls:Class<SongMenuItem>, ?factory:Void->SongMenuItem, force:Bool = false, revive:Bool = true):SongMenuItem
  {
    var capsule:SongMenuItem = super.recycle(cls, factory, force, revive);

    // Apply the same shader instance to some elements so that we can use one draw call to render multiple of them.
    capsule.fakeBlurredRanking.shader = rankBlurredShader;
    capsule.blurredRanking.shader = rankBlurredShader;
    capsule.favIconBlurred.shader = favIconBlurredShader;
    // VORTEX ENGINE: the engine's capsules draw their week text with its own outline (flixel's texts have no filters here)
    return capsule;
  }

  @:access(flixel.FlxCamera)
  override function draw():Void
  {
    // Temporarily store the default cameras so we can replace them with the group's cameras.
    final oldDefaultCameras = FlxCamera._defaultCameras;
    if (_cameras != null)
    {
      FlxCamera._defaultCameras = _cameras;
    }

    final capsulesToRender:Array<SongMenuItem> = [];

    var hasTrail = false;
    for (capsule in this.members)
    {
      if (capsule != null && capsule.exists && capsule.visible)
      {
        if (capsule.hasTrail) hasTrail = true;
        capsulesToRender.push(capsule);
      }
    }

    if (capsulesToRender.length == 0) return;

    var firstCapsule = capsulesToRender[0];
    var memberCount:Int = firstCapsule.length;
    if (hasTrail && !firstCapsule.hasTrail) memberCount += 2;
    for (i in 0...memberCount)
    {
      for (capsule in capsulesToRender)
      {
        var member:FlxSprite = capsule.members[i];
        if (member == null || !member.visible || !member.alive) continue;

        member.draw();
      }
    }

    FlxCamera._defaultCameras = oldDefaultCameras;
  }
}
