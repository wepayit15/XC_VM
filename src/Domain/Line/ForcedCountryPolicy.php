<?php

namespace XcVm\Domain\Line;

use XcVm\Core\Config\SettingsManager;
use XcVm\Core\Reference\GeoReference;

final class ForcedCountryPolicy {
	/** Resolve the country a reseller may store for a package-backed resource. */
	public static function resolve(array $rPackage, array $rReseller, array $rData): ?string {
		$rPackageCountry = self::country($rPackage['forced_country'] ?? null);
		if ($rPackageCountry !== null) {
			return $rPackageCountry;
		}

		if (!array_key_exists('forced_country', $rData)) {
			return null;
		}
		if (empty($rReseller['can_set_forced_country'])) {
			throw new \InvalidArgumentException('Forced country selection is not delegated.');
		}

		$rCountry = strtoupper(trim((string) $rData['forced_country']));
		if ($rCountry === '') {
			return null;
		}
		if (!array_key_exists($rCountry, GeoReference::countryCodes())) {
			throw new \InvalidArgumentException('Invalid forced country.');
		}

		return $rCountry;
	}

	/**
	 * XC_DM v067: the countries a reseller lets a line play from (several), for
	 * `lines`.`allowed_countries`. Same permission as the forced country. Null
	 * when nothing was sent (keep), else the JSON list to store, or '' for
	 * "no list" (the global Allowed Countries apply). A package with a forced
	 * country decides on its own: the list is cleared.
	 *
	 * @return string|null|false false: not sent, keep what is stored.
	 */
	public static function resolveAllowed(array $rPackage, array $rReseller, array $rData): string|null|false {
		if (self::country($rPackage['forced_country'] ?? null) !== null) {
			return null;
		}
		if (empty($rData['allowed_countries_present'])) {
			return false;
		}
		if (empty($rReseller['can_set_forced_country'])) {
			throw new \InvalidArgumentException('Country selection is not delegated.');
		}
		$rInput = $rData['allowed_countries'] ?? [];
		if (!is_array($rInput)) {
			$rInput = ($rInput === null || $rInput === '') ? [] : [$rInput];
		}
		$rCodes = [];
		foreach ($rInput as $rCode) {
			$rCode = strtoupper(trim((string) $rCode));
			if ($rCode === '') {
				continue;
			}
			if (!array_key_exists($rCode, GeoReference::countryCodes()) || !in_array($rCode, self::choosable(), true)) {
				throw new \InvalidArgumentException('Invalid country.');
			}
			$rCodes[$rCode] = true;
		}
		if (count($rCodes) > 100) {
			throw new \InvalidArgumentException('Too many countries.');
		}
		return $rCodes === [] ? null : json_encode(array_keys($rCodes));
	}

	/**
	 * The countries a reseller may pick: the global Allowed Countries
	 * (Settings > Streaming), or every country when that list is ALL or empty.
	 *
	 * @return string[]
	 */
	public static function choosable(): array {
		$rGlobal = SettingsManager::get('allow_countries');
		if (is_string($rGlobal)) {
			$rGlobal = json_decode($rGlobal, true);
		}
		$rGlobal = is_array($rGlobal) ? array_map(fn($rC) => strtoupper(trim((string) $rC)), $rGlobal) : [];
		$rAll = array_keys(GeoReference::countryCodes());
		if ($rGlobal === [] || in_array('ALL', $rGlobal, true)) {
			return $rAll;
		}
		return array_values(array_intersect($rAll, $rGlobal));
	}

	private static function country(mixed $rCountry): ?string {
		$rCountry = strtoupper(trim((string) $rCountry));
		return $rCountry !== '' && in_array($rCountry, array_column(GeoReference::countries(), 'id'), true) ? $rCountry : null;
	}
}
