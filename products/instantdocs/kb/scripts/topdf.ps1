param([string[]]$Files)
$w = New-Object -ComObject Word.Application; $w.Visible = $false; $w.DisplayAlerts = 0
foreach ($f in $Files) { $p = (Resolve-Path $f).Path; $d = $w.Documents.Open($p, $false, $true); $d.ExportAsFixedFormat(($p -replace '\.docx$', '.pdf'), 17); $d.Close(0); Write-Output "pdf: $p" }
$w.Quit()
