#!/usr/bin/env python3
"""Self-hosted: the dashboard reported xc_fanout as down (red) on every server.
The daemon is not part of the self-hosted build; legacy delivery is the path in
use, so the check shows "off" with that explanation instead of a failure."""
import sys
R = sys.argv[1].rstrip('/') + '/src/'
p = R + 'Public/Controllers/Admin/DashboardController.php'
s = open(p, encoding='utf-8').read()
old = ("\tpublic static function fanoutCheck(bool $enabled, array $servers, int $now, array $bin): array {\n"
       "\t\tif (!$enabled) {\n")
new = ("\tpublic static function fanoutCheck(bool $enabled, array $servers, int $now, array $bin): array {\n"
       "\t\tif (defined('XC_VM_OFFLINE') && XC_VM_OFFLINE) {\n"
       "\t\t\treturn self::check('off', 'tabler-broadcast', 'dashboard_check_fanout', 'Not included in the self-hosted build: streams use legacy TS/HLS delivery.');\n"
       "\t\t}\n"
       "\t\tif (!$enabled) {\n")
if s.count(old) != 1:
    sys.exit("MISMATCH DashboardController fanoutCheck")
open(p, 'w', encoding='utf-8').write(s.replace(old, new))
print("ALL OK")
