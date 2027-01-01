package objects;

import backend.animation.PsychAnimationController;

import flixel.util.FlxSort;
import flixel.util.FlxDestroyUtil;

import openfl.utils.AssetType;
import openfl.utils.Assets;
import haxe.Json;

import backend.Song;
import states.stages.objects.TankmenBG;

typedef CharacterFile = {
	var animations:Array<AnimArray>;
	var image:String;
	var scale:Float;
	var sing_duration:Float;
	var healthicon:String;

	var position:Array<Float>;
	var camera_position:Array<Float>;

	var flip_x:Bool;
	var no_antialiasing:Bool;
	var healthbar_colors:Array<Int>;
	var vocals_file:String;
	@:optional var _editor_isPlayer:Null<Bool>;
}

typedef AnimArray = {
	var anim:String;
	var name:String;
	var fps:Int;
	var loop:Bool;
	var indices:Array<Int>;
	var offsets:Array<Int>;
}

#if flxanimate
/**
 * A moment of a texture atlas character, to be drawn again later (see `objects.AtlasGhost`).
 */
typedef AtlasPose = {
	var atlas:FlxAnimate;
	var instance:flxanimate.animate.FlxElement;
	var frame:Int;
	var framerate:Float;
	var animation:String;
	var offset:FlxPoint;
	var loadedAs:Int;
}
#end

class Character extends FlxSprite
{
	/**
	 * In case a character is missing, it will use this on its place
	**/
	public static final DEFAULT_CHARACTER:String = 'bf';

	public var animOffsets:Map<String, Array<Dynamic>>;
	public var debugMode:Bool = false;
	public var extraData:Map<String, Dynamic> = new Map<String, Dynamic>();

	public var isPlayer:Bool = false;
	public var curCharacter:String = DEFAULT_CHARACTER;

	public var holdTimer:Float = 0;

	public var heyTimer:Float = 0;
	public var specialAnim:Bool = false;
	public var animationNotes:Array<Dynamic> = [];
	public var stunned:Bool = false;
	public var singDuration:Float = 4; //Multiplier of how long a character holds the sing pose

	// (V-Slice's name for it: the steps a character holds a note's pose, its file's "singTime")
	public var singTimeSteps(get, set):Float;
	function get_singTimeSteps():Float return singDuration;
	function set_singTimeSteps(value:Float):Float return singDuration = value;
	public var idleSuffix:String = '';
	public var danceIdle:Bool = false; //Character use "danceLeft" and "danceRight" instead of "idle"
	public var skipDance:Bool = false;

	public var healthIcon:String = 'face';
	public var animationsArray:Array<AnimArray> = [];

	public var positionArray:Array<Float> = [0, 0];
	public var cameraPosition:Array<Float> = [0, 0];
	public var healthColorArray:Array<Int> = [255, 0, 0];

	public var missingCharacter:Bool = false;
	public var missingText:FlxText;

	/**
	 * A V-Slice song whose character doesn't exist just has none ("opponent": "none"): it's never drawn, whatever scripts do to it.
	 */
	public var absent:Bool = false;
	public var hasMissAnimations:Bool = false;
	public var vocalsFile:String = '';
	public var isVSlice:Bool = false; //Converted from a V-Slice (Polymod) mod, PlayState places these by their feet

	//Used on Character Editor
	public var imageFile:String = '';
	public var jsonScale:Float = 1;
	public var noAntialiasing:Bool = false;
	public var originalFlipX:Bool = false;
	public var editorIsPlayer:Null<Bool> = null;

	public function new(x:Float, y:Float, ?character:String = 'bf', ?isPlayer:Bool = false)
	{
		super(x, y);
		zIndex = 0;

		animation = new PsychAnimationController(this);

		animOffsets = new Map<String, Array<Dynamic>>();
		this.isPlayer = isPlayer;
		changeCharacter(character);
		
		switch(curCharacter)
		{
			case 'pico-speaker':
				skipDance = true;
				loadMappedAnims();
				playAnim("shoot1");
			case 'pico-blazin', 'darnell-blazin':
				skipDance = true;
		}
	}

	/**
	 * If there's a character with this name: a Psych file, one of a V-Slice mod or one of V-Slice's base game.
	 */
	public static function characterExists(character:String):Bool
	{
		if(character == null || character.trim().length < 1) return false;
		#if MODS_ALLOWED
		if(FileSystem.exists(Paths.getPath('characters/$character.json', TEXT))) return true;
		return PolymodCompat.getSongCharacterFile(character, false, null) != null;
		#else
		return Assets.exists(Paths.getPath('characters/$character.json', TEXT));
		#end
	}

	public function changeCharacter(character:String)
	{
		animationsArray = [];
		animOffsets = [];
		curCharacter = character;
		var characterPath:String = 'characters/$character.json';

		var path:String = Paths.getPath(characterPath, TEXT);

		// Characters of a Polymod mod come in the V-Slice format, they get converted to the same data a Psych .json has
		var vsliceFile:Dynamic = null;
		#if MODS_ALLOWED
		// (the mod's, V-Slice's base game's or another mod's, see PolymodCompat.getSongCharacterFile())
		vsliceFile = PolymodCompat.getSongCharacterFile(character, isPlayer, path);
		#end
		isVSlice = (vsliceFile != null);

		#if MODS_ALLOWED
		if (!isVSlice && !FileSystem.exists(path))
		#else
		if (!Assets.exists(path))
		#end
		{
			path = Paths.getSharedPath('characters/' + DEFAULT_CHARACTER + '.json'); //If a character couldn't be found, change him to BF just to prevent a crash
			missingCharacter = true;
			missingText = new FlxText(0, 0, 300, 'ERROR:\n$character.json', 16);
			missingText.alignment = CENTER;
		}

		try
		{
			#if MODS_ALLOWED
			loadCharacterFile(isVSlice ? vsliceFile : Json.parse(File.getContent(path)));
			#else
			loadCharacterFile(Json.parse(Assets.getText(path)));
			#end
		}
		catch(e:Dynamic)
		{
			trace('Error loading character file of "$character": $e');
		}
		setUpAnimations();
	}

	/**
	 * Loads the character again out of a file's data, the one of `changeCharacter()` changed: what the Character Editor does, so what it
	 * shows (the size of the character, the middle the camera looks at) is what the song is going to have.
	 */
	public function reloadFile(json:Dynamic):Void
	{
		#if flxanimate
		destroyExtraAtlases();
		if(atlas != null)
		{
			separateAtlas(atlas);
			atlas.destroy();
		}
		atlas = mainAtlas = null;
		#end

		animOffsets = [];
		loadCharacterFile(json);

		var debug:Bool = debugMode;
		debugMode = false; //(or it doesn't dance, and a V-Slice character's size is the one of its idle)
		setUpAnimations();
		debugMode = debug;
	}

	/**
	 * The data the character was loaded from (its file's, or what a V-Slice one was converted to).
	 */
	public var fileData(default, null):Dynamic = null;

	function setUpAnimations():Void
	{
		skipDance = false;
		hasMissAnimations = hasAnimation('singLEFTmiss') || hasAnimation('singDOWNmiss') || hasAnimation('singUPmiss') || hasAnimation('singRIGHTmiss');
		recalculateDanceIdle();
		dance();

		// (the size of a V-Slice texture atlas is the one of what it's playing, which is its idle now)
		if(placedByCorner) updateHitbox();
	}

	/**
	 * Puts the character on the player's side (or takes it off), the way V-Slice's `Stage.addCharacter()` does: it's turned around,
	 * and gets what its file has for that side (where the camera looks at it, the colors of the health bar). It was made all over
	 * again (`changeCharacter()`), which is what the editor does: a script that makes a character and adds it as the player
	 * (a mod changing the stage in the middle of a song makes Boyfriend again every time) froze the game for both of its loads.
	 */
	public function setPlayerSide(value:Bool):Void
	{
		if(isPlayer == value) return;
		isPlayer = value;
		flipX = (originalFlipX != isPlayer);

		#if MODS_ALLOWED
		// (a V-Slice character's file is made for the side it's on, see `VSliceConvert.convertCharacter()`)
		if(!isVSlice || missingCharacter) return;
		var json:Dynamic = PolymodCompat.getSongCharacterFile(curCharacter, isPlayer, Paths.getPath('characters/$curCharacter.json', TEXT));
		if(json == null) return;
		if(json.camera_position != null) cameraPosition = json.camera_position;
		if(json.healthbar_colors != null && json.healthbar_colors.length > 2) healthColorArray = json.healthbar_colors;
		#end
	}

	public function loadCharacterFile(json:Dynamic)
	{
		fileData = json;
		#if flxanimate atlasLoads++; #end
		isAnimateAtlas = false;
		sheetAnimations = null;
		alternates = null;
		placedByCorner = false;
		hitboxOffsetX = 0;
		hitboxOffsetY = 0;
		#if flxanimate
		destroyExtraAtlases();
		#end

		#if flxanimate
		var animToFind:String = Paths.getPath('images/' + json.image + '/Animation.json', TEXT);
		var vsliceAtlas:Dynamic = Reflect.field(json, 'vsliceAtlas');
		if (vsliceAtlas != null) isAnimateAtlas = (vsliceAtlas == true);
		else if (#if MODS_ALLOWED FileSystem.exists(animToFind) || #end Assets.exists(animToFind))
			isAnimateAtlas = true;
		#end

		scale.set(1, 1);
		updateHitbox();

		if(!isAnimateAtlas)
		{
			frames = isVSlice ? Paths.getVSliceMultiAtlas(json.image.split(',')) : Paths.getMultiAtlas(json.image.split(','));
		}
		#if flxanimate
		else
		{
			atlas = new FlxAnimate();
			atlas.showPivot = false;
			try
			{
				Paths.loadAnimateAtlas(atlas, json.image);
			}
			catch(e:haxe.Exception)
			{
				FlxG.log.warn('Could not load atlas ${json.image}: $e');
				trace(e.stack);
			}
			if(atlas.anim == null || atlas.anim.symbolDictionary == null || atlas.anim.stageInstance == null)
			{
				// (its atlas isn't there: nothing is drawn, like a spritesheet that isn't. Playing an animation of an empty atlas closed the game)
				trace('The atlas "${json.image}" of the character "$curCharacter" was not found');
				atlas = FlxDestroyUtil.destroy(atlas);
				isAnimateAtlas = false;
			}
		}
		if(isAnimateAtlas)
		{
			mainAtlas = atlas;
			loadSheetFrames(json.animations);

			// V-Slice's texture atlases are placed and flipped by the box of what they play: see `placedByCorner`
			if(isVSlice)
			{
				placedByCorner = true;
				atlasOnDocument = (Reflect.field(json, 'applyStageMatrix') == true);
				useRenderTexture = (Reflect.field(json, 'useRenderTexture') == true);
				atlas.labelsOnDocument = atlasOnDocument;
			}
		}
		#end

		// (see `placedByCorner`)
		if(isVSlice) placedByCorner = true;

		imageFile = json.image;
		jsonScale = json.scale;
		if(json.scale != 1) {
			scale.set(jsonScale, jsonScale);
			updateHitbox();
		}

		// positioning
		positionArray = json.position;
		if(isVSlice)
		{
			offsetsGlobalX = positionArray[0];
			offsetsGlobalY = positionArray[1];

			// (V-Slice's: as often as the file says, every beat when it says nothing, and 0 is never by itself)
			var every:Null<Float> = Reflect.field(json, 'danceEvery');
			if(every == null) every = 1;
			noBeatDance = (every <= 0);
			danceEveryNumBeats = Std.int(Math.max(1, Math.round(every)));
			danceRateFromFile = true;
		}
		else if(danceRateFromFile)
		{
			// (a Psych character in the place of a V-Slice one: Psych's own rule, see `recalculateDanceIdle()`)
			danceRateFromFile = noBeatDance = false;
			settingCharacterUp = true;
		}
		cameraPosition = json.camera_position;

		// data
		healthIcon = json.healthicon;
		var vsliceIcon:Dynamic = Reflect.field(json, 'vsliceIcon');
		if(vsliceIcon != null) HealthIcon.useVSliceSize(healthIcon, vsliceIcon.isPixel == true, vsliceIcon.scale);
		vsliceIconData = vsliceIcon;
		singDuration = json.sing_duration;
		flipX = (json.flip_x != isPlayer);
		healthColorArray = (json.healthbar_colors != null && json.healthbar_colors.length > 2) ? json.healthbar_colors : [161, 161, 161];
		vocalsFile = json.vocals_file != null ? json.vocals_file : '';
		originalFlipX = (json.flip_x == true);
		editorIsPlayer = json._editor_isPlayer;

		// antialiasing
		noAntialiasing = (json.no_antialiasing == true);
		antialiasing = ClientPrefs.data.antialiasing ? !noAntialiasing : false;

		// animations
		animationsArray = json.animations;
		if(animationsArray != null && animationsArray.length > 0) {
			for (anim in animationsArray) {
				var animAnim:String = '' + anim.anim;
				var animName:String = '' + anim.name;
				var animFps:Int = anim.fps;
				var animLoop:Bool = !!anim.loop; //Bruh
				var animIndices:Array<Int> = anim.indices;

				if(!isAnimateAtlas)
				{
					// (V-Slice characters can have animations mirrored on their own)
					var animFlipX:Bool = (Reflect.field(anim, 'flipX') == true);
					var animFlipY:Bool = (Reflect.field(anim, 'flipY') == true);
					if(animIndices != null && animIndices.length > 0)
						animation.addByIndices(animAnim, animName, animIndices, "", animFps, animLoop, animFlipX, animFlipY);
					else
						animation.addByPrefix(animAnim, animName, animFps, animLoop, animFlipX, animFlipY);
				}
				#if flxanimate
				else
				{
					// (one of a spritesheet: see `sheetAnimations`)
					var sheet:String = Reflect.field(anim, 'sheet');
					if(sheet != null && sheet.length > 0)
					{
						if(sheetAnimations == null) continue; //its spritesheet wasn't found
						var animFlipX:Bool = (Reflect.field(anim, 'flipX') == true);
						var animFlipY:Bool = (Reflect.field(anim, 'flipY') == true);
						if(animIndices != null && animIndices.length > 0)
							animation.addByIndices(animAnim, animName, animIndices, "", animFps, animLoop, animFlipX, animFlipY);
						else
							animation.addByPrefix(animAnim, animName, animFps, animLoop, animFlipX, animFlipY);
						if(!animation.exists(animAnim)) continue;
						sheetAnimations.set(animAnim, true);
						if(anim.offsets != null && anim.offsets.length > 1) addOffset(anim.anim, anim.offsets[0], anim.offsets[1]);
						else addOffset(anim.anim, 0, 0);
						continue;
					}

					// Animations that are on another atlas (V-Slice's "multianimateatlas" characters): the character has one more atlas for each,
					// and shows the one that has what it's playing
					var target:FlxAnimate = atlas;
					var otherImage:String = Reflect.field(anim, 'atlas');
					if(otherImage != null && otherImage.length > 0 && otherImage != json.image)
					{
						target = getExtraAtlas(otherImage);
						if(target == null) continue; //its files weren't found: the character doesn't have the animation
						animationAtlases.set(animAnim, target);
					}

					// V-Slice joins all the atlases of a "multi" character into one: an animation that doesn't say which one it's on is
					// found on any of them. Here, when the main one doesn't have it, it's looked for on the others the character has
					// (QT Rewired's Boyfriend dances with his other atlas's "dance" at the end of Blissful: he was left on his idle)
					if(target == atlas && !target.hasSymbol(animName) && !target.hasFrameLabel(animName))
					{
						for (other in animationsArray)
						{
							var otherAtlas:String = Reflect.field(other, 'atlas');
							if(otherAtlas == null || otherAtlas.length < 1 || otherAtlas == json.image) continue;
							var candidate:FlxAnimate = getExtraAtlas(otherAtlas);
							if(candidate != null && (candidate.hasSymbol(animName) || candidate.hasFrameLabel(animName)))
							{
								target = candidate;
								animationAtlases.set(animAnim, target);
								break;
							}
						}
					}

					// V-Slice atlases have their animations as frame labels of the main timeline instead of one symbol for each
					var isFrameLabel:Bool = (Reflect.field(anim, 'frameLabel') == true) || (!target.hasSymbol(animName) && target.hasFrameLabel(animName));
					if(isFrameLabel && target.addAnimByFrameLabel(animAnim, animName, animFps, animLoop, animIndices))
					{
						//added as a frame label
					}
					else if(animIndices != null && animIndices.length > 0)
					{
						target.anim.addBySymbolIndices(animAnim, animName, animIndices, animFps, animLoop);
						target.animationSources.set(animAnim, animName);
					}
					else
						target.anim.addBySymbol(animAnim, flxanimate.PsychFlxAnimate.symbolQuery(target.anim, animName), animFps, animLoop);
				}
				#end

				if(anim.offsets != null && anim.offsets.length > 1) addOffset(anim.anim, anim.offsets[0], anim.offsets[1]);
				else addOffset(anim.anim, 0, 0);
			}
		}
		#if flxanimate
		if(isAnimateAtlas) copyAtlasValues();
		#end
		//trace('Loaded file to character ' + curCharacter);
	}

	/**
	 * Functions of the character that the V-Slice script attached to it has its own version of (see backend.VSliceScripts.loadCharacterScripts()),
	 * out of the ones that are sent to it: "update", "dance" and "playAnimation". Null for everyone else.
	 */
	public var scriptOverrides:Array<String> = null;

	// What playAnim() was asked for when it goes through the script's `playAnimation()`, which doesn't know about either
	var _engineAnimation:Bool = false;
	var _engineFrame:Int = 0;

	override function update(elapsed:Float)
	{
		var timing:Bool = backend.FrameProfile.enabled;
		var began:Float = timing ? haxe.Timer.stamp() : 0;
		#if HSCRIPT_ALLOWED
		if(scriptOverrides != null && scriptOverrides.contains('update') && backend.VSliceScripts.callOverride(this, 'update', [elapsed]))
		{
			if(timing) backend.FrameProfile.since('      $curCharacter: script update', began);
			return;
		}
		#end
		if(timing) { backend.FrameProfile.since('      $curCharacter: script', began); began = haxe.Timer.stamp(); }

		#if cpp
		var memoryBefore:Float = (timing && isAnimateAtlas) ? cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE) : 0;
		#end
		if(isAnimateAtlas) atlas.update(elapsed);
		if(timing)
		{
			var took:Float = (haxe.Timer.stamp() - began) * 1000;
			backend.FrameProfile.since('      $curCharacter: atlas', began);
			if(isAnimateAtlas)
			{
				// (what it costs on a frame the garbage collector didn't stop, and the memory it took)
				if(took < 100) backend.FrameProfile.amount('$curCharacter atlas ms on normal frames x1000', took * 1000);
				else backend.FrameProfile.count('$curCharacter atlas slow frames');
				#if cpp
				var allocated:Float = cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE) - memoryBefore;
				if(allocated > 0) backend.FrameProfile.amount('$curCharacter atlas KB allocated', allocated / 1024);
				#end
			}
			began = haxe.Timer.stamp();
		}

		if(debugMode || (!isAnimateAtlas && animation.curAnim == null) || (isAnimateAtlas && (atlas.anim.curInstance == null || atlas.anim.curSymbol == null)))
		{
			super.update(elapsed);
			return;
		}

		if(heyTimer > 0)
		{
			var rate:Float = (PlayState.instance != null ? PlayState.instance.playbackRate : 1.0);
			heyTimer -= elapsed * rate;
			if(heyTimer <= 0)
			{
				var anim:String = getAnimationName();
				if(specialAnim && (anim == 'hey' || anim == 'cheer'))
				{
					specialAnim = false;
					dance();
				}
				heyTimer = 0;
			}
		}
		else if(specialAnim && isAnimationFinished())
		{
			specialAnim = false;
			// (V-Slice's characters only let other animations play again: their "-hold" one goes on below, and they dance on the next beat.
			// Dancing right away cut that "-hold" one, the pose a script held a character in)
			if(!isVSlice) dance();
		}
		else if (getAnimationName().endsWith('miss') && isAnimationFinished())
		{
			dance();
			finishAnimation();
		}

		switch(curCharacter)
		{
			case 'pico-speaker':
				if(animationNotes.length > 0 && Conductor.songPosition > animationNotes[0][0])
				{
					var noteData:Int = 1;
					if(animationNotes[0][1] > 2) noteData = 3;

					noteData += FlxG.random.int(0, 1);
					playAnim('shoot' + noteData, true);
					animationNotes.shift();
				}
				if(isAnimationFinished()) playAnim(getAnimationName(), false, false, animation.curAnim.frames.length - 3);
		}

		if (isSinging()) holdTimer += elapsed;
		else if(isPlayer || isVSlice) holdTimer = 0;

		// (only after singing, like on V-Slice: a character whose sing time is 0, SKYREBORN's Nene of Manifest, danced again on every frame)
		if (!isPlayer && holdTimer > 0 && holdTimer >= Conductor.stepCrochet * (0.0011 #if FLX_PITCH / (FlxG.sound.music != null ? FlxG.sound.music.pitch : 1) #end) * singDuration)
		{
			stopSinging();
			holdTimer = 0;
		}

		var name:String = getAnimationName();
		// (Psych's: an animation with a "-loop" one goes on with it. V-Slice has no such thing, and its characters' "-loop" animations are for
		// their scripts: the Girlfriend of a mod dodging a bullet went on with her "dodge-loop" forever, and never danced again)
		if(!isVSlice && isAnimationFinished() && hasAnimation('$name-loop'))
			playAnim('$name-loop');
		// (V-Slice: an animation with a "-hold" one goes on with it once it's done, the parents' singing keeps their eyes flickering)
		else if(isVSlice && name != null && isAnimationFinished() && !name.endsWith('-hold') && hasAnimation('$name-hold'))
			playAnim('$name-hold');
		// (V-Slice's `onAnimationFinished()`: a "-end" animation that isn't of the idle, and the girlfriend's "combo" and "drop" ones, go back
		// to dancing as soon as they're done, not on the next beat)
		else if(isVSlice && name != null && isAnimationFinished() && !specialAnim
			&& ((name.endsWith('-end') && !name.startsWith('idle') && !name.startsWith('dance')) || name.startsWith('combo') || name.startsWith('drop')))
			dance(true);
		if(timing) { backend.FrameProfile.since('      $curCharacter: logic', began); began = haxe.Timer.stamp(); }

		super.update(elapsed);
		if(timing) backend.FrameProfile.since('      $curCharacter: sprite update', began);
	}

	inline public function isAnimationNull():Bool
	{
		return !isAnimateAtlas ? (animation.curAnim == null) : (atlas.anim.curInstance == null || atlas.anim.curSymbol == null);
	}

	var _lastPlayedAnimation:String;
	inline public function getAnimationName():String
	{
		return _lastPlayedAnimation;
	}

	public function isAnimationFinished():Bool
	{
		if(isAnimationNull()) return false;
		return !isAnimateAtlas ? animation.curAnim.finished : atlas.anim.finished;
	}

	public function finishAnimation():Void
	{
		if(isAnimationNull()) return;

		if(!isAnimateAtlas) animation.curAnim.finish();
		else atlas.anim.curFrame = atlas.anim.length - 1;
	}

	public function hasAnimation(anim:String):Bool
	{
		return animOffsets.exists(anim);
	}

	// ------------------------------------------------------------------------------------------
	// Names V-Slice scripts know these things by, see backend.VSliceScripts
	// ------------------------------------------------------------------------------------------

	public var characterId(get, never):String;
	function get_characterId():String return curCharacter;

	public var characterName(get, never):String;
	function get_characterName():String return curCharacter;

	/**
	 * Which place it takes on the song: "bf", "dad", "gf" or "other" (the values of V-Slice's `CharacterType`).
	 */
	public var characterType:String = 'other';

	/**
	 * The offsets of the character's file. V-Slice moves the character by them every time it's drawn, so scripts can change them
	 * whenever they want (`character.globalOffsets[1] = 440`), see `syncGlobalOffsets()`.
	 */
	public var globalOffsets(get, set):Array<Float>;
	function get_globalOffsets():Array<Float> return positionArray;
	function set_globalOffsets(value:Array<Float>):Array<Float>
	{
		if(value != null && value.length > 1) positionArray = value;
		return positionArray;
	}

	// The global offsets that are part of the animations' offsets right now (see backend.VSliceConvert.convertCharacter())
	var offsetsGlobalX:Float = 0;
	var offsetsGlobalY:Float = 0;

	// V-Slice draws a character moved by "(animOffsets - globalOffsets) * scale". Here that's in the animations' offsets since the
	// file was loaded, so when a script changes the global offsets the animations' follow (Vs Impostor's pets, which give themselves
	// other ones than their file's, were 350 pixels too low). The Character Editor moves them on its own
	function syncGlobalOffsets():Void
	{
		if(!isVSlice || debugMode) return;

		final moveX:Float = (positionArray[0] - offsetsGlobalX) * scale.x;
		final moveY:Float = (positionArray[1] - offsetsGlobalY) * scale.y;
		if(moveX == 0 && moveY == 0) return;

		offsetsGlobalX = positionArray[0];
		offsetsGlobalY = positionArray[1];
		for (name => offsets in animOffsets)
		{
			offsets[0] = offsets[0] - moveX;
			offsets[1] = offsets[1] - moveY;
		}
		offset.subtract(moveX, moveY);
	}

	/**
	 * Where the stage put it, `resetCharacter()` takes it back there.
	 */
	public var homePosition:FlxPoint = null;

	/**
	 * Puts the character back where it started, dancing.
	 */
	public function resetCharacter(resetCamera:Bool = true):Void
	{
		if(homePosition != null) setPosition(homePosition.x, homePosition.y);
		if(resetCamera) resetCameraFocusPoint();

		specialAnim = false;
		holdTimer = 0;
		heyTimer = 0;
		dance();
	}

	// False while an animation that asked not to be interrupted is playing, which is Psych's `specialAnim`
	public var canPlayOtherAnims(get, set):Bool;
	function get_canPlayOtherAnims():Bool return !specialAnim;
	function set_canPlayOtherAnims(value:Bool):Bool
	{
		specialAnim = !value;
		return value;
	}

	/**
	 * Animations (by how their names start) that scripts can play over one that asked not to be interrupted.
	 */
	public var ignoreExclusionPref:Array<String> = ['sing'];

	/**
	 * V-Slice's rule (`Bopper.playAnimation()`): while an animation that asked not to be interrupted is playing (`canPlayOtherAnims`
	 * false), only the ones whose names start like an entry of `ignoreExclusionPref`, or the same one again, can be played. Scripts empty
	 * that list for a moment to keep a character from singing a note someone else sings (a "gf-sing" note: Girlfriend sings it, the
	 * opponent sang along). The list starts as "sing", so a note still makes a character sing over Psych's special animations.
	 */
	public function animationBlocked(name:String, restart:Bool = true):Bool
	{
		if(!specialAnim || (restart && getCurrentAnimation() == name)) return false;
		if(ignoreExclusionPref != null)
			for (entry in ignoreExclusionPref)
				if(entry != null && name.startsWith(entry))
					return false;
		return true;
	}

	/**
	 * Puts the offsets of an animation on the character (V-Slice's `applyAnimationOffsets()`), for scripts that play one through
	 * `animation.play()` and then ask for its offsets.
	 */
	public function applyAnimationOffsets(name:String):Void
	{
		if(!hasAnimation(name)) return;

		placeAnimationOffset(animOffsets.get(name));
	}

	public function playAnimation(name:String, restart:Bool = false, ignoreOther:Bool = false, reversed:Bool = false):Void
	{
		name = correctAnimationName(name);
		if(name == null) return;

		// (the ones the engine itself plays were already decided by it: see playAnim())
		var frame:Int = 0;
		if(_engineAnimation)
		{
			frame = _engineFrame;
			_engineAnimation = false;
			_engineFrame = 0;
		}
		else if(animationBlocked(name, restart)) return;

		playAnim(name, restart, reversed, frame);
		if(ignoreOther) specialAnim = true; //nothing else gets to play until it's over
	}

	/**
	 * Makes the icon of a side of the health bar this character's (V-Slice's `BaseCharacter.initHealthIcon()`, which scripts call
	 * after putting a character in the place of another).
	 */
	public function initHealthIcon(isOpponent:Bool):Void
	{
		var game:states.PlayState = states.PlayState.instance;
		if(game == null) return;

		var icon:HealthIcon = isOpponent ? game.iconP2 : game.iconP1;
		if(icon == null || healthIcon == null) return;
		if(!icon.positionsItself)
		{
			icon.changeIcon(healthIcon);
			return;
		}
		// A V-Slice icon (a script's, in the place of the song's: see funkin.play.components.HealthIcon) gets the character's whole
		// look, like on V-Slice, and the player's is turned to look the other way
		var data:Dynamic = vsliceIconData;
		icon.configure({
			id: healthIcon,
			scale: (data != null && data.scale != null) ? data.scale : 1,
			isPixel: data != null && data.isPixel == true,
			flipX: data != null && data.flipX == true,
			offsets: (data != null) ? data.offsets : null
		});
		if(!isOpponent) icon.flipX = !icon.flipX;
	}

	/**
	 * The icon's data of a V-Slice character (`{isPixel, scale, flipX, offsets}`), null for the others.
	 */
	public var vsliceIconData:Dynamic = null;

	/**
	 * The animation that's played when this one is asked for: itself if the character has it, otherwise the same name without
	 * what comes after its last dash, as many times as it takes ("singLEFT-alt" plays "singLEFT"). Null if there's none.
	 * It's V-Slice's rule (`Bopper.correctAnimationName()`), and its scripts count on it: the bloody Tankman asks for all of
	 * his animations with "-bloody" at the end, the ones he only has without it included.
	 */
	public function correctAnimationName(name:String):String
	{
		while(name != null && !hasAnimation(name))
		{
			var dash:Int = name.lastIndexOf('-');
			if(dash < 0) return null;
			name = name.substring(0, dash);
		}
		return name;
	}

	/**
	 * V-Slice's: the character is told about a note being hit, and sings it if it's on its side. Scripts call it (VS Vamp's own scoring
	 * has the player sing its hits with it; its player on Vivacious has no script, and it wasn't there). A character with a V-Slice
	 * script of its own goes through it, see `funkin.play.character.BaseCharacter.onNoteHit()`.
	 */
	public function onNoteHit(event:funkin.modding.events.ScriptEvent.HitNoteScriptEvent):Void
	{
		#if HSCRIPT_ALLOWED
		var script = hxc.HxcRuntime.getInstance(this);
		var base:funkin.play.character.BaseCharacter = (script != null) ? Std.downcast(script.mixin, funkin.play.character.BaseCharacter) : null;
		if(base != null)
		{
			base.onNoteHit(event);
			return;
		}
		#end
		funkin.play.character.BaseCharacter.singHit(this, event);
	}

	/**
	 * Plays the animation of singing to a direction (0 to 3: left, down, up and right), or of missing it.
	 */
	public function playSingAnimation(dir:Dynamic, miss:Bool = false, ?suffix:String = ''):Void
	{
		var names:Array<String> = ['singLEFT', 'singDOWN', 'singUP', 'singRIGHT'];
		var index:Int = Std.isOfType(dir, Int) ? dir : names.indexOf('sing' + Std.string(dir).toUpperCase());
		if(index < 0 || index >= names.length) return;

		if(singByScript(index, miss, suffix)) return;

		// (V-Slice gives the suffix without its dash: "singLEFT-(suffix)")
		if(suffix == null) suffix = '';
		if(suffix.length > 0 && !suffix.startsWith('-')) suffix = '-' + suffix;

		var name:String = names[index] + (miss ? 'miss' : '') + suffix;
		// (a suffix the character has no animation for is left out, like V-Slice's `correctAnimationName()`)
		if(suffix.length > 0)
			while (!hasAnimation(name) && name.lastIndexOf('-') > 0) name = name.substr(0, name.lastIndexOf('-'));
		if(!hasAnimation(name) || animationBlocked(name)) return;

		playAnim(name, true);
		holdTimer = 0;
	}

	/**
	 * Has the character's V-Slice script sing to a direction with its own `playSingAnimation()`, if it has one: V-Slice's
	 * characters sing every note through that function, and scripts replace it to pick another animation (Vs Impostor's
	 * Lights Down sings the black and white poses only after the lights go out). False if there's no such script.
	 */
	public function singByScript(dir:Int, miss:Bool = false, ?suffix:String = ''):Bool
	{
		#if HSCRIPT_ALLOWED
		if(scriptOverrides == null || !scriptOverrides.contains('playSingAnimation')) return false;

		// (the scripts get the suffix the way V-Slice gives it, without its dash)
		if(suffix == null) suffix = '';
		if(suffix.startsWith('-')) suffix = suffix.substr(1);
		return backend.VSliceScripts.callOverride(this, 'playSingAnimation', [dir, miss, suffix]);
		#else
		return false;
		#end
	}

	/**
	 * If the character is singing: a "sing" animation, but on V-Slice characters not the "-end" one it does when it's done singing
	 * (like V-Slice's).
	 */
	public function isSinging():Bool
	{
		var name:String = getAnimationName();
		if(name == null || !name.startsWith('sing')) return false;
		return !(isVSlice && name.endsWith('-end'));
	}

	// More of V-Slice's names for what Psych's characters call something else

	public var debug(get, set):Bool;
	function get_debug():Bool return debugMode;
	function set_debug(value:Bool):Bool return debugMode = value;

	public var hasDanced(get, set):Bool;
	function get_hasDanced():Bool return danced;
	function set_hasDanced(value:Bool):Bool return danced = value;

	// Beats between each time the character dances, 0 to not do it by itself
	public var danceEvery(get, set):Float;
	function get_danceEvery():Float return (skipDance || noBeatDance) ? 0 : danceEveryNumBeats;
	function set_danceEvery(value:Float):Float
	{
		noBeatDance = false;
		skipDance = (value <= 0);
		if(value > 0) danceEveryNumBeats = Std.int(Math.max(1, Math.round(value)));
		return value;
	}

	// If the rate is the one of a V-Slice file, and if that file has the character not dance to the beat by itself
	// (it still goes back to its idle after singing, which is why this isn't `skipDance`)
	var danceRateFromFile:Bool = false;
	var noBeatDance:Bool = false;

	public var shouldBop:Bool = true;

	/**
	 * The stage the character is on, as V-Slice scripts know it. Null outside of the songs of V-Slice mods.
	 */
	public var currentStage(get, set):funkin.play.stage.Stage;
	var givenStage:funkin.play.stage.Stage = null; //(by a script that puts the character on the stage by itself)
	function get_currentStage():funkin.play.stage.Stage
	{
		if(givenStage != null) return givenStage;
		var game:funkin.play.PlayState = funkin.play.PlayState.instance;
		return (game != null) ? game.currentStage : null;
	}
	function set_currentStage(value:funkin.play.stage.Stage):funkin.play.stage.Stage return givenStage = value;

	/**
	 * Who the character is on a V-Slice stage: "bf", "dad" or "gf", given by the stage when it gets them. Null for the others.
	 */
	public var name:String = null;

	public var originalPosition(get, set):FlxPoint;
	function get_originalPosition():FlxPoint
	{
		if(homePosition == null) homePosition = FlxPoint.get(x, y);
		return homePosition;
	}
	function set_originalPosition(value:FlxPoint):FlxPoint
	{
		if(value == null) return homePosition;
		if(homePosition == null) homePosition = FlxPoint.get();
		homePosition.set(value.x, value.y);
		return homePosition;
	}

	public function resetPosition():Void
	{
		if(homePosition != null) setPosition(homePosition.x, homePosition.y);
	}

	/**
	 * V-Slice's name for the character's position, the top left corner of its box. Stage scripts give it another one to put
	 * a character on its place; the point the camera looks at goes along.
	 */
	public var cornerPosition(get, set):FlxPoint;
	function get_cornerPosition():FlxPoint return FlxPoint.weak(x, y);
	function set_cornerPosition(value:FlxPoint):FlxPoint
	{
		if(value != null) setPosition(value.x, value.y);
		return value;
	}

	/**
	 * Where the character's feet are: the bottom center of its box.
	 */
	public var feetPosition(get, never):FlxPoint;
	function get_feetPosition():FlxPoint
	{
		var feet:FlxPoint = characterOrigin;
		feet.add(x, y);
		return feet;
	}

	/**
	 * The scale the character's file gives it, before what a stage or a script does to it.
	 */
	public function getBaseScale():Float
	{
		return jsonScale;
	}

	// If its file has it facing the other way
	public function getDataFlipX():Bool
	{
		return originalFlipX;
	}

	/**
	 * Makes the character bigger or smaller with its feet staying where they are. The same function V-Slice's characters have,
	 * which also moves them by the offsets of their file every time it's used: scripts count on that.
	 */
	public function setScale(?value:Null<Float>):Void
	{
		if(value == null) value = 1.0;
		syncGlobalOffsets();

		var feet:FlxPoint = feetPosition;
		var before:Float = scale.x;
		scale.set(value, value);

		// V-Slice's animation offsets grow along with the character, here they were given their size when the file was loaded
		if(isVSlice && before != 0 && before != value)
		{
			var ratio:Float = value / before;
			for (name => offsets in animOffsets)
			{
				offsets[0] = offsets[0] * ratio;
				offsets[1] = offsets[1] * ratio;
			}
		}

		if(placedByCorner)
		{
			updateHitbox(); //(the others have no size to update: their sprite grows from its middle, see PlayState's `positionCharacterByFeet()`)
			applyAnimationOffset();
		}

		var feetNow:FlxPoint = characterOrigin;
		x = feet.x - feetNow.x + (isVSlice ? positionArray[0] : 0);
		y = feet.y - feetNow.y + (isVSlice ? positionArray[1] : 0);
	}

	/**
	 * The frames of the symbols of the character's texture atlas that have something on their name, for scripts to put things on them
	 * (see funkin.graphics.SpriteElement). None for the characters that aren't an atlas.
	 */
	public function getFramesWithKeyword(keyword:String):Array<Dynamic>
	{
		var found:Array<Dynamic> = [];
		#if flxanimate
		if(isAnimateAtlas)
			for (each in getAtlases())
				for (keyFrame in each.getFramesWithKeyword(keyword))
					found.push(keyFrame);
		#end
		return found;
	}

	// More of what V-Slice scripts ask of a character

	public var isPixel(get, never):Bool;
	function get_isPixel():Bool return noAntialiasing;

	public var isDead:Bool = false;
	public var tempVocals:Bool = false;
	public var curNoteKind:Dynamic = null;
	// The combos the character has an animation for ("combo50"...), and the lost ones ("drop70"...), smallest first
	public var comboNoteCounts(get, null):Array<Int>;
	function get_comboNoteCounts():Array<Int> return findCountAnimations('combo');
	public var dropNoteCounts(get, null):Array<Int>;
	function get_dropNoteCounts():Array<Int> return findCountAnimations('drop');

	// If the character dances between "danceLeft" and "danceRight" (V-Slice's name for it; scripts turn it on for another dance)
	public var shouldAlternate(get, set):Null<Bool>;
	function get_shouldAlternate():Null<Bool> return (alternates != null) ? alternates : danceIdle;
	function set_shouldAlternate(value:Null<Bool>):Null<Bool>
	{
		alternates = value;
		if(value != null) danceIdle = value;
		else recalculateDanceIdle(); //(V-Slice's: by its animations)
		return value;
	}
	// What a script said about it, which is what goes from then on whatever animations it has. Null without any
	var alternates:Null<Bool> = null;

	public function getHealthIconId():String
	{
		return healthIcon;
	}

	public function listAnimations():Array<String>
	{
		return [for (name in animOffsets.keys()) name];
	}

	// If an animation is more than a single frame
	public function isAnimationDynamic(id:String):Bool
	{
		if(!hasAnimation(id)) return false;
		if(isAnimateAtlas) return true;

		var data = animation.getByName(id);
		return data != null && data.numFrames > 1;
	}

	/**
	 * The offsets of the animations as V-Slice has them: counted before the character's scale and the offsets of its file.
	 */
	public var animationOffsets(get, never):Map<String, Array<Float>>;
	function get_animationOffsets():Map<String, Array<Float>>
	{
		syncGlobalOffsets();
		var list:Map<String, Array<Float>> = [];
		for (name => offsets in animOffsets)
			list.set(name, fromEngineOffset(offsets[0], offsets[1]));
		return list;
	}

	/** The offsets of the animation that's playing, as V-Slice has them (its `animOffsets`). */
	public function playingOffsets():Array<Float>
	{
		syncGlobalOffsets();
		var offsets:Array<Dynamic> = (_lastPlayedAnimation != null) ? animOffsets.get(_lastPlayedAnimation) : null;
		return (offsets != null) ? fromEngineOffset(offsets[0], offsets[1]) : [positionArray[0], positionArray[1]];
	}

	function fromEngineOffset(offsetX:Float, offsetY:Float):Array<Float>
	{
		if(!isVSlice) return [offsetX, offsetY];
		return [((scale.x != 0) ? offsetX / scale.x : offsetX) + positionArray[0], ((scale.y != 0) ? offsetY / scale.y : offsetY) + positionArray[1]];
	}

	public function setAnimationOffsets(name:String, xOffset:Float, yOffset:Float):Void
	{
		if(isVSlice)
		{
			syncGlobalOffsets();
			// (see backend.VSliceConvert.convertCharacter())
			xOffset = (xOffset - positionArray[0]) * scale.x;
			yOffset = (yOffset - positionArray[1]) * scale.y;
		}
		addOffset(name, xOffset, yOffset);
		if(name == _lastPlayedAnimation) applyAnimationOffset();
	}

	// The offset of the animation that's playing, as the sprite's
	function applyAnimationOffset():Void
	{
		var offsets:Array<Dynamic> = (_lastPlayedAnimation != null) ? animOffsets.get(_lastPlayedAnimation) : null;
		if(offsets == null) return;
		placeAnimationOffset(offsets);
	}

	// The sprite's offset for an animation's offsets: those, the corner's (see `placedByCorner`) and what V-Slice scripts put on top
	function placeAnimationOffset(offsets:Array<Dynamic>):Void
	{
		offset.set(offsets[0], offsets[1]);
		if(placedByCorner && !isAnimateAtlas) offset.add(hitboxOffsetX, hitboxOffsetY);
		offset.add(scriptOffsetX, scriptOffsetY);
	}

	// What V-Slice scripts put on the character's offset (see `vsliceOffset`), kept from one animation to the next like there
	var scriptOffsetX:Float = 0;
	var scriptOffsetY:Float = 0;
	var _vsliceOffset:VSliceOffsetPoint = null;

	/**
	 * The character's `offset` as V-Slice's character scripts know it (funkin.play.character.BaseCharacter): there the animations'
	 * offsets are apart from it (the character is drawn moved by "(animOffsets - globalOffsets) * scale" on top of it), it's what
	 * `updateHitbox()` gave it, and what a script puts on it stays while the animations change. Characters that float or shake move it
	 * every frame (`offset.x = baseX + Math.cos(time) * 12`), which here took the place of the offsets of the pose being sung.
	 * Here the sprite's own `offset` has the animation's, this is the rest of it: changing it moves the sprite's by as much.
	 */
	public var vsliceOffset(get, never):FlxPoint;
	function get_vsliceOffset():FlxPoint
	{
		if(_vsliceOffset == null) _vsliceOffset = new VSliceOffsetPoint(this);
		_vsliceOffset.show(cornerOffsetX() + scriptOffsetX, cornerOffsetY() + scriptOffsetY);
		return _vsliceOffset;
	}

	inline function cornerOffsetX():Float return (placedByCorner && !isAnimateAtlas) ? hitboxOffsetX : 0;
	inline function cornerOffsetY():Float return (placedByCorner && !isAnimateAtlas) ? hitboxOffsetY : 0;

	@:allow(objects.VSliceOffsetPoint)
	function vsliceOffsetChanged(newX:Float, newY:Float):Void
	{
		var nextX:Float = newX - cornerOffsetX();
		var nextY:Float = newY - cornerOffsetY();
		offset.add(nextX - scriptOffsetX, nextY - scriptOffsetY);
		scriptOffsetX = nextX;
		scriptOffsetY = nextY;
	}


	// ------------------------------------------------------------------------------------------
	// Setters V-Slice scripts have their own version of
	// ------------------------------------------------------------------------------------------

	#if HSCRIPT_ALLOWED
	// (the "dark" characters of the base game show another character under them as their alpha changes, which a stage does with a tween)
	inline function scriptSets(name:String, value:Dynamic):Bool
	{
		return scriptOverrides != null && scriptOverrides.contains(name) && backend.VSliceScripts.callOverride(this, name, [value]);
	}

	override function set_alpha(value:Float):Float
	{
		return scriptSets('set_alpha', value) ? alpha : super.set_alpha(value);
	}

	override function set_visible(value:Bool):Bool
	{
		return scriptSets('set_visible', value) ? visible : super.set_visible(value);
	}

	override function set_x(value:Float):Float
	{
		if(scriptSets('set_x', value)) return x;
		if(scriptFocus != null) scriptFocus.x += value - x;
		return super.set_x(value);
	}

	override function set_y(value:Float):Float
	{
		if(scriptSets('set_y', value)) return y;
		if(scriptFocus != null) scriptFocus.y += value - y;
		return super.set_y(value);
	}

	override function set_angle(value:Float):Float
	{
		return scriptSets('set_angle', value) ? angle : super.set_angle(value);
	}

	override function set_color(value:FlxColor):Int
	{
		return scriptSets('set_color', value) ? color : super.set_color(value);
	}
	#end

	var forcedAnimationTimer:FlxTimer = null;

	/**
	 * Plays an animation that nothing else gets to interrupt for some seconds.
	 */
	public function forceAnimationForDuration(name:String, duration:Float):Void
	{
		if(!hasAnimation(name)) return;

		if(forcedAnimationTimer != null) forcedAnimationTimer.cancel();
		playAnim(name, true);
		specialAnim = true;
		heyTimer = 0;

		forcedAnimationTimer = new FlxTimer().start(duration, function(_)
		{
			forcedAnimationTimer = null;
			if(!exists || getAnimationName() != name) return;

			specialAnim = false;
			dance();
		});
	}

	/**
	 * Where the character's feet are, from its position: the spot V-Slice's stages place characters by.
	 */
	public var characterOrigin(get, never):FlxPoint;
	function get_characterOrigin():FlxPoint
	{
		if(placedByCorner) return new FlxPoint(width / 2, height); //the same V-Slice has

		#if flxanimate
		var bounds:flixel.math.FlxRect = getAtlasBounds();
		if(bounds != null)
		{
			var point:FlxPoint = new FlxPoint(bounds.x + bounds.width / 2, bounds.y + bounds.height);
			bounds.put();
			return point;
		}
		#end
		return new FlxPoint(frameWidth / 2, frameHeight * (1 + scale.y) / 2);
	}

	public function getCurrentAnimation():String
	{
		return (_lastPlayedAnimation != null) ? _lastPlayedAnimation : '';
	}

	// V-Slice scripts can hold this point and move it independently of the
	// character. Reset it in place, and carry it along when x or y changes.
	var scriptFocus:FlxPoint;
	public var cameraFocusPoint(get, never):FlxPoint;
	function get_cameraFocusPoint():FlxPoint
	{
		if(scriptFocus == null) resetStageCameraFocus();
		return scriptFocus;
	}

	public function resetCameraFocusPoint():Void
	{
		var point:FlxPoint = getCameraCenter();
		if(homePosition != null) point.add(homePosition.x - x, homePosition.y - y);
		if(scriptFocus == null) scriptFocus = FlxPoint.get();
		// VSliceConvert negates the player's horizontal offset for Psych.
		scriptFocus.set(point.x + (isPlayer ? -cameraPosition[0] : cameraPosition[0]), point.y + cameraPosition[1]);
		point.put();
	}

	public function resetStageCameraFocus():Void
	{
		resetCameraFocusPoint();
		var game = PlayState.instance;
		if(game == null) return;
		// The converted stage offsets already compensate for Psych's default framing.
		if(this == game.gf || characterType == 'gf')
			scriptFocus.add(game.girlfriendCameraOffset[0], game.girlfriendCameraOffset[1]);
		else if(isPlayer)
			scriptFocus.add(game.boyfriendCameraOffset[0] - 100, game.boyfriendCameraOffset[1] - 100);
		else if(this == game.dad || characterType == 'dad')
			scriptFocus.add(game.opponentCameraOffset[0] + 150, game.opponentCameraOffset[1] - 100);
	}

	/**
	 * For V-Slice characters: where the middle of the character is, counted from its position. PlayState sets it when it places the character.
	 *
	 * On V-Slice a character is a box that goes up from its feet, and the camera looks at the middle of that box.
	 * The sprite's own middle isn't the same spot here: texture atlases have no size of their own (they're drawn around their position,
	 * not from it), and the other sprites keep the size of the frame they were loaded with.
	 */
	public var focusOffset:FlxPoint = null;

	/**
	 * The point the camera's position on this character is counted from: its middle.
	 */
	public function getCameraCenter():FlxPoint
	{
		if(focusOffset == null) return getMidpoint();
		return FlxPoint.get(x + focusOffset.x, y + focusOffset.y);
	}

	public var animPaused(get, set):Bool;
	private function get_animPaused():Bool
	{
		if(isAnimationNull()) return false;
		return !isAnimateAtlas ? animation.curAnim.paused : !atlas.anim.isPlaying;
	}
	private function set_animPaused(value:Bool):Bool
	{
		if(isAnimationNull()) return value;
		if(!isAnimateAtlas) animation.curAnim.paused = value;
		else
		{
			if(value) atlas.pauseAnimation();
			else atlas.resumeAnimation();
		}

		return value;
	}

	public var danced:Bool = false;

	/**
	 * FOR GF DANCING SHIT
	 */
	/**
	 * If the character can dance on the beat: not while singing, and a V-Slice character's "-end" animation is let finish first.
	 */
	public function canDanceOnBeat():Bool
	{
		var name:String = getAnimationName();
		if(noBeatDance) return false;
		if(name == null) return true;
		if(isVSlice)
		{
			// (V-Slice's `dance()`: not while singing, and what isn't dancing gets to finish)
			if(name.startsWith('sing') && !name.endsWith('-end')) return false;
			return name.startsWith('dance') || name.startsWith('idle') || isAnimationFinished();
		}
		return !name.startsWith('sing');
	}

	/**
	 * Done singing: back to dancing, or on V-Slice characters the animation's "-end" one first if it has one (like V-Slice).
	 */
	public function stopSinging():Void
	{
		if(isVSlice)
		{
			var name:String = getAnimationName();
			if(name != null && name.endsWith('-hold')) name = name.substr(0, name.length - '-hold'.length);
			if(name != null && hasAnimation(name + '-end'))
			{
				playAnim(name + '-end');
				return;
			}
		}
		dance();
	}

	/**
	 * V-Slice's: scripts that put characters of their own on the stage call it on every frame (VS Fliqpy's Battle Within), for
	 * what V-Slice's characters do then (holding a note's pose, then going back to dancing). This character does that in its own
	 * update(), which the stage already calls: nothing more to do here (a character with a script gets the script's instead).
	 */
	public function onUpdate(event:Dynamic):Void {}

	/**
	 * V-Slice's: if the player is holding a note's key (characters keep singing while it's held). VS Fliqpy's songs ask Boyfriend.
	 */
	@:access(states.PlayState)
	public function isHoldingNote(player:Int = 1):Bool
	{
		var game:states.PlayState = states.PlayState.instance;
		if(game == null || player != 1 || game.keysArray == null) return false;
		for (key in game.keysArray)
			if(game.controls.pressed(key)) return true;
		return false;
	}

	/**
	 * V-Slice's: the girlfriend cheering a combo ("combo50"...), when the character has that animation. Scripts that hit notes
	 * themselves ask for it (VS Fliqpy's own Bot Play).
	 */
	public function playComboAnimation(comboCount:Int):Void
	{
		if(hasAnimation('combo$comboCount')) playAnimation('combo$comboCount', true, true);
	}

	/**
	 * V-Slice's: the girlfriend's reaction to a combo that was lost, the highest "drop" animation it reaches ("drop70"...).
	 */
	public function playComboDropAnimation(comboCount:Int):Void
	{
		var best:Int = -1;
		for (count in findCountAnimations('drop'))
			if(comboCount >= count) best = count;
		if(best >= 0) playAnimation('drop$best', true, true);
	}

	/**
	 * The numbers of the character's animations named that way followed by one ("combo50", "drop10"...), smallest first.
	 */
	public function findCountAnimations(prefix:String):Array<Int>
	{
		var result:Array<Int> = [];
		if(animOffsets == null) return result;
		for (name in animOffsets.keys())
		{
			if(!name.startsWith(prefix)) continue;
			var count:Null<Int> = Std.parseInt(name.substr(prefix.length));
			if(count != null && !result.contains(count)) result.push(count);
		}
		result.sort((a, b) -> a - b);
		return result;
	}

	/**
	 * V-Slice's: adds the character's animations again, to the pictures it has now. Giving a sprite other `frames` takes its
	 * animations away: scripts that swap a character's spritesheet call this after it (VS Fliqpy's Massacre). Texture atlas
	 * characters keep theirs.
	 */
	public function buildAnimations():Void
	{
		if(isAnimateAtlas || animationsArray == null || frames == null) return;
		for (anim in animationsArray)
		{
			var animAnim:String = '' + anim.anim;
			var animName:String = '' + anim.name;
			var animIndices:Array<Int> = anim.indices;
			var animFlipX:Bool = (Reflect.field(anim, 'flipX') == true);
			var animFlipY:Bool = (Reflect.field(anim, 'flipY') == true);
			if(animIndices != null && animIndices.length > 0)
				animation.addByIndices(animAnim, animName, animIndices, "", anim.fps, !!anim.loop, animFlipX, animFlipY);
			else
				animation.addByPrefix(animAnim, animName, anim.fps, !!anim.loop, animFlipX, animFlipY);
		}
	}

	public function dance(force:Bool = false)
	{
		if(cantAnimate()) return;
		#if HSCRIPT_ALLOWED
		// V-Slice characters whose script has its own way of dancing: the engine still says when
		if(!debugMode && !skipDance && scriptOverrides != null && scriptOverrides.contains('dance') && backend.VSliceScripts.callOverride(this, 'dance', [force])) return;
		#end

		if (!debugMode && !skipDance && !specialAnim)
		{
			if(danceIdle)
			{
				danced = !danced;

				if (danced)
					playAnim('danceRight' + idleSuffix, force);
				else
					playAnim('danceLeft' + idleSuffix, force);
			}
			else if(isVSlice && alternates == null && hasAnimation('danceLeft' + idleSuffix))
			{
				// (V-Slice's rule: "danceLeft" alone is enough to dance with it, every other time. One with no "idle" either stayed on the
				// pose of its last note)
				danced = !danced;
				if(!danced && hasAnimation('idle' + idleSuffix)) playAnim('idle' + idleSuffix, force);
				else if(danced || !getAnimationName().startsWith('dance')) playAnim('danceLeft' + idleSuffix, force);
			}
			else if(hasAnimation('idle' + idleSuffix))
				playAnim('idle' + idleSuffix, force);
		}
	}

	/**
	 * The `offset` the character has while playing an animation (what playAnim() sets), null if it doesn't have it.
	 */
	public function offsetOf(anim:String):Array<Float>
	{
		if(!hasAnimation(anim) || animOffsets.get(anim) == null) return null;
		var offsets = animOffsets.get(anim);
		var x:Float = offsets[0];
		var y:Float = offsets[1];
		if(placedByCorner && !isAnimateAtlas)
		{
			x += hitboxOffsetX;
			y += hitboxOffsetY;
		}
		return [x, y];
	}

	/**
	 * A character that was destroyed (a script or an event took it away while something still had it), or whose texture atlas didn't
	 * load: there's nothing to play on it. An extra character in that state crashed the song on the countdown's first dance.
	 */
	public function cantAnimate():Bool
	{
		if(animOffsets == null) return true;
		#if flxanimate
		if(isAnimateAtlas) return atlas == null || atlas.anim == null;
		#end
		return animation == null;
	}

	/**
	 * Plays an animation without going through a script's own `playAnimation()` (what V-Slice's `animation.play()` does).
	 */
	public function playAnimDirect(AnimName:String, Force:Bool = false, Reversed:Bool = false, Frame:Int = 0):Void
	{
		var before:Bool = _directAnimation;
		_directAnimation = true;
		playAnim(AnimName, Force, Reversed, Frame);
		_directAnimation = before;
	}
	var _directAnimation:Bool = false;

	public function playAnim(AnimName:String, Force:Bool = false, Reversed:Bool = false, Frame:Int = 0):Void
	{
		if(cantAnimate()) return;
		#if HSCRIPT_ALLOWED
		// On V-Slice everything a character plays goes through `playAnimation()`, which scripts replace to change, follow or stop it.
		// Its own version ends up back here (see backend.VSliceScripts.callOverride())
		if(!_directAnimation && scriptOverrides != null && scriptOverrides.contains('playAnimation'))
		{
			_engineAnimation = true;
			_engineFrame = Frame;
			var done:Bool = backend.VSliceScripts.callOverride(this, 'playAnimation', [AnimName, Force, false, Reversed]);
			_engineAnimation = false;
			_engineFrame = 0;
			if(done) return;
		}
		#end

		specialAnim = false;
		#if flxanimate
		// (an atlas character with animations of a spritesheet is drawn as one while it plays them)
		if(sheetAnimations != null && hasAnimation(AnimName)) showSheet(sheetAnimations.exists(AnimName));
		#end
		if(!isAnimateAtlas)
		{
			animation.play(AnimName, Force, Reversed, Frame);
		}
		else
		{
			#if flxanimate
			if(extraAtlases != null)
			{
				// the atlas that has the animation is the one that's shown
				var other:FlxAnimate = animationAtlases.get(AnimName);
				if(other != null)
				{
					if(!isExtraAtlas(atlas)) mainAtlas = atlas;
					atlas = other;
				}
				else if(mainAtlas != null && isExtraAtlas(atlas)) atlas = mainAtlas;
			}
			#end
			atlas.anim.play(AnimName, Force, Reversed, Frame);
			atlas.update(0);
		}
		_lastPlayedAnimation = AnimName;

		if (hasAnimation(AnimName)) placeAnimationOffset(animOffsets.get(AnimName));
		//else offset.set(0, 0);

		if (curCharacter.startsWith('gf-') || curCharacter == 'gf')
		{
			if (AnimName == 'singLEFT')
				danced = true;

			else if (AnimName == 'singRIGHT')
				danced = false;

			if (AnimName == 'singUP' || AnimName == 'singDOWN')
				danced = !danced;
		}
	}

	function loadMappedAnims():Void
	{
		try
		{
			var songData:SwagSong = Song.getChart('picospeaker', Paths.formatToSongPath(Song.loadedSongName));
			if(songData != null)
				for (section in songData.notes)
					for (songNotes in section.sectionNotes)
						animationNotes.push(songNotes);

			TankmenBG.animationNotes = animationNotes;
			animationNotes.sort(sortAnims);
		}
		catch(e:Dynamic) {}
	}

	function sortAnims(Obj1:Array<Dynamic>, Obj2:Array<Dynamic>):Int
	{
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1[0], Obj2[0]);
	}

	public var danceEveryNumBeats:Int = 2;
	private var settingCharacterUp:Bool = true;
	public function recalculateDanceIdle() {
		var lastDanceIdle:Bool = danceIdle;
		danceIdle = (alternates != null) ? alternates : (hasAnimation('danceLeft' + idleSuffix) && hasAnimation('danceRight' + idleSuffix));

		// (V-Slice characters have theirs from their file, whatever animations they have)
		if(danceRateFromFile)
		{
			settingCharacterUp = false;
			return;
		}

		if(settingCharacterUp)
		{
			danceEveryNumBeats = (danceIdle ? 1 : 2);
		}
		else if(lastDanceIdle != danceIdle)
		{
			var calc:Float = danceEveryNumBeats;
			if(danceIdle)
				calc /= 2;
			else
				calc *= 2;

			danceEveryNumBeats = Math.round(Math.max(calc, 1));
		}
		settingCharacterUp = false;
	}

	public function addOffset(name:String, x:Float = 0, y:Float = 0)
	{
		animOffsets[name] = [x, y];
	}

	public function quickAnimAdd(name:String, anim:String)
	{
		animation.addByPrefix(name, anim, 24, false);
	}

	// Atlas support
	// special thanks ne_eo for the references, you're the goat!!
	@:allow(states.editors.CharacterEditorState)
	public var isAnimateAtlas(default, null):Bool = false;

	/**
	 * The animations of a texture atlas character that are on a spritesheet instead (V-Slice's "multianimateatlas" characters, whose
	 * MultiAnimateAtlasCharacter joins both: P-Bot's start is on the atlas, his idle and singing on a spritesheet). The character has
	 * that spritesheet as its own frames and is drawn as a sprite while it plays one of them (`isAnimateAtlas` is false then).
	 * Null on the others.
	 */
	public var sheetAnimations(default, null):Map<String, Bool> = null;

	#if flxanimate
	// The spritesheets the animations name, as the character's frames
	function loadSheetFrames(list:Array<Dynamic>):Void
	{
		if(list == null) return;
		var sheets:Array<String> = [];
		for (anim in list)
		{
			var sheet:String = Reflect.field(anim, 'sheet');
			if(sheet != null && sheet.length > 0 && !sheets.contains(sheet)) sheets.push(sheet);
		}
		if(sheets.length < 1) return;

		var loaded:flixel.graphics.frames.FlxAtlasFrames = null;
		try loaded = Paths.getVSliceMultiAtlas(sheets) catch(e:Dynamic) {}
		if(loaded == null || loaded.frames.length < 1) return;

		// (giving it frames gives it their size: the atlas's are the ones it goes by, see `updateHitbox()`)
		var keepWidth:Float = width;
		var keepHeight:Float = height;
		var keepOriginX:Float = origin.x;
		var keepOriginY:Float = origin.y;
		frames = loaded;
		width = keepWidth;
		height = keepHeight;
		origin.set(keepOriginX, keepOriginY);
		sheetAnimations = [];
	}

	// Draws the character as its spritesheet (true) or its atlas (false)
	function showSheet(sheet:Bool):Void
	{
		if(isAnimateAtlas != sheet) return;
		isAnimateAtlas = !sheet;
		if(!sheet) copyAtlasValues();
	}
	#end
	#if flxanimate
	public var atlas:FlxAnimate;

	/**
	 * For a character that's a texture atlas: if it's drawn whole on a texture of its own before going on the screen,
	 * so its shader and its alpha are those of one image instead of each of its pieces' (see `PsychFlxAnimate.useRenderTexture`).
	 */
	public var useRenderTexture:Bool = false;
	public override function draw()
	{
		#if HSCRIPT_ALLOWED
		if(scriptOverrides != null && scriptOverrides.contains('draw') && backend.VSliceScripts.callOverride(this, 'draw')) return;
		#end
		if(absent) return;
		syncGlobalOffsets();
		var lastAlpha:Float = alpha;
		var lastColor:FlxColor = color;
		if(missingCharacter)
		{
			alpha *= 0.6;
			color = FlxColor.BLACK;
		}

		if(isAnimateAtlas)
		{
			if(atlas.anim.curInstance != null)
			{
				copyAtlasValues();
				atlas.draw();
				if(alpha != lastAlpha) alpha = lastAlpha;
				if(color != lastColor) color = lastColor;
				if(missingCharacter && visible)
				{
					missingText.x = getMidpoint().x - 150;
					missingText.y = getMidpoint().y - 10;
					missingText.draw();
				}
			}
			return;
		}
		super.draw();
		if(missingCharacter && visible)
		{
			alpha = lastAlpha;
			color = lastColor;
			missingText.x = getMidpoint().x - 150;
			missingText.y = getMidpoint().y - 10;
			missingText.draw();
		}
	}

	#if flxanimate
	static var _measureCamera:FlxCamera = null;

	/**
	 * Area taken by the current frame of a texture atlas character, relative to its position.
	 * Unlike the other sprites these aren't drawn from their top left corner, their art can be anywhere around it.
	 * Returns null if this isn't an atlas character or if it has nothing to draw.
	 */
	public function getAtlasBounds():flixel.math.FlxRect
	{
		if(!isAnimateAtlas || atlas == null || atlas.anim.curInstance == null || atlas.anim.curSymbol == null) return null;

		// drawn on a camera that's never shown, only to know where the pieces end up at
		if(_measureCamera == null) _measureCamera = new FlxCamera(0, 0, FlxG.width, FlxG.height);

		var bounds:flixel.math.FlxRect = null;
		@:privateAccess
		{
			for (i in 0...(flipX ? 2 : 1)) //flipping uses the width of the last time it was drawn
			{
				copyAtlasValues();
				atlas.cameras = [_measureCamera];
				atlas.draw();
				_measureCamera.clearDrawStack();
			}

			if(atlas._flashRect.width > 0 && atlas._flashRect.height > 0)
				bounds = flixel.math.FlxRect.get(atlas._flashRect.x - x, atlas._flashRect.y - y, atlas._flashRect.width, atlas._flashRect.height);
		}
		atlas.cameras = cameras;
		return bounds;
	}
	#end

	/**
	 * If the character is placed like V-Slice does it (the ones that come from its format are): its position is the top left corner
	 * of what's seen, whatever its scale, and `width` and `height` are the size it has on the stage. Stages and scripts place things by that.
	 *
	 * Psych's characters grow from the middle of their frame when scaled, as their `offset` is taken by the animations: their position
	 * is only that corner at scale 1. And texture atlases aren't drawn from a corner at all: their art can be anywhere around the spot
	 * they're put at. V-Slice gives its atlases a box, the area taken by the whole timeline the animation is on (not just by the pose
	 * that's showing), and treats them like any other sprite from there: `origin` is counted from the box's corner,
	 * and when flipped the art is mirrored inside of it.
	 */
	public var placedByCorner(default, null):Bool = false;

	// If the atlas is drawn where its file puts it instead (V-Slice's "applyStageMatrix"): the position is the corner of Adobe Animate's stage then
	var atlasOnDocument:Bool = false;

	/**
	 * How far from the character's position its texture atlas is put, which is what makes the position be the corner of its box.
	 */
	public var atlasShiftX(default, null):Float = 0;
	public var atlasShiftY(default, null):Float = 0;

	// What `updateHitbox()` moves a scaled sprite by to keep its corner in place. It's the sprite's `offset` on V-Slice, here that's the animation's
	var hitboxOffsetX:Float = 0;
	var hitboxOffsetY:Float = 0;

	var atlasOrigin:FlxPoint = FlxPoint.get();

	/**
	 * The box of the animation that's playing, from where the atlas is put. Not to be changed.
	 */
	public function getAtlasBox():flixel.math.FlxRect
	{
		if(!isAnimateAtlas || atlas == null || atlas.anim == null) return null;

		var box:flixel.math.FlxRect = atlas.getAnimationBox(_lastPlayedAnimation);
		if(box == null && atlas.anim.stageInstance != null && atlas.anim.stageInstance.symbol != null)
		{
			// nothing playing yet: the one of the main timeline, which is where the animations usually are
			box = atlas.getTimelineBounds(atlas.anim.stageInstance.symbol.name, atlas.labelsOnDocument ? atlas.anim.stageInstance.matrix : null);
		}
		return box;
	}

	// (the middle of what's showing: the sprite itself has no image for it to be counted from)
	override function getGraphicMidpoint(?point:FlxPoint):FlxPoint
	{
		var box:flixel.math.FlxRect = placedByCorner ? getAtlasBox() : null;
		if(point == null) point = FlxPoint.get();
		// (counted like flixel 5 did, which Psych's camera on Girlfriend and Psych mods' scripts were made with: flixel 6 counts the
		// animation's offset in, which moves it on every pose. V-Slice's characters don't use it, they have `cameraFocusPoint`)
		if(box == null) return point.set(x + frameWidth * 0.5, y + frameHeight * 0.5);

		return point.set(x + box.width * 0.5 * scale.x, y + box.height * 0.5 * scale.y);
	}

	override function updateHitbox():Void
	{
		#if HSCRIPT_ALLOWED
		if(scriptOverrides != null && scriptOverrides.contains('updateHitbox') && backend.VSliceScripts.callOverride(this, 'updateHitbox')) return;
		#end

		var box:flixel.math.FlxRect = (placedByCorner && isAnimateAtlas) ? getAtlasBox() : null;
		if(!placedByCorner || (isAnimateAtlas && box == null))
		{
			super.updateHitbox();
			return;
		}

		// The same every sprite does, with the box as the frame of the ones that are an atlas
		var boxWidth:Float = (box != null) ? box.width : frameWidth;
		var boxHeight:Float = (box != null) ? box.height : frameHeight;
		var lastX:Float = hitboxOffsetX;
		var lastY:Float = hitboxOffsetY;

		width = Math.abs(scale.x) * boxWidth;
		height = Math.abs(scale.y) * boxHeight;
		hitboxOffsetX = -0.5 * (width - boxWidth);
		hitboxOffsetY = -0.5 * (height - boxHeight);
		origin.set(boxWidth * 0.5, boxHeight * 0.5);

		// The sprite's own offset has the animation's, this goes on top of it (an atlas is moved by it instead: see `copyAtlasValues()`)
		if(!isAnimateAtlas) offset.add(hitboxOffsetX - lastX, hitboxOffsetY - lastY);
	}

	/**
	 * For a V-Slice script with its own `updateHitbox()`, which is attached when the character already has its size: gives it the one
	 * it would have on V-Slice, where the script is there from the start. Many mods made from Psych's turn the function off
	 * (`override function updateHitbox() { return; }`): the size stays the one of the first frame of the spritesheet, unscaled, and
	 * the stage's places and the camera (which looks at the middle of the character) were made for that.
	 */
	public function remakeScriptedBox():Void
	{
		if(!placedByCorner || isAnimateAtlas || frames == null || frames.frames.length == 0) return;

		var oldWidth:Float = width;
		var oldHeight:Float = height;

		// what giving the sprite its spritesheet leaves
		var first:flixel.graphics.frames.FlxFrame = frames.frames[0];
		offset.subtract(hitboxOffsetX, hitboxOffsetY);
		hitboxOffsetX = 0;
		hitboxOffsetY = 0;
		width = Std.int(first.sourceSize.x);
		height = Std.int(first.sourceSize.y);
		origin.set(width * 0.5, height * 0.5);
		updateHitbox();

		// (already on its place, which is by its feet: see PlayState's `positionCharacterByFeet()`)
		if(focusOffset == null) return;
		var moveX:Float = (oldWidth - width) / 2;
		var moveY:Float = oldHeight - height;
		if(homePosition != null) homePosition.add(moveX, moveY);
		x += moveX;
		y += moveY;
		focusOffset.set(width / 2, height / 2);
		if(scriptFocus != null) resetStageCameraFocus();
	}

	// ------------------------------------------------------------------------------------------
	// More than one atlas
	// ------------------------------------------------------------------------------------------

	/**
	 * The atlas that came with the character's image. `atlas` is the one being shown, which is another one while an animation of it is playing.
	 */
	public var mainAtlas(default, null):FlxAnimate = null;

	// The other atlases by their image, and the animations that are on them. Null without any
	var extraAtlases:Map<String, FlxAnimate> = null;
	var animationAtlases:Map<String, FlxAnimate> = [];

	function getExtraAtlas(image:String):FlxAnimate
	{
		if(extraAtlases == null) extraAtlases = [];
		if(extraAtlases.exists(image)) return extraAtlases.get(image);

		var extra:FlxAnimate = null;
		var file:String = Paths.getPath('images/' + image + '/Animation.json', TEXT);
		if(#if MODS_ALLOWED FileSystem.exists(file) || #end Assets.exists(file))
		{
			extra = new FlxAnimate();
			extra.showPivot = false;
			try
			{
				Paths.loadAnimateAtlas(extra, image);
			}
			catch(e:haxe.Exception)
			{
				FlxG.log.warn('Could not load atlas $image: $e');
			}

			if(extra.anim == null || extra.anim.symbolDictionary == null || extra.anim.stageInstance == null) extra = FlxDestroyUtil.destroy(extra);
			else if(atlas != null) extra.labelsOnDocument = atlas.labelsOnDocument;
		}
		if(extra == null) trace('The atlas "$image" of the character "$curCharacter" was not found, it is left without the animations that are on it');

		extraAtlases.set(image, extra);
		return extra;
	}

	function isExtraAtlas(which:FlxAnimate):Bool
	{
		if(extraAtlases == null || which == null) return false;

		for (extra in extraAtlases)
			if(extra == which)
				return true;
		return false;
	}

	/**
	 * Every atlas the character has, the one of its image first.
	 */
	public function getAtlases():Array<FlxAnimate>
	{
		var list:Array<FlxAnimate> = [];
		var main:FlxAnimate = (mainAtlas != null) ? mainAtlas : atlas;
		if(main != null) list.push(main);
		if(atlas != null && !list.contains(atlas)) list.push(atlas);

		if(extraAtlases != null)
			for (extra in extraAtlases)
				if(extra != null && !list.contains(extra))
					list.push(extra);
		return list;
	}

	function destroyExtraAtlases():Void
	{
		if(extraAtlases != null)
		{
			// (the one of the image is back as the one that's shown, whoever loads another does what it wants with it)
			if(isExtraAtlas(atlas)) atlas = mainAtlas;

			for (extra in extraAtlases)
			{
				if(extra == null) continue;

				separateAtlas(extra);
				extra.destroy();
			}
		}
		extraAtlases = null;
		animationAtlases = [];
	}

	// An atlas is given the character's own points to be drawn with (see `copyAtlasValues()`): they aren't to go away with it
	static function separateAtlas(which:FlxAnimate):Void
	{
		which.offset = FlxPoint.get();
		which.origin = FlxPoint.get();
		which.scale = FlxPoint.get(1, 1);
		which.scrollFactor = FlxPoint.get(1, 1);
	}

	// (the poses kept of an atlas are of no use once the character has loaded another)
	var atlasLoads:Int = 0;

	/**
	 * What the character is showing right now, null if it isn't a texture atlas that's showing something.
	 */
	public function atlasPose():AtlasPose
	{
		if(!isAnimateAtlas || atlas == null || atlas.anim == null || atlas.anim.curInstance == null) return null;

		return {atlas: atlas, instance: atlas.anim.curInstance, frame: atlas.anim.curFrame, framerate: atlas.anim.framerate,
			animation: _lastPlayedAnimation, offset: new FlxPoint(offset.x, offset.y), loadedAs: atlasLoads};
	}

	/**
	 * Draws a pose the character had, where it's asked to and going on with its animation for as long as it's been (`age`, in seconds).
	 */
	public function drawAtlasPose(pose:AtlasPose, poseX:Float, poseY:Float, poseAlpha:Float, age:Float, ?poseCameras:Array<flixel.FlxCamera>, ?paint:GhostPaint):Void
	{
		if(pose == null || pose.loadedAs != atlasLoads || atlas == null) return;

		var shownAtlas:FlxAnimate = atlas;
		var shownAnimation:String = _lastPlayedAnimation;

		atlas = pose.atlas;
		_lastPlayedAnimation = pose.animation;
		copyAtlasValues();
		@:privateAccess atlas.offset = pose.offset;
		atlas.x = poseX - atlasShiftX;
		atlas.y = poseY - atlasShiftY;
		atlas.alpha = poseAlpha;
		if(poseCameras != null) atlas.cameras = poseCameras; //(the ghost's: the ones the character is on, see PlayState.showGhost())
		atlas.visible = true;
		atlas.useRenderTexture = (paint != null); //(as one image, or its pieces are seen through one another. On textures that aren't the character's)
		atlas.drawPose(pose.instance, pose.frame + Std.int(age * pose.framerate), paint);

		atlas = shownAtlas;
		_lastPlayedAnimation = shownAnimation;
		copyAtlasValues();
	}

	/**
	 * The area of its atlas the character counts as its own (`whole`: all the atlas shows), where its corner and what it's mirrored
	 * in are (see `placedByCorner`).
	 */
	public function placedInAtlas(whole:flixel.math.FlxRect):flixel.math.FlxRect
	{
		var box:flixel.math.FlxRect = placedByCorner ? getAtlasBox() : null;
		if(box == null) return flixel.math.FlxRect.get(0, 0, whole.x * 2 + whole.width, whole.y * 2 + whole.height);
		if(atlasOnDocument) return flixel.math.FlxRect.get(0, 0, box.x * 2 + box.width, box.y * 2 + box.height);
		return flixel.math.FlxRect.get(box.x, box.y, box.width, box.height);
	}

	public function copyAtlasValues()
	{
		@:privateAccess
		{
			atlas.cameras = cameras;
			atlas.scrollFactor = scrollFactor;
			atlas.scale = scale;
			atlas.offset = offset;

			var box:flixel.math.FlxRect = placedByCorner ? getAtlasBox() : null;
			if(box != null)
			{
				// (see `placedByCorner`)
				var left:Float = atlasOnDocument ? 0 : box.x;
				var top:Float = atlasOnDocument ? 0 : box.y;
				atlasOrigin.set(origin.x + left, origin.y + top);
				atlas.origin = atlasOrigin;
				atlasShiftX = hitboxOffsetX + left;
				atlasShiftY = hitboxOffsetY + top;
				atlas.flipWidth = box.x * 2 + box.width;
				atlas.flipHeight = box.y * 2 + box.height;
			}
			else
			{
				atlas.origin = origin;
				atlasShiftX = 0;
				atlasShiftY = 0;
				atlas.flipWidth = null;
				atlas.flipHeight = null;
			}

			atlas.x = x - atlasShiftX;
			atlas.y = y - atlasShiftY;
			atlas.angle = angle;
			atlas.alpha = alpha;
			atlas.visible = visible;
			atlas.flipX = flipX;
			atlas.flipY = flipY;
			atlas.shader = shader;
			atlas.useRenderTexture = useRenderTexture;
			atlas.antialiasing = antialiasing;
			atlas.colorTransform = colorTransform;
			atlas.color = color;
		}
	}

	public override function destroy()
	{
		destroyExtraAtlases();
		atlas = FlxDestroyUtil.destroy(atlas);
		mainAtlas = null;
		atlasOrigin = FlxDestroyUtil.put(atlasOrigin);
		scriptFocus = FlxDestroyUtil.put(scriptFocus);
		super.destroy();
	}
	#end
}

#if flxanimate

/**
 * The afterimage of a texture atlas character (the Ghost Notes option). An atlas has no single image to copy: its character draws
 * the pose it had once more, here, on each frame the ghost is on the screen.
 */
/**
 * A V-Slice character's `offset` as its scripts know it (see `Character.vsliceOffset`): changing it moves the character's own.
 */
class VSliceOffsetPoint extends flixel.math.FlxPoint.FlxBasePoint
{
	var character:Character;
	var showing:Bool = false;

	public function new(character:Character)
	{
		super();
		this.character = character;
	}

	// (what it is now, without moving anything)
	public function show(newX:Float, newY:Float):Void
	{
		showing = true;
		set(newX, newY);
		showing = false;
	}

	override function set_x(value:Float):Float
	{
		var lastX:Float = x;
		x = value;
		if(!showing && character != null && value != lastX) @:privateAccess character.vsliceOffsetChanged(x, y);
		return value;
	}

	override function set_y(value:Float):Float
	{
		var lastY:Float = y;
		y = value;
		if(!showing && character != null && value != lastY) @:privateAccess character.vsliceOffsetChanged(x, y);
		return value;
	}
}

class AtlasGhost extends FlxSprite
{
	var character:Character;
	var pose:AtlasPose;
	var age:Float = 0;
	var paint:GhostPaint;

	public function new(character:Character)
	{
		super(character.x, character.y);
		this.character = character;
		pose = character.atlasPose();
		paint = GhostPaint.take();
	}

	override function update(elapsed:Float):Void
	{
		super.update(elapsed);
		age += elapsed;
	}

	override function draw():Void
	{
		@:privateAccess if(character != null && character.exists) character.drawAtlasPose(pose, x, y, alpha, age, _cameras, paint);
	}

	override function destroy():Void
	{
		character = null;
		pose = null;
		if(paint != null) paint.putBack();
		paint = null;
		super.destroy();
	}
}
#end
