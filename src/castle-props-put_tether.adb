separate (Castle.Props)
procedure Put_Tether (Post, Halter : Vec3; Turn, Ground_Z : Float) is
   Rope : constant Castle.Figures.Look_Id := Lead_Rope;
   Along : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
   Left : constant Vec3 := (-Along.Y, Along.X, 0.0);
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   D : constant Vec3 := Halter - Post;
   A : constant Vec3 := Along * (if Dot (D, Along) > 0.0 then 0.056 else -0.056);
   L : constant Vec3 := Left * (if Dot (D, Left) > 0.0 then 0.056 else -0.056);
   Knot : constant Vec3 := Post + A + L;
   Loose : constant Vec3 := Knot + A * 0.7 + L * 0.45;
   Span : constant Vec3 := Halter - Knot;
   D2 : constant Float := Dot (Span, Span);
   --  Keep the belly off the ground even as the horse crops the grass.
   Sag : constant Float := Float'Min (0.38, Float'Min (0.42 * Sqrt (Float'Max (0.0, 1.85 ** 2 - D2)),
                         Float'Max (0.0, (Knot.Z + Halter.Z) * 0.5 - Ground_Z - 0.20)));
   P : Vec3 := Knot;
   procedure To_Point (Q : Vec3) is
   begin
      Put_Stretched (Rope, P, Q);
      P := Q;
   end To_Point;
begin
   --  The animated horse may still be turning round. Wait for its
   --  nose to come round before putting the lead on the post.
   if D2 > 2.45 ** 2 then
      return;
   end if;
   for J in 1 .. 2 loop
      declare
         Base : constant Vec3 := Post + Up * (Float (J - 1) * 0.033);
      begin
         To_Point (Base - A + L);
         To_Point (Base - A - L);
         To_Point (Base + A - L);
         To_Point (Base + A + L);
      end;
   end loop;
   To_Point (Loose - Up * 0.035);
   To_Point (Loose + L * 0.45 + Up * 0.025);
   To_Point (Knot + A * 0.4 + L * 0.55);
   To_Point (Loose - Up * 0.23);
   To_Point (Loose - Up * 0.29 + L * 0.7);
   P := Knot;
   for J in 1 .. 8 loop
      declare
         U : constant Float := Float (J) / 8.0;
      begin
         To_Point (Knot + Span * U - Up * (4.0 * Sag * U * (1.0 - U)));
      end;
   end loop;
end Put_Tether;
