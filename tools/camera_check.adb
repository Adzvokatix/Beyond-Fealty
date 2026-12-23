with Ada.Text_IO;   use Ada.Text_IO;
with Castle.Buildings;
with Castle.Camera;
with Castle.Cutaway;
with Castle.Render;
with Castle.Fields; use Castle.Fields;
with Castle.Hash;
with Castle.Maps;   use Castle.Maps;
with Castle.Math;   use Castle.Math;
with Castle.Text;   use Castle.Text;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Worldgen;

--  Drives the game camera across the tallest mountain of seed 1 at a steady
--  pan, 60 frames a second, with no rendering, and reports how smoothly it
--  rode: the biggest frame-to-frame change in the eye's velocity (a whip
--  shows as a spike), in tilt and in distance, and any frame the eye was
--  less than 0.3 m above the ground under it.
procedure Camera_Check is
   W  : World;
   Dt : constant Float := 1.0 / 60.0;

   procedure Run (Label : String; Pitch, Dist, Yaw : Float) is
      C        : Castle.Camera.State;
      E, Last  : Vec3;
      V, Last_V : Vec3 := (0.0, 0.0, 0.0);
      Last_P, Last_D : Float := 0.0;
      Jerk, Turn, Zoom, Low : Float := 0.0;
      Under    : Natural := 0;
   begin
      Castle.Camera.Reset (C, 1_080.0, 1_233.0, W);
      C.Yaw := Yaw;   C.T_Yaw := Yaw;
      C.Pitch := Pitch; C.T_Pitch := Pitch; C.Held_Pitch := Pitch;
      C.Dist := Dist; C.T_Dist := Dist; C.Held := Dist;
      for Frame in 1 .. 720 loop
         C.T_X := C.T_X + 0.6;                       --  36 m/s east, over the peak at x 1282
         Castle.Camera.Update (C, W, Dt);
         E := Castle.Camera.Eye (C);
         if Frame > 60 then
            V := E - Last;
            Jerk := Float'Max (Jerk, Sqrt (Dot (V - Last_V, V - Last_V)));
            Turn := Float'Max (Turn, abs (C.Held_Pitch - Last_P));
            Zoom := Float'Max (Zoom, abs (C.Held - Last_D));
            declare
               Clear : constant Float := E.Z - Sample (W.Height.all, E.X, E.Y);
            begin
               if Clear < 0.3 then
                  Under := Under + 1;
               end if;
               Low := Float'Min (Low, Clear);
            end;
         end if;
         Last := E; Last_V := V; Last_P := C.Held_Pitch; Last_D := C.Held;
      end loop;
      Put_Line (Label & ": biggest jolt " & Img (Jerk, 2) & " m/frame^2, tilt swing "
                & Img (Turn * 57.3, 1) & " deg/frame, zoom swing " & Img (Zoom, 1) & " m/frame, "
                & Img (Under) & " frames near or under ground");
   end Run;

   --  A live extension can change just the far end of a standing
   --  shed. A fresh load alone would exercise only the first upload.
   procedure Check_Turns is
      package R renames Castle.Render;
      package C renames Castle.Cutaway;
      use type R.Turn_List;
      Sent : Natural := 0;
      Cache : R.Turn_Cache;
      Plans : R.Turn_List (1 .. 50) := [others => <>];
      Shed  : constant Castle.Buildings.House := Castle.Buildings.Stalls_Design (Castle.Buildings.Max_Stalls);
      Roofs : C.Roof_List (1 .. 57);
      procedure Push (Frame : R.Turn_List) is
      begin
         if Frame /= Plans (1 .. Frame'Length) then
            raise Program_Error with "stale frame sent to renderer";
         end if;
         Sent := Sent + 1;
      end Push;
      procedure Expect (N : Natural; Changed : Boolean) is
         Before : constant Natural := Sent;
      begin
         R.Update_Turns (Cache, Plans (1 .. N), Push'Access);
         if Sent /= Before + Boolean'Pos (Changed) then
            raise Program_Error with "lost extension or redundant turn upload";
         end if;
      end Expect;
   begin
      Expect (0, True);
      for K in 49 .. 50 loop
         Plans (K) := (X0 => 10.0, Y0 => 20.0, X1 => 13.5, Y1 => 29.5,
                       Margin => 0.25, Radians => 0.785_398, others => <>);
      end loop;
      Expect (50, True);
      Expect (50, False);
      Plans (49).Y1 := Plans (49).Y0 + 0.25 * Float (Shed.D + 2);
      Expect (50, True);
      Plans (50).X1 := 28.5;
      Expect (50, True);
      if Float (R.Turn_Foot_B) < 4.0 * (Plans (49).Y1 - Plans (49).Y0) then
         raise Program_Error with "last bay missing floor shading";
      end if;
      Plans (1).Laid := False;
      Expect (50, True);
      Plans (1).Pivot.X := 0.25;
      Expect (50, True);
      Expect (49, True);
      Expect (0, True);
      Expect (0, False);
      for K in Roofs'Range loop
         Roofs (K) := (Id => K, others => <>);
      end loop;
      C.Set_View (C.Full);
      C.Follow ((0.0, 0.0, 3.0), (0.0, 1.0, 0.0), Roofs, C.Fade_S);
      if C.Count /= Roofs'Length or else C.Shown (C.Count).R.Id /= Roofs'Last then
         raise Program_Error with "cutaway omitted a stable or a tent";
      end if;
      C.Clear;
      C.Set_View (C.Dynamic);
      Put_Line ("live extensions along both axes, two stable turns and every roof");
   end Check_Turns;

   --  The mesh stays in the source stacks even when the far eave
   --  turns out of them. Each stack must still include its terrain.
   procedure Check_Turn_Bounds is
      package R renames Castle.Render;
      package B renames Castle.Buildings;
      Plans : R.Turn_List (1 .. 2);
      Angle : constant Float := Ada.Numerics.Pi / 4.0;
      function West (X, Y, Turn : Float; Bays : Positive := B.Max_Stalls) return R.Turn is
         Shed : constant B.House := B.Stalls_Design (Bays);
         Half : constant Float := 0.125 * Float (Shed.W) + 0.25;
      begin
         return (X0 => X - 0.25 * Float (Shed.D + 1), Y0 => Y - Half, X1 => X + 0.25, Y1 => Y + Half,
                 Pivot => (X, Y, 10.0), Z0 => 10.0, Radians => Turn, Margin => 0.25, others => <>);
      end West;
      procedure Expect (X, Y : Natural; Count : Natural := 0) is
         Lo, Hi : Vec3;
         Min : Vec3 := (8.0 * Float (X), 8.0 * Float (Y), 0.0);
         Max : Vec3 := Min + (8.0, 8.0, 0.0);
      begin
         for K in 1 .. Count loop
            declare
               T : R.Turn renames Plans (K);
               --  At 45 degrees each axis gets the same projected
               --  length. Allow at least half a metre for the eave.
               Half : constant Float := T.Y1 - T.Pivot.Y;
               Far : constant Float := (T.Pivot.X - T.X0 + Half) / Sqrt (2.0) + 0.5;
               Near : constant Float := (T.X1 - T.Pivot.X + Half) / Sqrt (2.0) + 0.5;
            begin
               Min.X := Float'Min (Min.X, T.Pivot.X - Far);
               Max.X := Float'Max (Max.X, T.Pivot.X + Near);
               Min.Y := Float'Min (Min.Y, T.Pivot.Y - (if T.Radians > 0.0 then Far else Near));
               Max.Y := Float'Max (Max.Y, T.Pivot.Y + (if T.Radians > 0.0 then Near else Far));
            end;
         end loop;
         R.Stack_Bounds (X, Y, Lo, Hi);
         if (Count = 0 and then (Lo /= Min or else Hi /= Max))
           or else Lo.X > Min.X + 0.001 or else Lo.Y > Min.Y + 0.001 or else Lo.Z /= 0.0
           or else Hi.X < Max.X - 0.001 or else Hi.Y < Max.Y - 0.001 or else Hi.Z /= 0.0
         then
            raise Program_Error with "incorrect culling bounds for stack" & X'Image & Y'Image & ", sheds" & Count'Image;
         end if;
      end Expect;
   begin
      Plans (1) := West (86.0, 92.0, Angle, Bays => 2);
      R.Set_Turn_Bounds (Plans (1 .. 1));
      Expect (8, 11);
      Expect (9, 11, 1);
      for Clockwise in Boolean loop
         Plans (1) := West (86.0, 92.0, (if Clockwise then -Angle else Angle));
         R.Set_Turn_Bounds (Plans (1 .. 1));
         for X in 8 .. 10 loop
            Expect (X, 11, 1);
         end loop;
         Expect (10, 14);
      end loop;
      Plans := [West (118.0, 106.0, Angle), West (118.0, 110.0, -Angle)];
      R.Set_Turn_Bounds (Plans);
      Expect (8, 11);
      Expect (10, 11);
      Expect (13, 13, 2);
      R.Set_Turn_Bounds (Plans (1 .. 0));
      Expect (13, 13);
      Put_Line ("turned shed bounds follow the last bay, shared stacks and removal");
   end Check_Turn_Bounds;

   procedure Check_Huts is separate;
begin
   Check_Turns;
   Check_Turn_Bounds;
   declare
      C : Castle.Camera.State := (X => 123.0, Y => 456.0, Z => 7.0, Held => 3.25, others => <>);
      Eye : constant Vec3 := Castle.Camera.Eye (C);
      Raised : constant Vec3 := (C.X, C.Y, C.Z + 1.85);
   begin
      if Castle.Camera.Target (C) /= (C.X, C.Y, C.Z) then
         raise Program_Error with "ordinary view lost its ground focus";
      end if;
      C.Aim_Height := 1.85;
      declare
         VP : constant Mat4 := Castle.Camera.View_Proj (C, 1.6);
         D : constant Vec3 := Raised - Eye;
      begin
         if Castle.Camera.Eye (C) /= Eye or else Castle.Camera.Target (C) /= Raised
           or else (for some I in 0 .. 1 => abs (VP (I) * D.X + VP (4 + I) * D.Y + VP (8 + I) * D.Z) > 0.0001)
         then
            raise Program_Error with "raised aim moved the eye or missed the centre ray";
         end if;
      end;
   end;
   Castle.Worldgen.Create (Castle.Hash.U64 (1), W, Report => False);
   Check_Huts;
   Run ("low tilt, far ", 0.25, 120.0, -0.9);
   Run ("default       ", 0.62, 70.0, -0.9);
   Run ("close         ", 0.40, 25.0, -0.9);
   Run ("facing uphill ", 0.30, 60.0, 0.0);
end Camera_Check;
