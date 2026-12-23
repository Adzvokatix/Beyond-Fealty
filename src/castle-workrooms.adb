package body Castle.Workrooms is
   function Footprint (P : Plan; Job : Fitting) return Castle.Nav.Kept_Corners is
      function Box (X0, Y0, X1, Y1 : Float) return Castle.Nav.Kept_Corners is
        ([Place (P, X0, Y0), Place (P, X1, Y0), Place (P, X1, Y1), Place (P, X0, Y1)]);
   begin
      case Job is
         when EQ.Raise_Screen =>
            return Box (Far_Jamb - Half_Post, Screen - Half_Post, P.Rear, Screen + Half_Post);
         when EQ.Frame_Passage =>
            return Box (Front - Half_Post, Side, Front + Half_Post, Near_Jamb + Half_Post);
         when EQ.Fit_Log_Rack =>
            return Box (Rack_X (P) - 0.60, Rack_Y - 0.18, Rack_X (P) + 0.60, Screen - Half_Post);
      end case;
   end Footprint;

   --  Choose the closest whole half-metre cell beyond the posts. On a
   --  diagonal the near corner can be 35 cm closer than the centre.
   --  Keep room to lower a log in front of the upper cradle.
   function Approach (P : Store_Plan) return Vec3 is
      O : constant Vec3 := Stock (P);
      N : constant Vec3 := P.Outward;
      Limit : constant Float := 0.75 + (abs N.X + abs N.Y) * 0.25;
      C : constant Vec3 := Place (P, 0.0, 1.25);
      X : constant Float := Float'Floor (C.X * 2.0) * 0.5 + 0.25;
      Y : constant Float := Float'Floor (C.Y * 2.0) * 0.5 + 0.25;
      Best : Vec3 := (0.0, 0.0, -1.0);
      D : Float := 0.99 ** 2;
   begin
      for I in -1 .. 1 loop
         for J in -1 .. 1 loop
            declare
               A : constant Vec3 := (X + 0.5 * Float (I), Y + 0.5 * Float (J), C.Z);
               R : constant Float := Dot (A - O, A - O);
            begin
               if R < D and then Dot (A - P.Root, N) >= Limit - 0.0001 then
                  Best := A;
                  D := R;
               end if;
            end;
         end loop;
      end loop;
      if Best.Z >= 0.0 then
         Best := Best + Normalize (O - Best) * 0.10;
         Best := Best + N * Float'Max (0.0, 1.23 - Dot (Best - P.Root, N));
      end if;
      return Best;
   end Approach;
end Castle.Workrooms;
