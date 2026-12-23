with Castle.Angling_Geometry;
with Castle.Bodies;
with Castle.Math; use Castle.Math;
with Castle.Poses; use Castle.Poses;

--  One pole, one hand. All positions are world metres. Heading
--  points forward in radians from east towards north. Main thread.
package Castle.Fishing_Tackle is
   subtype Slot is Castle.Angling_Geometry.Slot;
   Rod_M : constant := Castle.Angling_Geometry.Rod_M;
   Balance_M : constant := Castle.Angling_Geometry.Balance_M;
   Fishing_Grip_M : constant := 0.15;

   --  A stream catch is the pair of Put_Catch. A lake catch is asked
   --  for by its count, up to the five hooks of Castle.Hut_Fittings.
   subtype Line_Count is Natural range 0 .. 5;
   subtype Line_Place is Line_Count range 1 .. Line_Count'Last;

   type Rod_Pose is record
      Butt, Grip, Tip, Float_At : Vec3;
      Right, Float_Up : Vec3;
      Slack : Float := 0.0;
   end record;

   function On_Sill (Base : Frame; Behind : Boolean) return Frame renames Castle.Angling_Geometry.On_Sill;
   function Rack_Grip (Base : Frame; Which : Slot) return Vec3 renames Castle.Angling_Geometry.Rack_Grip;
   function On_Floor (Base : Frame) return Boolean is (Base.Y.Z < -0.99);
   function Stored_Pose (Base : Frame; Which : Slot) return Rod_Pose;
   function Transfer_Pose (Base : Frame; Which : Slot; Hand : Vec3; Heading, Taken : Float) return Rod_Pose;
   function Carry_Grip (Hand : Vec3; Floor_Z, Raise_By : Float) return Vec3;
   --  Target before solving the arm. Lift a short worker's grip with
   --  the pitch of the rod so the butt stays above the floor.
   function Carry_Pose (Hand : Vec3; Heading : Float; Raise_By : Float := 0.0) return Rod_Pose;
   function Fishing_Pose (Hand, Target : Vec3; Heading, Cast : Float) return Rod_Pose;

   procedure Put_Packed (Base : Frame);
   --  Both rods split at their ferrules, inside the bound inner
   --  post row. Base is that row's bottom centre and orientation.
   procedure Put_Stored (Base : Frame; Which : Slot);
   procedure Put_Transfer (Base : Frame; Which : Slot; Hand : Vec3; Heading, Taken : Float);
   --  Taken = 0 at rest with the palm at Rack_Grip, 1 carried.
   --  Draw from the rack along -Base.Y or rise from On_Ground.
   procedure Put_Carried (Hand : Vec3; Heading : Float; Raise_By : Float := 0.0);
   --  Bring the pole near upright in a tight aisle. Zero is the open
   --  walk and one keeps the tip inside the stance at a hook.
   procedure Put_Fishing (Hand, Target : Vec3; Heading, Cast : Float);
   --  Cast = 0 carried, 1 settled at the surveyed target. Reverse
   --  the same motion to bring the tackle back to hand.
   Catch_In_Palm : constant := 0.55;
   procedure Put_Landing (Hand, Free_Hand, Target : Vec3; Heading, Phase : Float; Hooked : Boolean;
                          Lake : Line_Count := 0; Right_Handed : Boolean := True);
   --  Draw the float to the other hand, with the string once hooked.
   --  Phase runs forward over the whole successful retrieve. The palm
   --  has the string from Catch_In_Palm on. A Lake count lands that
   --  many fish in place of the pair, up out of the water first and
   --  then in over the bank. Give Right_Handed with it.
   procedure Put_Catch (Hand : Vec3; Heading : Float; Swing : Float := 0.0);
   --  Two fish on the other hand's cord. Swing in radians, positive
   --  forward, about +/-0.18 on the walk.
   function On_String (Hand : Vec3; Heading : Float; Which : Slot) return Frame;
   --  Where one of the two hangs still, for Castle.Fish_Stock to take it
   --  from there: the middle of its body, its back along X, nose along Z.

   --  A lake catch hangs beside the thigh. Right_Handed is the hand on
   --  the rod, so a right-handed angler has the line in the left palm.
   procedure Put_Lake_Catch (Hand : Vec3; Heading : Float; Right_Handed : Boolean; Count : Line_Count;
                             Swing : Float := 0.0);
   --  Nothing for a count of 0, and all or none in a full frame. Swing
   --  as for Put_Catch, but five fish keep within +/-0.12.
   function On_Lake_Line (Hand : Vec3; Heading : Float; Right_Handed : Boolean; Which : Line_Place;
                          Swing : Float := 0.0) return Frame;
   --  A fish as Put_Lake_Catch draws it, in the frame a hook of the hut
   --  has: the lip at O, the belly along X, the nose along Z, each as
   --  long as its size. Its place goes by its number alone, and it is
   --  the size of the fish on hook 6 - Which.
   procedure Reach_Lake_Line (R : Castle.Bodies.Rig; P : in out Pose; Right_Handed : Boolean; Phase : Float := 1.0);
   --  Bring the free hand of a finished pose to a lake line, before
   --  Solve. It keeps the fish outside that rig's hips, legs and feet
   --  and the tails 20 cm off the ground. For that it levels the hips
   --  and takes out their sway. Where a sharp turn has dropped them it
   --  holds them up, the rod hand with them, and slides a foot that is
   --  out of reach in along the ground. Phase is that of Put_Landing, 1
   --  from then on. It knows nothing of walls: see fishing_tackle.md.
end Castle.Fishing_Tackle;
