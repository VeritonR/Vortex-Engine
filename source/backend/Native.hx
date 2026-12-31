package backend;

import lime.app.Application;
import lime.system.Display;
import lime.system.System;

import flixel.util.FlxColor;

#if (cpp && windows)
@:buildXml('
<target id="haxe">
	<lib name="dwmapi.lib" if="windows"/>
	<lib name="gdi32.lib" if="windows"/>
</target>
')
@:cppFileCode('
#include <windows.h>
#include <dwmapi.h>
#include <winuser.h>
#include <wingdi.h>

#define attributeDarkMode 20
#define attributeDarkModeFallback 19

#define attributeBorderColor 34
#define attributeCaptionColor 35
#define attributeTextColor 36

struct HandleData {
	DWORD pid = 0;
	HWND handle = 0;
};

BOOL CALLBACK findByPID(HWND handle, LPARAM lParam) {
	DWORD targetPID = ((HandleData*)lParam)->pid;
	DWORD curPID = 0;

	GetWindowThreadProcessId(handle, &curPID);
	if (targetPID != curPID || GetWindow(handle, GW_OWNER) != (HWND)0 || !IsWindowVisible(handle)) {
		return TRUE;
	}
	// (Windows can put one of its own in the program, the keyboard language\'s, before the game\'s: SDL\'s is the one)
	char name[16] = {};
	if (GetClassNameA(handle, name, sizeof(name)) == 0 || strcmp(name, "SDL_app") != 0) {
		return TRUE;
	}

	((HandleData*)lParam)->handle = handle;
	return FALSE;
}

HWND curHandle = 0;
void getHandle() {
	if (curHandle == (HWND)0) {
		HandleData data;
		data.pid = GetCurrentProcessId();
		EnumWindows(findByPID, (LPARAM)&data);
		curHandle = data.handle;
	}
}

// The title bar: light or dark, and on Windows 11 its color, its text\'s and the edge\'s (0x00BBGGRR, or -1 for the usual ones)
static bool vortexColorWindow(bool dark, int caption, int text) {
	getHandle();
	if (curHandle == (HWND)0) return false;

	BOOL darkMode = dark ? TRUE : FALSE;
	bool done = SUCCEEDED(DwmSetWindowAttribute(curHandle, attributeDarkMode, &darkMode, sizeof(darkMode)))
		|| SUCCEEDED(DwmSetWindowAttribute(curHandle, attributeDarkModeFallback, &darkMode, sizeof(darkMode)));

	COLORREF captionColor = (COLORREF)caption;
	COLORREF textColor = (COLORREF)text;
	if (SUCCEEDED(DwmSetWindowAttribute(curHandle, attributeCaptionColor, &captionColor, sizeof(captionColor)))) {
		DwmSetWindowAttribute(curHandle, attributeTextColor, &textColor, sizeof(textColor));
		DwmSetWindowAttribute(curHandle, attributeBorderColor, &captionColor, sizeof(captionColor));
		return true;
	}

	// (Windows 10 only draws the bar again when the window is used or left)
	if (done) {
		BOOL active = (GetForegroundWindow() == curHandle);
		SendMessage(curHandle, WM_NCACTIVATE, !active, 0);
		SendMessage(curHandle, WM_NCACTIVATE, active, 0);
	}
	return done;
}

// (colors came with Windows 11, build 22000. GetVersionEx tells programs an older version than the real one)
static bool vortexTakesColors() {
	typedef LONG (WINAPI *VersionOf)(OSVERSIONINFOW*);
	HMODULE system = GetModuleHandleA("ntdll.dll");
	VersionOf versionOf = system ? (VersionOf)GetProcAddress(system, "RtlGetVersion") : NULL;
	OSVERSIONINFOW version = {};
	version.dwOSVersionInfoSize = sizeof(version);
	return versionOf && versionOf(&version) == 0 && version.dwBuildNumber >= 22000;
}

')
#end
class Native
{
	public static function __init__():Void
	{
		registerDPIAware();
	}

	public static function registerDPIAware():Void
	{
		#if (cpp && windows)
		// DPI Scaling fix for windows 
		// this shouldn't be needed for other systems
		// Credit to YoshiCrafter29 for finding this function
		untyped __cpp__('
			SetProcessDPIAware();	
			#ifdef DPI_AWARENESS_CONTEXT
			SetProcessDpiAwarenessContext(
				#ifdef DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
				DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
				#else
				DPI_AWARENESS_CONTEXT_SYSTEM_AWARE
				#endif
			);
			#endif
		');
		#end
	}

	/**
	 * Keeps the game seen by Windows' screenshots (Print Screen, Win+Shift+S, the Snipping Tool, recorders that capture the screen)
	 * when it's fullscreen. Fullscreen is a window exactly the size of the monitor, and the graphics card then puts what the game draws
	 * on the screen by itself, past Windows' compositor: screenshots get the compositor's old picture of the window instead (black,
	 * or the game as it was in a window before going fullscreen, small in a corner). The window is made a pixel taller above and
	 * under the monitor, which keeps it going through the compositor; the game is drawn 1 pixel down in it, right on the monitor.
	 * Checked on every frame: when Windows or the game puts the window back to the monitor's size, it's done again.
	 */
	public static function keepFullscreenCapturable():Void
	{
		#if (cpp && windows)
		var window = Application.current.window;
		if(window == null || !window.fullscreen || window.minimized || window.display == null)
		{
			fullscreenTries = 0;
			return;
		}
		var bounds = window.display.bounds;
		if(window.width != Std.int(bounds.width) || window.height != Std.int(bounds.height)) return;

		// (a few times at most each time it goes fullscreen: if something keeps putting it back, it's left alone)
		if(fullscreenTries >= 3) return;
		fullscreenTries++;

		var x:Int = Std.int(bounds.x);
		var y:Int = Std.int(bounds.y) - 1;
		var width:Int = Std.int(bounds.width);
		var height:Int = Std.int(bounds.height) + 2;
		untyped __cpp__('
			getHandle();
			if (curHandle != (HWND)0) SetWindowPos(curHandle, NULL, {0}, {1}, {2}, {3}, SWP_NOZORDER | SWP_NOOWNERZORDER | SWP_NOACTIVATE)
		', x, y, width, height);
		#end
	}

	static var fullscreenTries:Int = 0;

	// Going fullscreen from a maximized window can queue a restore event.
	// Lime 8.3.2 cleared __fullscreen on that event even though the native
	// window was still fullscreen. Correct the flag before OpenFL reads it.
	public static function syncFullscreenOnRestore():Void
	{
		#if (cpp && windows)
		var window = Application.current.window;
		if(window == null) return;
		function syncMode():Void
		{
			if(!FlxG.fullscreen || window.fullscreen || window.borderless || window.minimized) return;
			// Lime updates the client area synchronously when switching modes.
			// A real exit restores the window's client area, excluding its title bar.
			var display = window.display;
			if(display == null) return;
			var bounds = display.bounds;
			if(window.width == bounds.width && window.height == bounds.height && window.x == bounds.x && window.y == bounds.y)
				@:privateAccess window.__fullscreen = true;
		}
		window.onRestore.add(syncMode, false, 100);
		window.onMaximize.add(syncMode, false, 100);
		#end
	}

	/** Colors the window's title bar and edge. Without colors, they're the usual ones, light or dark. False if it couldn't be done. */
	public static function colorWindow(dark:Bool, ?caption:FlxColor, ?text:FlxColor):Bool
	{
		#if (cpp && windows)
		var captionColor:Int = (caption != null) ? (caption.blue << 16) | (caption.green << 8) | caption.red : -1;
		var textColor:Int = (text != null) ? (text.blue << 16) | (text.green << 8) | text.red : -1;
		return untyped __cpp__('vortexColorWindow({0}, {1}, {2})', dark, captionColor, textColor);
		#else
		return false;
		#end
	}

	/** If the title bar can have any color (Windows 11), not only be light or dark. */
	public static function windowTakesColors():Bool
	{
		#if (cpp && windows)
		return untyped __cpp__('vortexTakesColors()');
		#else
		return false;
		#end
	}

	private static var fixedScaling:Bool = false;
	public static function fixScaling():Void
	{
		if (fixedScaling) return;
		fixedScaling = true;

		#if (cpp && windows)
		final display:Null<Display> = System.getDisplay(0);
		if (display != null)
		{
			final dpiScale:Float = display.dpi / 96;
			@:privateAccess Application.current.window.width = Std.int(Main.game.width * dpiScale);
			@:privateAccess Application.current.window.height = Std.int(Main.game.height * dpiScale);

			Application.current.window.x = Std.int((Application.current.window.display.bounds.width - Application.current.window.width) / 2);
			Application.current.window.y = Std.int((Application.current.window.display.bounds.height - Application.current.window.height) / 2);
		}

		untyped __cpp__('
			getHandle();
			if (curHandle != (HWND)0) {
				HDC curHDC = GetDC(curHandle);
				RECT curRect;
				GetClientRect(curHandle, &curRect);
				FillRect(curHDC, &curRect, (HBRUSH)GetStockObject(BLACK_BRUSH));
				ReleaseDC(curHandle, curHDC);
			}
		');
		#end
	}
}

/**
 * Closes the game.
 *
 * On a phone, closing it from the game's own thread (`Sys.exit()`) runs the program's cleanup while Android's threads (the sound's,
 * the videos') are still using the same memory: it's freed twice, and Android says the game crashed ("app stopped"). There, the
 * process is ended by Android itself instead, once everything that listens to the game's exit (the saves) was told.
 */
class AppExit
{
	/**
	 * @param code     The exit code (0: closed by the player).
	 * @param tellApp  Tell the game's exit to whoever listens to it, the saves (false for the test tool, whose runs aren't saved,
	 *                 and after a crash, when what's in memory can't be trusted).
	 */
	public static function exit(code:Int = 0, tellApp:Bool = true):Void
	{
		#if android
		if(tellApp)
		{
			try
			{
				var app = lime.app.Application.current;
				if(app != null) app.onExit.dispatch(code);
			}
			catch(e:Dynamic) {}
		}
		try
		{
			var myPid:Dynamic = lime.system.JNI.createStaticMethod('android/os/Process', 'myPid', '()I');
			var killProcess:Dynamic = lime.system.JNI.createStaticMethod('android/os/Process', 'killProcess', '(I)V');
			killProcess(myPid());
		}
		catch(e:Dynamic)
		{
			trace('Could not end the process through Android: $e');
		}
		Sys.exit(code); //(only if that didn't work)
		#elseif sys
		if(tellApp) lime.system.System.exit(code); //(tells the game's exit, then closes it)
		else Sys.exit(code);
		#end
	}
}

/**
 * Gives the focus back to the game's window when it loses it right after its size changed.
 *
 * Mods' scripts change the window for a song (V-Slice ones take it out of fullscreen and give it another size), and Windows can take
 * the focus away from it while that happens: the game was left without the keys until it was clicked on again.
 */
class WindowFocus
{
	// (how close together the two have to be for one to be what caused the other, in seconds)
	static inline var TIME:Float = 0.5;

	static var installed:Bool = false;
	static var focused:Bool = true;
	static var resizedAt:Float = -1;
	static var lostAt:Float = -1;

	public static function install():Void
	{
		if(installed || Application.current == null || Application.current.window == null) return;
		installed = true;

		var window = Application.current.window;
		window.onFocusIn.add(function() focused = true);
		window.onFocusOut.add(function()
		{
			focused = false;
			lostAt = haxe.Timer.stamp();
			if(lostAt - resizedAt < TIME) giveBack();
		});
		window.onResize.add(function(_, _)
		{
			resizedAt = haxe.Timer.stamp();
			if(!focused && resizedAt - lostAt < TIME) giveBack();
		});
	}

	static function giveBack():Void
	{
		// (not on the game's test runs: their windows are kept out of the way on purpose)
		if(DirectPlay.testRun) return;

		var window = Application.current.window;
		if(window == null || window.minimized) return;
		haxe.Timer.delay(function() if(!focused) window.focus(), 50);
	}
}

#if (cpp && (windows || android || linux || mac))
@:build(backend.macro.NativeCode.include(['backend/native/script_directory.cpp']))
#end
class ScriptDirectory
{
	/** Script candidates and subfolders, in the same order as readDirectory. */
	public static function entries(prefix:String):Array<String>
	{
		#if (cpp && (windows || android || linux || mac))
		var entries:Array<String> = untyped __cpp__('vortex_scripts::list({0})', prefix);
		if(entries != null) return entries;
		#end
		#if sys
		if(sys.FileSystem.exists(prefix) && sys.FileSystem.isDirectory(prefix))
			return [for(file in sys.FileSystem.readDirectory(prefix))
				sys.FileSystem.isDirectory(prefix + file) ? file + '/' : file];
		#end
		return [];
	}
}
