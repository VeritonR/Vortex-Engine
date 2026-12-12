package funkin.ui.options;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxObject;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.input.keyboard.FlxKey;
import funkin.graphics.FunkinCamera;
import funkin.ui.AtlasText;
import funkin.ui.AtlasText.AtlasFont;
import funkin.ui.MenuList.MenuTypedList;
import funkin.ui.TextMenuList;
import funkin.ui.TextMenuList.TextMenuItem;
import funkin.ui.Page;
import funkin.ui.Prompt;

/**
 * V-Slice's page of controls (`funkin.ui.options.ControlsMenu`), where mods put keys of their own (a key for a mechanic of theirs, with
 * a line, a header and a place on `controlGrid`, laid out below the last line: they bind and keep those keys themselves).
 *
 * Its own lines are the engine's keys that V-Slice has a control for (the notes, the menus, accept, back, pause, reset and the volume),
 * on the keyboard: changing them here changes them on the engine, like its own controls menu does. The rest of V-Slice's controls
 * (Freeplay's, the debug ones...) aren't keys of the engine, and the gamepad's are changed on the engine's controls menu.
 */
class ControlsMenu extends Page<OptionsState.OptionsMenuPageName>
{
  public static inline final COLUMNS = 2;

  public static final CONTROL_BASE_X = 50;
  public static final CONTROL_MARGIN_X = 700;
  public static final CONTROL_SPACING_X = 300;

  /**
   * The engine's keys on the page, in V-Slice's order: [V-Slice's control, the engine's key, the header it goes under].
   */
  static final CONTROLS:Array<Array<String>> = [
    ['NOTE_LEFT', 'note_left', 'NOTES'],
    ['NOTE_DOWN', 'note_down', 'NOTES'],
    ['NOTE_UP', 'note_up', 'NOTES'],
    ['NOTE_RIGHT', 'note_right', 'NOTES'],
    ['UI_LEFT', 'ui_left', 'UI'],
    ['UI_DOWN', 'ui_down', 'UI'],
    ['UI_UP', 'ui_up', 'UI'],
    ['UI_RIGHT', 'ui_right', 'UI'],
    ['ACCEPT', 'accept', 'UI'],
    ['BACK', 'back', 'UI'],
    ['PAUSE', 'pause', 'UI'],
    ['RESET', 'reset', 'UI'],
    ['VOLUME_UP', 'volume_up', 'VOLUME'],
    ['VOLUME_DOWN', 'volume_down', 'VOLUME'],
    ['VOLUME_MUTE', 'volume_mute', 'VOLUME']
  ];

  /**
   * Keys that can't share a key with each other, like on V-Slice (taking one's key gives it the other's), so the menus can still be used.
   */
  static final GROUPS:Array<Array<String>> = [
    ['note_left', 'note_down', 'note_up', 'note_right'],
    ['ui_left', 'ui_down', 'ui_up', 'ui_right', 'accept', 'back'],
    ['volume_up', 'volume_down', 'volume_mute']
  ];

  public var controlGrid:MenuTypedList<InputItem>;
  public var menuCamera:FlxCamera;
  public var prompt:Prompt;
  public var popup:Prompt;
  public var camFollow:FlxObject;
  public var labels:FlxTypedGroup<AtlasText>;
  public var headers:FlxTypedGroup<AtlasText>;

  var actionPrevented:Bool = false;
  var keyUsedToEnterPrompt:Null<Int> = null;

  public function new()
  {
    super();

    menuCamera = new FunkinCamera('controlsMenu');
    FlxG.cameras.add(menuCamera, false);
    menuCamera.bgColor = 0x0;
    camera = menuCamera;

    labels = new FlxTypedGroup<AtlasText>();
    headers = new FlxTypedGroup<AtlasText>();
    controlGrid = new MenuTypedList(Columns(COLUMNS), Vertical);

    // (in V-Slice's order: scripts find the headers as the second thing on the page, `members[1]`)
    add(labels);
    add(headers);
    add(controlGrid);

    var y = 30;
    var spacer = 70;
    var currentHeader:String = null;
    for (entry in CONTROLS)
    {
      if (entry[2] != currentHeader)
      {
        currentHeader = entry[2];
        headers.add(new AtlasText(0, y, currentHeader, AtlasFont.BOLD)).screenCenter(X);
        y += spacer;
      }

      var name:String = entry[0];
      var cut:Int = name.indexOf('_');
      if (name.startsWith('NOTE_') || name.startsWith('UI_') || name.startsWith('VOLUME_')) name = name.substr(cut + 1);

      var label = labels.add(new AtlasText(Math.max(funkin.ui.FullScreenScaleMode.gameNotchSize.x, CONTROL_BASE_X), y, name.replace('_', ' '), AtlasFont.BOLD));
      label.alpha = 0.6;
      for (i in 0...COLUMNS)
        controlGrid.addItem(entry[1] + '_' + i, new InputItem(label.x + CONTROL_MARGIN_X + i * CONTROL_SPACING_X, y, Keys, funkin.input.Controls.Control.createByName(entry[0]), i, onSelect));

      y += spacer;
    }

    camFollow = new FlxObject(FlxG.width / 2, 0, 70, 70);
    camFollow.y = controlGrid.selectedItem.y;

    menuCamera.follow(camFollow, null, 0.06);
    var margin = 100;
    menuCamera.deadzone.set(0, margin, menuCamera.width, menuCamera.height - margin * 2);
    menuCamera.minScrollY = 0;
    controlGrid.onChange.add(function(selected)
    {
      camFollow.y = selected.y;

      labels.forEach((label) -> label.alpha = 0.6);
      var label = labels.members[Std.int(controlGrid.selectedIndex / COLUMNS)];
      if (label != null) label.alpha = 1.0;
    });

    prompt = new Prompt("\nPress any key to rebind\n\n\nBackspace to unbind\n    Escape to cancel", None);
    prompt.create();
    prompt.createBgFromMargin(100, 0xFFfafd6d);
    if (prompt.back != null) prompt.back.scrollFactor.set(0, 0);
    prompt.exists = false;
    add(prompt);

    popup = new Prompt("\nYou cannot unbind\nthat key!\n\n\nEscape to exit", None);
    popup.create();
    popup.createBgFromMargin(100, 0xFFfafd6d);
    if (popup.back != null) popup.back.scrollFactor.set(0, 0);
    popup.exists = false;
    add(popup);
  }

  function onSelect():Void
  {
    if (!FlxG.keys.enabled) return;
    keyUsedToEnterPrompt = FlxG.keys.firstJustPressed();

    controlGrid.enabled = false;
    canExit = false;
    prompt.exists = true;
  }

  override function update(elapsed:Float):Void
  {
    super.update(elapsed);

    if (backend.TouchControls.justPressed('back'))
    {
      if (popup.exists) closePopup();
      else if (prompt.exists) closePrompt();
    }

    if (prompt.exists)
    {
      var key = FlxG.keys.firstJustReleased();
      if (key != FlxKey.NONE && key != keyUsedToEnterPrompt)
      {
        if (key == FlxKey.ESCAPE) closePrompt();
        else if (key == FlxKey.BACKSPACE)
        {
          onInputSelect(FlxKey.NONE);
          closePrompt();
        }
        else
        {
          onInputSelect(key);
          closePrompt();
        }
      }
    }

    if (actionPrevented && !popup.exists)
    {
      canExit = false;
      popup.exists = true;
    }

    if (popup.exists && FlxG.keys.firstJustReleased() == FlxKey.ESCAPE) closePopup();

    var keyJustReleased:Int = FlxG.keys.firstJustReleased();
    if (keyJustReleased != FlxKey.NONE && keyJustReleased == keyUsedToEnterPrompt) keyUsedToEnterPrompt = null;
  }

  function onInputSelect(input:Int):Void
  {
    // (the lines of mods' own keys are theirs to bind)
    var index:Int = controlGrid.selectedIndex;
    var item:InputItem = inputAt(index);
    if (item == null || item.bind == null) return;

    var leftItem:InputItem = (index % COLUMNS == 1) ? inputAt(index - 1) : null;
    var rightItem:InputItem = (index % COLUMNS == 0) ? inputAt(index + 1) : null;

    // the keys of the menus can't be left with none (nothing could be used to leave)
    if (input == FlxKey.NONE && index % COLUMNS == 0 && rightItem != null && rightItem.input == FlxKey.NONE && groupOf(item.bind) == GROUPS[1])
      actionPrevented = true;
    if (actionPrevented) return;

    if (input != FlxKey.NONE)
    {
      var column0 = Math.floor(index / COLUMNS) * COLUMNS;
      for (i in 0...COLUMNS)
      {
        var same:InputItem = inputAt(column0 + i);
        if (same != null && same.input == input) return;
      }

      // another key of the same group with that key gets this one's
      var group = groupOf(item.bind);
      if (group != null)
        for (i in 0...controlGrid.length)
        {
          var other:InputItem = inputAt(i);
          if (other != null && other != item && other.bind != null && other.bind != item.bind && group.contains(other.bind) && other.input == input)
            other.setInput(item.input);
        }
    }

    item.setInput(input);

    // (a line with only its second key has it moved to the first)
    if (leftItem != null && input != FlxKey.NONE && leftItem.input == FlxKey.NONE)
    {
      leftItem.setInput(item.input);
      item.setInput(FlxKey.NONE);
    }
    else if (rightItem != null && input == FlxKey.NONE && rightItem.input != FlxKey.NONE)
    {
      item.setInput(rightItem.input);
      rightItem.setInput(FlxKey.NONE);
    }

    ClientPrefs.saveSettings();
    ClientPrefs.reloadVolumeKeys();
  }

  // A key of the engine on the grid (the lines mods add are their own kind of item)
  function inputAt(index:Int):InputItem
  {
    if (index < 0 || index >= controlGrid.length) return null;
    var item:Dynamic = controlGrid.members[index];
    return Std.isOfType(item, InputItem) ? cast item : null;
  }

  static function groupOf(bind:String):Array<String>
  {
    for (group in GROUPS)
      if (group.contains(bind)) return group;
    return null;
  }

  function closePrompt()
  {
    prompt.exists = false;
    controlGrid.enabled = true;
    canExit = true;
  }

  function closePopup()
  {
    popup.exists = false;
    actionPrevented = false;
    canExit = true;
  }

  override function destroy()
  {
    super.destroy();
    if (FlxG.cameras.list.contains(menuCamera)) FlxG.cameras.remove(menuCamera);
  }

  override function set_enabled(value:Bool)
  {
    controlGrid.enabled = value;
    return super.set_enabled(value);
  }
}
