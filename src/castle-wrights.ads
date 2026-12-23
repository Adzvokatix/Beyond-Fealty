with Castle.Bodies; use Castle.Bodies;
with Castle.Construction; use Castle.Construction;
with Castle.Math; use Castle.Math;
with Castle.Poses; use Castle.Poses;

--  Presentation of a builder's work with the timber and straw at the site.
package Castle.Wrights is
   --  The gable moves rigidly from low supports to its seat.
   type End_Points is record
      Centre, Crown, Left_Foot, Right_Foot : Vec3;
   end record;
   function Gable_At (G : Gable; Progress : Float) return End_Points;
   procedure Show_Gable (G : Gable; Progress : Float);

   function Turn_From_Rests (Work : Stroke; Dom : Side) return Float;
   function Stowed (Work : Stroke) return Boolean;
   procedure Take_Up (R : Rig; P : in out Pose; Dom : Side; Work : Stroke; Rest : Vec3;
                      Incline : Float; Rails : out Frame; Holding : out Flags);
   procedure Hoist (R : Rig; P : in out Pose; Dom : Side; Rest, Foot, Top : Vec3;
                    Progress, Incline : Float; Rails : out Frame; Holding : out Flags);
   procedure Climb (R : Rig; P : in out Pose; Foot, Top : Vec3; Progress, Height_Above_Ground : Float);
   --  Open and pin the bay with both boots planted, then climb
   --  on the balls of the feet and place both soles on the level
   --  boards. Holding names the hands closed round the two uprights.
   procedure Climb_Stage (R : Rig; P : in out Pose; Dom : Side; S : Scaffold;
                          Progress : Float; Work : Stroke; Holding : out Flags; Opening : Float := 1.0;
                          Offset : Float := 0.0);
   procedure Carry_Stage (R : Rig; P : in out Pose; Dom : Side; Feet, Bearing : Vec3; Held, Stride : Float;
                          Bundle : out Scaffold; Holding : out Flags);
   procedure Mount_Step (R : Rig; P : in out Pose; Base : Frame; Progress : Float);
   procedure Show_Step (Base : Frame);
   --  Stable step only. Face.O is the working surface between the two
   --  tines or on the middle ridge of the dressing board.
   Fork_Length_M : constant := 2.22;
   type Thatch_Fork is record
      Active : Boolean := False;
      Heel, Socket : Vec3;
      Face : Frame;
   end record;
   procedure Lift_Fork (R : Rig; P : in out Pose; Dom : Side; Base : Frame; Progress : Float;
                        Work : Stroke; Fork : out Thatch_Fork);
   function On_Tines (Fork : Thatch_Fork; Work : Stroke) return Frame;
   procedure Show_Fork (Fork : Thatch_Fork; Work : Stroke);

   procedure Balance (R : Rig; P : in out Pose; Rung : Frame; Weight : Float);
   procedure Reach (R : Rig; P : in out Pose; Dom : Side; Work : Stroke; Height_Above_Ground : Float;
                    On_Step : Boolean := False; Pass_Turn : Float := 0.0);

   type Grip is record
      Tool, Piece : Frame;
   end record;
   function Held (F : Frames; Heading : Float; Dom : Side; Work : Stroke; On_Step : Boolean := False) return Grip;
   --  One rigid bundle between the solved grips. Progress is the
   --  receiver's local catch stroke, including the pause before it.
   function Passed_Thatch (Lead : Frames; Lead_Yaw : Float; Receiver : Frames;
                           Receiver_Yaw, Progress : Float) return Frame;
   function Face_At (Tool : Frame; Kind : Operation) return Vec3;
   function Rails_At (Work : Stroke; Fw, Rt : Vec3) return Frame;
   function Blank_At (Work : Stroke; Fw, Rt : Vec3; Dom : Side; Index : Natural) return Vec3;
   procedure Show (G : Grip; Work : Stroke; Dom : Side; Ladder_In_Hand : Frame;
                   On_Step : Boolean := False; Loose_Straw : Boolean := False);
end Castle.Wrights;
