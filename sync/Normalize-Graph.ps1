$ErrorActionPreference = 'Stop'
[Console]::InputEncoding = New-Object Text.UTF8Encoding($false)
[Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)
function Sort-JsonValue($value) {
    if ($null -eq $value) { return $null }
    if ($value -is [System.Management.Automation.PSCustomObject]) {
        $ordered = [ordered]@{}
        foreach ($property in ($value.PSObject.Properties | Sort-Object Name)) { $ordered[$property.Name] = Sort-JsonValue $property.Value }
        return $ordered
    }
    if ($value -is [array]) { return ,@($value | ForEach-Object { Sort-JsonValue $_ }) }
    return $value
}
try {
    $raw = [Console]::In.ReadToEnd()
    if ($raw -match '(?m)^(<<<<<<<|=======|>>>>>>>)') { throw 'В графе остались строки конфликта Git.' }
    $graph = $raw | ConvertFrom-Json
    if ($graph.format -ne 'graphs-plus') { throw 'Некорректный формат графа.' }
    $graph.PSObject.Properties.Remove('camera')
    if ($graph.options) {
        foreach ($name in @($graph.options.PSObject.Properties.Name)) {
            if ($name -eq 'scale' -or $name -eq 'close' -or $name.StartsWith('collapse-')) { $graph.options.PSObject.Properties.Remove($name) }
        }
    }
    [Console]::WriteLine(((Sort-JsonValue $graph) | ConvertTo-Json -Depth 100 -Compress))
} catch {
    [Console]::Error.WriteLine('Граф не отправлен: ' + $_.Exception.Message)
    exit 1
}
