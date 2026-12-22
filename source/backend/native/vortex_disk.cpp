// How much space is left on the disk of a folder (see backend/ModInstall.hx): Haxe has no way to ask.
#ifdef HX_WINDOWS
#include <windows.h>
#else
#include <sys/statvfs.h>
#endif

namespace vortex_disk
{
	// In bytes, for this user, or -1 if the system doesn't say
	static double freeSpace(String folder)
	{
		hx::strbuf buffer;
		#ifdef HX_WINDOWS
		ULARGE_INTEGER available;
		if (!GetDiskFreeSpaceExW((LPCWSTR)folder.wchar_str(&buffer), &available, NULL, NULL)) return -1;
		return (double)available.QuadPart;
		#else
		struct statvfs info;
		if (statvfs(folder.utf8_str(&buffer), &info) != 0) return -1;
		return (double)info.f_bavail * (double)info.f_frsize;
		#endif
	}
}
