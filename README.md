# Prio

Client Microsoft To Do (macOS + iOS) avec priorités **P1 / P2 / P3**, favoris, widgets (dont CarPlay) et serveur web local.

Projet généré par XcodeGen : `xcodegen generate` après toute modification de `project.yml` / ajout de fichier.

## Concepts
- **Priorité** : préfixe du titre (`P1 Appeler Paul`). Visible dans To Do officiel. Codec : `Shared/Models.swift` (`TitleCodec`).
- **Favori** = importance « haute » (étoile).
- **Saisie rapide** : `Appeler Paul demain 15h p1 ! #Travail chaque semaine` (`Shared/QuickAddParser.swift`, testé).
- **Vues** : Aujourd'hui, Favoris, Planifié, Toutes, P1/P2/P3, Terminées + listes.
- **Widgets** (`Widgets/`) : Favoris (S/M/L + écran verrouillé), Priorités (configurable P1/P2/P3). Le rond termine la tâche (AppIntent). Les widgets S apparaissent dans le tableau de bord CarPlay.
- **Siri / CarPlay** : ajouter, lire ses priorités, terminer, changer la priorité, mettre en favori, reporter une tâche (`App/Intents`, tâches désignées par leur nom via `TaskEntity`).
- **Serveur (macOS)** : Réglages › Serveur. Port 8731, clé d'accès (Keychain), Bonjour `_prio._tcp`, interface web + API REST (`GET /api/state`, `POST /api/tasks`, `PATCH|DELETE /api/tasks/{id}`). Internet : désactivé par défaut ; à exposer via `tailscale funnel` ou `cloudflared`, jamais en HTTP clair.

## Connexion Microsoft
Il faut une inscription d'app Azure (gratuite) : client public, comptes personnels autorisés, redirection
`msauth.com.arnaudcapdepon.prio://auth`, permissions Graph déléguées `Tasks.ReadWrite User.Read`.
Collez l'ID client dans l'app (onboarding ou Réglages). Sans cela, utilisez le **mode démo**.

## Tests
`xcodebuild -scheme Prio -destination 'platform=macOS' test`
