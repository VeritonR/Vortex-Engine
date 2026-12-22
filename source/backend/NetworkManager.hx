package backend;

#if sys
import sys.net.Socket;
import sys.net.Host;
import sys.thread.Thread;
import sys.thread.Mutex;
#end

/**
 * The online match: one player hosts (waits for the other on port `PORT`), the other joins with the host's IP.
 * The messages are lines of text ("NAME|value|value"); a thread of its own reads them as they come and the game picks them up
 * every frame (`getNewMessages()`). The connection is kept between songs, until a player leaves the lobby or it's lost.
 */
class NetworkManager {
    public static inline var PORT:Int = 8888;

    #if sys
    public static var socket:Socket;
    #else
    public static var socket:Dynamic;
    #end
    public static var isHost:Bool = false;
    public static var connected:Bool = false;
    /** Waiting for the other player to join (hosting) or for the host to answer (joining). */
    public static var busy(default, null):Bool = false;

    public static var statusString:String = "Disconnected";

    // ---> NICKNAMES <---
    public static var myNickname:String = "Player";
    public static var opponentNickname:String = "Opponent";

    /** Whether this copy of the game is an official build (see backend.macro.OfficialBuild). */
    public static final officialBuild:Bool = backend.macro.OfficialBuild.check();
    /** The other player's game, from the first thing it said: its version (null for one older than 1.8, which doesn't say it) and
     * whether it's an official build of the Vortex Engine. */
    public static var opponentVersion(default, null):String = null;
    public static var opponentOfficial(default, null):Bool = false;
    static var opponentKnows:Array<String> = [];

    /** If the other player's game says it knows how to do something older ones don't (see `HELLO`). */
    public static function opponentCan(what:String):Bool
        return opponentKnows.contains(what);

    /**
     * What to tell the player about the other one's game, or null if it's the same version, official: an older or newer version,
     * or a copy that isn't an official build (a fork, or built from the source by someone else).
     */
    public static function opponentGameNotice():String {
        if (opponentVersion == null)
            return Language.getPhrase('online_other_older', "{1} is playing on an older version of the Vortex Engine: something may not work.", [opponentNickname]);
        if (!opponentOfficial)
            return Language.getPhrase('online_other_unofficial', "{1}'s game isn't an official Vortex Engine build (a fork or a modified copy): playing with it is at your own risk.", [opponentNickname]);
        if (opponentVersion != states.MainMenuState.vortexEngineVersion)
            return Language.getPhrase('online_other_version', "{1} is playing on the Vortex Engine {2} (you have {3}): something may not work.", [opponentNickname, opponentVersion, states.MainMenuState.vortexEngineVersion]);
        return null;
    }

    /** This PC's address on the internet in IPv6, found while hosting (null without one, see OnlineListener.publicIPv6()). */
    public static var publicIPv6(default, null):String = null;

    /** Test runs (see DirectPlay): what goes on with the connection is written on the game's output, and botplay stays on. */
    public static var testLog:Bool = false;
    public static var testBotplay:Bool = false;
    /** Test runs: every message is read this many milliseconds after it got here (plus up to `testJitter` more), like over a slow network. */
    public static var testDelay:Float = 0;
    public static var testJitter:Float = 0;

    public static function log(text:String) {
        if (testLog) Sys.println('[ONLINE ' + Std.int(haxe.Timer.stamp() * 1000) + '] ' + text);
    }

    /** Half of the time a message takes to go and come back, in milliseconds (how late the other player sees what this one does). */
    public static var latency:Float = 0;
    static var recentPings:Array<Float> = [];
    static var lastDelivery:Float = 0;

    #if sys
    public static var incomingMessages:Array<String> = [];
    // The mutex keeps the game from crashing when the network's thread and the game's thread touch the messages at the same time
    static var mutex:Mutex = new Mutex();
    /** The match's connection, with its own thread to write (see OnlineConnection). */
    static var link:OnlineConnection = null;
    // The most messages kept for a game that isn't reading them (loading...): a match has some hundreds a second at the very most
    static inline var MOST_INCOMING:Int = 100000;
    static inline var MOST_INCOMING_LENGTH:Int = 32 * 1024 * 1024;
    static var incomingLength:Int = 0;

    // The one waiting for players (only while hosting) and the one being connected with (only while joining)
    static var server:OnlineListener = null;
    static var connecting:Socket = null;

    // Goes up with every connection made or dropped: a thread of an older one knows it's not the current one anymore
    public static var session(default, null):Int = 0;
    #end

    // Where the host's song was, with the moment each one got here (see `takeTimeSamples()`)
    static var timeSamples:Array<{time:Float, arrival:Float}> = [];

    // (given when there's nothing, which is almost every frame: never added to)
    static final NO_SAMPLES:Array<{time:Float, arrival:Float}> = [];
    static final NO_MESSAGES:Array<String> = [];

    /**
     * The host's song positions that came since the last time (`SYNC_TIME`), each with the moment it got here (`haxe.Timer.stamp()`).
     */
    public static function takeTimeSamples():Array<{time:Float, arrival:Float}> {
        var samples:Array<{time:Float, arrival:Float}> = NO_SAMPLES;
        #if sys
        mutex.acquire();
        if (timeSamples.length > 0) {
            samples = timeSamples;
            timeSamples = [];
        }
        mutex.release();
        #end
        return samples;
    }

    // A song the host asked for, kept until the lobby takes it (whatever screen this player is on when it comes)
    static var pendingLoadSong:String = null;

    // ==========================================
    // CRIAR O SERVIDOR (HOST)
    // ==========================================
    /** Waiting for the other player as the host (`busy` is also set while joining). */
    public static var hosting(default, null):Bool = false;

    public static function hostServer() {
        #if sys
        if (busy || connected) return;
        busy = true;
        hosting = true;
        startWatching();
        statusString = Language.getPhrase('online_status_waiting', "Waiting for player 2...");
        var mySession:Int = session;

        Thread.create(function() {
            var listener:OnlineListener = null;
            try {
                listener = new OnlineListener(PORT); // Abre a porta 8888 (IPv4 and IPv6: see OnlineListener)
                server = listener;
                log('hosting: listening' + (listener.onIPv6 ? ' (IPv4 and IPv6)' : ' (IPv4 only)'));
                publicIPv6 = listener.onIPv6 ? OnlineListener.publicIPv6() : null;
                if (publicIPv6 != null) log('hosting: this PC has an IPv6 address on the internet');

                // the port is asked to the router too (UPnP), for the other player to join from anywhere without Radmin
                // (not on test runs: nothing is changed on the router for them)
                if (!testLog) Thread.create(function() {
                    var result:String = Upnp.openPort(PORT);
                    log('UPnP: ' + result);
                    if (mySession != session) Upnp.closePort(); //(cancelled meanwhile)
                });

                // This waits here until someone joins. A tunnel's address is open to anyone on the internet: whatever knocks and
                // doesn't talk like the game (a bot looking for open ports...) is let go, and the host keeps waiting
                var client:Socket = null;
                var first:String = null;
                while (client == null) {
                    if (mySession != session) { listener.close(); return; } // cancelado enquanto esperava
                    var knocked:Socket = listener.accept(0.5);
                    if (knocked == null) continue;
                    first = firstLine(knocked, GREETING_WAIT);
                    if (first == null) {
                        log('hosting: something that is not the game connected, still waiting');
                        closeQuietly(knocked);
                        continue;
                    }
                    client = knocked;
                }

                // Only one player joins: the port is closed (it can be opened again the next time)
                listener.close();
                server = null;
                if (mySession != session) { closeQuietly(client); return; } // cancelado enquanto esperava

                // ---> ANTI-LAG: DESLIGA O ALGORITMO DE NAGLE (TCP_NODELAY) <---
                client.setFastSend(true);
                writeLine(client, HELLO); //(the other game is told this one is here)
                log('hosting: player 2 connected');
                startSession(client, true, first, mySession, Language.getPhrase('online_status_joined', "Player 2 connected!")); // (listens here until the connection ends)
            } catch(e:Dynamic) {
                if (listener != null) listener.close();
                if (server == listener) server = null;
                // (closed by cancel() while waiting: nothing went wrong, and a new hosting may have started already)
                if (mySession == session) {
                    busy = false;
                    statusString = Language.getPhrase('online_status_host_error', "Couldn't host (the port {1} may be in use).", [PORT]);
                }
            }
        });
        #end
    }

    // ==========================================
    // ENTRAR EM UM SERVIDOR (CLIENT)
    // ==========================================
    public static function joinServer(address:String) {
        #if sys
        if (busy || connected) return;
        var target = readAddress(address);
        var ip:String = target.host;
        var port:Int = target.port;
        busy = true;
        hosting = false;
        startWatching();
        statusString = Language.getPhrase('online_status_connecting', "Connecting to {1}...", [ip]);
        var mySession:Int = session;

        Thread.create(function() {
            var attempt:Socket = new Socket();
            // (cancelled and tried again: only the last try says how it goes, and only it is the one to cancel)
            function current():Bool return mySession == session;
            function over() if (connecting == attempt) connecting = null;
            if (current()) connecting = attempt;
            try {
                attempt.connect(OnlineListener.resolveHost(ip), port); //(a name, like a tunnel's, is looked up here too)
                if (!current()) { over(); closeQuietly(attempt); return; } // cancelado enquanto conectava

                // ---> ANTI-LAG: DESLIGA O ALGORITMO DE NAGLE (TCP_NODELAY) <---
                attempt.setFastSend(true);

                // A tunnel takes the connection by itself, even with the host's game not there (or not hosting): it only counts
                // once the host's game answers
                writeLine(attempt, HELLO);
                if (current()) statusString = Language.getPhrase('online_status_answer', "Waiting for the host's game to answer...");
                log('joining: connected, waiting for the host to answer');
                var first:String = firstLine(attempt, ANSWER_WAIT);
                over();
                if (!current()) { closeQuietly(attempt); return; } // cancelado enquanto esperava
                if (first == null) {
                    log('joining: the host never answered');
                    closeQuietly(attempt);
                    busy = false;
                    statusString = Language.getPhrase('online_status_no_answer', "The address answered, but the host's game didn't.\nThe host must be hosting, with the tunnel going to port {1}.", [PORT]);
                    return;
                }

                log('joined the host');
                startSession(attempt, false, first, mySession, Language.getPhrase('online_status_connected', "Connected to the host!")); // (listens here until the connection ends)
            } catch(e:Dynamic) {
                over();
                closeQuietly(attempt);
                if (!current()) return;
                busy = false;
                statusString = Language.getPhrase('online_status_join_error', "Couldn't connect to that address.");
            }
        });
        #end
    }

    /**
     * Stops hosting or joining before the other player was found.
     */
    public static function cancel() {
        #if sys
        mutex.acquire();
        var waiting:Bool = busy && !connected;
        if (waiting) session++;
        mutex.release();
        if (!waiting) return;
        busy = false;
        if (server != null) server.close();
        closeQuietly(connecting);
        server = null;
        connecting = null;
        statusString = Language.getPhrase('online_status_disconnected', "Disconnected");
        closeUpnpPort();
        #end
    }

    // The port opened on the router by the host (UPnP) is taken out again, waiting on the router away from the game
    static function closeUpnpPort() {
        #if sys
        if (Upnp.result == Upnp.OPEN) Thread.create(function() Upnp.closePort());
        #end
    }

    /**
     * Ends the match: the other player is told, and both go back to choosing to host or join.
     */
    public static function disconnect(?reason:String) {
        #if sys
        mutex.acquire();
        session++;
        connected = false;
        busy = false;
        var old:OnlineConnection = link;
        link = null;
        mutex.release();
        if (old != null) old.finish("BYE"); //(the game doesn't wait for it to go)
        if (server != null) server.close();
        closeQuietly(connecting);
        socket = null;
        server = null;
        connecting = null;
        mutex.acquire();
        incomingMessages = [];
        incomingLength = 0;
        pendingLoadSong = null;
        mutex.release();
        closeUpnpPort();
        #end
        latency = 0;
        statusString = (reason != null) ? reason : Language.getPhrase('online_status_disconnected', "Disconnected");
        restoreSettings();
    }

    /**
     * What a player types as the host's address: an IP ("26.12.0.5", to the port `PORT`) or a tunnel's name and port
     * ("name.run.pinggy-free.link:41234"). What tunnels show around it ("tcp://" before, a "/" after) and spaces are left out.
     */
    public static function readAddress(text:String):{host:String, port:Int} {
        var address:String = (text != null) ? StringTools.trim(text) : '';
        var scheme:Int = address.indexOf('://');
        if (scheme >= 0) address = address.substr(scheme + 3);
        var slash:Int = address.indexOf('/');
        if (slash >= 0) address = address.substr(0, slash);
        address = StringTools.replace(address, ' ', '');

        // "[IPv6]" or "[IPv6]:port" (how an IPv6 address is written with a port)
        var port:Int = PORT;
        if (address.startsWith('[') && address.indexOf(']') > 1) {
            var close:Int = address.indexOf(']');
            var after:String = address.substr(close + 1);
            var typedPort:Null<Int> = after.startsWith(':') ? Std.parseInt(after.substr(1)) : null;
            if (typedPort != null && typedPort > 0 && typedPort < 65536) port = typedPort;
            return {host: address.substring(1, close), port: port};
        }

        // "address:port": a tunnel's (Pinggy, bore, ngrok...) that sends its port to the host's 8888. Just an IP goes to PORT
        // (an IPv6 address, with more than one ":", is left whole)
        var colon:Int = address.lastIndexOf(':');
        if (colon > 0 && address.indexOf(':') == colon) {
            var typedPort:Null<Int> = Std.parseInt(address.substr(colon + 1));
            if (typedPort != null && typedPort > 0 && typedPort < 65536) {
                port = typedPort;
                address = address.substr(0, colon);
            }
        }
        return {host: address, port: port};
    }

    /**
     * Whether a line is one of the game's messages ("NAME|..."): what the first line from the other side has to be.
     */
    public static function isGameMessage(line:String):Bool {
        if (line == null) return false;
        var bar:Int = line.indexOf('|');
        var name:String = (bar >= 0) ? line.substr(0, bar) : line;
        if (name.length == 0 || name.length > 32) return false;
        for (i in 0...name.length) {
            var code:Int = name.charCodeAt(i);
            if (!((code >= 65 && code <= 90) || code == 95)) return false; //(A-Z and "_")
        }
        return true;
    }

    #if sys
    // The first thing each game says (anything of the game counts: an older one says "PING" first): its version, and whether it's an
    // official build. (1.7 and older only said "HELLO|vortex".) The last part is what this game knows how to do that older ones don't
    // ("rounds": it says when it saw the host's draw, see states.OnlineRoomState)
    static var HELLO(get, never):String;
    static function get_HELLO():String
        return "HELLO|vortex|" + states.MainMenuState.vortexEngineVersion + "|" + (officialBuild ? "official" : "unofficial") + "|rounds";

    // How long the host waits for whoever connected to talk like the game, and how long the other player waits for the host's game
    static inline var GREETING_WAIT:Float = 5;
    static inline var ANSWER_WAIT:Float = 15;

    // The first line that comes, if it's one of the game's in `seconds` (null if not, or if nothing came). Read a byte at a time, with
    // the time and the length counted here: something that isn't the game can send a byte now and then, or a lot with no line break
    static function firstLine(client:Socket, seconds:Float):String {
        var line:haxe.io.BytesBuffer = new haxe.io.BytesBuffer();
        var until:Float = haxe.Timer.stamp() + seconds;
        try {
            while (true) {
                var left:Float = until - haxe.Timer.stamp();
                if (left <= 0 || line.length > 1024) return null;
                client.setTimeout(Math.max(left, 0.01));
                var byte:Int = client.input.readByte();
                if (byte == 10) break; //("\n")
                if (byte != 13) line.addByte(byte);
            }
            client.setTimeout(0); //(no time limit again: a song loading can take a while to say anything)
        } catch(e:Dynamic) {
            return null;
        }
        var text:String = line.getBytes().toString();
        return isGameMessage(text) ? text : null;
    }

    static function writeLine(client:Socket, msg:String) {
        client.output.writeString(msg + "\n");
        client.output.flush();
    }

    // The connection is there: everything about it is set before it counts as connected (other code reads `isHost` once it is).
    // `first` is the line that came first (see firstLine()), `from` the session it was waited for in (if it was cancelled right now, it
    // isn't started)
    static function startSession(client:Socket, host:Bool, first:String, from:Int, status:String) {
        mutex.acquire();
        if (from != session) {
            mutex.release();
            closeQuietly(client);
            return;
        }
        session++;
        var mySession:Int = session;
        incomingMessages = [];
        incomingLength = 0;
        timeSamples = [];
        pendingLoadSong = null;
        mutex.release();
        latency = 0;
        recentPings = [];
        OnlineChat.clear(); //(a new match: the last one's messages are gone)
        opponentPrefs = new Map();
        opponentVersion = null;
        opponentOfficial = false;
        opponentKnows = [];
        opponentNickname = "Opponent";

        var mine:OnlineConnection = new OnlineConnection(client);
        mutex.acquire();
        var cancelled:Bool = mySession != session;
        if (!cancelled) {
            link = mine;
            socket = client;
            isHost = host;
            statusString = status;
        }
        mutex.release();
        // (what the other game said first, its version, is known before the screens see the connection)
        if (cancelled || (first != null && !handleMessage(first, null, mySession))) {
            if (!cancelled) busy = false;
            mine.doneReading();
            return;
        }
        mutex.acquire();
        if (mySession == session) {
            busy = false;
            connected = true;
        }
        mutex.release();
        listenToSocket(mine, mySession);
    }

    // The connection ended by itself (it was lost, or the other player left): said once, and only if it's still the current one
    static function ended(mySession:Int, status:String) {
        mutex.acquire();
        var mine:Bool = mySession == session && connected;
        if (mine) {
            connected = false;
            link = null;
            statusString = status;
        }
        mutex.release();
        if (mine) closeUpnpPort();
    }

    static function closeQuietly(target:Socket) {
        if (target == null) return;
        // (closing isn't enough to wake up a thread waiting on it on Android and Linux)
        try { target.shutdown(true, true); } catch(e:Dynamic) {}
        try { target.close(); } catch(e:Dynamic) {}
    }
    #end

    // ==========================================
    // LISTENING IN THE BACKGROUND
    // ==========================================
    #if sys
    // On the thread of the connection, with the connection itself: a newer one never gets read by this one
    static function listenToSocket(from:OnlineConnection, mySession:Int) {
        // Test runs with `testDelay`: what comes is handed over that much later by another thread, while this one goes on reading.
        // (Waiting here instead held every message after it too: a few in a row, and they all came seconds late)
        var delayed:sys.thread.Deque<DelayedMessage> = null;
        if (testDelay > 0) {
            delayed = new sys.thread.Deque();
            Thread.create(function() {
                while (true) {
                    var item:DelayedMessage = delayed.pop(true);
                    if (item.msg == null) break;
                    var wait:Float = item.at - haxe.Timer.stamp();
                    if (wait > 0) Sys.sleep(wait);
                    if (mySession == session) handleMessage(item.msg, item.bin, mySession);
                }
            });
        }

        while (mySession == session) {
            var msg:String = null;
            try {
                msg = from.readLine(); // Fica escutando...
            } catch(e:Dynamic) {
                if (mySession == session) log('connection lost: ' + e);
                break;
            }
            if (msg == null || mySession != session) continue;
            msg = StringTools.replace(msg, "\r", "");

            // a block of a mod's file comes right after its line: read here, with the connection
            var bin:haxe.io.Bytes = null;
            if (msg.startsWith("MOD_BIN|")) {
                var length:Null<Int> = Std.parseInt(msg.substr(8));
                if (length == null || length < 0 || length > 1024 * 1024) break; //(not one of ours, they're 64 KB: the connection can't be read anymore)
                if (delayed != null) bin = haxe.io.Bytes.alloc(length); //(kept until it's handed over: a buffer of its own)
                else {
                    if (modBuffer == null || modBuffer.length < length) modBuffer = haxe.io.Bytes.alloc(length);
                    bin = modBuffer;
                }
                try from.readBlock(bin, length) catch(e:Dynamic) {
                    if (mySession == session) log('connection lost: ' + e);
                    break;
                }
            }

            if (mySession != session) break;
            if (delayed != null) {
                // (in order, like a real connection: one late message doesn't get passed by the next one)
                var deliverAt:Float = haxe.Timer.stamp() + (testDelay + Math.random() * testJitter) / 1000;
                if (deliverAt < lastDelivery) deliverAt = lastDelivery;
                lastDelivery = deliverAt;
                delayed.add({at: deliverAt, msg: msg, bin: bin});
                continue;
            }
            if (!handleMessage(msg, bin, mySession)) break;
        }
        if (delayed != null) delayed.add({at: 0, msg: null, bin: null});
        ended(mySession, Language.getPhrase('online_status_lost', "Connection lost."));
        from.doneReading();
    }

    // What came from the other player: answered right here, or kept for whichever screen asks for it. False once nothing more is read
    static function handleMessage(msg:String, bin:haxe.io.Bytes, mySession:Int):Bool {
        var name:String = msg.split("|")[0];
        switch (name) {
            case "HELLO": //(the first thing the other game says: "HELLO|vortex|version|official")
                var parts:Array<String> = msg.split("|");
                opponentVersion = (parts.length > 2 && parts[2].length > 0 && parts[2].length <= 16) ? cleanText(parts[2], 16) : null;
                opponentOfficial = parts.length > 3 && parts[3] == "official";
                opponentKnows = (parts.length > 4) ? parts[4].split(",") : [];
                log('the other game: ' + (opponentVersion != null ? opponentVersion : 'older than 1.8') + (opponentOfficial ? ' (official)' : ' (not official)'));
            case "PING":
                if (mySession == session && link != null) link.send("PONG|" + msg.substr(5));
            case "PONG":
                var sent:Float = Std.parseFloat(msg.substr(5));
                if (!Math.isNaN(sent)) {
                    // the lowest of the last few: a ping that came late because a game was busy (loading...) isn't the network
                    recentPings.push(Math.max(0, (haxe.Timer.stamp() * 1000 - sent) / 2));
                    if (recentPings.length > 5) recentPings.shift();
                    var lowest:Float = recentPings[0];
                    for (ping in recentPings) if (ping < lowest) lowest = ping;
                    latency = lowest;
                }
            case "NICK_EXCHANGE":
                var nick:String = cleanText(msg.substr(name.length + 1), NICKNAME_LENGTH);
                if (nick.length > 0) opponentNickname = nick;
            case "PREFS":
                var prefs:Map<String, String> = new Map();
                for (pair in msg.substr(name.length + 1).split("|")) {
                    var equals:Int = pair.indexOf("=");
                    if (equals > 0 && Lambda.count(prefs) < 40) prefs.set(cleanText(pair.substr(0, equals), 40), cleanText(pair.substr(equals + 1), 40));
                }
                opponentPrefs = prefs; //(a new map, never one being changed: the game reads it on its own thread)
            case "SYNC_TIME":
                // where the host's song was, and when that got here (the game reads it a frame later, or more)
                var hostTime:Float = Std.parseFloat(msg.substr(10));
                if (!Math.isNaN(hostTime)) {
                    mutex.acquire();
                    timeSamples.push({time: hostTime, arrival: haxe.Timer.stamp()});
                    if (timeSamples.length > 16) timeSamples.shift();
                    mutex.release();
                }
            case "CHAT":
                var text:String = cleanText(msg.substr(5), OnlineChat.MAX_LENGTH);
                if (text.length > 0) OnlineChat.receive(text);
            // a mod being sent by the host (see ModTransfer): its files are written here, as they come
            case "MOD_FILE":
                var parts:Array<String> = msg.split("|");
                ModTransfer.beginFile(parts.length > 1 ? parts[1] : null, parts.length > 2 ? Std.parseFloat(parts[2]) : Math.NaN);
            case "MOD_BIN":
                // (a skin's file's, or a mod's: they never come at the same time, see states.OnlineRoomState)
                if (bin != null && OnlineSkin.writing) OnlineSkin.writeBlock(bin, Std.parseInt(msg.substr(8)));
                else if (bin != null) ModTransfer.writeBlock(bin, Std.parseInt(msg.substr(8)));
            case "MOD_FILE_END":
                ModTransfer.closeFile();
            // the other player's skin (see OnlineSkin)
            case "SKIN_FILE":
                var parts:Array<String> = msg.split("|");
                OnlineSkin.beginFile(parts.length > 1 ? parts[1] : null, parts.length > 2 ? Std.parseFloat(parts[2]) : Math.NaN);
            case "SKIN_FILE_END":
                OnlineSkin.closeFile();
            case "LOADSONG":
                mutex.acquire();
                if (mySession == session) pendingLoadSong = msg;
                mutex.release();
                log('received ' + msg);
            case "BYE":
                ended(mySession, Language.getPhrase('online_status_left', "The other player left."));
                return false;
            default:
                mutex.acquire();
                incomingMessages.push(msg); // Guarda a mensagem para o jogo ler no Update()
                incomingLength += msg.length;
                var tooMuch:Bool = incomingMessages.length > MOST_INCOMING || incomingLength > MOST_INCOMING_LENGTH;
                mutex.release();
                if (tooMuch) {
                    log('connection lost: too many messages');
                    return false;
                }
        }
        return true;
    }
    #end

    // ==========================================
    // ENVIAR DADOS
    // ==========================================
    /** A message to the other player. It's written by the connection's own thread: the game never waits for the network. */
    public static function send(msg:String) {
        #if sys
        var current:OnlineConnection = link;
        if (connected && current != null) current.send(msg);
        #end
    }

    #if sys
    /**
     * The other player's preferences, from their last "PREFS" (empty until it comes): "downscroll", "middlescroll", "lane",
     * "ghosttapping", "noteskin", "offset", "framerate".
     */
    public static var opponentPrefs(default, null):Map<String, String> = new Map();

    /**
     * Tells the other player the preferences of this one (sent when the lobby opens, so a change made in the options goes too).
     */
    public static function sendPrefs() {
        var data = ClientPrefs.data;
        var flag = function(on:Bool) return on ? "1" : "0";
        send("PREFS|downscroll=" + flag(data.downScroll) + "|middlescroll=" + flag(data.middleScroll) + "|lane=" + flag(data.laneUnderlay)
            + "|ghosttapping=" + flag(data.ghostTapping) + "|noteskin=" + data.noteSkin.replace("|", "") + "|offset=" + data.noteOffset
            + "|framerate=" + data.framerate);
    }

    /**
     * One of the other player's preferences that's on or off: null when they haven't said (an older game).
     */
    public static function opponentFlag(name:String):Null<Bool> {
        var value:String = opponentPrefs.get(name);
        return (value == null) ? null : (value == "1");
    }

    // (where the blocks of a mod are read into)
    static var modBuffer:haxe.io.Bytes = null;

    /**
     * The files of a mod or a skin start being sent (whatever was being sent before stops): the number to give to `sendFile()`, -1
     * without a connection.
     */
    public static function startFiles():Int {
        var current:OnlineConnection = link;
        return (connected && current != null) ? current.startFiles() : -1;
    }

    /** The files being sent stop (the round was called off). */
    public static function cancelFiles() {
        var current:OnlineConnection = link;
        if (current != null) current.cancelFiles();
    }

    /**
     * A line of the files being sent, or with `bytes` a block of them right after it (a "MOD_BIN|length" line, see ModTransfer): the other
     * side reads it as it is. Waits for the ones before it (on a thread of its own). False once nothing more goes.
     */
    public static function sendFile(ticket:Int, line:String, ?bytes:haxe.io.Bytes, length:Int = 0):Bool {
        var current:OnlineConnection = link;
        return ticket >= 0 && connected && current != null && current.sendFile(ticket, line, bytes, length);
    }
    #end

    // Pega as mensagens para o jogo rodar (e limpa a fila)
    // With `only`, just the ones with those names: the others stay, for whoever comes next (the song under the pause menu)
    public static function getNewMessages(?only:Array<String>):Array<String> {
        var msgs:Array<String> = NO_MESSAGES;
        #if sys
        mutex.acquire();
        if (incomingMessages.length > 0) {
            if (only == null) {
                msgs = incomingMessages;
                incomingMessages = [];
                incomingLength = 0;
            } else {
                var kept:Array<String> = [];
                for (msg in incomingMessages) {
                    var bar:Int = msg.indexOf("|");
                    if (only.contains(bar < 0 ? msg : msg.substr(0, bar))) {
                        if (msgs == NO_MESSAGES) msgs = [];
                        msgs.push(msg);
                    } else kept.push(msg);
                }
                if (msgs != NO_MESSAGES) incomingMessages = kept;
            }
        }
        mutex.release();
        #end
        return msgs;
    }

    /**
     * The song the host asked for ("LOADSONG|..."), if one came and the lobby didn't take it yet. Taking it clears it.
     */
    public static function takePendingLoadSong():String {
        #if sys
        mutex.acquire();
        #end
        var msg:String = pendingLoadSong;
        pendingLoadSong = null;
        #if sys
        mutex.release();
        #end
        return msg;
    }

    // A connection nothing comes from anymore (the other phone lost its signal: nothing says it's gone) is ended. Looked at on the game's
    // thread, as the connection's own can be waiting on the network
    static var watching:Bool = false;
    static function startWatching() {
        if (watching) return;
        watching = true;
        flixel.FlxG.signals.preUpdate.add(function() {
            #if sys
            var current:OnlineConnection = link;
            if (!connected || current == null || !current.silent()) return;
            log('connection lost: no answer');
            ended(session, Language.getPhrase('online_status_lost', "Connection lost."));
            current.drop();
            #end
        });
    }

    /** How long a nickname can be (the one typed in the menu, and the other player's). */
    public static inline var NICKNAME_LENGTH:Int = 15;

    /**
     * A nickname that can go in a message: without the separator, and not empty.
     */
    public static function cleanNickname(name:String):String {
        if (name == null) return "Player";
        name = cleanText(name, NICKNAME_LENGTH);
        return (name.length > 0) ? name : "Player";
    }

    /**
     * Text that came from the other player, to show on the screen: without control characters or the separator, and at most `max` long.
     */
    public static function cleanText(text:String, max:Int):String {
        if (text == null) return "";
        var clean:StringBuf = new StringBuf();
        var length:Int = 0;
        for (i in 0...text.length) {
            var code:Int = text.charCodeAt(i);
            if (code < 32 || code == 124 || code == 127) continue; //(124 is "|")
            if (length >= max) break;
            clean.addChar(code);
            length++;
        }
        return StringTools.trim(clean.toString());
    }

    /**
     * A number that came in a message, or null if it isn't one (or isn't within `min`...`max`).
     */
    public static function readInt(value:String, min:Int = 0, max:Int = 3):Null<Int> {
        var number:Null<Int> = (value != null) ? Std.parseInt(value) : null;
        return (number != null && number >= min && number <= max) ? number : null;
    }

    // ==========================================
    // STARTING THE SONG ON BOTH SIDES
    // ==========================================

    // The host sends the song, the difficulty (its number and name), if it wants to be 'bf' or 'dad', the folder of the song's mod and
    // como se ganha a partida (see `winCondition`)
    public static function sendLoadSong(songName:String, difficulty:Int, hostRole:String, ?difficultyName:String, ?folder:String, ?condition:String, ?variation:String) {
        // Exemplo: LOADSONG|Bopeebo|1|dad|Normal||score
        send("LOADSONG|" + songName + "|" + difficulty + "|" + hostRole + "|" + (difficultyName != null ? difficultyName : "") + "|" + (folder != null ? folder : "")
            + "|" + (condition != null ? condition : winCondition) + (variation != null && variation != "" ? "|" + variation : ""));
    }

    // ==========================================
    // COMO SE GANHA A PARTIDA
    // ==========================================
    /**
     * How the match is won when nobody is knocked out (being knocked out always loses): "score" (the most points wins), "misses"
     * (the one who misses the most loses) or "accuracy" (the most accurate wins). The host picks it, it comes with the song.
     */
    public static var winCondition:String = 'score';
    public static final WIN_CONDITIONS:Array<String> = ['score', 'misses', 'accuracy'];

    public static function winConditionName(condition:String):String {
        return switch (condition) {
            case 'misses': Language.getPhrase('online_win_misses', 'Misses');
            case 'accuracy': Language.getPhrase('online_win_accuracy', 'Accuracy');
            default: Language.getPhrase('online_win_score', 'Score');
        }
    }

    public static function winConditionInfo(condition:String):String {
        return switch (condition) {
            case 'misses': Language.getPhrase('online_win_misses_info', 'The one who misses the most loses');
            case 'accuracy': Language.getPhrase('online_win_accuracy_info', 'The most accurate one wins');
            default: Language.getPhrase('online_win_score_info', 'The one who scores the most wins');
        }
    }

    public static function validCondition(condition:String):String {
        return (condition != null && WIN_CONDITIONS.contains(condition)) ? condition : 'score';
    }

    /**
     * Who's ahead by the match's condition: 1 if `a` is, -1 if `b` is, 0 if they're even in everything. A tie on the condition is
     * broken by the other two (score, then misses, then accuracy). `decidedBy` says which one decided it.
     * Accuracy is a percent, or less than 0 for someone who hasn't hit a note yet.
     */
    public static function compareResults(a:{score:Int, misses:Int, accuracy:Float}, b:{score:Int, misses:Int, accuracy:Float}, ?condition:String):{result:Int, decidedBy:String} {
        if (condition == null) condition = winCondition;
        var order:Array<String> = switch (condition) {
            case 'misses': ['misses', 'score', 'accuracy'];
            case 'accuracy': ['accuracy', 'score', 'misses'];
            default: ['score', 'misses', 'accuracy'];
        }
        for (what in order) {
            var result:Int = switch (what) {
                case 'misses': (a.misses < b.misses) ? 1 : ((a.misses > b.misses) ? -1 : 0);
                case 'accuracy':
                    // (to the hundredth, the way it's shown)
                    var accA:Int = Math.round(Math.max(a.accuracy, 0) * 100);
                    var accB:Int = Math.round(Math.max(b.accuracy, 0) * 100);
                    (accA > accB) ? 1 : ((accA < accB) ? -1 : 0);
                default: (a.score > b.score) ? 1 : ((a.score < b.score) ? -1 : 0);
            }
            if (result != 0) return {result: result, decidedBy: what};
        }
        return {result: 0, decidedBy: condition};
    }

    public static function prepareToPlay() {
        if (flixel.FlxG.sound.music != null) {
            flixel.FlxG.sound.music.stop();
        }
    }

    public static function sendDeath() {
        send("PLAYER_DIED");
    }

    // ==========================================
    // MATCH SETTINGS
    // ==========================================
    // Both players play the same song the same way: what changes the song itself (its speed, botplay, practice, health) is
    // the same for both during a match, and goes back to what the player had afterwards. The copy of what they had is also
    // kept on the save, in case the game is closed during a match (see `restoreSettings()`, called when the game starts too).
    static final MATCH_SETTINGS:Map<String, Dynamic> = [
        'songspeed' => 1.0,
        'healthgain' => 1.0,
        'healthloss' => 1.0,
        'instakill' => false,
        'onlysick' => false,
        'randomchart' => false, //(each PC would put the notes somewhere else)
        'scrollswap' => false,
        'notefadein' => false,
        'notefadeout' => false,
        'randomspeed' => false,
        'healthdrain' => 0.0,
        'speedmiss' => false, //(only one of them would speed up: see backend.OnlineGuard)
        'practice' => false,
        'botplay' => false
    ];

    public static function applyMatchSettings(playAsOpponent:Bool) {
        var settings:Map<String, Dynamic> = ClientPrefs.data.gameplaySettings;
        if (flixel.FlxG.save.data.multiplayerSettingsBackup == null) {
            var backup:Dynamic = {};
            for (key in MATCH_SETTINGS.keys()) Reflect.setField(backup, key, settings.get(key));
            Reflect.setField(backup, 'playasopponent', settings.get('playasopponent'));
            flixel.FlxG.save.data.multiplayerSettingsBackup = backup;
            flixel.FlxG.save.flush();
        }
        for (key => value in MATCH_SETTINGS) settings.set(key, value);
        settings.set('playasopponent', playAsOpponent);
        if (testBotplay) settings.set('botplay', true);
    }

    /** A match was opened, and the player's own settings weren't put back yet. */
    public static function inMatch():Bool
        return flixel.FlxG.save.data.multiplayerSettingsBackup != null;

    public static function restoreSettings() {
        var backup:Dynamic = flixel.FlxG.save.data.multiplayerSettingsBackup;
        if (backup == null) return;

        var settings:Map<String, Dynamic> = ClientPrefs.data.gameplaySettings;
        for (key in Reflect.fields(backup)) {
            var value:Dynamic = Reflect.field(backup, key);
            if (value != null) settings.set(key, value);
        }
        flixel.FlxG.save.data.multiplayerSettingsBackup = null;
        ClientPrefs.saveSettings();
    }
}


// A message of a test run with `testDelay`, kept until it's handed over (see NetworkManager.listenToSocket())
private typedef DelayedMessage = {at:Float, msg:String, bin:haxe.io.Bytes};
