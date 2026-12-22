package states;

import backend.NetworkManager;
import backend.TouchControls;
import backend.TouchControls.TouchMenus;
import backend.Upnp;
import backend.OnlineChat;
import backend.OnlineSkin;
import backend.ClientPrefs;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.text.FlxText;
import flixel.util.FlxColor;
import openfl.events.KeyboardEvent;
import substates.SkinPickerSubState;

/**
 * Online: hosting or joining a match (and the nickname, and the skin to play with). Once both players are connected, they go to the
 * room where the song is picked (see OnlineRoomState).
 */
class MultiplayerMenuState extends MusicBeatState
{
    // A text of the online menus in the game's language (English if it has no translation: see "online_" in the .lang files)
    public static function t(key:String, english:String, ?values:Array<Dynamic>):String
        return Language.getPhrase('online_' + key, english, values);

    /**
     * Where to go back to after a match: the room while the players are still connected, this menu if not.
     */
    public static function lobby():flixel.FlxState
        return NetworkManager.connected ? new OnlineRoomState() : new MultiplayerMenuState();

    var titleText:FlxText;
    var statusText:FlxText;
    var upnpText:FlxText;
    var skinText:FlxText;

    var connectionMenu:flixel.group.FlxGroup.FlxTypedGroup<Alphabet>;
    var connOptions:Array<String> = [t('host_game', 'Host Game'), t('join_game', 'Join Game'), t('choose_skin', 'Skin')];
    var curConnSelected:Int = 0;

    var nicknameText:FlxText;

    var typingIP:Bool = false;
    var typedIP:String = "";
    var typingNickname:Bool = false;
    var typedNickname:String = "";
    var promptText:FlxText;
    var inputButtons:FlxTypedGroup<FlxSprite>;
    var inputTargets:Map<String, FlxSprite> = [];
    var submitLabel:FlxText;
    var inputAction:String = "";
    var touchPrompt:Bool = false;

    // Test runs (see DirectPlay): the host picks this song as soon as the other player is there
    public static var testSong:String = null;
    // Test runs: a mod offered by the host is taken right away ("--onlineaccept")
    public static var testAcceptMods:Bool = false;
    /** What's answered then: "yes", "noscripts" or "no" ("--onlineaccept=noscripts"). */
    public static var testAnswer:String = 'yes';
    public static var testDifficulty:String = null;
    public static var testRole:String = 'bf';
    public static var testIntro:Bool = false; //(test runs skip the lights' intro unless "--onlineintro")
    public static var testRounds:Int = 1;
    public static var testWinCondition:String = null;

    // a message for a few seconds under the status (a song that couldn't be opened...)
    var noticeTime:Float = 0;
    var notice:String = null;

    override function create()
    {
        // what the player had before the match (see NetworkManager.applyMatchSettings())
        NetworkManager.restoreSettings();
        // (the other player's skin of the last match, and the skins it was played with)
        backend.OnlineSkin.sides = [];
        #if sys
        if(!NetworkManager.connected) backend.OnlineSkin.clearReceived();
        #end

        #if DISCORD_ALLOWED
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

        nicknameText = new FlxText(FlxG.width - 400, 70, 380, nicknameLabel(NetworkManager.myNickname), 24);
        nicknameText.setFormat(Paths.font("vcr.ttf"), 24, FlxColor.CYAN, RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(nicknameText);

        // the skin picked to play with (it can be picked here, before going in)
        skinText = new FlxText(0, FlxG.height - 80, FlxG.width, "", 26);
        skinText.setFormat(Paths.font("vcr.ttf"), 26, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
        add(skinText);
        refreshSkinText();

        // a copy that isn't an official build (a fork, or built from the source by someone else): online is at the player's own risk
        if (!NetworkManager.officialBuild) {
            var unofficial:FlxText = new FlxText(0, FlxG.height - 40, FlxG.width, t('unofficial_build', "This copy isn't an official Vortex Engine build: online is at your own risk."), 18);
            unofficial.setFormat(Paths.font("vcr.ttf"), 18, 0xFFFFB347, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
            add(unofficial);
        }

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
        inputButtons = new FlxTypedGroup<FlxSprite>();
        inputButtons.visible = false;
        add(inputButtons);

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

    function refreshSkinText() {
        skinText.text = t('skin_current', "Skin: {1}", [OnlineSkin.label(OnlineSkin.saved())]);
    }

    // What the phone's keyboard typed, letter by letter like the keys of a computer's
    function onScreenKeyboard(text:String) {
        if (typingNickname && (text == "\n" || text == "\r" || text == "\r\n")) inputAction = "submit";
        else for (i in 0...text.length) typeChar(text.charCodeAt(i));
    }

    // The nickname's text, as it says how to change it (a tap on a phone, TAB on a computer: there's no TAB on a phone's keyboard)
    static function nicknameLabel(nickname:String):String {
        if (TouchControls.mobileMenus()) return t('nick_touch', "Nick: {1}\n(Tap to change)", [nickname]);
        return t('nick', "Nick: {1}\n[TAB] To Change", [nickname]);
    }

    // Above the software keyboard and reachable even with the menu pad hidden.
    function addInputButton(action:String, center:Float, label:String, color:FlxColor):FlxText {
        var bg = new FlxSprite(center - 104, 234).makeGraphic(208, 64, color);
        inputTargets.set(action, bg);
        inputButtons.add(bg);
        var text = new FlxText(bg.x, bg.y, bg.width, label, 26);
        text.setFormat(Paths.font("vcr.ttf"), 26, FlxColor.WHITE, CENTER);
        text.y += (bg.height - text.height) / 2;
        inputButtons.add(text);
        return text;
    }

    function startInput(nick:Bool) {
        typingNickname = nick;
        typingIP = !nick;
        if (nick) typedNickname = NetworkManager.myNickname;
        else typedIP = "";
        OnlineChat.blocked = true;
        connectionMenu.visible = false;
        promptText.visible = true;
        touchPrompt = TouchControls.mobileMenus() || TouchControls.menusTouched();
        if (touchPrompt) {
            if (submitLabel == null) {
                addInputButton("cancel", FlxG.width / 2 - 228, t('input_cancel', "Cancel"), 0xFF71354D);
                addInputButton("clear", FlxG.width / 2, t('input_clear', "Clear"), 0xFF30354A);
                submitLabel = addInputButton("submit", FlxG.width / 2 + 228, t('input_save', "Save"), 0xFF126756);
            }
            submitLabel.text = nick ? t('input_save', "Save") : t('input_connect', "Connect");
            inputButtons.visible = true;
            promptText.size = 24;
            promptText.y = 132;
        }
    }

    // Consume taps in the editor so the generic menu tap cannot submit a name or start a connection.
    @:keep public function onTouchTap(x:Float, y:Float):Bool {
        if (typingNickname || typingIP) {
            if (inputButtons.visible) {
                for (action => button in inputTargets)
                    if (TouchMenus.under(button, x, y)) inputAction = action;
            }
            return true;
        }
        if (nicknameText.visible && TouchMenus.under(nicknameText, x, y)) {
            inputAction = "nick";
            return true;
        }
        return false;
    }

    // Only the typed text is taken here. The control keys (ENTER, ESC) are in update().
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
                // a tunnel's address typed as it shows it ("tcp://name:port"): the "tcp://" goes away as soon as it's typed
                var scheme:Int = typedIP.indexOf('://');
                if (scheme >= 0) typedIP = typedIP.substr(scheme + 3);
            }
        }
    }

    // What the host's address can have: an IP ("26.12.0.5"), or a tunnel's name and port ("name.gl.at.ply.gg:12345"). The "/" of a
    // "tcp://" typed with it too (it's taken out, see typeChar() and NetworkManager.readAddress())
    static function addressChar(code:Int):Bool
        return (code >= 48 && code <= 57) || (code >= 97 && code <= 122) || (code >= 65 && code <= 90) || code == 46 || code == 45 || code == 58 || code == 95 || code == 47
            || code == 91 || code == 93; //(the "[" and "]" of an IPv6 address with its port: "[2804:...]:8888")

    function showNotice(text:String) {
        notice = text;
        noticeTime = 5;
    }

    override function update(elapsed:Float)
    {
        super.update(elapsed);

        // both are here: to the room (the stage's lights go on, see OnlineRoomState)
        if (NetworkManager.connected) {
            NetworkManager.log('connected (' + (NetworkManager.isHost ? 'host' : 'client') + '), playing against ' + NetworkManager.opponentNickname);
            typingIP = typingNickname = false;
            OnlineChat.blocked = false;
            OnlineRoomState.introPlayed = false;
            OnlineRoomState.gameNoticeShown = false;
            MusicBeatState.switchState(new OnlineRoomState());
            return;
        }

        var status:String = NetworkManager.statusString;
        // (yellow while waiting or connecting, gray without one)
        var statusColor:FlxColor = NetworkManager.busy ? FlxColor.YELLOW : 0xFFB8B8C8;
        if (noticeTime > 0) {
            noticeTime -= elapsed;
            status = notice;
            statusColor = 0xFFFFB347;
        }
        if (statusText.text != status) statusText.text = status;
        statusText.color = statusColor;
        updateUpnpText();
        OnlineChat.blocked = typingIP || typingNickname; //(the chat key types a letter there)

        #if mobile
        // (the phone's keyboard shows up while something is typed)
        var keyboardWanted:Bool = typingIP || typingNickname;
        if (lime.app.Application.current.window.textInputEnabled != keyboardWanted)
            lime.app.Application.current.window.textInputEnabled = keyboardWanted;
        #end

        var action = inputAction;
        inputAction = "";
        var nicknameTapped = action == "nick" || (TouchControls.menuClick(this) && nicknameText.visible && FlxG.mouse.overlaps(nicknameText));
        if ((FlxG.keys.justPressed.TAB || nicknameTapped) && !typingIP && !typingNickname) {
            startInput(true);
            FlxG.sound.play(Paths.sound('scrollMenu'));
        }

        // Don't use the configurable keyboard bindings here. Space and Backspace edit text.
        var cancel = action == "cancel" || TouchControls.justPressed("back") || FlxG.keys.justPressed.ESCAPE;
        var submit = action == "submit" || TouchControls.justPressed("accept") || FlxG.keys.justPressed.ENTER;
        if (action == "clear") {
            if (typingNickname) typedNickname = "";
            if (typingIP) typedIP = "";
        }

        // =======================================================
        // THE TEXT BOXES
        // =======================================================
        if (typingNickname)
        {
            var cursor = (Math.floor(FlxG.game.ticks / 500) % 2 == 0) ? "_" : "";
            promptText.text = touchPrompt ? t('input_nick', "Nickname\n{1}", [typedNickname + cursor])
                : t('type_nick', "Type your nickname:\n\n{1}\n\n(Press ENTER to save or ESC to cancel)", [typedNickname + cursor]);
            promptText.visible = true;
            connectionMenu.visible = false;

            if (FlxG.keys.justPressed.BACKSPACE && typedNickname.length > 0) {
                typedNickname = typedNickname.substring(0, typedNickname.length - 1);
                FlxG.sound.play(Paths.sound('scrollMenu'));
            }
            else if (cancel) {
                typingNickname = false;
                restoreScreen();
                FlxG.sound.play(Paths.sound('cancelMenu'));
            }
            else if (submit) {
                typingNickname = false;
                restoreScreen();

                typedNickname = NetworkManager.cleanNickname(typedNickname);
                NetworkManager.myNickname = typedNickname;
                FlxG.save.data.multiplayerNickname = typedNickname;
                FlxG.save.flush();
                nicknameText.text = nicknameLabel(typedNickname);
                FlxG.sound.play(Paths.sound('confirmMenu'));
            }
            return; // nothing else this frame: the ENTER doesn't reach the menu
        }
        else if (typingIP)
        {
            var cursor = (Math.floor(FlxG.game.ticks / 500) % 2 == 0) ? "_" : "";
            promptText.text = touchPrompt ? t('input_address', "Host or tunnel address\n{1}", [typedIP + cursor])
                : t('type_address', "Type the HOST's IP (their public IP, IPv6, Radmin/Hamachi)\nor tunnel address (Pinggy, bore: name:port):\n\n{1}\n\n(Press ENTER to connect or ESC to back)", [typedIP + cursor])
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
            else if (cancel) {
                typingIP = false;
                restoreScreen();
                FlxG.sound.play(Paths.sound('cancelMenu'));
            }
            else if (submit && typedIP.length > 0) {
                typingIP = false;
                restoreScreen();
                FlxG.sound.play(Paths.sound('confirmMenu'));
                NetworkManager.joinServer(typedIP);
            }
            return; // nothing else this frame: the ENTER doesn't try to connect to nothing
        }
        // =======================================================

        // Waiting for someone to join (or for the host to answer): ESC cancels
        if (NetworkManager.busy) {
            // the host's internet address, to send to the other player (it isn't shown whole: people stream the game)
            if (FlxG.keys.justPressed.C && Upnp.result == Upnp.OPEN && Upnp.externalIp != null) {
                lime.system.Clipboard.text = Upnp.externalIp;
                FlxG.sound.play(Paths.sound('confirmMenu'));
                showNotice(t('upnp_copied', "Your IP was copied! Paste it to your friend."));
            }
            if (FlxG.keys.justPressed.V && NetworkManager.hosting && NetworkManager.publicIPv6 != null) {
                lime.system.Clipboard.text = NetworkManager.publicIPv6;
                FlxG.sound.play(Paths.sound('confirmMenu'));
                showNotice(t('ipv6_copied', "Your IPv6 was copied! Paste it to your friend."));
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
            switch (curConnSelected) {
                case 0:
                    NetworkManager.hostServer();
                case 1:
                    startInput(false);
                default:
                    // the skin, picked before going in (the room has it picked already)
                    openSubState(new SkinPickerSubState(OnlineSkin.saved(), function(choice) {
                        OnlineSkin.save(choice);
                        refreshSkinText();
                    }));
            }
        }

        if (controls.BACK) {
            FlxG.sound.play(Paths.sound('cancelMenu'));
            MusicBeatState.switchState(new MainMenuState());
        }
    }

    // What the router said about the port, while waiting for the other player as the host
    function updateUpnpText() {
        var waitingAsHost:Bool = NetworkManager.busy && !NetworkManager.connected && NetworkManager.hosting;
        var ipv6:String = NetworkManager.publicIPv6;
        upnpText.visible = waitingAsHost && (Upnp.result != null || ipv6 != null);
        if (!upnpText.visible) return;

        var color:FlxColor = FlxColor.WHITE;
        var text:String = (Upnp.result == null) ? "" : switch (Upnp.result) {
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
        // the IPv6 address: a direct connection even behind CGNAT, when the other player has IPv6 too
        if (ipv6 != null) {
            if (text.length > 0) text += '\n\n';
            else color = FlxColor.LIME;
            text += t('ipv6_address', "Your IPv6: {1}\n[V] Copy. It works if your friend has IPv6 and port {2} is open on your router.", [maskedIPv6(ipv6), NetworkManager.PORT]);
        }
        if (upnpText.text != text) upnpText.text = text;
        upnpText.color = color;
    }

    // An IPv6 address without most of it (people stream the game): its first part, the provider's, and the end hidden
    static function maskedIPv6(address:String):String {
        var parts:Array<String> = address.split(':');
        return (parts.length > 2) ? parts[0] + ':' + parts[1] + ':****:****' : '****';
    }

    // What was on the screen before typing
    function restoreScreen() {
        OnlineChat.blocked = false;
        #if mobile
        lime.app.Application.current.window.textInputEnabled = false;
        #end
        inputButtons.visible = false;
        promptText.visible = false;
        connectionMenu.visible = true;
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
