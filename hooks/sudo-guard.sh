#!/bin/sh
# PreToolUse hook (matcher Bash): refuse a visible root command (sudo, su, pkexec, doas, run0) in an agent session.
#
# Off by default. It acts only when ${XDG_CONFIG_HOME:-~/.config}/agent-harness/sudo-guard exists, so each host opts
# in. The file's text, if any, is added to the refusal: use it to name the host's own way to do root work.
#
# It reads the command text, so it is a signpost and not a lock: it cannot see root commands inside a script file or
# another program. It looks at words in command position only: "grep sudo file", a commit message, or a command sent
# to another machine (ssh host "sudo ...") is not refused. It also misses root through a variable, an alias or the
# arguments of a tool it does not know. Fires for subagents too. Fail-open: anything it cannot
# read means silence. Needs jq. Portable: POSIX sh and awk.
set -u
conf="${XDG_CONFIG_HOME:-$HOME/.config}/agent-harness/sudo-guard"
[ -f "$conf" ] || exit 0
command -v jq >/dev/null 2>&1 || exit 0
cmd=$(jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
case $cmd in *sudo* | *su* | *pkexec* | *doas* | *run0*) ;; *) exit 0 ;; esac

# LC_ALL=C: byte-wise substr; in a UTF-8 locale a long command takes many seconds.
found=$(printf '%s\n' "$cmd" | LC_ALL=C awk '
  # heredoc(s, i): i is the first "<" of "<<". Sets HD (delimiter) and HT ("<<-"); returns the last index used.
  function heredoc(s, i,    c, n) {
    n = length(s); i += 2; HT = 0; HD = ""
    if (substr(s, i, 1) == "-") { HT = 1; i++ }
    while (substr(s, i, 1) ~ /[ \t]/) i++
    while (i <= n && substr(s, i, 1) !~ /[ \t\n;&|<>()]/) { c = substr(s, i, 1); if (c !~ /["\047\\]/) HD = HD c; i++ }
    return i - 1
  }
  # body(s, i, delim, tabs): i is the newline before a heredoc body. Sets HB; returns the index of its last newline.
  function body(s, i, delim, tabs,    j, n, line) {
    n = length(s); HB = ""
    while (i < n) {
      j = index(substr(s, i + 1), "\n"); if (!j) j = n - i + 1
      line = substr(s, i + 1, j - 1); i += j
      if (tabs) sub(/^\t+/, "", line)
      if (line == delim) break
      HB = HB line "\n"
    }
    return i > n ? n : i
  }
  # closing(s, i): index of the ")" that closes the "(" at i, quotes and heredocs respected; length(s)+1 when none.
  function closing(s, i,    d, c, q, n, nh, k, D, T) {
    n = length(s); d = 0; q = ""; nh = 0
    for (; i <= n; i++) {
      c = substr(s, i, 1)
      if (q != "") { if (c == "\\" && q == "\"") i++; else if (c == q) q = ""; continue }
      if (c == "\\") i++
      else if (c == "\"" || c == "\047") q = c
      else if (c == "<" && substr(s, i, 3) == "<<<") i += 2
      else if (c == "<" && substr(s, i, 2) == "<<") { i = heredoc(s, i); nh++; D[nh] = HD; T[nh] = HT }
      else if (c == "\n" && nh) { for (k = 1; k <= nh; k++) i = body(s, i, D[k], T[k]); nh = 0 }
      else if (c == "(") d++
      else if (c == ")" && --d == 0) return i
    }
    return n + 1
  }
  # word(): judge a finished word. St[l,*] is the state of nesting level l; Cs[l,Cd[l]] the innermost "case":
  # 1 before "in", 2 in a pattern, 3 in a branch.
  function word(l, w,    b, wr) {
    if (St[l, "skip"]) { St[l, "skip"] = 0; return }
    if (St[l, "test"]) { if (w == "]]") St[l, "test"] = 0; return }
    if (Cd[l] && Cs[l, Cd[l]] == 1) { if (w == "in") Cs[l, Cd[l]] = 2; return }
    if (Cd[l] && Cs[l, Cd[l]] == 2) { if (w == "esac") Cd[l]--; return }
    if (St[l, "dashc"]) { St[l, "dashc"] = 0; scan(w, l + 1); return }
    if (!St[l, "pos"]) {
      if (St[l, "cur"] != "" && !St[l, "noc"]) { # -c counts only among the options of the shell itself
        if (w ~ /^(-[a-zA-Z]*c|--command)$/) St[l, "dashc"] = 1
        else if (w ~ /^([-+][oO]|--rcfile|--init-file)$/) St[l, "skip"] = 1
        else if (w !~ /^[-+]/ && St[l, "cur"] == "shell") St[l, "noc"] = 1
      }
      if (w ~ /^-(exec|execdir|ok|okdir)$/) St[l, "pos"] = 1
      return
    }
    wr = St[l, "pre"]
    if (wr != "") { # after a wrapper: skip its options, their values and its own operands
      if (wr == "command" && w ~ /^-[pvV]*[vV]/) { St[l, "pos"] = 0; St[l, "cur"] = ""; return }
      if (wr == "flock" && w == "-c") { St[l, "dashc"] = 1; return }
      if (index(Val[wr], " " w " ")) { St[l, "skip"] = 1; return }
      if (w ~ /^-/) return
      if (St[l, "ops"] > 0) { St[l, "ops"]--; return }
      if ((wr == "eval" || wr == "watch") && w ~ /[ \t]/) { St[l, "pos"] = 0; scan(w, l + 1); return }
    }
    if (w ~ /^[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?=/) return
    b = w; sub(/^.*\//, "", b)
    if (b ~ /^(sudo|sudoedit|su|pkexec|doas|run0)$/) { hit = b; return }
    if (b == "[[") { St[l, "test"] = 1; return }
    if (b == "case") { Cd[l]++; Cs[l, Cd[l]] = 1; return }
    if (b == "esac") { if (Cd[l]) Cd[l]--; St[l, "pos"] = 0; return }
    if (b ~ /^(then|do|else|elif|if|while|until|!|[{])$/) return
    if (b ~ /^(env|command|exec|builtin|nohup|time|nice|ionice|setsid|stdbuf|timeout|xargs|eval|watch|flock)$/) {
      St[l, "pre"] = b; St[l, "ops"] = (b == "timeout" || b == "flock"); return
    }
    St[l, "pos"] = 0; St[l, "pre"] = ""
    St[l, "cur"] = (b ~ /^(sh|bash|zsh|dash|ksh)$/) ? "shell" : (b == "script" ? "script" : "")
  }
  BEGIN {
    Val["env"] = " -u --unset -C --chdir "; Val["exec"] = " -a "; Val["nice"] = " -n --adjustment "
    Val["time"] = " -f --format -o --output "; Val["ionice"] = " -c --class -n --classdata "
    Val["stdbuf"] = " -i -o -e --input --output --error "; Val["timeout"] = " -s --signal -k --kill-after "
    Val["xargs"] = " -I -n -P -L -d -s -E -a --replace --max-args --max-procs --max-lines --delimiter --arg-file "
    Val["watch"] = " -n --interval "; Val["flock"] = " -w --timeout --wait -E --conflict-exit-code "
  }
  function newcmd(l) { St[l, "pos"] = 1; St[l, "pre"] = ""; St[l, "ops"] = 0; St[l, "noc"] = 0; St[l, "skip"] = 0; St[l, "dashc"] = 0 }
  function scan(s, l,    i, j, n, c, d, w, has, nh, k) {
    if (hit != "" || l > 6) return
    n = length(s); w = ""; has = 0; nh = 0; newcmd(l); St[l, "cur"] = ""; St[l, "test"] = 0; Cd[l] = 0
    for (i = 1; i <= n && hit == ""; i++) {
      c = substr(s, i, 1); d = substr(s, i + 1, 1)
      if (c == "\\") { if (d != "\n") { w = w d; has = 1 } i++; continue }
      if (c == "\047") {
        j = index(substr(s, i + 1), "\047"); if (!j) return
        w = w substr(s, i + 1, j - 1); has = 1; i += j; continue
      }
      if (c == "\"") {
        has = 1
        for (i++; i <= n; i++) {
          c = substr(s, i, 1)
          if (c == "\"") break
          if (c == "\\") { i++; w = w substr(s, i, 1); continue }
          if (c == "$" && substr(s, i + 1, 1) == "(") { j = closing(s, i + 1); scan(substr(s, i + 2, j - i - 2), l + 1); w = w "_"; i = j; continue }
          if (c == "`") { j = index(substr(s, i + 1), "`"); if (!j) return; scan(substr(s, i + 1, j - 1), l + 1); w = w "_"; i += j; continue }
          w = w c
        }
        continue
      }
      if ((c == "$" || c == "<" || c == ">") && d == "(") {
        j = closing(s, i + 1); scan(substr(s, i + 2, j - i - 2), l + 1); w = w "_"; has = 1; i = j; continue
      }
      if (c == "`") {
        j = index(substr(s, i + 1), "`"); if (!j) return
        scan(substr(s, i + 1, j - 1), l + 1); w = w "_"; has = 1; i += j; continue
      }
      if (c == "#" && !has) { while (i < n && substr(s, i + 1, 1) != "\n") i++; continue }
      if (c == "<" && d == "<") {
        if (has) { word(l, w); w = ""; has = 0 }
        if (substr(s, i + 2, 1) == "<") { St[l, "skip"] = 1; i += 2; continue }
        i = heredoc(s, i); nh++; Hd[l, nh] = HD; Hdash[l, nh] = HT; Hsh[l, nh] = (St[l, "cur"] == "shell")
        continue
      }
      if (c == "<" || c == ">" || (c == "&" && d == ">")) {
        if (has && w !~ /^[0-9]+$/) word(l, w)
        w = ""; has = 0
        while (substr(s, i + 1, 1) ~ /[<>&|]/) i++
        St[l, "skip"] = 1; continue
      }
      if (c == "(" && d == "(" && !has && (j = closing(s, i)) <= n && closing(s, i + 1) == j - 1) {
        i = j; continue # arithmetic, "((...))": "<<" in it is a shift. "((a) || b)" is a subshell and is scanned.
      }
      if (c == "(" && has && w ~ /^[A-Za-z_][A-Za-z0-9_]*\+?=$/) { # an array: its words are data
        i = closing(s, i); w = w "_"; continue
      }
      if (c ~ /[ \t\n;&|()]/) {
        if (has) { word(l, w); w = ""; has = 0 }
        if (St[l, "test"]) continue
        k = Cd[l] ? Cs[l, Cd[l]] : 0
        if (k == 2) { if (c == ")") { Cs[l, Cd[l]] = 3; newcmd(l) } }
        else if (k == 3 && c == ";" && d ~ /[;&]/) { Cs[l, Cd[l]] = 2; i++ }
        else if (k != 1 && c ~ /[\n;&|()]/) newcmd(l)
        if (c == "\n" && nh) {
          for (k = 1; k <= nh; k++) { i = body(s, i, Hd[l, k], Hdash[l, k]); if (Hsh[l, k]) scan(HB, l + 1) }
          nh = 0
        }
        continue
      }
      w = w c; has = 1
    }
    if (has && hit == "") word(l, w)
  }
  { all = all $0 "\n" }
  END { scan(all, 1); if (hit != "") print hit }
' 2>/dev/null) || exit 0
[ -n "$found" ] || exit 0

note=$(head -c 1000 "$conf" 2>/dev/null)
msg="Refused by the sudo-guard hook: agent sessions on this host do not run root commands ($found) directly. To test something that needs root, use a throwaway VM: sandbox-vm run SCRIPT (skill sandbox-vm). Do not look for another way to become root; if the work needs root on this host, use the route named below or ask the owner.${note:+ $note}"
jq -n --arg m "$msg" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $m}}'
exit 0
