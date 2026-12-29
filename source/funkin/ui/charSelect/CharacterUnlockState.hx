package funkin.ui.charSelect;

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

import flixel.FlxSprite;
import flixel.FlxState;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import funkin.graphics.FunkinSprite;
import flixel.util.FlxColor;
import funkin.data.character.CharacterDataParser;
import funkin.play.components.HealthIcon;
import funkin.ui.freeplay.charselect.PlayableCharacter;
import funkin.data.freeplay.player.PlayerRegistry;
import funkin.ui.mainmenu.MainMenuState;
#if mobile
import funkin.util.TouchUtil;
import funkin.util.DeviceUtil;
#end

using flixel.util.FlxSpriteUtil;

/**
 * When you want the player to unlock a character, call `CharacterUnlockState.unlock(characterName)`.
 * It handles both the act of unlocking the character and displaying the dialog.
 */
@:nullSafety
class CharacterUnlockState extends MusicBeatState
{
  public var targetCharacterId:String = "";
  public var targetCharacterData:Null<PlayableCharacter>;

  var nextState:FlxState;

  static final DIALOG_BG_COLOR:FlxColor = 0xFF000000; // Iconic
  static final DIALOG_COLOR:FlxColor = 0xFF4344F6; // Iconic
  static final DIALOG_FONT_COLOR:FlxColor = 0xFFFFFFFF; // Iconic

  var busy:Bool = false;

  /**
   * V-Slice 0.9's: what the next screen needs loaded (`(AssetType) -> Array<AssetPath>`), kept for scripts.
   */
  public var nextQueryAssetsFunc:Null<Dynamic> = null;

  public function new(targetPlayableCharacter:String, ?nextState:FlxState, ?nextQueryAssetsFunc:Dynamic)
  {
    super();

    this.nextQueryAssetsFunc = nextQueryAssetsFunc;
    this.targetCharacterId = targetPlayableCharacter;
    this.targetCharacterData = PlayerRegistry.instance.fetchEntry(targetCharacterId);
    this.nextState = nextState == null ? new MainMenuState() : nextState;
  }

  override function create():Void
  {
    super.create();

    handleMusic();

    bgColor = DIALOG_BG_COLOR;

    var dialogContainer:FlxSpriteGroup = new FlxSpriteGroup();
    add(dialogContainer);

    // Build the graphic for the text...
    var charName:String = targetCharacterData != null ? targetCharacterData.getName() : targetCharacterId.toTitleCase();
    // var dialogText:FlxText = new FlxText(0, 0, 0, 'You can now play as     $charName.\n\nCheck it out in Freeplay!');
    var dialogText:FlxText = new FlxText(0, 0, 0, 'You can now play as     $charName.');
    dialogText.setFormat("VCR OSD Mono", 32, DIALOG_FONT_COLOR, LEFT);

    // THEN we can size the dialog to match...
    var dialogBG:FlxSprite = new FlxSprite(0, 0);
    dialogBG.makeGraphic(Std.int(dialogText.width + 32), Std.int(dialogText.height + 32), FlxColor.TRANSPARENT);
    dialogBG.drawRoundRect(0, 0, dialogBG.width, dialogBG.height, 16, 16, DIALOG_COLOR);
    dialogContainer.add(dialogBG);

    dialogBG.screenCenter(XY);

    // THEN we can position the text inside that.
    dialogText.x = dialogBG.x + 16;
    dialogText.y = dialogBG.y + 16;
    dialogContainer.add(dialogText);

    // HealthIcon handles getting the right frames for us,
    // but it has a bunch of overhead in it that makes it gross to work with outside the health bar.
    var healthIconCharacterId = targetCharacterData?.getOwnedCharacterIds()[0];
    // VORTEX ENGINE: the icon's settings are read from the character's file (the engine's characters are Psych's)
    var baseCharacterData:Dynamic = CharacterDataParser.fetchCharacterData(healthIconCharacterId ?? Constants.DEFAULT_CHARACTER);
    var healthIcon:HealthIcon = new HealthIcon(healthIconCharacterId);
    @:privateAccess
    healthIcon.configure(baseCharacterData?.healthIcon);
    healthIcon.autoAdjustOffset = false; // VORTEX ENGINE: its place is its corner at any size, as V-Slice's
    healthIcon.autoUpdate = false;
    healthIcon.bopEvery = 0; // You can increase this number later once the animation is done.
    healthIcon.size.set(0.5, 0.5);
    healthIcon.x = dialogBG.x + 390;
    healthIcon.y = dialogBG.y + 6;
    healthIcon.flipX = true;
    healthIcon.snapToTargetSize();
    dialogContainer.add(healthIcon);

    dialogContainer.scale.set(0, 0);
    FlxTween.num(0.0, 1.0, 0.75, {
      ease: FlxEase.elasticOut,
    }, function(curScale)
    {
      dialogContainer.scale.set(curScale, curScale);
      healthIcon.size.set(0.5 * curScale, 0.5 * curScale);
      healthIcon.snapToTargetSize(); // VORTEX ENGINE: V-Slice's icons do it by themselves when the size is changed
    });

    // performUnlock();
  }

  function handleMusic():Void
  {
    FlxG.sound.music?.stop();
    FlxG.sound.play(Paths.sound('confirmMenu'));
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);

    if ((controls.ACCEPT_P || controls.BACK_P #if mobile || TouchUtil.pressAction() #end) && !busy)
    {
      busy = true;
      startClose();
    }
  }

  function startClose():Void
  {
    // Fade to black, then switch state.
    FlxG.camera.fade(FlxColor.BLACK, 0.75, false, () ->
    {
      funkin.FunkinMemory.clearFreeplay();
      #if ios
      trace(DeviceUtil.iPhoneNumber);
      if (DeviceUtil.iPhoneNumber > 12) funkin.FunkinMemory.purgeCache(true);
      else
        funkin.FunkinMemory.purgeCache();
      #else
      funkin.FunkinMemory.purgeCache(true);
      #end
      // VORTEX ENGINE: the engine's menus don't start their music by themselves (another one of these screens stops it again)
      FlxG.sound.playMusic(backend.Paths.music('freakyMenu'));
      // VORTEX ENGINE: a mod's own menu in the place of the engine's
      final next = #if HSCRIPT_ALLOWED psychlua.StateScripts.menuFor(nextState) #else nextState #end;
      FlxG.switchState(() -> next);
    });
  }
}
