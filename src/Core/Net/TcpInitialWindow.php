<?php

namespace XcVm\Core\Net;

/**
 * TCP initial window on the node's default routes (XC_DM v018).
 *
 * A viewer's channel switch opens a new connection, and TCP may send only
 * `initcwnd` packets (10 by default, about 14 KB) before the viewer's first
 * acknowledgement, doubling each round trip after that. The first picture
 * needs a few hundred KB, so on a viewer 60 ms away the default costs several
 * round trips of waiting. 32 packets (about 46 KB) is what large CDNs use;
 * measured on a load balancer it brought the first picture about 0.11 s
 * forward, with the server's ramp-up then as fast as a commercial panel's.
 *
 * The setting lives on the route, which a reboot or a DHCP renewal replaces
 * with the default again: cron:root_signals runs apply() each minute, which
 * changes only a default route that does not carry the window yet. A route
 * with several next hops is left as it is.
 *
 * Off on a node whose `config/initcwnd` file reads 0; another number there
 * (4..128) is used instead of 32.
 *
 * @package XC_DM
 * @license AGPL-3.0 https://www.gnu.org/licenses/agpl-3.0.html
 */
final class TcpInitialWindow {
	public const DEFAULT_WINDOW = 32;

	/** The window this node wants: config/initcwnd, else DEFAULT_WINDOW; 0 = leave the routes alone. */
	public static function wanted(string $rConfigDir): int {
		$rFile = rtrim($rConfigDir, '/') . '/initcwnd';
		if (is_file($rFile)) {
			$rValue = trim((string) @file_get_contents($rFile));
			if ($rValue === '0') {
				return 0;
			}
			if (ctype_digit($rValue) && (int) $rValue >= 4 && (int) $rValue <= 128) {
				return (int) $rValue;
			}
		}
		return self::DEFAULT_WINDOW;
	}

	/**
	 * The `ip route change` argv for one `ip route show default` line, or
	 * null when the line needs nothing (it carries the window already, or is
	 * not a plain single-hop default route).
	 *
	 * @return list<string>|null
	 */
	public static function changeArgv(string $rLine, bool $rIPv6, int $rWindow): ?array {
		$rTokens = preg_split('/\s+/', trim($rLine)) ?: [];
		if ($rWindow <= 0 || ($rTokens[0] ?? '') !== 'default' || in_array('nexthop', $rTokens, true)) {
			return null;
		}
		$rAt = array_search('initcwnd', $rTokens, true);
		if ($rAt !== false && ($rTokens[$rAt + 1] ?? '') === (string) $rWindow) {
			return null;
		}
		// Drop any window values the route already has; the rest names the route.
		$rKeep = [];
		for ($i = 0; $i < count($rTokens); $i++) {
			if ($rTokens[$i] === 'initcwnd' || $rTokens[$i] === 'initrwnd') {
				$i++;
				continue;
			}
			$rKeep[] = $rTokens[$i];
		}
		$rArgv = $rIPv6 ? ['ip', '-6', 'route', 'change'] : ['ip', 'route', 'change'];
		return array_merge($rArgv, $rKeep, ['initcwnd', (string) $rWindow, 'initrwnd', (string) $rWindow]);
	}

	/**
	 * Put the window on every default route that lacks it. Root only (cron:root_signals).
	 *
	 * @return list<string> The routes changed, for the log.
	 */
	public static function apply(string $rConfigDir): array {
		$rWindow = self::wanted($rConfigDir);
		if ($rWindow === 0 || !is_executable('/usr/sbin/ip') && !is_executable('/sbin/ip') && !is_executable('/usr/bin/ip')) {
			return [];
		}
		$rChanged = [];
		foreach ([false, true] as $rIPv6) {
			$rList = self::exec($rIPv6 ? ['ip', '-6', 'route', 'show', 'default'] : ['ip', 'route', 'show', 'default']);
			foreach (preg_split('/\R/', $rList) ?: [] as $rLine) {
				$rArgv = self::changeArgv($rLine, $rIPv6, $rWindow);
				if ($rArgv !== null) {
					self::exec($rArgv);
					$rChanged[] = trim($rLine);
				}
			}
		}
		return $rChanged;
	}

	/** Output of an argv (no shell), '' when it cannot run. */
	private static function exec(array $rArgv): string {
		// nosemgrep: php.lang.security.exec-use.exec-use
		$rProc = @proc_open($rArgv, [0 => ['file', '/dev/null', 'r'], 1 => ['pipe', 'w'], 2 => ['file', '/dev/null', 'w']], $rPipes);
		if (!is_resource($rProc)) {
			return '';
		}
		$rOut = (string) stream_get_contents($rPipes[1]);
		fclose($rPipes[1]);
		proc_close($rProc);
		return $rOut;
	}
}
