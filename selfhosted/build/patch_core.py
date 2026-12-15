#!/usr/bin/env python3
"""Self-hosted v002: open core class, php.ini, resolvers, activation banner, legacy LB /api endpoint."""
import os, shutil, sys
ROOT = sys.argv[1].rstrip('/') + '/'
R = ROOT + 'src/'
T = '\t'

def edit(path, old, new, count=1, base=None):
    p = (base or R) + path
    s = open(p, encoding='utf-8').read()
    n = s.count(old)
    if n != count:
        sys.exit(f"MISMATCH {path}: expected {count}, found {n}\n---\n{old[:300]}")
    open(p, 'w', encoding='utf-8').write(s.replace(old, new))
    print('ok', path)

# 1. Open core class, loaded into every PHP process
os.makedirs(R + 'Core/Compat', exist_ok=True)
shutil.copy2('/home/claude/build/v002/xc_vm_core.php', R + 'Core/Compat/xc_vm_core.php')
print('ok Core/Compat/xc_vm_core.php')

# 2. php.ini: no ionCube, no closed xcvm_core; prepend the open core
edit('bin/php/lib/php.ini',
     "; ionCube Loader — must be the FIRST zend_extension (before OPcache) and is\n"
     "; required at runtime by xcvm_core.so for ioncube_v1 (IonCube-encoded) modules.\n"
     "zend_extension=ioncube_loader_lin_8.3.so\n",
     "; Self-hosted build: no ionCube Loader (no encoded store modules).\n")
edit('bin/php/lib/php.ini',
     "extension=xcvm_core.so\n",
     "; Self-hosted build: the closed xcvm_core extension is replaced by the open PHP\n"
     "; implementation loaded through auto_prepend_file (Core/Compat/xc_vm_core.php).\n")
edit('bin/php/lib/php.ini', "auto_prepend_file =\n", "auto_prepend_file = /home/xc_vm/Core/Compat/xc_vm_core.php\n")

# 3. nginx: local resolver instead of Cloudflare
edit('bin/nginx/conf/nginx.conf', 'resolver 1.1.1.1 1.0.0.1 valid=300s;', 'resolver 127.0.0.53 valid=300s ipv6=off;')
edit('lb_configs/nginx.conf', 'resolver 1.1.1.1 1.0.0.1 valid=300s;', 'resolver 127.0.0.53 valid=300s ipv6=off;', base=ROOT)

# 4. Dashboard: no activation nudge in a build without licensing
edit('Public/Views/admin/dashboard.php',
     "if (!LicenseGate::licensed()):\n    $xmHwid",
     "if (!(defined('XC_VM_OFFLINE') && XC_VM_OFFLINE) && !LicenseGate::licensed()):\n    $xmHwid")

# 5. Front controller: restore the internal (server-to-server) API endpoint
edit('Public/index.php',
     "use XcVm\\Public\\Controllers\\Api\\EpgApiController;\n",
     "use XcVm\\Public\\Controllers\\Api\\EpgApiController;\nuse XcVm\\Public\\Controllers\\Api\\InternalApiController;\n")
edit('Public/index.php',
     T*2 + "'metrics'      => [MetricsController::class,         'web'],\n",
     T*2 + "// Self-hosted build: legacy MAIN -> load balancer control API (password + IP allowlist).\n"
     + T*2 + "'internal'     => [InternalApiController::class,     'web'],\n"
     + T*2 + "'metrics'      => [MetricsController::class,         'web'],\n")
edit('Public/index.php',
     "$rFilename = (in_array($rApiName, ['active_code', 'active_codes'], true) ? 'active_code' : $rApiName);",
     "$rFilename = (in_array($rApiName, ['active_code', 'active_codes'], true) ? 'active_code' : ($rApiName === 'internal' ? 'api' : $rApiName));")

# 6. InternalApiController: HTTP entry point (as in XC_VM 2.1.1)
edit('Public/Controllers/Api/InternalApiController.php',
     "use XcVm\\Core\\Cluster\\ClusterSettings;\n",
     "use XcVm\\Core\\Auth\\BruteforceGuard;\nuse XcVm\\Core\\Cluster\\ClusterSettings;\n")
edit('Public/Controllers/Api/InternalApiController.php',
     "class InternalApiController {\n",
     "class InternalApiController {\n"
     + T + "/** Set on a rejected request, so shutdown() records it for flood protection. */\n"
     + T + "private bool $deny = false;\n\n"
     + T + "/**\n"
     + T + " * Self-hosted build: the legacy HTTP /api a load balancer serves to MAIN.\n"
     + T + " * Authenticated by the panel's live-streaming password and the source IP\n"
     + T + " * (one of the cluster's servers), as in XC_VM 2.1.1.\n"
     + T + " */\n"
     + T + "public function index(): void {\n"
     + T*2 + "set_time_limit(0);\n"
     + T*2 + "$rRequest = RequestManager::getAll();\n"
     + T*2 + "$rSettings = SettingsManager::getAll();\n"
     + T*2 + "$rPass = (string) ($rSettings['live_streaming_pass'] ?? '');\n"
     + T*2 + "if ($rPass === '' || empty($rRequest['password']) || !hash_equals($rPass, (string) $rRequest['password'])) {\n"
     + T*3 + "$this->deny = true;\n"
     + T*3 + "generateError('INVALID_API_PASSWORD');\n"
     + T*2 + "}\n"
     + T*2 + "unset($rRequest['password']);\n"
     + T*2 + "if (!in_array($_SERVER['REMOTE_ADDR'] ?? '', ServerRepository::getAllowedIPs(), true)) {\n"
     + T*3 + "$this->deny = true;\n"
     + T*3 + "generateError('API_IP_NOT_ALLOWED');\n"
     + T*2 + "}\n"
     + T*2 + "$this->dispatch((string) ($rRequest['action'] ?? ''), $rRequest, $rSettings);\n"
     + T + "}\n\n"
     + T + "public function shutdown(): void {\n"
     + T*2 + "global $db;\n"
     + T*2 + "if ($this->deny) {\n"
     + T*3 + "BruteforceGuard::checkFlood();\n"
     + T*2 + "}\n"
     + T*2 + "if (is_object($db)) {\n"
     + T*3 + "$db->close_mysql();\n"
     + T*2 + "}\n"
     + T + "}\n\n")

# 7. Load balancer nginx: route /api to the internal API
LB_API = (
    "        # Self-hosted build: legacy MAIN -> LB control API (password + IP allowlist in PHP).\n"
    "        location ~ ^/api(?:\\.php)?$ {\n"
    "            fastcgi_index index.php;\n"
    "            fastcgi_pass php;\n"
    "            include fastcgi_params;\n"
    "            fastcgi_buffering on;\n"
    "            fastcgi_buffers 128 32k;\n"
    "            fastcgi_buffer_size 32k;\n"
    "            fastcgi_max_temp_file_size 0;\n"
    "            fastcgi_keep_conn on;\n"
    "            fastcgi_read_timeout 300s;\n"
    "            fastcgi_param SCRIPT_FILENAME /home/xc_vm/Public/index.php;\n"
    "            fastcgi_param SCRIPT_NAME /public/index.php;\n"
    "            fastcgi_param XC_SCOPE api;\n"
    "            fastcgi_param XC_API internal;\n"
    "        }\n\n")
edit('lb_configs/nginx.conf', "        location ~ ^/api/(player_api|enigma2|xplugin|epg|playlist)$ {\n",
     LB_API + "        location ~ ^/api/(player_api|enigma2|xplugin|epg|playlist)$ {\n", base=ROOT)
print('ALL OK')
