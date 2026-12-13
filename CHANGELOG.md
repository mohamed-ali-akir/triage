# Changelog

Toutes les évolutions notables du projet sont notées ici. Le format suit
[Keep a Changelog](https://keepachangelog.com/fr/1.1.0/) et le projet suit le
[versionnage sémantique](https://semver.org/lang/fr/).

## [Non publié]

### Ajouté

- **Hébergement de la démo** : guide pas à pas sur alwaysdata
  ([docs/DEPLOIEMENT_DEMO.md](docs/DEPLOIEMENT_DEMO.md)), modèle de `.env` et script
  d'installation sur le serveur (`deploy/`), workflow `deploy-demo.yml` qui publie la démo après
  chaque CI verte sur `main`, inactif tant que son secret et ses variables n'existent pas.

### Corrigé

- **CI iOS** : le parcours sur simulateur attend que le serveur Laravel réponde (60 s au plus)
  au lieu d'une pause fixe de 3 s, trop courte sur un runner chargé.

## [1.0.0] - 2026-12-05

Première version publiée : application web, API REST, applications Android et iOS.

### Ajouté

- **Socle** (PR #1) : authentification avec Fortify, double authentification (TOTP) avec codes
  de secours, rôles et services, catégories, tickets avec machine à états et historique horodaté,
  fil de discussion et notes internes, file du technicien, notifications dans l'application et
  par e-mail.
- **Tri assisté par IA** (PR #2) : interface `AiProvider` et fournisseur factice, journal
  `ai_logs`, anonymisation des données personnelles avant envoi, classification en file
  d'attente avec mode dégradé, écran de validation par le technicien.
- **Base de connaissances** (PR #3) : articles gérés par l'administrateur, recherche derrière
  une interface, réponse suggérée avec ses sources, détection des tickets en double.
- **Évaluation et pilotage** (PR #4) : jeu de 60 tickets étiquetés, commande
  `triage:evaluate`, fournisseur Ollama (modèle local), tableau de bord, délais cibles et badge
  « En retard », purge RGPD et droit à l'effacement.
- **API REST et application Android** (PR #5) : API du technicien protégée par Sanctum,
  application Kotlin, Jetpack Compose et Retrofit.
- **Usage en entreprise** (PR #17) : centre d'aide en libre-service, pièces jointes privées et
  contrôlées, enquête de satisfaction et clôture automatique des tickets résolus, assignation
  à un technicien choisi, export CSV pour les administrateurs.
- **Application iOS du technicien** (PR #31) : architecture hexagonale en Swift et SwiftUI,
  contrat de l'API v1 partagé avec Android, Face ID, écran masqué, journaux privés ; compilée et
  testée par la CI.
- **Commandes d'exploitation** : `triage:ai-check` (configuration de l'IA) et
  `triage:check-deployment` (les e-mails partent vraiment).
- **Release** : workflow `release.yml` qui joint un APK de test à la release d'un tag `v*`.

### Modifié

- **Android** (PR #35) : mise à niveau vers Gradle 9, plugin Android 9, Kotlin 2.5 et Compose
  2026 ; liste des tickets lue page par page.
- **CI** (PR #18) : dépendances Gradle gardées en cache. Les actions GitHub sont épinglées par
  commit, ainsi que l'image MySQL et l'image Swift.

### Corrigé

- **Sécurité** (PR #15, #16, #19, #20, #25, #30, #33, #34, #36) : les 16 points du premier audit,
  « mot de passe oublié » qui ne trahit plus un compte par son temps de réponse, puis les
  correctifs des audits suivants. Détail dans [docs/SECURITE.md](docs/SECURITE.md).
- **Données de démonstration** : les 60 tickets d'évaluation ne se chargent plus qu'en
  développement.

[Non publié]: https://github.com/mohamed-ali-akir/triage/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/mohamed-ali-akir/triage/releases/tag/v1.0.0
