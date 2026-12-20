<?php

use PHPUnit\Framework\TestCase;

/**
 * Database::query() takes a first bind of boolean `true` as its legacy
 * "unbuffered" flag and drops it. The servers UPDATE in ServersCronJob opened
 * with $rRemoteStatus (a bool), so on a reachable MAIN it ran one value short
 * and failed with HY093 every minute. The value must go as 1/0.
 */
final class ServersCronRemoteStatusBindTest extends TestCase {
    public function testRemoteStatusIsNeverBoundAsABool(): void {
        $src = file_get_contents(__DIR__ . '/../../src/Cli/CronJobs/ServersCronJob.php');
        $this->assertStringNotContainsString("WHERE `id` = ?', \$rRemoteStatus, ", $src);
        $this->assertStringContainsString("WHERE `id` = ?', \$rRemoteStatus ? 1 : 0, ", $src);
    }

    public function testDatabaseQueryStillTreatsTrueAsTheLegacyFlag(): void {
        $src = file_get_contents(__DIR__ . '/../../src/Core/Database/Database.php');
        $this->assertMatchesRegularExpression('/\$buffered === true \? 2 : 1/', $src, 'if this overload is removed, the cast above is no longer needed');
    }
}
