<?php

use PHPUnit\Framework\TestCase;
use XcVm\Ministra\PortalCategoryTemplate;

/**
 * v056: the MAG portal applies the line's category template as the Xtream API
 * does: categories hidden, renamed and reordered; a stream whose categories
 * are all hidden left out. A line without a template is unchanged.
 */
final class PortalCategoryTemplateTest extends TestCase {
	private const CATEGORIES = [
		['id' => 1, 'category_type' => 'live', 'category_name' => 'UK', 'is_adult' => 0],
		['id' => 2, 'category_type' => 'live', 'category_name' => 'Italy', 'is_adult' => 0],
		['id' => 3, 'category_type' => 'live', 'category_name' => 'Malta', 'is_adult' => 0],
		['id' => 4, 'category_type' => 'live', 'category_name' => 'Adult', 'is_adult' => 1],
		['id' => 10, 'category_type' => 'movie', 'category_name' => 'Films', 'is_adult' => 0],
		['id' => 11, 'category_type' => 'movie', 'category_name' => 'Kids', 'is_adult' => 0],
		['id' => 20, 'category_type' => 'series', 'category_name' => 'Shows', 'is_adult' => 0],
	];

	private static function device(?array $rLayout): array {
		return ['custom_data' => $rLayout === null ? null : json_encode($rLayout)];
	}

	private static function layout(): array {
		return [
			'template_id' => 6,
			'live_cat' => ['hide_ids' => '2', 'renamed' => ['3' => 'Malta TV'], 'order' => '3,1,2,4'],
			'vod_cat' => ['hide_ids' => '', 'renamed' => (object) [], 'order' => '11,10'],
			'series_cat' => ['hide_ids' => '20', 'renamed' => (object) [], 'order' => '20'],
			'radio_cat' => ['hide_ids' => '', 'renamed' => (object) [], 'order' => ''],
		];
	}

	private static function names(array $rRows): array {
		return array_map(static fn(array $r): string => $r['category_name'], $rRows);
	}

	public function testWithoutATemplateTheListIsUnchanged(): void {
		$rRows = PortalCategoryTemplate::categories(self::CATEGORIES, [1, 2, 3, 4, 10, 11, 20], 'live', self::device(null));
		$this->assertSame(['UK', 'Italy', 'Malta', 'Adult'], self::names($rRows));
		$this->assertSame([], PortalCategoryTemplate::hiddenIds(self::device(null), 'live'));
		$this->assertSame(['', []], PortalCategoryTemplate::excludeHiddenSql([]));
	}

	public function testALineOnlySeesItsOwnCategoriesOfTheType(): void {
		$rRows = PortalCategoryTemplate::categories(self::CATEGORIES, [1, 3, 10], 'live', self::device(null));
		$this->assertSame(['UK', 'Malta'], self::names($rRows));
	}

	public function testTheTemplateHidesRenamesAndOrdersLiveCategories(): void {
		$rRows = PortalCategoryTemplate::categories(self::CATEGORIES, [1, 2, 3, 4], 'live', self::device(self::layout()));
		$this->assertSame(['Malta TV', 'UK', 'Adult'], self::names($rRows));
		$this->assertSame([3, 1, 4], array_map(static fn(array $r): int => (int) $r['id'], $rRows));
		$this->assertArrayNotHasKey('category_id', $rRows[0]);
		$this->assertSame(1, $rRows[2]['is_adult'], 'the adult flag is kept');
	}

	public function testMoviesAndSeriesUseTheirOwnSections(): void {
		$rDevice = self::device(self::layout());
		$this->assertSame(['Kids', 'Films'], self::names(PortalCategoryTemplate::categories(self::CATEGORIES, [10, 11, 20], 'movie', $rDevice)));
		$this->assertSame([], PortalCategoryTemplate::categories(self::CATEGORIES, [10, 11, 20], 'series', $rDevice));
	}

	public function testHiddenIdsPerItemType(): void {
		$rDevice = self::device(self::layout());
		$this->assertSame([2], PortalCategoryTemplate::hiddenIdsForTypes($rDevice, ['live', 'created_live']));
		$this->assertSame([], PortalCategoryTemplate::hiddenIdsForTypes($rDevice, ['movie']));
		$this->assertSame([20], PortalCategoryTemplate::hiddenIds($rDevice, 'series'));
		$this->assertTrue(PortalCategoryTemplate::isHidden($rDevice, 'live', '2'));
		$this->assertFalse(PortalCategoryTemplate::isHidden($rDevice, 'live', '*'));
		$this->assertFalse(PortalCategoryTemplate::isHidden($rDevice, 'live', 1));
	}

	public function testAnItemStaysWhileAnyOfItsCategoriesIsVisible(): void {
		$this->assertTrue(PortalCategoryTemplate::itemVisible([2, 3], [2]));
		$this->assertFalse(PortalCategoryTemplate::itemVisible([2], [2]));
		$this->assertTrue(PortalCategoryTemplate::itemVisible([], [2]));
		$this->assertTrue(PortalCategoryTemplate::itemVisible(null, [2]));
		$this->assertTrue(PortalCategoryTemplate::itemVisible([2], []));
	}

	public function testTheSqlConditionDropsOnlyStreamsWhoseCategoriesAreAllHidden(): void {
		$rDb = new TestDb();
		$rDb->exec('CREATE TABLE `xcdm_tpl_streams` (`id` INT, `category_id` TEXT NULL)');
		$rDb->exec("INSERT INTO `xcdm_tpl_streams` VALUES (1, '[1]'), (2, '[2]'), (3, '[2,3]'), (4, '[]'), (5, NULL), (6, '[2,5]'), (7, '[5]')");
		[$rSql, $rBinds] = PortalCategoryTemplate::excludeHiddenSql([2, 5]);
		$this->assertTrue($rDb->query('SELECT `id` FROM `xcdm_tpl_streams` WHERE ' . $rSql . ' ORDER BY `id`', ...$rBinds));
		$rIDs = array_map(static fn(array $r): int => (int) $r['id'], $rDb->get_raw_rows());
		$this->assertSame([1, 3, 4, 5], $rIDs);
	}

	public function testThePortalUsesTheTemplateInEveryList(): void {
		$rHandler = file_get_contents(__DIR__ . '/../../src/Ministra/PortalHandler.php');
		$this->assertSame(6, substr_count($rHandler, 'PortalCategoryTemplate::categories('), 'live genres, movie and series categories and genre lists, the VOD-only categories');
		$rPortal = file_get_contents(__DIR__ . '/../../src/Ministra/portal.php');
		$this->assertStringContainsString('use XcVm\\Ministra\\PortalCategoryTemplate;', $rPortal);
		$this->assertStringContainsString('PortalCategoryTemplate::hiddenIdsForTypes(', $rPortal);
		$this->assertStringContainsString('PortalCategoryTemplate::excludeHiddenSql(', $rPortal);
		$this->assertStringContainsString('PortalCategoryTemplate::itemVisible(', $rPortal);
	}
}
