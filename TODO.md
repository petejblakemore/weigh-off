# The Weigh Off — TODO / pick-up notes

_Last touched: 2026-08-19. Status: **LIVE and working.** Paused deliberately, not blocked._

If you're returning to this cold, read `SERVERS.md` first — it has the full inventory,
the deploy command, and the hard-won gotchas. This file is just "what's left to do."

---

## Current state (so you trust it before touching anything)

- **Live** at `https://weigh-off.uk` — HTTPS via Cloudflare Tunnel (`cloudflared` on the box).
  No port forwarding; the EE Smart Hub blocks inbound, so the tunnel is the only way in. Don't fight the router.
- **App:** Python stdlib server, `/opt/weigh-off-server`, runs as `weighoff`, systemd unit `weigh-off.service`, listens `127.0.0.1:8770`.
- **Data:** `weighoff.db` (SQLite), gitignored. Passphrase in the systemd unit (the only auth).
- **Backups:** nightly 03:30 via `weigh-off-backup.timer` → local `/opt/weigh-off-server/backups/`, verified + gzipped, keeps 30. **Green.**
- **Deploy:** `sudo -u weighoff git -C /opt/weigh-off-server pull && sudo systemctl restart weigh-off`
  (ALWAYS as `weighoff` — never plain `git`/`nano` as `pete`, it breaks ownership.)
- Repo: `github.com/petejblakemore/weigh-off` (public). Users logged in; first real weigh-in was Fri 2026-08-21.

---

## TODO — in rough priority order

### 1. Off-box NAS backup (the one real loose end)
Local backups work; the NAS copy is best-effort and currently **fails on permissions** (logs a
warning, doesn't break the backup). To finish it — do this calmly, NOT before a launch, and
**test CMMS afterward** since it shares the mount:
- The CIFS mount `/mnt/puffin-cmms-backups` is hard-locked `gid=pete` in `/etc/fstab`, so `weighoff` can't write.
- Fix: `sudo groupadd backup; sudo usermod -aG backup pete; sudo usermod -aG backup weighoff`
- Edit fstab line: `gid=pete` → `gid=backup`, add `file_mode=0664,dir_mode=0775`
- `sudo umount /mnt/puffin-cmms-backups && sudo mount -a`
- Test: run BOTH `weigh-off-backup` and CMMS `backup.sh`; confirm both land on the NAS.
- Then re-add the NAS-pruning line to `backup.sh` (kept 90 days on NAS in the CMMS version).

### 2. Housekeeping (quick, whenever)
- `sudo systemctl disable --now caddy` — Caddy is fully retired (tunnel replaced it); formally stop it.
- Tidy stray `/opt/weigh-off-server/.ssh/` (leftover known_hosts from the SSH attempt; harmless, untracked).
- Prune the pile of test-run `.gz` backups in `/opt/weigh-off-server/backups/` (retention will do it anyway at 30).

### 3. Product ideas (only if the group wants them)
- **Per-person logins** — currently one shared passphrase, so anyone can edit anyone's weigh-in.
  Fine for trusting friends; revisit if it gets competitive or someone edits the wrong row.
- **Meal history log** — record who cooked each quarter (beyond the current Hall of Fame badge).
- **Rebalance the score** if the 50/50 weight/waist blend feels off in practice (waist % tends to swing larger).
- **Tune gold-star thresholds** (currently 0.3–1.5 kg/fortnight) if it feels too easy/hard once real data lands.
- **Nudge/reminder** to log a weigh-in (email or a simple in-app prompt) — only if people forget.

### 4. Watch-fors once real data accumulates
- First weigh-in per person sets their baseline — no FX/ranking until their 2nd entry. (Expected, tell users.)
- Plausibility guard rejects BMI <10 or >70 — if a legit entry ever trips it, widen the bounds.
- Check the mobile layout on whatever phones the friends actually use; the pass was untested on real devices.

### 5. Stand up a local/dev instance (so prod stays clean)
On 2026-08-19 prod got polluted with test entries because a `127.0.0.1` mapping made
`weigh-off.uk` feel like localhost — was testing against the LIVE board without realising.
Had to wipe prod (`DELETE FROM entries; people; history;`) before launch. Avoid a repeat:
- Run a throwaway local copy for any poking about, e.g. on the Mac or the box:
  `WEIGHOFF_DB=/tmp/weighoff-test.db WEIGHOFF_PORT=8771 WEIGHOFF_PASSPHRASE=test python3 server.py`
  → hit `http://127.0.0.1:8771`, completely separate DB, never touches prod.
- Never point testing at prod's `:8770` / `weigh-off.uk`.
- Optional: make prod visually obvious (banner/title) so "wait, is this live?" can't happen.

---

## Do NOT repeat these (they each cost real time on 2026-08-19)
- Don't try port forwarding on this line — EE hub blocks all inbound, no workaround. Tunnel only.
- Don't run git / edit files as `pete` in `/opt/weigh-off-server` — ownership is `weighoff`. Use `sudo -u weighoff`.
- Don't use the SSH remote — `weighoff` has no key. Remote is HTTPS; repo is public so no auth needed.
- Don't `sudo nano` scripts (saves as root, breaks ownership). Use `sudo -u weighoff nano`.
- Don't hammer Caddy/ACME while debugging — Let's Encrypt rate-limits 5 failures/hour. (Moot now, but the habit matters.)
- Don't touch `blakemore.me.uk` DNS — it's live email + blog. `weigh-off.uk` is the separate domain for this.
