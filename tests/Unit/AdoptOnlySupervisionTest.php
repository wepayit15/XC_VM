<?php

use PHPUnit\Framework\TestCase;
use XcVm\Domain\Stream\StreamProcess;
use XcVm\Streaming\Fanout\FanoutClient;

/**
 * XC_DM v046 — adopt-only supervision. The open daemon (switch file
 * bin/xc_fanout/supervise) announces `adopt_only`: it watches encoders the panel
 * started and never starts one, so starts (and zapping) stay on the PHP path.
 */
final class AdoptOnlySupervisionTest extends TestCase {
	private static function source(): string {
		return (string) file_get_contents(MAIN_HOME . 'Domain/Stream/StreamProcess.php');
	}

	private static function method(string $rName): string {
		$rSrc = self::source();
		$rStart = strpos($rSrc, 'function ' . $rName . '(');
		self::assertNotFalse($rStart, $rName . ' exists');
		$rNext = strpos($rSrc, "\n\t/**", $rStart);
		return substr($rSrc, $rStart, ($rNext === false ? strlen($rSrc) : $rNext) - $rStart);
	}

	public function testAnAdoptOnlyDaemonIsAskedBeforeAnythingIsTouched(): void {
		$rBody = self::method('superviseStream');
		$rGate = strpos($rBody, "'adopt_only'");
		$this->assertNotFalse($rGate, 'superviseStream checks the adopt_only feature');
		foreach (['killPhpMonitor(', 'FanoutClient::release(', 'killProducer(', 'buildSupervisorSpec(', 'StreamStateWriter::update('] as $rCall) {
			$rAt = strpos($rBody, $rCall);
			$this->assertTrue($rAt === false || $rAt > $rGate, $rCall . ' must come after the adopt_only gate');
		}
	}

	public function testRestartsAndFreshStartsStayWithThePhpWatchdog(): void {
		$rBody = self::method('adoptIntoSupervisor');
		$this->assertStringContainsString('if ($rRestart || self::adoptablePid($rStreamID) === 0)', $rBody);
		$this->assertStringContainsString('return false;', $rBody);
	}

	public function testThePhpWatchdogEndsOnlyAfterTheDaemonTookTheStream(): void {
		$rBody = self::method('adoptIntoSupervisor');
		$rPut = strpos($rBody, 'FanoutClient::supervise(');
		$rKill = strpos($rBody, 'killPhpMonitor(');
		$this->assertNotFalse($rPut);
		$this->assertNotFalse($rKill);
		$this->assertGreaterThan($rPut, $rKill, 'the PHP watchdog is killed after the daemon said yes');
	}

	public function testAdoptionKeepsTheKeyAndDoesNotResetTheIngest(): void {
		$rBody = self::method('buildSupervisorSpec');
		$rAdopt = strpos($rBody, '} elseif ($rAdopting) {');
		$this->assertNotFalse($rAdopt);
		$rBranchEnd = strpos($rBody, '} else {', $rAdopt);
		$rBranch = substr($rBody, $rAdopt, $rBranchEnd - $rAdopt);
		$this->assertStringContainsString('FanoutClient::ingestSocketPath(', $rBranch);
		$this->assertStringNotContainsString('writeStreamKeyIv', $rBranch);
		$this->assertStringNotContainsString('registerIngest', $rBranch);
	}

	public function testIngestSocketPathNamesTheDaemonsSocketOnlyWhenItExists(): void {
		if (!defined('FANOUT_CTL_SOCK')) {
			$this->markTestSkipped('FANOUT_CTL_SOCK not defined in this bootstrap');
		}
		$rPath = dirname(FANOUT_CTL_SOCK) . '/ingest_987654.sock';
		@unlink($rPath);
		$this->assertNull(FanoutClient::ingestSocketPath(987654));
		if (!is_dir(dirname(FANOUT_CTL_SOCK)) || !is_writable(dirname(FANOUT_CTL_SOCK))) {
			return;
		}
		touch($rPath);
		try {
			$this->assertSame($rPath, FanoutClient::ingestSocketPath(987654));
		} finally {
			@unlink($rPath);
		}
	}

	public function testClassesLoad(): void {
		$this->assertTrue(method_exists(StreamProcess::class, 'superviseStream'));
		$this->assertTrue(method_exists(FanoutClient::class, 'ingestSocketPath'));
	}
}
