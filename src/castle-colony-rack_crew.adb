separate (Castle.Colony)
package body Rack_Crew is
   use Train_Goods;
   S : RD.Shipment renames Rack_Move;
   C : Cart_Rec renames Carts (2);
   Rack_Fail : constant := 31_106;
   Join_S : constant := 8.0;
   Set_S : constant := 1.8;

   --  Grading the square can lower the ground under the hooks by
   --  several steps. Keep the same footprint. Only a new counter or
   --  frontage calls for dismantling the rack and carrying it away.
   Relocate : Boolean := False;

   procedure Check_Site is
      P : Vec3;
   begin
      Relocate := False;
      if S.Phase in RD.Established | RD.Folding | RD.Moving then
         return;
      end if;
      P := Proposed_Rack;
      if Flat_Dist (S.Target.Base, P) < 0.05 and then Dot (S.Target.X, Proposed_Across) > 0.999 then
         S.Target.Base.Z := P.Z;
      elsif S.Phase = RD.Installed then
         Relocate := True;
      end if;
   end Check_Site;

   function Parked return Boolean is
     (C.Set and then not C.Bound and then not C.Towed and then C.By = 0 and then C.Loads = 0);

   function Source (Trip : RD.Shipment) return Vec3 is
     (if Trip.Loose.Z > 0.0 then Trip.Loose
      elsif Trip.Phase = RD.Unloading then Rack_At (C.P, C.Turn, Trip.Next)
      elsif Trip.Phase = RD.Folding then Trip.Origin.Base
      else RD.Folded_At (Trip.Origin, Trip.Next));

   function View return Rack_View is
      V : Rack_View := (Shipment => S, others => <>);
      function Progress (Seconds : Float) return Float is
        (Float'Min (1.0, (Band (S.Hand).Work + Blend * Tick_S * Work_Rate (Band (S.Hand), Handling)) / Seconds));
   begin
      if not RD.Pending (S) then
         return V;
      end if;
      if S.Hand /= 0 then
         case Band (S.Hand).State is
            when To_Rack_Load => V.Action := Fetching;
            when Lift_Rack_Load =>
               V.Action := Lifting_Load;
               V.Progress := Progress (Lift_Load_S);
            when Carry_Rack_Load => V.Action := Bearing;
            when Set_Rack_Load =>
               V.Action := Lowering;
               V.Progress := Progress (Set_S);
            when Join_Rack =>
               V.Action := Assembling;
               V.Progress := Progress (Join_S);
            when others => raise Program_Error;
         end case;
      end if;
      if S.Phase = RD.Unloading then
         for K in S.Next .. Rack_Load'Last loop
            V.On_Bed (K) := RD.At_Source (S, K) and then
              (K /= S.Next or else V.Action in Waiting | Fetching
               or else (K in RD.Pails and then V.Action = Lifting_Load and then V.Progress < 0.55));
         end loop;
      end if;
      V.From_Cart := S.Phase = RD.Unloading and then S.Loose.Z = 0.0 and then V.Action in Waiting .. Lifting_Load;
      if S.Phase /= RD.Folding and then V.Action in Bearing .. Assembling then
         V.Place := RD.Set_Down (S.Target, S.Next);
         V.Turn := Arctan (S.Target.X.Y, S.Target.X.X);
      else
         V.Place := Source (S);
         V.Turn := (if V.From_Cart then C.Turn else Arctan (S.Origin.X.Y, S.Origin.X.X));
      end if;
      return V;
   end View;

   --  Off_Cart or an obstacle can shift a requested stand. Check the
   --  actual endpoint and its floor before committing either leg.
   function Approach (M : in out Member; Trip : RD.Shipment; Collect : Boolean) return Boolean is
      P : constant Vec3 := (if Collect then Source (Trip) else RD.Set_Down (Trip.Target, Trip.Next));
      Bed : constant Boolean := Collect and then Trip.Phase = RD.Unloading and then Trip.Loose.Z = 0.0;
      Loose : constant Boolean := Collect and then Trip.Loose.Z > 0.0;
      X : constant Vec3 := (if Bed then (Cos (C.Turn), Sin (C.Turn), 0.0)
                            elsif Collect then Trip.Origin.X else Trip.Target.X);
      Y : constant Vec3 := (-X.Y, X.X, 0.0);
      Floor : constant Float := (if Bed then C.P.Z elsif Loose then P.Z
                                 elsif Collect then Trip.Origin.Base.Z else Trip.Target.Base.Z);
      Centre : constant Vec3 := (P.X, P.Y, Floor);
      --  The pails stand clear of the folded sill but still within
      --  reach from the usual spots beside their hooks. Keep those
      --  approaches and check the actual reach to the pail below.
      Anchor : constant Vec3 :=
        (if Collect and then Trip.Phase = RD.Moving and then not Loose and then Trip.Next in RD.Pails
         then RD.Set_Down (Trip.Origin, Trip.Next) else Centre);
      Offsets : constant array (1 .. 3) of Float := [0.0, -0.30, 0.30];
      function Reach (Q : Vec3) return Boolean is
      begin
         if not Route_To (M, Q, 0.24, Budget => 20_000) then
            return False;
         end if;
         declare
            Last : constant Vec3 := (if M.Route.N > 0 then M.Route.Pts (M.Route.N).P else M.Pos);
         begin
            return Flat_Dist (Last, Anchor) <= (if Bed then 1.12 else 0.90)
              and then (Anchor = Centre or else Flat_Dist (Last, Centre) <= 0.90)
              and then abs (Last.Z - Floor) <= 0.55;
         end;
      end Reach;
   begin
      if Loose then
         return Reach (Centre) or else Reach (Centre - Y * 0.55);
      end if;
      for Side in 1 .. 2 loop
         declare
            Sign : constant Float := (if Side = 1 then 1.0 else -1.0);
            Aim : constant Vec3 :=
              (if Bed then Centre + Y * (Sign * 1.01 - Dot (Centre - C.P, Y))
               else Anchor - Y * (Sign * 0.62));
         begin
            for D of Offsets loop
               if Reach (Aim + X * D) then
                  return True;
               end if;
            end loop;
         end;
      end loop;
      return False;
   end Approach;

   function Send (I : Positive) return Boolean is
      M : Member renames Band (I);
      Trip : RD.Shipment := S;
   begin
      if S.Phase = RD.Installed and then (not Relocate or else not AG.All_In (Poles)) then
         return False;
      end if;
      if M.Job = Cook or else M.Carried /= 0 or else M.Carried_Stew /= 0 or else M.Gear /= EQ.Empty
        or else M.Parcel.In_Hand or else M.Use_For /= For_Store or else M.Produce.Farm > 0
        or else M.Ladder_Log > 0 or else M.Row_Z > 0 or else M.Hearth_H > 0 or else M.Bee_Z > 0
        or else M.Farm_Z > 0 or else M.Tree > 0 or else M.After_Rack /= Reconsider
      then
         return False;
      end if;
      if S.Hand > 0 then
         if S.Phase /= RD.Unloading or else Band (S.Hand).State not in Carry_Rack_Load .. Join_Rack
           or else not Parked or else not RD.More (S)
         then
            return False;
         end if;
         --  Plan the next empty walk while the first worker crosses
         --  the square. Only the current hand can take a load.
         RD.Finish (Trip);
      elsif S.Phase = RD.Installed then
         --  Let the last exchange finish at the old location. No new
         --  borrower can reserve a bundle once it has been folded.
         declare
            Goal : constant Vec3 := Proposed_Rack;
         begin
            if (for some J in 1 .. N_Members =>
                  Band (J).State in To_Kit .. Passing_Kit or else Band (J).Parcel.In_Hand)
            then
               return False;
            end if;
            Trip := RD.Pack (Kit_On_Rack, (Goal, Proposed_Across), S.Target);
         end;
      elsif S.Phase = RD.Unloading and then S.Loose.Z = 0.0 and then not Parked then
         return False;
      end if;
      if Failed (M, Rack_Fail) then
         return False;
      end if;
      --  Prove access to the far end before dismantling the old
      --  counter. The way is checked again at each pickup.
      if (S.Phase = RD.Installed and then not Approach (M, Trip, Collect => False))
        or else not Approach (M, Trip, Collect => True)
      then
         Remember_Failure (M, Rack_Fail, Seconds => 20);
         return False;
      end if;
      Release (M, I);
      if S.Hand = 0 then
         S := Trip;
         S.Hand := I;
      else
         S.Relief := I;
      end if;
      M.Duty := Hands_Free;
      M.State := To_Rack_Load;
      M.Work := 0.0;
      M.Spot := Source (Trip);
      return True;
   end Send;

   procedure Step (I : Positive) is
      M : Member renames Band (I);
      Collect : constant Boolean := M.State in To_Rack_Load | Lift_Rack_Load;
      Ok : Boolean;
      procedure Leave is
      begin
         Release (M, I);
         Remember_Failure (M, Rack_Fail, Seconds => 12);
         M.Route.N := 0;
         M.State := Idle;
         M.Work := 0.0;
         M.Wait := 0.3;
      end Leave;
   begin
      if S.Relief = I then
         Keep_Route_Good (M, Ok);
         if not Ok or else not Parked or else (Walk_On (M, 0.0) and then Flat_Dist (M.Pos, M.Spot) > 1.15) then
            Leave;
         end if;
         return;
      end if;
      pragma Assert (S.Hand = I);
      if Collect and then S.Phase = RD.Unloading and then S.Loose.Z = 0.0
        and then (not Parked or else Flat_Dist (M.Spot, Source (S)) > 0.01)
      then
         Leave;
         return;
      end if;
      case Rack_Trip (M.State) is
         when To_Rack_Load | Carry_Rack_Load =>
            Keep_Route_Good (M, Ok);
            if not Ok then
               Leave;
            elsif Walk_On (M, 0.0, (if Collect then 1.0 else 0.84)) then
               if Flat_Dist (M.Pos, M.Spot) > (if Collect then 1.15 else 0.92) then
                  Leave;
               else
                  M.State := (if S.Phase = RD.Folding then Join_Rack
                              elsif Collect then Lift_Rack_Load else Set_Rack_Load);
                  M.Work := 0.0;
               end if;
            end if;
         when Lift_Rack_Load =>
            M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
            if M.Work >= Lift_Load_S then
               if Approach (M, S, Collect => False) then
                  S.Loose := (0.0, 0.0, 0.0);
                  M.Spot := RD.Set_Down (S.Target, S.Next);
                  M.State := Carry_Rack_Load;
                  M.Work := 0.0;
               else
                  Leave;
               end if;
            end if;
         when Set_Rack_Load | Join_Rack =>
            M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
            if M.Work >= (if M.State = Join_Rack then Join_S else Set_S) then
               if S.Phase = RD.Folding then
                  S.Phase := RD.Moving;
                  S.Hand := 0;
                  M.State := Idle;
                  M.Wait := 0.0;
               elsif S.Next = Lower_Sill and then M.State = Set_Rack_Load then
                  M.State := Join_Rack;
               else
                  RD.Finish (S);
                  M.State := Idle;
                  M.Wait := 0.0;
               end if;
               M.Work := 0.0;
            end if;
      end case;
   end Step;
end Rack_Crew;
