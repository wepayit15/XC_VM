<?php

use PHPUnit\Framework\TestCase;

/**
 * v053: the Manage Streams "server offline" triangle reads the live server
 * health (server_online from ServerRepository: heartbeat + cluster health),
 * and the cron copy in servers.last_status is written as 1/0 so it can go
 * back to 1 (a bool `true` first bind was dropped by Database::query()).
 */
final class ServerOfflineFlagTest extends TestCase {
    public function testTablesReadTheLiveHealthNotTheCronCopy(): void {
        $src = file_get_contents(__DIR__ . '/../../src/Public/Controllers/Admin/TableController.php');
        $this->assertStringNotContainsString('last_status', $src);
        $this->assertSame(4, substr_count($src, '["server_online"]'));
    }

    public function testLastStatusIsWrittenAsAnInt(): void {
        $src = file_get_contents(__DIR__ . '/../../src/Cli/CronJobs/ServersCronJob.php');
        $this->assertStringContainsString("SET `last_status` = ? WHERE `id` = ?;', \$rServerArray['server_online'] ? 1 : 0, ", $src);
        $this->assertStringNotContainsString("SET `last_status` = ? WHERE `id` = ?;', \$rServerArray['server_online'], ", $src);
    }

    public function testEmptyMatchesTheOldMeaningForOnlineAndOffline(): void {
        $rServers = [1 => ['server_online' => true], 2 => ['server_online' => false], 3 => []];
        $this->assertFalse(empty($rServers[1]['server_online']));
        $this->assertTrue(empty($rServers[2]['server_online']));
        $this->assertTrue(empty($rServers[3]['server_online']));
        $this->assertTrue(empty($rServers[9]['server_online']));
    }
}
