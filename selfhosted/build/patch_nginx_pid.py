#!/usr/bin/env python3
"""Self-hosted: the bundled nginx builds keep their pid file in bin/nginx/ and
bin/nginx_rtmp/, which 2.7.4 hands to root (TreeOwnership::rootOwn) while nginx
runs as xc_vm, so after the first `status` nginx could not start again
("open() nginx.pid failed (13: Permission denied)"). The pid file goes to the
logs directory, which stays xc_vm's."""
import sys
R = sys.argv[1].rstrip('/') + '/'
for f, d in (('src/bin/nginx/conf/nginx.conf', 'nginx'), ('lb_configs/nginx.conf', 'nginx'), ('src/bin/nginx_rtmp/conf/nginx.conf', 'nginx_rtmp')):
    p = R + f
    s = open(p).read()
    old = "worker_rlimit_nofile 300000;\n"
    if s.count(old) != 1 or '\npid ' in s:
        sys.exit("MISMATCH " + f)
    open(p, 'w').write(s.replace(old, old + f"pid /home/xc_vm/bin/{d}/logs/{d}.pid;\n", 1))
    print("ok", f)
print("ALL OK")
