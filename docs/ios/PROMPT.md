# Prompt : application iOS de Triage

Prompt à donner à l'assistant de code pour démarrer le projet. Il suppose que
`docs/ios/ARCHITECTURE.md` est validé et présent dans le dépôt.

> Ce prompt a servi de point de départ. Le projet a été lancé en mode « one-shot » : le plan
> d'exécution qui fait foi est `ios/SPEC.md`, avec les écarts justifiés.

---

## Contexte

Triage est un helpdesk interne (Laravel 13, PHP 8.3) avec tri assisté par IA, présenté à l'oral
du BTS SIO SLAM. Il a déjà une API REST pour les techniciens (`docs/API.md`, Sanctum) et une
application Android native (`mobile/`). On ajoute une **application iOS native** pour le
technicien, avec une **architecture hexagonale**. Le code doit être propre, testé, documenté, et
chaque choix explicable à l'oral : conventionnel plutôt qu'astucieux.

## À lire avant tout

1. `docs/ios/ARCHITECTURE.md` : architecture, stack, contrat d'API, sécurité, jalons. **C'est la
   référence** ; si tu veux t'en écarter, demande-moi d'abord.
2. `docs/API.md`, `routes/api.php` et `app/Http/Resources/` : l'API à consommer.
3. `mobile/` : l'application Android, pour la parité des écrans et des messages d'erreur.
4. `docs/DECISIONS.md` et `docs/SECURITE.md` : les choix déjà faits et leur format.

## Façon de travailler

- **Plan avant le code** : au début de chaque jalon, présente son plan (fichiers, tests,
  vérifications) et attends ma validation.
- Un jalon à la fois, une branche et une pull request par jalon.
- À la fin de chaque jalon : CI verte, nouvelles décisions dans `docs/DECISIONS.md` (3 à 5 lignes
  chacune), court résumé de ce qui est vérifié et de ce qui ne l'est pas.
- Commits en français (`feat:`, `fix:`, `test:`, `docs:`, `ci:`).
- **Code et commentaires en anglais ; interface et documentation en français.**
- Commentaires seulement quand la logique n'est pas évidente.
- Si un choix est ambigu, pose la question au lieu de deviner.

## Contraintes d'environnement

- Tu travailles probablement sur Linux : **tu ne peux ni compiler ni lancer l'application iOS**.
  Le package `TriageKit` se teste sous Linux ; tout ce qui demande Xcode est vérifié par la CI
  macOS.
- **N'affirme jamais avoir lancé l'application ou vu un écran** si ce n'est pas le cas : dis
  « vérifié par la CI macOS » avec le lien du job, ou « non vérifié ».
- Si l'image Docker `swift` ou XcodeGen ne sont pas disponibles, dis-le et propose une solution ;
  ne contourne pas un blocage réseau.

## Architecture (résumé, détail dans ARCHITECTURE.md)

- Package Swift `ios/TriageKit` avec quatre cibles : `TriageDomain` (aucune dépendance),
  `TriageApplication` (cas d'utilisation et ports sortants), `TriageHTTP` (adaptateur de l'API,
  derrière un port `HTTPClient`), `TriagePresentation` (ViewModels, sans SwiftUI).
- Cible iOS `ios/TriageApp`, générée par XcodeGen : vues SwiftUI, `KeychainCredentialStore`,
  `URLSessionHTTPClient`, composition dans `AppContainer`.
- **La règle de dépendance est imposée par les cibles du package** : le domaine n'importe jamais
  ni le réseau, ni SwiftUI, ni le trousseau.
- Le serveur reste l'autorité : les statuts proposés viennent de `allowed_statuses`, jamais d'une
  machine à états recodée dans l'application.

## Stack

Swift 6 en concurrence stricte, SwiftUI, Observation (`@Observable`), iOS 17 minimum,
`URLSession` et `Codable`, Keychain, Swift Testing et XCUITest, swift-format, XcodeGen, GitHub
Actions (job Linux avec l'image officielle `swift`, job macOS avec Xcode). Utilise la dernière
version stable de Xcode disponible sur les runners GitHub, et vérifie-la au jalon 0.
**Aucune dépendance tierce dans l'application.** Si un outil externe devient nécessaire, il doit
avoir au moins 1 000 étoiles sur GitHub, et tu me demandes avant.

## Sécurité (non négociable)

- Jeton dans le Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`), jamais dans
  `UserDefaults`, jamais dans un journal ; le mot de passe n'est jamais stocké.
- HTTPS imposé ; exception `NSAllowsLocalNetworking` en Debug uniquement, et un test ou une
  vérification de CI prouve que la version Release refuse le HTTP.
- 401 : jeton effacé et retour à la connexion. 403 : message du serveur affiché (compte à
  sécuriser, application réservée aux techniciens). 422 : erreurs par champ, dont le code de
  double authentification. 429 : message, pas de nouvel essai en boucle.
- `OSLog` avec `privacy: .private` pour toute donnée de ticket ou de compte.
- `PrivacyInfo.xcprivacy` présent et exact.
- Tout changement de l'API Laravel suit les règles existantes du projet : Policies, limites de
  débit, tests, et mise à jour de `docs/API.md` et `docs/SECURITE.md`.

## Tests

- Le cœur (`TriageKit`) est testé sous Linux avec Swift Testing, avec des faux ports en mémoire.
- **Aucun test unitaire n'appelle un vrai serveur.** Les tests de `TriageHTTP` décodent les
  réponses réelles enregistrées dans `contracts/api-v1/` par le test de contrat Laravel.
- Le seul test qui parle à un vrai serveur est le parcours XCUITest du jalon 5, sur un serveur
  Triage local lancé par la CI avec les données de démonstration.
- Côté Laravel, Pest, PHPStan niveau 6 et Pint restent verts.

## Jalons

Suis les jalons de `docs/ios/ARCHITECTURE.md`, section 7, dans l'ordre : 0 socle, 1 domaine, 2
contrat d'API et adaptateur HTTP, 3 adaptateurs Apple, 4 écrans, 5 parcours sur simulateur,
6 sécurité et finition. Les jalons 7 à 9 sont optionnels : ne les commence que si je te le
demande.

## Livrables

- `ios/` complet, `contracts/api-v1/`, jobs de CI `ios-core`, `ios-app` et `ios-e2e`.
- `ios/README.md` : prérequis, générer le projet, lancer les tests, ce qui demande un Mac.
- Décisions dans `docs/DECISIONS.md`, section iOS dans `docs/SECURITE.md`, captures dans
  `docs/captures/`, ligne iOS dans le tableau d'avancement du `README.md`.

**Commence par le jalon 0 : présente son plan et attends ma validation.**
