# Héberger la démo publique sur alwaysdata

Ce guide met en ligne la démo publique de Triage (`DEMO_MODE=true` : lecture seule, comptes
fictifs, IA simulée, base recréée chaque nuit) sur alwaysdata, l'hébergeur déjà utilisé par
StagePilot. Ce que garantit le mode démo est décrit dans le [README](../README.md#mode-démo).

Rien n'est encore en ligne : le dépôt contient la configuration, et le déploiement automatique
reste inactif tant que le secret et les variables de l'environnement `demo` (étape 7) n'existent pas.

| Fichier | Rôle |
|---|---|
| [`deploy/env.demo`](../deploy/env.demo) | Modèle du `.env` du serveur, sans aucun secret |
| [`deploy/deploy.sh`](../deploy/deploy.sh) | Lancé **sur le serveur** : dépendances, clé, remise à zéro de la base, cache, contrôle final |
| [`.github/workflows/deploy-demo.yml`](../.github/workflows/deploy-demo.yml) | Publie la démo après chaque CI verte sur `main` |

Dans les commandes, remplacez `<compte>` par le nom du compte alwaysdata.

> **À vérifier dans le panneau alwaysdata avant de commencer.** Ces points n'ont pas été vérifiés
> pendant la préparation : l'espace disque de l'offre gratuite (le dossier `vendor/` de Triage en
> prend une bonne partie), la version de PHP proposée (8.3 ou plus est obligatoire) et la fréquence
> minimale des tâches planifiées, l'emplacement du menu **Environnement > PHP** (étape 1) et
> l'empreinte SSH « publiée par alwaysdata » (étape 3), à comparer à celle que donne
> `ssh-keyscan ssh-<compte>.alwaysdata.net | ssh-keygen -lf -` lancé depuis une machine de
> confiance.

## 1. Un compte réservé à la démo

Créez un compte alwaysdata (offre gratuite) **à part de celui de StagePilot**. La clé de
déploiement de la démo ne pourra alors rien toucher d'autre, et la démo a son propre espace disque
et sa propre base. Son adresse sera `https://<compte>.alwaysdata.net`.

Panneau, menu PHP (voir l'encadré « À vérifier ») : choisissez PHP 8.3 ou plus récent.

## 2. La base de données

Panneau > **Bases de données > MySQL** :

1. Créez un utilisateur (alwaysdata le préfixe par `<compte>_`), avec un long mot de passe
   généré par le panneau. Jamais l'utilisateur principal du compte.
2. Créez une base **réservée à la démo**, par exemple `<compte>_demo`, et donnez tous les droits à
   cet utilisateur.

Notez l'hôte (`mysql-<compte>.alwaysdata.net`), le nom de la base, l'utilisateur et le mot de
passe : ils iront dans le `.env` à l'étape 4.

**Cette base est effacée à chaque déploiement et chaque nuit.** Elle ne doit contenir rien d'autre.

## 3. L'accès SSH depuis le PC

Panneau > **Accès distant > SSH** : activez la connexion par mot de passe pour l'utilisateur
`<compte>`, le temps d'installer une clé, puis :

```bash
ssh <compte>@ssh-<compte>.alwaysdata.net
```

À la première connexion, `ssh` affiche l'empreinte du serveur : comparez-la avec celle qu'indique
celle publiée par alwaysdata (encadré « À vérifier ») avant d'accepter. La ligne acceptée est alors dans
`~/.ssh/known_hosts` du PC ; elle resservira à l'étape 7.

## 4. Le `.env` du serveur

Un premier déploiement à la main crée le dossier et le `.env` depuis le modèle, puis s'arrête :

```bash
ssh <compte>@ssh-<compte>.alwaysdata.net \
  'git clone -q https://github.com/mohamed-ali-akir/triage.git triage-demo-src \
   && git init --bare -q triage-demo.git \
   && git -C triage-demo-src push -q ../triage-demo.git HEAD:refs/heads/main \
   && rm -rf triage-demo-src && mkdir -p triage-demo \
   && git --git-dir=triage-demo.git --work-tree=triage-demo checkout -f main \
   && bash triage-demo/deploy/deploy.sh'
```

Le script répond « .env créé depuis deploy/env.demo : remplissez-le ». Ouvrez-le sur le serveur
(`ssh <compte>@ssh-<compte>.alwaysdata.net`, puis `nano triage-demo/.env`) et remplissez :

| Variable | Valeur |
|---|---|
| `APP_URL` | `https://<compte>.alwaysdata.net` |
| `DB_HOST` | `mysql-<compte>.alwaysdata.net` |
| `DB_DATABASE` | `<compte>_demo` |
| `DB_USERNAME`, `DB_PASSWORD` | l'utilisateur et le mot de passe de l'étape 2 |
| `DEMO_DATABASE` | **la même valeur que `DB_DATABASE`** : la remise à zéro refuse toute autre base |
| `TRUSTED_PROXIES` | vide pour l'instant, voir l'étape 5 |

Les autres valeurs du modèle sont déjà celles de la démo : `APP_ENV=production`,
`APP_DEBUG=false`, `SESSION_SECURE_COOKIE=true`, `MAIL_MAILER=array`, `AI_ENABLED=false`,
`DEMO_MODE=true`. `APP_KEY` est générée par le script au premier déploiement. Le `.env` ne
quitte jamais le serveur : il n'est ni dans Git ni dans GitHub.

Relancez le script, qui va maintenant jusqu'au bout :

```bash
ssh <compte>@ssh-<compte>.alwaysdata.net 'bash triage-demo/deploy/deploy.sh'
```

Il refuse de tourner si le `.env` n'a pas `DEMO_MODE=true`. Il installe les dépendances, génère la
clé une seule fois, lance `triage:check-deployment` **avant** d'effacer quoi que ce soit, recrée la base avec les données fictives (`triage:demo-reset`, accepté sur une
base vide ou marquée par la démo, refusé sur toute autre), met la configuration en cache et refait
le même contrôle : le script échoue si le débogage est actif, si l'adresse n'est pas
en HTTPS, si un compte a un mot de passe connu, si un e-mail peut partir ou si l'IA n'est pas
simulée.

Les assets (CSS et JavaScript) ne sont pas compilés sur le serveur : le workflow de l'étape 7 les
envoie. Pour un premier essai sans lui, compilez-les sur le PC (`npm ci && npm run build`) et
envoyez-les :

```bash
scp -r public/build <compte>@ssh-<compte>.alwaysdata.net:triage-demo/public/build
```

## 5. Le site et `TRUSTED_PROXIES`

Panneau > **Web > Sites > Ajouter un site** :

- type : PHP ;
- adresse : `<compte>.alwaysdata.net` ;
- racine : `/home/<compte>/triage-demo/public` (le dossier `public`, jamais la racine du projet) ;
- SSL : forcer HTTPS.

Ouvrez `https://<compte>.alwaysdata.net` : la page de connexion propose les boutons de la démo.

alwaysdata place un proxy devant le site. Sans `TRUSTED_PROXIES`, l'application voit l'adresse du
proxy pour tous les visiteurs, et toutes les limites par adresse IP (entrée en démo, connexion,
API) deviennent une seule limite partagée : un visiteur trop pressé bloque l'entrée de tous les
autres. Pour le vérifier, entrez dans la démo, puis regardez l'adresse écrite dans le journal de
sécurité :

```bash
ssh <compte>@ssh-<compte>.alwaysdata.net 'tail -n 1 triage-demo/storage/logs/audit-*.log'
```

Si l'adresse `ip` n'est pas la vôtre, c'est celle du proxy. Demandez au support d'alwaysdata les
adresses (ou plages) de ses proxys, inscrivez-les dans `TRUSTED_PROXIES`, séparées par des
virgules, **jamais `*`** (un visiteur pourrait choisir son adresse avec l'en-tête
`X-Forwarded-For`), puis :

```bash
ssh <compte>@ssh-<compte>.alwaysdata.net 'cd triage-demo && php artisan optimize'
```

Refaites l'essai : le journal doit montrer votre propre adresse.

## 6. La remise à zéro de la nuit

Panneau > **Avancé > Tâches planifiées > Ajouter** :

- commande : `cd /home/<compte>/triage-demo && php artisan schedule:run` ;
- fréquence : toutes les minutes si le panneau le propose, sinon toutes les 5 minutes
  (`*/5 * * * *`).

Le planificateur lance `triage:demo-reset` à 4 h (`DEMO_RESET_AT`), heure de Paris. Avec un
passage toutes les 5 minutes, 4 h 00 tombe toujours sur un passage. Pour vérifier le lendemain, lisez la date de la dernière remise à zéro (colonne `seeded_at` de
la table `demo_marker`) :

```bash
ssh <compte>@ssh-<compte>.alwaysdata.net 'cd triage-demo && php artisan tinker --execute="echo DB::table(\"demo_marker\")->max(\"seeded_at\");"'
```

Elle doit dater de 4 h du matin.

## 7. Le déploiement automatique (facultatif)

Le workflow `deploy-demo.yml` publie la démo après chaque CI verte sur `main`. Tant que la
configuration ci-dessous manque, chaque passage s'arrête sur l'avis « Déploiement de la démo
inactif » et ne publie rien.

1. Une clé réservée au déploiement, sans phrase de passe, autorisée sur le serveur :

   ```bash
   ssh-keygen -t ed25519 -N '' -C "github-deploy-demo" -f ~/.ssh/triage_demo_deploy
   ssh <compte>@ssh-<compte>.alwaysdata.net 'mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys' < ~/.ssh/triage_demo_deploy.pub
   ```

2. Sur GitHub, **Settings > Environments > New environment** : créez l'environnement `demo`, puis
   « Deployment branches and tags » > **Selected branches and tags** > ajoutez la branche `main`.
   Dans cet environnement (et non dans les secrets du dépôt), ajoutez le secret et les variables :

   | Type | Nom | Valeur |
   |---|---|---|
   | Secret | `DEMO_SSH_KEY` | le contenu de `~/.ssh/triage_demo_deploy` (la clé privée, sans `.pub`) |
   | Variable | `DEMO_SSH_HOST` | `ssh-<compte>.alwaysdata.net` |
   | Variable | `DEMO_SSH_USER` | `<compte>` |
   | Variable | `DEMO_SSH_KNOWN_HOSTS` | la ligne du serveur dans `~/.ssh/known_hosts` du PC (étape 3) : `ssh-keygen -F ssh-<compte>.alwaysdata.net` l'affiche |
   | Variable | `DEMO_URL` | `https://<compte>.alwaysdata.net` |

   Les jobs `check` et `deploy` déclarent `environment: demo` : seule la branche `main` peut lire
   la clé. Le job `deploy` saute la publication si le commit testé n'est plus la tête de `main`.

   La ligne `known_hosts` est publique : une variable suffit. Le workflow ne lit jamais la clé du
   serveur avec `ssh-keyscan`, qui croirait n'importe quelle machine qui répond. Si alwaysdata
   change de clé, le déploiement s'arrête avant d'envoyer quoi que ce soit : vérifiez la nouvelle
   empreinte, puis remplacez la variable.

3. Désactivez à nouveau la connexion SSH par mot de passe dans le panneau.

À chaque CI verte sur `main`, trois jobs tournent :

- **check** sait seulement si la configuration existe ;
- **build** compile le CSS et le JavaScript sans aucun secret ;
- **deploy** reçoit la clé, envoie le commit testé et les assets, lance `deploy/deploy.sh` sur le
  serveur, puis vérifie que `DEMO_URL/up` répond. Aucun code de paquet npm ou Composer ne tourne
  à côté de la clé.

Seul un push sur `main` de ce dépôt déploie : une pull request, même depuis une copie dont la
branche s'appelle `main`, ne déclenche rien.

Pour couper le déploiement automatique, supprimez le secret `DEMO_SSH_KEY` de l'environnement `demo`, puis la ligne
`github-deploy-demo` de `~/.ssh/authorized_keys` sur le serveur.

## En cas de problème

| Symptôme | Cause probable |
|---|---|
| `Refusé : le .env du serveur n'a pas DEMO_MODE=true` | Le `.env` n'est pas celui de la démo : le script ne déploie rien d'autre. |
| `Refusé, rien n'a été effacé : DEMO_DATABASE …` | `DEMO_DATABASE` est vide ou ne vaut pas `DB_DATABASE`, ou la base contient des comptes sans le repère de la démo. |
| `À FAIRE` dans `triage:check-deployment` | Le message indique la variable à corriger dans le `.env`. |
| Page blanche ou erreur 500 | `tail -n 50 triage-demo/storage/logs/laravel*.log` sur le serveur. |
| Pages sans style | Les assets n'ont pas été envoyés (`public/build`) : voir la fin de l'étape 4. |
| « Trop de tentatives » pour tout le monde | `TRUSTED_PROXIES` manque : voir l'étape 5. |
