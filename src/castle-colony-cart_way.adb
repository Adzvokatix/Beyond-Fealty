with Ada.Unchecked_Deallocation;
with Castle.Road_Bounds;
separate (Castle.Colony)
procedure Cart_Way (From, Facing, To, To_Facing : Vec3; R : in out Castle.Nav.Route; Found : out Boolean;
                    Last_On_Foot : Boolean := False; Camp_Team : Natural := 0) is
   --  A way for a horse and cart, as its leader is to walk it (the spec, "A cart's own way"): from From, facing
   --  Facing, to within Way_Near_M of To (facing To_Facing within Way_Facing_Rad, where that is not nought),
   --  never turning sharper than a circle of Way_Turn_R_M, never back: a search over where the leader may be
   --  and the way it faces (a cell of Way_Cell_M and one of Way_Faces ways), Way_Step_M at a time straight on
   --  or round to either side, over ground a cart goes over (Cart_Ground: nothing over it it would go through;
   --  a rise of two blocks at most and a fall of four, with no change of row over a stone step).
   --  Check the line of the leader and the ground at each wheel. Keep the leader clear of a
   --  zone's but a stable's yard and the zone it sets out from (the lord's cart before the storehouse stands
   --  on the stockyard's staging; and the place it leaves and the place it goes to, within a metre, whatever
   --  lies beside them), within Way_Margin_M of the box of From and To.  The way is written into R, From first
   --  and To last (where To lies on ahead of where it came within Way_Near_M of it), with no stamps (it is walked as it is, not found again: Step_Cart_Trip); Found False and R
   --  untouched where there is none within Way_Nodes tries.  (Bed_Clear: and each place tried, where the cart's
   --  bed and its horse would then lie behind its leader, clear of a stable's pen and building: the spec, "A
   --  cart's bed and its horse clear".)
   --  Borrowing and a door approach are optional. Once under
   --  tow allow the full search to recover a load or return home.
   Budget : constant Positive :=
     (if Camp_Team > 0 and then (Loan.Cart = 0 or else Last_On_Foot) then Way_Nodes / 2 else Way_Nodes);
   --  Without a stable, Train_Clear's only obstacle (a pen
   --  or building) cannot be present. Include unfinished and
   --  departing yards when deciding whether to keep the test.
   Camp_Only : constant Boolean := Camp_Team > 0 and then
     (for all Z in 1 .. N_Zones => Zones (Z).Kind /= Stable_Zone);
   Pi : constant := Ada.Numerics.Pi;
   X0 : constant Float := Float'Min (From.X, To.X) - Way_Margin_M;
   Y0 : constant Float := Float'Min (From.Y, To.Y) - Way_Margin_M;
   NX : constant Integer := Integer (Float'Ceiling ((Float'Max (From.X, To.X) + Way_Margin_M - X0) / Way_Cell_M));
   NY : constant Integer := Integer (Float'Ceiling ((Float'Max (From.Y, To.Y) + Way_Margin_M - Y0) / Way_Cell_M));
   Want_Face : constant Boolean := abs To_Facing.X + abs To_Facing.Y > 0.5;
   Face_To   : constant Float := (if Want_Face then Arctan (To_Facing.Y, To_Facing.X) else 0.0);

   type Node is record
      X, Y, Th : Float := 0.0;
      Row      : Integer := 0;
      G, F     : Float := 0.0;
      Parent   : Natural := 0;
   end record;
   type Node_Array is array (Positive range <>) of Node;
   type Node_Access is access Node_Array;
   procedure Free is new Ada.Unchecked_Deallocation (Node_Array, Node_Access);
   type Flag_Array is array (Natural range <>) of Boolean;
   type Flag_Access is access Flag_Array;
   procedure Free is new Ada.Unchecked_Deallocation (Flag_Array, Flag_Access);
   type Index_Array is array (Positive range <>) of Positive;
   type Index_Access is access Index_Array;
   procedure Free is new Ada.Unchecked_Deallocation (Index_Array, Index_Access);
   --  (each block column of the box: 0 not looked at yet, 1 a cart may go over it, 2 not: by its zone)
   type Zone_Mark_Array is array (Natural range <>) of Interfaces.Unsigned_8;
   type Zone_Mark_Access is access Zone_Mark_Array;
   procedure Free is new Ada.Unchecked_Deallocation (Zone_Mark_Array, Zone_Mark_Access);

   Nodes : Node_Access;
   Seen  : Flag_Access;
   Heap  : Index_Access;
   Marks : Zone_Mark_Access;
   N_Nodes, N_Heap : Natural := 0;
   BX0 : constant Integer := B (X0);
   BY0 : constant Integer := B (Y0);
   BW  : constant Integer := Integer (Float'Ceiling (Float (NX) * Way_Cell_M * 4.0)) + 2;
   BH  : constant Integer := Integer (Float'Ceiling (Float (NY) * Way_Cell_M * 4.0)) + 2;

   --  (each block column of the box as a cart's ground, read once from a row: the row it was read from, the
   --  ground's top row found from it, and whether nothing stands over that a cart would go through.  The search
   --  reads the same columns from many places, mostly from the same row, and the world does not change while
   --  it runs: Cart_Ground's answer, read again only from another row.  Integer'First: not read yet.)
   type Ground_Memo is record
      Near  : Integer := Integer'First;
      Zg    : Integer := -1;
      Clear : Boolean := False;
   end record;
   type Ground_Memo_Array is array (Natural range <>) of Ground_Memo;
   type Ground_Memo_Access is access Ground_Memo_Array;
   procedure Free is new Ada.Unchecked_Deallocation (Ground_Memo_Array, Ground_Memo_Access);
   Grounds : Ground_Memo_Access;

   From_Zone : constant Natural := Zone_On (From.X, From.Y);   --  (the zone it stands on, out over which it may go)
   function Near_Ends (X, Y : Float) return Boolean is
     (Flat_Dist ((X, Y, 0.0), From) < 1.0 or else Flat_Dist ((X, Y, 0.0), To) < 1.0);

   --  Ground and permission read the same column. Keep the actual
   --  point as well for a stable gate and for ground beyond the box.
   package RB renames Castle.Road_Bounds;
   type Sample is record
      X, Y : Float;
      Bx, By : Integer;
   end record;
   function Sample_At (X, Y : Float) return Sample is ((X, Y, RB.Column (X), RB.Column (Y)));

   --  a cart may go over (X, Y) by whose ground it is: no zone's, or a stable's yard
   function Zone_Free (P : Sample) return Boolean is
      Bx : constant Integer := P.Bx;
      By : constant Integer := P.By;
      K  : Integer;
   begin
      if Bx - BX0 not in 0 .. BW - 1 or else By - BY0 not in 0 .. BH - 1 then
         return False;
      end if;
      K := (By - BY0) * BW + (Bx - BX0);
      if Marks (K) = 0 then
         declare
            Zq : constant Natural := Zone_Of_Block (Bx, By);
         begin
            Marks (K) := (if Zq = 0 or else (Zq = From_Zone and then not Is_Stable_Zone (Zq))
                             or else (Is_Stable_Zone (Zq) and then Stable_Part_At (P.X, P.Y) = Yard) then 1 else 2);
         end;
      end if;
      return Marks (K) = 1;
   end Zone_Free;

   --  The commons have no enclosing wall. Mark freestanding loads,
   --  posts, fire rings and other horses once per camp route.
   procedure Mark_Camp is
      procedure Block (P : Vec3; Radius : Float) is
      begin
         for Y in Integer'Max (0, B (P.Y - Radius) - BY0) .. Integer'Min (BH - 1, B (P.Y + Radius) - BY0) loop
            for X in Integer'Max (0, B (P.X - Radius) - BX0) .. Integer'Min (BW - 1, B (P.X + Radius) - BX0) loop
               Marks (Y * BW + X) := 3;
            end loop;
         end loop;
      end Block;
   begin
      Early_Hauls.Obstructions (Camp_Team, Block'Access);
   end Mark_Camp;

   --  Cart_Ground (X, Y, Near, Most), by the memo where (X, Y) lies in the box
   function Ground (P : Sample; Near, Most : Integer) return Integer is
      Bx : constant Integer := P.Bx;
      By : constant Integer := P.By;
   begin
      if Bx - BX0 not in 0 .. BW - 1 or else By - BY0 not in 0 .. BH - 1 then
         return Cart_Ground (P.X, P.Y, Near, Most);
      elsif Camp_Team > 0 and then Marks ((By - BY0) * BW + (Bx - BX0)) = 3 then
         return -1;
      end if;
      declare
         G : Ground_Memo renames Grounds ((By - BY0) * BW + (Bx - BX0));
      begin
         if G.Near /= Near then
            G.Near := Near;
            G.Zg := Top_By (Bx, By, Near);
            G.Clear := G.Zg >= 0 and then Cart_Clear_Over (Bx, By, G.Zg);
         end if;
         return (if G.Zg < 0 or else abs (G.Zg - Near) > Most or else not G.Clear then -1 else G.Zg);
      end;
   end Ground;
   function Ground (X, Y : Float; Near, Most : Integer) return Integer is
     (Ground (Sample_At (X, Y), Near, Most));

   --  The horse and cart follow the leader's exact steps. A branch
   --  can be the highest walking floor even where the team has just
   --  found a clear way beneath it. Keep ordinary landings and slopes.
   function At_Row (X, Y : Float; Row : Integer) return Vec3 is
      P : constant Vec3 := On_Ground (X, Y);
      Z : constant Float := Float (Row + 1) * 0.25;
   begin
      return (if Row >= 0 and then abs (P.Z - Z) > Float (Castle.Nav.Climb_B) * 0.25
              then (X, Y, Z) else P);
   end At_Row;

   function Seen_Index (X, Y, Th : Float) return Integer;

   --  A node has the same starting heading for all three choices.
   --  Each choice ends at its third sample, also the pose used to
   --  reject a turn that the camp team has already tried.
   type Pose is record
      X, Y, Th, U, V : Float;
   end record;
   procedure Try_Step (Start : Pose; Row, St : Integer; Tip : out Pose; Slot, Row1 : out Integer) is
      K_Turn : constant Float := Float (St) / Way_Turn_R_M;
      Rw     : Integer := Row;
      Last_X : Float := Start.X;
      Last_Y : Float := Start.Y;
      function At_S (S : Float) return Pose is
         Th, U, V : Float;
      begin
         if St = 0 then
            return (Start.X + S * Start.U, Start.Y + S * Start.V, Start.Th, Start.U, Start.V);
         end if;
         Th := Start.Th + S * K_Turn;
         U := Cos (Th);
         V := Sin (Th);
         return (Start.X + (V - Start.V) / K_Turn, Start.Y - (U - Start.U) / K_Turn, Th, U, V);
      end At_S;

      function Sides_Clear (P : Pose; Z : Integer) return Boolean is
         Nx : constant Float := -P.V * Way_Side_M;
         Ny : constant Float := P.U * Way_Side_M;
         Left : constant Sample := Sample_At (P.X + Nx, P.Y + Ny);
         Right : constant Sample := Sample_At (P.X - Nx, P.Y - Ny);
      begin
         return Zone_Free (Left) and then Zone_Free (Right)
           and then Ground (Left, Z, 2) >= 0 and then Ground (Right, Z, 2) >= 0
           and then (not Cart_Tracks_On or else
                      (Ground (P.X - P.V * Cart_Room_M, P.Y + P.U * Cart_Room_M, Z, 2) >= 0
                       and then Ground (P.X + P.V * Cart_Room_M, P.Y - P.U * Cart_Room_M, Z, 2) >= 0));
      end Sides_Clear;
   begin
      --  Avoid the fifteen clearance samples for a pose already
      --  visited. Never mark a new one until all the samples pass.
      Tip := At_S (Way_Step_M);
      Row1 := Row;
      if Camp_Only then
         Slot := Seen_Index (Tip.X, Tip.Y, Tip.Th);
         if Slot < 0 or else Seen (Slot) then
            Slot := -1;
            return;
         end if;
      end if;
      for J in 1 .. 3 loop
         declare
            P : constant Pose := (if J = 3 then Tip else At_S (Way_Step_M * Float (J) / 3.0));
            Centre : constant Sample := Sample_At (P.X, P.Y);
            Zg0 : constant Integer := Ground (Centre, Rw, 4);
            Zg  : constant Integer := (if Zg0 > Rw + 2 then -1 else Zg0);
            Ends : constant Boolean := Near_Ends (P.X, P.Y);
         begin
            --  A level paved landing is usable. Do not tow up or
            --  down a riser. Check the ground under both outer wheels
            --  as well as the narrower line walked by the leader.
            if Zg < 0 or else not (Ends or else Zone_Free (Centre))
              or else (Cart_Tracks_On and then Zg /= Rw and then
                         (Mat (Centre.Bx, Centre.By, Zg) = Fieldstone or else Mat (B (Last_X), B (Last_Y), Rw) = Fieldstone))
              or else (not Ends and then not Sides_Clear (P, Zg))
            then
               Slot := -1;
               return;
            end if;
            Last_X := P.X;
            Last_Y := P.Y;
            Rw := Zg;
         end;
      end loop;
      if not Camp_Only then
         Slot := Seen_Index (Tip.X, Tip.Y, Tip.Th);
      end if;
      Row1 := Rw;
   end Try_Step;

   function Seen_Index (X, Y, Th : Float) return Integer is
      Ix : constant Integer := Integer (Float'Floor ((X - X0) / Way_Cell_M));
      Iy : constant Integer := Integer (Float'Floor ((Y - Y0) / Way_Cell_M));
      Ang : Float := Th;
      It : Integer;
   begin
      if Ix not in 0 .. NX - 1 or else Iy not in 0 .. NY - 1 then
         return -1;
      end if;
      while Ang < 0.0 loop
         Ang := Ang + 2.0 * Pi;
      end loop;
      while Ang >= 2.0 * Pi loop
         Ang := Ang - 2.0 * Pi;
      end loop;
      It := Integer (Float'Rounding (Ang / (2.0 * Pi / Float (Way_Faces)))) mod Way_Faces;
      return (Iy * NX + Ix) * Way_Faces + It;
   end Seen_Index;

   procedure Push (K : Positive) is
      J : Positive;
   begin
      N_Heap := N_Heap + 1;
      J := N_Heap;
      Heap (J) := K;
      while J > 1 and then Nodes (Heap (J / 2)).F > Nodes (Heap (J)).F loop
         declare
            Tmp : constant Positive := Heap (J / 2);
         begin
            Heap (J / 2) := Heap (J);
            Heap (J) := Tmp;
         end;
         J := J / 2;
      end loop;
   end Push;

   function Pop return Positive is
      Top : constant Positive := Heap (1);
      J   : Positive := 1;
   begin
      Heap (1) := Heap (N_Heap);
      N_Heap := N_Heap - 1;
      loop
         declare
            L : constant Natural := 2 * J;
            M_Least : Positive := J;
         begin
            if L <= N_Heap and then Nodes (Heap (L)).F < Nodes (Heap (M_Least)).F then
               M_Least := L;
            end if;
            if L + 1 <= N_Heap and then Nodes (Heap (L + 1)).F < Nodes (Heap (M_Least)).F then
               M_Least := L + 1;
            end if;
            exit when M_Least = J;
            declare
               Tmp : constant Positive := Heap (M_Least);
            begin
               Heap (M_Least) := Heap (J);
               Heap (J) := Tmp;
            end;
            J := M_Least;
         end;
      end loop;
      return Top;
   end Pop;

   function Faces_Right (Th : Float) return Boolean is
      D : Float := Th - Face_To;
   begin
      if not Want_Face then
         return True;
      end if;
      while D > Pi loop
         D := D - 2.0 * Pi;
      end loop;
      while D < -Pi loop
         D := D + 2.0 * Pi;
      end loop;
      return abs D <= Way_Facing_Rad;
   end Faces_Right;

   --  (Bed_Clear) whether a body whose middle is (Mx, My), lying along Th, Half_L either way and Half_W either
   --  side, is clear of a stable's pen and building (Over_Stable)
   function Body_Clear (Mx, My, Th, Half_L, Half_W : Float; N_L : Positive) return Boolean is
     (not Over_Stable (Mx, My, Th, Half_L, Half_W, N_L));

   --  (Bed_Clear) whether horse and cart behind a leader come to (X, Y) from place K lie clear, as Step_Trains
   --  puts them: the horse's middle Horse_Back_M back along the way, facing along it from 0.6 m behind that to
   --  0.6 m before; the cart's Cart_Back_M back, pointing at the way 1.4 m on.  The way back runs by the places
   --  of the search to From; what lies further back is on the way they came by, as they stand, not looked at.
   function Train_Clear (K : Positive; X, Y : Float) return Boolean is
      type Five is array (1 .. 5) of Float;
      Ds     : constant Five := (Horse_Back_M - 0.6, Horse_Back_M, Horse_Back_M + 0.6, Cart_Back_M - 1.4, Cart_Back_M);
      Px, Py : Five := (others => 0.0);
      Got    : Natural := 0;
      Ax     : Float := X;
      Ay     : Float := Y;
      Walked : Float := 0.0;
      J      : Natural := K;
   begin
      while J > 0 and then Got < 5 loop
         declare
            Bx : constant Float := Nodes (J).X;
            By : constant Float := Nodes (J).Y;
            L  : constant Float := Sqrt ((Bx - Ax) * (Bx - Ax) + (By - Ay) * (By - Ay));
         begin
            while Got < 5 and then Walked + L >= Ds (Got + 1) loop
               Got := Got + 1;
               declare
                  F : constant Float := (if L > 1.0E-6 then (Ds (Got) - Walked) / L else 0.0);
               begin
                  Px (Got) := Ax + (Bx - Ax) * F;
                  Py (Got) := Ay + (By - Ay) * F;
               end;
            end loop;
            Walked := Walked + L;
            Ax := Bx;
            Ay := By;
            J := Nodes (J).Parent;
         end;
      end loop;
      if Got >= 3 and then not Body_Clear (Px (2), Py (2), Arctan (Py (1) - Py (3), Px (1) - Px (3)),
                                           Horse_Half_L_M, Horse_Half_W_M, 3)
      then
         return False;
      end if;
      if Got = 5 and then not Body_Clear (Px (5), Py (5), Arctan (Py (4) - Py (5), Px (4) - Px (5)),
                                          Bed_Half_L_M, Bed_Half_W_M, 5)
      then
         return False;
      end if;
      return True;
   end Train_Clear;

   --  A cart keeps to a road. Cache the exact answer per column.
   use type RB.Mark;
   type Road_Access is access RB.Grid;
   procedure Free is new Ada.Unchecked_Deallocation (RB.Grid, Road_Access);
   Roads : Road_Access;

   procedure Mark_Roads is
      Paths : RB.Boxes (1 .. N_Paths);
   begin
      for K in Paths'Range loop
         declare
            C : constant Column_Box := Box_Of (Path_List (K));
         begin
            Paths (K) := (C.X0, C.X1, C.Y0, C.Y1);
         end;
      end loop;
      RB.Prepare (Roads.all, Paths, Road_Reach_M);
   end Mark_Roads;

   function Road_At (X, Y : Float) return RB.Mark is
      Bx : constant Integer := RB.Column (X);
      By : constant Integer := RB.Column (Y);
   begin
      if By not in Roads'Range (1) or else Bx not in Roads'Range (2) then
         return RB.Off_Strip;
      end if;
      if Roads (By, Bx) = RB.Unchecked then
         Roads (By, Bx) := (if Strip_Or_Between (Bx, By) then RB.On_Strip else RB.Off_Strip);
      end if;
      return Roads (By, Bx);
   end Road_At;
   function On_Road (X, Y : Float) return Boolean is (Road_At (X, Y) = RB.On_Strip);
   --  How far off a road the place (X, Y), faced Th, is reckoned: nought with the whole of a bed's breadth on
   --  path there; a quarter of a metre for each side of the bed that is off it, its middle on; else how far
   --  the nearest path's ground lies, looked for the eight ways round it half a metre at a time, Road_Reach_M
   --  at the most.  The search goes by a place's way so far and how far it still is, as it did, and by this
   --  on top (Road_Pull_K times it): of the places as far along, the one on the road is tried first, and a
   --  road a few metres off the straight way is taken; one that leads far round is left for the straight way.
   --  (By a stable, within Road_Reach_M of its ground, a place off the road is reckoned as one far from any:
   --  nothing draws a cart toward a road from there, and its way out of the yard is chosen as it was.  Drawn
   --  to the road from inside the yard, a cart cut the corner of the pen: its bed over it 0.6 s once in five
   --  trips of the game as it is played, and never without the pull.)
   function By_Stable (X, Y : Float) return Boolean is
     (for some Z in 1 .. N_Zones =>
        Zones (Z).Kind = Stable_Zone
        and then X >= Zones (Z).Lo.X - Road_Reach_M and then X <= Zones (Z).Hi.X + Road_Reach_M
        and then Y >= Zones (Z).Lo.Y - Road_Reach_M and then Y <= Zones (Z).Hi.Y + Road_Reach_M);
   function Road_Off (X, Y, Th : Float) return Float is
      Ways_X : constant array (1 .. 8) of Float := [1.0, 0.7071, 0.0, -0.7071, -1.0, -0.7071, 0.0, 0.7071];
      Ways_Y : constant array (1 .. 8) of Float := [0.0, 0.7071, 1.0, 0.7071, 0.0, -0.7071, -1.0, -0.7071];
      R : Float := 0.5;
      Centre : RB.Mark;
   begin
      if not Cart_Roads_On then
         return 0.0;
      end if;
      Centre := Road_At (X, Y);
      if Centre = RB.On_Strip then
         return (if On_Road (X - Sin (Th) * Bed_Half_W_M, Y + Cos (Th) * Bed_Half_W_M) then 0.0 else 0.25)
           + (if On_Road (X + Sin (Th) * Bed_Half_W_M, Y - Cos (Th) * Bed_Half_W_M) then 0.0 else 0.25);
      elsif Centre = RB.Distant or else By_Stable (X, Y) then
         return Road_Reach_M + 0.5;
      end if;
      while R <= Road_Reach_M loop
         for W in 1 .. 8 loop
            if On_Road (X + R * Ways_X (W), Y + R * Ways_Y (W)) then
               return R + 0.5;
            end if;
         end loop;
         R := R + 0.5;
      end loop;
      return Road_Reach_M + 0.5;
   end Road_Off;

   --  A one-metre footpath can take the leader but leave the team
   --  boxed between houses. Park only on laid paving wide enough
   --  for both wheels, using the actual heading at this node.
   function Landing (X, Y, Heading : Float; Row : Integer) return Boolean is
      U : constant Float := Cos (Heading);
      V : constant Float := Sin (Heading);
      function Paved (S : Float) return Boolean is
         Xb : constant Float := X - S * V;
         Yb : constant Float := Y + S * U;
         Z : constant Integer := Ground (Xb, Yb, Row, 1);
      begin
         return Z >= 0 and then Mat (B (Xb), B (Yb), Z) = Footpath and then Strip_Or_Between (B (Xb), B (Yb));
      end Paved;
   begin
      return Paved (0.0) and then Paved (Cart_Room_M) and then Paved (-Cart_Room_M);
   end Landing;

   Goal_Node : Natural := 0;
   Stop_Node : Natural := 0;
   --  Even the tail of the cart should gain ground on the doorway.
   Stop_D    : Float := Float'Min (Door_Walk_M, Flat_Dist (From, To) - Cart_Back_M - Bed_Half_L_M);
   Short     : Boolean := False;
begin
   Cart_Searches := Cart_Searches + 1;
   Found := False;
   if NX > Way_Cells_Most or else NY > Way_Cells_Most or else abs Facing.X + abs Facing.Y < 0.1 then
      return;
   end if;
   Nodes := new Node_Array (1 .. Budget);
   Seen := new Flag_Array'(0 .. NX * NY * Way_Faces - 1 => False);
   Heap := new Index_Array (1 .. Budget);
   Marks := new Zone_Mark_Array'(0 .. BW * BH - 1 => 0);
   if Camp_Team > 0 then
      Mark_Camp;
   end if;
   if Cart_Roads_On then
      Roads := new RB.Grid (BY0 .. BY0 + BH - 1, BX0 .. BX0 + BW - 1);
      if Camp_Team > 0 then
         Mark_Roads;
      else
         Roads.all := [others => [others => RB.Unchecked]];
      end if;
   end if;
   Grounds := new Ground_Memo_Array (0 .. BW * BH - 1);
   N_Nodes := 1;
   Nodes (1) := (X => From.X, Y => From.Y, Th => Arctan (Facing.Y, Facing.X), Row => B (From.Z) - 1,
                 G => 0.0, F => Flat_Dist (From, To), Parent => 0);
   Push (1);
   while N_Heap > 0 and then Goal_Node = 0 loop
      declare
         K : constant Positive := Pop;
         Nk : constant Node := Nodes (K);
         Start : constant Pose := (Nk.X, Nk.Y, Nk.Th, Cos (Nk.Th), Sin (Nk.Th));
      begin
         for St in -1 .. 1 loop
            exit when N_Nodes >= Budget;
            declare
               Tip : Pose;
               Row1, Si : Integer;
            begin
               Try_Step (Start, Nk.Row, St, Tip, Si, Row1);
               if Si >= 0 and then not Seen (Si) then
                  declare
                     X1 : constant Float := Tip.X;
                     Y1 : constant Float := Tip.Y;
                     Th1 : constant Float := Tip.Th;
                  begin
                     if Camp_Only or else not Bed_Clear_On or else Train_Clear (K, X1, Y1) then
                        Seen (Si) := True;
                        N_Nodes := N_Nodes + 1;
                        declare
                           Off : constant Float := Road_Off (X1, Y1, Th1);
                           --  At most half a metre of bias with the bed's
                           --  centre on paving. Charge the whole distance
                           --  across rough ground, except in the turning yard.
                           --  The narrow search used the distance to a
                           --  road only to break ties, with no field cost.
                           Rough : constant Boolean :=
                             Cart_Tracks_On and then Off > 0.5 and then not By_Stable (X1, Y1);
                           G1 : constant Float := Nk.G + Way_Step_M *
                             ((if St = 0 then 1.0 else 1.05) + (if Rough then Road_Field_Cost else 0.0));
                        begin
                           Nodes (N_Nodes) := (X => X1, Y => Y1, Th => Th1, Row => Row1, G => G1,
                                               F => G1 + Flat_Dist ((X1, Y1, 0.0), To) + Road_Pull_K * Off,
                                               Parent => K);
                        end;
                        if Flat_Dist ((X1, Y1, 0.0), To) <= Way_Near_M and then Faces_Right (Th1) then
                           Goal_Node := N_Nodes;
                           exit;
                        end if;
                        if Last_On_Foot and then Cart_Tracks_On and then Flat_Dist ((X1, Y1, 0.0), To) < Stop_D
                          and then Landing (X1, Y1, Th1, Row1)
                        then
                           Stop_Node := N_Nodes;
                           Stop_D := Flat_Dist ((X1, Y1, 0.0), To);
                        end if;
                        Push (N_Nodes);
                     end if;
                  end;
               end if;
            end;
         end loop;
         exit when N_Nodes >= Budget;
      end;
   end loop;
   if Goal_Node = 0 and then Stop_Node /= 0 then
      declare
         S : Node renames Nodes (Stop_Node);
         Point : constant Vec3 := At_Row (S.X, S.Y, S.Row);
         Walk : constant Castle.Nav.Route :=
           (if Camp_Team > 0 then Castle.Nav.Plan (Point, To, Budget => 2_000, Within => Own_Region)
            else Castle.Nav.Plan (Point, To, Within => Own_Region));
      begin
         if Castle.Nav."=" (Walk.Result, Castle.Nav.Found) and then Castle.Nav.Length (Walk) <= Door_Walk_M then
            Goal_Node := Stop_Node;
            Short := True;
         end if;
      end;
   end if;
   if Goal_Node > 0 then
      declare
         N : Natural := 0;
         K : Natural := Goal_Node;
         G : Node renames Nodes (Goal_Node);
         --  (To itself last where it lies on ahead of the last place: one passed by within Way_Near_M is not gone
         --  back to, which would turn its leader back over horse and cart at the end)
         To_Ahead : constant Boolean := not Short and then (To.X - G.X) * Cos (G.Th) + (To.Y - G.Y) * Sin (G.Th) > 0.05
           and then (Camp_Team = 0 or else Ground (To.X, To.Y, G.Row, Castle.Nav.Climb_B) >= 0);
      begin
         while K > 0 loop                      --  (how many: the nodes back to From, and To)
            N := N + 1;
            K := Nodes (K).Parent;
         end loop;
         if To_Ahead then
            N := N + 1;
         end if;
         if N <= Castle.Nav.Max_Points then
            K := Goal_Node;
            for J in reverse 1 .. (if To_Ahead then N - 1 else N) loop
               R.Pts (J).P := (if Nodes (K).Parent = 0 then From
                              else At_Row (Nodes (K).X, Nodes (K).Y, Nodes (K).Row));
               K := Nodes (K).Parent;
            end loop;
            if To_Ahead then
               --  To is beyond the final node. Check its own column
               --  before using a lower floor near the last clear step.
               R.Pts (N).P := At_Row (To.X, To.Y, Ground (To.X, To.Y, G.Row, Castle.Nav.Climb_B));
            end if;
            for J in 1 .. N loop
               R.Pts (J).D := (if J = 1 then 0.0 else R.Pts (J - 1).D + Flat_Dist (R.Pts (J - 1).P, R.Pts (J).P));
               R.Pts (J).T := R.Pts (J).D / Castle.Nav.Walk_Speed;
            end loop;
            R.N := N;
            R.Result := Castle.Nav.Found;
            R.N_Stamps := 0;
            R.Overflow := False;
            Found := True;
         end if;
      end;
   end if;
   Free (Nodes);
   Free (Seen);
   Free (Heap);
   Free (Marks);
   Free (Grounds);
   if Roads /= null then
      Free (Roads);
   end if;
end Cart_Way;
