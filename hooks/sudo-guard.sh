#!/bin/sh
# PreToolUse hook (matcher Bash): refuse a visible root command (sudo, su, pkexec, doas, run0) in an agent session.
#
# Off by default. It acts only when ${XDG_CONFIG_HOME:-~/.config}/agent-harness/sudo-guard exists, so each host opts
# in. The file's text, if any, is added to the refusal: use it to name the host's own way to do root work.
#
# It reads the command text, so it is a signpost and not a lock: it cannot see root commands inside a script file or
# another program. It looks at words in command position only: "grep sudo file", a commit message, or a command sent
# to another machine (ssh host "sudo ...") is not refused. Fires for subagents too. Fail-open: anything it cannot
# read means silence. Needs jq. Portable: POSIX sh and awk.
set -u
conf="${XDG_CONFIG_HOME:-$HOME/.config}/agent-harness/sudo-guard"
[ -f "$conf" ] || exit 0
command -v jq >/dev/null 2>&1 || exit 0
cmd=$(jq -r '.tool_input.command // empty' 2>/dev/null) || exit 0
case $cmd in *sudo* | *su* | *pkexec* | *doas* | *run0*) ;; *) exit 0 ;; esac

found=$(printf '%s\n' "$cmd" | awk '
  # closing(s, i): index of the ")" that closes the "(" at i, quotes respected; length(s)+1 when there is none.
  function closing(s, i,    d, c, q, n) {
    n = length(s); d = 0; q = ""
    for (; i <= n; i++) {
      c = substr(s, i, 1)
      if (q != "") { if (c == "\\" && q == "\"") i++; else if (c == q) q = ""; continue }
      if (c == "\\") i++
      else if (c == "\"" || c == "\047") q = c
      else if (c == "(") d++
      else if (c == ")" && --d == 0) return i
    }
    return n + 1
  }
  # word(): judge a finished word. St[l,*] is the state of nesting level l.
  function word(l, w,    b) {
    if (St[l, "skip"]) { St[l, "skip"] = 0; return }
    if (St[l, "dashc"]) { St[l, "dashc"] = 0; scan(w, l + 1); return }
    if (!St[l, "pos"]) {
      if (St[l, "cur"] == "shell" && w ~ /^-[a-zA-Z]*c$/) St[l, "dashc"] = 1
      if (w ~ /^-(exec|execdir|ok|okdir)$/) St[l, "pos"] = 1
      return
    }
    if (w ~ /^[A-Za-z_][A-Za-z0-9_]*\+?=/) return
    b = w; sub(/^.*\//, "", b)
    if (b ~ /^(sudo|sudoedit|su|pkexec|doas|run0)$/) { hit = b; return }
    if (b ~ /^(env|command|exec|builtin|nohup|time|nice|ionice|setsid|stdbuf|timeout|xargs|eval|then|do|else|elif|if|while|until|!|[{])$/) { St[l, "pre"] = 1; return }
    if (St[l, "pre"] && w ~ /^(-.*|[0-9.]+[smhd]?)$/) return
    St[l, "pos"] = 0; St[l, "pre"] = 0
    St[l, "cur"] = (b ~ /^(sh|bash|zsh|dash|ksh)$/) ? "shell" : ""
  }
  function newcmd(l) { St[l, "pos"] = 1; St[l, "pre"] = 0; St[l, "skip"] = 0; St[l, "dashc"] = 0 }
  function scan(s, l,    i, j, n, c, d, w, has, nh, h, line, body, dash, k) {
    if (hit != "" || l > 6) return
    n = length(s); w = ""; has = 0; nh = 0; newcmd(l); St[l, "cur"] = ""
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
        i += 2; dash = 0
        if (substr(s, i, 1) == "-") { dash = 1; i++ }
        while (substr(s, i, 1) ~ /[ \t]/) i++
        h = ""
        while (i <= n && substr(s, i, 1) !~ /[ \t\n;&|<>()]/) { c = substr(s, i, 1); if (c !~ /["\047\\]/) h = h c; i++ }
        i--; nh++; Hd[l, nh] = h; Hdash[l, nh] = dash; Hsh[l, nh] = (St[l, "cur"] == "shell")
        continue
      }
      if (c == "<" || c == ">" || (c == "&" && d == ">")) {
        if (has && w !~ /^[0-9]+$/) word(l, w)
        w = ""; has = 0
        while (substr(s, i + 1, 1) ~ /[<>&|]/) i++
        St[l, "skip"] = 1; continue
      }
      if (c ~ /[ \t\n;&|()]/) {
        if (has) { word(l, w); w = ""; has = 0 }
        if (c ~ /[\n;&|()]/) newcmd(l)
        if (c == "\n" && nh) {
          for (k = 1; k <= nh; k++) {
            body = ""
            while (i < n) {
              j = index(substr(s, i + 1), "\n"); if (!j) j = n - i + 1
              line = substr(s, i + 1, j - 1); i += j
              if (Hdash[l, k]) sub(/^\t+/, "", line)
              if (line == Hd[l, k]) break
              body = body line "\n"
            }
            if (Hsh[l, k]) scan(body, l + 1)
          }
          nh = 0; if (i > n) i = n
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
