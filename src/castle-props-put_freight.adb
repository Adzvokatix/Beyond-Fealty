separate (Castle.Props)
procedure Put_Freight (Ground : Vec3; Turn : Float; Freight : Cart_Freight; Salt_Sacks : Natural;
                       Kit, Has_Pad, Tied : Boolean; Last_Tie : Float) is
   Fw : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
   Sideways : constant Vec3 := (-Fw.Y, Fw.X, 0.0);
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Bed : constant Vec3 := Ground + Up * Cart_Bed_M;
   S : Stacks := Arrange (Ground, Turn, Kit or else Salt_Sacks > 0, Has_Pad);

   procedure Place (Kind : Freight_Kind; Count : Positive; Fraction : Float) is
      F : Frame;
      procedure Lay (Look : Castle.Figures.Look_Id; Width : Float := 1.0) is
      begin
         Put_In (Look, (F.X, F.Y * Width, F.Z, F.O));
      end Lay;
   begin
      Stack (S, Kind, F, Fraction);
      case Kind is
         when Timber => Lay (Log);
         when Fieldstones =>
            for J in 1 .. Count loop
               Put_In (Stone, Stone_Place (F, J));
            end loop;
         when Bundled_Straw => Lay (Sheaf, 0.90);
         when Folded_Hides => Lay (Hide, 0.73);
         when Sack_Load => Lay (Sack (Kind), Packed_Width);
         when Berry_Load .. Grain_Load =>
            Lay (Basket_Of (case Kind is
                              when Berry_Load => Berry_Heap,
                              when Root_Load  => Vegetable_Heap,
                              when Apple_Load => Apple_Heap,
                              when others     => Grain_Heap), 0.73);
      end case;
   end Place;

   --  A taut line touches only the high corners of the load. Skip
   --  corners below a straight span rather than sagging into a gap.
   procedure Tie_Down is
      type Point is record
         Across, Height : Float;
      end record;
      Line : array (1 .. 10) of Point;   --  two corners a stack and the two ends
      N : Natural := 0;
      procedure Over (D, H : Float) is
         A, B : Point;
      begin
         while N > 1 loop
            A := Line (N - 1);
            B := Line (N);
            exit when (B.Height - A.Height) * (D - B.Across) > (H - B.Height) * (B.Across - A.Across);
            N := N - 1;
         end loop;
         N := N + 1;
         Line (N) := (D, H);
      end Over;
      function Here (P : Point; Along : Float) return Vec3 is
        (S.Base.O + S.Base.X * Along + S.Base.Y * P.Across + Up * P.Height);
      Narrow : constant Boolean := Freight (Folded_Hides) > 0
        or else (for some L in Berry_Load .. Bagged => Freight (L) > 0);
      Offset : constant Float := (if Has_Pad then 0.28 elsif Narrow then 0.095 else 0.27);
   begin
      Over ((if Has_Pad then -0.30 else -0.52), (if Has_Pad then 0.0 else 0.28));
      for K in 1 .. S.Columns loop
         if S.Top (K) > 0.0 then
            Over (S.Centre (K) - 0.10, S.Top (K) + 0.012);
            Over (S.Centre (K) + 0.10, S.Top (K) + 0.012);
         end if;
      end loop;
      Over ((if Has_Pad then 1.01 else 0.52), 0.28);
      for K in 2 .. N loop
         Put_Stretched (Lead_Rope, Here (Line (K - 1), -Offset), Here (Line (K), -Offset));
         Put_Stretched (Lead_Rope, Here (Line (K - 1), Offset), Here (Line (K), Offset));
      end loop;
   end Tie_Down;

   --  The salt has its own pair of ropes at the front of the bed.
   --  Neither rope relies on the height of the bread stacked behind.
   procedure Lash_Salt is
      Count : constant Natural := Natural'Min (6, Salt_Sacks);
      Left  : constant Float := 0.25 * Float ((Count + 1) / 2) + 0.01;
      Right : constant Float := 0.25 * Float (Count / 2) + 0.01;
   begin
      for Front in Boolean loop
         declare
            Axis : constant Vec3 := Bed + Fw * (if Front then 0.78 else 0.48);
            L : constant Vec3 := Axis - Sideways * 0.34 + Up * Left;
            R : constant Vec3 := Axis + Sideways * 0.34 + Up * Right;
         begin
            Put_Stretched (Lead_Rope, Axis - Sideways * 0.52 + Up * 0.28, L);
            Put_Stretched (Lead_Rope, L, R);
            Put_Stretched (Lead_Rope, R, Axis + Sideways * 0.52 + Up * 0.28);
         end;
      end loop;
   end Lash_Salt;
begin
   for J in 1 .. Natural'Min (6, Salt_Sacks) loop
      Put (Sack, Bed + Fw * 0.63 + Sideways * (if J mod 2 = 0 then 0.19 else -0.19)
           + Up * (0.25 * Float ((J - 1) / 2)), Turn);
   end loop;
   for Kind in Freight_Kind loop
      for J in 1 .. Bundles (Freight, Kind) loop
         Place (Kind, (if Kind = Fieldstones then Natural'Min (4, Freight (Kind) - (J - 1) * 4) else 1),
                (if J = Bundles (Freight, Kind) then Last_Tie else 1.0));
      end loop;
   end loop;
   if Tied and then Salt_Sacks > 2 then
      Lash_Salt;
   end if;
   if Tied and then (for some H of S.Top => H > 0.28) then
      Tie_Down;
   end if;
end Put_Freight;
