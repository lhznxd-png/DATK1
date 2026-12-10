# Kiem thu web app mau: chay cac kich ban health / hang / crash / stop
# va so sanh voi restart policy mac dinh cua Docker.
# Cach chay (tu thu muc goc du an):
#   powershell -ExecutionPolicy Bypass -File scripts\test_webapp.ps1
# Container "webapp" phai dang chay: docker compose up -d --build

param(
    [string]$Url = "http://localhost:5000",
    [string]$Container = "webapp",
    [int]$Timeout = 3
)

$dockerBin = "C:\Program Files\Docker\Docker\resources\bin"
if ((Test-Path $dockerBin) -and ($env:Path -notlike "*$dockerBin*")) { $env:Path += ";$dockerBin" }

function Get-Health {
    # Tra ve: OK / TIMEOUT / KHONG_KET_NOI / HTTP_<ma>
    $out = curl.exe -s -o NUL -w "%{http_code}" -m $Timeout "$Url/health"
    switch ($LASTEXITCODE) {
        0       { if ($out -eq "200") { "OK" } else { "HTTP_$out" } }
        28      { "TIMEOUT" }
        { $_ -in 7, 52, 56 } { "KHONG_KET_NOI" }   # 52/56: Docker Desktop nhan ket noi nhung container da chet
        default { "LOI_CURL_$LASTEXITCODE" }
    }
}

function Get-State {
    docker inspect $Container --format "{{.State.Status}} exit={{.State.ExitCode}} restarts={{.RestartCount}}"
}

function Write-Step($name, $expectHealth, $expectState) {
    $h = Get-Health; $s = Get-State
    $pass = ($h -eq $expectHealth) -and ($s -like "$expectState*")
    $tag = if ($pass) { "[PASS]" } else { "[FAIL]" }
    "{0} {1,-34} health={2,-14} container={3}" -f $tag, $name, $h, $s
    $script:results += [pscustomobject]@{ Kich_ban = $name; Health = $h; Container = $s; Ket_qua = $tag }
}

function Reset-App {
    docker update --restart no $Container | Out-Null
    docker restart $Container | Out-Null
    for ($i = 0; $i -lt 20; $i++) { if ((Get-Health) -eq "OK") { return }; Start-Sleep -Milliseconds 500 }
}

$results = @()
"=== Kiem thu web app ($Url, container '$Container', timeout ${Timeout}s) ==="

Reset-App
Write-Step "1. Binh thuong" "OK" "running"

curl.exe -s -m 1 "$Url/hang" | Out-Null
Write-Step "2. Sau /hang" "TIMEOUT" "running"
Reset-App

curl.exe -s -m 2 "$Url/crash" | Out-Null; Start-Sleep 2
Write-Step "3. Sau /crash" "KHONG_KET_NOI" "exited exit=1"
Reset-App

$t = Measure-Command { docker stop $Container | Out-Null }
Write-Step "4. docker stop" "KHONG_KET_NOI" "exited exit=0"
"       (docker stop mat {0:N1}s - phai nhanh, khong doi 10s)" -f $t.TotalSeconds
Reset-App

"`n=== So sanh: restart policy 'unless-stopped' cua Docker ==="
docker update --restart unless-stopped $Container | Out-Null
curl.exe -s -m 2 "$Url/crash" | Out-Null; Start-Sleep 4
Write-Step "5. /crash + unless-stopped" "OK" "running"
curl.exe -s -m 1 "$Url/hang" | Out-Null; Start-Sleep 10
Write-Step "6. /hang + unless-stopped (10s)" "TIMEOUT" "running"
Reset-App

"`n=== Tong ket ==="
# In gon tung dong de khong bi cat khi cua so terminal hep
foreach ($r in $results) { "{0} {1} -> {2}" -f $r.Ket_qua, $r.Kich_ban, $r.Health }
$pass = @($results | Where-Object Ket_qua -eq "[PASS]").Count
"`nKET QUA: $pass/$($results.Count) kich ban PASS"
"Ket luan: restart policy cua Docker cuu duoc crash nhung KHONG cuu duoc hang -> can chuong trinh giam sat."
