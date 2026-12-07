// MoveToStr.m
// Chess
// Created by MortyMars on 22/02/2022


#import "MoveToStr.h"
#import "ChessConfig.h"

   /* Classe créée afin d'abriter les Méthodes implémentées :
    1) pour EXTRAIRE d'un 'Move' le déplacement exécuté
    2) pour le TRANSFORMER en une NSString aussi compréhensible que proche de la 'Notation algébrique réversible'
   Elles sont utilisées pour l'affichage de la liste des coups joués successivement par l'IA et par le Joueur

   Les deux méthodes sont appelées l'une après l'autre :
    - dans ChessBoard.m lors du premier coup de l'IA lorsqu'elle a les blancs
    - dans ChessView.m à chaque coup Joueur, qu'il ait les blancs ou les noirs
    - dans ChessView.m encore, à chaque coup de l'IA quand elle a les noirs
      et à partir du deuxième coup quand elle a les blancs  */

@implementation MoveToStr


   // ==================================================================================================
   // Méthode de classe - Extraction Transformation
   +(NSMutableString *) ConvertEnStringMove:(Move *) move
                                   PromPion:(NSString *) promPion
                                   StrEchec:(NSString *) strEchec
                                      Board:(ChessBoard *) board;
   {
      /* TRANSFORMATION de la chaine contenue dans 'move' en notation plus standard
      'move' porte l'info mais n'est pas une NSString
      'moveProv' valeur intermédiaire pour faciliter la lisibilité du code
      'moveMCN' chaine résultant de la transformation successive des caractères et de leur concaténation */
      
      // moveProv récupère le coup au format 'Cd3xFe5'
      NSString *moveProv = [self Modif00EnA1:move surBoard:board];
      
      // Initialisation de moveMCN à la valeur de la description du coup proprement dit
      NSMutableString* moveMCN = [NSMutableString stringWithFormat:@"%@",moveProv];
      
      // Ajout de l'indication de prise et 'en passant' si c'est le cas
      // sachant que dans ce cas, le dernier move ajouté à la chaine est forcément de la forme 'd5-e6'
      if (move.isEnPassant) {
         // Passage par une NSString provisoire
         NSString *moveMCNprov;
         // Remplacement du dernier '-' par un 'x' signalant une prise de pièce, l'ajout devient 'd5xe6'
         moveMCNprov = [moveMCN stringByReplacingCharactersInRange:NSMakeRange((moveMCN.length-3), 1) withString:@"x"];
         // Assignation de la string obtenue à 'moveMCN'
         moveMCN = [moveMCNprov mutableCopy];
         // Ajout de l'indication e.p., pour donner finalement 'd5xe6 e.p.'
         [moveMCN appendString:@" e.p."];
      }

      // Ajout de la promotion éventuelle d'un pion joué
      [moveMCN appendString:promPion];
      
      // Ajout de l'indication Échec / Échec et Mat, par exploitation du paramètre 'strEchec'
      NSString *advEstEnEchec = strEchec;
      
      if ([advEstEnEchec isEqual:@"Mat"]) {
         [moveMCN appendString:@"#"];
      }
      else if ([advEstEnEchec isEqual:@"Echec"]) {
         if       (checkCount == 1)    [moveMCN appendString: @"+"];
         else if  (checkCount  > 1)    [moveMCN appendString:@"++"];
      }
      
      // Ajout de caractères 'espace' pour aligner verticalement les coups des Noirs
      if([moveMCN length] < 8) {
         while ([moveMCN length] != 8) [moveMCN appendString:@" "];
      }
      
      // FIN TRANSFORMATION
      return moveMCN;
      
   } // !ConvertEnStringMove


   // ==================================================================================================
   // Mise en forme de la suite des coups, pour avoir deux déplacements par ligne (Blancs puis Noirs)
   +(void) MettreEnFormeChaine:(NSString *) moveToStr
                  Protagoniste:(NSString *) strJ_IA;
   {
      /* AJOUT du coup JOUEUR à la liste de ceux déjà joués
      après ajout d'un retour chariot pour un nouveau coup Blancs
      ou après ajout d'espaces pour un nouveau coup Noirs
      
      'numCoup' contient toujours le numéro du coup complet en cours.
      Il est incrémenté après le demi-coup des Blancs (le prochain coup
      Blancs portera le numéro suivant). Quand le premier demi-coup d'un
      diagramme est joué par les Noirs, on affiche aussi son numéro. */
      if (sideCourant == sideWhite) {
         if (![stringCoupsPartie isEqual:@""]) {
            stringCoupsPartie = [stringCoupsPartie stringByAppendingString:@"\n"];
         }
         stringCoupsPartie = [stringCoupsPartie stringByAppendingString:
                              [NSString stringWithFormat:@"%d.\t", numCoup]];
         numCoup = numCoup + 1;
      }
      // Cas des demi-coups joués par les Noirs
      else if (sideCourant == sideBlack) {
         if ([stringCoupsPartie isEqual:@""]) {
            // Diagramme dont le trait est aux Noirs : afficher le n° du coup
            stringCoupsPartie = [stringCoupsPartie stringByAppendingString:
                                 [NSString stringWithFormat:@"%d.\t\t", numCoup]];
            numCoup = numCoup + 1;
         } else {
            stringCoupsPartie = [stringCoupsPartie stringByAppendingString:@"\t\t"];
         }
      }
      
      // Ajout du coup proprement dit, après la mise en forme
      stringCoupsPartie = [stringCoupsPartie stringByAppendingString:
                           [NSString stringWithFormat:@"%@ : %@", strJ_IA, moveToStr]];
      
      // Mise à jour du contrôle 'txtView' affichant la liste des coups
      [monConnecteur MaJtxtListeCoupsPartie];
      
   } // !MettreEnFormeChaine


   // ==================================================================================================
   // Méthode transformant la représentation des coups (1 , 1) vers (2 , 2) en a1-b2
   // Elle est appelée par ConvertEnStringMove et par certains contrôles de NSLog
   +(NSString *)Modif00EnA1:(Move *)move surBoard:(ChessBoard*)board
   {
      NSString* movVerStr = @"";
      NSMutableString* strDuMove=[NSMutableString stringWithFormat:@"%@",movVerStr];
      
      // Si le move est un roque --> pas de notation compliquée : o-o ou o-o-o suffit
      if (petitRoque || grandRoque) {
         [strDuMove appendString:(petitRoque) ? @"o-o     " : @"o-o-o   "];
      }
      // Si le move n'est pas un roque --> la description complète du coup est nécessaire
      else {
         movVerStr = [NSMutableString stringWithFormat:@"%@",move];
         
         int typPrenante = [board pieceAtPos:move.start].type;
         //int typPrise    = [board pieceAtPos:move.dest] .type;
         int typPrise    = move.capturedPiece ? (int)move.capturedPiece.type : 0;
         NSString *strType[6] = {@"",@"C",@"F",@"T",@"D",@"R"}; // notation française (sic)
         
         // Si le plateau est retourné on traitera 'moveOpposed' au lieu de 'move' pour un
         // affichage correct des coups joués
         Move *moveOpposed = [Move opMove:move];
         movVerStr = [NSString stringWithFormat:@"%@",
                      (!monConnecteur.maChessView.uiFlipped)? move : moveOpposed]; //movVerStr reçoit move ou moveOpposed
         
         /* Ajout du type de la pièce
         NB : le type d'une pièce est issu d'une 'enum' ; c'est donc un indice dans une liste
         [typPrenante-1] permet d'accéder au bon indice dans le tableau  */
         if (typPrenante) [strDuMove appendString:strType[typPrenante-1]];
         
         // Ajout de la case de départ
         [strDuMove appendString:[movVerStr substringWithRange:NSMakeRange(0, 2)]];
         
         // Ajout de l'indication de prise ou pas, et si oui, de la piece prise
         if (typPrise)
            [strDuMove appendString:[@"x" stringByAppendingString:strType[typPrise-1]]];
         else [strDuMove appendString: @"-"];
         
         // Ajout de la case destination
         [strDuMove appendString:[movVerStr substringWithRange:NSMakeRange(3, 2)]];
         
      } // Fin de Else
      
      return strDuMove;
      
   } // !Modif00EnA1


@end
