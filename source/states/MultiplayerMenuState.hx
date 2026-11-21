package states;

import backend.NetworkManager;
import backend.Upnp;
import backend.OnlineChat;
import backend.ModTransfer;
import backend.Highscore;
import backend.Song;
import backend.ClientPrefs;
import backend.WeekData;
import backend.Difficulty;
import objects.HealthIcon;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import flixel.math.FlxMath;
import openfl.events.KeyboardEvent;

class MultiplayerMenuState extends MusicBeatState
{
    // A text of the online menus in the game's language (English if it has no translation: see "online_" in the .lang files)
    public static function t(key:String, english:String, ?values:Array<Dynamic>):String
        return Language.getPhrase('online_' + key, english, values);

    var titleText:FlxText;
    var statusText:FlxText;
    var upnpText:FlxText;

    // A mod the other player doesn't have, sent by the host after they accept it (see backend.ModTransfer)
    var transferBg:FlxSprite;
    var transferText:FlxText;
    // the host: "checking" (asked if the other one has the song), "offered", "sending"; null when nothing is going on
    var transferStage:String = null;
    var transferTime:Float = 0;
    var transferFolder:String = null;
    // the one who joined: what the host offers, until it's answered
    var pendingOffer:{folder:String, bytes:Float, files:Int} = null;

    // The other player's preferences (P in the lobby)
    var prefsHint:FlxText;
    var prefsBg:FlxSprite;
    var prefsText:FlxText;
    var showingPrefs:Bool = false;

    var connectionMenu:flixel.group.FlxGroup.FlxTypedGroup<Alphabet>;
    var connOptions:Array<String> = [t('host_game', 'Host Game'), t('join_game', 'Join Game')];
    var curConnSelected:Int = 0;

    var hostLobby:flixel.group.FlxGroup.FlxTypedGroup<Alphabet>;
    var songList:Array<String> = [];
    // the week and the mod folder of each song of the list, to find the same one on the other PC
    var songWeeks:Array<String> = [];
    var songFolders:Array<String> = [];
    var iconArray:Array<HealthIcon> = [];
    var curSongSelected:Int = 0;

    var diffText:FlxText;
    var curDifficulty:Int = 1;

    var nicknameText:FlxText;
    var hostRoleText:FlxText;
    var hostRoleHintText:FlxText;
    var currentRole:String = 'bf';

    var clientWaitText:FlxText;
    var inLobby:Bool = false;

    var typingIP:Bool = false;
    var typedIP:String = "";
    var typingNickname:Bool = false;
    var typedNickname:String = "";
    var promptText:FlxText;

    // Test runs (see DirectPlay): the host picks this song as soon as the other player is there
    public static var testSong:String = null;
    // Test runs: a mod offered by the host is taken right away ("--onlineaccept")
    public static var testAcceptMods:Bool = false;
    public static var testDifficulty:String = null;
    public static var testRole:String = 'bf';
    public static var testRounds:Int = 1;
    public static var testWinCondition:String = null;

    // The match's setup, after the host picks a song: how it's won and who plays which side. The one who joined sees it as the
    // host changes it ("LOBBY_VIEW" says if it's open and the condition)
    var setupPanel:flixel.group.FlxGroup;
    var setupTitle:FlxText;
    var setupSong:FlxText;
    var setupCondition:FlxText;
    var setupConditionInfo:FlxText;
    var setupSide:FlxText;
    var setupHint:FlxText;
    var configuring:Bool = false;
    var setupRow:Int = 0;
    var winCondition:String = 'score';
    // (the one who joined: if the host has the setup open)
    var hostConfiguring:Bool = false;

    // What the host has selected, sent to the other player as it changes ("LOBBY_VIEW|song|mod folder|difficulty|host's side"):
    // the one who joined watches the host choose. The last one sent, to not send the same again
    var lastLobbyView:String = null;
    // (the one who joined: if a view of the host's list came already)
    var gotLobbyView:Bool = false;

    // a message for a few seconds under the status (a song that couldn't be opened...)
    var noticeTime:Float = 0;
    var notice:String = null;

    override function create()
    {
        // what the player had before the match (see NetworkManager.applyMatchSettings())
        NetworkManager.restoreSettings();

        #if DISCORD_ALLOWED
        if(NetworkManager.connected) DiscordClient.setParty(2, 2);
        DiscordClient.changePresence(Language.getPhrase('discord_online_lobby', 'In the Online Lobby'), null, 'online');
        #end

        if(!NetworkManager.connected && !NetworkManager.busy && NetworkManager.statusString == "Disconnected")
            NetworkManager.statusString = Language.getPhrase('online_status_disconnected', "Disconnected");

        if(FlxG.save.data.multiplayerNickname != null) {
            NetworkManager.myNickname = NetworkManager.cleanNickname(FlxG.save.data.multiplayerNickname);
        }

        var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
        bg.color = 0xFF453C6E;
        bg.screenCenter();
        bg.antialiasing = ClientPrefs.data.antialiasing;
        add(bg);

        // a faint grid going by, and a dark band at the top and the bottom for the texts there
        var grid = new flixel.addons.display.FlxBackdrop(flixel.addons.display.FlxGridOverlay.createGrid(80, 80, 160, 160, true, 0x0AFFFFFF, 0x0));
        grid.velocity.set(18, 12);
        add(grid);
        var topBand:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, 128, 0x99000000);
        add(topBand);
        var bottomBand:FlxSprite = new FlxSprite(0, FlxG.height - 112).makeGraphic(FlxG.width, 112, 0x99000000);
        add(bottomBand);

        titleText = new FlxText(0, 20, FlxG.width, t('lobby', "LOBBY"), 48);
        titleText.setFormat(Paths.font("vcr.ttf"), 48, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(titleText);

        statusText = new FlxText(0, 80, FlxG.width, NetworkManager.statusString, 32);
        statusText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.YELLOW, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(statusText);

        // (while hosting: if the router opened the port by itself, see backend.Upnp)
        upnpText = new FlxText(80, 140, FlxG.width - 160, "", 20);
        upnpText.setFormat(Paths.font("vcr.ttf"), 20, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        upnpText.visible = false;
        add(upnpText);

        // (under the top band: the Tutorial button is in its corner)
        diffText = new FlxText(FlxG.width - 400, 140, 380, "< HARD >", 36);
        diffText.setFormat(Paths.font("vcr.ttf"), 36, FlxColor.WHITE, RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        diffText.visible = false;
        add(diffText);

        nicknameText = new FlxText(FlxG.width - 400, 70, 380, nicknameLabel(NetworkManager.myNickname), 24);
        nicknameText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.CYAN, RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(nicknameText);

        #if MODS_ALLOWED
        var oldModDir:String = backend.Mods.currentModDirectory;
        #end

        WeekData.reloadWeekFiles(false);
        for (i in 0...WeekData.weeksList.length) {
            var week:WeekData = WeekData.weeksLoaded.get(WeekData.weeksList[i]);
            if (week != null && week.songs != null) {
                #if MODS_ALLOWED
                backend.Mods.currentModDirectory = week.folder;
                #end
                for (j in 0...week.songs.length) {
                    var songName:String = week.songs[j][0];
                    var iconName:String = week.songs[j][1];
                    if (songList.indexOf(songName) == -1) {
                        songList.push(songName);
                        songWeeks.push(WeekData.weeksList[i]);
                        songFolders.push(week.folder != null ? week.folder : "");
                        var icon:HealthIcon = new HealthIcon(iconName);
                        iconArray.push(icon);
                    }
                }
            }
        }

        #if MODS_ALLOWED
        backend.Mods.currentModDirectory = oldModDir;
        #end

        if (songList.length == 0) {
            songList = ['Bopeebo'];
            songWeeks = [""];
            songFolders = [""];
        }

        hostLobby = new flixel.group.FlxGroup.FlxTypedGroup<Alphabet>();
        add(hostLobby);

        for (i in 0...songList.length) {
            var songText:Alphabet = new Alphabet(90, 320, songList[i], true);
            songText.targetY = i;
            hostLobby.add(songText);

            var icon = iconArray[i];
            if (icon != null) {
                add(icon);
                icon.visible = false;
                icon.active = false; //(placed by the list, and it doesn't change by itself: nothing to update)
            }
        }

        // As músicas só aparecem no lobby do host
        hostLobby.visible = false;

        connectionMenu = new flixel.group.FlxGroup.FlxTypedGroup<Alphabet>();
        add(connectionMenu);

        for (i in 0...connOptions.length) {
            // (a menu item goes to its start position plus how far it is from the selected one: they all start at the same place)
            var text:Alphabet = new Alphabet(0, 300, connOptions[i], true);
            text.isMenuItem = true;
            text.targetY = i;
            text.screenCenter(X);
            text.startPosition.x = text.x;
            text.snapToPosition();
            connectionMenu.add(text);
        }

        promptText = new FlxText(0, 350, FlxG.width, "", 32);
        promptText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        promptText.visible = false;
        add(promptText);

        clientWaitText = new FlxText(0, 400, FlxG.width, t('waiting_host', "Waiting for Host...\n\n(ESC to leave)"), 32);
        clientWaitText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.CYAN, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        clientWaitText.visible = false;
        add(clientWaitText);

        hostRoleText = new FlxText(0, FlxG.height - 100, FlxG.width, t('playing_right', t('playing_right', "< Playing with: Right Side (BF) >")), 32);
        hostRoleText.setFormat(Paths.font("vcr.ttf"), 32, FlxColor.LIME, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        hostRoleText.visible = false;
        add(hostRoleText);

        hostRoleHintText = new FlxText(0, FlxG.height - 60, FlxG.width, t('shift_hint', "(Press SHIFT to change character)"), 20);
        hostRoleHintText.setFormat(Paths.font("vcr.ttf"), 20, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        hostRoleHintText.visible = false;
        add(hostRoleHintText);

        makeSetupPanel();

        transferBg = new FlxSprite().makeGraphic(FlxG.width - 160, 230, 0xE01C0A30);
        transferBg.screenCenter();
        transferBg.visible = false;
        add(transferBg);
        transferText = new FlxText(transferBg.x + 20, transferBg.y + 20, transferBg.width - 40, "", 24);
        transferText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        transferText.visible = false;
        add(transferText);

        prefsHint = new FlxText(FlxG.width - 410, FlxG.height - 28, 400, "", 16);
        prefsHint.setFormat(Paths.font("vcr.ttf"), 18, FlxColor.WHITE, RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        prefsHint.visible = false;
        add(prefsHint);
        prefsBg = new FlxSprite().makeGraphic(560, 330, 0xE01C0A30);
        prefsBg.screenCenter();
        prefsBg.visible = false;
        add(prefsBg);
        prefsText = new FlxText(prefsBg.x + 24, prefsBg.y + 20, prefsBg.width - 48, "", 22);
        prefsText.setFormat(Paths.font("vcr.ttf"), 22, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        prefsText.visible = false;
        add(prefsText);

        changeConnSelection(0);
        super.create();

        #if mobile
        // (a phone's keyboard on the screen types through text, not keys)
        lime.app.Application.current.window.onTextInput.add(onScreenKeyboard);
        #else
        FlxG.stage.addEventListener(KeyboardEvent.KEY_DOWN, onTextInput);
        #end
    }

    override function destroy() {
        #if mobile
        lime.app.Application.current.window.onTextInput.remove(onScreenKeyboard);
        lime.app.Application.current.window.textInputEnabled = false;
        #else
        FlxG.stage.removeEventListener(KeyboardEvent.KEY_DOWN, onTextInput);
        #end
        super.destroy();
    }

    // What the phone's keyboard typed, letter by letter like the keys of a computer's
    function onScreenKeyboard(text:String) {
        for (i in 0...text.length) typeChar(text.charCodeAt(i));
    }

    // The nickname's text, as it says how to change it (a tap on a phone, TAB on a computer: there's no TAB on a phone's keyboard)
    static function nicknameLabel(nickname:String):String {
        #if mobile
        return t('nick_touch', "Nick: {1}\n(Tap to change)", [nickname]);
        #else
        return t('nick', "Nick: {1}\n[TAB] To Change", [nickname]);
        #end
    }

    // Captura APENAS o texto digitado aqui. Os botões de controle (ENTER, ESC) ficam no update().
    function onTextInput(e:KeyboardEvent) {
        // (CTRL+V pastes: its "v" isn't typed. AltGr is CTRL+ALT on Windows and types letters like "@", those go on)
        if ((e.ctrlKey && !e.altKey) || e.commandKey) return;
        typeChar(e.charCode);
    }

    function typeChar(charCode:Int) {
        if (typingNickname) {
            if (charCode >= 32 && charCode <= 126 && charCode != 124 && typedNickname.length < 15) { //(124 is "|", which separates the messages)
                typedNickname += String.fromCharCode(charCode);
            }
        }
        else if (typingIP) {
            if (addressChar(charCode) && typedIP.length < 64) {
                typedIP += String.fromCharCode(charCode);
            }
        }
    }

    // What the host's address can have: an IP ("26.12.0.5"), or a tunnel's name and port ("name.gl.at.ply.gg:12345")
    static function addressChar(code:Int):Bool
        return (code >= 48 && code <= 57) || (code >= 97 && code <= 122) || (code >= 65 && code <= 90) || code == 46 || code == 45 || code == 58 || code == 95;

    function showNotice(text:String) {
        notice = text;
        noticeTime = 5;
    }

    override function update(elapsed:Float)
    {
        super.update(elapsed);

        var status:String = NetworkManager.statusString;
        if (NetworkManager.connected) {
            status += t('vs', "  (vs {1})", [NetworkManager.opponentNickname]);
            if (NetworkManager.latency > 0) status += "  Ping: " + Math.round(NetworkManager.latency * 2) + "ms";
        }
        // (green when there's a match, yellow while waiting or connecting, gray without one)
        var statusColor:FlxColor = NetworkManager.connected ? 0xFF7CFC9A : (NetworkManager.busy ? FlxColor.YELLOW : 0xFFB8B8C8);
        if (noticeTime > 0) {
            noticeTime -= elapsed;
            status = notice;
            statusColor = 0xFFFFB347;
        }
        if (statusText.text != status) statusText.text = status;
        statusText.color = statusColor;
        updateUpnpText();
        OnlineChat.blocked = typingIP || typingNickname; //(the chat key types a letter there)

        // A conexão caiu (ou o outro saiu): de volta à escolha de criar ou entrar
        if (inLobby && !NetworkManager.connected) {
            leaveLobby();
        }

        if (NetworkManager.connected && !inLobby) {
            inLobby = true;
            NetworkManager.log('in the lobby (' + (NetworkManager.isHost ? 'host' : 'client') + '), playing against ' + NetworkManager.opponentNickname);
            connectionMenu.visible = false;
            promptText.visible = false;
            typingIP = false;

            NetworkManager.send("NICK_EXCHANGE|" + NetworkManager.myNickname);
            NetworkManager.sendPrefs();

            if (NetworkManager.isHost) {
                hostLobby.visible = true;
                diffText.visible = true;
                hostRoleText.visible = true;
                hostRoleHintText.visible = true;
                // (back from a match: on the song, the difficulty and the side picked before)
                changeSongSelection(rememberedSongIndex() - curSongSelected);
                if (rememberedRole != null) setRole(rememberedRole);
                for (item in hostLobby.members) {
                    item.y = 320 + (item.targetY * 130);
                    item.x = 90 + (Math.abs(item.targetY) * 20);
                }

                if (testSong != null && testRounds > 0) {
                    testRounds--;
                    var index:Int = findSong(testSong, null);
                    for (i in 0...songList.length)
                        if (Paths.formatToSongPath(songList[i]) == Paths.formatToSongPath(testSong)) index = i;
                    if (index > -1) {
                        changeSongSelection(index - curSongSelected);
                        if (testDifficulty != null)
                            for (i in 0...Difficulty.list.length)
                                if (Difficulty.list[i].toLowerCase() == testDifficulty.toLowerCase()) curDifficulty = i;
                        currentRole = testRole;
                        if (testWinCondition != null) winCondition = NetworkManager.validCondition(testWinCondition);
                        NetworkManager.winCondition = winCondition;
                        // (a moment for the other player to be in the lobby too, then the same way as picking it:
                        // they're offered the mod if they don't have it)
                        new flixel.util.FlxTimer().start(1, function(_) startMatch());
                    }
                }
                sendLobbyView();
            } else {
                clientWaitText.visible = true;
                gotLobbyView = false;
                // (the host answers with what it has selected, see sendLobbyView())
                NetworkManager.send("LOBBY_ASK");
            }
        }

        // The list of songs is only worked on while it's shown, and only the songs near the screen: with mods there can be hundreds,
        // each one letters with animations, and updating them all on every frame (hidden on the Host / Join screen too) took a few
        // milliseconds a frame, and a pause every few seconds for the memory they used
        var listShown:Bool = inLobby && hostLobby.visible && !typingNickname;
        hostLobby.active = listShown;
        if (listShown) {
            var lerpVal:Float = FlxMath.bound(elapsed * 9.6, 0, 1);
            for (i in 0...hostLobby.length) {
                var item = hostLobby.members[i];
                var icon = iconArray[i];
                var intendedY = 320 + (item.targetY * 130);

                // (only what's near the screen moves: there can be hundreds of songs with mods)
                if (Math.abs(item.targetY) > 6 && (item.y < -400 || item.y > FlxG.height + 400)) {
                    item.y = intendedY;
                    item.visible = item.active = false;
                    if (icon != null) icon.visible = false;
                    continue;
                }
                item.visible = item.active = true;

                item.y = FlxMath.lerp(item.y, intendedY, lerpVal);
                item.x = FlxMath.lerp(item.x, 90 + (Math.abs(item.targetY) * 20), lerpVal);
                // (the ones going up fade away before they get to the title and the status, and the ones going down before the
                // texts of the sides at the bottom)
                item.alpha = ((item.targetY == 0) ? 1 : 0.6) * FlxMath.bound((item.y - 120) / 70, 0, 1)
                    * FlxMath.bound((FlxG.height - 170 - item.y) / 70, 0, 1);

                if (icon != null) {
                    icon.visible = true;
                    icon.alpha = item.alpha;
                    icon.x = item.x + item.width + 10;
                    icon.y = item.y - 15;
                }
            }
        }

        if (NetworkManager.connected) {
            // (the messages of the match that was just played, which nobody needs anymore, are skipped)
            var lobbyView:String = null;
            for (msg in NetworkManager.getNewMessages()) {
                if (msg == "LOBBY_ASK" && NetworkManager.isHost && inLobby) {
                    lastLobbyView = null;
                    sendLobbyView();
                }
                else if (StringTools.startsWith(msg, "LOBBY_VIEW|") && !NetworkManager.isHost) lobbyView = msg;
                else if (StringTools.startsWith(msg, "HAS_") || StringTools.startsWith(msg, "MOD_")) transferMessage(msg);
            }
            if (lobbyView != null && inLobby) showLobbyView(lobbyView);

            var loadMsg:String = NetworkManager.takePendingLoadSong();
            if (loadMsg != null && !NetworkManager.isHost) {
                var data = loadMsg.split("|");
                var songName = data[1];
                var difficulty:Null<Int> = Std.parseInt(data[2]);
                var receivedHostRole = data[3];
                var diffName:String = (data.length > 4) ? data[4] : "";
                var folder:String = (data.length > 5) ? data[5] : "";
                NetworkManager.winCondition = NetworkManager.validCondition((data.length > 6) ? data[6] : null);

                var index:Int = findSong(songName, folder);
                if (index > -1) selectWeekOf(index);
                else Difficulty.loadFromWeek();

                // (the host's difficulty by its name, the number could be another one here)
                if (diffName.length > 0) {
                    for (i in 0...Difficulty.list.length) {
                        if (Difficulty.list[i].toLowerCase() == diffName.toLowerCase()) {
                            difficulty = i;
                            break;
                        }
                    }
                }
                if (difficulty == null) difficulty = 0;

                var imTheOpponent:Bool = (receivedHostRole == 'bf');
                if (index < 0 || !forceLoadSong(index, difficulty, imTheOpponent)) {
                    NetworkManager.send("LOAD_FAILED|" + songName);
                    showNotice(t('cant_open_mod', "Couldn't open \"{1}\" (is the mod installed?)", [songName]));
                    FlxG.sound.play(Paths.sound('cancelMenu'));
                }
            }
        }

        updateTransferText(elapsed);
        if (pendingOffer != null) {
            answerOffer();
            return;
        }

        prefsHint.visible = inLobby;
        if (inLobby) prefsHint.text = t('prefs_hint', "P: {1}'s preferences", [NetworkManager.opponentNickname]);
        if (!inLobby || OnlineChat.typing || typingNickname || typingIP) showingPrefs = false;
        else if (FlxG.keys.justPressed.P) {
            showingPrefs = !showingPrefs;
            FlxG.sound.play(Paths.sound(showingPrefs ? 'scrollMenu' : 'cancelMenu'));
        }
        prefsBg.visible = prefsText.visible = showingPrefs;
        if (showingPrefs) {
            updatePrefsText();
            // (the panel takes the keys while it's open: ESC closes it)
            if (controls.BACK || controls.ACCEPT) {
                showingPrefs = false;
                FlxG.sound.play(Paths.sound('cancelMenu'));
            }
            return;
        }

        #if mobile
        // (the phone's keyboard shows up while something is typed)
        var keyboardWanted:Bool = typingIP || typingNickname;
        if (lime.app.Application.current.window.textInputEnabled != keyboardWanted)
            lime.app.Application.current.window.textInputEnabled = keyboardWanted;
        #end

        var nicknameTapped:Bool = FlxG.mouse.justPressed && nicknameText.visible && FlxG.mouse.overlaps(nicknameText);
        if ((FlxG.keys.justPressed.TAB || nicknameTapped) && !typingIP && !typingNickname) {
            typingNickname = true;
            typedNickname = NetworkManager.myNickname;
            FlxG.sound.play(Paths.sound('scrollMenu'));
        }

        // =======================================================
        // O CONTROLE BLINDADO DAS CAIXAS DE TEXTO
        // =======================================================
        if (typingNickname)
        {
            var cursor = (Math.floor(FlxG.game.ticks / 500) % 2 == 0) ? "_" : "";
            promptText.text = t('type_nick', "Type your nickname:\n\n{1}\n\n(Press ENTER to save or ESC to cancel)", [typedNickname + cursor]);
            promptText.visible = true;
            connectionMenu.visible = false;
            clientWaitText.visible = false;
            if (hostLobby != null) hostLobby.visible = false;
            if (setupPanel != null) setupPanel.visible = false;
            for (icon in iconArray) if (icon != null) icon.visible = false; //(the lobby shows them again)

            if (FlxG.keys.justPressed.BACKSPACE && typedNickname.length > 0) {
                typedNickname = typedNickname.substring(0, typedNickname.length - 1);
                FlxG.sound.play(Paths.sound('scrollMenu'));
            }
            else if (FlxG.keys.justPressed.ESCAPE) {
                typingNickname = false;
                restoreScreen();
                FlxG.sound.play(Paths.sound('cancelMenu'));
            }
            else if (FlxG.keys.justPressed.ENTER) {
                typingNickname = false;
                restoreScreen();

                typedNickname = NetworkManager.cleanNickname(typedNickname);
                NetworkManager.myNickname = typedNickname;
                FlxG.save.data.multiplayerNickname = typedNickname;
                FlxG.save.flush();
                nicknameText.text = nicknameLabel(typedNickname);
                FlxG.sound.play(Paths.sound('confirmMenu'));

                if (NetworkManager.connected) NetworkManager.send("NICK_EXCHANGE|" + typedNickname);
            }
            return; // TRAVA a função inteira! O enter não vai vazar pras músicas.
        }
        else if (typingIP)
        {
            var cursor = (Math.floor(FlxG.game.ticks / 500) % 2 == 0) ? "_" : "";
            promptText.text = t('type_address', "Type the HOST's IP (Radmin/Hamachi)\nor tunnel address (Pinggy, bore: name:port):\n\n{1}\n\n(Press ENTER to connect or ESC to back)", [typedIP + cursor])
                + '\n' + t('paste_ip', "(CTRL+V to paste)");
            promptText.visible = true;

            // the address the host copied ([C] on their screen, Radmin's, or a tunnel's): spaces and "tcp://" left out
            if (FlxG.keys.pressed.CONTROL && FlxG.keys.justPressed.V) {
                var pasted:String = lime.system.Clipboard.text;
                if (pasted != null) {
                    pasted = pasted.trim();
                    var scheme:Int = pasted.indexOf('://');
                    if (scheme >= 0) pasted = pasted.substr(scheme + 3);
                    for (i in 0...pasted.length) {
                        var code:Int = pasted.charCodeAt(i);
                        if (addressChar(code) && typedIP.length < 64) typedIP += pasted.charAt(i);
                    }
                    FlxG.sound.play(Paths.sound('scrollMenu'));
                }
            }
            else if (FlxG.keys.justPressed.BACKSPACE && typedIP.length > 0) {
                typedIP = typedIP.substring(0, typedIP.length - 1);
                FlxG.sound.play(Paths.sound('scrollMenu'));
            }
            else if (FlxG.keys.justPressed.ESCAPE) {
                typingIP = false;
                promptText.visible = false;
                connectionMenu.visible = true;
                FlxG.sound.play(Paths.sound('cancelMenu'));
            }
            else if (FlxG.keys.justPressed.ENTER && typedIP.length > 0) {
                typingIP = false;
                promptText.visible = false;
                connectionMenu.visible = true;
                FlxG.sound.play(Paths.sound('confirmMenu'));
                NetworkManager.joinServer(typedIP);
            }
            return; // TRAVA a função inteira! O enter não vai conectar no Vazio.
        }
        // =======================================================
        else if (!inLobby)
        {
            // Esperando alguém entrar (ou o host responder): ESC cancela
            if (NetworkManager.busy) {
                // the host's internet address, to send to the other player (it isn't shown whole: people stream the game)
                if (FlxG.keys.justPressed.C && Upnp.result == Upnp.OPEN && Upnp.externalIp != null) {
                    lime.system.Clipboard.text = Upnp.externalIp;
                    FlxG.sound.play(Paths.sound('confirmMenu'));
                    showNotice(t('upnp_copied', "Your IP was copied! Paste it to your friend."));
                }
                if (controls.BACK) {
                    FlxG.sound.play(Paths.sound('cancelMenu'));
                    NetworkManager.cancel();
                }
                return;
            }

            if (controls.UI_UP_P) changeConnSelection(-1);
            if (controls.UI_DOWN_P) changeConnSelection(1);

            if (controls.ACCEPT) {
                FlxG.sound.play(Paths.sound('confirmMenu'));
                if (curConnSelected == 0) NetworkManager.hostServer();
                else {
                    typingIP = true;
                    typedIP = "";
                    promptText.visible = true;
                    connectionMenu.visible = false;
                }
            }

            if (controls.BACK) {
                FlxG.sound.play(Paths.sound('cancelMenu'));
                MusicBeatState.switchState(new MainMenuState());
            }
        }
        else if (inLobby && NetworkManager.isHost && configuring)
        {
            updateSetup();
        }
        else if (inLobby && NetworkManager.isHost)
        {
            if (controls.UI_UP_P) changeSongSelection(-1);
            if (controls.UI_DOWN_P) changeSongSelection(1);
            if (controls.UI_LEFT_P) changeDifficulty(-1);
            if (controls.UI_RIGHT_P) changeDifficulty(1);

            if (FlxG.keys.justPressed.SHIFT || FlxG.keys.justPressed.CONTROL) {
                FlxG.sound.play(Paths.sound('scrollMenu'));
                setRole((currentRole == 'bf') ? 'dad' : 'bf');
                sendLobbyView();
            }

            // the song is picked: how the match is won is set up before it starts
            if (controls.ACCEPT) {
                FlxG.sound.play(Paths.sound('scrollMenu'));
                openSetup(true);
            }

            if (controls.BACK) {
                FlxG.sound.play(Paths.sound('cancelMenu'));
                NetworkManager.disconnect();
                MusicBeatState.switchState(new MainMenuState());
            }
        }
        else if (inLobby)
        {
            // O cliente também pode sair do lobby
            if (controls.BACK) {
                FlxG.sound.play(Paths.sound('cancelMenu'));
                NetworkManager.disconnect();
                leaveLobby();
            }
        }
    }

    // What the router said about the port, while waiting for the other player as the host
    function updateUpnpText() {
        var waitingAsHost:Bool = NetworkManager.busy && !NetworkManager.connected && NetworkManager.hosting;
        upnpText.visible = waitingAsHost && Upnp.result != null;
        if (!upnpText.visible) return;

        var color:FlxColor = FlxColor.WHITE;
        var text:String = switch (Upnp.result) {
            case Upnp.SEARCHING: t('upnp_searching', "Opening the port on your router (UPnP)...");
            case Upnp.OPEN:
                color = FlxColor.LIME;
                t('upnp_open', "Port {1} opened by UPnP! Your IP: {2}\n[C] Copy the IP to send to your friend", [NetworkManager.PORT, Upnp.maskedAddress(Upnp.externalIp)]);
            case Upnp.CGNAT:
                color = FlxColor.ORANGE;
                t('upnp_cgnat_tunnel', "Your internet provider shares your IP (CGNAT): friends outside your network can't join you directly.\nUse a TCP tunnel (Pinggy, bore) to port {1} and send its address, or Radmin VPN.", [NetworkManager.PORT]);
            case Upnp.NO_ROUTER:
                color = FlxColor.ORANGE;
                t('upnp_no_router_tunnel', "Your router didn't answer (UPnP may be off). Open port {1} on it,\nuse a TCP tunnel (Pinggy, bore) to port {1}, or Radmin VPN.", [NetworkManager.PORT]);
            default:
                color = FlxColor.ORANGE;
                t('upnp_failed_tunnel', "Your router didn't open the port. Open port {1} on it,\nuse a TCP tunnel (Pinggy, bore) to port {1}, or Radmin VPN.", [NetworkManager.PORT]);
        }
        if (upnpText.text != text) upnpText.text = text;
        upnpText.color = color;
    }

    // What was on the screen before typing a nickname
    function restoreScreen() {
        promptText.visible = false;
        if (!inLobby) connectionMenu.visible = true;
        else if (NetworkManager.isHost || gotLobbyView) hostLobby.visible = true;
        else clientWaitText.visible = true;
        setupPanel.visible = inLobby && (configuring || hostConfiguring);
    }

    // ------------------------------------------------------------------------------------------
    // The match's setup
    // ------------------------------------------------------------------------------------------

    function makeSetupPanel() {
        if (FlxG.save.data.multiplayerWinCondition != null)
            winCondition = NetworkManager.validCondition(FlxG.save.data.multiplayerWinCondition);

        setupPanel = new flixel.group.FlxGroup();
        setupPanel.visible = false;
        add(setupPanel);

        var width:Int = 860;
        var height:Int = 360;
        var bg:FlxSprite = new FlxSprite(0, 175).makeGraphic(width, height, FlxColor.TRANSPARENT, true);
        flixel.util.FlxSpriteUtil.drawRoundRect(bg, 2, 2, width - 4, height - 4, 24, 24, 0xEE141414, {thickness: 3, color: 0xFF8844DD});
        bg.screenCenter(X);
        setupPanel.add(bg);

        function text(y:Float, size:Int, color:FlxColor):FlxText {
            var t:FlxText = new FlxText(0, y, FlxG.width, "", size);
            t.setFormat(Paths.font("vcr.ttf"), size, color, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
            setupPanel.add(t);
            return t;
        }
        setupTitle = text(bg.y + 18, 40, FlxColor.YELLOW);
        setupSong = text(bg.y + 72, 28, FlxColor.WHITE);
        setupCondition = text(bg.y + 130, 34, FlxColor.WHITE);
        setupConditionInfo = text(bg.y + 172, 20, 0xFFBBBBBB);
        setupSide = text(bg.y + 220, 30, FlxColor.WHITE);
        setupHint = text(bg.y + height - 50, 18, 0xFFBBBBBB);
    }

    // The host opens it (or closes it, back to the songs)
    function openSetup(open:Bool) {
        configuring = open;
        setupRow = 0;
        setupPanel.visible = open;
        refreshSetup();
        sendLobbyView();
    }

    function refreshSetup() {
        var host:Bool = NetworkManager.isHost;
        var condition:String = host ? winCondition : NetworkManager.winCondition;
        var role:String = host ? currentRole : clientViewRole;
        var diffName:String = host ? Difficulty.list[curDifficulty] : clientViewDifficulty;

        setupTitle.text = host ? t('setup_title', "MATCH SETUP") : t('setup_title_client', "THE HOST IS SETTING UP THE MATCH");
        setupSong.text = (songList.length > 0 ? songList[curSongSelected] : "?") + "  -  " + (diffName != null ? diffName.toUpperCase() : "?");
        setupCondition.text = (host ? "< " : "") + t('win_by', "Win by: {1}", [NetworkManager.winConditionName(condition).toUpperCase()]) + (host ? " >" : "");
        setupConditionInfo.text = NetworkManager.winConditionInfo(condition) + t('knockout_loses', "  (being knocked out always loses)");

        var hostSide:String = (role == 'dad') ? t('left_dad', "Left (DAD)") : t('right_bf', "Right (BF)");
        var otherSide:String = (role == 'dad') ? t('right_bf', "Right (BF)") : t('left_dad', "Left (DAD)");
        setupSide.text = host ? "< " + t('your_side', "Your side: {1}", [hostSide]) + " >" : t('sides', "Host: {1}  |  You: {2}", [hostSide, otherSide]);
        setupSide.color = ((role == 'dad') == host) ? 0xFFFF6666 : FlxColor.LIME;

        setupCondition.color = (host && setupRow == 0) ? FlxColor.YELLOW : FlxColor.WHITE;
        if (host && setupRow == 1) setupSide.color = FlxColor.YELLOW;

        setupHint.text = host ? t('setup_hint', "UP/DOWN: choose   LEFT/RIGHT: change   ENTER: start   ESC: back")
            : t('setup_hint_client', "Waiting for the host to start the match... (ESC to leave)");
    }

    function updateSetup() {
        if (controls.UI_UP_P || controls.UI_DOWN_P) {
            setupRow = (setupRow + 1) % 2;
            FlxG.sound.play(Paths.sound('scrollMenu'));
            refreshSetup();
        }

        if (controls.UI_LEFT_P || controls.UI_RIGHT_P) {
            FlxG.sound.play(Paths.sound('scrollMenu'));
            if (setupRow == 0) {
                var conditions:Array<String> = NetworkManager.WIN_CONDITIONS;
                var index:Int = conditions.indexOf(winCondition) + (controls.UI_LEFT_P ? -1 : 1);
                if (index < 0) index = conditions.length - 1;
                if (index >= conditions.length) index = 0;
                winCondition = conditions[index];
                FlxG.save.data.multiplayerWinCondition = winCondition;
                FlxG.save.flush();
            }
            else setRole((currentRole == 'bf') ? 'dad' : 'bf');
            refreshSetup();
            sendLobbyView();
        }

        if (controls.ACCEPT) startMatch();

        if (controls.BACK) {
            FlxG.sound.play(Paths.sound('cancelMenu'));
            openSetup(false);
        }
    }

    function setRole(role:String) {
        currentRole = role;
        rememberedRole = role;
        hostRoleText.text = (role == 'dad') ? t('playing_left', "< Playing with: Left Side (DAD) >") : t('playing_right', "< Playing with: Right Side (BF) >");
        hostRoleText.color = (role == 'dad') ? FlxColor.RED : FlxColor.LIME;
    }

    // The host starts the song it picked, the way it was set up
    function startMatch() {
        // (a mod is being offered or sent: the match starts once the other player has it)
        if (transferStage != null || ModTransfer.sending) return;

        // a song of a mod: the other player is asked if they have it first, and is offered the mod if they don't
        var folder:String = songFolders[curSongSelected];
        // (only a folder of "mods": the content that comes with the game, like the V-Slice base songs, everyone has)
        if (folder != null && ModTransfer.validFolder(folder) #if sys && sys.FileSystem.exists(Paths.mods(folder)) #end) {
            transferStage = "checking";
            transferTime = 0;
            transferFolder = folder;
            NetworkManager.send("HAS_SONG|" + songList[curSongSelected] + "|" + folder);
            return;
        }
        startMatchNow();
    }

    // ------------------------------------------------------------------------------------------
    // A mod sent to the other player (see backend.ModTransfer)
    // ------------------------------------------------------------------------------------------

    function transferMessage(msg:String) {
        var data:Array<String> = msg.split("|");
        switch (data[0]) {
            // the one who joined
            case "HAS_SONG" if (!NetworkManager.isHost):
                var folder:String = (data.length > 2) ? data[2] : "";
                if (findSong(data[1], folder) > -1) NetworkManager.send("HAS_SONG_OK");
                else NetworkManager.send("HAS_SONG_MISSING|" + folder + "|" + (ModTransfer.isDisabled(folder) ? "1" : "0"));
            case "MOD_OFFER" if (!NetworkManager.isHost):
                var bytes:Null<Float> = Std.parseFloat(data[2]);
                var files:Null<Int> = Std.parseInt(data[3]);
                if (!ModTransfer.validFolder(data[1])) { NetworkManager.send("MOD_DECLINE"); return; }
                pendingOffer = {folder: data[1], bytes: (bytes == null || Math.isNaN(bytes)) ? 0 : bytes, files: (files != null) ? files : 0};
                FlxG.sound.play(Paths.sound('scrollMenu'));
            case "MOD_DONE" if (!NetworkManager.isHost):
                if (ModTransfer.finishReceiving()) {
                    NetworkManager.send("MOD_INSTALLED|" + data[1]);
                    FlxG.sound.play(Paths.sound('confirmMenu'));
                    // (the lists of songs again, with the mod's)
                    MusicBeatState.switchState(new MultiplayerMenuState());
                } else {
                    NetworkManager.send("MOD_FAILED|" + data[1]);
                    showNotice(t('mod_failed', "The mod couldn't be saved."));
                }
            case "MOD_FAILED" if (!NetworkManager.isHost):
                ModTransfer.cancelReceiving();
                showNotice(t('mod_failed', "The mod couldn't be saved."));

            // the host
            case "HAS_SONG_OK" if (transferStage == "checking"):
                transferStage = null;
                startMatchNow();
            case "HAS_SONG_MISSING" if (transferStage == "checking"):
                transferStage = "offered";
                transferTime = 0;
                // (they have it, turned off: they're only asked to turn it on)
                if (data.length > 2 && data[2] == "1") NetworkManager.send("MOD_OFFER|" + transferFolder + "|-1|0");
                else ModTransfer.offer(transferFolder);
            case "MOD_ACCEPT" if (transferStage == "offered"):
                transferStage = "sending";
                ModTransfer.sendMod(transferFolder);
            case "MOD_DECLINE":
                transferStage = null;
                showNotice(t('mod_declined', "{1} didn't want the mod.", [NetworkManager.opponentNickname]));
            case "MOD_INSTALLED" if (transferStage != null):
                transferStage = null;
                FlxG.sound.play(Paths.sound('confirmMenu'));
                // (a moment for their lobby to open again with it)
                new flixel.util.FlxTimer().start(1.5, function(_) if (NetworkManager.connected && inLobby) startMatchNow());
            case "MOD_FAILED":
                transferStage = null;
                showNotice(t('mod_failed_other', "{1} couldn't save the mod.", [NetworkManager.opponentNickname]));
            default:
        }
    }

    // The one who joined, while an offer is open: ENTER takes it, ESC doesn't
    function answerOffer() {
        if (FlxG.keys.justPressed.ENTER || testAcceptMods) {
            var offer = pendingOffer;
            pendingOffer = null;
            FlxG.sound.play(Paths.sound('confirmMenu'));
            if (offer.bytes < 0) {
                // already there, turned off
                ModTransfer.enable(offer.folder);
                NetworkManager.send("MOD_INSTALLED|" + offer.folder);
                MusicBeatState.switchState(new MultiplayerMenuState());
            }
            else if (ModTransfer.startReceiving(offer.folder, offer.bytes)) NetworkManager.send("MOD_ACCEPT|" + offer.folder);
            else {
                NetworkManager.send("MOD_DECLINE");
                showNotice(t('mod_failed', "The mod couldn't be saved."));
            }
        }
        else if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE) {
            pendingOffer = null;
            NetworkManager.send("MOD_DECLINE");
            FlxG.sound.play(Paths.sound('cancelMenu'));
        }
    }

    // The other player's preferences, as they said them (see NetworkManager.sendPrefs)
    function updatePrefsText() {
        var prefs = NetworkManager.opponentPrefs;
        var text:String = t('prefs_title', "{1}'s preferences", [NetworkManager.opponentNickname]) + "\n\n";
        if (!prefs.exists("downscroll")) text += t('prefs_unknown', "They haven't sent them (an older version of the game?).");
        else {
            var onOff = function(name:String) return (prefs.get(name) == "1") ? Language.getPhrase('options_on', "ON") : Language.getPhrase('options_off', "OFF");
            var line = function(label:String, value:String) return label + ": " + value + "\n";
            text += line(Language.getPhrase('setting_downscroll', "Downscroll"), onOff("downscroll"));
            text += line(Language.getPhrase('setting_middlescroll', "Middlescroll"), onOff("middlescroll"));
            text += line(Language.getPhrase('setting_lane_underlay', "Lane Underlay"), onOff("lane"));
            text += line(Language.getPhrase('setting_ghost_tapping', "Ghost Tapping"), onOff("ghosttapping"));
            text += line(Language.getPhrase('setting_note_skins', "Note Skins"), prefs.get("noteskin"));
            text += line(t('prefs_offset', "Note Offset"), prefs.get("offset") + " ms");
            text += line(Language.getPhrase('setting_framerate', "Framerate"), prefs.get("framerate") + " FPS");
            text += "\n" + (ClientPrefs.data.opponentView
                ? t('prefs_view_on', "In the song you see their notes the way they do.")
                : t('prefs_view_off', "\"Online: Opponent's View\" is off: their notes look like yours."));
        }
        text += "\n\n" + t('prefs_close', "P / ESC: close");
        if (prefsText.text != text) prefsText.text = text;
    }

    static function megabytes(bytes:Float):String
        return Std.string(Math.round(bytes / 1048576 * 10) / 10);

    function updateTransferText(elapsed:Float) {
        var text:String = null;
        if (pendingOffer != null) {
            text = (pendingOffer.bytes < 0)
                ? t('mod_enable_offer', "To play this song you need the mod \"{1}\", which you have turned off.\n\nENTER: turn it on | ESC: no", [pendingOffer.folder])
                : t('mod_offer', "{1} wants to send you the mod \"{2}\" ({3} MB, {4} files) to play this song.\nMods can have scripts: only take them from people you trust.\n\nENTER: accept | ESC: decline",
                    [NetworkManager.opponentNickname, pendingOffer.folder, megabytes(pendingOffer.bytes), pendingOffer.files]);
        }
        else if (ModTransfer.receiving) {
            var percent:Int = (ModTransfer.expectedBytes > 0) ? Std.int(Math.min(100, ModTransfer.receivedBytes / ModTransfer.expectedBytes * 100)) : 0;
            text = t('mod_receiving', "Receiving the mod \"{1}\"... {2}%\n({3} / {4} MB)", [ModTransfer.receivingFolder, percent, megabytes(ModTransfer.receivedBytes), megabytes(ModTransfer.expectedBytes)]);
        }
        else if (transferStage != null) {
            transferTime += elapsed;
            switch (transferStage) {
                case "checking":
                    text = t('mod_checking', "Checking if {1} has the song...", [NetworkManager.opponentNickname]);
                    // (a game that doesn't know about this never answers: the song is opened like before)
                    if (transferTime > 8) {
                        transferStage = null;
                        startMatchNow();
                    }
                case "offered":
                    text = t('mod_waiting', "{1} doesn't have the mod \"{2}\".\nWaiting for them to accept it...", [NetworkManager.opponentNickname, transferFolder]);
                case "sending":
                    var percent:Int = (ModTransfer.totalBytes > 0) ? Std.int(Math.min(100, ModTransfer.sentBytes / ModTransfer.totalBytes * 100)) : 0;
                    text = t('mod_sending', "Sending the mod \"{1}\"... {2}%\n({3} / {4} MB)", [transferFolder, percent, megabytes(ModTransfer.sentBytes), megabytes(ModTransfer.totalBytes)]);
                    if (!ModTransfer.sending && ModTransfer.sentBytes >= ModTransfer.totalBytes)
                        text = t('mod_installing', "{1} is installing the mod...", [NetworkManager.opponentNickname]);
                default:
            }
        }
        transferBg.visible = transferText.visible = (text != null);
        if (text != null && transferText.text != text) {
            transferText.text = text;
            transferText.y = transferBg.y + (transferBg.height - transferText.height) / 2;
        }
    }

    // The host opens the song it picked, the way it was set up
    function startMatchNow() {
        var chosenSong = songList[curSongSelected];
        var diffName:String = Difficulty.list[curDifficulty];
        var condition:String = winCondition;
        NetworkManager.winCondition = condition;
        // The host's chart has to load before the other player is asked for it (or both would wait for each other)
        if (forceLoadSong(curSongSelected, curDifficulty, (currentRole == 'dad'), function() {
            NetworkManager.log('asking for ' + chosenSong + ' (' + diffName + '), won by ' + condition);
            NetworkManager.sendLoadSong(chosenSong, curDifficulty, currentRole, diffName, songFolders[curSongSelected], condition);
        })) {
            FlxG.sound.play(Paths.sound('confirmMenu'));
        } else {
            showNotice(t('cant_open_diff', "Couldn't open \"{1}\" on this difficulty.", [chosenSong]));
            FlxG.sound.play(Paths.sound('cancelMenu'));
            openSetup(false);
        }
    }

    // The host: tells the other player what it has selected
    function sendLobbyView() {
        if (!NetworkManager.connected || !NetworkManager.isHost || !inLobby || songList.length == 0) return;

        var diffName:String = Difficulty.list[curDifficulty];
        var view:String = "LOBBY_VIEW|" + songList[curSongSelected] + "|" + songFolders[curSongSelected] + "|"
            + (diffName != null ? diffName : "") + "|" + currentRole + "|" + (configuring ? "1" : "0") + "|" + winCondition;
        if (view == lastLobbyView) return;
        lastLobbyView = view;
        NetworkManager.send(view);
    }

    // The one who joined: shows the host's list on what the host has selected
    function showLobbyView(msg:String) {
        var data:Array<String> = msg.split("|");
        if (data.length < 5) return;

        var songName:String = data[1];
        var diffName:String = data[3];
        var hostRole:String = data[4];
        clientViewRole = hostRole;
        clientViewDifficulty = diffName;
        hostConfiguring = (data.length > 5 && data[5] == "1");
        if (data.length > 6) NetworkManager.winCondition = NetworkManager.validCondition(data[6]);

        var first:Bool = !gotLobbyView;
        if (first) {
            gotLobbyView = true;
            clientWaitText.visible = false;
            hostLobby.visible = !typingNickname;
            diffText.visible = true;
            hostRoleText.visible = true;
            hostRoleHintText.visible = true;
        }

        var index:Int = findSong(songName, data[2]);
        if (index > -1 && (index != curSongSelected || first)) {
            if (!first) FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
            curSongSelected = index;
            for (i in 0...hostLobby.length) {
                var item = hostLobby.members[i];
                item.targetY = i - curSongSelected;
                item.alpha = (item.targetY == 0) ? 1 : 0.6;
            }
        }

        diffText.text = '< ' + (diffName.length > 0 ? diffName.toUpperCase() : '?') + ' >';
        diffText.x = FlxG.width - diffText.width - 20;

        if (hostRole == 'dad') {
            hostRoleText.text = t('sides_full', "Host: {1}  |  You: {2}", [t('left_side', "Left Side (DAD)"), t('right_side', "Right Side (BF)")]);
            hostRoleText.color = FlxColor.LIME;
        } else {
            hostRoleText.text = t('sides_full', "Host: {1}  |  You: {2}", [t('right_side', "Right Side (BF)"), t('left_side', "Left Side (DAD)")]);
            hostRoleText.color = FlxColor.RED;
        }
        hostRoleHintText.text = (index > -1) ? t('host_choosing', "The host is choosing the song... (ESC to leave)")
            : t('host_missing_song', "The host is on \"{1}\", which isn't installed here! (ESC to leave)", [songName]);

        // the host's setup of the match, as it changes
        setupPanel.visible = hostConfiguring && !typingNickname;
        if (hostConfiguring) refreshSetup();
    }

    // (the one who joined: the side and the difficulty the host has, from its last "LOBBY_VIEW")
    var clientViewRole:String = 'bf';
    var clientViewDifficulty:String = '';

    // Back to choosing to host or to join (the connection is gone)
    function leaveLobby() {
        NetworkManager.log('left the lobby: ' + NetworkManager.statusString);
        inLobby = false;
        // (a mod that was being offered or received: the other player is gone, so is what came of it)
        transferStage = null;
        pendingOffer = null;
        if (ModTransfer.receiving) ModTransfer.cancelReceiving();
        hostLobby.visible = false;
        diffText.visible = false;
        hostRoleText.visible = false;
        hostRoleHintText.visible = false;
        hostRoleHintText.text = t('shift_hint', "(Press SHIFT to change character)");
        hostRoleText.text = (currentRole == 'dad') ? t('playing_left', "< Playing with: Left Side (DAD) >") : t('playing_right', "< Playing with: Right Side (BF) >");
        hostRoleText.color = (currentRole == 'dad') ? FlxColor.RED : FlxColor.LIME;
        clientWaitText.visible = false;
        gotLobbyView = false;
        lastLobbyView = null;
        configuring = false;
        hostConfiguring = false;
        setupPanel.visible = false;
        for (icon in iconArray) if (icon != null) icon.visible = false;
        connectionMenu.visible = !typingNickname;
        NetworkManager.restoreSettings();
    }

    // The song of the list with that name, the one of that mod's folder if there's more than one. -1 if it's not here
    function findSong(songName:String, folder:String):Int {
        var found:Int = -1;
        for (i in 0...songList.length) {
            if (songList[i] != songName) continue;
            if (folder == null || folder.length < 1 || songFolders[i] == folder) return i;
            if (found < 0) found = i;
        }
        return found;
    }

    // The difficulties of the week of a song of the list
    function selectWeekOf(index:Int) {
        var week:WeekData = (songWeeks[index] != null && songWeeks[index].length > 0) ? WeekData.weeksLoaded.get(songWeeks[index]) : null;
        #if MODS_ALLOWED
        backend.Mods.currentModDirectory = songFolders[index];
        #end
        if (week != null) Difficulty.loadFromWeek(week);
        else Difficulty.loadFromWeek();
    }

    function changeSongSelection(change:Int) {
        if (change != 0) FlxG.sound.play(Paths.sound('scrollMenu'));
        curSongSelected += change;
        if (curSongSelected < 0) curSongSelected = songList.length - 1;
        if (curSongSelected >= songList.length) curSongSelected = 0;

        for (i in 0...hostLobby.length) {
            var item = hostLobby.members[i];
            item.targetY = i - curSongSelected;
            item.alpha = (item.targetY == 0) ? 1 : 0.6;
        }

        selectWeekOf(curSongSelected);
        if (songList.length > 0) rememberedSong = songList[curSongSelected] + '|' + songFolders[curSongSelected];

        // (the one picked before if this song has it, Hard if not)
        curDifficulty = 0;
        var wanted:String = (rememberedDifficulty != null) ? rememberedDifficulty : 'Hard';
        for (i in 0...Difficulty.list.length) {
            if (Difficulty.list[i] == 'Hard') curDifficulty = i;
            if (Difficulty.list[i].toLowerCase() == wanted.toLowerCase()) {
                curDifficulty = i;
                break;
            }
        }
        changeDifficulty(0);
    }

    // What the host had picked, for the lobby after the match (it's made again): the song ("name|mod folder"), its difficulty, the side
    static var rememberedSong:String = null;
    static var rememberedDifficulty:String = null;
    static var rememberedRole:String = null;

    // The song the host had picked before, or the first one
    function rememberedSongIndex():Int {
        if (rememberedSong == null) return 0;
        var parts:Array<String> = rememberedSong.split('|');
        var index:Int = findSong(parts[0], parts.length > 1 ? parts[1] : null);
        return (index > -1) ? index : 0;
    }

    function changeDifficulty(change:Int) {
        if (change != 0) FlxG.sound.play(Paths.sound('scrollMenu'));
        curDifficulty += change;
        if (curDifficulty < 0) curDifficulty = Difficulty.list.length - 1;
        if (curDifficulty >= Difficulty.list.length) curDifficulty = 0;

        var diffName = Difficulty.list[curDifficulty];
        if (diffName == null) diffName = 'Normal';
        if (change != 0) rememberedDifficulty = diffName;

        diffText.text = '< ' + diffName.toUpperCase() + ' >';
        diffText.x = FlxG.width - diffText.width - 20;
        sendLobbyView();
    }

    /**
     * Opens a song of the list, the way the Freeplay menu does. False if its chart couldn't be read (nothing happens then).
     * `onLoaded` is called once the chart was read, right before going to the song.
     */
    function forceLoadSong(index:Int, diffIndex:Int, playAsOpponent:Bool, ?onLoaded:Void->Void):Bool {
        var songName:String = songList[index];
        selectWeekOf(index);

        var formatSong = Paths.formatToSongPath(songName);
        var poops:String = Highscore.formatSong(formatSong, diffIndex);

        try {
            Song.loadFromJson(poops, formatSong);
        } catch(e:Dynamic) {
            try { Song.loadFromJson(formatSong, formatSong); }
            catch(e2:Dynamic) { trace('Multiplayer: could not load "$songName": $e2'); return false; }
        }
        if (PlayState.SONG == null) return false;

        if (onLoaded != null) onLoaded();

        NetworkManager.prepareToPlay();
        NetworkManager.applyMatchSettings(playAsOpponent);

        PlayState.isStoryMode = false;
        PlayState.storyDifficulty = diffIndex;
        var weekIndex:Int = WeekData.weeksList.indexOf(songWeeks[index]);
        if (weekIndex > -1) PlayState.storyWeek = weekIndex;

        @:privateAccess
        if (PlayState._lastLoadedModDirectory != backend.Mods.currentModDirectory) Paths.freeGraphicsFromMemory();
        LoadingState.prepareToSong();
        LoadingState.loadAndSwitchState(new PlayState());
        return true;
    }

    function changeConnSelection(change:Int) {
        curConnSelected += change;
        if (curConnSelected < 0) curConnSelected = connOptions.length - 1;
        if (curConnSelected >= connOptions.length) curConnSelected = 0;

        for (i in 0...connectionMenu.length) {
            var item = connectionMenu.members[i];
            item.targetY = i - curConnSelected;
            item.alpha = (item.targetY == 0) ? 1 : 0.6;
        }
    }
}
