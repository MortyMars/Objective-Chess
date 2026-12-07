// ChessConfig.h
// chess
// Created by MortyMars early 2026


#ifndef ChessConfig_h
#define ChessConfig_h

   // ==== FLAGS DE DEBUG =======================

   /*--------- LIGNE À COMMENTER /DÉCOMMENTER EN FONCTION DES BESOINS DE DEBUG ----------*/
   /*                                                                                    */
   //#define DEBUG_ZOBRIST 1   // DEBUG_ZOBRIST mis en place dans Negamax et Quiescence   /
   /*                                                                                    */
   /*-------------- FIN D'ACTIVATION /DÉSACTIVATION DE DEBUG_ZOBRIST --------------------*/

   // #define DEBUG_MOVE_GEN 1
   // #define DEBUG_EVALUATION 1
   // #define DEBUG_TT 1  // Pour plus tard !

   // ==== CONSTANTES DU MOTEUR =================
   #define DELTA_MARGIN 100   // Sécurité = 1 pion

   /* Interrupteurs de diagnostic, utiles pour comparer le moteur avec et sans
   une technique d'élagage. Ils sont à 0 par défaut (technique active).
   On peut les passer à 1 sur la ligne de commande de compilation :
      clang ... -DDISABLE_NULL_MOVE=1
   Cela permet de vérifier qu'une optimisation ne dégrade pas la qualité du jeu. */
   #ifndef DISABLE_NULL_MOVE
      #define DISABLE_NULL_MOVE 0
   #endif
   #ifndef DISABLE_LMR
      #define DISABLE_LMR 0
   #endif

   // ==== LOGGING ==============================
   #define LOG_EP(fmt, ...) NSLog(@"🟡 EP  " fmt, ##__VA_ARGS__)
   #define LOG_CASTLE(fmt, ...) NSLog(@"🏰 " fmt, ##__VA_ARGS__)
   #define LOG_PROMO(fmt, ...) NSLog(@"👑 " fmt, ##__VA_ARGS__)
   #define LOG_UNMAKE(fmt, ...) NSLog(@"↩️ UNMAKE " fmt, ##__VA_ARGS__)

#endif


// ==============================================
// TABLES DE TRANSPOSITION

//#define TT_SIZE (1 << 20)  // 1M entrées
//#define TT_ENABLED 1       // Activer/désactiver TT
