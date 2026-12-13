# Application iOS du technicien

La même application que sur Android, pour l'iPhone : connexion (avec le code de double
authentification), tickets assignés filtrés par statut, détail et fil de discussion, changement
de statut parmi ceux que le serveur permet, réponse et note interne, déconnexion. Elle utilise
l'API REST `/api/v1` ([docs/API.md](../docs/API.md)).

- Architecture et choix : [docs/ios/ARCHITECTURE.md](../docs/ios/ARCHITECTURE.md)
- Plan, critères et avancement : [SPEC.md](SPEC.md)
- Pour apprendre et préparer l'oral : [APPRENDRE.md](APPRENDRE.md)

## Organisation

| Dossier | Contenu | Se teste |
|---|---|---|
| `TriageKit/Sources/TriageDomain` | Ticket, statut, message, session, erreurs | Linux |
| `TriageKit/Sources/TriageApplication` | Cas d'utilisation et ports (`AuthGateway`, `TicketGateway`, `CredentialStore`) | Linux, faux ports |
| `TriageKit/Sources/TriageHTTP` | Client de l'API derrière le port `HTTPClient` | Linux, réponses de `contracts/api-v1/` |
| `TriageKit/Sources/TriagePresentation` | ViewModels (`@Observable`, sans SwiftUI) | Linux |
| `TriageApp` | Écrans SwiftUI, `AppContainer`, trousseau, `URLSession`, Face ID | Simulateur (macOS) |
| `TriageAppTests` | Adaptateurs Apple, composition, sécurité | Simulateur |
| `TriageAppUITests` | Parcours du technicien contre un vrai serveur | Simulateur, job `ios-e2e` |

Une couche n'importe que ce que `TriageKit/Package.swift` lui permet : le compilateur et
`scripts/check-architecture.swift` refusent tout import à rebours.

## Prérequis

- **Le cœur** (`TriageKit`) : Swift 6 sous Linux ou macOS, rien d'autre.
- **L'application** : un Mac avec Xcode 16 ou plus et [XcodeGen](https://github.com/yonaskolb/XcodeGen)
  (`brew install xcodegen`). Le projet Xcode est généré depuis `project.yml` et n'est jamais
  commité.
- **Sans Mac**, tout est vérifié par la CI GitHub (`.github/workflows/ios.yml`).

## Commandes

```bash
make check-ios                         # catalogue de chaînes, journaux ; avec Swift : compilation,
                                       # architecture, tests et style du cœur
cd ios/TriageKit && swift test         # tests du cœur seuls
cd ios && xcodegen generate            # projet Xcode (Mac)
ios/scripts/ci-status.sh --wait        # état de la CI du commit courant
ios/scripts/ci-logs.sh "iOS — cœur"    # fin du journal d'un job
ios/scripts/apply-ci-format.sh         # appliquer la mise en forme demandée par la CI
python3 ios/scripts/check-strings.py --write   # mettre le catalogue à jour depuis les écrans
```

## Lancer l'application sur un Mac

1. Démarrer le serveur Triage avec les données de démonstration (voir le [README](../README.md)) :
   `php artisan migrate:fresh --seed`, puis `php artisan serve` (port 8000).
2. `cd ios && xcodegen generate && open Triage.xcodeproj`, schéma `TriageApp`, un simulateur
   iPhone.
3. Se connecter avec `tech1@triage.test` et le mot de passe `password`.

En Debug, l'application parle à `http://127.0.0.1:8000/api/v1/` : c'est la seule exception à
HTTPS, limitée aux adresses locales. En Release, l'adresse est
`https://support.example.com/api/v1/` (à remplacer dans `project.yml` par celle de l'entreprise) ;
la CI vérifie qu'elle est en HTTPS et sans exception.

## La CI

| Job | Machine | Ce qu'il prouve |
|---|---|---|
| iOS — cœur (Linux) | conteneur `swift` | compilation stricte, architecture, tests du cœur, style `swift-format` |
| iOS — application (macOS) | `macos-15` | catalogue et journaux, compilation, tests sur simulateur (liste dans le journal), Release en HTTPS, capture du lancement |
| iOS — parcours sur simulateur (macOS) | `macos-15` | serveur Triage réel : connexion, ticket VPN, « Résolu », « Clos » proposé ; une capture par étape en artefact |

## Ce qui demande un Mac ou un compte Apple

- Lancer l'application soi-même et l'aperçu des écrans dans Xcode : un Mac.
- L'installer sur un iPhone : un Mac et un identifiant Apple.
- TestFlight, l'App Store et les notifications : l'abonnement développeur payant. Exclus de cette
  version.
