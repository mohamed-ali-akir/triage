# Triage iOS : l'application du technicien

> Plan d'exécution du projet iOS. Architecture détaillée : `docs/ios/ARCHITECTURE.md`.
> Pour reprendre : « reprends `ios/SPEC.md` au jalon Jn » (l'état courant est dans
> `.claude/progress.md`).

## Objectif

Une application iOS native pour le technicien, qui rend le même service que l'application
Android : voir ses tickets assignés, les faire avancer et répondre au demandeur depuis un iPhone.
Pour l'oral du BTS, elle montre une architecture hexagonale **garantie par le build** et
vérifiée par des tests, sans Mac.

## Utilisateurs et cas d'usage

Un technicien (rôle `technician`, compte actif et sécurisé) :

1. se connecte avec son adresse e-mail et son mot de passe, plus le code de double
   authentification si son compte l'utilise ; reste connecté jusqu'à l'expiration du jeton ;
2. voit ses tickets assignés, du plus urgent au moins urgent, les filtre par statut, actualise la
   liste et charge la page suivante ;
3. ouvre un ticket : description, échéance, retard, fil de discussion avec les notes internes
   signalées ;
4. change le statut parmi ceux que le serveur propose ;
5. répond au demandeur ou écrit une note interne ;
6. se déconnecte, ou revient à l'écran de connexion quand sa session expire.

## Périmètre

**Inclus** : les six cas d'usage, verrouillage Face ID facultatif, contenu masqué dans le
sélecteur d'applications, français, mode sombre, tailles de texte dynamiques, VoiceOver.

**Exclu** :

| Exclu | Raison |
|---|---|
| Mode salarié (déclarer un incident, centre d'aide, avis) | Décision : technicien seul |
| Photos jointes | Décision : plus tard, demande un changement de l'API |
| Notifications push, TestFlight, installation sur un iPhone réel | Pas de compte développeur Apple |
| Mode hors connexion | Comme sur Android |
| Interface optimisée iPad | L'application cible l'iPhone |
| Nouvelle route ou nouveau champ dans l'API `/api/v1` | La V1 utilise l'API telle quelle ; côté Laravel, seulement le test de contrat et les corrections qu'il a révélées (D96) |

## Contraintes techniques

- **Pas de Mac ni de compte Apple** : l'application n'est compilée, lancée et testée que par la
  CI GitHub macOS (gratuite, le dépôt est public), en signature locale pour le simulateur.
- **Pas de Swift dans l'environnement de développement** : l'installation de la chaîne Swift a
  été refusée par le garde-fou de sécurité de la session. Le code Swift est vérifié par la CI :
  job `ios-core` (Linux, image officielle `swift:6.4.3-noble` épinglée par son empreinte
  `sha256` dans `.github/workflows/ios.yml`) et job `ios-app` (macOS, Xcode).
- Swift 6 en mode de langage 6 (concurrence stricte), SwiftUI, Observation, iOS 17 minimum,
  URLSession et Codable, Keychain, Swift Testing, XCUITest, swift-format, XcodeGen.
- Aucune dépendance tierce dans l'application.
- Code et commentaires en anglais ; interface et documentation en français ; commits en français.
- Branche `ios-app` ; jamais de poussée sur `main` ; pas de fusion sans l'utilisateur.

## Définition de « terminé »

| # | Critère | Preuve attendue |
|---|---|---|
| 1 | `make check` passe (Laravel ; sans Swift sur la machine, il ne vérifie pas le cœur iOS, que seul le critère 2 prouve) | Sortie de la commande |
| 2 | CI verte sur la tête de `ios-app` : jobs Laravel et Android existants, plus `ios-core`, `ios-app` et `ios-e2e` | Résultats des check-runs |
| 3 | La règle de dépendance est imposée à la compilation et par `ios/scripts/check-architecture.swift` | Un import à rebours et un import transitif non déclaré font chacun échouer la CI (démontré une fois) |
| 4 | Chaque cas d'utilisation et chaque ViewModel est testé, succès et erreurs (401, 403, 422, 429, hors ligne) | Liste des tests dans le job `ios-core` |
| 5 | Le contrat d'API est partagé : le test Pest compare chaque réponse à `contracts/api-v1/`, et les tests Swift décodent tous ces fichiers | Tests verts ; un champ modifié dans une Resource fait échouer le test (démontré) |
| 6 | Parcours de bout en bout sur simulateur contre un vrai serveur : connexion, ticket, « Résolu » | Job `ios-e2e` vert, captures publiées en artefact |
| 7 | Sécurité : jeton dans le Keychain en `WhenUnlockedThisDeviceOnly`, effacé sur 401 ; Release sans exception ATS ; journaux privés ; `PrivacyInfo.xcprivacy` ; Face ID facultatif ; contenu masqué en arrière-plan | Tests ou vérification de CI pour chacun |
| 8 | Documentation : `ios/README.md`, décisions, section iOS de `docs/SECURITE.md`, contrat dans `docs/API.md`, `README.md`, `ios/APPRENDRE.md` | Fichiers présents |
| 9 | Pull request de `ios-app` vers `main`, prête à relire, non fusionnée | Lien de la pull request |

## Jalons

### J1 — Socle et outillage
- **Livrable** : package `ios/TriageKit` (cibles `TriageDomain`, `TriageApplication`,
  `TriageHTTP`, `TriagePresentation`, `TriageTestSupport`, un premier test par cible),
  `ios/project.yml` et une application vide « Triage », `Makefile` (`make check`), workflow
  `.github/workflows/ios.yml` (`ios-core` sur Linux, `ios-app` sur macOS avec une capture),
  scripts `ios/scripts/` (simulateur, état de la CI), `CLAUDE.md`, `.claude/` (réglages, hooks,
  règle Swift, agent relecteur), `.worktreeinclude`, pull request en brouillon.
- **Critères** : `make check` vert ; `ios-core` et `ios-app` verts ; capture de l'application
  vide en artefact ; Observation et Swift Testing fonctionnent sous Linux ; le hook Stop bloque
  sur un test cassé (démontré).
- **Vérification** : `make check`, puis `ios/scripts/ci-status.sh --wait`.
- **Dépend de** : —
- **Effort conseillé** : medium

### J2 — Domaine et cas d'utilisation
- **Livrable** : `TriageDomain` (ticket résumé et détaillé, statut et priorité tels que le
  serveur les envoie, personnes, messages, session, erreurs du domaine) ; `TriageApplication`
  (ports `AuthGateway`, `TicketGateway`, `CredentialStore` ; cas d'utilisation `LogIn`,
  `LogOut`, `RestoreSession`, `ListMyTickets`, `ShowTicket`, `ChangeTicketStatus`,
  `PostMessage`) ; faux ports dans `TriageTestSupport`.
- **Critères** : chaque cas d'utilisation testé en succès et en erreur ; une session expirée
  (401) efface le jeton quel que soit le cas d'utilisation ; validation locale identique au
  serveur (message de 2 à 5 000 caractères, champs de connexion requis).
- **Vérification** : job `ios-core`.
- **Dépend de** : J1. **Parallélisable avec** : J3.
- **Effort conseillé** : medium

### J3 — Contrat d'API côté Laravel
- **Livrable** : `tests/Feature/Api/ApiContractTest.php` ; `contracts/api-v1/*.json` (statut et
  corps de chaque réponse : connexion réussie, identifiants refusés, code requis, compte non
  technicien, profil, liste, liste filtrée, détail, ticket d'un autre technicien, ticket
  introuvable, changement de statut, transition interdite, message créé, message invalide,
  ticket clos, non authentifié, déconnexion) ; régénération avec `UPDATE_CONTRACTS=1` ; section
  « Contrat » dans `docs/API.md`.
- **Critères** : le test passe sur SQLite et est ignoré sur MySQL (identifiants non
  déterministes) ; modifier un champ d'une Resource le fait échouer (démontré puis annulé) ;
  Pest, PHPStan et Pint verts.
- **Vérification** : `make check`.
- **Dépend de** : J1. **Parallélisable avec** : J2.
- **Effort conseillé** : medium

### J4 — Adaptateurs sortants : API et Apple
- **Livrable** : `TriageHTTP` (port `HTTPClient`, `TriageAPIClient` qui implémente
  `AuthGateway` et `TicketGateway`, objets JSON, dates ISO 8601 avec fuseau, traduction des
  codes HTTP) ; dans l'application : `URLSessionHTTPClient` (délais, en-têtes, jeton, épinglage
  facultatif) et `KeychainCredentialStore`.
- **Critères** : chaque fichier de `contracts/api-v1/` est décodé par un test ; chaque code (200,
  201, 204, 401, 403, 404, 422, 429, 5xx, hors ligne) donne le bon résultat du domaine ; un test
  sur simulateur prouve que le jeton est stocké avec `WhenUnlockedThisDeviceOnly` et effacé.
- **Vérification** : jobs `ios-core` et `ios-app`.
- **Dépend de** : J2, J3. **Parallélisable avec** : J5.
- **Effort conseillé** : high (jetons, réseau)

### J5 — Présentation : les ViewModels
- **Livrable** : `TriagePresentation` : `SessionModel` (connecté ou non, expiration),
  `LoginViewModel`, `TicketListViewModel`, `TicketDetailViewModel` ; un état immuable par écran.
- **Critères** : chaque transition est testée sous Linux (chargement, succès, liste vide,
  erreur, session expirée, code de double authentification demandé, page suivante, envoi d'un
  message, changement de statut, double envoi impossible) ; le mot de passe est effacé de la
  mémoire du ViewModel après la connexion.
- **Vérification** : job `ios-core`.
- **Dépend de** : J2. **Parallélisable avec** : J4.
- **Effort conseillé** : medium

### J6 — Écrans SwiftUI et composition
- **Livrable** : écrans connexion, liste et détail, écran racine ; `AppContainer` ; adresse du
  serveur lue dans `Info.plist` (Debug : serveur local ; Release : HTTPS) ; catalogue de chaînes
  en français ; libellés VoiceOver ; mode sombre.
- **Critères** : l'application compile et se lance sur la CI macOS ; capture de l'écran de
  connexion ; aucune chaîne d'interface en dur hors du catalogue.
- **Vérification** : job `ios-app`.
- **Dépend de** : J4, J5.
- **Effort conseillé** : medium

### J7 — Parcours de bout en bout sur simulateur
- **Livrable** : job `ios-e2e` (serveur Triage avec les données de démonstration sur le runner
  macOS, test XCUITest) ; une capture par étape, publiée en artefact.
- **Critères** : le job est vert ; le test se connecte avec `tech1@triage.test`, ouvre le ticket
  VPN, le marque comme résolu et voit « Clos » proposé ; les captures sont publiées.
- **Vérification** : job `ios-e2e`.
- **Dépend de** : J6.
- **Effort conseillé** : medium

### J8 — Sécurité, finition et documentation
- **Livrable** : verrouillage Face ID facultatif, contenu masqué en arrière-plan,
  `PrivacyInfo.xcprivacy`, journaux privés, vérification de CI que l'`Info.plist` de Release n'a
  aucune exception ATS ; `ios/README.md`, décisions, section iOS de `docs/SECURITE.md`,
  `README.md`, `ios/APPRENDRE.md` complet ; pull request prête.
- **Critères** : chaque ligne du critère 7 a son test ou sa vérification de CI ; la CI complète
  est verte sur la tête de `ios-app`.
- **Vérification** : `make check` et `ios/scripts/ci-status.sh --wait`.
- **Dépend de** : J7.
- **Effort conseillé** : high (sécurité)

## Avancement

- [x] J1 — Socle et outillage. Preuves : `ios-core` vert (Swift 6.4.3, Swift Testing et
  Observation sous Linux) ; `ios-app` vert, job 144326500529 (XcodeGen, compilation, tests,
  lancement, capture) ; hook Stop bloquant démontré ; import à rebours refusé (job 144323467843)
  et import transitif refusé par `check-architecture.swift` (job 144334555315).
- [x] J2 — Domaine et cas d'utilisation. Preuve : `ios-core` vert sur 9ce2d4e (job
  144342784137) : architecture, 13 tests du domaine, 24 de l'application, style.
- [x] J3 — Contrat d'API côté Laravel. Preuves : 18 contrats, jobs Laravel verts sur 9ce2d4e
  (SQLite PHP 8.3 et 8.4, MySQL où le test est ignoré, style et analyse) ; `is_late` renommé
  dans `TicketResource` : 4 tests sur 18 échouent, puis 18 passent après annulation.
- [x] J4 — Adaptateurs sortants : API et Apple. Preuves sur 6f85e62 : `ios-core` (job
  144436441038), « Contract of the API » et « Answers outside the contract », 25 tests (18
  contrats décodés, chaque code HTTP, hors ligne, annulation) ; `ios-app` (job 144436443230),
  `KeychainCredentialStoreTests` (dont `accessibility` et `clear`) et
  `URLSessionHTTPClientTests` sur simulateur.
- [x] J5 — Présentation : les ViewModels. Preuve : `ios-core` sur 6f85e62, 49 tests en 7 suites
  (connexion, liste, détail, session, annulation, erreurs d'écran) ; relecture par un agent
  neuf, corrections testées.
- [x] J6 — Écrans SwiftUI et composition. Preuves : `ios-app` vert sur 6f85e62 (compilation,
  `check-strings.py`, lancement et capture, 22 tests sur simulateur dont `AppContainerTests` et
  `ConfigurationTests`).
- [x] J7 — Parcours de bout en bout sur simulateur. Preuve : `ios-e2e` vert sur 6f85e62 (job
  144437105472) : connexion de `tech1@triage.test` en 0,64 s, liste, ticket 7, statut « Résolu »,
  « Clos » proposé ; captures publiées (artefact `captures-ios-parcours`, 694 Ko). Cause des
  échecs précédents dans D103.
- [x] J8 — Sécurité, finition et documentation. Preuves : 22 tests sur simulateur, dont
  `AppLockTests` (5), `PrivacyTests`, `DebugTransportSecurityTests` ; vérification de Release
  « https://support.example.com/api/v1/, aucune exception ATS, manifeste de confidentialité
  présent » ; `check-logs.py` ; D97 à D103, `docs/SECURITE.md`, `ios/README.md`, `README.md`,
  `ios/APPRENDRE.md`. CI complète verte sur 6f85e62 (11 jobs). Relecture finale de J6 à J8 par
  un agent neuf : verrou caché à VoiceOver, aucun blocage possible sans code, Face ID demandé au
  retour, choix du cache testé (`CoverTests`), captures exigées par la CI, contrôles des
  journaux et des chaînes élargis (commit 2bf1c6d).

## Décisions prises (et pourquoi)

| Décision | Pourquoi |
|---|---|
| Swift natif plutôt que Kotlin Multiplatform | Le client Android repose sur Retrofit (JVM seulement) ; 6 routes, et le contrat partagé évite les divergences |
| Le cœur dans un package Swift séparé de l'application | Il se teste sous Linux, sans Mac, et le compilateur impose la règle de dépendance |
| Vérification Swift par la CI seulement | Installation locale de Swift refusée par le garde-fou de la session ; l'image officielle `swift` fait foi sur Linux |
| Swift 6.4.3 sur Linux, Xcode par défaut du runner macOS | Dernière version publiée ; `swift-tools-version: 6.0` reste compatible avec un Xcode un peu plus ancien |
| Test de contrat seulement sur SQLite | Sur MySQL, les identifiants ne reviennent pas en arrière avec la transaction : les réponses ne seraient pas reproductibles |
| Pull request en brouillon dès J1 | La CI Laravel et Android ne tourne que sur les pull requests ; le brouillon permet de tout vérifier à chaque jalon |
| Jalons en parallèle par des agents dans des copies de travail, fusion sur `ios-app` | Choix de l'utilisateur ; seule la branche de travail est poussée, comme convenu |
| Simulateur choisi au moment du job | Les noms d'iPhone disponibles changent avec chaque version de Xcode |
| Poussée autorisée sur `ios-app`, refusée sur `main` et en force (règles `allow` et `deny`), sans confirmation à chaque poussée | L'utilisateur a autorisé les poussées sur une branche dédiée ; une confirmation bloquerait le travail sans surveillance |
| Branche `ios-app` au lieu de `ios` | Pendant J1, l'historique de `main` a été réécrit sur GitHub (pull requests #19 à #30) : la branche `ios`, partie de l'ancien historique, n'avait plus rien en commun avec `main`. Le travail a été rejoué sur le nouveau `main` dans une branche neuve, sans forcer ni supprimer la branche `ios` |
| Pour le code Swift, le commit précède la vérification | La CI est la seule vérification possible : on pousse, puis on corrige dans un commit suivant |
| `.xcodeproj` et `Info.plist` générés, jamais commités | `project.yml` est la seule source, lisible en revue |
| Erreurs d'écran en cas (`ScreenError`), session expirée signalée par une fermeture `onSessionExpired` | Aucune phrase dans le package ; aucun écran ne peut oublier de revenir à la connexion |

## Écarts avec le prompt d'origine (et pourquoi)

| Prompt (`docs/ios/PROMPT.md`) | Ce qui est fait | Pourquoi |
|---|---|---|
| Présenter le plan de chaque jalon et attendre la validation | Les jalons s'enchaînent sans validation intermédiaire | L'utilisateur a lancé le mode « one-shot » : les décisions sont notées ici |
| Jalons 0 à 6 | J1 à J8 : le contrat Laravel et les ViewModels deviennent des jalons à part | Pour les exécuter en parallèle de J2 et de J4 |
| Jalons optionnels 7 à 9 | Exclus | Technicien seul, photos plus tard, pas de compte Apple |
| J4 : épinglage de certificat facultatif | Non fait | Le certificat du serveur de l'entreprise n'existe pas encore : épingler une clé inconnue n'a pas de sens. HTTPS imposé par ATS (D99) |
| J5 : « un état immuable par écran » | Des propriétés en lecture seule (`private(set)`), modifiées seulement par le ViewModel | Observation suit chaque propriété : une vue ne se redessine que pour ce qu'elle lit. Les états incohérents relevés à la relecture (filtre changé, erreur restée) sont corrigés et testés |
