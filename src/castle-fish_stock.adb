with Interfaces;    use Interfaces;
with Ada.Numerics;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Bodies; use Castle.Bodies;
with Castle.Colors; use Castle.Colors;
with Castle.Figures;
with Castle.Hash;
with Castle.Poses;  use Castle.Poses;

package body Castle.Fish_Stock is

   ----------------------------------------------------------- how they lie

   Lower    : constant := 8;       --  this many lie on the boards, the rest on top of them
   Layer_M  : constant := 0.05;    --  the largest fish is no thicker than this, lying down
   Middle_M : constant := 0.019;   --  the middle of a fish of Size 1 over what it lies on

   --  A fish tapers to its tail.  Lying on its flank it has its nose lifted
   --  a little (4.5 degrees: the sine and the cosine), its tail on the boards.
   Lift  : constant := 0.078;
   Level : constant := 0.997;

   Degree : constant := Ada.Numerics.Pi / 180.0;
   Up     : constant Vec3 := (0.0, 0.0, 1.0);

   type Berth is record
      Along, Across : Float;     --  its middle from the middle of the place (metres, Along the way of Turn)
      Nose          : Float;     --  the way its head points (degrees from Turn)
      Size          : Float;     --  against a fish of 32 cm
      Over          : Boolean;   --  lying on its other flank
   end record;

   --  They come home in pairs, and each pair fills two places across from
   --  each other.  A fish on the boards has a strip 15 cm wide to itself, and
   --  keeps inside it (its fins and all) within 5 degrees of its row.  One on
   --  top lies over the gap between two of those, both of lower numbers.
   Berths : constant array (1 .. Max_Fish) of Berth :=
     [(-0.19, -0.075,   4.0, 1.00, False),
      (0.19,   0.075, 183.0, 1.04, False),
      (0.19,  -0.075,  -3.0, 0.97, True),
      (-0.19,  0.075, 176.0, 1.02, True),
      (-0.19, -0.225, 184.0, 0.95, False),
      (0.19,   0.225,   2.0, 1.01, True),
      (0.19,  -0.225, 177.0, 1.06, True),
      (-0.19,  0.225,  -4.0, 0.98, False),
      (-0.19, -0.150,  13.0, 1.03, True),
      (0.19,   0.150,  16.0, 0.96, False),
      (0.19,  -0.150, 168.0, 1.00, False),
      (-0.19,  0.150, 191.0, 0.94, True)];

   --  The middle of a fish in berth B, lying Height over Centre's surface.
   function Middle (Centre : Vec3; Turn : Float; B : Berth; Height : Float) return Vec3 is
      C : constant Float := Cos (Turn);
      S : constant Float := Sin (Turn);
   begin
      return Centre + Vec3'(C * B.Along - S * B.Across,
                            S * B.Along + C * B.Across,
                            Height + Middle_M * B.Size);
   end Middle;

   function Height_Of (Number : Positive) return Float is (if Number > Lower then Layer_M else 0.0);

   function Position (Centre : Vec3; Turn : Float; Number : Positive) return Vec3 is
      K : constant Positive := Integer'Min (Number, Max_Fish);
   begin
      return Middle (Centre, Turn, Berths (K), Height_Of (K));
   end Position;

   --  The frame of a fish in berth B, lying Height over Centre's surface:
   --  its nose along Z, its back along X and a flank up or down along Y, all
   --  as long as its size asks.
   function Lying (Centre : Vec3; Turn : Float; B : Berth; Height : Float) return Frame is
      Way   : constant Float := Turn + B.Nose * Degree;
      Ahead : constant Vec3 := (Cos (Way), Sin (Way), 0.0);
      Flank : constant Float := (if B.Over then -B.Size else B.Size);
   begin
      return (X => Vec3'(-Ahead.Y, Ahead.X, 0.0) * Flank,
              Y => (Up * Level - Ahead * Lift) * Flank,
              Z => (Ahead * Level + Up * Lift) * B.Size,
              O => Middle (Centre, Turn, B, Height));
   end Lying;

   --------------------------------------------------------------- on a cart

   Boards_M : constant := 0.775;   --  a cart's boards over the ground it stands on, as Castle.Props draws them

   --  Where Castle.Props.Arrange stacks no other goods, from the middle of
   --  the bed: Along toward the shafts, Across to the left (metres).  A fish
   --  has a strip 15 cm wide to itself here too.  They go down in pairs, and
   --  once every place has one the next lie on top of them.
   type Spot is record
      Along, Across : Float;
   end record;
   type Spots is array (Positive range <>) of Spot;

   --  Across the cart at the two ends of its bed.  The first six are in
   --  front, where a crock is not in their way either.
   At_Ends : constant Spots :=
     [(0.9025, -0.19), (0.9025, 0.19), (0.7525, -0.19), (0.7525, 0.19), (0.6025, -0.19), (0.6025, 0.19),
      (-0.9025, -0.19), (-0.9025, 0.19), (-0.7525, -0.19), (-0.7525, 0.19), (-0.6025, -0.19), (-0.6025, 0.19)];
   In_Front : constant := 6;

   --  With the front full, across it behind the goods and before them, and
   --  with a crock there as well, lengthwise on either side of that.
   In_Gaps  : constant Spots := [(-0.9225, -0.19), (-0.9225, 0.19), (0.2425, -0.19), (0.2425, 0.19)];
   By_Crock : constant Spots := [(-0.4725, -0.2725), (-0.4725, 0.2725), (-0.4725, -0.4225), (-0.4725, 0.4225)];

   ----------------------------------------------------------------- a fish

   --  Two halves that meet at the shoulder, each narrowing away from it; a
   --  thin plate through them that stands out as the fins on its back and
   --  under its belly; and the tail.  In body pixels, 6.4 from the nose to
   --  the tips of the tail, and painted about two texels to a pixel.
   type Part is (Fore, Hind, Fins, Tail);
   Shape : constant array (Part) of Box :=
     [Fore => (Lo => (-0.9, -0.5, 0.9), Size => (1.8, 1.0, 2.3), W => 4, D => 2, H => 6,
               Round => 0.4, Taper => -0.55, others => <>),
      Hind => (Lo => (-0.9, -0.5, -2.2), Size => (1.8, 1.0, 3.7), W => 4, D => 2, H => 8,
               Round => 0.4, Taper => 0.62, others => <>),
      Fins => (Lo => (-1.15, -0.12, -1.3), Size => (2.45, 0.24, 2.2), W => 5, D => 1, H => 4,
               Taper => 0.55, others => <>),
      Tail => (Lo => (-1.0, -0.12, -3.2), Size => (2.0, 0.24, 1.3), W => 4, D => 1, H => 3,
               Taper => -0.7, Cutout => True, others => <>)];

   Boxes_Each : constant Positive := Part'Pos (Part'Last) + 1;
   Per_Figure : constant Positive := Integer'Min (Castle.Figures.Bones_Each, Max_Boxes / Boxes_Each);
   --  fish to one of the frame's figures, as Castle.Figures.Add_Rigid shares them out

   function Texel (H : Hex_Code; Gain : Float) return Unsigned_32 is
      C : constant Castle.Colors.RGB := Of_Hex (H);
      function Lit (V : Unsigned_8) return Unsigned_32 is (Unsigned_32 (Float'Min (255.0, Float (V) * Gain)));
   begin
      return Lit (C.R) or Shift_Left (Lit (C.G), 8) or Shift_Left (Lit (C.B), 16) or 16#FF00_0000#;
   end Texel;

   --  One texel of a part: Down columns from the fish's back, Behind rows
   --  from the end toward its nose.
   function Paint (P : Part; F : Face; Down, Behind : Natural; Gain : Float) return Unsigned_32 is
      On_Flank : constant Boolean := F in Pos_Y | Neg_Y;
      Ray      : constant Natural := (if P = Fins then Behind else Down);
   begin
      if P = Tail and then Down in 1 .. 2
        and then (F = Neg_Z or else (On_Flank and then Behind = Shape (Tail).H - 1))
      then
         return 0;                                    --  the fork of the tail
      elsif P in Fins | Tail then
         return Texel ((if Ray mod 2 = 0 then Fog_Gray else Stone_Gray), 1.15 * Gain);
      elsif F = Pos_X or else (On_Flank and then Down = 0) then
         return Texel (Mist_Iron, Gain);              --  a dark back
      elsif F = Neg_X or else (On_Flank and then Down = 3) then
         return Texel (Salt_Pale, 1.2 * Gain);        --  a pale belly
      elsif P = Fore and then On_Flank and then Behind <= 3 then
         return (if Behind = 3 then Texel (Fog_Blue, Gain)                      --  the edge of its gill
                 elsif Behind = 1 and then Down = 1 then Texel (Charcoal, 0.4)   --  its eye
                 else Texel (Salt_Pale, 0.9 * Gain));                           --  its cheek
      else
         return (if Down = 1 then Texel (Silvered_Steel, 1.25 * Gain) else Texel (Salt_Pale, Gain));
      end if;
   end Paint;

   Look_Made : Boolean := False;
   Look      : Castle.Figures.Look_Id := 1;

   function New_Fish return Castle.Figures.Look_Id is
      R    : Rig;
      Skin : Skin_Pixels := [others => [others => 0]];
      Fits : Boolean;
   begin
      for P in Part loop
         R.Boxes (Part'Pos (P) + 1) := Shape (P);
      end loop;
      R.Count := Boxes_Each;
      Pack_Nets (R, Boxes_Each, Fits);
      if not Fits then
         raise Program_Error with "a fish does not fit its skin";
      end if;
      for P in Part loop
         for F in Face loop
            declare
               U0, V0, Wf, Hf : Natural;
            begin
               Face_Rect (R.Boxes (Part'Pos (P) + 1), F, U0, V0, Wf, Hf);
               for V in 0 .. Hf - 1 loop
                  for U in 0 .. Wf - 1 loop
                     --  (the columns of a face start at its back, but on the -Y flank at its belly)
                     Skin (V0 + V, U0 + U) :=
                       Paint (P, F, (if F = Neg_Y then Wf - 1 - U else U), V,
                              0.94 + 0.12 * Castle.Hash.Unit_2 (113, U0 + U, V0 + V));
                  end loop;
               end loop;
            end;
         end loop;
      end loop;
      return Castle.Figures.New_Look (R, Skin);
   end New_Fish;

   procedure Submit (Stack : Castle.Figures.Placements) is
      N : constant Natural := Stack'Length;
   begin
      if N = 0
        or else Castle.Figures.Figure_Count + (N + Per_Figure - 1) / Per_Figure > Castle.Figures.Max_Figures
      then
         return;
      end if;
      if not Look_Made then
         if Castle.Figures.Looks_Used = Castle.Figures.Max_Looks then
            return;
         end if;
         Look := New_Fish;
         Look_Made := True;
      end if;
      Castle.Figures.Add_Rigid (Look, Stack);
   end Submit;

   --------------------------------------------------- in the hands and out of them

   Handful : constant := 2;      --  no more than this at a time (Castle.Colony.Carry_Limit)

   --  Fish K of N across the palms, the first the further from the body.
   function In_Palms (Palms : Frame; K, N : Positive) return Frame is
      Side  : constant Float := (if K = 1 then 1.0 else -1.0);
      Shift : constant Float := (if N = 1 then 0.0 else 0.067 * Side);
   begin
      return (X => Palms.Y * Side, Y => Palms.Z, Z => Palms.X * Side,
              O => Palms.O + Palms.Y * Shift + Palms.Z * 0.025);
   end In_Palms;

   procedure Carry (Palms : Frame; Count : Natural) is
      Stack : Castle.Figures.Placements (1 .. Natural'Min (Count, Handful));
   begin
      for K in Stack'Range loop
         Stack (K) := In_Palms (Palms, K, Stack'Length);
      end loop;
      Submit (Stack);
   end Carry;

   Pi : constant := Ada.Numerics.Pi;

   function Ease (T : Float) return Float is
      X : constant Float := Float'Min (1.0, Float'Max (0.0, T));
   begin
      return X * X * (3.0 - 2.0 * X);
   end Ease;

   function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));

   --  A fish at O with its nose Way round from +X and Nose_Up over the level
   --  (radians), turned Roll about its own length: Lying's frame with a Roll
   --  of nothing, or of half a turn for one on its other flank.
   function Posed (O : Vec3; Way, Nose_Up, Roll, Size : Float) return Frame is
      Ahead : constant Vec3 := (Cos (Way), Sin (Way), 0.0);
      Left  : constant Vec3 := (-Ahead.Y, Ahead.X, 0.0);
      Flank : constant Vec3 := Up * Cos (Nose_Up) - Ahead * Sin (Nose_Up);
   begin
      return (X => (Left * Cos (Roll) + Flank * Sin (Roll)) * Size,
              Y => (Flank * Cos (Roll) - Left * Sin (Roll)) * Size,
              Z => (Ahead * Cos (Nose_Up) + Up * Sin (Nose_Up)) * Size,
              O => O);
   end Posed;

   function Way_Of (Nose : Vec3) return Float is (Arctan (Nose.Y, Nose.X));
   function Roll_Of (Lies : Frame) return Float is (if Lies.Y.Z < 0.0 then Pi else 0.0);

   --  How far to turn from From to To, less than a whole turn.  Over a cart's
   --  side a fish comes to lie along or across the way it was held, and with
   --  the seam at 225 degrees, far from either, a few degrees more or less
   --  never send it the other way round.
   function Turn_To (From, To : Float) return Float is
      D : constant Float := To - From;
   begin
      return D - 2.0 * Pi * Float'Floor ((D + 0.75 * Pi) / (2.0 * Pi));
   end Turn_To;

   --  Fish K of N between the palms and Place.  The hands go out and back in
   --  step with this (Castle.Hand_Tools.Over_Side), and the times are those
   --  of the stones that leave a tray there (Stone_At_Rail).
   function Passing (Palms, Place : Frame; K, N : Positive; Board_Z, Aboard : Float) return Frame is
      Start : constant Frame := In_Palms (Palms, K, N);
      T     : constant Float := Aboard - (if K = 1 then 0.0 else 0.095);
      Rise  : constant Float := Ease ((T - 0.23) / 0.20);
      Slide : constant Float := Ease ((T - 0.40) / 0.37);
      Drop  : constant Float := Ease ((T - 0.74) / 0.16);
      --  (clear of the board on edge, as it is half way through its roll, and of the load it comes down on)
      High  : constant Float := Float'Max (Start.O.Z + 0.06, Float'Max (Board_Z, Place.O.Z) + 0.10);
      Way   : constant Float := Way_Of (Start.Z);
      Here  : Vec3 := Start.O + (Place.O - Start.O) * Slide;
   begin
      if T <= 0.23 then
         return Start;
      elsif T >= 0.90 then
         return Place;
      end if;
      Here.Z := Start.O.Z + (High - Start.O.Z) * Rise + (Place.O.Z - High) * Drop;
      return Posed (Here, Way + Turn_To (Way, Way_Of (Place.Z)) * Slide, Lift * Slide, Roll_Of (Place) * Slide,
                    1.0 + (Length (Place.X) - 1.0) * Slide);
   end Passing;

   procedure Pass (Palms : Frame; Places : Resting; Board_Z, Aboard : Float) is
      Stack : Castle.Figures.Placements (1 .. Natural'Min (Places'Length, Handful));
   begin
      for K in Stack'Range loop
         Stack (K) := Passing (Palms, Places (Places'First + K - 1), K, Stack'Length, Board_Z, Aboard);
      end loop;
      Submit (Stack);
   end Pass;

   procedure Fall (From : Resting; Centre : Vec3; Turn : Float; Count : Natural; Fallen : Float) is
      Stack : Castle.Figures.Placements (1 .. Natural'Min (From'Length, Integer'Max (0, Max_Fish - Count)));
      T     : constant Float := Float'Min (1.0, Float'Max (0.0, Fallen));
      function Place_Of (K : Positive) return Frame is
        (Lying (Centre, Turn, Berths (Count + K), Height_Of (Count + K)));
      --  Of two, each to the place on its own side: they do not cross.
      Swap  : constant Boolean := Stack'Length = 2 and then From'Length = 2
        and then Dot (From (From'Last).O - From (From'First).O, Place_Of (2).O - Place_Of (1).O) < 0.0;
   begin
      for K in Stack'Range loop
         declare
            Hung  : Frame renames From (if Swap then From'Last - K + 1 else From'First + K - 1);
            Place : constant Frame := Place_Of (K);
            Size  : constant Float := Length (Hung.X);
            --  Upright, its heading is the way it turns its back.
            Back  : constant Vec3  := Hung.X * (if Place.Y.Z < 0.0 then -1.0 else 1.0);
            Way   : constant Float := Arctan (-Back.X, Back.Y);
            Here  : Vec3 := Hung.O + (Place.O - Hung.O) * T;
         begin
            Here.Z := Hung.O.Z + (Place.O.Z - Hung.O.Z) * T * T;      --  (it falls)
            Stack (K) :=
              (if T <= 0.0 then Hung elsif T >= 1.0 then Place
               else Posed (Here, Way + Turn_To (Way, Way_Of (Place.Z)) * T, Pi / 2.0 + (Lift - Pi / 2.0) * T,
                           Roll_Of (Place), Size + (Length (Place.X) - Size) * T));
         end;
      end loop;
      Submit (Stack);
   end Fall;

   procedure Put (Centre : Vec3; Turn : Float; Count : Natural) is
      N     : constant Natural := Integer'Min (Count, Max_Fish);
      Stack : Castle.Figures.Placements (1 .. N);
   begin
      for K in Stack'Range loop
         Stack (K) := Lying (Centre, Turn, Berths (K), Height_Of (K));
      end loop;
      Submit (Stack);
   end Put;

   function On_Cart (Ground : Vec3; Turn : Float; Number : Positive; Front_Full, Has_Pad : Boolean := False)
     return Frame is
      Beside : constant Boolean := Front_Full and then Has_Pad;
      Places : constant Spots := (if Beside then By_Crock elsif Front_Full then In_Gaps
                                  elsif Has_Pad then At_Ends (1 .. In_Front) else At_Ends);
      Row    : constant Float := (if Beside then 0.0 else 90.0);   --  the way they lie, degrees from the cart's
      Boards : constant Vec3 := Ground + Up * Boards_M;
      S      : Spot renames Places ((Number - 1) mod Places'Length + 1);
      Layer  : constant Natural := (Number - 1) / Places'Length;
      B      : Berth := Berths ((Number - 1) mod Lower + 1);   --  its size, its flank and its few degrees off the row
   begin
      B.Along  := S.Along;
      B.Across := S.Across;
      B.Nose   := B.Nose + Row;
      return Lying (Boards, Turn, B, Float (Layer) * Layer_M);
   end On_Cart;

   procedure Put_On_Cart (Ground : Vec3; Turn : Float; Count : Natural; Front_Full, Has_Pad : Boolean := False) is
      Stack : Castle.Figures.Placements (1 .. Integer'Min (Count, Max_Load));
   begin
      for K in Stack'Range loop
         Stack (K) := On_Cart (Ground, Turn, K, Front_Full, Has_Pad);
      end loop;
      Submit (Stack);
   end Put_On_Cart;

end Castle.Fish_Stock;
