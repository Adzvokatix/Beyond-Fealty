separate (Castle.Serfs)
procedure Move_Rack_Log (S : in out Serf) is
   P : Pose renames S.P;
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Off : constant Side := Other (S.G.Hand);
   Sign : constant Float := Out_Of (Off);
   Fw : constant Vec3 := S.On_Bed.Y;
   Rt : constant Vec3 := S.On_Bed.X;
   function Ease (A, B : Float) return Float is
     (Smooth (Clamp ((S.Rail_Phase - A) / (B - A), 0.0, 1.0)));
   Turn : constant Float := Ease (0.02, 0.40);
   Both : constant Float := Ease (0.13, 0.38);
   Lower : constant Float := Ease (0.36, 0.68);
   Slide : constant Float := Ease (0.68, 0.85);
   Release : constant Float := Ease (0.86, 0.98);
   Reach : constant Float := Ease (0.44, 0.71) * (1.0 - Release);
   Depth : constant Float := S.On_Bed.O.Z - S.Target.Z + S.Rack_Lip;
   Crouch : constant Float := Clamp ((S.R.Height * 0.68 - Depth) / 0.95, 0.0, 1.0);
   Angle : constant Float := 0.5 * Pi * Turn;
   Axis : constant Vec3 := Fw * Cos (Angle) - Rt * (Sign * Sin (Angle));
   Outward : constant Vec3 := Rt * (Sign * Cos (Angle)) + Fw * Sin (Angle);
   Shoulder, B : Vec3;
begin
   P.At_Palm := True;
   P.Heading := Heading_Of (Fw, P.Heading);
   if S.Under_Shelf then
      --  Drop the hips to reach under the top board. Leaning over
      --  the stock as at the open cradle would put a hood through it.
      P.Pelvis := S.Target + Up * (S.R.Hip * (1.0 - 0.78 * Reach * Crouch)) + Fw * (0.078 * Reach);
      P.Lean := 0.025 + 0.145 * Reach;
      P.Bend := 0.06 * Reach;
   else
      P.Pelvis := S.Target + Up * (S.R.Hip * (1.0 - 0.45 * Reach * Crouch)) + Fw * (0.16 * Reach);
      P.Lean := 0.025 + (0.06 + 0.65 * Crouch) * Reach;
      P.Bend := (0.07 + 0.18 * Crouch) * Reach;
   end if;
   P.Twist := 0.09 * Sign * Sin (Pi * Turn);
   P.Tilt := 0.0;
   P.Look_Pitch := 0.05 + (if S.Under_Shelf then 0.025 else 0.10) * Reach;
   P.Look_Yaw := 0.0;
   --  Turn the forward end away from the face, then lower it on the
   --  aisle side of the shelf. Slide under the next rail horizontally.
   Shoulder := Shoulder_Base (S, Chest_Frame (S.R, P), S.Grip_Half);
   B := S.Target + Outward * ((1.0 - Turn) * Dot (Shoulder - S.Target, Rt) * Sign + 0.42 * Turn)
     + Fw * (Dot (Shoulder - S.Target, Fw) * (1.0 - Turn));
   B.Z := Shoulder.Z + 0.12 * Sin (Pi * Turn);
   B.Z := B.Z + (S.On_Bed.O.Z + S.Rack_Lip - B.Z) * Lower - S.Rack_Lip * Ease (0.85, 0.91);
   B := B + Flat (S.On_Bed.O - B) * Slide;
   S.Bundle := (Axis, Cross (Up, Axis), Up, B);
   for Sd in Side loop
      declare
         Hold : constant Float := (if Sd = Off then 1.0 - Release else Both * (1.0 - Release));
         Offset : constant Float := (if Sd = Off then 0.18 - 0.37 * Both else 0.19);
         --  Move round the lower edge before pressing against the bark.
         Palm : constant Vec3 := B + Axis * Offset - Up * Px
           - Fw * (0.135 * Ease (0.42, 0.53)) + Up * (0.115 * Ease (0.52, 0.65));
         Rest : constant Vec3 := P.Pelvis + Rt * (Out_Of (Sd) * 0.28) + Fw * 0.25 + Up * 0.03;
      begin
         P.Reach (Sd) := True;
         P.Elbows (Sd) := 0.9;
         P.Pole_At (Sd) := (0.0, 0.0, 0.0);
         P.Hand (Sd) := Rest + (Palm - Rest) * Hold;
      end;
   end loop;
end Move_Rack_Log;
