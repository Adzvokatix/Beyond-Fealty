with Interfaces;    use Interfaces;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Bodies; use Castle.Bodies;
with Castle.Dims;
with Castle.Fields; use Castle.Fields;
with Castle.Figures;
with Castle.Flora;
with Castle.Hash;   use Castle.Hash;
with Castle.Noise;  use Castle.Noise;
with Castle.Poses;  use Castle.Poses;

--  The map is laid out in squares, and a wooded square may have one bird.
--  Its round keeps inside the square and above the highest ground there, so
--  no two birds meet and none flies into a hill.  A square's land is read
--  once (Home_In); the flight after that (Fly) is a few sines of the clock
--  and asks nothing of the land.
package body Castle.Birds is

   Square_M : constant := 128;    --  a square's side (metres)
   Step_M   : constant := 16;     --  its land is read at points this far apart
   Wooded   : constant := 0.4;    --  it is woodland with this much forest, taken all over it,
   Share    : constant := 0.6;    --  and this share of the wooded squares have a bird
   Crowns_M : constant := 17.0;   --  no tree is taller (Castle.Flora: the tallest trunk and Tree_Reach over it)
   Clear_M  : constant := 10.0;   --  a bird's height over that, at the least and before it heaves,
   Lift_M   : constant := 10.0;   --  and as much as this higher
   Heave_M  : constant := 2.5;    --  how far it rises and sinks as it goes
   Gravity  : constant := 9.81;

   Fade_M   : constant := 60.0;   --  a bird is at its full size this far in from the edge of the survey,
   Speck    : constant := 0.02;   --  one smaller than this is left out
   Spare    : constant := 200;    --  figures of a frame that are never the birds' to take

   Two_Pi : constant := 2.0 * Ada.Numerics.Pi;

   subtype Square is Integer range 0 .. Castle.Dims.Size_M / Square_M - 1;   --  along either side of the map

   function Middle_M (K : Square) return Float is (Float (K * Square_M + Square_M / 2));

   type Home is record
      Known : Boolean := False;   --  the square has been looked over
      Lived : Boolean := False;   --  and has a bird,
      Level : Float   := 0.0;     --  flying about this high (metres)
   end record;
   type Homes is array (Square, Square) of Home;

   ---------------------------------------------------- what is a bird's own

   --  A bird goes round a Tight circle, whose middle goes slowly round a
   --  Wide one, and it heaves a little on the way.  It beats its wings for
   --  half of each bout and glides for the other half.
   type Trait is (Settled, Lift, Sense, Wide, Tight, Heave, Bout, Beat);
   subtype Motion is Trait range Wide .. Beat;
   subtype Circle is Motion range Wide .. Tight;

   type Span is record
      Least, Most : Float;
   end record;
   Period_S : constant array (Motion) of Span :=
     [Wide => (70.0, 120.0), Tight => (19.0, 26.0), Heave => (28.0, 45.0), Bout => (7.0, 12.0), Beat => (0.30, 0.38)];
   Radius_M : constant array (Circle) of Span :=
     [Wide => (14.0, 26.0), Tight => (24.0, 34.0)];   --  the two together less than half a square

   function Key_Of (W : Castle.Maps.World; I, J : Square) return U64 is
     (Hash_2 (Derive (W.Seed, 16#B12D#), I, J));

   function Own (Key : U64; T : Trait; Draw : Natural := 0) return Float is
     (Unit_2 (Key, Trait'Pos (T), Draw));
   --  0 .. 1.  Of a motion, draw 0 is its period, 1 where it starts and 2
   --  its radius.

   type Swing is record
      Angle : Float;   --  how far through its turn (rad, 0 .. 2 pi)
      Rate  : Float;   --  rad a second
   end record;

   function Swing_Of (Key : U64; M : Motion; Seconds : Long_Float) return Swing is
      Period : constant Float := Lerp (Period_S (M).Least, Period_S (M).Most, Own (Key, M, 0));
      Turns  : constant Long_Float := Seconds / Long_Float (Period) + Long_Float (Own (Key, M, 1));
   begin
      --  The whole turns are taken off in Long_Float, so a clock that has
      --  run for years, or stands before nought, moves a bird as smoothly.
      return (Angle => Two_Pi * Float (Turns - Long_Float'Floor (Turns)), Rate => Two_Pi / Period);
   end Swing_Of;

   ------------------------------------------------------------- the flight

   function Fly (Key : U64; Middle : Vec3; Seconds : Long_Float) return Bird is
      Turning : constant Float := (if Own (Key, Sense) < 0.5 then 1.0 else -1.0);   --  to its left, or its right
      Stroke  : constant Float := Swing_Of (Key, Beat, Seconds).Angle;
      Effort  : constant Float := Smoothstep (-0.25, 0.25, Sin (Swing_Of (Key, Bout, Seconds).Angle));
      --  0 gliding, 1 beating its wings
      Where   : Vec3 := Middle;
      Way     : Vec3;   --  its velocity (m/s),
      Pull    : Vec3;   --  and how that is changing (m/s each second)

      procedure Go_Round (C : Circle) is
         S    : constant Swing := Swing_Of (Key, C, Seconds);
         R    : constant Float := Lerp (Radius_M (C).Least, Radius_M (C).Most, Own (Key, C, 2));
         Rate : constant Float := Turning * S.Rate;
         Arm  : constant Vec3  := (R * Cos (S.Angle), Turning * R * Sin (S.Angle), 0.0);
      begin
         Where := Where + Arm;
         Way   := Way + Vec3'(-Rate * Arm.Y, Rate * Arm.X, 0.0);
         Pull  := Pull - Arm * (Rate * Rate);
      end Go_Round;
   begin
      Go_Round (Wide);
      Go_Round (Tight);
      Where.Z := Where.Z + Heave_M * Sin (Swing_Of (Key, Heave, Seconds).Angle);
      return
        (Where   => Where,
         Heading => Heading_Of (Way, 0.0),
         --  the lean that carries it round at that speed (the tight circle
         --  is always the faster, so it is never at a stand)
         Bank    => Clamp (Arctan (Way.Y * Pull.X - Way.X * Pull.Y, Gravity * Sqrt (Dot (Way, Way))),
                           -Max_Bank, Max_Bank),
         Wing    => (1.0 - Effort) * 0.12 + Effort * (0.10 + 0.60 * Sin (Stroke)),
         Tip     => Effort * 0.50 * Sin (Stroke - 1.1) - (1.0 - Effort) * 0.10,
         Size    => 1.0);
   end Fly;

   -------------------------------------------------------------- the woods

   function Home_In (W : Castle.Maps.World; I, J : Square) return Home is
      Points  : constant := Square_M / Step_M;   --  along each side
      Key     : constant U64 := Key_Of (W, I, J);
      Highest : Float := 0.0;
      Forest  : Float := 0.0;
   begin
      if Own (Key, Settled) >= Share then
         return (Known => True, others => <>);
      end if;
      for A in 0 .. Points - 1 loop
         for B in 0 .. Points - 1 loop
            declare
               Xm : constant Float := Float (I * Square_M + A * Step_M + Step_M / 2);
               Ym : constant Float := Float (J * Square_M + B * Step_M + Step_M / 2);
            begin
               Forest  := Forest + Castle.Flora.Forest_Density (W, Xm, Ym);
            end;
         end loop;
      end loop;
      if Forest < Wooded * Float (Points * Points) then
         return (Known => True, others => <>);
      end if;
      --  Survey each metre only on occupied land. A tall narrow crest
      --  between the 16 m forest samples must count too. A round stays
      --  at least 4 m inside the boundary. Allow for overhanging crowns.
      for Y in Clamp_Cell (J * Square_M - 2) .. Clamp_Cell ((J + 1) * Square_M + 1) loop
         for X in Clamp_Cell (I * Square_M - 2) .. Clamp_Cell ((I + 1) * Square_M + 1) loop
            declare
               K : constant Cell_Range := Idx (X, Y);
            begin
               Highest := Float'Max (Highest, Float'Max (W.Height (K), W.Water (K)));
            end;
         end loop;
      end loop;
      return (Known => True, Lived => True,
              Level => Highest + Crowns_M + Clear_M + Lift_M * Own (Key, Lift));
   end Home_In;

   --  The birds about Eye, drawn at Scale of their size.  Woods: what is
   --  known of the squares of W, added to as more come within reach.
   procedure Look_About
     (W       : Castle.Maps.World;
      Eye     : Vec3;
      Seconds : Long_Float;
      Scale   : Float;
      Woods   : in out Homes;
      Birds   : out Bird_List)
   is
      type Neighbour is record
         Far  : Float  := Reach_M;   --  from the eye to the middle of its square, across the ground
         I, J : Square := 0;
      end record;
      --  The nearest, in order, and one more: the first to be left out.  An
      --  empty place is as far off as the reach.  So the last one's distance
      --  is the edge of the survey either way, and a bird that is about to
      --  give up its place to another has dwindled to nothing by then.
      Near : array (1 .. Max_Birds + 1) of Neighbour;
   begin
      Birds := (others => <>);
      if Scale < Speck or else W.Height = null or else W.Water = null then
         return;
      end if;
      for I in Square loop
         for J in Square loop
            declare
               Far : constant Float := Sqrt ((Middle_M (I) - Eye.X) ** 2 + (Middle_M (J) - Eye.Y) ** 2);
               K   : Positive := Near'Last;
            begin
               if Far < Near (K).Far then
                  if not Woods (I, J).Known then
                     Woods (I, J) := Home_In (W, I, J);
                  end if;
                  if Woods (I, J).Lived then
                     while K > 1 and then Far < Near (K - 1).Far loop
                        Near (K) := Near (K - 1);
                        K := K - 1;
                     end loop;
                     Near (K) := (Far, I, J);
                  end if;
               end if;
            end;
         end loop;
      end loop;
      for K in 1 .. Max_Birds loop
         declare
            H    : Neighbour renames Near (K);
            Size : constant Float := Scale * Smoothstep (0.0, Fade_M, Near (Near'Last).Far - H.Far);
         begin
            exit when Size < Speck;   --  and those after it are smaller still
            Birds.Items (K) :=
              Fly (Key_Of (W, H.I, H.J), (Middle_M (H.I), Middle_M (H.J), Woods (H.I, H.J).Level), Seconds);
            Birds.Items (K).Size := Size;
            Birds.Count := K;
         end;
      end loop;
   end Look_About;

   function Daylight (Sun_Height : Float) return Float is
     (Smoothstep (0.0, Full_Light, Sun_Height));

   ------------------------------------------------------------ the picture

   Half_Wing : constant := 6.0;   --  from the shoulder to the bend, and from there to the tip (body pixels)

   Look_Made : Boolean := False;
   Look      : Castle.Figures.Look_Id := 1;

   --  A brown bird with darker wing ends and a pale underside, 1.3 m across
   --  the wings.  It throws no shadow: the shadow maps have enough to do.
   function New_Bird_Look return Castle.Figures.Look_Id is
      function RGBA (R, G, B : Unsigned_32) return Unsigned_32 is
        (R or Shift_Left (G, 8) or Shift_Left (B, 16) or 16#FF00_0000#);

      Brown : constant Unsigned_32 := RGBA (104, 73, 49);
      Rust  : constant Unsigned_32 := RGBA (148, 95, 53);
      Buff  : constant Unsigned_32 := RGBA (202, 177, 130);
      Eye   : constant Unsigned_32 := RGBA (30, 26, 24);
      Dark  : constant Unsigned_32 := RGBA (54, 45, 38);
      Pale  : constant Unsigned_32 := RGBA (170, 152, 124);
      Bill  : constant Unsigned_32 := RGBA (190, 156, 66);

      R     : Rig;
      Skin  : Skin_Pixels := [others => [others => 0]];
      Above, Below : array (1 .. Max_Boxes) of Unsigned_32 := [others => 0];   --  each box's colours
      Fits  : Boolean;

      procedure Put (On : Bone; Lo, Size : Vec3; Top, Under : Unsigned_32) is
         function Texels (S : Float) return Natural is (Integer'Max (1, Integer (S)));
      begin
         R.Count := R.Count + 1;
         R.Boxes (R.Count) :=
           (On => On, Lo => Lo, Size => Size,
            W => Texels (Size.X), D => Texels (Size.Y), H => Texels (Size.Z), others => <>);
         Above (R.Count) := Top;
         Below (R.Count) := Under;
      end Put;

      --  The primaries separate at the tip. Keep the outer joint
      --  covered throughout the upstroke. Mirror at the shoulder.
      procedure Wing (Inner, Outer : Bone; Right : Boolean) is
         procedure Feather (On : Bone; X, Y, Z, Span, Width, Thick : Float; Top, Under : Unsigned_32) is
         begin
            Put (On, ((if Right then X else -X - Span), Y, Z), (Span, Width, Thick), Top, Under);
         end Feather;
      begin
         Feather (Inner, 0.0, -2.1, -0.30, Half_Wing, 4.0, 0.60, Brown, Pale);
         Feather (Inner, 0.6, -2.9, -0.22, 4.5, 0.9, 0.40, Dark, Brown);
         Feather (Inner, 0.7, 0.3, 0.26, 4.2, 1.1, 0.17, Rust, Rust);
         Feather (Outer, -0.2, -1.9, -0.25, 3.6, 3.6, 0.5, Brown, Buff);
         Feather (Outer, 2.3, -1.6, 0.22, 1.0, 3.0, 0.12, Buff, Pale);
         Feather (Outer, 3.2, 0.6, -0.17, 2.3, 0.8, 0.34, Dark, Brown);
         Feather (Outer, 3.2, -0.5, -0.20, 2.8, 0.9, 0.38, Dark, Brown);
         Feather (Outer, 3.2, -1.6, -0.19, 2.2, 0.9, 0.31, Dark, Brown);
         Feather (Outer, 2.3, -2.4, -0.13, 2.0, 0.8, 0.27, Dark, Brown);
      end Wing;
   begin
      Put (Pelvis, (-1.2, -3.8, -1.2), (2.4, 6.6, 2.4), Brown, Pale);
      Put (Pelvis, (-0.9, 2.6, -0.4), (1.8, 2.2, 1.8), Buff, Pale);
      Put (Pelvis, (-0.95, 3.9, 0.5), (1.9, 0.38, 0.38), Eye, Eye);
      Put (Pelvis, (-0.3, 4.7, 0.0), (0.6, 1.0, 0.6), Bill, Bill);
      Put (Pelvis, (-1.0, -5.9, -0.2), (2.0, 2.4, 0.5), Rust, Pale);
      Put (Pelvis, (-1.65, -7.1, -0.15), (3.3, 1.3, 0.4), Brown, Pale);
      Put (Pelvis, (-1.65, -7.8, -0.12), (3.3, 0.8, 0.3), Dark, Brown);
      Wing (Upper_Arm_R, Forearm_R, True);
      Wing (Upper_Arm_L, Forearm_L, False);
      Pack_Nets (R, R.Count, Fits);
      if not Fits then
         raise Program_Error with "a bird does not fit its skin";
      end if;
      for K in 1 .. R.Count loop
         for F in Face loop
            declare
               U0, V0, Wf, Hf : Natural;
            begin
               Face_Rect (R.Boxes (K), F, U0, V0, Wf, Hf);
               for V in V0 .. V0 + Hf - 1 loop
                  for U in U0 .. U0 + Wf - 1 loop
                     Skin (V, U) := (if F = Neg_Z then Below (K) else Above (K));
                  end loop;
               end loop;
            end;
         end loop;
      end loop;
      return Castle.Figures.New_Look (R, Skin, Casts => False);
   end New_Bird_Look;

   function Rolled (F : Frame; Angle : Float; O : Vec3) return Frame is
     (X => F.X * Cos (Angle) - F.Z * Sin (Angle),
      Y => F.Y,
      Z => F.Z * Cos (Angle) + F.X * Sin (Angle),
      O => O);
   --  F at O, rolled about the way it faces: its right side down.

   function Posed (B : Bird) return Frames is
      East  : constant Float := B.Size * Cos (B.Heading);   --  (its size is in the length of the axes)
      North : constant Float := B.Size * Sin (B.Heading);
      Level : constant Frame :=
        (X => (North, -East, 0.0), Y => (East, North, 0.0), Z => (0.0, 0.0, B.Size), O => B.Where);
      Trunk : constant Frame := Rolled (Level, B.Bank, B.Where);
      F     : Frames := [others => Trunk];
   begin
      F (Upper_Arm_R) := Rolled (Trunk, -B.Wing, Place (Trunk, (1.0, 0.5, 0.6)));
      F (Upper_Arm_L) := Rolled (Trunk, B.Wing, Place (Trunk, (-1.0, 0.5, 0.6)));
      F (Forearm_R) := Rolled (F (Upper_Arm_R), -B.Tip, Place (F (Upper_Arm_R), (Half_Wing, 0.0, 0.0)));
      F (Forearm_L) := Rolled (F (Upper_Arm_L), B.Tip, Place (F (Upper_Arm_L), (-Half_Wing, 0.0, 0.0)));
      return F;
   end Posed;

   ------------------------------------------------------------- for others

   function Survey (W : Castle.Maps.World; Eye : Vec3; Seconds : Long_Float; Sun_Height : Float) return Bird_List is
      Woods : Homes;   --  nothing known yet
      Birds : Bird_List;
   begin
      Look_About (W, Eye, Seconds, Daylight (Sun_Height), Woods, Birds);
      return Birds;
   end Survey;

   Kept      : Homes;          --  what Submit knows
   Kept_Seed : U64 := 0;       --  of this world
   Kept_Land : Field_Access;
   Drawn     : Natural := 0;

   procedure Submit (W : Castle.Maps.World; Eye : Vec3; Seconds : Long_Float; Sun_Height : Float) is
      Free  : constant Integer := Castle.Figures.Max_Figures - Castle.Figures.Figure_Count;
      Room  : constant Float := Smoothstep (Float (Spare), Float (2 * Spare), Float (Free));
      --  1 with figures to spare, 0 when the rest are for everyone else
      Birds : Bird_List;
   begin
      Drawn := 0;
      if W.Seed /= Kept_Seed or else W.Height /= Kept_Land then
         Kept := [others => [others => <>]];
         Kept_Seed := W.Seed;
         Kept_Land := W.Height;
      end if;
      Look_About (W, Eye, Seconds, Daylight (Sun_Height) * Room, Kept, Birds);
      if Birds.Count = 0 then
         return;
      end if;
      if not Look_Made then
         if Castle.Figures.Looks_Used = Castle.Figures.Max_Looks then
            return;   --  no skin to be had: the woods do without
         end if;
         Look := New_Bird_Look;
         Look_Made := True;
      end if;
      for K in 1 .. Birds.Count loop
         Castle.Figures.Add (Look, Posed (Birds.Items (K)));
      end loop;
      Drawn := Birds.Count;
   end Submit;

   function Count return Natural is (Drawn);

end Castle.Birds;
