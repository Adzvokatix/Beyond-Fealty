with Ada.Numerics;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Interfaces;
with Castle.Bodies; use Castle.Bodies;
with Castle.Colors;
with Castle.Figures;

package body Castle.Fishing_Tackle is
   package C renames Castle.Colors;
   package Draw renames Castle.Figures;
   use type Interfaces.Unsigned_32;
   subtype Pixel is Interfaces.Unsigned_32;
   Pi : constant := Ada.Numerics.Pi;
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Carry_Angle : constant := 0.62;
   High_Angle  : constant := 0.76;
   Fish_Angle  : constant := -0.22;
   Cork_Top_M  : constant := 0.078;

   function Ease (T : Float) return Float is
      X : constant Float := Float'Min (1.0, Float'Max (0.0, T));
   begin
      return X * X * (3.0 - 2.0 * X);
   end Ease;

   function Pole (Grip, Right, Axis : Vec3; Offset : Float; Roll : Float := 0.0) return Rod_Pose is
      Tip : constant Vec3 := Grip + Axis * (Rod_M - Offset);
      Side : constant Vec3 := Cross (Axis, Right) * Cos (Roll) + Right * Sin (Roll);
   begin
      return (Butt => Grip - Axis * Offset, Grip => Grip, Tip => Tip,
              Float_At => Tip - Axis * 0.30 + Side * 0.032,
              Right => Right, Float_Up => Axis, Slack => 0.0);
   end Pole;

   function Stored_Pose (Base : Frame; Which : Slot) return Rod_Pose is
     (Pole (Rack_Grip (Base, Which), Base.X, Base.Z, Balance_M, Pi));

   function Pitched (Hand : Vec3; Heading, Pitch, Offset : Float) return Rod_Pose is
      Right : constant Vec3 := (Sin (Heading), -Cos (Heading), 0.0);
      Axis : constant Vec3 := Cross (Up, Right) * Cos (Pitch) + Up * Sin (Pitch);
   begin
      return Pole (Hand, Right, Axis, Offset);
   end Pitched;

   function Carry_Pitch (Raise_By : Float) return Float is
     (Carry_Angle + (1.40 - Carry_Angle) * Ease (Raise_By));

   function Carry_Grip (Hand : Vec3; Floor_Z, Raise_By : Float) return Vec3 is
      Low : constant Float := Floor_Z + Balance_M * Sin (Carry_Pitch (Raise_By)) + 0.08;
   begin
      return (Hand.X, Hand.Y, Float'Max (Low, Hand.Z));
   end Carry_Grip;

   function Carry_Pose (Hand : Vec3; Heading : Float; Raise_By : Float := 0.0) return Rod_Pose is
     (Pitched (Hand, Heading, Carry_Pitch (Raise_By), Balance_M));

   function Transfer_Pose (Base : Frame; Which : Slot; Hand : Vec3; Heading, Taken : Float) return Rod_Pose is
      Away : constant Float := Ease ((Taken - 0.35) / 0.20);
      Facing : constant Float := Heading_Of (Base.Y, Heading);
      Turn : constant Float := (Unwrap (Heading, Facing) - Facing) * Away;
      Tilt : constant Float := (0.5 * Pi - Carry_Angle) * Ease ((Taken - 0.55) / 0.45);
      Right : constant Vec3 := Base.X * Cos (Turn) + Base.Y * Sin (Turn);
      Forward : constant Vec3 := Cross (Base.Z, Right);
   begin
      if Taken <= 0.0 then
         return Stored_Pose (Base, Which);
      elsif Taken >= 1.0 then
         return Carry_Pose (Hand, Heading);
      elsif On_Floor (Base) then
         --  A fallen cane already points along the exit. Lift
         --  horizontally, then raise the tip to pivot clear of the
         --  worker's legs from either side of the cane.
         declare
            Raised : constant := 1.44;
            Rise : constant Float := Ease ((Taken - 0.22) / 0.45);
            Lower : constant Float := Ease ((Taken - 0.72) / 0.28);
            Pitch : constant Float := Raised * Rise - (Raised - Carry_Angle) * Lower;
            Across : constant Vec3 := (Sin (Heading), -Cos (Heading), 0.0);
         begin
            return Pole (Hand, Across, Cross (Up, Across) * Cos (Pitch) + Up * Sin (Pitch),
                         Balance_M, Pi * (1.0 - Rise));
         end;
      end if;
      --  Lift and draw straight out before turning to leave the rack.
      return Pole (Hand, Right, Base.Z * Cos (Tilt) + Forward * Sin (Tilt),
                   Balance_M, Pi * (1.0 - Away));
   end Transfer_Pose;

   function Fishing_Pose (Hand, Target : Vec3; Heading, Cast : Float) return Rod_Pose is
      Lift : constant Float := Ease (Cast / 0.35);
      Pay : constant Float := Ease ((Cast - 0.35) / 0.65);
      Facing : constant Float := Heading + (Unwrap (Heading_Of (Target - Hand, Heading), Heading) - Heading) * Lift;
      Pitch : constant Float := Carry_Angle + (High_Angle - Carry_Angle) * Lift + (Fish_Angle - High_Angle) * Pay;
      P : Rod_Pose := Pitched (Hand, Facing, Pitch, Balance_M + (Fishing_Grip_M - Balance_M) * Lift);
   begin
      if Cast <= 0.0 then
         return Carry_Pose (Hand, Heading);
      end if;
      --  Slide to the wrapped grip as the pole rises, then cast from
      --  beneath the tip. The knot stays on the cork in flight.
      P.Float_At := P.Float_At + (Target - P.Float_At) * Pay + Up * (0.48 * Pay * (1.0 - Pay));
      P.Float_Up := Normalize (P.Float_Up * (1.0 - Pay) + Up * Pay);
      P.Slack := Pay * (0.02 + 0.16 * (1.0 - Pay));
      if Cast >= 1.0 then
         P.Float_At := Target;
         P.Float_Up := Up;
      end if;
      return P;
   end Fishing_Pose;

   --  The rod, the four lengths of line and the cork share one rig.
   --  A second rig carries both fish, their forked tails and two cords.
   --  The odd fish of a lake catch has the first half of that one.
   type Model is (Pole_And_Line, String_Of_Fish, Lone_Fish, Sections);
   Made : array (Model) of Boolean := [others => False];
   Looks : array (Model) of Draw.Look_Id := [others => 1];
   Line_Bone : constant array (1 .. 4) of Bone := [Upper_Arm_L, Forearm_L, Upper_Arm_R, Forearm_R];
   Fish_Bone : constant array (Slot) of Bone := [Pelvis, Chest];
   Cord_Bone : constant array (Slot) of Bone := [Upper_Arm_L, Upper_Arm_R];
   Tail_Bone : constant array (Slot, Side) of Bone := [[Forearm_L, Forearm_R], [Thigh_L, Thigh_R]];
   Tail_Z : constant := 0.216;
   Section_M : constant := Rod_M / 2.0;

   type Finish is (Cane, Grip, Twine, Whipping, Ferrule, Cork, Red, Cord,
                   Scales, Brow, Gill, Fin, Iris, Eye, Belly);

   function Ink (H : C.Hex_Code; Scale : Float := 1.0) return Pixel is
      RGB : constant C.RGB := C.Of_Hex (H);
      function Tint (V : Interfaces.Unsigned_8) return Pixel is
        (Pixel (Float'Min (255.0, Float (V) * Scale)));
   begin
      return 16#FF00_0000# + Tint (RGB.R) + 256 * Tint (RGB.G) + 65_536 * Tint (RGB.B);
   end Ink;

   function Paint (Dye : Finish; F : Face; U, V, Width : Natural) return Pixel is
      Grain : constant Float := 0.92 + 0.025 * Float ((3 * U + 5 * (V / 3) + U * V) mod 8);
      --  The dark back stays on the same side when seen from behind.
      X : constant Float := (Float (if F = Neg_Y then Width - 1 - U else U) + 0.5) / Float (Width);
   begin
      case Dye is
         when Cane     => return Ink (C.Thatch_Straw, 1.33 * Grain);
         when Grip     => return Ink (C.Aged_Leather, (if V mod 3 = 0 then 0.92 else 1.20));
         when Twine    => return Ink (C.Sand_Tan, (if (V + U) mod 3 = 0 then 1.5 else 1.15));
         when Whipping => return Ink (C.Dark_Bark, 1.14 * Grain);
         when Ferrule  => return Ink (C.Gilded_Amber, 1.16 * Grain);
         when Cork     => return Ink (C.Daub_Clay, 1.21);
         when Red      => return Ink (C.Ember_Glow, Grain);
         when Cord     => return Ink (C.Salt_Pale, 1.2);
         when Iris     => return Ink (C.Brightened_Gold);
         when Eye      => return Ink (C.Abyss_Blue, 0.48);
         when Belly    => return Ink (C.Salt_Pale, 1.25);
         when Gill     => return Ink (C.Mist_Iron, Grain);
         when Brow     => return Ink (C.Fog_Blue, 1.45 * Grain);
         when Fin      => return Ink (C.Warm_Copper, (if U mod 2 = 0 then 1.52 else 1.12));
         when Scales =>
            if F = Neg_X or else X < 0.21 then
               return Ink (C.River_Slate, 1.18 * Grain);
            elsif F = Pos_X or else X > 0.74 then
               return Ink (C.Salt_Pale, 1.21 * Grain);
            elsif X < 0.49 and then (7 * V + 13 * U + U * V + V * V / 3) mod 17 < 3 then
               return Ink (C.Abyss_Blue, 1.28);
            elsif abs (X - 0.55) < 0.048 then
               return Ink (C.Warm_Copper, 1.60 * Grain);
            end if;
            return Ink (C.Silvered_Steel, (if (U + V) mod 3 = 0 then 1.62 else 1.28) * Grain);
      end case;
   end Paint;

   function Make (Kind : Model) return Draw.Look_Id is
      R : Rig;
      Skin : Skin_Pixels := [others => [others => Ink (C.Ashen_Brown)]];
      Paints : array (1 .. Max_Boxes) of Finish := [others => Cane];
      Fits : Boolean;

      --  Dimensions in metres, X and Y at the middle, Z at the foot.
      procedure Piece (Joint : Bone; Dye : Finish; X, Y, Z, Width, Depth, Height : Float;
                       Taper : Float := 0.0; Round : Float := 0.002) is
         Pitch : constant Float := (if Kind in String_Of_Fish | Lone_Fish then 0.007 else 0.012);
         function Pixels (Size : Float) return Positive is
           (if Dye = Cord then 1 else Positive (Float'Ceiling (Size / Pitch)));
      begin
         if R.Count = Max_Boxes then
            raise Program_Error with "too many pieces of fishing tackle";
         end if;
         R.Count := R.Count + 1;
         R.Boxes (R.Count) :=
           (On => Joint, Lo => (X - Width * 0.5, Y - Depth * 0.5, Z) * (1.0 / Px),
            Size => Vec3'(Width, Depth, Height) * (1.0 / Px),
            W => Pixels (Width), D => Pixels (Depth), H => Pixels (Height),
            Taper => Taper, Round => Round / Px, others => <>);
         Paints (R.Count) := Dye;
      end Piece;

      procedure Shaft (Dye : Finish; Z, Last, Width : Float; Taper : Float := 0.0) is
      begin
         Piece (Pelvis, Dye, 0.0, 0.0, Z, Width, Width, Last - Z, Taper, Width * 0.33);
      end Shaft;
   begin
      case Kind is
         when Sections =>
            --  Bare cane in two lengths. The wider leather grip and
            --  the line come off with the wooden winder for travel.
            Piece (Pelvis, Whipping, 0.0, 0.0, 0.0, 0.018, 0.014, 0.036);
            Piece (Pelvis, Cane, 0.0, 0.0, 0.036, 0.018, 0.014, 0.670, Round => 0.004);
            Piece (Pelvis, Twine, 0.0, 0.0, 0.706, 0.018, 0.014, 0.139);
            Piece (Pelvis, Cane, 0.0, 0.0, 0.845, 0.016, 0.014, 0.045);
            Piece (Pelvis, Ferrule, 0.0, 0.0, 0.890, 0.018, 0.014, Section_M - 0.890);
            Piece (Chest, Ferrule, 0.0, 0.0, 0.0, 0.014, 0.012, 0.034);
            Piece (Chest, Cane, 0.0, 0.0, 0.034, 0.014, 0.012, 0.590, Round => 0.004);
            Piece (Chest, Whipping, 0.0, 0.0, 0.624, 0.014, 0.012, 0.016);
            Piece (Chest, Cane, 0.0, 0.0, 0.640, 0.013, 0.012, 0.263, Round => 0.004);
            Piece (Chest, Whipping, 0.0, 0.0, 0.903, 0.012, 0.012, Section_M - 0.903);
            Piece (Upper_Arm_L, Whipping, 0.0, 0.0, 0.0, 0.012, 0.012, 0.094);
            Piece (Upper_Arm_L, Cork, 0.0, 0.0, 0.011, 0.039, 0.039, 0.050, 0.24, 0.011);
            Piece (Upper_Arm_L, Red, 0.0, 0.0, 0.061, 0.041, 0.041, 0.023, -0.38, 0.007);
            Piece (Upper_Arm_R, Grip, 0.0, 0.0, 0.0, 0.052, 0.046, 0.090, Round => 0.015);
            Piece (Upper_Arm_R, Twine, 0.0, 0.0, 0.022, 0.056, 0.047, 0.046, Round => 0.015);
            --  Leather pads under the bands on the lower rail
            --  bring this side level with the top of the cap.
            Piece (Hand_L, Grip, 0.19, 0.0, 0.098, 0.025, 0.012, 0.024);
            Piece (Hand_L, Grip, 0.445, 0.0, 0.098, 0.025, 0.012, 0.024);

         when Pole_And_Line =>
            Shaft (Whipping, 0.0, 0.037, 0.040);
            Shaft (Grip, 0.033, 0.254, 0.038);
            Shaft (Ferrule, 0.050, 0.061, 0.040);
            Shaft (Whipping, 0.221, 0.244, 0.040);
            Shaft (Cane, 0.250, 0.922, 0.034, -0.23);
            --  Wound line on a short wooden winder. Its back
            --  rests against the front of the upright.
            Piece (Pelvis, Grip, 0.0, 0.026, 0.468, 0.024, 0.028, 0.116);
            Piece (Pelvis, Twine, 0.0, 0.016, 0.488, 0.037, 0.047, 0.076);
            Shaft (Twine, 0.706, 0.845, 0.037);
            Shaft (Whipping, 0.700, 0.714, 0.039);
            Shaft (Whipping, 0.839, 0.852, 0.039);
            Shaft (Ferrule, 0.911, 0.953, 0.030);
            Shaft (Cane, 0.948, 1.556, 0.024, -0.33);
            Shaft (Whipping, 1.538, 1.559, 0.020);
            Shaft (Cane, 1.554, Rod_M - 0.014, 0.016, -0.30);
            Shaft (Whipping, Rod_M - 0.019, Rod_M, 0.014);
            Piece (Chest, Whipping, 0.0, 0.0, -0.032, 0.012, 0.012, 0.110);
            Piece (Chest, Cork, 0.0, 0.0, -0.018, 0.039, 0.039, 0.050, 0.24, 0.011);
            Piece (Chest, Red, 0.0, 0.0, 0.025, 0.041, 0.041, 0.023, -0.38, 0.007);
            Piece (Chest, Cork, 0.0, 0.0, 0.055, 0.015, 0.015, Cork_Top_M - 0.055);
            for Joint of Line_Bone loop
               Piece (Joint, Cord, 0.0, 0.0, 0.0, 0.006, 0.006, 1.0, Round => 0.0);
            end loop;

         when String_Of_Fish | Lone_Fish =>
            for I in Slot range 1 .. (if Kind = Lone_Fish then 1 else 2) loop
               declare
                  Joint : constant Bone := Fish_Bone (I);
               begin
                  Piece (Cord_Bone (I), Cord, 0.0, 0.0, 0.0, 0.008, 0.008, 1.0, Round => 0.0);
                  Piece (Joint, Brow,  -0.002, 0.0, -0.070, 0.071, 0.043, 0.065, -0.47, 0.006);
                  Piece (Joint, Belly,  0.005, 0.0, -0.015, 0.034, 0.031, 0.018, -0.44);
                  Piece (Joint, Iris,  -0.011, 0.0, -0.040, 0.016, 0.046, 0.016, Round => 0.005);
                  Piece (Joint, Eye,   -0.011, 0.0, -0.038, 0.010, 0.049, 0.010);
                  Piece (Joint, Gill,   0.000, 0.0, -0.072, 0.072, 0.047, 0.011);
                  Piece (Joint, Scales, 0.000, 0.0, -0.191, 0.084, 0.049, 0.125, 0.46, 0.005);
                  Piece (Joint, Fin,   -0.035, 0.0, -0.134, 0.035, 0.013, 0.054, -0.54);
                  Piece (Joint, Fin,    0.012, 0.0, -0.117, 0.024, 0.057, 0.033, 0.52);
                  Piece (Joint, Fin,    0.027, 0.0, -0.168, 0.024, 0.011, 0.032, -0.53);
                  Piece (Joint, Scales, 0.000, 0.0, -0.230, 0.043, 0.027, 0.045, 0.52);
                  Piece (Joint, Fin, 0.0, 0.0, -0.266, 0.064, 0.010, 0.047, -0.61);
                  for Wing in Side loop
                     Piece (Tail_Bone (I, Wing), Fin, 0.0, 0.0, -0.071, 0.032, 0.014, 0.074, -0.44);
                  end loop;
               end;
            end loop;
      end case;

      Pack_Nets (R, R.Count, Fits);
      if not Fits then
         raise Program_Error with "fishing tackle skin is full";
      end if;
      for I in 1 .. R.Count loop
         for F in Face loop
            declare
               X, Y, W, H : Natural;
            begin
               Face_Rect (R.Boxes (I), F, X, Y, W, H);
               for U in 0 .. W - 1 loop
                  for V in 0 .. H - 1 loop
                     Skin (Y + V, X + U) := Paint (Paints (I), F, U, V, W);
                  end loop;
               end loop;
            end;
         end loop;
      end loop;
      return Draw.New_Look (R, Skin);
   end Make;

   function Look (Kind : Model) return Draw.Look_Id is
   begin
      if not Made (Kind) then
         Looks (Kind) := Make (Kind);
         Made (Kind) := True;
      end if;
      return Looks (Kind);
   end Look;

   --  Stretch the Z axis of a metre of line to the measured endpoints.
   function Cord_Frame (A, B : Vec3) return Frame is
      V : constant Vec3 := B - A;
      Z : constant Vec3 := Normalize (V);
      X : constant Vec3 := Normalize (Cross (Z, (if abs Z.X < 0.9 then (1.0, 0.0, 0.0) else Up)));
   begin
      return (X, Cross (Z, X), V, A);
   end Cord_Frame;

   procedure Put_Rod (P : Rod_Pose) is
      F : Frames;
      Axis : constant Vec3 := Normalize (P.Tip - P.Butt);
      Eyelet : constant Vec3 := P.Float_At + P.Float_Up * Cork_Top_M;
      A : Vec3 := P.Tip;
   begin
      F (Pelvis) := (P.Right, Cross (Axis, P.Right), Axis, P.Butt);
      F (Chest) := (P.Right, Cross (P.Float_Up, P.Right), P.Float_Up, P.Float_At);
      for I in Line_Bone'Range loop
         declare
            T : constant Float := Float (I) / Float (Line_Bone'Length);
            B : constant Vec3 := P.Tip + (Eyelet - P.Tip) * T - Up * (4.0 * T * (1.0 - T) * P.Slack);
         begin
            F (Line_Bone (I)) := Cord_Frame (A, B);
            A := B;
         end;
      end loop;
      Draw.Add (Look (Pole_And_Line), F);
   end Put_Rod;

   procedure Put_Packed (Base : Frame) is
      F : Frames;
      function Point (X, Y, Z : Float) return Vec3 is (Base.O + Base.X * X + Base.Y * Y + Base.Z * Z);
   begin
      for I in Slot loop
         declare
            Sign : constant Float := (if I = 1 then -1.0 else 1.0);
            X : constant Float := Sign * 0.585;
         begin
            --  The helper can pick up either end first. Arrange
            --  the two rods head to tail with half-turn symmetry.
            --  One sits on the cap, the other on the leather pads.
            F (Pelvis) := (Base.Y * Sign, Base.Z, Base.X * Sign,
                           Point (-Sign * Section_M * 0.5, Sign * 0.094, 0.129));
            F (Chest) := (Base.Y * (-Sign), Base.Z, Base.X * (-Sign),
                          Point (Sign * Section_M * 0.5, Sign * 0.094, 0.142));
            F (Upper_Arm_L) := (Base.X * (-Sign), Base.Z, Base.Y * Sign, Point (X, -0.047 * Sign, 0.070));
            F (Upper_Arm_R) := (Base.X * (-Sign), Base.Z, Base.Y * Sign, Point (X, -0.045 * Sign, 0.0255));
            F (Hand_L) := (Base.X * Sign, Base.Y * Sign, Base.Z, Point (0.0, -0.093, 0.0));
         end;
         Draw.Add (Look (Sections), F);
      end loop;
   end Put_Packed;

   procedure Put_Stored (Base : Frame; Which : Slot) is
   begin
      Put_Rod (Stored_Pose (Base, Which));
   end Put_Stored;

   procedure Put_Transfer (Base : Frame; Which : Slot; Hand : Vec3; Heading, Taken : Float) is
   begin
      Put_Rod (Transfer_Pose (Base, Which, Hand, Heading, Taken));
   end Put_Transfer;

   procedure Put_Carried (Hand : Vec3; Heading : Float; Raise_By : Float := 0.0) is
   begin
      Put_Rod (Carry_Pose (Hand, Heading, Raise_By));
   end Put_Carried;

   procedure Put_Fishing (Hand, Target : Vec3; Heading, Cast : Float) is
   begin
      Put_Rod (Fishing_Pose (Hand, Target, Heading, Cast));
   end Put_Fishing;

   procedure Put_Landing (Hand, Free_Hand, Target : Vec3; Heading, Phase : Float; Hooked : Boolean;
                          Lake : Line_Count := 0; Right_Handed : Boolean := True) is
      P : Rod_Pose := Fishing_Pose (Hand, Target, Heading, 1.0 - Phase);
      --  Take the cord off the line before clipping the cork back
      --  to the pole. At the handover both ends are in the palm.
      Meet : constant := Catch_In_Palm;
      Pull : constant Float := Ease (Phase / Meet);
      Clip : constant Float := Ease ((Phase - Meet) / (1.0 - Meet));
      --  A lake line hangs 47 cm below the cork. Lift it out of the
      --  water before it swings in, or the tails go through the bank.
      Rise : constant Float := Ease ((Phase - 0.06) / 0.30);
      Inward : constant Float := Ease ((Phase - 0.22) / (Meet - 0.22));
      Way : constant Vec3 := Free_Hand - Target;
      Knot : constant Vec3 :=
        (if Lake > 0 then Target + (Way.X * Inward, Way.Y * Inward, Way.Z * Rise)
         else Target + (Free_Hand - Target) * Pull + Up * (0.62 * Pull * (1.0 - Pull)));
   begin
      P.Float_At := Knot + (P.Float_At - Knot) * Clip;
      P.Float_Up := Normalize (Up * (1.0 - Clip) + P.Float_Up * Clip);
      Put_Rod (P);
      if Hooked then
         declare
            Held : constant Vec3 := (if Phase < Meet then P.Float_At else Free_Hand);
         begin
            if Lake > 0 then
               Put_Lake_Catch (Held, Heading, Right_Handed, Lake);
            else
               Put_Catch (Held, Heading);
            end if;
         end;
      end if;
   end Put_Landing;

   --  One fish of the pair at its knot, its back along -X. Across is to
   --  the right of whoever holds the cord, Z up along it.
   function Hung (Hand, Across, Z : Vec3; Which : Slot) return Frame is
      Y : constant Vec3 := Cross (Z, Across);
      Sign : constant Float := (if Which = 1 then -1.0 else 1.0);
      Scale : constant Float := (if Which = 1 then 1.0 else 0.89);
      X1 : constant Vec3 := (Across * Cos (0.32) + Y * (Sign * Sin (0.32))) * Scale;
   begin
      return (X1, Cross (Z, X1), Z * Scale,
              Hand + (Across * 0.062 + Y * 0.016) * Sign - Z * (if Which = 1 then 0.135 else 0.181));
   end Hung;

   --  A cord from the hand to the lip of one fish, its body and the two
   --  halves of its forked tail.
   procedure Tie (F : in out Frames; I : Slot; Hand : Vec3; Fish : Frame) is
   begin
      F (Cord_Bone (I)) := Cord_Frame (Hand, Fish.O);
      F (Fish_Bone (I)) := Fish;
      for Wing in Side loop
         declare
            H : constant Float := (if Wing = Left then -1.0 else 1.0);
            S : constant Float := H * Sin (0.48);
         begin
            F (Tail_Bone (I, Wing)) :=
              (Fish.X * Cos (0.48) + Fish.Z * S, Fish.Y, Fish.Z * Cos (0.48) - Fish.X * S,
               Fish.O - Fish.Z * Tail_Z + Fish.X * (0.010 * H));
         end;
      end loop;
   end Tie;

   procedure Put_Catch (Hand : Vec3; Heading : Float; Swing : Float := 0.0) is
      F : Frames;
      Across : constant Vec3 := (Sin (Heading), -Cos (Heading), 0.0);
      Forward : constant Vec3 := Cross (Up, Across);
      Z : constant Vec3 := Up * Cos (Swing) - Forward * Sin (Swing);
   begin
      for I in Slot loop
         Tie (F, I, Hand, Hung (Hand, Across, Z, I));
      end loop;
      Draw.Add (Look (String_Of_Fish), F);
   end Put_Catch;

   function On_String (Hand : Vec3; Heading : Float; Which : Slot) return Frame is
      --  28 cm from the knot to the tips of the tail, against the 32 cm
      --  of a stored fish of size 1.
      Long : constant := 0.28;
      Size : constant := Long / 0.32;
      F : constant Frame := Hung (Hand, (Sin (Heading), -Cos (Heading), 0.0), Up, Which);
   begin
      return (F.X * (-Size), F.Y * (-Size), F.Z * Size, F.O - F.Z * (Long / 2.0));
   end On_String;

   --  Five fish from one hand, narrow enough for a door. Three hang in a
   --  row next to the thigh. The other two hang 5 cm lower on the outer
   --  side, in the gaps, so all five heads show from there. The two rows
   --  are 8 mm apart, and the tails in a row 3 mm: a larger size or turn
   --  needs more room.
   type Berth is record
      Along, Aside, Drop : Float;   --  ahead of the palm, away from the body, down to the lip (m)
      Size, Turn : Float;           --  the belly from straight ahead (radians)
   end record;
   Line_Berth : constant array (Line_Place) of Berth :=
     [(0.000, -0.034, 0.118, 0.92, 0.05),
      (0.112, -0.034, 0.132, 0.98, Pi - 0.07),
      (-0.106, -0.034, 0.128, 0.88, 0.06),
      (0.059, 0.034, 0.172, 1.03, -0.04),
      (-0.058, 0.034, 0.178, 0.95, Pi + 0.07)];

   function On_Lake_Line (Hand : Vec3; Heading : Float; Right_Handed : Boolean; Which : Line_Place;
                          Swing : Float := 0.0) return Frame is
      B : Berth renames Line_Berth (Which);
      Sway : constant Float := Float'Min (0.12, Float'Max (-0.12, Swing));
      Across : constant Vec3 := (Sin (Heading), -Cos (Heading), 0.0);
      Aside : constant Vec3 := Across * (if Right_Handed then -1.0 else 1.0);
      Z : constant Vec3 := Up * Cos (Sway) - Cross (Up, Across) * Sin (Sway);
      Ahead : constant Vec3 := Cross (Z, Across);
      X : constant Vec3 := (Ahead * Cos (B.Turn) + Aside * Sin (B.Turn)) * B.Size;
   begin
      return (X, Cross (Z, X), Z * B.Size, Hand + Ahead * B.Along + Aside * B.Aside - Z * B.Drop);
   end On_Lake_Line;

   procedure Put_Lake_Catch (Hand : Vec3; Heading : Float; Right_Handed : Boolean; Count : Line_Count;
                             Swing : Float := 0.0) is
      Figures : constant Natural := (Count + 1) / 2;
   begin
      if Draw.Figure_Count + Figures > Draw.Max_Figures then
         return;
      end if;
      for K in 1 .. Figures loop
         declare
            F : Frames;
            First : constant Line_Place := 2 * K - 1;
            Pair : constant Boolean := First < Count;
         begin
            for I in Slot range 1 .. (if Pair then 2 else 1) loop
               Tie (F, I, Hand, On_Lake_Line (Hand, Heading, Right_Handed, First + I - 1, Swing));
            end loop;
            Draw.Add (Look (if Pair then String_Of_Fish else Lone_Fish), F);
         end;
      end loop;
   end Put_Lake_Catch;

   procedure Reach_Lake_Line (R : Castle.Bodies.Rig; P : in out Pose; Right_Handed : Boolean; Phase : Float := 1.0) is
      Main : constant Side := (if Right_Handed then Right else Left);
      Free : constant Side := (if Right_Handed then Left else Right);
      Ahead : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
      To_Left : constant Vec3 := Cross (Up, Ahead);
      Aside : constant Vec3 := To_Left * (if Right_Handed then 1.0 else -1.0);
      Home : constant Float := Ease ((Phase - 0.64) / 0.36);
      Ground : constant Float := Float'Min (P.Foot (Left).Z, P.Foot (Right).Z) - R.Ankle;
      --  How far the hips are down. A foot left behind in a sharp turn can
      --  pull them almost to the ground, and the shoulder below this hand.
      --  With the line they go no lower than in the longest stride.
      Dip : constant Float := Float'Max (0.0, Ground + R.Hip - P.Pelvis.Z);
      Rise : constant Float := Float'Max (0.0, Dip - 0.17) * Home;
      --  A short worker bends the arm to keep the tails off the ground.
      Height : constant Float := Float'Max (P.Pelvis.Z + Rise - 0.04, Ground + 0.68);
      --  Just behind the hip, clear of the post of a hut's rod rest as
      --  the rod goes back.
      Fore : constant Float := 0.12 * P.Swing (Free) - 0.04;
      Usual : constant := 0.305;
      Beside : Float := Usual;
      F : Frames;
      function Mix (A, B : Vec3; U : Float) return Vec3 is (A + (B - A) * U);

      --  Slide a foot in along the ground to where its leg can reach.
      procedure Draw_In (S : Side) is
         Hip : constant Vec3 := P.Pelvis + To_Left * (if S = Left then R.Hip_Half else -R.Hip_Half);
         Off : constant Vec3 := P.Foot (S) - Hip;
         Flat : constant Float := Sqrt (Off.X ** 2 + Off.Y ** 2);
         Far : constant Float := Sqrt (Float'Max (0.0, (R.Thigh + R.Shin) ** 2 - Off.Z ** 2));
      begin
         if Flat > Far then
            P.Foot (S) := Hip + (Off.X * Far / Flat, Off.Y * Far / Flat, Off.Z);
         end if;
      end Draw_In;

      --  Hold the line outside a box of the body wherever that has come
      --  among the fish: above the tails, and as far ahead and behind as
      --  they swing. It is taken as 3 by 3 by 13 points.
      procedure Pass (B : Box) is
         Room : constant := 0.08;       --  half the bunch, and 16 mm to spare
         On : Frame renames F (B.On);
         Middle : constant Float := Dot (Place (On, B.Lo + B.Size * 0.5) - P.Pelvis, Aside);
         Half : constant Float := 0.5 * Px * (abs Dot (On.X, Aside) * B.Size.X + abs Dot (On.Y, Aside) * B.Size.Y
                                              + abs Dot (On.Z, Aside) * B.Size.Z);
      begin
         if Middle + Half + Room <= Beside then
            return;
         end if;
         for I in 0 .. 116 loop
            declare
               Q : constant Vec3 := Place (On, B.Lo + (B.Size.X * Float (I mod 3) / 2.0,
                                                       B.Size.Y * Float (I / 3 mod 3) / 2.0,
                                                       B.Size.Z * Float (I / 9) / 12.0));
               Past : constant Float := Dot (Q - P.Pelvis, Aside) + Room - Usual;
            begin
               if Past > 0.0 then
                  Beside := Float'Max
                    (Beside, Usual + Past * Ease ((Q.Z - Height + 0.54) / 0.06)
                     * Ease ((0.31 - abs (Dot (Q - P.Pelvis, Ahead) - Fore)) / 0.10));
               end if;
            end;
         end loop;
      end Pass;
   begin
      --  Level hips, or a long skirt would roll into the fish. Castle.Serfs
      --  tilts them by -1.4 radians for each metre it sways them to the
      --  right. Take that back too: at a hut's rod rest it would bring the
      --  fish within 6 mm of the wall.
      P.Pelvis := P.Pelvis - To_Left * (P.Tilt / 1.4 * Home) + Up * Rise;
      P.Tilt := P.Tilt * (1.0 - Home);
      P.Hand (Main).Z := P.Hand (Main).Z + Rise;
      Draw_In (Left);
      Draw_In (Right);
      Solve (R, P, F);
      for K in 1 .. R.Count loop
         if R.Boxes (K).On in Pelvis | Thigh_L .. Foot_R then
            Pass (R.Boxes (K));
         end if;
      end loop;
      declare
         Hip : constant Vec3 := P.Pelvis + Aside * Beside;
         Carry : constant Vec3 := (Hip.X, Hip.Y, Height) + Ahead * Fore;
         --  Out past the hip, with the forearm level. The fish come in
         --  under it and never pass in front of the body.
         Take : constant Vec3 := Hip + Ahead * 0.36
           + Up * (R.Joint (Chest).Z + R.Joint (Upper_Arm_L).Z - R.Upper_Arm);
      begin
         P.Hand (Free) := Mix (P.Hand (Free), Take, Ease ((Phase - 0.06) / 0.36));
         P.Hand (Free) := Mix (P.Hand (Free), Carry, Home);
      end;
      P.Reach (Free) := True;
      P.At_Palm := True;
      P.Grip (Free) := 0.0;
      --  The elbow hangs while the hand is out for the line. Then it goes
      --  back, high enough to keep the forearm off the fish. Out to the
      --  side it would go into the wall by a hut's rod rest, so it does
      --  that only to pass the head as the hips go down.
      P.Pole_At (Free) :=
        Mix (Aside * 0.7 - Up - Ahead * 0.55, Up * 0.5 - Ahead + Aside * (2.5 * (Dip - Rise) - 0.1), Home);
   end Reach_Lake_Line;
end Castle.Fishing_Tackle;
