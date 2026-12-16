# NetYParéo+ pour iPhone (netypareo-ios)

Version iPhone native (SwiftUI, Liquid Glass) de [NetYParéo+](https://github.com/Teksya/cfai-netypareo-plus), l'app non officielle du portail NetYParéo du CFAI LDA de Saint-Étienne. L'app Flutter reste la version Android.

> En cours de portage depuis l'app Flutter. Les règles du site (lecture des pages, flux iCal, comparaison des plannings) sont faites et testées. Les écrans arrivent ensuite.

## Structure

```text
Packages/NetypareoKit/   Modèles, flux iCal, lecture des pages et du JSON, comparaison des plannings (sans interface)
Sources/NetYPareo/       L'app SwiftUI
project.yml              Projet Xcode, généré par XcodeGen
Support/                 Info.plist et préparation de la CI
.github/workflows/       Tests sous Linux, puis IPA non signée sur un Mac de GitHub
```

## Décisions

- **Tout CFA** : à la connexion, on saisit l'adresse de son portail NetYParéo (`NetypareoServer`). Rien n'est lié au CFAI LDA dans le code.
- **Mode démo** : l'identifiant `user` et le mot de passe `userpass`, avec n'importe quelle adresse ou sans adresse, ouvrent l'app avec des données fictives (`DemoData`), sans réseau. Ce sont les identifiants donnés à la relecture d'Apple.
- **iOS 26 minimum** : c'est la version qui apporte Liquid Glass. On passera à iOS 27 quand son SDK sera disponible.
- **Heure de Paris** : les dates du site n'ont pas de fuseau. Elles sont lues à l'heure de Paris (`Calendar.paris`), quel que soit le fuseau du téléphone.
- **SwiftSoup** est la seule dépendance externe. Il remplace le paquet `html` de Dart. Attention : son `select` inclut l'élément de départ. Les aides `one` et `all` l'écartent.
- **Mêmes sélecteurs que `lib/data/parsers.dart`** : si YMAG change le site, il faut corriger les deux apps. La carte des endpoints reste dans [docs/netypareo-api.md](https://github.com/Teksya/cfai-netypareo-plus/blob/main/docs/netypareo-api.md) du dépôt Flutter.

## Commandes

Pour lancer les tests de NetypareoKit (Linux, WSL ou macOS) :

```bash
cd Packages/NetypareoKit && swift test
```

Pour générer le projet Xcode (Mac) :

```bash
xcodegen generate
```

Sur GitHub Actions, l'IPA non signée se télécharge dans les artefacts du workflow `iOS`. Elle s'installe avec AltStore ou Sideloadly, comme l'app Flutter.

## TestFlight

Le workflow `TestFlight` signe l'app avec le compte Apple Developer et l'envoie sur App Store Connect. Il reprend celui de fonte-ios.

1. Dans `project.yml`, monte `MARKETING_VERSION`. Écris ensuite les nouveautés de cette version dans `Resources/changelog.json`. Sans ces nouveautés, l'envoi s'arrête.
2. Pousse un tag :

   ```bash
   git tag testflight-<n> && git push origin testflight-<n>
   ```

Il faut d'abord :
- ajouter les secrets du dépôt : `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` et `APPLE_TEAM_ID` (les mêmes que pour fonte-ios) ;
- créer l'app dans App Store Connect, avec l'identifiant `fr.babouins.netypareo`.

## Licence

[MIT](LICENSE), copyright Olivier Dutoit et contributeurs.

## Confidentialité

L'app ne collecte rien et n'a pas de serveur : voir [CONFIDENTIALITE.md](CONFIDENTIALITE.md).
