<?php

use PHPUnit\Framework\TestCase;
use XcVm\Domain\Stream\StreamServerChange;

/**
 * v058: an edit that removes a server from a stream stops it there first, and
 * an edit that makes a stream always-on on a server starts it there (only
 * there): a mass move of always-on channels no longer leaves them off air.
 */
final class StreamServerChangeTest extends TestCase {
	public function testAMoveToAnotherServerAlwaysOn(): void {
		// 23 Dec: UK channels moved from DE (6, always-on) to DE 2 (7, always-on).
		$this->assertSame(['removed' => [6], 'start' => [7]], StreamServerChange::diff([6 => 0], [7 => 0]));
	}

	public function testAnUnchangedAlwaysOnServerIsNotRestarted(): void {
		$this->assertSame(['removed' => [], 'start' => []], StreamServerChange::diff([6 => 0], [6 => 0]));
		$this->assertSame(['removed' => [], 'start' => [7]], StreamServerChange::diff([6 => 0], [6 => 0, 7 => 0]));
	}

	public function testOnDemandToAlwaysOnStartsAndTheReverseDoesNot(): void {
		$this->assertSame(['removed' => [], 'start' => [6]], StreamServerChange::diff([6 => 1], [6 => 0]));
		$this->assertSame(['removed' => [], 'start' => []], StreamServerChange::diff([6 => 0], [6 => 1]));
	}

	public function testANewOnDemandServerIsNotStarted(): void {
		$this->assertSame(['removed' => [7], 'start' => []], StreamServerChange::diff([7 => 1], [8 => 1]));
	}

	public function testTheEditCodeStopsBeforeDeletingAndStartsOnlyWithoutRestartOnEdit(): void {
		$s = file_get_contents(__DIR__ . '/../../src/Domain/Stream/StreamService.php');
		$this->assertMatchesRegularExpression('/StreamServerChange::stopOn\(\$rDeleteIDs, \(int\) \$rServerID\);\s*StreamRepository::deleteStreamsByServer\(\$rDeleteIDs, \$rServerID, false\);/', $s, 'mass edit: stop before the row goes');
		$this->assertMatchesRegularExpression('/StreamServerChange::stopOn\(\[\$rInsertID\], \(int\) \$rServerID\);\s*StreamRepository::deleteStream\(\$rInsertID, \$rServerID, false, false\);/', $s, 'single edit: stop before the row goes');
		$this->assertSame(2, substr_count($s, 'StreamServerChange::startOn('));
		$this->assertMatchesRegularExpression("/if \(isset\(\\\$rData\['restart_on_edit'\]\)\) \{\s*ApiClient::request\(.*?\);\s*\} elseif \(isset\(\\\$rData\['c_server_tree'\]\)/s", $s, 'mass edit: only without Restart on edit');
	}

	public function testASingleEditStartsOnlyAfterTheChangeIsStamped(): void {
		$s = file_get_contents(__DIR__ . '/../../src/Domain/Stream/StreamService.php');
		$event = strpos($s, "EventDispatcher::dispatch(new StreamsChangedEvent([(int) \$rInsertID]));\n\n\t\t\t\t\t\t// XC_DM v060");
		$restart = strpos($s, "if (\$rRestart) {\n\t\t\t\t\t\t\tApiClient::request(['action' => 'stream', 'sub' => 'start', 'stream_ids' => [\$rInsertID]");
		$this->assertNotFalse($event, 'single edit: the change event');
		$this->assertNotFalse($restart, 'single edit: Restart on edit');
		$this->assertLessThan($restart, $event, 'Restart on edit must come after StreamsChangedEvent');
	}
}
