<?php if (!empty($rUserInfo['can_set_forced_country'])):
    // XC_DM v067: the countries the line may play from (several), chosen from the
    // global Allowed Countries only. A package with a forced country decides alone.
    $rPackageCountry = strtoupper(trim((string) ($rForcedCountryPackage ?? '')));
    $rChoosable = \XcVm\Domain\Line\ForcedCountryPolicy::choosable();
    $rCountryNames = \XcVm\Core\Reference\GeoReference::countryCodes();
    $rCurrentList = \XcVm\Domain\Line\LineCountries::of(is_array($rLine ?? null) ? $rLine : []);
    $rCurrentForced = strtoupper(trim((string) ($rForcedCountryLine ?? '')));
    if ($rCurrentList === [] && $rCurrentForced !== '' && $rCurrentForced !== 'ALL') {
        $rCurrentList = [$rCurrentForced];
    }
    $rPackageHelp = $language::get('forced_country_package_help');
    $rOptionalHelp = 'Optional. Viewers can only play from the countries chosen. Leave empty to allow all of: ' . implode(', ', array_map(fn($rC) => $rCountryNames[$rC] ?? $rC, $rChoosable)) . '.';
    $rScriptJsonFlags = JSON_UNESCAPED_UNICODE | JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT;
?>
<div class="mb-6">
    <label class="form-label" for="allowed_countries">Countries</label>
    <input type="hidden" name="allowed_countries_present" id="allowed_countries_present" value="<?= $rPackageCountry !== '' ? '' : '1'; ?>">
    <select name="allowed_countries[]" id="allowed_countries" class="form-select" multiple="multiple" data-placeholder="All allowed countries" <?= $rPackageCountry !== '' ? 'disabled' : ''; ?>>
        <?php foreach ($rChoosable as $rCode): ?>
            <option value="<?= htmlspecialchars($rCode, ENT_QUOTES); ?>" <?= ($rPackageCountry !== '' ? $rPackageCountry === $rCode : in_array($rCode, $rCurrentList, true)) ? 'selected' : ''; ?>><?= htmlspecialchars($rCountryNames[$rCode] ?? $rCode, ENT_QUOTES); ?></option>
        <?php endforeach; ?>
    </select>
    <div class="form-text" id="forced_country_help"><?= htmlspecialchars($rPackageCountry !== '' ? $rPackageHelp : $rOptionalHelp, ENT_QUOTES); ?></div>
</div>
<script>
var resellerForcedCountryPackageHelp = <?= json_encode($rPackageHelp, $rScriptJsonFlags); ?>;
var resellerForcedCountryOptionalHelp = <?= json_encode($rOptionalHelp, $rScriptJsonFlags); ?>;
var resellerCountriesCurrent = <?= json_encode($rCurrentList, $rScriptJsonFlags); ?>;
window.updateResellerForcedCountry = function(packageCountry, currentCountry) {
    var field = document.getElementById('allowed_countries');
    var present = document.getElementById('allowed_countries_present');
    if (!field) { return; }
    packageCountry = String(packageCountry || '').toUpperCase();
    var want = packageCountry ? [packageCountry] : resellerCountriesCurrent;
    Array.prototype.forEach.call(field.options, function(option) { option.selected = want.indexOf(option.value) !== -1; });
    field.disabled = packageCountry !== '';
    if (present) { present.value = packageCountry ? '' : '1'; }
    if (window.jQuery && window.jQuery.fn.select2) { window.jQuery(field).trigger('change'); }
    document.getElementById('forced_country_help').textContent = packageCountry
        ? resellerForcedCountryPackageHelp
        : resellerForcedCountryOptionalHelp;
};
// jQuery and Select2 load after this form (page footer): start once the page is ready,
// as the admin line form does. Without Select2 the plain list still works (Ctrl-click).
document.addEventListener('DOMContentLoaded', function() {
    var $ = window.jQuery;
    if (!$) { return; }
    var $f = $('#allowed_countries');
    $f.on('change', function() { if (!this.disabled) { resellerCountriesCurrent = $(this).val() || []; } });
    if ($.fn.select2) {
        $f.select2({ width: '100%', placeholder: $f.data('placeholder'), closeOnSelect: false, dropdownParent: $f.closest('.tab-pane').length ? $f.closest('.tab-pane') : $(document.body) });
    }
});
</script>
<?php endif; ?>
