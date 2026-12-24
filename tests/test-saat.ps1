<#
    saat.ps1 regresyon testleri. Ek modül gerekmez:

        powershell -NoProfile -ExecutionPolicy Bypass -File tests\test-saat.ps1

    Her senaryo saat.ps1'in GERÇEK kodunu ayrı bir süreçte, kendi APPDATA'sı ile
    açar; ayarlarınıza ve çalışan saate dokunmaz. Senaryolar birlikte koşar, bu
    sırada ekranda birkaç saniyeliğine saat pencereleri görünür.
#>
param(
    [string]$Betik,
    [string]$Sadece = '*'   # yalnızca adı uyan senaryolar, ör. -Sadece 'konum-*'
)

$ErrorActionPreference = 'Stop'
if (-not $Betik) { $Betik = Join-Path (Split-Path -Parent $PSScriptRoot) 'saat.ps1' }
$Betik = (Resolve-Path $Betik).Path
$PsExe = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$Kok   = Join-Path ([IO.Path]::GetTempPath()) "saat-test-$PID"
$Utf8  = New-Object Text.UTF8Encoding $true
$SureSn = 30

# Senaryo gövdesi pencere çizildikten sonra betiğin kendi kapsamında çalışır.
$Yardimci = @'
function Beklenen { param([string]$Ad, [bool]$Kosul, $Gorulen)
    $satir = $(if ($Kosul) { "OK|$Ad" } else { "HATA|$Ad|gorulen: $Gorulen" })
    Add-Content -Path $env:SAAT_SONUC -Value $satir -Encoding UTF8
}
function Tetikle { param($Oge, $Olay)
    $a = New-Object System.Windows.Input.MouseEventArgs ([System.Windows.Input.Mouse]::PrimaryDevice, 0)
    $a.RoutedEvent = $Olay
    $Oge.RaiseEvent($a)
}
'@

$KonumVarsayilan = @'
$beklenen = [System.Windows.SystemParameters]::PrimaryScreenWidth - $win.ActualWidth - 28
Beklenen 'varsayilan konumda acilir' ([Math]::Abs($win.Left - $beklenen) -lt 1 -and $win.Top -eq 28) "$($win.Left),$($win.Top)"
'@

$Senaryolar = @(
    # Gezgin'deki "PowerShell ile çalıştır" betiği & ile açar: işlevler global değil,
    # betik kapsamındadır.
    @{ Ad = 'amp-ile-acilis'; Amp = $true; Govde = @'
$hedef = (Get-Ogesi 'MnuSehirUst').Items | Where-Object { [string]$_.Tag -eq 'tokyo' }
$hedef.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.MenuItem]::ClickEvent)))
Beklenen 'sehir secimi uygulanir' ($AdIst.Text -eq 'TOKYO' -and $script:Ayar.sehirUst -eq 'tokyo') $AdIst.Text
$isaretli = @((Get-Ogesi 'MnuSehirUst').Items | Where-Object { $_.IsChecked } | ForEach-Object { $_.Tag })
Beklenen 'yalniz secilen sehir isaretli' ($isaretli.Count -eq 1 -and $isaretli[0] -eq 'tokyo') ($isaretli -join ',')
Beklenen 'diger satir degismez' ($script:Ayar.sehirAlt -eq 'losangeles') $script:Ayar.sehirAlt
$d = Get-Ogesi 'BtnArti'
$s = Get-MevcutSablon
Tetikle $d ([System.Windows.Input.Mouse]::MouseEnterEvent)
Beklenen 'dugme uzerine gelince vurgulanir' ($d.Background -eq (Get-Firca $s.PlanButonHover)) $d.Background
Tetikle $d ([System.Windows.Input.Mouse]::MouseLeaveEvent)
Beklenen 'dugmeden cikinca vurgu kalkar' ($d.Background -eq (Get-Firca $s.PlanButonZemin)) $d.Background
Set-PlanModu $true
$once = $script:PlanUtc
Invoke-Tik $d
Beklenen 'arti dugmesi 15 dk ekler' (($script:PlanUtc - $once).TotalMinutes -eq 15) ($script:PlanUtc - $once)
Invoke-Tik (Get-Ogesi 'BtnCikis')
Beklenen 'cikis dugmesi plani kapatir' (-not $script:PlanModu) $script:PlanModu
'@ }

    @{ Ad = 'ilk-acilis';                                               Govde = $KonumVarsayilan }
    @{ Ad = 'konum-yarim';  Ayar = '{"sol":300}';                       Govde = $KonumVarsayilan }
    @{ Ad = 'konum-metin';  Ayar = '{"sol":"abc","ust":10}';            Govde = $KonumVarsayilan }
    @{ Ad = 'konum-dizi';   Ayar = '{"sol":[1,2],"ust":{"a":1}}';       Govde = $KonumVarsayilan }
    @{ Ad = 'konum-nan';    Ayar = '{"sol":"NaN","ust":10}';            Govde = $KonumVarsayilan }
    @{ Ad = 'konum-dev';    Ayar = '{"sol":1e300,"ust":10}';            Govde = $KonumVarsayilan }
    @{ Ad = 'konum-uzakta'; Ayar = '{"sol":-90000,"ust":-90000}';       Govde = $KonumVarsayilan }

    @{ Ad = 'konum-kenar'; Ayar = '{"sol":-6,"ust":200}'; Govde = @'
Beklenen 'kenardan az tasan konum korunur' ($win.Left -eq 0 -and $win.Top -eq 200) "$($win.Left),$($win.Top)"
'@ }
    @{ Ad = 'konum-gecerli'; Ayar = '{"sol":300,"ust":200}'; Govde = @'
Beklenen 'gecerli konum aynen uygulanir' ($win.Left -eq 300 -and $win.Top -eq 200) "$($win.Left),$($win.Top)"
'@ }

    @{ Ad = 'boyut-degisimi'; Ayar = '{"gorunum":"analog"}'; Govde = @'
$ekranG = [System.Windows.SystemParameters]::PrimaryScreenWidth
$ekranY = [System.Windows.SystemParameters]::PrimaryScreenHeight
$ilkSol = $win.Left
Set-Gorunum 'dijital'; $win.UpdateLayout()
Beklenen 'dijitale gecince sagdan tasmaz' ($win.Left + $win.ActualWidth -le $ekranG) ($win.Left + $win.ActualWidth)
Set-Gorunum 'analog'; $win.UpdateLayout()
Beklenen 'analoga donunce eski yerine gelir' ($win.Left -eq $ilkSol) $win.Left
$ust = $ekranY - $win.ActualHeight
Set-PencereKonumu -Sol 300 -Ust $ust
Set-PlanModu $true; $win.UpdateLayout()
Beklenen 'plan seridi alttan tasmaz' ($win.Top + $win.ActualHeight -le $ekranY) ($win.Top + $win.ActualHeight)
Set-PlanModu $false; $win.UpdateLayout()
Beklenen 'plan kapaninca eski yerine gelir' ($win.Top -eq $ust) $win.Top
'@ }

    @{ Ad = 'saat-gecisi'; Ayar = '{"sehirUst":"london","sehirAlt":"newyork"}'; Govde = @'
foreach ($c in @(@('2027-10-31T00:10:00Z', '00:15'), @('2027-10-31T00:50:00Z', '01:00'),
                 @('2027-10-31T01:10:00Z', '01:15'), @('2027-03-28T00:50:00Z', '01:00'),
                 @('2027-06-01T12:00:00Z', '12:00'), @('2027-06-01T12:00:01Z', '12:15'))) {
    Reset-PlanZamani -Simdi ([DateTime]::Parse($c[0], $null, 'RoundtripKind'))
    $g = $script:PlanUtc.ToString('HH:mm')
    Beklenen "simdi $($c[0]) -> $($c[1]) utc" ($g -eq $c[1]) $g
}
'@ }

    @{ Ad = 'ekran-degisimi'; Ayar = '{"sol":300,"ust":200}'; Govde = @'
$bosalt = { $win.Dispatcher.Invoke([Action]{ }, [System.Windows.Threading.DispatcherPriority]::Background) }
function Kayit { $k = Get-Content $AyarDosya -Raw -Encoding UTF8 | ConvertFrom-Json; "$($k.sol),$($k.ust)" }
function Yer { "$($win.Left),$($win.Top)" }
$degisti = { $script:EkranIzleyici.Invoke($null, [EventArgs]::Empty); & $bosalt }
$varsayilan = "$([System.Windows.SystemParameters]::PrimaryScreenWidth - $win.ActualWidth - 28),28"

& $degisti
Beklenen 'gorunen pencere yerinde kalir' ((Yer) -eq '300,200') (Yer)

# Ekranın çıkarılmasını taklit et: x < 1000 bölgesi hiçbir ekranda değil.
$asil = ${function:Get-EkranSiniri}
${function:script:Get-EkranSiniri} = { param([double]$Sol, [double]$Ust) if ($Sol -ge 1000) { & $asil -Sol $Sol -Ust $Ust } }
& $degisti
Beklenen 'ekran cikinca saat gorunur yere gelir' ((Yer) -eq $varsayilan) (Yer)
Save-Ayarlar -Ayar $script:Ayar   # bu sırada tema vb. değişirse
Beklenen 'ekran yokken kayitli konum korunur' ((Kayit) -eq '300,200') (Kayit)

${function:script:Get-EkranSiniri} = $asil
& $degisti
Beklenen 'ekran geri gelince saat eski yerine doner' ((Yer) -eq '300,200') (Yer)

# Kullanıcı ekran yokken saati taşırsa yeni yer geçerlidir.
$script:surukle = @{ mx = 0; my = 0; sol = 300.0; ust = 200.0 }
Set-PencereKonumu -Sol 1200 -Ust 300
Complete-Surukleme
& $degisti
Beklenen 'elle tasinan yer eskisinin yerine gecer' ((Yer) -eq '1200,300' -and (Kayit) -eq '1200,300') "$(Yer) / $(Kayit)"
'@ }

    @{ Ad = 'surukleme'; Ayar = '{"sol":300,"ust":200}'; Govde = @'
$script:surukle = @{ mx = 0; my = 0; sol = 300.0; ust = 200.0 }
Set-PencereKonumu -Sol 420 -Ust 260
Tetikle $win ([System.Windows.Input.Mouse]::LostMouseCaptureEvent)
$k = Get-Content $AyarDosya -Raw -Encoding UTF8 | ConvertFrom-Json
Beklenen 'yakalama kaybolunca konum kaydedilir' ($k.PSObject.Properties.Name -contains 'sol' -and $k.sol -eq 420 -and $k.ust -eq 260) ($k | ConvertTo-Json -Compress)
Beklenen 'surukleme biter' ($null -eq $script:surukle) $script:surukle
'@ }

    @{ Ad = 'seffaf-zemin'; Govde = @'
foreach ($ad in @($SABLONLAR.Keys)) {
    Set-Sablon $ad; Set-ArkaPlan 'yok'
    $a = $Kapsul.Background.Color.A
    # Alfa 0 pikselde Windows tıklamayı alttaki pencereye geçirir.
    Beklenen "$ad`: seffaf zemin tiklanabilir ve gorunmez" ($a -ge 1 -and $a -le 3) $a
}
'@ }

    # Fareye dokunmamak için aynı yoklama F24 tuşuyla sınanıyor.
    @{ Ad = 'kisa-tiklama'; Govde = @'
Add-Type -Namespace Test -Name Tus -MemberDefinition '[DllImport("user32.dll")] public static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);'
[void](Read-TusDurumu 0x87)
$yakalanan = 0
for ($i = 0; $i -lt 20; $i++) {
    [Test.Tus]::keybd_event(0x87, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 15
    [Test.Tus]::keybd_event(0x87, 0, 2, [UIntPtr]::Zero); Start-Sleep -Milliseconds 15
    if ((Read-TusDurumu 0x87).Basildi) { $yakalanan++ }
}
Beklenen 'iki yoklama arasindaki kisa basis yakalanir' ($yakalanan -eq 20) "$yakalanan/20"
Beklenen 'basis yokken yanlis alarm yok' (-not (Read-TusDurumu 0x87).Basildi) 'basildi'
'@ }
)

$SONSATIR = '[void]$win.ShowDialog()'
$kaynak = [IO.File]::ReadAllText($Betik)
if (-not $kaynak.TrimEnd().EndsWith($SONSATIR)) { throw "saat.ps1 '$SONSATIR' ile bitmiyor; test kancasi takilamaz." }
$govdesiz = $kaynak.TrimEnd().Substring(0, $kaynak.TrimEnd().Length - $SONSATIR.Length)

function Start-Senaryo {
    param($S)
    $dizin = Join-Path $Kok $S.Ad
    New-Item -ItemType Directory (Join-Path $dizin 'MasaustuSaat') -Force | Out-Null
    if ($S.Ayar) { [IO.File]::WriteAllText((Join-Path $dizin 'MasaustuSaat\ayarlar.json'), $S.Ayar) }
    $dosya = Join-Path $dizin 'saat.ps1'
    $kanca = "`$win.Add_ContentRendered({ try {`r`n$($S.Govde)`r`n} catch { Beklenen 'senaryo hatasiz calisir' `$false `$_.Exception.Message } finally { Add-Content `$env:SAAT_SONUC 'BITTI'; `$win.Close() } })"
    [IO.File]::WriteAllText($dosya, "$govdesiz`r`n$Yardimci`r`n$kanca`r`n$SONSATIR`r`n", $Utf8)

    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $PsExe
    $cagri = $(if ($S.Amp) { "-Command `"& '$dosya'`"" } else { "-File `"$dosya`"" })
    $psi.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -STA $cagri"
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardError = $true
    $psi.EnvironmentVariables['APPDATA'] = $dizin
    $psi.EnvironmentVariables['SAAT_SONUC'] = Join-Path $dizin 'sonuc.txt'
    foreach ($x in 'PSModulePath', 'SAAT_PLAN', 'SAAT_OTOTEST', 'SAAT_SEHIRTEST') { [void]$psi.EnvironmentVariables.Remove($x) }
    $p = [Diagnostics.Process]::Start($psi)
    return @{ Ad = $S.Ad; Surec = $p; Hata = $p.StandardError.ReadToEndAsync(); Sonuc = $psi.EnvironmentVariables['SAAT_SONUC'] }
}

# Konsol: başkasının konsolu görünür kalmalı, saatin kendi konsolu gizlenmeli.
function Test-Konsol {
    param([bool]$Ortak)
    $ad = $(if ($Ortak) { 'konsol-ortak' } else { 'konsol-kendi' })
    $dizin = Join-Path $Kok $ad
    New-Item -ItemType Directory $dizin -Force | Out-Null
    $isaret = Join-Path $dizin 'sonuc.txt'
    $dosya = Join-Path $dizin 'saat.ps1'
    # Tutamaç, saat.ps1 konsola dokunmadan önce alınıyor.
    $on = @'
Add-Type -Namespace TestK -Name W -MemberDefinition '[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h); [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);'
$TestKonsol = [TestK.W]::GetConsoleWindow()
$TestOnce = [TestK.W]::IsWindowVisible($TestKonsol)
'@
    $kanca = "`$win.Add_ContentRendered({ `$g = [TestK.W]::IsWindow(`$TestKonsol) -and [TestK.W]::IsWindowVisible(`$TestKonsol); Beklenen '$ad' (`$TestOnce -and (`$g -eq `$$Ortak)) `"once=`$TestOnce sonra=`$g`"; Add-Content `$env:SAAT_SONUC 'BITTI'; `$win.Close() })"
    [IO.File]::WriteAllText($dosya, "$on`r`n$govdesiz`r`n$Yardimci`r`n$kanca`r`n$SONSATIR`r`n", $Utf8)
    $komut = "$PsExe -NoProfile -NonInteractive -ExecutionPolicy Bypass -STA -File `"$dosya`""
    if ($Ortak) { $komut = "$env:WINDIR\System32\cmd.exe /c `"$komut & rem`"" }

    $eski = @{ APPDATA = $env:APPDATA; SAAT_SONUC = $env:SAAT_SONUC; PSModulePath = $env:PSModulePath }
    try {
        $env:APPDATA = $dizin; $env:SAAT_SONUC = $isaret; $env:PSModulePath = $null
        $p = Start-Process (Join-Path $env:WINDIR 'System32\conhost.exe') -ArgumentList $komut -PassThru
    } finally {
        foreach ($k in $eski.Keys) { Set-Item "env:$k" $eski[$k] }
    }
    return @{ Ad = $ad; Surec = $p; Hata = $null; Sonuc = $isaret }
}

$basarisiz = 0; $gecen = 0
$kosular = @()
try {
    if ('konsol-ortak' -like $Sadece) { $kosular += Test-Konsol -Ortak $true }
    if ('konsol-kendi' -like $Sadece) { $kosular += Test-Konsol -Ortak $false }
    # Makineyi zorlamamak için eşzamanlı senaryo sayısı çekirdekle sınırlı.
    $enCok = [Math]::Max(2, [Math]::Min(8, [Environment]::ProcessorCount - 2))
    foreach ($s in $Senaryolar | Where-Object { $_.Ad -like $Sadece }) {
        while (@($kosular | Where-Object { -not $_.Surec.HasExited }).Count -ge $enCok) { Start-Sleep -Milliseconds 100 }
        $kosular += Start-Senaryo $s
    }
    foreach ($k in $kosular) {
        $bitti = $k.Surec.WaitForExit($SureSn * 1000)
        $satirlar = @(if (Test-Path $k.Sonuc) { Get-Content $k.Sonuc -Encoding UTF8 })
        Write-Host $k.Ad
        foreach ($l in $satirlar | Where-Object { $_ -ne 'BITTI' }) {
            $b = $l.Split('|')
            if ($b[0] -eq 'OK') { $gecen++; Write-Host "  OK    $($b[1])" -ForegroundColor Green }
            else { $basarisiz++; Write-Host "  HATA  $($b[1])  $($b[2..9] -join '|')" -ForegroundColor Red }
        }
        if ($satirlar -notcontains 'BITTI') {
            $basarisiz++
            $neden = $(if (-not $bitti) { "$SureSn sn icinde bitmedi" } elseif ($k.Hata) { ($k.Hata.Result -split "`n")[0].Trim() } else { 'sonuc yazmadan kapandi' })
            Write-Host "  HATA  saat acilamadi: $neden" -ForegroundColor Red
        }
    }
} finally {
    foreach ($k in $kosular) { if (-not $k.Surec.HasExited) { & "$env:WINDIR\System32\taskkill.exe" /T /F /PID $k.Surec.Id 2>$null | Out-Null } }
    Start-Sleep -Milliseconds 300
    Remove-Item $Kok -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
Write-Host "$gecen gecti, $basarisiz basarisiz"
exit $(if ($basarisiz) { 1 } else { 0 })
