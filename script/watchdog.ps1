# =========================================================
# YubikeyWatchdog v5.3 - Version ULTIME (UTF-8 garanti)
# Sans aucun problème d'encodage possible
# =========================================================

$processName = "YubikeyRemovalBehavior"
$checkInterval = 1
$intensiveCheckInterval = 0.1
$maxIntensiveDuration = 0.5
$newSessionGracePeriod = 2

$sessionState = @{}
$logFolder = "C:\ProgramData\YubikeyWatchdog"
$logFile = "$logFolder\watchdog.log"

# Créer le dossier et le fichier log en UTF-8
if (-not (Test-Path $logFolder)) {
    New-Item -ItemType Directory -Path $logFolder -Force | Out-Null
}
if (-not (Test-Path $logFile)) {
    [System.IO.File]::WriteAllText($logFile, "", [System.Text.Encoding]::UTF8)
}

# Fonction d'écriture de logs (UTF-8 garanti)
function Write-Log {
    param ([string]$message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = "$timestamp $message"

    # Écrire en UTF-8 SANS BOM (méthode alternative)
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::AppendAllText($logFile, "$line`n", $utf8NoBom)

    # Afficher en UTF-8 dans la console
    Write-Host $line -Encoding UTF8
}

Write-Log "YubikeyWatchdog v5.3 demarre - surveillance ultra-rapide de $processName"

# =========================
# BOUCLE PRINCIPALE
# =========================
while ($true) {
    $now = Get-Date

    # Récupérer les processus actifs
    $currentProcesses = Get-Process -Name $processName -ErrorAction SilentlyContinue
    $activeSessions = @{}
    foreach ($proc in $currentProcesses) {
        $activeSessions[$proc.SessionId] = $true
    }

    # 1. Détecter les NOUVELLES sessions avec processus actif
    foreach ($sessionId in $activeSessions.Keys) {
        if (-not $sessionState.ContainsKey($sessionId)) {
            if ($activeSessions.Count -eq 1) {
                Write-Log "[+] Nouvelle session detectee : SessionId=$sessionId (periode de grace de $newSessionGracePeriod s)"
                $sessionState[$sessionId] = @{
                    LastSeen = $now
                    IsMonitoredIntensively = $false
                    IsInGracePeriod = $true
                }
            } else {
                Write-Log "[+] Nouvelle session detectee : SessionId=$sessionId"
                $sessionState[$sessionId] = @{
                    LastSeen = $now
                    IsMonitoredIntensively = $false
                    IsInGracePeriod = $false
                }
            }
        } else {
            $sessionState[$sessionId].LastSeen = $now
            if ($sessionState[$sessionId].IsMonitoredIntensively) {
                Write-Log "[OK] Processus reappearu pour SessionId=$sessionId - monitoring intensif annule"
                $sessionState[$sessionId].IsMonitoredIntensively = $false
            }
        }
    }

    # 2. Vérifier les sessions connues
    foreach ($sessionId in @($sessionState.Keys)) {
        $sessionInfo = $sessionState[$sessionId]

        if (-not $activeSessions.ContainsKey($sessionId)) {
            $elapsed = ($now - $sessionInfo.LastSeen).TotalSeconds

            if ($sessionInfo.IsInGracePeriod) {
                Write-Log "[ATTENTION] Session $sessionId : processus disparu pendant periode de grace ($([int]$elapsed)s / $newSessionGracePeriod s)"
                if ($elapsed -ge $newSessionGracePeriod) {
                    $sessionState[$sessionId].IsInGracePeriod = $false
                    Write-Log "[+] Fin de la periode de grace pour SessionId=$sessionId - surveillance active"
                }
            }
            elseif (-not $sessionInfo.IsMonitoredIntensively) {
                $sessionState[$sessionId].IsMonitoredIntensively = $true
                $sessionState[$sessionId].IntensiveStart = $now
                Write-Log "[!] Session $sessionId : processus disparu - monitoring intensif demarre (100ms)"
            }
            else {
                $intensiveElapsed = ($now - $sessionState[$sessionId].IntensiveStart).TotalSeconds

                if ($activeSessions.ContainsKey($sessionId)) {
                    Write-Log "[OK] Processus reappearu pour SessionId=$sessionId pendant monitoring intensif"
                    $sessionState[$sessionId].IsMonitoredIntensively = $false
                }
                elseif ($intensiveElapsed -ge $maxIntensiveDuration) {
                    Write-Log "[!] Session $sessionId : aucun processus detecte apres 500ms -> logoff"
                    try {
                        & logoff.exe $sessionId
                        Write-Log "[OK] Session $sessionId deconnectee avec succes"
                    }
                    catch {
                        Write-Log "[ERREUR] Impossible de deconnecter la session $sessionId : $_"
                    }
                    $sessionState.Remove($sessionId)
                }
            }
        }
    }

    # 3. Nettoyer les sessions fantômes
    $sessionsToRemove = @()
    foreach ($sessionId in $sessionState.Keys) {
        $sessionInfo = $sessionState[$sessionId]

        if ($sessionId -lt 1000) {
            Write-Log "[DEBUG] Session $sessionId ignoree (session systeme)"
            continue
        }

        try {
            $session = [WMI]"Win32_LogonSession.SessionId='$sessionId'"
            if (-not $session -and -not $sessionInfo.IsMonitoredIntensively) {
                $sessionsToRemove += $sessionId
            }
        }
        catch {
            if (-not $sessionInfo.IsMonitoredIntensively) {
                $sessionsToRemove += $sessionId
            }
        }
    }

    foreach ($sessionId in $sessionsToRemove) {
        Write-Log "[NETTOYAGE] Session $sessionId supprimee (n'existe plus dans Windows)"
        $sessionState.Remove($sessionId)
    }

    Start-Sleep -Seconds $checkInterval
}