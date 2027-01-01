package funkin.play.notes.notestyle;

import funkin.graphics.FunkinSprite;
import flixel.graphics.frames.FlxAtlasFrames;

/**
 * A note style of V-Slice (`data/notestyles/(id).json`): how the notes, the countdown and the ratings of a song look and sound.
 * The engine draws those with its own notes, receptors and splashes: a style gives them its look (`applyToNote()`, `applyToStrum()`,
 * `getSplashTexture()`), and scripts read it to make something of their own with it (a countdown of a mod, made out of the style's
 * pictures and sounds). Whatever a style doesn't have comes from its `fallback`.
 */
class NoteStyle
{
	public var id(default, null):String;
	public var fallback(get, never):NoteStyle;

	var data:Dynamic;

	/**
	 * The style's file, as it's written (V-Slice's `_data`, which scripts read things of the style from).
	 */
	public var _data(get, never):Dynamic;
	inline function get__data():Dynamic return data;

	public function new(id:String, data:Dynamic)
	{
		this.id = id;
		this.data = (data != null) ? data : {};
	}

	function get_fallback():NoteStyle
	{
		var fallbackId:String = (data.fallback != null) ? Std.string(data.fallback) : null;
		if(fallbackId == null || fallbackId == id) return null;
		return funkin.data.notestyle.NoteStyleRegistry.instance.fetchEntry(fallbackId);
	}

	public function getName():String return (data.name != null) ? Std.string(data.name) : id;
	public function getAuthor():String return (data.author != null) ? Std.string(data.author) : 'Unknown';
	public function getFallbackID():String return (data.fallback != null) ? Std.string(data.fallback) : null;

	// ------------------------------------------------------------------------------------------
	// Paths of the style's pictures, like V-Slice's: as written on the file with `raw` ("library:path"), without the library if not.
	// What the style doesn't have comes from its fallback
	// ------------------------------------------------------------------------------------------

	// The `assetPath` of one of the style's assets, by its name on the file ("note", "holdNote", "noteStrumline"...)
	function rawAssetPath(name:String):String
	{
		var assets:Dynamic = data.assets;
		var asset:Dynamic = (assets != null) ? Reflect.field(assets, name) : null;
		return (asset != null && asset.assetPath != null) ? Std.string(asset.assetPath) : null;
	}

	static function withoutLibrary(path:String):String
	{
		if(path == null) return null;
		var colon:Int = path.indexOf(':');
		return (colon > -1) ? path.substr(colon + 1) : path;
	}

	public function getNoteAssetPath(raw:Bool = false):String
	{
		var path:String = rawAssetPath('note');
		if(path == null) return (fallback != null) ? fallback.getNoteAssetPath(raw) : null;
		return raw ? path : withoutLibrary(path);
	}

	/**
	 * The hold notes' picture. Without `raw` it's the whole path of the file, like V-Slice's ("images/" and ".png" included).
	 */
	public function legacyHoldNoteAssetPath(raw:Bool = false):String
	{
		var path:String = rawAssetPath('holdNote');
		if(path == null) return (fallback != null) ? fallback.legacyHoldNoteAssetPath(raw) : null;
		return raw ? path : 'images/' + withoutLibrary(path) + '.png';
	}

	public function getHoldNoteAssetPath():funkin.assets.Paths.AssetPath
	{
		var raw = rawAssetPath('holdNote');
		if(raw == null || StringTools.trim(raw) == '') return fallback == null ? null : fallback.getHoldNoteAssetPath();
		var separator = raw.indexOf(':');
		var library = separator < 0 ? null : raw.substr(0, separator);
		var id = haxe.io.Path.withoutExtension(withoutLibrary(raw));
		return funkin.assets.Paths.file(id, 'png', false, library).orNull();
	}

	/**
	 * The receptors' picture as the style file has it (library included), its fallback's when it has none, "" when none has one
	 * (0.9 Preview 5).
	 */
	public function getStrumlineAssetPathRaw():String
	{
		var path:String = rawAssetPath('noteStrumline');
		if(path == null || StringTools.trim(path) == '') return (fallback != null) ? fallback.getStrumlineAssetPathRaw() : '';
		return path;
	}

	public function getStrumlineAssetPath(raw:Bool = false):String
	{
		var path:String = rawAssetPath('noteStrumline');
		if(path == null) return (fallback != null) ? fallback.getStrumlineAssetPath(raw) : null;
		return raw ? path : withoutLibrary(path);
	}

	public function getSplashAssetPath(raw:Bool = false):String
	{
		var path:String = rawAssetPath('noteSplash');
		if(path == null) return (fallback != null) ? fallback.getSplashAssetPath(raw) : null;
		return raw ? path : withoutLibrary(path);
	}

	/**
	 * The hold covers' picture of a direction: the direction's own, then the one of all directions, then the fallback's.
	 */
	public function getHoldCoverDirectionAssetPath(direction:Int, raw:Bool = false):String
	{
		var cover:Dynamic = (data.assets != null) ? data.assets.holdNoteCover : null;
		var path:String = null;
		if(cover != null)
		{
			var directions:Dynamic = cover.data;
			var own:Dynamic = (directions != null) ? Reflect.field(directions, funkin.play.notes.NoteDirection.getName(direction)) : null;
			if(own != null && own.assetPath != null) path = Std.string(own.assetPath);
			else if(cover.assetPath != null) path = Std.string(cover.assetPath);
		}
		if(path == null) return (fallback != null) ? fallback.getHoldCoverDirectionAssetPath(direction, raw) : null;
		return raw ? path : withoutLibrary(path);
	}

	public function buildJudgementSpritePath(rating:String):String
	{
		var name:String = switch(rating)
		{
			case 'sick': 'judgementSick';
			case 'good': 'judgementGood';
			case 'bad': 'judgementBad';
			case 'shit': 'judgementShit';
			default: null;
		}
		var path:String = (name != null) ? rawAssetPath(name) : null;
		if(path == null) return (fallback != null) ? fallback.buildJudgementSpritePath(rating) : null;
		return withoutLibrary(path);
	}

	public function buildComboNumSpritePath(digit:Int):String
	{
		var path:String = (digit >= 0 && digit <= 9) ? rawAssetPath('comboNumber$digit') : null;
		if(path == null) return (fallback != null) ? fallback.buildComboNumSpritePath(digit) : null;
		return withoutLibrary(path);
	}

	// The style's part for a step of the countdown ("THREE", "TWO", "ONE", "GO")
	function countdownAsset(step:String):Dynamic
	{
		var assets:Dynamic = data.assets;
		if(assets == null) return null;
		return switch(step)
		{
			case 'THREE': assets.countdownThree;
			case 'TWO': assets.countdownTwo;
			case 'ONE': assets.countdownOne;
			case 'GO': assets.countdownGo;
			default: null;
		}
	}

	public function buildCountdownSprite(step:String):FunkinSprite
	{
		var asset:Dynamic = countdownAsset(step);
		if(asset == null) return (fallback != null) ? fallback.buildCountdownSprite(step) : null;

		var path:String = buildCountdownSpritePath(step);
		if(path == null) return null;

		var sprite:FunkinSprite = new FunkinSprite();
		sprite.loadTexture(path);
		var scale:Float = (asset.scale != null) ? asset.scale : 1;
		sprite.scale.set(scale, scale);
		return sprite;
	}

	public function buildCountdownSpritePath(step:String):String
	{
		var asset:Dynamic = countdownAsset(step);
		var path:String = (asset != null && asset.assetPath != null) ? Std.string(asset.assetPath) : null;
		if(path == null) return (fallback != null) ? fallback.buildCountdownSpritePath(step) : null;
		return backend.VSliceConvert.stripLibrary(path);
	}

	public function isCountdownSpritePixel(step:String):Bool
	{
		var asset:Dynamic = countdownAsset(step);
		if(asset != null && asset.isPixel != null) return asset.isPixel == true;
		return (fallback != null) ? fallback.isCountdownSpritePixel(step) : false;
	}

	public function getCountdownSpriteOffsets(step:String):Array<Float>
	{
		var asset:Dynamic = countdownAsset(step);
		if(asset != null && asset.offsets != null) return asset.offsets;
		return (fallback != null) ? fallback.getCountdownSpriteOffsets(step) : [0, 0];
	}

	/**
	 * The sound of a step of the countdown: the sound itself, or its path ("library:path") with `raw`.
	 */
	public function getCountdownSoundPath(step:String, raw:Bool = false):Dynamic
	{
		var asset:Dynamic = countdownAsset(step);
		var path:String = (asset != null && asset.data != null && asset.data.audioPath != null) ? Std.string(asset.data.audioPath) : null;
		if(path == null) return (fallback != null) ? fallback.getCountdownSoundPath(step, raw) : null;
		if(raw) return path;
		return funkin.Paths.sound(path);
	}

	public function isHoldNoteCoverEnabled():Bool
	{
		var assets:Dynamic = data.assets;
		if(assets != null && assets.holdNoteCover != null) return assets.holdNoteCover.enabled != false;
		return (fallback != null) ? fallback.isHoldNoteCoverEnabled() : true;
	}

	public function isNoteSplashEnabled():Bool
	{
		var assets:Dynamic = data.assets;
		var splash:Dynamic = (assets != null) ? assets.noteSplash : null;
		if(splash != null && splash.data != null && splash.data.enabled != null) return splash.data.enabled == true;
		return (fallback != null) ? fallback.isNoteSplashEnabled() : true;
	}

	/**
	 * Path of a picture of the style (`assets.note`, `assets.noteStrumline`...), without its library.
	 */
	public function getAssetPath(name:String):String
	{
		var assets:Dynamic = data.assets;
		var asset:Dynamic = (assets != null) ? Reflect.field(assets, name) : null;
		if(asset == null || asset.assetPath == null) return (fallback != null) ? fallback.getAssetPath(name) : null;
		return backend.VSliceConvert.stripLibrary(Std.string(asset.assetPath));
	}

	// ------------------------------------------------------------------------------------------
	// The style on the engine's notes, receptors and splashes (V-Slice's `buildNoteSprite()`, `applyStrumlineFrames()`,
	// `applyStrumlineAnimations()` and `buildSplashSprite()`, done to Psych's)
	// ------------------------------------------------------------------------------------------

	static final DIRECTION_NAMES:Array<String> = ['left', 'down', 'up', 'right'];

	// (V-Slice's Strumline: a lane's width, and how far before the lane a receptor is put)
	static inline final STRUMLINE_SIZE:Float = 104;
	static inline final INITIAL_OFFSET:Float = -0.275 * 104;

	// One of the style's parts ("note", "noteStrumline", "holdNote", "noteSplash"): the first of the style and its fallbacks that has
	// a picture for it
	function part(name:String):Dynamic
	{
		var assets:Dynamic = data.assets;
		var found:Dynamic = (assets != null) ? Reflect.field(assets, name) : null;
		if(found != null && found.assetPath != null) return found;
		return (fallback != null) ? fallback.part(name) : null;
	}

	// A value of one of the style's parts, the fallback's when the style doesn't have it
	function partValue(name:String, field:String):Dynamic
	{
		var assets:Dynamic = data.assets;
		var found:Dynamic = (assets != null) ? Reflect.field(assets, name) : null;
		var value:Dynamic = (found != null) ? Reflect.field(found, field) : null;
		if(value != null) return value;
		return (fallback != null) ? fallback.partValue(name, field) : null;
	}

	// An animation (or another value of its "data") of one of the style's parts, by its name on the file ("left", "leftStatic"...)
	function partAnimation(name:String, animation:String):Dynamic
	{
		var assets:Dynamic = data.assets;
		var found:Dynamic = (assets != null) ? Reflect.field(assets, name) : null;
		var animations:Dynamic = (found != null) ? found.data : null;
		var value:Dynamic = (animations != null) ? Reflect.field(animations, animation) : null;
		if(value != null) return value;
		return (fallback != null) ? fallback.partAnimation(name, animation) : null;
	}

	/**
	 * The library of an asset's path ("shared:images/...": "shared"), null if it has none.
	 */
	public function getAssetLibrary(?id:String):Null<String>
	{
		var parts:Array<String> = (id != null) ? id.split(':') : [];
		return (parts.length <= 1) ? null : parts[0];
	}

	/**
	 * The animations of one of the strumline's arrows ("static", "press", "confirm", "confirm-hold"), to add with
	 * `FlxAnimationUtil.addAtlasAnimations()`.
	 */
	public function getStrumlineAnimationData(dir:Int):Array<Dynamic>
	{
		var side:String = DIRECTION_NAMES[((dir % 4) + 4) % 4];
		var result:Array<Dynamic> = [];
		for (pair in [['Static', 'static'], ['Press', 'press'], ['Confirm', 'confirm'], ['ConfirmHold', 'confirm-hold']])
		{
			var anim:Dynamic = partAnimation('noteStrumline', side + pair[0]);
			if(anim == null) continue;
			var named:Dynamic = Reflect.copy(anim);
			named.name = pair[1];
			result.push(named);
		}
		return result;
	}

	/**
	 * If one of the style's parts is drawn the way the engine draws it anyway: the base game's style has the same picture for it
	 * ("funkin", or "pixel" on the pixel stages). Those keep the engine's own look, with the colors and skins of its options.
	 */
	public function usesEngineLook(name:String):Bool
	{
		var baseId:String = states.PlayState.isPixelStage ? 'pixel' : 'funkin';
		var own:Dynamic = part(name);
		if(own == null) return true;

		// (the base game's own: a mod can have a "funkin" style of its own, that changes it)
		var base:NoteStyle = funkin.data.notestyle.NoteStyleRegistry.instance.fetchBaseEntry(baseId);
		if(base == null) return id == baseId;
		var basePart:Dynamic = (base != null) ? base.part(name) : null;
		return basePart != null && withoutLibrary(Std.string(basePart.assetPath)) == withoutLibrary(Std.string(own.assetPath));
	}

	function isPartPixel(name:String):Bool
		return partValue(name, 'isPixel') == true;

	function partScale(name:String):Float
	{
		var scale:Dynamic = partValue(name, 'scale');
		return (scale != null) ? scale : 1.0;
	}

	/**
	 * A style of V-Slice before 0.5.1 ("version" under 1.1.0). Back then its notes were made as wide as a receptor's place (104 pixels)
	 * whatever the size of their picture, its receptors that times their scale, and its long notes 0.7 of their picture times their
	 * scale (NoteSprite, StrumlineNote and SustainTrail of then): their pictures are the old base game's size, with a scale of 1
	 * (Twinsomnia's). Since 0.5.1 the scale is the size the picture is drawn at.
	 */
	public function isSizedByWidth():Bool
	{
		var parts:Array<String> = (data.version != null) ? Std.string(data.version).split('.') : [];
		var major:Null<Int> = (parts.length > 1) ? Std.parseInt(parts[0]) : null;
		var minor:Null<Int> = (parts.length > 1) ? Std.parseInt(parts[1]) : null;
		if(major == null || minor == null) return false;
		return major < 1 || (major == 1 && minor < 1);
	}

	// If a part of the style is sized the old way: by the style its picture comes from (this one or a fallback)
	function partSizedByWidth(name:String):Bool
	{
		var assets:Dynamic = data.assets;
		var found:Dynamic = (assets != null) ? Reflect.field(assets, name) : null;
		if(found != null && found.assetPath != null) return isSizedByWidth();
		return (fallback != null) ? fallback.partSizedByWidth(name) : false;
	}

	// The scale a style's notes or receptors are drawn at. The old way, it's what makes the first picture of their spritesheet (what
	// the sprite had when it was sized) as wide as a receptor's place times the scale
	function sheetScale(name:String, firstWidth:Float):Float
	{
		var scale:Float = partScale(name);
		if(!partSizedByWidth(name) || firstWidth <= 0) return scale;
		var wide:Int = (name == 'note') ? funkin.play.notes.Strumline.STRUMLINE_SIZE : Std.int(funkin.play.notes.Strumline.STRUMLINE_SIZE * scale);
		return wide / firstWidth;
	}

	// (a song has thousands of notes, each of them would read the spritesheet's file again)
	static var sheets:Map<String, FlxAtlasFrames> = [];
	static var sheetScreens:Map<String, Int> = [];
	static var screen:Int = 0;
	static var countingScreens:Bool = false;

	static function partSheet(info:Dynamic):FlxAtlasFrames
	{
		if(info == null || info.assetPath == null) return null;

		if(!countingScreens)
		{
			countingScreens = true;
			FlxG.signals.preStateCreate.add(function(_) screen++);
		}

		var path:String = withoutLibrary(Std.string(info.assetPath));

		// (V-Slice 0.9: a part can be a texture atlas, drawn once as a spritesheet of its frame labels)
		if(info.renderType == 'animateatlas') return flxanimate.PsychFlxAnimate.bakeLabels(path);

		var frames:FlxAtlasFrames = sheets.get(path);
		if(frames != null && sheetScreens.get(path) == screen && frames.parent != null && frames.parent.bitmap != null) return frames;

		try
		{
			// Once on each screen the image is asked for again: the game frees the images a new screen didn't ask for, and these frames
			// would be left with a freed one (the notes and receptors made with them showed flixel's logo instead). It also gives the one
			// that's loaded now, when the one they were made with was freed already
			var graphic:flixel.graphics.FlxGraphic = Paths.image(path);
			if(graphic == null || graphic.bitmap == null) return null;

			if(frames == null || frames.parent != graphic)
			{
				frames = Paths.getSparrowAtlas(path);
				if(frames == null || frames.frames.length < 1) return null;
			}
			sheets.set(path, frames);
			sheetScreens.set(path, screen);
			return frames;
		}
		catch(e:Dynamic) {}
		return null;
	}

	// Adds one of the style's animations to a sprite: by its prefix, or by its frames for the ones that pick them
	static function addAnimation(sprite:FlxSprite, name:String, anim:Dynamic, looped:Bool = false):Bool
	{
		if(anim == null || anim.prefix == null) return false;

		var frameRate:Float = (anim.frameRate != null) ? anim.frameRate : 24;
		var loop:Bool = (anim.looped != null) ? anim.looped == true : looped;
		var flipX:Bool = anim.flipX == true;
		var flipY:Bool = anim.flipY == true;
		var indices:Array<Int> = anim.frameIndices;

		// (an atlas made a spritesheet: the animation is its frame label, and only that label)
		if(flxanimate.PsychFlxAnimate.isBaked(sprite.frames))
		{
			var names:Array<String> = flxanimate.PsychFlxAnimate.bakedLabelFrames(sprite.frames, Std.string(anim.prefix));
			if(indices != null && indices.length > 0) names = [for (i in indices) if(i >= 0 && i < names.length) names[i]];
			if(names.length < 1) return false;
			sprite.animation.addByNames(name, names, frameRate, loop, flipX, flipY);
			return sprite.animation.exists(name);
		}

		if(indices != null && indices.length > 0) sprite.animation.addByIndices(name, Std.string(anim.prefix), indices, '', frameRate, loop, flipX, flipY);
		else sprite.animation.addByPrefix(name, Std.string(anim.prefix), frameRate, loop, flipX, flipY);
		return sprite.animation.exists(name);
	}

	/**
	 * Gives a note (or a piece of a long note) the style's look, with its middle staying where it is on its receptor. False when the
	 * style doesn't have one for it, then it's left as it was.
	 */
	public function applyToNote(note:objects.Note):Bool
	{
		if(note == null || note.noteData < 0) return false;
		var applied:Bool = false;
		note.keepLineSize(() -> applied = note.isSustainNote ? applyToHoldPiece(note) : applyToNoteHead(note));
		if(!applied) return false;
		note.hasStyleLook = true;
		return true;
	}

	function applyToNoteHead(note:objects.Note):Bool
	{
		var frames:FlxAtlasFrames = partSheet(part('note'));
		if(frames == null) return false;

		var direction:Int = note.noteData % 4;
		var name:String = objects.Note.colArray[direction] + 'Scroll';
		var anim:Dynamic = partAnimation('note', DIRECTION_NAMES[direction]);
		if(anim == null || anim.prefix == null) return false;

		note.frames = frames;
		if(!addAnimation(note, name, anim)) return false;

		// V-Slice's notes don't play their animation unless the style says they're animated (`NoteSprite.active`): they stay on the first
		// frame, whatever else the prefix finds ("purple" also finds "purple hold piece")
		if(!isNoteAnimated())
		{
			var added:flixel.animation.FlxAnimation = note.animation.getByName(name);
			if(added != null && added.frames.length > 1) note.animation.add(name, [added.frames[0]], 0, false);
		}

		var scale:Float = sheetScale('note', frames.frames[0].sourceSize.x);
		note.scale.set(scale * note.touchScale, scale * note.touchScale);
		note.animation.play(name, true);
		note.updateHitbox();
		note.centerOffsets();
		note.centerOrigin();
		note.antialiasing = !isPartPixel('note') && ClientPrefs.data.antialiasing;
		if(note.rgbShader != null) note.rgbShader.enabled = false;

		// Where V-Slice puts it (see `Note.styleCenter`): its strumline centers the note in a lane of 104 pixels by the width of the first
		// picture of the spritesheet (`NoteSprite.updateHitbox()` before its animation plays), 2 pixels to the left, and 28.6 pixels down
		if(!note.hasStyleLook) note.engineOffsetX = note.offsetX;
		var first = frames.frames[0].sourceSize;
		if(note.styleCenter == null) note.styleCenter = FlxPoint.get();
		note.styleCenter.set(STRUMLINE_SIZE / 2 - 2 + (note.frameWidth - first.x) * scale / 2, -INITIAL_OFFSET + note.frameHeight * scale / 2);
		note.offsetX = 0;
		return true;
	}

	// A long note's picture is of 8 columns, two for each direction: the piece that repeats and the end (see V-Slice's SustainTrail)
	static var holdSheets:Map<String, FlxAtlasFrames> = [];

	function holdSheet():FlxAtlasFrames
	{
		var info:Dynamic = part('holdNote');
		if(info == null || info.assetPath == null) return null;

		var path:String = withoutLibrary(Std.string(info.assetPath));
		var graphic:flixel.graphics.FlxGraphic = Paths.image(path);
		if(graphic == null || graphic.bitmap == null) return null;

		var frames:FlxAtlasFrames = holdSheets.get(path);
		if(frames != null && frames.parent == graphic) return frames;

		var bottom:Float = isPartPixel('holdNote') ? 1 : 0.9;
		var column:Float = graphic.width / 8;
		frames = new FlxAtlasFrames(graphic);
		for (direction in 0...4)
		{
			var piece:flixel.math.FlxRect = flixel.math.FlxRect.get(column * direction * 2, 0, column, graphic.height);
			var end:flixel.math.FlxRect = flixel.math.FlxRect.get(column * (direction * 2 + 1), 0, column, Math.floor(graphic.height * bottom));
			frames.addAtlasFrame(piece, FlxPoint.get(piece.width, piece.height), FlxPoint.get(), 'holdPiece$direction');
			frames.addAtlasFrame(end, FlxPoint.get(end.width, end.height), FlxPoint.get(), 'holdEnd$direction');
		}
		holdSheets.set(path, frames);
		return frames;
	}

	/**
	 * The picture of the style's long notes, V-Slice's: eight columns, two for each direction. Null if it isn't there.
	 */
	public function holdPicture():flixel.graphics.FlxGraphic
	{
		var frames:FlxAtlasFrames = holdSheet();
		return (frames != null) ? frames.parent : null;
	}

	function applyToHoldPiece(note:objects.Note):Bool
	{
		var frames:FlxAtlasFrames = holdSheet();
		if(frames == null) return false;

		var direction:Int = note.noteData % 4;
		var color:String = objects.Note.colArray[direction];
		var isEnd:Bool = note.animation.curAnim == null || StringTools.endsWith(note.animation.curAnim.name, 'holdend');
		var oldHeight:Float = note.height;

		note.frames = frames;
		note.animation.addByPrefix(color + 'hold', 'holdPiece$direction', 24, true);
		note.animation.addByPrefix(color + 'holdend', 'holdEnd$direction', 24, true);
		note.animation.play(color + (isEnd ? 'holdend' : 'hold'), true);

		// the pieces keep the length they were given for the song's speed, the end keeps the style's size
		var scale:Float = partScale('holdNote') * (partSizedByWidth('holdNote') ? 0.7 : 1);
		note.scale.x = scale * note.touchScale;
		note.scale.y = isEnd ? scale : oldHeight / note.frameHeight;
		note.updateHitbox();
		note.antialiasing = !isPartPixel('holdNote') && ClientPrefs.data.antialiasing;
		if(note.rgbShader != null) note.rgbShader.enabled = false;

		// (V-Slice's long notes are in the middle of the lane: `SustainTrail`'s x is the lane's plus half of it, minus half of their width)
		if(!note.hasStyleLook)
		{
			note.engineOffsetX = note.offsetX;
			note.engineOffsetY = note.offsetY;
		}
		if(note.styleCenter == null) note.styleCenter = FlxPoint.get();
		note.styleCenter.set(STRUMLINE_SIZE / 2, Math.NaN);

		// and moved by the style's offsets, which are the sprite's `offset` there (V-Slice 0.9 can have one for each direction)
		var offsets:Array<Float> = getHoldNoteOffsets(direction);
		note.offsetX = -offsets[0] * note.touchScale;
		note.offsetY = note.engineOffsetY - offsets[1] * note.touchScale;
		return true;
	}

	/**
	 * Gives a receptor the style's look, with its middle staying where it is.
	 */
	public function applyToStrum(strum:objects.StrumNote):Bool
	{
		if(strum == null) return false;

		var frames:FlxAtlasFrames = partSheet(part('noteStrumline'));
		if(frames == null) return false;

		var direction:String = DIRECTION_NAMES[strum.noteDirection % 4];
		var animations:Array<{name:String, data:Dynamic}> = [
			{name: 'static', data: partAnimation('noteStrumline', direction + 'Static')},
			{name: 'pressed', data: partAnimation('noteStrumline', direction + 'Press')},
			{name: 'confirm', data: partAnimation('noteStrumline', direction + 'Confirm')},
			{name: 'confirm-hold', data: partAnimation('noteStrumline', direction + 'ConfirmHold')}
		];
		if(animations[0].data == null) return false;

		var built:Array<{name:String, data:Dynamic}> = [for (anim in animations) if(anim.data != null) anim];
		var scale:Float = sheetScale('noteStrumline', frames.frames[0].sourceSize.x);
		strum.takeLook(frames, function(sprite:FlxSprite) for (anim in built) addAnimation(sprite, anim.name, anim.data),
			scale, isPartPixel('noteStrumline'), getStrumlineSize());

		// Where V-Slice has its middle, for its notes to go where they go from it (see `StrumNote.styleAnchor`): `INITIAL_OFFSET` before the
		// lane, with the style's offsets, and its hitbox the size of the spritesheet's first picture (`updateHitbox()` before it plays one)
		var first = frames.frames[0].sourceSize;
		var offsets:Array<Float> = getStrumlineOffsets();
		if(strum.styleAnchor == null) strum.styleAnchor = FlxPoint.get();
		strum.styleAnchor.set(INITIAL_OFFSET + offsets[0] + first.x * scale / 2, offsets[1] + first.y * scale / 2);
		return true;
	}

	/**
	 * Where the receptors of the style are put from their place (the "offsets" of its receptors).
	 */
	public function getStrumlineOffsets():Array<Float>
	{
		var offsets:Array<Float> = partValue('noteStrumline', 'offsets');
		return (offsets != null && offsets.length > 1) ? offsets : [0, 0];
	}

	public function applyStrumlineOffsets(target:Dynamic):Void
	{
		if(target == null) return;
		var offsets:Array<Float> = getStrumlineOffsets();
		target.x += offsets[0];
		target.y += offsets[1];
	}

	/**
	 * The texture of the style's splashes for the engine's (`objects.NoteSplash`), set up with what they are on V-Slice: their
	 * animations, how fast they go, their size and where they go on the receptor. Null when they're the engine's own or can't be found.
	 */
	public function getSplashTexture():String
	{
		var info:Dynamic = part('noteSplash');
		if(info == null || usesEngineLook('noteSplash')) return null;

		var texture:String = withoutLibrary(Std.string(info.assetPath));
		var key:String = 'images/$texture';
		if(objects.NoteSplash.configs.exists(key)) return texture;

		var frames:FlxAtlasFrames = partSheet(info);
		if(frames == null) return null;

		var scale:Float = partScale('noteSplash');
		var rate:Dynamic = partAnimation('noteSplash', 'framerateDefault');
		var variance:Dynamic = partAnimation('noteSplash', 'framerateVariance');
		var frameRate:Int = (rate != null) ? Std.int(rate) : 24;
		var change:Int = (variance != null) ? Std.int(variance) : 2;

		var lists:Array<Array<Dynamic>> = [];
		var count:Int = 0;
		for (direction in DIRECTION_NAMES)
		{
			var list:Array<Dynamic> = partAnimation('noteSplash', direction + 'Splashes');
			if(list == null || list.length < 1) return null;
			lists.push(list);
			if(list.length > count) count = list.length;
		}

		var config:objects.NoteSplash.NoteSplashConfig = objects.NoteSplash.createConfig();
		config.allowRGB = false;
		config.allowPixel = false;
		for (variant in 0...count)
		{
			for (direction => list in lists)
			{
				var anim:Dynamic = list[variant % list.length];
				var indices:Array<Int> = (anim.frameIndices != null) ? anim.frameIndices : [];
				objects.NoteSplash.addAnimationToConfig(config, scale, 'splash' + DIRECTION_NAMES[direction].toUpperCase() + variant,
					Std.string(anim.prefix), [frameRate - change, frameRate + change], [0, 0], indices, direction + variant * 4);
			}
		}

		var offsets:Array<Float> = partValue('noteSplash', 'offsets');
		if(offsets == null || offsets.length < 2) offsets = [0, 0];
		var first:flixel.graphics.frames.FlxFrame = frames.frames[0];
		var alpha:Dynamic = partValue('noteSplash', 'alpha');
		config.vslice = {
			offsetX: offsets[0],
			offsetY: offsets[1],
			width: first.sourceSize.x * scale,
			height: first.sourceSize.y * scale,
			pixel: isPartPixel('noteSplash'),
			alpha: (alpha != null) ? alpha : 1.0
		};
		objects.NoteSplash.configs.set(key, config);
		return texture;
	}

	/**
	 * The picture of one of the style's ratings or combo numbers ("judgementSick", "comboNumber0"...), its size and if it's pixel art.
	 * Null when the style draws it like the base game's style does: the engine's own is used then.
	 */
	public function getPopUpLook(name:String):{path:String, scale:Float, pixel:Bool}
	{
		var info:Dynamic = part(name);
		if(info == null || usesEngineLook(name)) return null;

		var path:String = withoutLibrary(Std.string(info.assetPath));
		if(!Paths.fileExists('images/$path.png', IMAGE)) return null;
		return {path: path, scale: partScale(name), pixel: isPartPixel(name)};
	}

	// ------------------------------------------------------------------------------------------
	// The rest of what V-Slice's note styles tell about themselves
	// ------------------------------------------------------------------------------------------

	/**
	 * A rating of the style that pops up ("sick", "good"...), looking like the engine draws it for the style. Styles of scripts
	 * (`ScriptedNoteStyle`) can have their own, and ask for this one with `super.buildJudgementSprite(rating)`.
	 */
	public function buildJudgementSprite(rating:String):FlxSprite
	{
		#if HSCRIPT_ALLOWED
		if(backend.VSliceScripts.callOverride(this, 'buildJudgementSprite', [rating])) return backend.VSliceScripts.overrideResult;
		#end
		// (during a song, the way the engine draws the ratings; elsewhere the style's own picture)
		var game:states.PlayState = states.PlayState.instance;
		var sprite:FlxSprite = (game != null) ? game.makeJudgementSprite((rating != null) ? rating : 'sick', this) : buildPopUpSprite(judgementName(rating));
		lastDefault = sprite;
		return sprite;
	}

	/**
	 * The last rating `buildJudgementSprite()` made as the engine draws it: when a script gives that one back, the engine shows the
	 * rating its own way.
	 */
	public static var lastDefault:FlxSprite = null;

	/**
	 * If the style is a script's with its own `buildJudgementSprite()`.
	 */
	public function hasScriptedJudgement():Bool
	{
		#if HSCRIPT_ALLOWED
		var script:hxc.HxcInstance = hxc.HxcRuntime.getInstance(this);
		return script != null && script.hasMethod('buildJudgementSprite');
		#else
		return false;
		#end
	}

	public function buildNoteSprite(target:Dynamic):Void
	{
		var note:objects.Note = Std.isOfType(target, NoteSprite) ? cast(target, NoteSprite).note : Std.downcast(target, objects.Note);
		if(note != null) applyToNote(note);
	}

	public function applyStrumlineFrames(target:Dynamic):Void
	{
		var strum:objects.StrumNote = Std.downcast(target, objects.StrumNote);
		if(strum != null)
		{
			if(!usesEngineLook('noteStrumline')) applyToStrum(strum);
			// (on V-Slice new frames leave the receptor with no animation, on its first picture: scripts give it its size right after,
			// `updateHitbox()`. One that was lighting up kept its "confirm" here, and was measured by that picture, bigger: it stood
			// off its lane, its notes with it, for the rest of the song)
			strum.playAnim('static', true);
			return;
		}

		// a sprite a script made to look like a receptor
		var sprite:FlxSprite = Std.downcast(target, FlxSprite);
		var frames:FlxAtlasFrames = (sprite != null) ? framesOf(getStrumlineAssetPath()) : null;
		if(frames == null) return;
		sprite.frames = frames;
		sprite.antialiasing = !isPartPixel('noteStrumline');
	}

	/**
	 * Adds "static", "press", "confirm" and "confirm-hold" of a direction to a sprite with the strumline's frames. The engine's receptors
	 * already get them with their frames, by `applyStrumlineFrames()`.
	 */
	public function applyStrumlineAnimations(target:Dynamic, ?direction:Dynamic, ?renderType:String):Void
	{
		if(Std.isOfType(target, objects.StrumNote)) return;
		// (0.9: the kind of picture the receptor has, "sparrow" or "animateatlas". 0.8 didn't give it: the style's own)
		if(renderType == null) renderType = getStrumlineRenderType();
		var animations:Array<Dynamic> = getStrumlineAnimationData(directionOf(direction));
		if(renderType == 'animateatlas')
		{
			funkin.util.assets.FlxAnimationUtil.addTextureAtlasAnimations(target, animations);
			return;
		}
		if(renderType != 'sparrow') return;
		var sprite:FlxSprite = Std.downcast(target, FlxSprite);
		if(sprite == null || sprite.frames == null) return;
		funkin.util.assets.FlxAnimationUtil.addAtlasAnimations(sprite, animations);
	}

	/**
	 * The kind of picture of the receptors (0.9): "sparrow" (a spritesheet) or "animateatlas", the fallback's when the style has none.
	 */
	public function getStrumlineRenderType():String
	{
		var type:Dynamic = partValue('noteStrumline', 'renderType');
		return (type != null) ? Std.string(type) : 'sparrow';
	}

	// A direction given as its number or its name ("left", "down", "up", "right")
	static function directionOf(direction:Dynamic):Int
	{
		if(Std.isOfType(direction, String))
		{
			var index:Int = DIRECTION_NAMES.indexOf(Std.string(direction).toLowerCase());
			return (index > -1) ? index : 0;
		}
		return (direction != null && Std.isOfType(direction, Int)) ? (cast direction:Int) : 0;
	}

	/*
	 * The spritesheets of the style, loaded (V-Slice's: scripts call them to have a style ready before giving it to a strumline,
	 * Darkness Takeover's corrupted notes). The engine's note styles load their pictures when they're used: this is that ahead.
	 */
	public function buildNoteFrames(force:Bool = false):FlxAtlasFrames
		return framesOf(getNoteAssetPath());

	public function buildSplashFrames(force:Bool = false):FlxAtlasFrames
		return framesOf(getSplashAssetPath());

	public function buildHoldCoverFrames(force:Bool = false):FlxAtlasFrames
	{
		var first:FlxAtlasFrames = null;
		for (direction in 0...4)
		{
			var frames:FlxAtlasFrames = framesOf(getHoldCoverDirectionAssetPath(direction));
			if(first == null) first = frames;
		}
		return first;
	}

	static function framesOf(path:String):FlxAtlasFrames
		return (path != null && path.length > 0) ? Paths.getSparrowAtlas(path) : null;

	/**
	 * Makes a sprite a note splash of the style, like V-Slice's do to theirs: its frames, the animations of the four directions
	 * ("splashLEFT0", "splashLEFT1"...), its scale, transparency and blend mode. The engine's own splashes are made elsewhere.
	 */
	public function buildSplashSprite(target:Dynamic):Void
	{
		var sprite:FlxSprite = Std.downcast(target, FlxSprite);
		if(sprite == null) return;
		var frames:FlxAtlasFrames = buildSplashFrames();
		if(frames == null) return;

		sprite.frames = frames;
		sprite.antialiasing = !isPartPixel('noteSplash');
		for (side in ['left', 'right', 'up', 'down'])
		{
			var animations:Array<Dynamic> = partAnimation('noteSplash', side + 'Splashes');
			if(animations == null) continue;
			for (index => animation in animations)
			{
				if(animation == null) continue;
				var named:Dynamic = Reflect.copy(animation);
				named.name = 'splash' + side.toUpperCase() + index;
				funkin.util.assets.FlxAnimationUtil.addAtlasAnimation(sprite, named);
			}
		}

		if(hasField(sprite, 'splashFramerate')) Reflect.setProperty(sprite, 'splashFramerate', getSplashFramerate());
		if(hasField(sprite, 'splashFramerateVariance')) Reflect.setProperty(sprite, 'splashFramerateVariance', getSplashFramerateVariance());
		var alpha:Dynamic = partValue('noteSplash', 'alpha');
		sprite.alpha = (alpha != null) ? alpha : 1.0;
		var blend:Dynamic = partAnimation('noteSplash', 'blendMode');
		sprite.blend = cast ((blend != null) ? Std.string(blend) : 'normal');

		var scale:Float = getSplashScale();
		sprite.scale.set(scale, scale);
		sprite.updateHitbox();
	}

	/**
	 * Makes a sprite a hold cover of the style (V-Slice's are a group with the sprite in `glow`): the frames of the four directions
	 * together, "holdCoverStartPurple", "holdCoverPurple" (looped), "holdCoverEndPurple"... for each one, and its scale.
	 */
	public function buildHoldCoverSprite(target:Dynamic):Void
	{
		var sprite:FlxSprite = Std.downcast(target, FlxSprite);
		var glow:FlxSprite = Std.downcast(Reflect.getProperty(target, 'glow'), FlxSprite);
		if(glow == null) glow = sprite;
		if(glow == null) return;

		var frames:flixel.graphics.frames.FlxFramesCollection = null;
		var added:Array<FlxAtlasFrames> = [];
		for (direction in 0...4)
		{
			var directionFrames:FlxAtlasFrames = framesOf(getHoldCoverDirectionAssetPath(direction));
			if(directionFrames == null || added.contains(directionFrames)) continue;
			added.push(directionFrames);
			frames = (frames == null) ? directionFrames : funkin.util.assets.FlxAnimationUtil.combineFramesCollections(frames, directionFrames);
		}
		if(frames == null) return;

		var pixel:Bool = isPartPixel('holdNoteCover');
		glow.frames = frames;
		glow.antialiasing = !pixel;
		var scale:Float = partScale('holdNoteCover');
		if(sprite != null)
		{
			sprite.antialiasing = !pixel;
			if(sprite != glow)
			{
				sprite.scale.set(scale, scale);
				sprite.updateHitbox();
			}
		}
		if(sprite == glow) glow.scale.set(scale, scale);
		glow.updateHitbox();

		var colors:Array<String> = ['Purple', 'Blue', 'Green', 'Red'];
		for (direction in 0...4)
		{
			var animations:Dynamic = partAnimation('holdNoteCover', DIRECTION_NAMES[direction]);
			if(animations == null) continue;
			for (pair in [['start', 'holdCoverStart'], ['hold', 'holdCover'], ['end', 'holdCoverEnd']])
			{
				var animation:Dynamic = Reflect.field(animations, pair[0]);
				if(animation == null) continue;
				var named:Dynamic = Reflect.copy(animation);
				named.name = pair[1] + colors[direction];
				if(pair[0] == 'hold') named.looped = true;
				funkin.util.assets.FlxAnimationUtil.addAtlasAnimation(glow, named);
			}
		}
	}

	static function hasField(object:Dynamic, field:String):Bool
	{
		var cls:Class<Dynamic> = Type.getClass(object);
		return cls != null && Type.getInstanceFields(cls).contains(field);
	}

	public function isNoteAnimated():Bool return partValue('note', 'animated') == true;
	public function getNoteScale():Float return partScale('note');
	public function getNoteOffsets():Array<Float> return offsetsOf('note');

	public function isHoldNotePixel():Bool return isPartPixel('holdNote');
	public function fetchHoldNoteScale():Float return partScale('holdNote');
	/**
	 * Where the long notes are moved from their place, for one direction (0 to 3) when given: V-Slice 0.9's styles can have one for
	 * each ("leftOffsets"... in the data of their long notes), with the long notes' "offsets" for the ones that don't.
	 */
	public function getHoldNoteOffsets(?direction:Int):Array<Float>
	{
		if(direction != null)
		{
			var own:Array<Float> = partAnimation('holdNote', DIRECTION_NAMES[((direction % 4) + 4) % 4] + 'Offsets');
			if(own != null && own.length > 1) return own;
		}
		return offsetsOf('holdNote');
	}

	public function isSplashAnimated():Bool return partValue('noteSplash', 'animated') == true;
	public function getSplashScale():Float return partScale('noteSplash');

	// (0.9 Preview 5: each part's own value, then its fallback's, then the default)
	public function isNotePixel():Bool return isPartPixel('note');
	public function isStrumlinePixel():Bool return isPartPixel('noteStrumline');
	public function isSplashPixel():Bool return isPartPixel('noteSplash');
	public function isHoldCoverPixel():Bool return isPartPixel('holdNoteCover');
	public function getHoldCoverScale():Float return partScale('holdNoteCover');

	public function getSplashAlpha():Float
	{
		var alpha:Dynamic = partValue('noteSplash', 'alpha');
		return (alpha != null) ? alpha : 1.0;
	}

	// (in the splash's "data", like its animations)
	public function getSplashBlendMode():String
	{
		var mode:Dynamic = partAnimation('noteSplash', 'blendMode');
		return (mode != null) ? Std.string(mode) : 'normal';
	}
	public function getSplashOffsets():Array<Float> return offsetsOf('noteSplash');
	public function getSplashFramerate():Int
	{
		var rate:Dynamic = partAnimation('noteSplash', 'framerateDefault');
		return (rate != null) ? Std.int(rate) : 24;
	}
	public function getSplashFramerateVariance():Int
	{
		var variance:Dynamic = partAnimation('noteSplash', 'framerateVariance');
		return (variance != null) ? Std.int(variance) : 2;
	}

	public function getHoldCoverOffsets():Array<Float> return offsetsOf('holdNoteCover');

	public function isJudgementSpritePixel(rating:String):Bool return isPartPixel(judgementName(rating));
	public function getJudgementSpriteOffsets(rating:String):Array<Float> return offsetsOf(judgementName(rating));

	public function isComboNumSpritePixel(digit:Int):Bool return isPartPixel('comboNumber$digit');
	public function getComboNumSpriteOffsets(digit:Int):Array<Float> return offsetsOf('comboNumber$digit');
	public function buildComboNumSprite(digit:Int):FunkinSprite return buildPopUpSprite('comboNumber$digit');

	static function judgementName(rating:String):String
		return (rating == null || rating.length < 1) ? 'judgementSick' : 'judgement' + rating.charAt(0).toUpperCase() + rating.substr(1).toLowerCase();

	function offsetsOf(name:String):Array<Float>
	{
		var offsets:Array<Float> = partValue(name, 'offsets');
		return (offsets != null && offsets.length > 1) ? offsets : [0, 0];
	}

	function buildPopUpSprite(name:String):FunkinSprite
	{
		var info:Dynamic = part(name);
		if(info == null) return null;

		var sprite:FunkinSprite = new FunkinSprite();
		sprite.loadTexture(withoutLibrary(Std.string(info.assetPath)));
		var scale:Float = partScale(name);
		sprite.scale.set(scale, scale);
		sprite.updateHitbox();
		sprite.antialiasing = !isPartPixel(name) && ClientPrefs.data.antialiasing;
		return sprite;
	}

	public function destroy():Void {}

	public function getStrumlineScale():Float
	{
		var asset:Dynamic = (data.assets != null) ? data.assets.noteStrumline : null;
		if(asset == null || asset.scale == null) return (fallback != null) ? fallback.getStrumlineScale() : 1.0;
		return asset.scale;
	}

	/**
	 * How much room one of the style's receptors takes on V-Slice: the first picture of their spritesheet at their scale, with the
	 * picture centered on it (`StrumlineNote.setup()`). Null when the spritesheet can't be found.
	 */
	public function getStrumlineSize():FlxPoint
	{
		var asset:Dynamic = (data.assets != null) ? data.assets.noteStrumline : null;
		if(asset == null || asset.assetPath == null) return (fallback != null) ? fallback.getStrumlineSize() : null;

		var sheet:String = readSheet(withoutLibrary(Std.string(asset.assetPath)));
		if(sheet == null) return null;

		try
		{
			for (frame in Xml.parse(sheet).firstElement().elementsNamed('SubTexture'))
			{
				var width:Null<Float> = Std.parseFloat(frame.exists('frameWidth') ? frame.get('frameWidth') : frame.get('width'));
				var height:Null<Float> = Std.parseFloat(frame.exists('frameHeight') ? frame.get('frameHeight') : frame.get('height'));
				if(Math.isNaN(width) || Math.isNaN(height)) return null;

				var scale:Float = isSizedByWidth() ? Std.int(funkin.play.notes.Strumline.STRUMLINE_SIZE * getStrumlineScale()) / width : getStrumlineScale();
				return FlxPoint.get(width * scale, height * scale);
			}
		}
		catch(e:Dynamic) {}
		return null;
	}

	// The text of a spritesheet's file (".xml") of the style, by the path of its picture
	static function readSheet(key:String):String
	{
		#if MODS_ALLOWED
		var modFile:String = Paths.modsXml(key);
		if(FileSystem.exists(modFile)) return File.getContent(modFile);

		for (mod in [Mods.currentModDirectory, backend.PolymodCompat.BASE_MOD])
		{
			if(mod == null || mod.length < 1) continue;
			var found:String = backend.PolymodCompat.findFile(mod, 'images/$key.xml');
			if(found != null) return File.getContent(found);
		}
		#end

		var path:String = Paths.getPath('images/$key.xml', TEXT);
		#if sys
		if(FileSystem.exists(path)) return File.getContent(path);
		#end
		return openfl.utils.Assets.exists(path, TEXT) ? openfl.utils.Assets.getText(path) : null;
	}

	public function toString():String return 'NoteStyle($id)';
}
