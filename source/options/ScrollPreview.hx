package options;

import flixel.FlxSprite;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.graphics.frames.FlxAtlasFrames;
import objects.Note;
import shaders.RGBPalette;

using StringTools;

class ScrollPreview extends FlxTypedGroup<FlxSprite>
{
    public static inline var SPACING:Float = 88;
    var lastSpacing:Float = 0;

    static inline var TRAVEL_TIME:Float = 1.05;
    static inline var CYCLE_TIME:Float = 1.6;

    var receptors:Array<FlxSprite> = [];
    var arrows:Array<FlxSprite> = [];
    var laneSizes:Array<Float> = [];
    var palettes:Array<RGBPalette> = [];

    var elapsedTime:Float = 0;
    var scrollMix:Float = 0;
    var lastDownscroll:Bool = false;
    var coloredSkin:Bool = false;
    var previewShown:Float = 0;

    public function new()
    {
        super();

        var directions:Array<String> = [
            'left', 'down', 'up', 'right'
        ];

        var colors:Array<String> = [
            'purple', 'blue', 'green', 'red'
        ];

        var skin:String = Note.defaultNoteSkin;
        var customSkin:String = skin + Note.getNoteSkinPostfix();

        if(Paths.fileExists('images/$customSkin.png', IMAGE) &&
            Paths.fileExists('images/$customSkin.xml', TEXT))
        {
            skin = customSkin;
        }

        var atlas:FlxAtlasFrames = Paths.getSparrowAtlas(skin);

        if(!supportsSkin(atlas, directions, colors))
        {
            skin = Note.defaultNoteSkin;
            atlas = Paths.getSparrowAtlas(skin);
        }

        coloredSkin = psychlua.LegacyCompat.isColoredSkin(skin);

        for(i in 0...4)
        {
            var palette:RGBPalette = new RGBPalette();

            var rgb = ClientPrefs.data.arrowRGB[i];

            palette.r = rgb[0];
            palette.g = rgb[1];
            palette.b = rgb[2];

            palettes.push(palette);

            // Moving note.
            var arrow:FlxSprite = new FlxSprite();
            arrow.frames = atlas;

            arrow.animation.addByPrefix(
                'scroll', colors[i] + '0'
            );

            arrow.animation.play('scroll');

            if(!coloredSkin)
                arrow.shader = palette.shader;

            prepareSprite(arrow);

            arrows.push(arrow);

            var receptor:FlxSprite = new FlxSprite();
            receptor.frames = atlas;

            receptor.animation.addByPrefix(
                'static',
                'arrow' + directions[i].toUpperCase()
            );

            receptor.animation.addByPrefix(
                'confirm',
                directions[i] + ' confirm',
                24,
                false
            );

            receptor.animation.play('static');

            prepareSprite(receptor);

            // The confirm frames include a glow. Only the resting artwork determines the scale.
            laneSizes.push(Math.max(Math.max(arrow.frameWidth, arrow.frameHeight),
                Math.max(receptor.frameWidth, receptor.frameHeight)));
            receptors.push(receptor);
            add(receptor);
        }

        for(arrow in arrows) add(arrow);

        visible = false;
        active = false;
    }

    function supportsSkin(atlas:FlxAtlasFrames,
        directions:Array<String>, colors:Array<String>):Bool
    {
        if(atlas == null) return false;

        for(i in 0...4)
        {
            if(!hasPrefix(atlas, colors[i] + '0') ||
                !hasPrefix(atlas, 'arrow' +
                    directions[i].toUpperCase()) ||
                !hasPrefix(atlas, directions[i] + ' confirm'))
            {
                return false;
            }
        }

        return true;
    }

    function hasPrefix(atlas:FlxAtlasFrames, prefix:String):Bool
    {
        for(frame in atlas.frames)
        {
            if(frame.name != null && frame.name.startsWith(prefix))
                return true;
        }

        return false;
    }

    function prepareSprite(sprite:FlxSprite):Void
    {
        sprite.antialiasing = ClientPrefs.data.antialiasing;
        sprite.scrollFactor.set();
        sprite.moves = false;
    }

    function fitSprite(sprite:FlxSprite, scale:Float):Void
    {
        sprite.scale.set(scale, scale);
        sprite.updateHitbox();
        sprite.centerOffsets();
        sprite.centerOrigin();
    }

    function centerAt(sprite:FlxSprite, x:Float, y:Float):Void
    {
        sprite.setPosition(
            x - sprite.width / 2,
            y - sprite.height / 2
        );
    }

    public function showPreview(elapsed:Float, downscroll:Bool, left:Float, spacing:Float, top:Float, bottom:Float, wanted:Bool = true):Void
    {
        if(!visible)
        {
            if(!wanted) return;

            scrollMix = downscroll ? 1 : 0;
            lastDownscroll = downscroll;
            elapsedTime = 0;
            previewShown = 0;

            visible = true;
            active = true;
        }

        // Fade in and out, like the Visuals preview.
        previewShown = wanted
            ? Math.min(1, previewShown + elapsed * 4)
            : Math.max(0, previewShown - elapsed * 5);

        if(!wanted && previewShown <= 0)
        {
            hidePreview();
            return;
        }

        var fade:Float = FlxEase.quadOut(previewShown);
        var slide:Float = -30 * (1 - fade);

        top += slide;
        bottom += slide;

        // Keep the direction while fading out.
        if(!wanted)
            downscroll = lastDownscroll;

        // Reset moving notes when the direction changes.
        if(lastDownscroll != downscroll)
        {
            lastDownscroll = downscroll;
            elapsedTime = 0;
        }

        // Smooth transition between both positions.
        if(downscroll)
            scrollMix = Math.min(1, scrollMix + elapsed * 3.5);
        else
            scrollMix = Math.max(0, scrollMix - elapsed * 3.5);

        var eased:Float = FlxEase.quadInOut(scrollMix);

        var receptorY:Float = FlxMath.lerp(top, bottom, eased);

        var transitioning:Bool = downscroll
            ? scrollMix < 1
            : scrollMix > 0;

        if(!transitioning)
            elapsedTime += elapsed;

        var resized = spacing != lastSpacing;
        lastSpacing = spacing;
        for(i in 0...4)
        {
            var receptor = receptors[i];
            var arrow = arrows[i];

            if(resized) fitSprite(arrow, Math.min(0.7, (spacing - 6) / Math.max(1, laneSizes[i])));
            var laneX:Float = left + spacing * (i + 0.5);

            var time:Float = elapsedTime - i * 0.24;
            var phase:Float = Math.max(0, time) % CYCLE_TIME;

            var hit:Bool = !transitioning &&
                time >= 0 &&
                phase >= TRAVEL_TIME &&
                phase < TRAVEL_TIME + 0.14;

            var anim:String = hit ? 'confirm' : 'static';

            var changed = receptor.animation.curAnim == null ||
                receptor.animation.curAnim.name != anim;
            if(changed)
            {
                receptor.animation.play(anim, true);
                receptor.shader = hit && !coloredSkin
                    ? palettes[i].shader
                    : null;
            }
            if(changed || resized) fitSprite(receptor, arrow.scale.x);
            centerAt(receptor, laneX, receptorY);
            receptor.alpha = fade;

            // Hide moving notes while receptors change sides.
            arrow.visible = !transitioning &&
                time >= 0 &&
                phase < TRAVEL_TIME;

            if(arrow.visible)
            {
                var progress:Float = phase / TRAVEL_TIME;
                var startY:Float = downscroll ? top : bottom;

                var noteY:Float = FlxMath.lerp(
                    startY,
                    receptorY,
                    progress
                );

                centerAt(arrow, laneX, noteY);

                arrow.alpha = fade * Math.min(1, progress * 8);
            }
        }
    }

    public function hidePreview():Void
    {
        visible = false;
        active = false;
        elapsedTime = 0;
        previewShown = 0;
    }
}
