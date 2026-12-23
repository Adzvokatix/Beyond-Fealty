separate (Castle.Colony)
package body Packs is
   --  Only the exposed layer can leave. Several people can carry
   --  loads at once, but only one person can reach over the rail.
   Pack_Fail : constant := 31_105;

   function From_Rack (M : in out Member; P : Vec3) return Boolean is
      C : Cart_Rec renames Carts (Baggage_Cart);
      Across : constant Vec3 := (-Sin (C.Turn), Cos (C.Turn), 0.0);
      Near : constant Float := (if Dot (Across, M.Pos - P) > 0.0 then 1.0 else -1.0);
   begin
      for Side in 1 .. 2 loop
         declare
            Aim : constant Vec3 := (P.X, P.Y, C.P.Z);
            Sign : constant Float := (if Side = 1 then Near else -Near);
            Goal : constant Vec3 := Aim + Across * (Sign * 1.04 - Dot (Across, Aim - C.P));
         begin
            if Route_To (M, Goal, 0.35) then
               return True;
            end if;
         end;
      end loop;
      return False;
   end From_Rack;

   function Approach (M : in out Member; K : Pitch_Number) return Boolean is
      Goal : constant Vec3 := At_Front (K);
      T : constant Tent_View := Pitch (K);
   begin
      --  Approach from the open side even when a bed has already
      --  been made. A new street can move this entire row inwards.
      for J in 0 .. 2 loop
         declare
            Offset : constant Float := (case J is when 0 => 0.0, when 1 => -0.46, when others => 0.46);
            Stand : constant Vec3 := Goal - T.Outward * 0.67 + T.Across * Offset;
         begin
            if Route_To (M, Stand, 0.32) then
               return True;
            end if;
         end;
      end loop;
      return False;
   end Approach;

   --  A household keeps its own equipment. Leave the kit within
   --  reach in case the roof is lost or the sleeping places change.
   function Send_To_Tent (I : Positive) return Boolean is
      M : Member renames Band (I);
      Rows : constant Tent_List := Camp_Tents;
   begin
      for K in Rows'Range loop
         declare
            T : Tent_View renames Rows (K);
         begin
            if T.Hand = 0 and then (if Bind_Now (T) then T.Folded < 1.0 else T.Folded > 0.0)
              and then Approach (M, K)
            then
               Release (M, I);
               Bindings (K).Hand := I;
               M.State := To_Tent;
               M.Spot := At_Front (K);
               M.Work := 0.0;
               return True;
            end if;
         end;
      end loop;
      return False;
   end Send_To_Tent;

   function Send (I : Positive) return Boolean is
      M : Member renames Band (I);
      C : Cart_Rec renames Carts (Baggage_Cart);
      Ready : constant Boolean := C.Set and then not C.Bound and then not C.Towed and then C.By = 0;
      Busy : Natural := 0;
   begin
      if M.Job = Cook or else Failed (M, Pack_Fail) then
         return False;
      end if;
      for P of Tent_Kit loop
         if P.Hand > 0 then
            if Band (P.Hand).State in To_Baggage | Taking_Pack then
               return False;
            end if;
            Busy := Busy + 1;
         end if;
      end loop;
      if Busy >= 4 then
         return False;
      end if;
      for Kind in Train_Goods.Camp_Load loop
         for K in Pitch_Number loop
            declare
               P : Row_Pack renames Tent_Kit (Kind, K);
            begin
               --  A long walk or a dropped load can leave this row
               --  behind the others. Wait for its own sheet, then frame.
               if P.Hand = 0 and then not P.Here then
                  --  Do not skip over the exposed load. In particular
                  --  the short row's stack has only three blankets.
                  if (Kind = Train_Goods.Poles and then not Tent_Kit (Train_Goods.Fly, K).Here)
                    or else (Kind = Train_Goods.Blankets and then not Tent_Kit (Train_Goods.Poles, K).Here)
                    or else (P.Loose.Z = 0.0 and then not Ready)
                  then
                     return False;
                  end if;
                  declare
                     V : constant Camp_Pack_View := Camp_Pack (Kind, K);
                  begin
                     if (if V.From_Rack then From_Rack (M, V.Place) else Route_To (M, V.Place, 0.6)) then
                        Release (M, I);
                        P.Hand := I;
                        M.State := To_Baggage;
                        M.Work := 0.0;
                        M.Spot := V.Place;
                        return True;
                     end if;
                  end;
                  Remember_Failure (M, Pack_Fail, Seconds => 15);
                  return False;
               end if;
            end;
         end loop;
      end loop;
      --  Finish all deliveries before binding any of the kits.
      return Busy = 0 and then (N_Houses > 0 or else (for some J in 1 .. N_Members => Band (J).Is_Dead)
                               or else (for some T of Bindings => T.Folded > 0.0 or else T.Transfer = Strike_Pitch))
        and then Send_To_Tent (I);
   end Send;

   procedure Leave (I : Positive) is
      M : Member renames Band (I);
   begin
      Release (M, I);
      M.Route.N := 0;
      M.Work := 0.0;
      M.Wait := 0.3;
      M.State := Idle;
      Remember_Failure (M, Pack_Fail, Seconds => 12);
   end Leave;

   procedure Tend (I : Positive) is
      M : Member renames Band (I);
      Ok : Boolean;
   begin
      for K in Bindings'Range loop
         if Bindings (K).Hand = I then
            declare
               B : Tent_Binding renames Bindings (K);
               Goal : constant Vec3 := At_Front (K);
               --  A returning resident reverses the work, including
               --  a partly opened or lowered sheet left by another hand.
               Closing : constant Boolean := Bind_Now (Camp_Tents (K));
               Change : constant Float := Tick_S * Work_Rate (M, Handling) / 12.0;
            begin
               if (if Closing then B.Folded = 1.0 else B.Folded = 0.0) then
                  B.Hand := 0;
                  M.Route.N := 0;
                  M.State := Idle;
                  M.Work := 0.0;
                  return;
               end if;
               if Flat_Dist (M.Spot, Goal) > 0.01 then
                  if not Approach (M, K) then
                     Leave (I);
                     return;
                  end if;
                  M.Spot := Goal;
                  M.State := To_Tent;
               end if;
               if M.State = To_Tent then
                  Keep_Route_Good (M, Ok);
                  if not Ok then
                     Leave (I);
                  elsif Walk_On (M, 0.0, 1.0) then
                     if Flat_Dist (M.Pos, Goal) > 1.18 then
                        Leave (I);
                     else
                        M.State := Tending_Tent;
                     end if;
                  end if;
                  return;
               end if;
               B.Folded := (if Closing then Float'Min (1.0, B.Folded + Change)
                            else Float'Max (0.0, B.Folded - Change));
               return;
            end;
         end if;
      end loop;
      Leave (I);
   end Tend;

   procedure Step (I : Positive) is
      M : Member renames Band (I);
      V : constant Camp_Pack_View := Hand_Pack (I);
      P : Row_Pack renames Tent_Kit (V.Kind, V.Row);
      C : Cart_Rec renames Carts (Baggage_Cart);
      Goal : constant Vec3 := At_Front (V.Row);
      Ok : Boolean;

      function Way_In return Boolean is
      begin
         if not Approach (M, V.Row) then
            return False;
         end if;
         M.Spot := Goal;
         M.State := To_Pitch;
         M.Work := 0.0;
         return True;
      end Way_In;
   begin
      if V.From_Rack and then (not C.Set or else C.Bound or else C.Towed or else C.By > 0
                              or else Flat_Dist (M.Spot, V.Place) > 0.01)
      then
         --  Clear a new plot first. An unlifted bundle goes with the cart.
         Leave (I);
         return;
      end if;
      if M.State in To_Pitch | Unrolling and then Flat_Dist (M.Spot, Goal) > 0.01 then
         if not Way_In then
            Leave (I);
         end if;
         return;
      end if;
      if M.State in To_Baggage | To_Pitch then
         Keep_Route_Good (M, Ok);
         if not Ok then
            Leave (I);
         elsif Walk_On (M, 0.0, (if M.State = To_Pitch then 0.84 else 1.0)) then
            if Flat_Dist (M.Pos, M.Spot) > (if V.From_Rack then 1.68 else 1.18) then
               Leave (I);
            else
               M.State := (if M.State = To_Baggage then Taking_Pack else Unrolling);
               M.Work := 0.0;
            end if;
         end if;
         return;
      end if;
      M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
      if M.State = Taking_Pack then
         if M.Work >= Lift_Load_S then
            if Way_In then
               P.Loose := (0.0, 0.0, 0.0);
            else
               Leave (I);
            end if;
         end if;
      elsif M.Work >= Unroll_S (V.Kind) then
         P := (Here => True, others => <>);
         if Bindings (V.Row).Transfer = Carry_Pitch
           and then (for all Kind in Train_Goods.Camp_Load => Tent_Kit (Kind, V.Row).Here)
         then
            --  Empty rows travel as spare kits. Leave them bound.
            if Camp_Tents (V.Row).Occupied = 0 then
               Bindings (V.Row).Folded := 1.0;
            end if;
            Bindings (V.Row).Transfer := Keep_Pitch;
         end if;
         M.State := Idle;
         M.Work := 0.0;
         M.Wait := 0.1;
      end if;
   end Step;
end Packs;
