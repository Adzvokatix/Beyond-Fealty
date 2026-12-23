separate (Castle.Colony)
package body Loose_Timber is
   --  Log_Stack lays up to three one-metre logs side by side.
   Radius : constant Float := 0.60;
   Marked : array (1 .. Max_Piles) of Positive;
   Last : Natural := 0;

   --  Use the surveyed zone, including new bays and the grazing area.
   --  A cut from outside can also fall across an entry or the fence.
   function On_Stable (P : Vec3) return Boolean is
     (for some Z in 1 .. N_Zones => Zones (Z).Kind = Stable_Zone and then Zones (Z).N > 0
        and then On_Order (P, Radius, Z));

   --  A new order takes timber already on its ground. Include fresh
   --  cuts on stables even when stores have room. Derive that need on
   --  load too, without changing an older save's clearance flags.
   procedure Check is
   begin
      Last := 0;
      for K in 1 .. N_Piles loop
         if Clear_Timber_On and then Labour_On and then Piles (K).Count > 0
           and then (if Piles (K).Clear_First then On_Order (Piles (K).Centre, Radius)
                     else On_Stable (Piles (K).Centre))
         then
            Last := Last + 1;
            Marked (Last) := K;
         else
            Piles (K).Clear_First := False;
         end if;
      end loop;
   end Check;

   procedure Mark (Line : Path_Seg) is
   begin
      if Clear_Timber_On and then Labour_On and then not Square_Own_Path (Line) then
         for K in 1 .. N_Piles loop
            if Piles (K).Count > 0 and then Seg_Dist (Piles (K).Centre, Line) <= Radius + Path_Width_M / 2.0 then
               Piles (K).Clear_First := True;
            end if;
         end loop;
         Check;
      end if;
   end Mark;

   procedure Mark (Zone : Positive) is
   begin
      if Clear_Timber_On and then Labour_On then
         for K in 1 .. N_Piles loop
            if Piles (K).Count > 0 and then On_Order (Piles (K).Centre, Radius, Zone) then
               Piles (K).Clear_First := True;
            end if;
         end loop;
         Check;
      end if;
   end Mark;

   function Needed (K : Positive) return Boolean is
     (for some J in 1 .. Last => Marked (J) = K);

   function In_Way (P : Vec3; Margin : Float) return Boolean is
     (for some J in 1 .. Last => Flat_Dist (P, Piles (Marked (J)).Centre) <= Radius + Margin);

   function Send (I : Positive) return Boolean is
      M : Member renames Band (I);
      Best : Natural := 0;
      Dist : Float := Float'Last;
   begin
      if Last = 0 or else M.Carried > 0 or else M.Job /= Forester or else M.Use_For /= For_Store then
         return False;
      end if;
      for J in 1 .. Last loop
         declare
            K : constant Positive := Marked (J);
            P : Pile renames Piles (K);
            D : constant Float := Flat_Dist (M.Pos, P.Centre);
         begin
            if P.Count > P.Claimed and then D < Dist and then not Failed (M, Pile_Base_Id + K) then
               Dist := D;
               Best := K;
            end if;
         end;
      end loop;
      if Best = 0 then
         return False;
      end if;
      if Task_Tools and then M.Gear /= EQ.Empty then
         M.Duty := Hands_Free;
         Seek_Kit (I, In_Person => True);
         return M.State = To_Kit;
      end if;
      return Go_Haul (I, Best);
   end Send;

   --  A place reserved for putting timber down can still look empty
   --  to the next cutter. Pickup claims count only logs already there.
   function Coming (K : Positive) return Natural is
      N : Natural := 0;
   begin
      for I in 1 .. N_Members loop
         if Band (I).State in To_Store | Storing and then Band (I).Cell = 0 and then Band (I).Pile = K then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Coming;

   function Vacant (K : Positive) return Boolean is
     (Piles (K).Count = 0 and then Piles (K).Claimed = 0 and then Coming (K) = 0);

   function Room_For_Drop return Boolean is
     (N_Piles < Max_Piles or else (for some K in 1 .. N_Piles => Vacant (K)));

   --  A log lifted by the camp team must still have a place if the
   --  hand falls. Protect the last slot only while actually carrying.
   function Slot (Dropped : Boolean := False) return Natural is
   begin
      if not Dropped and then N_Piles >= Max_Piles - 1 and then Loan.Slot > 0
        and then Band (Trains (Loan.Slot).Leader).Carried = 1
      then
         declare
            Free : Natural := Max_Piles - N_Piles;
         begin
            for K in 1 .. N_Piles loop
               Free := Free + Boolean'Pos (Vacant (K));
               exit when Free > 1;
            end loop;
            if Free <= 1 then
               return 0;
            end if;
         end;
      end if;
      for K in 1 .. N_Piles loop
         if Vacant (K) then
            return K;
         end if;
      end loop;
      if N_Piles < Max_Piles then
         N_Piles := N_Piles + 1;
         return N_Piles;
      end if;
      return 0;
   end Slot;

   function Clear (P : Vec3) return Boolean is (Safe_Ground.Clear (P, Radius));

   function Room_Beside (P : Vec3; Except : Natural := 0) return Boolean is
     (for all J in 1 .. N_Piles =>
        J = Except or else Flat_Dist (Piles (J).Centre, P) > 1.4 or else (Piles (J).Count = 0 and then Coming (J) = 0));

   --  Aim away from roads and stable sites before laying out the
   --  logs. Stay on the far side of the stump from the person cutting.
   --  The cut can only reach as far as this trunk could actually fall.
   procedure After_Cut (K, Tree : Positive; From : Vec3) is
      Load : Pile renames Piles (K);
      Base : constant Vec3 := Tree_Base (Tree);
      Reach : constant Float := Float'Min (3.5, 0.25 * Float (Trees (Tree).Info.Trunk_H));
      By_Road : constant Boolean := Clear_Timber_On and then Labour_On and then Camp_Built
        and then By_Lane (Load.Centre, Radius);

      function Try (Turn, R : Float) return Boolean is
         X : constant Float := Base.X + R * Cos (Turn);
         Y : constant Float := Base.Y + R * Sin (Turn);
         P : constant Vec3 := (X, Y, Castle.Nav.Surface_Z (X, Y));
      begin
         if abs (P.Z - Base.Z) > 0.75 or else not Room_Beside (P, Except => K)
           or else not Clear (P)
           or else Castle.Nav."/="
             (Castle.Nav.Plan (From, P, Budget => 20_000, Within => Own_Region, Refuse => True).Result, Castle.Nav.Found)
         then
            return False;
         end if;
         Load.Centre := P;
         Load.Turn := Turn;
         return True;
      end Try;
   begin
      if not Clear_Timber_On or else not Labour_On then
         return;
      end if;
      if not Camp_Built then
         if On_Stable (Load.Centre) then
            Check;
         end if;
         return;
      end if;
      if By_Road or else On_Stable (Load.Centre) then
         --  Try straight ahead, then either side in 22.5 degree steps.
         for Step in 0 .. 4 loop
            for N in 0 .. 5 loop
               declare
                  R : constant Float := Half_W (Tree) + 1.0 + Float (N) * 0.5;
                  Angle : constant Float := Float (Step) * Ada.Numerics.Pi / 8.0;
               begin
                  exit when R > Reach;
                  if Try (Load.Turn + Angle, R) or else (Step > 0 and then Try (Load.Turn - Angle, R)) then
                     return;
                  end if;
               end;
            end loop;
         end loop;
      end if;
      --  A narrow pass or a full store still needs the actual lifts.
      --  Where the lane only brushes a plot, the plot keeps that ground.
      if On_Stable (Load.Centre) or else (By_Road and then On_Path (Load.Centre.X, Load.Centre.Y))
        or else (not Room_For (Wood) and then On_Order (Load.Centre, Radius))
      then
         Load.Clear_First := True;
         Check;
      end if;
   end After_Cut;

   function Set_Aside (M : in out Member; Origin : Pile) return Boolean is
      function Head_For (K : Positive) return Boolean is
      begin
         if not Route_To (M, Piles (K).Centre, 0.6, Refuse => True) then
            return False;
         end if;
         M.Cell := 0;
         M.Pile := K;
         M.State := To_Store;
         return True;
      end Head_For;
      K : Natural;
   begin
      --  Keep the cutter's loads together, including when two helpers
      --  leave before the first of them reaches the new stack.
      for J in 1 .. N_Piles loop
         declare
            S : Pile renames Piles (J);
         begin
            if S.Owner = Origin.Owner and then Flat_Dist (S.Centre, Origin.Centre) <= 16.0
              and then S.Count + Coming (J) in 1 .. 5 and then Clear (S.Centre) and then Head_For (J)
            then
               return True;
            end if;
         end;
      end loop;
      K := Slot;
      if K = 0 then
         return False;
      end if;
      for R in 1 .. 8 loop
         for D in 0 .. 15 loop
            declare
               A : constant Float := Float (D) * Ada.Numerics.Pi / 8.0;
               X : constant Float := Origin.Centre.X + Float (2 * R) * Cos (A);
               Y : constant Float := Origin.Centre.Y + Float (2 * R) * Sin (A);
               P : constant Vec3 := (X, Y, Castle.Nav.Surface_Z (X, Y));
            begin
               if abs (P.Z - M.Pos.Z) <= 2.0 and then Clear (P)
                 and then Room_Beside (P)
               then
                  Piles (K) := (Centre => P, Turn => Origin.Turn, Owner => Origin.Owner, others => <>);
                  if Head_For (K) then
                     return True;
                  end if;
               end if;
            end;
         end loop;
      end loop;
      return False;
   end Set_Aside;

   procedure Lift (I : Positive) is
      M : Member renames Band (I);
      K : constant Positive := M.Pile;
   begin
      Release (M, I);
      M.Use_For := For_Store;
      M.Carry := Wood;
      M.Carried := 1;
      if (Room_For (Wood) and then Go_Store (I)) or else Set_Aside (M, Piles (K)) then
         Piles (K).Count := Piles (K).Count - 1;
         if Piles (K).Count = 0 then
            Check;
         end if;
      else
         --  No safe place to put it. Leave the log in its original stack.
         Remember_Failure (M, Pile_Base_Id + K);
         M.Carry := Nothing;
         M.Carried := 0;
         M.State := Idle;
         M.Wait := 1.0;
      end if;
   end Lift;

   procedure Stack (I : Positive) is
      M : Member renames Band (I);
      P : Pile renames Piles (M.Pile);
      Ok : Boolean := True;
   begin
      if M.State = To_Store then
         Keep_Route_Good (M, Ok);
         if Ok and then Walk (M, P.Centre, 0.55) then
            M.Spot := P.Centre;
            M.State := Storing;
            M.Work := 0.0;
         end if;
      else
         M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
         if M.Work >= Store_S then
            Ok := Clear (P.Centre);
            if Ok then
               P.Count := P.Count + 1;
               M.Pile := 0;
               M.Carry := Nothing;
               M.Carried := 0;
               M.State := Idle;
               M.Wait := 0.5;
            end if;
         end if;
      end if;
      if not Ok then
         declare
            Old : constant Pile := P;
         begin
            M.Pile := 0;
            M.State := Idle;
            if not Go_Store (I) and then not Set_Aside (M, Old) then
               M.Wait := 1.0;
            end if;
         end;
      end if;
   end Stack;
end Loose_Timber;
