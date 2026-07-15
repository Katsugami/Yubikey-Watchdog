# =========================================================
# YubikeyWatchdog v7.9 - Relaunch automatique en session utilisateur
# - Base polling v7.8 stable
# - Detection dynamique du chemin exe (+ fallback chemin par defaut)
# - Relaunch automatique du processus en fin de periode de grace
#   (si la cle est toujours presente physiquement)
# - Verification anti-doublon apres relaunch (kill du PID le plus
#   ancien si 2 instances detectees pour la meme session)
# - Si relaunch impossible/echoue -> logoff de secours (comportement v7.8)
# - Configuration externalisee via config.json
# =========================================================

# ---------------------------
# Valeurs par defaut (utilisees si config.json absent/invalide)
# ---------------------------
$processName            = "YubikeyRemovalBehavior"
$defaultExePath         = "C:\Program Files\Yubico\Yubikey Removal Behavior\YubikeyRemovalBehavior.exe"
$checkInterval          = 1
$intensiveCheckInterval = 0.1
$newSessionGracePeriod  = 5
$relaunchWaitDelay      = 5
$ghostRemovalDelay      = 5
$summaryInterval        = 300
$logRetentionDays       = 30
$yubikeyVendorId        = "1050"
$logPath                = "C:\ProgramData\YubikeyWatchdog\Logs"

# ---------------------------
# Chargement de config.json
# ---------------------------
$scriptDir  = Split-Path -Parent $MyInvocation.MyCommand.Path
$configPath = Join-Path $scriptDir "config.json"
$configSource = "defaut"

if (Test-Path $configPath) {
    try {
        $configRaw = Get-Content -Path $configPath -Raw -Encoding UTF8
        $config    = $configRaw | ConvertFrom-Json

        if ($config.processName)            { $processName            = $config.processName }
        if ($config.defaultExePath)          { $defaultExePath         = $config.defaultExePath }
        if ($config.checkInterval)           { $checkInterval          = $config.checkInterval }
        if ($config.intensiveCheckInterval)  { $intensiveCheckInterval = $config.intensiveCheckInterval }
        if ($null -ne $config.newSessionGracePeriod) { $newSessionGracePeriod = $config.newSessionGracePeriod }
        if ($config.relaunchWaitDelay)       { $relaunchWaitDelay      = $config.relaunchWaitDelay }
        if ($config.ghostRemovalDelay)       { $ghostRemovalDelay      = $config.ghostRemovalDelay }
        if ($config.summaryInterval)         { $summaryInterval        = $config.summaryInterval }
        if ($config.logRetentionDays)        { $logRetentionDays       = $config.logRetentionDays }
        if ($config.yubicoVendorId) {
            $yubikeyVendorId = $config.yubicoVendorId -replace "^VID_", ""
        }
        if ($config.logFolder)               { $logPath                = $config.logFolder }

        $configSource = "fichier"
    }
    catch {
        $configSource = "erreur"
        $configErrorMessage = $_
    }
}

# ---------------------------
# Preparation des logs
# ---------------------------
if (-not (Test-Path $logPath)) {
    New-Item -Path $logPath -ItemType Directory -Force | Out-Null
}
$logFile = Join-Path $logPath ("watchdog_{0}.log" -f (Get-Date -Format "yyyy-MM-dd"))

# =========================
# FONCTION Write-Log
# =========================
function Write-Log {
    param(
        [string]$Message,
        [string]$Level = "Normal"
    )

    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = "[$timestamp] $Message"

    $color = switch ($Level) {
        "Normal"  { "White" }
        "Success" { "Green" }
        "Warning" { "Yellow" }
        "Error"   { "Red" }
        "Info"    { "Cyan" }
        default   { "White" }
    }

    Write-Host $line -ForegroundColor $color
    Add-Content -Path $logFile -Value $line
}

# =========================
# FONCTION Get-ProcessUser
# =========================
function Get-ProcessUser {
    param([int]$ProcessId)
    try {
        $owner = Invoke-CimMethod -InputObject (Get-CimInstance Win32_Process -Filter "ProcessId = $ProcessId") -MethodName GetOwner -ErrorAction SilentlyContinue
        if ($owner -and $owner.User) {
            return "$($owner.Domain)\$($owner.User)"
        }
    } catch {}
    return "Inconnu"
}

# =========================
# FONCTION Test-YubikeyPhysicalPresence
# =========================
function Test-YubikeyPhysicalPresence {
    try {
        $devices = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
                   Where-Object { $_.InstanceId -match "VID_$yubikeyVendorId" }
        return ($devices.Count -gt 0)
    } catch {
        return $false
    }
}

# =========================
# FONCTION Invoke-SessionLogoff
# =========================
function Invoke-SessionLogoff {
    param([int]$SessionId)
    try {
        Write-Log "[LOGOFF] Deconnexion de la session $SessionId (cle absente / relaunch impossible)" -Level "Warning"
        & logoff.exe $SessionId
        return $true
    } catch {
        Write-Log "[ERREUR] Echec du logoff pour la session $SessionId : $_" -Level "Error"
        return $false
    }
}

# =========================
# FONCTION Invoke-ProcessRelaunch
# =========================
function Invoke-ProcessRelaunch {
    param(
        [int]$SessionId,
        [string]$ExePath
    )

    if (-not (Test-Path $ExePath)) {
        Write-Log "[ERREUR] Chemin exe introuvable pour relaunch (session $SessionId) : $ExePath" -Level "Error"
        return $false
    }

    try {
        $userProcess = Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" -ErrorAction SilentlyContinue |
                       Where-Object { $_.SessionId -eq $SessionId } | Select-Object -First 1

        if (-not $userProcess) {
            Write-Log "[ERREUR] Impossible de trouver un process utilisateur (explorer.exe) pour la session $SessionId" -Level "Error"
            return $false
        }

        $taskName = "YubikeyWatchdog_Relaunch_$SessionId_$(Get-Random)"
        $action  = New-ScheduledTaskAction -Execute $ExePath
        $principal = New-ScheduledTaskPrincipal -UserId (Get-ProcessUser -ProcessId $userProcess.ProcessId) -LogonType Interactive
        $task = New-ScheduledTask -Action $action -Principal $principal

        Register-ScheduledTask -TaskName $taskName -InputObject $task -Force | Out-Null
        Start-ScheduledTask -TaskName $taskName
        Start-Sleep -Milliseconds 500
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue

        Write-Log "[RELAUNCH] Tentative de relance de $ExePath pour la session $SessionId" -Level "Info"
        return $true
    }
    catch {
        Write-Log "[ERREUR] Echec du relaunch pour la session $SessionId : $_" -Level "Error"
        return $false
    }
}

# =========================
# FONCTION Remove-DuplicateProcesses
# =========================
function Remove-DuplicateProcesses {
    param([int]$SessionId)

    $procs = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
             Where-Object { $_.Name -eq "$processName.exe" -and $_.SessionId -eq $SessionId }

    if ($procs.Count -gt 1) {
        $sorted = $procs | Sort-Object { $_.CreationDate } -Descending
        $toKill = $sorted | Select-Object -Skip 1

        foreach ($p in $toKill) {
            try {
                Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
                Write-Log "[ANTI-DOUBLON] Process en doublon tue (PID=$($p.ProcessId), session $SessionId)" -Level "Warning"
            } catch {
                Write-Log "[ERREUR] Impossible de tuer le doublon PID=$($p.ProcessId) : $_" -Level "Error"
            }
        }
    }
}

# =========================
# FONCTION Cleanup-OldLogs
# =========================
function Cleanup-OldLogs {
    try {
        $cutoff = (Get-Date).AddDays(-$logRetentionDays)
        $oldLogs = Get-ChildItem -Path $logPath -Filter "watchdog_*.log" -ErrorAction SilentlyContinue |
                   Where-Object { $_.LastWriteTime -lt $cutoff }

        foreach ($file in $oldLogs) {
            try {
                Remove-Item -Path $file.FullName -Force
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
# ETAT INTERNE
# =========================
$sessionState   = @{}
$knownExePaths  = @{}

# =========================
# Log Start plus detaille du chargement de la configuration
# =========================
Write-Log "=========================================" -Level "Info"
Write-Log "YubikeyWatchdog v7.9 demarre" -Level "Success"
Write-Log "Scan normal=${checkInterval}s / intensif=${intensiveCheckInterval}s / grace=${newSessionGracePeriod}s" -Level "Info"
Write-Log "=========================================" -Level "Info"

switch ($configSource) {
    "fichier" {
        Write-Log "Configuration chargee depuis config.json ($configPath)" -Level "Success"
    }
    "erreur" {
        Write-Log "ERREUR lecture config.json - utilisation des valeurs par defaut : $configErrorMessage" -Level "Error"
    }
    "defaut" {
        Write-Log "config.json introuvable - utilisation des valeurs par defaut du script" -Level "Warning"
    }
}

Write-Log "---- Parametres actifs ----" -Level "Info"
Write-Log "processName            = $processName" -Level "Info"
Write-Log "defaultExePath         = $defaultExePath" -Level "Info"
Write-Log "checkInterval          = $checkInterval" -Level "Info"
Write-Log "intensiveCheckInterval = $intensiveCheckInterval" -Level "Info"
Write-Log "newSessionGracePeriod  = $newSessionGracePeriod" -Level "Info"
Write-Log "relaunchWaitDelay      = $relaunchWaitDelay" -Level "Info"
Write-Log "ghostRemovalDelay      = $ghostRemovalDelay" -Level "Info"
Write-Log "summaryInterval        = $summaryInterval" -Level "Info"
Write-Log "logRetentionDays       = $logRetentionDays" -Level "Info"
Write-Log "yubikeyVendorId        = VID_$yubikeyVendorId" -Level "Info"
Write-Log "logPath                = $logPath" -Level "Info"
Write-Log "----------------------------" -Level "Info"

# =========================
# BOUCLE PRINCIPALE
# =========================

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

            if (-not $activeSessions.ContainsKey($sessionId)) {
                $activeSessions[$sessionId] = @{
                    ProcessId = $process.ProcessId
                    User      = (Get-ProcessUser -ProcessId $process.ProcessId)
                }
            }

            if ($process.ExecutablePath) {
                $knownExePaths[$sessionId] = $process.ExecutablePath
            }
        }

        # --- Detection nouvelles sessions ---
        foreach ($sessionId in $activeSessions.Keys) {
            if (-not $sessionState.ContainsKey($sessionId)) {
                Write-Log "[+] Nouvelle session detectee : ID=$sessionId, User=$($activeSessions[$sessionId].User), PID=$($activeSessions[$sessionId].ProcessId)" -Level "Success"
                $sessionState[$sessionId] = @{
                    User               = $activeSessions[$sessionId].User
                    InGracePeriod      = $false
                    GraceStartTime     = $null
                    RelaunchAttempted  = $false
                    RelaunchTime       = $null
                    MissingSince       = $null
                }
            }
        }

        # --- Verification des sessions connues ---
        $sessionsToRemove = @()

        foreach ($sessionId in $sessionState.Keys) {
            $state = $sessionState[$sessionId]
            $isActive = $activeSessions.ContainsKey($sessionId)

            if ($isActive) {
                if ($state.InGracePeriod) {
                    Write-Log "[OK] Process revenu pour la session $sessionId (User=$($state.User)) - fin de la periode de grace" -Level "Success"
                }
                $state.InGracePeriod     = $false
                $state.GraceStartTime    = $null
                $state.RelaunchAttempted = $false
                $state.RelaunchTime      = $null
                $state.MissingSince      = $null

                Remove-DuplicateProcesses -SessionId $sessionId
            }
            else {
                if (-not $state.InGracePeriod) {
                    $state.InGracePeriod  = $true
                    $state.GraceStartTime = $now
                    $state.MissingSince   = $now
                    Write-Log "[!] Process absent pour la session $sessionId (User=$($state.User)) - debut periode de grace (${newSessionGracePeriod}s)" -Level "Warning"
                }
                else {
                    $elapsed = ($now - $state.GraceStartTime).TotalSeconds

                    if ($elapsed -ge $newSessionGracePeriod -and -not $state.RelaunchAttempted) {
                        $keyPresent = Test-YubikeyPhysicalPresence

                        if ($keyPresent) {
                            Write-Log "[GRACE EXPIREE] Cle physique presente - tentative de relaunch pour la session $sessionId" -Level "Info"

                            $exePath = if ($knownExePaths.ContainsKey($sessionId)) { $knownExePaths[$sessionId] } else { $defaultExePath }

                            $relaunchOk = Invoke-ProcessRelaunch -SessionId $sessionId -ExePath $exePath

                            if ($relaunchOk) {
                                $state.RelaunchAttempted = $true
                                $state.RelaunchTime      = $now
                            }
                            else {
                                Write-Log "[ECHEC RELAUNCH] Bascule sur logoff de secours pour la session $sessionId" -Level "Error"
                                Invoke-SessionLogoff -SessionId $sessionId
                                $sessionsToRemove += $sessionId
                            }
                        }
                        else {
                            Write-Log "[GRACE EXPIREE] Cle physique absente - logoff de la session $sessionId" -Level "Warning"
                            Invoke-SessionLogoff -SessionId $sessionId
                            $sessionsToRemove += $sessionId
                        }
                    }
                    elseif ($state.RelaunchAttempted) {
                        $elapsedSinceRelaunch = ($now - $state.RelaunchTime).TotalSeconds

                        if ($elapsedSinceRelaunch -ge $relaunchWaitDelay) {
                            $stillMissing = -not (Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
                                          Where-Object { $_.Name -eq "$processName.exe" -and $_.SessionId -eq $sessionId })

                            if ($stillMissing) {
                                Write-Log "[ECHEC RELAUNCH] Process toujours absent apres relaunch - logoff de la session $sessionId" -Level "Error"
                                Invoke-SessionLogoff -SessionId $sessionId
                                $sessionsToRemove += $sessionId
                            }
                            else {
                                Write-Log "[SUCCES RELAUNCH] Process relance avec succes pour la session $sessionId" -Level "Success"
                                $state.InGracePeriod     = $false
                                $state.RelaunchAttempted = $false
                                $state.RelaunchTime      = $null
                            }
                        }
                    }
                }
            }
        }

        foreach ($sessionId in $sessionsToRemove) {
            $sessionState.Remove($sessionId)
            $knownExePaths.Remove($sessionId)
        }

        # --- Resume periodique ---
        if (($now - $lastSummaryTime).TotalSeconds -ge $summaryInterval) {
            $activeCount = $sessionState.Count
            Write-Log "[RESUME] Sessions suivies : $activeCount" -Level "Info"

            if ($activeCount -gt 0) {
                foreach ($sessionId in $sessionState.Keys) {
                    $state = $sessionState[$sessionId]
                    $statusLabel = if ($state.InGracePeriod) { "EN GRACE" } else { "OK" }

                    Write-Log "    -> Session ID=$sessionId | User=$($state.User) | Etat=$statusLabel" -Level "Info"
                }
            }

            $lastSummaryTime = $now
        }

        # --- Nettoyage logs quotidien ---
        if ($now.Day -ne $lastCleanupDay) {
            Cleanup-OldLogs
            $lastCleanupDay = $now.Day
        }

        # --- Intervalle adaptatif ---
        $anyInGrace = $sessionState.Values | Where-Object { $_.InGracePeriod } | Select-Object -First 1
        if ($anyInGrace) {
            Start-Sleep -Seconds $intensiveCheckInterval
        } else {
            Start-Sleep -Seconds $checkInterval
        }
    }
    catch {
        Write-Log "[ERREUR CRITIQUE] Boucle principale : $_" -Level "Error"
        Start-Sleep -Seconds 2
    }
}
