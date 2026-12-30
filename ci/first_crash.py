import re, sys
pkg, out = sys.argv[1], sys.argv[2]
pat = re.compile(r"^\S+ \S+\s+(\d+)\s+\d+ (\w) ([^:]+?)\s*: (.*)$")
blocks = []; cur = None; events = []
for raw in open(f"{out}/logcat_tail.txt", errors="replace"):
    m = pat.match(raw.rstrip("\n"))
    if not m: continue
    pid, lvl, tag, msg = m.groups()
    if tag == "AndroidRuntime" and lvl == "E":
        if msg.startswith("FATAL EXCEPTION"): cur = [msg]; blocks.append(cur)
        elif cur is not None: cur.append(msg)
    elif tag in ("am_anr", "am_crash") and pkg in msg: events.append(f"{tag}: {msg}"[:250])
    elif tag == "ActivityManager" and msg.startswith("ANR in " + pkg): events.append(msg[:250])
own = [b for b in blocks if any(x.startswith("Process: " + pkg) for x in b)]
other = sorted({next((x for x in b if x.startswith("Process:")), "?").split(",")[0] for b in blocks if b not in own})
inst = open(f"{out}/install.tsv").read()
line = next((l for l in inst.splitlines() if l.startswith(pkg + "\t")), "")
pid = open(f"{out}/pid.txt").read().strip() if __import__("os").path.exists(f"{out}/pid.txt") else ""
root = ""
if own:
    b = own[0]; c = [x for x in b if x.startswith("Caused by")]
    root = c[-1] if c else next((x for x in b[1:] if not x.startswith(("Process:", "\t", " ", "at "))), b[0])
with open(f"{out}/result.md", "w") as f:
    f.write(f"| {pkg} | {'ok' if 'Success' in line else 'FAIL '+line[-120:]} | {'ok pid '+pid if pid else 'no process at 5s'} | {len(own)} | {root[:220]} |\n\n")
    f.write("Install (all apps):\n```\n" + inst + "```\n")
    if other: f.write("Other crashed processes: " + ", ".join(other) + "\n")
    if events: f.write("Events:\n" + "\n".join(dict.fromkeys(events)) + "\n")
    if own: f.write("\nFirst crash stack:\n```\n" + "\n".join(own[0][:40]) + "\n```\n")
    f.write("\nSteps:\n```\n" + open(f"{out}/steps.txt").read()[-1500:] + "```\n")
