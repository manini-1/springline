#!/usr/bin/env python3
"""Makes the first minute ready to try: build/first-minute-test/ with a copy of the app that has a name, an id, a
data folder and agents of its own, all of them made up.

    scripts/first_minute.py [APP] [--home FOLDER]    APP is build/next/Springline.app without it
    With --home only the made-up home folder is written, for a check that brings its own app.

`Springline Test.app` goes on where it stopped, and `Start Over.app` forgets everything first. Neither can reach the
real Springline or a real agent: HOME, PATH, the data folder and the port are the test's own. Whoever switches
on "Open when I log in" there has it switched off again by `Start Over.app`, and by making a new test app.
"""
import collections, datetime, json, os, pathlib, plistlib, random, shutil, sqlite3, subprocess, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
from sample_tokens import replies

PORT = 4788
ID = "fun.springline.app.first"
# How much else is in the agents' files beside the replies, so that reading them takes a while, as with real ones.
PADDING = int(os.environ.get("SPRINGLINE_PADDING", 60_000))
TIMES = int(os.environ.get("SPRINGLINE_TIMES", 6))
NOW = int(time.time())


def iso(t):
    return datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")


def script(home, name, text):
    path = home / "bin" / name
    path.write_text("#!/bin/sh\n" + text)
    path.chmod(0o755)


def programs(home):
    """The agents' programs, which answer like the real ones, a moment later."""
    (home / "bin").mkdir()
    script(home, "codex", """now=$(date +%s)
while read -r line; do case "$line" in *rateLimits/read*) sleep 2
echo '{"id":2,"result":{"rateLimits":{"limitId":"codex","planType":"plus","primary":{"usedPercent":36,"windowDurationMins":300,"resetsAt":'$((now + 7800))'},"secondary":{"usedPercent":19,"windowDurationMins":10080,"resetsAt":'$((now + 432000))'}}}}' ;; esac; done
""")
    script(home, "claude", """at() { date -u -r $(($(date +%s) + $1)) +%Y-%m-%dT%H:%M:%SZ; }
while read -r line; do case "$line" in *get_usage*) sleep 1
echo '{"type":"control_response","response":{"subtype":"success","request_id":"2","response":{"subscription_type":"max","rate_limits":{"five_hour":{"utilization":62,"resets_at":"'$(at 6000)'"},"seven_day":{"utilization":29,"resets_at":"'$(at 345600)'"}}}}}' ;; esac; done
""")
    script(home, "agy", """[ "$1" = --version ] && { echo 1.6.4; exit; }
at() { date -u -r $(($(date +%s) + $1)) +%Y-%m-%dT%H:%M:%SZ; }
sleep 1
echo '{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","buckets":[{"id":"gemini-weekly","window":"weekly","remaining_fraction":0.58,"reset_time":"'$(at 300000)'"},{"id":"gemini-5h","window":"5h","remaining_fraction":0.83,"reset_time":"'$(at 9000)'"}]}]}}}'
""")


def fill(dice, n):
    """Text of no meaning that packs as badly as real text does."""
    words = ("lorem", "ipsum", "dolor", "sit", "amet", "elit", "sed", "tempor", "magna", "aliqua")
    line = " ".join(dice.choice(words) for _ in range(400))
    return (line * (n // len(line) + 1))[:n]


def claude_file(home, session, rows, dice):
    project = rows[0][3] or "notes"
    folder = home / f".claude/projects/-Users-ada-work-{project}"
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f"made-up-{session}.jsonl"
    with open(path, "w") as out:
        for i, (at, _, _, _, model, (fresh, write, output, read)) in enumerate(rows):
            out.write(json.dumps({"type": "user", "timestamp": iso(at), "message": {"content": fill(dice, PADDING)}}) + "\n")
            for k in range(TIMES):
                part = [n // TIMES for n in (fresh, write, output, read)]
                rid = f"{session}-{i}-{k}"
                out.write(json.dumps({"type": "assistant", "timestamp": iso(at + k), "sessionId": f"s{session}", "cwd": f"/Users/ada/work/{project}", "requestId": "req_" + rid, "message": {
                    "id": "msg_" + rid, "model": model.lower().replace(" ", "-") + "-5", "role": "assistant", "content": [{"type": "text", "text": fill(dice, 300)}],
                    "usage": {"input_tokens": part[0], "cache_creation_input_tokens": part[1], "output_tokens": part[2], "cache_read_input_tokens": part[3]}}}) + "\n")
    os.utime(path, (rows[-1][0] + TIMES, rows[-1][0] + TIMES))


def codex_file(home, session, rows, dice):
    day = datetime.datetime.fromtimestamp(rows[0][0])
    folder = home / f".codex/sessions/{day:%Y/%m/%d}"
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f"rollout-made-up-{session}.jsonl"
    with open(path, "w") as out:
        out.write(json.dumps({"timestamp": iso(rows[0][0]), "type": "session_meta", "payload": {"id": f"t{session}", "cwd": f"/Users/ada/work/{rows[0][3] or 'notes'}"}}) + "\n")
        for i, (at, _, _, _, _, (fresh, write, output, read)) in enumerate(rows):
            out.write(json.dumps({"timestamp": iso(at), "type": "response_item", "payload": {"text": fill(dice, PADDING)}}) + "\n")
            for k in range(TIMES):
                # Springline knows a Codex reply by its figures, so no two of a session are the same.
                whole = (fresh + write + read) // TIMES + i * TIMES + k
                out.write(json.dumps({"timestamp": iso(at + k), "type": "token_usage_record", "payload": {"thread_id": f"t{session}", "response_id": f"r{session}-{i}-{k}", "model": "gpt-6",
                    "usage": {"input_tokens": whole, "cached_input_tokens": read // TIMES, "cache_write_input_tokens": 0, "output_tokens": output // TIMES, "reasoning_output_tokens": 0}}}) + "\n")
    os.utime(path, (rows[-1][0] + TIMES, rows[-1][0] + TIMES))


def opencode(home, rows):
    folder = home / ".local/share/opencode"
    folder.mkdir(parents=True)
    db = sqlite3.connect(folder / "opencode.db")
    db.execute("CREATE TABLE session_v2 (id TEXT PRIMARY KEY, directory TEXT, project_id TEXT)")
    db.execute("CREATE TABLE project (id TEXT PRIMARY KEY, worktree TEXT)")
    db.execute("CREATE TABLE session_message (id TEXT PRIMARY KEY, session_id TEXT, type TEXT, time_created INTEGER, data TEXT)")
    for i, (at, session, _, project, _, (fresh, write, output, read)) in enumerate(rows):
        db.execute("INSERT OR IGNORE INTO session_v2 VALUES (?,?,NULL)", (f"o{session}", f"/Users/ada/work/{project or 'notes'}"))
        data = {"model": {"id": "kimi-k3"}, "time": {"completed": at * 1000}, "finish": "stop", "tokens": {
            "input": fresh, "output": output, "reasoning": 0, "cache": {"read": read, "write": write}}}
        db.execute("INSERT INTO session_message VALUES (?,?,'assistant',?,?)", (f"m{i}", f"o{session}", at * 1000, json.dumps(data)))
    db.commit()
    db.close()


def antigravity(home, by_session):
    if len(sys.argv) < 2:
        sys.argv.append("-")  # made_up.py wants a server's name, which isn't needed here
    from made_up import conversation
    for session, rows in by_session.items():
        path = home / f".gemini/antigravity/conversations/made-up-{session}.db"
        conversation(path, [(f"g{session}-{i}", at, fresh + write, output, read) for i, (at, *_, (fresh, write, output, read)) in enumerate(rows)])
        os.utime(path, (rows[-1][0], rows[-1][0]))


def make_home(home):
    dice = random.Random(23)
    programs(home)
    by_agent = collections.defaultdict(lambda: collections.defaultdict(list))
    for row in replies(NOW, False, False):
        by_agent[row[2]][row[1]].append(row)
    for session, rows in by_agent["claude"].items():
        claude_file(home, session, rows, dice)
    for session, rows in by_agent["codex"].items():
        codex_file(home, session, rows, dice)
    opencode(home, sorted(row for rows in by_agent["go"].values() for row in rows))
    antigravity(home, by_agent["agy"])


# Sets what the copy needs before Blood starts, whichever way it is opened. `FRESH` forgets the last time.
STARTER = """#import <ServiceManagement/ServiceManagement.h>
#include <mach-o/dyld.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <libgen.h>
#include <limits.h>
int main(int argc, char **argv) {
    char own[PATH_MAX], real[PATH_MAX], base[PATH_MAX], text[PATH_MAX * 2]; uint32_t size = sizeof own;
    if (_NSGetExecutablePath(own, &size) || !realpath(own, real)) return 1;
    strcpy(base, real);
    for (int i = 0; i < 4; i++) { char *up = dirname(base); memmove(base, up, strlen(up) + 1); }
#ifdef FRESH
    // The copy that is still open, and its server, would only write everything down again.
    snprintf(text, sizeof text, "/usr/bin/pkill -f '^%s/Springline Test.app/'; sleep 1", base); system(text);
    // Only the app itself can take back that it opens at login.
    snprintf(text, sizeof text, "'%s/Springline Test.app/Contents/MacOS/start' --forget", base); system(text);
    const char *gone[] = {"springline.db", "springline.db-wal", "springline.db-shm", "server.log"};
    for (int i = 0; i < 4; i++) { snprintf(text, sizeof text, "%s/made-up/data/%s", base, gone[i]); unlink(text); }
    snprintf(text, sizeof text, "%s/Springline Test.app", base);
    execl("/usr/bin/open", "open", text, (char *)0);
    return 1;
#endif
    snprintf(text, sizeof text, "%s/made-up/home", base); setenv("HOME", text, 1);
    snprintf(text, sizeof text, "%s/made-up/home/bin:/usr/bin:/bin", base); setenv("PATH", text, 1);
    snprintf(text, sizeof text, "%s/made-up/data", base); setenv("SPRINGLINE_HOME", text, 1);
    setenv("SPRINGLINE_PORT", "PORT", 1); setenv("USER", "ada", 1);
    if (argc > 1 && !strcmp(argv[1], "--forget")) @autoreleasepool {
        SMAppService *own = SMAppService.mainAppService;
        BOOL was = own.status == SMAppServiceStatusEnabled || own.status == SMAppServiceStatusRequiresApproval;
        NSError *error;
        if (was && ![own unregisterAndReturnError:&error]) { NSLog(@"it still opens at login: %@", error); return 1; }
        [NSUserDefaults.standardUserDefaults removePersistentDomainForName:NSBundle.mainBundle.bundleIdentifier];
        printf("opens at login: %s before, %s now\\n", was ? "yes" : "no", own.status == SMAppServiceStatusEnabled ? "yes" : "no");
        return 0;
    }
    snprintf(text, sizeof text, "%s/springline-app", dirname(real));
    argv[0] = text;
    execv(text, argv);
    return 1;
}
"""


def bundle(folder, name, id, source, fresh):
    app = folder / f"{name}.app"
    if fresh:
        (app / "Contents/MacOS").mkdir(parents=True)
        info = {"CFBundlePackageType": "APPL", "LSUIElement": True, "CFBundleIconFile": "Springline", "LSMinimumSystemVersion": "15.0"}
        (app / "Contents/Resources").mkdir()
        shutil.copy(source / "Contents/Resources/Springline.icns", app / "Contents/Resources/")
    else:
        shutil.copytree(source, app, symlinks=True)
        info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    info |= {"CFBundleIdentifier": id, "CFBundleName": name, "CFBundleDisplayName": name, "CFBundleExecutable": "start"}
    (app / "Contents/Info.plist").write_bytes(plistlib.dumps(info))
    code = folder / "start.m"
    code.write_text(STARTER.replace('"PORT"', f'"{PORT}"'))
    subprocess.run(["clang", "-O1", "-Wall", "-fobjc-arc", "-framework", "Foundation", "-framework", "ServiceManagement", *(["-DFRESH"] if fresh else []), "-Wno-unused", str(code), "-o", str(app / "Contents/MacOS/start")], check=True)
    code.unlink()
    for part in (*(p for p in (app / "Contents/MacOS").iterdir()), app):
        subprocess.run(["codesign", "--force", "--sign", "-", str(part)], check=True, capture_output=True)


def main():
    rest = sys.argv[1:]
    if "--home" in rest:
        home = pathlib.Path(rest[rest.index("--home") + 1])
        make_home(home)
        return
    source = pathlib.Path(rest[0] if rest else ROOT / "build/next/Springline.app").resolve()
    folder = ROOT / "build/first-minute-test"
    if subprocess.run(["pgrep", "-f", f"^{folder}/"], capture_output=True).returncode == 0:
        sys.exit("The test app is open. Quit it first.")
    old = folder / "Springline Test.app/Contents/MacOS/start"
    if old.exists() and b"--forget" in old.read_bytes():
        subprocess.run([old, "--forget"], check=True)
    shutil.rmtree(folder, ignore_errors=True)
    (folder / "made-up/home").mkdir(parents=True)
    (folder / "made-up/data").mkdir()
    make_home(folder / "made-up/home")
    bundle(folder, "Springline Test", ID, source, False)
    bundle(folder, "Start Over", ID + ".again", source, True)
    print(folder)


if __name__ == "__main__":
    main()
