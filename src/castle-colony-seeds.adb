separate (Castle.Colony)
package body Seeds is
   function Farm (Z : Natural) return Boolean is
     (Node_Stores_On and then Z in 1 .. N_Zones and then Zones (Z).Purpose = Farmstead
      and then not Zones (Z).Leaving);

   --  There is no second inventory. These sacks still belong to their
   --  cells. Closing the place releases them for ordinary removal.
   function Kept (C : Cell) return Boolean is
     (C.Kind in Sowing_Seed and then not C.Closed and then not C.Overflow and then Farm (C.Zone));

   type Delivery is record
      Source, Destination, Amount : Natural := 0;
   end record;

   --  Count only this season's unsown sections. A missing sack
   --  may itself prevent Field_Work from offering the right job.
   function To_Sow (Z : Positive; K : Sowing_Seed) return Natural is
      H : Agr.Holding renames Zones (Z).Fields;
      use type Agr.Plan;
      Need : Natural := 0;
   begin
      for N in 1 .. Agr.Limit (H) loop
         declare
            S : Agr.Strip renames H.Strips (N);
         begin
            if Agr.Marked (S) and then S.Bed.Sown < S.Bays
              and then (case S.Bed.Crop is
                          when Agr.Bare => True,
                          when Agr.Roots => K = Vegetable_Seed,
                          when Agr.Corn => K = Seed_Grain)
            then
               declare
                  Work : Agr.Plan := Field_Work (Z, N);
               begin
                  if Work = Agr.Missing_Seed then
                     Work := Agr.Next_Work (Agr.Phase (H, N, Farm_Day), Farm_Day,
                                            Boolean'Pos (K = Seed_Grain), Boolean'Pos (K = Vegetable_Seed));
                  end if;
                  if (K = Vegetable_Seed and then Work = Agr.Quick_Vegetables)
                    or else (K = Seed_Grain and then Work in Agr.Spring_Grain | Agr.Autumn_Grain)
                  then
                     Need := Need + S.Bays - S.Bed.Sown;
                  end if;
               end;
            end if;
         end;
      end loop;
      return Natural'Min (Need, Carry_Limit (K));
   end To_Sow;

   --  Share actual seed among farms that can store it. In a shortage
   --  assign the odd units in zone order so they cannot shuttle back
   --  and forth. Each farm asks for at most a hand load of each kind.
   function Plan (I : Positive; K : Sowing_Seed; Carried : Natural) return Delivery is
      type Lot is record
         Open : Boolean := False;
         Stock, Share, Need : Natural := 0;
      end record;
      Sites : array (1 .. Max_Zones) of Lot;
      Count, Total, Short : Natural := 0;
      Best : Float := Float'Last;
      D : Delivery;
      Shortage : Boolean;

      function Enlarged (Z : Positive) return Boolean is
        (Zones (Z).Fields.Groups > 1 or else Agr.Long_Layout (Zones (Z).Fields));

      --  Shift only the spare part of a sibling's share. Recompute
      --  the same targets before and after pickup, including the hand
      --  load in Have and the pouch already promised to a sower.
      procedure Share_Spare is
         Donor : Positive := 1;
      begin
         for Z in 1 .. N_Zones loop
            if Sites (Z).Open then
               Sites (Z).Need := To_Sow (Z, K);
               --  A new farm needs its first sack for the survey itself.
               if Zones (Z).Fields.Retry = 0 and then (for all S of Zones (Z).Fields.Strips => not Agr.Marked (S)) then
                  Sites (Z).Need := Sites (Z).Share;
               end if;
            end if;
         end loop;
         for M of Band (1 .. N_Members) loop
            if M.Farm_Z /= 0 then
               declare
                  L : Lot renames Sites (M.Farm_Z);
               begin
                  if M.Carry = K then
                     L.Stock := L.Stock + M.Carried;
                  elsif M.State in To_Take | Taking and then M.Cell in 1 .. N_Cells and then Cells (M.Cell).Kind = K then
                     L.Stock := L.Stock + M.Due;
                  end if;
               end;
            end if;
         end loop;
         for Z in 1 .. N_Zones loop
            declare
               L : Lot renames Sites (Z);
            begin
               if L.Open and then Enlarged (Z) then
                  while L.Share < L.Need and then Donor <= N_Zones loop
                     declare
                        Other : Lot renames Sites (Donor);
                        Extra : constant Natural := Natural'Min (L.Need - L.Share, Integer'Max (0, Other.Share - Other.Need));
                     begin
                        Other.Share := Other.Share - Extra;
                        L.Share := L.Share + Extra;
                        if Other.Share <= Other.Need then
                           Donor := Donor + 1;
                        end if;
                     end;
                  end loop;
               end if;
            end;
         end loop;
      end Share_Spare;
   begin
      for J in 1 .. N_Cells loop
         declare
            C : Cell renames Cells (J);
         begin
            if Farm (C.Zone) and then not C.Closed and then not C.Overflow
              and then (C.Kind = K or else Takes (J, K, 1))
            then
               declare
                  L : Lot renames Sites (C.Zone);
               begin
                  if not L.Open then
                     L.Open := True;
                     Count := Count + 1;
                  end if;
                  if C.Kind = K then
                     L.Stock := L.Stock + C.Count - C.Outgoing + C.Incoming;
                  end if;
               end;
            end if;
         end;
      end loop;
      if Count = 0 then
         return D;
      end if;
      Total := Have (K);
      Shortage := Count > 1 and then Total in 1 .. Count * Carry_Limit (K) - 1 and then Field_Work_On;
      for L of Sites (1 .. N_Zones) loop
         if L.Open then
            L.Share := Natural'Min (Carry_Limit (K), (Total + Count - 1) / Count);
            Total := Total - L.Share;
            Count := Count - 1;
         end if;
      end loop;
      if Shortage and then
        (for some Z in 1 .. N_Zones => Sites (Z).Open and then Enlarged (Z)
           and then Sites (Z).Share < Carry_Limit (K))
      then
         Share_Spare;
      end if;
      for J in 1 .. N_Cells loop
         declare
            C : Cell renames Cells (J);
         begin
            if Farm (C.Zone) and then not C.Overflow and then Sites (C.Zone).Stock < Sites (C.Zone).Share
              and then not Failed (Band (I), Cell_Base + J)
            then
               declare
                  Need : constant Positive := Sites (C.Zone).Share - Sites (C.Zone).Stock;
                  --  (into its granary before the open ground)
                  Dist : constant Float := Flat_Dist (Band (I).Pos, C.Centre) - (if C.Fit = Crib then Overflow_Last else 0.0);
               begin
                  if Dist < Best and then Takes (J, K, (if Carried > 0 then Carried else Need)) then
                     D.Destination := J;
                     Short := Need;
                     Best := Dist;
                  end if;
               end;
            end if;
         end;
      end loop;
      if D.Destination = 0 or else Carried > 0 then
         return D;
      end if;

      --  Start at the closest store with a surplus. A closed place can
      --  always be emptied, even if it used to keep seed for this farm.
      Best := Float'Last;
      for J in 1 .. N_Cells loop
         declare
            C : Cell renames Cells (J);
         begin
            if C.Kind = K and then C.Count > C.Outgoing and then not Failed (Band (I), Cell_Base + J) then
               declare
                  Free : Natural := C.Count - C.Outgoing;
                  Dist : constant Float := Flat_Dist (Band (I).Pos, C.Centre);
               begin
                  if Kept (C) then
                     Free := Integer'Min (Free, Integer'Max (0, Sites (C.Zone).Stock - Sites (C.Zone).Share));
                  end if;
                  if Free > 0 and then Dist < Best then
                     D.Source := J;
                     D.Amount := Natural'Min (Free, Short);
                     Best := Dist;
                  end if;
               end;
            end if;
         end;
      end loop;
      return D;
   end Plan;

   function Place (I : Positive; K : Sowing_Seed; N : Positive) return Natural is
     (Plan (I, K, N).Destination);

   --  A porter selects the destination again on pickup. The stockpile
   --  might have been closed or redesignated in the meantime.
   function Send (I : Positive) return Boolean is
   begin
      if not Node_Stores_On or else (for all Z in 1 .. N_Zones => not Farm (Z)) then
         return False;
      end if;
      for K in Sowing_Seed loop
         if (for all M of Band (1 .. N_Members) =>
               not (M.Carry = K
                    or else (M.State in To_Take | Taking and then M.Cell in 1 .. N_Cells and then Cells (M.Cell).Kind = K)
                    or else (M.State in To_Cart | At_Cart and then M.Fetch = K)))
         then
            declare
               D : constant Delivery := Plan (I, K, 0);
            begin
               if D.Source > 0 and then Go_Take (I, K, D.Amount, For_Store, Source => D.Source) then
                  return True;
               end if;
            end;
         end if;
      end loop;
      return False;
   end Send;
end Seeds;
