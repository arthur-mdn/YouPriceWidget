# Conso mobile pour YouPrice · Kit App Store

**Version 1.0 · Français (France)**

Ouvrir [la galerie locale](index.html) dans Safari après extraction du ZIP. Conserver les dossiers à côté du fichier HTML. Le sélecteur permet de changer de format et de comparer les captures avec ou sans habillage. Un clic sur une image l’agrandit. Les flèches permettent ensuite de passer d’une image à l’autre. Les vidéos et les textes à copier sont accessibles sans connexion.

- [Publication.md](Publication.md) rassemble les textes, les champs d’App Store Connect, les choix à confirmer et les notes destinées à l’équipe de validation.
- [Confidentialite.md](Confidentialite.md) détaille les réponses à vérifier et les adresses prévues sur le portfolio pour la confidentialité et l’assistance.
- [YouPrice.md](YouPrice.md) rassemble les passages utiles du site de l’opérateur et une demande de confirmation à lui adresser avant la publication.

![Aperçu de la série iPhone](Planches/iphone.jpg)

## Quels fichiers charger ?

Chaque dossier de captures contient cinq PNG sRGB opaques. Déposer les fichiers numérotés de 01 à 05 dans l’ordre proposé. Les planches JPG, les sources et la galerie servent à la préparation de la fiche.

| Format | Dimensions en pixels | Sélection pour la fiche | Vue d’ensemble |
| --- | --- | --- | --- |
| iPhone avec Dynamic Island, écran moyen | 1 206 × 2 622 | [5 captures](Medias/iPhone-Moyen/) | [Planche](Planches/iphone.jpg) |
| iPhone avec Dynamic Island, grand écran | 1 320 × 2 868 | [5 captures](Medias/iPhone-Grand/) | [Planche](Planches/max.jpg) |
| iPhone Duo, écran extérieur | 1 398 × 2 034 | [5 captures](Medias/Duo-Exterieur/) | [Planche](Planches/duo.jpg) |
| iPhone Duo, écran intérieur en paysage | 2 853 × 2 007 | [5 captures](Medias/Duo-Interieur/) | [Planche](Planches/open.jpg) |
| iPad 13 pouces, version de test | 2 064 × 2 752 | [5 captures à valider](iPad-A-valider/Captures/) | [Planche](Planches/pad.jpg) |

**La cible distribuée est uniquement iPhone.** Le dossier iPad provient d’une copie temporaire compilée avec la famille iPad activée pour le tournage. Conserver ce lot à part jusqu’à la prise en charge native de l’iPad et à la vérification des fonctionnalités et de l’interface sur le build à distribuer. Les textes de la fiche actuelle sont destinés à l’iPhone.

Les deux premiers visuels montrent la jauge Internet et les trois compteurs. Les suivants comparent la consommation et le solde, présentent les deux formats de l’écran verrouillé, puis le suivi en voyage. Pour une présentation plus sobre, les [rendus iPhone et Duo](Originaux/) et [rendus iPad](iPad-A-valider/Originaux/) montrent l’interface seule, en clair et en sombre. Ils constituent une sélection alternative de cinq écrans par format.

Les captures reprennent les vues SwiftUI de l’app et de son extension avec des relevés fictifs et des numéros masqués, sans barre d’état système. Le décor des visuels de publication met en valeur les widgets. Les vues des widgets sont isolées ou agrandies. Vérifier la concordance avec le build final, surtout si le nom ou l’identité visuelle change. Consulter les [dimensions Apple](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/) et les [règles de présentation](https://developer.apple.com/app-store/review/guidelines/#accurate-metadata).

## Vidéos facultatives

| Séquence | Vidéo MP4 | Image à 5 s |
| --- | --- | --- |
| iPhone | [886 × 1 920](Medias/Videos/iPhone.mp4) | [Trois compteurs](Planches/phone-video.jpg) |
| iPhone Duo, tourné sur l’écran extérieur | [886 × 1 920](Medias/Videos/iPhone-Duo.mp4) | [Trois compteurs](Planches/duo-video.jpg) |
| iPad 13 pouces, version de test | [1 200 × 1 600](iPad-A-valider/iPad.mp4) | [Trois compteurs](Planches/pad-video.jpg) |

Chaque séquence dure **20 secondes**. Les images ont été enregistrées dans la fenêtre de l’app sur simulateur iOS ou iPadOS 27.3 pendant un parcours de test automatisé, puis montées avec des légendes en français. Aucune connexion au compte client. Chaque vidéo passe du compteur Internet aux appels, aux trois compteurs, au format compact, à l’écran verrouillé puis à la sélection de la zone. La piste stéréo est silencieuse. L’image d’affiche proposée à 5 secondes se règle dans App Store Connect après traitement.

Encodage H.264 High 4.0, progressif, 30 images/s, environ 11 Mbit/s, piste AAC-LC stéréo 48 kHz à 256 kbit/s. Apple utilise les dimensions vidéo standard de l’iPhone pour le Duo, malgré la différence de proportions des captures. Les [spécifications vidéo Apple](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications/) précisent le traitement des aperçus dont les proportions diffèrent de celles des captures.

## Démonstration du build 2

[Accueil](Demo/Accueil.png) · [Démonstration](Demo/Suivi.png) · [Écran compact](Demo/Compact.png) · [Écran verrouillé](Demo/Verrouillage.png)

Ces rendus de test servent à repérer les commandes et les données fictives. Pour les captures publiques, utiliser les fichiers de la section médias.

## Avant la soumission

1. Confirmer le nom, les droits d’utilisation du service et de la marque, le vendeur, les pays et le prix.
2. Finaliser les pages publiques et les réponses de confidentialité. Ajouter dans l’app un lien vers la politique et un moyen de contact.
3. Demander à Apple son accord préalable pour utiliser « Essayer sans compte ». Le modèle de demande et le parcours de test figurent dans [Publication.md](Publication.md#review).
4. Suivre la [liste de contrôle de la fiche](Publication.md#review) sur l’archive signée. Aucun dépôt, envoi ni changement de cible n’a été effectué dans le cadre de ce kit.

## Modifier les visuels

Les sources de mise en page pour macOS sont dans [Visuels.swift](Sources/Visuels.swift). Les images d’entrée sont conservées dans [Sources/raw](Sources/raw/). Travailler dans une copie du kit. La commande suivante régénère les captures, les originaux et les planches à leurs emplacements actuels. Elle ne modifie ni les vidéos ni les textes.

```sh
cd AppStore/Sources
swift Visuels.swift
```

La galerie contient une copie des six blocs de texte de la fiche. En cas de modification, mettre à jour ces blocs dans [Publication.md](Publication.md) et dans la galerie. La fiche Markdown fait foi.
