// TranspositionTable.m
// Chess
// Created by MortyMars early 2026


#import "TranspositionTable.h"
#import <stdlib.h>  // Pour malloc/free
#import <string.h>  // Pour memset

// ============================================================================
// Macros de debug
// ============================================================================
// #define DEBUG_TT  // Décommenter pour logs verbeux

#ifdef DEBUG_TT
    #define LOG_TT(...) NSLog(__VA_ARGS__)
#else
    #define LOG_TT(...)
#endif

// ============================================================================
// Constantes
// ============================================================================
#define TT_ENTRY_SIZE sizeof(TTEntry)  // 16 bytes par entrée

// Score invalide pour détection d'entrée vide
#define SCORE_NONE INT16_MIN


@implementation TranspositionTable

   // ==============================================================================
   // Initialisation
   - (instancetype)initWithSizeMB:(size_t)sizeMB {
       self = [super init];
       if (self) {
           // Calculer le nombre d'entrées
           size_t totalBytes = sizeMB * 1024 * 1024;
           numEntries = totalBytes / TT_ENTRY_SIZE;
           
           // Arrondir à la puissance de 2 inférieure pour masque efficace
           // Ex: si numEntries = 10000000, on prend 8388608 (2^23)
           size_t powerOf2 = 1;
           while (powerOf2 * 2 <= numEntries) {
               powerOf2 *= 2;
           }
           numEntries = powerOf2;
           indexMask = numEntries - 1;
           
           // Allouer la mémoire (alignée pour performance)
           table = (TTEntry *)calloc(numEntries, TT_ENTRY_SIZE);
           
           if (!table) {
               // Échec allocation mémoire
               return nil;
           }
           
           generation = 0;
           memset(&stats, 0, sizeof(TTStats));
           
           NSLog(@"✅ TranspositionTable créée :");
           NSLog(@"    - Taille demandée  : %zu MB", sizeMB);
           NSLog(@"    - Taille réelle    : %.2f MB", (numEntries * TT_ENTRY_SIZE) / (1024.0 * 1024.0));
           NSLog(@"    - Nombre d'entrées : %zu\n", numEntries);
       }
       return self;
      
   } // !initWithSizeMB


   // ==============================================================================
   // Deallocation
   -(void)dealloc {
       if (table) {
           free(table);
           table = NULL;
       }
   }

   
   // ==============================================================================
   // Calcul de l'index dans la table
   -(size_t)indexForKey:(uint64_t)key {
       // Utiliser les bits de poids fort pour meilleure distribution
       return (size_t)((key >> 32) & indexMask);
   }

   
   // ==============================================================================
   // Méthode d'encodage d'un Move
   // On stocke uniquement les deux cases (6 bits chacune) et le type de promotion
   // (4 bits). Les drapeaux capture/roque/e.p. ne sont pas nécessaires : le coup
   // récupéré depuis la TT sert seulement à l'ordonnancement, et il est comparé
   // aux coups réellement générés par leurs cases départ/arrivée.
   -(int16_t)encodeMove:(Move *)move {
       if (!move) return 0;
       
       int16_t encoded = 0;
       encoded |= (move.fromSquare & 0x3F);           // bits 0-5
       encoded |= ((move.toSquare & 0x3F) << 6);      // bits 6-11

       // 0 = pas une promotion ; 1 = Dame ; 2 = Tour ; 3 = Fou ; 4 = Cavalier.
       uint8_t promo = 0;
       if (move.isPromotion) {
          switch (move.promotionType) {
             case Dame: promo = 1; break;
             case Tour: promo = 2; break;
             case Fou:  promo = 3; break;
             case Cava: promo = 4; break;
             default:   promo = 1; break;
          }
       }
       encoded |= (promo << 12);                       // bits 12-15
       
       return encoded;
   }


   // ==============================================================================
   // Méthode de décodage d'un Move
   -(Move * _Nullable)decodeMove:(int16_t)encoded {
       if (encoded == 0) return nil;
       
       int fromSq = encoded & 0x3F;
       int toSq = (encoded >> 6) & 0x3F;
       
       int fx = fromSq % 8;
       int fy = fromSq / 8;
       int tx = toSq % 8;
       int ty = toSq / 8;
       
       Move *move = [Move newMoveFromX:fx Y:fy ToNx:tx Ny:ty];
       
       uint8_t promo = (encoded >> 12) & 0xF;
       if (promo != 0) {
          move.isPromotion = YES;
          switch (promo) {
             case 2:  move.promotionType = Tour; break;
             case 3:  move.promotionType = Fou;  break;
             case 4:  move.promotionType = Cava; break;
             default: move.promotionType = Dame; break;
          }
       }
       
       return move;
   }

   
   // ==============================================================================
   // Méthode de consultation de la table
   -(TTEntry * _Nullable)probe:(uint64_t)zobristKey
                      bestMove:(Move * _Nullable * _Nullable)outBestMove {
       stats.probes++;
       
       size_t index = [self indexForKey:zobristKey];
       TTEntry *entry = &table[index];
       
       if (entry->key == 0) {
           if (outBestMove) *outBestMove = nil;
           return NULL;
       }
       
       if (entry->key != zobristKey) {
           stats.collisions++;
           if (outBestMove) *outBestMove = nil;
           return NULL;
       }
       
       // ✅ Toujours décoder le ttMove pour l'ordonnancement
       if (outBestMove) {
           *outBestMove = [self decodeMove:entry->bestMoveEncoded];
       }
       
       // ✅ Ne retourner l'entrée (score) que si génération courante
       if (entry->generation != generation) {
           // ttMove déjà extrait — on retourne NULL pour forcer la re-recherche
           return NULL;
       }
       
       stats.hits++;
       return entry;
      
   } // !probe

   
   // ==============================================================================
   // Méthode de stockage dans la table
   -(void)store:(uint64_t)zobristKey
          score:(int)score
          depth:(int)depth
       nodeType:(TTNodeType)nodeType
       bestMove:(Move * _Nullable)bestMove {
      
      stats.stores++;
      
      size_t index = [self indexForKey:zobristKey];
      TTEntry *entry = &table[index];
      
      // Scheme de remplacement : "depth-preferred with generation"
      // Remplacer si:
      // 1. Entrée vide (key == 0)
      // 2. Même position (key == zobristKey)
      // 3. Ancienne génération ET profondeur <= nouvelle profondeur
      // 4. Même génération MAIS profondeur inférieure
      
      BOOL shouldReplace = NO;
      
      if (entry->key == 0) {
         // Entrée vide
         shouldReplace = YES;
      }
      else if (entry->key == zobristKey) {
         // Même position : toujours remplacer si profondeur >= ou nouvelle génération
         shouldReplace = (depth >= entry->depth) || (generation != entry->generation);
      }
      else {
         // Collision : remplacer si ancienne génération ou profondeur très supérieure
         if (entry->generation != generation) {
            shouldReplace = YES;
         }
         else if (depth >= entry->depth + 3) {  // Seuil de remplacement
            shouldReplace = YES;
         }
      }
      
      if (shouldReplace) {
         if (entry->key != 0 && entry->key != zobristKey) {
            stats.overwrites++;
            LOG_TT(@"TT store: OVERWRITE old_key=%llx new_key=%llx", entry->key, zobristKey);
         }
         
         // Ajuster les scores de mat pour qu'ils soient indépendants de la profondeur
         // Convention : stocker le score depuis la racine, pas depuis le nœud courant
         /* REPRISE DU CODE ----------------------------------------------------------
         int storedScore = score;
         if (score >  (MATE_SCORE - NUMBER_MOVES_AHEAD)) storedScore = score + depth;
         if (score < -(MATE_SCORE - NUMBER_MOVES_AHEAD)) storedScore = score - depth;
         entry->score = storedScore;
         LE BLOC -EN DOUBLON AVEC CE QUE FAIT 'scoreToTT(score, ply)' DANS NEGAMAX-
         EST REMPLACÉ PAR LA LIGNE CI-DESSOUS ------------------------------------- */
         entry->score = score;
         
         entry->key = zobristKey;
         entry->depth = (uint8_t)depth;
         entry->nodeType = (uint8_t)nodeType;
         entry->generation = generation;
         entry->bestMoveEncoded = [self encodeMove:bestMove];
         
         LOG_TT(@"TT store: key=%llx depth=%d score=%d type=%d",
                zobristKey, depth, score, nodeType);
      }
      else {
         LOG_TT(@"TT store: REJECTED (depth too low) key=%llx", zobristKey);
      }
      
   } // !store

   
   // ==============================================================================
   // Méthode de vidage de la table
   -(void)clear {
       memset(table, 0, numEntries * TT_ENTRY_SIZE);
       memset(&stats, 0, sizeof(TTStats));
       generation = 0;
       NSLog(@"🗑️ TranspositionTable cleared");
   }

   
   // ==============================================================================
   // Méthode d'incrémentation de la génération
   -(void)newGeneration {
       generation++;
       if (generation == 0) generation = 1;  // Éviter 0 (signifie "vide")
       
       LOG_TT(@"📊 TT nouvelle génération: %d", generation);
   }

   
   // ==============================================================================
   // Statistiques
   -(TTStats)getStats {
       return stats;
   }

   -(double)hitRate {
       if (stats.probes == 0) return 0.0;
       return (double)stats.hits * 100.0 / (double)stats.probes;
   }

   -(size_t)entriesUsed {
       // Échantillonnage rapide (check 1000 entrées espacées)
       size_t sampleSize = 1000;
       size_t step = numEntries / sampleSize;
       if (step == 0) step = 1;
       
       size_t used = 0;
       for (size_t i = 0; i < numEntries; i += step) {
           if (table[i].key != 0) used++;
       }
       
       // Extrapoler
       return (used * numEntries) / (numEntries / step);
   }

   -(double)fillRate {
       return (double)[self entriesUsed] * 100.0 / (double)numEntries;
   }

   -(void)printStats {
       NSLog(@"📈 TranspositionTable Stats :");
       //NSLog(@"   - Taille     : %.1f MB (%zu entrées)",
       //      (numEntries * TT_ENTRY_SIZE) / (1024.0 * 1024.0), numEntries);
       NSLog(@"    - Probes     : %llu", stats.probes);
       NSLog(@"    - Hits       : %llu (%.1f%%)", stats.hits, [self hitRate]);
       NSLog(@"    - Collisions : %llu", stats.collisions);
       NSLog(@"    - Stores     : %llu", stats.stores);
       NSLog(@"    - Overwrites : %llu", stats.overwrites);
       NSLog(@"    - Fill rate  : %.1f%%", [self fillRate]);
       NSLog(@"    - Génération : %d", generation);
       //NSLog(@"=====================================");
   }

@end
