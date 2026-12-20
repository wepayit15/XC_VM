

# =====================================================================
#  Self-hosted additions
# =====================================================================

INSTALL_HOME = "/home/xc_vm"
PAYLOAD_DIR = os.path.dirname(os.path.realpath(__file__))


def has_systemd():
    return os.path.isdir("/run/systemd/system")


def svc(action, name):
    """Start/stop/restart/enable a service with systemd, or SysV init when systemd is absent."""
    if has_systemd():
        return run_command(f"systemctl {action} {name}")
    if action == "enable":
        return run_command(f"update-rc.d {name} defaults >/dev/null 2>&1 || true")
    if action == "is-active":
        return run_command(f"service {name} status >/dev/null 2>&1", capture_output=True)
    if name == "mariadb" and action in ("stop", "restart"):
        # The SysV script stops MariaDB through mysqladmin and debian.cnf, which no longer
        # logs in once root has a password: stop it by its pid file instead.
        run_command("service mariadb stop >/dev/null 2>&1; "
                    "if [ -s /run/mysqld/mysqld.pid ]; then kill $(cat /run/mysqld/mysqld.pid) 2>/dev/null; fi; "
                    "for i in $(seq 1 60); do pgrep -x mariadbd >/dev/null || break; sleep 1; done")
        if action == "stop":
            return 0, None, None
        return run_command("service mariadb start")
    return run_command(f"service {name} {action}")


def getIP():
    """Primary IPv4 address of this host, without contacting any external host."""
    ret, out, _ = run_command("hostname -I 2>/dev/null", capture_output=True)
    if ret == 0 and out:
        for ip in out.split():
            if "." in ip and not ip.startswith("127."):
                return ip
    ret, out, _ = run_command(
        "ip -4 route get 192.0.2.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i==\"src\") print $(i+1)}'",
        capture_output=True,
    )
    if ret == 0 and out.strip():
        return out.strip()
    return "127.0.0.1"


def read_list(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return [l.strip() for l in f if l.strip() and not l.startswith("#")]


def apt_install(packages, label):
    if not packages:
        return
    printc(f"Installing {label} ({len(packages)})", col.OKBLUE)
    ret, _, _ = run_command(
        "DEBIAN_FRONTEND=noninteractive apt-get -yq install " + " ".join(packages),
        capture_output=True,
    )
    if ret != 0:
        printc("Batch install failed, retrying one by one...", col.WARNING)
        failed = []
        for pkg in packages:
            r, _, _ = run_command(
                f"DEBIAN_FRONTEND=noninteractive apt-get -yq install {pkg}", capture_output=True
            )
            if r != 0:
                failed.append(pkg)
        if failed:
            printc("Could not install: " + " ".join(failed), col.WARNING)
        return failed
    return []


def generate_tls_certificate(server_ip):
    """Per-install self-signed certificate (upstream ships one shared key for every install)."""
    conf = f"{INSTALL_HOME}/bin/nginx/conf"
    run_command(
        f'openssl req -x509 -nodes -newkey rsa:2048 -days 3650 -sha256 '
        f'-keyout {conf}/server.key -out {conf}/server.crt '
        f'-subj "/CN={server_ip}" -addext "subjectAltName=IP:{server_ip}" >/dev/null 2>&1'
    )
    run_command(f"chmod 0600 {conf}/server.key")


def build_lb_package():
    """Build bin/install/loadbalancer.tar.gz from this installation (replaces the GitHub download)."""
    install_dir = f"{INSTALL_HOME}/bin/install"
    manifest = f"{install_dir}/lb/manifest.txt"
    if not os.path.exists(manifest):
        printc("LB manifest missing, skipping LB package", col.WARNING)
        return False
    tmp = "/tmp/xc_vm_lb_build"
    shutil.rmtree(tmp, ignore_errors=True)
    os.makedirs(tmp)
    for rel in read_list(manifest):
        src = os.path.join(INSTALL_HOME, rel)
        dst = os.path.join(tmp, rel)
        if rel.endswith("/"):
            os.makedirs(dst, exist_ok=True)
        elif os.path.isfile(src):
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copy2(src, dst)
    for name, rel in (("nginx.conf", "bin/nginx/conf/nginx.conf"), ("live.conf", "bin/nginx_rtmp/conf/live.conf")):
        src = f"{install_dir}/lb/{name}"
        if os.path.exists(src):
            os.makedirs(os.path.dirname(os.path.join(tmp, rel)), exist_ok=True)
            shutil.copy2(src, os.path.join(tmp, rel))
    out = f"{install_dir}/loadbalancer.tar.gz"
    run_command(f'tar -czf "{out}" -C "{tmp}" .')
    shutil.rmtree(tmp, ignore_errors=True)
    printc("Load balancer package built", col.OKGREEN)
    return True


def install_bundled_modules():
    """Install the modules shipped in bin/install/modules/ the way the panel's
    Modules page does (an upload_install job run by console.php module:job).
    A failure is reported and leaves the panel itself untouched."""
    mdir = f"{INSTALL_HOME}/bin/install/modules"
    cache = f"{INSTALL_HOME}/tmp/cache"
    if not os.path.isdir(mdir):
        return
    time.sleep(5)
    for name in sorted(os.listdir(mdir)):
        if not name.endswith(".tar.gz"):
            continue
        printc(f"Installing module {name}", col.OKBLUE)
        try:
            os.makedirs(cache, exist_ok=True)
            target = f"{cache}/module_upload_{os.urandom(8).hex()}"
            shutil.copyfile(f"{mdir}/{name}", target)
            job = '{"id":"%s","action":"upload_install","target":"%s","status":"queued","message":"","pid":0,"started":%d,"finished":0}' % (os.urandom(8).hex(), target, int(time.time()))
            with open(f"{cache}/module_job.json", "w") as f:
                f.write(job)
            run_command(f"chown xc_vm:xc_vm {target} {cache}/module_job.json")
            out = subprocess.run(["runuser", "-u", "xc_vm", "--", f"{INSTALL_HOME}/bin/php/bin/php", f"{INSTALL_HOME}/console.php", "module:job"],
                                 capture_output=True, text=True, timeout=300)
            msg = ((out.stdout or "") + (out.stderr or "")).strip().splitlines()[-1:] or ["no output"]
            printc(f"  {msg[0]}", col.OKGREEN if out.returncode == 0 else col.WARNING)
        except Exception as e:
            printc(f"  module {name} not installed: {e}", col.WARNING)


def parse_args():
    p = argparse.ArgumentParser(description="XC_VM 2.7.4 self-hosted installer (Ubuntu 24.04)")
    p.add_argument("--yes", action="store_true", help="non-interactive, accept defaults")
    p.add_argument("--root-password", default="", help="MariaDB root password (default: generated)")
    p.add_argument("--http-port", default="", help="HTTP port (default 80)")
    p.add_argument("--https-port", default="", help="HTTPS port (default 443)")
    p.add_argument("--sysctl", choices=["yes", "no"], default="", help="overwrite /etc/sysctl.conf")
    p.add_argument("--force", action="store_true", help="install on an OS other than Ubuntu 24.04")
    return p.parse_args()


def ask(prompt, default, args):
    if args.yes or not sys.stdin.isatty():
        return default
    v = input(prompt).strip()
    return v if v else default


if __name__ == "__main__":
    args = parse_args()
    printc("XC_DM Self-Hosted Installer (based on XC_VM) " + BUILD_LABEL, col.OKGREEN, 2)
    check_root()

    # ---- OS check -----------------------------------------------------
    os_id, os_ver = "", ""
    with open("/etc/os-release") as f:
        for line in f:
            if line.startswith("ID="):
                os_id = line.split("=", 1)[1].strip().strip('"')
            elif line.startswith("VERSION_ID="):
                os_ver = line.split("=", 1)[1].strip().strip('"')
    printc(f"Detected: {os_id} {os_ver}", col.OKGREEN)
    if not (os_id == "ubuntu" and os_ver == "24.04") and not args.force:
        printc("This build supports Ubuntu 24.04 only (use --force to override)", col.FAIL)
        sys.exit(1)

    archive_path = os.path.join(PAYLOAD_DIR, "xc_vm.tar.gz")
    if not os.path.exists(archive_path):
        printc("xc_vm.tar.gz missing from installer payload", col.FAIL)
        sys.exit(1)

    # ---- Questions ------------------------------------------------------
    rUsername = generate_random_password(32)
    rPassword = generate_random_password(32)
    rDatabase = "xc_vm"

    root_password = args.root_password or ask(
        "MariaDB root password (Enter = generate): ", "", args
    )
    if not root_password or (set("'\"`$;") & set(root_password)):
        if root_password:
            printc("Password contains unsafe characters, generating one", col.WARNING)
        root_password = generate_root_password()
        printc(f"Generated root password: {root_password}", col.OKGREEN)

    if os.path.exists(f"{INSTALL_HOME}/console.php"):
        if ask("XC_VM already installed. Overwrite? (Y/N): ", "Y", args).upper() != "Y":
            sys.exit(1)

    http_port = args.http_port or ask("HTTP port (default 80): ", "80", args)
    https_port = args.https_port or ask("HTTPS port (default 443): ", "443", args)
    for p in (http_port, https_port):
        if not (p.isdigit() and 1 <= int(p) <= 65535):
            printc(f"Invalid port: {p}", col.FAIL)
            sys.exit(1)
    sysctl_answer = args.sysctl or (
        "yes" if ask("Overwrite /etc/sysctl.conf with tuned values? (Y/N, default Y): ", "Y", args).upper() == "Y" else "no"
    )

    # ---- System packages (Ubuntu repositories only) ----------------------
    printc("Preparing System", col.OKBLUE)
    for rFile in ("/var/lib/dpkg/lock-frontend", "/var/cache/apt/archives/lock", "/var/lib/dpkg/lock", "/var/lib/apt/lists/lock"):
        if os.path.exists(rFile):
            try:
                os.remove(rFile)
            except Exception:
                pass
    run_command("apt-get update -y")
    run_command("systemctl stop apache2 nginx 2>/dev/null; systemctl disable apache2 nginx 2>/dev/null; true")
    run_command("DEBIAN_FRONTEND=noninteractive apt-get remove -y mysql-server >/dev/null 2>&1 || true")

    runtime = read_list(os.path.join(PAYLOAD_DIR, "runtime_packages.txt"))
    db_pkgs = [p for p in UBUNTU24_PACKAGES if p.startswith("mariadb-")]
    other = [p for p in UBUNTU24_PACKAGES if p not in db_pkgs]
    apt_install(sorted(set(other + runtime + ["openssl", "cron", "python3"])), "system packages")
    if apt_install(db_pkgs, "MariaDB"):
        printc("CRITICAL: MariaDB could not be installed", col.FAIL)
        sys.exit(1)
    svc("enable", "mariadb")
    svc("start", "cron")
    fix_ssh2_library_issue()

    # ---- User + files -----------------------------------------------------
    printc("Creating/verifying xc_vm user", col.OKBLUE)
    if run_command("getent passwd xc_vm", capture_output=True)[0] != 0:
        run_command("adduser --system --shell /bin/false --no-create-home --home /nonexistent --group --disabled-login xc_vm")
    os.makedirs(INSTALL_HOME, exist_ok=True)

    printc("Installing XC_DM files", col.OKBLUE)
    with tarfile.open(archive_path, "r:gz") as tar:
        tar.extractall(path=INSTALL_HOME + "/", members=list(_safe_tar_members(tar, INSTALL_HOME + "/")))
    if not os.path.exists(f"{INSTALL_HOME}/console.php"):
        printc("Extraction failed", col.FAIL)
        sys.exit(1)

    printc("Installing bundled PHP / nginx binaries", col.OKBLUE)
    bin_archive = f"{INSTALL_HOME}/bin/install/binaries_ubuntu_24.tar.gz"
    with tarfile.open(bin_archive, "r:gz") as tar:
        tar.extractall(path=f"{INSTALL_HOME}/bin/", members=list(_safe_tar_members(tar, f"{INSTALL_HOME}/bin/")))
    for exe in ("bin/php/bin/php", "bin/php/sbin/php-fpm", "bin/nginx/sbin/nginx", "bin/nginx_rtmp/sbin/nginx_rtmp"):
        run_command(f"chmod 0755 {INSTALL_HOME}/{exe}")
    ret, out, err = run_command(f"{INSTALL_HOME}/bin/php/bin/php -v", capture_output=True)
    if ret != 0:
        printc("Bundled PHP does not run: " + (err or "").strip()[:200], col.FAIL)
        sys.exit(1)
    build_lb_package()

    # ---- MariaDB ---------------------------------------------------------
    printc("Configuring MariaDB", col.OKBLUE)
    secure_mariadb_installation(root_password)
    total_ram_mb = get_system_ram_mb()
    with io.open("/etc/mysql/mariadb.conf.d/50-server.cnf", "w", encoding="utf-8") as f:
        f.write(generate_mysql_config(total_ram_mb))
        # v017: MariaDB caps every login's idle time itself, so a web request
        # (an LB's play request above all) need not spend a round trip to MAIN
        # on SET SESSION (Database::serverAppliesTimeouts()).
        f.write("\n[mysqld]\ninit_connect = 'SET SESSION wait_timeout=60, interactive_timeout=60'\n")
    svc("restart", "mariadb")
    time.sleep(5)

    mdb = f'mariadb -u root -p"{root_password}"'
    run_command(f'{mdb} -e "CREATE DATABASE IF NOT EXISTS xc_vm; CREATE DATABASE IF NOT EXISTS xc_vm_migrate;"')
    run_command(f'{mdb} xc_vm < "{INSTALL_HOME}/bin/install/database.sql"')
    for host in ("localhost", "127.0.0.1"):
        for sql in (
            f"CREATE USER IF NOT EXISTS '{rUsername}'@'{host}' IDENTIFIED BY '{rPassword}';",
            f"GRANT ALL PRIVILEGES ON xc_vm.* TO '{rUsername}'@'{host}';",
            f"GRANT ALL PRIVILEGES ON xc_vm_migrate.* TO '{rUsername}'@'{host}';",
            f"GRANT ALL PRIVILEGES ON mysql.* TO '{rUsername}'@'{host}';",
            f"GRANT GRANT OPTION ON xc_vm.* TO '{rUsername}'@'{host}';",
        ):
            run_command(f'{mdb} -e "{sql}"')
    run_command(f'{mdb} -e "FLUSH PRIVILEGES;"')
    ret, out, _ = run_command(f'{mdb} -N -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=\'xc_vm\';"', capture_output=True)
    tables = (out or "").strip()
    if not tables.isdigit() or int(tables) < 85:
        printc(f"Database import failed (tables: {tables or 'none'})", col.FAIL)
        printc("Check: mariadb -u root -p -e 'SELECT 1'  and  /var/log/mysql/error.log", col.FAIL)
        sys.exit(1)
    printc(f"Database tables: {tables}", col.OKGREEN)

    os.makedirs(os.path.dirname(rConfigPath), exist_ok=True)
    write_secret(rConfigPath, rConfig % (rUsername, rPassword))
    # Per-install key material for stream tokens / encrypted URLs (never rotated).
    rOpensslExtraPath = f"{INSTALL_HOME}/config/openssl_extra"
    if not os.path.exists(rOpensslExtraPath):
        write_secret(rOpensslExtraPath, generate_random_password(40))

    # ---- System configuration -------------------------------------------
    printc("Configuring System", col.OKBLUE)
    with open("/etc/fstab") as f:
        fstab = f.read()
    run_command(f"mkdir -p {INSTALL_HOME}/content/streams {INSTALL_HOME}/tmp")
    if f"{INSTALL_HOME}/" not in fstab:
        with io.open("/etc/fstab", "a", encoding="utf-8") as f:
            f.write(
                f"\ntmpfs {INSTALL_HOME}/content/streams tmpfs defaults,noatime,nosuid,nodev,noexec,mode=1777,size=90% 0 0"
                f"\ntmpfs {INSTALL_HOME}/tmp tmpfs defaults,noatime,nosuid,nodev,noexec,mode=1777,size=6G 0 0\n"
            )
    run_command("mount -a >/dev/null 2>&1 || true")
    if os.path.exists("/etc/sudoers.d/xc_vm"):
        os.remove("/etc/sudoers.d/xc_vm")

    os.makedirs(f"{INSTALL_HOME}/bin/nginx/conf/ports", exist_ok=True)
    with open(f"{INSTALL_HOME}/bin/nginx/conf/ports/http.conf", "w") as f:
        f.write(f"listen {http_port};")
    with open(f"{INSTALL_HOME}/bin/nginx/conf/ports/https.conf", "w") as f:
        f.write(f"listen {https_port} ssl;")
    # rtmp on_play/on_publish callbacks must hit the chosen HTTP port
    with open(f"{INSTALL_HOME}/bin/nginx_rtmp/conf/live.conf", "w") as f:
        f.write(
            f"on_play http://127.0.0.1:{http_port}/stream/rtmp; on_publish http://127.0.0.1:{http_port}/stream/rtmp; "
            f"on_play_done http://127.0.0.1:{http_port}/stream/rtmp;"
        )
    run_command(
        f"{mdb} -e \"UPDATE xc_vm.servers SET http_broadcast_port={int(http_port)}, https_broadcast_port={int(https_port)} WHERE id=1;\""
    )

    if sysctl_answer == "yes":
        run_command("modprobe ip_conntrack 2>/dev/null || true")
        with io.open("/etc/sysctl.conf", "w", encoding="utf-8") as f:
            f.write(rSysCtl)
        run_command("sysctl -p >/dev/null 2>&1 || true")
        open(f"{INSTALL_HOME}/config/sysctl.on", "w").close()
    elif os.path.exists(f"{INSTALL_HOME}/config/sysctl.on"):
        os.remove(f"{INSTALL_HOME}/config/sysctl.on")

    for conf in ("/etc/systemd/system.conf", "/etc/systemd/user.conf"):
        if os.path.exists(conf) and "DefaultLimitNOFILE=655350" not in open(conf).read():
            with open(conf, "a") as f:
                f.write("\nDefaultLimitNOFILE=655350\n")

    if has_systemd():
        with io.open("/etc/systemd/system/xc_vm.service", "w", encoding="utf-8") as f:
            f.write(rSystemd)
        run_command("systemctl daemon-reload")
        run_command("systemctl enable xc_vm")

    # XC_DM v045: unattended upgrades must not restart xc_vm (needrestart override),
    # and updated libraries are picked up by a weekly quiet-hour restart.
    hm = f"{INSTALL_HOME}/bin/install/host_maintenance.sh"
    if os.path.exists(hm):
        run_command(f"sh {hm} {INSTALL_HOME}/bin/install 1 >/dev/null 2>&1 || true")

    server_ip = getIP()
    generate_tls_certificate(server_ip)

    # Per-install Redis/KeyDB password (upstream ships one fixed password for every install).
    # `console.php status` copies it into settings.redis_password.
    redis_conf = f"{INSTALL_HOME}/bin/redis/redis.conf"
    if os.path.exists(redis_conf):
        redis_pw = generate_random_password(64)
        with open(redis_conf) as f:
            lines = f.read().split("\n")
        lines = [f"requirepass {redis_pw}" if l.startswith("requirepass ") else l for l in lines]
        with open(redis_conf, "w") as f:
            f.write("\n".join(lines))
        run_command(f"{mdb} -e \"UPDATE xc_vm.settings SET redis_password='{redis_pw}';\"")
    # The stream-link secret: upstream creates it at admin setup or on the first root
    # cron, and until then stream tokens cannot be signed (playback 404s).
    run_command(f"{mdb} -e \"UPDATE xc_vm.settings SET live_streaming_pass='{generate_random_password(40)}' WHERE live_streaming_pass IS NULL OR live_streaming_pass='';\"")

    # ---- Admin access code -------------------------------------------------
    printc("Generating access code", col.OKBLUE)
    rCodeDir = f"{INSTALL_HOME}/bin/nginx/conf/codes/"
    os.makedirs(rCodeDir, exist_ok=True)
    admin_code = None
    for filename in os.listdir(rCodeDir):
        if filename.endswith(".conf"):
            if filename.split(".")[0] == "setup":
                os.remove(os.path.join(rCodeDir, filename))
            elif "/home/xc_vm/admin" in open(os.path.join(rCodeDir, filename)).read():
                admin_code = filename.split(".")[0]
                break
    if not admin_code:
        admin_code = generate_random_password(8)
        run_command(
            f"{mdb} -e \"USE xc_vm; INSERT INTO access_codes(code, type, enabled, groups) VALUES('{admin_code}', 0, 1, '[1]');\""
        )
        with open(os.path.join(rCodeDir, "template")) as f:
            tpl = f.read()
        with open(os.path.join(rCodeDir, os.pardir, "nginx.conf")) as f:
            limit_zone = "panel" if "zone=panel:" in f.read() else "one"
        tpl = (tpl.replace("#WHITELIST#", "").replace("#TYPE#", "admin").replace("#CODE#", admin_code)
               .replace("#BURST#", "500").replace("#ALIAS#", "Public/Views/admin").replace("#ZONE#", limit_zone))
        with io.open(os.path.join(rCodeDir, f"{admin_code}.conf"), "w", encoding="utf-8") as f:
            f.write(tpl)
    printc(f"Access code: {admin_code}", col.OKGREEN)

    # ---- Permissions, credentials, start --------------------------------------
    printc("Finalizing installation", col.OKBLUE)
    # Module uploads keep a copy here; 2.7.4 never creates it and /home/xc_vm is root's.
    os.makedirs(f"{INSTALL_HOME}/modules_archives", exist_ok=True)
    run_command(f"chown -R xc_vm:xc_vm {INSTALL_HOME}")
    run_command(f"chmod +x {INSTALL_HOME}/service {INSTALL_HOME}/console.php {INSTALL_HOME}/bin/daemons.sh")
    for b in ("bin/nginx/sbin/nginx", "bin/nginx_rtmp/sbin/nginx_rtmp"):
        run_command(f"setcap 'cap_net_bind_service=+ep' {INSTALL_HOME}/{b} 2>/dev/null || true")
    run_command("echo 'net.ipv4.ip_unprivileged_port_start=0' > /etc/sysctl.d/50-allports-nonroot.conf; sysctl --system >/dev/null 2>&1 || true")

    with io.open("/root/credentials.txt", "w", encoding="utf-8") as f:
        f.write(f"MariaDB Root \nUsername: root\nPassword: {root_password}\n\n")
        f.write(f"XC_VM Username: {rUsername}\nXC_VM Password: {rPassword}\nDatabase: {rDatabase}\n")
        f.write(f"Admin Access Code: {admin_code}\nAdmin URL: http://{server_ip}:{http_port}/{admin_code}\n")
    os.chmod("/root/credentials.txt", 0o600)

    printc("Starting XC_DM", col.OKBLUE)
    if has_systemd():
        run_command("systemctl start xc_vm")
    else:
        run_command(f"nohup /bin/bash {INSTALL_HOME}/service start >/var/log/xc_vm.log 2>&1 &")
    time.sleep(10)
    run_command(f"{INSTALL_HOME}/bin/php/bin/php {INSTALL_HOME}/console.php status 1")
    run_command(f"chown -R xc_vm:xc_vm {INSTALL_HOME}/config/")
    run_command(f"{INSTALL_HOME}/bin/php/bin/php {INSTALL_HOME}/console.php startup >/dev/null 2>&1")
    time.sleep(3)
    if has_systemd():
        run_command("systemctl restart xc_vm")

    install_bundled_modules()
    # Bundled ASN catalog into Blocked ASN's (offline: load only, no download).
    run_command(f"runuser -u xc_vm -- {INSTALL_HOME}/bin/php/bin/php {INSTALL_HOME}/console.php cron:maxmind --force >/dev/null 2>&1 || true")

    printc("=" * 60, col.OKGREEN)
    printc("INSTALLATION COMPLETED", col.OKGREEN, 1)
    printc(f"Continue Setup: http://{server_ip}:{http_port}/{admin_code}", col.OKBLUE)
    printc("Credentials: /root/credentials.txt (chmod 600)", col.OKGREEN)
    printc("=" * 60, col.OKGREEN)
