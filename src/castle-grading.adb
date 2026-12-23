with Castle.Math; use Castle.Math;

package body Castle.Grading is
   package A renames Castle.Arable;

   function Ridge (S : A.Strip; X, Y : Integer) return Lift is
      P : constant Vec3 := (Float (X) * 0.25, Float (Y) * 0.25, S.Centre.Z);
      V : constant Vec3 := A.Across (S.Way);
      function Turned (Dx, Dy : Float) return Boolean is
        (A.Patch_At (S, P + Vec3'(Dx, Dy, 0.0)) < S.Bed.Turned);
      Across : constant Float := Dot (P - S.Centre, V);
      Side : constant Float := abs (Across - Float'Rounding (Across));
   begin
      if not (Turned (-0.125, -0.125) and then Turned (0.125, -0.125)
              and then Turned (-0.125, 0.125) and then Turned (0.125, 0.125))
      then
         return 0;
      end if;
      --  A broad crown, crumbled shoulders and a narrow drill. Vary
      --  the crumb by world vertex so adjoining metres always meet.
      return 1 + Integer (5.0 * Float'Max (0.0, 1.0 - 5.8 * Side * Side))
        + Boolean'Pos ((X * 13 + Y * 7 + X * (Y mod 11)) mod 7 < 2);
   end Ridge;

   function Corner (A, B, C, D : Integer; Rise : Lift) return Integer is
   begin
      --  Opposite corners on a diagonal ramp can be two levels
      --  apart even though every step round the vertex is one.
      if A < 1 or else B < 1 or else C < 1 or else D < 1
        or else abs (A - B) > 1 or else abs (B - C) > 1 or else abs (C - D) > 1 or else abs (D - A) > 1
      then
         return 0;
      end if;
      return 4 * (A + B + C + D) + Rise;
   end Corner;

   function Level
     (X, Y : Integer; Rise : Lift;
      Floor : not null access function (I, J : Integer) return Integer) return Integer
   is
     (Corner (Floor (X - 1, Y - 1), Floor (X, Y - 1), Floor (X, Y), Floor (X - 1, Y), Rise));

   function At_Point (H : Heights; X, Y : Float) return Float is
     ((Float (H (0)) +
       (if X >= Y then X * Float (H (1) - H (0)) + Y * Float (H (2) - H (1))
        else Y * Float (H (3) - H (0)) + X * Float (H (2) - H (3)))) / 64.0);
end Castle.Grading;
