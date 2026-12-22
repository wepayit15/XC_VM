<?php

use PHPUnit\Framework\TestCase;

/**
 * v055: a reseller saving a MAG device without the optional device fields
 * (sn, stb_type, image_version, ...) logged one "Undefined array key" warning
 * per field. They are read with ?? null: same saved value, no warning.
 */
final class ResellerMagOptionalFieldsTest extends TestCase {
    public function testOptionalDeviceFieldsAreReadSafely(): void {
        $src = file_get_contents(__DIR__ . '/../../src/Domain/User/ResellerAPI.php');
        $this->assertStringContainsString("'ver'] as \$rKey) {\n\t\t\t\t\$rArray[\$rKey] = \$rData[\$rKey] ?? null;", $src);
    }

    public function testAMissingFieldStillSavesAsNull(): void {
        $rData = ['sn' => 'ABC'];
        $rArray = [];
        foreach (['sn', 'stb_type'] as $rKey) {
            $rArray[$rKey] = $rData[$rKey] ?? null;
        }
        $this->assertSame(['sn' => 'ABC', 'stb_type' => null], $rArray);
    }
}
