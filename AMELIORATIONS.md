# Reprise du moteur — modifications réalisées

Ce document résume les changements effectués dans le cadre de l'audit de performance.
Le code ajouté ou modifié est commenté en français, avec des explications destinées à un
lecteur non spécialiste du moteur d'échecs.

## 1. Corrections de justesse (priorité haute)

### 1.1 Hash Zobrist de promotion
`ChessBoard+MakeMoves.m` ajoute désormais à la clé Zobrist la pièce réellement choisie
(Dame, Tour, Fou ou Cavalier), et non plus systématiquement une Dame.
Cela corrige la table de transposition et la détection de répétition après une sous-promotion.

### 1.2 Null Move Pruning
`makeNullMove` / `unmakeNullMove` ont été ajoutés dans `ChessBoard+MakeMoves.m`.
Un vrai coup nul :
- bascule le trait ;
- efface la cible de prise en passant ;
- inverse le bit de trait dans la clé Zobrist ;
- restaure exactement l'état au retour.

### 1.3 Promotions symétriques
`Minimax+GenMoves.m` génère maintenant les quatre promotions pour les deux camps,
y compris pour les captures-promotions en quiescence. La génération ne dépend plus de
`sideJoueur`, qui est une variable d'interface.

### 1.4 Premier coup de l'IA dans l'historique
`ChessBoard.m` (`PremCoupAIBlancs`) appelle `recordMoveInGameHistory:` après son
`makeMove`. La détection de triple répétition ne démarre plus un demi-coup trop tard.

### 1.5 Détection de mat/pat
`Minimax.m` compte les coups réellement légaux. Si tous les coups pseudo-légaux sont
illégaux (roi en échec), le nœud est correctement traité comme mat ou pat. La quiescence
détecte aussi le mat lorsqu'elle est en échec. Les scores de mat ne sont plus des
valeurs aberrantes de type `±SCORE_INF`.

### 1.6 Attaques de pions
`IsSquareAttackedAtX` avait une direction de pion inversée. Cela autorisait certains
roques illégaux à travers une attaque de pion. La correction est validée par le perft
de Kiwipete.

### 1.7 Chargement FEN
`Diagramme.m` synchronise maintenant le plateau moteur avec le FEN :
trait, droits de roque, cible e.p., clé Zobrist et positions des rois.
Auparavant, seul l'affichage était mis à jour, ce qui faussait toute analyse de diagramme.

## 2. Recherche et évaluation

### 2.1 Ordonnancement des coups
- Le tri général utilise MVV-LVA et n'appelle plus le SEE à chaque nœud.
- Le SEE est réservé à la quiescence et ne copie plus le plateau : il utilise
  `minAttackerValue`.
- Les captures sont triées en quiescence avant la boucle.

### 2.2 LMR / PVS
La re-recherche à profondeur pleine se déclenche dès que le score réduit dépasse `alpha`,
y compris en cas de fail-high.

### 2.3 Killer moves
Les killers sont indexés par `ply` et conservés entre les itérations d'approfondissement.
Ils sont remis à zéro au début de chaque nouvelle recherche.

### 2.4 Génération des coups légaux
`PossibleMovesForSide` utilise maintenant make/unmake au lieu de copier tout le plateau
pour chaque coup testé.

### 2.5 Répétition
L'historique de recherche a une garde de capacité. La détection de répétition se limite
aux 128 derniers demi-coups.

### 2.6 Évaluation en une seule passe
`EvalBoardForSide` a été réécrite :
- matériel, PeSTO, phase, développement, pions, rois et mobilité sont calculés en un seul
  balayage des 64 cases ;
- la mobilité est comptée sans créer d'objets `Move` ni de tableaux ;
- la structure de pions et la sécurité du roi réutilisent les données collectées ;
- les pièces suspendues utilisent une liste compacte au lieu de rescanner le plateau.

L'ancien `evalCache` (dictionnaire alloué mais jamais utilisé) a été supprimé. Un cache
Zobrist pourra être réintroduit plus tard, après mesure, sous forme de table C.

### 2.7 Cache des rois
Le plateau mémorise les positions des rois. `IsKingInCheck` n'a plus besoin de parcourir
les 64 cases à chaque appel. Le cache est maintenu par make/unmake et reconstruit
automatiquement s'il devient incohérent.

### 2.8 Allocations dans la génération de coups
Les coups générés par le moteur utilisent un initialiseur compact
(`initWithFromSquare:toSquare:`). Les objets `Pos` ne sont plus créés pour chaque coup :
ils sont reconstruits à la demande pour l'interface et les tests.
Les copies de plateau dans `PossibleMovesForSide` et le SEE ont également été supprimées.

## 3. Outils de mesure

`Tools/bench.sh` compile le moteur sans l'interface et permet :

```bash
./Tools/bench.sh selftest
./Tools/bench.sh "FEN" 8
./Tools/bench.sh "FEN" 1 4
./Tools/bench.sh divide "FEN" 3
```

Les auto-tests couvrent :
- perft de la position initiale et de quatre positions de référence ;
- sous-promotion et clé Zobrist ;
- coup nul ;
- chargement FEN avec trait aux Noirs.

Voir `Tools/README.md` pour les résultats de référence.

## 4. Ce qui reste à faire

- Représentation entièrement compacte des coups (structure C ou entier 32 bits) pour
  supprimer les dernières allocations d'objets `Move`.
- Tableaux de coups préalloués par profondeur au lieu de `NSMutableArray`.
- SEE multi-niveaux incrémental si la précision du filtre actuel s'avère insuffisante.
- Cache d'évaluation Zobrist sous forme de table C, après mesure de son apport réel.
- Réglage fin de LMR, PVS, futility/razoring et gestion du temps, uniquement après avoir
  validé les mesures de référence.

## 5. Corrections de gestion de partie (décembre 2026)

### 5.1 Numérotation des coups dans les diagrammes
`numCoup` (compteur global de la liste des coups) n'était pas remis à zéro lors du
chargement d'un nouveau diagramme : la seconde étude IA vs IA continuait la numérotation
de la première. Désormais :
- `LireSecondPartStrFEN` positionne `numCoup` sur le numéro de coup lu dans le FEN ;
- `MoveToStr` affiche ce numéro dès le premier demi-coup, y compris quand le trait est
  aux Noirs (le numéro précède alors le coup Noir) ;
- `PremCoupAIBlancs` utilise lui aussi `numCoup` au lieu d'un « 1. » codé en dur.

### 5.2 Triple répétition
Deux problèmes distincts empêchaient l'IA de respecter la règle :
- **Historique non alimenté en mode IA vs IA** : `SilentMakeIAMoveForSide` n'appelait
  pas `recordMoveInGameHistory:`. Chaque nouvelle recherche repartait donc d'un
  historique vide et ne pouvait pas voir les répétitions entre coups réellement joués.
- **Absence de déclaration de nullité** : l'interface ne détectait pas la troisième
  occurrence d'une position.

Corrections :
- chaque coup IA du mode silencieux est enregistré dans l'historique ;
- la position initiale d'une partie ou d'un diagramme est enregistrée
  (`resetGameHistoryWithPosition:`) pour que le retour au point de départ compte ;
- `Minimax` expose `isThreefoldRepetition:` (3 occurrences dans `gameHistory`) ;
- `ChessBoard` expose `VerifierTripleRepetition`, qui arrête la partie, ajoute
  `1/2-1/2` à la liste des coups et affiche une alerte ;
- l'appel est fait après chaque coup (joueur, IA, premier coup IA, IA vs IA) ;
- la boucle IA vs IA teste `stopMatOuPat` et s'arrête immédiatement.

### 5.3 Auto-tests ajoutés
`Tools/bench.sh selftest` vérifie maintenant :
- le comptage de la triple répétition (1, 2 puis 3 occurrences) ;
- la numérotation de la liste pour un premier coup Blancs ou Noirs, y compris un
  diagramme démarrant au coup 30.

Validation : auto-tests au vert, compilations Xcode Debug et Release réussies.
