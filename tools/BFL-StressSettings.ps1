$ErrorActionPreference='Stop'
foreach ($pair in 'quickfilter_advanced filters','quickfilter_excluded filters-narrow','friends_headers_i18n performance','friends_headers_i18n resize','friends_headers_i18n skin-tabs') {
    $profile,$variant=$pair.Split(' ')
    & "$PSScriptRoot/BFL-UISimCapture.ps1" -Profile $profile -Scenario settings_feedback -Variant $variant -StressCount 600 -InterfaceStyle modern
}