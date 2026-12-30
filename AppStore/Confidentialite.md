# Confidentialité et assistance · France

**Document de préparation à la publication.** La version destinée au public se trouve dans le portfolio Next.js, dans `pages/projet/youprice-conso-ios/politique-de-confidentialite.js`. Les sections 2 et 3 restent des modèles de travail. Ne pas les publier telles quelles.

La fiche utilise le titre « Conso mobile pour YouPrice » et la page de confidentialité mentionne aussi le nom installé « YouPrice Conso ». La rubrique « Assistance et contact » propose une aide et l’adresse du portfolio. Vérifier avant publication que les demandes par courriel suivent bien la même durée de conservation que les demandes du formulaire du site, que le contact est opérationnel et que les coordonnées sont à jour. Voir aussi la [note sur les mentions de YouPrice](YouPrice.md).

## 1. Fiche interne pour App Store Connect

### Liens et validations avant envoi

Adresses prévues après déploiement du portfolio. Les vérifier en navigation privée avant de les saisir dans App Store Connect.

| Champ | Valeur à fournir |
|---|---|
| URL de la politique de confidentialité | `https://mondon.pro/projet/youprice-conso-ios/politique-de-confidentialite` |
| URL d’assistance | `https://mondon.pro/projet/youprice-conso-ios/politique-de-confidentialite#assistance` |
| URL des choix de confidentialité | `https://mondon.pro/projet/youprice-conso-ios/politique-de-confidentialite#effacement` (facultative) |

- [ ] Ajouter dans « À propos », accessible avant la connexion, un lien vers la politique complète et un moyen de contacter l’éditeur. L’écran actuel décrit les données et propose de les effacer. Les liens restent à intégrer. Tester les deux depuis la version distribuée. Voir les [règles Apple, sections 1.5 et 5.1.1](https://developer.apple.com/app-store/review/guidelines/).
- [ ] Documenter l’autorisation d’utiliser le service, ses contenus et la marque, y compris pour les widgets et la fiche. Une mention d’indépendance ne suffit pas à établir ces droits. Vérifier les [sections 5.2.1 et 5.2.2](https://developer.apple.com/app-store/review/guidelines/#intellectual-property).
- [ ] Confirmer auprès de YouPrice les données reçues depuis le formulaire intégré et les appels de l’app et du widget, les journaux, les durées, les destinataires, les éventuels transferts et les finalités. Revoir aussi le fonctionnement des cookies et du marqueur de reconnaissance. La [charte de YouPrice](https://www.youprice.fr/charte-ethique-protection-donnees/) décrit les traitements généraux de l’opérateur sans répondre à toutes ces questions sur le portail.
- [ ] Valider les mentions légales et les bases de traitement par finalité, le niveau de protection des destinataires, les modalités de consentement et de retrait applicables. Tenir compte de l’hébergeur et de la messagerie d’assistance. Voir les [conseils de la CNIL sur l’information des personnes](https://www.cnil.fr/fr/conformite-rgpd-information-des-personnes-et-transparence).
- [ ] L’app utilise un compte YouPrice existant. Vérifier que le site intégré ne permet pas de créer un compte. Si cette possibilité existe, traiter aussi la suppression du compte conformément à la [règle 5.1.1(v)](https://developer.apple.com/app-store/review/guidelines/#privacy). La commande « Réinitialiser » efface les données locales uniquement.

### Questionnaire « Confidentialité de l’app »

**Collecte de données — décision en attente.** Le code examiné ne fait apparaître ni serveur de l’éditeur, ni SDK publicitaire ou analytique. Le formulaire de connexion reste un site intégré et limité à YouPrice. [Apple inclut le trafic de ces fenêtres web dans l’analyse](https://developer.apple.com/app-store/app-privacy-details/). La seule absence de serveur de l’éditeur ne justifie donc pas de cocher « Aucune donnée collectée ».

1. Pour chaque donnée envoyée hors de l’appareil, établir si l’éditeur ou un tiers concerné peut y accéder au-delà du temps nécessaire pour répondre en temps réel. Inclure les journaux techniques et les parcours du site effectivement accessibles.
2. Si une telle conservation existe, répondre **Oui** et déclarer les types concernés. Les données nécessaires à la connexion régulière ne remplissent pas les critères d’une collecte occasionnelle et facultative.
3. Répondre **Non** seulement si l’absence de collecte au sens d’Apple est établie sur tous les parcours. Les données traitées exclusivement sur l’appareil et les transmissions immédiatement écartées après réponse ne suffisent pas à constituer une collecte.

| Type à examiner | Condition de déclaration | Réponse si la collecte décrite est confirmée |
|---|---|---|
| Coordonnées · Adresse e-mail | L’identifiant saisi dans le portail est conservé à partir de cette connexion, par exemple dans un journal. | Fonctionnalité de l’app · liée au compte |
| Coordonnées · Numéro de téléphone | Le numéro complet est transmis pour le relevé, dans l’URL et le corps de la requête HTTPS. Vérifier les journaux de requêtes. | Fonctionnalité de l’app · lié au compte |
| Identifiants · Identifiant utilisateur | Un identifiant de compte ou de session permettant de retrouver le client est conservé côté serveur. Un jeton uniquement vérifié puis écarté ne suffit pas. | Fonctionnalité de l’app · lié au compte |
| Identifiants · Identifiant de l’appareil | Un identifiant issu du portail sert à reconnaître durablement cet appareil et est conservé hors de celui-ci. Le seul stockage local d’un marqueur ne suffit pas. | Fonctionnalité de l’app · lié si l’appareil ou le compte reste identifiable |
| Données d’utilisation, diagnostics ou autres données | Les journaux du portail conservent une activité, des erreurs ou des données réseau. Classer notamment l’adresse IP suivant son usage réel. | Choisir le type, les finalités et le lien à l’identité d’après les journaux confirmés. Ajouter « Analyse » si les données servent à mesurer les usages. |

**Suivi publicitaire.** La réponse recommandée est **« Non » pour chaque type**, sous réserve de confirmer également les pratiques du portail. Aucun rapprochement publicitaire entre services ni partage avec un courtier en données n’apparaît dans les sources examinées. Si cette vérification change, réévaluer les réponses et le besoin d’autorisation avant tout suivi. La reconnaissance de l’appareil à des fins d’authentification est distincte du suivi publicitaire. Voir les [définitions d’Apple](https://developer.apple.com/app-store/app-privacy-details/#tracking).

**Catégories à distinguer.** Le nombre de SMS et la durée cumulée des appels ne donnent pas accès au texte des messages ou au répertoire. La zone « UE et DOM » provient du forfait, sans géolocalisation de l’appareil. La simple lecture d’une commande existante pour déterminer le plafond ne constitue pas à elle seule une collecte d’historique d’achats depuis l’app. Revoir ces réponses si des données supplémentaires sont transmises et conservées. La page d’assistance proposée repose sur un contact extérieur à l’app. Réexaminer « Assistance client » si un formulaire est intégré ultérieurement.

### Contrôle de l’archive

Aucun fichier `PrivacyInfo.xcprivacy` n’a été trouvé dans les sources de l’app ou de son extension lors de cet examen. Vérifier le rapport de confidentialité de l’archive de distribution dans Xcode, y compris l’extension et les dépendances éventuelles. Pour chaque cible concernée, déclarer les données collectées et les usages d’API exigeant une justification, avec les motifs qui correspondent réellement au code. Vérifier la concordance avec le questionnaire. Voir le [guide des manifestes Apple](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files) et la [note sur la déclaration des collectes](https://developer.apple.com/documentation/technotes/tn3184-adding-data-collection-details-to-your-privacy-manifest).

Les constats s’appuient sur la connexion WebKit (`App/PortalLogin.swift`), les appels à YouPrice (`Shared/PortalClient.swift`), le stockage protégé (`Shared/KeychainVault.swift`), les préférences et relevés (`Shared/UsageState.swift`), les actualisations (`Shared/UsageStore.swift`), la réinitialisation (`App/YouPriceWidgetApp.swift`) et l’extension WidgetKit (`Widget/ConsoWidget.swift`). Ils ne permettent pas d’observer les traitements internes des serveurs de YouPrice.

---

## 2. Politique de confidentialité de Conso mobile pour YouPrice

Mise à jour le [[DATE DE PUBLICATION]]

[[NOM ET COORDONNÉES DE L’ÉDITEUR]] édite cette application indépendante, sans affiliation avec YouPrice. Pour toute question sur vos données, écrivez à [[CONTACT CONFIDENTIALITÉ ET DÉLÉGUÉ SI APPLICABLE]].

### Quand vous ouvrez l’application

« Essayer sans compte » permet de tester l’application et les widgets sans vous connecter. Deux lignes fictives et leurs relevés sont stockés sur l’appareil, sans requête à YouPrice. « Quitter » supprime ces données. iOS garde la configuration des widgets installés. Pour afficher vos consommations, vous devez utiliser votre compte YouPrice et disposer d’une ligne active. Vous pouvez choisir les lignes et les zones à afficher.

### Connexion et relevés

Vous vous identifiez auprès de YouPrice dans une fenêtre web intégrée. Le portail reçoit les informations que vous saisissez. Le code de l’application ne lit ni votre mot de passe ni votre code de confirmation. Le site peut conserver des cookies et des données de reconnaissance dans un espace propre à l’application, distinct de Safari.

Après connexion, l’application récupère un jeton de session. L’application et son extension l’utilisent pour demander directement à YouPrice vos lignes actives et les relevés de la ligne choisie. Le numéro complet est transmis à YouPrice pour cette consultation. Les échanges passent par HTTPS. Les widgets peuvent effectuer ces demandes en arrière-plan pendant la validité de la session.

Les relevés comprennent les volumes Internet, le nombre de SMS, la durée cumulée des appels, les zones et les plafonds disponibles. Si un plafond manque, l’application peut consulter les commandes et la fiche du forfait auprès de YouPrice. Elle ne conserve pas ces documents. Elle n’accède ni au contenu de vos messages, ni à votre journal d’appels, ni à votre position géographique.

### Stockage et affichage

Le jeton, les numéros, les derniers relevés datés et les préférences des lignes sont conservés dans le stockage sécurisé de l’appareil, partagé avec l’extension et sans synchronisation iCloud de cet enregistrement. L’application retire le jeton lorsqu’elle détecte son expiration. Les derniers relevés peuvent rester visibles après expiration, jusqu’à leur remplacement ou leur effacement. Les données de reconnaissance du portail peuvent subsister entre deux connexions.

Le sélecteur de ligne de l’application peut afficher votre numéro complet. Sur l’écran d’accueil, le widget affiche un numéro partiellement masqué ou un libellé de ligne. Sur l’écran verrouillé, il n’affiche aucun numéro. Selon vos réglages, d’autres personnes peuvent voir vos consommations à l’écran. Vous pouvez retirer les widgets à tout moment. Le système gère les réglages de chaque widget, dont le plafond facultatif saisi manuellement.

### Destinataires et finalités

Les requêtes de connexion et de consultation vont directement à YouPrice. L’éditeur ne reçoit aucune copie de vos relevés sur un serveur intermédiaire. L’application n’intègre ni publicité ni outil de mesure d’audience. Vous pouvez consulter la [charte de protection des données de YouPrice](https://www.youprice.fr/charte-ethique-protection-donnees/) pour connaître les pratiques de votre opérateur.

[[PRÉCISER LES BASES LÉGALES POUR LA CONNEXION, LA RECONNAISSANCE DE L’APPAREIL, LES RELEVÉS ET L’ASSISTANCE. PRÉCISER LES DURÉES OU CRITÈRES CÔTÉ SERVEUR, LES DESTINATAIRES, LES GARANTIES DE PROTECTION ÉQUIVALENTE VÉRIFIÉES ET LES ÉVENTUELS TRANSFERTS HORS EEE.]]

Si vous contactez l’assistance, l’éditeur utilise votre adresse de réponse et les informations que vous fournissez pour traiter votre demande. [[INDIQUER LES PRESTATAIRES, LA DURÉE DE CONSERVATION DES ÉCHANGES ET LES DONNÉES TRAITÉES PAR LE SITE D’ASSISTANCE.]] Ne communiquez aucun mot de passe, code, jeton de session ou numéro complet.

### Vos choix et vos droits

Pour interrompre les consultations et effacer la session, les lignes, les relevés et les données web de connexion, ouvrez **ⓘ → À propos → Réinitialiser** et confirmez. Faites-le avant de désinstaller l’application. Retirez aussi les widgets pour supprimer leur configuration et éviter qu’un ancien aperçu reste visible pendant le rechargement. Cette opération ne supprime ni votre compte YouPrice, ni votre forfait, ni les mots de passe enregistrés par votre gestionnaire.

Vous pouvez écrire à [[CONTACT CONFIDENTIALITÉ]] pour demander l’accès à vos données, leur rectification, leur effacement ou la limitation de leur traitement. Selon les conditions applicables, vous pouvez aussi vous opposer au traitement, demander la portabilité de vos données ou retirer votre consentement à tout moment. Vous pouvez saisir la [CNIL](https://www.cnil.fr/). Pour les données de votre contrat et les relevés établis par l’opérateur, [contactez directement YouPrice](https://www.youprice.fr/contact/).

---

## 3. Assistance de Conso mobile pour YouPrice

**Besoin d’aide avec l’application ou les widgets ?** Contactez [[NOM DE L’ÉDITEUR]] à [[ADRESSE D’ASSISTANCE OU LIEN VERS LE FORMULAIRE]]. Indiquez la version du système, le modèle de l’appareil, le format du widget et le message affiché. Ne transmettez aucun mot de passe, code de confirmation, numéro de ligne, jeton de session ou capture de votre espace client.

Cette application indépendante permet de consulter des relevés. Pour la facturation, la correction d’un compteur, l’activation ou la modification d’un forfait, [adressez-vous à YouPrice](https://www.youprice.fr/contact/).

### Comment afficher mes relevés ?

Ouvrez l’application, choisissez **Se connecter à YouPrice** et suivez les indications du portail. Sélectionnez votre ligne si plusieurs sont proposées. Si le remplissage automatique n’apparaît pas, touchez le champ d’adresse mail, puis la clé du clavier et recherchez YouPrice dans votre gestionnaire de mots de passe. L’opérateur peut demander un code même sur un appareil déjà reconnu.

### Comment configurer mes widgets ?

Sur l’écran d’accueil, maintenez le doigt sur une zone vide et ouvrez la galerie de widgets. Recherchez **YouPrice Conso** et choisissez le petit format ou le moyen. Maintenez ensuite le doigt sur le widget et choisissez **Modifier le widget**.

Sur l’écran verrouillé, maintenez le doigt sur le fond, touchez **Personnaliser**, choisissez l’écran verrouillé puis la zone des widgets. Ajoutez le rond ou le rectangle. Touchez-le pour le configurer. L’aperçu dans l’application permet de comparer les formats sans modifier vos widgets installés.

### Pourquoi les chiffres semblent-ils anciens ou incomplets ?

Vérifiez la ligne, la zone et la date du relevé. Touchez **Actualiser** dans l’application. Si la session a expiré, reconnectez-vous. Le système décide quand actualiser les widgets et YouPrice peut comptabiliser les usages avec un décalage. Un tiret indique une valeur indisponible. Le symbole ∞ indique un service illimité. En France, si le plafond Internet manque, vous pouvez le renseigner dans **Forfait (Go)** sur le widget concerné.

### Comment effacer les données ?

Ouvrez **ⓘ → À propos → Réinitialiser**, puis confirmez. Retirez les widgets que vous ne souhaitez plus afficher. Pour en savoir plus, consultez [[LIEN PUBLIC VERS LA POLITIQUE DE CONFIDENTIALITÉ]].
