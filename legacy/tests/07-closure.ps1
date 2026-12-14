$ErrorActionPreference='Stop'
function f { param([scriptblock]$x) & $x }
$sb = { 'A' }.GetNewClosure()
& $sb
f { 'B' }.GetNewClosure()
$list = New-Object System.Collections.Generic.List[object]
$list.Add({ 'C' }.GetNewClosure())
& $list[0]
Write-Output 'CLOSURE_OK'
