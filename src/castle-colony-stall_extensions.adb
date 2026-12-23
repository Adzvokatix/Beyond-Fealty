separate (Castle.Colony)
package body Stall_Extensions is
   Half : constant Float := Path_Width_M * 0.5;

   function Frame (Z : Positive; Bays : Natural) return Box_Frame is
      Zn : Zone_Rec renames Zones (Z);
   begin
      return Rim_Frame (Stable_Box, Zn.Way, Float (Zn.Fx) * 0.25, Float (Zn.Fy) * 0.25, Zn.Rim, Bays);
   end Frame;

   function Offer (Z : Positive; Bays : Positive) return Placement is
      Zn : Zone_Rec renames Zones (Z);
      F  : constant Box_Frame := Frame (Z, Bays);
      A  : constant Vec3 := (Float (Zn.Fx) * 0.25, Float (Zn.Fy) * 0.25, Float (Zone_Pad (Z)) * 0.25);
      function Corner (U, V : Float) return Vec3 is
        ((F.Ox + F.Ux * U + F.Nx * (V + Half), F.Oy + F.Uy * U + F.Ny * (V + Half), A.Z));
   begin
      --  The original path remains the entrance, even where a turned
      --  paddock also gains width. No second access order or zone.
      return (Kind => Stable_Box, Ok => True, Add_To => Z, Bays => Bays, Way => Zn.Way,
              Rim => Zn.Rim, Stepped => Zn.Stepped, Along_B => Zn.Along_B, Front => A, From => A,
              To => A + (F.Ux, F.Uy, 0.0) * Stable_Frame (Z).L,
              Corner => [Corner (0.0, 0.0), Corner (F.L, 0.0), Corner (F.L, F.Side), Corner (0.0, F.Side)],
              others => <>);
   end Offer;

   --  Survey the difference only. Re-reading the occupied building as
   --  terrain would make the next bay sit on its roof. Retain each old
   --  survey row and splice in the newly claimed ground in row order.
   procedure Survey (P : Placement) is
      Z   : constant Positive := P.Add_To;
      F   : constant Box_Frame := Frame (Z, P.Bays);
      Pad : constant Integer := Zone_Pad (Z) - 1;
      Lo, Hi : Integer := Pad;
      X0, Y0 : Integer := Integer'Last;
      X1, Y1 : Integer := Integer'First;
   begin
      for Q of P.Corner loop
         X0 := Integer'Min (X0, B (Q.X));
         X1 := Integer'Max (X1, B (Q.X));
         Y0 := Integer'Min (Y0, B (Q.Y));
         Y1 := Integer'Max (Y1, B (Q.Y));
      end loop;
      Plan_Turn := Zones (Z).Turn;
      for Y in Y0 .. Y1 loop
         for X in X0 .. X1 loop
            declare
               Px : constant Float := (Float (X) + 0.5) * 0.25;
               Py : constant Float := (Float (Y) + 0.5) * 0.25;
               U : constant Float := Box_U (F, Px, Py);
               V : constant Float := Box_V (F, Px, Py);
               Owner : Natural;
               Row : Integer;
            begin
               if U >= -Box_Edge_M and then U < F.L - Box_Edge_M and then V >= Half and then V < Half + F.Side then
                  Zone_Of_Block (X, Y, Owner, Row);
                  if Owner /= Z then
                     if Owner /= 0 or else Square_Strip_Kept (X, Y) or else Rim_Zone_At (X, Y) not in 0 | Z then
                        Box_Refused := Over_A_Zone;
                        return;
                     elsif Near_Path (Px, Py, 0.0) or else Carriageway (X, Y) then
                        Box_Refused := Over_A_Path;
                        return;
                     elsif Cart_On_Block (X, Y) then
                        Box_Refused := Over_The_Cart;
                        return;
                     end if;
                     Row := Top_By (X, Y, Pad);
                     --  The same foresters who clear a new pen can take
                     --  a tree out of a new bay. Only a surveyed root
                     --  counts here. A built log must still block the order.
                     if Row >= 0 and then Box_Fell_On and then Mat (X, Y, Row + 1) in Trunk
                       and then Land_Under_Roots (X, Y, Row) > Row
                     then
                        Row := Land_Under_Roots (X, Y, Row);
                     elsif Row < 0 or else Mat (X, Y, Row + 1) not in Air | Tall_Grass | Wild_Grain | Wild_Vegetables
                          | Berry_Bush | Bare_Bush
                     then
                        Box_Refused := Stable_Blocked;
                        return;
                     end if;
                  end if;
                  Lo := Integer'Min (Lo, Row);
                  Hi := Integer'Max (Hi, Row);
                  if Hi - Lo > Stable_Fall_B then
                     Box_Refused := Stable_Falls;
                     return;
                  end if;
                  if Plan_N > 0 and then Integer (Plan_Run (Plan_N).Y) = Y
                    and then Integer (Plan_Run (Plan_N).X1) + 1 = X and then Integer (Plan_Run (Plan_N).Z) = Row
                  then
                     Plan_Run (Plan_N).X1 := Integer_16 (X);
                  elsif Plan_N = Max_Plan_Runs or else N_Runs - Zones (Z).N + Plan_N >= Max_Zone_Runs then
                     Box_Refused := No_More_Zones;
                     return;
                  else
                     Plan_N := Plan_N + 1;
                     Plan_Run (Plan_N) := (Integer_16 (Y), Integer_16 (X), Integer_16 (X), Integer_16 (Row));
                  end if;
                  Plan_Blocks := Plan_Blocks + 1;
               end if;
            end;
         end loop;
      end loop;
      Plan_Refused := Lot_Ok;
   end Survey;

   function Already_Level (Z : Positive; Bx, By : Integer) return Boolean is
      F : constant Box_Frame := Frame (Z, Zones (Z).Growing_From);
      P : constant Stable_Plan := Plan_From (F, True);
      X : constant Float := (Float (Bx) + 0.5) * 0.25;
      Y : constant Float := (Float (By) + 0.5) * 0.25;
      U : constant Float := Box_U (F, X, Y);
      V : constant Float := Box_V (F, X, Y) - Half;
   begin
      if U < -Box_Edge_M or else U >= F.L - Box_Edge_M or else V < 0.0 or else V >= F.Side then
         return False;
      end if;
      if V < P.Bv1 or else U >= P.Bu1 then
         return True;
      end if;
      --  The return to the old gable stands inside the next bay.
      --  Its post tops are timber to strike after enclosure, never
      --  high ground for the grading crew to cut off.
      declare
         Ring : constant Float := Pen_Ring_Depth (Z);
         Pad : constant Integer := Zone_Pad (Z);
      begin
         return (if Zones (Z).Way_Out then U >= P.Bu1 - Ring
                 else U < Ring or else F.Side - V < Ring)
           and then Mat (Bx, By, Pad + 1) = Log
           and then Mat (Bx, By, Pad + Pen_H_B - 1) = Log;
      end;
   end Already_Level;

   procedure Order (P : Placement; Cells : out Natural) is
      Z : constant Positive := P.Add_To;
      Zn : Zone_Rec renames Zones (Z);
      Old_N : constant Natural := Zn.N;
      Pad : constant Integer := Zone_Pad (Z);
   begin
      Cells := Plan_Blocks - Zn.Blocks;
      for J in Zn.First + Old_N + 1 .. N_Runs loop
         Runs (J - Old_N) := Runs (J);
      end loop;
      for Other in 1 .. N_Zones loop
         if Zones (Other).First > Zn.First then
            Zones (Other).First := Zones (Other).First - Old_N;
         end if;
      end loop;
      N_Runs := N_Runs - Old_N;
      if Aslant_Stable (Z) then
         Drawn_Extended := True;
      end if;
      if Z = Stable and then Spare_Stable > 0 then
         Zn.First_Share := Zn.Bays;
      end if;
      Zn.Growing_From := Zn.Bays;
      Zn.Bays := P.Bays;
      Zn.Built := False;
      Zn.Pad := Pad;
      Zn.Banks := No_Bank;
      Take_Plan (Z);
      if Pen_Banks_On then
         Pen_Edge.Survey (Z);
      end if;
      --  The old enclosure stays on the ground. The crew recovers
      --  redundant pieces once the larger footprint is enclosed.
      Stable_Ground_Moved;
      Loose_Timber.Mark (Z);
      Box_Trees_At := Natural'Last;
   end Order;
end Stall_Extensions;
