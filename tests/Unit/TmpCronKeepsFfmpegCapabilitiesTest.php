<?php

use PHPUnit\Framework\TestCase;

/**
 * v057: the minute temp cleanup swept TMP_PATH/ffmpeg_capabilities.json once it
 * was 10 minutes old (it is written once and never touched), so the next stream
 * start rescanned every ffmpeg build (~150 ms on DE, ~400 ms on DE 2) before its
 * ffmpeg could launch. The cleanup now skips that one file in TMP_PATH; the cache
 * still validates itself against the installed builds (FfmpegBinaries fingerprint).
 */
final class TmpCronKeepsFfmpegCapabilitiesTest extends TestCase {
	private function src(): string {
		return file_get_contents(__DIR__ . '/../../src/Cli/CronJobs/TmpCronJob.php');
	}

	public function testTheCapabilitiesCacheIsSkippedInTmpPathOnly(): void {
		$this->assertStringContainsString("if (\$rTmpPath === TMP_PATH && \$rFile === 'ffmpeg_capabilities.json') {\n\t\t\t\t\tcontinue;\n\t\t\t\t}", $this->src());
	}

	public function testTheCacheItSkipsIsTheOneFfmpegBinariesWrites(): void {
		$rBinaries = file_get_contents(__DIR__ . '/../../src/Streaming/Codec/FfmpegBinaries.php');
		$this->assertStringContainsString("'ffmpeg_capabilities.json'", $rBinaries);
		$this->assertMatchesRegularExpression('/\$rCached\[.fingerprint.\] \?\? null\) === \$rFingerprint/', $rBinaries, 'the kept cache must still be checked against the installed builds');
	}

	public function testOtherFilesAreStillSweptByAge(): void {
		$this->assertSame(600, \XcVm\Cli\CronJobs\TmpCronJob::maxAge('ordinary'));
		$this->assertSame(600, \XcVm\Cli\CronJobs\TmpCronJob::maxAge('ffmpeg_capabilities.json.tmp'));
	}
}
