#!/usr/bin/env python3
"""Self-hosted v002: install a load balancer the legacy (pre-cluster) way.

2.7.4 installs a load balancer only on a licensed panel, from GitHub, with the
closed xcvm_core on the node and a config packed by it. The self-hosted build
(XC_VM_OFFLINE) instead ships the node everything from MAIN over SSH:
loadbalancer.tar.gz (built by the installer from bin/install/lb/manifest.txt)
and the bundled PHP/nginx binaries; it writes a plain config.ini (0600) whose
database and Redis are MAIN's, and grants the node's IP on MAIN's MariaDB.
This is the 2.1.1 (AGPL) load-balancer model. Ubuntu 24.04 nodes only.
"""
import sys

R = sys.argv[1].rstrip('/') + '/src/'
T = '\t'


def edit(path, old, new, count=1):
    p = R + path
    s = open(p, encoding='utf-8').read()
    n = s.count(old)
    if n != count:
        sys.exit(f"MISMATCH {path}: expected {count}, found {n}\n---\n{old[:300]}")
    open(p, 'w', encoding='utf-8').write(s.replace(old, new))
    print("ok", path)


F = 'Cli/Commands/ServerInstallCommand.php'

# 1. The type-2 branch: the self-hosted build takes the legacy path.
edit(F,
     T*2 + "} elseif ($rType == 2) {\n" + T*3 + "// Load-balancer nodes are a licensed capability",
     T*2 + "} elseif ($rType == 2 && defined('XC_VM_OFFLINE') && XC_VM_OFFLINE) {\n"
     + T*3 + "// Self-hosted build: the legacy load balancer, installed from MAIN's own\n"
     + T*3 + "// files (installLegacyLb). No cluster API, no xcvm_core, no download.\n"
     + T*3 + "$rLegacyLb = true;\n"
     + T*3 + "foreach (['loadbalancer.tar.gz', 'binaries_ubuntu_24.tar.gz', 'runtime_packages.txt'] as $rNeed) {\n"
     + T*4 + "if (!is_file($rInstallDir . $rNeed)) {\n"
     + T*5 + "$db->query('UPDATE `servers` SET `status` = 4 WHERE `id` = ?;', $rServerID);\n"
     + T*5 + "echo 'MAIN has no ' . $rInstallDir . $rNeed . \" (it is made by the self-hosted installer). Exiting\\n\";\n"
     + T*5 + "return 1;\n"
     + T*4 + "}\n"
     + T*3 + "}\n"
     + T*3 + "LbInstallFlow::writeInstallMetadata($rInstallDir, $rServerID, $rUsername, $rPort);\n"
     + T*2 + "} elseif ($rType == 2) {\n" + T*3 + "// Load-balancer nodes are a licensed capability")

edit(F,
     T*2 + "$rInstallDir = BIN_PATH . 'install/';\n\n" + T*2 + "if ($rType == 1) {\n",
     T*2 + "$rInstallDir = BIN_PATH . 'install/';\n" + T*2 + "$rLegacyLb = false;\n\n" + T*2 + "if ($rType == 1) {\n")

# GitHub is not asked for release data before it is known which path runs.
edit(F,
     T*2 + "$gitRelease = UpdateChannels::mainReleases();\n",
     T*2 + "$gitRelease = (defined('XC_VM_OFFLINE') && XC_VM_OFFLINE) ? null : UpdateChannels::mainReleases();\n")

# 2. Right after OS detection: hand over to the legacy flow.
edit(F,
     T*2 + "echo \"\\nRemote OS: {$rDistID} {$rVersion}\\n\";\n",
     T*2 + "echo \"\\nRemote OS: {$rDistID} {$rVersion}\\n\";\n\n"
     + T*2 + "if ($rLegacyLb) {\n"
     + T*3 + "return $this->installLegacyLb($rConn, $rRunSSH, $rSendFileSSH, $rServers, $rServerID, $rDistID, $rVersion, $rHost, $rHTTPPort, $rHTTPSPort, $rUpdateSysctl, $rSysCtl, $rInstallDir, $db);\n"
     + T*2 + "}\n")

# 3. The flow itself.
METHOD = r'''
	/**
	 * Self-hosted build: a load balancer the 2.1.1 way. Its code is MAIN's
	 * loadbalancer.tar.gz and the bundled PHP/nginx, sent over this SSH
	 * session; its config.ini points the node at MAIN's MariaDB and Redis
	 * (XC_VM::config_export_lb), and MAIN grants the node's IP. MAIN reaches it
	 * on its /api endpoint with live_streaming_pass (InternalApiController).
	 */
	private function installLegacyLb($rConn, callable $rRunSSH, callable $rSendFileSSH, array $rServers, int $rServerID, string $rDistID, string $rVersion, string $rHost, int $rHTTPPort, int $rHTTPSPort, int $rUpdateSysctl, string $rSysCtl, string $rInstallDir, $db): int {
		$rFail = static function (string $rWhy) use ($db, $rServerID): int {
			$db->query('UPDATE `servers` SET `status` = 4 WHERE `id` = ?;', $rServerID);
			echo $rWhy . " Exiting\n";
			return 1;
		};
		if ($rDistID !== 'ubuntu' || explode('.', $rVersion)[0] !== '24') {
			return $rFail("Unsupported system: {$rDistID} {$rVersion}. The self-hosted build installs load balancers on Ubuntu 24.04 only.");
		}
		if (!method_exists('XC_VM', 'config_export_lb')) {
			return $rFail('This panel has no XC_VM::config_export_lb (the self-hosted core class).');
		}
		$rMainHost = (string) $rServers[SERVER_ID]['server_ip'];
		$rConfig = \XC_VM::config_export_lb($rServerID, $rMainHost);
		if ($rConfig === false) {
			return $rFail('Could not build the node configuration from MAIN\'s (' . \XC_VM::last_error() . ').');
		}

		// Packages: Ubuntu's own repositories only.
		$rPackages = array_values(array_unique(array_merge(
			LbInstallFlow::getPackages('ubuntu', '24.04'),
			array_values(array_filter(array_map('trim', file($rInstallDir . 'runtime_packages.txt') ?: []), static fn(string $l): bool => $l !== '' && $l[0] !== '#'))
		)));
		$this->updateSystemAndInstallPackages($rConn, $rRunSSH, $rPackages, 2);

		if (!LbInstallFlow::stashNodeConfig($rConn, $rRunSSH)) {
			return $rFail("Could not preserve the node's configuration before reinstall!");
		}
		$this->prepareInstallRoot($rConn, $rRunSSH, 2);

		// The archive and the binaries, from MAIN, into a private directory.
		$rDir = LbInstallFlow::privateDir($rConn, $rRunSSH);
		if ($rDir === null) {
			return $rFail('Could not create a private directory on the node!');
		}
		foreach (['loadbalancer.tar.gz' => MAIN_HOME, 'binaries_ubuntu_24.tar.gz' => BIN_PATH] as $rFile => $rTarget) {
			echo 'Sending ' . $rFile . "\n";
			$rLocalSum = (string) hash_file('sha256', $rInstallDir . $rFile);
			if (!call_user_func($rSendFileSSH, $rConn, $rInstallDir . $rFile, $rDir . '/' . $rFile, false)) {
				call_user_func($rRunSSH, $rConn, 'sudo rm -rf ' . $rDir);
				return $rFail('Could not send ' . $rFile . ' to the node!');
			}
			$rRemoteSum = trim(explode(' ', trim((string) call_user_func($rRunSSH, $rConn, 'sudo sha256sum ' . $rDir . '/' . $rFile)['output']))[0]);
			if (!hash_equals($rLocalSum, $rRemoteSum)) {
				call_user_func($rRunSSH, $rConn, 'sudo rm -rf ' . $rDir);
				return $rFail($rFile . ' arrived damaged on the node (SHA-256 ' . ($rRemoteSum === '' ? 'none' : $rRemoteSum) . ').');
			}
			echo 'Extracting ' . $rFile . "\n";
			call_user_func($rRunSSH, $rConn, 'sudo mkdir -p ' . $rTarget . ' && sudo tar -xzf ' . $rDir . '/' . $rFile . ' -C ' . $rTarget);
		}
		call_user_func($rRunSSH, $rConn, 'sudo rm -rf ' . $rDir);
		$rCheck = trim((string) call_user_func($rRunSSH, $rConn, 'test -f ' . MAIN_HOME . 'console.php && ' . PHP_BIN . ' -v >/dev/null 2>&1 && echo OK')['output']);
		if ($rCheck !== 'OK') {
			return $rFail('The files did not extract, or the bundled PHP does not run on the node!');
		}
		call_user_func($rRunSSH, $rConn, 'sudo chmod 0755 ' . BIN_PATH . 'ffmpeg_bin/*/* 2>/dev/null; true');
		LbInstallFlow::restoreNodeConfig($rConn, $rRunSSH);

		if (!LbInstallFlow::ensureRamdisks($rConn, $rRunSSH)) {
			return $rFail('Could not add the ramdisk mounts to /etc/fstab on the node.');
		}
		if (!LbInstallFlow::applySysctl($rConn, $rRunSSH, $rSendFileSSH, $rUpdateSysctl, $rSysCtl, $rServerID)) {
			return $rFail('Could not apply the sysctl configuration on the node.');
		}

		// config.ini: written here 0600, sent, and removed at once.
		echo "Writing the node configuration\n";
		call_user_func($rRunSSH, $rConn, 'sudo mkdir -p ' . CONFIG_PATH . ' && sudo rm -f ' . CONFIG_PATH . 'config.enc');
		$rTmp = TMP_PATH . bin2hex(random_bytes(16)) . '_config.ini';
		$rOld = umask(0077);
		file_put_contents($rTmp, $rConfig);
		umask($rOld);
		$rSent = call_user_func($rSendFileSSH, $rConn, $rTmp, CONFIG_PATH . 'config.ini', false);
		@unlink($rTmp);
		unset($rConfig);
		if (!$rSent) {
			return $rFail('Could not upload the node configuration!');
		}
		if (!LbInstallFlow::provisionOpensslExtra($rConn, $rRunSSH, $rSendFileSSH, CONFIG_PATH . 'openssl_extra')) {
			return $rFail('Could not upload OPENSSL_EXTRA!');
		}
		call_user_func($rRunSSH, $rConn, 'sudo chown -R xc_vm:xc_vm ' . CONFIG_PATH . ' && sudo chmod 0600 ' . CONFIG_PATH . 'config.ini');

		$this->installSystemdService($rConn, $rRunSSH, $rSendFileSSH, $rServerID);
		$rServers[$rServerID]['http_broadcast_port'] = $rHTTPPort;
		$rServers[$rServerID]['https_broadcast_port'] = $rHTTPSPort;
		$rServices = LbInstallFlow::configureRuntime($rConn, $rSendFileSSH, $rRunSSH, $rServers, $rServerID, false);
		// The node's listen ports (2.1.1 wrote them here; 2.7.4's cluster flow does it elsewhere).
		call_user_func($rRunSSH, $rConn, LbInstallFlow::sudoWrite('listen ' . $rHTTPPort . ';', MAIN_HOME . 'bin/nginx/conf/ports/http.conf'));
		call_user_func($rRunSSH, $rConn, LbInstallFlow::sudoWrite('listen ' . $rHTTPSPort . ' ssl;', MAIN_HOME . 'bin/nginx/conf/ports/https.conf'));
		call_user_func($rRunSSH, $rConn, LbInstallFlow::sudoWrite('listen ' . (intval($rServers[$rServerID]['rtmp_port'] ?? 0) ?: 8880) . ';', MAIN_HOME . 'bin/nginx_rtmp/conf/port.conf'));
		// MAIN's MariaDB grant for the node's IP (XC_VM::db_grant), before the node starts.
		if (!\XC_VM::db_grant($rHost)) {
			return $rFail('MAIN could not grant ' . $rHost . ' on its database (' . \XC_VM::last_error() . ').');
		}
		echo 'Granted ' . $rHost . " on MAIN's database\n";
		$this->finalizeHostAfterRuntime($rConn, $rRunSSH, $rHost, false);
		LbInstallFlow::runStartup($rConn, $rRunSSH, true);

		// Read back, as xc_vm: the node knows itself as this load balancer and
		// reaches MAIN's database and Redis.
		$rProbe = '<?php $s = XC_VM::config_server(); $d = false; try { $p = XC_VM::db_connect(false); $d = $p !== false && (int) $p->query("SELECT 1")->fetchColumn() === 1; } catch (Throwable $e) {} $r = XC_VM::redis_connect(); echo json_encode(["server_id" => (int) ($s["server_id"] ?? 0), "is_lb" => (int) ($s["is_lb"] ?? 0), "db" => $d, "redis" => $r !== false]), "\n";';
		$rProbeFile = '/tmp/xc_vm_probe_' . bin2hex(random_bytes(8)) . '.php';
		call_user_func($rRunSSH, $rConn, 'echo ' . escapeshellarg(base64_encode($rProbe)) . ' | base64 -d > ' . $rProbeFile . ' && chmod 0644 ' . $rProbeFile);
		$rOut = (string) call_user_func($rRunSSH, $rConn, 'sudo -u xc_vm ' . PHP_BIN . ' ' . $rProbeFile . '; rm -f ' . $rProbeFile)['output'];
		$rLines = array_values(array_filter(explode("\n", trim($rOut))));
		$rDoc = json_decode((string) end($rLines), true);
		if (!is_array($rDoc) || ($rDoc['server_id'] ?? 0) !== $rServerID || ($rDoc['is_lb'] ?? 0) !== 1) {
			return $rFail('The node does not read its configuration as this load balancer (' . trim($rOut) . ').');
		}
		if (empty($rDoc['db']) || empty($rDoc['redis'])) {
			return $rFail('The node cannot reach MAIN\'s ' . (empty($rDoc['db']) ? 'MariaDB (port 3306)' : 'Redis (port 6379)') . ' at ' . $rMainHost . '. Allow the node\'s IP through MAIN\'s firewall, then reinstall.');
		}
		echo "The node reaches MAIN's database and Redis\n";

		$db->query('UPDATE `servers` SET `status` = 1, `http_broadcast_port` = ?, `https_broadcast_port` = ?, `total_services` = ?, `serve_only` = 0 WHERE `id` = ?;', $rHTTPPort, $rHTTPSPort, $rServices, $rServerID);
		@unlink($rInstallDir . $rServerID . '.json');
		echo "Load balancer installed.\n";
		return 0;
	}

	private function updateSystemAndInstallPackages('''

edit(F, "\n\tprivate function updateSystemAndInstallPackages(", METHOD)
print("ALL OK")
