package funkin.ui.options;

import flixel.FlxG;
import flixel.FlxObject;
import flixel.FlxSprite;
import funkin.ui.Page.PageName;
import funkin.ui.TextMenuList;
import funkin.ui.TextMenuList.TextMenuItem;

/**
 * V-Slice's options menu (`funkin.ui.options.OptionsState`), which V-Slice mods change: their settings on its "preferences" page,
 * pages of their own, lines of their own on the list of pages, keys of their own on the "controls" page.
 *
 * The engine's own settings are on its own options menu: this one is opened from there ("Mods" tab, "Open Mod Configs"), and has what
 * the mods put on it. Their modules run on it like on V-Slice (it's one of `MusicBeatState.runsMenuScripts()`), so their pages work the
 * way they do there, the ones that do things while the menu is open too (a key of a mod's own to press, a preview of its own).
 */
class OptionsState extends MusicBeatState
{
  /**
   * Instance of the OptionsState
   */
  public static var instance:OptionsState;

  public var optionsCodex:Codex<OptionsMenuPageName>;

  /**
   * V-Slice's music of its page of the delay, which isn't here (the engine's options have that): null.
   */
  public var drumsBG:Dynamic = null;

  public static var rememberedSelectedIndex:Int = 0;

  // (set by `openModConfigs()`: anything else that opens this is a mod's menu asking for V-Slice's options, see `create()`)
  static var openingConfigs:Bool = false;

  /**
   * Opens it, from the engine's options. Leaving it goes back to them.
   */
  public static function openModConfigs():Void
  {
    MusicBeatState.switchState(modConfigs());
  }

  /**
   * The menu, to be opened (see `openModConfigs()`).
   */
  public static function modConfigs():OptionsState
  {
    openingConfigs = true;
    return new OptionsState();
  }

  override function create():Void
  {
    // A mod's own menu opening V-Slice's options (`FlxG.switchState(() -> new OptionsState())`, a custom main menu) gets the engine's:
    // all of the settings are there, and these ones on its "Mods" tab
    if (!openingConfigs)
    {
      // (it's only on its way to the engine's: the mods' modules aren't told about it, it has no pages for them)
      #if HSCRIPT_ALLOWED _menuScripts = -1; #end
      super.create();
      MusicBeatState.switchState(new options.OptionsState());
      return;
    }
    openingConfigs = false;
    instance = this;

    // (the engine's camera first: making it later puts the cameras back to only that one, and the pages make their own)
    initPsychCamera();

    persistentUpdate = true;

    var menuBG = new FlxSprite().loadGraphic(backend.Paths.image('menuBG'));
    menuBG.shader = new funkin.graphics.shaders.HSVShader(-0.6, 0.9, 3.6);
    menuBG.setGraphicSize(Std.int(FlxG.width * 1.1));
    menuBG.updateHitbox();
    menuBG.screenCenter();
    menuBG.scrollFactor.set(0, 0);
    menuBG.antialiasing = ClientPrefs.data.antialiasing;
    add(menuBG);

    optionsCodex = new Codex<OptionsMenuPageName>(Options);
    add(optionsCodex);

    var options:OptionsMenu = optionsCodex.addPage(Options, new OptionsMenu());
    var preferences:PreferencesMenu = optionsCodex.addPage(Preferences, new PreferencesMenu());
    var controls:ControlsMenu = optionsCodex.addPage(Controls, new ControlsMenu());

    options.addExitItem();
    options.onExit.add(exitToEngineOptions);
    controls.onExit.add(optionsCodex.switchPage.bind(Options));
    preferences.onExit.add(optionsCodex.switchPage.bind(Options));

    super.create();
  }

  function exitToEngineOptions():Void
  {
    optionsCodex.currentPage.enabled = false;
    MusicBeatState.switchState(new options.OptionsState());
  }

  override function destroy():Void
  {
    if (instance == this) instance = null;
    super.destroy();
  }
}

/**
 * Our default Page when we enter the OptionsState, a bit of the root: the list of pages. Mods put lines of their own on it
 * (`createItem('MY MOD', () -> codex.switchPage('mine'))`).
 */
class OptionsMenu extends Page<OptionsMenuPageName>
{
  public var items:TextMenuList;

  /**
   * Camera focus point
   */
  public var camFocusPoint:FlxObject;

  final CAMERA_MARGIN:Int = 150;

  public function new()
  {
    super();
    add(items = new TextMenuList());

    createItem('PREFERENCES', function() codex.switchPage(Preferences));
    // Keep the page registered for scripts that add bindings, even when the keyboard shortcut is hidden.
    if (!backend.TouchControls.mobileMenus()) createItem('CONTROLS', function() codex.switchPage(Controls));
    // (V-Slice's, which opens the engine's screen to measure the offsets: mods put their own items before it, by its name. Without it they
    // went after "EXIT")
    createItem('LAG ADJUSTMENT', function() MusicBeatState.switchState(new options.NoteOffsetState()));

    // Create an object for the camera to track.
    camFocusPoint = new FlxObject(0, 0, 140, 70);
    add(camFocusPoint);

    // Follow the camera focus as we scroll.
    FlxG.camera.follow(camFocusPoint, null, 0.085);
    FlxG.camera.deadzone.set(0, CAMERA_MARGIN / 2, FlxG.camera.width, FlxG.camera.height - CAMERA_MARGIN + 40);
    FlxG.camera.minScrollY = -CAMERA_MARGIN / 2;

    // Move the camera when the menu is scrolled.
    items.onChange.add(onMenuChange);

    onMenuChange(items.members[0]);

    if (OptionsState.rememberedSelectedIndex < items.length) items.selectItem(OptionsState.rememberedSelectedIndex);
  }

  /**
   * The item that opens the save data's options (V-Slice's): their page, or the only one of them if there's just one.
   */
  public function addSaveDataOptionsItem(saveDataMenu:SaveDataMenu):Void
  {
    // no need to show an entire new menu for just one option
    if (saveDataMenu.hasMultipleOptions())
    {
      createItem('SAVE DATA OPTIONS', function()
      {
        codex.switchPage(SaveData);
      });
    }
    else
    {
      createItem('CLEAR SAVE DATA', saveDataMenu.openSaveDataPrompt);
    }
  }

  public function addExitItem():Void
  {
    createItem('EXIT', exit);
  }

  function onMenuChange(selected:TextMenuItem):Void
  {
    if (selected != null) camFocusPoint.y = selected.y;
  }

  public function createItem(name:String, callback:Void->Void, fireInstantly = false):TextMenuItem
  {
    var item = items.createItem(0, 100 + items.length * 100, name, 'bold', callback);
    item.fireInstantly = fireInstantly;
    item.screenCenter(X);
    return item;
  }

  override function update(elapsed:Float):Void
  {
    if ((FlxG.sound.music?.volume ?? 1.0) < 0.8)
    {
      FlxG.sound.music.volume += 0.5 * elapsed;
    }
    super.update(elapsed);
  }

  override function set_enabled(value:Bool):Bool
  {
    items.enabled = value;
    return super.set_enabled(value);
  }

  /**
   * True if this page has multiple options, excluding the exit option.
   * If false, there's no reason to ever show this page.
   */
  public function hasMultipleOptions():Bool
  {
    return items.length > 2;
  }

  override function exit():Void
  {
    OptionsState.rememberedSelectedIndex = items.selectedIndex;
    super.exit();
  }
}

enum abstract OptionsMenuPageName(String) to PageName from String
{
  public var Options = 'options';
  public var Controls = 'controls';
  public var Colors = 'colors';
  public var Mods = 'mods';
  public var Preferences = 'preferences';
  public var Offsets = 'offsets';
  public var SaveData = 'saveData';
}
