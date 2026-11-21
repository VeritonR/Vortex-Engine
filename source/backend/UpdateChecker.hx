package backend;

import lime.net.HTTPRequest;
import lime.net.HTTPRequestHeader;

/**
 * Asks GitHub what the latest release of Vortex Engine is (the "Check for Updates" option), once per run and without stopping the game.
 * The main menu says so when it's newer than this build (see substates.OutdatedSubState).
 *
 * A new version is found when its release is published on GitHub, with a tag like "v1.7": drafts and pre-releases don't count, so
 * nobody is told about a version that can't be downloaded yet.
 */
class UpdateChecker
{
	static inline final LATEST_RELEASE:String = 'https://api.github.com/repos/VeritonR/Vortex-Engine/releases/latest';

	/**
	 * Where a new version is downloaded from.
	 */
	public static inline final DOWNLOAD_PAGE:String = 'https://github.com/VeritonR/Vortex-Engine/releases/latest';

	/**
	 * The version that's out, when it's newer than this one. Null until it's known, or when this one is the latest.
	 */
	public static var latest(default, null):String = null;

	/**
	 * The version of this build, the one compared.
	 */
	public static var current(default, null):String = states.MainMenuState.vortexEngineVersion;

	static var asked:Bool = false;
	static var warned:Bool = false;

	public static function start():Void
	{
		if(asked) return;

		// (test runs don't ask, unless it's what's being tested: "--updatelocal=1.0" is this build being that version)
		var pretend:String = DirectPlay.pretendVersion();
		if(pretend != null) current = pretend;
		else if(DirectPlay.isTestRun() || !ClientPrefs.data.checkVortexUpdates) return;

		asked = true;
		var request:HTTPRequest<String> = new HTTPRequest<String>(LATEST_RELEASE);
		request.userAgent = 'VortexEngine'; //(GitHub answers nobody without one)
		request.headers.push(new HTTPRequestHeader('Accept', 'application/vnd.github+json'));
		request.timeout = 10000;
		request.load().onComplete(readAnswer).onError(function(error:Dynamic) trace('Could not check for updates: $error'));
	}

	static function readAnswer(answer:String):Void
	{
		try
		{
			var tag:String = Std.string(haxe.Json.parse(answer).tag_name);
			var version:String = ~/^[vV]/.replace(tag.trim(), '');
			if(isNewer(version, current)) latest = version;
		}
		catch(e:Dynamic) trace('Could not read the latest version: $e');
	}

	/**
	 * If a version comes after another, by each of its numbers: 1.10 is after 1.9. False for what isn't a version.
	 */
	public static function isNewer(version:String, than:String):Bool
	{
		var parts:Array<String> = version.split('.');
		var others:Array<String> = than.split('.');
		for (i in 0...Std.int(Math.max(parts.length, others.length)))
		{
			var number:Null<Int> = (i < parts.length) ? Std.parseInt(parts[i]) : 0;
			var other:Null<Int> = (i < others.length) ? Std.parseInt(others[i]) : 0;
			if(number == null || other == null) return false;
			if(number != other) return number > other;
		}
		return false;
	}

	/**
	 * If the main menu has a new version to tell about: once per run, and not one the player said "not now" to.
	 */
	public static function shouldWarn():Bool
		return latest != null && !warned && ClientPrefs.data.checkVortexUpdates && ClientPrefs.data.skippedUpdate != latest;

	public static function markWarned():Void
		warned = true;

	/**
	 * "Not now": this version isn't told about again, the next one is.
	 */
	public static function skipLatest():Void
	{
		ClientPrefs.data.skippedUpdate = latest;
		ClientPrefs.saveSettings();
	}
}
