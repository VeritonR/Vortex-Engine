import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;

/** Optional Windows host launcher. Only its child processes inherit these settings. */
class CachedBuild
{
	static final config = "art/buildScripts/cache.local.txt";

	static function main()
	{
		var args = Sys.args();
		var target = args[0];
		if (Sys.systemName() != "Windows" || !FileSystem.exists("Project.xml") ||
			(target != "windows" && target != "android") || args.length > 2 || (args.length == 2 && args[1] != "--check"))
		{
			Sys.println("From the project root on Windows, run art\\buildScripts\\build_cached.bat windows|android [--check]");
			Sys.exit(1);
		}

		var root = FileSystem.exists(config) ? StringTools.trim(File.getContent(config)) : Sys.getEnv("LOCALAPPDATA");
		if (root == null || !~/^[A-Za-z]:[\\\/]/.match(root) || root.indexOf("\n") >= 0 || root.indexOf("\r") >= 0)
			throw 'Expected one absolute Windows folder path in $config';
		if (!FileSystem.exists(root.substr(0, 3))) throw 'Cache drive unavailable: $root';

		// hxcpp evicts old files inside its cache. Never hand it the user's parent folder.
		var cache = Path.join([root, "VortexEngine", "hxcpp", target]);
		var marker = Path.join([cache, ".vortex-cache"]);
		if (!FileSystem.exists(cache)) FileSystem.createDirectory(cache);
		if (!FileSystem.exists(marker))
		{
			if (FileSystem.readDirectory(cache).length != 0) throw 'Refusing to use a non-empty folder: $cache';
			File.saveContent(marker, "Vortex Engine native compiler cache\n");
		}
		Sys.putEnv("HXCPP_COMPILE_CACHE", cache);
		Sys.putEnv("HXCPP_CACHE_MB", "8192");
		Sys.println('hxcpp cache for $target (8192 MB): $cache');
		if (args[1] == "--check")
			Sys.exit(Sys.command("haxelib", ["run", "hxcpp", "cache", "list"]));
		if (target == "android")
		{
			Sys.putEnv("VORTEX_BUILD_NO_PAUSE", "1");
			Sys.exit(Sys.command("cmd.exe", ["/d", "/c", "art\\buildScripts\\build_android.bat"]));
		}
		Sys.exit(Sys.command("haxelib", ["run", "lime", "build", "windows", "-release"]));
	}
}
