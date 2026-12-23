with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Noise; use Castle.Noise;

package body Castle.Pallets is
   Up : constant Vec3 := (0.0, 0.0, 1.0);

   function Rest (Feet, Toward : Vec3; Tuck_M : Float := 0.0) return Frame is
      X : constant Vec3 := Normalize ((Toward.X - Feet.X, Toward.Y - Feet.Y, 0.0));
   begin
      return (X, Cross (Up, X), Up, Feet + X * (Tuck_M - 1.05));
   end Rest;

   function Reach (Worker : Vec3; Bed : Frame) return Vec3 is
      Ground : constant Vec3 := (Worker.X, Worker.Y, Bed.O.Z);
      Aim : constant Vec3 := Bed.O + Bed.X * 0.20 - Ground;
      D : constant Float := Sqrt (Dot (Aim, Aim));
   begin
      --  Routes end in the walking cell, sometimes beside the
      --  sleeping place. Keep the outer end clear of the boots.
      if D < 0.10 then
         return Ground - Bed.X * 0.58;
      end if;
      return Ground + Aim * (Clamp (D, 0.55 + 0.08 * abs Dot (Normalize (Aim), Bed.Y), 0.64) / D);
   end Reach;

   function Unroll (Bed : Frame; Contact : Vec3; Share, Progress : Float) return Opening is
      --  Loosen the binding and push in one movement. The near
      --  edge stays fixed as the roll travels towards the head.
      Loosen : constant Float := Smoothstep (Unbind, 0.59, Progress);
      Push : constant Float := Smoothstep (0.52, 0.91, Progress);
      Settle : constant Float := Smoothstep (0.88, 1.0, Progress);
      Start : constant Float := Clamp (Dot (Contact - Bed.O, Bed.X), 0.08, 0.80);
      At_X : constant Float := Start - (Start + 0.78) * Push;
      Centre : constant Vec3 := Contact + (Bed.O + Bed.X * At_X - Contact) * Loosen;
      Span : constant Float := (0.95 - At_X + 0.17 * Settle) * Loosen;
      Size : constant Float := Sqrt (Share) * (1.0 - Loosen) + Loosen;
      --  The unwinding roll makes full turns, leaving the top tie
      --  uppermost as the last fold flattens into the bolster.
      Turns : constant Float := Float'Rounding ((Start + 0.78) / (2.0 * Ada.Numerics.Pi * 0.11));
      Angle : constant Float := 2.0 * Ada.Numerics.Pi * Turns * Push;
      X : constant Vec3 := Bed.X * Cos (Angle) + Up * Sin (Angle);
      Z : constant Vec3 := Cross (X, Bed.Y);
      Lift : constant Float := (0.125 * Size + 0.065 * Loosen) * (1.0 - Settle) + 0.1095 * Settle;
   begin
      return
        (Mat => (Bed.X * (Span / 1.90), Bed.Y, Up, Bed.O + Bed.X * (0.95 - 0.5 * Span)),
         Roll => (X * (Size + 0.20 * Settle), Bed.Y * (1.0 + (0.80 / 0.65 - 1.0) * (1.0 - Loosen)),
                  Z * (Size - 0.772 * Settle), Centre + Up * Lift),
         Laid => Span > 0.015);
   end Unroll;
end Castle.Pallets;
