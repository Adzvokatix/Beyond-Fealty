separate (Castle.Colony)
procedure Set_Pitches (First : Boolean) is
   Season : constant Castle.Climate.Season :=
     Castle.Climate.Season_Of (Castle.Climate.Day_Of_Year (Now_Hours));
   Warm : constant Boolean := Season in Castle.Climate.Spring | Castle.Climate.Summer;
   --  Outside, allow a narrow strip for the guy ropes. Test the whole
   --  rectangle including the material a future stair or building owns.
   function Free (T : Tent_View; Survey : Boolean) return Boolean is
      Z : constant Integer := B (T.Centre.Z) - 1;
   begin
      --  Keep the full front open for people with loads. A passable
      --  gap by one wheel leaves the rest of a family facing the cart.
      for K in 1 .. N_Carts loop
         if Carts (K).Set then
            declare
               D : constant Vec3 := Carts (K).P - T.Centre;
            begin
               if Dot (D, T.Outward) in -3.95 .. 0.0 and then abs Dot (D, T.Across) < 2.75 then
                  return False;
               end if;
            end;
         end if;
      end loop;
      for U in -6 .. 6 loop
         for V in -9 .. 9 loop
            declare
               P : constant Vec3 := T.Centre + T.Outward * (Float (U) * 0.25) + T.Across * (Float (V) * 0.25);
               X : constant Integer := B (P.X);
               Y : constant Integer := B (P.Y);
               Row : constant Integer := (if Class_Of (Mat (X, Y, Z)) = Solid then Z
                                 elsif Class_Of (Mat (X, Y, Z - 1)) = Solid then Z - 1 else Z - 2);
            begin
               if Zone_Of_Block (X, Y) /= 0 or else Near_Path (P.X, P.Y, 0.35)
                 or else Cart_On_Block (X, Y, Margin => 2)
                 or else (N_Houses > 0 and then Site_Of_Block (X, Y, 0) /= 0)
                 or else Mat (X, Y, Row) not in Grass | Dirt | Sand | Gravel | Clay | Placer_Gravel | Bog_Iron
                 or else Mat (X, Y, Row + 1) not in Air | Tall_Grass | Wild_Grain | Wild_Vegetables
                 or else (Survey and then (for some H in 2 .. 12 => Class_Of (Mat (X, Y, Z + H)) = Solid))
               then
                  return False;
               end if;
            end;
         end loop;
      end loop;
      return True;
   end Free;

   --  Each sleeper has to get there and back. On the rim of a cut
   --  the drop may be walkable only in one direction.
   function Reachable (T : Tent_View) return Boolean is
   begin
      for Slot in 1 .. T.Places loop
         declare
            Feet : constant Vec3 := Berth (T, Slot);
            Way : constant Castle.Nav.Route := Castle.Nav.Plan (Cook_Side, Feet, Budget => 20_000, Within => Own_Region);
         begin
            if Way.Result /= Castle.Nav.Found or else Way.N = 0 or else Flat_Dist (Way.Pts (Way.N).P, Feet) > 0.35
              or else Castle.Nav.Plan (Feet, Cook_Side, Budget => 20_000, Within => Own_Region).Result /= Castle.Nav.Found
            then
               return False;
            end if;
         end;
      end loop;
      return True;
   end Reachable;

   --  The farm survey avoids outer pitches (By_Canvas). When a
   --  player marks the farm before camp is level, the fields get
   --  there first. Keep the same clearance for the skirt and guys.
   function Over_Field (P : Vec3) return Boolean is
     (for some J in 1 .. N_Zones =>
        Seeds.Farm (J) and then
          (for some S of Zones (J).Fields.Strips =>
             Agr.Marked (S) and then Agr.Inside (S, P, Margin => 3.4)));

   procedure Seek (K : Pitch_Number) is
      T : Tent_View := Pitch (K);
      Centre : Vec3;
      Z : Integer;
   begin
      --  Keep the short row by the kit rack. The other pitches face
      --  home, moving sideways past paths spreading from the square.
      for Ring in 0 .. 8 loop
         for Offset in 0 .. 10 loop
            Centre := Camp_At + T.Outward * (9.75 + Float (Ring))
              + T.Across * (Float ((Offset + 1) / 2) * (if Offset mod 2 = 0 then 1.25 else -1.25));
            Z := Ground_Row (B (Centre.X), B (Centre.Y), B (Camp_At.Z) - 1);
            if Z >= 0 and then abs (Z + 1 - B (Camp_At.Z)) <= 6
              and then (for all P of Outer_Pitches => P.Z = 0.0 or else Flat_Dist (Centre, P) >= 5.8)
              and then (for all H in 1 .. N_Horses => Flat_Dist (Centre, Horses (H).P) >= 3.7)
              and then (for all I in 1 .. N_Members => Flat_Dist (Centre, Band (I).Pos) >= 2.7)
              and then not Over_Field (Centre)
            then
               T.Centre := Centre;
               --  Set the fly at the higher edge. The poles extend
               --  through the skirts to the low side of the slope.
               for Lift in 0 .. Bed_Uneven_B loop
                  T.Centre.Z := Float (Z + 1 + Lift) * 0.25;
                  if abs (T.Centre.Z - Camp_At.Z) <= 1.5 and then Free (T, True) and then Reachable (T) then
                     Outer_Pitches (K) := T.Centre;
                     return;
                  end if;
               end loop;
            end if;
         end loop;
      end loop;
   end Seek;

   --  A whole row keeps its places after a pallet exchange. A load
   --  already set down stays on this ground until someone picks it
   --  up. A bundle in hand follows the new entrance on its next step.
   procedure Bring_In (K : Pitch_Number; Old : Tent_View) is
      Inner : Tent_View;
   begin
      if Pitch_By_Hand then
         Bindings (K) := (others => <>);
         for Kind in Train_Goods.Camp_Load loop
            if Tent_Kit (Kind, K).Here then
               declare
                  Offset : constant Float :=
                    (case Kind is when Train_Goods.Fly => -0.63, when Train_Goods.Poles => 0.0,
                                  when Train_Goods.Blankets => 0.63);
                  P : Vec3 := Old.Centre + Old.Outward * Offset;
                  Z : constant Integer := Ground_Row (B (P.X), B (P.Y), B (P.Z) - 1);
               begin
                  if Z >= 0 then
                     P.Z := Float (Z + 1) * 0.25;
                  end if;
                  Tent_Kit (Kind, K) := (Loose => P, others => <>);
                  Bindings (K).Transfer := Carry_Pitch;
               end;
            end if;
         end loop;
      end if;
      Outer_Pitches (K) := (0.0, 0.0, 0.0);
      Inner := Pitch (K);
      for I in 1 .. N_Members loop
         declare
            M : Member renames Band (I);
         begin
            if M.Placed and then M.Bed_Lo >= 0 then
               for Slot in 1 .. Old.Places loop
                  if Flat_Dist (M.Bed_At, Berth (Old, Slot)) < 0.01 then
                     M.Bed_At := Berth (Inner, Slot);
                     M.Bed_Lo := B (Inner.Centre.Z) - 1;
                     M.Bed_Hi := M.Bed_Lo;
                     if M.State in To_Bed | Sleeping and then not Housed (I) then
                        M.State := Idle;
                        M.Wait := 0.1;
                        M.Route.N := 0;
                     end if;
                     exit;
                  end if;
               end loop;
            end if;
         end;
      end loop;
   end Bring_In;
begin
   if not Full_Caravan or else not Tent_Camp then
      return;
   end if;
   for K in Pitch_Number loop
      if First and then Warm and then K /= North_Pitch then
         Seek (K);
      elsif Outer_Pitches (K).Z > 0.0 then
         declare
            T : constant Tent_View := Pitch (K);
         begin
            if Warm and then Free (T, False) then
               --  The order can be withdrawn before the loads leave.
               Bindings (K).Transfer := Keep_Pitch;
            elsif not Pitch_By_Hand or else not Tent_Kit (Train_Goods.Poles, K).Here then
               Bring_In (K, T);
            else
               declare
                  Row : constant Tent_View := Camp_Tents (K);
               begin
                  --  Nobody lowers the ridge on sleepers. Leave the
                  --  beds in place until the sheet and frame are down.
                  if Row.Folded = 1.0 and then Row.Hand = 0 and then not Row.In_Use then
                     Bring_In (K, T);
                  else
                     Bindings (K).Transfer := Strike_Pitch;
                  end if;
               end;
            end if;
         end;
      end if;
   end loop;
end Set_Pitches;
