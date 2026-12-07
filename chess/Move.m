// Move.m
// chess
// Initial code by Andrew Wang on 15/07/2013,
// Refactoring by MortyMars early 2026


#import "Move.h"
#import "Pos.h"
#import "ChessConfig.h"


@implementation Move

   // On force l'existence des variables _start et _dest. Les getters sont
   // redéfinis plus bas pour reconstruire un Pos à la demande.
   @synthesize start = _start;
   @synthesize dest  = _dest;


   // ==================================================================================================
   // Initialisation "compact" : on ne stocke que les deux numéros de case (0..63).
   // Aucun objet Pos n'est créé. C'est le chemin utilisé par le moteur pendant la recherche.
   - (id)initWithFromSquare:(Square)fromSquare toSquare:(Square)toSquare
   {
      self = [super init];
      if (self) {
         _fromSquare = fromSquare;
         _toSquare   = toSquare;
         _start      = nil;   // reconstruits à la demande par les getters
         _dest       = nil;

         _promotionType = Dame;  // Promotion en Dame par défaut

         _movingPiece   = nil;
         _capturedPiece = nil;

         _isCapture     = NO;
         _isPromotion   = NO;
         _wasPromotion  = NO;
         _isCastling    = NO;
         _givesCheck    = NO;
         _isEnPassant   = NO;

         _oldType       = 0;
         _orderingScore = 0;
      }
      return self;
   }


   // ==================================================================================================
   // Initialisation historique à partir de deux objets Pos.
   // On en profite pour passer par l'initialiseur compact, afin de garder une seule
   // source de vérité pour les cases de départ et d'arrivée.
   - (id)initWithStart:(Pos *)start Dest:(Pos *)dest
   {
      self = [self initWithFromSquare:SQ(start.x, start.y)
                             toSquare:SQ(dest.x, dest.y)];
      if (self) {
         _start = start;
         _dest  = dest;
      }
      return self;
   }


   // ==================================================================================================
   // Getters "paresseux" : l'interface et les tests utilisent encore move.start / move.dest.
   // Pour ne pas les casser, on reconstruit les objets Pos seulement au moment où ils sont demandés.
   - (Pos *)start
   {
      if (!_start) {
         _start = [Pos posWithX:SQ_X(_fromSquare) y:SQ_Y(_fromSquare)];
      }
      return _start;
   }

   - (Pos *)dest
   {
      if (!_dest) {
         _dest = [Pos posWithX:SQ_X(_toSquare) y:SQ_Y(_toSquare)];
      }
      return _dest;
   }


   // ==================================================================================================
   // Implémentation Méthode de confort, plus lisible.
   // Elle n'alloue plus de Pos : elle passe directement par l'initialiseur compact.
   +(Move *)newMoveFromX:(int)x Y:(int)y ToNx:(int)nx Ny:(int)ny
   {
       return [self newMoveFromSquare:SQ(x, y) toSquare:SQ(nx, ny)];
   }

   +(Move *)newMoveFromSquare:(Square)fromSquare toSquare:(Square)toSquare
   {
       return [[self alloc] initWithFromSquare:fromSquare toSquare:toSquare];
   }


   // ==================================================================================================
   // Méthode exigée par le Protocol NSCopying dont hérite la classe Move
   // Elle n'est pas formellement appelée dans le code, mais s'active dès l'envoi d'un msg copy sur un objet
   -(id)copyWithZone:(NSZone *)zone
   {
       Move *m = [[[self class] allocWithZone:zone] initWithStart:self.start Dest:self.dest];

       m.movingPiece   = self.movingPiece;
       m.capturedPiece = self.capturedPiece;
       m.isCapture     = self.isCapture;
       m.isCastling    = self.isCastling;
       m.isPromotion   = self.isPromotion;
       m.wasPromotion  = self.wasPromotion;
       m.givesCheck    = self.givesCheck;
       m.oldType       = self.oldType;
       m.promotionType = self.promotionType;  // ✨ NOUVEAU
       m.isEnPassant   = self.isEnPassant;
       m.orderingScore = self.orderingScore;

       return m;
   }


   // ==================================================================================================
   // 'description' est une @property de NSObbject, dont l'appel est implicite
   // Elle est surdéfinie ici pour nos besoins d'affichage dans la console
   // et c'est à partir de cette base, que l'on traduira les moves en 'a1-b2'
   -(NSString *)description
   {
      // la 'description' de Move est définie en tant que NSString au format 'Pos>Pos', par exemple : 'e2>e4'
      return [NSString stringWithFormat:@"%@>%@",self.start,self.dest];
   }


   // ==================================================================================================
   // Méthode permettant de déterminer le move opposé par rapport au centre du Board, nécessaire pour
   // afficher un move dans la liste des coups et dans le 'hint', lorsque le plateau est retourné
   +(Move *)opMove:(Move *) move {
      
      int opXs = 7 - move.start.x;
      int opYs = 7 - move.start.y;
      int opXd = 7 - move.dest.x;
      int opYd = 7 - move.dest.y;
      
      Move * opMove = [Move newMoveFromX:opXs Y:opYs ToNx:opXd Ny:opYd];
      
      return opMove;
   }


@end
