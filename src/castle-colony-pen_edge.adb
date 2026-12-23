separate (Castle.Colony)
package body Pen_Edge is
   --  Keep the saved bits in ground order, like the rest of the stable.
   --  Walk the fence in order from one jamb to the other to set its posts.
   type Side is (Front, Far, Back, Near);
   type Column is record
      X, Y, Base, Bit : Integer;
      Edge : Side;
      Along : Float;
      At_Far, At_Back : Boolean;
   end record;
   type Columns is array (Positive range <>) of Column;
   function Before (A, B : Column) return Boolean is
     (if A.Edge /= B.Edge then A.Edge < B.Edge
      elsif A.Along /= B.Along then A.Along < B.Along else A.Bit < B.Bit);
   procedure Sort is new Ada.Containers.Generic_Array_Sort (Positive, Column, Columns, Before);

   function Eligible (Z : Positive) return Boolean is
     (Zones (Z).Kind = Stable_Zone and then Zones (Z).Whole and then Zones (Z).Way_Out
      and then Zones (Z).Flat and then Zones (Z).Stalls and then Rim_Stepped (Z));

   procedure Read_Ring (Z : Positive; C : out Columns; N : out Natural; Previous : Boolean := False) is
      F : constant Box_Frame := (if Previous then Grazing_Frame (Z) else Stable_Frame (Z));
      P : constant Stable_Plan := (Plan_From (F, Zones (Z).Stalls) with delta Strip_Out => Zones (Z).Way_Out);
      Depth : constant Float := Pen_Ring_Depth (Z);
      procedure Collect (Bx, By, Base : Integer; Part : Pen_Part) is
         pragma Unreferenced (Part);
         X : constant Float := (Float (Bx) + 0.5) * 0.25;
         Y : constant Float := (Float (By) + 0.5) * 0.25;
         U : constant Float := Box_U (F, X, Y);
         V : constant Float := Box_V (F, X, Y) - Path_Width_M / 2.0;
         D : constant array (Side) of Float :=
           [V - P.Yard, F.L - U, F.Side - V, U - (if P.Strip_Out then P.Bu1 - Depth else 0.0)];
         S : Side := Front;
      begin
         for J in Side loop
            if D (J) < D (S) then
               S := J;
            end if;
         end loop;
         N := N + 1;
         if N <= C'Last then
            C (N) := (Bx, By, Base, N, S,
                      (case S is when Front => U, when Far => V, when Back => -U, when Near => -V),
                      D (Far) < Depth, D (Back) < Depth);
         end if;
      end Collect;
   begin
      N := 0;
      For_Pen_Ring (Z, Collect'Access, Previous);
      if N in C'Range then
         Sort (C (1 .. N));
      end if;
   end Read_Ring;

   --  A longer shed can now include columns of the old cross fence
   --  in its turn. Join the surviving posts where they actually stand,
   --  including posts spaced by a former bank survey. Keep each course
   --  only while some rail stock remains between its ends.
   procedure Former_Rails (Z : Positive; V : in out Yard_Pieces_View) is
      C : Columns (1 .. Max_Pen_Ring);
      N, Last : Natural := 0;
      function At_Post (P : Column; Up : Integer) return Vec3 is
        (Stable_Block_Seen (Z, P.X, P.Y, (Float (P.Base + Up) + 0.5) * 0.25));
      function Stock (P : Column; Up : Integer) return Boolean is
        (Is_Laid (P.X, P.Y, P.Base + Up, Log, Castle.Blocks.Piece));
      procedure Join (K : Positive; Up : Integer) is
         A : constant Vec3 := At_Post (C (Last), Up);
         B : constant Vec3 := At_Post (C (K), Up);
         Span : constant Float := 0.25 * Sqrt (Float ((C (K).X - C (Last).X) ** 2 + (C (K).Y - C (Last).Y) ** 2));
      begin
         --  Never stretch a rail across a missing post, a bank or
         --  the boundary between turned timber and the open yard.
         if Span <= Pen_Post_M + 0.5 and then abs (Flat_Dist (A, B) - Span) < 0.005
           and then (for some J in Last + 1 .. K - 1 => Stock (C (J), Up))
           and then V.N_Rails < Max_Yard_Rails
           and then (for all R of V.Rails (1 .. V.N_Rails) =>
                       not ((R.A = A and then R.B = B) or else (R.A = B and then R.B = A)))
         then
            V.N_Rails := V.N_Rails + 1;
            V.Rails (V.N_Rails) := (A, B, False);
         end if;
      end Join;
   begin
      Read_Ring (Z, C, N, Previous => True);
      if N > C'Last then
         return;
      end if;
      for K in 1 .. N loop
         if (for all Up in 0 .. Pen_H_B - 1 => Is_Laid (C (K).X, C (K).Y, C (K).Base + Up, Log, 0)) then
            if Last > 0 then
               Join (K, 1);
               Join (K, Pen_H_B - 1);
            end if;
            Last := K;
         end if;
      end loop;
   end Former_Rails;

   --  At placement we require both an unbroken face today and a full
   --  first lift after the wall workers have cut back the ledges. Never
   --  count a cap, a tree, a future fill or a wall below the paddock.
   function Closed (Z : Positive; C : Column; Surveying : Boolean) return Boolean is
      Dx : constant Integer := Way_Dx (Zones (Z).Way);
      Dy : constant Integer := Way_Dy (Zones (Z).Way);
      Top : constant Integer := C.Base + Pen_H_B - 1;
      function High (X, Y : Integer) return Boolean is
      begin
         if (for some H in C.Base .. Top =>
               Mat (X, Y, H) not in Bedrock .. Clay | Coal .. Placer_Gravel | Fieldstone)
         then
            return False;
         end if;
         if not Surveying then
            return True;
         end if;
         declare
            K : constant Natural := Rim_At (Z, X, Y);
            P : Rim_Plan;
         begin
            if K = 0 then
               return False;
            end if;
            P := Rim_Plan_Of (Z, Rims (Z).C (K), C.Base - 1, Zone_Wall_Deep (Z), Zone_Roots_Read (Z), Wait => True);
            return P.Planned and then P.Wall and then P.Stone <= C.Base and then P.Top >= Top;
         end;
      end High;
      --  Two staggered ranks at 45 degrees. A single high diagonal
      --  neighbour can conceal a one-column opening on either flank.
      function Across (I, J : Integer) return Boolean is
        (High (C.X + I, C.Y + J)
         and then (I = 0 or else J = 0 or else
           ((Zone_Of_Block (C.X + I, C.Y) = Z or else High (C.X + I, C.Y))
            and then (Zone_Of_Block (C.X, C.Y + J) = Z or else High (C.X, C.Y + J)))));
   begin
      return (C.At_Far or else C.At_Back)
        and then (not C.At_Far or else Across (Dx, Dy))
        and then (not C.At_Back or else Across (-Dy, Dx));
   end Closed;

   function Spacing (Z : Positive) return Positive is
     (Integer (Float'Floor (Pen_Post_M * 4.0 * (if Aslant_Stable (Z) then Sqrt (2.0) else 1.0))));

   procedure Survey (Z : Positive) is
      C : Columns (1 .. Max_Pen_Ring);
      N, First : Natural;
   begin
      if not Eligible (Z) or else Read_Src = null then
         return;
      end if;
      Read_Ring (Z, C, N);
      if N not in C'Range then
         return;
      end if;
      --  A lone tooth between two end posts saves no timber. Keep the
      --  returns beside the stalls, even where they meet a high bank.
      First := 1;
      for K in 1 .. N + 1 loop
         if K > N or else C (K).Edge not in Far | Back or else not Closed (Z, C (K), Surveying => True) then
            if K - First >= 3 then
               for J in First .. K - 1 loop
                  Zones (Z).Banks (C (J).Bit) := True;
               end loop;
            end if;
            First := K + 1;
         end if;
      end loop;
      if not Valid (Z) then
         Zones (Z).Banks := No_Bank;
      end if;
   end Survey;

   --  Check the saved plan and size it with the same walk used in play.
   function Lay_Out (Z : Positive; R : out Pen_Posts_Rec) return Boolean is
      C : Columns (1 .. Max_Pen_Ring);
      N, Last, Run : Natural := 0;
      Mask : Pen_Mask renames Zones (Z).Banks;
      Step : constant Positive := Spacing (Z);
      procedure Post_At (K : Positive) is
      begin
         R.N := R.N + 1;
         R.Bx (R.N) := C (K).X;
         R.By (R.N) := C (K).Y;
         R.Base (R.N) := C (K).Base;
         if Last > 0 then
            R.S := R.S + 1;
            R.From (R.S) := R.N - 1;
            R.To (R.S) := R.N;
         end if;
         Last := K;
      end Post_At;
   begin
      R := (others => <>);
      if not Eligible (Z) then
         return False;
      end if;
      Read_Ring (Z, C, N);
      if N not in C'Range or else (for some J in N + 1 .. Max_Pen_Ring => Mask (J)) then
         return False;
      end if;
      for K in 1 .. N loop
         if Mask (C (K).Bit) then
            if C (K).Edge not in Far | Back or else not (C (K).At_Far or else C (K).At_Back) then
               return False;
            end if;
            Run := Run + 1;
            Last := 0;
         else
            if Run in 1 .. 2 then
               return False;
            end if;
            Run := 0;
            if Last = 0 then
               if R.N = Max_Pen_Posts then
                  return False;
               end if;
               Post_At (K);
            end if;
            if K = N or else Mask (C (K + 1).Bit) or else C (K).Edge /= C (K + 1).Edge then
               --  End at the last uncovered column. Divide each open
               --  stretch evenly and never run a beam through a bank.
               declare
                  Start : constant Positive := Last;
                  Spans : constant Natural := (K - Start + Step - 1) / Step;
               begin
                  if R.N + Spans > Max_Pen_Posts or else (R.S + Spans) * 2 > Max_Yard_Rails then
                     return False;
                  end if;
                  for J in 1 .. Spans loop
                     Post_At (Start + (J * (K - Start) + Spans / 2) / Spans);
                  end loop;
               end;
            end if;
         end if;
      end loop;
      return Run = 0;
   end Lay_Out;

   function Valid (Z : Positive) return Boolean is
      R : Pen_Posts_Rec;
   begin
      return Zones (Z).Banks = No_Bank or else Lay_Out (Z, R);
   end Valid;

   procedure Posts (Z : Positive; R : out Pen_Posts_Rec) is
   begin
      if not Lay_Out (Z, R) then
         raise Program_Error with "stable perimeter changed after survey";
      end if;
   end Posts;

   procedure For_Bank (Z : Positive; Visit : not null access procedure (X, Y : Integer; Enclosed : Boolean)) is
      C : Columns (1 .. Max_Pen_Ring);
      N : Natural;
   begin
      if Zones (Z).Banks = No_Bank then
         return;
      end if;
      Read_Ring (Z, C, N);
      for J in 1 .. N loop
         if Zones (Z).Banks (C (J).Bit) then
            Visit (C (J).X, C (J).Y, Closed (Z, C (J), Surveying => False));
         end if;
      end loop;
   end For_Bank;
end Pen_Edge;
