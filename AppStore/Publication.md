# Conso mobile pour YouPrice

**Fiche App Store Connect · Français (France) · Version 1.0 pour iOS**

Première publication envisagée pour iPhone, avec extension WidgetKit. Les valeurs techniques viennent du projet Xcode (`YouPriceWidget.xcodeproj/project.pbxproj`) et de la configuration de signature (`Config/Signing.xcconfig`). Les choix commerciaux sont des propositions. Les blocs de texte se copient sans leur titre.

[Textes de la fiche](#textes) · [Création](#creation) · [Version et médias](#version) · [Âge et conformité](#conformite) · [Prix et distribution](#distribution) · [App Review](#review)

## Avant de soumettre

Voir [les mentions de YouPrice et la demande de confirmation proposée](YouPrice.md). La fiche et la politique sont préparées dans le dépôt Next.js du portfolio. Utiliser les adresses ci-dessous après déploiement et vérification de leur accès public.

| À obtenir ou à confirmer | Où l’utiliser |
| --- | --- |
| Droits d’accès au service, aux relevés et d’utilisation de la marque YouPrice | Vérifier les conditions du service et réunir les autorisations couvrant le nom, l’icône, l’interface et les visuels. Joindre les preuves à App Review. La mention d’indépendance ne confère aucun droit. [Règles Apple 5.2.1 et 5.2.2](https://developer.apple.com/app-store/review/guidelines/#intellectual-property) |
| Deux pages publiques et fonctionnelles | Déployer la fiche et sa politique avec la rubrique d’assistance. Ajouter dans l’app un moyen de contact et un lien accessible vers cette politique, par exemple dans **À propos**, avant de créer le build final. [Vérifications](Confidentialite.md) · [Règles 1.5 et 5.1.1](https://developer.apple.com/app-store/review/guidelines/) |
| Éditeur, année des droits, coordonnées et statut professionnel dans l’UE | Renseigner les champs du titulaire, le copyright, le statut DSA et le contact privé pour Apple. |
| Accès de démonstration | Le build 2 propose « Essayer sans compte ». Demander à Apple son accord préalable pour utiliser cette démo à la place d’un compte de test, conformément à la [règle 2.1(a)](https://developer.apple.com/app-store/review/guidelines/#app-completeness). |
| Données traitées par le portail et l’API | Valider le [questionnaire de confidentialité](Confidentialite.md), notamment la conservation des données par YouPrice. |
| Nom disponible, identifiant, prix et territoires | Vérifier la disponibilité du titre et du SKU dans le compte développeur. Confirmer l’identifiant signé, la gratuité proposée et les pays de lancement. |

<a id="textes"></a>

## 1. Textes de la fiche

Les limites viennent des [informations générales](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information) et des [champs de la version](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information). Les compteurs incluent les espaces et les sauts de ligne internes.

### Nom de l’app · 26/30 caractères

```text
Conso mobile pour YouPrice
```

Sous réserve de droits et de disponibilité. Si le nom doit rester générique, **Mon forfait en widgets** tient en 22 caractères. Dans ce cas, revoir aussi le sous-titre, le nom installé, les mentions de marque dans l’interface et les visuels. Le changement de titre seul ne règle pas l’autorisation d’accès au service.

### Sous-titre · 29/30 caractères

```text
Widgets Internet, appels, SMS
```

### Texte promotionnel · 129/170 caractères · facultatif

```text
Combien de Go vous reste-t-il ? Gardez la réponse sur l’écran verrouillé ou affichez Internet, SMS et appels dans un seul widget.
```

### Description · 1 927/4 000 caractères

```text
Suivez votre forfait YouPrice sur l’écran d’accueil ou l’écran verrouillé de votre iPhone. Choisissez la ligne qui vous intéresse et retrouvez vos consommations sans ouvrir l’espace client à chaque consultation.

Cette application indépendante, sans affiliation avec YouPrice, s’adresse aux clients de l’opérateur qui disposent d’un compte et d’une ligne mobile française active.

VOTRE FORFAIT EN UN COUP D’ŒIL

Affichez le volume Internet, le nombre de SMS envoyés ou la durée des appels. Avec « Tous les compteurs », retrouvez les trois consommations dans un seul widget. Le symbole ∞ indique un usage illimité. Un tiret signale une donnée que l’opérateur ne précise pas.

CONSOMMÉ OU RESTANT

Pour un seul compteur, choisissez ce que la jauge doit indiquer. Sur un forfait de 100 Go, vous pouvez par exemple afficher 32,4 Go utilisés ou 67,6 Go restants. Si le plafond est inconnu ou illimité, le widget affiche la consommation.

UNE VUE POUR CHAQUE LIGNE

Suivez plusieurs lignes du même compte avec des widgets distincts. En voyage, gardez un œil sur l’enveloppe commune à l’Union européenne et aux DOM, tout en conservant votre vue France.

QUATRE FORMATS À ESSAYER

Comparez le petit widget et le format moyen dans l’app. Touchez « Verrouillé » pour découvrir les formats rond et rectangulaire. Ajoutez ensuite vos widgets directement sur l’écran de votre choix. Le numéro est masqué sur l’écran d’accueil et absent de l’écran verrouillé.

DES RELEVÉS DATÉS

Touchez un widget pour ouvrir le suivi correspondant. L’actualisation automatique dépend d’iOS et les usages peuvent apparaître avec un décalage. L’espace client YouPrice fait référence.

La connexion se fait sur le portail YouPrice. L’opérateur peut demander une nouvelle identification ou un code par e-mail. L’app ne conserve aucune copie de votre mot de passe. Vous pouvez effacer la session et les relevés locaux dans « À propos », puis « Réinitialiser ».
```

### Mots-clés · 93/100 octets UTF-8

```text
forfait,suivi,consommation,données,compteur,itinérance,ligne,quota,solde,roaming,france,dom
```

<a id="creation"></a>

## 2. Créer la fiche

Dans **Apps → + → Nouvelle app**, utiliser les [champs de création](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app). Le titulaire du compte doit avoir accepté les contrats à jour.

| Champ | Valeur |
| --- | --- |
| Plateforme | **iOS**. Une seule fiche pour les iPhone, Duo compris. |
| Nom | **Conso mobile pour YouPrice**, sous les réserves ci-dessus. |
| Langue principale | **Français (France)**, localisation `fr-FR`. |
| Identifiant de lot | `pro.mondon.YouPriceWidget`. Sélectionner l’identifiant explicite enregistré dans le compte Apple, identique à celui de l’archive. Il se fige au premier chargement d’un build. |
| SKU ou UGS | Proposition interne `CONSO-MOBILE-IOS-001`. Doit être unique dans ce compte. Définitif dès la création. |
| Accès utilisateur | Accès complet si le compte est individuel. En équipe, limiter aux membres chargés de l’app si nécessaire. |
| Nom du développeur | Identité du compte. Si Apple demande le nom commercial de l’organisation, utiliser celui que l’éditeur est autorisé à afficher. |
| Identifiant Apple | Généré automatiquement. |

### Général → Informations sur l’app

| Champ | Valeur proposée |
| --- | --- |
| Nom et sous-titre | Reprendre les deux premiers blocs de la fiche. Le nom installé (`Config/App-Info.plist`) actuel est **YouPrice Conso**. Harmoniser le nom du produit sur l’App Store et sur l’appareil avant soumission. |
| Catégorie principale | **Utilitaires**. |
| Catégorie secondaire | Laisser vide. Aucune sous-catégorie applicable. |
| Droits relatifs au contenu | L’app affiche du contenu d’un service tiers. Choisir la réponse affirmative attestant des autorisations **uniquement après vérification**. |
| Contrat de licence | Contrat standard Apple, sauf licence personnalisée validée pour les territoires choisis. |
| Étiquettes de l’app | Si proposées, ne retenir que les suggestions pertinentes. Apple les génère à partir des métadonnées. [Gestion des étiquettes](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-tags) |

<a id="version"></a>

## 3. Version iOS 1.0 et médias

| Champ | Valeur ou action |
| --- | --- |
| Localisation | Français (France). Copier le texte promotionnel, la description et les mots-clés dans les champs séparés. |
| URL d’assistance | **Obligatoire.** `https://mondon.pro/projet/youprice-conso-ios/politique-de-confidentialite#assistance` · Vérifier que la rubrique de contact est accessible sans compte. |
| URL marketing | Facultative. `https://mondon.pro/projet/youprice-conso-ios` |
| Version | `1.0` dans le projet. |
| Copyright | `AAAA Nom complet du titulaire`. Remplacer les deux éléments par l’année d’acquisition des droits et le titulaire réel. Apple ajoute le symbole ©. |
| Nouveautés de cette version | Champ absent pour une première version. À partir de la première mise à jour, décrire les changements en 4 000 caractères maximum. |
| Build | Sélectionner la version iOS `1.0 (2)` après traitement par Apple. |
| Extension et icône | Vérifier que l’archive intègre `pro.mondon.YouPriceWidget.ConsoWidget` et l’icône **YouPrice**. Le widget n’a pas de fiche séparée. |
| App Clip, iMessage, Game Center, routage cartographique, achats intégrés et abonnements | Sans objet pour cette version. Laisser vides les URL de notification serveur et secrets d’achats éventuels. |

### Captures et aperçus

Voir le [guide du kit](README.md) pour les fichiers et l’ordre de dépôt. Pour chaque format, charger entre 1 et 10 captures opaques en PNG ou JPEG. Vérifier que les vues correspondent au build soumis et ne montrent que des données fictives. [Formats Apple des captures](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)

| Emplacement | Action |
| --- | --- |
| iPhone avec Dynamic Island, écran moyen | **Requis.** Charger la série moyenne, en 1 206 × 2 622 ou 1 179 × 2 556 px en portrait. |
| iPhone avec Dynamic Island, grand écran | Ajouter la série grand écran correspondante. |
| iPhone Duo | Charger les séries extérieure (1 398 × 2 034 px) et intérieure (2 853 × 2 007 px en paysage) dans leurs emplacements respectifs. Apple annonce ces captures obligatoires à partir d’avril 2027 pour les apps compilées avec le SDK iOS 27.1 ou ultérieur. |
| iPad 13 pouces | **Réserver pour une version universelle.** Le projet actuel cible l’iPhone (`TARGETED_DEVICE_FAMILY = 1`). Lorsque l’app prendra en charge l’iPad nativement, vérifier les visuels avec ce build et fournir au moins une capture 13 pouces. |

**Aperçu vidéo facultatif.** Jusqu’à trois vidéos par taille et par langue, de 15 à 30 secondes chacune. Pour l’iPhone Duo, Apple accepte le même format vidéo que pour les autres iPhone récents, 886 × 1 920 px ou l’inverse. Vérifier l’image d’affiche après traitement et choisir un passage où les compteurs se lisent sans le son. [Formats Apple des aperçus](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications)

<a id="conformite"></a>

## 4. Classification d’âge et conformité

### Questionnaire de classification

Réponses proposées pour le suivi de consommation décrit dans le mode d’emploi (`README.md`). Vérifier que le portail intégré ne donne accès à aucune fonctionnalité supplémentaire concernée. Apple calcule la classification par région. Un résultat **4+** paraît plausible pour le contenu actuel. [Questionnaire](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating) et [définitions des critères](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions)

| Rubrique | Réponses proposées |
| --- | --- |
| Contrôles dans l’app | Contrôle parental et vérification de l’âge **non**. |
| Capacités | Accès web illimité, contenu généré par les utilisateurs, réseaux sociaux, messagerie ou chat, partage de position et publicité **non**. L’accès web est limité au service YouPrice. Le compteur SMS affiche un nombre et ne permet pas de converser. |
| Thèmes adultes | Langage grossier ou humour vulgaire, peur ou horreur, alcool, tabac ou drogues **aucun**. Rencontres et relations **non**. |
| Santé | Informations médicales ou thérapeutiques **aucune**. Sujets santé et bien-être **non**. |
| Sexualité et nudité | Thèmes suggestifs, contenu sexuel ou nudité, contenu explicite **aucun**. |
| Violence | Violence animée ou fantastique, réaliste, prolongée ou sadique, armes **aucune occurrence**. |
| Activités liées au hasard | Jeux d’argent et coffres à butin **non**. Jeux d’argent simulés et concours **aucun**. |
| Catégories et dérogation | **Non applicable**. Ne pas inscrire dans la catégorie Enfants. Vérifier toute restriction d’âge contractuelle et relever la classification si nécessaire. URL de précisions sur l’âge facultative si proposée. |

### Confidentialité et accessibilité

| Champ | Action |
| --- | --- |
| URL de la politique de confidentialité | **Obligatoire.** `https://mondon.pro/projet/youprice-conso-ios/politique-de-confidentialite` |
| URL des choix de confidentialité | Facultative. `https://mondon.pro/projet/youprice-conso-ios/politique-de-confidentialite#effacement` |
| Collecte, types de données, finalités, données liées, suivi | L’app conserve localement des relevés mais communique avec le service tiers. Examiner les pratiques du portail et de l’API avant de conclure à l’absence de collecte. Compléter puis publier les réponses détaillées selon [Confidentialite.md](Confidentialite.md) et les [instructions Apple](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy). |
| Accessibilité de l’app | Préparer la réponse iPhone. Tester jusqu’au bout la connexion WebKit, les choix de ligne et de zone, les widgets et l’actualisation. Déclarer uniquement les fonctions validées, parmi VoiceOver, Contrôle vocal, texte agrandi, interface sombre, contraste suffisant, différenciation sans couleur, réduction des animations, sous-titres et audiodescription. Laisser l’URL d’accessibilité vide sans page dédiée. [Critères Apple](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels) |

### Autres déclarations

- **Chiffrement.** Le code examiné s’appuie sur HTTPS, WebKit et le stockage sécurisé d’Apple. Si le build final se limite au chiffrement fourni par le système, choisir l’option correspondante ou « Aucun des algorithmes ci-dessus » si la question ne vise que les algorithmes hors système. Apple ne demande alors aucune pièce pour ce cas. Vérifier dans le build si l’état « Conformité manquante » apparaît. [Tableau Apple sur le chiffrement](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption)
- **DSA.** Le titulaire détermine et déclare son statut dans la section commerciale puis confirme le choix pour l’app. Pour un professionnel, préparer les justificatifs et les coordonnées publiques dans l’UE, dont l’adresse, le téléphone et l’e-mail. URL des étiquetages et marquages facultative si pertinente. [Déclaration de statut](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements)
- **Biens et services numériques.** Si le questionnaire apparaît, réponse proposée **non** si l’app sert uniquement à consulter le relevé d’un forfait téléphonique utilisé hors de l’app, sans contenu numérique payant ni offre d’achat. Vérifier aussi les pages du portail accessibles dans l’app. Les réponses UE engagent pour douze mois. [Questionnaire Apple](https://developer.apple.com/help/app-store-connect/manage-app-information/complete-the-digital-goods-and-services-questionnaire)
- **Déclarations sectorielles ou locales.** Aucun usage médical identifié. Pour un lancement limité à la France, les rubriques régionales concernant la Chine continentale, la Corée du Sud et le Vietnam ne s’appliquent pas. Réexaminer si la distribution change. [Champs conditionnels](https://developer.apple.com/help/app-store-connect/reference/app-information/required-localizable-and-editable-properties)

<a id="distribution"></a>

## 5. Tarifs, disponibilité et sortie

| Champ | Réglage proposé à confirmer |
| --- | --- |
| Prix et pays de base | **Gratuit**. France (EUR) si un pays de base est demandé. Aucune date de modification programmée. En cas de tarif payant, finaliser aussi contrat, fiscalité et coordonnées bancaires. |
| Catégorie fiscale | Logiciels de l’App Store, sous réserve de validation par le titulaire. |
| Pays et régions | France au lancement. Vérifier séparément les boutiques desservies pour les DOM. La zone « UE et DOM » du compteur ne définit pas la distribution de l’app. |
| Mode de distribution | Public sur l’App Store. Entreprises et établissements scolaires aux conditions standard, sans remise particulière. |
| Précommande, date de fin, dernière version compatible | Aucune précommande. Laisser les versions compatibles aux réglages par défaut. |
| Mac avec puce Apple et Apple Vision Pro | Vérifier les deux options. Désactiver la disponibilité sur ces plateformes si proposées jusqu’à validation de l’interface et du parcours de connexion. |
| Sortie de la version | **Manuelle après approbation** pour contrôler la date de lancement. Aucune date automatique. La diffusion progressive et la réinitialisation de la note concernent les mises à jour. |

Voir les [tarifs et modes de distribution](https://developer.apple.com/help/app-store-connect/reference/pricing-and-availability/app-pricing-and-availability), les [catégories fiscales](https://developer.apple.com/help/app-store-connect/manage-app-information/set-a-tax-category), la disponibilité [sur Mac](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-of-iphone-and-ipad-apps-on-macs-with-apple-silicon) et [sur Apple Vision Pro](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-of-iphone-and-ipad-apps-on-apple-vision-pro).

<a id="review"></a>

## 6. Informations privées pour App Review

| Champ | À fournir directement dans App Store Connect |
| --- | --- |
| Connexion requise | Les relevés réels nécessitent un compte opérateur. L’accès à la démo se fait sans connexion. Demander préalablement à Apple d’accepter cette modalité puis suivre ses instructions pour la case de connexion. |
| Identifiants | Aucun identifiant personnel. Ne pas saisir de mot de passe fictif. |
| Contact | Prénom, nom, e-mail consulté régulièrement et téléphone joignable au format international avec indicatif. |
| Pièce jointe | Documents d’autorisation de l’opérateur et de la marque. Au besoin, ajouter un guide de test avec des données fictives. |
| Notes | Utiliser le parcours ci-dessous après accord de l’équipe de validation. |

### Demande préalable à Apple

L’application permet à un abonné de consulter ses consommations mobiles. Je ne dispose pas de compte de test chez cet opérateur. Transmettre mon compte personnel exposerait mes données d’abonné et nécessiterait de partager les codes de connexion reçus par e-mail. Pourriez-vous confirmer que l’équipe de validation peut utiliser le mode démonstration intégré du build 1.0 (2), accessible depuis « Essayer sans compte », conformément à la règle 2.1(a) ? Il permet de tester les compteurs, les actualisations simulées et les widgets sans avoir accès à un compte personnel.

### Notes de revue · Build 2

```text
Conso mobile pour YouPrice est une application indépendante en français. Elle ne crée pas de compte et ne vend aucun forfait. Seul le suivi d’une ligne réelle nécessite une connexion sur le portail de l’opérateur.

Pour tester sans compte ni code de validation sur le build 1.0 (2) :

1. Depuis l’accueil, toucher « Essayer sans compte ». Si une démonstration est déjà en cours, continuer à l’étape 2.
2. Choisir Internet, SMS, Appels ou Tous. Toucher « Ligne par défaut » pour passer de Démo 1 à Démo 2 et « Zone » pour comparer « France » et « UE et DOM ».
3. Toucher « Actualiser ». Les deux lignes et leurs relevés sont fictifs. L’actualisation simule une nouvelle consommation sur l’appareil, sans connexion au portail.
4. Laisser la démo active. Sur l’écran d’accueil, ajouter le widget YouPrice Conso en taille petite ou moyenne. Dans « Modifier le widget », sélectionner une ligne, une zone, un compteur et une jauge. Essayer par exemple Internet puis Restant.
5. Sur l’écran verrouillé, ajouter le widget rond ou rectangulaire. Toucher un widget installé pour retrouver le compteur dans l’application. iOS pilote le délai de mise à jour des widgets.
6. Toucher « Quitter » dans l’application pour effacer les lignes fictives. Pour réutiliser un widget réglé sur une ligne de démo précise, sélectionner « Ligne de l’app » dans ses réglages.

Le bouton « Se connecter à YouPrice » est réservé aux abonnés. Il ouvre espace-client.youprice.fr dans WebKit. En utilisation réelle, les relevés viennent directement de api.youprice.fr.
```

### Contrôle final

- [ ] Confirmer les droits, le statut du vendeur, la diffusion et les coordonnées. Vérifier tous les liens publics depuis un appareil sans session.
- [ ] Valider le build signé sur appareil, avec une installation neuve et le parcours de démonstration complet. Vérifier les deux tailles d’accueil, les deux formats verrouillés et le retour depuis un widget.
- [ ] Publier les réponses de confidentialité. Vérifier la langue, les visuels, le build sélectionné et les éventuelles alertes de conformité.
- [ ] Enregistrer la version, choisir **Ajouter pour vérification**, contrôler le brouillon puis **Soumettre pour vérification**. Après acceptation, déclencher la sortie si le mode manuel a été retenu. [Procédure de soumission Apple](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-app)
