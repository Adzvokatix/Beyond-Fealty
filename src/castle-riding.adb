with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Math; use Castle.Math;

package body Castle.Riding is
   function Saddle (Hip : Poses.Frame) return Poses.Frame is
      B : Poses.Frame := Hip;
   begin
      B.O := Poses.Place (Hip, (0.0, 9.3, 6.3));
      return B;
   end Saddle;

   function Folds (Top : Cloth.Row_Points; Seat : Poses.Frame; Scale, Down : Float) return Cloth.Grid is
      use Castle.Cloth;
      function Ease (V : Float) return Float is
        (if V <= 0.0 then 0.0 elsif V >= 1.0 then 1.0 else V * V * (3.0 - 2.0 * V));
      Middle : constant Float := Dot ((Top (1) + Top (Nu)) * 0.5 - Seat.O, Seat.X);
      --  The right leg lifts the cloth as it swings across the saddle.
      Swing : constant Float := Sin (Ada.Numerics.Pi * Ease (Down / 0.58));
      Result : Grid;
   begin
      for I in 1 .. Nu loop
         declare
            U : constant Float := 2.0 * Float (I - 1) / Float (Nu - 1) - 1.0;
            Edge : constant Float := U ** 2;
            Lift : constant Float := Swing * (1.0 - 0.15 * Edge);
            X : constant Float := Middle + U * (0.34 * Scale);
            --  The low wing is the part outside the horse, even as
            --  the right edge passes over the centre during the slide.
            Wing : constant Float := Ease ((abs X - 0.24) / 0.114);
            --  Slip off the left flank one fold at a time. As the
            --  shoulders clear it the hem hangs under its own weight.
            Free : constant Float := Ease ((abs X - 0.325) / 0.27) * Ease ((Down - 0.35) / 0.4);
            function At_Back (Width, Behind, Above : Float) return Vec3 is
              (Seat.O + Seat.X * (Middle + U * Width * Scale) - Seat.Y * Behind + Seat.Z * Above);
            --  The cantle reaches 13 cm above the seat. Allow for the
            --  panels spanning the bend and for the slack of the cloth.
            Crest : constant Vec3 := At_Back (0.30, 0.275 + 0.225 * Lift,
                                               0.212 - 0.032 * Edge + 0.245 * Lift);
         begin
            Result (I, 1) := Top (I);
            for J in 2 .. Nv loop
               declare
                  T : constant Float := Float (J - 1) / Float (Nv - 1);
                  Fall : constant Vec3 := Top (I) + Seat.X * (T * U * 0.145 * Scale)
                    - Seat.Y * (0.09 * T) - Vec3'(0.0, 0.0, T * Scale);
                  Supported : constant Vec3 :=
                    (case J is
                        when 2 .. 4 => Top (I) + (Crest - Top (I)) * (T * 2.0)
                          - Seat.Y * ((0.035 + 0.032 * Edge) * Sin (Ada.Numerics.Pi * T * 2.0)),
                        when 5 => At_Back (0.32, 0.406 + 0.205 * Lift, 0.089 - 0.038 * Edge + 0.255 * Lift),
                        when 6 => At_Back (0.335, 0.534 + 0.165 * Lift, 0.005 - 0.061 * Wing + 0.185 * Lift),
                        when others => At_Back (0.34, 0.67 + 0.11 * Lift - 0.044 * Edge + 0.19 * (Scale - 1.0),
                                                -0.022 - 0.094 * Wing + 0.108 * Lift));
               begin
                  Result (I, J) := Supported + (Fall - Supported) * Free;
               end;
            end loop;
         end;
      end loop;
      return Result;
   end Folds;
end Castle.Riding;
