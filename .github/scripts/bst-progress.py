#!/usr/bin/env python3
"""Run bst and print one line per element instead of its whole output.

    bst-progress.py COMMAND...   run COMMAND (bst ...), print what happens

bst's own output (every pull attempt, every sub-step) goes to
$RUNNER_TEMP/bst-output.log, which build.yml uploads with the run. What is
printed instead:

    building fdms/kernel/linux-cachyos.bst
    built    fdms/kernel/linux-cachyos.bst in 00:41:07
    cached   gnome-build-meta.bst:gnomeos/usr/layer.bst (downloaded)
    FAILED   fdms/desktop.bst (with bst's error lines)

Every 5 minutes it prints the runner's memory and disk, and what is building
and for how long (if the runner dies, the last of these lines show why). On
failure, the last lines of bst's output follow. The elements built go to
the job summary with their times. Needs bst's message format from build.yml:
[%{wallclock}][%{elapsed}][%{key}][%{element}] %{action} %{message}
"""
import os
import re
import subprocess
import sys
import threading
import time
from collections import deque

TEMP = os.environ.get("RUNNER_TEMP", "/tmp")
OUTPUT = os.path.join(TEMP, "bst-output.log")

ANSI = re.compile(r"\x1b\[[0-9;]*m")
LINE = re.compile(
    r"^\[[^\]]*\]\[(?P<elapsed>[^\]]*)\]\[[^\]]*\]"
    r"\[\s*(?P<task>[\w-]+):(?P<element>[^\]]+?)\s*\] (?P<action>[A-Z]+)\s+(?P<message>.*)$"
)


# memory, swap and free disk, as "== 01:35 mem used 9000M avail 6000M swap 0M | / 20G /mnt 50G"
RESOURCES = r'''
echo "== $(date -u +%H:%M) $(free -m | awk '/Mem/{print "mem used "$3"M avail "$7"M"} /Swap/{print "swap "$3"M"}' | xargs)" \
  "| $(df -h --output=target,avail / /mnt 2>/dev/null | tail -n +2 | xargs)"
'''


def heartbeat(stop, building, lock, interval=300):
    while not stop.wait(interval):
        subprocess.run(["bash", "-c", RESOURCES])
        t = time.monotonic()
        with lock:
            items = list(building.items())
        if items:
            current = [f"{el} ({int((t - start) // 60)} min)" for el, start in items]
            print("building now: " + ", ".join(current))
        sys.stdout.flush()


def summary(built, failed):
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    if not path or not (built or failed):
        return
    with open(path, "a") as f:
        f.write("| Element | Build time |\n|---|---|\n")
        for element, elapsed in built:
            f.write(f"| `{element}` | {elapsed} |\n")
        for element in failed:
            f.write(f"| `{element}` | **failed** |\n")
        f.write("\n")


def run(cmd):
    building = {}
    lock = threading.Lock()
    built, failed, downloaded = [], [], 0
    last = deque(maxlen=80)
    in_failure = False
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    stop = threading.Event()
    threading.Thread(target=heartbeat, args=(stop, building, lock), daemon=True).start()
    with open(OUTPUT, "a", encoding="utf-8", errors="replace") as out:
        for raw in proc.stdout:
            line = ANSI.sub("", raw.decode("utf-8", "replace")).rstrip("\n")
            out.write(line + "\n")
            last.append(line)
            m = LINE.match(line)
            if not m:
                # bst's details of a failure come on the lines after it
                if in_failure and line.strip():
                    print(line, flush=True)
                continue
            in_failure = False
            task, element, action, message = m["task"], m["element"], m["action"], m["message"]
            # an element's task starts and ends with its log file's name
            whole_task = message.endswith(".log")
            if task == "build" and whole_task:
                if action == "START":
                    with lock:
                        building[element] = time.monotonic()
                    print(f"building {element}", flush=True)
                elif action == "SUCCESS":
                    with lock:
                        building.pop(element, None)
                    built.append((element, m["elapsed"]))
                    print(f"built    {element} in {m['elapsed']}", flush=True)
            elif task == "pull" and whole_task and action == "SUCCESS":
                downloaded += 1
                print(f"cached   {element} (downloaded)", flush=True)
            if action == "FAILURE":
                if task == "build" and element not in failed:
                    with lock:
                        building.pop(element, None)
                    failed.append(element)
                print(f"FAILED   {element}: {message}" if task != "main" else f"FAILED   {message}", flush=True)
                in_failure = True
    status = proc.wait()
    stop.set()
    print(f"{len(built)} built, {downloaded} downloaded, {len(failed)} failed")
    summary(built, failed)
    if status != 0:
        print(f"::group::Last lines of bst's output (all of it: {OUTPUT}, uploaded with the run)")
        print("\n".join(last))
        print("::endgroup::")
    return status


if __name__ == "__main__":
    if len(sys.argv) > 1:
        sys.exit(run(sys.argv[1:]))
    sys.exit(__doc__)
