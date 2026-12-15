#!/usr/bin/env python3
"""Self-hosted v006: fanout delivery through the bundled open xc_fanout daemon.

The licence stays unlicensed (XC_VM::license_valid() is false). The fanout
gate (LicenseGate::fanoutAllowed) is what lets the closed Vateron daemon run on
a licensed panel; in the self-hosted build it instead allows the bundled open
daemon (bin/xc_fanout/xc_fanout, version "open-…", built from
build/xc_fanout_open). The admin switch fanout_enabled still turns it off,
which brings back legacy delivery."""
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


edit('Core/License/LicenseGate.php',
     T + "public static function fanoutAllowed(): bool {\n",
     T + "public static function fanoutAllowed(): bool {\n"
     + T*2 + "// Self-hosted build: the bundled open daemon, not the licensed closed one.\n"
     + T*2 + "if (defined('XC_VM_OFFLINE') && XC_VM_OFFLINE) {\n"
     + T*3 + "return self::openDaemon();\n"
     + T*2 + "}\n")
edit('Core/License/LicenseGate.php',
     T + "public static function licensed(): bool {\n",
     T + "/** The self-hosted build's open xc_fanout is installed (bin/xc_fanout/OPEN marks it). */\n"
     + T + "public static function openDaemon(): bool {\n"
     + T*2 + "$rDir = (defined('BIN_PATH') ? BIN_PATH : '/home/xc_vm/bin/') . 'xc_fanout/';\n"
     + T*2 + "return is_file($rDir . 'OPEN') && is_executable($rDir . 'xc_fanout');\n"
     + T + "}\n\n"
     + T + "public static function licensed(): bool {\n")
edit('Cli/Commands/FanoutBinaryCommand.php',
     'echo "Self-hosted build: the xc_fanout daemon is not available; legacy delivery is used.\\n";',
     'echo "Self-hosted build: the open xc_fanout daemon is bundled with the installer; nothing is downloaded.\\n";')
edit('Public/Controllers/Admin/DashboardController.php',
     T*2 + "if (defined('XC_VM_OFFLINE') && XC_VM_OFFLINE) {\n"
     + T*3 + "return self::check('off', 'tabler-broadcast', 'dashboard_check_fanout', 'Not included in the self-hosted build: streams use legacy TS/HLS delivery.');\n",
     T*2 + "if (defined('XC_VM_OFFLINE') && XC_VM_OFFLINE && !\\XcVm\\Core\\License\\LicenseGate::openDaemon()) {\n"
     + T*3 + "return self::check('off', 'tabler-broadcast', 'dashboard_check_fanout', 'Not installed: streams use legacy TS/HLS delivery.');\n")
print("ALL OK")
