with Ada.Real_Time;
with Ada.Unchecked_Deallocation;
with Ada.Containers.Hashed_Sets;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Blocks; use Castle.Blocks;

package body Castle.Nav is

   use Interfaces;

   Columns_Src : Column_Reader;
   Blocks_Src  : Block_Reader;
   Version_Src : Version_Reader;
   Changes_Src : Changes_Reader;
   Shut_Src    : Shut_Reader;

   ---------------------------------------------------------------- the map

   type Packed_Floor is record
      Z     : Integer_16 := 0;
      Head  : Unsigned_8 := 0;
      Water : Unsigned_8 := 0;
      Speed : Float := 0.0;
   end record;
   type Packed_Floors is array (1 .. Max_Floors) of Packed_Floor;
   type Cell is record
      N : Natural range 0 .. Max_Floors := 0;
      F : Packed_Floors;
   end record;
   Empty : constant Cell := (N => 0, F => <>);

   type Cell_Grid is array (0 .. Cells_Per_Stack - 1, 0 .. Cells_Per_Stack - 1) of Cell;

   --  The pieces of a stack's ground: floors joined by a step either way,
   --  numbered 1 .. N_Comp (0: a floor not walked on).  Edges: which sides
   --  of the stack each piece reaches (1 east, 2 west, 4 north, 8 south).
   --  A border holds the pairs of pieces a step joins across the stack's
   --  east or north edge, as the two stacks were (their versions).
   Max_Comps : constant := Cells_Per_Stack * Cells_Per_Stack * Max_Floors;
   type Comp_Grid is array (0 .. Cells_Per_Stack - 1, 0 .. Cells_Per_Stack - 1, 1 .. Max_Floors) of Unsigned_16;
   type Edge_Masks is array (1 .. Max_Comps) of Unsigned_8;
   Max_Links : constant := Cells_Per_Stack * Max_Floors * Max_Floors;
   type Link is record
      Here, There : Unsigned_16 := 0;
   end record;
   type Link_Array is array (1 .. Max_Links) of Link;
   type Border is record
      Valid         : Boolean := False;
      My_V, Their_V : Natural := 0;
      N             : Natural := 0;
      L             : Link_Array;
   end record;

   --  A stack's pieces of ground for one kind of going: a serf's (walking
   --  and wading, to Wade_B rows), or going no deeper than fewer rows (a
   --  herd's dry ways).  Shape: for the dry ones, the stack's Shape they
   --  were worked out at (0: not yet).
   type Label_Set is record
      Comp    : Comp_Grid := [others => [others => [others => 0]]];
      N_Comp  : Natural := 0;
      Edges   : Edge_Masks := [others => 0];
      East, North : Border;
      Shape   : Natural := 0;
   end record;
   type Label_Set_Access is access all Label_Set;
   procedure Free_Set is new Ada.Unchecked_Deallocation (Label_Set, Label_Set_Access);
   type Dry_Sets is array (0 .. Wade_B - 1) of Label_Set_Access;

   type Stack_Nav is record
      Version : Natural := 0;            --  the ground's version it is read at
      Shape   : Natural := 0;            --  moves only when a cell of it changes (borders and dry pieces go by this)
      Cells   : Cell_Grid;
      Walk    : aliased Label_Set;       --  a serf's pieces, worked out with the cells
      Dry     : Dry_Sets := [others => null];   --  by rows of water gone through: when a plan first asks
   end record;
   type Stack_Nav_Access is access Stack_Nav;
   procedure Free_Stack is new Ada.Unchecked_Deallocation (Stack_Nav, Stack_Nav_Access);

   procedure Free (P : in out Stack_Nav_Access) is
   begin
      if P /= null then
         for D of P.Dry loop
            if D /= null then
               Free_Set (D);
            end if;
         end loop;
         Free_Stack (P);
      end if;
   end Free;

   Stacks_XY : constant := Cells_XY / Cells_Per_Stack;
   type Nav_Grid is array (0 .. Stacks_XY - 1, 0 .. Stacks_XY - 1) of Stack_Nav_Access;
   type Nav_Grid_Access is access Nav_Grid;
   Navs : constant Nav_Grid_Access := new Nav_Grid;

   Shapes : Natural := 0;           --  the count Shape is stamped from
   Built : Natural := 0;            --  stacks (re)built during the current call
   Last  : Stats;
   Tot   : Totals_Rec;
   Slow  : Slow_List;

   function Ground_Speed (M : Material) return Float is
     (case M is
         when Footpath | Plank             => Best_Speed,
         when Grass | Dirt                 => 1.0,
         when Gravel | Placer_Gravel | Clay => 0.9,
         when Trunk                        => 0.8,
         when Sand                         => 0.75,
         when Bog_Iron                     => 0.6,
         when Shingle | Thatch | Air | Castle.Blocks.Water => 0.0,   --  roofs are not walked on
         when others                       => 0.85);   --  rock, ore, a boulder's top

   function Brush_Speed (M : Material) return Float is
     (case M is
         when Tall_Grass                           => 0.92,
         when Wild_Grain                           => 0.7,
         when Wild_Vegetables                      => 0.85,
         when Berry_Bush | Bare_Bush               => 0.4,
         when Crown                                => 0.5,
         when others                               => 1.0);

   Wading : constant array (0 .. Wade_B) of Float := [1.0, 0.55, 0.3];

   Kept   : Kept_List (1 .. Max_Kept);
   Kept_N : Natural := 0;
   function In_Box (B : Kept_Box; X, Y : Float) return Boolean is
     (X >= B.X0 and then X < B.X1 and then Y >= B.Y0 and then Y < B.Y1);
   function Kept_Cell (Cx, Cy : Integer) return Boolean is
      X : constant Float := (Float (Cx) + 0.5) * Cell_M;
      Y : constant Float := (Float (Cy) + 0.5) * Cell_M;
   begin
      for K in 1 .. Kept_N loop
         declare
            G : Kept_Ground renames Kept (K);
            Pos, Neg : Boolean := False;
         begin
            for I in 1 .. 4 loop
               declare
                  A : constant Vec3 := G.Corner (I);
                  B : constant Vec3 := G.Corner (I mod 4 + 1);
                  Cr : constant Float := (B.X - A.X) * (Y - A.Y) - (B.Y - A.Y) * (X - A.X);
               begin
                  if Cr > 0.0 then
                     Pos := True;
                  elsif Cr < 0.0 then
                     Neg := True;
                  end if;
               end;
            end loop;
            if not (Pos and then Neg) and then not In_Box (G.But_A, X, Y) and then not In_Box (G.But_B, X, Y) then
               return True;
            end if;
         end;
      end loop;
      return False;
   end Kept_Cell;

   --  Buildings walked where they are drawn (the spec, Set_Drawn).
   Drawn   : Drawn_List (1 .. Max_Drawn);
   Drawn_N : Natural := 0;
   Drawn_Bound : array (1 .. Max_Drawn) of Kept_Box;      --  (all of each lies in it: most cells are not looked at twice)
   --  Two four-cornered pieces overlap (more than along an edge): no side
   --  of either has the other wholly beyond it.
   function Overlap (A, B : Kept_Corners) return Boolean is
      Eps : constant := 0.001;
      function Apart (P, Q : Kept_Corners) return Boolean is
      begin
         for I in 1 .. 4 loop
            declare
               E  : constant Vec3 := P (I mod 4 + 1) - P (I);
               Nx : constant Float := -E.Y;
               Ny : constant Float := E.X;
               P_Lo, Q_Lo : Float := Float'Last;
               P_Hi, Q_Hi : Float := Float'First;
            begin
               for K in 1 .. 4 loop
                  P_Lo := Float'Min (P_Lo, P (K).X * Nx + P (K).Y * Ny);
                  P_Hi := Float'Max (P_Hi, P (K).X * Nx + P (K).Y * Ny);
                  Q_Lo := Float'Min (Q_Lo, Q (K).X * Nx + Q (K).Y * Ny);
                  Q_Hi := Float'Max (Q_Hi, Q (K).X * Nx + Q (K).Y * Ny);
               end loop;
               if P_Hi <= Q_Lo + Eps * Sqrt (Nx * Nx + Ny * Ny) or else Q_Hi <= P_Lo + Eps * Sqrt (Nx * Nx + Ny * Ny) then
                  return True;
               end if;
            end;
         end loop;
         return False;
      end Apart;
   begin
      return not Apart (A, B) and then not Apart (B, A);
   end Overlap;
   function Inside (Q : Kept_Corners; X, Y : Float) return Boolean is
      Pos, Neg : Boolean := False;
   begin
      for I in 1 .. 4 loop
         declare
            A  : constant Vec3 := Q (I);
            B  : constant Vec3 := Q (I mod 4 + 1);
            Cr : constant Float := (B.X - A.X) * (Y - A.Y) - (B.Y - A.Y) * (X - A.X);
         begin
            if Cr > 0.0 then
               Pos := True;
            elsif Cr < 0.0 then
               Neg := True;
            end if;
         end;
      end loop;
      return not (Pos and then Neg);
   end Inside;
   --  What the list says of a cell: nothing, no floor, or one floor at row Z
   --  walked at Speed; and Slowed, whether its floors are a wall's slow ones
   --  (a hovel's).  Every building's walls first (and its doorways, which
   --  hold a cell open), then the boxes.
   type Drawn_Says is (As_It_Is, Shut, Level);
   procedure Drawn_Cell (Cx, Cy : Integer; Says : out Drawn_Says; Z : out Integer; Speed : out Float;
                         Slowed : out Boolean) is
      X0 : constant Float := Float (Cx) * Cell_M;
      Y0 : constant Float := Float (Cy) * Cell_M;
      X1 : constant Float := X0 + Cell_M;
      Y1 : constant Float := Y0 + Cell_M;
      Xm : constant Float := (X0 + X1) / 2.0;
      Ym : constant Float := (Y0 + Y1) / 2.0;
      Sq : constant Kept_Corners := [(X0, Y0, 0.0), (X1, Y0, 0.0), (X1, Y1, 0.0), (X0, Y1, 0.0)];
      function Near (K : Positive) return Boolean is
        (not (X1 <= Drawn_Bound (K).X0 or else X0 >= Drawn_Bound (K).X1
              or else Y1 <= Drawn_Bound (K).Y0 or else Y0 >= Drawn_Bound (K).Y1));
      Walled, Held, Slow : Boolean := False;
   begin
      Says := As_It_Is;
      Z := 0;
      Speed := Best_Speed;
      Slowed := False;
      for K in 1 .. Drawn_N loop
         if Near (K) then
            declare
               D : Drawn_House renames Drawn (K);
            begin
               for W in 1 .. D.Doors loop
                  Held := Held or else Inside (D.Door (W), Xm, Ym);
               end loop;
               for W in 1 .. D.Walls loop
                  if Overlap (Sq, D.Wall (W)) then
                     if D.Slow and then W < D.Solid_From then
                        Slow := True;
                     else
                        Walled := True;
                     end if;
                  end if;
               end loop;
            end;
         end if;
      end loop;
      if Walled and then not Held then
         Says := Shut;
         return;
      end if;
      Slowed := Slow and then not Held;
      --  (of two boxes it lies in, the one its middle is in)
      for Pass in 1 .. 2 loop
         for K in 1 .. Drawn_N loop
            if Near (K) then
               declare
                  B : Kept_Box renames Drawn (K).Box;
               begin
                  if not Drawn (K).Ground_Kept and then (if Drawn (K).Whole
                      then Pass = 1 and then X0 >= B.X0 - 0.001 and then X1 <= B.X1 + 0.001
                           and then Y0 >= B.Y0 - 0.001 and then Y1 <= B.Y1 + 0.001
                      else (Pass = 1 and then Xm >= B.X0 and then Xm < B.X1 and then Ym >= B.Y0 and then Ym < B.Y1)
                           or else (Pass = 2 and then X1 > B.X0 and then X0 < B.X1 and then Y1 > B.Y0 and then Y0 < B.Y1))
                  then
                     Says := Level;
                     Z := Drawn (K).Z;
                     Speed := (if Slowed then Wall_Speed else Drawn (K).Speed);
                     return;
                  end if;
               end;
            end if;
         end loop;
      end loop;
   end Drawn_Cell;

   --  A cell's floors from its four columns.  A floor at row Z needs every
   --  column open from Z up for Head_B rows (nothing in the way of the
   --  body), and at least two of them standing on ground no more than a
   --  block below Z (a hole or a step in the rest of the footprint is
   --  stepped over).
   procedure Build_Cell (Cx, Cy : Integer; C : out Cell) is
      Bx0  : constant Integer := Cx * Cell_B;
      By0  : constant Integer := Cy * Cell_B;
      Cols : array (0 .. 3) of Castle.Water.Column;
      Cand : array (1 .. 4 * Castle.Water.Max_Stretch) of Integer := [others => 0];
      NC   : Natural := 0;
      Hold : array (0 .. 3) of Natural;
      Known : Boolean;
      Slowed : Boolean := False;       --  (a hovel's wall as drawn: its floors are Wall_Speed)
   begin
      C := Empty;
      if Shut_Src /= null and then Shut_Src (Cx, Cy) then
         return;
      end if;
      if Drawn_N > 0 then
         declare
            Says  : Drawn_Says;
            Z     : Integer;
            Speed : Float;
         begin
            Drawn_Cell (Cx, Cy, Says, Z, Speed, Slowed);
            if Says = Shut then
               return;
            elsif Says = Level then
               C.N := 1;
               C.F (1) := (Z => Integer_16 (Z), Head => 255, Water => 0, Speed => Speed);
               return;
            end if;
         end;
      end if;
      for K in 0 .. 3 loop
         Columns_Src (Bx0 + K mod 2, By0 + K / 2, Cols (K), Known);
         if not Known then
            return;
         end if;
         for S in 1 .. Cols (K).N loop
            declare
               Z   : constant Integer := Cols (K).S (S).Floor;
               New_One : Boolean := True;
            begin
               for I in 1 .. NC loop
                  if Cand (I) = Z then
                     New_One := False;
                  end if;
               end loop;
               if New_One then
                  NC := NC + 1;
                  Cand (NC) := Z;
               end if;
            end;
         end loop;
      end loop;
      --  highest first
      for I in 2 .. NC loop
         declare
            V : constant Integer := Cand (I);
            J : Natural := I - 1;
         begin
            while J >= 1 and then Cand (J) < V loop
               Cand (J + 1) := Cand (J);
               J := J - 1;
            end loop;
            Cand (J + 1) := V;
         end;
      end loop;

      for Ci in 1 .. NC loop
         exit when C.N = Max_Floors;
         declare
            Z       : constant Integer := Cand (Ci);
            Open    : Boolean := True;
            Support : Natural := 0;
            Head    : Integer := 255;
            Water   : Integer := 0;
            Sum     : Float := 0.0;
         begin
            for K in 0 .. 3 loop
               Hold (K) := 0;
               for S in 1 .. Cols (K).N loop
                  if Cols (K).S (S).Floor <= Z and then Cols (K).S (S).Ceil >= Z + Head_B then
                     Hold (K) := S;
                     exit;
                  end if;
               end loop;
               if Hold (K) = 0 then
                  Open := False;
                  exit;
               end if;
            end loop;
            if Open then
               for K in 0 .. 3 loop
                  declare
                     St : Castle.Water.Stretch renames Cols (K).S (Hold (K));
                     Bx : constant Integer := Bx0 + K mod 2;
                     By : constant Integer := By0 + K / 2;
                  begin
                     Head := Integer'Min (Head, St.Ceil - Z);
                     Water := Integer'Max (Water, St.Floor + St.Water - Z);
                     if St.Floor >= Z - 1 then
                        Support := Support + 1;
                        Sum := Sum + Ground_Speed (Blocks_Src (Bx, By, St.Floor - 1))
                                     * Brush_Speed (Blocks_Src (Bx, By, Z));
                     end if;
                  end;
               end loop;
               if Support >= 2 then
                  declare
                     Speed : Float := Sum / Float (Support);
                  begin
                     if Water > Wade_B then
                        Speed := 0.0;
                     else
                        Speed := Speed * Wading (Water);
                     end if;
                     if Kept_N > 0 and then Kept_Cell (Cx, Cy) then
                        Speed := Speed * Kept_Slow;
                     end if;
                     if Slowed and then Speed > 0.0 then
                        Speed := Wall_Speed;
                     end if;
                     C.N := C.N + 1;
                     C.F (C.N) := (Z     => Integer_16 (Z),
                                   Head  => Unsigned_8 (Integer'Min (255, Head)),
                                   Water => Unsigned_8 (Integer'Min (255, Water)),
                                   Speed => Speed);
                  end;
               end if;
            end if;
         end;
      end loop;
   end Build_Cell;

   procedure Label (Cells : Cell_Grid; S : in out Label_Set; W : Natural);   --  (below, with the steps)

   procedure Read_Whole (SX, SY : Integer; P : in out Stack_Nav) is
   begin
      for I in 0 .. Cells_Per_Stack - 1 loop
         for J in 0 .. Cells_Per_Stack - 1 loop
            Build_Cell (SX * Cells_Per_Stack + I, SY * Cells_Per_Stack + J, P.Cells (I, J));
         end loop;
      end loop;
   end Read_Whole;

   --  A mended stack must be the stack read whole: its cells, and with them
   --  its pieces.  (Assertions on: the debug build, where every mend is
   --  checked this way.)
   procedure Check_Mended (SX, SY : Integer; P : Stack_Nav) is
      Q : Stack_Nav_Access := new Stack_Nav;
   begin
      Read_Whole (SX, SY, Q.all);
      if Q.Cells /= P.Cells then
         Free (Q);
         raise Program_Error with "Castle.Nav: stack" & SX'Image & SY'Image & " mended is not the stack read whole";
      end if;
      Label (Q.Cells, Q.Walk, Wade_B);
      if Q.Walk.Comp /= P.Walk.Comp or else Q.Walk.N_Comp /= P.Walk.N_Comp then
         Free (Q);
         raise Program_Error with "Castle.Nav: stack" & SX'Image & SY'Image & " mended has other pieces of ground";
      end if;
      Free (Q);
   end Check_Mended;

   --  The stacks a plan reads, as a box (for the memo of a plan that ran
   --  out of budget: see the spec, Set_Spent_Memos).
   Box_X0, Box_Y0 : Integer := Integer'Last;
   Box_X1, Box_Y1 : Integer := Integer'First;

   procedure Touch (SX, SY : Integer) is
   begin
      Box_X0 := Integer'Min (Box_X0, SX);  Box_X1 := Integer'Max (Box_X1, SX);
      Box_Y0 := Integer'Min (Box_Y0, SY);  Box_Y1 := Integer'Max (Box_Y1, SY);
   end Touch;

   function Stack (SX, SY : Integer) return Stack_Nav_Access is
   begin
      if Version_Src = null or else SX not in Nav_Grid'Range (1) or else SY not in Nav_Grid'Range (2) then
         return null;
      end if;
      Touch (SX, SY);
      declare
         V : constant Natural := Version_Src (SX, SY);
         P : Stack_Nav_Access renames Navs (SX, SY);
      begin
         if V = 0 then
            if P /= null then
               Free (P);
            end if;
            return null;
         end if;
         if P = null then
            P := new Stack_Nav;
         end if;
         if P.Version /= V then
            declare
               N         : Natural := 0;
               Cols      : Castle.World_Blocks.Changed_List;
               All_Of_It : Boolean := True;
               T0        : constant Ada.Real_Time.Time := Ada.Real_Time.Clock;
               use type Ada.Real_Time.Time;
            begin
               if Mending and then Changes_Src /= null and then P.Version > 0 then
                  Changes_Src (SX, SY, P.Version, N, Cols, All_Of_It);
               end if;
               if All_Of_It then
                  Read_Whole (SX, SY, P.all);
                  Label (P.Cells, P.Walk, Wade_B);
                  Shapes := Shapes + 1;
                  P.Shape := Shapes;
                  Tot.Stacks_Built := Tot.Stacks_Built + 1;
                  Tot.Cells_Built := Tot.Cells_Built + Cells_Per_Stack * Cells_Per_Stack;
                  Tot.Labellings := Tot.Labellings + 1;
               else
                  --  mended: the cells over the changed columns, and the pieces
                  --  only if one of them came out otherwise
                  declare
                     Changed : Boolean := False;
                     C       : Cell;
                  begin
                     for K in 1 .. N loop
                        declare
                           Cx : constant Integer := Cols (K).Bx / Cell_B;
                           Cy : constant Integer := Cols (K).By / Cell_B;
                           I  : constant Integer := Cx - SX * Cells_Per_Stack;
                           J  : constant Integer := Cy - SY * Cells_Per_Stack;
                           Seen : Boolean := False;
                        begin
                           for E in 1 .. K - 1 loop
                              Seen := Seen or else (Cols (E).Bx / Cell_B = Cx and then Cols (E).By / Cell_B = Cy);
                           end loop;
                           if not Seen and then I in 0 .. Cells_Per_Stack - 1 and then J in 0 .. Cells_Per_Stack - 1 then
                              Build_Cell (Cx, Cy, C);
                              Tot.Cells_Built := Tot.Cells_Built + 1;
                              if C /= P.Cells (I, J) then
                                 P.Cells (I, J) := C;
                                 Changed := True;
                              end if;
                           end if;
                        end;
                     end loop;
                     if Changed then
                        Label (P.Cells, P.Walk, Wade_B);
                        Shapes := Shapes + 1;
                        P.Shape := Shapes;
                        Tot.Labellings := Tot.Labellings + 1;
                     end if;
                     Tot.Stacks_Mended := Tot.Stacks_Mended + 1;
                     pragma Debug (Check_Mended (SX, SY, P.all));
                  end;
               end if;
               Tot.Map_Seconds := Tot.Map_Seconds + Long_Float (Ada.Real_Time.To_Duration (Ada.Real_Time.Clock - T0));
            end;
            P.Version := V;
            Built := Built + 1;
         end if;
         return P;
      end;
   end Stack;

   --  The ground the plan being made keeps to (Plan's Within): a stack is
   --  inside if any part of it is within Bound.R of (Bound.X, Bound.Y).
   --  What is outside is no ground to that plan.
   Bound_On : Boolean := False;
   Bound    : Region := Everywhere;
   Stack_M  : constant := Float (Cells_Per_Stack) * Cell_M;

   function Inside (SX, SY : Integer) return Boolean is
      Dx : constant Float :=
        Float'Max (0.0, Float'Max (Float (SX) * Stack_M - Bound.X, Bound.X - Float (SX + 1) * Stack_M));
      Dy : constant Float :=
        Float'Max (0.0, Float'Max (Float (SY) * Stack_M - Bound.Y, Bound.Y - Float (SY + 1) * Stack_M));
   begin
      if Bound.Stacks > 0 then
         return (SX - Bound.SX) ** 2 + (SY - Bound.SY) ** 2 <= Bound.Stacks ** 2;
      end if;
      return Dx * Dx + Dy * Dy <= Bound.R * Bound.R;
   end Inside;

   --  The last stack looked at: neighbours mostly share it.  Valid only
   --  within one call (between calls the ground may change).
   Cache_SX, Cache_SY : Integer := -1;
   Cache_P : Stack_Nav_Access;

   procedure Reset_Cache is
   begin
      Cache_SX := -1;
      Cache_SY := -1;
      Cache_P := null;
   end Reset_Cache;

   function Cell_At (Cx, Cy : Integer) return Cell is
   begin
      if Cx not in 0 .. Cells_XY - 1 or else Cy not in 0 .. Cells_XY - 1 then
         return Empty;
      end if;
      declare
         SX : constant Integer := Cx / Cells_Per_Stack;
         SY : constant Integer := Cy / Cells_Per_Stack;
      begin
         if SX /= Cache_SX or else SY /= Cache_SY then
            Cache_P := (if Bound_On and then not Inside (SX, SY) then null else Stack (SX, SY));
            Cache_SX := SX;
            Cache_SY := SY;
         end if;
         if Cache_P = null then
            return Empty;
         end if;
         return Cache_P.Cells (Cx mod Cells_Per_Stack, Cy mod Cells_Per_Stack);
      end;
   end Cell_At;

   procedure Set_Source (Columns : Column_Reader; Blocks : Block_Reader; Version : Version_Reader;
                         Changes : Changes_Reader := null) is
   begin
      Columns_Src := Columns;
      Blocks_Src := Blocks;
      Version_Src := Version;
      Changes_Src := Changes;
      Forget;
   end Set_Source;

   procedure Forget_Memos;      --  (below, with them)

   procedure Forget is
   begin
      Reset_Cache;
      Forget_Memos;
      for P of Navs.all loop
         if P /= null then
            Free (P);
         end if;
      end loop;
   end Forget;

   procedure Forget_Stack (CX, CY : Integer) is
   begin
      Reset_Cache;
      if CX in Nav_Grid'Range (1) and then CY in Nav_Grid'Range (2) and then Navs (CX, CY) /= null then
         Free (Navs (CX, CY));
      end if;
   end Forget_Stack;

   procedure Set_Shut (Shut : Shut_Reader) is
   begin
      Shut_Src := Shut;
   end Set_Shut;

   function Kept_Count return Natural is (Kept_N);
   function Kept_At (X, Y : Float) return Boolean is
     (Kept_N > 0 and then Kept_Cell (Integer (Float'Floor (X / Cell_M)), Integer (Float'Floor (Y / Cell_M))));

   procedure Set_Kept (K : Kept_List) is
      N : constant Natural := Natural'Min (K'Length, Max_Kept);
      procedure Forget_Under (G : Kept_Ground) is
         X0, Y0 : Float := Float'Last;
         X1, Y1 : Float := Float'First;
      begin
         for C of G.Corner loop
            X0 := Float'Min (X0, C.X);  X1 := Float'Max (X1, C.X);
            Y0 := Float'Min (Y0, C.Y);  Y1 := Float'Max (Y1, C.Y);
         end loop;
         for SX in Integer (Float'Floor (X0 / 8.0)) .. Integer (Float'Floor (X1 / 8.0)) loop
            for SY in Integer (Float'Floor (Y0 / 8.0)) .. Integer (Float'Floor (Y1 / 8.0)) loop
               Forget_Stack (SX, SY);
            end loop;
         end loop;
      end Forget_Under;
   begin
      if N = Kept_N and then (N = 0 or else Kept (1 .. N) = K (K'First .. K'First + N - 1)) then
         return;
      end if;
      for I in 1 .. Kept_N loop
         Forget_Under (Kept (I));
      end loop;
      Kept_N := N;
      for I in 1 .. N loop
         Kept (I) := K (K'First + I - 1);
         Forget_Under (Kept (I));
      end loop;
   end Set_Kept;

   function Drawn_Count return Natural is (Drawn_N);
   procedure Set_Drawn (D : Drawn_List) is
      N : constant Natural := Natural'Min (D'Length, Max_Drawn);
      procedure Forget_Under (H : Drawn_House) is
         X0 : Float := H.Box.X0;
         Y0 : Float := H.Box.Y0;
         X1 : Float := H.Box.X1;
         Y1 : Float := H.Box.Y1;
      begin
         for W in 1 .. H.Walls loop
            for C of H.Wall (W) loop
               X0 := Float'Min (X0, C.X);  X1 := Float'Max (X1, C.X);
               Y0 := Float'Min (Y0, C.Y);  Y1 := Float'Max (Y1, C.Y);
            end loop;
         end loop;
         for W in 1 .. H.Doors loop
            for C of H.Door (W) loop
               X0 := Float'Min (X0, C.X);  X1 := Float'Max (X1, C.X);
               Y0 := Float'Min (Y0, C.Y);  Y1 := Float'Max (Y1, C.Y);
            end loop;
         end loop;
         for SX in Integer (Float'Floor ((X0 - 1.0) / 8.0)) .. Integer (Float'Floor ((X1 + 1.0) / 8.0)) loop
            for SY in Integer (Float'Floor ((Y0 - 1.0) / 8.0)) .. Integer (Float'Floor ((Y1 + 1.0) / 8.0)) loop
               Forget_Stack (SX, SY);
            end loop;
         end loop;
      end Forget_Under;
   begin
      if N = Drawn_N and then (N = 0 or else Drawn (1 .. N) = D (D'First .. D'First + N - 1)) then
         return;
      end if;
      for I in 1 .. Drawn_N loop
         Forget_Under (Drawn (I));
      end loop;
      Drawn_N := N;
      for I in 1 .. N loop
         Drawn (I) := D (D'First + I - 1);
         Forget_Under (Drawn (I));
         declare
            B : Kept_Box := Drawn (I).Box;
            procedure Take (C : Vec3) is
            begin
               B.X0 := Float'Min (B.X0, C.X);  B.X1 := Float'Max (B.X1, C.X);
               B.Y0 := Float'Min (B.Y0, C.Y);  B.Y1 := Float'Max (B.Y1, C.Y);
            end Take;
         begin
            for W in 1 .. Drawn (I).Walls loop
               for C of Drawn (I).Wall (W) loop
                  Take (C);
               end loop;
            end loop;
            for W in 1 .. Drawn (I).Doors loop
               for C of Drawn (I).Door (W) loop
                  Take (C);
               end loop;
            end loop;
            Drawn_Bound (I) := B;
         end;
      end loop;
   end Set_Drawn;

   function Unpack (F : Packed_Floor) return Floor is
     ((Z => Integer (F.Z), Head => Natural (F.Head), Water => Natural (F.Water), Speed => F.Speed));

   procedure Floors_At (Cx, Cy : Integer; N : out Natural; F : out Floor_List) is
      C : Cell;
   begin
      Reset_Cache;
      C := Cell_At (Cx, Cy);
      N := C.N;
      F := [others => <>];
      for I in 1 .. C.N loop
         F (I) := Unpack (C.F (I));
      end loop;
   end Floors_At;

   function Cell_Of (M : Float) return Integer is (Integer (Float'Floor (M / Cell_M)));

   function Surface_Z (X, Y : Float) return Float is
      C : Cell;
   begin
      Reset_Cache;
      C := Cell_At (Cell_Of (X), Cell_Of (Y));
      for I in 1 .. C.N loop
         if C.F (I).Speed > 0.0 then
            return Float (C.F (I).Z) * 0.25;
         end if;
      end loop;
      return -1.0;
   end Surface_Z;

   ---------------------------------------------------------------- steps

   Wade_Now : Natural := Wade_B;   --  the deepest water stepped into, for the plan being made (Plan's Wade)

   --  A step a serf can take (what the pieces of ground are made of,
   --  whatever plan is being made).
   function Step_Free (A, B : Packed_Floor) return Boolean is
      D  : constant Integer := Integer (B.Z) - Integer (A.Z);
      Hi : constant Integer := Integer'Max (Integer (A.Z), Integer (B.Z));
   begin
      return B.Speed > 0.0 and then D in -Drop_B .. Climb_B
        and then Integer (A.Z) + Integer (A.Head) >= Hi + Head_B
        and then Integer (B.Z) + Integer (B.Head) >= Hi + Head_B;
   end Step_Free;

   --  A step of the plan being made: no deeper into water than it wades.
   function Step_Ok (A, B : Packed_Floor) return Boolean is
     (Natural (B.Water) <= Wade_Now and then Step_Free (A, B));

   --  Seconds to climb or step down from A to B, on top of the way across.
   function Rise_Time (A, B : Packed_Floor) return Float is
      D : constant Integer := Integer (B.Z) - Integer (A.Z);
   begin
      if D > 0 then
         return Float (D) * 0.25 * Climb_S;
      elsif D < 0 then
         return Float (-D) * 0.25 * Descend_S + (if -D > Climb_B then Drop_S else 0.0);
      end if;
      return 0.0;
   end Rise_Time;

   --  **A laid path's pull** (the spec, Set_Path_Pull): what a way is chosen by is its time with a
   --  footpath's or a plank's going reckoned Pull_Now times as fast as it is walked (1: its time, as it
   --  was).  Pull_Now is the plan's in hand: Path_Pull, or 1 for one that keeps dry and for Plan_Unpulled's
   --  (a herd's).  The times a route's points carry are its true times: nobody walks faster for it.
   Path_Bends : Boolean := True;
   procedure Set_Path_Bends (On : Boolean) is
   begin
      if Path_Bends /= On then
         Forget_Memos;
         Path_Bends := On;
      end if;
   end Set_Path_Bends;

   Path_Pull : Float := 1.0;
   Pull_Now  : Float := 1.0;
   No_Pull   : Boolean := False;       --  (Plan_Unpulled's plan in hand)
   procedure Set_Path_Pull (Pull : Float) is
   begin
      Path_Pull := Float'Max (1.0, Pull);
   end Set_Path_Pull;
   function Pulled_Weight return Float is (Heuristic_Weight * (1.0 + Pull_Weight * (Pull_Now - 1.0)));

   --  A path or boarded floor is the only ground faster than turf.
   --  Include mixed edges and a metre from the door to the street.
   --  A path on the other side of a high bank is on a different level.
   function By_Path (X, Y, Floor : Integer) return Boolean is
      Here : constant Packed_Floor := Cell_At (X, Y).F (Floor);
   begin
      if Here.Speed > 1.0 then
         return True;
      end if;
      for Dx in -2 .. 2 loop
         for Dy in -(2 - abs Dx) .. 2 - abs Dx loop
            if Dx /= 0 or else Dy /= 0 then
               declare
                  C : constant Cell := Cell_At (X + Dx, Y + Dy);
               begin
                  for I in 1 .. C.N loop
                     if C.F (I).Speed > 1.0 and then abs (Integer (C.F (I).Z) - Integer (Here.Z)) <= Climb_B then
                        return True;
                     end if;
                  end loop;
               end;
            end if;
         end loop;
      end loop;
      return False;
   end By_Path;

   function Pulled (Speed : Float) return Float is
     (if Pull_Now > 1.0 and then Speed >= Best_Speed - 0.01 then Speed * Pull_Now else Speed);
   --  (a step onto or off a hovel's wall as drawn is reckoned at Wall_Pace)
   function Step_Cost (A, B : Packed_Floor; Diagonal : Boolean) return Float is
     ((if Diagonal then 0.707_106_78 else 0.5)
      / (Walk_Speed * (if A.Speed <= Wall_Speed or else B.Speed <= Wall_Speed then Wall_Pace
                       else Float'Max (0.05, 0.5 * (Pulled (A.Speed) + Pulled (B.Speed)))))
      + Rise_Time (A, B));
   --  (what the last Line cost, as a plan reckons it: its time with the pull)
   Line_Cost : Float := 0.0;

   --  The corner cell (X, Y) beside a diagonal step from A to B: the step
   --  is allowed only if the way round through it could be walked too.
   function Side_Ok (X, Y : Integer; A, B : Packed_Floor) return Boolean is
      C : constant Cell := Cell_At (X, Y);
   begin
      for I in 1 .. C.N loop
         if Step_Ok (A, C.F (I)) and then Step_Ok (C.F (I), B) then
            return True;
         end if;
      end loop;
      return False;
   end Side_Ok;

   ---------------------------------------------------------------- pieces of ground

   --  A floor is of the going no deeper than W rows (Wade_B: a serf's; a
   --  floor under more than that has no speed at all).
   function Of_Going (F : Packed_Floor; W : Natural) return Boolean is
     (F.Speed > 0.0 and then Natural (F.Water) <= W);

   procedure Label (Cells : Cell_Grid; S : in out Label_Set; W : Natural) is
      N_Ids  : constant := Max_Comps;
      Parent : array (0 .. N_Ids - 1) of Integer;
      Num    : array (0 .. N_Ids - 1) of Unsigned_16 := [others => 0];
      function Id (I, J, F : Integer) return Integer is ((I * Cells_Per_Stack + J) * Max_Floors + (F - 1));
      function Root (X : Integer) return Integer is
         R : Integer := X;
      begin
         while Parent (R) /= R loop
            R := Parent (R);
         end loop;
         return R;
      end Root;
      procedure Join (A, B : Integer) is
         Ra : constant Integer := Root (A);
         Rb : constant Integer := Root (B);
      begin
         if Ra /= Rb then
            Parent (Integer'Max (Ra, Rb)) := Integer'Min (Ra, Rb);
         end if;
      end Join;
      Last : constant Integer := Cells_Per_Stack - 1;
   begin
      for K in Parent'Range loop
         Parent (K) := K;
      end loop;
      for I in 0 .. Last loop
         for J in 0 .. Last loop
            declare
               C : Cell renames Cells (I, J);
            begin
               for F in 1 .. C.N loop
                  if Of_Going (C.F (F), W) then
                     if I < Last then
                        declare
                           E : Cell renames Cells (I + 1, J);
                        begin
                           for G in 1 .. E.N loop
                              if Of_Going (E.F (G), W)
                                and then (Step_Free (C.F (F), E.F (G)) or else Step_Free (E.F (G), C.F (F)))
                              then
                                 Join (Id (I, J, F), Id (I + 1, J, G));
                              end if;
                           end loop;
                        end;
                     end if;
                     if J < Last then
                        declare
                           E : Cell renames Cells (I, J + 1);
                        begin
                           for G in 1 .. E.N loop
                              if Of_Going (E.F (G), W)
                                and then (Step_Free (C.F (F), E.F (G)) or else Step_Free (E.F (G), C.F (F)))
                              then
                                 Join (Id (I, J, F), Id (I, J + 1, G));
                              end if;
                           end loop;
                        end;
                     end if;
                  end if;
               end loop;
            end;
         end loop;
      end loop;
      S.N_Comp := 0;
      S.Comp := [others => [others => [others => 0]]];
      for I in 0 .. Last loop
         for J in 0 .. Last loop
            for F in 1 .. Cells (I, J).N loop
               if Of_Going (Cells (I, J).F (F), W) then
                  declare
                     R : constant Integer := Root (Id (I, J, F));
                  begin
                     if Num (R) = 0 then
                        S.N_Comp := S.N_Comp + 1;
                        Num (R) := Unsigned_16 (S.N_Comp);
                        S.Edges (S.N_Comp) := 0;
                     end if;
                     S.Comp (I, J, F) := Num (R);
                     declare
                        E : Unsigned_8 renames S.Edges (Integer (Num (R)));
                     begin
                        if I = Last then E := E or 1; end if;
                        if I = 0 then E := E or 2; end if;
                        if J = Last then E := E or 4; end if;
                        if J = 0 then E := E or 8; end if;
                     end;
                  end;
               end if;
            end loop;
         end loop;
      end loop;
      S.East.Valid := False;
      S.North.Valid := False;
   end Label;

   --  Mapped, and mapped as the ground is now.
   function Current (SX, SY : Integer) return Boolean is
     (SX in Nav_Grid'Range (1) and then SY in Nav_Grid'Range (2) and then Navs (SX, SY) /= null
      and then Version_Src (SX, SY) > 0 and then Navs (SX, SY).Version = Version_Src (SX, SY));

   --  Stack (SX, SY)'s pieces for going no deeper than W rows, as its
   --  floors are now (the stack must be current).  A serf's are kept with
   --  the floors; the dry ones are worked out here when first asked for and
   --  when the stack's shape has moved since.
   function Set_Of (SX, SY : Integer; W : Natural) return Label_Set_Access is
      P : constant Stack_Nav_Access := Navs (SX, SY);
   begin
      if W >= Wade_B then
         return P.Walk'Unchecked_Access;
      end if;
      if P.Dry (W) = null then
         P.Dry (W) := new Label_Set;
      end if;
      if P.Dry (W).Shape /= P.Shape then
         Label (P.Cells, P.Dry (W).all, W);
         P.Dry (W).Shape := P.Shape;
         Tot.Dry_Labellings := Tot.Dry_Labellings + 1;
      elsif Prove_Dry then
         --  kept ones used again: they must be what the floors give now
         declare
            Q    : Label_Set_Access := new Label_Set;
            Same : Boolean;
         begin
            Label (P.Cells, Q.all, W);
            Same := Q.Comp = P.Dry (W).Comp and then Q.N_Comp = P.Dry (W).N_Comp
              and then Q.Edges (1 .. Q.N_Comp) = P.Dry (W).Edges (1 .. Q.N_Comp);
            Free_Set (Q);
            if not Same then
               raise Program_Error with "Castle.Nav: stack" & SX'Image & SY'Image
                 & " kept other pieces for dry going than its floors give";
            end if;
         end;
      end if;
      return P.Dry (W);
   end Set_Of;

   --  Stack (SX, SY)'s east or north border for that going, worked out
   --  again if either stack has changed since (both must be current; both
   --  stacks' pieces are made fresh first).
   procedure Fresh_Border (SX, SY : Integer; North : Boolean; W : Natural) is
      TX    : constant Integer := (if North then SX else SX + 1);
      TY    : constant Integer := (if North then SY + 1 else SY);
      Here  : Stack_Nav renames Navs (SX, SY).all;
      There : Stack_Nav renames Navs (TX, TY).all;
      Mine  : constant Label_Set_Access := Set_Of (SX, SY, W);
      Their : constant Label_Set_Access := Set_Of (TX, TY, W);
      Last  : constant Integer := Cells_Per_Stack - 1;

      procedure Work_Out (B : in out Border) is
      begin
         if B.Valid and then B.My_V = Here.Shape and then B.Their_V = There.Shape then
            return;
         end if;
         B.N := 0;
         for K in 0 .. Last loop
            declare
               A_I : constant Integer := (if North then K else Last);
               A_J : constant Integer := (if North then Last else K);
               B_I : constant Integer := (if North then K else 0);
               B_J : constant Integer := (if North then 0 else K);
               CA  : Cell renames Here.Cells (A_I, A_J);
               CB  : Cell renames There.Cells (B_I, B_J);
            begin
               for F in 1 .. CA.N loop
                  for G in 1 .. CB.N loop
                     if Of_Going (CA.F (F), W) and then Of_Going (CB.F (G), W)
                       and then (Step_Free (CA.F (F), CB.F (G)) or else Step_Free (CB.F (G), CA.F (F)))
                     then
                        declare
                           L : constant Link := (Mine.Comp (A_I, A_J, F), Their.Comp (B_I, B_J, G));
                           Seen : Boolean := False;
                        begin
                           for M in 1 .. B.N loop
                              Seen := Seen or else B.L (M) = L;
                           end loop;
                           if not Seen and then B.N < Max_Links then
                              B.N := B.N + 1;
                              B.L (B.N) := L;
                           end if;
                        end;
                     end if;
                  end loop;
               end loop;
            end;
         end loop;
         B.Valid := True;
         B.My_V := Here.Shape;
         B.Their_V := There.Shape;
      end Work_Out;
   begin
      if North then
         Work_Out (Mine.North);
      else
         Work_Out (Mine.East);
      end if;
   end Fresh_Border;

   --  A piece of ground, by its stack and number.
   function Piece_Key (SX, SY : Integer; C : Unsigned_16) return Unsigned_64 is
     (Unsigned_64 (SX * Stacks_XY + SY) * 4_096 + Unsigned_64 (C));
   function Hash_Key (K : Unsigned_64) return Ada.Containers.Hash_Type is
     (Ada.Containers.Hash_Type ((K * 16#9E37_79B9_7F4A_7C15#) / 2 ** 32 and 16#FFFF_FFFF#));
   package Piece_Sets is new Ada.Containers.Hashed_Sets
     (Element_Type => Unsigned_64, Hash => Hash_Key, Equivalent_Elements => "=");

   Max_Pieces : constant := 60_000;    --  looked over at most, from one end

   type Spread is record
      Set    : Piece_Sets.Set;
      Open   : Boolean := False;   --  reaches a stack that is loaded but not mapped as it is now
      Full   : Boolean := False;   --  gave up: too many pieces
      Met    : Boolean := False;   --  came to the other end's piece
   end record;

   --  Every piece joined to (SX, SY)'s piece C for going no deeper than W
   --  rows, through mapped stacks only (and only those the plan keeps to),
   --  until Other is met.
   procedure Gather (SX, SY : Integer; C : Unsigned_16; Other : Unsigned_64; S : in out Spread; W : Natural) is
      type Item is record
         X, Y : Integer;
         C    : Unsigned_16;
      end record;
      type Item_Array is array (1 .. Max_Pieces) of Item;
      type Item_Access is access Item_Array;
      procedure Free_Items is new Ada.Unchecked_Deallocation (Item_Array, Item_Access);
      Q    : Item_Access := new Item_Array;
      Head : Positive := 1;
      Tail : Natural := 0;

      procedure Add (X, Y : Integer; P : Unsigned_16) is
         K : constant Unsigned_64 := Piece_Key (X, Y, P);
      begin
         if P = 0 or else S.Set.Contains (K) then
            return;
         end if;
         if K = Other then
            S.Met := True;
         end if;
         if Tail = Max_Pieces then
            S.Full := True;
            return;
         end if;
         S.Set.Insert (K);
         Tail := Tail + 1;
         Q (Tail) := (X, Y, P);
      end Add;

      --  Across border B from piece C: to the pieces it joins in (NX, NY).
      --  Backwards: B is the neighbour's border, C on its far side.
      procedure Follow (B : Border; C : Unsigned_16; Backwards : Boolean; NX, NY : Integer) is
      begin
         for M in 1 .. B.N loop
            if not Backwards and then B.L (M).Here = C then
               Add (NX, NY, B.L (M).There);
            elsif Backwards and then B.L (M).There = C then
               Add (NX, NY, B.L (M).Here);
            end if;
         end loop;
      end Follow;
   begin
      S.Set.Clear;
      S.Open := False;
      S.Full := False;
      S.Met := False;
      Add (SX, SY, C);
      while Head <= Tail and then not S.Met and then not S.Full loop
         declare
            It : constant Item := Q (Head);
            E  : constant Unsigned_8 := Set_Of (It.X, It.Y, W).Edges (Integer (It.C));
         begin
            Head := Head + 1;
            Touch (It.X, It.Y);
            for Side in 0 .. 3 loop
               if (E and Shift_Left (Unsigned_8'(1), Side)) /= 0 then
                  declare
                     NX : constant Integer := It.X + (case Side is when 0 => 1, when 1 => -1, when others => 0);
                     NY : constant Integer := It.Y + (case Side is when 2 => 1, when 3 => -1, when others => 0);
                  begin
                     if NX in Nav_Grid'Range (1) and then NY in Nav_Grid'Range (2)
                       and then (not Bound_On or else Inside (NX, NY))
                     then
                        Touch (NX, NY);
                     end if;
                     if NX in Nav_Grid'Range (1) and then NY in Nav_Grid'Range (2)
                       and then (not Bound_On or else Inside (NX, NY)) and then Version_Src (NX, NY) > 0
                     then
                        --  (ground loaded but not mapped as it is now is mapped, or
                        --  mended, here and now: it used to leave the question open,
                        --  and an open question is a search of everything in reach)
                        if Map_On_The_Way and then not Current (NX, NY) and then Stack (NX, NY) = null then
                           null;
                        end if;
                        if not Current (NX, NY) then
                           S.Open := True;           --  ground not mapped yet: anything may lie there
                        else
                           case Side is
                              when 0 =>              --  this stack's own east or north border
                                 Fresh_Border (It.X, It.Y, North => False, W => W);
                                 Follow (Set_Of (It.X, It.Y, W).East, It.C, False, NX, NY);
                              when 2 =>
                                 Fresh_Border (It.X, It.Y, North => True, W => W);
                                 Follow (Set_Of (It.X, It.Y, W).North, It.C, False, NX, NY);
                              when 1 =>              --  the neighbour's, read backwards
                                 Fresh_Border (NX, NY, North => False, W => W);
                                 Follow (Set_Of (NX, NY, W).East, It.C, True, NX, NY);
                              when others =>
                                 Fresh_Border (NX, NY, North => True, W => W);
                                 Follow (Set_Of (NX, NY, W).North, It.C, True, NX, NY);
                           end case;
                        end if;
                     end if;
                  end;
               end if;
            end loop;
         end;
      end loop;
      Free_Items (Q);
   end Gather;

   From_Side, To_Side : Spread;

   --  Plans that ran out of budget, remembered (the spec, Set_Spent_Memos).
   Memos_On : Boolean := True;
   Max_Box  : constant := 40;             --  stacks a side of the box kept at most (a wider plan is not remembered)
   type Version_Box is array (0 .. Max_Box * Max_Box - 1) of Natural;
   type Memo is record
      From, To : Vec3 := (0.0, 0.0, 0.0);
      Budget   : Positive := 1;
      Weight   : Float := 0.0;
      Wade     : Natural := 0;
      Labels   : Boolean := True;
      On_Way   : Boolean := True;
      Within   : Region := Everywhere;
      Refuse   : Boolean := False;
      X0, Y0, X1, Y1 : Integer := 0;      --  the box, a stack more each way than what was read
      V        : Version_Box := [others => 0];
      R        : Route;
      S        : Stats;
   end record;
   type Memo_Access is access Memo;
   procedure Free_Memo is new Ada.Unchecked_Deallocation (Memo, Memo_Access);
   Memos     : array (1 .. 16) of Memo_Access;
   Memo_Next : Positive := 1;

   procedure Forget_Memos is
   begin
      for M of Memos loop
         if M /= null then
            Free_Memo (M);
         end if;
      end loop;
   end Forget_Memos;

   procedure Set_Spent_Memos (On : Boolean) is
   begin
      Memos_On := On;
      if not On then
         Forget_Memos;
      end if;
   end Set_Spent_Memos;

   function Spent_Memos return Boolean is (Memos_On);

   --  The ground in M's box is as it was when M was made.
   function Still (M : Memo) return Boolean is
      K : Natural := 0;
   begin
      for X in M.X0 .. M.X1 loop
         for Y in M.Y0 .. M.Y1 loop
            if (if X in Nav_Grid'Range (1) and then Y in Nav_Grid'Range (2) then Version_Src (X, Y) else 0) /= M.V (K) then
               return False;
            end if;
            K := K + 1;
         end loop;
      end loop;
      return True;
   end Still;

   Spent_Counts : Answer_Counts := [others => 0];
   Spent_Call   : Spent_Hook := null;
   function Spent_By return Answer_Counts is (Spent_Counts);
   procedure On_Spent (Hook : Spent_Hook) is
   begin
      Spent_Call := Hook;
   end On_Spent;

   Labels_On : Boolean := True;
   procedure Use_Labels (On : Boolean) is
   begin
      Labels_On := On;
   end Use_Labels;

   ---------------------------------------------------------------- search state

   subtype Node is Unsigned_32;

   function Make (Cx, Cy, Fi : Integer) return Node is (Node ((Cx * Cells_XY + Cy) * 4 + (Fi - 1)));
   function Cx_Of (N : Node) return Integer is (Integer (N / 4) / Cells_XY);
   function Cy_Of (N : Node) return Integer is (Integer (N / 4) mod Cells_XY);
   function Fi_Of (N : Node) return Integer is (Integer (N mod 4) + 1);

   Table_Bits : constant := 20;
   Table_Size : constant := 2 ** Table_Bits;
   type Slot is record
      Key    : Node := 0;
      Gen    : Unsigned_32 := 0;
      G      : Float := 0.0;
      Parent : Node := 0;
      Closed : Boolean := False;
   end record;
   type Slot_Array is array (0 .. Table_Size - 1) of Slot;
   type Slot_Access is access Slot_Array;
   Table   : Slot_Access;
   Gen     : Unsigned_32 := 0;
   Entries : Natural := 0;

   function Find (K : Node; Create : Boolean) return Integer is
      H : Integer := Integer (Shift_Right (K * 2_654_435_761, 32 - Table_Bits));
   begin
      loop
         if Table (H).Gen /= Gen then
            if not Create then
               return -1;
            end if;
            Table (H) := (Key => K, Gen => Gen, G => Float'Last, Parent => K, Closed => False);
            Entries := Entries + 1;
            return H;
         elsif Table (H).Key = K then
            return H;
         end if;
         H := (H + 1) mod Table_Size;
      end loop;
   end Find;

   type Heap_Item is record
      F, G : Float := 0.0;
      N    : Node := 0;
   end record;
   Heap_Max : constant := 2 ** 20;
   type Heap_Array is array (1 .. Heap_Max) of Heap_Item;
   type Heap_Access is access Heap_Array;
   Heap   : Heap_Access;
   Heap_N : Natural := 0;

   --  Lower F first; between equals, the one further along (higher G).
   function Before (A, B : Heap_Item) return Boolean is
     (A.F < B.F or else (A.F = B.F and then A.G > B.G));

   procedure Push (It : Heap_Item) is
      I : Positive;
   begin
      Heap_N := Heap_N + 1;
      I := Heap_N;
      while I > 1 and then Before (It, Heap (I / 2)) loop
         Heap (I) := Heap (I / 2);
         I := I / 2;
      end loop;
      Heap (I) := It;
   end Push;

   function Pop return Heap_Item is
      Top  : constant Heap_Item := Heap (1);
      Last_It : constant Heap_Item := Heap (Heap_N);
      I    : Positive := 1;
   begin
      Heap_N := Heap_N - 1;
      loop
         declare
            L : constant Natural := 2 * I;
            M : Natural := I;
         begin
            exit when L > Heap_N;
            M := L;
            if L + 1 <= Heap_N and then Before (Heap (L + 1), Heap (L)) then
               M := L + 1;
            end if;
            exit when not Before (Heap (M), Last_It);
            Heap (I) := Heap (M);
            I := M;
         end;
      end loop;
      if Heap_N > 0 then
         Heap (I) := Last_It;
      end if;
      return Top;
   end Pop;

   ---------------------------------------------------------------- ends

   --  The floor to start or end at: in P's own cell if one is there, else
   --  the nearest within 3 m, weighing a difference in height double.  A
   --  negative P.Z asks for the highest floor (the surface).
   procedure Nearest (P : Vec3; Cx, Cy, Fi : out Integer; Have : out Boolean) is
      X0   : constant Integer := Cell_Of (P.X);
      Y0   : constant Integer := Cell_Of (P.Y);
      Best : Float := Float'Last;
   begin
      Cx := X0;
      Cy := Y0;
      Fi := 1;
      Have := False;
      for R in 0 .. 6 loop
         for Dx in -R .. R loop
            for Dy in -R .. R loop
               if abs Dx = R or else abs Dy = R then
                  declare
                     C  : constant Cell := Cell_At (X0 + Dx, Y0 + Dy);
                     Hx : constant Float := (Float (X0 + Dx) + 0.5) * Cell_M - P.X;
                     Hy : constant Float := (Float (Y0 + Dy) + 0.5) * Cell_M - P.Y;
                     Dh : constant Float := (if R = 0 then 0.0 else Sqrt (Hx * Hx + Hy * Hy));
                  begin
                     for I in 1 .. C.N loop
                        if C.F (I).Speed > 0.0 then
                           declare
                              --  within a step up or down is the same level (on a
                              --  slope the cell's floor is its highest column)
                              Score : constant Float :=
                                (if P.Z < 0.0 then Dh + 0.001 * Float (I)
                                 else Dh + 2.0 * Float'Max (0.0, abs (Float (C.F (I).Z) * 0.25 - P.Z)
                                                                  - Float (Climb_B) * 0.25));
                           begin
                              if Score < Best then
                                 Best := Score;
                                 Cx := X0 + Dx;
                                 Cy := Y0 + Dy;
                                 Fi := I;
                                 Have := True;
                              end if;
                           end;
                        end if;
                     end loop;
                  end;
               end if;
            end loop;
         end loop;
         exit when Have and then Best <= Float (R + 1) * Cell_M;
      end loop;
   end Nearest;

   ---------------------------------------------------------------- straight lines

   --  The route being made by Plan.
   Work : Route;

   procedure Note_Stack (Cx, Cy : Integer) is
      SX : constant Integer_16 := Integer_16 (Cx / Cells_Per_Stack);
      SY : constant Integer_16 := Integer_16 (Cy / Cells_Per_Stack);
   begin
      for I in 1 .. Work.N_Stamps loop
         if Work.Stamps (I).CX = SX and then Work.Stamps (I).CY = SY then
            return;
         end if;
      end loop;
      if Work.N_Stamps = Max_Stamps then
         Work.Overflow := True;
      else
         Work.N_Stamps := Work.N_Stamps + 1;
         Work.Stamps (Work.N_Stamps) := (SX, SY, Version_Src (Integer (SX), Integer (SY)));
      end if;
   end Note_Stack;

   procedure Add_Point (P : Vec3; T, D : Float) is
   begin
      if Work.N < Max_Points then
         Work.N := Work.N + 1;
         Work.Pts (Work.N) := (P => P, T => T, D => D);
      end if;
   end Add_Point;

   --  Walk the straight line from P0 (on floor F0 of its cell) to P1 in
   --  eighths of a metre, taking in each new cell the floor a step can
   --  reach; it fails where no step can, where a diagonal step would cut a
   --  corner, or if it ends on another level than F1.  Time: seconds at
   --  Walk_Speed.  With Emit, it adds points to Work wherever the height or
   --  the going changes, and at the end (T0, D0: time and distance so far).
   procedure Line (P0 : Vec3; F0 : Packed_Floor; P1 : Vec3; F1 : Packed_Floor;
                   Ok : out Boolean; Time : out Float;
                   Emit : Boolean := False; T0, D0 : Float := 0.0)
   is
      Dx    : constant Float := P1.X - P0.X;
      Dy    : constant Float := P1.Y - P0.Y;
      L     : constant Float := Sqrt (Dx * Dx + Dy * Dy);
      Steps : constant Positive := Positive'Max (1, Integer (Float'Ceiling (L / 0.125)));
      Step  : constant Float := L / Float (Steps);
      X     : Integer := Cell_Of (P0.X);
      Y     : Integer := Cell_Of (P0.Y);
      Cur   : Packed_Floor := F0;
      --  (a hovel's wall as drawn at Wall_Pace, as a plan reckons it: else a way planned round one
      --  was straightened through it, its line dearer than the cells only by the twentieth)
      function Pace (F : Packed_Floor) return Float is
        (if F.Speed <= Wall_Speed then Wall_Pace else Float'Max (0.05, F.Speed));
   begin
      Ok := False;
      Time := 0.0;
      Line_Cost := 0.0;
      if Emit then
         Note_Stack (X, Y);
      end if;
      for K in 1 .. Steps loop
         declare
            Qx_M : constant Float := P0.X + Dx * Float (K) / Float (Steps);
            Qy_M : constant Float := P0.Y + Dy * Float (K) / Float (Steps);
            Qx   : constant Integer := Cell_Of (Qx_M);
            Qy   : constant Integer := Cell_Of (Qy_M);
         begin
            if Qx /= X or else Qy /= Y then
               declare
                  C    : constant Cell := Cell_At (Qx, Qy);
                  Pick : Natural := 0;
               begin
                  --  floors in a cell lie at least a body's height apart, so a
                  --  step reaches one at most
                  for I in 1 .. C.N loop
                     if Step_Ok (Cur, C.F (I)) then
                        Pick := I;
                     end if;
                  end loop;
                  if Pick = 0 then
                     return;
                  end if;
                  if Qx /= X and then Qy /= Y
                    and then not (Side_Ok (X, Qy, Cur, C.F (Pick)) and then Side_Ok (Qx, Y, Cur, C.F (Pick)))
                  then
                     return;
                  end if;
                  Time := Time + Rise_Time (Cur, C.F (Pick));
                  Line_Cost := Line_Cost + Rise_Time (Cur, C.F (Pick));
                  if Emit then
                     Note_Stack (Qx, Qy);
                     --  a point where the height changes, or the pace by more
                     --  than an eighth (not for every tuft of tall grass)
                     if C.F (Pick).Z /= Cur.Z or else abs (C.F (Pick).Speed - Cur.Speed) > 0.12 * Cur.Speed then
                        Add_Point ((Qx_M, Qy_M, Float (C.F (Pick).Z) * 0.25),
                                   T0 + Time + Step / (Walk_Speed * Pace (C.F (Pick))),
                                   D0 + Step * Float (K));
                     end if;
                  end if;
                  Cur := C.F (Pick);
                  X := Qx;
                  Y := Qy;
               end;
            end if;
            Time := Time + Step / (Walk_Speed * Pace (Cur));
            Line_Cost := Line_Cost + Step / (Walk_Speed * Pulled (Pace (Cur)));
         end;
      end loop;
      if Cur.Z /= F1.Z or else X /= Cell_Of (P1.X) or else Y /= Cell_Of (P1.Y) then
         return;
      end if;
      if Emit then
         Add_Point ((P1.X, P1.Y, Float (F1.Z) * 0.25), T0 + Time, D0 + L);
      end if;
      Ok := True;
   end Line;

   ---------------------------------------------------------------- planning

   Max_Raw : constant := 16_384;
   type Raw_Step is record
      N : Node;
      G : Float;
   end record;
   type Raw_Array is array (1 .. Max_Raw) of Raw_Step;
   type Raw_Access is access Raw_Array;
   Raw : Raw_Access;

   type Way is record
      P : Vec3;
      F : Packed_Floor;
      T : Float;              --  time along the cells to here
   end record;
   type Way_Array is array (1 .. Max_Raw) of Way;
   type Way_Access is access Way_Array;
   Ways : Way_Access;

   function Floor_Of (N : Node) return Packed_Floor is
      C : constant Cell := Cell_At (Cx_Of (N), Cy_Of (N));
   begin
      return C.F (Fi_Of (N));
   end Floor_Of;

   function Centre (N : Node) return Vec3 is
     (((Float (Cx_Of (N)) + 0.5) * Cell_M, (Float (Cy_Of (N)) + 0.5) * Cell_M,
       Float (Floor_Of (N).Z) * 0.25));

   Dirs : constant array (1 .. 8, 1 .. 2) of Integer :=
     [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]];

   --  Project the segment and rectangle onto the two sides of the
   --  rectangle and the segment normal. One gap suffices (also for a
   --  point). The footprint moves with the parked object between plans.
   function Clear_Of (A, B : Vec3; Area : Footprint) return Boolean is
      D : Vec3 renames Area.Along;
      U : constant Vec3 := A - Area.Middle;
      V : constant Vec3 := B - Area.Middle;
      Ax : constant Float := U.X * D.X + U.Y * D.Y;
      Ay : constant Float := U.Y * D.X - U.X * D.Y;
      Bx : constant Float := V.X * D.X + V.Y * D.Y;
      By : constant Float := V.Y * D.X - V.X * D.Y;
   begin
      return Area.Half_Width <= 0.0
        or else Float'Min (Ax, Bx) > Area.Half_Length or else Float'Max (Ax, Bx) < -Area.Half_Length
        or else Float'Min (Ay, By) > Area.Half_Width or else Float'Max (Ay, By) < -Area.Half_Width
        or else abs (Ax * By - Ay * Bx) > Area.Half_Length * abs (By - Ay) + Area.Half_Width * abs (Bx - Ax);
   end Clear_Of;

   function Plan_It (From, To : Vec3; Budget : Positive; Weight : Float;
                     Wade : Natural; Within : Region; Refuse : Boolean; Avoid, Also_Avoid, Third_Avoid : Footprint;
                     Obstacles : Footprints)
                     return Route is
      use Ada.Real_Time;
      Began  : constant Time := Clock;
      Detour : constant Boolean :=
        Avoid.Half_Width > 0.0 or else Also_Avoid.Half_Width > 0.0 or else Third_Avoid.Half_Width > 0.0
        or else Obstacles'Length > 0;
      function Clear (A, B : Vec3) return Boolean is
        ((Avoid.Half_Width <= 0.0 or else Clear_Of (A, B, Avoid))
         and then (Also_Avoid.Half_Width <= 0.0 or else Clear_Of (A, B, Also_Avoid))
         and then (Third_Avoid.Half_Width <= 0.0 or else Clear_Of (A, B, Third_Avoid))
         and then (for all Area of Obstacles => Clear_Of (A, B, Area)));
      Sx, Sy, Sf, Gx, Gy, Gf : Integer;
      Have_S, Have_G : Boolean;
      Start, Goal, Best : Node;
      Goal_Z  : Integer := 0;
      Search_Weight : Float := Weight;
      Best_H  : Float;
      Reached : Boolean := False;
      Looked  : Natural := 0;
      N_Raw   : Natural := 0;
      Out_Of_Reach : Boolean := False;   --  the labels showed it: heading for the nearest floor instead
      Cut    : Boolean := False;          --  the search stopped with ground still to look at
      Answer : Label_Answer := Not_Asked;  --  (for measuring: what the pieces said)
      CPS : constant := Cells_Per_Stack;
      Lv  : constant Natural := Natural'Min (Wade, Wade_B);   --  whose pieces are asked: its own going's

      --  A raw edge and a shortcut must pass the very same test.
      --  Use the exact ends where the first or last cell is off centre.
      function Point (X, Y : Integer) return Vec3 is
        (if X = Sx and then Y = Sy and then Cell_Of (From.X) = Sx and then Cell_Of (From.Y) = Sy then From
         elsif X = Gx and then Y = Gy and then Cell_Of (To.X) = Gx and then Cell_Of (To.Y) = Gy then To
         else ((Float (X) + 0.5) * Cell_M, (Float (Y) + 0.5) * Cell_M, 0.0));

      function H (Cx, Cy, Z : Integer) return Float is
         Dx  : constant Float := Float (abs (Cx - Gx));
         Dy  : constant Float := Float (abs (Cy - Gy));
         Oct : constant Float := Float'Max (Dx, Dy) + 0.414_213_56 * Float'Min (Dx, Dy);
         Dz  : constant Integer := Goal_Z - Z;
      begin
         return Search_Weight * (Oct * Cell_M / (Walk_Speed * Best_Speed * Pull_Now)
           + (if not Have_G then 0.0
              elsif Dz > 0 then Float (Dz) * 0.25 * Climb_S else Float (-Dz) * 0.25 * Descend_S));
      end H;

      --  The permanent map ignores temporary obstacles such as a cart
      --  across the last doorway. Work backwards from every unvisited
      --  floor as close as Best or closer. If none connects to the open
      --  list there is no better finish. An inconclusive check leaves
      --  the forward search alone, including long ways round a wall.
      function Sealed_Approach return Boolean is
         Limit : constant Float := H (Cx_Of (Best), Cy_Of (Best), Integer (Floor_Of (Best).Z)) + 0.0001;
         Radius : constant := Cells_Per_Stack;
         Pending : array (1 .. 64) of Node;
         First : Positive := 1;
         Last : Natural := 0;

         function Visit (N : Node) return Boolean is
            K : constant Integer := Find (N, False);
         begin
            if K >= 0 then
               --  Closed floors have already offered every legal next
               --  step. An open floor may still improve the route.
               return Table (K).Closed;
            elsif (for some I in 1 .. Last => Pending (I) = N) then
               return True;
            elsif Last = Pending'Last then
               return False;
            end if;
            Last := Last + 1;
            Pending (Last) := N;
            return True;
         end Visit;
      begin
         --  Level octile distance is a lower bound on the estimate.
         if H (Gx + Radius, Gy, Goal_Z) <= Limit then
            return False;
         end if;
         for X in Gx - Radius + 1 .. Gx + Radius - 1 loop
            for Y in Gy - Radius + 1 .. Gy + Radius - 1 loop
               if H (X, Y, Goal_Z) <= Limit and then Clear (Point (X, Y), Point (X, Y)) then
                  declare
                     C : constant Cell := Cell_At (X, Y);
                  begin
                     for I in 1 .. C.N loop
                        if Of_Going (C.F (I), Lv) and then H (X, Y, Integer (C.F (I).Z)) <= Limit
                          and then not Visit (Make (X, Y, I))
                        then
                           return False;
                        end if;
                     end loop;
                  end;
               end if;
            end loop;
         end loop;
         while First <= Last loop
            declare
               N : constant Node := Pending (First);
               X : constant Integer := Cx_Of (N);
               Y : constant Integer := Cy_Of (N);
               Dest : constant Packed_Floor := Floor_Of (N);
            begin
               First := First + 1;
               for D in Dirs'Range (1) loop
                  declare
                     U : constant Integer := X + Dirs (D, 1);
                     V : constant Integer := Y + Dirs (D, 2);
                     C : constant Cell := Cell_At (U, V);
                  begin
                     for I in 1 .. C.N loop
                        if Of_Going (C.F (I), Lv) and then Step_Ok (C.F (I), Dest)
                          and then Clear (Point (U, V), Point (X, Y))
                          and then (D <= 4 or else (Side_Ok (U, Y, C.F (I), Dest) and then Side_Ok (X, V, C.F (I), Dest)))
                          and then not Visit (Make (U, V, I))
                        then
                           return False;
                        end if;
                     end loop;
                  end;
               end loop;
            end;
         end loop;
         return True;
      end Sealed_Approach;

      procedure Done is
      begin
         Wade_Now := Wade_B;
         if Bound_On then
            Reset_Cache;           --  (it may hold no stack for one that was only outside the region)
            Bound_On := False;
         end if;
         Last := (Looked_At => Looked, Seconds => Float (To_Duration (Clock - Began)), Stacks => Built,
                  Out_Of_Reach => Out_Of_Reach, Cut_Short => Cut);
         Tot.Plans := Tot.Plans + 1;
         Tot.Plan_Floors := Tot.Plan_Floors + Long_Integer (Looked);
         Tot.Plan_Seconds := Tot.Plan_Seconds + Long_Float (Last.Seconds);
         Tot.Longest_Plan := Float'Max (Tot.Longest_Plan, Last.Seconds);
         if Last.Seconds >= 0.005 then
            Tot.Slow_Plans := Tot.Slow_Plans + 1;
            Tot.Slow_Seconds := Tot.Slow_Seconds + Long_Float (Last.Seconds);
         end if;
         if Looked >= Budget then
            Tot.Spent_Plans := Tot.Spent_Plans + 1;
            Spent_Counts (Answer) := Spent_Counts (Answer) + 1;
            if Spent_Call /= null then
               declare
                  E : constant Vec3 := (if Work.N > 0 then Work.Pts (Work.N).P else From);
               begin
                  Spent_Call ((From => From, To => To, Budget => Budget, Wade => Wade, Answer => Answer,
                               Result => Work.Result, Reached_M => Sqrt ((E.X - To.X) ** 2 + (E.Y - To.Y) ** 2),
                               Seconds => Last.Seconds));
               end;
            end if;
            --  remembered, by the ground it read (not one the pieces called out of reach: the
            --  floor it then made for was picked from stacks far round its goal, read apart)
            if Memos_On and then not Detour and then Answer /= Castle.Nav.Out_Of_Reach and then Box_X0 <= Box_X1
              and then Box_X1 - Box_X0 + 3 <= Max_Box and then Box_Y1 - Box_Y0 + 3 <= Max_Box
            then
               if Memos (Memo_Next) = null then
                  Memos (Memo_Next) := new Memo;
               end if;
               declare
                  M : Memo renames Memos (Memo_Next).all;
                  K : Natural := 0;
               begin
                  M.From := From;  M.To := To;  M.Budget := Budget;  M.Weight := Weight;  M.Wade := Wade;
                  M.Labels := Labels_On;
                  M.On_Way := Map_On_The_Way;
                  M.Within := Within;
                  M.Refuse := Refuse;
                  M.X0 := Box_X0 - 1;  M.Y0 := Box_Y0 - 1;  M.X1 := Box_X1 + 1;  M.Y1 := Box_Y1 + 1;
                  for X in M.X0 .. M.X1 loop
                     for Y in M.Y0 .. M.Y1 loop
                        M.V (K) := (if X in Nav_Grid'Range (1) and then Y in Nav_Grid'Range (2)
                                    then Version_Src (X, Y) else 0);
                        K := K + 1;
                     end loop;
                  end loop;
                  M.R := Work;
                  M.S := Last;
               end;
               Memo_Next := Memo_Next mod Memos'Length + 1;
            end if;
         end if;
         if Work.Result /= Found then
            Tot.Short_Plans := Tot.Short_Plans + 1;
         end if;
         if Out_Of_Reach then
            Tot.Unreached := Tot.Unreached + 1;
         end if;
         if Last.Seconds > Slow (Slow'Last).Seconds then
            declare
               K : Positive := Slow'Last;
               E : constant Vec3 := (if Work.N > 0 then Work.Pts (Work.N).P else From);
            begin
               while K > 1 and then Slow (K - 1).Seconds < Last.Seconds loop
                  Slow (K) := Slow (K - 1);
                  K := K - 1;
               end loop;
               Slow (K) := (From, To, Last.Seconds, Looked, Work.Result,
                            Sqrt ((E.X - To.X) ** 2 + (E.Y - To.Y) ** 2));
            end;
         end if;
      end Done;

      function Piece (Cx, Cy, Fi : Integer) return Unsigned_16 is
        (Set_Of (Cx / CPS, Cy / CPS, Lv).Comp (Cx mod CPS, Cy mod CPS, Fi));

      --  Whether the goal is out of reach, by the pieces of ground for the
      --  plan's own going: true only when the start's pieces or the goal's
      --  are all known and don't meet (a plan that keeps to a region knows
      --  all of them that matter: what is outside or not loaded is no ground
      --  to it).  Start_Known: it was the start's (From_Side) that were.
      procedure Look_Over (Start_Known : out Boolean) is
         PS : constant Unsigned_16 := Piece (Sx, Sy, Sf);
         PG : constant Unsigned_16 := Piece (Gx, Gy, Gf);
         KS : constant Unsigned_64 := Piece_Key (Sx / CPS, Sy / CPS, PS);
         KG : constant Unsigned_64 := Piece_Key (Gx / CPS, Gy / CPS, PG);
      begin
         Start_Known := False;
         if PS = 0 or else PG = 0 or else KS = KG then
            Answer := (if PS = 0 or else PG = 0 then No_Piece else Same_Piece);
            return;
         end if;
         Gather (Sx / CPS, Sy / CPS, PS, KG, From_Side, Lv);
         if From_Side.Met then
            Answer := Met;
            return;
         end if;
         if (Bound_On or else not From_Side.Open) and then not From_Side.Full then
            Out_Of_Reach := True;
            Start_Known := True;
            Answer := Castle.Nav.Out_Of_Reach;
            return;
         end if;
         Gather (Gx / CPS, Gy / CPS, PG, KS, To_Side, Lv);
         if not To_Side.Met and then (Bound_On or else not To_Side.Open) and then not To_Side.Full then
            Out_Of_Reach := True;
         end if;
         Answer := (if Out_Of_Reach then Castle.Nav.Out_Of_Reach elsif To_Side.Met then Met else Unknown);
      end Look_Over;

      --  Out of reach: the floor nearest the goal (by the estimate, as a
      --  search that went everywhere would have ended) among those in the
      --  start's pieces, or, when only the goal's are known, outside them.
      --  Mapped stacks only, ring by ring round the goal's.
      procedure Nearest_Reachable (Start_Known : Boolean; Tx, Ty, Tf : out Integer; Got : out Boolean) is
         GSX : constant Integer := Gx / CPS;
         GSY : constant Integer := Gy / CPS;
         Best_S : Float := Float'Last;
         Stacks_In : Piece_Sets.Set;
      begin
         Tx := 0;
         Ty := 0;
         Tf := 1;
         Got := False;
         if Start_Known then
            for K of From_Side.Set loop
               Stacks_In.Include (K / 4_096);
            end loop;
         end if;
         for R in 0 .. 64 loop
            exit when Got
              and then Weight * Float (R - 1) * Float (CPS) * Cell_M / (Walk_Speed * Best_Speed * Pull_Now) > Best_S;
            for DX in -R .. R loop
               for DY in -R .. R loop
                  if (abs DX = R or else abs DY = R) and then Current (GSX + DX, GSY + DY)
                    and then (not Bound_On or else Inside (GSX + DX, GSY + DY))
                    and then (not Start_Known
                              or else Stacks_In.Contains (Unsigned_64 ((GSX + DX) * Stacks_XY + (GSY + DY))))
                  then
                     declare
                        P : Stack_Nav renames Navs (GSX + DX, GSY + DY).all;
                        L : constant Label_Set_Access := Set_Of (GSX + DX, GSY + DY, Lv);
                     begin
                        for I in 0 .. CPS - 1 loop
                           for J in 0 .. CPS - 1 loop
                              for F in 1 .. P.Cells (I, J).N loop
                                 if L.Comp (I, J, F) /= 0 then
                                    declare
                                       K  : constant Unsigned_64 := Piece_Key (GSX + DX, GSY + DY, L.Comp (I, J, F));
                                       Ok : constant Boolean :=
                                         (if Start_Known then From_Side.Set.Contains (K)
                                          else not To_Side.Set.Contains (K));
                                       Cx : constant Integer := (GSX + DX) * CPS + I;
                                       Cy : constant Integer := (GSY + DY) * CPS + J;
                                       Sc : constant Float := (if Ok then H (Cx, Cy, Integer (P.Cells (I, J).F (F).Z))
                                                               else Float'Last);
                                    begin
                                       if Sc < Best_S then
                                          Best_S := Sc;
                                          Tx := Cx;
                                          Ty := Cy;
                                          Tf := F;
                                          Got := True;
                                       end if;
                                    end;
                                 end if;
                              end loop;
                           end loop;
                        end loop;
                     end;
                  end if;
               end loop;
            end loop;
         end loop;
      end Nearest_Reachable;
   begin
      Reset_Cache;
      Built := 0;
      Work.Result := None;
      Work.N := 0;
      Work.N_Stamps := 0;
      Work.Overflow := False;
      Wade_Now := Natural'Min (Wade, Wade_B);
      if Version_Src = null or else not Clear (From, From) or else not Clear (To, To) then
         Done;
         return Work;
      end if;
      --  one that ran out of budget, asked again of the same ground: from memory
      if Memos_On and then not Detour then
         for M of Memos loop
            if M /= null and then M.From = From and then M.To = To and then M.Budget = Budget
              and then M.Weight = Weight and then M.Wade = Wade and then M.Labels = Labels_On
              and then M.On_Way = Map_On_The_Way and then M.Within = Within and then M.Refuse = Refuse
              and then Still (M.all)
            then
               Wade_Now := Wade_B;
               Last := M.S;
               Last.Seconds := Float (To_Duration (Clock - Began));
               Last.Stacks := 0;
               Tot.Plans := Tot.Plans + 1;
               Tot.Remembered := Tot.Remembered + 1;
               Tot.Plan_Seconds := Tot.Plan_Seconds + Long_Float (Last.Seconds);
               if M.R.Result /= Found then
                  Tot.Short_Plans := Tot.Short_Plans + 1;
               end if;
               return M.R;
            end if;
         end loop;
      end if;
      Box_X0 := Integer'Last;   Box_Y0 := Integer'Last;
      Box_X1 := Integer'First;  Box_Y1 := Integer'First;
      Bound := Within;
      Bound_On := Within.R > 0.0 or else Within.Stacks > 0;
      if Table = null then
         Table := new Slot_Array;
         Heap := new Heap_Array;
         Raw := new Raw_Array;
         Ways := new Way_Array;
      end if;

      Nearest (From, Sx, Sy, Sf, Have_S);
      Nearest (To, Gx, Gy, Gf, Have_G);
      if not Have_S then
         Done;
         return Work;
      end if;
      Start := Make (Sx, Sy, Sf);
      if Have_G then
         Goal := Make (Gx, Gy, Gf);
         Goal_Z := Integer (Cell_At (Gx, Gy).F (Gf).Z);
      else
         Gx := Cell_Of (To.X);              --  nowhere to stand there: head
         Gy := Cell_Of (To.Y);              --  for it, end where nearest
         Goal := Node'Last;
      end if;

      --  a goal the pieces of ground show to be out of reach: head for the
      --  floor nearest it that can be reached instead of searching everywhere
      if Labels_On and then Have_G and then Start /= Goal
        and then not (Current (Sx / CPS, Sy / CPS) and then Current (Gx / CPS, Gy / CPS))
      then
         Answer := Stale;
      end if;
      if Labels_On and then Have_G and then Start /= Goal
        and then Current (Sx / CPS, Sy / CPS) and then Current (Gx / CPS, Gy / CPS)
      then
         declare
            Start_Known, Got : Boolean;
            Tx, Ty, Tf : Integer;
         begin
            Look_Over (Start_Known);
            if Out_Of_Reach and then Refuse then
               Tot.Refused := Tot.Refused + 1;      --  not made for at all
               Done;
               Tot.Refused_Seconds := Tot.Refused_Seconds + Long_Float (Last.Seconds);
               return Work;
            end if;
            if Out_Of_Reach then
               Nearest_Reachable (Start_Known, Tx, Ty, Tf, Got);
               if not Got or else Make (Tx, Ty, Tf) = Start then
                  Done;
                  return Work;
               end if;
               Gx := Tx;
               Gy := Ty;
               Gf := Tf;
               Goal := Make (Gx, Gy, Gf);
               Goal_Z := Integer (Cell_At (Gx, Gy).F (Gf).Z);
            end if;
         end;
      end if;

      --  On a street the remaining climb is paid on either route. With
      --  an inflated estimate the search closes the uphill shortcut
      --  before it reaches the turn. A mixed verge can contain grass.
      if Path_Bends and then Pull_Now > 1.0 and then Weight = Pulled_Weight
        and then Have_G and then not Out_Of_Reach and then Start /= Goal
        and then By_Path (Sx, Sy, Sf) and then By_Path (Gx, Gy, Gf)
      then
         Search_Weight := 1.0;
      end if;

      Gen := Gen + 1;
      Entries := 0;
      Heap_N := 0;
      declare
         S : constant Integer := Find (Start, True);
      begin
         Table (S).G := 0.0;
         Best := Start;
         Best_H := H (Sx, Sy, Integer (Cell_At (Sx, Sy).F (Sf).Z));
         Push ((F => Best_H, G => 0.0, N => Start));
      end;

      Search :
      while Heap_N > 0 loop
         declare
            It : constant Heap_Item := Pop;
            S  : constant Integer := Find (It.N, False);
         begin
            if not Table (S).Closed and then It.G <= Table (S).G then
               Table (S).Closed := True;
               Looked := Looked + 1;
               if It.N = Goal then
                  Reached := True;
                  Best := Goal;
                  exit Search;
               end if;
               if It.F - It.G < Best_H then
                  Best_H := It.F - It.G;
                  Best := It.N;
               end if;
               if Looked >= Budget or else Entries > Table_Size * 7 / 10 or else Heap_N > Heap_Max - 64 then
                  Cut := Heap_N > 0;
                  exit Search;
               end if;
               declare
                  Cx : constant Integer := Cx_Of (It.N);
                  Cy : constant Integer := Cy_Of (It.N);
                  A  : constant Packed_Floor := Cell_At (Cx, Cy).F (Fi_Of (It.N));
               begin
                  for D in Dirs'Range (1) loop
                     declare
                        Nx   : constant Integer := Cx + Dirs (D, 1);
                        Ny   : constant Integer := Cy + Dirs (D, 2);
                        Diag : constant Boolean := D > 4;
                        C    : constant Cell := Cell_At (Nx, Ny);
                     begin
                        for I in 1 .. C.N loop
                           if Step_Ok (A, C.F (I))
                             and then Clear (Point (Cx, Cy), Point (Nx, Ny))
                             and then (not Diag
                                       or else (Side_Ok (Nx, Cy, A, C.F (I)) and then Side_Ok (Cx, Ny, A, C.F (I))))
                           then
                              declare
                                 K  : constant Node := Make (Nx, Ny, I);
                                 Ng : constant Float := It.G + Step_Cost (A, C.F (I), Diag);
                                 T  : constant Integer := Find (K, True);
                              begin
                                 if not Table (T).Closed and then Ng < Table (T).G then
                                    Table (T).G := Ng;
                                    Table (T).Parent := It.N;
                                    Push ((F => Ng + H (Nx, Ny, Integer (C.F (I).Z)), G => Ng, N => K));
                                 end if;
                              end;
                           end if;
                        end loop;
                     end;
                  end loop;
               end;
               --  Only check a stalled detour. Ordinary short walks
               --  and searches in open country pay no extra scan.
               exit Search when Looked in 1_024 | 4_096 and then Detour and then Have_G
                 and then not Out_Of_Reach and then Path_Bends and then Pull_Now > 1.0
                 and then Sealed_Approach;
            end if;
         end;
      end loop Search;

      if Best = Start and then not Reached then
         Done;
         return Work;
      end if;

      --  the cells, start to end
      declare
         K : Node := Best;
      begin
         loop
            declare
               S : constant Integer := Find (K, False);
            begin
               if N_Raw = Max_Raw then
                  Done;
                  return Work;
               end if;
               N_Raw := N_Raw + 1;
               Raw (N_Raw) := (N => K, G => Table (S).G);
               exit when K = Start;
               K := Table (S).Parent;
            end;
         end loop;
         for I in 1 .. N_Raw / 2 loop
            declare
               T : constant Raw_Step := Raw (I);
            begin
               Raw (I) := Raw (N_Raw + 1 - I);
               Raw (N_Raw + 1 - I) := T;
            end;
         end loop;
      end;

      --  Pulled straight, in two passes: from each point the furthest of the
      --  next 48 cells that a straight line reaches no slower than the cells
      --  did; then the same over those points (up to 64 m), so that a long
      --  straight run is one line.  Then the lines are walked again to put
      --  down the route's points.
      declare
         End_P : constant Vec3 :=
           (if Reached and then not Out_Of_Reach and then Cell_Of (To.X) = Cx_Of (Best)
              and then Cell_Of (To.Y) = Cy_Of (Best)
            then (To.X, To.Y, 0.0) else Centre (Best));
         Start_P : Vec3 := (From.X, From.Y, 0.0);
         NW    : Positive := 1;
         Cur_I : Positive := 1;
         Ok    : Boolean;
         Tm    : Float;
      begin
         if Cell_Of (From.X) /= Cx_Of (Raw (1).N) or else Cell_Of (From.Y) /= Cy_Of (Raw (1).N) then
            Start_P := Centre (Raw (1).N);       --  started from a cell nearby
         end if;
         Ways (1) := (P => Start_P, F => Floor_Of (Raw (1).N), T => 0.0);
         while Cur_I < N_Raw loop
            declare
               Pick  : Positive := Cur_I + 1;
               Fails : Natural := 0;
            begin
               for J in Cur_I + 2 .. Integer'Min (N_Raw, Cur_I + 48) loop
                  declare
                     Pj : constant Vec3 := (if J = N_Raw then End_P else Centre (Raw (J).N));
                  begin
                     Line (Ways (NW).P, Ways (NW).F, Pj, Floor_Of (Raw (J).N), Ok, Tm);
                     if Ok and then Line_Cost <= (Raw (J).G - Raw (Cur_I).G) * 1.02 + 0.01
                       and then Clear (Ways (NW).P, Pj)
                     then
                        Pick := J;
                        Fails := 0;
                     else
                        Fails := Fails + 1;
                        exit when Fails = 8;
                     end if;
                  end;
               end loop;
               NW := NW + 1;
               Ways (NW) := (P => (if Pick = N_Raw then End_P else Centre (Raw (Pick).N)),
                             F => Floor_Of (Raw (Pick).N), T => Raw (Pick).G);
               Cur_I := Pick;
            end;
         end loop;

         declare
            I : Positive := 1;
            T_Acc, D_Acc : Float := 0.0;
         begin
            Work.Result := (if Reached and then not Out_Of_Reach then Found else Partial);
            Add_Point ((Start_P.X, Start_P.Y, Float (Ways (1).F.Z) * 0.25), 0.0, 0.0);
            Note_Stack (Cx_Of (Raw (1).N), Cy_Of (Raw (1).N));
            while I < NW loop
               declare
                  Pick : Positive := I + 1;
               begin
                  for J in I + 2 .. Integer'Min (NW, I + 8) loop
                     exit when abs (Ways (J).P.X - Ways (I).P.X) + abs (Ways (J).P.Y - Ways (I).P.Y) > 90.0;
                     Line (Ways (I).P, Ways (I).F, Ways (J).P, Ways (J).F, Ok, Tm);
                     if Ok and then Line_Cost <= (Ways (J).T - Ways (I).T) * 1.02 + 0.01
                       and then Clear (Ways (I).P, Ways (J).P)
                     then
                        Pick := J;
                     end if;
                  end loop;
                  declare
                     Dx : constant Float := Ways (Pick).P.X - Ways (I).P.X;
                     Dy : constant Float := Ways (Pick).P.Y - Ways (I).P.Y;
                  begin
                     Line (Ways (I).P, Ways (I).F, Ways (Pick).P, Ways (Pick).F, Ok, Tm,
                           Emit => True, T0 => T_Acc, D0 => D_Acc);
                     if not Ok then
                        Work.Result := Partial;   --  cannot happen for a line checked above; stop there
                        exit;
                     end if;
                     T_Acc := T_Acc + Tm;
                     D_Acc := D_Acc + Sqrt (Dx * Dx + Dy * Dy);
                  end;
                  I := Pick;
                  if Work.N = Max_Points then
                     Work.Result := Partial;
                     exit;
                  end if;
               end;
            end loop;
         end;
      end;
      for I in 1 .. N_Raw loop
         Note_Stack (Cx_Of (Raw (I).N), Cy_Of (Raw (I).N));
      end loop;
      Done;
      return Work;
   end Plan_It;

   function Plan (From, To : Vec3; Budget : Positive := 300_000; Weight : Float := Heuristic_Weight;
                  Wade : Natural := Wade_B; Within : Region := Everywhere; Refuse : Boolean := False;
                  Avoid, Also_Avoid, Third_Avoid : Footprint := No_Footprint;
                  Obstacles : Footprints := [])
                  return Route is
   begin
      Pull_Now := (if No_Pull or else Wade < Wade_B then 1.0 else Path_Pull);
      --  (with the pull the estimate is of a way all along a path, lower by that much: the search's own
      --  weight is raised by Pull_Weight of the pull's excess, when it is the one a plan has unless told)
      if Pull_Now > 1.0 and then Weight = Heuristic_Weight then
         return Plan (From, To, Budget, Pulled_Weight, Wade, Within, Refuse, Avoid, Also_Avoid, Third_Avoid, Obstacles);
      end if;
      if not (Prove_Dry and then Wade < Wade_B) then
         return Plan_It (From, To, Budget, Weight, Wade, Within, Refuse, Avoid, Also_Avoid, Third_Avoid, Obstacles);
      end if;
      --  proving (checks and measuring only): an answer of out of reach is
      --  searched for with the pieces off and no budget, on the same ground
      declare
         R    : constant Route := Plan_It (From, To, Budget, Weight, Wade, Within, Refuse, Avoid, Also_Avoid, Third_Avoid, Obstacles);
         Mine : constant Stats := Last;
      begin
         if Mine.Out_Of_Reach then
            declare
               Tot_Was    : constant Totals_Rec := Tot;
               Spent_Was  : constant Answer_Counts := Spent_Counts;
               Slow_Was   : constant Slow_List := Slow;
               Hook_Was   : constant Spent_Hook := Spent_Call;
               Labels_Was : constant Boolean := Labels_On;
               Memos_Was  : constant Boolean := Memos_On;
               Got, Whole : Boolean;
            begin
               Labels_On := False;
               Memos_On := False;
               Spent_Call := null;
               Got := Plan_It (From, To, Positive'Last, Weight, Wade, Within, False, Avoid, Also_Avoid, Third_Avoid, Obstacles).Result = Found;
               Whole := not Last.Cut_Short;
               Labels_On := Labels_Was;
               Memos_On := Memos_Was;
               Spent_Call := Hook_Was;
               Tot := Tot_Was;
               Spent_Counts := Spent_Was;
               Slow := Slow_Was;
               Last := Mine;
               if Got then
                  raise Program_Error with "Castle.Nav: a way of dry going the pieces of ground call out of reach"
                    & " can be gone: from" & From.X'Image & From.Y'Image & " to" & To.X'Image & To.Y'Image
                    & ", wade" & Wade'Image;
               elsif Whole then
                  Tot.Proved := Tot.Proved + 1;
               else
                  Tot.Unproved := Tot.Unproved + 1;
               end if;
            end;
         end if;
         return R;
      end;
   end Plan;

   function Plan_Unpulled (From, To : Vec3; Budget : Positive := 300_000; Weight : Float := Heuristic_Weight;
                           Wade : Natural := Wade_B; Within : Region := Everywhere; Refuse : Boolean := False)
                           return Route is
   begin
      No_Pull := True;
      return R : constant Route := Plan (From, To, Budget, Weight, Wade, Within, Refuse) do
         No_Pull := False;
      end return;
   exception
      when others =>
         No_Pull := False;
         raise;
   end Plan_Unpulled;

   ---------------------------------------------------------------- after edits

   function Changed (R : Route) return Boolean is
   begin
      if Version_Src = null then
         return True;
      end if;
      if R.Overflow then
         return True;
      end if;
      for I in 1 .. R.N_Stamps loop
         if Version_Src (Integer (R.Stamps (I).CX), Integer (R.Stamps (I).CY)) /= R.Stamps (I).Version then
            return True;
         end if;
      end loop;
      return False;
   end Changed;

   --  The floor of P's cell at P's height, if there is one.
   procedure Floor_At_Height (P : Vec3; F : out Packed_Floor; Have : out Boolean) is
      C : constant Cell := Cell_At (Cell_Of (P.X), Cell_Of (P.Y));
      Z : constant Integer := Integer (Float'Rounding (P.Z * 4.0));
   begin
      Have := False;
      F := (others => <>);
      for I in 1 .. C.N loop
         if Integer (C.F (I).Z) = Z and then C.F (I).Speed > 0.0 then
            F := C.F (I);
            Have := True;
            return;
         end if;
      end loop;
   end Floor_At_Height;

   function Still_Good (R : Route; From_Point : Positive) return Boolean is
   begin
      Reset_Cache;
      Tot.Rewalks := Tot.Rewalks + 1;
      Tot.Rewalk_Steps := Tot.Rewalk_Steps + Long_Integer (Integer'Max (0, R.N - From_Point));
      for K in From_Point .. R.N - 1 loop
         declare
            F0, F1 : Packed_Floor;
            H0, H1, Ok : Boolean;
            Tm : Float;
         begin
            Floor_At_Height (R.Pts (K).P, F0, H0);
            Floor_At_Height (R.Pts (K + 1).P, F1, H1);
            if not (H0 and then H1) then
               return False;
            end if;
            Line (R.Pts (K).P, F0, R.Pts (K + 1).P, F1, Ok, Tm);
            if not Ok then
               return False;
            end if;
         end;
      end loop;
      return True;
   end Still_Good;

   procedure Restamp (R : in out Route) is
   begin
      for I in 1 .. R.N_Stamps loop
         R.Stamps (I).Version := Version_Src (Integer (R.Stamps (I).CX), Integer (R.Stamps (I).CY));
      end loop;
   end Restamp;

   function Last_Stats return Stats is (Last);

   function Totals return Totals_Rec is (Tot);
   function Slowest return Slow_List is (Slow);

   procedure Reset_Totals is
   begin
      Tot := (others => <>);
      Spent_Counts := [others => 0];
   end Reset_Totals;

end Castle.Nav;
