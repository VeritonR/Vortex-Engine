package funkin.ui.options;

import flixel.FlxCamera;
import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.group.FlxSpriteGroup.FlxTypedSpriteGroup;
import funkin.ui.AtlasText.AtlasFont;
import funkin.ui.Page;
import funkin.graphics.FunkinCamera;
import funkin.graphics.FunkinSprite;
import funkin.ui.TextMenuList;
import funkin.ui.TextMenuList.TextMenuItem;
import funkin.ui.options.items.CheckboxPreferenceItem;
import funkin.ui.options.items.NumberPreferenceItem;
import funkin.ui.options.items.EnumPreferenceItem;

/**
 * V-Slice's page of settings, where mods put theirs (`optionsCodex.pages.get('preferences').createPrefItemCheckbox(...)`), or a page of
 * a mod's own (`optionsCodex.addPage('mine', new PreferencesMenu())`). V-Slice's own code (`funkin.ui.options.PreferencesMenu`).
 *
 * The base game's settings aren't on it: they're the engine's, on its own options menu. Only the mods' are, and what's set on them is
 * kept by the mods themselves (usually on `Save.instance.modOptions`), like on V-Slice.
 */
class PreferencesMenu extends Page<OptionsState.OptionsMenuPageName>
{
  public var items:TextMenuList;
  public var preferenceItems:FlxTypedSpriteGroup<FlxSprite>;
  public var preferenceDesc:Array<String> = [];
  public var itemDesc:FlxText;
  public var itemDescBox:FunkinSprite;
  public var menuCamera:FlxCamera;
  public var hudCamera:FlxCamera;
  public var camFollow:FlxObject;

  public function new()
  {
    super();

    menuCamera = new FunkinCamera('prefMenu');
    FlxG.cameras.add(menuCamera, false);
    menuCamera.bgColor = 0x0;

    hudCamera = new FlxCamera();
    FlxG.cameras.add(hudCamera, false);
    hudCamera.bgColor = 0x0;

    camera = menuCamera;

    add(items = new TextMenuList());
    add(preferenceItems = new FlxTypedSpriteGroup<FlxSprite>());

    add(itemDescBox = new FunkinSprite());
    itemDescBox.cameras = [hudCamera];

    add(itemDesc = new FlxText(0, 0, 1180, null, 32));
    itemDesc.cameras = [hudCamera];

    createPrefDescription();

    camFollow = new FlxObject(FlxG.width / 2, 0, 140, 70);

    menuCamera.follow(camFollow, null, 0.085);
    var margin = 160;
    menuCamera.deadzone.set(0, margin, menuCamera.width, menuCamera.height - margin * 2);
    menuCamera.minScrollY = 0;

    items.onChange.add(function(selected)
    {
      showDescription();
    });
  }

  function createPrefDescription():Void
  {
    itemDescBox.makeSolidColor(1, 1, FlxColor.BLACK);
    itemDescBox.alpha = 0.6;
    itemDesc.setFormat(backend.Paths.font('vcr.ttf'), 32, FlxColor.WHITE, FlxTextAlign.CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
    itemDesc.borderSize = 3;

    showDescription();
  }

  // The description of the selected setting, on its box (and what the page is when no mod put anything on it)
  function showDescription():Void
  {
    if (items == null || itemDesc == null) return;
    itemDesc.text = (items.length > 0) ? preferenceDesc[items.selectedIndex] : backend.Language.getPhrase('mod_configs_empty', 'No mod put settings here.');
    if (itemDesc.text == null) itemDesc.text = '';
    itemDesc.screenCenter();
    itemDesc.y += 270;

    itemDescBox.setPosition(itemDesc.x - 10, itemDesc.y - 10);
    itemDescBox.setGraphicSize(Std.int(itemDesc.width + 20), Std.int(itemDesc.height + 25));
    itemDescBox.updateHitbox();
    itemDescBox.visible = itemDesc.text.length > 0;
  }

  var shownDescription:String = null;

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);

    if (items != null && items.selectedItem != null) camFollow.y = items.selectedItem.y;

    // (scripts change the descriptions and the lines after making them)
    var wanted:String = (items != null && items.length > 0) ? preferenceDesc[items.selectedIndex] : null;
    if (wanted != shownDescription)
    {
      shownDescription = wanted;
      showDescription();
    }

    items.forEach(function(daItem:TextMenuItem)
    {
      var thyOffset:Int = 0;
      var thyTextWidth:Int = 0;
      if (Std.isOfType(daItem, EnumPreferenceItem))
      {
        thyTextWidth = (cast daItem : EnumPreferenceItem<Dynamic>).lefthandText.getWidth();
        thyOffset = 0 + thyTextWidth - 75;
      }
      else if (Std.isOfType(daItem, NumberPreferenceItem))
      {
        thyTextWidth = (cast daItem : NumberPreferenceItem).lefthandText.getWidth();
        thyOffset = 0 + thyTextWidth - 75;
      }

      if (items.selectedItem == daItem)
      {
        thyOffset += 150;
      }
      else
      {
        thyOffset += 120;
      }

      daItem.x = thyOffset + funkin.ui.FullScreenScaleMode.gameNotchSize.x;
    });
  }

  /**
   * Creates a pref item that works with booleans
   * @param onChange Gets called every time the player changes the value; use this to apply the value
   * @param defaultValue The value that is loaded in when the pref item is created (usually your Preferences.settingVariable)
   */
  public function createPrefItemCheckbox(prefName:String, prefDesc:String, onChange:Dynamic, defaultValue:Bool, available:Bool = true):Void
  {
    var checkbox:CheckboxPreferenceItem = new CheckboxPreferenceItem(funkin.ui.FullScreenScaleMode.gameNotchSize.x, 120 * (items.length - 1 + 1),
      defaultValue == true, available);

    items.createItem(0, (120 * items.length) + 30, prefName, AtlasFont.BOLD, function()
    {
      var value = !checkbox.currentValue;
      callMod(onChange, [value]);
      checkbox.currentValue = value;
    }, false, available);

    preferenceItems.add(checkbox);
    preferenceDesc.push(prefDesc);
  }

  /**
   * Creates a pref item that works with general numbers
   * @param onChange Gets called every time the player changes the value; use this to apply the value
   * @param valueFormatter Will get called every time the game needs to display the float value; use this to change how the displayed value looks
   * @param defaultValue The value that is loaded in when the pref item is created (usually your Preferences.settingVariable)
   * @param min Minimum value (example: 0)
   * @param max Maximum value (example: 10)
   * @param step The value to increment/decrement by (default = 0.1)
   * @param precision Rounds decimals up to a `precision` amount of digits (ex: 4 -> 0.1234, 2 -> 0.12)
   */
  public function createPrefItemNumber(prefName:String, prefDesc:String, onChange:Dynamic, ?valueFormatter:Dynamic, defaultValue:Dynamic, min:Dynamic,
      max:Dynamic, ?step:Dynamic, ?precision:Dynamic):Void
  {
    var formatter:Float->String = null;
    if (valueFormatter != null) formatter = function(value:Float):String return Std.string(callMod(valueFormatter, [value]));
    var item = new NumberPreferenceItem(funkin.ui.FullScreenScaleMode.gameNotchSize.x, (120 * items.length) + 30, prefName, number(defaultValue, 0),
      number(min, 0), number(max, 10), number(step, 0.1), Std.int(number(precision, 0)), function(value:Float) callMod(onChange, [value]), formatter);
    items.addItem(prefName, item);
    preferenceItems.add(item.lefthandText);
    preferenceDesc.push(prefDesc);
  }

  /**
   * Creates a pref item that works with number percentages
   * @param onChange Gets called every time the player changes the value; use this to apply the value
   * @param defaultValue The value that is loaded in when the pref item is created (usually your Preferences.settingVariable)
   * @param min Minimum value (default = 0)
   * @param max Maximum value (default = 100)
   */
  public function createPrefItemPercentage(prefName:String, prefDesc:String, onChange:Dynamic, defaultValue:Dynamic, ?min:Dynamic, ?max:Dynamic):Void
  {
    var newCallback = function(value:Float)
    {
      callMod(onChange, [Std.int(value)]);
    };
    var formatter = function(value:Float)
    {
      return '${value}%';
    };
    var item = new NumberPreferenceItem(funkin.ui.FullScreenScaleMode.gameNotchSize.x, (120 * items.length) + 30, prefName, number(defaultValue, 100),
      number(min, 0), number(max, 100), 10, 0, newCallback, formatter);
    items.addItem(prefName, item);
    preferenceItems.add(item.lefthandText);
    preferenceDesc.push(prefDesc);
  }

  /**
   * Creates a pref item that works with enums
   * @param values Maps enum values to display strings _(ex: `NoteHitSoundType.PingPong => "Ping pong"`)_
   * @param onChange Gets called every time the player changes the value; use this to apply the value
   * @param defaultValue The value that is loaded in when the pref item is created (usually your Preferences.settingVariable)
   */
  public function createPrefItemEnum(prefName:String, prefDesc:String, values:Dynamic, onChange:Dynamic, defaultKey:Dynamic):Void
  {
    // (V-Slice's takes a map of what's shown => its value. Some mods give a plain list, which is both)
    var map:Map<String, Dynamic> = new Map();
    if (Std.isOfType(values, Array))
    {
      for (value in (values : Array<Dynamic>))
        map.set(Std.string(value), value);
    }
    else if (values != null)
    {
      var given:haxe.Constraints.IMap<Dynamic, Dynamic> = cast values;
      for (key in given.keys())
        map.set(Std.string(key), given.get(key));
    }

    var item = new EnumPreferenceItem<Dynamic>(funkin.ui.FullScreenScaleMode.gameNotchSize.x, (120 * items.length) + 30, prefName, map,
      Std.string(defaultKey), function(key:String, value:Dynamic) callMod(onChange, [key, value]));
    items.addItem(prefName, item);
    preferenceItems.add(item.lefthandText);
    preferenceDesc.push(prefDesc);
  }

  override function exit():Void
  {
    camFollow.setPosition(640, 30);
    menuCamera.snapToTarget();
    super.exit();
  }

  // A function of a mod's script, with what V-Slice gives it: a mistake in it is the script's, it doesn't close the game
  static function callMod(func:Dynamic, args:Array<Dynamic>):Dynamic
  {
    if (func == null || !Reflect.isFunction(func)) return null;
    try
    {
      return Reflect.callMethod(null, func, args);
    }
    catch (e:Dynamic)
    {
      trace('A setting of a mod could not be changed: $e');
    }
    return null;
  }

  static function number(value:Dynamic, fallback:Float):Float
  {
    if (value == null) return fallback;
    var parsed:Float = Std.parseFloat(Std.string(value));
    return Math.isNaN(parsed) ? fallback : parsed;
  }
}
