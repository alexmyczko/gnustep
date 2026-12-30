#!/usr/bin/python3 -I
"""mock-greetd - a stand-in for greetd(1) to develop and test greeters.

Speaks the greetd IPC protocol (greetd-ipc(7)) on a UNIX socket, with a
few fixed test accounts instead of PAM. It never starts anything: every
start_session request is printed as one JSON line ("STARTED {...}") and,
with --once, the mock exits after it.

Accounts:
  alice  password "secret"
  bob    password "hunter2", then an info message, then a visible
         one-time code "123456"
  carol  no password at all (success right after create_session)
  dave   password "pw", start_session fails ("error")
  any other name: password prompt, always auth_error

Usage:  mock-greetd.py SOCKET [--once] [--log FILE]
        GREETD_SOCK=SOCKET Login.app/Login
"""
import json, os, socket, struct, sys

USERS = {
    "alice": [("secret", "Password:", "secret")],
    "bob":   [("secret", "Password:", "hunter2"),
              ("info", "Two-factor authentication required", None),
              ("visible", "Verification code:", "123456")],
    "carol": [],
    "dave":  [("secret", "Password:", "pw")],
}

def send(conn, obj):
    data = json.dumps(obj).encode()
    conn.sendall(struct.pack("=I", len(data)) + data)

def recv(conn):
    hdr = b""
    while len(hdr) < 4:
        chunk = conn.recv(4 - len(hdr))
        if not chunk:
            return None
        hdr += chunk
    (n,) = struct.unpack("=I", hdr)
    data = b""
    while len(data) < n:
        chunk = conn.recv(n - len(data))
        if not chunk:
            return None
        data += chunk
    return json.loads(data)

def log(f, *a):
    print(*a, file=f, flush=True)

def serve(conn, out, once):
    user, steps, ok = None, [], True
    while True:
        req = recv(conn)
        if req is None:
            log(out, "DISCONNECT")
            return False
        t = req.get("type")
        shown = dict(req)
        if "response" in shown and shown["response"] is not None:
            shown["response"] = "<%d chars>" % len(shown["response"])
        log(out, "REQ", json.dumps(shown, sort_keys=True))
        if t == "create_session":
            if user is not None:
                send(conn, {"type": "error", "error_type": "error",
                            "description": "a session is already being configured"})
                continue
            user = req.get("username", "")
            steps = list(USERS.get(user, [("secret", "Password:", None)]))
            ok = True
        elif t == "post_auth_message_response":
            if user is None or not steps:
                send(conn, {"type": "error", "error_type": "error",
                            "description": "no message to answer"})
                continue
            kind, _, want = steps.pop(0)
            if kind in ("secret", "visible") and req.get("response") != want:
                ok = False
            if kind in ("info", "error") and req.get("response") is not None:
                ok = False
            if want is None and kind in ("secret", "visible"):
                ok = False
            if not ok:
                send(conn, {"type": "error", "error_type": "auth_error",
                            "description": "pam_authenticate: AUTH_ERR"})
                continue
        elif t == "cancel_session":
            user, steps = None, []
            send(conn, {"type": "success"})
            continue
        elif t == "start_session":
            if user is None or steps or not ok:
                send(conn, {"type": "error", "error_type": "error",
                            "description": "session not authenticated"})
                continue
            if user == "dave":
                send(conn, {"type": "error", "error_type": "error",
                            "description": "could not start session: no such file"})
                continue
            log(out, "STARTED", json.dumps({"user": user, "cmd": req.get("cmd"),
                                            "env": req.get("env")}, sort_keys=True))
            send(conn, {"type": "success"})
            if once:
                return True
            user = None
            continue
        else:
            send(conn, {"type": "error", "error_type": "error",
                        "description": "unknown request"})
            continue
        # next step of the conversation
        if steps:
            kind, msg, _ = steps[0]
            send(conn, {"type": "auth_message", "auth_message_type": kind,
                        "auth_message": msg})
        else:
            send(conn, {"type": "success"})

def main():
    args = sys.argv[1:]
    if not args:
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    path = args[0]
    once = "--once" in args
    out = sys.stdout
    if "--log" in args:
        out = open(args[args.index("--log") + 1], "a")
    if os.path.exists(path):
        os.unlink(path)
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    srv.bind(path)
    os.chmod(path, 0o600)
    srv.listen(1)
    log(out, "LISTENING", path)
    while True:
        conn, _ = srv.accept()
        log(out, "CONNECT")
        with conn:
            if serve(conn, out, once):
                break
    os.unlink(path)

if __name__ == "__main__":
    main()
