package backend;

#if (cpp && windows)
import lime.app.Application;
import lime.system.System;

/**
 * The game keeps going while its window is moved or resized by the mouse.
 *
 * Windows does that in a loop of its own, inside of the call that gives the program its messages: until the button is let go, the game
 * gets no turn. The music went on over a still picture, and the part the window grew by stayed black. That loop does hand out messages,
 * though: one of ours at the pace of the FPS limit (only while it lasts) and the window's changes of size are where the game's frames
 * are run from.
 */
@:keep
@:cppFileCode('
#include <windows.h>

#define VORTEX_DRAG_MESSAGE (WM_APP + 0x2652)
// (what Windows always gets between two frames, in seconds: a message goes before the mouse, and a slow computer that spent all of its
// time on the game would leave the window behind the mouse)
#define VORTEX_DRAG_GAP 0.0015

static WNDPROC vortexDragBefore = NULL;
static HWND vortexDragWindow = NULL;
static volatile bool vortexDragging = false;
static bool vortexDragInFrame = false;
static volatile double vortexDragNext = 0;
static double vortexDragPeriod = 1.0 / 60;
static HANDLE vortexDragGo = NULL;
static HANDLE vortexDragDone = NULL;

static double vortexDragNow() {
	static LARGE_INTEGER frequency = {};
	LARGE_INTEGER now;
	if (frequency.QuadPart == 0) QueryPerformanceFrequency(&frequency);
	QueryPerformanceCounter(&now);
	return (double)now.QuadPart / (double)frequency.QuadPart;
}

static void vortexDragFrame() {
	// (a frame can itself change the window, or open something of Windows with a loop of its own)
	double start = vortexDragNow();
	if (!vortexDragging || vortexDragInFrame || start < vortexDragNext) return;
	vortexDragInFrame = true;
	// (Lime waits for messages with the thread marked as one the garbage collector needs not wait for)
	bool wasFree = hx::TryExitGCFreeZone();
	::backend::WindowDrag_obj::frame();
	if (wasFree) hx::EnterGCFreeZone();
	double next = (start - vortexDragNext < vortexDragPeriod ? vortexDragNext : start) + vortexDragPeriod;
	double soonest = vortexDragNow() + VORTEX_DRAG_GAP;
	vortexDragNext = next > soonest ? next : soonest;
	vortexDragInFrame = false;
}

// Asks for each frame when its time comes. Windows\' own timers only go off some 64 times a second. It sleeps while nothing is dragged
static DWORD WINAPI vortexDragClock(LPVOID) {
	// (2: a precise one, of Windows 10 1803 and newer)
	HANDLE timer = CreateWaitableTimerExW(NULL, NULL, 2, TIMER_ALL_ACCESS);
	if (timer == NULL) timer = CreateWaitableTimerExW(NULL, NULL, 0, TIMER_ALL_ACCESS);
	for (;;) {
		WaitForSingleObject(vortexDragGo, INFINITE);
		double left = vortexDragNext - vortexDragNow();
		if (left > 0) {
			LARGE_INTEGER due;
			due.QuadPart = -(LONGLONG)(left * 10000000) - 1;
			if (timer != NULL && SetWaitableTimer(timer, &due, 0, NULL, NULL, FALSE)) WaitForSingleObject(timer, 200);
			else Sleep(1);
			// (a change of size can have had its frame meanwhile)
			if (vortexDragNow() < vortexDragNext) continue;
		}
		if (!vortexDragging) continue;
		if (PostMessageW(vortexDragWindow, VORTEX_DRAG_MESSAGE, 0, 0)) WaitForSingleObject(vortexDragDone, 1000);
		else Sleep(10);
	}
}

static void vortexDragStart() {
	if (vortexDragGo == NULL) {
		vortexDragGo = CreateEventW(NULL, TRUE, FALSE, NULL);
		vortexDragDone = CreateEventW(NULL, FALSE, FALSE, NULL);
		HANDLE clock = CreateThread(NULL, 0, vortexDragClock, NULL, 0, NULL);
		if (clock != NULL) CloseHandle(clock);
	}
	vortexDragNext = 0;
	vortexDragging = true;
	SetEvent(vortexDragGo);
}

static LRESULT CALLBACK vortexDragProc(HWND window, UINT message, WPARAM wParam, LPARAM lParam) {
	switch (message) {
		case WM_ENTERSIZEMOVE:
		case WM_ENTERMENULOOP:
			vortexDragStart();
			break;
		case WM_EXITSIZEMOVE:
		case WM_EXITMENULOOP:
			vortexDragging = false;
			if (vortexDragGo != NULL) ResetEvent(vortexDragGo);
			break;
		case VORTEX_DRAG_MESSAGE:
			vortexDragFrame();
			SetEvent(vortexDragDone);
			return 0;
	}
	LRESULT result = CallWindowProcW(vortexDragBefore, window, message, wParam, lParam);
	if (vortexDragging && (message == WM_SIZE || message == WM_MOVE)) vortexDragFrame();
	return result;
}

static BOOL CALLBACK vortexDragFind(HWND window, LPARAM found) {
	DWORD process = 0;
	GetWindowThreadProcessId(window, &process);
	// (by its class, SDL\'s: other windows of the program, not the game\'s, can come first)
	if (process != GetCurrentProcessId() || GetWindow(window, GW_OWNER) != NULL) return TRUE;
	char name[16] = {};
	if (GetClassNameA(window, name, sizeof(name)) == 0 || strcmp(name, "SDL_app") != 0) return TRUE;
	*(HWND*)found = window;
	return FALSE;
}

static bool vortexDragInstall() {
	if (vortexDragWindow != NULL) return true;
	HWND window = NULL;
	EnumWindows(vortexDragFind, (LPARAM)&window);
	if (window == NULL || GetWindowThreadProcessId(window, NULL) != GetCurrentThreadId()) return false;
	vortexDragWindow = window;
	vortexDragBefore = (WNDPROC)SetWindowLongPtrW(window, GWLP_WNDPROC, (LONG_PTR)vortexDragProc);
	return vortexDragBefore != NULL;
}

// The test tool: the window moved or resized by the arrow keys, which goes through the same loop as the mouse
static DWORD WINAPI vortexDragKeys(LPVOID length) {
	DWORD end = GetTickCount() + (DWORD)(size_t)length;
	int step = 0;
	Sleep(200);
	while (GetTickCount() < end) {
		PostMessageW(vortexDragWindow, WM_KEYDOWN, (step++ / 20) % 2 == 0 ? VK_RIGHT : VK_LEFT, 0);
		Sleep(16);
	}
	PostMessageW(vortexDragWindow, WM_KEYDOWN, VK_RETURN, 0);
	return 0;
}

static void vortexDragTest(bool size, int length) {
	if (vortexDragWindow == NULL) return;
	PostMessageW(vortexDragWindow, WM_SYSCOMMAND, size ? SC_SIZE : SC_MOVE, 0);
	CloseHandle(CreateThread(NULL, 0, vortexDragKeys, (LPVOID)(size_t)length, 0, NULL));
}
')
class WindowDrag
{
	/** Frames the game had while its window was dragged, for the test tool. */
	public static var frames(default, null):Int = 0;

	static var lastFrame:Int = 0;
	static var failed:Bool = false;

	public static function install():Void
	{
		// (the window can still be hidden while the game starts)
		var app = Application.current;
		if(app == null) return;
		function look(_:Int):Void
			if((untyped __cpp__('vortexDragInstall()') : Bool)) app.onUpdate.remove(look);
		app.onUpdate.add(look);
	}

	/** What Lime does on each turn: the window's new size, the game's update and its drawing. */
	static function frame():Void
	{
		var app = Application.current;
		if(failed || app == null || app.window == null) return;

		try
		{
			@:privateAccess
			{
				var window = app.window;
				var width:Int = 0;
				var height:Int = 0;
				untyped __cpp__('RECT area; if (GetClientRect(vortexDragWindow, &area)) { {0} = area.right; {1} = area.bottom; }', width, height);
				if(width > 0 && height > 0 && (width != window.__width || height != window.__height))
				{
					window.__width = width;
					window.__height = height;
					window.onResize.dispatch(width, height);
				}

				// (the FPS limit, up to 250 a second)
				var limit:Float = window.frameRate;
				var period:Float = (limit > 0 && limit < 250) ? 1 / limit : 1 / 250;
				untyped __cpp__('vortexDragPeriod = {0}', period);

				var now:Int = System.getTimer();
				var loop = app.__backend;
				loop.applicationEventInfo.type = cast 0; //(UPDATE)
				loop.applicationEventInfo.deltaTime = Std.int(Math.min(now - lastFrame, 100));
				lastFrame = now;
				loop.handleApplicationEvent();
				loop.renderEventInfo.type = cast 0; //(RENDER)
				loop.handleRenderEvent();
			}
			frames++;
		}
		catch(e:haxe.Exception)
		{
			// (an error can't go through Windows' code, which is what called this: it's given once the game has its own turn again)
			failed = true;
			function again(_:Int):Void
			{
				failed = false;
				app.onUpdate.remove(again);
				throw e;
			}
			app.onUpdate.add(again);
		}
	}

	/** The test tool's: moves or resizes the window by itself for that long. */
	public static function test(size:Bool, seconds:Float):Void
		untyped __cpp__('vortexDragTest({0}, {1})', size, Std.int(seconds * 1000));
}
#end
