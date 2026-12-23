<?php

use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\TestCase;
use XcVm\Domain\Line\ForcedCountryPolicy;

final class ForcedCountryPolicyTest extends TestCase {
	public function testPackageCountryIsAuthoritative(): void {
		$this->assertSame('DE', ForcedCountryPolicy::resolve(['forced_country' => 'DE'], [], ['forced_country' => 'US']));
	}

	#[DataProvider('packageBuckets')]
	public function testPackageGeoIpBucketIsAuthoritative(string $rCountry): void {
		$this->assertSame($rCountry, ForcedCountryPolicy::resolve(['forced_country' => $rCountry], [], ['forced_country' => 'US']));
	}

	public static function packageBuckets(): array {
		return [['A1'], ['A2'], ['O1']];
	}

	public function testDelegatedConcreteCountryAndBlankAreAccepted(): void {
		$rReseller = ['can_set_forced_country' => 1];
		$this->assertSame('US', ForcedCountryPolicy::resolve([], $rReseller, ['forced_country' => 'us']));
		$this->assertNull(ForcedCountryPolicy::resolve([], $rReseller, ['forced_country' => '']));
	}

	#[DataProvider('refusedValues')]
	public function testSpecialUnknownAndMalformedCountriesAreRejected(string $rValue): void {
		$this->expectException(InvalidArgumentException::class);
		ForcedCountryPolicy::resolve([], ['can_set_forced_country' => 1], ['forced_country' => $rValue]);
	}

	public static function refusedValues(): array {
		return [['ALL'], ['A1'], ['ZZ'], ['EU'], ['USA']];
	}

	public function testSelectionNeedsDelegation(): void {
		$this->expectException(InvalidArgumentException::class);
		ForcedCountryPolicy::resolve([], ['can_set_forced_country' => 0], ['forced_country' => 'US']);
	}

	/** XC_DM v067: a reseller picks several countries, only from the global Allowed Countries. */
	public function testAResellerPicksSeveralCountriesFromTheGlobalList(): void {
		\XcVm\Core\Config\SettingsManager::set(['allow_countries' => ['AU', 'FR', 'IT', 'MT', 'GB']]);
		try {
			$rReseller = ['can_set_forced_country' => 1];
			$this->assertSame(['AU', 'FR', 'IT', 'MT', 'GB'], \XcVm\Domain\Line\ForcedCountryPolicy::choosable() === [] ? [] : array_values(array_intersect(['AU', 'FR', 'IT', 'MT', 'GB'], \XcVm\Domain\Line\ForcedCountryPolicy::choosable())));
			$this->assertSame('["GB","MT"]', \XcVm\Domain\Line\ForcedCountryPolicy::resolveAllowed([], $rReseller, ['allowed_countries_present' => '1', 'allowed_countries' => ['gb', 'MT', 'GB']]));
			$this->assertNull(\XcVm\Domain\Line\ForcedCountryPolicy::resolveAllowed([], $rReseller, ['allowed_countries_present' => '1', 'allowed_countries' => []]), 'empty list: the global list applies');
			$this->assertFalse(\XcVm\Domain\Line\ForcedCountryPolicy::resolveAllowed([], $rReseller, []), 'not sent: kept');
			$this->assertNull(\XcVm\Domain\Line\ForcedCountryPolicy::resolveAllowed(['forced_country' => 'MT'], $rReseller, ['allowed_countries_present' => '1', 'allowed_countries' => ['GB']]), 'a package country decides');
			foreach ([['DE'], ['XX'], 'US'] as $rBad) {
				try {
					\XcVm\Domain\Line\ForcedCountryPolicy::resolveAllowed([], $rReseller, ['allowed_countries_present' => '1', 'allowed_countries' => $rBad]);
					$this->fail('accepted a country outside the global list: ' . json_encode($rBad));
				} catch (\InvalidArgumentException) {
					$this->addToAssertionCount(1);
				}
			}
			$this->expectException(\InvalidArgumentException::class);
			\XcVm\Domain\Line\ForcedCountryPolicy::resolveAllowed([], ['can_set_forced_country' => 0], ['allowed_countries_present' => '1', 'allowed_countries' => ['GB']]);
		} finally {
			\XcVm\Core\Config\SettingsManager::set([]);
		}
	}

	public function testWithAGlobalListOfAllEveryCountryCanBePicked(): void {
		\XcVm\Core\Config\SettingsManager::set(['allow_countries' => ['ALL']]);
		try {
			$this->assertContains('DE', \XcVm\Domain\Line\ForcedCountryPolicy::choosable());
			$this->assertSame('["DE"]', \XcVm\Domain\Line\ForcedCountryPolicy::resolveAllowed([], ['can_set_forced_country' => 1], ['allowed_countries_present' => '1', 'allowed_countries' => ['DE']]));
		} finally {
			\XcVm\Core\Config\SettingsManager::set([]);
		}
	}
}
