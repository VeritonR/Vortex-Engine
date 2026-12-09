package states;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import backend.NetworkManager;

/**
 * Online: the other player was knocked out. Looks like the results screen (OnlineResultsSubstate): a dimmed song, a gold title.
 */
class VictorySubstate extends MusicBeatSubstate {

    var leaving:Bool = false;

    override function create() {

        // ---> THE CAMERA <---
        this.cameras = [PlayState.instance.camOther];

        // (the song stops, with both voices: the opponent's went on singing when they were apart)
        var game = PlayState.instance;
        // (the other player was knocked out: a match won)
        #if ACHIEVEMENTS_ALLOWED
        if (!game.cpuControlled)
        {
            Achievements.unlock('online_match');
            Achievements.unlock('online_win');
        }
        #end
        if (FlxG.sound.music != null) FlxG.sound.music.stop();
        if (game.vocals != null) game.vocals.stop();
        if (game.opponentVocals != null) game.opponentVocals.stop();
        if (game.camHUD != null) FlxTween.tween(game.camHUD, {alpha: 0}, 0.4);

        var dim = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
        dim.scale.set(FlxG.width, FlxG.height);
        dim.updateHitbox();
        dim.alpha = 0;
        add(dim);
        FlxTween.tween(dim, {alpha: 0.7}, 0.5);

        var title = makeText(0, FlxG.height * 0.5 - 110, FlxG.width, Language.getPhrase('online_victory', "VICTORY"), 96, 0xFFFFD34D);
        title.scale.set(1.4, 1.4);
        FlxTween.tween(title.scale, {x: 1, y: 1}, 0.5, {ease: FlxEase.backOut});

        makeText(0, FlxG.height * 0.5 + 10, FlxG.width,
            Language.getPhrase('online_knocked_out', "{1} was knocked out", [NetworkManager.opponentNickname]), 28, 0xFFDDDDDD);

        var hintText = makeText(0, FlxG.height - 76, FlxG.width, Language.getPhrase('online_knockout_leave', "Press ENTER to leave"), 22, 0xFFBBBBBB);
        hintText.alpha = 0;
        FlxTween.tween(hintText, {alpha: 1}, 0.4, {startDelay: 1});

        super.create();
    }

    function makeText(x:Float, y:Float, width:Float, text:String, size:Int, color:FlxColor):FlxText {
        var t = new FlxText(x, y, width, text, size);
        t.setFormat(Paths.font('vcr.ttf'), size, color, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        t.borderSize = 2;
        add(t);
        return t;
    }

    override function update(elapsed:Float) {
        super.update(elapsed);

        // ---> IF THE LOSER LEFT FIRST <---
        if (!NetworkManager.connected && !leaving) {
            // the opponent closed the game: no reason to wait for it
            leaveToLobby();
            return;
        }
        if (NetworkManager.connected && !leaving) {
            var msgs = NetworkManager.getNewMessages();
            for (msg in msgs) {
                if (msg == "RETURN_TO_LOBBY" && !leaving) {
                    leaveToLobby();
                }
            }
        }

        // ---> TELLS THE LOSER WHEN THE WINNER PRESSES ENTER <---
        if (controls.ACCEPT && !leaving) {
            if (NetworkManager.connected) {
                NetworkManager.send("RETURN_TO_LOBBY");
            }
            leaveToLobby();
        }
    }

    function leaveToLobby() {
        leaving = true;
        // (the connection stays: both go back to the lobby and the host picks the next song)
        FlxG.sound.playMusic(Paths.music('freakyMenu'));

        // ---> V-Slice's own transition between screens <---
        backend.StickerTransition.prepare();
        backend.StickerTransition.switchState(states.MultiplayerMenuState.lobby());
    }
}
