# MP4Flow

[English](../../README.md) · [简体中文](README.zh-CN.md) · [Français](README.fr.md) · [Русский](README.ru.md) · [Español](README.es.md) · [日本語](README.ja.md) · [한국어](README.ko.md)

<p align="center"><img src="../promotion/mp4flow-overview-fr.webp" width="790" alt="MP4Flow — Convertissez en MP4. Montez facilement. Conversion par lots, découpe, recadrage et assemblage."></p>

**Un outil de montage et de conversion vidéo léger et simple à utiliser sur macOS.** Gratuit, open source et local. La lecture compatible peut être installée à la demande ; la conversion peut nécessiter FFmpeg et ffprobe installés localement.

[**Télécharger pour Mac**](https://github.com/ixiehao/MP4Flow/releases/latest) · [Site officiel](https://ixiehao.github.io/MP4Flow/fr/) · [Signaler un problème](https://github.com/ixiehao/MP4Flow/issues/new/choose)

**Prérequis :** macOS 13+ · Mac Apple Silicon ou Intel · FFmpeg et ffprobe (installation ci-dessous).

<img src="../../website/assets/screens/mp4flow-v150-queue-fr-1120.webp" alt="MP4Flow en français avec des extraits de Tears of Steel dans la file de conversion" width="790" />

## Les fonctions essentielles

| Fonction | Pour… |
| --- | --- |
| **Conversion intelligente** | Convertissez une vidéo ou un lot. Copie sans réencodage si possible, accélération matérielle si disponible. |
| **Fusionner** | Assemblez les séquences non modifiées dans l’ordre de la file. Fusion directe si compatible, ou fusion avec réencodage pour uniformiser les formats. |
| **Réglages d’export** | Définissez une taille cible, choisissez les pistes audio et conservez ou incrustez les sous-titres texte. |
| **Reprendre la file** | Retrouvez la file et ses réglages à la réouverture. Relancez les tâches inachevées. |
| **Découper** | Ouvrez **Découper → Plusieurs passages**. Découpez une vidéo en plusieurs passages. Prévisualisez, supprimez ou restaurez chaque passage, puis exportez les passages gardés dans un seul MP4. Utilisez la molette ou le pavé tactile sur l’aperçu pour changer la position. Maintenez Option pour l’ajuster avec précision. |
| **Recadrer** | Déplacez le cadre ou saisissez les dimensions pour enlever les bords inutiles. |
| **Pivoter** | Tournez la vidéo de 90° ou 180° sans modifier ses proportions. |
| **Correction du ratio** | Corrigez une image étirée avec aperçu en direct, ratios prédéfinis ou personnalisés. |
| **Éclaircir l’image** | Réglez la luminosité et éclaircissez les ombres en douceur, avec aperçu en direct. |
| **Réduire le bruit** | Atténuez le grain dans les scènes sombres. Activez une réduction légère du bruit au besoin. |

[NextFramePlayer](https://github.com/ixiehao/NextFramePlayer) est un lecteur vidéo natif pour macOS, conçu pour parcourir les images avec précision. Son NextFramePlayerKit 0.3.1 alimente l’aperçu de découpe de MP4Flow.

Dans la file, ouvrez **Modifier la vidéo** pour recadrer ou corriger le ratio. La luminosité et le bruit se règlent dans **Réglage de l’image**. Cliquez sur **Appliquer**, puis **Démarrer** pour exporter.

Les réglages d’image nécessitent un réencodage et ne prennent pas en charge le HDR. La réduction du bruit est désactivée par défaut et peut adoucir les détails.

Vous pouvez aussi changer la résolution de sortie. Tout le traitement vidéo se fait sur votre Mac.

## Télécharger et installer

1. **Installez l’app.** [dernière version](https://github.com/ixiehao/MP4Flow/releases/latest). Ouvrez le DMG adapté à votre Mac, puis glissez l’app dans Applications. Les deux versions sont signées Developer ID et notarisées par Apple. Intel a été testé sous Rosetta ; les tests sur matériel Intel et anciennes versions compatibles restent à faire.

Le moteur facultatif utilise FFmpeg et libmpv sous LGPL 2.1 ou ultérieure. Les licences et les instructions de remplacement sont incluses ; le code source correspondant, les correctifs et les outils de compilation sont disponibles séparément dans la même version. [Sources et outils de compilation](https://github.com/ixiehao/MP4Flow/releases/latest).

Installez le moteur compatible à la demande depuis le menu Aide ou l’éditeur de découpage.

2. **Configurez FFmpeg et ffprobe.** Ouvrez MP4Flow et choisissez « Aide → Vérifier les dépendances… » dans la barre des menus.

   - **Homebrew est déjà installé ?** Si les outils manquent, cliquez sur « Installer les dépendances ».
   - **Vous n’avez pas Homebrew ?** Suivez les instructions officielles et effectuez les éventuelles étapes « Next steps ». Revenez ensuite à MP4Flow et cliquez sur « Installer les dépendances ». [Ouvrir Homebrew](https://brew.sh/)

   MP4Flow vérifie automatiquement FFmpeg et ffprobe. Vous pouvez convertir vos vidéos dès que les deux outils sont prêts. [Configuration requise pour Homebrew](https://docs.brew.sh/Installation#macos-requirements)

3. **Convertissez votre première vidéo.** Ajoutez-la dans MP4Flow, gardez **Conversion intelligente**, choisissez la qualité et cliquez sur **Démarrer**.

Par défaut, le résultat est enregistré dans le dossier d’origine, sans écraser les fichiers existants. Cliquez sur **Ouvrir le dossier** pour le retrouver. Changez la langue via **Langue** dans la barre des menus du Mac ou choisissez **Suivre le système**.

## Aperçu des fonctions

| **Découper** | **Recadrer** |
| :---: | :---: |
| <img src="../../website/assets/screens/mp4flow-v162-trim-fr-840.webp" alt="Découper — MP4Flow · Tears of Steel" width="405" /> | <img src="../../website/assets/screens/mp4flow-v150-crop-fr-840.webp" alt="Recadrer — MP4Flow · Tears of Steel" width="405" /> |
| **Correction du ratio** | **Luminosité et débruitage** |
| <img src="../../website/assets/screens/mp4flow-v150-aspect-fr-840.webp" alt="Correction du ratio — MP4Flow · Tears of Steel" width="405" /> | <img src="../../website/assets/screens/mp4flow-v150-adjust-fr-840.webp" alt="Luminosité et débruitage — MP4Flow · Tears of Steel" width="405" /> |

**Réglages d’export**

<img src="../../website/assets/screens/mp4flow-v161-export-fr-960.webp" alt="Réglages d’export — MP4Flow" width="620" />

Film de démonstration : [Tears of Steel](https://mango.blender.org/) · (CC) Blender Foundation | mango.blender.org · [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Extraits montés ; captures recadrées et redimensionnées. [Crédits](../MEDIA-CREDITS.md).

## Besoin d’aide ?

- **FFmpeg ou ffprobe introuvable ?** Après l’installation, ouvrez **Diagnostic → Revérifier**. Ces outils ne sont pas inclus dans MP4Flow.
- **macOS bloque l’ouverture ?** La version GitHub n’est pas notariée par Apple. Vérifiez sa provenance, puis suivez les [instructions d’Apple](https://support.apple.com/fr-fr/102445).
- **Une conversion échoue ?** Cliquez sur **Réessayer**. Si une retouche ou un agrandissement échoue, créez d’abord un MP4 avec **Conversion intelligente**, puis ajoutez ce nouveau fichier. Si nécessaire, [signalez l’erreur](https://github.com/ixiehao/MP4Flow/issues/new/choose) avec les versions de macOS et de l’app, sans joindre de vidéos privées.

## Avant de convertir

MP4Flow ignore les pochettes et conserve la première vraie piste vidéo et toutes les pistes audio par défaut. Dans **Réglages d’export**, choisissez l’audio, une piste de sous-titres texte ou une taille cible. La taille est estimée ; la compression peut réduire la qualité. Les métadonnées du conteneur et les chapitres sont retirés par défaut ; le même panneau permet de les conserver si vous avez besoin du titre, de l’auteur ou des chapitres.

L’incrustation de sous-titres texte nécessite FFmpeg avec libass, par exemple `brew install ffmpeg-full`. Les sous-titres sont ignorés par défaut. La file et ses réglages restent sur votre Mac ; cliquez sur **Démarrer** pour relancer les tâches inachevées.

<details>
<summary>En option : agrandissement intelligent</summary>

Cette fonction expérimentale nécessite Apple Silicon, macOS 27+ et un facteur d’agrandissement pris en charge par VideoToolbox d’Apple. Elle ne se combine pas avec le recadrage, la rotation, la correction du ratio ou les réglages d’image. macOS peut télécharger un modèle système au premier usage. Un redimensionnement ordinaire ne restaure pas les détails manquants.

</details>

## Code ouvert et licences

Par [ixiehao](https://github.com/ixiehao) · [Licence MIT](../../LICENSE). Utilise les polices de macOS et [Tabler Icons Outline](https://github.com/tabler/tabler-icons) ([notice MIT](../../AppResources/ASSET_NOTICES.md)). FFmpeg s’installe séparément ; sa licence dépend de la version compilée.

[Compiler les sources](../DEVELOPMENT.md) · [Contribuer](../CONTRIBUTING.md) · [Confidentialité](../legal/PRIVACY.md) · [Mentions tierces](../legal/NOTICE.md)
