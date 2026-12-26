---
name: sandbox-vm
description: Run a risky or root-needing script in a throwaway Linux VM instead of on this machine. Use when testing a script, installer, runbook block, systemd unit or package change that calls sudo, changes the system or comes from an untrusted source, and when the sudo-guard hook refused a command. Not for normal repository tests that need no root.
---

# Sandbox VM

A fresh Ubuntu VM where you are user `agent` with passwordless `sudo`. Nothing of the host is inside: no files, keys
or tokens. Break anything you like; it is deleted afterwards.

## One script

```sh
sandbox-vm run ./try.sh
sandbox-vm run --with ./src --with ./fixture.json ./try.sh arg1
```

`--with` copies a file or directory into the VM's home first. The exit code is the script's own, and the VM is deleted
when the script ends. Prefer this form.

## Several steps

```sh
id=$(sandbox-vm start)
sandbox-vm put "$id" ./src
sandbox-vm exec "$id" 'cd src && sudo ./install.sh'
sandbox-vm get "$id" result.log ./result.log
sandbox-vm stop "$id"
```

Stop it as soon as you are done. Leftovers end with the session, or after two hours.

## Rules

- **Network is off.** If the work truly needs it, add `--net "<reason>"`; the reason is logged. With `--net` the VM
  reaches the local network too, so never combine it with untrusted code unless the owner agreed. It cannot reach services on this machine's
  `127.0.0.1`.
- **Never copy in secrets**: keys, tokens, `.env` files, browser or cloud profiles. Check a directory before `--with`.
- **At most three VMs** run on the host, for all sessions together. When it says the limit is reached or memory is
  short, wait; never use `--force` on a VM of another session (`sandbox-vm list` shows whose it is).
- `sandbox-vm exec` reads standard input: inside a `while read` loop, add `</dev/null`.
- Installed already: git, jq, curl, build-essential, python3 with venv and pip, zsh, shellcheck. Anything else needs
  `--net`, or copy it in.
- The first use on a host builds the base image, which downloads about 800 MB.
- A pass in the VM shows that the script works on a clean Ubuntu, not that it is right for a particular host.

Needs Linux on x86_64 with KVM, qemu 10.1 or later and passt. Elsewhere it says so and stops: use another disposable machine, or ask the owner.
