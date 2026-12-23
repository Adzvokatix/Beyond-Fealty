with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Colony; use Castle.Colony;

package body Castle.Cart_Turns is
   function Doubles_Back (Stride, Front : Vec3; Shafts : Float) return Boolean is
      D : constant Float := Sqrt (Stride.X ** 2 + Stride.Y ** 2);
   begin
      return D > 0.3 and then Stride.X * Front.X + Stride.Y * Front.Y < 0.0
        and then Stride.X * Cos (Shafts) + Stride.Y * Sin (Shafts) < -0.5 * D;
   end Doubles_Back;

   function Bearing (Start, Fraction : Float; Clockwise : Boolean) return Float is
     (Start + Ada.Numerics.Pi * (if Clockwise and then Fraction < 1.0 then -Fraction else Fraction));

   function Choose
     (Centre : Vec3; Start : Float; Places : Natural;
      Inside : not null access function (K : Positive; X, Y, Margin : Float) return Boolean) return Sweep
   is
      Steps : constant Positive := Integer (Turn_About_S * Tick_Hz);
      Reach : constant := Cart_Back_M - Horse_Back_M;
      --  Up to 12 cm between steps at the leader. Cover the gaps
      --  between shoulder samples along the horse as well.
      Room : constant := Horse_Half_W_M + 0.10;

      function Hits (K : Positive; Clockwise : Boolean) return Boolean is
      begin
         for J in 0 .. Steps loop
            declare
               A : constant Float := Bearing (Start, Float (J) / Float (Steps), Clockwise);
               X : constant Float := Cos (A);
               Y : constant Float := Sin (A);
               function At_Radius (R : Float) return Boolean is
                 (Inside (K, Centre.X + R * X, Centre.Y + R * Y, Room));
            begin
               if At_Radius (Cart_Back_M)
                 or else (for some N in -2 .. 2 => At_Radius (Reach + Float (N) * Horse_Half_L_M / 2.0))
               then
                  return True;
               end if;
            end;
         end loop;
         return False;
      end Hits;

      Can_Left, Can_Right : Boolean := True;
   begin
      for K in 1 .. Places loop
         if Inside (K, Centre.X, Centre.Y, Cart_Back_M + Room) then
            --  A half turn sweeps the same disc under the bed in
            --  either direction. Only the outer two arcs differ.
            if Inside (K, Centre.X, Centre.Y, Sqrt (Bed_Half_L_M ** 2 + Bed_Half_W_M ** 2)) then
               return Blocked;
            end if;
            Can_Left := Can_Left and then not Hits (K, False);
            Can_Right := Can_Right and then not Hits (K, True);
            if not Can_Left and then not Can_Right then
               return Blocked;
            end if;
         end if;
      end loop;
      return (if Can_Left then Left else Right);
   end Choose;
end Castle.Cart_Turns;
