#!/usr/bin/env python3
"""Flow tests of the whole viewer against the live test network (phase 1 milestone 5, requirement 14): the built app is
run with its development hooks (VIEWER_STEPS, ending each scenario with a dump of what the host holds), in a state kept
apart from the person's (VIEWER_STATE_DIR, and VIEWER_TEST_KEYS so no Keychain is touched).

Starts the test network if it is not running (and stops it again afterwards). Needs viewer/build.sh, testnet/build.sh
(which writes the network file, testnet/keys/producer.pem and testnet/keys/keys.json) and viewer/test/sender (swift build
-c release, see viewer/README.md) to have run. Passes are signed by tools/test-pass/test_pass.py (TEST ONLY).

    viewer/test/test_flows.py          (about three minutes)"""
import json, os, shutil, socket, subprocess, sys, tempfile, time
HERE = os.path.dirname(os.path.abspath(__file__))
VIEWER = os.path.dirname(HERE)
ROOT = os.path.dirname(VIEWER)
TESTNET = os.path.join(ROOT, "testnet")
APP = os.path.join(VIEWER, "build", "TEMPUS Viewer.app", "Contents", "MacOS", "TempusViewer")
TEST_PASS = os.path.join(ROOT, "tools", "test-pass", "test_pass.py")
SENDER = os.path.join(HERE, "sender", ".build", "release", "test-sender")
LISTEN = "127.0.0.1:24481"
MESSENGER_LOG = os.path.join(TESTNET, "run", "messenger.log")
NETFILE = os.path.join(TESTNET, "nodes", "messenger", "bees-test.tempusnet")     # written by testnet/build.sh
KEYS = os.path.join(TESTNET, "keys", "keys.json")       # every node's public key and peer id in hex, by node name
BASE = ""                # the run's directory: the viewer's exported key file and the senders' keys and passes are in it
BRIDGE = "tempus://127.0.0.1:24401/"
failures = 0


def check(what, ok, detail=""):
    global failures
    print(f"{'PASS' if ok else 'FAIL'}  {what}" + (f"   ({detail})" if not ok and detail else ""))
    if not ok:
        failures += 1


def bridge_up():
    try:
        socket.create_connection(("127.0.0.1", 24401), timeout=1).close()
        return True
    except OSError:
        return False


class Viewer:
    def __init__(self, base):
        self.base = base
        self.env = dict(os.environ, VIEWER_STATE_DIR=os.path.join(base, "state"), VIEWER_TEST_KEYS=os.path.join(base, "keys"))
        os.makedirs(self.env["VIEWER_STATE_DIR"])
        os.makedirs(self.env["VIEWER_TEST_KEYS"])
        self.n = 0

    def run(self, quit_after, **hooks):
        env = dict(self.env, VIEWER_QUIT_AFTER=str(quit_after), **{"VIEWER_" + k.upper(): v for k, v in hooks.items()})
        p = subprocess.run([APP], env=env, capture_output=True, text=True, timeout=quit_after + 30)
        return p.returncode, p.stderr

    def flow(self, steps, end):
        """steps: [(seconds, act)]; a dump is taken at `end`, and the app quits a second later"""
        self.n += 1
        out = os.path.join(self.base, f"dump{self.n}.json")
        text = ";".join(f"{t}:{a}" for t, a in steps + [(end, "dump=" + out)])
        code, err = self.run(end + 1.5, steps=text)
        try:
            d = json.load(open(out))
        except (OSError, ValueError):
            print(err[-2000:])
            d = {"tabs": [], "networks": []}
        d["code"] = code
        d["log"] = err
        return without_greeting(self, d)

    def flow_sending(self, steps, sends, end):
        """as flow, while test-sender sends the viewer messages: sends is [(seconds, seed, topic, body, *flags)]; returns
        the dump and each send's outcome ("reply", "closed", "unreachable", ...)"""
        self.n += 1
        out = os.path.join(self.base, f"dump{self.n}.json")
        text = ";".join(f"{t}:{a}" for t, a in steps + [(end, "dump=" + out)])
        env = dict(self.env, VIEWER_QUIT_AFTER=str(end + 1.5), VIEWER_STEPS=text)
        p = subprocess.Popen([APP], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
        t0, outcomes = time.time(), []
        for at, *a in sends:
            time.sleep(max(0, t0 + at - time.time()))
            outcomes.append(send(*a))
        _, err = p.communicate(timeout=end + 30)
        try:
            d = json.load(open(out))
        except (OSError, ValueError):
            print(err[-2000:])
            d = {"tabs": [], "networks": [], "messages": [], "unread": -1, "node_events": []}
        d["code"] = p.returncode
        return without_greeting(self, d), outcomes


_senders = {}


def sender(n):
    """test-sender's identity number n, made ready on first use: its key (BASE/senders/sender-n.pem), and a TEST pass for
    it signed with the test network's producer key. Returns (peer id, public key), both in hex."""
    if n not in _senders:
        d = os.path.join(BASE, "senders")
        os.makedirs(d, exist_ok=True)
        r = subprocess.run([SENDER, "key", d, str(n)], capture_output=True, text=True, timeout=30, check=True)
        subprocess.check_call([sys.executable, TEST_PASS, os.path.join(d, f"sender-{n}.tempuskey")], stdout=subprocess.DEVNULL)
        _senders[n] = tuple(r.stdout.split()[:2])
    return _senders[n]


def send(n, topic, body, *flags):
    """one message from test-sender's identity n to the viewer (dialed to the key the viewer exported): its outcome word
    (a flag "@host:port" sends to that address instead of LISTEN)"""
    to = next((f[1:] for f in flags if f.startswith("@")), LISTEN)
    flags = [f for f in flags if not f.startswith("@")]
    sender(n)
    r = subprocess.run([SENDER, to, NETFILE, os.path.join(BASE, "bees-test.tempuskey"), os.path.join(BASE, "senders"), str(n),
                        topic, body, *flags], capture_output=True, text=True, timeout=30)
    return r.stdout.split()[0] if r.stdout.split() else "failed"


def peer_id(n):
    """the peer id of test-sender's identity n, in hex"""
    return sender(n)[0]


def peer_pub(n):
    """the public key of test-sender's identity n, in hex"""
    return sender(n)[1]


def messenger():
    """the test network's messenger (testnet/nodes/messenger): {"key": hex, "id": hex}, as testnet/build.sh recorded it"""
    return json.load(open(KEYS))["messenger"]


def mine(messages):
    """the messages but the messenger's greeting, which arrives whenever gossip shows it the viewer"""
    return [m for m in messages if m.get("sender") != messenger()["id"]]


def without_greeting(v, d):
    """the dump with the messenger's greeting taken out of the messages and the unread count (noted in v.greeted)"""
    if "messages" in d:
        theirs = [m for m in d["messages"] if m.get("sender") == messenger()["id"]]
        v.greeted = getattr(v, "greeted", False) or bool(theirs)
        d["messages"] = mine(d["messages"])
        if "unread" in d:
            d["unread"] -= sum(1 for m in theirs if not m["read"])
    return d


def viewer_id(base):
    """the viewer's peer id for the test network: the SHA-512 of the key it exported (network-file/v2.md 5.4)"""
    sys.path.insert(0, os.path.join(TESTNET, "data"))
    from etf import dec
    import hashlib
    key = dec(open(os.path.join(base, "bees-test.tempuskey"), "rb").read())
    pub = next(v for k, v in key.items() if str(k) == "key")
    return hashlib.sha512(pub).hexdigest()


def tab(d, k=0):
    return d["tabs"][k] if len(d["tabs"]) > k else {"regions": {}, "address": "", "title": ""}


def tags(d, region="main", k=0):
    return [i[0] for i in tab(d, k)["regions"].get(region, [])]


def texts(d, region="main", k=0):
    return " ".join(i[1] for i in tab(d, k)["regions"].get(region, []))


def main():
    for f in (APP, SENDER, NETFILE, KEYS):
        if not os.path.exists(f):
            sys.exit(f"missing {f}: build it first (viewer/build.sh, testnet/build.sh, viewer/test/sender)")
    started = False
    if not bridge_up():
        subprocess.run([os.path.join(TESTNET, "network.sh"), "start"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, start_new_session=True, timeout=120)
        started = True
        for _ in range(60):
            if bridge_up():
                break
            time.sleep(1)
    check("the test network is up", bridge_up())
    base = tempfile.mkdtemp(prefix="viewer-flows-")
    try:
        flows(base)
    finally:
        if started:
            subprocess.run([os.path.join(TESTNET, "network.sh"), "stop"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        shutil.rmtree(base, ignore_errors=True)
    print("flows: %d failures" % failures)
    return 1 if failures else 0


def flows(base):
    global BASE
    BASE = base
    v = Viewer(base)

    # ---- adding the network: the network file, the key exported, a TEST pass made for it and imported (7.4)
    netfile = os.path.join(base, "bees-test.tempusnet")
    shutil.copy(NETFILE, netfile)
    v.run(5, **{"import": netfile, "yes": "1", "save_dir": base, "export": "bees-test"})
    check("the viewer made a key and exported it", os.path.exists(os.path.join(base, "bees-test.tempuskey")))
    subprocess.check_call([sys.executable, TEST_PASS, os.path.join(base, "bees-test.tempuskey")], stdout=subprocess.DEVNULL)
    v.run(4, **{"import": os.path.join(base, "bees-test.tempuspass")})
    d = v.flow([], 2)
    check("the network has a pass", d["networks"] == [{"id": "bees-test", "state": "ok"}], d["networks"])

    # ---- a page and its fetch (5.11, 7)
    d = v.flow([(1, "go=" + BRIDGE + "home")], 5)
    t = tab(d)
    check("home renders, with its title, language and network", t["title"] == "Test network" and t["language"] == "en"
          and t["network_name"] == "TEMPUS test network" and t["host"] == "127.0.0.1:24401", {k: t.get(k) for k in ("title", "language", "network_name", "host")})
    check("its region is filled by the fetch", tags(d, "status") == ["paragraph"], tab(d)["regions"].get("status"))
    check("the app quits in order", d["code"] == 0, d["code"])

    # ---- links, Back, Forward and a kept page (12.1, 12.3)
    steps = [(1, "go=" + BRIDGE + "directory"), (3.5, "follow=8"), (6, "back"), (8.5, "forward")]
    d = v.flow(steps[:2], 5.5)
    check("a link opens its page in the tab", tab(d)["address"] == BRIDGE + "docs_intro" and tab(d)["back"] is True, tab(d)["address"])
    d = v.flow(steps[:3], 8)
    check("Back shows the page before", tab(d)["address"] == BRIDGE + "directory" and tab(d)["forward"] is True and tags(d) == ["heading", "list"], (tab(d)["address"], tags(d)))
    d = v.flow(steps, 10)
    check("Forward shows the kept page", tab(d)["address"] == BRIDGE + "docs_intro" and tags(d)[:1] == ["heading"] and not tab(d)["old"], (tab(d)["address"], tags(d)[:2]))

    # ---- images in parts (8)
    d = v.flow([(1, "go=" + BRIDGE + "gallery")], 7)
    check("every image of the gallery arrives in parts and is ready", [x for x in tags(d) if x.startswith("image")] == ["image:ready"] * 3, tags(d))

    # ---- a form (5.6) and a button (an action, 12.3)
    d = v.flow([(1, "go=" + BRIDGE + "search"), (4, "submit=1|blue|nodes|true")], 7)
    check("a form's reply is a new render", tab(d)["address"] == BRIDGE + "search_results" and "Matches" in texts(d), (tab(d)["address"], texts(d)[:80]))
    d = v.flow([(1, "go=" + BRIDGE + "node?a0=n01"), (4, "press=1")], 7)
    check("a button's reply is a render from an action", tab(d)["address"] == BRIDGE + "restart_node" and tab(d)["action"] is True, (tab(d)["address"], tab(d)["action"]))
    d = v.flow([(1, "go=" + BRIDGE + "node?a0=n01"), (4, "press=1"), (7, "back"), (10, "forward")], 12)
    check("Forward to the action asks nothing and says so", "result of an action" in texts(d), texts(d)[:120])

    # ---- failures, Stop (7.3)
    d = v.flow([(1, "go=" + BRIDGE + "fail")], 5)
    check("a function that fails shows could not be fetched", tags(d) == ["failed"], tags(d))
    d = v.flow([(1, "go=" + BRIDGE + "slow"), (1.8, "stop")], 4)
    check("Stop leaves the waiting page with try again", tags(d) == ["failed"], tags(d))

    # ---- the shell: find, details, a link in a new tab, a link from outside (13, menus-v1)
    d = v.flow([(1, "go=" + BRIDGE + "docs_intro"), (4, "find=viewer"), (4.5, "find_next"), (5, "details"), (5.2, "bigger")], 6)
    t = tab(d)
    check("find marks the items that hold the words, and Find Next moves on", len(t["matches"]) >= 2 and t["find_index"] == 1, (t["matches"], t["find_index"]))
    check("the details panel and text size are per tab", t["details"] is True and t["zoom"] == 1)
    d = v.flow([(1, "go=" + BRIDGE + "directory"), (4, "follow_new=8")], 8)
    check("a link opened in a new tab shows there, the first tab unchanged",
          len(d["tabs"]) == 2 and tab(d, 1)["address"] == BRIDGE + "docs_intro" and tab(d, 0)["address"] == BRIDGE + "directory",
          [x["address"] for x in d["tabs"]])
    d = v.flow([(1, "outside=" + BRIDGE + "restart_node?a0=n01")], 5)
    check("a does-something link from another application is refused in a new tab",
          len(d["tabs"]) == 2 and "not opened" in texts(d, k=1), [(x["address"], texts(d, k=i)[:60]) for i, x in enumerate(d["tabs"])])
    d = v.flow([(1, "outside=" + BRIDGE + "docs_intro")], 5)
    check("a look-only link from another application opens", len(d["tabs"]) == 2 and tags(d, k=1)[:1] == ["heading"], tags(d, k=1)[:2])
    # ---- the test network's messenger (18.9.4): an edge that finds the viewer through gossip and greets it once
    # the first flow with receiving on, so the greeting (sent once to each new key) arrives while this run is open
    # the viewer advertises its loopback address here, not the Mac's LAN address (the default): the messenger is on the
    # same Mac, and with the macOS firewall on, a connection to the LAN address of a test build that nobody allowed is
    # accepted and then carries nothing, so the greeting would time out (found 2026-12-24)
    on = [(1, "setting=bees-test|receiving|true"), (1.2, "setting=bees-test|types|tempus_edge")]
    d, o = v.flow_sending([(0.6, "setting=|advertise|127.0.0.1:24481")] + on, [], 10)
    me = viewer_id(base)
    log = open(MESSENGER_LOG).read() if os.path.exists(MESSENGER_LOG) else ""
    check("the test network's messenger finds the viewer through gossip and its greeting is answered",
          any(l.split()[:2] == ["greeted", me] and l.split()[-1] == "reply" for l in log.splitlines()),
          [l[:40] for l in log.splitlines() if l.startswith("greeted")][-3:])
    check("the viewer keeps the greeting, from the messenger's peer id", v.greeted)

    # ---- messages (requirement 18), with scripted offers (the core's side)
    on = [(1, "setting=bees-test|receiving|true"), (1.2, "setting=bees-test|types|tempus_edge")]
    d = v.flow([(1, "setting=bees-test|receiving|false"), (1.5, "offer=bees-test|Hello|first")], 2.5)
    check("with receiving off a message is not kept", d["messages"] == [] and d["unread"] == 0, d["messages"])
    d = v.flow(on + [(1.5, "offer=bees-test|Hello|first"), (1.7, "offer=bees-test|Status|second")], 2.5)
    check("with receiving on, messages are kept newest first and counted unread",
          [m["topic"] for m in d["messages"]] == ["Status", "Hello"] and d["unread"] == 2, (d["messages"], d["unread"]))
    d = v.flow(on + [(1.5, "offer=bees-test|Hello|first"), (2, "messages")], 3.5)
    check("opening the messages window marks them read", d["unread"] == 0 and d["messages"] and d["messages"][0]["read"], d["unread"])

    # ---- messages received over the wire (18.2, 18.3): test-sender is another edge of the test network, with its own key
    # (a number). The settings are kept across runs, so each flow sets what it needs; a blocked sender is not used again.
    on = [(1, "setting=bees-test|receiving|true"), (1.2, "setting=bees-test|types|tempus_edge")]
    d, o = v.flow_sending([(1, "setting=bees-test|receiving|false")], [(3, 7, "Hello", "first")], 4)
    check("with receiving off nothing listens", o == ["unreachable"] and d["messages"] == [], (o, d["messages"]))
    d, o = v.flow_sending(on, [(6, 7, "Hello", "first"), (6.5, 7, "Again", "second"), (7, 9, "Other", "from nine")], 8)
    check("with receiving on the viewer joins the network's gossip", any("joined gossip" in e for e in d["node_events"]), d["node_events"][-5:])
    check("each message is answered with the empty reply (18.2.7)", o == ["reply"] * 3, o)
    check("and kept newest first, unread, with the sender's peer id and type as admission proved them (18.7.2)",
          [(m["topic"], m["sender"], m["typ"], m["read"]) for m in d["messages"]] ==
          [("Other", peer_id(9), "tempus_edge", False), ("Again", peer_id(7), "tempus_edge", False), ("Hello", peer_id(7), "tempus_edge", False)]
          and d["unread"] == 3, (d["messages"], d["unread"]))
    d, o = v.flow_sending(on[:1] + [(1.2, "setting=bees-test|types|")], [(6, 7, "Hello", "first")], 7)
    check("with no sender type accepted a message is refused by closing (18.2.3)", o == ["closed"] and d["messages"] == [], (o, d["messages"]))
    d, o = v.flow_sending(on + [(1.5, "block=bees-test|" + peer_id(7))], [(6, 7, "Hello", "first"), (6.5, 9, "Other", "second")], 7.5)
    check("a blocked sender is refused by closing, another is not (18.2.4)", o == ["closed", "reply"]
          and [m["sender"] for m in d["messages"]] == [peer_id(9)], (o, d["messages"]))
    d, o = v.flow_sending(on, [(6, 12, "C", "a cast", "--cast"), (6.5, 12, "T", "three", "--three"), (7, 12, "x" * 33, "long")], 8)
    check("a cast, three arguments and a 33-byte topic are refused by closing (18.2.6)", o == ["closed"] * 3 and d["messages"] == [], (o, d["messages"]))
    d, o = v.flow_sending(on + [(1.4, "setting=|port|24482")], [(6, 14, "Port", "moved", "@127.0.0.1:24482"), (6.5, 14, "Old", "port")], 7.5)
    check("the listening port set in the viewer is where it listens (18.6), and the old port is closed", o == ["reply", "unreachable"], o)
    v.flow([(1, "setting=|port|24481")], 1.5)
    d, o = v.flow_sending(on + [(7, "setting=bees-test|receiving|false")], [(6, 13, "Hello", "first"), (9, 13, "Late", "after")], 10)
    check("turning receiving off stops the listener", o == ["reply", "unreachable"] and len(d["messages"]) == 1, (o, d["messages"]))

    # ---- messages sent over the wire (18.1): to the test network's messenger, which logs each message it receives
    them = messenger()["key"]          # a message is dialed to the recipient's public key (3136 hex digits)
    d = v.flow([(1, f"compose=bees-test|{them}|127.0.0.1:24440|Hi messenger|from the viewer"),
                (1.3, f"compose=bees-test|{peer_pub(9)}|127.0.0.1:24440|Wrong key|not for you"),
                (1.6, f"compose=bees-test|{them}|127.0.0.1:1|Dead|nobody"),
                (1.9, f"compose=bees-test|{them[:-2]}|127.0.0.1:24440|Short|key")], 6)
    sent = [(x["result"], x["text"]) for x in d.get("sent", [])]
    log = [l.split() for l in open(MESSENGER_LOG).read().splitlines()] if os.path.exists(MESSENGER_LOG) else []
    check("a message to the messenger is delivered and its reply shown (18.1.1, 18.1.3)", sent[:1] == [("ok", "received")], sent)
    check("the messenger received it from the viewer's key, as an edge",
          ["received", me, "tempus_edge", b"Hi messenger".hex(), b"from the viewer".hex()] in log, [l[:4] for l in log if l[:1] == ["received"]][-3:])
    check("a message whose key is not the node's at that address is not delivered, and is not sent (18.1.2)",
          sent[1:2] == [("failed", "Not delivered.")] and any("message " in l and "handshake_failed" in l for l in d["log"].splitlines())
          and not any(l[:1] == ["received"] and b"Wrong key".hex() in l for l in log),
          (sent[1:2], [l for l in d["log"].splitlines() if "message " in l][-4:]))
    check("a dead address is not delivered, and a short key is refused before sending", sent[2:3] == [("failed", "Not delivered.")]
          and sent[3:4] and sent[3][0] == "invalid", sent[2:])

    d = v.flow([(1, "go=tempus://192.0.2.9/home")], 3)
    check("an address on no added network gives the notice", "No network you have added" in tab(d)["notice"], tab(d)["notice"])


if __name__ == "__main__":
    sys.exit(main())
