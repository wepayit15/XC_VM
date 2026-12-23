<?php

namespace XcVm\Domain\Stream;

use XcVm\Core\Http\ApiClient;
use XcVm\Core\Logging\FileLogger;

/**
 * XC_DM v058: what a stream edit does to the servers a stream runs on.
 *
 * Upstream, removing a server from a stream (single or mass edit) only deleted
 * its streams_servers row: the encoder kept running on that server until the
 * node noticed (minutes), using RAM twice. And a stream made always-on on a
 * server was only started there when "Restart on edit" was ticked, so a mass
 * move of always-on streams left them off air on their new server (23 Dec:
 * 19 channels on DE 2, Canale 5 FHD among them).
 *
 * Now: a removed server is told to stop the stream before its row goes (the
 * stop needs the row: StreamControlDispatcher only targets assigned servers),
 * and a server where the stream became always-on is told to start it. A
 * server whose always-on assignment did not change is not touched, so a
 * running channel is never restarted by an edit that does not concern it.
 */
final class StreamServerChange {
	/**
	 * Compare a stream's servers before and after an edit.
	 *
	 * @param array<int,int> $rBefore server id => on_demand (1 or 0), before the edit
	 * @param array<int,int> $rAfter  server id => on_demand, after the edit
	 * @return array{removed: int[], start: int[]}
	 *         removed: servers the stream no longer runs on;
	 *         start: servers where it is now always-on and was not always-on before.
	 */
	public static function diff(array $rBefore, array $rAfter): array {
		$rRemoved = [];
		foreach ($rBefore as $rServerID => $rOD) {
			if (!array_key_exists($rServerID, $rAfter)) {
				$rRemoved[] = (int) $rServerID;
			}
		}
		$rStart = [];
		foreach ($rAfter as $rServerID => $rOD) {
			if ((int) $rOD === 0 && (!array_key_exists($rServerID, $rBefore) || (int) $rBefore[$rServerID] !== 0)) {
				$rStart[] = (int) $rServerID;
			}
		}
		sort($rRemoved);
		sort($rStart);
		return ['removed' => $rRemoved, 'start' => $rStart];
	}

	/**
	 * Stop streams on one server, best effort, while their rows still exist.
	 * A failure is logged and never blocks the edit.
	 *
	 * @param int[] $rStreamIDs
	 */
	public static function stopOn(array $rStreamIDs, int $rServerID): void {
		$rStreamIDs = array_values(array_unique(array_filter(array_map('intval', $rStreamIDs), static fn(int $rID): bool => $rID > 0)));
		if ($rStreamIDs === [] || $rServerID <= 0) {
			return;
		}
		try {
			ApiClient::request(['action' => 'stream', 'sub' => 'stop', 'stream_ids' => $rStreamIDs, 'servers' => [$rServerID]], 5);
		} catch (\Throwable $rError) {
			FileLogger::log('stream_control', 'Stop on removed server ' . $rServerID . ' failed: ' . get_class($rError));
		}
	}

	/**
	 * Start streams where they became always-on, as "Restart on edit" does
	 * (asynchronous), but only on those servers.
	 *
	 * @param array<int,int[]> $rByServer server id => stream ids
	 */
	public static function startOn(array $rByServer): void {
		foreach ($rByServer as $rServerID => $rStreamIDs) {
			$rStreamIDs = array_values(array_unique(array_filter(array_map('intval', $rStreamIDs), static fn(int $rID): bool => $rID > 0)));
			if ($rStreamIDs === [] || (int) $rServerID <= 0) {
				continue;
			}
			try {
				ApiClient::request(['action' => 'stream', 'sub' => 'start', 'stream_ids' => $rStreamIDs, 'servers' => [(int) $rServerID], 'async' => true]);
			} catch (\Throwable $rError) {
				FileLogger::log('stream_control', 'Start on always-on server ' . $rServerID . ' failed: ' . get_class($rError));
			}
		}
	}
}
