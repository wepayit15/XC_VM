<?php

use PHPUnit\Framework\TestCase;

/**
 * XC_DM v063: a "play_channel" MAG event plays the chosen stream. The panel
 * queues the stream id; the STB plays the channel with that number in its
 * list (watchdog.js: getIdxByNumber), so the portal sends the device's number.
 */
class MagPlayChannelNumberTest extends TestCase {
	private function src(string $rPath): string {
		return (string) file_get_contents(__DIR__ . '/../../src/' . $rPath);
	}

	public function testTheStbLooksTheChannelUpByNumber(): void {
		$this->assertMatchesRegularExpression('/case "play_channel":[\s\S]{0,200}getIdxByNumber\(parseInt\(data\.msg\)\)/', $this->src('Ministra/watchdog.js'));
	}

	public function testGetEventsSendsTheDevicesNumberForTheStream(): void {
		$rHandler = $this->src('Ministra/PortalHandler.php');
		$this->assertMatchesRegularExpression('/\$rEvents\["event"\] == "play_channel"[\s\S]{0,120}channelNumber\(\(int\) \$rEvents\["msg"\]\)/', $rHandler);
		// The number goes into the event sent, before the msg is built.
		$this->assertLessThan(strpos($rHandler, '"msg" => $rEvents["msg"]'), strpos($rHandler, 'channelNumber((int) $rEvents["msg"])'));
	}

	public function testChannelNumberIsThePlaceInTheFullListGetItemsNumbers(): void {
		$rPortal = $this->src('Ministra/portal.php');
		// The full list (get_all_channels) is getItems(live, no category, no fav, default order, ..., 0, 0).
		$this->assertStringContainsString('getItems(["live", "created_live"], null, null, null, null, null, 0, 0, null, true)', $rPortal);
		// The ids come in the same WHERE and ORDER as the numbered list.
		$this->assertMatchesRegularExpression('/if \(\$rIdsOnly\) \{[\s\S]{0,300}"SELECT `id` FROM `streams` " \. \$rWhereString \. " ORDER BY " \. \$rOrder/', $rPortal);
		$this->assertStringContainsString('return $rPos === false ? null : $rPos + 1;', $rPortal);
	}

	/** The watchdog request loads no categories (only the list actions do): channelNumber loads them. */
	public function testChannelNumberLoadsTheCategoriesTheWatchdogRequestLacks(): void {
		$rPortal = $this->src('Ministra/portal.php');
		$this->assertMatchesRegularExpression('/function channelNumber\(int \$rStreamID\): \?int \{\s*global \$rCategories;[\s\S]{0,250}CacheReader::get\("categories"\)/', $rPortal);
		$this->assertMatchesRegularExpression('/channelNumber\(\(int\) \$rEvents\["msg"\]\)[\s\S]{0,200}catch \(\\\\Throwable/', $this->src('Ministra/PortalHandler.php'));
	}
}
