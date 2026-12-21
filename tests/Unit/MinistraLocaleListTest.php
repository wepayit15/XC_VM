<?php

use PHPUnit\Framework\TestCase;

/**
 * The MAG portal's locale list (get_locales) overwrote $rSelected inside its
 * loop, so from the second entry on it indexed an int ("Trying to access array
 * offset on int", seen on MAIN 21 Dec 05:40 UTC) and only the first locale could
 * ever show as selected. Fix from XC_VM 2.8.0 895d5725 (that hunk only).
 */
final class MinistraLocaleListTest extends TestCase {
    private function src(): string {
        return file_get_contents(__DIR__ . '/../../src/Ministra/PortalHandler.php');
    }

    public function testLoopNoLongerOverwritesTheDeviceRow(): void {
        $this->assertStringNotContainsString('$rSelected = $rSelected["locale"] == $code', $this->src());
        $this->assertStringContainsString('"selected" => ($rSelected["locale"] ?? null) == $code ? 1 : 0', $this->src());
    }

    public function testSelectionLogicMarksTheDevicesLocale(): void {
        $rSelected = ['locale' => 'it_IT.utf8'];
        $locales = ['English' => 'en_GB.utf8', 'Italiano' => 'it_IT.utf8', 'Malti' => 'mt_MT.utf8'];
        $rOutput = [];
        foreach ($locales as $country => $code) {
            $rOutput[] = ['label' => $country, 'value' => $code, 'selected' => ($rSelected['locale'] ?? null) == $code ? 1 : 0];
        }
        $this->assertSame([0, 1, 0], array_column($rOutput, 'selected'));
        $rSelected = false; // device row not found
        $this->assertSame(0, (($rSelected['locale'] ?? null) == 'en_GB.utf8') ? 1 : 0);
    }
}
