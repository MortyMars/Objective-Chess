// Minimax.m
// chess
// Initial code by Andrew Wang on 15/07/2013
// Refactoring by MortyMars early 2026


#import "Minimax.h"
#import "Minimax+GenMoves.h"
#import "ChessBoard+MakeMoves.h"
#import "ChessConfig.h"
#import "PeSTO.h"
#import "Minimax+OpeningBook.h"


// Définition ci-dessous de la valeur de base du mat reportée dans Util.h pour accès à Minimax + les TT
// #define MATE_SCORE    100000

#define SCORE_INF 200000         // définit à 200000 le plus bas des scores
                                 // SCORE_INF > MATE_SCORE, et SCORE_INF < INT_MAX/2

/* Définition et qualibrage de la fenêtre d'aspiration
- 50 est la valeur standard
- à porter à 75 si le log révèle trop de fail-low/high
- à réduire à 30 s'il n'en révèle  pas assez
- 150 /200 revient à annuler l'effet d'aspiration   */
#define ASPIRATION_WINDOW 50
#define ASPIRATION_MIN_DEPTH 4   // N'activer qu'à partir de depth 4


@implementation Minimax

   // Méthode d'initialisation d'une instance
   - (instancetype)init
   {
      self = [super init];
      if (self) {
         self.transpositionTable = [[TranspositionTable alloc] initWithSizeMB:128];
         [self buildOpeningBook];  // Ouverture de l'Opening Book
         gameHistoryCount = 0;
         memset(gameHistory, 0, sizeof(gameHistory));
      }
      return self;
   }


   // ================================================================================================
   // MÉTHODE BestMoveForSide - Point d'entrée du moteur IA
   // Cette méthode trouve le meilleur coup pour l'IA en explorant l'arbre des possibilités
   -(Move *)BestMoveForSide:(Side)side Board:(ChessBoard *)board
   {
      // --- Initialisation des iVars et variables -----------------
      nbLoop = 0;
      nbElag = 0;
      //nodeCount = 0; // iVar caduque
      nodes = 0;
      evalCount = 0;
      moveGenCount = 0;
      copyBoardCount = 0;
      evalTotalTime = 0;
      moveGenTotalTime = 0;
      memset(historyTable, 0, sizeof(historyTable));
      // Les killers sont conservés entre les itérations d'approfondissement,
      // mais remis à zéro au début de chaque nouvelle recherche (nouveau coup à jouer).
      memset(_killerMoves, 0, sizeof(_killerMoves));

      /* Sécurité : certains tests ou chargements de diagramme modifient
      directement les pièces du plateau. On recalcule donc la clé Zobrist au
      début de chaque recherche pour garantir que la TT et la répétition
      travaillent sur une clé cohérente avec la position réelle. Le coût est
      négligeable (un seul balayage de 64 cases par coup joué). */
      [board recomputeZobristKey];
      //isInNullMove = NO;

      /* REPRISE DU PROJET - Ne plus remettre positionHistory à zéro "à blanc"
      Le présent bloc est remplacé par le nouveau bloc immédiatement ci-après
      historyCount = 0;
      memset(positionHistory, 0, sizeof(positionHistory)); ---------------- */
      /* Initialiser positionHistory avec les positions réelles SAUF la dernière
      (qui sera ajoutée par searchRootMoves avant chaque coup testé) */
      int copyCount = MAX(0, gameHistoryCount - 1);
      historyCount = copyCount;
      memcpy(positionHistory, gameHistory, copyCount * sizeof(uint64_t));

      _idBestMove  = nil;
      _idBestScore = -SCORE_INF - 1;
      [self.transpositionTable newGeneration];

      NSDate *startTime = [NSDate date];

      // 📖 Consulter le livre d'ouvertures en premier
      if (board->nbEntiers <= 16) {  // Limiter aux 16 premiers coups entiers (Joueur+IA)
        Move *bookMove = [self lookupOpeningBook:board side:side];
        if (bookMove) {
            _idBestMove  = bookMove;
            _idBestScore = 0;
            return bookMove;
        }
      }

      // --- Vérification légalité des coups -----------------------
      NSSet *movesPossibles = [self PossibleMovesForSide:side board:board];
      if (movesPossibles.count == 0) {
         [monConnecteur AlertMsgPatMatSide:side onBoard:board];
         return nil;
      }

      // -----------------------------------------------------------
      // 🔁 ITERATIVE DEEPENING : de depth 1 → NUMBER_MOVES_AHEAD
      for (int depth = 1; depth <= NUMBER_MOVES_AHEAD; depth++) {

         // ── Aspiration Windows ───────────────────────────────────
         int alpha, beta;
         /* L'aspiration Windows s'étant révélée difficile à calibrer
         et ainsi inefficace au point de gréver les perfs du moteur,
         elle est provisoiremnt désactivée,
         if (depth >= ASPIRATION_MIN_DEPTH &&
            abs(_idBestScore) < MATE_SCORE - NUMBER_MOVES_AHEAD) {
               alpha = _idBestScore - ASPIRATION_WINDOW;
               beta  = _idBestScore + ASPIRATION_WINDOW;
         } else {
               alpha = -SCORE_INF;
               beta  =  SCORE_INF;
         }
         alpha et beta retrouvent leurs valeurs par défaut ------- */
         alpha = -SCORE_INF;
         beta  =  SCORE_INF;

         Move *iterBestMove  = nil;
         int   iterBestScore = -SCORE_INF - 1;

         // Les killers sont conservés entre les itérations d'approfondissement.

         // Tri des coups
         NSMutableArray *moves = [NSMutableArray arrayWithArray:
                                  [movesPossibles allObjects]];
         [self ScoreMovesList:moves board:board side:side depth:depth ply:0];

         // Promouvoir le meilleur coup de l'itération précédente
         if (_idBestMove) {
            for (Move *m in moves) {
               if (m.fromSquare == _idBestMove.fromSquare &&
                   m.toSquare   == _idBestMove.toSquare) {
                  m.orderingScore += 2000000;
                  break;
               }
            }
         }

         [moves sortUsingComparator:^NSComparisonResult(Move *a, Move *b) {
            return (b.orderingScore - a.orderingScore);
         }];

         // --- Recherche initiale avec fenêtre étroite ---
         iterBestScore = [self searchRootMoves:moves
                                         board:board
                                          side:side
                                         depth:depth
                                         alpha:alpha
                                          beta:beta
                                   outBestMove:&iterBestMove];

         /* BLOC D'ASPIRATION WINDOW À CONSERVER COMMENTÉ
         // --- Fail-low : score STRICTEMENT en dessous de la fenêtre ---
         if (iterBestScore < alpha &&
             depth >= ASPIRATION_MIN_DEPTH &&
             abs(iterBestScore) < MATE_SCORE - NUMBER_MOVES_AHEAD) {

            NSLog(@"↙️ Fail-low depth=%d score=%d alpha=%d", depth, iterBestScore, alpha);
            iterBestScore = [self searchRootMoves:moves
                                            board:board
                                             side:side
                                            depth:depth
                                            alpha:-SCORE_INF
                                             beta:beta
                                      outBestMove:&iterBestMove];
         }
         // --- Fail-high : score STRICTEMENT au dessus de la fenêtre ---
         else if (iterBestScore > beta &&
                  depth >= ASPIRATION_MIN_DEPTH &&
                  abs(iterBestScore) < MATE_SCORE - NUMBER_MOVES_AHEAD) {

            NSLog(@"↗️ Fail-high depth=%d score=%d beta=%d", depth, iterBestScore, beta);
            iterBestScore = [self searchRootMoves:moves
                                            board:board
                                             side:side
                                            depth:depth
                                            alpha:alpha
                                             beta:SCORE_INF
                                      outBestMove:&iterBestMove];
         } FIN DE BLOC CONSERVÉ COMMENTÉ  */

         // --- Valider l'itération ---
         if (iterBestMove) {
            _idBestMove  = iterBestMove;
            _idBestScore = iterBestScore;
         }

      } // fin iterative deepening

      // ✅ FALLBACK : si aucune itération n'a produit de coup
      // (cas rare : mat en 1, double échec, retour TT prématuré)
      if (!_idBestMove) {
         NSMutableArray<Move *> *fallbackMoves = [NSMutableArray arrayWithCapacity:64];
         [self GenMovesForSide:side board:board into:fallbackMoves];

         for (Move *m in fallbackMoves) {
            MoveState st = [board makeMove:m];
            BOOL legal = ![self IsKingInCheck:side board:board];
            [board unmakeMove:m state:st];

            if (legal) {
               _idBestMove  = m;
               _idBestScore = 0;  // Score inconnu, valeur neutre
               NSLog(@"⚠️ Fallback activé : coup %@ choisi par défaut", m);
               break;
            }
         }
      }

      // --- Stats finales ---
      NSTimeInterval elapsed = [[NSDate date] timeIntervalSinceDate:startTime];
      NSLog(@"---------------------------------------------------------");
      if (sideIA==sideBlack) {
         NSLog(@"✅ Best Move : %@ (score=%d, %.1fs, %llu nœuds, %.0f n/s)",
               _idBestMove, _idBestScore, elapsed, nodes,
               (elapsed > 0) ? nodes/elapsed : 0);
      } else {
         NSLog(@"✅ Best Move : %@ (score=%d, %.1fs, %llu nœuds, %.0f n/s)",
               [Move opMove:_idBestMove], _idBestScore, elapsed, nodes,
               (elapsed > 0) ? nodes/elapsed : 0);
      }

      [self.transpositionTable printStats];

      self.lastIAMove = _idBestMove;

      /* // Enregistrer la position APRÈS le coup IA dans l'historique réel
      if (gameHistoryCount < MAX_GAME_LENGTH) {
          gameHistory[gameHistoryCount++] = board->zobristKey;
      } */

      return _idBestMove;

   } // !BMFS


   // ================================================================================================
   // MÉTHODE NegamaxForSide avec Tables de Transposition
   // Moteur récursif du jeu, explorant l'arbre des possibilités de coups réalisables
   -(int)NegamaxForSide:(Side)side
                  board:(ChessBoard *)board
                  depth:(int)depth
                  alpha:(int)alpha
                   beta:(int)beta
             inNullMove:(BOOL)inNullMove
                    ply:(int)ply
   {
      nodes++;

      #ifdef DEBUG_ZOBRIST
         uint64_t keyEntry = board->zobristKey;
      #endif

      // ✅ Détection de répétition AVANT probe TT
      if ([self isRepetition:board->zobristKey]) {

         /* REPRISE PROJET : Bloc commenté
         // Score de répétition contextualisé :
         // - En position gagnante : malus pour décourager la répétition
         // - En position perdante : bonus pour encourager la répétition (sauvetage)

         // Contempt proportionnel à la phase ET au déséquilibre matériel
         int baseContempt = self.lastPhase / 4;  // 0-64 selon phase
         // En finale (phase faible), augmenter le contempt pour forcer la recherche
         int phaseBonus = (self.lastPhase < 80) ? 30 : 0;


         int contempt = (side == sideWhite) ?  (baseContempt + phaseBonus)
                                            : -(baseContempt + phaseBonus);
         // contempt ∈ [-64, +64] selon la phase
         // En ouverture (phase=256) : contempt = ±64 → forte dissuasion
         // En finale   (phase=0)   : contempt = 0  → répétition neutre
         return -contempt; */

         // REPRISE PROJET
         // ✅ Utiliser simplement une valeur fixe
         return 0; // Répétition = position nulle, score neutre

      }

      // ----------------------------------------------------------------------
      // 🔍 PROBE TT : Consulter la table de transposition
      Move *ttMove = nil;
      TTEntry *ttEntry = [self.transpositionTable probe:board->zobristKey
                                               bestMove:&ttMove];

      BOOL inCheck = [self IsKingInCheck:side board:board];

      if (ttEntry) {
          if (ttEntry->depth >= depth) {
              int ttScore = scoreFromTT(ttEntry->score, ply);

              switch (ttEntry->nodeType) {
                  case TT_EXACT:
                      return ttScore;
                  case TT_LOWER_BOUND:
                      if (ttScore >= beta) return ttScore;
                      if (ttScore > alpha) alpha = ttScore;
                      break;
                  case TT_UPPER_BOUND:
                      if (ttScore <= alpha) return ttScore;
                      if (ttScore < beta) beta = ttScore;
                      break;
              }
              if (alpha >= beta) return ttScore;
          }
      }

      // Sauvegarder alpha APRÈS ajustements TT, et AVANT exploration
      int alphaOrig = alpha;


      // ----------------------------------------------------------------------
      // Quiescence Search à profondeur 0
      if (depth <= 0) {
         return [self QuiescenceForSide:side
                                  board:board
                                  alpha:alpha
                                   beta:beta
                                qsDepth:0];
      }

      // ----------------------------------------------------------------------
      // ✅ NULL MOVE PRUNING

      // Déclaration /Définition de 'inCheck' avancé en 'ProbeTT'
      // BOOL inCheck = [self IsKingInCheck:side board:board];

      // Conditions pour NMP :
      // 1. Profondeur suffisante (≥ 3)
      // 2. Pas en échec (null move serait illégal)
      // 3. Pas déjà dans un null move (éviter récursion infinie)
      // 4. Pas dans une position de mat proche (optionnel)

      if (!DISABLE_NULL_MOVE && depth >= 3 && !inCheck && !inNullMove) {

        // L'adversaire joue (sans coup réel)
        Side otherSide = (side == sideWhite) ? sideBlack : sideWhite;

        // Réduction de profondeur (R = 2)
        int R = 2;

        /* CORRECTION : un vrai coup nul doit basculer le trait, effacer la cible
        en passant et inverser le bit de trait dans la clé Zobrist. L'ancienne
        version laissait le plateau dans un état incohérent (même camp au trait,
        même clé), ce qui faussait les coupures et la table de transposition. */
        MoveState nullState = [board makeNullMove];

        // Recherche avec fenêtre nulle
        int nullScore = -[self NegamaxForSide:otherSide
                                        board:board
                                        depth:depth - 1 - R
                                        alpha:-beta
                                         beta:-beta + 1
                                   inNullMove:YES
                                          ply:ply +1];

        // On restaure toujours le plateau, même si la recherche a coupé.
        [board unmakeNullMove:nullState];

        // Si même avec le handicap, on est au-dessus de beta
        if (nullScore >= beta) {
            // Coupure beta ! Pas besoin de chercher plus
            // Note : on ne stocke PAS dans la TT (résultat approximatif)
            return nullScore;       // Fail-soft
        }
      }

      // ----------------------------------------------------------------------
      // Génération et tri des coups
      NSMutableArray<Move *> *moves = [NSMutableArray arrayWithCapacity:64];
      [self GenMovesForSide:side board:board into:moves];

      // Move Ordering avec bonus TT
      // NSLog(@"🔵 AVANT ScoreMovesList, enPassantFile=%d", board->enPassantFile);
      [self ScoreMovesList:moves board:board side:side depth:depth ply:ply];

      // ✨ Bonus énorme pour le coup TT (essayer en premier)
      if (ttMove) {
         for (Move *m in moves) {
            if (m.fromSquare == ttMove.fromSquare &&
                m.toSquare == ttMove.toSquare) {
               m.orderingScore += 1000000;  // Priorité absolue
               break;
            }
         }
      }

      [moves sortUsingComparator:^NSComparisonResult(Move *a, Move *b) {
         return (b.orderingScore - a.orderingScore);  // ⚠️ Ordre décroissant !
      }];

      // ----------------------------------------------------------------------
      // Traiter le cas Mat/Pat
      if (moves.count == 0) {

         #ifdef DEBUG_ZOBRIST
               NSAssert(board->zobristKey == keyEntry,
                        @"Zobrist corrompu : sortie Negamax sans coups");
         #endif

         int score;
         if ([self IsKingInCheck:side board:board]) {
            // Mat : très mauvais pour le camp qui joue.
            // On encode la distance au mat avec 'ply' pour rester cohérent
            // avec scoreToTT/scoreFromTT.
            score = -MATE_SCORE + ply;
         } else {
            // Pat : nul
            score = 0;
         }

         // ✨ Stocker dans TT (score exact, pas de meilleur coup)
         [self.transpositionTable store:board->zobristKey
                                  score:scoreToTT(score, ply)
                                  depth:depth
                               nodeType:TT_EXACT
                               bestMove:nil];
         return score;
      }

      // ----------------------------------------------------------------------
      // Recherche principale
      Side otherSide = (side == sideWhite) ? sideBlack : sideWhite;
      Move *bestMove = nil;  // ✨ Tracker le meilleur coup pour TT

      // Déclaration du compteur LMR
      int moveIndex = 0;   // ← compteur LMR
      /* Compteur de coups réellement légaux. Il est indispensable pour détecter
      le mat et le pat : il peut exister des coups pseudo-légaux (par exemple des
      déplacements de roi) qui sont tous illégaux une fois le roi en échec.
      Sans ce compteur, le moteur renvoyait parfois un score de type ±SCORE_INF
      au lieu d'un score de mat. */
      int legalMovesCount = 0;

      for (Move *m in moves) {

         #ifdef DEBUG_ZOBRIST
               uint64_t keyBefore = board->zobristKey;
               NSLog(@"➡️ AVANT makeMove %@ : hash=%llx", m, keyBefore);
         #endif

         // ✅ Ajouter la position à l'historique AVANT makeMove.
         // On mémorise la taille pour pouvoir la restaurer exactement, même si
         // l'historique est plein (garde de capacité contre tout débordement).
         int savedHistoryCount = historyCount;
         if (historyCount < MAX_GAME_LENGTH) {
            positionHistory[historyCount++] = board->zobristKey;
         }

         MoveState st = [board makeMove:m];

         #ifdef DEBUG_ZOBRIST
               uint64_t keyAfter = board->zobristKey;
               uint64_t z2 = recomputeZobrist(board);
               NSLog(@"   APRES makeMove %@ : hash=%llx (recalc=%llx) diff=%llx",
                     m, keyAfter, z2, keyAfter ^ z2);

               if (z2 != board->zobristKey) {
                  NSLog(@"❌ Mismatch détecté !");
                  NSAssert(NO, @"Zobrist corrompu");
               }
         #endif

         // Filtre de légalité
         if (![self IsKingInCheck:side board:board]) {
            legalMovesCount++;

            // ── LMR : conditions d'éligibilité ──────────────────
            /* Dans Negamax, les coups sont triés du meilleur au moins bon. Les premiers coups
            (TT move, captures gagnantes, killers) méritent une recherche pleine profondeur.
            Les coups tardifs dans la liste —les moins prometteurs— ont peu de chances d'être le
            meilleur coup. LMR parie sur ça : on les recherche à profondeur réduite. Si le score
            réduit dépasse alpha, on re-recherche à pleine profondeur pour confirmer. ------- */
            BOOL lmrEligible = !DISABLE_LMR                    // interrupteur de diagnostic
                            && (depth >= LMR_MIN_DEPTH)           // profondeur suffisante
                            && (moveIndex >= LMR_MOVE_THRESHOLD)  // coup tardif
                            && !m.isCapture                       // pas une capture
                            && !m.isPromotion                     // pas une promotion
                            && !inCheck;                          // pas en échec

            // ── Calcul de R ─────────────────────────────────────
            int R = 0;
            if (lmrEligible) {
                  R = (moveIndex >= LMR_LATE_MOVE) ? LMR_REDUCTION_2 : LMR_REDUCTION_1;
            }

            int score;

            // RECHERCHE RÉDUITE EN MODE LMR
            if (R > 0) {
               // ── Recherche réduite LMR ────────────────────────
               score = -[self NegamaxForSide:otherSide
                                       board:board
                                       depth:depth-1 - R // profondeur réduire de R (1 ou 2)
                                       alpha:-beta
                                        beta:-alpha
                                  inNullMove:NO
                                         ply:ply+1];


               // ── Re-recherche pleine profondeur si prometteur ─
               /* CORRECTION LMR/PVS : on re-recherche dès que le score réduit
               dépasse alpha, y compris en cas de fail-high (score >= beta).
               L'ancienne condition 'score < beta' oubliait de vérifier les
               coupures trouvées par la recherche réduite. */
               if (score > alpha) {
                  score = -[self NegamaxForSide:otherSide
                                          board:board
                                          depth:depth-1
                                          alpha:-beta
                                           beta:-alpha
                                     inNullMove:NO
                                            ply:ply+1];
               }
               // NSLog de contrôle du déclenchement du LMR
               // NSLog(@"🔻 LMR depth=%d moveIndex=%d R=%d", depth, moveIndex, R);
            }

            // RECHERCHE PLEINE PROFONDEUR (NEGAMAX STANDARD)
            else {
               // ── Recherche pleine profondeur coups prioritaires
               score = -[self NegamaxForSide:otherSide
                                       board:board
                                       depth:depth-1
                                       alpha:-beta
                                        beta:-alpha
                                  inNullMove:NO
                                         ply:ply+1];
            } // Brackett !?

            // ✅ LOG pour les coups suspects
            if (depth == NUMBER_MOVES_AHEAD) {  // Seulement au niveau racine
                NSLog(@"🎯 Coup %@ → score=%d", m, score);
            }

            if (score > alpha) {
               alpha = score;
               bestMove = m;  // ✨ Nouveau meilleur coup
            }
         }

         [board unmakeMove:m state:st];

         // ✅ Retirer la position de l'historique APRÈS unmakeMove
         historyCount = savedHistoryCount;

         // Incrémenter après chaque coup tenté (légal ou non)
         moveIndex++;

         #ifdef DEBUG_ZOBRIST
               uint64_t keyAfterUnmake = board->zobristKey;
               uint64_t z3 = recomputeZobrist(board);
               NSLog(@"⬅️ APRES unmakeMove %@ : hash=%llx (recalc=%llx) diff=%llx",
                     m, keyAfterUnmake, z3, keyAfterUnmake ^ z3);

               if (keyAfterUnmake != keyBefore) {
                  NSLog(@"💥 UNMAKE n'a pas restauré le hash !");
                  NSAssert(NO, @"unmakeMove ne restaure pas le hash");
               }
         #endif

         // Beta cutoff
         if (alpha >= beta) {
            // Killer Move : coup silencieux qui cause un cutoff
            if (!m.isCapture && !m.isPromotion && ply >= 0 && ply < MAX_PLY) {
               int sideIdx = (side == sideWhite)? 0 : 1;
               // Éviter les doublons
               BOOL alreadyKiller = (_killerMoves[ply][sideIdx][0] &&
                                     m.fromSquare == _killerMoves[ply][sideIdx][0].fromSquare &&
                                     m.toSquare   == _killerMoves[ply][sideIdx][0].toSquare);

               if (!alreadyKiller) {
                  _killerMoves[ply][sideIdx][1] = _killerMoves[ply][sideIdx][0];
                  _killerMoves[ply][sideIdx][0] = m;
               }
               // ✅ AJOUT : History Heuristic
               historyTable[sideIdx][m.fromSquare % 8][m.fromSquare / 8]
                           [m.toSquare % 8][m.toSquare / 8] += depth * depth;
               // depth² : les cutoffs à grande profondeur valent plus

            }
            break;
         }

      } // Sortie de boucle for de Recherche Principale

      /* Détection du mat/pat réelle : si aucun coup n'était légal, le camp au
      trait est mat (s'il était en échec) ou pat (sinon). On stocke le score
      exact dans la TT et on renvoie immédiatement. */
      if (legalMovesCount == 0) {
         int finalScore = inCheck ? (-MATE_SCORE + ply) : 0;
         [self.transpositionTable store:board->zobristKey
                                  score:scoreToTT(finalScore, ply)
                                  depth:depth
                               nodeType:TT_EXACT
                               bestMove:nil];
         return finalScore;
      }

      #ifdef DEBUG_ZOBRIST
         NSAssert(board->zobristKey == keyEntry,
                  @"Zobrist corrompu : sortie Negamax normale");
      #endif

      /* Bloc suspecté de bug, commenté
      // ── FILTRE PIÈCE SUSPENDUE POST-COUP ─────────────────────────
      // Si le meilleur coup laisse une pièce majeure en prise,
      // pénaliser le score pour décourager ce coup à la racine.
      if (bestMove && depth >= 2 && !inCheck) {
          static const int majorVal[7] = { 0, 0, 337, 365, 477, 1025, 0 };
          //  Ne surveiller que N, B, R, Q (pas pions ni roi)
          MoveState st = [board makeMove:bestMove];
          for (int x = 0; x < 8; x++) {
              for (int y = 0; y < 8; y++) {
                  Piece *p = board->pieceCase[x][y];
                  if (!p || majorVal[p.type] == 0) continue;
                  if (p.side != side) continue;  // nos pièces seulement
                  int sq = y * 8 + x;
                  Side enemy = (side == sideWhite) ? sideBlack : sideWhite;
                  BOOL attacked = [self IsSquareAttackedAtX:x Y:y
                                                     bySide:enemy Board:board];
                  BOOL defended = [self IsSquareDefended:sq bySide:side board:board];
                  if (attacked && !defended) {
                      alpha -= majorVal[p.type] / 2;
                  }
              }
          }
          [board unmakeMove:bestMove state:st];

      } Fin de bloc commenté */


      // ----------------------------------------------------------------------
      // 💾 STORE TT : Stocker le résultat dans la table
      TTNodeType nodeType;
      if (alpha <= alphaOrig) {
         // Fail-low : tous les coups <= alpha original
         nodeType = TT_UPPER_BOUND;
      }
      else if (alpha >= beta) {
         // Fail-high : cutoff (au moins un coup >= beta)
         nodeType = TT_LOWER_BOUND;
      }
      else {
         // PV node : score exact dans [alpha, beta]
         nodeType = TT_EXACT;
      }

      [self.transpositionTable store:board->zobristKey
                               score:scoreToTT(alpha, ply)
                               depth:depth
                            nodeType:nodeType
                            bestMove:bestMove];

      return alpha;

   } // !NegamaxForSide


   // ================================================================================================
   // MÉTHODE QuiescenceForSide
   // La quiescence est utilisée pour étendre la recherche sur les nœuds instables dans les arbres Minimax.
   // Elle permet de reporter l'évaluation jusqu'à ce que la position soit suffisamment stable pour être
   // évaluée statiquement, c'est-à-dire sans tenir compte de l'historique de la position ou des futurs moves.
   - (int)QuiescenceForSide:(Side)side
                      board:(ChessBoard *)board
                      alpha:(int)alpha
                       beta:(int)beta
                    qsDepth:(int)qsDepth
   {
      nodes++;

      #ifdef DEBUG_ZOBRIST
      uint64_t keyEntry = board->zobristKey;
      #endif

      Side otherSide = (side == sideWhite) ? sideBlack : sideWhite;

      BOOL inCheck = [self IsKingInCheck:side board:board];

      int standPat = -INF;

      // 1️⃣ Stand-pat uniquement hors échec
      if (!inCheck) {
         standPat = [self EvalBoardForSide:side board:board];

         if (standPat >= beta) {
            #ifdef DEBUG_ZOBRIST
            NSAssert(board->zobristKey == keyEntry,
                     @"Zobrist corrompu : QS stand-pat cutoff");
            #endif
            return standPat;  // fail-soft : retourner le score réel
         }
         if (standPat > alpha) alpha = standPat;
      }

      /* Score "fail-soft" : on conserve le meilleur score réellement trouvé,
      même s'il reste inférieur à alpha. Cela évite de renvoyer -SCORE_INF
      (ou alpha) dans certaines positions d'échec et de fabriquer ensuite des
      scores de mat aberrants. */
      int bestScore = standPat;

      // 2️⃣ Limite QS (mais jamais en échec)
      if (qsDepth >= QS_MAX_DEPTH && !inCheck) {
         #ifdef DEBUG_ZOBRIST
                  NSAssert(board->zobristKey == keyEntry,
                           @"Zobrist corrompu : QS stand-pat cutoff");
         #endif
         return bestScore;
      }

      // 3️⃣ Génération des coups
      NSMutableArray<Move *> *moves = [NSMutableArray arrayWithCapacity:32];

      if (inCheck) {
         [self GenMovesForSide:side board:board into:moves];
      } else {
         [self GenCapturForSide:side board:board into:moves];
      }

      /* TRI DES CAPTURES EN QUIESCENCE (MVV-LVA)
      On recherche d'abord les captures les plus rentables (grosse victime,
      petit attaquant). Cela produit beaucoup plus de coupures bêta et réduit
      fortement le nombre de nœuds visités. Le SEE n'est plus utilisé ici pour
      le tri : il reste réservé au filtrage des captures douteuses ci-dessous. */
      [self ScoreMovesList:moves board:board side:side depth:0 ply:0];
      [moves sortUsingComparator:^NSComparisonResult(Move *a, Move *b) {
         return (b.orderingScore - a.orderingScore); // ordre décroissant
      }];

      // 4️⃣ Boucle QS
      int legalCount = 0;
      for (Move *m in moves) {
         // 🔹 DELTA PRUNING
         if (!inCheck) {
            NSAssert(standPat != -INF, @"standPat non initialisé dans delta pruning");
            int gain = [self ValueOfPiece:m.capturedPiece.type];
            if (standPat + gain + DELTA_MARGIN < alpha)
               continue;
         }
         // 🔹 SEE FILTER
         if (!inCheck) {
            int see = [self SEEForMove:m board:board];
            if (see < 0)
               continue;
         }

         // Après ces filtres, on peut y aller
         MoveState st = [board makeMove:m];

         BOOL legal = ![self IsKingInCheck:side board:board];
         if (legal) {
            legalCount++;
            int score = -[self QuiescenceForSide:otherSide
                                           board:board
                                           alpha:-beta
                                            beta:-alpha
                                         qsDepth:qsDepth + 1];

            [board unmakeMove:m state:st];      // ← toujours ici, légal ou non

            if (score > bestScore) bestScore = score;
            if (score >= beta)  return score;   // fail-soft

            if (score > alpha)  alpha = score;

         } else {
            [board unmakeMove:m state:st];      // si en échec on annule le coup
         }
      }

      /* Cas particulier : si le camp au trait est en échec et qu'AUCUN coup
      légal n'existe, c'est un mat. Sans ce test, la quiescence renvoyait alpha
      (souvent -SCORE_INF), ce qui produisait des scores de mat aberrants
      (par exemple 200000 au lieu de ~100000). */
      if (inCheck && legalCount == 0) {
         return -MATE_SCORE + qsDepth;
      }

      #ifdef DEBUG_ZOBRIST
      NSAssert(board->zobristKey == keyEntry,
               @"Zobrist corrompu : QS return final");
      #endif

      return bestScore;

   } // !QuiescenceForSide


   // ================================================================================================
   // ================================================================================================
   // MÉTHODE ScoreMove - ÉVALUATION RAPIDE D'UN COUP
   // Utilise le principe MVV-LVA : "Most Valuable Victim - Least Valuable Attacker".
   // Autrement dit, on essaye d'abord de prendre une pièce chère avec une pièce bon marché.
   // Cette méthode n'utilise plus le SEE : le SEE est coûteux et reste réservé à la quiescence.
   -(int)ScoreMove:(Move *)move
              board:(ChessBoard *)board
               side:(Side)side
              depth:(int)depth
   {
      int score = 0;

      // On privilégie les informations déjà portées par le coup. Si elles manquent
      // (par exemple un coup reconstruit depuis la table de transposition), on
      // retrouve les pièces directement sur le plateau.
      Piece *captured = move.capturedPiece;
      if (!captured) {
         captured = board->pieceCase[SQ_X(move.toSquare)][SQ_Y(move.toSquare)];
      }
      Piece *moving = move.movingPiece;
      if (!moving) {
         moving = board->pieceCase[SQ_X(move.fromSquare)][SQ_Y(move.fromSquare)];
      }

      // 1. CAPTURES : score principal basé sur la valeur de la victime et de l'attaquant.
      if (captured && captured.type != Invalide) {
         int victimValue   = [self ValueOfPiece:captured.type];
         int attackerValue = [self ValueOfPiece:moving.type];

         score = 10000 + (victimValue * 10) - attackerValue;

         // Une capture-promotion est encore plus intéressante : elle gagne la pièce
         // capturée ET transforme le pion en pièce puissante.
         if (move.isPromotion) {
            score += 1000 + [self ValueOfPiece:move.promotionType];
         }
      }

      // 2. COUPS CALMES : history heuristic puis petit bonus positionnel.
      else {
         int sideIdx = (side == sideWhite) ? 0 : 1;
         int fx = SQ_X(move.fromSquare);
         int fy = SQ_Y(move.fromSquare);
         int tx = SQ_X(move.toSquare);
         int ty = SQ_Y(move.toSquare);

         int historyScore = historyTable[sideIdx][fx][fy][tx][ty];
         if (historyScore > 0) {
            score = 5000 + MIN(historyScore, 4000);
         } else {
            // À défaut d'historique, favoriser légèrement les cases centrales.
            int distFromCenter = abs(3 - tx) + abs(3 - ty);
            score = (8 - distFromCenter) * 2;
         }
      }

      return score;
   } // !ScoreMove


   // ================================================================================================
   // MÉTHODE ScoreMovesList - ÉVALUATION D'UNE LISTE DE COUPS
   // Le tri général n'appelle plus le SEE (trop coûteux à chaque nœud) :
   //   - captures : MVV-LVA ;
   //   - coups calmes : killers indexés par ply, history heuristic, petits bonus.
   - (void)ScoreMovesList:(NSArray<Move *> *)moves
                    board:(ChessBoard *)board
                     side:(Side)side
                    depth:(int)depth
                      ply:(int)ply
   {
      int sideIdx = (side == sideWhite)? 0 : 1;

      for (Move *m in moves) {

         int score = 0;

         if (m.isCapture) {
            // MVV-LVA : grosse victime d'abord, petit attaquant ensuite.
            int victimValue   = [self ValueOfPiece:m.capturedPiece.type];
            int attackerValue = [self ValueOfPiece:m.movingPiece.type];
            score = 10000 + (victimValue * 10) - attackerValue;

            if (m.isPromotion) {
               score += 1000 + [self ValueOfPiece:m.promotionType];
            }
         }
         else {
            // Killer 1 (indexé par ply, conservé entre les itérations)
            if (ply >= 0 && ply < MAX_PLY &&
                _killerMoves[ply][sideIdx][0] &&
                m.fromSquare == _killerMoves[ply][sideIdx][0].fromSquare &&
                m.toSquare   == _killerMoves[ply][sideIdx][0].toSquare) {
               score += 9000;
            }
            // Killer 2
            else if (ply >= 0 && ply < MAX_PLY &&
                     _killerMoves[ply][sideIdx][1] &&
                     m.fromSquare == _killerMoves[ply][sideIdx][1].fromSquare &&
                     m.toSquare   == _killerMoves[ply][sideIdx][1].toSquare) {
               score += 8000;
            }

            // History heuristic
            int hx = SQ_X(m.fromSquare);
            int hy = SQ_Y(m.fromSquare);
            int tx = SQ_X(m.toSquare);
            int ty = SQ_Y(m.toSquare);
            int historyScore = historyTable[sideIdx][hx][hy][tx][ty];
            if (historyScore > 0) {
               score += MIN(historyScore, 4000);
            }

            // 🎯 Coups calmes intéressants
            if (m.movingPiece.type == Cava || m.movingPiece.type == Fou)
               score += 100;  // développement

            if (m.givesCheck) score += 200;

            if (m.isCastling) score += 300;

            // Une promotion calme est déjà très forte.
            if (m.isPromotion) score += 900 + [self ValueOfPiece:m.promotionType];
         }

         m.orderingScore = score;
      }
   } // !ScoreMovesList




   // ================================================================================================
   // MÉTHODE FilterCaptures - FILTRAGE DES CAPTURES POUR QUIESCENCE SEARCH
   // NOUVELLE MÉTHODE pour optimiser le QS
   // Ne conserve que les coups qui sont des captures, car ce sont les coups "tactiques"
   // qui peuvent changer drastiquement l'évaluation d'une position
   -(NSSet *)FilterCaptures:(NSSet *)moves from:(Side)side board:(ChessBoard *)board
   {
      NSMutableSet *captures = [[NSMutableSet alloc] init];

      for (Move *move in moves) {
         Piece *captured = [board pieceAtPos:move.dest];

         /* Vérifier qu'il y a bien une pièce adverse à  la destination */
         if (captured && captured.type != Invalide && captured.side != side) {
            [captures addObject:move];
         }
      }

      return captures;
   }


   // ================================================================================================
   // MÉTHODE EvalBoardForSide évaluant la qualité d'une situation de board pour un camp donné
   // CRITÈRES D'ÉVALUATION :
   // - Matériel : Valeur brute des pièces (base)
   // - Position : Bonus positionnel (via tables PeSTO)
   // - Sécurité : Le roi est-il en sécurité ?
   // - Structure : Les pions sont-ils bien organisés ?
   // - Mobilité : Combien de coups possibles ?
   // - Développement : Les pièces sont-elles actives ?
   // ================================================================================================
   // Petit compteur de mobilité "légère".
   // Il compte les déplacements pseudo-légaux d'une pièce SANS créer d'objet Move
   // et SANS allouer de tableau. C'est cette fonction qui remplace l'ancien appel
   // à GenMovesForSide (qui allouait des dizaines d'objets à chaque évaluation).
   static int CountMobilityForPiece(ChessBoard *board, int x, int y, Piece *p)
   {
      int count = 0;

      switch (p.type) {

         case Pion: {
            int dir = (p.side == sideWhite) ? 1 : -1;
            int ny = y + dir;

            if (ny >= 0 && ny < 8) {
               // Avance simple.
               if (!board->pieceCase[x][ny]) {
                  count++;
                  // Avance double depuis la case de départ.
                  int startRank = (p.side == sideWhite) ? 1 : 6;
                  if (y == startRank && !board->pieceCase[x][y + 2 * dir]) {
                     count++;
                  }
               }

               // Captures diagonales.
               for (int dx = -1; dx <= 1; dx += 2) {
                  int nx = x + dx;
                  if (nx < 0 || nx >= 8) continue;
                  Piece *target = board->pieceCase[nx][ny];
                  if (target && target.side != p.side && target.type != Roi) {
                     count++;
                  }
               }
            }

            // Prise en passant.
            if (board->enPassantFile != -1) {
               int epRank = (p.side == sideWhite) ? 4 : 3;
               if (y == epRank && abs(x - board->enPassantFile) == 1) {
                  Piece *cap = board->pieceCase[board->enPassantFile][y];
                  if (cap && cap.type == Pion && cap.side != p.side) {
                     count++;
                  }
               }
            }
            break;
         }

         case Cava: {
            for (int i = 0; i < 8; i++) {
               int nx = x + knightOffsets[i][0];
               int ny = y + knightOffsets[i][1];
               if (nx < 0 || nx >= 8 || ny < 0 || ny >= 8) continue;
               Piece *target = board->pieceCase[nx][ny];
               if (!target || (target.side != p.side && target.type != Roi)) count++;
            }
            break;
         }

         case Fou:
         case Tour:
         case Dame: {
            const int (*dirs)[2];
            int dirCount;
            if (p.type == Fou) {
               dirs = bishopDirs; dirCount = 4;
            } else if (p.type == Tour) {
               dirs = rookDirs; dirCount = 4;
            } else {
               dirs = queenDirs; dirCount = 8;
            }

            for (int d = 0; d < dirCount; d++) {
               int nx = x + dirs[d][0];
               int ny = y + dirs[d][1];
               while (nx >= 0 && nx < 8 && ny >= 0 && ny < 8) {
                  Piece *target = board->pieceCase[nx][ny];
                  if (!target) {
                     count++;
                  } else {
                     if (target.side != p.side && target.type != Roi) count++;
                     break; // une pièce bloque la suite de la direction
                  }
                  nx += dirs[d][0];
                  ny += dirs[d][1];
               }
            }
            break;
         }

         case Roi: {
            for (int dx = -1; dx <= 1; dx++) {
               for (int dy = -1; dy <= 1; dy++) {
                  if (dx == 0 && dy == 0) continue;
                  int nx = x + dx;
                  int ny = y + dy;
                  if (nx < 0 || nx >= 8 || ny < 0 || ny >= 8) continue;
                  Piece *target = board->pieceCase[nx][ny];
                  if (!target || (target.side != p.side && target.type != Roi)) count++;
               }
            }
            // Le roque n'est volontairement pas compté ici : il faudrait tester
            // les cases attaquées, ce qui coûterait plus cher que le bonus gagné.
            break;
         }

         default:
            break;
      }

      return count;
   }


   // ================================================================================================
   // MÉTHODE EvalBoardForSide évaluant la qualité d'une situation de board pour un camp donné
   // CRITÈRES D'ÉVALUATION :
   // - Matériel : Valeur brute des pièces (base)
   // - Position : Bonus positionnel (via tables PeSTO)
   // - Sécurité : Le roi est-il en sécurité ?
   // - Structure : Les pions sont-ils bien organisés ?
   // - Mobilité : Combien de coups possibles ?
   // - Développement : Les pièces sont-elles actives ?
   //
   // OPTIMISATION MAJEURE :
   // l'ancienne version faisait plusieurs balayages complets du plateau, puis
   // appelait la génération de coups (avec allocations) pour la mobilité.
   // Ici, tout est calculé en UN SEUL passage sur les 64 cases : matériel,
   // PeSTO, phase, développement, pions, rois, mobilité et liste des pièces.
   // Les traitements de structure de pions et de sécurité du roi réutilisent
   // ensuite ces informations, sans rescanner l'échiquier.
   -(int)EvalBoardForSide:(Side)side
                    board:(ChessBoard *)board
   {
      // Index internes : 0 = Blancs, 1 = Noirs.
      int mg[2] = {0, 0};
      int eg[2] = {0, 0};
      int development[2] = {0, 0};
      int mobility[2] = {0, 0};

      int kingX[2] = {-1, -1};
      int kingY[2] = {-1, -1};

      // Pour chaque camp et chaque colonne : nombre de pions, pion le plus avancé.
      int pawnCount[2][8] = {{0}};
      int pawnHighest[2][8];   // y maximal (utile pour les pions Blancs)
      int pawnLowest[2][8];    // y minimal (utile pour les pions Noirs)
      for (int s = 0; s < 2; s++) {
         for (int f = 0; f < 8; f++) {
            pawnHighest[s][f] = -1;
            pawnLowest[s][f]  =  8;
         }
      }

      // Liste compacte des pièces, réutilisée pour les pièces suspendues et les tours.
      int pieceCount[2] = {0, 0};
      int pieceX[2][16];
      int pieceY[2][16];
      PieceType pieceType[2][16];

      int knights = 0, bishops = 0, rooks = 0, queens = 0;

      // ── PASSE UNIQUE SUR LE PLATEAU ────────────────────────────────────────
      for (int x = 0; x < 8; x++) {
         for (int y = 0; y < 8; y++) {
            Piece *piece = board->pieceCase[x][y];
            if (!piece || piece.type == Invalide) continue;

            int s = (piece.side == sideWhite) ? 0 : 1;
            int sq = y * 8 + x;
            int type = (int)piece.type;

            // Matériel + tables positionnelles PeSTO.
            mg[s] += PeSTO_PieceValueMG[type] + PeSTO_LookupMG(type, sq, s);
            eg[s] += PeSTO_PieceValueEG[type] + PeSTO_LookupEG(type, sq, s);

            // Comptage pour la phase.
            switch (piece.type) {
               case Cava: knights++; break;
               case Fou:  bishops++; break;
               case Tour: rooks++;   break;
               case Dame: queens++;  break;
               default: break;
            }

            // Développement des pièces mineures.
            if (piece.type == Cava || piece.type == Fou) {
               if (piece.side == sideWhite && y > 0) development[0] += 5;
               if (piece.side == sideBlack && y < 7) development[1] += 5;
            }

            // Malus Dame sortie trop tôt (comportement conservé).
            if (piece.type == Dame && board->nbEntiers < 10) {
               if (piece.side == sideWhite && y > 1) mg[0] -= 10;
               if (piece.side == sideBlack && y < 6) mg[1] -= 10;
            }

            // Informations sur les pions.
            if (piece.type == Pion) {
               pawnCount[s][x]++;
               if (y > pawnHighest[s][x]) pawnHighest[s][x] = y;
               if (y < pawnLowest[s][x])  pawnLowest[s][x]  = y;
            }

            // Position des rois.
            if (piece.type == Roi) {
               kingX[s] = x;
               kingY[s] = y;
            }

            // Mobilité légère, sans allocation.
            mobility[s] += CountMobilityForPiece(board, x, y, piece);

            // Mémorisation de la pièce pour les traitements ultérieurs.
            if (pieceCount[s] < 16) {
               int i = pieceCount[s]++;
               pieceX[s][i] = x;
               pieceY[s][i] = y;
               pieceType[s][i] = piece.type;
            }
         }
      }

      // ── Interpolation de phase et score matériel/positionnel ───────────────
      int phase = PeSTO_GamePhase(knights, bishops, rooks, queens);
      self.lastPhase = phase;  // exposé pour les logs et les tests
      BOOL isEndGame = (phase < 128);

      int evalWhitePOV = PeSTO_Interpolate(mg[0], eg[0], phase)
                       - PeSTO_Interpolate(mg[1], eg[1], phase);

      // ── STRUCTURE DE PIONS ─────────────────────────────────────────────────
      // Pions doublés, isolés et passés. Toutes les données viennent de la passe unique.
      for (int x = 0; x < 8; x++) {

         int wc = pawnCount[0][x];
         int bc = pawnCount[1][x];

         // Pions doublés.
         if (wc > 1) evalWhitePOV += (wc - 1) * -20;
         if (bc > 1) evalWhitePOV -= (bc - 1) * -20;

         // Pions Blancs : passés et isolés.
         if (wc == 1) {
            int y = pawnHighest[0][x];

            if (y >= 3) {
               BOOL isPassed = YES;
               for (int adjX = MAX(0, x - 1); adjX <= MIN(7, x + 1); adjX++) {
                  if (pawnHighest[1][adjX] >= y) { isPassed = NO; break; }
               }
               if (isPassed) {
                  int baseBonus = 20 + (y * 10);
                  int egBonus   = 40 + (y * 20);
                  evalWhitePOV += PeSTO_Interpolate(baseBonus, egBonus, phase);
               }
            }

            BOOL hasLeftSupport  = (x > 0 && pawnCount[0][x - 1] > 0);
            BOOL hasRightSupport = (x < 7 && pawnCount[0][x + 1] > 0);
            if (!hasLeftSupport && !hasRightSupport) {
               evalWhitePOV -= PeSTO_Interpolate(15, 25, phase);
            }
         }

         // Pions Noirs : passés et isolés.
         if (bc == 1) {
            int y = pawnLowest[1][x];

            if (y <= 4) {
               BOOL isPassed = YES;
               for (int adjX = MAX(0, x - 1); adjX <= MIN(7, x + 1); adjX++) {
                  if (pawnLowest[0][adjX] <= y) { isPassed = NO; break; }
               }
               if (isPassed) {
                  int advance = 7 - y;
                  int baseBonus = 20 + (advance * 10);
                  int egBonus   = 40 + (advance * 20);
                  evalWhitePOV -= PeSTO_Interpolate(baseBonus, egBonus, phase);
               }
            }

            BOOL hasLeftSupport  = (x > 0 && pawnCount[1][x - 1] > 0);
            BOOL hasRightSupport = (x < 7 && pawnCount[1][x + 1] > 0);
            if (!hasLeftSupport && !hasRightSupport) {
               evalWhitePOV += PeSTO_Interpolate(15, 25, phase);
            }
         }
      }

      // ── DÉVELOPPEMENT ET MOBILITÉ ──────────────────────────────────────────
      evalWhitePOV += development[0] - development[1];
      evalWhitePOV += (mobility[0] - mobility[1]) * 2;

      // ── SÉCURITÉ DU ROI ────────────────────────────────────────────────────
      for (int s = 0; s < 2; s++) {
         if (kingX[s] < 0 || kingY[s] < 0) continue;

         int kx = kingX[s];
         int ky = kingY[s];
         int sign = (s == 0) ? 1 : -1;  // +1 pour les Blancs, -1 pour les Noirs

         if (!isEndGame) {
            BOOL isOnEdge   = (kx == 0 || kx == 7 || ky == 0 || ky == 7);
            BOOL isInCorner = ((kx <= 1 || kx >= 6) && (ky == 0 || ky == 7));

            if (!isOnEdge) {
               evalWhitePOV += sign * -120;  // roi au centre en milieu de partie
            } else if (!isInCorner) {
               evalWhitePOV += sign * -40;   // roi sur le bord mais pas dans un coin
            }
         }

         // Bouclier de pions devant le roi sur sa rangée de départ.
         int shield = 0;
         if (s == 0 && ky == 0) {
            for (int dx = -1; dx <= 1; dx++) {
               int checkX = kx + dx;
               if (checkX < 0 || checkX >= 8) continue;
               Piece *pawn = board->pieceCase[checkX][1];
               if (pawn && pawn.type == Pion && pawn.side == sideWhite) shield += 40;
            }
         } else if (s == 1 && ky == 7) {
            for (int dx = -1; dx <= 1; dx++) {
               int checkX = kx + dx;
               if (checkX < 0 || checkX >= 8) continue;
               Piece *pawn = board->pieceCase[checkX][6];
               if (pawn && pawn.type == Pion && pawn.side == sideBlack) shield += 40;
            }
         }
         evalWhitePOV += sign * shield;
      }

      // Roi actif en finale : on utilise directement les positions mémorisées.
      if (isEndGame && kingX[0] >= 0 && kingX[1] >= 0) {
         int kingDist   = abs(kingX[0] - kingX[1]) + abs(kingY[0] - kingY[1]);
         int wCenterDist = abs(kingX[0] - 3) + abs(kingY[0] - 3);
         int bCenterDist = abs(kingX[1] - 3) + abs(kingY[1] - 3);

         if (evalWhitePOV > 100) {
            evalWhitePOV -= kingDist * 4;    // rapprocher les rois
            evalWhitePOV += bCenterDist * 6; // punir le roi noir au bord
            evalWhitePOV -= wCenterDist * 2; // encourager le roi blanc au centre

            // Le roi noir perdant est poussé vers le centre (comportement conservé).
            int centerBonus = (4 - abs(kingX[1] - 3)) + (4 - abs(kingY[1] - 3));
            evalWhitePOV += centerBonus * 3;
         } else if (evalWhitePOV < -100) {
            evalWhitePOV += kingDist * 4;
            evalWhitePOV -= wCenterDist * 6;
            evalWhitePOV += bCenterDist * 2;

            int centerBonus = (4 - abs(kingX[0] - 3)) + (4 - abs(kingY[0] - 3));
            evalWhitePOV -= centerBonus * 3;
         }
      }

      // ── PIONS EN AVANT-DERNIÈRE RANGÉE ─────────────────────────────────────
      for (int x = 0; x < 8; x++) {
         Piece *pionB = board->pieceCase[x][6];
         if (pionB && pionB.type == Pion && pionB.side == sideWhite) {
            evalWhitePOV += 400;
         }
         Piece *pionN = board->pieceCase[x][1];
         if (pionN && pionN.type == Pion && pionN.side == sideBlack) {
            evalWhitePOV -= 400;
         }
      }

      // ── BONUS ROQUE (milieu de partie) ─────────────────────────────────────
      if (!isEndGame) {
         for (int s = 0; s < 2; s++) {
            if (kingX[s] < 0) continue;

            int sign     = (s == 0) ? 1 : -1;
            int homeY    = (s == 0) ? 0 : 7;
            Side kingSide = (s == 0) ? sideWhite : sideBlack;

            BOOL castledKS = (kingX[s] == 6 && kingY[s] == homeY);
            BOOL castledQS = (kingX[s] == 2 && kingY[s] == homeY);
            BOOL kingOnE   = (kingX[s] == 4 && kingY[s] == homeY);

            BOOL canCastleK = (s == 0) ? ((board->castlingRights & 0b0001) != 0)
                                       : ((board->castlingRights & 0b0100) != 0);
            BOOL canCastleQ = (s == 0) ? ((board->castlingRights & 0b0010) != 0)
                                       : ((board->castlingRights & 0b1000) != 0);

            if (castledKS || castledQS) {
               evalWhitePOV += sign * 40;
            }
            else if (kingOnE && (canCastleK || canCastleQ)) {
               BOOL kingsideFree  = !board->pieceCase[5][homeY] &&
                                    !board->pieceCase[6][homeY];
               BOOL queensideFree = !board->pieceCase[1][homeY] &&
                                    !board->pieceCase[2][homeY] &&
                                    !board->pieceCase[3][homeY];

               Piece *rookK = board->pieceCase[7][homeY];
               Piece *rookQ = board->pieceCase[0][homeY];
               BOOL rookKIntact = (rookK && rookK.type == Tour &&
                                   rookK.side == kingSide && rookK.numMoves == 0);
               BOOL rookQIntact = (rookQ && rookQ.type == Tour &&
                                   rookQ.side == kingSide && rookQ.numMoves == 0);

               BOOL canActuallyCastle = (canCastleK && kingsideFree && rookKIntact) ||
                                        (canCastleQ && queensideFree && rookQIntact);

               evalWhitePOV += sign * (canActuallyCastle ? 30 : -40);
            }
            else {
               evalWhitePOV += sign * -80;  // droit perdu ou roi déjà déplacé
            }
         }
      }

      // ── PIÈCES SUSPENDUES ──────────────────────────────────────────────────
      // On parcourt la liste des pièces mémorisées lors de la passe unique,
      // au lieu de rescanner les 64 cases pour chaque camp.
      static const int hangVal[7] = { 0, 82, 337, 365, 477, 1025, 0 };
      // Rappel :                          P   N    B    R    Q     K

      for (int s = 0; s < 2; s++) {
         Side pieceSide  = (s == 0) ? sideWhite : sideBlack;
         Side attackSide = (s == 0) ? sideBlack : sideWhite;
         int  sign       = (s == 0) ? -1 : +1;

         for (int i = 0; i < pieceCount[s]; i++) {
            PieceType type = pieceType[s][i];
            if (type == Pion || type == Roi || type == Invalide) continue;

            int x = pieceX[s][i];
            int y = pieceY[s][i];
            int val = hangVal[type];

            int minAtk = [self minAttackerValue:x y:y bySide:attackSide board:board];
            if (minAtk == 0) continue;

            BOOL defended = [self IsSquareAttackedAtX:x Y:y
                                               bySide:pieceSide Board:board];
            int penalty = 0;

            if (!defended) {
               if (minAtk < val) {
                  penalty = -((val - minAtk) / 2);
               } else if (minAtk == val) {
                  penalty = -(val / 8);
               }
            } else {
               if (minAtk < val) {
                  penalty = -((val - minAtk) / 4);
               }
            }

            if (penalty != 0) evalWhitePOV += sign * penalty;
         }
      }

      // Assertion de sécurité pour le développement.
      NSAssert(abs(evalWhitePOV) < SCORE_INF,
               @"⚠️ Score suspect : %d", evalWhitePOV);

      /* CONVERSION FINALE POUR NEGAMAX :
       - Si 'side' = Blancs : retourner evalWhitePOV tel quel (positif = bon pour Blancs)
       - Si 'side' = Noirs  : retourner -evalWhitePOV (négatif devient positif)
      Ainsi Negamax reçoit toujours une évaluation positive = bon pour le camp qui joue. */
      return (side == sideWhite) ? evalWhitePOV : -evalWhitePOV;
   } // !EvalBoardForSide


   // ================================================================================================
   // MÉTHODE PossibleMovesForSide - GÉNÉRATION DES COUPS LÉGAUX
   -(NSSet *)PossibleMovesForSide:(Side)side board:(ChessBoard *)board
   {
      NSMutableArray *allMoves = [NSMutableArray arrayWithCapacity:64];
      [self GenMovesForSide:side board:board into:allMoves];

      NSMutableSet *legalMoves = [NSMutableSet set];

      for (Move *m in allMoves) {
         /* OPTIMISATION : on applique le coup puis on l'annule sur le MÊME plateau.
         L'ancienne version copiait entièrement l'échiquier pour chaque coup testé,
         ce qui allouait 64 objets Piece et une clé Zobrist à chaque fois.
         make/unmake est déjà involutif et restaure exactement l'état précédent. */
         MoveState st = [board makeMove:m];
         BOOL legal = ![self IsKingInCheck:side board:board];
         [board unmakeMove:m state:st];

         if (legal) {
            [legalMoves addObject:m];
         }
      }
      return legalMoves;

   } // !PossibleMovesForSide


   // ================================================================================================
   // MÉTHODE TestEchecFavSide - DÉTECTION ÉCHEC EN FAVEUR DE SIDE
   -(NSString *)TestEchecFavSide:(Side)side Board:(ChessBoard *)board
   {
       Side enemySide = (side == sideWhite) ? sideBlack : sideWhite;
       checkCount = 0;

      // Si le roi ennemi n'est pas en échec on sort en retournant une chaine vide
       if (![self IsKingInCheck:enemySide board:board]) {
           return @"";
       }

       // Sinon trouver le roi...
       Pos *kingPos = nil;
       for (int x = 0; x < 8; x++) {
           for (int y = 0; y < 8; y++) {
               Piece *p = board->pieceCase[x][y];
               if (p && p.type == Roi && p.side == enemySide) {
                   kingPos = [Pos posWithX:x y:y];
                   break;
               }
           }
           if (kingPos) break;
       }

       // ... et compter les attaquants distincts
       if (kingPos) {
           for (int x = 0; x < 8; x++) {
               for (int y = 0; y < 8; y++) {
                   Piece *piece = board->pieceCase[x][y];
                   if (piece && piece.side == side) {
                       // Appel du helper 'doesPieceAtX'
                       if ([self doesPieceAtX:x Y:y
                                attackSquareX:kingPos.x
                                            Y:kingPos.y
                                        board:board]) {
                           checkCount++;

                           if (checkCount >= 2) break;  // Pas besoin de chercher plus
                       }
                   }
               }
               if (checkCount >= 2) break;
           }
       }

       NSLog(@"🔍 Échec détecté, checkCount=%d", checkCount);
       return @"Echec";
   } // !TestEchecFavSide


   // ================================================================================================
   // MÉTHODE TestEchecRoiSide - VERSION RAPIDE DE LA DÉTECTION D'ÉCHEC
   -(BOOL)TestEchecRoiSide:(Side)side inBoard:(ChessBoard *)board
   {
      Side otherSide = (side == sideWhite)? sideBlack:sideWhite;

      for (int x = 0; x < 8; x++) {
         for (int y = 0; y < 8; y++) {
            Pos *pos = [Pos posWithX:x y:y];
            Piece *pieceAdv = [board piece_colX:x rangY:y];

            if (pieceAdv && pieceAdv.side == otherSide) {
               NSSet *PosAcceptees = [RuleBook PosLegalesForPiece:pieceAdv atPos:pos inBoard:board];

               for (Pos *possibleDest in PosAcceptees) {
                  Move *moveSideAdv = [[Move alloc] initWithStart:pos Dest:possibleDest];
                  Piece *piece = [board piece_colX:moveSideAdv.dest.x rangY:moveSideAdv.dest.y];

                  if (piece.type == Roi && piece.side == side) return YES;
               }
            }
         }
      }

      return NO;
   }


   // ================================================================================================
   // MÉTHODE HELPER :
   // Recherche et retourne le move d'attaque le moins couteux en matériel
   -(int)CheapestAttackValue:(Pos *)targetSquare
                      bySide:(Side)attackingSide
                     inBoard:(ChessBoard *)board
   {
      int cheapestValue = SCORE_INF;
      BOOL isAttacked = NO;

      int targetX = targetSquare.x;
      int targetY = targetSquare.y;

      // ✅ OPTIMISATION : Vérifier seulement les cases qui PEUVENT attaquer la cible

      // 1. PIONS (diagonales)
      int pawnDir = (attackingSide == sideWhite) ? 1 : -1;

      for (int dx = -1; dx <= 1; dx += 2) {  // -1 et +1
         int checkX = targetX + dx;
         int checkY = targetY - pawnDir;  // Direction inverse (le pion vient d'où ?)

         if (checkX >= 0 && checkX < 8 && checkY >= 0 && checkY < 8) {
            Piece *p = [board piece_colX:checkX rangY:checkY];
            if (p && p.type == Pion && p.side == attackingSide) {
               isAttacked = YES;
               if (100 < cheapestValue) cheapestValue = 100;
            }
         }
      }

      // Optimisation : si pion trouvé, inutile de chercher plus cher
      if (cheapestValue == 100) return 100;

      // 2. CAVALIERS (8 positions en L)
      static const int knightMoves[8][2] = {
         {-2, -1}, {-2, 1}, {-1, -2}, {-1, 2},
         {1, -2},  {1, 2},  {2, -1},  {2, 1}
      };

      for (int i = 0; i < 8; i++) {
         int checkX = targetX + knightMoves[i][0];
         int checkY = targetY + knightMoves[i][1];

         if (checkX >= 0 && checkX < 8 && checkY >= 0 && checkY < 8) {
            Piece *p = [board piece_colX:checkX rangY:checkY];
            if (p && p.type == Cava && p.side == attackingSide) {
               isAttacked = YES;
               if (300 < cheapestValue) cheapestValue = 300;
            }
         }
      }

      // 3. FOUS, TOURS, DAME (directions rayonnantes)
      static const int directions[8][2] = {
         {-1, -1}, {-1, 0}, {-1, 1}, {0, -1},
         {0, 1},   {1, -1}, {1, 0},  {1, 1}
      };

      for (int d = 0; d < 8; d++) {
         int dx = directions[d][0];
         int dy = directions[d][1];

         BOOL isDiagonal = (dx != 0 && dy != 0);
         BOOL isStraight = (dx == 0 || dy == 0);

         // Parcourir la direction jusqu'au bord ou une pièce
         for (int dist = 1; dist < 8; dist++) {
            int checkX = targetX + dx * dist;
            int checkY = targetY + dy * dist;

            if (checkX < 0 || checkX >= 8 || checkY < 0 || checkY >= 8) break;

            Piece *p = [board piece_colX:checkX rangY:checkY];

            if (p) {
               if (p.side == attackingSide) {
                  // Vérifier si cette pièce peut attaquer dans cette direction
                  if (p.type == Dame) {
                     isAttacked = YES;
                     if (900 < cheapestValue) cheapestValue = 900;
                  } else if (p.type == Tour && isStraight) {
                     isAttacked = YES;
                     if (500 < cheapestValue) cheapestValue = 500;
                  } else if (p.type == Fou && isDiagonal) {
                     isAttacked = YES;
                     if (300 < cheapestValue) cheapestValue = 300;
                  } else if (p.type == Roi && dist == 1) {
                     isAttacked = YES;
                     if (100000 < cheapestValue) cheapestValue = 100000;
                  }
               }
               break;  // Pièce bloque cette direction
            }
         }
      }

      return isAttacked ? cheapestValue : 0;
   }


   // ================================================================================================
   // SEE simplifié (Static Exchange Evaluation)
   // Objectif : estimer si une capture est rentable sans copier le plateau et sans
   // générer toutes les captures adverses. On utilise directement la fonction
   // 'minAttackerValue' qui trouve l'attaquant adverse le moins cher de la case visée.
   // C'est une approximation à un niveau, mais elle est très rapide et suffisante
   // comme filtre de la quiescence.
   - (int)SEEForMove:(Move *)move board:(ChessBoard *)board
   {
       int gain          = [self ValueOfPiece:move.capturedPiece.type];
       int attackerValue = [self ValueOfPiece:move.movingPiece.type];

       int tx = SQ_X(move.toSquare);
       int ty = SQ_Y(move.toSquare);
       Side otherSide = (move.movingPiece.side == sideWhite) ? sideBlack : sideWhite;

       // Valeur de la recapture adverse la moins chère sur la case d'arrivée.
       int minRecaptureValue = [self minAttackerValue:tx y:ty bySide:otherSide board:board];

       if (minRecaptureValue == 0) {
           // Aucune pièce adverse ne peut reprendre : la capture est un gain net.
           return gain;
       }

       // Si la recapture coûte moins cher que notre pièce, l'adversaire la jouera
       // et nous perdrons la différence. Sinon, il ne reprend pas.
       return gain - MAX(0, attackerValue - minRecaptureValue);
   } // !SEEForMove



   // ================================================================================================
   // Méthode retournant la valeur d'une pièce
   -(int)ValueOfPiece:(PieceType)p
   {
      switch (p) {
         case Pion       : return 100;     // valeur de base
         case Cava       : return 300;     // 3 Pions
         case Fou        : return 310;     // 3 Pions mais avec une préf. // Cava
         case Tour       : return 500;     // 5 Pions et moins que Fou + Cava
         case Dame       : return 900;     // 9 Pions et moins que 2 Tours
         case Roi        : return 20000;
         case Invalide   : return 0;
         default         : return 0;
      }
   }


   // ================================================================================================
   // Méthode permettant de détecter si le Roi 'side' est en échec
   -(BOOL)IsKingInCheck:(Side)side board:(ChessBoard *)board
   {
      // 1️⃣ Récupérer la position du roi depuis le cache du plateau.
      // Si le cache est incohérent (plateau modifié directement, FEN, etc.),
      // on le reconstruit une fois puis on continue normalement.
      int kx = board->kingX[side];
      int ky = board->kingY[side];
      Piece *king = nil;
      if (kx >= 0 && kx < 8 && ky >= 0 && ky < 8) {
         king = board->pieceCase[kx][ky];
      }
      if (!king || king.type != Roi || king.side != side) {
         [board recomputeKingSquares];
         kx = board->kingX[side];
         ky = board->kingY[side];
      }

      if (kx < 0 || ky < 0) {
         NSAssert(NO, @"IsKingInCheck: roi introuvable");
         return NO;
      }

      Side enemy = (side == sideWhite) ? sideBlack : sideWhite;

      // 2️⃣ Menace de Cavaliers
      static const int knightMoves[8][2] = {
         {1,2},{2,1},{-1,2},{-2,1},
         {1,-2},{2,-1},{-1,-2},{-2,-1}
      };

      for (int i = 0; i < 8; i++) {
         int nx = kx + knightMoves[i][0];
         int ny = ky + knightMoves[i][1];
         if (nx < 0 || nx > 7 || ny < 0 || ny > 7) continue;   // On passe à l'itération suivante du 'for'

         Piece *p = board->pieceCase[nx][ny];
         if (p && p.side == enemy && p.type == Cava)
            return YES;
      }

      // 3️⃣ Menace de Pions
      int pawnDir = (enemy == sideWhite) ? 1 : -1;
      for (int dx = -1; dx <= 1; dx += 2) {
         int px = kx + dx;
         int py = ky - pawnDir;
         if (px < 0 || px > 7 || py < 0 || py > 7) continue;

         Piece *p = board->pieceCase[px][py];
         if (p && p.side == enemy && p.type == Pion)
            return YES;
      }

      // 4️⃣ Menaces de Fous /Dames (diagonales)
      for (int d = 0; d < 4; d++) {
         int dx = bishopDirs[d][0];
         int dy = bishopDirs[d][1];
         int x = kx + dx;
         int y = ky + dy;

         while (x >= 0 && x < 8 && y >= 0 && y < 8) {
            Piece *p = board->pieceCase[x][y];
            if (p) {
               if (p.side == enemy &&
                   (p.type == Fou || p.type == Dame))
                  return YES;
               break;
            }
            x += dx;
            y += dy;
         }
      }

      // 5️⃣ Menaces de Tours /Dames (lignes droites)
      for (int d = 0; d < 4; d++) {
         int dx = rookDirs[d][0];
         int dy = rookDirs[d][1];
         int x = kx + dx;
         int y = ky + dy;

         while (x >= 0 && x < 8 && y >= 0 && y < 8) {
            Piece *p = board->pieceCase[x][y];
            if (p) {
               if (p.side == enemy &&
                   (p.type == Tour || p.type == Dame))
                  return YES;
               break;
            }
            x += dx;
            y += dy;
         }
      }

      // 6️⃣ Menace du Roi adverse (cases adjacentes)
      for (int dx = -1; dx <= 1; dx++) {
         for (int dy = -1; dy <= 1; dy++) {
            if (dx == 0 && dy == 0) continue;
            int x = kx + dx;
            int y = ky + dy;
            if (x < 0 || x > 7 || y < 0 || y > 7) continue;

            Piece *p = board->pieceCase[x][y];
            if (p && p.side == enemy && p.type == Roi)
               return YES;
         }
      }

      return NO;
   } // !IsKingInCheck



   // ================================================================================================
   // isRepetition détecte si une position a déjà été vue (répétition = nulle)
   // On limite volontairement l'examen aux 128 derniers demi-coups : au-delà,
   // la règle des 50 coups rend les répétitions anciennes sans intérêt, et cela
   // évite de parcourir tout l'historique à chaque nœud.
   -(BOOL)isRepetition:(uint64_t)zobristKey
   {
       int count = 0;
       int start = historyCount - 128;
       if (start < 0) start = 0;

       for (int i = start; i < historyCount; i++) {
           if (positionHistory[i] == zobristKey) {
               count++;
               if (count >= 2) {
                   // 3ème occurrence (2 dans l'historique + la position actuelle)
                   return YES;
               }
           }
       }
       return NO;
   }


   // ================================================================================================
   // Helper appelée par IsKingInCheck
   -(BOOL)doesPieceAtX:(int)px Y:(int)py
        attackSquareX:(int)tx Y:(int)ty
                board:(ChessBoard *)board
   {
       Piece *piece = board->pieceCase[px][py];
       if (!piece) return NO;

       int dx = tx - px;
       int dy = ty - py;
       int adx = abs(dx);
       int ady = abs(dy);

       switch (piece.type) {
           case Pion: {
               int dir = (piece.side == sideWhite) ? 1 : -1;
               // Pion attaque en diagonale
               return (dy == dir && adx == 1);
           }

           case Cava:
               return (adx == 2 && ady == 1) || (adx == 1 && ady == 2);

           case Fou:
               if (adx != ady) return NO;  // Pas diagonal
               // Vérifier qu'il n'y a pas d'obstacle
               return [self isPathClearFromX:px Y:py toX:tx Y:ty board:board];

           case Tour:
               if (dx != 0 && dy != 0) return NO;  // Pas droit
               return [self isPathClearFromX:px Y:py toX:tx Y:ty board:board];

           case Dame:
               // Diagonal OU droit
               if (adx == ady || dx == 0 || dy == 0) {
                   return [self isPathClearFromX:px Y:py toX:tx Y:ty board:board];
               }
               return NO;

           case Roi:
               return (adx <= 1 && ady <= 1);

           default:
               return NO;
       }
   }


   // ================================================================================================
   // Helper pour vérifier le chemin, appelée par 'doesPieceAtX', elle-même appelée par 'IsKingInCheck'
   -(BOOL)isPathClearFromX:(int)fx Y:(int)fy toX:(int)tx Y:(int)ty board:(ChessBoard *)board
   {
       int dx = (tx > fx) ? 1 : (tx < fx) ? -1 : 0;
       int dy = (ty > fy) ? 1 : (ty < fy) ? -1 : 0;

       int x = fx + dx;
       int y = fy + dy;

       while (x != tx || y != ty) {
           if (board->pieceCase[x][y]) return NO;  // Obstacle
           x += dx;
           y += dy;
       }

       return YES;
   }


   // ================================================================================================
   // MÉTHODE D'ÉVALUATION D'UN BONUS DE MOBILITÉ, PRIS EN COMPTE DANS 'EVALBOARDFORSIDE'
   -(int)EvaluateMobility:(ChessBoard *)board
   {
      int whiteMobility = [self CountPseudoLegalMovesForSide:sideWhite board:board];
      int blackMobility = [self CountPseudoLegalMovesForSide:sideBlack board:board];

      /* Coefficient : ajuster sa valeur après tests en situation :
       - 2 peut être considéré commen subtil (priorité au matériel et aux positions),
       - 5 comme modéré (valeur conseillée pour débuter),
       - 10 comme agressif (favorise les positions ouvertes) */
      int mobilityBonus = (whiteMobility - blackMobility) * 2;

      // ✅ LOG temporaire pour observer
      //NSLog(@"📊 Mobilité: W=%d, B=%d, bonus=%+d", whiteMobility, blackMobility, mobilityBonus);

      return mobilityBonus;
   }

   // ================================================================================================
   // MÉTHODE UTILISÉE DANS L'ÉVALUATION DE LA MOBILITÉ
   // COMPTAGE RAPIDE DES COUPS PSEUDO-LÉGAUX (sans vérifier l'échec au roi)
   -(int)CountPseudoLegalMovesForSide:(Side)side board:(ChessBoard *)board
   {
      NSMutableArray *moves = [NSMutableArray array];
      [self GenMovesForSide:side board:board into:moves];
      return (int)moves.count;
   }


   // ================================================================================================
   // Helper pour Pions passés en Partie 2
   -(int)pawnsInColumn:(int)col side:(Side)side board:(ChessBoard *)board {
       int count = 0;
       for (int y = 0; y < 8; y++) {
           Piece *p = board->pieceCase[col][y];
           if (p && p.type == Pion && p.side == side) count++;
       }
       return count;
   }


   // ================================================================================================
   // Méthode isSeenBefore - Retourne YES si la position a déjà été vue au moins une fois
   // (utilisé pour invalider le score TT, plus strict que isRepetition)
   -(BOOL)isSeenBefore:(uint64_t)zobristKey {
       for (int i = 0; i < historyCount; i++) {
           if (positionHistory[i] == zobristKey) return YES;
       }
       return NO;
   }


   // ================================================================================================
   // Retourne la valeur PeSTO de la pièce adverse la moins chère
   // pouvant capturer la case (x,y). Retourne 0 si aucun attaquant.
   -(int)minAttackerValue:(int)x y:(int)y bySide:(Side)side board:(ChessBoard *)board
   {
       static const int val[7] = { 0, 82, 337, 365, 477, 1025, 20000 };
       int minVal = 0;

       // ── Pions ────────────────────────────────────────────────────
       int pawnDir = (side == sideWhite) ? -1 : 1;
       for (int dx = -1; dx <= 1; dx += 2) {
           int px = x + dx;
           int py = y + pawnDir;
           if (px < 0 || px > 7 || py < 0 || py > 7) continue;
           Piece *p = board->pieceCase[px][py];
           if (p && p.side == side && p.type == Pion) {
               if (minVal == 0 || val[Pion] < minVal) minVal = val[Pion];
           }
       }

       // ── Cavaliers ────────────────────────────────────────────────
       static const int kn[8][2] = {{1,2},{2,1},{-1,2},{-2,1},
                                     {1,-2},{2,-1},{-1,-2},{-2,-1}};
       for (int i = 0; i < 8; i++) {
           int nx = x + kn[i][0], ny = y + kn[i][1];
           if (nx < 0 || nx > 7 || ny < 0 || ny > 7) continue;
           Piece *p = board->pieceCase[nx][ny];
           if (p && p.side == side && p.type == Cava) {
               if (minVal == 0 || val[Cava] < minVal) minVal = val[Cava];
           }
       }

       // ── Fous + Dame (diagonales) ─────────────────────────────────
       static const int bDirs[4][2] = {{1,1},{1,-1},{-1,1},{-1,-1}};
       for (int d = 0; d < 4; d++) {
           int nx = x + bDirs[d][0], ny = y + bDirs[d][1];
           while (nx >= 0 && nx < 8 && ny >= 0 && ny < 8) {
               Piece *p = board->pieceCase[nx][ny];
               if (p) {
                   if (p.side == side &&
                       (p.type == Fou || p.type == Dame)) {
                       int v = val[p.type];
                       if (minVal == 0 || v < minVal) minVal = v;
                   }
                   break;
               }
               nx += bDirs[d][0]; ny += bDirs[d][1];
           }
       }

       // ── Tours + Dame (lignes) ────────────────────────────────────
       static const int rDirs[4][2] = {{1,0},{-1,0},{0,1},{0,-1}};
       for (int d = 0; d < 4; d++) {
           int nx = x + rDirs[d][0], ny = y + rDirs[d][1];
           while (nx >= 0 && nx < 8 && ny >= 0 && ny < 8) {
               Piece *p = board->pieceCase[nx][ny];
               if (p) {
                   if (p.side == side &&
                       (p.type == Tour || p.type == Dame)) {
                       int v = val[p.type];
                       if (minVal == 0 || v < minVal) minVal = v;
                   }
                   break;
               }
               nx += rDirs[d][0]; ny += rDirs[d][1];
           }
       }

       // ── Roi ──────────────────────────────────────────────────────
       for (int dx = -1; dx <= 1; dx++) {
           for (int dy = -1; dy <= 1; dy++) {
               if (dx == 0 && dy == 0) continue;
               int nx = x + dx, ny = y + dy;
               if (nx < 0 || nx > 7 || ny < 0 || ny > 7) continue;
               Piece *p = board->pieceCase[nx][ny];
               if (p && p.side == side && p.type == Roi) {
                   if (minVal == 0 || val[Roi] < minVal) minVal = val[Roi];
               }
           }
       }

       return minVal;
   } // !minAttackerValue


   // ================================================================================================
   // Méthode privée searchRootMoves
   // Boucle racine factorisée pour l'Aspiration Windows, utilisée dans BMFS
   -(int)searchRootMoves:(NSMutableArray *)moves
                   board:(ChessBoard *)board
                    side:(Side)side
                   depth:(int)depth
                   alpha:(int)alpha
                    beta:(int)beta
             outBestMove:(Move **)outBestMove
   {
      int iterBestScore = -SCORE_INF - 1;
      *outBestMove = nil;

      for (Move *move in moves) {

         /* REPRISE DU CODE - Suppression du skip de répétition immédiate
         // Skip répétition immédiate
         if (self.lastIAMove &&
             move.fromSquare == self.lastIAMove.toSquare &&
             move.toSquare   == self.lastIAMove.fromSquare) {
            continue;
         } ----------------------------------------------------------- */

         int savedHistoryCount = historyCount;
         if (historyCount < MAX_GAME_LENGTH) {
            positionHistory[historyCount++] = board->zobristKey;
         }
         MoveState st = [board makeMove:move];

         // ✅ AJOUTER : vérifier si le coup adverse produit un Pat
         Side otherSide = (side == sideWhite)? sideBlack:sideWhite;
         NSMutableArray *opponentMoves = [NSMutableArray arrayWithCapacity:64];
         [self GenMovesForSide:otherSide board:board into:opponentMoves];
         BOOL isOpponentStalemate = (opponentMoves.count == 0 &&
                                     ![self IsKingInCheck:otherSide board:board]);
         if (isOpponentStalemate) {
             [board unmakeMove:move state:st];
             historyCount = savedHistoryCount;
             continue;  // Ignorer ce coup — il produit un Pat
         }

         int score = -[self NegamaxForSide:(side == sideWhite ? sideBlack : sideWhite)
                                     board:board
                                     depth:depth - 1
                                     alpha:-beta
                                      beta:-alpha
                                inNullMove:NO
                                       ply:1];

         [board unmakeMove:move state:st];
         historyCount = savedHistoryCount;

         if (score > iterBestScore) {
            iterBestScore = score;
            *outBestMove  = move;
         }
         if (score > alpha) alpha = score;
         if (alpha >= beta) break;
      }

      if (iterBestScore < 0)
         NSLog(@"💣 Attention 'iterBestScore' porte une valeur négative : %d",iterBestScore);

      return iterBestScore;

   } // !searchRootMoves


   // ================================================================================================
   // Méthode enregistrant le coup Joueur dans l'historique de partie, sachant que
   // le coup Joueur est réalisé dans l'UI (clics à la souris) et non dans BMFS
   -(void)recordMoveInGameHistory:(uint64_t)zobristKey {
       if (gameHistoryCount < MAX_GAME_LENGTH) {
           gameHistory[gameHistoryCount++] = zobristKey;
       }
   }


   // RAZ de l'historique de game
   -(void)resetGameHistory {
       gameHistoryCount = 0;
       memset(gameHistory, 0, sizeof(gameHistory));
   }


   // RAZ puis enregistrement de la position de départ
   -(void)resetGameHistoryWithPosition:(uint64_t)zobristKey {
       [self resetGameHistory];
       if (gameHistoryCount < MAX_GAME_LENGTH) {
           gameHistory[gameHistoryCount++] = zobristKey;
       }
   }


   // Tronque l'historique de partie après une ou plusieurs annulations
   -(void)truncateGameHistoryToCount:(int)count {
       if (count < 0) count = 0;
       if (count > MAX_GAME_LENGTH) count = MAX_GAME_LENGTH;
       gameHistoryCount = count;
       memset(gameHistory + gameHistoryCount, 0,
              (MAX_GAME_LENGTH - gameHistoryCount) * sizeof(uint64_t));
   }


   // Détecte la triple répétition dans la partie réelle.
   // La clé courante est déjà présente dans gameHistory (enregistrée après le
   // dernier coup joué) : compter 3 occurrences suffit donc à identifier la
   // troisième apparition de la même position, toutes pièces et trait compris.
   -(BOOL)isThreefoldRepetition:(uint64_t)zobristKey {
       int count = 0;
       for (int i = 0; i < gameHistoryCount; i++) {
           if (gameHistory[i] == zobristKey) {
               count++;
               if (count >= 3) return YES;
           }
       }
       return NO;
   }


@end


#ifdef DEBUG_ZOBRIST
   // FONCTION recalculant la clé Zobrist
   uint64_t recomputeZobrist(ChessBoard *board)
   {
       uint64_t key = 0;
       // 🔹 Pièces sur l’échiquier
       for (int x = 0; x < 8; x++) {
           for (int y = 0; y < 8; y++) {
               Piece *p = board->pieceCase[x][y];
               if (!p) continue;

               int sq = y * 8 + x;
               key ^= zobristPiece[p.side][p.type][sq];
           }
       }
       // 🔹 Side to move
       if (board->sideToMove == sideBlack) {
           key ^= zobristSide;
       }
       // 🔹 Droits de roque
       key ^= zobristCastle[board->castlingRights];
       // 🔹 En-passant
       if (board->enPassantFile != -1) {
           key ^= zobristEnPassant[board->enPassantFile];
       }
       return key;
   }
#endif


// ── Helpers à ajouter (par exemple en tête de Minimax.m) ──────────

static inline int scoreToTT(int score, int ply) {
    if (score >  MATE_SCORE - 200) return score + ply;  // mat pour nous
    if (score < -MATE_SCORE + 200) return score - ply;  // mat pour eux
    return score;
}

static inline int scoreFromTT(int score, int ply) {
    if (score >  MATE_SCORE - 200) return score - ply;
    if (score < -MATE_SCORE + 200) return score + ply;
    return score;
}
