--  Fish in the store, on a cart and on their way there out of the hands
--  (Castle.Fish_Stock) without a world or a window: what is left in the frame,
--  read back as the renderer reads it, and held to what the package promises
--  (docs/systems/fish_stock.md).
--  Run both builds. The release has no compiler checks to catch a slip.
--  ./bin/debug/fish_stock_check && ./bin/fish_stock_check  (each exits 1 on any failure)

with Ada.Command_Line;
with Ada.Numerics;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Ada.Text_IO;   use Ada.Text_IO;
with Interfaces;    use Interfaces;
with Castle.Bodies; use Castle.Bodies;
with Castle.Colony;
with Castle.Equipment;
with Castle.Figures;
with Castle.Fish_Stock;
with Castle.Fishing_Tackle;
with Castle.Hand_Tools;
with Castle.Math;   use Castle.Math;
with Castle.Poses;
with Castle.Props;
with Castle.Text;   use Castle.Text;

procedure Fish_Stock_Check is

   package CF renames Castle.Figures;
   package CP renames Castle.Props;
   package FS renames Castle.Fish_Stock;
   use type CF.Bone_Array, CF.Box_Array;

   Full       : constant := FS.Max_Fish;
   Boxes_Each : constant := 4;        --  to a fish
   Place_M    : constant := 1.0;      --  a stockpile's place: a metre square, in rows along its lot
   Eps        : constant := 0.0005;   --  metres: several times what a coordinate this far out is rounded by

   Here   : constant Vec3 := (1213.76, 1021.75, 16.25);
   Aslant : constant Float := 0.37;

   Failed : Natural := 0;

   procedure Check (Ok : Boolean; What : String) is
   begin
      Put_Line ((if Ok then "  ok    " else "  FAIL  ") & What);
      if not Ok then
         Failed := Failed + 1;
      end if;
   end Check;

   --  Holds falls at the first case that is not Ok, and that case is named.
   procedure Need (Holds : in out Boolean; Ok : Boolean; Which : String) is
   begin
      if Holds and then not Ok then
         Put_Line ("        first wrong: " & Which);
         Holds := False;
      end if;
   end Need;

   function Cm (M : Float) return String is (Img (100.0 * M) & " cm");

   --  A lot lies at any angle: every 15 degrees round, and some that are no
   --  part of a turn, one backward and one many times round.
   Turns : constant := 27;
   function Turn_Of (T : Natural) return Float is
     (case T is
         when 0 .. 23 => Float (T) * Ada.Numerics.Pi / 12.0,
         when 24      => Aslant,
         when 25      => -0.61,
         when others  => -100.0);

   procedure Draw (Centre : Vec3; Turn : Float; Count : Natural) is
   begin
      CF.Begin_Frame;
      FS.Put (Centre, Turn, Count);
   end Draw;

   --------------------------------------------------- the frame, read back

   function Vec (X, Y, Z : CF.F32) return Vec3 is (Float (X), Float (Y), Float (Z));

   --  The corners of box K's cells from the point From, where the figures'
   --  vertex shader puts them (Castle.Render: box_vertex, bone_point): four
   --  by four on each face, those on the rim drawn in onto the rounded edge,
   --  and the whole narrowed toward one end.  Nothing is drawn outside them.
   type Shell is array (1 .. 96) of Vec3;

   function Corners (K : Natural; From : Vec3) return Shell is
      B    : CF.GPU_Box renames CF.Boxes (K);
      Fish : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
      O    : constant Vec3 := Vec (Fish.Ox, Fish.Oy, Fish.Oz) - From;
      X    : constant Vec3 := Vec (Fish.Xx, Fish.Xy, Fish.Xz);
      Y    : constant Vec3 := Vec (Fish.Yx, Fish.Yy, Fish.Yz);
      Z    : constant Vec3 := Vec (Fish.Zx, Fish.Zy, Fish.Zz);
      Lo   : constant Vec3 := Vec (B.Lx, B.Ly, B.Lz);
      Size : constant Vec3 := Vec (B.Sx, B.Sy, B.Sz);
      R    : constant Float := Float (B.Round);
      T    : constant Float := Float (B.Taper);
      List : Shell;
      N    : Natural := 0;

      --  The four cuts that make three cells of a side S long.
      function Cut (S : Float; I : Natural) return Float is
        (case I is
            when 0      => 0.0,
            when 1      => Float'Min (R, S / 2.0),
            when 2      => S - Float'Min (R, S / 2.0),
            when others => S);

      function Shrunk (V, S : Float) return Float is (Float'Min (Float'Max (V, R), Float'Max (S - R, R)));

      procedure Add (P : Vec3) is
         Q : constant Vec3  := (Shrunk (P.X, Size.X), Shrunk (P.Y, Size.Y), Shrunk (P.Z, Size.Z));
         L : constant Float := Sqrt (Dot (P - Q, P - Q));
         E : Vec3 := (if R > 0.001 and then L > 1.0e-5 then Q + (P - Q) * (R / L) else P);
         H : constant Float := Float'Max (0.0, Float'Min (1.0, E.Z / Size.Z));
         S : constant Float := (if T > 0.0 then 1.0 - T * (1.0 - H) else 1.0 + T * H);
      begin
         E.X := 0.5 * Size.X + (E.X - 0.5 * Size.X) * S;
         E.Y := 0.5 * Size.Y + (E.Y - 0.5 * Size.Y) * S;
         N := N + 1;
         List (N) := O + (X * (Lo.X + E.X) + Y * (Lo.Y + E.Y) + Z * (Lo.Z + E.Z)) * Px;
      end Add;
   begin
      for I in 0 .. 3 loop
         for J in 0 .. 3 loop
            for Far in 0 .. 1 loop
               Add ((Float (Far) * Size.X, Cut (Size.Y, I), Cut (Size.Z, J)));
               Add ((Cut (Size.X, I), Float (Far) * Size.Y, Cut (Size.Z, J)));
               Add ((Cut (Size.X, I), Cut (Size.Y, J), Float (Far) * Size.Z));
            end loop;
         end loop;
      end loop;
      return List;
   end Corners;

   --  The room a fish takes up: X along the way of Turn, Y across it, Z up.
   type Extent is record
      Lo   : Vec3  := (others => Float'Last);
      Hi   : Vec3  := (others => Float'First);
      Far  : Float := 0.0;   --  its furthest point from the middle of the place, over the ground
      Long : Float := 0.0;   --  from its nose to the tips of its tail
   end record;
   type Extents is array (0 .. Full - 1) of Extent;

   --  Of the frame's fish J (the first is 0), from Centre.
   function Room_Of (J : Natural; Centre : Vec3; Turn : Float) return Extent is
      C     : constant Float := Cos (Turn);
      S     : constant Float := Sin (Turn);
      Fish  : CF.GPU_Bone renames CF.Bones (J);
      Nose  : constant Vec3 := Normalize (Vec (Fish.Zx, Fish.Zy, Fish.Zz));
      Front : Float := Float'First;
      Rear  : Float := Float'Last;
      E     : Extent;
   begin
      for K in J * Boxes_Each .. J * Boxes_Each + Boxes_Each - 1 loop
         declare
            Points : constant Shell := Corners (K, Centre);
         begin
            for P of Points loop
               declare
                  V : constant Vec3 := (P.X * C + P.Y * S, P.Y * C - P.X * S, P.Z);
               begin
                  E.Lo := (Float'Min (E.Lo.X, V.X), Float'Min (E.Lo.Y, V.Y), Float'Min (E.Lo.Z, V.Z));
                  E.Hi := (Float'Max (E.Hi.X, V.X), Float'Max (E.Hi.Y, V.Y), Float'Max (E.Hi.Z, V.Z));
               end;
               E.Far := Float'Max (E.Far, Sqrt (P.X ** 2 + P.Y ** 2));
               Front := Float'Max (Front, Dot (P, Nose));
               Rear  := Float'Min (Rear, Dot (P, Nose));
            end loop;
         end;
      end loop;
      E.Long := Front - Rear;
      return E;
   end Room_Of;

   function Rooms_Of (Centre : Vec3; Turn : Float) return Extents is
      Rooms : Extents;
   begin
      for J in Rooms'Range loop
         Rooms (J) := Room_Of (J, Centre, Turn);
      end loop;
      return Rooms;
   end Rooms_Of;

   --  With a flat of some direction between them, two fish cannot meet.
   function Clear (A, B : Extent) return Boolean is
     (A.Lo.X >= B.Hi.X - Eps or else B.Lo.X >= A.Hi.X - Eps
      or else A.Lo.Y >= B.Hi.Y - Eps or else B.Lo.Y >= A.Hi.Y - Eps
      or else A.Lo.Z >= B.Hi.Z - Eps or else B.Lo.Z >= A.Hi.Z - Eps);

   function Near (A, B : Vec3) return Boolean is
     (abs (A.X - B.X) < Eps and then abs (A.Y - B.Y) < Eps and then abs (A.Z - B.Z) < Eps);

   --  Whether fish J lies over the point P of the ground (from Centre), by
   --  the outlines of its boxes seen from straight above.
   function Covers (J : Natural; Centre, P : Vec3) return Boolean is
      Fish : CF.GPU_Bone renames CF.Bones (J);
      X    : constant Vec3  := Vec (Fish.Xx, Fish.Xy, 0.0);
      Z    : constant Vec3  := Vec (Fish.Zx, Fish.Zy, 0.0);
      D    : constant Vec3  := P - (Vec (Fish.Ox, Fish.Oy, 0.0) - Vec3'(Centre.X, Centre.Y, 0.0));
      A    : constant Float := Dot (D, X) / Dot (X, X) / Px;   --  body pixels toward its back,
      L    : constant Float := Dot (D, Z) / Dot (Z, Z) / Px;   --  and toward its nose
   begin
      for K in J * Boxes_Each .. J * Boxes_Each + Boxes_Each - 1 loop
         declare
            B    : CF.GPU_Box renames CF.Boxes (K);
            H    : constant Float := (L - Float (B.Lz)) / Float (B.Sz);
            T    : constant Float := Float (B.Taper);
            Half : constant Float := 0.5 * Float (B.Sx) * (if T > 0.0 then 1.0 - T * (1.0 - H) else 1.0 + T * H);
         begin
            if H in 0.0 .. 1.0 and then abs (A - Float (B.Lx) - 0.5 * Float (B.Sx)) <= Half then
               return True;
            end if;
         end;
      end loop;
      return False;
   end Covers;

   ------------------------------------------------------------ its one look

   --  One small box, to fill the looks and the frame with.
   function Block return Rig is
      R : Rig;
   begin
      R.Count := 1;
      R.Boxes (1) := (Size => (1.0, 1.0, 1.0), W => 1, D => 1, H => 1, others => <>);
      return R;
   end Block;
   Blank : constant Skin_Pixels := [others => [others => 16#FF80_8080#]];

   --  Before any fish has been drawn: the look is made with the first.
   procedure Check_Slots is
      Slots : array (1 .. CF.Max_Looks) of CF.Look_Id := [others => 1];
      N     : Natural := 0;
   begin
      Draw (Here, 0.0, 0);
      Check (CF.Looks_Used = 0 and then CF.Figure_Count = 0, "no fish: nothing drawn, and no look made");
      while CF.Looks_Used < CF.Max_Looks loop
         N := N + 1;
         Slots (N) := CF.New_Look (Block, Blank);
      end loop;
      Draw (Here, 0.0, Full);
      Check (CF.Figure_Count = 0 and then CF.Bone_Count = 0 and then CF.Box_Count = 0,
             "every look slot taken: nothing drawn, nothing raised");
      CF.Free_Look (Slots (N));
      Draw (Here, 0.0, Full);
      Check (CF.Bone_Count = Full and then CF.Looks_Used = CF.Max_Looks,
             "one slot freed: they are all drawn, with that one look");
      for K in 1 .. N - 1 loop
         CF.Free_Look (Slots (K));
      end loop;
   end Check_Slots;

   procedure Check_Skin is
      Look, Other : CF.Look_Id;
      Skin, None  : CF.Skin_Access;
      Found, More : Boolean;
      Nose_End, Tail_End : Natural := 0;   --  the boxes that reach furthest forward and back
      Nets, Plain, Cuts, Eyes : Boolean := True;

      --  Where box K's net lies in the skin, unpacked as the shader does it.
      function Net_Of (K : Natural) return Box is
         B : CF.GPU_Box renames CF.Boxes (K);
      begin
         return (W => Natural (B.Dims and 255),
                 D => Natural (Shift_Right (B.Dims, 8) and 255),
                 H => Natural (Shift_Right (B.Dims, 16) and 255),
                 U => Natural (B.Net and 65_535),
                 V => Natural (Shift_Right (B.Net, 16)),
                 others => <>);
      end Net_Of;

      type Tally is record
         Solid, Holes, Dark : Natural := 0;
         Light : Natural := 0;   --  the solid ones' red, green and blue together
      end record;

      function Seen (K : Natural; F : Face) return Tally is
         Sum : Tally;
         U0, V0, Wf, Hf : Natural;
      begin
         Face_Rect (Net_Of (K), F, U0, V0, Wf, Hf);
         for V in V0 .. V0 + Hf - 1 loop
            for U in U0 .. U0 + Wf - 1 loop
               declare
                  T : constant Unsigned_32 := Skin (V, U);
                  Light : constant Natural :=
                    Natural ((T and 255) + (Shift_Right (T, 8) and 255) + (Shift_Right (T, 16) and 255));
               begin
                  if Shift_Right (T, 24) < 128 then      --  (the fragment shader discards it)
                     Sum.Holes := Sum.Holes + 1;
                  else
                     Sum.Solid := Sum.Solid + 1;
                     Sum.Light := Sum.Light + Light;
                     Sum.Dark  := Sum.Dark + (if Light < 90 then 1 else 0);
                  end if;
               end;
            end loop;
         end loop;
         return Sum;
      end Seen;

      function Brightness (K : Natural; F : Face) return Float is
         T : constant Tally := Seen (K, F);
      begin
         return Float (T.Light) / Float (Natural'Max (1, T.Solid));
      end Brightness;
   begin
      Draw (Here, 0.0, Full);
      CF.Next_Upload (Look, Skin, Found);
      CF.Next_Upload (Other, None, More);
      Check (Found and then not More, "one skin for the renderer to load");
      if not Found then
         return;
      end if;
      for K in 1 .. Boxes_Each - 1 loop
         if CF.Boxes (K).Lz + CF.Boxes (K).Sz > CF.Boxes (Nose_End).Lz + CF.Boxes (Nose_End).Sz then
            Nose_End := K;
         end if;
         if CF.Boxes (K).Lz < CF.Boxes (Tail_End).Lz then
            Tail_End := K;
         end if;
      end loop;
      for K in 0 .. CF.Box_Count - 1 loop
         Need (Plain, Natural (CF.Boxes (K).Layer) = Look - 1 and then Shift_Right (CF.Boxes (K).Dims, 25) = 0,
               "box " & Img (K));
      end loop;
      for K in 0 .. Boxes_Each - 1 loop
         declare
            A     : constant Box := Net_Of (K);
            Holes : Natural := 0;
         begin
            Need (Nets, A.U + 2 * (A.W + A.D) <= Skin_W and then A.V + A.D + A.H <= Skin_H
                  and then (for all M in 0 .. K - 1 =>
                              A.U >= Net_Of (M).U + 2 * (Net_Of (M).W + Net_Of (M).D)
                              or else Net_Of (M).U >= A.U + 2 * (A.W + A.D)
                              or else A.V >= Net_Of (M).V + Net_Of (M).D + Net_Of (M).H
                              or else Net_Of (M).V >= A.V + A.D + A.H),
                  "box " & Img (K));
            for F in Face loop
               Holes := Holes + Seen (K, F).Holes;
               Need (Eyes, Seen (K, F).Dark = (if K = Nose_End and then F in Pos_Y | Neg_Y then 1 else 0),
                     "box " & Img (K) & " " & F'Image);
            end loop;
            Need (Cuts, (Holes > 0) = (K = Tail_End)
                  and then (Shift_Right (CF.Boxes (K).Dims, 24) and 1) = (if K = Tail_End then 1 else 0),
                  "box " & Img (K));
         end;
      end loop;
      Check (Nets, "the nets of its boxes lie on the sheet and apart");
      Check (Plain, "every box wears it, solid and casting a shadow, with no light of its own");
      Check (Cuts and then Seen (Tail_End, Pos_Y).Holes = Seen (Tail_End, Neg_Y).Holes
             and then Seen (Tail_End, Pos_Y).Holes > 0,
             "only the tail is cut through, forked alike on both flanks");
      Check (Eyes and then Brightness (Nose_End, Neg_X) > 1.5 * Brightness (Nose_End, Pos_X),
             "an eye on either flank, and a belly paler than the back");
   end Check_Skin;

   --------------------------------------------------------------- by number

   Cost : array (0 .. Full + 1) of Natural := [others => 0];   --  in figures, on an empty frame

   procedure Check_Numbers is
      Counted, Still : Boolean := True;
      Past : Natural;
   begin
      Draw (Here, Aslant, Full);
      declare
         Bones : constant CF.Bone_Array := CF.Bones (0 .. Full - 1);
         Boxes : constant CF.Box_Array := CF.Boxes (0 .. Full * Boxes_Each - 1);

         procedure Try (Count : Natural; Figures : out Natural) is
            Shown : constant Natural := Natural'Min (Count, Full);
            Last  : constant Integer := Shown * Boxes_Each - 1;
         begin
            Draw (Here, Aslant, Count);
            Figures := CF.Figure_Count;
            Need (Counted, CF.Bone_Count = Shown and then CF.Box_Count = Last + 1
                  and then CF.Blob_Count = 0 and then CF.Thatch_Extra = 0
                  and then (Figures > 0) = (Shown > 0) and then Figures <= 2,
                  Img (Count) & " fish");
            Need (Still, CF.Bones (0 .. Shown - 1) = Bones (0 .. Shown - 1)
                  and then CF.Boxes (0 .. Last) = Boxes (0 .. Last),
                  Img (Count) & " fish");
         end Try;
      begin
         for N in Cost'Range loop
            Try (N, Cost (N));
         end loop;
         Try (Natural'Last, Past);
      end;
      Check (Counted and then Past = Cost (Full),
             "0 to 13 and any number: four boxes a fish, 12 fish and 2 figures at the most");
      Check (Still, "a fish lies the same to the bit however many there are");
      Check (FS.Position (Here, Aslant, Positive'Last) = FS.Position (Here, Aslant, Full),
             "past the last, Position is the last one's");
   end Check_Numbers;

   --------------------------------------------------------- where they lie

   --  Whether the frame's fish J is drawn at P, to the bit.
   function Drawn_At (J : Natural; P : Vec3) return Boolean is
     (CF.Bones (J).Ox = CF.F32 (P.X) and then CF.Bones (J).Oy = CF.F32 (P.Y) and then CF.Bones (J).Oz = CF.F32 (P.Z));

   procedure Check_Carry is
      Palms : Castle.Poses.Frame := (X => (1.0, 0.0, 0.0), Y => (0.0, 1.0, 0.0),
                                     Z => (0.0, 0.0, 1.0), O => Here);
      Correct : Boolean := True;
   begin
      for J in 0 .. 10 loop
         declare
            Tilt : constant Float := Float (J) * 0.11;
         begin
            Palms.Y := (0.0, Cos (Tilt), -Sin (Tilt));
            Palms.Z := (0.0, Sin (Tilt), Cos (Tilt));
            for N in 0 .. 3 loop
               CF.Begin_Frame;
               FS.Carry (Palms, N);
               Need (Correct, CF.Bone_Count = Natural'Min (2, N)
                     and then CF.Box_Count = CF.Bone_Count * Boxes_Each,
                     "cook's load" & N'Image);
               for F in 1 .. CF.Bone_Count loop
                  declare
                     Offset : constant Float := (if N = 1 then 0.0 elsif F = 1 then 0.067 else -0.067);
                  begin
                     Need (Correct, Drawn_At (F - 1, Here + Palms.Y * Offset + Palms.Z * 0.025),
                           "fish" & F'Image & " at tilt" & J'Image);
                  end;
               end loop;
            end loop;
         end;
      end loop;
      Check (Correct, "one or two fish follow both palms into the pot");
   end Check_Carry;

   procedure Check_Places is
      Centres : constant array (1 .. 3) of Vec3 := [Here, (0.0, 0.0, 0.0), (2040.5, 7.5, 201.25)];
      Half    : constant := FS.Square_M / 2.0;
      Cases   : Natural := 0;
      First   : Extents;
      Taken   : Extent;                  --  by all of them
      Short   : Float := Float'Last;
      Whole, Sized, Inside, Metre, Seated, Apart, Rigid, Held : Boolean := True;
   begin
      for Centre of Centres loop
         for T in 0 .. Turns - 1 loop
            declare
               Turn  : constant Float := Turn_Of (T);
               Rooms : Extents;
            begin
               Draw (Centre, Turn, Full);
               Rooms := Rooms_Of (Centre, Turn);
               Cases := Cases + 1;
               if Cases = 1 then
                  First := Rooms;
               end if;
               for J in Rooms'Range loop
                  declare
                     E     : Extent renames Rooms (J);
                     Fish  : CF.GPU_Bone renames CF.Bones (J);
                     X     : constant Vec3 := Vec (Fish.Xx, Fish.Xy, Fish.Xz);
                     Y     : constant Vec3 := Vec (Fish.Yx, Fish.Yy, Fish.Yz);
                     Z     : constant Vec3 := Vec (Fish.Zx, Fish.Zy, Fish.Zz);
                     Which : constant String := "fish " & Img (J + 1) & " turned " & Img (Turn, 2);
                  begin
                     Need (Whole, abs (Dot (X, X) - Dot (Z, Z)) < 0.001 and then abs (Dot (Y, Y) - Dot (Z, Z)) < 0.001
                           and then abs Dot (X, Y) < 0.001 and then abs Dot (Y, Z) < 0.001
                           and then abs Dot (X, Z) < 0.001 and then Dot (Cross (X, Y), Z) > 0.5,
                           Which);
                     Need (Sized, (E.Long in 0.30 .. 0.34), Which & ", " & Cm (E.Long));
                     Need (Inside, E.Lo.X >= -Half and then E.Hi.X <= Half
                           and then E.Lo.Y >= -Half and then E.Hi.Y <= Half,
                           Which);
                     Need (Metre, E.Far <= Place_M / 2.0, Which & ", " & Cm (E.Far));
                     Need (Seated, (E.Lo.Z in -Eps .. 0.002)
                           or else (for all R of Rooms => R.Lo.Z > 0.002 or else R.Hi.Z <= E.Lo.Z + Eps),
                           Which & ", " & Cm (E.Lo.Z) & " up");
                     for M in 0 .. J - 1 loop
                        Need (Apart, Clear (E, Rooms (M)), Which & " in fish " & Img (M + 1));
                     end loop;
                     Need (Rigid, Near (E.Lo, First (J).Lo) and then Near (E.Hi, First (J).Hi), Which);
                     Taken.Lo := (Float'Min (Taken.Lo.X, E.Lo.X), Float'Min (Taken.Lo.Y, E.Lo.Y),
                                  Float'Min (Taken.Lo.Z, E.Lo.Z));
                     Taken.Hi := (Float'Max (Taken.Hi.X, E.Hi.X), Float'Max (Taken.Hi.Y, E.Hi.Y),
                                  Float'Max (Taken.Hi.Z, E.Hi.Z));
                     Taken.Far  := Float'Max (Taken.Far, E.Far);
                     Taken.Long := Float'Max (Taken.Long, E.Long);
                     Short      := Float'Min (Short, E.Long);
                  end;
               end loop;
               for N in 1 .. Full + 1 loop
                  Need (Held, Drawn_At (Natural'Min (N, Full) - 1, FS.Position (Centre, Turn, N)),
                        "number " & Img (N) & " turned " & Img (Turn, 2));
               end loop;
            end;
         end loop;
      end loop;
      Check (Held, "Position is where each is drawn, to the bit, in" & Cases'Image & " places");
      Check (Whole, "none is stretched or turned inside out");
      Check (Sized, "from " & Cm (Short) & " to " & Cm (Taken.Long) & " long");
      Check (Inside, "in their square: " & Cm (Taken.Hi.X - Taken.Lo.X) & " by " & Cm (Taken.Hi.Y - Taken.Lo.Y)
             & ", " & Cm (Taken.Hi.Z) & " high");
      Check (Metre, "no part over " & Cm (Taken.Far) & " from the middle: in its metre whatever way it is turned");
      Check (Seated, "each lies on the boards, or clear over all that do");
      Check (Apart, "no two meet");
      Check (Rigid, "turning the stack moves none of them in it");
   end Check_Places;

   --  Nine full places of one lot, a metre from the middle of one to the next.
   procedure Check_Lot is
      Linked, Own : Boolean := True;
   begin
      for T in 0 .. Turns - 1 loop
         declare
            Turn   : constant Float := Turn_Of (T);
            Along  : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
            Across : constant Vec3 := (-Along.Y, Along.X, 0.0);
         begin
            CF.Begin_Frame;
            for A in 0 .. 2 loop
               for B in 0 .. 2 loop
                  FS.Put (Here + Along * (Float (A) * Place_M) + Across * (Float (B) * Place_M), Turn, Full);
               end loop;
            end loop;
            Need (Linked, CF.Bone_Count = 9 * Full and then CF.Box_Count = 9 * Full * Boxes_Each
                  and then (for all K in 0 .. CF.Box_Count - 1 =>
                              Natural (CF.Boxes (K).Bone_Index) = K / Boxes_Each),
                  "the lot turned " & Img (Turn, 2));
            for J in 0 .. CF.Bone_Count - 1 loop
               declare
                  E : constant Extent := Room_Of (J, Here, Turn);
                  A : constant Float  := Float (J / Full / 3) * Place_M;
                  B : constant Float  := Float (J / Full mod 3) * Place_M;
               begin
                  Need (Own, E.Lo.X > A - Place_M / 2.0 and then E.Hi.X < A + Place_M / 2.0
                        and then E.Lo.Y > B - Place_M / 2.0 and then E.Hi.Y < B + Place_M / 2.0,
                        "fish " & Img (J mod Full + 1) & " of place " & Img (J / Full + 1) & ", the lot turned "
                        & Img (Turn, 2));
               end;
            end loop;
         end;
      end loop;
      Check (Linked, "nine places in one frame, each fish with its own four boxes");
      Check (Own, "all in their own metre of a lot turned" & Integer'Image (Turns) & " ways");
   end Check_Lot;

   --  From straight above, a point to every quarter of a square centimetre.
   procedure Check_Above is
      Along  : constant Vec3 := (Cos (Aslant), Sin (Aslant), 0.0);
      Across : constant Vec3 := (-Along.Y, Along.X, 0.0);
      Step_M : constant := 0.005;
      Steps  : constant := 86;            --  from the middle to the edge of their square
      Rooms  : Extents;
      Own, Shown : array (Rooms'Range) of Natural := [others => 0];
      Both   : array (Rooms'Range, Rooms'Range) of Natural := [others => [others => 0]];
      Plain, Borne, Free : Boolean := True;
      Least  : Float := 1.0;
   begin
      Draw (Here, Aslant, Full);
      Rooms := Rooms_Of (Here, Aslant);
      for A in -Steps .. Steps loop
         for B in -Steps .. Steps loop
            declare
               P   : constant Vec3 := Along * (Float (A) * Step_M) + Across * (Float (B) * Step_M);
               Hit : array (Rooms'Range) of Boolean := [others => False];
               Top : Integer := -1;
            begin
               for J in Hit'Range loop
                  Hit (J) := Covers (J, Here, P);
                  if Hit (J) then
                     Own (J) := Own (J) + 1;
                     if Top < 0 or else Rooms (J).Lo.Z > Rooms (Top).Lo.Z + Eps then
                        Top := J;
                     end if;
                     for K in 0 .. J - 1 loop
                        if Hit (K) then
                           Both (J, K) := Both (J, K) + 1;
                        end if;
                     end loop;
                  end if;
               end loop;
               if Top >= 0 then
                  Shown (Top) := Shown (Top) + 1;
               end if;
            end;
         end loop;
      end loop;
      for J in Rooms'Range loop
         declare
            Share : constant Float  := Float (Shown (J)) / Float (Natural'Max (1, Own (J)));
            Which : constant String := "fish " & Img (J + 1);
            Under : Natural := 0;      --  how many it lies on (two square centimetres of each at least),
            Top   : Float   := 0.0;    --  and the top of the highest
         begin
            Least := Float'Min (Least, Share);
            Need (Plain, Own (J) > 600 and then Share > 0.7, Which & ", " & Img (100.0 * Share, 0) & " %");
            for K in 0 .. J - 1 loop
               if Both (J, K) >= 8 and then Rooms (K).Hi.Z <= Rooms (J).Lo.Z + Eps then
                  Under := Under + 1;
                  Top := Float'Max (Top, Rooms (K).Hi.Z);
               end if;
               Need (Free, Both (J, K) = 0 or else Rooms (K).Lo.Z < Rooms (J).Lo.Z - Eps,
                     Which & " under fish " & Img (K + 1));
            end loop;
            Need (Borne, Rooms (J).Lo.Z < 0.002 or else (Under >= 2 and then Rooms (J).Lo.Z - Top < 0.006),
                  Which & " on" & Under'Image & ", " & Cm (Rooms (J).Lo.Z - Top) & " over them");
         end;
      end loop;
      Check (Borne, "each on the boards, or resting on two put down before it");
      Check (Free, "nothing ever lies on the last one: it can be taken, and the next put down");
      Check (Plain, "from above every fish shows: " & Img (100.0 * Least, 0) & " % of the most hidden one");
   end Check_Above;

   ------------------------------------------------------- the frame's figures

   procedure Check_Budget is
      Filler : constant CF.Look_Id := CF.New_Look (Block, Blank);
      Idle   : constant Castle.Poses.Frames := [others => <>];
      Exact, Kept : Boolean := True;
      Stacks : constant Positive := CF.Max_Figures / Natural'Max (1, Cost (Full));
   begin
      for Free in 0 .. 2 loop
         for N in Cost'Range loop
            CF.Begin_Frame;
            for K in 1 .. CF.Max_Figures - Free loop
               CF.Add (Filler, Idle);
            end loop;
            declare
               Figures   : constant Natural := CF.Figure_Count;
               Bones     : constant Natural := CF.Bone_Count;
               Boxes     : constant Natural := CF.Box_Count;
               Old_Bones : constant CF.Bone_Array := CF.Bones (Bones - CF.Bones_Each .. Bones - 1);
               Old_Box   : constant CF.Box_Array := CF.Boxes (Boxes - 1 .. Boxes - 1);
               Fits      : constant Boolean := N > 0 and then Cost (N) <= Free;
               Shown     : constant Natural := (if Fits then Natural'Min (N, Full) else 0);
               Which     : constant String := Img (N) & " fish with " & Img (Free) & " figures left";
            begin
               FS.Put (Here, Aslant, N);
               Need (Exact, Figures = CF.Max_Figures - Free
                     and then CF.Figure_Count = Figures + (if Fits then Cost (N) else 0)
                     and then CF.Bone_Count = Bones + Shown
                     and then CF.Box_Count = Boxes + Shown * Boxes_Each,
                     Which);
               Need (Kept, CF.Bones (Bones - CF.Bones_Each .. Bones - 1) = Old_Bones
                     and then CF.Boxes (Boxes - 1 .. Boxes - 1) = Old_Box,
                     Which);
            end;
         end loop;
      end loop;
      Check (Exact, "at the end of the frame's figures: all of a stack, to the last figure, or none of it");
      Check (Kept, "what was in the frame before them is left as it was");
      CF.Begin_Frame;
      for K in 1 .. Stacks + 3 loop
         FS.Put (Here, 0.0, Full);
      end loop;
      Check (CF.Figure_Count = Stacks * Cost (Full) and then CF.Bone_Count = Stacks * Full
             and then CF.Box_Count = Stacks * Full * Boxes_Each
             and then CF.Figure_Count <= CF.Max_Figures and then CF.Box_Count <= CF.Boxes'Length,
             "a frame takes" & Stacks'Image & " full places, and the next ones are left out");
      Check (CF.Looks_Used = 2, "and all of it with the one look (the other here is the filler)");
      CF.Begin_Frame;
   end Check_Budget;

   --------------------------------------------------------------- on a cart

   --  What takes up the front of the bed, and the crock behind its middle.
   type Bed is (Open_Bed, With_Kit, With_Salt, With_Crock, Crock_And_Kit);
   type Numbers is array (Bed) of Positive;
   --  So many keep under the tops of the boards round them (with a crock
   --  aboard a cart takes fifteen loads), and so many clear of every rope.
   Under_Rim : constant Numbers := [Open_Bed => FS.Max_Load, With_Crock => 30, others => 20];
   Off_Ropes : constant Numbers := [Crock_And_Kit => 16, others => FS.Max_Load];

   type Start is record
      Bone, Part, Figures : Natural;      --  the fish's first bone and first box, and the figures before them
   end record;

   --  The game's own cart at Here with its other goods, and Count fish.
   procedure Load_Up (B : Bed; Turn : Float; Goods : CP.Cart_Freight; Count : Natural; From : out Start) is
      Kit : constant Boolean := B in With_Kit | Crock_And_Kit;
      Pad : constant Boolean := B in With_Crock | Crock_And_Kit;
   begin
      CF.Begin_Frame;
      CP.Put_Cart (Here, Turn, Sacks => (if B = With_Salt then 6 else 0), Kit => Kit,
                   Meal => (if Pad then CP.On_Pad else CP.No_Crock), Freight => Goods, Moving => True,
                   Salt_In_Front => B = With_Salt);
      From := (CF.Bone_Count, CF.Box_Count, CF.Figure_Count);
      FS.Put_On_Cart (Here, Turn, Count, Front_Full => Kit or else B = With_Salt, Has_Pad => Pad);
   end Load_Up;

   --  The room boxes First .. Last take up from Here, along three axes.
   function Room_Along (First, Last : Natural; X, Y, Z : Vec3) return Extent is
      E : Extent;
   begin
      for K in First .. Last loop
         declare
            Points : constant Shell := Corners (K, Here);
         begin
            for P of Points loop
               declare
                  V : constant Vec3 := (Dot (P, X), Dot (P, Y), Dot (P, Z));
               begin
                  E.Lo := (Float'Min (E.Lo.X, V.X), Float'Min (E.Lo.Y, V.Y), Float'Min (E.Lo.Z, V.Z));
                  E.Hi := (Float'Max (E.Hi.X, V.X), Float'Max (E.Hi.Y, V.Y), Float'Max (E.Hi.Z, V.Z));
               end;
            end loop;
         end;
      end loop;
      return E;
   end Room_Along;

   --  Whether the fish that starts at box First is clear of box K along one of
   --  K's own axes.  A rope that slants over it is, if not along the cart's.
   function Passes (First, K : Natural) return Boolean is
      Part : CF.GPU_Bone renames CF.Bones (Natural (CF.Boxes (K).Bone_Index));
      X    : constant Vec3 := Normalize (Vec (Part.Xx, Part.Xy, Part.Xz));
      Y    : constant Vec3 := Normalize (Vec (Part.Yx, Part.Yy, Part.Yz));
      Z    : constant Vec3 := Normalize (Vec (Part.Zx, Part.Zy, Part.Zz));
   begin
      return Clear (Room_Along (First, First + Boxes_Each - 1, X, Y, Z), Room_Along (K, K, X, Y, Z));
   end Passes;

   --  Whether A lies on B, its middle over it.
   function Rests (A, B : Extent) return Boolean is
     (A.Lo.Z - B.Hi.Z in -Eps .. 0.008
      and then (A.Lo.X + A.Hi.X) / 2.0 in B.Lo.X .. B.Hi.X
      and then (A.Lo.Y + A.Hi.Y) / 2.0 in B.Lo.Y .. B.Hi.Y);

   --  After the rest: the cart makes looks of its own.
   procedure Check_Cart is
      Load  : constant := FS.Max_Load;
      Goods : constant array (1 .. 4) of CP.Cart_Freight :=
        [CP.Empty_Bed,
         [CP.Timber => 12, others => 0],                               --  as long as a cart's goods are, and tied down
         [others => 1],
         [CP.Folded_Hides => 5, CP.Bundled_Straw => 1, others => 0]];  --  its ropes slant low over the crock
      Up     : constant Vec3 := (0.0, 0.0, 1.0);
      Idle   : constant Castle.Poses.Frames := [others => <>];
      Placed : array (Bed) of CF.Bone_Array (1 .. Load);
      From   : Start;
      Cases  : Natural := 0;
      Counted, Still, Inside, Seated, Apart, Free, Whole : Boolean := True;
   begin
      for B in Bed loop
         Load_Up (B, Aslant, CP.Empty_Bed, Load, From);
         Placed (B) := CF.Bones (From.Bone .. From.Bone + Load - 1);
         for N in 0 .. Load + 1 loop
            declare
               Shown : constant Natural := Natural'Min (N, Load);
               Which : constant String := Img (N) & " fish, " & B'Image;
            begin
               Load_Up (B, Aslant, CP.Empty_Bed, N, From);
               Need (Counted, CF.Bone_Count = From.Bone + Shown and then CF.Box_Count = From.Part + Shown * Boxes_Each
                     and then CF.Figure_Count = From.Figures + (Shown + 6) / 7,
                     Which);
               Need (Still, CF.Bones (From.Bone .. From.Bone + Shown - 1) = Placed (B) (1 .. Shown), Which);
            end;
         end loop;
      end loop;
      Need (Still, Placed (Open_Bed) (1 .. 6) = Placed (With_Crock) (1 .. 6), "the first six with a crock aboard");

      for B in Bed loop
         for T in 0 .. Turns - 1 loop
            for G in Goods'Range loop
               declare
                  Turn   : constant Float := Turn_Of (T);
                  Along  : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
                  Across : constant Vec3 := (-Along.Y, Along.X, 0.0);
                  Which  : constant String := B'Image & " with goods " & Img (G) & ", turned " & Img (Turn, 2);
                  Rooms  : array (1 .. Load) of Extent;
                  Boards : Float;                                --  the top of the bed, the first thing drawn

                  function First_Of (J : Positive) return Natural is (From.Part + (J - 1) * Boxes_Each);
                  function Room (First, Last : Natural) return Extent is (Room_Along (First, Last, Along, Across, Up));
               begin
                  Load_Up (B, Turn, Goods (G), Load, From);
                  Cases := Cases + 1;
                  Need (Counted, CF.Box_Count = From.Part + Load * Boxes_Each, Which);
                  if G = Goods'First then
                     Placed (B) := CF.Bones (From.Bone .. From.Bone + Load - 1);
                  else
                     Need (Still, CF.Bones (From.Bone .. From.Bone + Load - 1) = Placed (B), Which);
                  end if;
                  Boards := Room (0, 0).Hi.Z;
                  for J in Rooms'Range loop
                     Rooms (J) := Room (First_Of (J), First_Of (J) + Boxes_Each - 1);
                  end loop;
                  for J in Rooms'Range loop
                     declare
                        E    : Extent renames Rooms (J);
                        Fish : constant String := "fish " & Img (J) & ", " & Which;
                     begin
                        Need (Inside, E.Lo.X > -1.005 and then E.Hi.X < 1.005
                              and then E.Lo.Y > -0.51 and then E.Hi.Y < 0.51
                              and then (J > Under_Rim (B) or else E.Hi.Z < CP.Cart_Side_M),
                              Fish);
                        Need (Seated, E.Lo.Z in Boards - Eps .. Boards + 0.002
                              or else (for some M in 1 .. J - 1 => Rests (E, Rooms (M))),
                              Fish & ", " & Cm (E.Lo.Z - Boards) & " up");
                        Need (Apart, (for all M in 1 .. J - 1 => Clear (E, Rooms (M))), Fish);
                     end;
                  end loop;
                  for K in 0 .. From.Part - 1 loop
                     declare
                        Thing : constant Extent := Room (K, K);
                     begin
                        for J in 1 .. Off_Ropes (B) loop
                           if not Clear (Rooms (J), Thing) and then not Passes (First_Of (J), K) then
                              Need (Free, False, "fish " & Img (J) & " in box " & Img (K) & ", " & Which);
                           end if;
                        end loop;
                     end;
                  end loop;
               end;
            end loop;
         end loop;
      end loop;

      for Left in 4 .. 5 loop
         CF.Begin_Frame;
         for K in 1 .. CF.Max_Figures - Left loop
            CF.Add (CP.Log, Idle);
         end loop;
         declare
            Bones : constant Natural := CF.Bone_Count;
         begin
            FS.Put_On_Cart (Here, Aslant, Load);
            Need (Whole, CF.Bone_Count = Bones + (if Left = 5 then Load else 0), Img (Left) & " figures left");
         end;
      end loop;
      CF.Begin_Frame;

      Check (Counted, "0 to 33 fish: every one up to a full load, 32 of them in 5 figures");
      Check (Still, "each lies the same to the bit whatever else is aboard, and the first six beside a crock too");
      Check (Inside, "between the boards, and under their tops, on" & Cases'Image & " carts");
      Check (Seated, "each on the boards as they are drawn, or resting on one put down before it");
      Check (Apart, "no two meet");
      Check (Free, "clear of the cart, its kit, salt and crock, the other goods and their ropes");
      Check (Whole, "a frame with too few figures for the load takes none of it");
      Check (Load >= Castle.Colony.Cart_Loads_Now * Castle.Colony.Carry_Limit (Castle.Colony.Fish),
             "a cart can hold no more of them than are drawn");
   end Check_Cart;

   ------------------------------------------------------- out of the hands

   function Length (V : Vec3) return Float is (Sqrt (Dot (V, V)));
   function Middle_Of (J : Natural) return Vec3 is (Vec (CF.Bones (J).Ox, CF.Bones (J).Oy, CF.Bones (J).Oz));

   --  Whether the frame's fish J is as deep and as thick as it is long, the
   --  right way out, and of a size that one can have.
   function Sound (J : Natural; Least : Float := 0.93) return Boolean is
      Fish : CF.GPU_Bone renames CF.Bones (J);
      X    : constant Vec3  := Vec (Fish.Xx, Fish.Xy, Fish.Xz);
      Y    : constant Vec3  := Vec (Fish.Yx, Fish.Yy, Fish.Yz);
      Z    : constant Vec3  := Vec (Fish.Zx, Fish.Zy, Fish.Zz);
      Size : constant Float := Length (Z);
   begin
      return Size in Least .. 1.07 and then abs (Dot (X, X) - Size ** 2) < 0.001
        and then abs (Dot (Y, Y) - Size ** 2) < 0.001 and then Near (Cross (X, Y), Z * Size);
   end Sound;

   --  The tips of a fish's nose and tail, and a point on its back: while
   --  these three keep still, so does all of it.
   type Marks is array (1 .. 3) of Vec3;

   function Marks_Of (J : Natural) return Marks is
      Fish : CF.GPU_Bone renames CF.Bones (J);
      O    : constant Vec3 := Middle_Of (J);
      Nose : constant Vec3 := Vec (Fish.Zx, Fish.Zy, Fish.Zz) * 0.16;
      Back : constant Vec3 := Vec (Fish.Xx, Fish.Xy, Fish.Xz) * 0.05;
   begin
      return [O + Nose, O - Nose, O + Back];
   end Marks_Of;

   function Moved (A, B : Marks) return Float is
     (Float'Max (Length (A (1) - B (1)), Float'Max (Length (A (2) - B (2)), Length (A (3) - B (3)))));

   --  One or two at a time over the side of a cart, onto the rest of its load:
   --  every number up to a full one, a sixtieth of the reach to a step.  Off
   --  the cart again is the same way back.
   procedure Check_Pass is
      Load  : constant := FS.Max_Load;
      Steps : constant := 60;
      Up    : constant Vec3  := (0.0, 0.0, 1.0);
      Board : constant Float := CP.Cart_Side_M;      --  the top of its side boards, over the ground
      Cases : Natural := 0;
      Once, Exact, Whole, Apart : Boolean := True;
      Most  : Float := 0.0;              --  that a mark on one moves in a step
      Least : Float := Float'Last;       --  between one and the side board it is over
   begin
      for B in Bed loop
         for Other in Boolean loop       --  from either side
            declare
               Front  : constant Boolean := B in With_Kit | With_Salt | Crock_And_Kit;
               Pad    : constant Boolean := B in With_Crock | Crock_And_Kit;
               Turn   : constant Float := (if Other then -0.61 else Aslant);
               Along  : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
               Across : constant Vec3 := Vec3'(-Along.Y, Along.X, 0.0) * (if Other then -1.0 else 1.0);
               Feet   : constant Vec3 := Here - Across * 1.02 - Along * (if Front then 0.34 else 0.0);
               Loaded : CF.Bone_Array (1 .. Load);
               Rooms  : array (1 .. Load) of Extent;

               function Lies (Number : Positive) return Castle.Poses.Frame is
                 (FS.On_Cart (Here, Turn, Number, Front, Pad));
            begin
               CF.Begin_Frame;
               FS.Put_On_Cart (Here, Turn, Load, Front, Pad);
               Loaded := CF.Bones (0 .. Load - 1);
               for J in Rooms'Range loop
                  Rooms (J) := Room_Along ((J - 1) * Boxes_Each, J * Boxes_Each - 1, Along, Across, Up);
               end loop;
               for N in 1 .. Load loop
                  for Count in 1 .. Natural'Min (2, N) loop
                     declare
                        Rest   : constant Natural := N - Count;      --  lie there all the while
                        --  Of two, the one that lies further over goes first.
                        First  : constant Positive :=
                          (if Count = 2 and then Dot (Lies (N - 1).O - Lies (N).O, Across) > 0.0 then N - 1 else N);
                        function Number (K : Positive) return Positive is (if K = 1 then First else 2 * N - 1 - First);
                        Places : constant FS.Resting := [for K in 1 .. Count => Lies (Number (K))];
                        Which  : constant String :=
                          Img (Count) & " of " & Img (N) & " fish, " & B'Image & (if Other then ", other side" else "");
                        Last   : array (1 .. Count) of Marks;
                     begin
                        Cases := Cases + 1;
                        for S in 0 .. Steps loop
                           declare
                              Aboard : constant Float := Float (S) / Float (Steps);
                              Work   : constant Castle.Equipment.Hand_Work :=
                                Castle.Hand_Tools.Over_Side (Feet, Across, Here, Aboard);
                              --  Out over the board, and drawn in as far as arms of a middling length do it.
                              Palms  : constant Castle.Poses.Frame :=
                                (X => (Across.Y, -Across.X, 0.0), Y => Across, Z => Up,
                                 O => Work.Target - Across * (0.14 * Work.Progress));
                              Held   : CF.Bone_Array (1 .. Count);
                              Room   : array (1 .. Count) of Extent;
                           begin
                              CF.Begin_Frame;
                              FS.Carry (Palms, Count);
                              Held := CF.Bones (0 .. Count - 1);
                              CF.Begin_Frame;
                              FS.Put_On_Cart (Here, Turn, Rest, Front, Pad);
                              FS.Pass (Palms, Places, Here.Z + Board, Aboard);
                              Need (Once, CF.Bone_Count = N and then CF.Box_Count = N * Boxes_Each
                                    and then CF.Bones (0 .. Rest - 1) = Loaded (1 .. Rest),
                                    Which);
                              if S = 0 then
                                 Need (Exact, CF.Bones (Rest .. N - 1) = Held, Which & " in the hands");
                              end if;
                              for K in 1 .. Count loop
                                 declare
                                    J   : constant Natural := Rest + K - 1;
                                    Now : constant Marks := Marks_Of (J);
                                    E   : Extent renames Room (K);
                                 begin
                                    if S = Steps then
                                       Need (Exact, CF.Bones (J .. J) = Loaded (Number (K) .. Number (K)),
                                             Which & " on the bed");
                                    end if;
                                    if S > 0 then
                                       Most := Float'Max (Most, Moved (Now, Last (K)));
                                    end if;
                                    Last (K) := Now;
                                    Need (Whole, Sound (J), Which);
                                    E := Room_Along (J * Boxes_Each, (J + 1) * Boxes_Each - 1, Along, Across, Up);
                                    --  (the board on the worker's side is 51 to 55 cm from the middle of the bed)
                                    if E.Lo.Y < -0.51 and then E.Hi.Y > -0.55 then
                                       Least := Float'Min (Least, E.Lo.Z - Board);
                                    end if;
                                    Need (Apart, (K = 1 or else Clear (Room (1), E))
                                          and then (N > Under_Rim (B)
                                                    or else (for all M in 1 .. Rest => Clear (E, Rooms (M)))),
                                          Which & " at step " & Img (S));
                                 end;
                              end loop;
                           end;
                        end loop;
                     end;
                  end loop;
               end loop;
            end;
         end loop;
      end loop;
      CF.Begin_Frame;
      Check (Once, "over a cart's side: each fish once, the rest of the load to the bit as it lay," & Cases'Image
             & " times");
      Check (Exact, "first as they are carried and last as the load has them, to the bit");
      Check (Whole, "none is stretched or turned inside out on the way");
      Check (Most < 0.11, "none jumps: " & Cm (Most) & " at the most in a sixtieth of the reach");
      Check (Least > 0.05 and then Least < 1.0, "never less than " & Cm (Least) & " over the side board");
      Check (Apart, "two of them never meet, nor the load while it is under the tops of the boards");
   end Check_Pass;

   --  Let go from the string over a place in the store, whatever way whoever
   --  brings them has turned.
   procedure Check_Fall is
      Steps : constant := 32;
      Up    : constant Vec3 := (0.0, 0.0, 1.0);
      Cases : Natural := 0;
      Once, Exact, Whole, Down, Apart : Boolean := True;
      Most  : Float := 0.0;

      function Flat (V : Vec3) return Float is (Sqrt (V.X ** 2 + V.Y ** 2));
   begin
      for T in Turns - 4 .. Turns - 1 loop
         for Way in 0 .. 7 loop
            for Count in 0 .. Full loop
               declare
                  Turn  : constant Float := Turn_Of (T);
                  Hung  : constant FS.Resting :=
                    [for K in 1 .. 2 => Castle.Fishing_Tackle.On_String
                       (Here + Up * 1.05, Float (Way) * Ada.Numerics.Pi / 4.0, K)];
                  Shown : constant Natural := Natural'Min (2, Full - Count);
                  Piled : constant Natural := Count + Shown;
                  Which : constant String := "onto " & Img (Count) & " turned " & Img (Turn, 2) & ", way " & Img (Way);
                  Laid  : CF.Bone_Array (1 .. Full);
                  Last  : array (1 .. 2) of Marks;
                  High  : array (1 .. 2) of Float := [others => Float'Last];
               begin
                  Cases := Cases + 1;
                  Draw (Here, Turn, Full);
                  Laid := CF.Bones (0 .. Full - 1);
                  for S in 0 .. Steps loop
                     Draw (Here, Turn, Count);
                     FS.Fall (Hung, Here, Turn, Count, Float (S) / Float (Steps));
                     Need (Once, CF.Bone_Count = Piled and then CF.Box_Count = Piled * Boxes_Each
                           and then CF.Bones (0 .. Count - 1) = Laid (1 .. Count),
                           Which);
                     if S = Steps then
                        Need (Exact, CF.Bones (Count .. Piled - 1) = Laid (Count + 1 .. Piled), Which & " at last");
                     end if;
                     for K in 1 .. Shown loop
                        declare
                           J   : constant Natural := Count + K - 1;
                           Now : constant Marks := Marks_Of (J);
                        begin
                           if S = 0 then
                              --  (either one may be the first: each has the place on its own side)
                              Need (Exact, Drawn_At (J, Hung (1).O) or else Drawn_At (J, Hung (2).O), Which);
                           else
                              Most := Float'Max (Most, Moved (Now, Last (K)));
                           end if;
                           Last (K) := Now;
                           Need (Down, Middle_Of (J).Z <= High (K)
                                 and then Room_Of (J, Here, Turn).Lo.Z >= -Eps,
                                 Which);
                           High (K) := Middle_Of (J).Z;
                           Need (Whole, Sound (J, Least => 0.77), Which);
                        end;
                     end loop;
                     --  Two straight ways that do not cross come no closer than
                     --  the root of a half of the nearer of their two ends.
                     Need (Apart, Shown < 2 or else Flat (Middle_Of (Count + 1) - Middle_Of (Count))
                           >= 0.7 * Float'Min (Flat (Hung (2).O - Hung (1).O),
                                               Flat (FS.Position (Here, Turn, Count + 2)
                                                     - FS.Position (Here, Turn, Count + 1))),
                           Which);
                  end loop;
               end;
            end loop;
         end loop;
      end loop;
      CF.Begin_Frame;
      Check (Once, "let go from the string: each fish once, what lay there as it was," & Cases'Image & " times");
      Check (Exact, "from where they hang to where the store has them, to the bit");
      Check (Whole, "none is stretched or turned inside out as it falls");
      Check (Down, "always downward, and never below the boards");
      Check (Most < 0.08, "none jumps: " & Cm (Most) & " at the most in a thirty-second of the fall");
      Check (Apart, "the two do not cross");
   end Check_Fall;

begin
   Put_Line ("their look:");
   Check_Slots;
   Check_Skin;
   Put_Line ("by number:");
   Check_Numbers;
   Check_Carry;
   Put_Line ("where they lie:");
   Check_Places;
   Check_Lot;
   Check_Above;
   Put_Line ("the frame's figures:");
   Check_Budget;
   Put_Line ("on a cart:");
   Check_Cart;
   Put_Line ("out of the hands:");
   Check_Pass;
   Check_Fall;

   if Failed = 0 then
      Put_Line ("all checks passed");
   else
      Put_Line (Img (Failed) & " checks FAILED");
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Fish_Stock_Check;
