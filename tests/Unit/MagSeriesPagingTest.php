<?php

use PHPUnit\Framework\TestCase;

/**
 * XC_DM v069: the MAG series list reads the page the box asks for. Every
 * function of the portal that reads $rRequest declares it global.
 */
class MagSeriesPagingTest extends TestCase {
	public function testEveryPortalFunctionReadingTheRequestDeclaresIt(): void {
		$rSrc = (string) file_get_contents(__DIR__ . '/../../src/Ministra/portal.php');
		$rMissing = [];
		foreach (preg_split('/^function /m', $rSrc) as $i => $rBody) {
			if ($i === 0) {
				continue;
			}
			$rName = strtok($rBody, '(');
			if (strpos($rBody, '$rRequest[') !== false && !preg_match('/global[^;]*\$rRequest\b/', $rBody)) {
				$rMissing[] = $rName;
			}
		}
		$this->assertSame([], $rMissing);
	}

	public function testTheSeriesListUsesTheRequestedPage(): void {
		$rSrc = (string) file_get_contents(__DIR__ . '/../../src/Ministra/portal.php');
		$this->assertMatchesRegularExpression('/function getSeries\([\s\S]{0,400}global \$rRequest;\s*\$rPage = !empty\(\$rRequest\["p"\]\) \? intval\(\$rRequest\["p"\]\) : 0;/', $rSrc);
	}
}
