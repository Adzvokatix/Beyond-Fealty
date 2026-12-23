with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;

with Castle.Nav;

package body Castle.Zone_Marks is

   use Castle.Colony;

   Lift_Fill : constant := 0.03;   --  over the ground, so it is not lost in it
   Lift_Edge : constant := 0.04;

   type Run_List is array (Positive range <>) of Zone_Run;

   --  R: a zone's strips, rows south to north and west to east in a row.
   procedure Show (R : Run_List; S : Style) is
      function Top (K : Positive) return Float is (Float (R (K).Z + 1) * 0.25);

      --  a line along the south (North False) or north side of strip K, block columns A .. B
      procedure Side (K : Positive; A, B : Integer; North : Boolean) is
         Y : constant Float := Float (R (K).Y + (if North then 1 else 0)) * 0.25;
      begin
         Castle.Marks.Strip ((Float (A) * 0.25, Y, Top (K) + Lift_Edge), (Float (B + 1) * 0.25, Y, Top (K) + Lift_Edge),
                             S.Edge_W, S.Edge, S.Of_Ground);
      end Side;

      --  the parts of strip K with nothing of rows From .. To beside them
      procedure Open_Sides (K : Positive; From, To : Natural; North : Boolean) is
         Cur : Integer := R (K).X0;
      begin
         for P in From .. To loop
            exit when Cur > R (K).X1;
            if R (P).X1 >= Cur and then R (P).X0 <= R (K).X1 then
               if R (P).X0 > Cur then
                  Side (K, Cur, R (P).X0 - 1, North);
               end if;
               Cur := R (P).X1 + 1;
            end if;
         end loop;
         if Cur <= R (K).X1 then
            Side (K, Cur, R (K).X1, North);
         end if;
      end Open_Sides;

      Row_0 : Positive := 1;       --  this row's strips: Row_0 .. Row_1
      Row_1 : Natural;
      Prev_0 : Positive := 1;      --  the row before's, if it is the next row south
      Prev_1 : Natural := 0;
   begin
      if S.Fill.A > 0.0 then
         for K in R'Range loop
            Castle.Marks.Strip (((Float (R (K).X0) + 0.5) * 0.25, (Float (R (K).Y) + 0.5) * 0.25, Top (K) + Lift_Fill),
                                ((Float (R (K).X1) + 0.5) * 0.25, (Float (R (K).Y) + 0.5) * 0.25, Top (K) + Lift_Fill),
                                0.25, S.Fill, S.Of_Ground);
         end loop;
      end if;
      if S.Edge.A <= 0.0 then
         return;
      end if;
      while Row_0 <= R'Last loop
         Row_1 := Row_0;
         while Row_1 < R'Last and then R (Row_1 + 1).Y = R (Row_0).Y loop
            Row_1 := Row_1 + 1;
         end loop;
         declare
            Next_0 : constant Positive := Row_1 + 1;
            Next_1 : Natural := Row_1;
            Y0     : constant Float := Float (R (Row_0).Y) * 0.25;
         begin
            if Next_0 <= R'Last and then R (Next_0).Y = R (Row_0).Y + 1 then
               Next_1 := Next_0;
               while Next_1 < R'Last and then R (Next_1 + 1).Y = R (Next_0).Y loop
                  Next_1 := Next_1 + 1;
               end loop;
            end if;
            for K in Row_0 .. Row_1 loop
               --  its ends, unless the ground goes on at another level
               if K = Row_0 or else R (K - 1).X1 + 1 /= R (K).X0 then
                  Castle.Marks.Strip ((Float (R (K).X0) * 0.25, Y0, Top (K) + Lift_Edge),
                                      (Float (R (K).X0) * 0.25, Y0 + 0.25, Top (K) + Lift_Edge), S.Edge_W, S.Edge, S.Of_Ground);
               end if;
               if K = Row_1 or else R (K + 1).X0 - 1 /= R (K).X1 then
                  Castle.Marks.Strip ((Float (R (K).X1 + 1) * 0.25, Y0, Top (K) + Lift_Edge),
                                      (Float (R (K).X1 + 1) * 0.25, Y0 + 0.25, Top (K) + Lift_Edge), S.Edge_W, S.Edge, S.Of_Ground);
               end if;
               Open_Sides (K, Prev_0, Prev_1, North => False);
               Open_Sides (K, Next_0, Next_1, North => True);
            end loop;
            --  the row after this one has it to its south only if it is the very next
            if Next_1 >= Next_0 then
               Prev_0 := Row_0;
               Prev_1 := Row_1;
            else
               Prev_0 := 1;
               Prev_1 := 0;
            end if;
         end;
         Row_0 := Row_1 + 1;
      end loop;
   end Show;

   procedure Show_Zone (Z : Positive; S : Style) is
   begin
      if Z > Zone_Count or else Zone_Runs (Z) = 0 then
         return;
      end if;
      declare
         R : Run_List (1 .. Zone_Runs (Z));
      begin
         for K in R'Range loop
            R (K) := Zone_Run_At (Z, K);
         end loop;
         Show (R, S);
      end;
   end Show_Zone;

   procedure Show_Plan (S : Style) is
      R : Run_List (1 .. Planned_Runs);
   begin
      for K in R'Range loop
         R (K) := Planned_Run_At (K);
      end loop;
      if R'Length > 0 then
         Show (R, S);
      end if;
   end Show_Plan;

   --  A path's ground, as lines of block columns that lie level: column X
   --  of blocks, rows Y0 .. Y1 of it, their tops at row Zr.
   type Col_Line is record
      X, Y0, Y1, Zr : Integer;
   end record;
   type Col_Lines is array (Positive range <>) of Col_Line;
   Max_Lines : constant := 16_384;

   --  (what For_Path_Left and For_Path_Line visit comes west to east and
   --  south to north in each column of blocks: a block that carries on the
   --  line before it is added to it)
   procedure Add (L : in out Col_Lines; N : in out Natural; X, Y, Zr : Integer) is
   begin
      if N > 0 and then L (N).X = X and then L (N).Y1 + 1 = Y and then L (N).Zr = Zr then
         L (N).Y1 := Y;
      elsif N < L'Last then
         N := N + 1;
         L (N) := (X, Y, Y, Zr);
      end if;
   end Add;

   procedure Show_Lines (L : Col_Lines; C : Castle.Marks.Colour; Of_Ground : Boolean) is
   begin
      for K of L loop
         declare
            X : constant Float := (Float (K.X) + 0.5) * 0.25;
            Z : constant Float := Float (K.Zr + 1) * 0.25 + Lift_Edge;
         begin
            Castle.Marks.Strip ((X, (Float (K.Y0) + 0.5) * 0.25, Z), (X, (Float (K.Y1) + 0.5) * 0.25, Z), 0.25, C, Of_Ground);
         end;
      end loop;
   end Show_Lines;

   Kept     : Col_Lines (1 .. Max_Lines);
   Kept_N   : Natural := 0;
   Kept_Key : Integer := -1;
   Kept_Age : Natural := 0;        --  calls since it was read
   Read_Every : constant := 30;

   procedure Show_Paths (C : Castle.Marks.Colour := Path_Plan) is
      procedure Each (X, Y, Zr : Integer) is
      begin
         Add (Kept, Kept_N, X, Y, Zr);
      end Each;
   begin
      if Paths_To_Lay = 0 then
         Kept_N := 0;
         Kept_Key := -1;
         return;
      end if;
      Kept_Age := Kept_Age + 1;
      if Kept_Key /= Paths_Left_Key or else Kept_Age >= Read_Every then
         Kept_N := 0;
         Kept_Key := Paths_Left_Key;
         Kept_Age := 0;
         for K in 1 .. Path_Count loop
            For_Path_Left (K, Each'Access);
         end loop;
      end if;
      Show_Lines (Kept (1 .. Kept_N), C, Of_Ground => True);
   end Show_Paths;

   procedure Show_Path_Line (From, To : Vec3; C : Castle.Marks.Colour) is
      Line : Col_Lines (1 .. 4_096);
      N    : Natural := 0;
      procedure Each (X, Y, Zr : Integer) is
      begin
         Add (Line, N, X, Y, Zr);
      end Each;
   begin
      For_Path_Line (From, To, Each'Access);
      Show_Lines (Line (1 .. N), C, Of_Ground => False);
   end Show_Path_Line;

   procedure Show_Path_Stops (From, To : Vec3; C : Castle.Marks.Colour := Refused_C; Whole : Boolean := False) is
      Line : Col_Lines (1 .. 4_096);
      N    : Natural := 0;
      procedure Each (X, Y, Zr, Metre : Integer; Class : Path_Class) is
         pragma Unreferenced (Metre);
      begin
         if Zr >= 0 and then (Whole or else Path_Stops (Class)) then
            Add (Line, N, X, Y, Zr);
         end if;
      end Each;
   begin
      For_Line_Columns (From, To, Each'Access);
      Show_Lines (Line (1 .. N), C, Of_Ground => False);
   end Show_Path_Stops;

   procedure Show_Path_Removal (X, Y : Float; C : Castle.Marks.Colour := Refused_C) is
      Line : Col_Lines (1 .. 8_192);
      N    : Natural := 0;
      procedure Each (Bx, By, Zr : Integer) is
      begin
         if Zr >= 0 and then N < Line'Last then
            Add (Line, N, Bx, By, Zr);
         end if;
      end Each;
   begin
      For_Path_Removal (X, Y, Each'Access);
      Show_Lines (Line (1 .. N), C, Of_Ground => False);
   end Show_Path_Removal;

   procedure Show_Lot (Corner : Lot_Corners; Z : Float; C : Castle.Marks.Colour; Width : Float := 0.08;
                       Bay : Castle.Buildings.Bay_End := Castle.Buildings.No_Bay; Follow_Ground : Boolean := False) is
      use type Castle.Buildings.Bay_End;
      function Along (K, Toward : Positive) return Vec3 is
         P : Vec3 := Corner (K);
      begin
         if (K in 1 | 4 and then Bay = Castle.Buildings.Left_Bay)
           or else (K in 2 | 3 and then Bay = Castle.Buildings.Right_Bay)
         then
            P := P + Normalize (Corner (Toward) - P) * (0.25 * Float (Castle.Buildings.Bay_B));
         end if;
         return (P.X, P.Y, Z);
      end Along;

      procedure Edge (A, B : Vec3) is
         N : constant Positive := Integer'Max (1, Integer (4.0 * Sqrt (Dot (B - A, B - A))));
         P, Q : Vec3 := A;
      begin
         if not Follow_Ground then
            Castle.Marks.Strip (A, B, Width, C);
            return;
         end if;
         --  The finished floor would be partly buried on a slope.
         --  Follow the grass in quarter-metre steps until digging starts.
         for K in 1 .. N loop
            Q := A + (B - A) * (Float (K) / Float (N));
            Q.Z := Lift_Edge + 0.025 + Castle.Nav.Surface_Z ((P.X + Q.X) * 0.5, (P.Y + Q.Y) * 0.5);
            P.Z := Q.Z;
            Castle.Marks.Strip (P, Q, Width, C);
            P := Q;
         end loop;
      end Edge;
   begin
      for K in Corner'Range loop
         declare
            Next : constant Positive := K mod 4 + 1;
            A : constant Vec3 := Along (K, (K + 2) mod 4 + 1);
            B : constant Vec3 := Along (K, Next);
         begin
            if A /= B then
               Edge (A, B);
            end if;
            Edge (B, Along (Next, K));
         end;
      end loop;
   end Show_Lot;

   procedure Show_Survey (V : Housing_Survey) is
      Ink : constant Castle.Marks.Colour := (0.75, 0.98, 1.0, 0.87);
   begin
      for K in 1 .. V.Outlook.Plots loop
         declare
            F : Home_Outline renames V.Homes (K);
            D : constant Vec3 := Normalize (F.Walls (4) - F.Walls (1));
            P : Vec3 := F.Door;
         begin
            Show_Lot (F.Walls, P.Z, Ink, 0.11, F.Bay, Follow_Ground => True);
            P.Z := Castle.Nav.Surface_Z (P.X, P.Y) + Lift_Edge + 0.03;
            Castle.Marks.Strip (P, P + D * 0.58, 0.83, Ink);
         end;
      end loop;
   end Show_Survey;

   procedure Show_Houses (C : Castle.Marks.Colour := House_Plan) is
   begin
      for H in 1 .. House_Count loop
         declare
            V : constant House_View := House_At (H);
            Z : constant Float := V.Corner (1).Z + Lift_Edge;
         begin
            if V.Phase /= Standing then
               --  (where it is drawn: one turned to a path at 45 degrees, turned)
               Show_Lot (V.Drawn, Z, C, 0.1, V.Bay);
               --  its door: a short line out from the front wall
               declare
                  --  the way in: from its front wall toward its back
                  Dx : constant Float := V.Drawn (4).X - V.Drawn (1).X;
                  Dy : constant Float := V.Drawn (4).Y - V.Drawn (1).Y;
                  L  : constant Float := Float'Max (0.01, Sqrt (Dx * Dx + Dy * Dy));
               begin
                  Castle.Marks.Strip ((V.Drawn_Door.X, V.Drawn_Door.Y, Z),
                                      (V.Drawn_Door.X + 0.75 * Dx / L, V.Drawn_Door.Y + 0.75 * Dy / L, Z),
                                      1.0, (C.R, C.G, C.B, C.A * 0.5), True);
               end;
            end if;
         end;
      end loop;
   end Show_Houses;

end Castle.Zone_Marks;
