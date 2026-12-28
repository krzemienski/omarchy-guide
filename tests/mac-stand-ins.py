#!/usr/bin/env python3
"""Stand-ins for Apple's `defaults` and `plutil`, as far as this repository uses them, for tests on Linux.
Usage: mac-stand-ins.py defaults|plutil ARGUMENTS. The settings are real property lists under $HOME/Library/Preferences."""
import base64, json, os, plistlib, sys

name, args = sys.argv[1], sys.argv[2:]


def load(path):
    try:
        with open(path, "rb") as f:
            return plistlib.load(f)
    except FileNotFoundError:
        return {}


def path_of(domain):
    if domain in ("-g", "-globalDomain"):
        domain = "NSGlobalDomain"
    return domain + ".plist" if domain.startswith("/") else os.path.join(os.environ["HOME"], "Library/Preferences", domain + ".plist")


def save(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        plistlib.dump(data, f)


def absent(domain, key):
    # word for word as macOS 27 says it
    sys.exit(f"Error: Could not find key '{key}' in domain '{domain}'." if data else f"Error: Domain '{domain}' not found.")


def typed(flag, value):
    kind = flag.lstrip("-")
    if kind == "data":
        return bytes.fromhex(value)
    if kind.startswith("int"):
        return int(value)
    if kind.startswith("bool"):
        return value.lower() in ("yes", "true", "1")
    return {"float": float, "string": str}[kind](value)


KINDS = [(bool, "boolean"), (int, "integer"), (float, "float"), (str, "string"), (dict, "dictionary"), (list, "array"), (bytes, "data")]
kind_of = lambda v: next(n for t, n in KINDS if isinstance(v, t))

if name == "defaults":
    host = args[0] == "-currentHost"
    if host:
        args = args[1:]
    what, domain, *rest = args
    file = path_of("ByHost/" + domain if host else domain)
    data = load(file)
    if what in ("read", "read-type"):
        if rest[0] not in data:
            absent(domain, rest[0])
        value = data[rest[0]]
        print("Type is " + kind_of(value) if what == "read-type" else int(value) if isinstance(value, bool) else value)
    elif what == "write":
        data[rest[0]] = typed(rest[1], rest[2]) if len(rest) > 2 else rest[1]
        save(file, data)
    elif what == "delete":
        if rest[0] not in data:
            absent(domain, rest[0])
        del data[rest[0]]
        save(file, data)
    elif what == "export":
        sys.stdout.buffer.write(plistlib.dumps(data))
    elif what == "import":
        save(file, plistlib.loads(sys.stdin.buffer.read()))
elif name == "plutil":
    what = args[0]
    file = args[-1]
    data = plistlib.loads(sys.stdin.buffer.read()) if file == "-" else load(file)
    if what == "-lint":
        plistlib.loads(open(file, "rb").read())
        sys.exit(0)
    *parents, last = args[1].split(".")
    at = data
    for key in parents:
        at = at[key] if key in at else sys.exit("no value at that key path")
    if what == "-extract":
        if args[2] == "raw" and last in at:
            print(base64.b64encode(at[last]).decode() if isinstance(at[last], bytes) else at[last])
            sys.exit(0)
        if last not in at or args[2] == "json" and not isinstance(at[last], (dict, list)):
            sys.exit("no value at that key path")
        out = json.dumps(at[last]) if args[2] == "json" else plistlib.dumps(at[last]).decode()
        target = args[args.index("-o") + 1]
        print(out) if target == "-" else open(target, "w").write(out)
    elif what == "-replace":
        at[last] = json.loads(args[3])
        save(file, data)
    elif what == "-remove":
        del at[last]
        save(file, data)
else:
    sys.exit(f"no stand-in for {name}")
