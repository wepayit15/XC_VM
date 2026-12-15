#!/usr/bin/env python3
"""Self-hosted v002: offline switch + guards. Exact-match edits; aborts on any mismatch."""
import sys
R = sys.argv[1].rstrip('/') + '/src/'
T = '\t'
GUARD = "defined('XC_VM_OFFLINE') && XC_VM_OFFLINE"

def edit(path, old, new, count=1):
    p = R + path
    s = open(p, encoding='utf-8').read()
    n = s.count(old)
    if n != count:
        sys.exit(f"MISMATCH {path}: expected {count}, found {n}\n---\n{old[:200]}")
    open(p, 'w', encoding='utf-8').write(s.replace(old, new))
    print("ok", path)

# 1. Offline switch constants
edit('Core/Config/ConstantsInitializer.php',
     T*3 + "'GIT_REPO_FFMPEG'   => 'XC_VM_FFMPEG',\n",
     T*3 + "'GIT_REPO_FFMPEG'   => 'XC_VM_FFMPEG',\n"
     + T*3 + "// Self-hosted build: no calls to upstream release/licence/store servers.\n"
     + T*3 + "'XC_VM_OFFLINE'     => true,\n"
     + T*3 + "'XC_VM_BUILD'       => 'selfhosted-v002',\n")

# 2. GitHubReleases: no release list, no requests
edit('Core/Updates/GitHubReleases.php',
     "protected function fetchRawReleases(string $repo, string $cacheFile): array {\n",
     "protected function fetchRawReleases(string $repo, string $cacheFile): array {\n"
     + T*2 + f"if ({GUARD}) {{\n" + T*3 + "return [];\n" + T*2 + "}\n")
edit('Core/Updates/GitHubReleases.php',
     "protected function makeRequest(string $url): string {\n",
     "protected function makeRequest(string $url): string {\n"
     + T*2 + f"if ({GUARD}) {{\n" + T*3 + "throw new \\Exception('Remote requests are disabled in the self-hosted build');\n" + T*2 + "}\n")

# 3. Updaters / downloaders: explicit offline exits
def cmd_exit(path, head, msg):
    edit(path, head, head + T*2 + f"if ({GUARD}) {{\n" + T*3 + f"echo \"{msg}\\n\";\n" + T*3 + "return 0;\n" + T*2 + "}\n")

cmd_exit('Cli/Commands/XcvmCoreCommand.php', "public function execute(array $rArgs): int {\n",
         'Self-hosted build: xcvm_core is replaced by the bundled open PHP core; nothing to install.')
cmd_exit('Cli/Commands/FfmpegBuildsCommand.php', "public function execute(array $rArgs): int {\n",
         'Self-hosted build: ffmpeg builds are bundled; no download.')
cmd_exit('Cli/Commands/FanoutBinaryCommand.php', "public function execute(array $rArgs): int {\n",
         'Self-hosted build: the xc_fanout daemon is not available; legacy delivery is used.')
cmd_exit('Cli/Commands/YtDlpCommand.php', "public function execute(array $rArgs): int {\n",
         'Self-hosted build: yt-dlp is bundled; no download.')
cmd_exit('Cli/Commands/BinariesCommand.php', "public function execute(array $rArgs): int {\n",
         'Self-hosted build: binaries are bundled; no download.')
edit('Cli/Commands/UpdateCommand.php',
     T*3 + "case 'update':\n" + T*4 + "UpdateLogger::reset();\n",
     T*3 + "case 'update':\n"
     + T*4 + f"if ({GUARD}) {{\n" + T*5 + "echo \"Self-hosted build: online updates are disabled. Install a newer self-hosted package instead.\\n\";\n" + T*5 + "return 0;\n" + T*4 + "}\n"
     + T*4 + "UpdateLogger::reset();\n")
edit('Core/Proxy/ProxyArchiveUpdater.php',
     "public function ensure(bool $force = false, bool $forceLocal = false): array {\n",
     "public function ensure(bool $force = false, bool $forceLocal = false): array {\n"
     + T*2 + f"if ({GUARD}) {{\n" + T*3 + "return ['version' => null, 'action' => 'skipped', 'error' => 'offline build'];\n" + T*2 + "}\n")
edit('Core/GeoIP/GeoLiteReleaseUpdater.php',
     "public function updateGeoLite(bool $rForce): bool {\n",
     "public function updateGeoLite(bool $rForce): bool {\n" + T*2 + f"if ({GUARD}) {{\n" + T*3 + "return false;\n" + T*2 + "}\n")
edit('Core/GeoIP/GeoLiteReleaseUpdater.php',
     "public function updateIsp(bool $rForce): void {\n",
     "public function updateIsp(bool $rForce): void {\n" + T*2 + f"if ({GUARD}) {{\n" + T*3 + "return;\n" + T*2 + "}\n")
edit('Core/GeoIP/AsnCatalogSync.php',
     "public static function run(bool $force = false): array {\n",
     "public static function run(bool $force = false): array {\n"
     + T*2 + f"if ({GUARD}) {{\n" + T*3 + "return ['downloaded' => false, 'upserted' => 0, 'removed' => 0, 'skipped' => 'offline'];\n" + T*2 + "}\n")
edit('Core/Module/ModuleUpdateChecker.php',
     "public function latestAvailable(array $module): ?string {\n",
     "public function latestAvailable(array $module): ?string {\n" + T*2 + f"if ({GUARD}) {{\n" + T*3 + "return null;\n" + T*2 + "}\n")
edit('Core/Diagnostics/DiagnosticsService.php',
     "public static function submitPanelLogs() {\n",
     "public static function submitPanelLogs() {\n"
     + T*2 + "// Self-hosted build: panel error logs stay on this server (upstream posts them to www.xcvm.tech).\n"
     + T*2 + f"if ({GUARD}) {{\n" + T*3 + "return false;\n" + T*2 + "}\n")
print("ALL OK")
