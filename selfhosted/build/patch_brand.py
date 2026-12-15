#!/usr/bin/env python3
"""Self-hosted v009: show the panel as XC_DM. Display-only, so nothing breaks:
  - the server-name fallback ('XC_VM' when Settings -> Server Name is empty)
    and the default Server Name of a new install become 'XC_DM';
  - footers and login pages read "XC_DM · based on XC_VM by Vateron Media ·
    AGPL-3.0"; the attribution notice itself (AdminHelpers::getAttribution)
    and its AttributionGuard are untouched, as AGPL-3.0 §7(b) requires;
  - Settings -> Info no longer lists Licence / HWID / Activation key rows.
Unchanged on purpose: /home/xc_vm, the xc_vm user, the XcVm PHP namespace,
window.XC_VM in JavaScript, config keys, the database, LicenseGate.
Logo PNGs are replaced separately by make_logo.py."""
import re, sys, pathlib
R = pathlib.Path(sys.argv[1]) / 'src'
n = 0

def sub(path, old, new, count=1):
    global n
    p = R / path
    s = p.read_text()
    if s.count(old) != count:
        sys.exit(f"MISMATCH {path}: {old[:60]!r} x{s.count(old)} (want {count})")
    p.write_text(s.replace(old, new))
    n += count

# 1. Server-name fallbacks (display text only), across all PHP.
fb = re.compile(r"\?: 'XC_VM( Web Player)?'")
for p in R.rglob('*.php'):
    s = p.read_text(errors='surrogateescape')
    t, k = fb.subn(lambda m: "?: 'XC_DM" + (m.group(1) or '') + "'", s)
    if k:
        p.write_text(t, errors='surrogateescape'); n += k
sub('Public/Views/player_v2/index.php', "'Watch now on XC_VM Web Player.'", "'Watch now on XC_DM Web Player.'")

# 2. Default Server Name for new installs (settings row id 1 only).
sub('bin/install/database.sql', "(1, 'XC_VM', 'Europe/London',", "(1, 'XC_DM', 'Europe/London',")

# 3. Credit line: product name in front of the unchanged attribution.
sub('Core/Util/AdminHelpers.php',
    "return self::getAttribution() . \" &nbsp;&middot;&nbsp; &copy;",
    "return 'XC_DM &middot; based on XC_VM by ' . self::getAttribution() . \" &nbsp;&middot;&nbsp; &copy;")
sub('Public/Views/admin/login.php',
    "&copy; <?= $rYears ?> <?= AdminHelpers::getAttribution() ?>",
    "&copy; <?= $rYears ?> XC_DM &middot; based on XC_VM by <?= AdminHelpers::getAttribution() ?>")
sub('Public/Views/reseller/login.php',
    "&copy; <?= $rYears ?> <?= \\XcVm\\Core\\Util\\AdminHelpers::getAttribution() ?>",
    "&copy; <?= $rYears ?> XC_DM &middot; based on XC_VM by <?= \\XcVm\\Core\\Util\\AdminHelpers::getAttribution() ?>")

# 4. Settings -> Info: drop the licence rows (no licence is used).
p = R / 'Public/Views/admin/settings.php'
s = p.read_text()
rows = [l for l in s.splitlines(True) if re.match(r"\s*\['(Licence|HWID|Activation key)', \$License\[", l)]
if len(rows) != 3:
    sys.exit("MISMATCH settings.php licence rows")
for l in rows:
    s = s.replace(l, '', 1)
p.write_text(s); n += 3

print(f"ALL OK ({n} edits)")
