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

#define attributeCaptionColor 34
#define attributeTextColor 35
#define attributeBorderColor 36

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