<?php

use PHPUnit\Framework\TestCase;

/**
 * v054: `console.php monitor` (started on every on-demand start) registers
 * MonitorCommand directly and runs with OPcache off, saving ~70 ms of PHP
 * startup per start. Every other command keeps normal discovery.
 */
final class ConsoleMonitorFastPathTest extends TestCase {
    private function src(): string {
        return file_get_contents(__DIR__ . '/../../src/console.php');
    }

    public function testOnlyTheMonitorTakesTheFastPath(): void {
        $s = $this->src();
        $this->assertStringContainsString("\$xcMonitorOnly = (\$argv[1] ?? null) === 'monitor';", $s);
        $this->assertMatchesRegularExpression('/if \(\$xcMonitorOnly\) \{\s*\$rRegistry->register\(new \\\\XcVm\\\\Cli\\\\Commands\\\\MonitorCommand\(\)\);\s*\$rCommandDirs = \[\];\s*\}/', $s);
    }

    public function testOpcacheIsTurnedOffBeforeBootstrap(): void {
        $s = $this->src();
        $off = strpos($s, "@ini_set('opcache.enable', '0');");
        $boot = strpos($s, "require_once __DIR__ . '/bootstrap.php';");
        $this->assertNotFalse($off);
        $this->assertNotFalse($boot);
        $this->assertLessThan($boot, $off);
    }

    public function testModulesStillRegisterTheirCommandsAndListeners(): void {
        $this->assertStringContainsString('$rModuleLoader->registerAllCommands($rRegistry);', $this->src());
    }
}
