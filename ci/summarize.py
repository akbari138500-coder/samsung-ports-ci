import os, re, sys, glob, collections
out = sys.argv[1]
inst = {}
if os.path.exists(f"{out}/install.tsv"):
    for l in open(f"{out}/install.tsv"):
        p = l.rstrip("\n").split("\t"); inst[p[0]] = p
launch = {}
if os.path.exists(f"{out}/launch.tsv"):
    for l in open(f"{out}/launch.tsv"):
        p = l.rstrip("\n").split("\t"); launch[p[0]] = p
pat = re.compile(r"^\S+ \S+\s+(\d+)\s+(\d+) (\w) ([^:]+?)\s*: (.*)$")
crashes = collections.OrderedDict()  # key (pkg, rootline) -> (phase, lines)
anrs = collections.defaultdict(list)
for lf in sorted(glob.glob(f"{out}/logs/*.txt")):
    phase = os.path.basename(lf)[:-4]
    if phase.startswith(("start_", "monkey_")): continue
    blocks = {}; cur = None
    for raw in open(lf, errors="replace"):
        m = pat.match(raw.rstrip("\n"))
        if not m: continue
        pid, tid, lvl, tag, msg = m.groups()
        if tag == "AndroidRuntime" and lvl == "E":
            if msg.startswith("FATAL EXCEPTION"):
                cur = [msg]; blocks.setdefault(pid, []).append(cur)
            elif pid in blocks: blocks[pid][-1].append(msg)
        elif tag == "DEBUG" and lvl == "F" and ("pid:" in msg or "signal" in msg or "Abort message" in msg or msg.strip().startswith("#0")):
            blocks.setdefault("native" + pid, [["NATIVE CRASH"]])[-1].append(msg)
        elif tag in ("am_anr", "am_crash"):
            anrs[phase].append(f"{tag}: {msg}")
        elif tag == "ActivityManager" and msg.startswith("ANR in"):
            anrs[phase].append(msg)
    for bl in blocks.values():
        for b in bl:
            proc = next((x.split("Process: ")[1].split(",")[0] for x in b if x.startswith("Process: ")), None)
            if proc is None:
                proc = next((re.search(r">>> (\S+)", x).group(1) for x in b if ">>>" in x), "?")
            causes = [x for x in b if x.startswith("Caused by")]
            exc = next((x for x in b[1:] if not x.startswith(("Process:", "\t", " ", "at "))), b[0])
            root = causes[-1] if causes else exc
            key = (proc.split(":")[0], re.sub(r"@[0-9a-f]+|\{[0-9a-f]+ |\b\d{3,}\b", "#", root)[:200])
            if key not in crashes: crashes[key] = (phase, b[:40], 1)
            else: crashes[key] = (crashes[key][0], crashes[key][1], crashes[key][2] + 1)
pkgs = list(inst) or list(launch)
with open(f"{out}/results.md", "w") as f:
    f.write("# Emulator crash-check (API 35 google_apis x86_64)\n\n")
    if os.path.exists(f"{out}/abilist.txt"): f.write("ABIs: " + open(f"{out}/abilist.txt").read().strip() + "\n\n")
    f.write("| package | install | launch | crashes (root cause) |\n|---|---|---|---|\n")
    for p in pkgs:
        i = inst.get(p, ["", "", "?"]); ok = "Success" in i[-1]
        la = launch.get(p, [p, "", ""]); pidok = "pid=" in la[-1] and la[-1] != "pid="
        cs = [(k, v) for k, v in crashes.items() if k[0] == p]
        own = "; ".join(f"`{k[1][:140]}` x{v[2]} [{v[0]}]" for k, v in cs) or "none"
        f.write(f"| {p} | {'ok' if ok else 'FAIL: '+i[-1][:120]} | {'ok (pid alive at 5s)' if pidok else 'NO process at 5s'} | {own} |\n")
    other = [(k, v) for k, v in crashes.items() if k[0] not in pkgs]
    if other:
        f.write("\nOther processes crashed:\n" + "".join(f"- {k[0]}: `{k[1][:160]}` x{v[2]} [{v[0]}]\n" for k, v in other))
    f.write("\n## ANR / am_crash events\n")
    for ph, l in anrs.items():
        for x in dict.fromkeys(l): f.write(f"- [{ph}] {x[:250]}\n")
    f.write("\n## Unique stacks (first 40 lines)\n")
    for k, (ph, b, n) in crashes.items():
        f.write(f"\n### {k[0]} [{ph}] x{n}\n```\n" + "\n".join(b) + "\n```\n")
print(open(f"{out}/results.md").read()[:3000])
