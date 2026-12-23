with Castle.Piles;

separate (Castle.Serfs)
procedure Spread_Straw (S : in out Serf) is
   P : Pose renames S.P;
   T : constant Float := S.Bedding;
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Fw : constant Vec3 := S.On_Bed.X;
   Rt : constant Vec3 := Cross (Fw, Up);
   Floor : constant Vec3 := Castle.Piles.Upright (S.On_Bed).O;

   function Ease (A, B : Float) return Float is
     (Smooth (Clamp ((T - A) / (B - A), 0.0, 1.0)));

   Down : constant Float := Ease (0.32, 0.46);
   First : constant Float := Ease (Untied, 0.65);
   Return_In : constant Float := Ease (0.65, 0.77);
   Second : constant Float := Ease (0.77, 0.96);
   Open : constant Float := 0.54 * First + 0.46 * Second;
   --  After the first stroke, lift the palms clear and reach in
   --  again a little farther along the sheaf. Never pull straw back.
   Outward : constant Float := 0.07 + 0.24 * (First - Return_In) + 0.33 * Second;
   Above : constant Float := 0.11 - 0.035 * First + 0.11 * Sin (Pi * Return_In);
   --  Bend at the waist as well as the hips. Keep the shoulders at
   --  the same reach by sitting lower with the knees a little forward.
   Hip_Angle : constant := 0.55;
   Waist : constant Float := S.R.Joint (Chest).Z;
   Seat : constant Vec3 := S.Target + Up * (0.37 + Waist * (Cos (1.09) - Cos (Hip_Angle)))
     + Fw * (Clamp (Dot (Floor - S.Target, Fw) - 0.65, -0.06, 0.09) + Waist * (Sin (1.09) - Sin (Hip_Angle)));
begin
   if T <= 0.32 then
      return;
   end if;
   --  The knees are already bent over the near end. Follow the
   --  binding to the middle and reach down on either side of it.
   P.Pelvis := P.Pelvis + (Seat - P.Pelvis) * Down;
   P.Lean := P.Lean + (Hip_Angle - P.Lean) * Down;
   P.Bend := P.Bend + (1.34 - Hip_Angle - P.Bend) * Down;
   P.Look_Pitch := P.Look_Pitch + (0.11 - P.Look_Pitch) * Down;
   for Sd in Side loop
      declare
         Palm : constant Vec3 := Floor + Fw * (0.13 * Return_In - 0.065)
           + Rt * (Out_Of (Sd) * Outward) + Up * (Above + 0.08 * Sin (Pi * Down));
      begin
         P.Hand (Sd) := P.Hand (Sd) + (Palm - P.Hand (Sd)) * Down;
      end;
   end loop;
   if T >= Untied then
      --  A loosened tie starts as long and narrow as the bound one.
      --  Leave room for boots at the near edge and the partitions at
      --  either side. On completion the stall owns the settled litter.
      S.Bundle := (Fw * (0.36 + 0.17 * Open), Rt * (-0.055 - 0.69 * Open),
                   Up * (1.6 - 0.6 * Open), Floor + Fw * (0.22 * Open));
   end if;
end Spread_Straw;
