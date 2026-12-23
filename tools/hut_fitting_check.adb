with Ada.Text_IO; use Ada.Text_IO;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Interfaces;
with Castle.Blocks;
with Castle.Bodies; use Castle.Bodies;
with Castle.Buildings;
with Castle.Dims;
with Castle.Figures;
with Castle.Fisher_Huts;
with Castle.Fishing_Banks.Lake_Shores;
with Castle.Fishing_Tackle;
with Castle.Hut_Fittings; use Castle.Hut_Fittings;
with Castle.Maps; use Castle.Maps;
with Castle.Math; use Castle.Math;
with Castle.Nav;
with Castle.Poses; use Castle.Poses;
with Castle.Serfs;
with Castle.Text; use Castle.Text;
with Castle.Water;

procedure Hut_Fitting_Check is
   package H renames Castle.Fisher_Huts;
   package B renames Castle.Buildings;
   package N renames Castle.Nav;
   package Rods renames Castle.Fishing_Tackle;
   package LS renames Castle.Fishing_Banks.Lake_Shores;
   package Draw renames Castle.Figures;
   use type B.Stage, Castle.Blocks.Material, N.Outcome, Interfaces.Unsigned_32;

   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Tol : constant := 0.0006;
   Frame_N : constant := 36;
   Iron_N : constant := 5;
   Fuel_N : constant := 19;
   Fish_N : constant := 13;
   Rest_N : constant := 10;
   Bare : constant := Frame_N + Iron_N * Hook_Id'Last;
   Pole_N : Natural;
   Roof_Gap, Wall_Gap : Float := Float'Last;
   Head_Gap : Float := Float'Last;
   Error_2 : Float := 0.0;

   procedure Check (Ok : Boolean; Why : String) is
   begin
      if not Ok then
         raise Program_Error with Why;
      end if;
   end Check;

   function Near (A, B : Vec3) return Boolean is (Dot (A - B, A - B) < Tol ** 2);

   --  Real uploaded box including the scaled lines and the twists of
   --  individual fish, projected into a common frame in metres.
   type Bounds is record
      Lo, Hi : Vec3;
   end record;
   Empty : constant Bounds := ((others => Float'Last), (others => Float'First));

   function Span (I : Natural; Base : Frame) return Bounds is
      G : Draw.GPU_Box renames Draw.Boxes (I);
      A : Draw.GPU_Bone renames Draw.Bones (Natural (G.Bone_Index));
      F : constant Frame :=
        ((Float (A.Xx), Float (A.Xy), Float (A.Xz)), (Float (A.Yx), Float (A.Yy), Float (A.Yz)),
         (Float (A.Zx), Float (A.Zy), Float (A.Zz)), (Float (A.Ox), Float (A.Oy), Float (A.Oz)));
      C : constant Vec3 := F.O - Base.O +
        (F.X * (Float (G.Lx) + 0.5 * Float (G.Sx)) + F.Y * (Float (G.Ly) + 0.5 * Float (G.Sy))
         + F.Z * (Float (G.Lz) + 0.5 * Float (G.Sz))) * Px;
      Mid : constant Vec3 := (Dot (C, Base.X), Dot (C, Base.Y), Dot (C, Base.Z));
      function Half (Axis : Vec3) return Float is
        (0.5 * Px * (abs Dot (Axis, F.X) * Float (G.Sx) + abs Dot (Axis, F.Y) * Float (G.Sy)
                     + abs Dot (Axis, F.Z) * Float (G.Sz)));
      D : constant Vec3 := (Half (Base.X), Half (Base.Y), Half (Base.Z));
   begin
      return (Mid - D, Mid + D);
   end Span;

   function Touch (A, B : Bounds; Gap : Float := Tol) return Boolean is
     (A.Hi.X + Gap >= B.Lo.X and then A.Lo.X <= B.Hi.X + Gap
      and then A.Hi.Y + Gap >= B.Lo.Y and then A.Lo.Y <= B.Hi.Y + Gap
      and then A.Hi.Z + Gap >= B.Lo.Z and then A.Lo.Z <= B.Hi.Z + Gap);

   procedure Include (All_Parts : in out Bounds; Part : Bounds) is
      A : Vec3 renames All_Parts.Lo;
      B : Vec3 renames All_Parts.Hi;
   begin
      A := (Float'Min (A.X, Part.Lo.X), Float'Min (A.Y, Part.Lo.Y), Float'Min (A.Z, Part.Lo.Z));
      B := (Float'Max (B.X, Part.Hi.X), Float'Max (B.Y, Part.Hi.Y), Float'Max (B.Z, Part.Hi.Z));
   end Include;

   procedure Inventory (P : H.Plan) is
      Start : constant Natural := Draw.Looks_Used;
   begin
      Draw.Begin_Frame;
      Put (P, Fish => 5, Active => True, Pole => 2);
      Check (Draw.Figure_Count = 0 and then Draw.Looks_Used = Start, "fittings appeared without delivery");
      Put (P, Rack => True, Rest => True);
      Check (Draw.Box_Count = Bare + Rest_N and then Draw.Looks_Used = Start + 4, "empty equipment");
      Draw.Begin_Frame;
      Put (P, Rest => True, Pole => 1);
      Pole_N := Draw.Box_Count - Rest_N;
      Check (Pole_N > 0 and then Draw.Figure_Count = 2, "missing pole");
      for Rack in Boolean loop
         for Active in Boolean loop
            for Fish in Hang_Count loop
               for Rest in Boolean loop
                  for Pole in Pole_Id loop
                     declare
                        Glow : Natural := 0;
                     begin
                        Draw.Begin_Frame;
                        Put (P, Rack, Fish, Active, Rest, Pole);
                        Check (Draw.Box_Count =
                          (if Rack then Bare + (if Active then Fuel_N else 0) + Fish * Fish_N else 0)
                          + (if Rest then Rest_N + (if Pole > 0 then Pole_N else 0) else 0), "wrong stock visible");
                        for I in 0 .. Draw.Box_Count - 1 loop
                           if (Draw.Boxes (I).Dims and 2 ** 25) /= 0 then
                              Glow := Glow + 1;
                           end if;
                        end loop;
                        Check (Glow = (if Rack and Active then 8 else 0), "fire state");
                        Check (Draw.Figure_Count <= 9, "unbounded batch");
                     end;
                  end loop;
               end loop;
            end loop;
         end loop;
      end loop;
      Check (Draw.Looks_Used = Start + 7, "look per hook or state");
      Put_Line ("Full rack and rod" & Draw.Figure_Count'Image & " figures," & Draw.Box_Count'Image & " boxes");
      --  No unsupported part of a fixture when a frame fills.
      Draw.Begin_Frame;
      Draw.Figure_Count := Draw.Max_Figures - 1;
      Put (P, True, 5, True, True, 2);
      Check (Draw.Box_Count = 0, "partial fixture at capacity");
      Draw.Begin_Frame;
   end Inventory;

   procedure Parcel (P : H.Plan) is
      Base : constant Frame := (P.U, P.V, Up, P.Smoking_Rack);
      type Profile is array (0 .. Bare - 1) of Bounds;
      Pieces, Previous : Profile;
      Batch : array (Profile'Range) of Draw.GPU_Box;
      Packed : Bounds := Empty;
      use type Draw.GPU_Box;
   begin
      Draw.Begin_Frame;
      Put_Parcel (Base);
      Check (Draw.Figure_Count = 4 and then Draw.Box_Count = Bare + 10, "bound parcel");
      for I in 0 .. Draw.Box_Count - 1 loop
         declare
            A : constant Bounds := Span (I, Base);
         begin
            Include (Packed, A);
            for J in 0 .. I - 1 loop
               if Draw.Boxes (I).Bone_Index /= Draw.Boxes (J).Bone_Index then
                  Check (not Touch (A, Span (J, Base), -Tol), "packed parts overlap" & I'Image & J'Image);
               end if;
            end loop;
         end;
      end loop;
      Check (Near (Packed.Lo, (-0.678, -Parcel_Half_M, 0.0)) and then Near (Packed.Hi, (0.678, Parcel_Half_M, 0.320)),
             "parcel envelope");
      Draw.Begin_Frame;
      Put (P, Rack => True);
      for I in Profile'Range loop
         Pieces (I) := Span (I, Base);
         Batch (I) := Draw.Boxes (I);
      end loop;
      for Tick in 0 .. 120 loop
         declare
            T : constant Float := Float (Tick) / 120.0;
            B : constant Frame := (Base.X, Base.Y, Base.Z, Parcel_Base (P, T));
         begin
            Draw.Begin_Frame;
            Put_Parcel (B, T);
            Check (Draw.Box_Count = Bare + (if Tick = 0 then 10 else 0), "lost or duplicated parts");
            for I in Profile'Range loop
               declare
                  Q : constant Bounds := Span (I, Base);
                  G : Draw.GPU_Box renames Draw.Boxes (I);
               begin
                  Check (G = Batch (I), "changed stock");
                  Check (Q.Lo.Z > -Tol and then Q.Hi.Z < 1.70 and then Q.Hi.Y < 0.46
                         and then Q.Lo.Y > -0.60 and then Q.Lo.X > -1.40 and then Q.Hi.X < 1.40,
                         "assembly out of bounds" & I'Image & Tick'Image);
                  if Tick > 0 then
                     declare
                        Step : constant Vec3 := (Q.Lo + Q.Hi - Previous (I).Lo - Previous (I).Hi) * 0.5;
                     begin
                        Check (Dot (Step, Step) < 0.07 ** 2, "jump in assembly" & I'Image & Tick'Image);
                     end;
                  end if;
                  Previous (I) := Q;
                  if Tick = 120 then
                     Check (Near (Pieces (I).Lo, Q.Lo) and then Near (Pieces (I).Hi, Q.Hi), "changed at handover");
                  end if;
               end;
            end loop;
         end;
      end loop;
      Draw.Begin_Frame;
      Draw.Figure_Count := Draw.Max_Figures - 3;
      Put_Parcel (Base);
      Check (Draw.Box_Count = 0, "partial parcel");
      Draw.Begin_Frame;
   end Parcel;

   procedure Inspect (P : H.Plan) is
      Room : constant Frame := (P.U, P.V, Up, P.Centre);
      Rack : constant Frame := (P.U, P.V, Up, P.Smoking_Rack);
      Rest : constant Frame := (P.U, P.V, Up, (P.Rod.X, P.Rod.Y, P.Centre.Z));
      Fish_First : constant := Bare + Fuel_N;
      Rest_First : constant := Fish_First + Hook_Id'Last * Fish_N;
      Rack_Box, Rod_Box : Bounds := Empty;
      F : B.House renames P.Frame;

      procedure Check_Block (Bx, By, Bz : Integer; M : Castle.Blocks.Material; S : B.Stage; State : Natural) is
         pragma Unreferenced (State);
         X : constant Integer := Bx - F.Fx;
         Y : constant Integer := By - F.Fy;
         U : constant Float := Float (X * F.Ux + Y * F.Uy) * 0.25 - 2.75;
         V : constant Float := Float (X * F.Vx + Y * F.Vy) * 0.25 - 2.75;
         Z : constant Float := Float (Bz - F.Pad) * 0.25;
         Tile : constant Bounds := ((U, V, Z), (U + 0.25, V + 0.25, Z + 0.25));
      begin
         if M = Castle.Blocks.Air or else S = B.Floor then
            return;
         end if;
         Check (not Touch (Rack_Box, Tile) and then not Touch (Rod_Box, Tile), "hit structure");
         if S = B.Roof and then Tile.Hi.X > Rod_Box.Lo.X and then Tile.Lo.X < Rod_Box.Hi.X
           and then Tile.Hi.Y > Rod_Box.Lo.Y and then Tile.Lo.Y < Rod_Box.Hi.Y
         then
            Roof_Gap := Float'Min (Roof_Gap, Tile.Lo.Z - Rod_Box.Hi.Z);
         elsif S = B.Trim and then M = Castle.Blocks.Log and then Tile.Lo.X >= 2.5
           and then Tile.Lo.Z <= Rod_Box.Hi.Z
         then
            Wall_Gap := Float'Min (Wall_Gap, Tile.Lo.X - Rod_Box.Hi.X);
         end if;
      end Check_Block;
      procedure Walls is new B.Blueprint (Check_Block);

      --  A touching pair can float together. Start at floor level
      --  and require a continuous support up to the hooks and fish.
      procedure Supported (First, Last : Natural; Base : Frame) is
         Part : array (First .. Last) of Bounds;
         Stands : array (First .. Last) of Boolean;
         Moved : Boolean;
      begin
         for I in Part'Range loop
            Part (I) := Span (I, Base);
            Stands (I) := Part (I).Lo.Z < Tol;
         end loop;
         loop
            Moved := False;
            for I in Part'Range loop
               if not Stands (I) and then
                 (for some J in Part'Range => Stands (J) and then Touch (Part (I), Part (J)))
               then
                  Stands (I) := True;
                  Moved := True;
               end if;
            end loop;
            exit when not Moved;
         end loop;
         for I in Part'Range loop
            Check (Stands (I), "unsupported fitting box" & I'Image);
         end loop;
      end Supported;
   begin
      Draw.Begin_Frame;
      Put (P, True, 5, True, True, 2);
      for I in 0 .. Draw.Box_Count - 1 loop
         if I < Rest_First then
            declare
               Q : constant Bounds := Span (I, Rack);
            begin
               Check (Q.Lo.X > -0.701 and then Q.Hi.X < 0.701 and then Q.Lo.Y > -0.351
                      and then Q.Hi.Y < 0.351 and then Q.Lo.Z > -Tol, "outside rack");
            end;
            Include (Rack_Box, Span (I, Room));
         else
            declare
               Q : constant Bounds := Span (I, Rest);
            begin
               Check (Q.Lo.X > -0.101 and then Q.Hi.X < 0.101 and then Q.Lo.Y > -0.101
                      and then Q.Hi.Y < 0.101 and then Q.Lo.Z > -Tol, "outside rest");
            end;
            Include (Rod_Box, Span (I, Room));
         end if;
      end loop;
      Supported (0, Rest_First - 1, Rack);
      Supported (Rest_First, Rest_First + Rest_N - 1, Rest);
      Check (abs Rod_Box.Lo.Z < Tol and then abs Rack_Box.Lo.Z < Tol, "hovering feet");
      for I in Hook_Id loop
         declare
            Iron : constant Natural := Frame_N + (I - 1) * Iron_N;
            Fish : constant Natural := Fish_First + (I - 1) * Fish_N;
            Lip : constant Frame := (P.U, P.V, Up, Hook (P, I));
            O : constant Vec3 := (0.0, 0.0, 0.0);
         begin
            Check ((for some J in 0 .. Frame_N - 1 => Touch (Span (Iron, Rack), Span (J, Rack))),
                   "hook above rail");
            Check (Touch (Span (Fish + 1, Lip), (O, O))
                   and then Touch (Span (Fish + 1, Lip), Span (Iron + 4, Lip)), "fish detached");
            for J in Fish .. Fish + Fish_N - 1 loop
               Check ((for all K in 0 .. Frame_N - 1 => not Touch (Span (J, Rack), Span (K, Rack))),
                      "fish hits frame");
            end loop;
         end;
      end loop;

      --  The real pole slides clear of both forks before turning
      --  towards the door. Include the entire lift in the roof test.
      for Slot in Rods.Slot loop
         declare
            Base : constant Frame := H.Rod_Frame (P, Slot);
            Grip : constant Vec3 := Rods.Rack_Grip (Base, Slot);
         begin
            Check (Near (Rods.Stored_Pose (Base, Slot).Butt, P.Rod), "missed rest");
            for K in 0 .. 20 loop
               declare
                  T : constant Float := Float (K) / 20.0;
                  Palm : constant Vec3 := Grip + (Up * 0.085 - P.U * 0.34) * Float'Min (1.0, T / 0.35);
               begin
                  Draw.Begin_Frame;
                  Put (P, Rest => True);
                  Rods.Put_Transfer (Base, Slot, Palm, Heading_Of (Base.X, 0.0), T);
                  for J in Rest_N .. Draw.Box_Count - 1 loop
                     Check ((for all I in 0 .. Rest_N - 1 => not Touch (Span (I, Rest), Span (J, Rest), -Tol)),
                            "rod strikes rest" & J'Image & " at" & K'Image);
                     Include (Rod_Box, Span (J, Room));
                  end loop;
               end;
            end loop;
         end;
      end loop;
      Walls (F);
   end Inspect;

   procedure Column (Bx, By : Integer; C : out Castle.Water.Column; Known : out Boolean) is
      pragma Unreferenced (Bx, By);
   begin
      C := (N => 1, S => [1 => (84, Castle.Dims.Height_B, 0), others => (0, 0, 0)], others => <>);
      Known := True;
   end Column;
   function Material (Bx, By, Bz : Integer) return Castle.Blocks.Material is
      pragma Unreferenced (Bx, By);
   begin
      return (if Bz < 84 then Castle.Blocks.Footpath else Castle.Blocks.Air);
   end Material;

   function Version (CX, CY : Integer) return Natural is
      pragma Unreferenced (CX, CY);
   begin
      return 1;
   end Version;

   procedure Visit (P : H.Plan) is
      procedure Walk (A, B : Vec3) is
         R : constant N.Route := N.Plan (A, B, Budget => 256, Refuse => True);
      begin
         Check (R.Result = N.Found and then R.N > 1 and then R.Pts (1).P = A and then R.Pts (R.N).P = B,
                "wrong hook approach");
      end Walk;
   begin
      N.Set_Drawn ([1 => H.Walking (P, [others => True])]);
      Check (At_Rail (P, 3) = P.Rack_Stand, "centre moved");
      Walk (P.Inside, H.Parcel_Feet (P));
      Walk (H.Parcel_Feet (P), P.Inside);
      Walk (H.Parcel_Approach (P), P.Inside);
      Walk (P.Inside, H.Parcel_Approach (P));
      for I in Hook_Id loop
         Walk (P.Inside, At_Rail (P, I));
         Walk (At_Rail (P, I), P.Inside);
      end loop;
      for Side in Boolean loop
         Walk (P.Inside, H.Rod_Feet (P, Side));
         Walk (H.Rod_Feet (P, Side), P.Inside);
      end loop;
   end Visit;

   --  Check arm length against the intended heights before worker
   --  cues exist. No movement, catch or job is created by the model.
   procedure Reach (P : H.Plan) is
      G : Genome := Random_Genome (17);
      R : Rig;
      Skin : Skin_Pixels;

      procedure Clear_Rail (F : Frames) is
      begin
         for K in 1 .. R.Count loop
            declare
               Q : Box renames R.Boxes (K);
               Fr : Frame renames F (Q.On);
               function Extent (Axis : Vec3; Size : Float) return Float is
                 (Float'Max (0.0, Dot (Axis, P.V) * Px * Size));
               Front : constant Float := Dot (Place (Fr, Q.Lo) - P.Smoking_Rack, P.V)
                 + Extent (Fr.X, Q.Size.X) + Extent (Fr.Y, Q.Size.Y) + Extent (Fr.Z, Q.Size.Z);
            begin
               if Q.On in Head | Chest then
                  Head_Gap := Float'Min (Head_Gap, -0.35 - Front);
                  Check (Front < -0.35, "head or chest over rail" & Front'Image);
               end if;
            end;
         end loop;
      end Clear_Rail;
   begin
      for Tall in Boolean loop
         G.Height := (if Tall then 1.92 else 1.46);
         G.Sex := (if Tall then Male else Female);
         Build (G, (Job => Hunter, others => <>), R, Skin);
         for I in Hook_Id loop
            for Sd in Side loop
               declare
                  Q : Pose := Standing (R, At_Rail (P, I), Heading_Of (P.V, 0.0));
                  F : Frames;
                  Hand : Frame renames F (if Sd = Left then Hand_L else Hand_R);
                  Goal : constant Vec3 := Hook (P, I);
               begin
                  --  While this hand reaches for the iron, the pole
                  --  in the other hand must clear the front of the hood.
                  declare
                     Raw : constant Vec3 := Q.Pelvis + P.V * 0.14
                       + P.U * (if Sd = Left then 0.305 else -0.305) + Up * 0.045;
                     Grip : constant Vec3 := Rods.Carry_Grip (Raw, P.Rack_Stand.Z, 1.0);
                     Opposite : constant Side := (if Sd = Left then Right else Left);
                     Palm : Frame renames F (if Sd = Left then Hand_R else Hand_L);
                     Pole : Rods.Rod_Pose;
                     Lip : constant Frame := H.On_Hook (P, I);
                     Fish : constant Frame := Rods.On_Lake_Line (Grip, Q.Heading, Sd = Left, Hook_Id'Last + 1 - I);
                  begin
                     Q.Hand (Opposite) := Grip;
                     Q.Reach (Opposite) := True;
                     Q.At_Palm := True;
                     Q.Lean := 0.25;
                     Solve (R, Q, F);
                     Pole := Rods.Carry_Pose (Palm.O - Palm.Z * Px, Q.Heading, Raise_By => 1.0);
                     Check (Dot (Pole.Tip - P.Smoking_Rack, P.V) < -0.38, "rod tip in rack");
                     Check (Pole.Butt.Z - P.Rack_Stand.Z > 0.04, "rod butt too close to floor");
                     Check (Lip.O = Goal and then Lip.Z = Fish.Z, "fish changed size at hook");
                  end;
                  Q.Hand (Sd) := Goal;
                  Q.Reach (Sd) := True;
                  Q.At_Palm := True;
                  Q.Lean := 0.21;
                  Q.Bend := 0.24;
                  Solve (R, Q, F);
                  Clear_Rail (F);
                  declare
                     Delta_P : constant Vec3 := Hand.O - Hand.Z * Px - Goal;
                  begin
                     Error_2 := Float'Max (Error_2, Dot (Delta_P, Delta_P));
                  end;
               end;
            end loop;
         end loop;
      end loop;
   end Reach;

   --  Use the game rig and solved hands, including an off shoulder in
   --  a winter coat. The load turns lengthwise through the doorway.
   procedure Carrier (P : H.Plan) is
      package CS renames Castle.Serfs;
      G : Genome := Random_Genome (17);
      Start : constant Vec3 := H.Parcel_Approach (P);
      Fit : constant Vec3 := H.Parcel_Feet (P);
      Rack : constant Frame := (P.U, P.V, Up, P.Smoking_Rack);
      Half : constant := Parcel_Half_M;
      Room, Above : Float := Float'Last;
      Miss, Reach_Error : Float := 0.0;
      function Flat (Bx, By, Bz : Integer) return Boolean is
        (Bx > 0 and then By > 0 and then Bz < P.Frame.Pad);
      procedure Spawn (Feet : Vec3; Winter : Boolean) is
      begin
         CS.Clear;
         Check (CS.Spawn_Driven (G, (Hunter, Winter, False), Feet, Heading_Of (P.V, 0.0)) = 1, "spawn carrier");
      end Spawn;
      procedure Through_Door is
         Fr : Frames;
         Hand : Frame renames Fr (if G.Hand = Right then Hand_L else Hand_R);
      begin
         for I in 0 .. 100 loop
            declare
               Feet : constant Vec3 := Start + (P.Inside - Start) * (Float (I) * 0.01);
               Support, Palm, Along : Vec3;
               Top : Float;
            begin
               CS.Drive (1, Feet, CS.Walk, P.Inside, Log => True, Shoulder => True, Grip_Half => Half);
               CS.Update (1.0 / 60.0, Feet + Up * 3.0);
               Support := CS.Log_Rest (1, Half);
               Solve (CS.Rig_Of (1), CS.Posed (1), Fr);
               Palm := Hand.O - Hand.Z * Px;
               Top := Palm.Z + Px * (abs Hand.X.Z + abs Hand.Y.Z + abs Hand.Z.Z);
               Check (abs Dot (Palm - Support, P.U) <= Half - Px + Tol
                      and then abs Dot (Palm - Support, P.V) < 0.40 and then Top - Support.Z in 0.0 .. 0.025,
                      "hand off load");
               Along := (Cos (CS.Heading (1)), Sin (CS.Heading (1)), 0.0);
               Draw.Begin_Frame;
               Put_Parcel ((Along, Cross (Up, Along), Up, Support));
               for J in 0 .. Draw.Box_Count - 1 loop
                  declare
                     Q : constant Bounds := Span (J, (P.U, P.V, Up, P.Threshold));
                  begin
                     if Q.Lo.Y < 0.125 and then Q.Hi.Y > -0.125 then
                        Room := Float'Min (Room, Float (B.Door_W_B) * 0.125 - Float'Max (-Q.Lo.X, Q.Hi.X));
                        Above := Float'Min (Above, Float (B.Door_H_B) * 0.25 - Q.Hi.Z);
                     end if;
                  end;
               end loop;
            end;
         end loop;
      end Through_Door;

      procedure Seat_Hooks is
         Fr : Frames;
         R : constant Rig := CS.Rig_Of (1);
         Previous : Vec3;
         Largest : Float := 0.0;
      begin
         --  One second to lower the parcel. Three seconds to erect it.
         for I in 1 .. 60 loop
            declare
               A : constant Vec3 := Parcel_Grip (0.0);
               Goal : constant Vec3 := Rack.O + P.U * A.X + P.V * A.Y + Up * (A.Z - 0.12);
            begin
               CS.Drive (1, Fit, CS.Put_Down, Goal, Log => True, Shoulder => True, Grip_Half => Half);
               CS.Update (1.0 / 60.0, Fit + Up * 3.0);
            end;
         end loop;
         Previous := CS.Posed (1).Pelvis;
         for I in 0 .. 180 loop
            declare
               T : constant Float := Float (I) / 180.0;
               A : constant Vec3 := Parcel_Grip (T);
               Goal : constant Vec3 := Rack.O + P.U * A.X + P.V * A.Y + Up * (A.Z - 0.12);
            begin
               CS.Drive (1, Fit, CS.Put_Down, Goal);
               CS.Fit_Parcel (1, Goal + Up * 0.12, P.U, T);
               CS.Update (1.0 / 60.0, Fit + Up * 3.0);
               Solve (R, CS.Posed (1), Fr);
               declare
                  D : constant Vec3 := CS.Posed (1).Pelvis - Previous;
               begin
                  Largest := Float'Max (Largest, Sqrt (Dot (D, D)));
                  Previous := CS.Posed (1).Pelvis;
               end;
               Draw.Begin_Frame;
               Put_Parcel ((P.U, P.V, Up, Parcel_Base (P, T)), T);
               for Sd in Side loop
                  declare
                     F : Frame renames Fr (if Sd = Left then Hand_L else Hand_R);
                     D : constant Vec3 := F.O - F.Z * Px - CS.Posed (1).Hand (Sd);
                  begin
                     if T >= 0.10 then
                        Reach_Error := Float'Max (Reach_Error, Sqrt (Dot (D, D)));
                     end if;
                  end;
               end loop;
               for K in 1 .. R.Count loop
                  declare
                     Q : Box renames R.Boxes (K);
                     F : Frame renames Fr (Q.On);
                  begin
                     if Q.On in Head | Chest then
                        for J in 0 .. Draw.Box_Count - 1 loop
                           Check (not Touch ((Q.Lo * Px, (Q.Lo + Q.Size) * Px), Span (J, F), -Tol),
                                  "rack through " & Q.On'Image & " at" & I'Image & " piece" & J'Image);
                        end loop;
                     end if;
                  end;
               end loop;
            end;
         end loop;
         for Sd in Side loop
            declare
               Hand : Frame renames Fr (if Sd = Left then Hand_L else Hand_R);
               D : constant Vec3 := Hand.O - Hand.Z * Px - Hook (P, (if Sd = Left then 3 else 4));
            begin
               Miss := Float'Max (Miss, Sqrt (Dot (D, D)));
            end;
         end loop;
         for I in 1 .. 30 loop
            CS.Drive (1, Fit, CS.Stand, Fit + P.V);
            CS.Update (1.0 / 60.0, Fit + Up * 3.0);
            declare
               D : constant Vec3 := CS.Posed (1).Pelvis - Previous;
            begin
               Largest := Float'Max (Largest, Sqrt (Dot (D, D)));
               Previous := CS.Posed (1).Pelvis;
            end;
         end loop;
         Check (not CS.Posed (1).At_Palm, "stale fitting cue");
         Check (Largest < 0.055, "fitting jump " & Img (Largest, 3));
      end Seat_Hooks;
   begin
      CS.Set_Ground_Source (Flat'Unrestricted_Access);
      for Tall in Boolean loop
         G.Height := (if Tall then 1.92 else 1.46);
         G.Sex := (if Tall then Male else Female);
         for Dom in Side loop
            G.Hand := Dom;
            for Winter in Boolean loop
               Spawn (Start, Winter);
               Through_Door;
               Spawn (Fit, Winter);
               Seat_Hooks;
            end loop;
         end loop;
      end loop;
      CS.Clear;
      CS.Set_Ground_Source (null);
      Put_Line ("Parcel at " & Img (Heading_Of (P.V, 0.0), 2) & " rad to jamb "
                & Img (Room, 3) & " m, to lintel " & Img (Above, 3)
                & " m, palm to hook " & Img (Miss, 3) & " m, IK error " & Img (Reach_Error, 4) & " m");
      Check (Room in 0.02 .. 0.20 and then Above in 0.10 .. 0.50, "door clearance");
      Check (Reach_Error < 0.002, "parcel grip beyond reach");
      Check (Miss < 0.002, "hands off the installed hooks");
   end Carrier;

   Site : LS.Site;
begin
   N.Set_Source (Column'Unrestricted_Access, Material'Unrestricted_Access, Version'Unrestricted_Access);
   Site.Result := LS.Suitable;
   for X in 0 .. 1 loop
      for Y in 0 .. 1 loop
         Site.Centre := (1802.0 + Float (X) * 0.25, 798.0 + Float (Y) * 0.25, 21.0);
         for Way in Flow_Dir range 0 .. 7 loop
            Site.Way := Natural (Way);
            Site.U := Normalize ((Float (Dir_DX (Way)), Float (Dir_DY (Way)), 0.0));
            Site.V := (-Site.U.Y, Site.U.X, 0.0);
            Site.Landing := Site.Centre - Site.V * 4.0;
            declare
               P : constant H.Plan := H.Design (Site);
            begin
               if X = 0 and then Y = 0 and then Way = 0 then
                  Inventory (P);
               end if;
               Inspect (P);
               if X = 0 and then Y = 0 then
                  Parcel (P);
                  if Way in 0 | 7 then
                     Carrier (P);
                  end if;
               end if;
               Visit (P);
               Reach (P);
            end;
         end loop;
      end loop;
   end loop;
   N.Set_Drawn ([]);
   Put_Line ("Rod to wall " & Img (Wall_Gap, 3) & " m, to thatch " & Img (Roof_Gap, 3)
             & " m, head clearance " & Img (Head_Gap, 3) & " m");
   Check (Roof_Gap in 0.30 .. 4.0 and then Wall_Gap in 0.04 .. 0.20, "post or roof clearance");
   Check (Error_2 < 0.002 ** 2, "hook out of reach");
   Put_Line ("PASS all fixture states, 32 hut alignments, both hands and pole slots");
end Hut_Fitting_Check;
