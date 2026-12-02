# GE Delebil – testprogram til Tesla Fleet API (Windows PowerShell 5.1)
# Kører kun på din PC og taler kun med Tesla. Hemmeligheder ligger i C:\GEdelebil\hemmeligt – aldrig i denne fil.

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Dir        = 'C:\GEdelebil\hemmeligt'
$ConfigFile = Join-Path $Dir 'config.json'
$TokenFile  = Join-Path $Dir 'tokens.json'
$AccessFile = Join-Path $Dir 'access-token.txt'
$AuthUrl    = 'https://auth.tesla.com/oauth2/v3/authorize'
$TokenUrl   = 'https://fleet-auth.prd.vn.cloud.tesla.com/oauth2/v3/token'
$Scopes     = 'openid offline_access vehicle_device_data vehicle_location vehicle_cmds vehicle_charging_cmds'
$script:State = $null

# ---------- Konfiguration ----------
if (-not (Test-Path $ConfigFile)) {
  [System.Windows.Forms.MessageBox]::Show("Mangler $ConfigFile`n`nKopiér config.eksempel.json dertil, omdøb den til config.json og udfyld client_id og client_secret.", 'GE Delebil test') | Out-Null
  exit
}
$cfg = Get-Content $ConfigFile -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not $cfg.tesla_control) { $cfg | Add-Member -NotePropertyName tesla_control -NotePropertyValue (Join-Path $env:USERPROFILE 'go\bin\tesla-control.exe') -Force }

# ---------- Vindue ----------
$form = New-Object System.Windows.Forms.Form
$form.Text = 'GE Delebil – Tesla-test'
$form.Size = New-Object System.Drawing.Size(560, 760)
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)

function Add-Label($text, $x, $y, $w) {
  $l = New-Object System.Windows.Forms.Label
  $l.Text = $text; $l.Location = New-Object System.Drawing.Point($x, $y); $l.Size = New-Object System.Drawing.Size($w, 20)
  $form.Controls.Add($l); $l
}
function Add-Button($text, $x, $y, $w) {
  $b = New-Object System.Windows.Forms.Button
  $b.Text = $text; $b.Location = New-Object System.Drawing.Point($x, $y); $b.Size = New-Object System.Drawing.Size($w, 30)
  $form.Controls.Add($b); $b
}

$log = New-Object System.Windows.Forms.TextBox
$log.Multiline = $true; $log.ScrollBars = 'Vertical'; $log.ReadOnly = $true
$log.Location = New-Object System.Drawing.Point(12, 466); $log.Size = New-Object System.Drawing.Size(520, 230)
$log.Font = New-Object System.Drawing.Font('Consolas', 9)
$form.Controls.Add($log)

function Log($msg) {
  $log.AppendText((Get-Date -Format 'HH:mm:ss') + '  ' + $msg + "`r`n")
  [System.Windows.Forms.Application]::DoEvents()
}
function Fail($err, $what) {
  $detail = $err.Exception.Message
  if ($err.ErrorDetails -and $err.ErrorDetails.Message) { $detail = $err.ErrorDetails.Message }
  Log ("FEJL ved $what" + ': ' + $detail)
}

# ---------- Tokens ----------
function Save-Tokens($r) {
  $obj = [ordered]@{
    access_token  = $r.access_token
    refresh_token = $(if ($r.refresh_token) { $r.refresh_token } else { (Get-Content $TokenFile -Raw -Encoding UTF8 | ConvertFrom-Json).refresh_token })
    expires_at    = (Get-Date).AddSeconds([int]$r.expires_in).ToString('o')
  }
  ($obj | ConvertTo-Json) | Set-Content -Path $TokenFile -Encoding UTF8
  [IO.File]::WriteAllText($AccessFile, $r.access_token)   # til tesla-control
  Log ('Tokens gemt. Adgang gælder til ' + (Get-Date).AddSeconds([int]$r.expires_in).ToString('dd.MM HH:mm'))
}
function Refresh-Tokens {
  $t = Get-Content $TokenFile -Raw -Encoding UTF8 | ConvertFrom-Json
  $r = Invoke-RestMethod -Method Post -Uri $TokenUrl -ContentType 'application/x-www-form-urlencoded' -Body @{
    grant_type = 'refresh_token'; client_id = $cfg.client_id; refresh_token = $t.refresh_token }
  Save-Tokens $r
}
function Get-Access {
  if (-not (Test-Path $TokenFile)) { throw 'Ingen tokens endnu – kør trin 3 først.' }
  $t = Get-Content $TokenFile -Raw -Encoding UTF8 | ConvertFrom-Json
  if ([datetime]::Parse($t.expires_at) -lt (Get-Date).AddMinutes(5)) { Log 'Adgang udløbet – fornyer …'; Refresh-Tokens; $t = Get-Content $TokenFile -Raw -Encoding UTF8 | ConvertFrom-Json }
  $t.access_token
}
function Fleet($method, $path, $body) {
  $h = @{ Authorization = 'Bearer ' + (Get-Access) }
  $uri = $cfg.audience + $path
  if ($body) { Invoke-RestMethod -Method $method -Uri $uri -Headers $h -ContentType 'application/json' -Body ($body | ConvertTo-Json -Compress) }
  else { Invoke-RestMethod -Method $method -Uri $uri -Headers $h }
}

# ---------- Trin 0: nøglepar ----------
$PubDir = 'C:\GEdelebil\til-webhotel\.well-known\appspecific'
function New-KeyPair {
  if (Test-Path $cfg.private_key) { Log "Der findes allerede en privat nøgle: $($cfg.private_key) – laver IKKE en ny (så skulle alle biler parres igen)."; return }
  $ec = [System.Security.Cryptography.ECDsa]::Create([System.Security.Cryptography.ECCurve]::CreateFromFriendlyName('nistP256'))
  $prm = $ec.ExportParameters($true)
  function Pad32($b) { if ($b.Length -ge 32) { return $b[($b.Length-32)..($b.Length-1)] }; ,([byte[]](@(0) * (32 - $b.Length)) + $b) }
  [byte[]]$d = Pad32 $prm.D; [byte[]]$x = Pad32 $prm.Q.X; [byte[]]$y = Pad32 $prm.Q.Y
  [byte[]]$oidCurve = 0x06,0x08,0x2A,0x86,0x48,0xCE,0x3D,0x03,0x01,0x07
  [byte[]]$point = @(0x03,0x42,0x00,0x04) + $x + $y
  [byte[]]$sec1 = @(0x30,0x77,0x02,0x01,0x01,0x04,0x20) + $d + @(0xA0,0x0A) + $oidCurve + @(0xA1,0x44) + $point
  [byte[]]$spki = @(0x30,0x59,0x30,0x13,0x06,0x07,0x2A,0x86,0x48,0xCE,0x3D,0x02,0x01) + $oidCurve + $point
  function Pem($label, $bytes) { $b64 = [Convert]::ToBase64String($bytes) -replace '.{64}', "`$0`n"; "-----BEGIN $label-----`n" + $b64.TrimEnd("`n") + "`n-----END $label-----`n" }
  New-Item -ItemType Directory -Force -Path (Split-Path $cfg.private_key) | Out-Null
  New-Item -ItemType Directory -Force -Path $PubDir | Out-Null
  [IO.File]::WriteAllText($cfg.private_key, (Pem 'EC PRIVATE KEY' $sec1))
  $pubFile = Join-Path $PubDir 'com.tesla.3p.public-key.pem'
  [IO.File]::WriteAllText($pubFile, (Pem 'PUBLIC KEY' $spki))
  Log "Privat nøgle gemt: $($cfg.private_key)  – tag backup i din adgangskode-manager."
  Log "Offentlig nøgle: $pubFile  – upload mappen .well-known til roden af $($cfg.domain)."
  Start-Process explorer.exe 'C:\GEdelebil\til-webhotel'
}
Add-Label '0. Én gang: lav nøglepar' 12 10 250 | Out-Null
$b0 = Add-Button 'Lav nøglepar' 380 6 150
$b0.Add_Click({ try { New-KeyPair } catch { Fail $_ 'nøglepar' } })

# ---------- Trin 1: domæne ----------
Add-Label '1. Én gang: tjek nøgle-URL og registrér domænet hos Tesla' 12 46 520 | Out-Null
$b1 = Add-Button 'Tjek og registrér' 12 68 160
$b1.Add_Click({
  $keyUrl = 'https://' + $cfg.domain + '/.well-known/appspecific/com.tesla.3p.public-key.pem'
  try {
    $k = Invoke-WebRequest -Uri $keyUrl -UseBasicParsing -MaximumRedirection 0
    if ($k.Content -match 'BEGIN PUBLIC KEY') { Log "Nøgle fundet: $keyUrl" } else { Log "Advarsel: $keyUrl svarer, men ligner ikke en offentlig nøgle" }
  } catch { Fail $_ 'nøgle-URL (tjek SSL og at der ikke omdirigeres)'; return }
  try {
    $p = Invoke-RestMethod -Method Post -Uri $TokenUrl -ContentType 'application/x-www-form-urlencoded' -Body @{
      grant_type = 'client_credentials'; client_id = $cfg.client_id; client_secret = $cfg.client_secret
      scope = 'openid vehicle_device_data vehicle_cmds vehicle_charging_cmds'; audience = $cfg.audience }
    $r = Invoke-RestMethod -Method Post -Uri ($cfg.audience + '/api/1/partner_accounts') -Headers @{ Authorization = 'Bearer ' + $p.access_token } -ContentType 'application/json' -Body (@{ domain = $cfg.domain } | ConvertTo-Json)
    Log ('Domæne registreret hos Tesla: ' + $cfg.domain)
  } catch { Fail $_ 'registrering af domæne' }
})

# ---------- Trin 2: login ----------
Add-Label '2. Ejeren godkender (åbner Teslas loginside)' 12 108 520 | Out-Null
$b2 = Add-Button 'Åbn loginlink her' 12 130 160
$b2b = Add-Button 'Kopiér link til ejer' 180 130 160
function Get-LoginUrl {
  if (-not $script:State) { $script:State = [guid]::NewGuid().ToString('N').Substring(0, 12) }
  $AuthUrl + '?response_type=code&client_id=' + [uri]::EscapeDataString($cfg.client_id) +
    '&redirect_uri=' + [uri]::EscapeDataString($cfg.redirect_uri) +
    '&scope=' + [uri]::EscapeDataString($Scopes) + '&state=' + $script:State + '&locale=da-DK&prompt_missing_scopes=true'
}
$b2.Add_Click({ Start-Process (Get-LoginUrl); Log 'Loginside åbnet. Lad ejeren logge ind selv – kig væk.' })
$b2b.Add_Click({ [System.Windows.Forms.Clipboard]::SetText((Get-LoginUrl)); Log 'Loginlink kopieret – send det til ejeren (sms/mail).' })

# ---------- Trin 3: kode -> tokens ----------
Add-Label '3. Indsæt koden fra callback-siden (eller hele adressen)' 12 170 520 | Out-Null
$code = New-Object System.Windows.Forms.TextBox
$code.Location = New-Object System.Drawing.Point(12, 192); $code.Size = New-Object System.Drawing.Size(340, 24)
$form.Controls.Add($code)
$b3 = Add-Button 'Hent tokens' 360 190 120
$b3.Add_Click({
  $c = $code.Text.Trim()
  if ($c -match 'code=([^&\s]+)') { $c = [uri]::UnescapeDataString($Matches[1]) }
  if (-not $c) { Log 'Indsæt koden først.'; return }
  try {
    $r = Invoke-RestMethod -Method Post -Uri $TokenUrl -ContentType 'application/x-www-form-urlencoded' -Body @{
      grant_type = 'authorization_code'; client_id = $cfg.client_id; client_secret = $cfg.client_secret
      code = $c; audience = $cfg.audience; redirect_uri = $cfg.redirect_uri }
    Save-Tokens $r
    $code.Text = ''
    Load-Vehicles
  } catch { Fail $_ 'bytning af kode (koden udløber hurtigt – prøv evt. trin 2 igen)' }
})
$bR = Add-Button 'Forny tokens' 12 224 120
$bR.Add_Click({ try { Refresh-Tokens } catch { Fail $_ 'fornyelse' } })

# ---------- Trin 4: biler ----------
Add-Label '4. Biler på kontoen' 12 264 520 | Out-Null
$cars = New-Object System.Windows.Forms.ComboBox
$cars.DropDownStyle = 'DropDownList'
$cars.Location = New-Object System.Drawing.Point(12, 286); $cars.Size = New-Object System.Drawing.Size(340, 24)
$form.Controls.Add($cars)
$b4 = Add-Button 'Hent liste' 360 284 120
function Load-Vehicles {
  try {
    $r = Fleet 'Get' '/api/1/vehicles'
    $cars.Items.Clear()
    $vins = @()
    foreach ($v in $r.response) { [void]$cars.Items.Add(('{0}  |  {1}  |  {2}' -f $v.display_name, $v.vin, $v.state)); $vins += $v.vin }
    if ($cars.Items.Count) { $cars.SelectedIndex = 0 }
    Log ("Fandt $($vins.Count) bil(er). Sammenlign VIN med Motorregistret.")
    if ($vins.Count) {
      $s = Fleet 'Post' '/api/1/vehicles/fleet_status' @{ vins = $vins }
      foreach ($p in $s.response.key_paired_vehicles) { Log "  Nøgle parret: $p" }
      foreach ($u in $s.response.unpaired_vehicles) { Log "  Mangler nøgle: $u  (parring: https://tesla.com/_ak/$($cfg.domain))" }
    }
  } catch { Fail $_ 'hent biler' }
}
$b4.Add_Click({ Load-Vehicles })
function Sel-Vin { if (-not $cars.SelectedItem) { Log 'Vælg en bil først.'; return $null }; ($cars.SelectedItem -split '\|')[1].Trim() }

$bPair = Add-Button 'Kopiér parringslink' 12 318 160
$bPair.Add_Click({ $u = 'https://tesla.com/_ak/' + $cfg.domain; [System.Windows.Forms.Clipboard]::SetText($u); Log "Parringslink kopieret: $u  – åbnes på ejerens telefon i bilen med nøglekortet." })

# ---------- Trin 5: test ----------
Add-Label '5. Test den valgte bil' 12 358 520 | Out-Null
$bWake = Add-Button 'Væk' 12 380 90
$bBat  = Add-Button 'Batteri' 110 380 90
$bOpen = Add-Button 'Lås op' 208 380 90
$bLock = Add-Button 'Lås' 306 380 90
$bWake.Add_Click({
  $vin = Sel-Vin; if (-not $vin) { return }
  try {
    Fleet 'Post' "/api/1/vehicles/$vin/wake_up" $null | Out-Null
    Log 'Vækker …'
    for ($i = 0; $i -lt 10; $i++) {
      Start-Sleep -Seconds 3
      $st = (Fleet 'Get' "/api/1/vehicles/$vin").response.state
      if ($st -eq 'online') { Log 'Bilen er vågen.'; return }
    }
    Log "Bilen svarer ikke endnu (status: $st). Prøv igen om lidt."
  } catch { Fail $_ 'vække' }
})
$bBat.Add_Click({
  $vin = Sel-Vin; if (-not $vin) { return }
  try {
    $d = (Fleet 'Get' "/api/1/vehicles/$vin/vehicle_data?endpoints=charge_state").response.charge_state
    $km = [math]::Round([double]$d.battery_range * 1.609)
    Log ("Batteri: {0} %  ·  ca. {1} km  ·  {2}" -f $d.battery_level, $km, $d.charging_state)
  } catch { Fail $_ 'batteri (bilen skal være vågen)' }
})
function Run-Control($cmd) {
  $vin = Sel-Vin; if (-not $vin) { return }
  if (-not (Test-Path $cfg.tesla_control)) { Log "Finder ikke tesla-control: $($cfg.tesla_control) – se LÆS-MIG"; return }
  if (-not (Test-Path $cfg.private_key)) { Log "Finder ikke den private nøgle: $($cfg.private_key)"; return }
  try { Get-Access | Out-Null } catch { Fail $_ 'tokens'; return }
  Log "Sender '$cmd' (signeret) …"
  $out = & $cfg.tesla_control -vin $vin -key-file $cfg.private_key -token-file $AccessFile $cmd 2>&1
  if ($LASTEXITCODE -eq 0) { Log "OK: $cmd" } else { Log ("FEJL: " + ($out -join ' ')) }
}
$bOpen.Add_Click({ Run-Control 'unlock' })
$bLock.Add_Click({ Run-Control 'lock' })

Add-Label 'Hemmeligheder: C:\GEdelebil\hemmeligt  ·  del aldrig mappen' 12 428 520 | Out-Null
Log ('Klar. Domæne: ' + $cfg.domain + '  ·  region: ' + $cfg.audience)
if (Test-Path $TokenFile) { Log 'Der findes allerede tokens – du kan springe til trin 4.' }
[void]$form.ShowDialog()
