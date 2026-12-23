separate (Castle.Colony)
package body Orchards is
   --  Trees and their fruit stay in the ordinary tree list. The
   --  designation can change while a picker is walking or carrying.
   function Nearest (X, Y : Integer) return Natural is
      Best : Natural := 0;
      Distance : Float := Float'Last;
   begin
      if Node_Stores_On then
         for Z in 1 .. N_Zones loop
            if Zones (Z).Purpose = Orchard and then not Zones (Z).Leaving then
               declare
                  D : constant Float := Lot_Distance (X, Y, Zones (Z));
               begin
                  if D <= Orchard_Reach_M and then D < Distance then
                     Best := Z;
                     Distance := D;
                  end if;
               end;
            end if;
         end loop;
      end if;
      return Best;
   end Nearest;

   function Home (K : Positive) return Natural is
     (if Trees (K).Down or else Trees (K).Info.Kind /= Apple then 0
      else Nearest (Trees (K).Info.Bx, Trees (K).Info.By));

   function Keep (K : Positive) return Boolean is
     (Trees (K).Info.Kind = Apple and then (Apples_Safe or else Home (K) /= 0));

   --  Stop an axe already on the way. Clearing for a player's road
   --  or building remains a separate order and can claim the tree again.
   procedure Spare_Trees (Z : Positive) is
   begin
      for I in 1 .. N_Members loop
         declare
            M : Member renames Band (I);
         begin
            if M.State in To_Tree | Chopping and then M.Tree > 0 and then Home (M.Tree) = Z then
               Release (M, I);
               M.Work := 0.0;
               M.State := Idle;
            end if;
         end;
      end loop;
   end Spare_Trees;

   function Drop_At (C, Z, N : Positive) return Boolean is
     (Cells (C).Zone = Z and then not Cells (C).Overflow and then Takes (C, Apples, N));

   function Can_Pick (K, I : Positive) return Boolean is
      Z : constant Natural := Home (K);
      N : constant Natural := Natural'Min (Apples_On (K), Carry_Limit (Apples));
   begin
      return N > 0 and then Works_At_Node (Z, Gatherer)
        and then (for some C in 1 .. N_Cells =>
                    Drop_At (C, Z, N) and then not Failed (Band (I), Cell_Base + C));
   end Can_Pick;

   function Offer (I : Positive) return Boolean is
      K : Natural;
   begin
      if not Node_Stores_On or else not Apple_Season
        or else (for all Z in 1 .. N_Zones => Zones (Z).Purpose /= Orchard or else Zones (Z).Leaving)
        or else (Room_Gated and then not Room_To_Set_Out (Apples))
      then
         return False;
      end if;
      K := Best_Apple_Tree (I, Tended => True);
      return K > 0 and then Go_Apples (I, K);
   end Offer;

   function Inspect (Z : Positive) return Orchard_View is
      V : Orchard_View;
      Smallest : Natural := Carry_Limit (Apples);
   begin
      if Z <= N_Zones and then Node_Stores_On and then Zones (Z).Purpose = Orchard and then not Zones (Z).Leaving then
         V.In_Season := Apple_Season;
         for K in 1 .. N_Trees loop
            if Home (K) = Z then
               V.Standing := V.Standing + 1;
               if Sapling (K) then
                  V.Young := V.Young + 1;
               end if;
               if Trees (K).Planted = Year_Now + 1 then
                  V.Set_Out := V.Set_Out + 1;
               end if;
               V.Ripe := V.Ripe + Apples_On (K);
               if Apples_On (K) > 0 then
                  Smallest := Natural'Min (Smallest, Apples_On (K));
               end if;
               if Trees (K).Reserved_By > 0 and then Band (Trees (K).Reserved_By).State in To_Source | Gathering
                 and then Band (Trees (K).Reserved_By).Fetch = Apples
               then
                  V.Picking := V.Picking + 1;
               end if;
            end if;
         end loop;
         V.Has_Room := (for some C in 1 .. N_Cells => Drop_At (C, Z, Smallest));
      end if;
      return V;
   end Inspect;
end Orchards;
