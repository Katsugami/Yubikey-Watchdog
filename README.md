# 🔐 YubikeyWatchdog

**Service Windows de surveillance YubiKey** — détecte le retrait physique de la clé, tente une relance automatique de l'application, et force une déconnexion de session si nécessaire.

![Platform](https://img.shields.io/badge/platform-Windows-blue)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-blue)
![Status](https://img.shields.io/badge/status-testing-yellow)

---

## Table des matières

- [À propos](#à-propos)
- [Fonctionnement](#fonctionnement)
- [Cas d'usage](#cas-dusage)
- [Dépendances](#dépendances)
- [Prérequis](#prérequis)
- [Utilisation du gestionnaire (install.bat)](#utilisation-du-gestionnaire-installbat)
- [Configuration (config.json)](#configuration-configjson)
- [Gestion manuelle du service (NSSM)](#gestion-manuelle-du-service-nssm)
- [Logs](#logs)
- [Test manuel](#test-manuel)
- [Dépannage](#dépannage)
- [Désinstallation](#désinstallation)
- [Notes importantes](#notes-importantes)

---

## À propos

**YubikeyWatchdog** est un service Windows de sécurité qui :

- Surveille en permanence le processus **YubiKey Removal Behavior** pour chaque session utilisateur
- Détecte le retrait physique de la YubiKey en quasi temps réel (< 1s)
- **Tente une relance automatique** de l'application si le processus disparaît alors que la clé est toujours physiquement présente
- Déclenche une déconnexion forcée uniquement si le relaunch échoue ou si la clé est réellement absente
- Force les utilisateurs à se reconnecter avec leur YubiKey
- Empêche la désactivation par les utilisateurs standards (droits admin requis)
- Évite les faux positifs grâce à une période de grâce et une vérification accélérée

---

## Fonctionnement

### YubiKey Removal Behavior

- Application native Windows qui surveille la présence de la YubiKey
- Démarre automatiquement à chaque session utilisateur
- Déclenche un verrouillage ou une déconnexion si la clé est retirée

### YubikeyWatchdog (notre service — v7.9)

- Surveille chaque session Windows active indépendamment (multi-session)
- **Scan normal** : vérifie la présence du processus toutes les 1 seconde
- **Scan intensif** : dès qu'une absence est détectée, passe en vérification accélérée à 100ms
- **Période de grâce de 5 secondes** avant de déclencher une action, pour absorber :
  - Les redémarrages normaux du processus (changement de PID)
  - Les micro-coupures/latences du service Windows
- **Détection physique du retrait USB** :
  - Si la YubiKey est physiquement débranchée → logoff immédiat
  - Si le processus redémarre simplement (PID différent) → aucune action, juste un log
- **🆕 Relance automatique de l'application (nouveauté v7.9)** :
  - Si le processus disparaît alors que la YubiKey est **toujours branchée**, le service détecte dynamiquement le chemin de l'exécutable (avec fallback sur un chemin par défaut) et tente de **relancer l'application** dans le contexte de la session utilisateur concernée (via une tâche planifiée temporaire)
  - Une vérification **anti-doublon** est effectuée après le relaunch : si deux instances tournent pour la même session, la plus ancienne est terminée automatiquement
  - Si le relaunch réussit → la session reprend son suivi normal, aucun logoff n'est déclenché
  - Si le relaunch échoue, ou si le processus reste absent après le délai d'attente post-relaunch → **logoff de secours** (comportement identique aux versions précédentes)
  - Ce mécanisme évite les déconnexions inutiles en cas de crash ou fermeture accidentelle du processus, tout en gardant la sécurité intacte si la clé est réellement retirée
- **Gestion multi-session** : chaque nouvelle session (ID, PID, User) est suivie indépendamment
- **Résumé périodique détaillé** : liste chaque session suivie avec User, ID et état (`OK` / `EN GRACE`)
- **Configuration externalisée** via `config.json`, sans modifier le code
- **Logs journaliers automatiques** avec purge après 30 jours
- Seuls les administrateurs peuvent arrêter le service, désactiver le démarrage auto ou modifier la config

---

## Cas d'usage

- **Sécurité renforcée** : empêcher les utilisateurs de contourner la protection YubiKey
- **Environnements critiques** : postes administratifs, salles serveurs
- **Contrôle strict** : obliger les utilisateurs à garder leur YubiKey branchée
- **Continuité de service** : évite les déconnexions abusives en cas de crash du processus alors que la clé reste branchée
- **Multi-utilisateurs** : fonctionne avec plusieurs sessions ouvertes (RDP, Fast User Switching...)

---

## Dépendances

- **YubiKey Removal Behavior** (fourni dans `payload/script/`)
  - Doit être lancé au démarrage de chaque session
- **Une YubiKey branchée**
  - Tous les modèles compatibles (YubiKey 5, Security Key, etc.)

---

## Prérequis

- Windows (testé sur Windows 10/11 et Server 2019/2022)
- YubiKey (tout modèle compatible)
- PowerShell 5.1+ (inclus par défaut)
- NSSM (fourni dans `payload/nssm.exe`)
- Droits administrateur (le `.bat` s'élève automatiquement)

---

## Utilisation du gestionnaire (install.bat)

Le moyen recommandé d'installer, mettre à jour ou gérer le service est `install.bat`, fourni à la racine de l'archive.

### Lancement

1. Double-cliquer sur `install.bat`
2. Accepter l'élévation UAC
3. Le menu principal s'affiche avec l'état actuel :

        YubikeyWatchdog
        ============================================
        Service   : NON INSTALLE
        Dossier   : ABSENT
        ============================================

          1. Installer
          2. Quitter

### Options du menu

| Option | Disponible quand... | Action |
|---|---|---|
| Installer | Dossier absent | Copie, installe et démarre le service |
| Mettre à jour | Nouvelle version détectée | Remplace les fichiers et redémarre le service |
| Démarrer | Service arrêté | Démarre le service |
| Arrêter | Service actif | Arrête le service |
| Redémarrer | Service actif | Redémarre le service |
| Éditer (nssm edit) | Service installé | Ouvre l'éditeur NSSM |
| Voir les logs | Service installé | Affiche le log du jour en direct |
| Désinstaller | Service/dossier présent | Ouvre le sous-menu |
| Quitter | Toujours | Ferme le gestionnaire |

### Sous-menu Désinstallation

    Desinstallation
    ============================================
      1. Supprimer uniquement le service
      2. Supprimer le service et le dossier
      3. Annuler

- **1** : supprime le service, conserve les fichiers
- **2** : suppression complète (logs conservés)

### Cas d'usage typiques

**Première installation :**
1. Extraire l'archive
2. Lancer `install.bat` → "Installer"
3. Le service démarre automatiquement

**Mise à jour :**
1. Remplacer les fichiers source
2. Lancer `install.bat` → "Mettre à jour" (proposé automatiquement)

**Vérification rapide :**
Ouvrir `install.bat` — l'état s'affiche immédiatement en couleur.

---

## Configuration (config.json)

Il est possible de personnaliser le comportement via un fichier `config.json` placé dans `payload/script/`, à côté de `watchdog.ps1`.

### Exemple

    {
        "processName": "YubikeyRemovalBehavior",
        "defaultExePath": "C:\\Program Files\\Yubico\\Yubikey Removal Behavior\\YubikeyRemovalBehavior.exe",
        "checkInterval": 1,
        "intensiveCheckInterval": 0.1,
        "newSessionGracePeriod": 5,
        "relaunchWaitDelay": 5,
        "ghostRemovalDelay": 5,
        "summaryInterval": 300,
        "logRetentionDays": 30,
        "yubicoVendorId": "VID_1050",
        "logFolder": "C:\\ProgramData\\YubikeyWatchdog"
    }

### Paramètres disponibles

| Paramètre | Défaut | Description |
|---|---|---|
| `processName` | YubikeyRemovalBehavior | Nom du processus surveillé (sans .exe) |
| `defaultExePath` | Chemin par défaut Yubico | Chemin de secours utilisé pour le relaunch si le chemin dynamique est introuvable |
| `checkInterval` | 1 | Intervalle (s) entre scans normaux |
| `intensiveCheckInterval` | 0.1 | Intervalle (s) pendant la période de grâce |
| `newSessionGracePeriod` | 5 | Délai (s) avant tentative de relaunch / confirmation logoff |
| `relaunchWaitDelay` | 5 | Délai (s) après relaunch avant vérification anti-doublon / succès |
| `ghostRemovalDelay` | 5 | Délai (s) avant retrait d'une session fantôme |
| `summaryInterval` | 300 | Intervalle (s) entre résumés dans les logs |
| `logRetentionDays` | 30 | Jours de conservation des logs |
| `yubicoVendorId` | VID_1050 | ID fabricant USB Yubico |
| `logFolder` | C:\ProgramData\YubikeyWatchdog | Dossier des logs |

Si `config.json` est absent/invalide, les valeurs par défaut sont utilisées (loggé au démarrage).

Un redémarrage du service est nécessaire après modification.

---

## Gestion manuelle du service (NSSM)

### Se déplacer dans le dossier

    cd "C:\Program Files\Yubico\Yubikey Watchdog\payload"

### Commandes principales

    # Démarrer
    .\nssm.exe start "YubikeyWatchdog"

    # Arrêter
    .\nssm.exe stop "YubikeyWatchdog"

    # Redémarrer
    .\nssm.exe restart "YubikeyWatchdog"

    # Statut
    .\nssm.exe status "YubikeyWatchdog"

    # Éditer
    .\nssm.exe edit "YubikeyWatchdog"

    # Supprimer
    .\nssm.exe remove "YubikeyWatchdog" confirm

### Modifier la description

    .\nssm.exe set "YubikeyWatchdog" Description "Surveille la presence de la Yubikey, relance l'application si besoin et deconnecte la session en cas de retrait."

### Chemin PowerShell

    C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe

---

## Logs

### Via le gestionnaire

`install.bat` → "Voir les logs en temps réel"

### Manuellement

    Get-Content "C:\ProgramData\YubikeyWatchdog\watchdog_$(Get-Date -Format 'yyyy-MM-dd').log" -Wait -Tail 50

### Emplacement

    C:\ProgramData\YubikeyWatchdog\watchdog_AAAA-MM-JJ.log

Un fichier par jour, purge automatique après 30 jours (paramétrable).

### Niveaux de log

| Niveau | Signification |
|---|---|
| `[Normal]` / `[Info]` | Démarrage, session détectée, tentative de relaunch, résumé périodique |
| `[Success]` | Relaunch réussi, retour du processus |
| `[Warning]` | Grâce, changement PID, retrait détecté, logoff, anti-doublon |
| `[Error]` | Erreur critique, échec de relaunch |

---

## Test manuel

### Arrêter le service

    .\nssm.exe stop "YubikeyWatchdog"

### Lancer manuellement

    powershell.exe -ExecutionPolicy Bypass -File "C:\Program Files\Yubico\Yubikey Watchdog\payload\script\watchdog.ps1"

Boucle infinie, logs en direct. `Ctrl+C` pour arrêter.

### Redémarrer le service après test

    .\nssm.exe start "YubikeyWatchdog"

⚠️ Ne jamais faire tourner le script en même temps que le service (double logoff, logs mélangés).

---

## Dépannage

| Erreur | Cause probable | Solution |
|---|---|---|
| Service ne démarre pas | Chemin/guillemets incorrects | Vérifier via `nssm edit` |
| Fichier introuvable | Script mal placé | Vérifier `payload/script/`, relancer `install.bat` |
| Erreur PowerShell | Policy bloquante | Vérifier `-ExecutionPolicy Bypass` |
| Service s'arrête immédiatement | Erreur dans le script | Consulter les logs / test manuel |
| Permission refusée | `install.bat` non admin | Relance auto-élevée normalement |
| Déconnexion inattendue | Faux positif | Vérifier veille/réveil dans les logs |
| Relaunch échoue systématiquement | `defaultExePath` incorrect ou droits insuffisants | Vérifier le chemin dans `config.json` et les permissions de la tâche planifiée |
| config.json ignoré | JSON invalide/mal placé | Vérifier emplacement et syntaxe |
| Description manquante | Réinstallation ancienne version | Relancer `install.bat` à jour |
| Accents illisibles | Mauvais encodage | Sauvegarder en UTF-8 (BOM pour .ps1) |

### Vérifier le statut

    .\nssm.exe status "YubikeyWatchdog"

---

## Désinstallation

### Via le gestionnaire (recommandé)

`install.bat` → "Désinstaller" → choisir l'option souhaitée

### Manuellement

    .\nssm.exe stop "YubikeyWatchdog"
    .\nssm.exe remove "YubikeyWatchdog" confirm
    Remove-Item -Recurse -Force "C:\Program Files\Yubico\Yubikey Watchdog"
    Remove-Item -Recurse -Force "C:\ProgramData\YubikeyWatchdog"

---

## Notes importantes

> **Élévation automatique** — `install.bat` s'élève seul, inutile de le lancer en admin manuellement
>
> **Démarrage auto** — le service démarre avec Windows
>
> **Résilience** — redémarrage automatique en cas d'erreur
>
> **Anti-faux-positifs** — période de grâce 5s + détection physique USB
>
> **🆕 Relance automatique** — si la clé reste branchée mais que le processus disparaît, l'application est relancée automatiquement avant tout logoff
>
> **Configurable** — personnalisation sans code via `config.json`
>
> **Statut** — phase de test de stabilité longue durée avant déploiement définitif