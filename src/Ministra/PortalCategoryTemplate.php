<?php

namespace XcVm\Ministra;

use XcVm\Domain\Stream\CategoryTemplateService;

/**
 * XC_DM v056: category templates on the MAG (Ministra) portal.
 *
 * A line's category template (`lines.custom_data`) already shapes what the apps
 * get from the Xtream API: categories are hidden, renamed and reordered, and a
 * channel whose categories are all hidden is left out. The portal ignored it.
 * This applies the same rules, through the same CategoryTemplateService
 * functions, to the portal's category lists and item lists.
 *
 * Channels are not reordered: their numbers stay as they are, as in the apps.
 * A line without a template takes none of these paths (every method returns
 * its input, or no extra condition), so its portal is unchanged.
 */
final class PortalCategoryTemplate {
	/** Portal category type / item type => template type. */
	private const TYPES = [
		'live' => 'live',
		'created_live' => 'live',
		'radio_streams' => 'radio',
		'radio' => 'radio',
		'movie' => 'movie',
		'series' => 'series',
	];

	/** Template type => custom_data section. */
	private const SECTIONS = [
		'live' => 'live_cat',
		'radio' => 'radio_cat',
		'movie' => 'vod_cat',
		'series' => 'series_cat',
	];

	/** The device's template layout, or null when its line has none. */
	private static function layout(?array $rDevice): ?array {
		return CategoryTemplateService::parseCustomData($rDevice['custom_data'] ?? null);
	}

	/**
	 * Category ids the template hides for one portal type ('live', 'movie',
	 * 'series', 'radio' or an item type such as 'created_live').
	 *
	 * @return int[]
	 */
	public static function hiddenIds(?array $rDevice, string $rType): array {
		$rTemplateType = self::TYPES[$rType] ?? null;
		if ($rTemplateType === null || self::layout($rDevice) === null) {
			return [];
		}
		$rConfig = CategoryTemplateService::getCustomCategoryConfig($rDevice['custom_data'], $rTemplateType);
		return array_values(array_unique(array_map('intval', $rConfig['hide_ids'] ?? [])));
	}

	/**
	 * Hidden category ids for every item type of one getItems() call.
	 *
	 * @param string[] $rTypes
	 * @return int[]
	 */
	public static function hiddenIdsForTypes(?array $rDevice, array $rTypes): array {
		$rHidden = [];
		foreach (array_unique(array_map(static fn($rType): string => self::TYPES[$rType] ?? '', $rTypes)) as $rTemplateType) {
			if ($rTemplateType !== '') {
				$rHidden = array_merge($rHidden, self::hiddenIds($rDevice, $rTemplateType));
			}
		}
		return array_values(array_unique($rHidden));
	}

	/**
	 * Is this requested category hidden by the template? ("*" and empty are not.)
	 */
	public static function isHidden(?array $rDevice, string $rType, mixed $rCategoryID): bool {
		if ($rCategoryID === null || $rCategoryID === '' || $rCategoryID === '*' || !is_numeric($rCategoryID)) {
			return false;
		}
		return in_array((int) $rCategoryID, self::hiddenIds($rDevice, $rType), true);
	}

	/**
	 * The portal's category list for one type: the categories of that type the
	 * line may see, with the template's hiding, names and order applied.
	 *
	 * @param array $rCategories   All categories (portal's $rCategories rows: id, category_type, category_name, ...).
	 * @param array $rCategoryIDs  Category ids the line's bouquets reach.
	 * @param string $rType        'live', 'movie' or 'series'.
	 * @return array Rows of that type, in display order.
	 */
	public static function categories(array $rCategories, array $rCategoryIDs, string $rType, ?array $rDevice): array {
		$rRows = [];
		foreach ($rCategories as $rCategory) {
			if (($rCategory['category_type'] ?? null) == $rType && in_array($rCategory['id'], $rCategoryIDs)) {
				$rRows[] = $rCategory;
			}
		}

		$rTemplateType = self::TYPES[$rType] ?? null;
		if ($rTemplateType === null || self::layout($rDevice) === null) {
			return $rRows;
		}

		$rKeyed = [];
		foreach ($rRows as $rRow) {
			$rRow['category_id'] = (int) $rRow['id'];
			$rKeyed[] = $rRow;
		}
		$rOut = CategoryTemplateService::applyCustomDataToCategories($rKeyed, $rDevice['custom_data'], self::SECTIONS[$rTemplateType]);
		foreach ($rOut as &$rRow) {
			unset($rRow['category_id']);
		}
		unset($rRow);
		return $rOut;
	}

	/**
	 * SQL condition that leaves out a stream whose categories are all hidden
	 * (one with any visible category, or with none, stays), and its binds.
	 * Empty when nothing is hidden.
	 *
	 * @param int[] $rHidden
	 * @return array{0: string, 1: array}
	 */
	public static function excludeHiddenSql(array $rHidden, string $rColumn = '`category_id`'): array {
		$rHidden = array_values(array_unique(array_map('intval', $rHidden)));
		if ($rHidden === []) {
			return ['', []];
		}
		$rParts = [];
		foreach ($rHidden as $rID) {
			$rParts[] = "IFNULL(JSON_CONTAINS(" . $rColumn . ", ?, '\$'), 0)";
		}
		$rLength = 'IFNULL(JSON_LENGTH(' . $rColumn . '), 0)';
		$rSql = '(' . $rLength . ' = 0 OR ' . $rLength . ' > (' . implode(' + ', $rParts) . '))';
		return [$rSql, array_map('strval', $rHidden)];
	}

	/**
	 * Does an item (series, ...) with these categories stay visible?
	 * One with no category, or with any category not hidden, does.
	 *
	 * @param mixed $rItemCategories Decoded category id list.
	 * @param int[] $rHidden
	 */
	public static function itemVisible(mixed $rItemCategories, array $rHidden): bool {
		if ($rHidden === [] || !is_array($rItemCategories) || $rItemCategories === []) {
			return true;
		}
		foreach ($rItemCategories as $rID) {
			if (!in_array((int) $rID, $rHidden, true)) {
				return true;
			}
		}
		return false;
	}
}
