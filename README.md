```markdown
# 🔐 **YubikeyWatchdog - Service de surveillance YubiKey**
*Un service Windows pour surveiller en continu la présence d'une YubiKey et déclencher des actions automatiques*

---

## 📌 **À propos**

Le **YubikeyWatchdog** est un **service Windows de sécurité** conçu pour :
✅ **Surveiller en permanence** le processus **YubiKey Removal Behavior** pour chaque session utilisateur
✅ **Détecter le retrait physique** de la YubiKey en quasi temps réel (< 1s)
✅ **Déclencher une déconnexion forcée** si le processus est absent ou tué
✅ **Forcer les utilisateurs à se reconnecter** avec leur YubiKey
✅ **Empêcher la désactivation** par les utilisateurs standards (nécessite des droits admin)
✅ **Éviter les faux positifs** grâce à une **période de grâce** et une vérification accélérée

---

## 🎯 **Fonctionnement détaillé**

### 1. **YubiKey Removal Behavior**
- Application native Windows qui surveille la présence de la YubiKey
- Démarre automatiquement à chaque session utilisateur
- Déclenche un verrouillage ou une déconnexion si la clé est retirée

### 2. **YubikeyWatchdog (notre service — v7.7)**
- **Surveille chaque session Windows active** indépendamment (multi-session)
- **Scan normal** : vérifie la présence du processus toutes les **1 seconde**
- **Scan intensif** : dès qu'une absence est détectée, passe en vérification accélérée à **100ms**
- **Période de grâce de 5 secondes** avant de déclencher une action, pour absorber :
  - Les redémarrages normaux du processus (changement de PID)
  - Les micro-coupures/latences du service Windows
- **Détection physique du retrait USB** :
  - Si la YubiKey est physiquement débranchée → **logoff immédiat** (dès confirmation, sans attendre la fin des 5s)
  - Si le processus redémarre simplement (PID différent) → **aucune action**, juste un log d'information
  - Si le processus reste absent après les 5s de grâce → **logoff automatique**
- **Gestion multi-session** : chaque nouvelle session ouverte (`ID`, `PID`, `User`) est détectée et suivie indépendamment
- **Logs journaliers automatiques** avec purge des logs de plus de **30 jours**
- **Seuls les administrateurs** peuvent :
  - Arrêter le service
  - Désactiver le démarrage automatique
  - Modifier la configuration

---

## 🔒 **Cas d'usage**

- **Sécurité renforcée** : Empêcher les utilisateurs de contourner la protection YubiKey
- **Environnements critiques** : Postes administratifs, salles serveurs
- **Contrôle strict** : Obliger les utilisateurs à garder leur YubiKey branchée
- **Multi-utilisateurs** : Fonctionne même avec plusieurs sessions ouvertes simultanément (RDP, Fast User Switching, etc.)

---

## ⚠️ **Dépendances**

- **YubiKey Removal Behavior** (fournis dans le dossier `scripts/`)
  - Application native Windows qui surveille la YubiKey
  - Doit être lancé au démarrage de chaque session
- **Une YubiKey branchée** :
  - Tous les modèles compatibles (YubiKey 5, Security Key, etc.)
  - Doit rester connectée pour éviter les déconnexions

---

## 📋 **Table des matières**

1. [Prérequis](#-prérequis)
2. [Installation](#-installation)
3. [Gestion du service](#-gestion-du-service)
4. [Lecture des logs](#-lecture-des-logs)
5. [Test manuel du script](#-test-manuel-du-script)
6. [Dépannage](#-dépannage)
7. [Désinstallation](#-désinstallation)

---

## ⚙️ **Prérequis**

- **Windows** (testé sur Windows 10/11 et Server 2019/2022)
- **YubiKey** (toute modèle compatible)
- **PowerShell 5.1+** (inclus par défaut)
- **NSSM** (fournis dans le dossier d'installation)
- **Droits administrateur** pour l'installation

---

## 🚀 **Installation**

### Étape 1 — Extraction des fichiers

1. **Télécharger** l'archive du YubikeyWatchdog
2. **Extraire** le contenu dans `C:\Program Files\Yubico\Yubikey Watchdog`
3. **Vérifier** que les fichiers suivants sont présents :
   - `nssm.exe`
   - `script\watchdog.ps1`

### Étape 2 — Ouvrir PowerShell en administrateur

1. Faire un **clic droit** sur le menu Démarrer
2. Sélectionner **"Terminal Windows (Admin)"** ou **"Windows PowerShell (Admin)"**
3. Si un contrôle UAC apparaît, cliquer sur **"Oui"**

### Étape 3 — Se déplacer dans le dossier d'installation

```powershell
cd "C:\Program Files\Yubico\Yubikey Watchdog"
```

### Étape 4 — Exécuter les commandes d'installation

```powershell
# 1. Créer le service
.\nssm.exe install "YubikeyWatchdog" powershell

# 2. Configurer les paramètres
.\nssm.exe set "YubikeyWatchdog" AppParameters "-ExecutionPolicy Bypass -File `"C:\Program Files\Yubico\Yubikey Watchdog\script\watchdog.ps1`""

# 3. Configurer le démarrage automatique
.\nssm.exe set "YubikeyWatchdog" Start SERVICE_AUTO_START

# 4. Redémarrage automatique en cas d'erreur
.\nssm.exe set "YubikeyWatchdog" AppExit Default Restart
```

### Étape 5 — Vérifier le chemin (si nécessaire)

Si le chemin contient des espaces :

```powershell
.\nssm edit YubikeyWatchdog
```

> **Dans la fenêtre nssm :**
> - Aller dans le champ **"Path"** ou **"Arguments"**
> - **Ajouter des guillemets autour du chemin** :
>   ```
>   "C:\Program Files\Yubico\Yubikey Watchdog\script\watchdog.ps1"
>   ```
> - Cliquer sur **"Install service"** pour sauvegarder

### Étape 6 — Démarrer le service

```powershell
.\nssm.exe start "YubikeyWatchdog"
```

---

## 🛠️ **Gestion du service**

### Commandes principales

```powershell
# ▶️ Démarrer le service
.\nssm.exe start "YubikeyWatchdog"

# ⏹️ Arrêter le service
.\nssm.exe stop "YubikeyWatchdog"

# 🔄 Redémarrer le service
.\nssm.exe restart "YubikeyWatchdog"

# 📊 Vérifier le statut du service
.\nssm.exe status "YubikeyWatchdog"

# ⚙️ Éditer la configuration
.\nssm edit YubikeyWatchdog

# 🗑️ Supprimer le service (avec confirmation)
.\nssm.exe remove "YubikeyWatchdog" confirm
```

### Chemin de l'exécutable PowerShell

```
C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe
```

---

## 📖 **Lecture des logs**

### Lire les logs en temps réel

```powershell
Get-Content "C:\ProgramData\YubikeyWatchdog\watchdog_$(Get-Date -Format 'yyyy-MM-dd').log" -Wait -Tail 50
```

### Emplacement des logs

```
C:\ProgramData\YubikeyWatchdog\watchdog_AAAA-MM-JJ.log
```

> Un fichier de log est créé **chaque jour**. Les logs de plus de **30 jours** sont automatiquement supprimés.

### Niveaux de log

| Niveau | Signification |
|--------|--------------|
| `[Normal]` | Événement standard (démarrage, session détectée, résumé périodique) |
| `[Warning]` | Période de grâce, changement de PID, retrait physique détecté, logoff déclenché |

---

## 🧪 **Test manuel du script**

Avant de faire tourner le script en service, il est recommandé de le tester manuellement.

### Arrêter le service (s'il tourne déjà)

```powershell
.\nssm.exe stop "YubikeyWatchdog"
```

### Lancer le script manuellement

```powershell
powershell.exe -ExecutionPolicy Bypass -File "C:\Program Files\Yubico\Yubikey Watchdog\script\watchdog.ps1"
```

> Le script tourne en boucle infinie (`while ($true)`), les logs s'affichent en direct dans la console.
> Pour arrêter : `Ctrl+C`

### Redémarrer le service après le test

```powershell
.\nssm.exe start "YubikeyWatchdog"
```

⚠️ **Ne jamais faire tourner le script manuellement en même temps que le service** : cela crée deux instances simultanées qui vont se marcher dessus (double logoff, logs mélangés).

---

## 🔍 **Dépannage**

### Erreurs courantes et solutions

| Erreur | Cause probable | Solution |
|--------|---------------|----------|
| **Service ne démarre pas** | Chemin incorrect ou guillemets manquants | Vérifier le chemin dans `nssm edit` et ajouter `" "` |
| **Fichier introuvable** | Le script n'est pas dans `script\` | Vérifier la structure des dossiers |
| **Erreur PowerShell** | Stratégie d'exécution bloquante | Vérifier `-ExecutionPolicy Bypass` |
| **Service s'arrête immédiatement** | Erreur dans le script | Consulter les logs |
| **Permission refusée** | PowerShell non en admin | Relancer PowerShell en admin |
| **Déconnexion inattendue** | Faux positif à surveiller | Consulter les logs, vérifier si ça coïncide avec une mise en veille/réveil |

### Vérifier le statut du service

```powershell
.\nssm.exe status "YubikeyWatchdog"
```

---

## 🗑️ **Désinstallation**

1. Arrêter le service :
   ```powershell
   .\nssm.exe stop "YubikeyWatchdog"
   ```

2. Supprimer le service :
   ```powershell
   .\nssm.exe remove "YubikeyWatchdog" confirm
   ```

3. Supprimer le dossier d'installation :
   ```powershell
   Remove-Item -Recurse -Force "C:\Program Files\Yubico\Yubikey Watchdog"
   ```

4. Supprimer les logs :
   ```powershell
   Remove-Item -Recurse -Force "C:\ProgramData\YubikeyWatchdog"
   ```

---

## 📌 **Notes importantes**

> **⚠️** Toujours lancer PowerShell en tant qu'administrateur

> **💡** Le service démarre **automatiquement** avec Windows

> **🔄** Le service redémarre automatiquement en cas d'erreur

> **🔍** Le service utilise une **période de grâce de 5s** + détection physique du retrait USB pour éviter les faux positifs

> **🧪** Version actuellement en **phase de test de stabilité** longue durée avant déploiement définitif