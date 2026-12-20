<?php

use PHPUnit\Framework\TestCase;
use XcVm\Cli\Commands\LbInstallFlow;

/**
 * LbInstallFlow::installHostMaintenance (XC_DM v045) — Ubuntu's unattended
 * upgrades restarted xc_vm.service through needrestart and dropped every
 * viewer. The LB install sends MAIN's host_maintenance.sh and the weekly
 * restart script to a private directory and runs the first as root. It is best
 * effort: nothing in it may stop an install.
 */
final class LbInstallHostMaintenanceTest extends TestCase {
	/** @var list<string> */
	private array $rRan = [];
	/** @var list<string> */
	private array $rSent = [];

	private function install(bool $rSendOk, string $rDir = '/tmp/xcvm.aB3dE6gH9k'): string {
		$this->rRan = [];
		$this->rSent = [];
		$rRunSSH = function ($rConn, string $rCommand) use ($rDir): array {
			$this->rRan[] = $rCommand;
			return ['output' => str_starts_with($rCommand, 'mktemp') ? $rDir . "\n" : '', 'error' => ''];
		};
		$rSend = function ($rConn, string $rPath, string $rOutput, bool $rWarn = false) use ($rSendOk): bool {
			$this->rSent[] = $rOutput;
			return $rSendOk;
		};
		ob_start();
		LbInstallFlow::installHostMaintenance(null, $rRunSSH, $rSend, 7);
		return (string) ob_get_clean();
	}

	public function testBothScriptsShipInTheTree(): void {
		foreach (['host_maintenance.sh', 'xc_dm-weekly-restart.sh'] as $rFile) {
			$this->assertFileExists(MAIN_HOME . 'bin/install/' . $rFile);
		}
	}

	public function testScriptsGoToThePrivateDirectoryAndRunAsRootWithTheServerId(): void {
		$rOut = $this->install(true);
		$this->assertSame(['/tmp/xcvm.aB3dE6gH9k/host_maintenance.sh', '/tmp/xcvm.aB3dE6gH9k/xc_dm-weekly-restart.sh'], $this->rSent);
		$rLast = end($this->rRan);
		$this->assertStringContainsString('sudo sh /tmp/xcvm.aB3dE6gH9k/host_maintenance.sh /tmp/xcvm.aB3dE6gH9k 7', $rLast);
		$this->assertStringContainsString('rm -rf /tmp/xcvm.aB3dE6gH9k', $rLast, 'the private directory is removed');
		$this->assertStringContainsString('Host maintenance installed', $rOut);
	}

	public function testAFailedTransferRunsNothingAsRoot(): void {
		$rOut = $this->install(false);
		foreach ($this->rRan as $rCommand) {
			$this->assertStringNotContainsString('sudo sh', $rCommand);
		}
		$this->assertStringContainsString('skipped', $rOut);
	}

	public function testNoPrivateDirectoryRunsNothing(): void {
		$rOut = $this->install(true, '/tmp/evil');
		$this->assertSame([], $this->rSent);
		$this->assertStringContainsString('skipped', $rOut);
	}

	public function testTheOverrideNeverRestartsXcVmAndTheCronIsStaggered(): void {
		$rScript = (string) file_get_contents(MAIN_HOME . 'bin/install/host_maintenance.sh');
		$this->assertStringContainsString('$nrconf{override_rc}{qr(^xc_vm\.service$)} = 0;', $rScript);
		$this->assertStringContainsString('MIN=50', $rScript, 'MAIN restarts last');
		$this->assertStringContainsString('(SID * 5) % 45', $rScript);
	}
}
