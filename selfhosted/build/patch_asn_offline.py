#!/usr/bin/env python3
"""Self-hosted v011: the Blocked ASN's page was empty. Stock 2.7.4 downloads
blocked_asns.json.gz (an open-data ASN catalog from Vateron-Media/XC_VM_GeoLite)
and loads it into `blocked_asns`; the offline build skipped both steps. The file
is now bundled in bin/maxmind/ and, offline, AsnCatalogSync::run() loads it with
the stock sync() (download skipped). sync() never touches the `blocked` ticks."""
import sys, pathlib
p = pathlib.Path(sys.argv[1]) / 'src/Core/GeoIP/AsnCatalogSync.php'
s = p.read_text()
old = "return ['downloaded' => false, 'upserted' => 0, 'removed' => 0, 'skipped' => 'offline'];"
new = "$rStats = self::sync(); // bundled bin/maxmind/blocked_asns.json.gz, no download\n\t\t\t$rStats['downloaded'] = false;\n\t\t\treturn $rStats;"
if s.count(old) != 1:
    sys.exit("MISMATCH AsnCatalogSync.php")
p.write_text(s.replace(old, new))
print("ALL OK")
