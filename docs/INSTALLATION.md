# Installation, configuration et exploitation

Ce document détaille ce que le [README](../README.md) résume : l'installation pas à pas, les
variables de `.env`, la file d'attente, le planificateur, la mise en production et les contrôles
de qualité.

## Prérequis

- PHP 8.3 ou plus récent, avec les extensions `pdo_mysql` et `pdo_sqlite`
- Composer 2
- Node.js 20.19 ou plus récent (22.12 ou plus pour Node 22) : c'est l'exigence de Vite 8
- MySQL 8 ou MariaDB 10.6 (ou SQLite pour un essai rapide)

## Installation pas à pas

```bash
git clone https://github.com/mohamed-ali-akir/triage.git triage
cd triage

# 1. Dépendances PHP et JavaScript
composer install
npm install

# 2. Configuration
cp .env.example .env
php artisan key:generate
```

Créez ensuite la base de données, puis renseignez son accès dans `.env` :

```sql
CREATE DATABASE triage CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
```

```bash
# 3. Tables et données de démonstration
php artisan migrate --seed

# 4. Compilation des feuilles de style
npm run build

# 5. Lancement
php artisan serve
```

L'application est disponible sur <http://localhost:8000>.

Pour repartir d'une base propre à tout moment (avant une démonstration par exemple) :

```bash
php artisan migrate:fresh --seed
```

### Essai rapide avec SQLite

Sans MySQL, remplacez dans `.env` le bloc `DB_*` par la seule ligne `DB_CONNECTION=sqlite`,
créez le fichier vide `database/database.sqlite`, puis reprenez à l'étape 3.

## Comptes de démonstration

Tous les comptes ont le mot de passe `password`. **Ils ne doivent jamais exister en production** :
le seeder de démonstration ne s'exécute que lorsque `APP_ENV` vaut `local` ou `testing`, même
quand il est appelé par son nom (`db:seed --class=DemoSeeder`).

| Rôle | Nom | Adresse e-mail |
|---|---|---|
| Administrateur | Alice Martin | `admin@triage.test` |
| Technicien | Thomas Bernard | `tech1@triage.test` |
| Technicien | Sarah Petit | `tech2@triage.test` |
| Utilisateur | Julie Moreau | `julie.moreau@triage.test` |
| Utilisateur | Karim Benali | `karim.benali@triage.test` |
| Utilisateur | Sophie Lambert | `sophie.lambert@triage.test` |
| Utilisateur | Marc Dubois | `marc.dubois@triage.test` |
| Utilisateur | Élodie Garnier | `elodie.garnier@triage.test` |

Le seeder crée aussi 15 tickets, dans tous les statuts, avec leurs messages et leur historique.

## Variables `.env` importantes

| Variable | Rôle | Valeur par défaut |
|---|---|---|
| `APP_URL` | Adresse de l'application (utilisée dans les e-mails) | `http://localhost:8000` |
| `APP_LOCALE` | Langue de l'interface | `fr` |
| `APP_TIMEZONE` | Fuseau horaire | `Europe/Paris` |
| `DB_CONNECTION`, `DB_HOST`, `DB_DATABASE`, `DB_USERNAME`, `DB_PASSWORD` | Accès à la base de données | MySQL local, base `triage` |
| `QUEUE_CONNECTION` | File d'attente | `database` |
| `MAIL_MAILER` | Envoi des e-mails. `log` les écrit dans `storage/logs/laravel.log` | `log` |
| `MAIL_FROM_ADDRESS` | Expéditeur des e-mails | `support@triage.test` |

Les variables du tri par IA sont décrites dans [IA.md](IA.md).

## File d'attente

Les notifications et les appels à l'IA passent par une file d'attente stockée en base de
données. Il faut donc un processus qui la traite :

```bash
php artisan queue:work
```

Sans ce processus, l'application fonctionne mais les notifications restent en attente.

Le planificateur de Laravel lance quatre tâches : il envoie en tri manuel les tickets que l'IA
n'a pas traités à temps (par exemple si le worker est arrêté), il clôt les tickets résolus
depuis plusieurs jours, il supprime les jetons mobiles expirés et il purge chaque nuit les
tickets trop anciens. En production, une seule ligne de cron suffit ; en développement,
lancez-le à la main :

```bash
php artisan schedule:work
```

En développement, `composer dev` lance en une commande le serveur, la file d'attente et Vite.

## Sécurité et mise en production

```bash
php artisan triage:check-deployment   # échoue tant que la configuration n'est pas sûre
```

La commande vérifie le mode débogage, HTTPS, le cookie de session, le compte de la base de
données, les comptes de démonstration, la double authentification du support et l'envoi réel
des e-mails. L'audit de sécurité, les corrections et les limites connues sont dans
[SECURITE.md](SECURITE.md).

| Variable | Rôle | Valeur par défaut |
|---|---|---|
| `REQUIRE_2FA_FOR_STAFF` | Impose la double authentification aux techniciens et aux administrateurs | `false` |
| `TRUSTED_PROXIES` | Adresse du proxy placé devant l'application, pour lire la vraie adresse du visiteur (plusieurs adresses ou plages séparées par des virgules, ou `*` pour tout proxy) | vide |
| `LIMIT_TICKETS_PER_HOUR` | Tickets qu'un compte peut créer par heure | `20` |
| `LIMIT_MESSAGES_PER_MINUTE` | Messages qu'un compte peut envoyer par minute, sur le site comme par l'API mobile | `10` |
| `LIMIT_API_REQUESTS_PER_MINUTE` | Appels de l'API mobile par minute et par compte | `120` |
| `LIMIT_TWO_FACTOR_FAILURES_PER_DAY` | Codes de double authentification refusés par compte (site et API ensemble) avant un blocage de 24 heures au plus | `10` |
| `OLLAMA_ALLOW_INSECURE` | Accepte Ollama en HTTP sur une autre machine | `false` |

Un compte créé par un administrateur reçoit un mot de passe provisoire : il doit le remplacer à
sa première connexion. Le journal de sécurité est écrit dans `storage/logs/audit-*.log`.

## Données personnelles

```bash
php artisan triage:purge-old-tickets --dry-run        # tickets clos ou résolus depuis plus de 24 mois
php artisan triage:anonymize-user adresse@exemple.test  # droit à l'effacement
```

La purge est planifiée chaque nuit. Tout est décrit dans [RGPD.md](RGPD.md).

## Qualité

```bash
php artisan test     # tests (Pest)
composer analyse     # analyse statique (PHPStan niveau 6)
composer lint        # style du code (Pint)
composer quality     # les trois à la suite
```

La CI GitHub Actions exécute les mêmes contrôles à chaque pull request : tests sur SQLite
(PHP 8.3 et 8.4) et sur MySQL, PHPStan, Pint, `composer audit`, `npm audit`, compilation des
assets, tests et compilation de l'application mobile, démarrage de sa version publiée (réduite
par R8) sur un émulateur Android, puis le parcours complet du technicien sur un autre.
