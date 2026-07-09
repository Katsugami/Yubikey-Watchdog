# 🔐 YubikeyWatchdog

**Service Windows de surveillance YubiKey** — détecte le retrait physique de la clé et force une déconnexion de session automatique.

![Platform](https://img.shields.io/badge/platform-Windows-blue)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-blue)
![Status](https://img.shields.io/badge/status-testing-yellow)

---

## Table des matières

- [À propos](#à-propos)
- [Fonctionnement](#fonctionnement)
- [Cas d'usage](#cas-dusage)
- [Prérequis](#prérequis)
- [Installation](#installation)
- [Gestion du service](#gestion-du-service)
- [Logs](#logs)
- [Test manuel](#test-manuel-du-script)
- [Dépannage](#dépannage)
- [Désinstallation](#désinstallation)
- [Licence](#licence)

## À propos

**YubikeyWatchdog** est un service Windows de sécurité qui :

- Surveille en permanence le processus **YubiKey Removal Behavior** pour chaque session utilisateur
- Détecte le retrait physique de la YubiKey en quasi temps réel (< 1s)
- Déclenche une déconnexion forcée si le processus est absent ou tué
- Force les utilisateurs à se reconnecter avec leur YubiKey
- Empêche la désactivation par les utilisateurs standards (droits admin requis)
- Évite les faux positifs grâce à une période de grâce et une vérification accélérée

## Fonctionnement

### YubiKey Removal Behavior

Application native Windows qui surveille la présence de la YubiKey, démarre à chaque session utilisateur et déclenche un verrouillage/déconnexion si la clé est retirée.

### YubikeyWatchdog (v7.7)

- **Surveille chaque session Windows active** indépendamment (multi-session)
- **Scan normal** : vérifie la présence du processus toutes les **1 seconde**
- **Scan intensif** : dès qu'une absence est détectée, passe en vérification accélérée à **100ms**
- **Période de grâce de 5 secondes** avant toute action, pour absorber :
  - les redémarrages normaux du processus (changement de PID)
  - les micro-coupures/latences du service Windows
- **Détection physique du retrait USB** :
  - clé débranchée physiquement → logoff immédiat, sans attendre la fin des 5s
  - processus qui redémarre simplement (PID différent) → aucune action, juste un log d'info
  - processus toujours absent après 5s → logoff automatique
- **Gestion multi-session** : chaque session (`ID`, `PID`, `User`) est suivie indépendamment
- **Logs journaliers automatiques**, purge après **30 jours**
- Seuls les **administrateurs** peuvent arrêter le service, désactiver le démarrage auto ou modifier la config

## Cas d'usage

- Empêcher le contournement de la protection YubiKey
- Postes administratifs, salles serveurs
- Environnements multi-utilisateurs (RDP, Fast User Switching)

## Prérequis

- Windows 10/11 ou Server 2019/2022
- YubiKey (tout modèle compatible)
- PowerShell 5.1+
- [NSSM](https://nssm.cc/) (fourni dans le dossier d'installation)
- Droits administrateur

## Installation

### 1. Extraction

Extraire l'archive dans `C:\Program Files\Yubico\Yubikey Watchdog`, en vérifiant la présence de :

```
nssm.exe
script\watchdog.ps1
```

### 2. PowerShell en administrateur

Clic droit sur le menu Démarrer → **Terminal Windows (Admin)**, puis valider l'UAC.

### 3. Se placer dans le dossier

```powershell
cd "C:\Program Files\Yubico\Yubikey Watchdog"
```

### 4. Créer et configurer le service

```powershell
.\nssm.exe install "YubikeyWatchdog" powershell
.\nssm.exe set "YubikeyWatchdog" AppParameters "-ExecutionPolicy Bypass -File `"C:\Program Files\Yubico\Yubikey Watchdog\script\watchdog.ps1`""
.\nssm.exe set "YubikeyWatchdog" Start SERVICE_AUTO_START
.\nssm.exe set "YubikeyWatchdog" AppExit Default Restart
```

### 5. Démarrer le service

```powershell
.\nssm.exe start "YubikeyWatchdog"
```

> Si le chemin pose problème (espaces), utiliser `.\nssm edit YubikeyWatchdog` et vérifier les guillemets dans le champ **Arguments**.

## Gestion du service

```powershell
.\nssm.exe start "YubikeyWatchdog"      # Démarrer
.\nssm.exe stop "YubikeyWatchdog"       # Arrêter
.\nssm.exe restart "YubikeyWatchdog"    # Redémarrer
.\nssm.exe status "YubikeyWatchdog"     # Statut
.\nssm edit YubikeyWatchdog             # Éditer la config
.\nssm.exe remove "YubikeyWatchdog" confirm  # Supprimer
```

## Logs

```powershell
Get-Content "C:\ProgramData\YubikeyWatchdog\watchdog_$(Get-Date -Format 'yyyy-MM-dd').log" -Wait -Tail 50
```

Emplacement : `C:\ProgramData\YubikeyWatchdog\watchdog_AAAA-MM-JJ.log`
Rotation automatique après **30 jours**.

| Niveau | Signification |
|---|---|
| `[Normal]` | Démarrage, session détectée, résumé périodique |
| `[Warning]` | Grâce, changement de PID, retrait physique, logoff |

## Test manuel du script

```powershell
.\nssm.exe stop "YubikeyWatchdog"
powershell.exe -ExecutionPolicy Bypass -File "C:\Program Files\Yubico\Yubikey Watchdog\script\watchdog.ps1"
```

`Ctrl+C` pour arrêter, puis relancer le service :

```powershell
.\nssm.exe start "YubikeyWatchdog"
```

⚠️ Ne jamais faire tourner le script manuellement **et** le service en même temps (double logoff, logs mélangés).

## Dépannage

| Erreur | Cause probable | Solution |
|---|---|---|
| Service ne démarre pas | Chemin/guillemets incorrects | Vérifier via `nssm edit` |
| Fichier introuvable | Script mal placé | Vérifier `script\watchdog.ps1` |
| Erreur PowerShell | Execution Policy | Vérifier `-ExecutionPolicy Bypass` |
| Service s'arrête aussitôt | Erreur dans le script | Consulter les logs |
| Permission refusée | PowerShell non admin | Relancer en admin |
| Déconnexion inattendue | Faux positif | Vérifier logs / veille-réveil |

## Désinstallation

```powershell
.\nssm.exe stop "YubikeyWatchdog"
.\nssm.exe remove "YubikeyWatchdog" confirm
Remove-Item -Recurse -Force "C:\Program Files\Yubico\Yubikey Watchdog"
Remove-Item -Recurse -Force "C:\ProgramData\YubikeyWatchdog"
```

## Notes

- Toujours lancer PowerShell en administrateur
- Démarrage automatique avec Windows
- Redémarrage auto en cas d'erreur
- Période de grâce de 5s + détection physique USB contre les faux positifs
- Version actuellement en **phase de test de stabilité** longue durée

## Licence

À définir (MIT, GPL, usage interne...).
