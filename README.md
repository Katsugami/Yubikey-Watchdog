# 🔐 YubikeyWatchdog

Service Windows de surveillance YubiKey — détecte le retrait physique de la clé et force une déconnexion de session automatique.

`platform: Windows` `PowerShell: 5.1+` `status: testing`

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
- Déclenche une déconnexion forcée si le processus est absent ou tué
- Force les utilisateurs à se reconnecter avec leur YubiKey
- Empêche la désactivation par les utilisateurs standards (droits admin requis)
- Évite les faux positifs grâce à une période de grâce et une vérification accélérée

---

## Fonctionnement

### YubiKey Removal Behavior

- Application native Windows qui surveille la présence de la YubiKey
- Démarre automatiquement à chaque session utilisateur
- Déclenche un verrouillage ou une déconnexion si la clé est retirée

### YubikeyWatchdog (notre service — v7.8)

- Surveille chaque session Windows active indépendamment (multi-session)
- **Scan normal** : vérifie la présence du processus toutes les 1 seconde
- **Scan intensif** : dès qu'une absence est détectée, passe en vérification accélérée à 100ms
- **Période de grâce de 5 secondes** avant de déclencher une action, pour absorber :
  - Les redémarrages normaux du processus (changement de PID)
  - Les micro-coupures/latences du service Windows
- **Détection physique du retrait USB** :
  - Si la YubiKey est physiquement débranchée → logoff immédiat (dès confirmation, sans attendre la fin des 5s)
  - Si le processus redémarre simplement (PID différent) → aucune action, juste un log d'information
  - Si le processus reste absent après les 5s de grâce → logoff automatique
- **Gestion multi-session** : chaque nouvelle session ouverte (ID, PID, User) est détectée et suivie indépendamment
- **Configuration externalisée** : personnalisation possible via un fichier `config.json`, sans modifier le code
- **Logs journaliers automatiques** avec purge des logs de plus de 30 jours
- Seuls les administrateurs peuvent :
  - Arrêter le service
  - Désactiver le démarrage automatique
  - Modifier la configuration

---

## Cas d'usage

- **Sécurité renforcée** : empêcher les utilisateurs de contourner la protection YubiKey
- **Environnements critiques** : postes administratifs, salles serveurs
- **Contrôle strict** : obliger les utilisateurs à garder leur YubiKey branchée
- **Multi-utilisateurs** : fonctionne même avec plusieurs sessions ouvertes simultanément (RDP, Fast User Switching, etc.)

---

## Dépendances

- **YubiKey Removal Behavior** (fourni dans `payload/script/`)
  - Application native Windows qui surveille la YubiKey
  - Doit être lancé au démarrage de chaque session
- **Une YubiKey branchée**
  - Tous les modèles compatibles (YubiKey 5, Security Key, etc.)
  - Doit rester connectée pour éviter les déconnexions

---

## Prérequis

- Windows (testé sur Windows 10/11 et Server 2019/2022)
- YubiKey (tout modèle compatible)
- PowerShell 5.1+ (inclus par défaut)
- NSSM (fourni dans `payload/nssm.exe`)
- Droits administrateur pour l'installation (le `.bat` s'élève automatiquement)

---

## Utilisation du gestionnaire (install.bat)

Le moyen recommandé d'installer, mettre à jour ou gérer le service est le script `install.bat` fourni à la racine de l'archive. Il s'occupe de tout automatiquement (élévation admin, copie des fichiers, configuration NSSM, description du service, etc.).

### Lancement

1. Double-cliquer sur `install.bat`
2. Une demande d'élévation UAC apparaît → cliquer sur **Oui**
3. Le menu principal s'affiche avec l'état actuel du service et du dossier d'installation :

    YubikeyWatchdog
    ============================================
    Service   : NON INSTALLE
    Dossier   : ABSENT
    ============================================

      1. Installer
      2. Quitter

### Options du menu

Le menu s'adapte dynamiquement selon l'état détecté :

| Option | Disponible quand... | Action |
|---|---|---|
| Installer | Le dossier d'installation est absent | Copie les fichiers, installe et démarre le service |
| Mettre à jour | Une nouvelle version de `nssm.exe` ou `watchdog.ps1` est détectée | Arrête le service, remplace les fichiers, redémarre le service |
| Démarrer le service | Le service est installé mais arrêté | Démarre le service |
| Arrêter le service | Le service est en cours d'exécution | Arrête le service |
| Redémarrer le service | Le service est en cours d'exécution | Redémarre le service |
| Éditer le service (nssm edit) | Le service est installé | Ouvre l'éditeur graphique NSSM |
| Voir les logs en temps réel | Le service est installé | Affiche en direct le log du jour |
| Désinstaller | Le service et/ou le dossier existe | Ouvre le sous-menu de désinstallation |
| Quitter | Toujours | Ferme le gestionnaire |

### Sous-menu Désinstallation

    Desinstallation
    ============================================
      1. Supprimer uniquement le service
      2. Supprimer le service et le dossier
      3. Annuler

- **Option 1** : supprime le service Windows (NSSM) mais conserve les fichiers d'installation
- **Option 2** : supprime tout — service + dossier d'installation complet (les logs sont conservés)

### Cas d'usage typiques

**Première installation :**
1. Extraire l'archive dans un dossier temporaire
2. Lancer `install.bat`
3. Choisir "1. Installer"
4. Le service démarre automatiquement

**Mise à jour vers une nouvelle version :**
1. Remplacer les fichiers dans le dossier source
2. Lancer `install.bat`
3. Le menu détecte automatiquement la différence et propose "Mettre à jour"
4. Choisir cette option → le service est arrêté, mis à jour, puis redémarré

**Vérification rapide de l'état :**
Il suffit d'ouvrir `install.bat` : l'état du service (RUNNING/STOPPED/NON INSTALLE) et du dossier (COMPLET/INCOMPLET/ABSENT) est affiché immédiatement en haut du menu, en couleur.

---

## Configuration (config.json)

Depuis la v7.8, il est possible de personnaliser le comportement du service sans modifier le script en créant un fichier `config.json` à côté de `watchdog.ps1` (dans `payload/script/`).

### Exemple de config.json

    {
        "processName": "YubikeyRemovalBehavior",
        "checkInterval": 1,
        "intensiveCheckInterval": 0.1,
        "newSessionGracePeriod": 5,
        "ghostRemovalDelay": 5,
        "summaryInterval": 300,
        "logRetentionDays": 30,
        "yubicoVendorId": "VID_1050",
        "logFolder": "C:\\ProgramData\\YubikeyWatchdog"
    }

### Paramètres disponibles

| Paramètre | Défaut | Description |
|---|---|---|
| processName | YubikeyRemovalBehavior | Nom du processus à surveiller (sans .exe) |
| checkInterval | 1 | Intervalle (secondes) entre chaque scan en régime normal |
| intensiveCheckInterval | 0.1 | Intervalle (secondes) entre chaque scan pendant la période de grâce |
| newSessionGracePeriod | 5 | Délai (secondes) avant de confirmer une absence et déclencher le logoff |
| ghostRemovalDelay | 5 | Délai (secondes) après la fin de grâce avant de retirer une session fantôme du suivi |
| summaryInterval | 300 | Intervalle (secondes) entre chaque résumé des sessions suivies dans les logs |
| logRetentionDays | 30 | Nombre de jours de conservation des fichiers de logs |
| yubicoVendorId | VID_1050 | Identifiant fabricant USB Yubico utilisé pour la détection physique du retrait |
| logFolder | C:\ProgramData\YubikeyWatchdog | Dossier de destination des logs |

⚠️ Si `config.json` est absent, invalide ou illisible, le script utilise automatiquement les valeurs par défaut et l'indique dans les logs au démarrage.

💡 Après modification de `config.json`, il faut redémarrer le service (via `install.bat` ou `nssm restart`) pour que les changements soient pris en compte.

---

## Gestion manuelle du service (NSSM)

Bien que `install.bat` couvre la majorité des besoins, voici les commandes NSSM équivalentes pour une gestion manuelle avancée.

### Se déplacer dans le dossier d'installation

    cd "C:\Program Files\Yubico\Yubikey Watchdog\payload"

### Commandes principales

    # Démarrer le service
    .\nssm.exe start "YubikeyWatchdog"

    # Arrêter le service
    .\nssm.exe stop "YubikeyWatchdog"

    # Redémarrer le service
    .\nssm.exe restart "YubikeyWatchdog"

    # Vérifier le statut du service
    .\nssm.exe status "YubikeyWatchdog"

    # Éditer la configuration (chemin, description, redémarrage auto...)
    .\nssm.exe edit "YubikeyWatchdog"

    # Supprimer le service (avec confirmation)
    .\nssm.exe remove "YubikeyWatchdog" confirm

### Modifier la description du service

    .\nssm.exe set "YubikeyWatchdog" Description "Surveille la presence de la Yubikey et deconnecte la session en cas de retrait."

### Chemin de l'exécutable PowerShell

    C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe

---

## Logs

### Via le gestionnaire

Dans `install.bat`, choisir "Voir les logs en temps réel" — affiche automatiquement les 50 dernières lignes du log du jour, en direct.

### Manuellement

    Get-Content "C:\ProgramData\YubikeyWatchdog\watchdog_$(Get-Date -Format 'yyyy-MM-dd').log" -Wait -Tail 50

### Emplacement des logs

    C:\ProgramData\YubikeyWatchdog\watchdog_AAAA-MM-JJ.log

Un fichier de log est créé chaque jour. Les logs de plus de 30 jours (paramétrable via `config.json`) sont automatiquement supprimés.

### Niveaux de log

| Niveau | Signification |
|---|---|
| [Normal] | Événement standard (démarrage, session détectée, résumé périodique) |
| [Warning] | Période de grâce, changement de PID, retrait physique détecté, logoff déclenché |
| [Error] | Erreur critique (boucle principale, écriture de log, etc.) |

---

## Test manuel

Avant de faire tourner le script en service, il est recommandé de le tester manuellement.

### Arrêter le service (s'il tourne déjà)

Via `install.bat` → "Arrêter le service", ou :

    .\nssm.exe stop "YubikeyWatchdog"

### Lancer le script manuellement

    powershell.exe -ExecutionPolicy Bypass -File "C:\Program Files\Yubico\Yubikey Watchdog\payload\script\watchdog.ps1"

Le script tourne en boucle infinie (while ($true)), les logs s'affichent en direct dans la console. Pour arrêter : Ctrl+C

### Redémarrer le service après le test

Via `install.bat` → "Démarrer le service", ou :

    .\nssm.exe start "YubikeyWatchdog"

⚠️ Ne jamais faire tourner le script manuellement en même temps que le service : cela crée deux instances simultanées qui vont se marcher dessus (double logoff, logs mélangés).

---

## Dépannage

| Erreur | Cause probable | Solution |
|---|---|---|
| Service ne démarre pas | Chemin incorrect ou guillemets manquants | Vérifier via `nssm edit` que le chemin est bien entre guillemets |
| Fichier introuvable | Le script n'est pas dans `payload/script/` | Vérifier la structure des dossiers, relancer une installation via `install.bat` |
| Erreur PowerShell | Stratégie d'exécution bloquante | Vérifier que `-ExecutionPolicy Bypass` est présent dans les arguments NSSM |
| Service s'arrête immédiatement | Erreur dans le script | Consulter les logs, ou tester manuellement |
| Permission refusée | `install.bat` non lancé en admin | Le script s'élève automatiquement ; sinon relancer en administrateur |
| Déconnexion inattendue | Faux positif à surveiller | Consulter les logs, vérifier si ça coïncide avec une mise en veille/réveil |
| config.json ignoré | Fichier mal placé ou JSON invalide | Vérifier l'emplacement et la syntaxe JSON |
| Description du service manquante | Réinstallation ayant écrasé le service | Relancer `install.bat` à jour ou exécuter `nssm set ... Description` manuellement |
| Accents illisibles dans les logs | Encodage du fichier .ps1 ou config.json incorrect | Sauvegarder en UTF-8 (avec BOM pour le .ps1) |

### Vérifier le statut du service

    .\nssm.exe status "YubikeyWatchdog"

---

## Désinstallation

### Via le gestionnaire (recommandé)

Lancer `install.bat` → "Désinstaller" → choisir :
- Supprimer uniquement le service (conserve les fichiers)
- Supprimer le service et le dossier (suppression complète, hors logs)

### Manuellement

    .\nssm.exe stop "YubikeyWatchdog"
    .\nssm.exe remove "YubikeyWatchdog" confirm
    Remove-Item -Recurse -Force "C:\Program Files\Yubico\Yubikey Watchdog"
    Remove-Item -Recurse -Force "C:\ProgramData\YubikeyWatchdog"

---

## Notes importantes

> ⚠️ `install.bat` demande automatiquement l'élévation admin — inutile de le lancer manuellement en tant qu'administrateur
>
> 💡 Le service démarre automatiquement avec Windows
>
> 🔄 Le service redémarre automatiquement en cas d'erreur
>
> 🔍 Le service utilise une période de grâce de 5s + détection physique du retrait USB pour éviter les faux positifs
>
> 🧩 La configuration peut être personnalisée sans toucher au code via `config.json`
>
> 🧪 Version actuellement en phase de test de stabilité longue durée avant déploiement définitif

---

**Note** : j'ai utilisé des blocs indentés (4 espaces) au lieu de triples backticks pour tout le code/commandes, ce qui te permet de copier l'ensemble du document en un seul bloc sans conflit d'imbrication de ```` ``` ````. Si tu préfères garder des vrais blocs ```` ``` ```` pour la coloration syntaxique sur GitHub, dis-le moi et je peux te fournir une version alternative en un fichier téléchargeable à la place.