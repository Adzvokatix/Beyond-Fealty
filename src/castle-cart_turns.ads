with Castle.Math; use Castle.Math;

--  A last resort after the cart route and the turns by hand have
--  failed. A forward bend can look like a reversal from the shafts.
package Castle.Cart_Turns is
   function Doubles_Back (Stride, Front : Vec3; Shafts : Float) return Boolean;

   type Sweep is (Left, Right, Blocked);
   function Choose
     (Centre : Vec3; Start : Float; Places : Natural;
      Inside : not null access function (K : Positive; X, Y, Margin : Float) return Boolean) return Sweep;
   --  Inside checks the drawn footprint of place K plus Margin metres.

   function Bearing (Start, Fraction : Float; Clockwise : Boolean) return Float;
   --  The same terminal bearing in both directions keeps the route
   --  from the new heading independent of rounding during the turn.
end Castle.Cart_Turns;
