# Banc d'essai du moteur

Ce dossier contient un petit outil en ligne de commande qui permet de mesurer le moteur
sans lancer l'interface graphique.

## Utilisation

Depuis le dossier `Objective-Chess` :

```bash
# Auto-tests : perft, promotions, coup nul, Zobrist, FEN
./Test_tools/bench.sh selftest

# Recherche sur une position FEN, à une profondeur donnée
./Test_tools/bench.sh "r2q1rk1/pp2ppbp/2np1np1/8/3NP3/2N1BP2/PPPQ2PP/2KR3R w - - 0 11" 8

# Perft seul (profondeur 4 dans l'exemple)
./Test_tools/bench.sh "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1" 1 4

# Découpage du perft par coup racine (pour comparer à une référence)
./Test_tools/bench.sh divide "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1" 3
```

`bench.sh` compile tous les fichiers du moteur sauf `main.m`, puis exécute le binaire.
Aucune modification du projet Xcode n'est nécessaire.

## Références perft vérifiées

| Position | Profondeur | Nœuds attendus |
|---|---:|---:|
| Départ standard | 4 | 197 281 |
| Kiwipete | 3 | 97 862 |
| Position 3 CPW | 3 | 2 812 |
| Position 4 CPW | 3 | 9 467 |
| Position 5 CPW | 3 | 62 379 |

## Mesure de référence

Position du plan d'action :

```text
r2q1rk1/pp2ppbp/2np1np1/8/3NP3/2N1BP2/PPPQ2PP/2KR3R w - - 0 11
```

Profondeur 8, même machine, avant/après les optimisations principales :

| Version | Nœuds | Temps | NPS approximatif |
|---|---:|---:|---:|
| Avant | 24 213 | 0,267 s | 90 000 |
| Après | 16 385 | 0,063 s | 260 000 |

Les chiffres varient légèrement selon la machine et l'état du cache système ; ils servent
surtout à vérifier qu'une modification ne dégrade pas fortement le moteur.
