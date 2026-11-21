package debug;

/**
 * How much of the computer the game itself is using (other programs don't count), for the Detailed FPS Counter.
 *
 * CPU comes from the time the system says the game's threads have run. On Windows, GPU and VRAM come from the same counters
 * the Task Manager shows for each program. Reading those can take a while, so a thread of its own does it, about once a second,
 * and only while the Detailed counter is on. Phones have no way to ask for them: `hasGPUStats` is false there.
 */
#if windows
@:buildXml('
<target id="haxe">
	<lib name="pdh.lib" if="windows"/>
</target>
')
@:cppFileCode('
#include <windows.h>
#include <pdh.h>
#include <pdhmsg.h>
#include <stdlib.h>
#include <wchar.h>

static volatile LONG vortexGpuPercent = -1;
static volatile LONG64 vortexVramBytes = -1;
static HANDLE vortexStatsStop = NULL;

// The biggest total among the graphics cards: a computer with two has a separate list of values for each
static bool vortexLargestAdapter(PDH_HCOUNTER counter, double* result)
{
	DWORD size = 0, count = 0;
	if (PdhGetFormattedCounterArrayW(counter, PDH_FMT_DOUBLE | PDH_FMT_NOCAP100, &size, &count, NULL) != PDH_MORE_DATA || size == 0) return false;

	PDH_FMT_COUNTERVALUE_ITEM_W* items = (PDH_FMT_COUNTERVALUE_ITEM_W*)malloc(size);
	if (items == NULL) return false;

	bool found = false;
	if (PdhGetFormattedCounterArrayW(counter, PDH_FMT_DOUBLE | PDH_FMT_NOCAP100, &size, &count, items) == ERROR_SUCCESS)
	{
		const int maxAdapters = 8;
		const size_t idLength = 40;
		wchar_t ids[maxAdapters][idLength];
		double totals[maxAdapters];
		int adapters = 0;

		for (DWORD i = 0; i < count; i++)
		{
			if (items[i].FmtValue.CStatus != PDH_CSTATUS_VALID_DATA && items[i].FmtValue.CStatus != PDH_CSTATUS_NEW_DATA) continue;

			const wchar_t* start = wcsstr(items[i].szName, L"luid_");
			if (start == NULL) continue;
			const wchar_t* end = wcsstr(start, L"_phys");
			size_t length = (end != NULL) ? (size_t)(end - start) : wcslen(start);
			if (length >= idLength) length = idLength - 1;

			int adapter = 0;
			while (adapter < adapters && (wcsncmp(ids[adapter], start, length) != 0 || ids[adapter][length] != 0)) adapter++;
			if (adapter == adapters)
			{
				if (adapters == maxAdapters) continue;
				wcsncpy(ids[adapter], start, length);
				ids[adapter][length] = 0;
				totals[adapter] = 0;
				adapters++;
			}
			totals[adapter] += items[i].FmtValue.doubleValue;
		}

		for (int i = 0; i < adapters; i++)
			if (!found || totals[i] > *result)
			{
				*result = totals[i];
				found = true;
			}
	}
	free(items);
	return found;
}

static DWORD WINAPI vortexStatsLoop(LPVOID stopEvent)
{
	HANDLE stop = (HANDLE)stopEvent;
	PDH_HQUERY query = NULL;
	if (PdhOpenQueryW(NULL, 0, &query) == ERROR_SUCCESS)
	{
		PDH_HCOUNTER gpu = NULL, vram = NULL;
		wchar_t path[128];
		const DWORD pid = GetCurrentProcessId();

		// (the English names work on a Windows in any language. 92 is the backslash)
		swprintf(path, 128, L"%cGPU Engine(pid_%lu_*engtype_3D)%cUtilization Percentage", (wchar_t)92, pid, (wchar_t)92);
		if (PdhAddEnglishCounterW(query, path, 0, &gpu) != ERROR_SUCCESS) gpu = NULL;
		swprintf(path, 128, L"%cGPU Process Memory(pid_%lu_*)%cLocal Usage", (wchar_t)92, pid, (wchar_t)92);
		if (PdhAddEnglishCounterW(query, path, 0, &vram) != ERROR_SUCCESS) vram = NULL;

		PdhCollectQueryData(query);
		while (WaitForSingleObject(stop, 1000) == WAIT_TIMEOUT)
		{
			if (PdhCollectQueryData(query) != ERROR_SUCCESS) continue;

			double value = 0;
			if (gpu != NULL && vortexLargestAdapter(gpu, &value))
				InterlockedExchange(&vortexGpuPercent, (LONG)((value > 100) ? 100 : value + 0.5));
			if (vram != NULL && vortexLargestAdapter(vram, &value))
				InterlockedExchange64(&vortexVramBytes, (LONG64)value);
		}
		PdhCloseQuery(query);
	}
	CloseHandle(stop);
	return 0;
}

static void vortexStatsStart()
{
	if (vortexStatsStop != NULL) return;
	HANDLE stop = CreateEventW(NULL, TRUE, FALSE, NULL);
	if (stop == NULL) return;

	HANDLE thread = CreateThread(NULL, 0, vortexStatsLoop, stop, 0, NULL);
	if (thread == NULL)
	{
		CloseHandle(stop);
		return;
	}
	CloseHandle(thread);
	vortexStatsStop = stop;
}

static void vortexStatsEnd()
{
	if (vortexStatsStop == NULL) return;
	SetEvent(vortexStatsStop); // (the thread closes it when it leaves)
	vortexStatsStop = NULL;
	InterlockedExchange(&vortexGpuPercent, -1);
	InterlockedExchange64(&vortexVramBytes, -1);
}

static double vortexProcessSeconds()
{
	FILETIME created, exited, kernel, user;
	if (!GetProcessTimes(GetCurrentProcess(), &created, &exited, &kernel, &user)) return 0;
	ULARGE_INTEGER kernelTime, userTime;
	kernelTime.LowPart = kernel.dwLowDateTime;
	kernelTime.HighPart = kernel.dwHighDateTime;
	userTime.LowPart = user.dwLowDateTime;
	userTime.HighPart = user.dwHighDateTime;
	return (double)(kernelTime.QuadPart + userTime.QuadPart) / 10000000.0;
}
')
#else
@:cppFileCode('
#include <time.h>
#include <unistd.h>

static double vortexProcessSeconds()
{
	struct timespec time;
	if (clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &time) != 0) return 0;
	return (double)time.tv_sec + (double)time.tv_nsec / 1000000000.0;
}
')
#end
class ProcessStats
{
	public static final hasGPUStats:Bool = #if windows true #else false #end;

	/** How much of the whole processor the game is using, from 0 to 100 (all of its cores together, like the Task Manager). */
	public static var cpu(default, null):Float = 0;

	static var lastCheck:Float = -1;
	static var lastSeconds:Float = 0;

	/** Starts or stops reading the GPU and the VRAM. */
	public static function watch(on:Bool):Void
	{
		#if windows
		if(on) untyped __cpp__('vortexStatsStart()');
		else untyped __cpp__('vortexStatsEnd()');
		#end
		lastCheck = -1;
	}

	/** Measures the CPU again, if enough time has gone by to give a steady number. */
	public static function update():Void
	{
		final now:Float = haxe.Timer.stamp();
		if(lastCheck >= 0 && now - lastCheck < 0.5) return;

		final seconds:Float = untyped __cpp__('vortexProcessSeconds()');
		if(lastCheck >= 0)
			cpu = Math.min(100, (seconds - lastSeconds) / (now - lastCheck) / processorCount() * 100);
		lastCheck = now;
		lastSeconds = seconds;
	}

	/** How much of the graphics card the game is using, from 0 to 100. -1 when it isn't known. */
	public static function gpu():Int
	{
		#if windows
		return untyped __cpp__('(int)vortexGpuPercent');
		#else
		return -1;
		#end
	}

	/** The bytes of video memory the game is using. -1 when it isn't known. */
	public static function vram():Float
	{
		#if windows
		return untyped __cpp__('(double)vortexVramBytes');
		#else
		return -1;
		#end
	}

	static function processorCount():Int
	{
		#if windows
		final count:Int = untyped __cpp__('(int)GetActiveProcessorCount(ALL_PROCESSOR_GROUPS)');
		#else
		final count:Int = untyped __cpp__('(int)sysconf(_SC_NPROCESSORS_ONLN)');
		#end
		return (count > 0) ? count : 1;
	}
}
