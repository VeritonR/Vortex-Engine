import sys.FileSystem;

/** Run from the project root via windows.bat or unix.sh. Keep this list in sync with Project.xml and fixes/. */
class Install
{
	static function run(args:Array<String>)
	{
		Sys.println('haxelib ' + args.join(' '));
		var code = Sys.command('haxelib', args);
		if(code != 0) Sys.exit(code);
	}

	static function main()
	{
		var args = Sys.args();
		var dry = args.remove('--dry-run');
		if(args.length != 0 || !FileSystem.exists('setup/Install.hx'))
		{
			Sys.println('Run setup/windows.bat or sh setup/unix.sh from this checkout. Optional argument: --dry-run');
			Sys.exit(1);
		}
		if(!dry)
		{
			if(Sys.command('git', ['--version']) != 0) Sys.exit(1);
			if(!FileSystem.exists('.haxelib')) run(['newrepo']);
			if(!FileSystem.isDirectory('.haxelib')) throw 'Expected a local .haxelib directory';
			// Refuse to install if an environment override points haxelib at another checkout or a global repo.
			var repo = new sys.io.Process('haxelib', ['config']);
			var location = haxe.io.Path.removeTrailingSlashes(StringTools.trim(repo.stdout.readAll().toString()));
			var status = repo.exitCode();
			repo.close();
			if(status != 0 || location == '' || FileSystem.fullPath(location) != FileSystem.fullPath('.haxelib'))
				throw 'Expected the project .haxelib, but haxelib config returned: ' + location;
			Sys.println('Installing in ' + location);
		}
		// Pin transitive dependencies too. Resolving them automatically can switch Lime or OpenFL.
		var releases = [
			'hxcpp 4.3.2', 'lime 8.4.0', 'openfl 9.5.3', 'flixel 6.1.2', 'flixel-addons 4.0.1',
			'flixel-tools 1.5.1', 'hscript-iris 1.1.3', 'tjson 1.4.0', 'hxdiscord_rpc 1.2.4',
			'hxvlc 2.3.5', 'extension-androidtools 2.2.2', 'hxcpp-debug-server 1.2.4', 'tink_core 1.26.0',
			// (what lime 8.4 is made with)
			'native-desktop 1.2.2', 'native-ipc 1.0.0', 'StageWebView 1.1.2', 'wsproto 1.2.0'
		];
		var repos = [
			'flxanimate https://github.com/Dot-Stuff/flxanimate 768740a56b26aa0c072720e0d1236b94afe68e3e',
			'linc_luajit https://github.com/superpowers04/linc_luajit 1906c4a96f6bb6df66562b3f24c62f4c5bba14a7',
			'funkin.vis https://github.com/FunkinCrew/funkVis 22b1ce089dd924f15cdc4632397ef3504d464e90',
			'grig.audio https://gitlab.com/haxe-grig/grig.audio.git cbf91e2180fd2e374924fe74844086aab7891666',
			'hxjsonast https://github.com/nadako/hxjsonast 20e72cc68c823496359775ac1f06500e67f189d5',
			'json2object https://github.com/FunkinCrew/json2object dc945d58c1239a6ab6e37e0a6c128387193c9af5',
			'thx.core https://github.com/fponticelli/thx.core 2bf2b992e06159510f595554e6b952e47922f128',
			'thx.semver https://github.com/fponticelli/thx.semver bdb191fe7cf745c02a980749906dbf22719e200b'
		];
		for(entry in releases.concat(repos))
		{
			if(dry) { Sys.println(entry); continue; }
			var parts = entry.split(' ');
			var git = parts.length == 3;
			var command = [git ? 'git' : 'install'].concat(parts).concat(['--skip-dependencies', '--always']);
			// Only the FFT and Lime helpers are used. PortAudio's old submodule now asks for credentials.
			if(parts[0] == 'grig.audio') command.push('--flat');
			run(command);
			if(!git) run(['set', parts[0], parts[1]]);
		}
		if(!dry) Sys.println('Finished installing Vortex Engine dependencies.');
	}
}
