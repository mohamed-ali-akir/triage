# Triage

[![CI](https://github.com/mohamed-ali-akir/triage/actions/workflows/ci.yml/badge.svg)](https://github.com/mohamed-ali-akir/triage/actions/workflows/ci.yml)
[![Licence MIT](https://img.shields.io/badge/licence-MIT-blue.svg)](LICENSE)

Helpdesk interne pour une PME : les salariés déclarent leurs incidents informatiques, une IA
propose une catégorie, une priorité et une réponse, et **un technicien valide toujours avant
toute action**.

Projet de BTS SIO option SLAM.

![File des tickets](docs/captures/file-des-tickets.png)

## Ce que fait l'application

- **Tickets.** Un salarié déclare un incident, joint des captures d'écran, suit le fil de
  discussion et donne son avis quand le ticket est résolu. Une machine à états refuse les
  changements de statut interdits, et chaque changement est écrit dans l'historique.
- **Tri assisté par IA.** L'IA propose une catégorie et une priorité ; le technicien accepte,
  corrige ou rejette. Les données personnelles sont masquées avant l'envoi. Si l'IA est en panne
  ou désactivée, le ticket part en tri manuel et rien n'est bloqué.
- **Réponses suggérées.** L'IA rédige un brouillon à partir de la base de connaissances et cite
  les articles utilisés. Les tickets qui semblent porter sur le même problème sont signalés.
- **Centre d'aide.** Les articles ouverts aux salariés leur sont proposés pendant qu'ils
  saisissent le titre d'un ticket.
- **Tableau de bord.** Délais moyens, tickets en retard, satisfaction, usage de l'IA, export CSV.
- **Applications Android et iOS du technicien.** Tickets assignés, changement de statut,
  réponse et note interne, par une API REST protégée par jeton. L'application iOS suit une
  architecture hexagonale ; elle est compilée et testée par la CI, sans Mac.
- **Données personnelles.** Purge planifiée après 24 mois, droit à l'effacement en une commande.

| Suggestion de l'IA | Tableau de bord | Application mobile |
|---|---|---|
| ![Suggestion de l'IA](docs/captures/suggestion-ia.png) | ![Tableau de bord](docs/captures/tableau-de-bord.png) | ![Mes tickets](docs/captures/mobile-mes-tickets.png) |

Le détail de chaque fonction, avec ses captures : [docs/FONCTIONNALITES.md](docs/FONCTIONNALITES.md)
et [docs/IA.md](docs/IA.md).

## Stack

Les versions sont celles de `composer.json`, de `package.json`, de
`mobile/gradle/libs.versions.toml` et de `ios/project.yml`.

| Couche | Outil | Version |
|---|---|---|
| Langage | PHP | 8.3 ou plus (`^8.3`) |
| Framework | Laravel | 13 (`^13.17`) |
| Interface dynamique | Livewire | 4 (`^4.4`) |
| Connexion et double authentification | Laravel Fortify | `^1.43` |
| API mobile | Laravel Sanctum | `^4.5` |
| Styles | Tailwind CSS | 4 (`^4.0.0`) |
| Compilation des assets | Vite, laravel-vite-plugin | 8 (`^8.4.0`), `^3.1` |
| Base de données | MySQL 8 ou MariaDB 10.6 ; SQLite pour l'essai et les tests | |
| Tests | Pest | 4 (`^4.0`) |
| Analyse statique | Larastan (PHPStan niveau 6) | `^3.15` |
| Style du code | Laravel Pint | `^1.27` |
| IA | API Claude (Anthropic) ou modèle local avec Ollama | au choix dans `.env` |
| Application Android | Kotlin, Jetpack Compose, Retrofit | 2.5.0, BOM 2026.12.00, 3.0.0 |
| Application iOS | Swift, SwiftUI | Swift 6.0, iOS 17 minimum |

## Démarrer

Il faut PHP 8.3 ou plus, Composer 2 et Node.js 20.19 ou plus (22.12 ou plus pour Node 22).
L'essai le plus rapide utilise SQLite :

```bash
git clone https://github.com/mohamed-ali-akir/triage.git triage
cd triage

composer install
npm install
cp .env.example .env
php artisan key:generate
```

Dans `.env`, remplacez le bloc `DB_*` par la seule ligne `DB_CONNECTION=sqlite`, créez le
fichier vide `database/database.sqlite`, puis :

```bash
php artisan migrate --seed   # tables et données de démonstration
npm run build                # feuilles de style
php artisan serve            # http://localhost:8000
```

Comptes de démonstration (mot de passe `password`, créés seulement en développement) :

| Rôle | Adresse e-mail |
|---|---|
| Administrateur | `admin@triage.test` |
| Technicien | `tech1@triage.test` |
| Utilisateur | `julie.moreau@triage.test` |

L'IA est désactivée par défaut : la démonstration contient déjà des suggestions dans tous les
états, sans aucun appel à une IA. L'installation avec MySQL, les huit comptes, les variables de
`.env`, la file d'attente et la mise en production sont dans
[docs/INSTALLATION.md](docs/INSTALLATION.md).

## Mode démo

`DEMO_MODE=true` transforme le site en démo publique, sans inscription : la page de connexion
propose un bouton par profil (salarié, technicien, administrateur) qui ouvre un compte fictif.
Le mode est désactivé par défaut et ne change rien quand il l'est.

| Garantie | Comment |
|---|---|
| Lecture seule, vérifiée sur le serveur | Toute requête d'écriture (POST, PUT, PATCH, DELETE) est refusée, sur le site comme sur l'API ; pendant les autres, la base refuse tout `INSERT`, `UPDATE` et `DELETE` hors sessions, cache et file d'attente. Les formulaires restent visibles : l'envoi affiche « Démo en lecture seule ». |
| Aucun appel à une IA payante | La classification est simulée et déterministe (mots-clés du ticket), quelle que soit la valeur de `AI_PROVIDER` ; aucune clé n'est lue. |
| Aucun envoi | Les e-mails sont jetés (`MAIL_MAILER` forcé à `array`), le mot de passe oublié est refusé. |
| Données fictives | Les 8 comptes `@triage.test` et les 15 tickets de démonstration, avec des mots de passe aléatoires que personne ne connaît. |
| Remise à zéro | `php artisan triage:demo-reset` recrée toute la base ; le planificateur la lance chaque nuit (`DEMO_RESET_AT`, 4 h par défaut). |
| Limites de débit | Entrée en démo : 10 par minute et par adresse IP ; connexion : 10 essais par minute et par IP, en plus des limites habituelles. Derrière un proxy, voir `TRUSTED_PROXIES` plus bas. |

**La base de la démo est effacée chaque nuit** : n'activez jamais ce mode sur une base qui
contient de vraies données. La commande de remise à zéro a deux verrous indépendants : elle
refuse de tourner sans `DEMO_MODE=true`, et sur toute base qui n'est pas celle nommée par
`DEMO_DATABASE`. Elle refuse aussi une base qui contient des comptes sans porter le repère écrit
par les données de démonstration (table `demo_marker`) : une base de production n'est jamais
effacée, même avec ces deux variables recopiées par erreur.

**Ce qui s'écrit quand même, volontairement** : la connexion, la déconnexion et l'entrée en démo
passent le verrou de lecture seule, et c'est voulu : ouvrir ou fermer une session doit écrire.
Elles écrivent la session (table `sessions`), les compteurs des limites de débit (cache), le
journal de sécurité (fichier `storage/logs/audit-*.log`) et, à la déconnexion, le
`remember_token` du compte fictif, que Laravel renouvelle quand il existe. Rien qui se voie dans
la démo, rien qui survive à la remise à zéro.

### Lancer la démo en local

Après l'installation ci-dessus (SQLite), dans `.env` :

```dotenv
DEMO_MODE=true
DEMO_DATABASE=   # le nom de la base, affiché par la commande de remise à zéro si elle refuse
```

puis :

```bash
php artisan config:clear
php artisan migrate:fresh --seed  # la première fois : données fictives et repère de la démo
php artisan triage:demo-reset   # base recréée, données fictives
php artisan serve               # http://localhost:8000, boutons « Essayer la démo »
php artisan schedule:work       # facultatif : la remise à zéro de la nuit
```

Pour revenir au développement normal : `DEMO_MODE=false`, puis `php artisan migrate:fresh --seed`
(les comptes retrouvent le mot de passe `password`).

### Héberger la démo

Il faut un hébergement PHP 8.3 avec Composer (alwaysdata, un VPS…), une base **réservée à la
démo** (MySQL, MariaDB ou SQLite), HTTPS et une tâche cron. Variables d'environnement :

| Variable | Valeur |
|---|---|
| `APP_ENV`, `APP_DEBUG` | `production`, `false` |
| `APP_KEY` | générée par `php artisan key:generate --show`, gardée secrète |
| `APP_URL` | l'adresse HTTPS de la démo |
| `SESSION_SECURE_COOKIE` | `true` |
| `DB_*` | la base réservée à la démo, avec un compte qui n'est pas `root` |
| `DEMO_MODE` | `true` |
| `DEMO_DATABASE` | le nom de la base de la démo, la même valeur que `DB_DATABASE` |
| `AI_ENABLED`, `ANTHROPIC_API_KEY` | `false`, vide : la démo n'en a pas besoin |
| `TRUSTED_PROXIES` | **obligatoire derrière un proxy** : l'adresse (ou la plage) du proxy de l'hébergeur |

**`TRUSTED_PROXIES` derrière le proxy de l'hébergeur.** La plupart des hébergeurs placent un
proxy (ou un répartiteur de charge) devant l'application : sans `TRUSTED_PROXIES`, Laravel voit
l'adresse de ce proxy pour tous les visiteurs. Toutes les limites par adresse IP (entrée en démo,
connexion, API) deviennent alors **une seule limite partagée par tout le monde** : un seul
visiteur trop pressé bloque l'entrée de tous les autres. Renseignez l'adresse ou la plage donnée
par l'hébergeur, jamais `*` si l'application est aussi joignable sans passer par le proxy (un
visiteur pourrait alors choisir son adresse avec l'en-tête `X-Forwarded-For`).

Puis, une fois : `composer install --no-dev --optimize-autoloader`, `npm ci && npm run build`,
`php artisan triage:demo-reset` (accepté sur la base encore vide), `php artisan config:cache`, et
`php artisan triage:check-deployment`, qui vérifie aussi que rien ne part de la démo. La tâche
cron lance `php artisan schedule:run` chaque minute : elle fait la remise à zéro de la nuit.

Le pas à pas sur alwaysdata, avec le déploiement automatique (inactif tant que son secret
n'existe pas) : [docs/DEPLOIEMENT_DEMO.md](docs/DEPLOIEMENT_DEMO.md).

## Télécharger l'APK

L'APK de l'application Android est joint à chaque [release](https://github.com/mohamed-ali-akir/triage/releases)
(fichier `triage-android-debug.apk`), compilé par la CI au moment du tag `v*`.

> **Cet APK est destiné au test, pas à la production.** Il est signé avec la clé de débogage
> d'Android, accepte le HTTP simple et attend le serveur Laravel à l'adresse
> `http://10.0.2.2:8000/api/v1/`, celle d'un émulateur Android vers l'ordinateur qui l'héberge.
> Sur un vrai téléphone, compilez l'application avec votre adresse (voir
> [mobile/README.md](mobile/README.md)). La version publiée refuse de se compiler sans HTTPS ni
> empreinte de certificat.

## Tests et qualité

```bash
php artisan test     # tests (Pest)
composer analyse     # analyse statique (PHPStan niveau 6)
composer lint        # style du code (Pint)
composer quality     # les trois à la suite
```

702 cas de test (697 réussis, 5 ignorés) couvrent les droits d'accès, la machine à états, le tri par IA (avec un
fournisseur simulé), l'injection de prompt, l'anonymisation, la purge RGPD, l'API mobile et les
protections de sécurité. La CI les exécute à chaque pull request sur SQLite (PHP 8.3 et 8.4) et
sur MySQL, avec PHPStan, Pint, `composer audit` et `npm audit`, que le workflow `audit.yml`
relance aussi chaque matin. Côté Android, elle teste le client de l'API et les écrans sur la JVM,
compile la version de débogage et la version publiée (HTTPS et épinglage exigés, R8), démarre
cette version publiée sur un émulateur, puis joue le parcours complet du technicien sur un autre.
Côté iOS, les 114 tests du cœur Swift tournent sous Linux (domaine, cas d'utilisation, client de l'API décodé
sur les réponses réelles de `contracts/api-v1/`, ViewModels) ; macOS compile l'application, teste
le trousseau et le réseau sur simulateur, vérifie que la version Release n'accepte que HTTPS, puis
joue le parcours du technicien contre un vrai serveur Triage
([ios/README.md](ios/README.md)).

## Architecture

- **Un seul point d'entrée pour modifier un ticket** : `TicketWorkflow` vérifie la machine à
  états (`TicketStatus`), verrouille le ticket, écrit l'historique et notifie.
- **Les mêmes règles partout** : le site, l'API mobile et les données de démonstration passent
  par les mêmes actions (`app/Actions`) et les mêmes Policies.
- **L'IA derrière une interface** (`AiProvider`) : Claude, Ollama ou un fournisseur simulé pour
  les tests. Ses appels passent par une file d'attente et sa réponse est validée comme une saisie.
- **Livewire** pour la file des techniciens, le fil de discussion et les articles suggérés
  pendant la saisie d'un ticket, Blade pour le reste.

Le détail : [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), le
[modèle de données](docs/MODELE_DONNEES.md) et le
[journal des décisions techniques](docs/DECISIONS.md).

## Sécurité

- Rôles (utilisateur, technicien, administrateur) appliqués par des Policies et couverts par les tests.
- Double authentification par code (TOTP), imposable au support, bloquée une journée après
  10 codes refusés ; mot de passe provisoire à remplacer à la première connexion.
- Limites de débit : connexion, création de tickets, messages, API mobile, formulaires de mot
  de passe.
- Jeton mobile limité aux tickets assignés au technicien, valable 7 jours, révoqué au changement
  de mot de passe ou de rôle. Sur iPhone, il est rangé dans le trousseau, attaché à l'appareil ;
  verrouillage Face ID facultatif.
- Données personnelles masquées avant tout envoi à l'IA ; le journal des appels ne contient que
  des chiffres.
- Journal de sécurité (connexions, échecs, comptes modifiés) conservé 180 jours.
- `php artisan triage:check-deployment` échoue tant que la configuration n'est pas sûre.
- Démo publique en lecture seule, bloquée sur le serveur (requêtes et base de données), sans IA
  réelle ni e-mail, remise à zéro chaque nuit : [Mode démo](#mode-démo).
- Audit OWASP Top 10 (2025) assisté par IA : [docs/OWASP.md](docs/OWASP.md), revue IA sur chaque PR.

L'audit, les corrections et leurs tests : [docs/SECURITE.md](docs/SECURITE.md). Les données
personnelles : [docs/RGPD.md](docs/RGPD.md).

## Limites connues

- **L'évaluation avec Claude n'a pas été faite**, faute de clé d'API. Deux petits modèles locaux
  ont été mesurés : 63 % et 62 % de bonnes catégories, contre 82 % pour la simple méthode par
  mots-clés ([docs/evaluations](docs/evaluations/README.md)).
- **Le masquage des données personnelles n'est pas une garantie** : il repose sur des motifs et
  sur la liste des comptes. Un modèle local reste la seule façon de ne rien envoyer.
- **Pas de restriction des scripts dans la `Content-Security-Policy`** : Livewire a besoin de
  scripts en ligne.
- **Les pièces jointes ne passent pas par un antivirus** et ne sont pas accessibles depuis
  les applications mobiles.
- **L'application iOS n'a jamais tourné sur un vrai iPhone** : sans Mac ni compte développeur
  Apple, elle est vérifiée sur le simulateur de la CI. Pas de TestFlight, pas de notifications.
- **Une seule langue** : l'interface n'existe qu'en français.
- **Pas encore de démonstration en ligne** : le [mode démo](#mode-démo) est prêt, il reste à
  l'héberger.

## Documentation

- [Journal des versions](CHANGELOG.md)
- [Fonctionnalités et avancement](docs/FONCTIONNALITES.md)
- [Installation, configuration et exploitation](docs/INSTALLATION.md)
- [Tri par IA : réglages, garanties, évaluation](docs/IA.md)
- [Architecture et conventions](docs/ARCHITECTURE.md)
- [Cahier des charges](docs/CAHIER_DES_CHARGES.md)
- [Modèle de données et diagrammes](docs/MODELE_DONNEES.md)
- [Journal des décisions techniques](docs/DECISIONS.md)
- [Protection des données personnelles (RGPD)](docs/RGPD.md)
- [Sécurité : audit, corrections et limites](docs/SECURITE.md)
- [Audit OWASP Top 10 (2025) et Top 10 LLM](docs/OWASP.md)
- [Feuille de route : Triage face aux helpdesks du marché](docs/FEUILLE_DE_ROUTE.md)
- [API REST de l'application mobile](docs/API.md)
- [Application Android du technicien](mobile/README.md)
- [Application iOS du technicien](ios/README.md) : architecture dans
  [docs/ios/ARCHITECTURE.md](docs/ios/ARCHITECTURE.md), plan dans [ios/SPEC.md](ios/SPEC.md)
- [Évaluations du tri par IA](docs/evaluations/README.md)

## Licence

[MIT](LICENSE).
