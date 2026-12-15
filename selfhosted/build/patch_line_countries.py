#!/usr/bin/env python3
"""XC_DM v012: per-line Allowed Countries (several countries per line).

New column `lines`.`allowed_countries` (JSON list of ISO codes, NULL = none).
When a line has a list, the viewer's country must be in it and the global
Settings -> Streaming -> Allowed Countries is skipped for that line, exactly as
Forced Country already does. Forced Country keeps working unchanged (if both are
set, both must pass). Enforced at every place 2.7.4 checks countries: stream
auth, RTMP, player API, web player v1/v2 login.

Edits: helper class, the five checks, the line cache column list, the single
line / MAG / Enigma2 save paths, their three admin forms, database.sql and
migration 106 (up + down)."""
import sys, pathlib
R = pathlib.Path(sys.argv[1]) / 'src'
H = '\\XcVm\\Domain\\Line\\LineCountries'
n = 0

def sub(path, old, new, count=1):
    global n
    p = R / path
    s = p.read_text()
    if s.count(old) != count:
        sys.exit(f"MISMATCH {path}: {old[:70]!r} x{s.count(old)} (want {count})")
    p.write_text(s.replace(old, new)); n += count

# 1. Helper class
(R / 'Domain/Line/LineCountries.php').write_text('''<?php

namespace XcVm\\Domain\\Line;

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
''')
n += 1

# 2. The five country checks
FORCE_OLD = "$rForceCountry = !empty($rUserInfo['forced_country']);"
FORCE_NEW = "$rForceCountry = !empty($rUserInfo['forced_country']) || " + H + "::of($rUserInfo) !== [];"
COND_OLD = "$rForceCountry && $rUserInfo['forced_country'] != 'ALL' && $rCountryCode != $rUserInfo['forced_country']"
COND_NEW = (H + "::refuses($rUserInfo, (string) $rCountryCode) || (!empty($rUserInfo['forced_country']) && "
            "$rUserInfo['forced_country'] != 'ALL' && $rCountryCode != $rUserInfo['forced_country'])")
for f in ['Public/stream/auth.php', 'Domain/User/RtmpViewerAuth.php', 'Public/Controllers/Api/BaseApiController.php',
          'Public/Controllers/PlayerV2/PlayerLoginController.php', 'Public/Controllers/Player/PlayerLoginController.php']:
    sub(f, FORCE_OLD, FORCE_NEW)
    sub(f, COND_OLD, COND_NEW)

# 3. Line cache keeps the column (the cache engine selects a fixed column list)
sub('Cli/CronJobs/CacheEngineCronJob.php', "`isp_desc`, `forced_country`, `bypass_ua`", "`isp_desc`, `forced_country`, `allowed_countries`, `bypass_ua`")

# 4. Save paths: single line, MAG, Enigma2
sub('Domain/Line/LineService.php',
    "\n\t\t\t$rArray['allowed_outputs'] = '[' . implode(',', array_map('intval', $rOutputs)) . ']';\n",
    "\n\t\t\t$rArray['allowed_outputs'] = '[' . implode(',', array_map('intval', $rOutputs)) . ']';\n"
    "\t\t\t$rArray['allowed_countries'] = " + H + "::encode($rData['allowed_countries'] ?? null);\n")
for f in ['Domain/Device/MagService.php', 'Domain/Device/EnigmaService.php']:
    sub(f, "\t\t\t$rUserArray['allowed_outputs'] = '[' . implode(',', [1, 2]) . ']';\n",
        "\t\t\t$rUserArray['allowed_outputs'] = '[' . implode(',', [1, 2]) . ']';\n"
        "\t\t\t$rUserArray['allowed_countries'] = " + H + "::encode($rData['allowed_countries'] ?? null);\n")

# 5. Forms: a multi-select right after Forced Country
TIP = ("Viewers on this line can only play from these countries. Replaces the global "
       "Allowed Countries (Settings &gt; Streaming) for this line. Leave empty to use the global list.")
def block(var):
    return ('''
                            <div class="col-md-12">
                                <label class="form-label" for="allowed_countries">Allowed Countries <i title="''' + TIP + '''" class="icon-base ti tabler-help-circle text-secondary"></i></label>
                                <select name="allowed_countries[]" id="allowed_countries" class="form-select" multiple="multiple" data-placeholder="Global list (Settings)">
                                    <?php $rLineCountries = ''' + H + '''::of($rIsEdit ? (array) ''' + var + ''' : []); foreach (GeoReference::countries() as $rCountry): if ((string) $rCountry['id'] === '') { continue; } ?>
                                        <option value="<?= htmlspecialchars((string) $rCountry['id'], ENT_QUOTES); ?>" <?= in_array((string) $rCountry['id'], $rLineCountries, true) ? 'selected' : ''; ?>><?= htmlspecialchars((string) $rCountry['name'], ENT_QUOTES); ?></option>
                                    <?php endforeach; ?>
                                </select>
                                <script>
                                document.addEventListener('DOMContentLoaded', function () {
                                    var $ = window.jQuery;
                                    if (!$ || !$.fn.select2) { return; }
                                    var $s = $('#allowed_countries'), $p = $s.closest('.tab-pane');
                                    $s.select2({ width: '100%', placeholder: 'Global list (Settings)', dropdownParent: $p.length ? $p : $(document.body) });
                                });
                                </script>
                            </div>''')
for f, var in [('Public/Views/admin/line.php', '$rLine'), ('Public/Views/admin/mag.php', '$rUser'), ('Public/Views/admin/enigma.php', '$rUser')]:
    p = R / f
    s = p.read_text()
    tag = '<select name="forced_country" id="forced_country" class="form-select">'
    if s.count(tag) != 1 or 'id="allowed_countries"' in s:
        sys.exit(f"MISMATCH {f} forced_country select")
    i = s.index(tag)
    j = s.index('</select>', i)
    k = s.index('</div>', j) + len('</div>')
    s = s[:k] + block(var) + s[k:]
    p.write_text(s); n += 1

# 6. Schema: fresh installs + migration 106
p = R / 'bin/install/database.sql'
s = p.read_text()
t = s.index('CREATE TABLE IF NOT EXISTS `lines` (')
e = s.index(') ENGINE', t)
col = "  `forced_country` varchar(3) COLLATE utf8_unicode_ci DEFAULT NULL,\n"
if s[t:e].count(col) != 1:
    sys.exit("MISMATCH database.sql lines table")
k = s.index(col, t) + len(col)
s = s[:k] + "  `allowed_countries` varchar(1024) COLLATE utf8_unicode_ci DEFAULT NULL,\n" + s[k:]
p.write_text(s); n += 1
(R / 'migrations/database/up/106_add_line_allowed_countries.sql').write_text(
    "ALTER TABLE `lines` ADD COLUMN IF NOT EXISTS `allowed_countries` varchar(1024) COLLATE utf8_unicode_ci DEFAULT NULL AFTER `forced_country`;\n")
(R / 'migrations/database/down/106_add_line_allowed_countries.sql').write_text(
    "ALTER TABLE `lines` DROP COLUMN IF EXISTS `allowed_countries`;\n")
n += 2
print(f"ALL OK ({n} edits)")
