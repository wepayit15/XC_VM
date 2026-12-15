<?php

namespace XcVm\Domain\Line;

/**
 * Per-line Allowed Countries (XC_DM self-hosted).
 *
 * `lines`.`allowed_countries` holds a JSON list of ISO country codes. A line
 * with a list plays only from those countries and skips the global
 * Allowed Countries setting, the way Forced Country does. An empty list
 * (or NULL) means: no per-line rule.
 *
 * @package XC_DM
 * @license AGPL-3.0 https://www.gnu.org/licenses/agpl-3.0.html
 */
final class LineCountries {
	/**
	 * @param array $rUserInfo Line row (raw JSON string or already-decoded array).
	 * @return string[] Upper-case two-letter codes; [] when the line has no list.
	 */
	public static function of(array $rUserInfo): array {
		$rRaw = $rUserInfo['allowed_countries'] ?? null;
		if (is_string($rRaw)) {
			$rRaw = $rRaw === '' ? [] : json_decode($rRaw, true);
		}
		if (!is_array($rRaw)) {
			return [];
		}
		$rCodes = [];
		foreach ($rRaw as $rCode) {
			$rCode = strtoupper(trim((string) $rCode));
			if (preg_match('/^[A-Z0-9]{2}$/', $rCode)) {
				$rCodes[$rCode] = true;
			}
		}
		return array_keys($rCodes);
	}

	/** True when the line has a list and $rCountryCode is not in it. */
	public static function refuses(array $rUserInfo, string $rCountryCode): bool {
		$rList = self::of($rUserInfo);
		return $rList !== [] && !in_array(strtoupper($rCountryCode), $rList, true);
	}

	/**
	 * The column value for a form's allowed_countries[] input.
	 *
	 * @param mixed $rInput Array of codes, one code, or nothing.
	 * @return string|null JSON list, or null for "no per-line rule".
	 */
	public static function encode($rInput): ?string {
		if (!is_array($rInput)) {
			$rInput = ($rInput === null || $rInput === '') ? [] : [$rInput];
		}
		$rList = self::of(['allowed_countries' => $rInput]);
		return $rList === [] ? null : json_encode($rList);
	}
}
