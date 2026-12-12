// Enumerate files once. Asking the OS to stat every PNG/OGG in a mod just
// to decide whether it might be a folder is particularly slow on phones.
#ifdef HX_WINDOWS
#include <windows.h>
#else
#include <dirent.h>
#include <cstring>
#include <sys/stat.h>
#include <strings.h>
#include <string>
#endif

namespace vortex_scripts
{
	// Entries ending in '/' are directories. Preserve the platform's enumeration
	// order because script declarations with the same name replace each other.
	static Array<String> list(String folder)
	{
		Array<String> result = Array_obj<String>::__new();
#ifdef HX_WINDOWS
		WIN32_FIND_DATAW data;
		String pattern = folder + HX_CSTRING("*");
		HANDLE handle = FindFirstFileExW(pattern.wchar_str(), FindExInfoBasic, &data, FindExSearchNameMatch, NULL, 0);
		if (handle == INVALID_HANDLE_VALUE) return null();
		do {
			const wchar_t *name = data.cFileName;
			if (data.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)
			{
				if (wcscmp(name,L".") && wcscmp(name,L".."))
					result->push(String::create(name) + HX_CSTRING("/"));
			}
			else
			{
				const wchar_t *ext = wcsrchr(name,L'.');
				if (ext && (!_wcsicmp(ext,L".hxc") || !_wcsicmp(ext,L".hx") || !_wcsicmp(ext,L".cppia")))
					result->push(String::create(name));
			}
		} while (FindNextFileW(handle, &data));
		FindClose(handle);
#else
		std::string path(folder.utf8_str());
		DIR *dir = opendir(path.c_str());
		if (!dir) return null();
		while (dirent *entry = readdir(dir))
		{
			const char *name = entry->d_name;
			if (!strcmp(name,".") || !strcmp(name,"..")) continue;
			bool directory = entry->d_type == DT_DIR;
			if (entry->d_type == DT_UNKNOWN || entry->d_type == DT_LNK)
			{
				struct stat info;
				if (stat((path + name).c_str(), &info)) continue;
				directory = S_ISDIR(info.st_mode);
			}
			if (directory) result->push(String::create(name) + HX_CSTRING("/"));
			else
			{
				const char *ext = strrchr(name,'.');
				if (ext && (!strcasecmp(ext,".hxc") || !strcasecmp(ext,".hx") || !strcasecmp(ext,".cppia")))
					result->push(String::create(name));
			}
		}
		closedir(dir);
#endif
		return result;
	}
}
