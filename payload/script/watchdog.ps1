# =========================================================
# YubikeyWatchdog v7.8 - Vérification USB physique pendant la grâce
# - Base polling v7.7 stable
# - Ajout : lecture de config.json (a cote du script) au demarrage
# =========================================================

# ---------------------------
# Paramètres configurables (valeurs par défaut)
# ---------------------------
$processName            = "YubikeyRemovalBehavior"
$checkInterval          = 1        # secondes entre chaque scan en régime normal
$intensiveCheckInterval = 0.1       # secondes entre chaque scan pendant la période de grâce
$newSessionGracePeriod  = 5         # secondes avant de considérer l'absence comme confirmée
$ghostRemovalDelay      = 5         # secondes après la fin de grâce avant de retirer la session du suivi
$summaryInterval        = 300       # secondes entre chaque résumé
$logRetentionDays       = 30

# VID Yubico = 1050 (utilisé pour la détection USB physique)
$yubicoVendorId         = "VID_1050"

$logFolder    = "C:\ProgramData\YubikeyWatchdog"

# ---------------------------
# Lecture de config.json (situé à côté du script)
# ---------------------------
$configPath = Join-Path $PSScriptRoot "config.json"

if (Test-Path $configPath) {
    try {
        $jsonContent = Get-Content -Path $configPath -Raw -ErrorAction Stop
        $config = $jsonContent | ConvertFrom-Json -ErrorAction Stop
        $props = $config.PSObject.Properties.Name

        if ($props -contains "processName")            { $processName            = $config.processName }
        if ($props -contains "checkInterval")           { $checkInterval          = $config.checkInterval }
        if ($props -contains "intensiveCheckInterval")  { $intensiveCheckInterval = $config.intensiveCheckInterval }
        if ($props -contains "newSessionGracePeriod")   { $newSessionGracePeriod  = $config.newSessionGracePeriod }
        if ($props -contains "ghostRemovalDelay")       { $ghostRemovalDelay      = $config.ghostRemovalDelay }
        if ($props -contains "summaryInterval")         { $summaryInterval        = $config.summaryInterval }
        if ($props -contains "logRetentionDays")        { $logRetentionDays       = $config.logRetentionDays }
        if ($props -contains "yubicoVendorId")          { $yubicoVendorId         = $config.yubicoVendorId }
        if ($props -contains "logFolder")               { $logFolder              = $config.logFolder }

        Write-Host "[INFO] config.json charge avec succes depuis $configPath" -ForegroundColor Green
    }
    catch {
        Write-Host "[AVERTISSEMENT] config.json invalide ou illisible, utilisation des valeurs par defaut. Erreur : $_" -ForegroundColor Yellow
    }
}
else {
    Write-Host "[AVERTISSEMENT] config.json introuvable a cote du script ($PSScriptRoot), utilisation des valeurs par defaut" -ForegroundColor Yellow
}

$todayLogFile = "$logFolder\watchdog_$(Get-Date -Format 'yyyy-MM-dd').log"

# État des sessions (clé = SessionId)
$sessionState = @{}

# =========================
# FONCTIONS
# =========================

function Write-Log {
    param (
        [Parameter(Mandatory=$true)]
        [string]$message,
        [Parameter(Mandatory=$false)]
        [ValidateSet("Normal", "Warning", "Error")]
        [string]$Level = "Normal"
    )
    try {
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        $line = "$timestamp [$Level] $message"

        if (-not (Test-Path $logFolder)) {
            New-Item -ItemType Directory -Path $logFolder -Force | Out-Null
        }
        if (-not (Test-Path $todayLogFile)) {
            [System.IO.File]::WriteAllText($todayLogFile, "", [System.Text.Encoding]::UTF8)
        }

        $utf8NoBom = New-Object System.Text.UTF8Encoding $false
        [System.IO.File]::AppendAllText($todayLogFile, "$line`n", $utf8NoBom)

        switch ($Level) {
            "Error"   { Write-Host $line -ForegroundColor Red }
            "Warning" { Write-Host $line -ForegroundColor Yellow }
            default   { Write-Host $line -ForegroundColor White }
        }
    }
    catch {
        Write-Host "[ERREUR CRITIQUE] Impossible d'écrire dans les logs : $_" -ForegroundColor Red
    }
}

function Get-ProcessUser {
    param([int]$ProcessId)
    try {
        $process = Get-CimInstance Win32_Process -Filter "ProcessId = $ProcessId" -ErrorAction Stop
        if ($process) {
            $ownerInfo = Invoke-CimMethod -InputObject $process -MethodName GetOwner
            if ($ownerInfo.ReturnValue -eq 0) {
                return $ownerInfo.User
            }
        }
        return "Inconnu"
    }
    catch {
        return "Erreur"
    }
}

function Test-YubikeyPresent {
    try {
        $devices = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
                   Where-Object { $_.InstanceId -like "*$yubicoVendorId*" }
        return [bool]($devices)
    }
    catch {
        Write-Log "[ERREUR] Vérification USB Yubikey impossible : $_" -Level "Error"
        return $true
    }
}

function Invoke-SessionLogoff {
    param([int]$SessionId)
    try {
        $result = & logoff.exe $SessionId 2>&1
        Write-Log "[ACTION] Logoff déclenché pour Session $SessionId : $result" -Level "Warning"
        return $true
    }
    catch {
        Write-Log "[ERREUR] Échec du logoff pour Session $SessionId : $_" -Level "Error"
        return $false
    }
}

function Cleanup-OldLogs {
    try {
        $logFiles = Get-ChildItem -Path "$logFolder\watchdog_*.log" -ErrorAction SilentlyContinue |
                    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$logRetentionDays) }

        foreach ($file in $logFiles) {
            try {
                Remove-Item $file.FullName -Force
                Write-Log "[NETTOYAGE] Suppression du log ancien : $($file.Name)" -Level "Warning"
            }
            catch {
                Write-Log "[ERREUR] Impossible de supprimer $($file.Name) : $_" -Level "Error"
            }
        }
    }
    catch {
        Write-Log "[ERREUR CRITIQUE] Nettoyage des logs : $_" -Level "Error"
    }
}

# =========================
# BOUCLE PRINCIPALE
# =========================

Write-Log "YubikeyWatchdog v7.8 démarré (scan normal=${checkInterval}s / intensif=${intensiveCheckInterval}s)" -Level "Normal"

$lastSummaryTime = Get-Date
$lastCleanupDay  = (Get-Date).Day
Cleanup-OldLogs

while ($true) {
    try {
        $now = Get-Date
        $activeSessions = @{}

        $processes = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
                     Where-Object { $_.Name -eq "$processName.exe" }

        foreach ($process in $processes) {
            $sessionId = ($process.SessionId -as [int])
            if ($sessionId -lt 1) { continue }

            $activeSessions[$sessionId] = @{
                ProcessId = $process.ProcessId
                User      = (Get-ProcessUser -ProcessId $process.ProcessId)
            }
        }

        foreach ($sessionId in $activeSessions.Keys) {
            if (-not $sessionState.ContainsKey($sessionId)) {
                Write-Log "[+] Nouvelle session détectée : ID=$sessionId, PID=$($activeSessions[$sessionId].ProcessId), User=$($activeSessions[$sessionId].User)" -Level "Normal"
                $sessionState[$sessionId] = @{
                    LastSeen         = $now
                    IsInGracePeriod  = $false
                    GraceStartLogged = $false
                    LogoffTriggered  = $false
                    ProcessId        = $activeSessions[$sessionId].ProcessId
                    User             = $activeSessions[$sessionId].User
                    GracePeriodStart = $null
                    AbsentSince      = $null
                }
            }
            else {
                $sessionInfo = $sessionState[$sessionId]

                if ($sessionInfo.IsInGracePeriod) {
                    Write-Log "[OK] Session $sessionId : YubikeyRemovalBehavior a réapparu, annulation de la période de grâce" -Level "Normal"
                }

                if ($sessionInfo.ProcessId -ne $activeSessions[$sessionId].ProcessId) {
                    $oldPid = $sessionInfo.ProcessId
                    $newPid = $activeSessions[$sessionId].ProcessId
                    Write-Log "[!] ProcessId modifié pour Session ${sessionId} : $oldPid -> $newPid" -Level "Warning"
                    $sessionInfo.ProcessId = $newPid
                }

                $sessionInfo.LastSeen         = $now
                $sessionInfo.IsInGracePeriod  = $false
                $sessionInfo.GraceStartLogged = $false
                $sessionInfo.LogoffTriggered  = $false
                $sessionInfo.GracePeriodStart = $null
                $sessionInfo.AbsentSince      = $null
            }
        }

        foreach ($sessionId in @($sessionState.Keys)) {
            $sessionInfo = $sessionState[$sessionId]

            if (-not $activeSessions.ContainsKey($sessionId)) {

                if (-not $sessionInfo.IsInGracePeriod) {
                    $sessionInfo.IsInGracePeriod  = $true
                    $sessionInfo.GracePeriodStart = $now
                    $sessionInfo.AbsentSince      = $now
                }

                $elapsed = ($now - $sessionInfo.GracePeriodStart).TotalSeconds

                if (-not $sessionInfo.GraceStartLogged) {
                    Write-Log "[!] Début de la période de grâce pour Session $sessionId : YubikeyRemovalBehavior absent (délai: ${newSessionGracePeriod}s, vérif. accélérée activée)" -Level "Warning"
                    $sessionInfo.GraceStartLogged = $true
                }

                if (-not $sessionInfo.LogoffTriggered) {
                    $keyPresent = Test-YubikeyPresent
                    if (-not $keyPresent) {
                        Write-Log "[!] Clé Yubikey physiquement débranchée détectée pour Session $sessionId -> déclenchement immédiat du logoff" -Level "Warning"
                        $sessionInfo.LogoffTriggered = Invoke-SessionLogoff -SessionId $sessionId
                    }
                }

                if ($elapsed -ge $newSessionGracePeriod -and -not $sessionInfo.LogoffTriggered) {
                    Write-Log "[!] Absence confirmée pour Session $sessionId après ${newSessionGracePeriod}s (YubikeyRemovalBehavior non détecté) -> déclenchement du logoff" -Level "Warning"
                    $sessionInfo.LogoffTriggered = Invoke-SessionLogoff -SessionId $sessionId
                }

                if ($sessionInfo.LogoffTriggered -and $elapsed -ge ($newSessionGracePeriod + $ghostRemovalDelay)) {
                    Write-Log "[!] Session $sessionId retirée du suivi (fantôme)" -Level "Warning"
                    $sessionState.Remove($sessionId) | Out-Null
                }
            }
        }

        if (($now - $lastSummaryTime).TotalSeconds -ge $summaryInterval) {
            $activeSessionsList = $sessionState.Keys | ForEach-Object {
                $s = $sessionState[$_]
                $state = if ($s.IsInGracePeriod) { "EN GRACE" } else { "OK" }
                "ID=$_ (PID=$($s.ProcessId), User=$($s.User), État=$state)"
            }
            $activeSessionsListStr = $activeSessionsList -join ", "
            Write-Log "[RESUME] $($sessionState.Count) session(s) suivie(s) : $activeSessionsListStr" -Level "Normal"
            $lastSummaryTime = $now
        }

        if ($now.Day -ne $lastCleanupDay) {
            Cleanup-OldLogs
            $lastCleanupDay = $now.Day
        }

        $anyInGrace = $sessionState.Values | Where-Object { $_.IsInGracePeriod -and -not $_.LogoffTriggered }
        if ($anyInGrace) {
            Start-Sleep -Seconds $intensiveCheckInterval
        }
        else {
            Start-Sleep -Seconds $checkInterval
        }
    }
    catch {
        Write-Log "[ERREUR CRITIQUE] Boucle principale : $_" -Level "Error"
        Write-Log "[DEBUG] StackTrace : $($_.ScriptStackTrace)" -Level "Error"
        Start-Sleep -Seconds 5
    }
}