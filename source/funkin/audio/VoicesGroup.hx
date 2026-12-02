package funkin.audio;

import flixel.group.FlxGroup.FlxTypedGroup;

/**
 * The voices of a song as V-Slice scripts know them: the player's and the opponent's sounds as one thing.
 *
 * The song's own (`PlayState.instance.vocals`) is a view of Psych's two sounds, `vocals` and `opponentVocals`. Scripts can make one of
 * their own too (`new VoicesGroup()`, `addPlayerVoice()`, `SongDifficulty.buildVocals()`) and give it to the song
 * (`PlayState.instance.vocals = group`): its first player's and opponent's voices become Psych's two sounds, and the group the song's.
 */
@:access(states.PlayState)
class VoicesGroup
{
	var game:states.PlayState = null;

	// (the voices of a group made by a script, or the ones past the first of each side after it was given to the song)
	var ownPlayer:Array<FlxSound> = [];
	var ownOpponent:Array<FlxSound> = [];

	/**
	 * If the song has a single file for both sides' voices ("Voices.ogg"), on the player's or the opponent's side.
	 */
	public var legacyVoiceSystem:Bool = false;
	public var legacyVoiceUsesPlayer:Bool = false;

	public function new(?game:states.PlayState)
	{
		this.game = game;
	}

	// Each side's voices: Psych's sound first when it's the song's, then the rest
	function playerList():Array<FlxSound>
	{
		var list:Array<FlxSound> = [];
		if(game != null && game.vocals != null && game.vocals.length > 0) list.push(game.vocals);
		if(game != null) for (extra in game.extraVocals) if(extra.player && extra.sound != null) list.push(extra.sound);
		for (sound in ownPlayer) if(sound != null && !list.contains(sound)) list.push(sound);
		return list;
	}

	function opponentList():Array<FlxSound>
	{
		var list:Array<FlxSound> = [];
		if(game != null && game.opponentVocals != null && game.opponentVocals.length > 0) list.push(game.opponentVocals);
		if(game != null) for (extra in game.extraVocals) if(!extra.player && extra.sound != null) list.push(extra.sound);
		for (sound in ownOpponent) if(sound != null && !list.contains(sound)) list.push(sound);
		return list;
	}

	// (V-Slice's are groups: scripts read their `length` and `members` and go through them)
	public var playerVoices(get, never):FlxTypedGroup<FlxSound>;
	function get_playerVoices():FlxTypedGroup<FlxSound> return asGroup(playerList());

	public var opponentVoices(get, never):FlxTypedGroup<FlxSound>;
	function get_opponentVoices():FlxTypedGroup<FlxSound> return asGroup(opponentList());

	static function asGroup(list:Array<FlxSound>):FlxTypedGroup<FlxSound>
	{
		var group:FlxTypedGroup<FlxSound> = new FlxTypedGroup<FlxSound>();
		for (sound in list) group.add(sound);
		return group;
	}

	public var members(get, never):Array<FlxSound>;
	function get_members():Array<FlxSound> return playerList().concat(opponentList());

	public function addPlayerVoice(sound:FlxSound):Void
	{
		if(sound == null || ownPlayer.contains(sound)) return;
		ownPlayer.push(sound);
		sound.volume = playerVolume;
	}

	public function addOpponentVoice(sound:FlxSound):Void
	{
		if(sound == null || ownOpponent.contains(sound)) return;
		ownOpponent.push(sound);
		sound.volume = opponentVolume;
	}

	public function getPlayerVoice(index:Int = 0):FlxSound return playerList()[index];
	public function getOpponentVoice(index:Int = 0):FlxSound return opponentList()[index];

	public function getPlayerVoiceLength():Float
	{
		var voice:FlxSound = getPlayerVoice(0);
		return (voice != null) ? voice.length : 0;
	}

	public function getOpponentVoiceLength():Float
	{
		var voice:FlxSound = getOpponentVoice(0);
		return (voice != null) ? voice.length : 0;
	}

	public function getPlayerVoiceWaveform():Null<funkin.audio.waveform.WaveformData>
		return funkin.audio.waveform.WaveformDataParser.cachedWaveform(getPlayerVoice());

	public function getOpponentVoiceWaveform():Null<funkin.audio.waveform.WaveformData>
		return funkin.audio.waveform.WaveformDataParser.cachedWaveform(getOpponentVoice());

	public function forEach(func:FlxSound->Void):Void
	{
		for (sound in members) func(sound);
	}

	public function forEachAlive(func:FlxSound->Void):Void
	{
		for (sound in members) if(sound.exists && sound.alive) func(sound);
	}

	var _playerVolume:Float = 1;
	public var playerVolume(get, set):Float;
	function get_playerVolume():Float return (game != null && game.vocals != null) ? game.vocals.volume : _playerVolume;
	function set_playerVolume(value:Float):Float
	{
		_playerVolume = value;
		for (sound in playerList()) sound.volume = value;
		return value;
	}

	// (songs with a single file for both voices only have the player's sound)
	var _opponentVolume:Float = 1;
	public var opponentVolume(get, set):Float;
	function get_opponentVolume():Float return (game != null && game.opponentVocals != null) ? game.opponentVocals.volume : _opponentVolume;
	function set_opponentVolume(value:Float):Float
	{
		_opponentVolume = value;
		for (sound in opponentList()) sound.volume = value;
		return value;
	}

	public var volume(get, set):Float;
	function get_volume():Float return playerVolume;
	function set_volume(value:Float):Float
	{
		playerVolume = value;
		opponentVolume = value;
		return value;
	}

	/**
	 * How many milliseconds ahead of the instrumental each side's voices are, like V-Slice's: the song keeps them that far apart.
	 */
	var _playerVoicesOffset:Float = 0;
	public var playerVoicesOffset(get, set):Float;
	function get_playerVoicesOffset():Float return (game != null) ? game.vocalsOffset : _playerVoicesOffset;
	function set_playerVoicesOffset(value:Float):Float
	{
		for (sound in playerList()) sound.time += playerVoicesOffset - value;
		_playerVoicesOffset = value;
		if(game != null) game.vocalsOffset = value;
		return value;
	}

	var _opponentVoicesOffset:Float = 0;
	public var opponentVoicesOffset(get, set):Float;
	function get_opponentVoicesOffset():Float return (game != null) ? game.opponentVocalsOffset : _opponentVoicesOffset;
	function set_opponentVoicesOffset(value:Float):Float
	{
		for (sound in opponentList()) sound.time += opponentVoicesOffset - value;
		_opponentVoicesOffset = value;
		if(game != null) game.opponentVocalsOffset = value;
		return value;
	}

	public var time(get, set):Float;
	function get_time():Float
	{
		var first:FlxSound = (members.length > 0) ? members[0] : null;
		return (first != null) ? first.time : 0;
	}
	function set_time(value:Float):Float
	{
		for (sound in playerList()) sound.time = value - playerVoicesOffset;
		for (sound in opponentList()) sound.time = value - opponentVoicesOffset;
		return value;
	}

	public var pitch(get, set):Float;
	function get_pitch():Float
	{
		#if FLX_PITCH
		var first:FlxSound = (members.length > 0) ? members[0] : null;
		if(first != null) return first.pitch;
		#end
		return 1;
	}
	function set_pitch(value:Float):Float
	{
		#if FLX_PITCH
		for (sound in members)
			sound.pitch = value;
		#end
		return value;
	}

	public var playing(get, never):Bool;
	function get_playing():Bool
	{
		for (sound in members) if(sound.playing) return true;
		return false;
	}

	public var length(get, never):Float;
	function get_length():Float
	{
		var first:FlxSound = (members.length > 0) ? members[0] : null;
		return (first != null) ? first.length : 0;
	}

	public function play(forceRestart:Bool = false, startTime:Float = 0.0, ?endTime:Float):VoicesGroup
	{
		for (sound in members)
			sound.play(forceRestart, startTime, endTime);
		return this;
	}

	public function pause():VoicesGroup
	{
		for (sound in members)
			sound.pause();
		return this;
	}

	public function resume():VoicesGroup
	{
		for (sound in members)
			sound.resume();
		return this;
	}

	public function stop():VoicesGroup
	{
		for (sound in members)
			sound.stop();
		return this;
	}

	public function fadeOut(duration:Float = 1, ?to:Float = 0, ?onComplete:FlxTween->Void):Void
	{
		for (sound in members)
			sound.fadeOut(duration, to, onComplete);
	}

	public function fadeIn(duration:Float = 1, from:Float = 0, to:Float = 1, ?onComplete:FlxTween->Void):Void
	{
		for (sound in members)
			sound.fadeIn(duration, from, to, onComplete);
	}

	/**
	 * Takes the voices out of the group (they keep playing).
	 */
	public function clear():Void
	{
		ownPlayer = [];
		ownOpponent = [];
	}

	public function destroy():Void
	{
		for (sound in ownPlayer.concat(ownOpponent)) FunkinSound.dispose(sound);
		clear();
	}

	/**
	 * Makes a group's voices the song's (`PlayState.instance.vocals = group`): Psych's two sounds are replaced by the group's first
	 * player and opponent voices, the old ones let go. If the song is playing, the new ones start where the instrumental is.
	 */
	public function giveTo(target:states.PlayState):Void
	{
		if(target == null || game == target) return;

		var player:FlxSound = (ownPlayer.length > 0) ? ownPlayer[0] : null;
		var opponent:FlxSound = (ownOpponent.length > 0) ? ownOpponent[0] : null;
		var oldPlayer:FlxSound = target.vocals;
		var oldOpponent:FlxSound = target._opponentVocals;

		for (old in [oldPlayer, oldOpponent])
			if(old != null && old != player && old != opponent) FunkinSound.dispose(old);

		target.vocals = (player != null) ? player : new FlxSound();
		target.opponentVocals = (opponent != null) ? opponent : new FlxSound();
		for (sound in [target.vocals, target.opponentVocals])
		{
			if(!FlxG.sound.list.members.contains(sound)) FlxG.sound.list.add(backend.SoundLoader.keepEmpty(sound));
			#if FLX_PITCH sound.pitch = target.playbackRate; #end
		}
		if(player != null) ownPlayer.remove(player);
		if(opponent != null) ownOpponent.remove(opponent);

		target.vocalsOffset = _playerVoicesOffset;
		target.opponentVocalsOffset = _opponentVoicesOffset;
		game = target;

		// (a song that already started: the new voices go on from where the instrumental is, the others too)
		var music:FlxSound = FlxG.sound.music;
		if(music != null && music.playing && !target.startingSong)
		{
			for (sound in playerList()) if(music.time < sound.length) sound.play(true, music.time - _playerVoicesOffset);
			for (sound in opponentList()) if(music.time < sound.length) sound.play(true, music.time - _opponentVoicesOffset);
		}
	}
}
