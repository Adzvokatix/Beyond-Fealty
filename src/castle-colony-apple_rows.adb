separate (Castle.Colony)
package body Apple_Rows is
   Plant_Fail : constant := 31_024;
   Spacing : constant := 8.0;
   Per_Spring : constant := 3;
   Set_S : constant := 2.4;
   Whip : constant := 3;
   Maiden : constant := 6;

   function Spring return Boolean is
     (Castle.Climate.Day_Of_Year (Now_Hours) in 1.0 .. 12.0);
   function Open (Z : Natural) return Boolean is
     (Z in 1 .. N_Zones and then Zones (Z).Purpose = Orchard and then Works_At_Node (Z, Gatherer));

   --  Use the same outline for clearance, growth and removal. Leave
   --  the central leader bare below the crown until the second spring.
   procedure Draw (T : Tree_Info; Visit : not null access procedure (X, Y, Z : Integer; Material_Id : Material)) is
      H : constant Integer := T.Trunk_H;
      R : constant Integer := (if H = Whip then 1 elsif H = Maiden then 2 else 5);
      function Bough (X, Y, Z : Integer) return Boolean is
        (H = Mature_Apple_H and then
           ((X = 0 and then abs Y = Z + 3) or else (Y = 0 and then abs X = Z + 3))
           and then Z in -2 .. 0);
   begin
      for Z in 0 .. H - 1 loop
         Visit (T.Bx, T.By, T.Bz + Z, Log);
      end loop;
      for Z in -(R / 2) .. (R + 1) / 2 loop
         for X in -R .. R loop
            for Y in -R .. R loop
               if (Z >= 0 or else X /= 0 or else Y /= 0)
                 and then X ** 2 + Y ** 2 + 2 * Z ** 2 <= R ** 2 + 1
               then
                  Visit (T.Bx + X, T.By + Y, T.Bz + H + Z,
                         (if Bough (X, Y, Z) then Log else Apple_Leaves));
               end if;
            end loop;
         end loop;
      end loop;
   end Draw;

   procedure Shape (K : Positive; Visit : not null access procedure (X, Y, Z : Integer; Material_Id : Material)) is
   begin
      Draw (Trees (K).Info, Visit);
   end Shape;

   procedure Place (T : Tree_Info) is
      procedure Put (X, Y, Z : Integer; Kind : Material) is
      begin
         Write_Src (X, Y, Z, (Mat => Kind, State => (if T.Trunk_H = Mature_Apple_H then 0 else Young_Apple)));
      end Put;
   begin
      Draw (T, Put'Access);
   end Place;

   function Room (T : Tree_Info; Previous : Natural := 0) return Boolean is
      Clear : Boolean := True;
      procedure Check (X, Y, Z : Integer; Kind : Material) is
         pragma Unreferenced (Kind);
      begin
         if X = T.Bx and then Y = T.By and then Z < T.Bz + Previous then
            Clear := Clear and then Mat (X, Y, Z) = Log;
         elsif Mat (X, Y, Z) /= Air and then not
           ((Previous > 0 and then Mat (X, Y, Z) = Apple_Leaves and then Z <= T.Bz + Previous + 1)
            or else (Previous = 0 and then X = T.Bx and then Y = T.By and then Mat (X, Y, Z) = Tall_Grass))
         then
            Clear := False;
         end if;
      end Check;
   begin
      Draw (T, Check'Access);
      return Clear;
   end Room;

   procedure Grow is
      procedure Prune (X, Y, Z : Integer; Kind : Material) is
      begin
         if Kind = Apple_Leaves and then Mat (X, Y, Z) = Apple_Leaves then
            Write_Src (X, Y, Z, Air_Block);
         end if;
      end Prune;
   begin
      if not Spring or else Write_One = null then
         return;
      end if;
      for K in 1 .. N_Trees loop
         if Sapling (K) and then not Trees (K).Down and then Trees (K).Planted <= Year_Now then
            declare
               T : Tree_Info := Trees (K).Info;
               H : constant Natural := T.Trunk_H;
            begin
               T.Trunk_H := (if Trees (K).Planted = Year_Now then Maiden else Mature_Apple_H);
               if H < T.Trunk_H and then Zone_Of_Block (T.Bx, T.By) = 0
                 and then not Strip_Kept (T.Bx, T.By) and then not Path_Strip (T.Bx, T.By)
                 and then Room (T, H)
               then
                  Shape (K, Prune'Access);
                  Trees (K).Info := T;
                  Place (T);
               end if;
            end;
         end if;
      end loop;
   end Grow;

   --  An orchard claims an errand, never the land. Check the same
   --  ground again just before spending the apple.
   function Site (Z : Positive; X, Y : Integer) return Tree_Info is
      P : constant Vec3 := (Center_M (X), Center_M (Y), 0.0);
      Ground : Integer;
      T : Tree_Info;
   begin
      if X not in 5 .. Size_B - 6 or else Y not in 5 .. Size_B - 6
        or else not On_Own (X / Chunk_B, Y / Chunk_B)
        or else Tree_Of.Contains (Key_Of (X / Tree_Cell_B, Y / Tree_Cell_B, 0))
        or else Orchards.Nearest (X, Y) /= Z or else Zone_Of_Block (X, Y) /= 0
        or else Strip_Kept (X, Y) or else In_A_Lot (X, Y) or else By_Canvas (P) or else Cart_On_Block (X, Y)
        or else (for some S of Path_List (1 .. N_Paths) => Seg_Dist (P, S) < Path_Width_M / 2.0 + 1.5)
        or else (for some F of Zones (1 .. N_Zones) => F.Purpose = Farmstead and then
                   (for some A of F.Fields.Strips (1 .. Agr.Limit (F.Fields)) => Agr.Marked (A) and then Agr.Inside (A, P)))
        or else (for some K in 1 .. N_Trees => not Trees (K).Down and then
                   Flat_Dist (P, Tree_Base (K)) < (if Trees (K).Info.Kind = Apple then Spacing - 0.35 else 4.0))
      then
         return T;
      end if;
      Ground := Tillage.Soil (X, Y);
      if Ground in 1 .. Height_B - Mature_Apple_H - 5 then
         T := (Valid => True, Kind => Apple, Bx => X, By => Y, Bz => Ground + 1, Trunk_W => 1, Trunk_H => Whip);
         T.Valid := Room (T);
      end if;
      return T;
   end Site;

   --  Rows turn with the frontage. Work outwards, trying the back
   --  first so the loading area stays clear even on a diagonal site.
   function Find_Spot (M : in out Member; Z : Positive; Set_Out : Boolean) return Boolean is
      R : Zone_Rec renames Zones (Z);
      C : constant Vec3 := ((Center_M (R.Bx0) + Center_M (R.Bx1)) * 0.5,
                            (Center_M (R.By0) + Center_M (R.By1)) * 0.5, 0.0);
      U : constant Vec3 := Agr.Along (R.Way) * Spacing;
      V : constant Vec3 := Agr.Across (R.Way) * Spacing;
      Count : Natural := 0;
   begin
      for K in 1 .. N_Trees loop
         if Trees (K).Planted = Year_Now + 1 and then Orchards.Nearest (Trees (K).Info.Bx, Trees (K).Info.By) = Z then
            Count := Count + 1;
            if Count >= Per_Spring then
               return False;
            end if;
         end if;
      end loop;
      for Ring in 1 .. 3 loop
         for J in reverse -Ring .. Ring loop
            for I in -Ring .. Ring loop
               if abs I = Ring or else abs J = Ring then
                  declare
                     P : constant Vec3 := C + U * Float (I) + V * Float (J);
                     T : constant Tree_Info := Site (Z, B (P.X), B (P.Y));
                     Goal : constant Vec3 := (Center_M (T.Bx), Center_M (T.By), Float (T.Bz) * 0.25);
                  begin
                     if T.Valid then
                        if not Set_Out then
                           return True;
                        elsif Route_To (M, Goal, Refuse => True) then
                           M.Spot := Goal;
                           M.State := To_Orchard;
                           M.Work := 0.0;
                           return True;
                        end if;
                     end if;
                  end;
               end if;
            end loop;
         end loop;
      end loop;
      return False;
   end Find_Spot;

   function Offer (I : Positive) return Boolean is
      M : Member renames Band (I);
      Z : Natural := M.Row_Z;
   begin
      if M.Job /= Forester or else not Node_Stores_On or else not Spring or else N_Trees = Max_Trees
        or else Write_One = null or else Failed (M, Plant_Fail)
        or else (Z = 0 and then (for all J in 1 .. N_Zones => Zones (J).Purpose /= Orchard))
        or else (M.Carried = 0 and then Raw_Free (Apples) <= Reserves (Apples))
        or else (M.Carried > 0 and then (M.Carry /= Apples or else M.Carried /= 1))
        or else not Can_Dig (M)
      then
         M.Row_Z := 0;
         return False;
      end if;
      if Z = 0 then
         for J in 1 .. N_Zones loop
            if Open (J) and then (for all H of Band (1 .. N_Members) => H.Row_Z /= J)
              and then Find_Spot (M, J, False)
            then
               Z := J;
               exit;
            end if;
         end loop;
      end if;
      if Open (Z) then
         M.Row_Z := Z;
         M.Use_For := For_Store;
         if Task_Tools then
            M.Duty := (if Site_Tools then Level_Ground else Hands_Free);
            if Needs_Kit (M) then
               Seek_Kit (I, In_Person => True);
               if M.State /= To_Kit then
                  M.Row_Z := 0;
               end if;
               return True;
            end if;
         end if;
         if M.Carried = 0 then
            for Local in reverse Boolean loop
               for J in 1 .. N_Cells loop
                  declare
                     C : Cell renames Cells (J);
                  begin
                     if (C.Zone = Z) = Local and then C.Kind = Apples and then C.Count > C.Outgoing
                       and then not Failed (M, Cell_Base + J) and then Go_Take (I, Apples, 1, For_Store, Source => J)
                     then
                        M.Row_Z := Z;
                        return True;
                     end if;
                  end;
               end loop;
            end loop;
         elsif Find_Spot (M, Z, True) then
            return True;
         end if;
      end if;
      M.Row_Z := 0;
      Remember_Failure (M, Plant_Fail);
      return False;
   end Offer;

   procedure Step (I : Positive) is
      M : Member renames Band (I);
      Ok : Boolean;
      Goal : constant Vec3 := M.Spot;
      procedure Stop is
      begin
         Interrupt (M, I);
         Remember_Failure (M, Plant_Fail);
      end Stop;
   begin
      if not Open (M.Row_Z) or else not Spring or else M.Job /= Forester or else N_Trees = Max_Trees
        or else M.Carry /= Apples or else M.Carried /= 1 or else (Site_Tools and then not M.Gear (EQ.Shovel))
      then
         Stop;
      elsif M.State = To_Orchard then
         Keep_Route_Good (M, Ok);
         if not Ok then
            Stop;
         elsif Walk (M, Goal, 0.80) then
            M.Work := 0.0;
            M.State := Planting;
         end if;
      else
         M.Work := M.Work + Tick_S * Work_Rate (M, Site_Work);
         if M.Work < Set_S then
            return;
         end if;
         declare
            T : constant Tree_Info := Site (M.Row_Z, B (M.Spot.X), B (M.Spot.Y));
            X : constant Integer := T.Bx / Tree_Cell_B;
            Y : constant Integer := T.By / Tree_Cell_B;
         begin
            if not T.Valid or else T.Bz /= B (M.Spot.Z) or else Raw_Free (Apples) < Reserves (Apples)
              or else (for some H of Band (1 .. N_Members) => not H.Is_Dead and then Flat_Dist (H.Pos, M.Spot) < 0.4)
            then
               Stop;
               return;
            end if;
            Cut_Plants (T.Bx, T.By, T.Bz - 1);
            Place (T);
            N_Trees := N_Trees + 1;
            Trees (N_Trees) := (I => X, J => Y, Info => T, Planted => Year_Now + 1, others => <>);
            Tree_Of.Insert (Key_Of (X, Y, 0), N_Trees);
            if Site_Tools then
               Used_Tool (M, EQ.Shovel);
            end if;
            M.Carry := Nothing;
            M.Carried := 0;
            M.Row_Z := 0;
            M.State := Idle;
            M.Work := 0.0;
            M.Wait := 0.0;
         end;
      end if;
   end Step;

   procedure Withdraw (Z : Positive) is
   begin
      for I in 1 .. N_Members loop
         if Band (I).Row_Z = Z then
            Interrupt (Band (I), I);
         end if;
      end loop;
   end Withdraw;

   function Valid return Boolean is
      Any : Boolean := False;
   begin
      for K in 1 .. N_Trees loop
         if Trees (K).Planted > 0 then
            declare
               T : Tree_Info renames Trees (K).Info;
            begin
               if T.Kind /= Apple or else T.Trunk_W /= 1 or else T.Trunk_H not in Whip | Maiden | Mature_Apple_H
                 or else T.Bx not in 5 .. Size_B - 6 or else T.By not in 5 .. Size_B - 6
                 or else T.Bz not in 2 .. Height_B - Mature_Apple_H - 4
                 or else Trees (K).I /= T.Bx / Tree_Cell_B or else Trees (K).J /= T.By / Tree_Cell_B
               then
                  return False;
               end if;
               Any := True;
            end;
         end if;
      end loop;
      for I in 1 .. N_Members loop
         declare
            M : Member renames Band (I);
         begin
            if M.Row_Z = 0 then
               if M.State in To_Orchard | Planting then
                  return False;
               end if;
            elsif M.Is_Dead or else M.Job /= Forester or else M.Row_Z > N_Zones or else M.Farm_Z > 0
              or else Zones (M.Row_Z).Purpose /= Orchard or else Zones (M.Row_Z).Leaving
              or else M.State not in Idle | To_Kit | Exchanging | Servicing | To_Take | Taking | To_Orchard | Planting
              or else (M.State in To_Orchard | Planting and then
                         (M.Carry /= Apples or else M.Carried /= 1
                          or else M.Spot.X not in 0.0 .. Float (Size_B) * 0.25
                          or else M.Spot.Y not in 0.0 .. Float (Size_B) * 0.25
                          or else M.Spot.Z not in 0.0 .. Float (Height_B) * 0.25))
              or else (M.State in To_Take | Taking and then
                         (M.Cell not in 1 .. N_Cells or else Cells (M.Cell).Kind /= Apples or else M.Due /= 1))
              or else (for some J in 1 .. I - 1 => Band (J).Row_Z = M.Row_Z)
            then
               return False;
            else
               Any := True;
            end if;
         end;
      end loop;
      return Any;
   end Valid;
end Apple_Rows;
