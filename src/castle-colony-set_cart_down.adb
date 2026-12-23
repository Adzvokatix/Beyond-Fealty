separate (Castle.Colony)
procedure Set_Cart_Down
  (Near : Vec3; K : Positive := 1; Only_Here : Boolean := False) is
   C   : Cart_Rec renames Carts (K);
   Row : Integer;
   procedure Stand (Cx, Cy : Integer; Along_X : Boolean; R : Integer; Turn : Float) is
   begin
      C.P := (Float (Cx) * 0.25, Float (Cy) * 0.25, Float (R + 1) * 0.25);
      C.X := Along_X;
      C.Slant := 0;                               --  (set down so, it stands square to the grid)
      C.Turn := Turn;
      Lay_Bed (C.P, C.X, Lay => True);
      C.Set := True;
      C.Towed := False;
      C.Bound := False;
      C.By := 0;
   end Stand;
   Ax : constant Boolean := Turn_Along_X (C.Turn);
   T  : constant Float :=
     (if Ax then (if Cos (C.Turn) >= 0.0 then 0.0 else Ada.Numerics.Pi)
      else (if Sin (C.Turn) >= 0.0 then Ada.Numerics.Pi / 2.0 else -Ada.Numerics.Pi / 2.0));
begin
   for Ring in 0 .. (if Only_Here then 0 else 10) loop
      for Step in 0 .. (if Ring = 0 then 0 else 11) loop
         declare
            A  : constant Float := Float (Step) * Ada.Numerics.Pi / 6.0;
            Cx : constant Integer := Integer (Float'Rounding ((Near.X + Float (Ring) * Cos (A)) * 4.0));
            Cy : constant Integer := Integer (Float'Rounding ((Near.Y + Float (Ring) * Sin (A)) * 4.0));
            Z  : constant Natural := Zone_Of_Block (Cx, Cy);
            Zs : constant Natural := (if Z in 1 .. N_Zones and then Zones (Z).Kind = Stockpile_Zone then Z else 0);
         begin
            if Bed_Fits (Cx, Cy, Ax, Zs, B (Near.Z) - 1, Row)
              and then (not Only_Here or else abs (Float (Row + 1) * 0.25 - Near.Z) <= 0.25)
            then
               Stand (Cx, Cy, Ax, Row, T);
               return;
            end if;
         end;
      end loop;
   end loop;
   --  An incoming cart's From is its planned stand, which may now
   --  be across an obstacle. Leave the team hitched for a retry.
   if not Only_Here then
      Stand (B (C.From.X + 0.125), B (C.From.Y + 0.125), Turn_Along_X (C.Turn), B (C.From.Z) - 1, T);
   end if;
end Set_Cart_Down;
