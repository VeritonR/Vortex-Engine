package funkin.graphics.framebuffer;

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
import flixel.util.FlxColor;

/**
 * A copy of a `FlxSprite` with a specified color. Used to render the sprite to a frame buffer.
 */
class SpriteCopy
{
  final sprite:FlxSprite;
  final color:Null<FlxColor>;

  public function new(sprite:FlxSprite, color:Null<FlxColor>)
  {
    this.sprite = sprite;
    this.color = color;
  }

  /**
   * Renders the copy to the camera.
   * @param camera the camera
   */
  @:access(flixel.FlxSprite)
  public function render(camera:FlxCamera):Void
  {
    if (color == null)
    {
      final tmpCameras = sprite._cameras;
      sprite._cameras = [camera];
      sprite.draw();
      sprite._cameras = tmpCameras;
    }
    else
    {
      final rMult = sprite.colorTransform.redMultiplier;
      final gMult = sprite.colorTransform.greenMultiplier;
      final bMult = sprite.colorTransform.blueMultiplier;
      final aMult = sprite.colorTransform.alphaMultiplier;
      final rOff = Std.int(sprite.colorTransform.redOffset);
      final gOff = Std.int(sprite.colorTransform.greenOffset);
      final bOff = Std.int(sprite.colorTransform.blueOffset);
      final aOff = Std.int(sprite.colorTransform.alphaOffset);
      final tmpCameras = sprite._cameras;
      final tmpShader = sprite.shader;

      sprite._cameras = [camera];
      sprite.shader = null;

      sprite.setColorTransform(0, 0, 0, 1, color.red, color.green, color.blue, 0);
      sprite.draw();

      sprite._cameras = tmpCameras;
      sprite.shader = tmpShader;
      sprite.setColorTransform(rMult, gMult, bMult, aMult, rOff, gOff, bOff, aOff);
    }
  }
}
