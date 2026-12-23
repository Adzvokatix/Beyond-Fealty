--  Deer without a window: every class and coat builds and fits its skin
--  (and every coat of the horse, which is made the same way, and it stands;
--  its skin is painted alike on its two sides, the mane on its crest, its
--  noseband a ring where the lead is tied, and with its switches off it is
--  as it was, to the bit);
--  away from the world's origin a horse's knees go forward and its hocks
--  back at every heading (and a doe's with the option; with the switches
--  off the legs are as they were, to the bit);
--  standing, every leg reaches its hoof; the legs' IK lands on targets in
--  reach; and the stepper (Castle.Animals) on flat ground: hooves planted
--  never slide, a walk keeps three hooves down and goes left hind, left
--  fore, right hind, right fore, a trot lifts the diagonal pairs together, a
--  bound has all four hooves off the ground between strides, the gait
--  follows the speed, and the stride is the same at 30 and 120 frames a
--  second; and on a made-up hillside and at a made-up cliff: the hips and
--  the withers are never drawn further apart than a back's length, the back
--  is pitched with the hill and no steeper than a back is drawn, and the
--  higher end is not sunk into the ground (with the rule taken out,
--  Castle.Animals.Whole_Back, the same runs draw them well apart: said).
--  ./bin/debug/deer_check   (exits 1 on any failure)
--
--  And, for a picture of a horse or a deer without a window (nothing is checked then):
--    deer_check --voxels FILE COAT NECK [old] [uneven] [winter] [stride] [wide] [turned DEGREES]
--        its voxels of 2.5 cm, a bone at a time, each with its bone's frame: stood where the played
--        game's stable stands (1228 1062 40), its neck NECK radians from upright (0.9 led or
--        hitched, 0.7 head up, 2.1 grazing), and written in its own frame (its right, its front,
--        up; from the ground under its hips).  COAT: bay, dun, chestnut, grey; or a deer's class
--        (fawn, doe, young_stag, stag).  old: --no-sharp-horse; uneven: --no-even-sides; stride: a
--        hoof lifted and the others a quarter of a metre fore and aft; wide: its hooves 0.18 m wide
--        of their joints; turned: its heading (135 if not said).  The legs bend fore and aft, as
--        the game draws a horse's and (since 2026-11-28) a deer's, unless "legs-as-they-were" is said.
--    deer_check --png FILE COAT [old] [uneven] [winter]
--        its skin sheet, four pixels a texel.

with Ada.Text_IO;      use Ada.Text_IO;
with Ada.Command_Line;
with Ada.Unchecked_Conversion;
with Interfaces;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Bodies;    use Castle.Bodies;
with Castle.Bodies.Voxels;
with Castle.PNG;
with Castle.Poses;     use Castle.Poses;
with Castle.Math;      use Castle.Math;
with Castle.Deer;      use Castle.Deer;
with Castle.Horses;
with Castle.Figures;
with Castle.Animals;   use Castle.Animals;
with Castle.Serfs;
with Castle.Text;      use Castle.Text;

procedure Deer_Check is

   Fails : Natural := 0;

   procedure Check (Ok : Boolean; What : String) is
   begin
      Put_Line ((if Ok then "  ok    " else "  FAIL  ") & What);
      if not Ok then
         Fails := Fails + 1;
      end if;
   end Check;

   function Dist (A, B : Vec3) return Float is (Sqrt (Dot (A - B, A - B)));

   Ground_Z : constant := 10.0;   --  nothing is loaded: the ground is wherever the target is

   type Run_Result is record
      Slid        : Boolean := False;   --  a planted hoof moved
      Three_Down  : Float := 0.0;       --  share of samples with three or more hooves down
      None_Down   : Float := 0.0;       --  share with no hoof down
      Each_Down   : Float := 0.0;       --  share of the time a hoof is down, on average
      Order_Ok    : Boolean := True;    --  walk: the lifts came in the walk's order
      Pairs_Ok    : Boolean := True;    --  trot: diagonal hooves lifted together
      Gait        : Castle.Animals.Gait := Stand;
      Stride      : Float := 0.0;       --  metres between one left hind lift and the next
      Lag         : Float := 0.0;       --  the body behind its target at the end
      Reached     : Float := 0.0;       --  share of frames every leg reached its hoof
      Pitch       : Float := 0.0;       --  the body's steepest, hips to withers (rad)
      Seat_Low    : Float := 99.0;
      Seat_High   : Float := -99.0;
      Hoof_Lift   : Float := 0.0;
      Support     : Natural := 4;
      Hip_Low     : Float := 99.0;      --  the lowest the hips came, over the ground
   end record;

   --  A deer or horse driven along +X at Speed for Seconds, Dt a
   --  frame. Horses follow the 20 Hz caravan under a faster camera.
   function Run (Speed, Seconds, Dt : Float; Check_Order, Check_Pairs : Boolean;
                 Horse : Boolean := False) return Run_Result is
      R      : Run_Result;
      Start  : constant Vec3 := (100.0, 100.0, Ground_Z);
      I      : constant Positive := (if Horse then Spawn_Horse (Castle.Horses.Bay, Start, 0.0, 7, False)
                                     else Spawn (Doe, Start, 0.0, 7, False));
      Before : array (Leg) of Vec3;
      Was    : array (Leg) of Boolean;
      Steps  : constant Natural := Natural (Seconds / Dt);
      Sampled, Three, None, Hoof_Down, Reached_N : Natural := 0;
      --  the order hooves lift in, walking: each lift should follow the
      --  previous one in Hind_L, Fore_L, Hind_R, Fore_R
      Next_Of : constant array (Leg) of Leg := [Hind_L => Fore_L, Fore_L => Hind_R, Hind_R => Fore_R, Fore_R => Hind_L];
      Last_Lift : Leg := Fore_R;
      Have_Last : Boolean := False;
      Lift_Time : array (Leg) of Float := [others => -1.0];
      LH_Lifts  : Natural := 0;
      LH_First, LH_Last : Float := 0.0;
      T : Float := 0.0;
   begin
      for L in Leg loop
         Before (L) := Hoof_At (I, L);
         Was (L) := Planted (I, L);
      end loop;
      for K in 1 .. Steps loop
         T := T + Dt;
         Drive (I, Start + (Speed * (if Horse then Float'Floor (Float (K) * Dt * 20.0) / 20.0 else T), 0.0, 0.0), Idle);
         Update (Dt);
         if T > 1.5 then                 --  once it is up to speed
            Sampled := Sampled + 1;
            Submit;                      --  solves the legs
            declare
               P : constant Castle.Deer.Pose := Pose_Of (I);
            begin
               R.Pitch := Float'Max (R.Pitch, abs (Arctan (P.Shoulders.Z - P.Hips.Z,
                                                           Dist ((P.Shoulders.X, P.Shoulders.Y, 0.0), (P.Hips.X, P.Hips.Y, 0.0)))));
               R.Hip_Low := Float'Min (R.Hip_Low, P.Hips.Z - Ground_Z);
               if Horse then
                  declare
                     Seat : constant Float := Place (Castle.Animals.Frames_Of (I) (Pelvis), (0.0, 9.3, 6.3)).Z;
                  begin
                     R.Seat_Low := Float'Min (R.Seat_Low, Seat);
                     R.Seat_High := Float'Max (R.Seat_High, Seat);
                     for L in Leg loop
                        R.Hoof_Lift := Float'Max (R.Hoof_Lift, P.Hoof (L).Z - Ground_Z - Castle.Horses.Dims.Hoof);
                     end loop;
                  end;
               end if;
            end;
            if Castle.Animals.Reached (I) then
               Reached_N := Reached_N + 1;
            end if;
            declare
               Down : Natural := 0;
            begin
               for L in Leg loop
                  if Planted (I, L) then
                     Down := Down + 1;
                     Hoof_Down := Hoof_Down + 1;
                  end if;
               end loop;
               R.Support := Natural'Min (R.Support, Down);
               if Down >= 3 then
                  Three := Three + 1;
               end if;
               if Down = 0 then
                  None := None + 1;
               end if;
            end;
         end if;
         for L in Leg loop
            if Was (L) and then Planted (I, L) and then Dist (Before (L), Hoof_At (I, L)) > 1.0E-4 then
               R.Slid := True;
            end if;
            if Was (L) and then not Planted (I, L) and then T > 1.5 then   --  a lift
               Lift_Time (L) := T;
               if Check_Order then
                  if Have_Last and then L /= Next_Of (Last_Lift) then
                     R.Order_Ok := False;
                  end if;
                  Last_Lift := L;
                  Have_Last := True;
               end if;
               if L = Hind_L then
                  if LH_Lifts = 0 then
                     LH_First := Where (I).X;
                  end if;
                  LH_Last := Where (I).X;
                  LH_Lifts := LH_Lifts + 1;
               end if;
            end if;
            Before (L) := Hoof_At (I, L);
            Was (L) := Planted (I, L);
         end loop;
         if Check_Pairs then
            --  a diagonal pair lifts within a few frames of each other
            for P in 1 .. 2 loop
               declare
                  A : constant Leg := (if P = 1 then Hind_L else Hind_R);
                  B : constant Leg := (if P = 1 then Fore_R else Fore_L);
               begin
                  if Lift_Time (A) > 0.0 and then Lift_Time (B) > 0.0 and then T - Float'Max (Lift_Time (A), Lift_Time (B)) < Dt
                    and then abs (Lift_Time (A) - Lift_Time (B)) > 0.08
                    and then abs (Lift_Time (A) - Lift_Time (B)) < 0.2
                  then
                     R.Pairs_Ok := False;
                  end if;
               end;
            end loop;
         end if;
      end loop;
      R.Three_Down := Float (Three) / Float (Natural'Max (1, Sampled));
      R.None_Down := Float (None) / Float (Natural'Max (1, Sampled));
      R.Each_Down := Float (Hoof_Down) / Float (4 * Natural'Max (1, Sampled));
      R.Reached := Float (Reached_N) / Float (Natural'Max (1, Sampled));
      R.Gait := Gait_Of (I);
      R.Stride := (if LH_Lifts > 1 then (LH_Last - LH_First) / Float (LH_Lifts - 1) else 0.0);
      R.Lag := Dist ((Where (I).X, Where (I).Y, 0.0), (Start.X + Speed * T, Start.Y, 0.0));
      Clear;
      return R;
   end Run;

   --  A made-up hillside for the hooves (Castle.Serfs.Set_Ground_Source): level at 10 m as far as
   --  x = 110 m, then Hill_Rise rows up for every Hill_Run block columns, 8 m up at the most.
   Hill_Rise : Positive := 1;
   Hill_Run  : Positive := 1;
   function Hill_Top (Bx : Integer) return Integer is
     (40 + (if Bx <= 440 then 0 else Integer'Min (((Bx - 440) * Hill_Rise) / Hill_Run, 32)));
   function Hill (Bx, By, Bz : Integer) return Boolean is (Bz < Hill_Top (Bx + 0 * By));   --  (the same all along y)
   function Hill_Z (X : Float) return Float is (Float (Hill_Top (Integer (Float'Floor (X * 4.0)))) * 0.25);

   type Climb_Result is record
      Longest  : Float := 0.0;      --  the hips and the withers at their furthest apart, in backs' lengths
      Pitch    : Float := 0.0;      --  the back at its steepest (rad)
      Sunk     : Float := 99.0;     --  the least the higher end's joint stood over its own ground, as a share of standing
      Rose     : Float := 0.0;      --  how far up the hill the body got (m)
   end record;

   --  A doe driven up the hill along +X from the level at Speed, its place given on the hill's own
   --  ground as the herds give it on theirs.
   function Climb (Speed, Seconds : Float; Whole : Boolean) return Climb_Result is
      R     : Climb_Result;
      Dt    : constant Float := 1.0 / 60.0;
      Start : constant Vec3 := (106.0, 100.0, Ground_Z);
      D     : constant Dims := Dims_Of (Doe);
      I     : Positive;
      T     : Float := 0.0;
   begin
      Castle.Serfs.Set_Ground_Source (Hill'Unrestricted_Access);
      Castle.Animals.Whole_Back := Whole;
      I := Spawn (Doe, Start, 0.0, 11, False);
      Clear_Backs;
      for K in 1 .. Natural (Seconds / Dt) loop
         T := T + Dt;
         Drive (I, (Start.X + Speed * T, Start.Y, Hill_Z (Start.X + Speed * T)), Idle);
         Update (Dt);
         declare
            P  : constant Castle.Deer.Pose := Pose_Of (I);
            Hi : constant Boolean := P.Shoulders.Z - D.Shoulder_H >= P.Hips.Z - D.Hip_H;
         begin
            R.Pitch := Float'Max (R.Pitch, abs (Arctan (P.Shoulders.Z - P.Hips.Z,
                                                        Dist ((P.Shoulders.X, P.Shoulders.Y, 0.0), (P.Hips.X, P.Hips.Y, 0.0)))));
            R.Sunk := Float'Min (R.Sunk, (if Hi then (P.Shoulders.Z - Hill_Z (P.Shoulders.X)) / D.Shoulder_H
                                          else (P.Hips.Z - Hill_Z (P.Hips.X)) / D.Hip_H));
            R.Rose := Float'Max (R.Rose, 0.5 * (P.Hips.Z + P.Shoulders.Z) - Ground_Z);
         end;
      end loop;
      R.Longest := Backs.Longest;
      Castle.Serfs.Set_Ground_Source (null);
      Castle.Animals.Whole_Back := True;
      Remove (I);
      return R;
   end Climb;

   ------------------------------------------------------------------ at the stable's place, and the dump
   --  Where the played game's stable stands: nothing is posed at the world's origin any more (the
   --  legs' section says why).
   Pen : constant Vec3 := (1228.0, 1062.0, 40.0);

   --  Stood there turned Turn, its neck Neck from upright, its hooves Wide of their joints.
   function Stood (D : Dims; Turn, Neck : Float; Wide : Float := 0.0) return Castle.Deer.Pose is
      Fw : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
      Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
      P  : Castle.Deer.Pose;
   begin
      P.Hips := Pen + (0.0, 0.0, D.Hip_H);
      P.Shoulders := Pen + Fw * D.Spine + (0.0, 0.0, D.Shoulder_H);
      P.Neck := Neck;
      for L in Leg loop
         P.Hoof (L) := Pen + Fw * (if Is_Fore (L) then D.Spine else 0.0)
           + Rt * ((if Is_Left (L) then -1.0 else 1.0) * (D.Half_W + Wide)) + (0.0, 0.0, D.Hoof);
      end loop;
      return P;
   end Stood;

   --  The boxes of rig R on bone B alone, their nets where they were packed.
   function Only (R : Rig; B : Bone) return Rig is
      O : Rig := R;
   begin
      O.Count := 0;
      for K in 1 .. R.Count loop
         if R.Boxes (K).On = B then
            O.Count := O.Count + 1;
            O.Boxes (O.Count) := R.Boxes (K);
         end if;
      end loop;
      return O;
   end Only;

   --  deer_check --voxels ... / --png ... (the header says each)
   procedure Dump is
      use Ada.Command_Line;
      use Interfaces;
      package BV renames Castle.Bodies.Voxels;
      type Skin_Access is access Skin_Pixels;
      Skin : constant Skin_Access := new Skin_Pixels;
      Look : constant BV.Look_Access := new BV.Voxel_Look;
      R    : Rig;
      D    : Dims;
      Horse : Boolean := True;
      Coat  : Castle.Horses.Coat := Castle.Horses.Bay;
      Kind  : Class := Doe;
      Winter, Stride : Boolean := False;
      Wide  : Float := 0.0;
      Turn  : Float := 135.0;
      First : constant Positive := (if Argument (1) = "--voxels" then 5 else 4);
      function Said (Word : String) return Boolean is
      begin
         for A in First .. Argument_Count loop
            if Argument (A) = Word then
               return True;
            end if;
         end loop;
         return False;
      end Said;
   begin
      if Argument_Count < First - 1 or else (Argument (1) /= "--voxels" and then Argument (1) /= "--png") then
         Put_Line ("deer_check [--voxels FILE COAT NECK [old] [uneven] [winter] [stride] [wide] [turned DEGREES]"
                   & " | --png FILE COAT [old] [uneven] [winter]]");
         Set_Exit_Status (1);
         return;
      end if;
      begin
         Coat := Castle.Horses.Coat'Value (Argument (3));
      exception
         when Constraint_Error =>
            Horse := False;
            Kind := Class'Value (Argument (3));
      end;
      Castle.Horses.Sharp := not Said ("old");
      Castle.Horses.Even_Sides := not Said ("uneven");
      Castle.Horses.Legs_Fore_Aft := not Said ("legs-as-they-were");
      Castle.Deer.Legs_Fore_Aft := not Said ("legs-as-they-were");
      Winter := Said ("winter");
      Stride := Said ("stride");
      Wide := (if Said ("wide") then 0.18 else 0.0);
      for A in First .. Argument_Count - 1 loop
         if Argument (A) = "turned" then
            Turn := Float'Value (Argument (A + 1));
         end if;
      end loop;
      if Horse then
         Castle.Horses.Build (Coat, Winter, R, Skin.all);
         D := Castle.Horses.Dims;
      else
         Build (Kind, Winter, R, Skin.all);
         D := Dims_Of (Kind);
      end if;

      if Argument (1) = "--png" then
         declare
            Scale : constant := 4;
            Pic   : Castle.PNG.Image_Access := new Castle.PNG.Image (0 .. Skin_H * Scale - 1, 0 .. Skin_W * Scale - 1);
            Painted, Rows : Natural := 0;
         begin
            for V in Pic'Range (1) loop
               for U in Pic'Range (2) loop
                  declare
                     T : constant Unsigned_32 := Skin (V / Scale, U / Scale);
                  begin
                     Pic (V, U) := (if T = 0 then (64, 0, 64)
                                    else (Unsigned_8 (T and 255), Unsigned_8 (Shift_Right (T, 8) and 255),
                                          Unsigned_8 (Shift_Right (T, 16) and 255)));
                  end;
               end loop;
            end loop;
            for V in Skin'Range (1) loop
               for U in Skin'Range (2) loop
                  if Skin (V, U) /= 0 then
                     Painted := Painted + 1;
                     Rows := V + 1;
                  end if;
               end loop;
            end loop;
            Castle.PNG.Write (Argument (2), Pic.all);
            Castle.PNG.Free (Pic);
            Put_Line ("wrote " & Argument (2) & ":" & R.Count'Image & " boxes," & Painted'Image & " texels painted of"
                      & Natural'Image (Skin_W * Skin_H) & ", the lowest in row" & Natural'Image (Rows - 1) & " of"
                      & Natural'Image (Skin_H - 1));
         end;
         return;
      end if;

      declare
         Rad : constant Float := Turn * 0.01745329;
         Fw  : constant Vec3 := (Cos (Rad), Sin (Rad), 0.0);
         Rt  : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
         P   : Castle.Deer.Pose := Stood (D, Rad, Float'Value (Argument (4)), Wide);
         F   : Frames;
         Ok  : Leg_Flags;
         Out_F : File_Type;
         Voxels : Natural := 0;
         --  a place, or a way, of the world in the animal's own frame
         function Own (V : Vec3) return Vec3 is ((Dot (V, Rt), Dot (V, Fw), V.Z));
         function Text (V : Vec3) return String is (V.X'Image & " " & V.Y'Image & " " & V.Z'Image);
      begin
         if Stride then
            P.Hoof (Fore_L) := P.Hoof (Fore_L) + Fw * 0.25;
            P.Hoof (Fore_R) := P.Hoof (Fore_R) - Fw * 0.25;
            P.Hoof (Hind_L) := P.Hoof (Hind_L) - Fw * 0.25;
            P.Hoof (Hind_R) := P.Hoof (Hind_R) + Fw * 0.25 + (0.0, 0.0, 0.15);
         end if;
         Solve (D, P, F, Ok, (if Horse then Castle.Horses.Legs_Fore_Aft else Castle.Deer.Legs_Fore_Aft));
         Create (Out_F, Out_File, Argument (2));
         for B in Bone loop
            declare
               O : constant Rig := Only (R, B);
            begin
               if O.Count > 0 then
                  BV.Build (O, Skin.all, Look.all, Brief_Mesh => False);
                  declare
                     G : constant BV.VM.Part := BV.Part_Of (B);
                  begin
                     Put_Line (Out_F, "bone " & B'Image & " " & Text (Own (F (B).O - Pen)) & " " & Text (Own (F (B).X)) & " "
                               & Text (Own (F (B).Y)) & " " & Text (Own (F (B).Z)));
                     for X in 0 .. G.Nx - 1 loop
                        for Y in 0 .. G.Ny - 1 loop
                           for Z in 0 .. G.Nz - 1 loop
                              if G.G (X, Y, Z) /= 0 then
                                 Voxels := Voxels + 1;
                                 Put_Line (Out_F, "v " & Integer'Image (G.Ox + X) & " " & Integer'Image (G.Oy + Y) & " " & Integer'Image (G.Oz + Z)
                                           & Unsigned_32'Image (Look.Pal (Natural (G.G (X, Y, Z))) and 16#FFFFFF#));
                              end if;
                           end loop;
                        end loop;
                     end loop;
                  end;
               end if;
            end;
         end loop;
         Close (Out_F);
         Put_Line ("wrote " & Argument (2) & ":" & R.Count'Image & " boxes," & Voxels'Image & " voxels, turned" & Integer'Image (Integer (Turn))
                   & " degrees at" & Integer'Image (Integer (Pen.X)) & Integer'Image (Integer (Pen.Y)) & Integer'Image (Integer (Pen.Z))
                   & "; every hoof reached: " & Boolean'Image (Ok = [Fore_L .. Hind_R => True]));
      end;
   end Dump;

begin
   if Ada.Command_Line.Argument_Count > 0 then
      Dump;
      return;
   end if;

   ------------------------------------------------------------------ 1. bodies
   Put_Line ("every class and coat:");
   declare
      Reach : Float := 0.0;
      All_Fit : Boolean := True;
      function Length (P : Vec3) return Float is (Sqrt (Dot (P, P)));
      function Far (Low, Size : Float) return Float is (Float'Max (abs Low, abs (Low + Size)));
      Boxes   : Natural := 0;
   begin
      for C in Class loop
         for W in Boolean loop
            declare
               R    : Rig;
               Skin : Skin_Pixels;
            begin
               Build (C, W, R, Skin);
               Boxes := Natural'Max (Boxes, R.Count);
               --  Bound the turning head by the farthest corner about
               --  its neck root, even as a stag grazes beside a wall.
               declare
                  D : constant Dims := Dims_Of (C);
                  Root : constant Float := 0.5 * D.Spine + Length (D.Neck_Root);
               begin
                  for K in 1 .. R.Count loop
                     declare
                        B : Box renames R.Boxes (K);
                     begin
                        if B.On = Head then
                           Reach := Float'Max (Reach, Root + Px * Length
                             ((Far (B.Lo.X, B.Size.X), Far (B.Lo.Y, B.Size.Y), Far (B.Lo.Z, B.Size.Z))));
                        end if;
                     end;
                  end loop;
               end;
               for K in 1 .. R.Count loop
                  All_Fit := All_Fit and then R.Boxes (K).U + 2 * (R.Boxes (K).W + R.Boxes (K).D) <= Skin_W
                    and then R.Boxes (K).V + R.Boxes (K).D + R.Boxes (K).H <= Skin_H;
               end loop;
            exception
               when Program_Error =>
                  All_Fit := False;
            end;
         end loop;
      end loop;
      Check (All_Fit and then Boxes <= Max_Boxes,
             "they build, and every box's net is inside the skin (up to" & Boxes'Image & " boxes)");
      Check (Reach > 1.0 and then Reach < Head_Reach_M,
             "muzzle and antler reach of " & Img (Reach, 3) & " m fits within the wall clearance");
   end;
   for C in Class loop
      declare
         D : constant Dims := Dims_Of (C);
      begin
         Put_Line ("    " & C'Image & ": hips " & Img (D.Hip_H, 2) & " m, withers " & Img (D.Shoulder_H, 2)
                   & " m, " & Img (D.Spine, 2) & " m from hips to withers");
      end;
   end loop;

   --  the horse (Castle.Horses, 2026-11-25): every coat builds and fits its skin, and stands on its legs
   Put_Line ("the horse, every coat:");
   declare
      All_Fit : Boolean := True;
      Boxes   : Natural := 0;
      D       : constant Dims := Castle.Horses.Dims;
      P       : Castle.Deer.Pose;
      F       : Frames;
      Ok_L    : Leg_Flags;
   begin
      for C in Castle.Horses.Coat loop
         for W in Boolean loop
            declare
               R    : Rig;
               Skin : Skin_Pixels;
            begin
               Castle.Horses.Build (C, W, R, Skin);
               Boxes := Natural'Max (Boxes, R.Count);
               for K in 1 .. R.Count loop
                  All_Fit := All_Fit and then R.Boxes (K).U + 2 * (R.Boxes (K).W + R.Boxes (K).D) <= Skin_W
                    and then R.Boxes (K).V + R.Boxes (K).D + R.Boxes (K).H <= Skin_H;
               end loop;
            exception
               when Program_Error =>
                  All_Fit := False;
            end;
         end loop;
      end loop;
      Check (All_Fit and then Boxes <= Max_Boxes,
             "they build, and every box's net is inside the skin (up to" & Boxes'Image & " boxes)");
      P.Hips := (0.0, 0.0, D.Hip_H);
      P.Shoulders := (0.0, D.Spine, D.Shoulder_H);
      for L in Leg loop
         P.Hoof (L) := ((if Is_Left (L) then -D.Half_W else D.Half_W), (if Is_Fore (L) then D.Spine else 0.0), D.Hoof);
      end loop;
      Solve (D, P, F, Ok_L);
      Check (Ok_L = [Fore_L .. Hind_R => True], "standing, every leg reaches its hoof");
      Put_Line ("    hips " & Img (D.Hip_H, 2) & " m, withers' joint " & Img (D.Shoulder_H, 2) & " m, "
                & Img (D.Spine, 2) & " m from hips to withers");
   end;

   --  The hitch can change without an animation tick. The halter and
   --  shafts follow the same bones on either side of the change.
   declare
      package CF renames Castle.Figures;
      use type CF.U32;
      Start : constant Natural := CF.Looks_Used;
      Spot  : constant Vec3 := (100.0, 100.0, Ground_Z);
      Fits, Paused : Boolean := True;
      R, Bare, Tack : Rig;
      Skin, Coat : Skin_Pixels;

      procedure Draw (I : Positive; Hitched : Boolean; Rope : Vec3) is
      begin
         CF.Begin_Frame;
         Submit;
         Paused := Paused and then Halter_Point (I) = Rope
           and then CF.Box_Count = (if Hitched then R.Count else Bare.Count)
           and then CF.Blob_Count = 1;
         if Hitched then
            Paused := Paused
              and then CF.Boxes (Bare.Count).Bone_Index = CF.Bones_Each + Bone'Pos (Head)
              and then CF.Boxes (Bare.Count + 1).Bone_Index = CF.Bones_Each + Bone'Pos (Chest);
         end if;
      end Draw;
   begin
      for Sharp in Boolean loop
         Castle.Horses.Sharp := Sharp;
         Castle.Horses.Build_Harness (Tack, Skin);
         for C in Castle.Horses.Coat loop
            for W in Boolean loop
               Castle.Horses.Build (C, W, R, Skin);
               Castle.Horses.Build (C, W, Bare, Coat, Harnessed => False);
               Fits := Fits and then R.Count = Bare.Count + 2 and then Tack.Count = 2
                 and then Bare.Boxes (1 .. Bare.Count) = R.Boxes (1 .. Bare.Count) and then Skin = Coat
                 and then Tack.Boxes (1 .. 2) = R.Boxes (R.Count - 1 .. R.Count);
            end loop;
         end loop;
      end loop;
      Check (Fits, "both horse models shed only the collar and shaft band and keep the painted halter");

      for C in Castle.Horses.Coat loop
         for Hitched in Boolean loop
            Clear;
            declare
               I : constant Positive := Spawn_Horse (C, Spot, 0.65, 7, False, Harnessed => Hitched);
               Rope : constant Vec3 := Halter_Point (I);
            begin
               Draw (I, Hitched, Rope);
               Drive (I, Spot, Idle, Harnessed => not Hitched);
               Draw (I, not Hitched, Rope);
               Set_Winter (I, True);
               Draw (I, not Hitched, Rope);
               Drive (I, Spot, Idle, Harnessed => Hitched);
               Draw (I, Hitched, Rope);
            end;
         end loop;
      end loop;
      Check (Paused, "paused load and hitch switches put the tack on the right bones and keep one shadow");
      Clear;
      declare
         use Castle.Horses;
         A : constant Positive := Spawn_Horse (Bay, Spot, 0.65, 7, False);
         B : constant Positive := Spawn_Horse (Bay, Spot + (2.0, 0.0, 0.0), 0.0, 8, False, Harnessed => False);
         Mixed : Boolean;
      begin
         CF.Begin_Frame;
         Submit;
         Mixed := CF.Box_Count = Bare.Count + R.Count and then CF.Blob_Count = 2
           and then CF.Boxes (Bare.Count).Bone_Index = CF.Bones_Each + Bone'Pos (Head);
         Drive (A, Spot, Idle, Harnessed => False);
         Drive (B, Where (B), Idle, Harnessed => True);
         CF.Begin_Frame;
         Submit;
         Check (Mixed and then CF.Box_Count = Bare.Count + R.Count and then CF.Blob_Count = 2
                and then CF.Boxes (2 * Bare.Count).Bone_Index = 2 * CF.Bones_Each + Bone'Pos (Head),
                "two horses can share a coat and change which one wears the harness");
      end;
      Clear;
      CF.Begin_Frame;
      Check (CF.Looks_Used - Start = 9, "eight coat and season looks share one set of cart tack");
   end;

   ------------------------------------------------------------------ 1a. the horse's skin
   --  (2026-11-27.)  What is painted where is asked of its voxels (Castle.Bodies.Voxels, which lays a
   --  face's texels out as the renderer does, and not as Castle.Horses reckons them): a voxel of the bay's
   --  head and neck against the one across its middle from it, the sides of its neck at the crest and
   --  at the throat, the ring of the noseband where the lead is tied, and how far the lead's end
   --  (Castle.Horses.Halter_Y, Halter_Z, what Castle.Animals.Halter_Point gives the game) is from the
   --  nearest leather.  With Even_Sides off every one of the four fails (run, and printed here each
   --  time as "as it was"), and the eight rigs and skins fold to the number of before.
   Put_Line ("the horse's skin:");
   declare
      use Interfaces;
      package BV renames Castle.Bodies.Voxels;
      type Skin_Access is access Skin_Pixels;
      Skin : constant Skin_Access := new Skin_Pixels;
      Look : constant BV.Look_Access := new BV.Voxel_Look;
      R    : Rig;

      --  (counted on the sources of before, 35768f4, by this fold: the investigation's number)
      Horse_As_It_Was : constant Unsigned_64 := 4879328686760795553;
      --  (and with its sides painted alike, the boxes of before: this commit's)
      Horse_Even_Sides : constant Unsigned_64 := 17913024570296646542;
      function Bits is new Ada.Unchecked_Conversion (Float, Unsigned_32);
      --  every coat's rig and skin, summer and winter, folded
      function Folded return Unsigned_64 is
         H : Unsigned_64 := 16#CBF29CE484222325#;
         procedure Fold (V : Unsigned_32) is
         begin
            for K in 0 .. 3 loop
               H := (H xor Unsigned_64 (Shift_Right (V, 8 * K) and 255)) * 16#100000001B3#;
            end loop;
         end Fold;
      begin
         for C in Castle.Horses.Coat loop
            for W in Boolean loop
               Castle.Horses.Build (C, W, R, Skin.all);
               Fold (Unsigned_32 (R.Count));  Fold (Bits (R.Height));  Fold (Bits (R.Hip));
               for K in 1 .. R.Count loop
                  declare
                     B : Box renames R.Boxes (K);
                  begin
                     Fold (Unsigned_32 (Bone'Pos (B.On)));
                     Fold (Bits (B.Lo.X));  Fold (Bits (B.Lo.Y));  Fold (Bits (B.Lo.Z));
                     Fold (Bits (B.Size.X));  Fold (Bits (B.Size.Y));  Fold (Bits (B.Size.Z));
                     Fold (Unsigned_32 (B.W));  Fold (Unsigned_32 (B.D));  Fold (Unsigned_32 (B.H));
                     Fold (Unsigned_32 (B.U));  Fold (Unsigned_32 (B.V));
                     Fold (Unsigned_32 (Boolean'Pos (B.Cutout)));  Fold (Unsigned_32 (Boolean'Pos (B.Glow)));
                     Fold (Bits (B.Round));  Fold (Bits (B.Taper));  Fold (Bits (B.Round_Ends));
                  end;
               end loop;
               for V in Skin'Range (1) loop
                  for U in Skin'Range (2) loop
                     Fold (Skin (V, U));
                  end loop;
               end loop;
            end loop;
         end loop;
         return H;
      end Folded;

      type Paint is record
         Unlike, Open   : Natural := 0;   --  voxels of its head and neck with a side open; of them, unlike the one across
         Crest, Throat  : Natural := 0;   --  places down the sides of its neck with mane at the crest, with coat at the throat
         Places         : Natural := 0;   --  (of this many, a side)
         Ring, Ring_N   : Natural := 0;   --  voxels with a side open round its nose at Halter_Y; of them, leather
         Lead           : Float := 99.0;  --  the lead's end to the nearest leather, body pixels
      end record;

      --  the bay's, summer, as the switches stand
      function Painted return Paint is
         P : Paint;
         O : Rig;
      begin
         Castle.Horses.Build (Castle.Horses.Bay, False, R, Skin.all);
         O := R;
         O.Count := 0;
         for K in 1 .. R.Count loop
            if R.Boxes (K).On = Head then
               O.Count := O.Count + 1;
               O.Boxes (O.Count) := R.Boxes (K);
            end if;
         end loop;
         BV.Build (O, Skin.all, Look.all, Brief_Mesh => False);
         declare
            G : constant BV.VM.Part := BV.Part_Of (Head);
            --  the voxel at X, Y, Z of the head bone's frame (voxels: half body pixels), 0 where there is none
            function At_V (X, Y, Z : Integer) return Unsigned_32 is
              (if X - G.Ox in 0 .. G.Nx - 1 and then Y - G.Oy in 0 .. G.Ny - 1 and then Z - G.Oz in 0 .. G.Nz - 1
                 and then G.G (X - G.Ox, Y - G.Oy, Z - G.Oz) /= 0
               then Look.Pal (Natural (G.G (X - G.Ox, Y - G.Oy, Z - G.Oz))) else 0);
            function Ch (C : Unsigned_32; K : Natural) return Integer is (Integer (Shift_Right (C, 8 * K) and 255));
            function Apart (A, B : Unsigned_32) return Natural is
              (abs (Ch (A, 0) - Ch (B, 0)) + abs (Ch (A, 1) - Ch (B, 1)) + abs (Ch (A, 2) - Ch (B, 2)));
            --  C is the colour of the voxel at X, Y, Z, but for its grain (a tenth of a colour: 40 for the
            --  bay's coat, an eighth of a white's three channels; asked of the voxel across the
            --  body's middle and of the four beside that one: a voxel whose middle lies on the line between
            --  two texels takes the one on one side of the body and the other on the other)
            function Like (C : Unsigned_32; X, Y, Z : Integer) return Boolean is
              (At_V (X, Y, Z) /= 0
               and then Apart (C, At_V (X, Y, Z)) <= Integer'Max (40, (Ch (C, 0) + Ch (C, 1) + Ch (C, 2)) / 8));
            --  the bay's colours (Castle.Horses): its mane and its eye are black, its coat brown, the leather between
            function Is_Dark (C : Unsigned_32) return Boolean is (C /= 0 and then Ch (C, 0) < 45);
            function Is_Coat (C : Unsigned_32) return Boolean is (Ch (C, 0) > 90);
            function Is_Leather (C : Unsigned_32) return Boolean is (Ch (C, 0) in 50 .. 75 and then Ch (C, 1) in 30 .. 48);
            function Is_Open (X, Y, Z : Integer) return Boolean is
              (At_V (X - 1, Y, Z) = 0 or else At_V (X + 1, Y, Z) = 0 or else At_V (X, Y - 1, Z) = 0
               or else At_V (X, Y + 1, Z) = 0 or else At_V (X, Y, Z - 1) = 0 or else At_V (X, Y, Z + 1) = 0);
            --  the outermost voxel on the right side (or the left) at Y, Z
            function From_Side (Y, Z : Integer; Right : Boolean) return Unsigned_32 is
            begin
               for K in 0 .. G.Nx - 1 loop
                  declare
                     X : constant Integer := (if Right then G.Ox + G.Nx - 1 - K else G.Ox + K);
                  begin
                     if At_V (X, Y, Z) /= 0 then
                        return At_V (X, Y, Z);
                     end if;
                  end;
               end loop;
               return 0;
            end From_Side;
            Hy : constant Integer := Integer (Float'Floor (2.0 * Castle.Horses.Halter_Y));
            Hz : constant Float := 2.0 * Castle.Horses.Halter_Z;
         begin
            for X in G.Ox .. G.Ox + G.Nx - 1 loop
               for Y in G.Oy .. G.Oy + G.Ny - 1 loop
                  for Z in G.Oz .. G.Oz + G.Nz - 1 loop
                     if At_V (X, Y, Z) /= 0 and then Is_Open (X, Y, Z) then
                        P.Open := P.Open + 1;
                        if not Like (At_V (X, Y, Z), -X - 1, Y, Z) and then not Like (At_V (X, Y, Z), -X - 1, Y - 1, Z)
                          and then not Like (At_V (X, Y, Z), -X - 1, Y + 1, Z) and then not Like (At_V (X, Y, Z), -X - 1, Y, Z - 1)
                          and then not Like (At_V (X, Y, Z), -X - 1, Y, Z + 1)
                        then
                           P.Unlike := P.Unlike + 1;
                        end if;
                        --  round its nose where the lead is tied: the pixel of its length at Halter_Y, the
                        --  head's boxes alone (the neck's front is behind it)
                        if Y in Hy - 1 .. Hy and then Float (Z) >= Hz then
                           P.Ring_N := P.Ring_N + 1;
                           if Is_Leather (At_V (X, Y, Z)) then
                              P.Ring := P.Ring + 1;
                           end if;
                        end if;
                     end if;
                     if Is_Leather (At_V (X, Y, Z)) then
                        P.Lead := Float'Min (P.Lead, 0.5 * Sqrt ((Float (X) + 0.5) ** 2
                                                                   + (Float (Y) + 0.5 - 2.0 * Castle.Horses.Halter_Y) ** 2
                                                                   + (Float (Z) + 0.5 - Hz) ** 2));
                     end if;
                  end loop;
               end loop;
            end loop;
            --  down its neck, between the collar and the head (4 to 13 body pixels up the bone): a voxel in
            --  from the back at the crest, a voxel in from the front at the throat, seen from each side
            for Z in 8 .. 25 loop
               declare
                  Back  : Integer := Integer'Last;
                  Front : Integer := Integer'First;
               begin
                  for Y in G.Oy .. G.Oy + G.Ny - 1 loop
                     if At_V (0, Y, Z) /= 0 then
                        Back := Integer'Min (Back, Y);
                        Front := Integer'Max (Front, Y);
                     end if;
                  end loop;
                  for Right in Boolean loop
                     P.Places := P.Places + 1;
                     if Is_Dark (From_Side (Back + 1, Z, Right)) then
                        P.Crest := P.Crest + 1;
                     end if;
                     if Is_Coat (From_Side (Front - 1, Z, Right)) then
                        P.Throat := P.Throat + 1;
                     end if;
                  end loop;
               end;
            end loop;
         end;
         return P;
      end Painted;

      Was_H, Even_H, Sharp_H, Sharp_Uneven_H : Unsigned_64;
      Was, Now, Sharp_Now : Paint;
   begin
      Castle.Horses.Sharp := False;
      Castle.Horses.Even_Sides := False;
      Was_H := Folded;
      Was := Painted;
      Castle.Horses.Even_Sides := True;
      Even_H := Folded;
      Now := Painted;
      Castle.Horses.Sharp := True;
      Sharp_H := Folded;
      Sharp_Now := Painted;
      Castle.Horses.Even_Sides := False;
      Sharp_Uneven_H := Folded;
      Castle.Horses.Even_Sides := True;
      Check (Was_H = Horse_As_It_Was and then Even_H = Horse_Even_Sides,
             "with its switches off (--no-sharp-horse --no-even-sides) the horse is as it was, to the bit (its eight rigs and skins folded:"
             & Was_H'Image & "; its sides painted alike, --no-sharp-horse alone:" & Even_H'Image & ")");
      Check (Now.Unlike = 0,
             "its head and neck are painted alike on its two sides:" & Now.Unlike'Image & " of" & Now.Open'Image
             & " voxels with a side open unlike the one across from it and the four beside that (as it was:"
             & Was.Unlike'Image & ")");
      Check (Now.Crest = Now.Places and then Now.Throat = Now.Places,
             "down the two sides of its neck the mane is at the crest in" & Now.Crest'Image & " of" & Now.Places'Image
             & " places and the coat at the throat in" & Now.Throat'Image & " (as it was:" & Was.Crest'Image & " and"
             & Was.Throat'Image & ")");
      Check (Now.Ring_N > 20 and then Now.Ring = Now.Ring_N,
             "the noseband is a whole ring where the lead is tied:" & Now.Ring'Image & " of" & Now.Ring_N'Image
             & " voxels round its nose there are leather (as it was:" & Was.Ring'Image & " of" & Was.Ring_N'Image & ")");
      Check (Now.Lead < 1.0,
             "and the lead's end is " & Img (Now.Lead, 2) & " px from the strap, under its jaw (as it was: " & Img (Was.Lead, 2)
             & ")");
      --  the sharper horse's skin, asked the same four things (it is painted by where a texel lies, so
      --  the sides' switch is nothing to it: folded both ways)
      Check (Sharp_H = Sharp_Uneven_H and then Sharp_H /= Even_H and then Sharp_Now.Unlike = 0
             and then Sharp_Now.Crest = Sharp_Now.Places and then Sharp_Now.Throat = Sharp_Now.Places
             and then Sharp_Now.Ring_N > 20 and then Sharp_Now.Ring = Sharp_Now.Ring_N and then Sharp_Now.Lead < 1.0,
             "the sharper horse's (the same whatever --no-even-sides says):" & Sharp_Now.Unlike'Image & " of" & Sharp_Now.Open'Image
             & " voxels unlike the one across, mane at the crest in" & Sharp_Now.Crest'Image & " of" & Sharp_Now.Places'Image
             & " places and coat at the throat in" & Sharp_Now.Throat'Image & "," & Sharp_Now.Ring'Image & " of"
             & Sharp_Now.Ring_N'Image & " voxels round its nose leather where the lead is tied, the lead's end "
             & Img (Sharp_Now.Lead, 2) & " px from the strap");
   end;

   ------------------------------------------------------------------ 1c. the sharper horse
   --  (Castle.Horses.Sharp, 2026-11-27.)  Its measures against the horse as it was, by its boxes'
   --  corners (never less than is drawn): its ears no higher, under the stable's doorways; its body as
   --  long, its tail no further behind, no wider; the band where the shafts are held.  And its upper
   --  legs against its body's sides where the stable stands, at eight headings, its hooves under their
   --  joints and 0.18 m wide of them: how far a leg's outer face stands out of the side it lies
   --  against (the rectangles on the flanks of his stills; a quarter of a pixel within it, the hooves
   --  under).  An ear a pixel taller fails the first line, a leg set at its joint the last; the sharper
   --  horse built whatever the switch fails the fold of the horse as it was, and its noseband painted
   --  a pixel and a half behind Halter_Y the line of its skin (the four cuts run).
   Put_Line ("the sharper horse:");
   declare
      package BV renames Castle.Bodies.Voxels;
      type Skin_Access is access Skin_Pixels;
      Skin : constant Skin_Access := new Skin_Pixels;
      R    : Rig;
      D    : constant Dims := Castle.Horses.Dims;
      Doorway : constant := 2.25;   --  the stable's (Castle.Buildings)

      type Extent is record
         Boxes                : Natural := 0;
         Ears_Led, Ears_Alert : Float := 0.0;    --  the highest corner of a box of its head and neck over the ground, metres
         Back, Front, Half    : Float := 0.0;    --  its body's boxes behind the hips, before them, out from its middle
         Tail_Back            : Float := 0.0;
         Band                 : Float := 99.0;   --  a shaft's end outside the nearest box of its forequarters, body pixels
         Proud, Proud_Wide    : Float := -99.0;  --  an upper leg's outer face out of the body's side, body pixels
      end record;

      --  a box of its body: on its hips or its withers, more than 6 px wide and longer than the band
      function Is_Body (B : Box) return Boolean is (B.On in Pelvis | Chest and then B.Size.X > 6.0 and then B.Size.Y > 2.5);

      function Measure return Extent is
         E  : Extent;
         F  : Frames;
         Ok : Leg_Flags;
         function Top (Neck : Float) return Float is
            T : Float := 0.0;
         begin
            Solve (D, Stood (D, 0.7853982, Neck), F, Ok, Castle.Horses.Legs_Fore_Aft);
            for K in 1 .. R.Count loop
               if R.Boxes (K).On = Head then
                  for Cx in 0 .. 1 loop
                     for Cy in 0 .. 1 loop
                        declare
                           B : Box renames R.Boxes (K);
                           W : constant Vec3 := Place (F (Head), (B.Lo.X + Float (Cx) * B.Size.X, B.Lo.Y + Float (Cy) * B.Size.Y,
                                                                  B.Lo.Z + B.Size.Z));
                        begin
                           T := Float'Max (T, W.Z - Pen.Z);
                        end;
                     end loop;
                  end loop;
               end if;
            end loop;
            return T;
         end Top;
         --  the upper legs against the body, its hooves Wide of their joints: the furthest a place on a
         --  leg's outer face is outside the flat of the body's side it lies beside (the flat: a body box's
         --  side within its rounded edges; where the belly rounds under, a leg comes out of it as it
         --  should).  99 where W lies beside no flat.
         function Leg_Proud (Wide : Float) return Float is
            Most : Float := -99.0;
            function In_Frame (Fr : Frame; W : Vec3) return Vec3 is
              ((Dot (W - Fr.O, Fr.X) / Px, Dot (W - Fr.O, Fr.Y) / Px, Dot (W - Fr.O, Fr.Z) / Px));
            function Out_Of_Body (W : Vec3) return Float is
               Least : Float := 99.0;
            begin
               for K in 1 .. R.Count loop
                  if Is_Body (R.Boxes (K)) then
                     declare
                        B  : Box renames R.Boxes (K);
                        L  : constant Vec3 := In_Frame (F (B.On), W);
                        Rd : constant Float := Rounding (B);
                     begin
                        if L.Y in B.Lo.Y + Rd .. B.Lo.Y + B.Size.Y - Rd and then L.Z in B.Lo.Z + Rd .. B.Lo.Z + B.Size.Z - Rd then
                           Least := Float'Min (Least, abs (L.X - (B.Lo.X + 0.5 * B.Size.X)) - 0.5 * B.Size.X);
                        end if;
                     end;
                  end if;
               end loop;
               return Least;
            end Out_Of_Body;
         begin
            for T in 0 .. 7 loop
               declare
                  Turn : constant Float := Float (T) * 0.7853982;
               begin
                  Solve (D, Stood (D, Turn, 0.9, Wide), F, Ok, Castle.Horses.Legs_Fore_Aft);
                  for K in 1 .. R.Count loop
                     if R.Boxes (K).On in Upper_Arm_L | Upper_Arm_R | Thigh_L | Thigh_R then
                        declare
                           B    : Box renames R.Boxes (K);
                           Left : constant Boolean := B.On in Upper_Arm_L | Thigh_L;
                        begin
                           for Iz in 8 .. 19 loop          --  from four tenths of its length up from the knee
                              for Iy in 1 .. 3 loop
                                 declare
                                    Hh : constant Float := Float (Iz) / 20.0;
                                    Sc : constant Float := (if B.Taper > 0.0 then 1.0 - B.Taper * (1.0 - Hh)
                                                            elsif B.Taper < 0.0 then 1.0 + B.Taper * Hh else 1.0);
                                    Cx : constant Float := B.Lo.X + 0.5 * B.Size.X;
                                    Cy : constant Float := B.Lo.Y + 0.5 * B.Size.Y;
                                    W  : constant Vec3 :=
                                      Place (F (B.On), (Cx + (if Left then -0.5 else 0.5) * B.Size.X * Sc,
                                                        Cy + (Float (Iy) / 4.0 - 0.5) * B.Size.Y * Sc, B.Lo.Z + Hh * B.Size.Z));
                                 begin
                                    if Out_Of_Body (W) < 99.0 then
                                       Most := Float'Max (Most, Out_Of_Body (W));
                                    end if;
                                 end;
                              end loop;
                           end loop;
                        end;
                     end if;
                  end loop;
               end;
            end loop;
            return Most;
         end Leg_Proud;
      begin
         E.Boxes := R.Count;
         E.Ears_Led := Top (0.85);
         E.Ears_Alert := Top (0.7);
         for K in 1 .. R.Count loop
            declare
               B : Box renames R.Boxes (K);
            begin
               if B.On = Pelvis then
                  E.Tail_Back := Float'Max (E.Tail_Back, -B.Lo.Y * Px);
               elsif B.On = Chest then
                  E.Band := Float'Min (E.Band, BV.Outside (B, (Castle.Horses.Band_Out, Castle.Horses.Band_Y, Castle.Horses.Band_Z)));
               end if;
               if Is_Body (B) then
                  if B.On = Pelvis then
                     E.Back := Float'Max (E.Back, -B.Lo.Y * Px);
                  else
                     E.Front := Float'Max (E.Front, D.Spine + (B.Lo.Y + B.Size.Y) * Px);
                  end if;
                  E.Half := Float'Max (E.Half, Float'Max (abs B.Lo.X, abs (B.Lo.X + B.Size.X)) * Px);
               end if;
            end;
         end loop;
         E.Proud := Leg_Proud (0.0);
         E.Proud_Wide := Leg_Proud (0.18);
         return E;
      end Measure;
      Was, Now : Extent;
   begin
      Castle.Horses.Sharp := False;
      Castle.Horses.Build (Castle.Horses.Bay, False, R, Skin.all);
      Was := Measure;
      Castle.Horses.Sharp := True;
      Castle.Horses.Build (Castle.Horses.Bay, False, R, Skin.all);
      Now := Measure;
      Put_Line ("   " & Now.Boxes'Image & " boxes (" & Img (Float (Was.Boxes), 0) & " as it was): "
                & Natural'Image (Now.Boxes * 108) & " triangles a horse as drawn (" & Img (Float (Was.Boxes * 108), 0) & ")");
      Check (Now.Ears_Led <= Was.Ears_Led + 1.0E-4 and then Now.Ears_Alert <= Was.Ears_Alert + 1.0E-4
             and then Now.Ears_Alert < Doorway - 0.1,
             "its ears are no higher than they were: led " & Img (Now.Ears_Led, 3) & " m (" & Img (Was.Ears_Led, 3)
             & "), its head up " & Img (Now.Ears_Alert, 3) & " (" & Img (Was.Ears_Alert, 3) & "), under a stable's doorway of "
             & Img (Doorway, 2) & " m");
      Check (abs (Now.Back - Was.Back) < 1.0E-4 and then abs (Now.Front - Was.Front) < 1.0E-4
             and then Now.Tail_Back <= Was.Tail_Back + 1.0E-4 and then Now.Half <= Was.Half + 1.0E-4,
             "its body is as long as it was, " & Img (Now.Back + Now.Front, 2) & " m from its buttock to its breast, its tail "
             & Img (Now.Tail_Back, 3) & " m behind its hips (" & Img (Was.Tail_Back, 3) & "), " & Img (2.0 * Now.Half, 2) & " m wide ("
             & Img (2.0 * Was.Half, 2) & ")");
      Check (Now.Band in 0.0 .. 1.0 and then abs (Now.Band - Was.Band) < 0.05,
             "a shaft's end is " & Img (Now.Band, 2) & " px off its band (" & Img (Was.Band, 2) & ")");
      Check (Now.Proud < -0.25 and then Now.Proud_Wide < Was.Proud_Wide,
             "where the stable stands, at eight headings, an upper leg's outer face stands " & Img (Now.Proud, 2)
             & " px out of the body's side at the most (as it was " & Img (Was.Proud, 2) & "); its hooves 0.18 m wide of their joints, "
             & Img (Now.Proud_Wide, 2) & " (" & Img (Was.Proud_Wide, 2) & ")");
   end;

   ------------------------------------------------------------------ 1b. the legs, wherever it stands
   --  (2026-11-27.)  Castle.Deer.Solve handed the legs' solver the knee's pole as a place of the world
   --  where it reads a direction, so away from the world's origin every knee and every hock bent toward
   --  the animal's place from (0, 0), whatever its heading: fore and hind alike, the upper legs leaning
   --  out of the body on one side and under it on the other.  Every pose above is at the origin, which is
   --  why none of them saw it.  Mended for the horses (Castle.Horses.Legs_Fore_Aft, on), and for the deer
   --  behind Castle.Deer.Legs_Fore_Aft (off that day, his call; on since his "apply the leg fix",
   --  2026-11-28).  Cut the mend out of Solve and the lines of the bend fail; make Solve bend them the new
   --  way whatever the switches and the fold fails (both cuts run, 2026-11-27).  The deer's switch off by
   --  default again and the two lines of the deer fail; Castle.Animals bending a deer's legs as they
   --  were and the line of the doe as drawn fails alone (both cuts run, 2026-11-28).
   Put_Line ("the legs' bend where the played game's stable stands (1228 1062 40), at eight headings:");
   declare
      use Interfaces;
      At_Pen : constant Vec3 := (1228.0, 1062.0, 40.0);
      --  (counted on the sources of before the mend, 35768f4, by this fold; the debug build's and the release's)
      Legs_As_They_Were : constant Unsigned_64 := 16692769973259429544;
      type Bend is record
         Fore    : Float := 99.0;    --  the least a fore knee is before its shoulder, body pixels
         Hind    : Float := 99.0;    --  the least a hock is behind its hip
         Side    : Float := 0.0;     --  the furthest a knee or a hock is to one side of its joint
         Lean_Lo : Float := 99.0;    --  the upper legs' lean outward, the least and the most (degrees)
         Lean_Hi : Float := -99.0;
      end record;
      function Posed (D : Dims; Turn, Wide : Float) return Castle.Deer.Pose is
         Fw : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
         Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
         P  : Castle.Deer.Pose;
      begin
         P.Hips := At_Pen + (0.0, 0.0, D.Hip_H);
         P.Shoulders := At_Pen + Fw * D.Spine + (0.0, 0.0, D.Shoulder_H);
         P.Neck := 0.9;
         for L in Leg loop
            P.Hoof (L) := At_Pen + Fw * (if Is_Fore (L) then D.Spine else 0.0)
              + Rt * ((if Is_Left (L) then -1.0 else 1.0) * (D.Half_W + Wide)) + (0.0, 0.0, D.Hoof);
         end loop;
         return P;
      end Posed;
      procedure Count (B : in out Bend; F : Frames; Fw : Vec3) is
         Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
      begin
         for L in Leg loop
            declare
               V    : constant Vec3 := F (Bone_Of (L, 2)).O - F (Bone_Of (L, 1)).O;
               Out_S : constant Float := (if Is_Left (L) then -1.0 else 1.0);
               Lean : constant Float :=
                 Arcsin (Float'Max (-1.0, Float'Min (1.0, -Dot (F (Bone_Of (L, 1)).Z, Rt) * Out_S))) * 57.29578;
            begin
               if Is_Fore (L) then
                  B.Fore := Float'Min (B.Fore, Dot (V, Fw) / Px);
               else
                  B.Hind := Float'Min (B.Hind, -Dot (V, Fw) / Px);
               end if;
               B.Side := Float'Max (B.Side, abs (Dot (V, Rt)) / Px);
               B.Lean_Lo := Float'Min (B.Lean_Lo, Lean);
               B.Lean_Hi := Float'Max (B.Lean_Hi, Lean);
            end;
         end loop;
      end Count;
      --  posed by hand, its hooves Wide of their joints
      function Bends (D : Dims; Wide : Float; Fore_Aft : Boolean) return Bend is
         B  : Bend;
         F  : Frames;
         Ok : Leg_Flags;
      begin
         for K in 0 .. 7 loop
            Solve (D, Posed (D, Float (K) * 0.7853982, Wide), F, Ok, Fore_Aft);
            Count (B, F, (Cos (Float (K) * 0.7853982), Sin (Float (K) * 0.7853982), 0.0));
         end loop;
         return B;
      end Bends;
      --  every class of deer as Solve is called for them with nothing said (the game's carcass and
      --  carried deer), posed by hand, at eight headings
      function Bends_Unsaid return Bend is
         B  : Bend;
         F  : Frames;
         Ok : Leg_Flags;
      begin
         for C in Class loop
            for K in 0 .. 7 loop
               Solve (Dims_Of (C), Posed (Dims_Of (C), Float (K) * 0.7853982, 0.0), F, Ok);
               Count (B, F, (Cos (Float (K) * 0.7853982), Sin (Float (K) * 0.7853982), 0.0));
            end loop;
         end loop;
         return B;
      end Bends_Unsaid;
      --  as the game draws it: a horse (or a doe) of Castle.Animals stood there
      function Drawn (Horse : Boolean := True) return Bend is
         B : Bend;
         Ready : Boolean := True;
         function Near (P : Vec3) return Boolean is
            V : constant Vec3 := P - At_Pen;
         begin
            return Dot (V, V) < 3.0 ** 2;
         end Near;
      begin
         for K in 0 .. 7 loop
            declare
               I : constant Positive :=
                 (if Horse then Spawn_Horse (Castle.Horses.Bay, At_Pen, Float (K) * 0.7853982, 9, False)
                  else Spawn (Doe, At_Pen, Float (K) * 0.7853982, 9, False));
            begin
               --  A save can open paused. Nothing has driven the animal
               --  yet, but the shafts and the lead already use its bones.
               declare
                  P : constant Castle.Deer.Pose := Pose_Of (I);
                  Fw : constant Vec3 := (Cos (Float (K) * 0.7853982), Sin (Float (K) * 0.7853982), 0.0);
               begin
                  Ready := Ready and then Near (P.Hips) and then Near (P.Shoulders)
                    and then Dot (P.Shoulders - P.Hips, Fw) > 0.5
                    and then (for all L in Leg => Near (P.Hoof (L)))
                    and then (not Horse or else (Near (Halter_Point (I)) and then Near (Band_Point (I, True))
                                                and then Near (Band_Point (I, False))));
               end;
               for T in 1 .. 30 loop
                  Drive (I, At_Pen, Idle);
                  Update (1.0 / 30.0);
               end loop;
               declare
                  P : constant Castle.Deer.Pose := Pose_Of (I);
                  V : constant Vec3 := P.Shoulders - P.Hips;
                  L : constant Float := Sqrt (V.X * V.X + V.Y * V.Y);
               begin
                  Count (B, Frames_Of (I), (V.X / L, V.Y / L, 0.0));
               end;
               Clear;
            end;
         end loop;
         Check (Ready, (if Horse then "horse, shafts and halter" else "doe and all four hooves")
                & " in place before the first tick at all eight headings");
         return B;
      end Drawn;

      function Bits is new Ada.Unchecked_Conversion (Float, Unsigned_32);
      H : Unsigned_64 := 16#CBF29CE484222325#;
      N : Natural := 0;
      procedure Fold (V : Vec3) is
         type Three is array (1 .. 3) of Unsigned_32;
         C : constant Three := [Bits (V.X), Bits (V.Y), Bits (V.Z)];
      begin
         for J in Three'Range loop
            for K in 0 .. 3 loop
               H := (H xor Unsigned_64 (Shift_Right (C (J), 8 * K) and 255)) * 16#100000001B3#;
            end loop;
         end loop;
      end Fold;
      procedure Fold_Poses (D : Dims; Fore_Aft : Boolean) is
         F  : Frames;
         Ok : Leg_Flags;
      begin
         for K in 0 .. 7 loop
            for W in 0 .. 1 loop
               Solve (D, Posed (D, Float (K) * 0.7853982, 0.18 * Float (W)), F, Ok, Fore_Aft);
               for B in Bone loop
                  Fold (F (B).O);  Fold (F (B).X);  Fold (F (B).Y);  Fold (F (B).Z);
                  N := N + 1;
               end loop;
            end loop;
         end loop;
      end Fold_Poses;

      Horse_D : constant Dims := Castle.Horses.Dims;
      Doe_D   : constant Dims := Dims_Of (Doe);
      Deer_By_Default : constant Boolean := Castle.Deer.Legs_Fore_Aft;
      Now, Was, Wide_Now, Wide_Was, Doe_Now, Doe_Was, Unsaid_Now, Unsaid_Was : Bend;
   begin
      --  as they were: the horse with its switch off, and with the deer's off every class of deer as
      --  Solve is called for them with nothing said (the carcass, the carried deer)
      Fold_Poses (Horse_D, False);
      Castle.Deer.Legs_Fore_Aft := False;
      for C in Class loop
         declare
            F  : Frames;
            Ok : Leg_Flags;
         begin
            for K in 0 .. 7 loop
               for W in 0 .. 1 loop
                  Solve (Dims_Of (C), Posed (Dims_Of (C), Float (K) * 0.7853982, 0.18 * Float (W)), F, Ok);
                  for B in Bone loop
                     Fold (F (B).O);  Fold (F (B).X);  Fold (F (B).Y);  Fold (F (B).Z);
                     N := N + 1;
                  end loop;
               end loop;
            end loop;
         end;
      end loop;
      Unsaid_Was := Bends_Unsaid;
      Castle.Deer.Legs_Fore_Aft := Deer_By_Default;
      Check (H = Legs_As_They_Were,
             "with the two switches off (the horses', and the deer's: a deer solved with nothing said), the legs are as they were, to the bit ("
             & N'Image & " bones' frames folded:" & H'Image & ")");

      Now := Drawn;
      Was := Bends (Horse_D, 0.0, False);
      Check (Castle.Horses.Legs_Fore_Aft and then Now.Fore > 2.5 and then Now.Hind > 2.5 and then Now.Side < 0.1,
             "a horse stood there as the game draws it: every fore knee at least " & Img (Now.Fore, 1)
             & " px before its shoulder, every hock at least " & Img (Now.Hind, 1) & " px behind its hip, none more than "
             & Img (Now.Side, 2) & " px to a side (as it was: " & Img (Was.Fore, 1) & ", " & Img (Was.Hind, 1) & ", "
             & Img (Was.Side, 1) & ")");
      Wide_Now := Bends (Horse_D, 0.18, Castle.Horses.Legs_Fore_Aft);
      Wide_Was := Bends (Horse_D, 0.18, False);
      Check (Wide_Now.Lean_Hi - Wide_Now.Lean_Lo < 0.5,
             "its hooves 0.18 m wide of their joints (the furthest a standing hoof is left out of place), every upper leg leans out alike: "
             & Img (Wide_Now.Lean_Lo, 1) & " to " & Img (Wide_Now.Lean_Hi, 1) & " degrees (as it was: " & Img (Wide_Was.Lean_Lo, 1)
             & " to " & Img (Wide_Was.Lean_Hi, 1) & ")");
      --  the deer (their legs mended by default since his "apply the leg fix", 2026-11-28): a doe of the
      --  herds as the game draws it, and every class as the game solves a carcass and a carried deer
      Doe_Now := Drawn (Horse => False);
      Doe_Was := Bends (Doe_D, 0.0, False);
      Check (Castle.Deer.Legs_Fore_Aft and then Doe_Now.Fore > 1.5 and then Doe_Now.Hind > 1.5 and then Doe_Now.Side < 0.1,
             "a doe stood there as the game draws the herds: every fore knee at least " & Img (Doe_Now.Fore, 1)
             & " px before its shoulder, every hock at least " & Img (Doe_Now.Hind, 1) & " px behind its hip, none more than "
             & Img (Doe_Now.Side, 2) & " px to a side (as they were, --no-deer-legs-fore-aft: " & Img (Doe_Was.Fore, 1) & ", "
             & Img (Doe_Was.Hind, 1) & ", " & Img (Doe_Was.Side, 1) & ")");
      Unsaid_Now := Bends_Unsaid;
      Check (Unsaid_Now.Fore > 1.0 and then Unsaid_Now.Hind > 1.0 and then Unsaid_Now.Side < 0.1,
             "and every class of deer solved with nothing said, as the game solves a carcass and a carried deer: "
             & "every fore knee at least " & Img (Unsaid_Now.Fore, 1) & " px forward, every hock " & Img (Unsaid_Now.Hind, 1)
             & " px back, none more than " & Img (Unsaid_Now.Side, 2) & " px to a side (as they were: "
             & Img (Unsaid_Was.Fore, 1) & ", " & Img (Unsaid_Was.Hind, 1) & ", " & Img (Unsaid_Was.Side, 1) & ")");
   end;

   ------------------------------------------------------------------ 2. standing, and the IK
   Put_Line ("standing, and reaching:");
   declare
      Stands, Lands, Square : Boolean := True;
      Worst : Float := 0.0;
   begin
      for C in Class loop
         declare
            D : constant Dims := Dims_Of (C);
            P : Castle.Deer.Pose;
            F : Frames;
            Ok_L : Leg_Flags;
            Ok : Boolean;
         begin
            P.Hips := (0.0, 0.0, D.Hip_H);
            P.Shoulders := (0.0, D.Spine, D.Shoulder_H);
            for L in Leg loop
               P.Hoof (L) := ((if Is_Left (L) then -D.Half_W else D.Half_W), (if Is_Fore (L) then D.Spine else 0.0), D.Hoof);
            end loop;
            Solve (D, P, F, Ok_L);
            Ok := Ok_L = [Fore_L .. Hind_R => True];
            Stands := Stands and then Ok;
            for B in Bone loop
               Square := Square and then abs (Dot (F (B).X, F (B).Y)) < 1.0E-4 and then abs (Dot (F (B).Y, F (B).Z)) < 1.0E-4
                 and then abs (Dot (F (B).X, F (B).Z)) < 1.0E-4 and then abs (Dot (F (B).X, F (B).X) - 1.0) < 1.0E-4;
            end loop;
            --  hooves moved about within reach, the body lowered so the legs bend
            P.Hips.Z := 0.88 * D.Hip_H;
            P.Shoulders.Z := 0.88 * D.Shoulder_H;
            for K in 1 .. 250 loop
               declare
                  A  : constant Float := Float (K) * 0.7;
                  Pt : Castle.Deer.Pose := P;
               begin
                  for L in Leg loop
                     Pt.Hoof (L) := P.Hoof (L) + (0.12 * Cos (A + Float (Leg'Pos (L))), 0.25 * Sin (1.3 * A), 0.1 * Sin (0.7 * A))
                                                 * (0.6 * D.Size);
                  end loop;
                  Solve (D, Pt, F, Ok_L);
                  if Ok_L = [Fore_L .. Hind_R => True] then
                     for L in Leg loop
                        Worst := Float'Max (Worst, Dist (F (Bone_Of (L, 3)).O, Pt.Hoof (L)));
                     end loop;
                  else
                     Lands := False;
                  end if;
               end;
            end loop;
         end;
      end loop;
      Check (Stands, "standing, every leg reaches its hoof, every class");
      Check (Square, "every bone's frame is square");
      Check (Lands and then Worst < 0.001, "hooves moved about within reach are reached exactly (off by at most "
             & Img (Worst * 1000.0, 2) & " mm)");
   end;

   ------------------------------------------------------------------ 3. gaits
   Put_Line ("a doe walking, trotting and bounding on flat ground:");
   declare
      type Run_Result_Array is array (Positive range <>) of Run_Result;
      Horse30 : constant Run_Result := Run (1.48, 12.0, 1.0 / 30.0, True, False, Horse => True);
      Horse120 : constant Run_Result := Run (1.48, 12.0, 1.0 / 120.0, True, False, Horse => True);
      Baggage60 : constant Run_Result := Run (1.28, 12.0, 1.0 / 60.0, True, False, Horse => True);
      Walk30 : constant Run_Result := Run (1.2, 12.0, 1.0 / 30.0, True, False);
      Walk120 : constant Run_Result := Run (1.2, 12.0, 1.0 / 120.0, False, False);
      Trot  : constant Run_Result := Run (2.6, 10.0, 1.0 / 60.0, False, True);
      Bound : constant Run_Result := Run (6.5, 8.0, 1.0 / 60.0, False, False);
      Still : constant Run_Result := Run (0.0, 4.0, 1.0 / 60.0, False, False);
   begin
      for H of Run_Result_Array'([Horse30, Horse120, Baggage60]) loop
         Put_Line ("    caravan horse stride " & Img (H.Stride, 3) & " m, seat travel "
                   & Img (H.Seat_High - H.Seat_Low, 3) & " m, hoof lift " & Img (H.Hoof_Lift, 3)
                   & " m, support" & H.Support'Image & ", planted " & Img (H.Reached, 3)
                   & ", walk order " & H.Order_Ok'Image & ", sliding " & H.Slid'Image);
         Check (H.Gait = Walk and then H.Order_Ok and then H.Support >= 2 and then not H.Slid and then H.Reached > 0.999,
                "the walking horse keeps four beats and reaches each planted hoof");
         Check (H.Seat_High - H.Seat_Low < 0.08 and then H.Hoof_Lift in 0.07 .. 0.12,
                "the saddle stays within 8 cm while the hooves clear the grass");
      end loop;
      Check (Horse30.Stride in 1.30 .. 1.45 and then abs (Horse30.Stride - Horse120.Stride) < 0.02,
             "the same stride under the rider at 30 and 120 frames a second");
      Put_Line ("    walk: three or more hooves down " & Img (Walk30.Three_Down * 100.0, 0) & " % of the time, stride "
                & Img (Walk30.Stride, 2) & " m (" & Img (Walk120.Stride, 2) & " m at 120 fps)");
      Put_Line ("    trot: each hoof down " & Img (Trot.Each_Down * 100.0, 0) & " % of the time");
      Put_Line ("    bound: no hoof down " & Img (Bound.None_Down * 100.0, 0) & " % of the time, each hoof "
                & Img (Bound.Each_Down * 100.0, 0) & " %, stride " & Img (Bound.Stride, 2) & " m");
      Check (Walk30.Gait = Walk and then Trot.Gait = Castle.Animals.Trot and then Bound.Gait = Castle.Animals.Bound
             and then Still.Gait = Stand,
             "the gait follows the speed: stand, walk at 1.2 m/s, trot at 2.6, bound at 6.5");
      Check (not Walk30.Slid and then not Walk120.Slid and then not Trot.Slid and then not Bound.Slid,
             "a planted hoof never slides, in any gait or frame rate");
      Check (Walk30.Three_Down > 0.85, "walking, three hooves are down most of the time");
      Check (Walk30.Order_Ok, "walking, the hooves lift left hind, left fore, right hind, right fore");
      Check (Trot.Pairs_Ok, "trotting, the diagonal pairs lift together");
      Check (Bound.None_Down > 0.05, "bounding, all four hooves are off the ground between strides");
      Check (Walk30.Stride > 0.5 and then abs (Walk30.Stride - Walk120.Stride) < 0.05 * Walk30.Stride,
             "the stride is the same at 30 and 120 frames a second");
      Put_Line ("    the legs reach their hooves " & Img (Walk30.Reached * 100.0, 0) & " % of frames walking, "
                & Img (Trot.Reached * 100.0, 0) & " % trotting, " & Img (Bound.Reached * 100.0, 0) & " % bounding");
      Check (Walk30.Reached > 0.98 and then Trot.Reached > 0.98 and then Bound.Reached > 0.95,
             "moving, the legs reach their planted hooves: none drawn hanging off the ground");
      Put_Line ("    the body pitches at most " & Img (Walk30.Pitch * 57.3, 1) & " deg walking, "
                & Img (Trot.Pitch * 57.3, 1) & " trotting, " & Img (Bound.Pitch * 57.3, 1) & " bounding; hips down to "
                & Img (Bound.Hip_Low, 2) & " m");
      Check (Walk30.Pitch < 0.15 and then Trot.Pitch < 0.2 and then Bound.Pitch < 0.27,
             "the back stays level enough: no rearing or diving");
      Check (Walk30.Lag < 1.0 and then Bound.Lag < 2.5, "the body keeps up with where it is meant to be ("
             & Img (Walk30.Lag, 2) & " m behind walking, " & Img (Bound.Lag, 2) & " m bounding)");
   end;

   ------------------------------------------------------------------ 4. steep ground
   --  (John, 2026-11-22, with a picture: "deer can split in half when running up steep terrain")
   Put_Line ("a doe on steep ground (a made-up hillside; the ground given to the hooves by Castle.Serfs.Set_Ground_Source):");
   declare
      Slope, Slope_Old, Steep, Steep_Old, Cliff, Cliff_Old, Bounding, Bounding_Old : Climb_Result;
   begin
      Hill_Rise := 1; Hill_Run := 2;              --  a block up every half metre: 27 degrees
      Slope := Climb (2.6, 8.0, True);
      Slope_Old := Climb (2.6, 8.0, False);
      Hill_Rise := 3; Hill_Run := 2;              --  three blocks up every half metre: 56 degrees
      Steep := Climb (2.6, 6.0, True);
      Steep_Old := Climb (2.6, 6.0, False);
      Bounding := Climb (6.5, 4.0, True);
      Bounding_Old := Climb (6.5, 4.0, False);
      Hill_Rise := 12; Hill_Run := 1;             --  a wall of rock 3 m to the block: a cliff
      Cliff := Climb (2.6, 6.0, True);
      Cliff_Old := Climb (2.6, 6.0, False);
      Put_Line ("    the hips and the withers at their furthest apart, in backs' lengths (as it was, the rule out): up 27 degrees "
                & Img (Slope.Longest, 3) & " (" & Img (Slope_Old.Longest, 2) & "), up 56 degrees " & Img (Steep.Longest, 3)
                & " (" & Img (Steep_Old.Longest, 2) & "), bounding up it " & Img (Bounding.Longest, 3) & " ("
                & Img (Bounding_Old.Longest, 2) & "), at a cliff " & Img (Cliff.Longest, 3) & " (" & Img (Cliff_Old.Longest, 2) & ")");
      Check (Slope.Longest < 1.001 and then Steep.Longest < 1.001 and then Bounding.Longest < 1.001
             and then Cliff.Longest < 1.001,
             "its hips and its withers are never drawn further apart than a back's length: it is one piece");
      Check (Slope_Old.Longest > 1.08 and then Steep_Old.Longest > 1.5 and then Cliff_Old.Longest > 2.0,
             "(the same runs with the rule out draw them well apart: these runs catch it)");
      Put_Line ("    the back at its steepest: " & Img (Slope.Pitch * 57.3, 1) & " deg up 27, " & Img (Steep.Pitch * 57.3, 1)
                & " up 56, " & Img (Cliff.Pitch * 57.3, 1) & " at the cliff");
      --  (the hill is in steps of a block, so over a step the back is a little steeper than the hill)
      Check (Slope.Pitch > 0.3 and then Slope.Pitch < 0.75 and then Steep.Pitch < 0.80 and then Cliff.Pitch < 0.80,
             "the back is pitched with the hill, and no steeper than a back is drawn (45 degrees and a hair)");
      --  (not asked at the cliff: there the doe's place is dragged through three metres of rock,
      --  which no way on the walking map does, and its body is in the rock with it, as it was before)
      Put_Line ("    the higher end's joint over its own ground, at the least, as a share of standing: "
                & Img (Slope.Sunk, 2) & " up 27, " & Img (Steep.Sunk, 2) & " up 56");
      Check (Slope.Sunk > 0.8 and then Steep.Sunk > 0.8,
             "the higher end stands on its own ground: it is not sunk into the hill");
      Check (Slope.Rose > 2.0 and then Steep.Rose > 4.0, "and the body goes up the hill with its place ("
             & Img (Slope.Rose, 1) & " m up the one, " & Img (Steep.Rose, 1) & " m up the other)");
   end;

   New_Line;
   if Fails = 0 then
      Put_Line ("all checks passed");
   else
      Put_Line (Fails'Image & " checks FAILED");
      Ada.Command_Line.Set_Exit_Status (1);
   end if;
end Deer_Check;
