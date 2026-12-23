with Castle.Piles;

separate (Castle.Serfs)
procedure Move_Pile_Load (S : in out Serf) is
   P : Pose renames S.P;
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Fw : constant Vec3 := Normalize (S.Spot - S.Target);
   Rt : constant Vec3 := Cross (Fw, Up);
   Bed : Frame renames S.On_Bed;
   Straw : constant Boolean := Bed.Y.Z > 0.0;
   Half : constant Float := (if Straw then 0.40 else 0.50);
   --  Plan the lift from the underside, including a sheaf stored on
   --  its side. Turn the binding back over as the load comes clear.
   Rest : constant Frame :=
     (if Straw then Castle.Piles.Upright (Bed) else Bed);
   Off : constant Side := Other (S.G.Hand);
   Sign : constant Float := Out_Of (Off);
   function Ease (A, B : Float) return Float is
     (Smooth (Clamp ((S.Rail_Phase - A) / (B - A), 0.0, 1.0)));
   --  Read from shoulder to pile. Pick up along the reverse path.
   Height : constant Float := Rest.O.Z - S.Target.Z;
   High : constant Float := Clamp ((Height - 0.88) / 0.32, 0.0, 1.0);
   --  At shoulder height the near end has to pass the cheek before
   --  it can move sideways. For a lower stack it passes under the chin.
   Outward : constant Float := Ease (0.06, 0.66 - 0.12 * High);
   --  A short arm reaching under the tie needs it closer. Only
   --  bring it in early if it is already on the carrying side.
   Beside : constant Float :=
     (if Straw then Clamp (Sign * Dot (Rest.O - S.Target, Rt) / 0.14, 0.0, 1.0)
        * Clamp ((0.65 - S.R.Upper_Arm - S.R.Forearm) / 0.15, 0.0, 1.0)
      else 0.0);
   Across : constant Float := Ease (0.36 + 0.08 * High - 0.07 * Beside, 0.66 + 0.05 * High - 0.13 * Beside);
   Lower : constant Float := Ease (0.14, 0.80);
   Both : constant Float := Ease (0.04, 0.28);
   End_Grip : constant Float := Ease (0.43, 0.57);
   Curl : constant Float := Ease (0.57, 0.71);
   --  Stay down until the load changes hands. The empty worker
   --  finishes rising during the next step (Leave_Load).
   Release : constant Float := (if S.Stowing_Pile then 0.0 else Ease (0.85, 1.0));
   Lean : constant Float := Ease (0.20, 0.70) * (1.0 - Release);
   Bend : constant Float := Lean * Clamp ((0.59 * S.R.Height - Height) / 0.92, 0.0, 1.0);
   Angle : constant Float := -0.08 * Sin (Pi * Outward);
   Axis : constant Vec3 := Fw * Cos (Angle) + Up * Sin (Angle);
   Top : constant Vec3 := Up * Cos (Angle) - Fw * Sin (Angle);
   Along : constant Float := 1.0 + (Len (Rest.X) - 1.0) * Outward;
   Size : constant Float := (if Straw then S.Hand_Size else 1.0);
   Thick : constant Float := Size + (Len (Rest.Z) - Size) * Outward;
   Wide : constant Float := Size + (Len (Rest.Y) - Size) * Outward;
   Shoulder, Base : Vec3;

   --  The last two courses come out along the shoulder. Pull the
   --  butt past the grip, take the weight underneath, then lower only
   --  once the far end is clear of the next course and the other logs.
   procedure High_Log is
      Hoist : constant Float := Ease (0.02, 0.34);
      Slide : constant Float := Ease (0.34, 0.86);
      Reach : constant Float := Ease (0.48, 0.85) * (1.0 - Release);
      Span : constant Float := 0.5 * (1.0 + (Len (Rest.X) - 1.0) * Hoist);
      Depth : constant Float := S.Grip_Half * (1.0 + (Len (Rest.Z) - 1.0) * Hoist);
      Breadth : constant Float := 1.0 + (Len (Rest.Y) - 1.0) * Hoist;
      Around : constant Float := Ease (0.58, 0.69);
      Press : constant Float := Ease (0.69, 0.80);
      Start_Pose : Pose := Standing (S.R, S.Target, P.Heading);
      Start : constant Vec3 := Rest.O - Fw * Dot (Rest.O - S.Target, Fw);
   begin
      --  Follow the resting shoulder to the start of the straight
      --  slide. Turning the chest to reach must not swing the far end.
      Start_Pose.Lean := 0.025;
      Shoulder := Shoulder_Base (S, Chest_Frame (S.R, Start_Pose), S.Grip_Half);
      P.Pelvis := S.Target + Up * (S.R.Hip - 0.036 * Reach - 0.006 * Both) + Fw * (Reach * 0.165);
      P.Lean := 0.025 + 0.165 * Reach;
      P.Bend := 0.045 * Reach;
      P.Tilt := Sign * (0.125 * Ease (0.64, 0.82) - 0.015 * Both) * (1.0 - Release);
      P.Twist := -(1.06 - 0.29 * Reach) * Sign * Both * (1.0 - Release);
      P.Look_Pitch := -0.2 * Both;
      P.Look_Yaw := (0.24 + 0.23 * Reach) * Sign * Both;
      Base := Shoulder + (Start - Shoulder) * Hoist + (Rest.O - Start) * Slide;
      S.Bundle := (Fw * (2.0 * Span), Rt * (-Breadth), Up * (Depth / S.Grip_Half), Base);
      for Sd in Side loop
         declare
            Hold : constant Float := (if Sd = Off then 1.0 else Both) * (1.0 - Release);
            Offs : constant Float := (if Sd = Off then 0.18 else 0.23);
            Forward : constant Float := Float'Max (-Span - Px, Offs - Dot (Base - S.Target, Fw));
            Hand_X : constant Float := Forward + (-Span - Px - Forward) * Around;
            Hand_Y : constant Float := Out_Of (Sd) * (if Sd = Off then 0.02 else 0.094) * Breadth;
            Aim : constant Vec3 := Base + Fw * Hand_X + Rt * Hand_Y + Up * (-Px + 0.6 * Px * Press);
            Free : constant Vec3 := P.Pelvis + Rt * (Out_Of (Sd) * 0.28) + Fw * 0.24;
         begin
            P.Reach (Sd) := True;
            P.Elbows (Sd) := 0.88;
            P.Pole_At (Sd) := (0.0, 0.0, 0.0);
            P.Hand (Sd) := Free + (Aim - Free) * Hold;
         end;
      end loop;
   end High_Log;
begin
   P.At_Palm := True;
   P.Heading := Heading_Of (Fw, P.Heading);
   if not Straw and then Height > Castle.Piles.High_M then
      High_Log;
      return;
   end if;
   P.Pelvis := S.Target + Up * (S.R.Hip * (1.0 - 0.72 * Bend)) + Fw * (0.10 * Bend);
   P.Lean := 0.025 + 0.02 * Lean + 0.38 * Bend;
   P.Bend := 0.12 * Bend;
   P.Tilt := 0.0;
   P.Twist := (if Straw then 0.0 else 0.07) * Sign * Sin (Pi * Outward);
   P.Look_Pitch := 0.04 + 0.13 * Bend;
   P.Look_Yaw := 0.0;

   --  Keep the timber outside the head until it is in front of the
   --  chest. Level the far end before dropping onto the course below.
   Shoulder := Shoulder_Base (S, Chest_Frame (S.R, P), S.Grip_Half);
   if Straw then
      P.Twist := -0.84 * Sign * Sin (Pi * Outward);
      P.Look_Yaw := -P.Twist;
   end if;
   Base := Shoulder + Fw * (Dot (Rest.O - Shoulder, Fw) * Outward)
     + Rt * (Dot (Rest.O - Shoulder, Rt) * Across);
   Base.Z := Shoulder.Z + (Rest.O.Z - Shoulder.Z) * Lower + 0.06 * Sin (Pi * Lower);
   declare
      --  A high course brings the butt past the beard. On the ground
      --  the deeper squat has already carried it under the chin.
      Chin : constant Float := Head_Frame (S.R, P).O.Z - (if Straw then 0.315 else 0.29)
        - 0.10 * Clamp (Height / 0.50, 0.0, 1.0) - 0.04 * Clamp ((1.55 - S.R.Height) / 0.15, 0.0, 1.0);
      Clear : constant Float := Ease (0.265, 0.43) * (1.0 - Ease (0.61, 0.78));
   begin
      Base.Z := Float'Max (Rest.O.Z - Half * Axis.Z, Base.Z - Float'Max (0.0, Base.Z - Chin) * Clear);
   end;
   if Straw then
      declare
         Way : constant Float := (if Dot (Fw, Bed.X) < 0.0 then -1.0 else 1.0);
         Roll : constant Float := 0.5 * Pi * Ease (0.58, 0.76);
         Sideways : constant Vec3 := Rt * (-Way);
         Y : constant Vec3 := Sideways * Cos (Roll) + Top * Sin (Roll);
         Z : constant Vec3 := Top * Cos (Roll) - Sideways * Sin (Roll);
      begin
         S.Bundle := (Axis * (Way * Along), Y * Wide, Z * Thick,
                      Base + (Top - Z) * (S.Grip_Half * Thick));
      end;
   else
      S.Bundle := (Axis * Along, Rt * (-Wide), Top * Thick, Base);
   end if;

   for Sd in Side loop
      declare
         Hold : constant Float := (if Sd = Off then 1.0 else Both) * (1.0 - Release);
         Support : constant Float := (if Straw then (if Sd = Off then 0.325 else 0.18) * Along else 0.32);
         Across_M : constant Float := (if not Straw then 0.08 elsif Sd = Off then 0.05 * Wide else 0.106 * Wide);
         Under : constant Vec3 := Base
           + Axis * (if Sd = Off then 0.18 - (0.17 + Support) * Both else -Support)
           - Top * Px + Rt * (Across_M * Both * Out_Of (Sd));
         Butt : constant Vec3 := Base - Axis * (Half * Along + Px)
           + Top * (S.Grip_Half * Thick) + Rt * (Out_Of (Sd) * 0.055 * Wide);
         Edge : constant Vec3 := Butt - Top * (S.Grip_Half * Thick + Px);
         Palm : constant Vec3 := Under + (Edge - Under) * End_Grip + (Butt - Edge) * Curl;
         Free : constant Vec3 := P.Pelvis + Rt * (Out_Of (Sd) * 0.28) + Fw * 0.25 + Up * 0.03;
      begin
         P.Reach (Sd) := True;
         P.Elbows (Sd) := 0.88;
         P.Pole_At (Sd) := (0.0, 0.0, 0.0);
         P.Hand (Sd) := Free + (Palm - Free) * Hold;
      end;
   end loop;

   --  Shorter arms can run out of reach as the second hand comes
   --  under the load or it touches the bottom course. Shift weight
   --  towards the grip, keeping both feet and the timber in place.
   declare
      Span : constant Float := S.R.Upper_Arm + S.R.Forearm + Px;
      C : constant Frame := Chest_Frame (S.R, P);
      Shift : Vec3 := (0.0, 0.0, 0.0);
   begin
      for Sd in Side loop
         declare
            J : constant Vec3 := S.R.Joint (Upper_Of (Sd));
            D : constant Vec3 := P.Hand (Sd) - (C.O + Shift + C.X * J.X + C.Y * J.Y + C.Z * J.Z);
            Dist : constant Float := Len (D);
         begin
            if Dist > Span then
               Shift := Shift + D * ((Dist - Span) / Dist);
            end if;
         end;
      end loop;
      P.Pelvis := P.Pelvis + Shift * (Both * (1.0 - Release));
   end;
end Move_Pile_Load;
