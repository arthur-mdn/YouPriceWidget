# YouPrice – Suivi de ma consommation

Application iPhone indépendante pour iOS 17 ou plus récent. Chaque widget peut suivre sa propre ligne, sa zone et son compteur. Les deux tailles proposent **Internet**, **SMS**, **Appels** et **Tous les compteurs**.

**Essayer sans compte** active deux lignes fictives, partagées avec les quatre formats de widget. « Actualiser » fait évoluer localement les compteurs des deux lignes. La simulation reprend ses valeurs de départ après 29 étapes. Elle ne crée aucun jeton et ne contacte pas YouPrice. « Quitter » efface la démonstration. Un widget épinglé à une ligne fictive doit ensuite être réglé sur « Ligne de l’app » ou une nouvelle ligne.

**Tous les compteurs** réunit le volume Internet, le nombre de SMS envoyés et la durée des appels sur trois lignes. Chaque ligne affiche la consommation puis le plafond. Le symbole **∞** signifie illimité. Un tiret indique une valeur absente ou ambiguë. Le numéro reste masqué.

![Les trois compteurs et les jauges individuelles avec des relevés fictifs](Docs/Compteurs-Clair.png)

[Voir les mêmes exemples en mode sombre](Docs/Compteurs-Sombre.png) ou [le petit widget avec appels et SMS illimités](Docs/Compteurs-Illimites.png).

Pour un compteur individuel, la jauge se remplit à mesure que vous consommez. Choisissez **Restant** pour qu’elle se vide au fil du mois. Ce choix s’applique à la barre du petit widget et à l’anneau du format moyen. Si le plafond est inconnu ou illimité, le widget affiche la consommation sans jauge.

Les volumes entre 0 et 1 Go s’affichent en Mo, par exemple « 175 Mo / 20 Go ». À zéro, le widget reprend l’unité du forfait.

![Petit et moyen widgets en mode clair avec des données d’exemple](Docs/Widgets.png)

![Petit et moyen widgets en mode sombre avec des données d’exemple](Docs/Widgets-Sombre.png)

Voir l’application avec des données d’exemple en [mode sombre](Docs/Accueil-Sombre.png) ou en [mode clair](Docs/Accueil-Clair.png), ainsi que la fenêtre [À propos](Docs/A-propos.png).

## iPhone Duo

L’accueil passe d’une colonne sur [l’écran extérieur](Docs/Duo-Ferme.png) à deux colonnes sur [l’écran intérieur](Docs/Duo-Ouvert.png) quand la largeur le permet. Une fois connecté, vous voyez l’aperçu et les réglages côte à côte. L’app conserve le compteur et le format sélectionnés quand vous repliez l’iPhone ou redimensionnez la fenêtre.

Pour profiter du plein écran sur les deux écrans, compilez avec le [SDK iOS 27.1 ou ultérieur](https://developer.apple.com/videos/play/tech-talks/111461/).

## Écran verrouillé

Le format **rond** présente la valeur au centre de la jauge. Le **rectangle** ajoute la zone et le plafond. En mode **Tous les compteurs**, le rond affiche trois valeurs et le rectangle indique aussi les quotas. Les deux formats suivent la couleur de l’écran verrouillé et n’affichent aucun numéro de téléphone.

Dans l’app, toucher **Verrouillé** sous l’aperçu pour afficher les deux formats côte à côte. Avant la connexion, la galerie utilise des exemples. Une fois connecté, choisir **Tous**, **Internet**, **SMS** ou **Appels** pour comparer les rendus avec le relevé de la ligne et de la zone sélectionnées. Le changement d’aperçu conserve les réglages des widgets installés.

[Voir la galerie en clair et en sombre](Docs/Galerie-Verrouillage.png) ou [les deux formats avec des données fictives](Docs/Ecran-Verrouille.png).

1. Après la connexion dans l’app, maintenir le doigt sur l’écran verrouillé et choisir **Personnaliser**, puis l’écran verrouillé.
2. Toucher la zone sous l’heure, chercher **YouPrice Conso** et ajouter le rond ou le rectangle.
3. Toucher le widget ajouté pour sélectionner sa ligne, sa zone et son compteur. Pour un seul compteur, régler la jauge sur **Consommé** ou **Restant**. Fermer le sélecteur et valider.

Un tiret indique une valeur absente. Le symbole ∞ identifie un forfait illimité. Un triangle signale un dépassement ou un relevé à vérifier. Toucher le widget ouvre la vue correspondante dans l’app.

## Installation sur iPhone

1. Ouvrir [YouPriceWidget.xcodeproj](YouPriceWidget.xcodeproj) dans Xcode. L’app, le widget et les tests utilisent Swift 6 avec vérification complète de la concurrence. Aucune dépendance externe à installer.
2. Choisir la même équipe de signature pour **YouPriceWidget** et **ConsoWidget** dans *Signing & Capabilities*. Conserver le partage du trousseau sur les deux cibles. Si nécessaire, changer l’identifiant commun dans [Config/Signing.xcconfig](Config/Signing.xcconfig). Le suffixe de l’extension et le groupe du trousseau en dérivent.
3. Sélectionner le schéma **YouPriceWidget**, choisir l’iPhone et exécuter avec ⌘R. L’installation sur appareil nécessite une signature Apple valide.
4. Dans **YouPrice Conso**, toucher **Se connecter à YouPrice** et s’identifier directement sur le portail. Le [remplissage automatique d’iOS](https://support.apple.com/fr-fr/guide/iphone/iphf9219d8c9/ios) peut proposer les identifiants enregistrés pour l’espace client. Si YouPrice demande un code, le saisir dans cette même fenêtre. Choisir sa ligne et sa zone dans l’app.
5. Sur l’écran d’accueil, maintenir une zone vide, ouvrir la galerie de widgets, chercher **YouPrice Conso** et ajouter le petit ou le moyen format.
6. Maintenir le doigt sur le widget, toucher **Modifier le widget** puis **Ligne**. Choisir le numéro masqué ou **Ligne de l’app** pour suivre le choix par défaut. Répéter pour chaque widget.
7. Dans **Zone**, conserver **Zone de l’app** ou sélectionner **France** ou **UE et DOM** pour ce widget. Deux widgets peuvent suivre la même ligne dans des zones différentes.
8. Dans **Compteur**, choisir **Internet**, **SMS**, **Appels** ou **Tous les compteurs**. Les widgets existants conservent la vue Internet.
9. Pour un compteur individuel, choisir **Consommé** ou **Restant** dans **Jauge**. Pour un forfait de 100 Go dont 37,9 Go consommés, l’anneau du format moyen affiche « 37,9 Go utilisés » ou « 62,1 Go restants ». Le pourcentage reste disponible avec VoiceOver et s’affiche sous la barre du petit format.
10. Si la jauge Internet en France affiche **Forfait à préciser**, renseigner le volume total dans **Forfait (Go)** dans les mêmes réglages. Dans l’exemple précédent, saisir 100.

En cas de mise à jour, lancer la nouvelle version de l’app et toucher **Actualiser**. Les widgets existants suivent la ligne par défaut jusqu’à configuration. Si le menu de modification n’apparaît pas, retirer puis ajouter à nouveau le widget sur l’écran d’accueil.

Comparer les compteurs, les plafonds, le territoire et la ligne avec le suivi YouPrice. Ne jamais transmettre de jeton, cookie, mot de passe, code, réponse JSON brute ou capture de l’espace client à un tiers.

## Utilisation

- **Reconnexion**. À l’ouverture du formulaire, l’app place le curseur dans « Adresse mail » si le champ est disponible et que vous n’avez pas commencé à interagir avec la page. Avec VoiceOver, la sélection reste manuelle. Si le clavier reste fermé, toucher le champ. La touche « Suivant » passe au mot de passe. Le formulaire s’adapte à la place disponible et reste défilable.
- **Remplissage automatique d’iOS**. Toucher la clé « Mots de passe » au-dessus du clavier. Un compte proposé dans Safari peut ne pas apparaître directement dans l’app. Si nécessaire, choisir « Autres mots de passe » et rechercher « YouPrice ». Valider avec Face ID ou Touch ID si iOS le demande, puis toucher « Se connecter ». Le bouton **?** donne accès à l’aide et aux réglages. L’app ne conserve aucune copie du mot de passe.
- **Ajouter un widget** ouvre le guide correspondant à l’aperçu. Choisir le petit ou le moyen pour l’écran d’accueil, ou **Verrouillé** pour l’écran verrouillé. L’ajout et la configuration se font ensuite dans iOS.
- **Actualiser** (flèche circulaire en haut de l’écran) demande un nouveau relevé. Toucher le widget ouvre l’app et déclenche la lecture ou la reconnexion selon la session. iOS garde la main sur le calendrier des actualisations automatiques. Le widget demande un passage après 30 minutes pendant une session active. Chaque ligne dispose d’un cache de 15 minutes pour les actualisations automatiques.
- **Ligne par défaut** pilote les widgets laissés sur **Ligne de l’app**. Toucher un widget ouvre sa ligne et son compteur sans modifier la ligne par défaut. Chaque widget se règle sur l’écran où il est installé.
- **Zone de l’app** suit la zone choisie dans l’app pour la ligne concernée. Toucher un widget configuré pour une zone fixe ouvre cette vue temporairement. **Retour à l’app** permet de retrouver la sélection habituelle.
- **UE et DOM** regroupe les trois compteurs en itinérance. L’enveloppe Internet indiquée par YouPrice est commune aux deux territoires et fait partie du volume global. Tant que YouPrice ne publie pas la consommation, le widget affiche les plafonds connus avec un tiret, sans calculer de solde. [Voir des exemples fictifs](Docs/Compteurs-UE-DOM.png).
- Les compteurs de France et d’itinérance restent séparés. L’app ne cumule ni les SMS avec les MMS ni les sous-totaux entre eux.
- **Jauge** se règle séparément pour chaque widget individuel. En cas de dépassement, la jauge de consommation reste pleine et celle du solde reste vide. Le solde indique alors le dépassement dans l’unité du compteur.
- **Forfait (Go)** sert uniquement de solution de repli pour Internet en France sur cet exemplaire. Un plafond fourni par YouPrice reste prioritaire. Vérifier la valeur en cas de changement de forfait, de ligne ou de zone. L’app conserve les relevés de YouPrice sans y incorporer la valeur manuelle du widget.
- **Ligne indisponible** signifie que la ligne choisie n’est plus identifiée. Aucun autre numéro ne lui est substitué. Choisir à nouveau la ligne dans les réglages du widget. Une reconnexion après expiration conserve les préférences des lignes toujours actives. Après un effacement volontaire, configurer à nouveau les widgets.
- **Remise à zéro prévue** indique le 1er du mois suivant, selon l’heure de Paris. L’app estime cette date à partir du [cycle de facturation par mois civil de YouPrice](https://www.youprice.fr/conditions-generales-abonnement/) (article 4.1). Seul un nouveau relevé de l’opérateur actualise les compteurs.
- **Session expirée** invite à s’identifier de nouveau. YouPrice peut reconnaître cet iPhone et demander moins souvent un code par e-mail. Cette reconnaissance ne prolonge pas la session. L’app tient compte de la date d’expiration du jeton, si présente, et des réponses HTTP 401 ou 403.
- **Hors connexion** ou **Service indisponible** conserve le dernier relevé daté de la même ligne. Sa date est l’heure de la lecture par l’app, sans garantie de comptabilisation immédiate chez YouPrice. Au bout de six heures ou au changement de mois à Paris, un relevé ancien est signalé.
- **Trop de requêtes** suspend les nouvelles demandes pendant au moins cinq minutes. **Aucune ligne active** nécessite de vérifier l’activation ou de réessayer ultérieurement.
- **Relevé illisible** signale un format inconnu ou l’absence de tout compteur identifiable. Si le relevé est partiel, seuls les compteurs présents sont actualisés et les autres sont indiqués comme manquants.
- Dans **À propos** (bouton ⓘ), **Réinitialiser** efface après confirmation la session, les lignes, les relevés et les données web du profil de connexion. Le widget reçoit une demande de rechargement. Utiliser cette commande avant de désinstaller l’app. Elle ne modifie ni le forfait, ni les sessions de Safari, ni les identifiants enregistrés dans Mots de passe.

## Données et limites

L’app ouvre le [portail indiqué par YouPrice](https://www.youprice.fr/contact/) dans un [profil WebKit persistant](https://developer.apple.com/documentation/webkit/wkwebsitedatastore) réservé à la connexion, distinct de Safari et inaccessible au widget. WebKit peut conserver des cookies et des données du site sur cet iPhone. À l’ouverture du formulaire et à la récupération du jeton, l’app nettoie le stockage local du portail (`localStorage`) en laissant au site son marqueur de reconnaissance `publicKey`. La valeur de ce marqueur reste dans WebKit.

Les navigations restent sur `espace-client.youprice.fr`. Le filtre de ressources et la politique de sécurité n’autorisent pour le réseau que ce portail et `api.youprice.fr` en HTTPS. Les services externes, dont les outils de mesure d’audience, sont bloqués. Cela peut gêner certaines fonctions comme les CAPTCHA. Si nécessaire, effectuer une réinitialisation de mot de passe séparément sur le site officiel.

Après une connexion réussie, l’app lit uniquement le jeton du stockage web sur la route du suivi conso. Elle ne lit ni le mot de passe ni le code de validation. Elle consulte la liste des lignes actives et les compteurs d’une ligne retournée par cette liste. Si un plafond manque en France ou en itinérance, l’app recherche le produit actif correspondant à la ligne dans les commandes YouPrice. Elle consulte sa fiche une seule fois pour les trois compteurs. Les données de commande et la fiche produit ne sont pas enregistrées. Ces requêtes utilisent une session éphémère, sans cookies persistants, sans cache disque et sans redirection. Aucun serveur intermédiaire, outil analytique ou mécanisme de télémétrie n’est intégré.

Le jeton, les numéros, les derniers compteurs et les préférences occupent un seul élément du [trousseau partagé](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps). Il est non synchronisable et protégé par [AfterFirstUnlockThisDeviceOnly](https://developer.apple.com/documentation/security/ksecattraccessibleafterfirstunlockthisdeviceonly). Après redémarrage, l’iPhone doit avoir été déverrouillé au moins une fois. Le widget peut ensuite faire ses lectures en arrière-plan. WidgetKit utilise un identifiant local aléatoire, le libellé masqué et les champs d’affichage du relevé. iOS garde la configuration de chaque exemplaire, y compris le plafond facultatif saisi dans ses réglages. L’aperçu peut être visible par toute personne ayant accès à l’écran d’accueil.

L’intégration repose sur les appels observés dans le code public du portail. Il n’y a pas de garantie de stabilité de cette interface. Le serveur peut demander une nouvelle validation ou changer de format. Les volumes utilisent des multiples décimaux et les lignes prises en charge sont les mobiles français en 06 ou 07, y compris au format international.

Les trois consommations proviennent du même relevé. Les durées sont conservées en secondes. Les SMS et les appels utilisent en priorité les plafonds de leur rubrique, puis les mentions explicites des services inclus dans la zone correspondante sous **Mon forfait**. Une limite par appel ou un nombre de correspondants ne détermine pas le quota mensuel. Si le forfait est ajustable, le widget utilise le palier indiqué avant « Ajustable jusqu’à » dans le suivi. En l’absence de palier explicite, l’app ne déduit aucun plafond Internet de la grille de tarifs ajustables.

## Vérification et maintenance

Le schéma partagé inclut les tests XCTest. **⌘U** exécute les tests locaux, avec des relevés fictifs et une entrée isolée du trousseau. Deux tests réseau facultatifs ouvrent le formulaire public sans le remplir. Ils vérifient le focus, le clavier et la visibilité des deux champs et du bouton, y compris avec 240 points de hauteur. Lancer la commande suivante avec le clavier logiciel du simulateur activé pour les inclure.

```sh
xcodebuild -project YouPriceWidget.xcodeproj -scheme YouPriceWidget \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -parallel-testing-enabled NO \
  'SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEBUG PORTAL_SMOKE_TEST' test
```

Le projet Xcode est fourni. Le générateur facultatif `ruby Tools/generate_project.rb` nécessite la gem `xcodeproj` 1.27 et réécrit le projet à partir des sources. Pour conserver des réglages de signature locaux lors d’une régénération, définir `DEVELOPMENT_TEAM` et, si nécessaire, `APP_BASE_ID` dans `Config/Local.xcconfig`, ignoré par Git.

Les points à adapter en cas d’évolution du portail sont [la connexion](App/PortalLogin.swift), [les opérations de consultation](Shared/PortalClient.swift) et [le décodage des compteurs](Shared/PortalParser.swift). Les délais de mise à jour dépendent du [budget WidgetKit](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date).
