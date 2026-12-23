separate (Serf_Check)
procedure Check_Turns is
   package CS renames Castle.Serfs;
   Floor : constant := 10.0;
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Face : Vec3 := (1.0, 0.0, 0.0);
   Corner, Steps : Boolean := False;
   Along : Vec3 := (0.0, 1.0, 0.0);
   function Offset (X, Y : Integer; Axis : Vec3) return Float is
     ((Float (X) + 0.5) * Axis.X + (Float (Y) + 0.5) * Axis.Y);
   Rise : Integer := 3;

   function Row (X, Y : Integer) return Integer is
     (if Steps then 40 + Integer'Min (4, Integer'Max (0, (X + 4) / 4))
      elsif Offset (X, Y, Face) < -0.001 and then (not Corner or else Offset (X, Y, Along) > 0.001) then 40 + Rise
      else 40);
   function Ground (Bx, By, Bz : Integer) return Boolean is (Bz < Row (Bx, By));
   function Block (A : Float) return Integer is (Integer (Float'Floor (4.0 * A)));
   function Height (P : Vec3) return Float is (0.25 * Float (Row (Block (P.X), Block (P.Y))));

   On_Wall, High, Poses : Natural := 0;
   Max_Lift, Stride, Settled, Stair_Error : Float := 0.0;

   --  The carpenter approaches the bank, turns along its foot and stops
   --  to face the bench. The walking map never leaves the lower terrace.
   procedure Turn_In (Speed : Float; Hz : Positive) is
      Toward : constant Vec3 := Face * (if Corner then 1.0 else -1.0);
      Bend : constant Vec3 := Up * Floor + Face * 0.31 - Along * (if Corner then 0.31 else 0.0);
      Start : constant Vec3 := Bend - Toward * 2.4;
      Goal : constant Vec3 := Bend + Along * 1.8;
      Work : constant Vec3 := Goal + Face * 0.70 + Up * 0.75;
      Eye : constant Vec3 := Goal + (3.0, 4.0, 2.0);
      Dt : constant Float := 1.0 / Float (Hz);
   begin
      CS.Clear;
      CS.Spawn_Lineup (1, Start, Arctan (Toward.Y, Toward.X), 4242, False);
      for N in 1 .. Integer ((4.2 / Speed + 1.3) * Float (Hz)) loop
         declare
            D : constant Float := Float (N) * Dt * Speed;
            Goal_Now : constant Vec3 :=
              (if D < 2.4 then Start + Toward * D elsif D < 4.2 then Bend + Along * (D - 2.4) else Goal);
         begin
            CS.Drive (1, Goal_Now, (if D < 4.2 then CS.Walk else CS.Put_Down), Work);
            CS.Update (Dt, Eye);
            declare
               P : constant Pose := CS.Posed (1);
               A : constant Float := CS.Rig_Of (1).Ankle;
               V : constant Vec3 := P.Foot (Left) - P.Foot (Right);
            begin
               Poses := Poses + 1;
               for Foot of P.Foot loop
                  if Height (Foot) > Floor then
                     On_Wall := On_Wall + 1;
                  end if;
                  Max_Lift := Float'Max (Max_Lift, abs (Foot.Z - A - Floor));
               end loop;
               Stride := Float'Max (Stride, Sqrt (V.X ** 2 + V.Y ** 2));
               if abs (CS.Where (1).Z - Floor) > 0.01 then
                  High := High + 1;
               end if;
            end;
         end;
      end loop;
      declare
         V : constant Vec3 := CS.Where (1) - Goal;
      begin
         Settled := Float'Max (Settled, Sqrt (Dot (V, V)));
      end;
   end Turn_In;

   procedure Stairs (Dir : Integer) is
      P : Vec3 := (0.0, 0.125, Floor);
      Eye : constant Vec3 := (0.0, 4.0, 12.0);
   begin
      CS.Clear;
      for N in 0 .. 180 loop
         P.X := 1.5 + Float (Integer'Min (N, 120) - 60) * 0.04 * Float (Dir);
         P.Z := Height (P);
         if N = 0 then
            CS.Spawn_Lineup (1, P, (if Dir > 0 then 0.0 else Ada.Numerics.Pi), 4242, False);
         end if;
         CS.Drive (1, P, (if N < 120 then CS.Walk else CS.Stand), P + (Float (Dir), 0.0, 0.0));
         CS.Update (1.0 / 30.0, Eye);
         if N = 180 then
            for Foot of CS.Posed (1).Foot loop
               Stair_Error := Float'Max (Stair_Error, abs (Foot.Z - CS.Rig_Of (1).Ankle - P.Z));
            end loop;
         end if;
      end loop;
   end Stairs;
begin
   CS.Set_Ground_Source (Ground'Unrestricted_Access);
   for K in 0 .. 7 loop
      declare
         A : constant Float := Float (K) * 0.7853982;
      begin
         Face := (Cos (A), Sin (A), 0.0);
      end;
      for Side_Of in Boolean loop
         Along := Cross (Up, Face) * (if Side_Of then -1.0 else 1.0);
         for Outside in Boolean loop
            Corner := Outside;
            for Rows in 1 .. 4 loop
               Rise := Rows;
               Turn_In (1.7, 30);
               Turn_In (2.15, 20);
               Turn_In (2.15, 10);
            end loop;
         end loop;
      end loop;
   end loop;
   Steps := True;
   Stairs (1);
   Stairs (-1);
   CS.Set_Ground_Source (null);
   CS.Clear;
   Check (On_Wall = 0 and then High = 0 and then Max_Lift < 0.09 and then Stride < 0.90 and then Settled < 0.03,
          "bench turns" & Poses'Image & " poses, boots on bank" & On_Wall'Image & ", body" & High'Image
          & ", lift " & Img (Max_Lift, 3) & ", longest stance " & Img (Stride, 3) & ", settled " & Img (Settled, 3));
   Check (Stair_Error < 0.01, "walking both ways on steps, final ankle error " & Img (Stair_Error, 4));
end Check_Turns;
