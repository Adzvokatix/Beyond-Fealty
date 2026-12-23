separate (Castle.Serfs)
procedure Smooth_Pallet (S : in out Serf) is
   P : Pose renames S.P;
   T : constant Float := S.Bedding;
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Fw : constant Vec3 := S.On_Bed.X;
   Rt : constant Vec3 := Cross (Fw, Up);
   Radius : constant Float := S.Grip_Half * S.Hand_Size;
   Contact : constant Vec3 := S.On_Bed.O + (Rt - Up) * Radius;
   function Ease (A, B : Float) return Float is
     (Smooth (Clamp ((T - A) / (B - A), 0.0, 1.0)));

   --  Once the load clears the chin, swing the two ends about the
   --  middle of the tie. Keep the changing tilt from Move_Pile_Load.
   Angle : constant Float := S.Roll_Turn * Ease (0.22, 0.43);
   function Turn (D : Vec3) return Vec3 is
     (D.X * Cos (Angle) - D.Y * Sin (Angle), D.X * Sin (Angle) + D.Y * Cos (Angle), D.Z);
   B : Frame renames S.Bundle;
   Middle : constant Vec3 := B.O + B.Z * S.Grip_Half;
   Along : constant Vec3 := Turn (Fw);
   Sideways : constant Vec3 := Cross (Along, Up);
   Down : constant Float := Ease (0.18, 0.39);
   Grasp : constant Float := Ease (0.15, 0.26);
   Press : constant Float := Ease (0.40, 0.51);
   Push : constant Float := Ease (0.50, 0.60);
   Back : constant Float := Ease (0.60, 0.71);
   Spread : constant Float := Ease (0.71, 0.94);
   Rise : constant Float := Ease (0.94, 1.0);
   Waist : constant Float := S.R.Joint (Chest).Z;
   Seat : constant Vec3 := S.Target + Up * (0.37 + Waist * (Cos (1.09) - Cos (0.55)))
     + Fw * (Clamp (Dot (Contact - S.Target, Fw) - 0.57, -0.055, 0.11)
             + Waist * (Sin (1.09) - Sin (0.55)));
begin
   if T <= 0.15 then
      return;
   end if;
   B := (Turn (B.X), Turn (B.Y), Turn (B.Z), Middle - Turn (B.Z) * S.Grip_Half);
   P.Pelvis := P.Pelvis + (Seat - P.Pelvis) * Down;
   P.Lean := P.Lean + (0.55 - P.Lean) * Down;
   P.Bend := P.Bend + (0.79 - P.Bend) * Down;
   P.Look_Pitch := P.Look_Pitch + (0.11 - P.Look_Pitch) * Down;
   for Sd in Side loop
      declare
         --  Keep a hand on each side of the binding as it turns.
         --  When working from one end, take a shorter grip on it.
         Outward : constant Vec3 := Rt * Out_Of (Sd);
         Grip : constant Vec3 := Middle + Up * (Radius * 0.70)
           + Along * Dot (Outward * 0.16 - Fw * 0.11, Along)
           + Sideways * (Dot (Outward - Fw, Sideways) * (Radius + 0.018));
         --  Press the tie away, then bring the empty hands back over
         --  the straw and stroke it out to the edges of the near end.
         Palm : constant Vec3 := Contact + Outward * (0.105 + 0.195 * Spread)
           + Fw * (0.105 * Push - 0.165 * Back + 0.115 * Spread)
           + Up * (2.0 * Radius + 0.037 + (0.14 - 2.0 * Radius - 0.037) * Push
                   + 0.09 * Sin (Pi * Back) + 0.055 * Rise);
         Aim : constant Vec3 := Grip + (Palm - Grip) * Press;
      begin
         P.Hand (Sd) := P.Hand (Sd) + (Aim - P.Hand (Sd)) * Grasp;
      end;
   end loop;
end Smooth_Pallet;
