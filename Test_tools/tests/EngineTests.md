# Scripts de tests

Ce dossier regroupe les scripts qui lancent les différentes familles de tests
XCTest du projet et affichent un bilan lisible, y compris les métriques de
performance.

## Scripts disponibles

| Script | Tests lancés |
|---|---|
| `run_all_tests.sh` | Toute la suite, performances comprises |
| `run_quick_tests.sh` | Tests fonctionnels + recherche, sans performance |
| `run_unit_tests.sh` | Règles, plateau, évaluation, make/unmake, roque, e.p., promotion, échec |
| `run_search_tests.sh` | Coup du Berger, exercices de mat, Negamax |
| `run_performance_tests.sh` | Uniquement les tests `testPerformance*` |
| `run_engine_tests.sh` | Auto-test du moteur (`testrunEngineSelfTest`) |
| `run_test.sh` | Un ou plusieurs tests nommés explicitement |

Tous les scripts se placent automatiquement à la racine du projet : ils peuvent
être lancés depuis n'importe quel dossier.

## Utilisation

Depuis la racine du projet :

```bash
./Test_tools/tests/run_quick_tests.sh
./Test_tools/tests/run_all_tests.sh
./Test_tools/tests/run_performance_tests.sh
```

Un ou plusieurs tests précis :

```bash
./Test_tools/tests/run_test.sh --list
./Test_tools/tests/run_test.sh testCoupDuBerger
./Test_tools/tests/run_test.sh testInitialPosition testEnPassantMakeUnmake
```

Le nom du test est vérifié avant l'exécution : un nom inconnu provoque une
erreur et la liste des tests disponibles est affichée.

Les préfixes `ChessTests/` et `ChessTests/ChessTests/` sont acceptés :

```bash
./Test_tools/tests/run_test.sh ChessTests/ChessTests/testCoupDuBerger
```

## Résultats

Chaque exécution crée :

- un bundle `.xcresult` : `Test_tools/tests/results/<date>-<famille>.xcresult`
- un journal complet : `Test_tools/tests/results/<date>-<famille>.log`

Le script affiche ensuite :

- le nombre de tests réussis, échoués et ignorés ;
- le détail des échecs éventuels ;
- pour les familles contenant des tests de performance, un tableau des temps
  moyens mesurés (métrique `Time`, en secondes).

Le dossier `results/` est ignoré par Git.

## Variables d'environnement

| Variable | Valeur par défaut | Rôle |
|---|---|---|
| `SCHEME` | `Objective-Chess Debug` | Schéma Xcode utilisé |
| `DESTINATION` | `platform=macOS` | Destination `xcodebuild` |
| `RESULTS_ROOT` | `Test_tools/tests/results` | Dossier des résultats |
| `VERBOSE` | `0` | `VERBOSE=1` affiche toute la sortie de `xcodebuild` |

Exemples :

```bash
SCHEME="Objective-Chess Release" ./Test_tools/tests/run_all_tests.sh
VERBOSE=1 ./Test_tools/tests/run_search_tests.sh
RESULTS_ROOT=/tmp/chess-tests ./Test_tools/tests/run_performance_tests.sh
```

## Code de retour

Les scripts retournent `0` si tous les tests passent, et le code d'erreur de
`xcodebuild` sinon. Ils sont donc utilisables directement dans un pipeline
d'intégration continue :

```bash
./Test_tools/tests/run_quick_tests.sh || exit 1
```

## Consultation détaillée des métriques

Le tableau de performance est extrait du bundle `.xcresult` avec :

```bash
xcrun xcresulttool get test-results metrics --path <bundle>.xcresult
```

Le détail complet des tests et des échecs reste consultable dans Xcode
(`⌘9`, Report Navigator) ou via :

```bash
xcrun xcresulttool get test-results summary --path <bundle>.xcresult
xcrun xcresulttool get test-results tests   --path <bundle>.xcresult
```
