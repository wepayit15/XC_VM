<?php

use PHPUnit\Framework\TestCase;

/**
 * XC_DM v047, from XC_VM 2.8.0 (eb9c36b6): stream, category, series and
 * provider names keep four-byte characters (emoji). Before, MariaDB stored
 * them as "?". The fresh-install schema and migration 108 must agree, and the
 * migration must change every column of each FULLTEXT index together.
 */
final class StreamNamesUtf8mb4Test extends TestCase {
	private const MB4 = 'CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci';
	private const COLUMNS = [
		'streams' => ['stream_display_name', 'stream_source', 'notes', 'channel_id'],
		'streams_series' => ['title', 'plot', 'cast', 'director'],
		'streams_categories' => ['category_name'],
		'providers_streams' => ['stream_display_name'],
	];

	private static function table(string $rTable): string {
		$rSql = (string) file_get_contents(MAIN_HOME . 'bin/install/database.sql');
		$rStart = strpos($rSql, 'CREATE TABLE IF NOT EXISTS `' . $rTable . '` (');
		self::assertNotFalse($rStart);
		return substr($rSql, $rStart, strpos($rSql, ') ENGINE', $rStart) - $rStart);
	}

	public function testTheFreshInstallSchemaUsesUtf8mb4ForEveryNameColumn(): void {
		foreach (self::COLUMNS as $rTable => $rColumns) {
			$rBody = self::table($rTable);
			foreach ($rColumns as $rColumn) {
				$this->assertMatchesRegularExpression('/`' . $rColumn . '` [a-z]+(\(\d+\))? ' . preg_quote(self::MB4, '/') . '/', $rBody, $rTable . '.' . $rColumn);
			}
		}
	}

	public function testTheMigrationChangesTheSameColumns(): void {
		$rMigration = (string) file_get_contents(MAIN_HOME . 'migrations/database/up/108_stream_names_utf8mb4.sql');
		foreach (self::COLUMNS as $rTable => $rColumns) {
			$this->assertStringContainsString('ALTER TABLE `' . $rTable . '`', $rMigration);
			foreach ($rColumns as $rColumn) {
				$this->assertStringContainsString('MODIFY COLUMN `' . $rColumn . '`', $rMigration, $rTable . '.' . $rColumn);
			}
		}
		$this->assertStringNotContainsString('import_source_hash', $rMigration, 'the ASCII import hash is left as it is');
	}

	public function testThereIsNoLossyDownMigration(): void {
		$this->assertFileDoesNotExist(MAIN_HOME . 'migrations/database/down/108_stream_names_utf8mb4.sql');
	}
}
