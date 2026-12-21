package substates;

import backend.WeekData;

import objects.Character;
import flixel.FlxObject;
import flixel.FlxSubState;
import flixel.math.FlxPoint;

import states.StoryMenuState;
import states.FreeplayState;
import states.FreeplayStateVslice;

class GameOverSubstate extends MusicBeatSubstate
{
	public var boyfriend:Character;
	var camFollow:FlxObject;

	var stagePostfix:String = "";

	// ---> ONLINE TIMER <---
	var multiplayerDeathTimer:Float = 0;

	public static var characterName:String = 'bf-dead';
	public static var deathSoundName:String = 'fnf_loss_sfx';
	public static var loopSoundName:String = 'Flipped-Up';
	public static var endSoundName:String = 'Flipped-Up-RETRY';
	public static var deathDelay:Float = 0;

	public static var instance:GameOverSubstate;
	public function new(?playStateBoyfriend:Character = null)
	{
		if(playStateBoyfriend != null && playStateBoyfriend.curCharacter == characterName) //Avoids spawning a second boyfriend cuz animate atlas is laggy
		{
			this.boyfriend = playStateBoyfriend;
		}
		// V-Slice's characters are the ones that die, with the death animations of their own file ("bf-dead" is what's there when nothing chose another)
		else if(playStateBoyfriend != null && playStateBoyfriend.isVSlice && characterName == 'bf-dead' && playStateBoyfriend.hasAnimation('firstDeath'))
		{
			this.boyfriend = playStateBoyfriend;
			characterName = playStateBoyfriend.curCharacter;
		}
		super();
	}

	#if (cpp && sys)
	static var pending:DeathImages;
	#end

	// After onCreatePost, when scripts have chosen the character. No sprites,
	// script callbacks, audio decoding or GPU uploads until the player loses.
	public static function preload(game:PlayState):Void
	{
		dropPreloaded();
		#if (cpp && sys)
		if(game == null || game.practiceMode || game.playAsOpponent) return;
		var player:Character = game.boyfriend;
		if(player == null || player.curCharacter == characterName) return;
		if(player.isVSlice && characterName == 'bf-dead' && player.hasAnimation('firstDeath')) return;

		var images = LoadingState.characterImages(characterName);
		if(characterName == 'pico-dead')
		{
			images.push('Pico_Death_Retry');
			if(game.gf != null && game.gf.curCharacter == 'nene') images.push('NeneKnifeToss');
		}
		if(images.length > 0)
			try pending = new DeathImages(characterName, images)
			catch(e:Dynamic) trace('Game over images will load on demand: $e');
		#end
	}

	public static function dropPreloaded():Void
	{
		#if (cpp && sys)
		if(pending != null) pending.take();
		pending = null;
		#end
	}

	public static function resetVariables() {
		characterName = 'bf-dead';
		deathSoundName = 'fnf_loss_sfx';
		loopSoundName = 'Flipped-Up';
		endSoundName = 'Flipped-Up-RETRY';
		deathDelay = 0;

		var _song = PlayState.SONG;
		if(_song != null)
		{
			if(_song.gameOverChar != null && _song.gameOverChar.trim().length > 0) characterName = _song.gameOverChar;
			if(_song.gameOverSound != null && _song.gameOverSound.trim().length > 0) deathSoundName = _song.gameOverSound;
			if(_song.gameOverLoop != null && _song.gameOverLoop.trim().length > 0) loopSoundName = _song.gameOverLoop;
			if(_song.gameOverEnd != null && _song.gameOverEnd.trim().length > 0) endSoundName = _song.gameOverEnd;
		}
	}

	// The sound of the character dying
	public static function deathSound():openfl.media.Sound
		return funkin.Paths.ofAnyMod('sounds/$deathSoundName', () -> Paths.sound(deathSoundName));

	/**
	 * If the line the one who died gets to hear was already played (or looked for).
	 */
	public var deathQuotePlayed:Bool = false;

	/**
	 * V-Slice characters can have a line said to them when they die: their script picks the sound (`getDeathQuote()`,
	 * which is how the base game has Tankman making fun of whoever lost to him). It's played once, over the music turned down.
	 * Returns false if there was none to play.
	 */
	public function playDeathQuote():Bool
	{
		if(deathQuotePlayed) return false;
		deathQuotePlayed = true;

		#if HSCRIPT_ALLOWED
		var quote:openfl.media.Sound = backend.VSliceScripts.getDeathQuote(boyfriend);
		if(quote == null) return false;

		coolStartDeath(0.2);
		FlxG.sound.play(quote, 1, false, null, true, function() {
			if(!isEnding && FlxG.sound.music != null) FlxG.sound.music.fadeIn(4, 0.2, 1);
		});
		return true;
		#else
		return false;
		#end
	}

	var charX:Float = 0;
	var charY:Float = 0;

	var overlay:FlxSprite;
	var overlayConfirmOffsets:FlxPoint = FlxPoint.get();
	override function create()
	{
		instance = this;

		Conductor.songPosition = 0;

		// With Play as Opponent the one who lost is the opponent (see startOpponentDeath())
		var game:PlayState = PlayState.instance;
		opponentDeath = (game != null && game.playAsOpponent && game.dad != null);
		#if (cpp && sys)
		if(pending != null)
		{
			var job = pending;
			pending = null;
			var ready = job.take();
			if(!opponentDeath && boyfriend == null && job.name == characterName)
				for(item in ready)
					if(!Paths.currentTrackedAssets.exists(item.key) && Paths.getPath(item.key, IMAGE) == item.file)
						try @:privateAccess LoadingState.finishImage(item)
						catch(e:Dynamic) trace('Loading ${item.key} normally: $e');
		}
		#end
		if(opponentDeath)
		{
			var place:FlxPoint = game.dad.getScreenPosition();
			boyfriend = game.dad;
			boyfriend.setPosition(place.x, place.y);
			boyfriend.scrollFactor.set(1, 1);
			place.put();
			fadingDeath = !boyfriend.hasAnimation('firstDeath'); //(almost no opponent has death animations of its own)
		}
		else if(boyfriend == null)
		{
			var place:FlxPoint = PlayState.instance.boyfriend.getScreenPosition();
			boyfriend = new Character(place.x, place.y, characterName, true);
			place.put();
			boyfriend.x += boyfriend.positionArray[0] - PlayState.instance.boyfriend.positionArray[0];
			boyfriend.y += boyfriend.positionArray[1] - PlayState.instance.boyfriend.positionArray[1];
		}
		boyfriend.skipDance = true;
		add(boyfriend);

		// V-Slice's rare death: one in 4096, Boyfriend gets up as if nothing happened, and then dies after all. The character's
		// script does the rest (the base game's Boyfriend plays its sound and goes on to the usual death when it ends)
		fakingOut = !opponentDeath && !fadingDeath && boyfriend.hasAnimation('fakeoutDeath') && FlxG.random.bool(fakeoutChance);
		funkin.play.GameOverSubState.findSounds();
		if(!fakingOut) FlxG.sound.play(deathSound());
		FlxG.camera.scroll.set();
		FlxG.camera.target = null;

		// (made before the death animation, like on V-Slice: a character's script moves it when that one starts, QT Rewired's
		// Boyfriend on his saw death. What it moved it by is kept)
		camFollow = new FlxObject(0, 0, 1, 1);
		if(fadingDeath) startOpponentDeath();
		else if(fakingOut) boyfriend.playAnim('fakeoutDeath', true);
		else boyfriend.playAnim(deathAnimation('firstDeath'));

		var movedX:Float = camFollow.x;
		var movedY:Float = camFollow.y;
		camFollow.setPosition(boyfriend.getGraphicMidpoint().x + boyfriend.cameraPosition[0] + movedX, boyfriend.getGraphicMidpoint().y + boyfriend.cameraPosition[1] + movedY);
		FlxG.camera.focusOn(new FlxPoint(FlxG.camera.scroll.x + (FlxG.camera.width / 2), FlxG.camera.scroll.y + (FlxG.camera.height / 2)));
		FlxG.camera.follow(camFollow, LOCKON, 0.01);
		if(fadingDeath)
		{
			// (on it at once: it's gone in a moment)
			var middle:FlxPoint = boyfriend.getGraphicMidpoint();
			camFollow.setPosition(middle.x, middle.y);
			middle.put();
			FlxG.camera.snapToTarget();
		}
		add(camFollow);
		
		PlayState.instance.setOnScripts('inGameOver', true);
		PlayState.instance.callOnScripts('onGameOverStart', []);
		funkin.play.GameOverSubState.findSounds();
		FlxG.sound.music.loadEmbedded(funkin.Paths.ofAnyMod('music/$loopSoundName', () -> Paths.streamMusic(loopSoundName)), true);

		if(characterName == 'pico-dead' && !opponentDeath)
		{
			overlay = new FlxSprite(boyfriend.x + 205, boyfriend.y - 80);
			overlay.frames = Paths.getSparrowAtlas('Pico_Death_Retry');
			overlay.animation.addByPrefix('deathLoop', 'Retry Text Loop', 24, true);
			overlay.animation.addByPrefix('deathConfirm', 'Retry Text Confirm', 24, false);
			overlay.antialiasing = ClientPrefs.data.antialiasing;
			overlayConfirmOffsets.set(250, 200);
			overlay.visible = false;
			add(overlay);

			boyfriend.animation.callback = function(name:String, frameNumber:Int, frameIndex:Int)
			{
				switch(name)
				{
					case 'firstDeath':
						if(frameNumber >= 36 - 1)
						{
							overlay.visible = true;
							overlay.animation.play('deathLoop');
							boyfriend.animation.callback = null;
						}
					default:
						boyfriend.animation.callback = null;
				}
			}

			if(PlayState.instance.gf != null && PlayState.instance.gf.curCharacter == 'nene')
			{
				var neneKnife:FlxSprite = new FlxSprite(boyfriend.x - 450, boyfriend.y - 250);
				neneKnife.frames = Paths.getSparrowAtlas('NeneKnifeToss');
				neneKnife.animation.addByPrefix('anim', 'knife toss', 24, false);
				neneKnife.antialiasing = ClientPrefs.data.antialiasing;
				neneKnife.animation.finishCallback = function(_)
				{
					remove(neneKnife);
					neneKnife.destroy();
				}
				insert(0, neneKnife);
				neneKnife.animation.play('anim', true);
			}
		}

		super.create();
	}

	/**
	 * The zoom the camera goes to little by little, set by V-Slice scripts (see `funkin.play.GameOverSubState.targetCameraZoom`).
	 */
	public var targetCameraZoom:Null<Float> = null;

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		// (V-Slice's: half a second to get most of the way there)
		if(targetCameraZoom != null) FlxG.camera.zoom = flixel.math.FlxMath.lerp(targetCameraZoom, FlxG.camera.zoom, Math.exp(-elapsed * 6));

		PlayState.instance.callOnScripts('onUpdate', [elapsed]);

		// (a character with the rare death and no script for it, like V-Slice's Boyfriend of the car: the usual death after it)
		if(fakingOut && boyfriend.getAnimationName() != 'fakeoutDeath') fakingOut = false;
		else if(fakingOut && boyfriend.isAnimationFinished())
		{
			fakingOut = false;
			funkin.play.GameOverSubState.letExit(this);
			boyfriend.playAnim(deathAnimation('firstDeath'), true);
			FlxG.sound.play(deathSound());
		}

		var justPlayedLoop:Bool = false;
		if (fadingDeath)
		{
			// (the music of the game over starts once the opponent is gone)
			fadingTime += elapsed;
			if(!fadingLooped && fadingTime >= FADE_DEATH_TIME)
			{
				fadingLooped = true;
				justPlayedLoop = true;
			}
		}
		else if (!boyfriend.isAnimationNull() && boyfriend.getAnimationName() == deathAnimation('firstDeath') && boyfriend.isAnimationFinished())
		{
			boyfriend.playAnim(deathAnimation('deathLoop'));
			if(overlay != null && overlay.animation.exists('deathLoop'))
			{
				overlay.visible = true;
				overlay.animation.play('deathLoop');
			}
			justPlayedLoop = true;
		}

		if(!isEnding)
		{

			// ---> ONLINE: TIMER AND MESSAGES <---
			if (backend.NetworkManager.connected) {
				multiplayerDeathTimer += elapsed;
				
				// The winner pressed ENTER on its screen: this one leaves too
				var msgs = backend.NetworkManager.getNewMessages();
				for (msg in msgs) {
					if (msg == "RETURN_TO_LOBBY") {
						endBullshit();
					}
				}

				// After 10 seconds it leaves by itself
				if (multiplayerDeathTimer >= 10) {
					endBullshit(); 
				}
			}
			// ---------------------------

			// (V-Slice scripts can make it wait: the rare death is seen whole)
			var held:Bool = funkin.play.GameOverSubState.holdsExit(this);
			if (controls.ACCEPT && !held)
			{
				endBullshit();
			}
			else if (controls.BACK && !held)
			{
				leaveToMenu();
			}
			else if (justPlayedLoop && playDeathQuote())
			{
				// (a V-Slice character had something to say: see playDeathQuote())
			}
			else if (justPlayedLoop)
			{
				switch(PlayState.curStage) //(the one being played: a "Change Stage" may have changed it)
				{
					case 'tank':
						coolStartDeath(0.2);
						
						var exclude:Array<Int> = [];
						//if(!ClientPrefs.cursing) exclude = [1, 3, 8, 13, 17, 21];
	
						FlxG.sound.play(Paths.sound('jeffGameover/jeffGameover-' + FlxG.random.int(1, 25, exclude)), 1, false, null, true, function() {
							if(!isEnding)
							{
								FlxG.sound.music.fadeIn(0.2, 1, 4);
							}
						});

					default:
						coolStartDeath();
				}
			}
			
			if (FlxG.sound.music.playing)
			{
				Conductor.songPosition = FlxG.sound.music.time;
			}
		}
		PlayState.instance.callOnScripts('onUpdatePost', [elapsed]);
	}

	// ------------------------------------------------------------------------------------------
	// The opponent losing, with Play as Opponent: mods have no death animations for it, so it takes the color of its health icon
	// and fades away in little pieces of that color (and comes back when the song is tried again)
	// ------------------------------------------------------------------------------------------

	static inline final FADE_DEATH_TIME:Float = 2.6;

	/** The one who died is the opponent (Play as Opponent). */
	public var opponentDeath(default, null):Bool = false;
	var fadingDeath:Bool = false;

	/**
	 * The chance, in percent, of V-Slice's rare death (`fakeoutDeath`) when the character has it: one in 4096, like on V-Slice.
	 */
	public static var fakeoutChance:Float = 100 / 4096;
	var fakingOut:Bool = false;
	var fadingTime:Float = 0;
	var fadingLooped:Bool = false;
	var deathColor:FlxColor = FlxColor.WHITE;
	var deathPieces:Array<FlxSprite> = [];

	function startOpponentDeath():Void
	{
		var char:Character = boyfriend;
		if(char.healthColorArray != null && char.healthColorArray.length >= 3)
			deathColor = FlxColor.fromRGB(char.healthColorArray[0], char.healthColorArray[1], char.healthColorArray[2]);

		// the pose of a miss, held there (or the one it was in)
		if(char.hasAnimation('singDOWNmiss')) char.playAnim('singDOWNmiss', true);
		if(char.animation.curAnim != null) char.animation.curAnim.pause();
		char.specialAnim = true;

		FlxG.camera.shake(0.008, 0.35);
		FlxTween.color(char, 0.45, FlxColor.WHITE, deathColor, {ease: FlxEase.quadOut});
		FlxTween.tween(char, {alpha: 0, y: char.y - 40}, 1.8, {ease: FlxEase.quadIn, startDelay: 0.45});

		// little pieces of it going up and away
		var piecesX:Float = char.x;
		var piecesY:Float = char.y;
		var piecesW:Float = Math.max(40, char.width);
		var piecesH:Float = Math.max(40, char.height);
		for (i in 0...46)
		{
			var size:Int = FlxG.random.int(6, 16);
			var piece:FlxSprite = new FlxSprite(piecesX + FlxG.random.float(0.1, 0.9) * piecesW, piecesY + FlxG.random.float(0.1, 0.95) * piecesH);
			piece.makeGraphic(size, size, FlxColor.WHITE);
			piece.color = FlxColor.interpolate(deathColor, FlxColor.WHITE, FlxG.random.float(0, 0.45));
			piece.blend = openfl.display.BlendMode.ADD;
			piece.alpha = 0;
			piece.angle = FlxG.random.float(0, 360);
			piece.angularVelocity = FlxG.random.float(-120, 120);
			add(piece);
			deathPieces.push(piece);

			var delay:Float = 0.35 + FlxG.random.float(0, 1.3);
			var life:Float = FlxG.random.float(0.9, 1.6);
			FlxTween.tween(piece, {alpha: 1}, 0.15, {startDelay: delay, onComplete: function(_)
			{
				piece.velocity.set(FlxG.random.float(-50, 50), -FlxG.random.float(70, 180));
				piece.acceleration.y = -40;
				FlxTween.tween(piece, {alpha: 0}, life, {ease: FlxEase.quadIn});
				FlxTween.tween(piece.scale, {x: 0.2, y: 0.2}, life, {ease: FlxEase.quadIn});
			}});
		}
	}

	// Tried again: it comes back before the song does
	function reviveOpponent():Void
	{
		FlxTween.cancelTweensOf(boyfriend);
		FlxTween.tween(boyfriend, {alpha: 1}, 0.5, {ease: FlxEase.quadOut});
		FlxTween.color(boyfriend, 0.6, deathColor, FlxColor.WHITE, {ease: FlxEase.quadOut});
		for (piece in deathPieces) piece.visible = false;
		if(boyfriend.animation.curAnim != null) boyfriend.animation.curAnim.resume();
	}

	// Back to the menu the song was picked on (BACK, or a V-Slice script's `goBack()`), once
	var leftToMenu:Bool = false;
	public function leaveToMenu():Void
	{
		if(leftToMenu) return;
		leftToMenu = true;
		#if DISCORD_ALLOWED DiscordClient.resetClientID(); #end
		FlxG.camera.visible = false;
		FlxG.sound.music.stop();
		PlayState.deathCounter = 0;
		PlayState.seenCutscene = false;
		PlayState.chartingMode = false;

		// ---> TELLS THE WINNER <---
		var wasMultiplayer:Bool = false;
		if (backend.NetworkManager.connected) {
			wasMultiplayer = true;
			backend.NetworkManager.send("RETURN_TO_LOBBY"); // (tells the winner; the connection stays for the next song)
		}
		// -----------------------------------------

		backend.StickerTransition.prepare();
		Mods.loadTopMod();
		
		// Online it goes back to the lobby; otherwise as usual.
		if (wasMultiplayer)
		{
			backend.StickerTransition.switchState(states.MultiplayerMenuState.lobby());
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
		}
		else if (PlayState.isStoryMode)
		{
			backend.StickerTransition.switchState(new StoryMenuState());
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
		}
		else if (ClientPrefs.data.freeplayStyle == 'V-Slice')
		{
			FreeplayStateVslice.playerDied = true;
			backend.StickerTransition.switchState(new FreeplayStateVslice());
		}
		else
		{
			backend.StickerTransition.switchState(new FreeplayState());
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
		}

		PlayState.instance.callOnScripts('onGameOverConfirm', [false]);
	}

	/**
	 * The name of a death animation ("firstDeath", "deathLoop", "deathConfirm") with the suffix V-Slice scripts give it
	 * (`GameOverSubState.animationSuffix`: a mod's own death on its songs, "firstDeath-combust"), when the character has that one.
	 */
	function deathAnimation(name:String):String
	{
		var suffix:String = funkin.play.GameOverSubState.animationSuffix;
		if(suffix != null && suffix.length > 0 && boyfriend != null && boyfriend.hasAnimation(name + suffix)) return name + suffix;
		return name;
	}

	var isEnding:Bool = false;
	var startMusicPlayed:Bool = false;
	function coolStartDeath(?volume:Float = 1):Void
	{
		#if HSCRIPT_ALLOWED
		// (V-Slice: a music played once first, then the loop)
		var start:String = funkin.play.GameOverSubState.startMusicName;
		if(start != null && !startMusicPlayed)
		{
			startMusicPlayed = true;
			FlxG.sound.music.loadEmbedded(funkin.Paths.ofAnyMod('music/$start', () -> Paths.streamMusic(start)), false);
			FlxG.sound.music.onComplete = function()
			{
				FlxG.sound.music.onComplete = null;
				if(isEnding) return;
				var playing:Float = FlxG.sound.music.volume;
				FlxG.sound.music.loadEmbedded(funkin.Paths.ofAnyMod('music/$loopSoundName', () -> Paths.streamMusic(loopSoundName)), true);
				FlxG.sound.music.play(true);
				FlxG.sound.music.volume = playing;
			};
		}
		#end
		FlxG.sound.music.play(true);
		FlxG.sound.music.volume = volume;
	}

	function endBullshit():Void
	{
		if (!isEnding)
		{
			isEnding = true;
			if(fadingDeath) reviveOpponent();
			else if(boyfriend.hasAnimation(deathAnimation('deathConfirm')))
				boyfriend.playAnim(deathAnimation('deathConfirm'), true);
			else if(boyfriend.hasAnimation(deathAnimation('deathLoop')))
				boyfriend.playAnim(deathAnimation('deathLoop'), true);

			if(overlay != null && overlay.animation.exists('deathConfirm'))
			{
				overlay.visible = true;
				overlay.animation.play('deathConfirm');
				overlay.offset.set(overlayConfirmOffsets.x, overlayConfirmOffsets.y);
			}
			FlxG.sound.music.stop();
			funkin.play.GameOverSubState.findSounds();
			FlxG.sound.play(funkin.Paths.ofAnyMod('music/$endSoundName', () -> Paths.music(endSoundName)));
			
			// ---> ONLINE: TELLS THE OTHER PLAYER BEFORE LEAVING <---
			var wasMultiplayer:Bool = false;
			if (backend.NetworkManager.connected) {
				wasMultiplayer = true;
				backend.NetworkManager.send("RETURN_TO_LOBBY"); // (tells the winner too; the connection stays)
			}
			// --------------------------------------------------------------------

			new FlxTimer().start(0.7, function(tmr:FlxTimer)
			{
				FlxG.camera.fade(FlxColor.BLACK, 2, false, function()
				{
					if (wasMultiplayer) {
						// Lost online: back to the lobby
						backend.StickerTransition.prepare();
						MusicBeatState.switchState(states.MultiplayerMenuState.lobby());
						FlxG.sound.playMusic(Paths.music('freakyMenu'));
					} else {
						// Lost alone: the song starts over
						MusicBeatState.resetState();
					}
				});
			});
			PlayState.instance.callOnScripts('onGameOverConfirm', [true]);
		}
	}

	override function destroy()
	{
		instance = null;
		super.destroy();
	}
}

#if (cpp && sys)
// A worker owns just file names and raw pixels. The main thread takes the
// finished sheets once, without waiting for a read or decode in progress.
private class DeathImages
{
	public final name:String;
	final lock = new sys.thread.Mutex();
	var ready:Array<states.LoadingState.ReadFile> = [];

	public function new(name:String, images:Array<String>)
	{
		this.name = name;
		var files:Array<states.LoadingState.ReadFile> = [];
		for(image in images)
		{
			var key = Language.getFileTranslation('images/$image') + '.png';
			if(Paths.currentTrackedAssets.exists(key)) continue;
			var path = Paths.getPath(key, IMAGE);
			if(path != null && path.toLowerCase().endsWith('.png') && FileSystem.exists(path))
				files.push({key:key, file:path, bytes:null, isSound:false});
		}
		var half = ClientPrefs.data.textureQuality == 'Half';
		if(files.length > 0) sys.thread.Thread.create(() -> decode(files, half));
	}

	function decode(files:Array<states.LoadingState.ReadFile>, half:Bool):Void
	{
		// Bound the decoded sheets kept until death. Large mod atlases and
		// unsupported formats still use the regular loader on demand.
		var remaining = #if mobile 32 #else 128 #end * 1024 * 1024;
		for(item in files)
		{
			lock.acquire();
			var cancelled = ready == null;
			lock.release();
			if(cancelled) return;
			try
			{
				if(FileSystem.stat(item.file).size > remaining) continue;
				var bytes = File.getBytes(item.file);
				if(@:privateAccess LoadingState.imageBytes(bytes, false, false) > remaining) continue;
				item.png = backend.PngDecoder.decode(bytes, half);
				if(item.png == null) continue;
				remaining -= item.png.pixels.length;
			}
			catch(e:Dynamic) continue;
			lock.acquire();
			if(ready != null) ready.push(item);
			lock.release();
		}
	}

	public function take():Array<states.LoadingState.ReadFile>
	{
		lock.acquire();
		var result = ready;
		ready = null;
		lock.release();
		return result;
	}
}
#end
