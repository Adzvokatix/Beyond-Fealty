with Ada.Numerics;
with Ada.Text_IO;
with Interfaces; use Interfaces;
with Castle.Bodies.Voxels;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Blocks;      use Castle.Blocks;
with Castle.World_Blocks;
with Castle.Figures;
with Castle.Poses;       use Castle.Poses;
with Castle.Second_Order_1;
with Castle.Second_Order_3;
with Castle.Nav;
use type Castle.Nav.Outcome;
with Castle.Marks;
with Castle.Text;
with Castle.Hand_Tools;
with Castle.Fishing_Tackle;
with Castle.Hut_Fittings;

package body Castle.Serfs is

   package CW renames Castle.Construction;
   package EQ renames Castle.Equipment;
   package FT renames Castle.Fishing_Tackle;
   use type EQ.Action;
   use type EQ.Ingredient;
   use type EQ.Tool;
   use type CW.Operation;
   use type CW.Cut_Kind;
   Seat_Hip : constant := 0.45;   --  sitting: the hips this far over the ground (a seat log 35 cm high)

   package S1 renames Castle.Second_Order_1;
   package S3 renames Castle.Second_Order_3;
   Pi : constant := Ada.Numerics.Pi;

   Made_Up_Ground : Solid_Reader := null;       --  (the checks': Set_Ground_Source)
   procedure Set_Ground_Source (Solid : Solid_Reader) is
   begin
      Made_Up_Ground := Solid;
   end Set_Ground_Source;

   procedure Set_As_It_Was (On : Boolean) is
   begin
      Castle.Bodies.Serf_Detail := not On;
      Castle.Bodies.Elbow_Out := not On;
      Castle.Bodies.Straight_Forearm := not On;
      Castle.Bodies.Elbow_Shirt := not On;
      Castle.Bodies.Long_Forearm := not On;
      Axe_Grip := not On;
      Axe_Edge := not On;
      Clear_Of_Head := not On;
      Across_Back := not On;
      Loads_Clear := not On;
      Load_Grip := not On;
      Building_Tools := not On;
      Bowls := not On;
      Shovels := not On;
      Dig_Held := not On;
      Kept_On_Ground := not On;
   end Set_As_It_Was;

   function Ground_At (X, Y, Near_Z : Float) return Float is
      Bx  : constant Integer := Integer (Float'Floor (X * 4.0));
      By  : constant Integer := Integer (Float'Floor (Y * 4.0));
      Top : constant Integer := Integer (Float'Floor (Near_Z * 4.0)) + 4;
   begin
      if Made_Up_Ground /= null then
         for Bz in reverse Top - 24 .. Top loop
            if Made_Up_Ground (Bx, By, Bz) and then not Made_Up_Ground (Bx, By, Bz + 1) then
               return Float (Bz + 1) * 0.25;
            end if;
         end loop;
         return Near_Z;
      end if;
      for Bz in reverse Top - 24 .. Top loop
         if Class_Of (Castle.World_Blocks.Block_At (Bx, By, Bz).Mat) = Solid
           and then Class_Of (Castle.World_Blocks.Block_At (Bx, By, Bz + 1).Mat) /= Solid
         then
            return Float (Bz + 1) * 0.25;
         end if;
      end loop;
      return Near_Z;
   end Ground_At;

   function Flat (V : Vec3) return Vec3 is ((V.X, V.Y, 0.0));
   function Len (V : Vec3) return Float is (Sqrt (Dot (V, V)));
   function Clamp (X, Lo, Hi : Float) return Float is (Float'Max (Lo, Float'Min (Hi, X)));
   function Smooth (T : Float) return Float is (T * T * (3.0 - 2.0 * T));
   function Other (S : Side) return Side is (if S = Left then Right else Left);
   Out_Of : constant array (Side) of Float := [Left => -1.0, Right => 1.0];   --  along the body's right

   type Foot_State is record
      Pos      : Vec3;                 --  the ankle now
      Base     : Float := 0.0;         --  its height without the lift of a swing
      From, To : Vec3;
      T        : Float := 1.0;         --  swing progress; 1 is planted
      Dur      : Float := 0.4;
      Head, From_Head, To_Head : Float := 0.0;
   end record;
   type Feet_Array is array (Side) of Foot_State;
   type Arm_Filters is array (Side) of S1.Filter;

   type Load_Release is record
      Left, Span : Float := 0.0;
      Shift : Vec3;
      Lean, Tilt, Bend, Twist, Yaw, Pitch : Float := 0.0;
      Arms : Points;
      Elbows : Per_Side;
      Bedding : Boolean := False;
   end record;

   type Hive_Tool is (Free_Hand, Smoking, Slicing, Showing_Comb);
   type Hive_Visit is record
      Action : Hive_Work := No_Hive_Work;
      Held   : Hive_Tool := Free_Hand;
      Phase  : Float := 0.0;
      Base, Tip : Vec3 := (0.0, 0.0, 0.0);
   end record;

   type Rod_Visit is record
      Action : Fishing_Work := No_Fishing;
      Phase  : Float := 0.0;
      Target : Vec3;
      Rack   : Frame;
      Which  : FT.Slot := 1;
      Has_Catch : Boolean := False;
      Lake : FT.Line_Count := 0;
      Rise : Float := 0.0;
   end record;

   Rod_Grip : constant := 0.30;
   function Rod_In_Hand (Action : Fishing_Work; Phase : Float) return Boolean is
     (case Action is
         when No_Fishing => False,
         when Take_Rod   => Phase >= Rod_Grip,
         when Return_Rod => Phase < 1.0 - Rod_Grip,
         when others     => True);

   function Taking (V : Rod_Visit) return Float is
     (if V.Action = Return_Rod then 1.0 - V.Phase else V.Phase);
   function Taken (V : Rod_Visit) return Float is
     (Clamp ((Taking (V) - Rod_Grip) / (1.0 - Rod_Grip), 0.0, 1.0));
   function Cast (V : Rod_Visit) return Float is
     (if V.Action = Hold_Line then 1.0 elsif V.Action = Retrieve_Line then 1.0 - V.Phase else V.Phase);

   type Dressing_Step is (No_Dressing, Fill_Spade, Lift_Bedding, Recover_Muck, Carry_Muck, Cast_Muck, Tip_Heap);

   type Serf is record
      Used     : Boolean := False;
      Last_F   : Frames;                --  its bones as last submitted (what a cloth hangs on)
      Last_Home : Frames;                 --  (and before any turn: Frames_Home)
      G        : Genome;
      O        : Outfit;
      R        : Rig;
      Slot     : Castle.Figures.Look_Id := 1;
      Vox      : Natural := 0;              --  its look as voxel parts (Castle.Figures.Vox_Look_Id; 0: drawn as boxes)
      --  where it is meant to be (later: the simulation's business)
      Target   : Vec3;
      Walker   : Boolean := False;
      A, B     : Vec3;
      Speed    : Float := 1.3;
      Pace     : Float := 0.0;            --  the speed now
      To_B     : Boolean := True;
      Pause    : Float := 0.0;
      Facing   : Float := 0.0;
      Prev_Target : Vec3;
      Up_Want, Up : Float := 0.0;          --  how far over the ground it stands (on a ladder), asked and as drawn
      Rung : Frame;
      Step_Base : Frame;
      Fork : Castle.Wrights.Thatch_Fork;
      Fork_Clear : Boolean := False;
      On_Step : Float := -1.0;
      Rung_Up : Float := 0.0;
      Ladder_Foot, Ladder_Top : Vec3 := (0.0, 0.0, 0.0);
      On_Ladder : Float := -1.0;
      Stage : CW.Scaffold := CW.No_Scaffold;
      Stage_Phase : Float := 0.0;
      Stage_Opening : Float := 1.0;
      Stage_Offset : Float := 0.0;
      Stage_Held : Float := -1.0;
      Stage_Stride : Float := 0.0;
      Stage_Load : CW.Scaffold := CW.No_Scaffold;
      Hoist : Float := -1.0;
      Incline : Float := 0.0;
      Rails : Frame;
      Holding : Flags := [others => False];
      Turn_C  : Float := 1.0;              --  drawn turned about Turn_P (Turn_About): the turn's cosine and
      Turn_S  : Float := 0.0;              --  sine (1, 0: not turned)
      Turn_P  : Vec3 := (0.0, 0.0, 0.0);
      Turn_Want, Turn_A : Float := 0.0;    --  the turn asked and as drawn (it comes on and off in a moment)
      Turn_Fresh : Boolean := True;        --  (no turn has been said of it yet: the first is taken at once, Turn_Paced)
      Route    : Castle.Nav.Route;         --  walkers: the way to the end they are heading for
      Leg      : Positive := 1;            --  between Route points Leg and Leg + 1
      Along    : Float := 0.0;             --  metres along that leg
      Check_At : Float := 0.0;             --  when to look whether the ground under the route changed
      Blocked  : Boolean := False;         --  nowhere to go, or the goal out of reach
      Plan_Ms  : Float := 0.0;
      Looked   : Natural := 0;
      Driven   : Boolean := False;         --  the colony says where it is and what it does
      Motion   : Motion_Kind := Stand;
      Spot     : Vec3 := (0.0, 0.0, 0.0);
      Talk_Phase : Float := -1.0;
      Speaking : Boolean := False;
      Gesture  : Float := 0.0;
      Log      : Boolean := False;          --  a log on the off shoulder
      Across   : Boolean := False;          --  (and the load lies across both shoulders: a deer)
      Shoulder : Boolean := False;          --  (or on the off shoulder: a log, a sheaf, a sack, a ladder)
      Grip_Half : Float := 0.0;
      Building : CW.Stroke := CW.At_Rest;
      Passing_To, Taking_From : Natural := 0;
      Pass_Turn : Float := 0.0;
      Cutting : CW.Axe_Stroke := CW.Axe_Down;
      Tools    : Tool_View;
      Bowl     : Boolean := False;          --  a bowl in the off hand (Bowls)
      Dining   : Boolean := False;
      Sip      : Float := -1.0;            --  the visit to the cask
      Hive     : Hive_Visit;
      Rod      : Rod_Visit;
      Spoon_End : Vec3 := (0.0, 0.0, 0.0);
      Bowl_W   : S1.Filter;                --  0 .. 1: the off hand up before the chest with it
      Buckets  : Boolean := False;          --  a bucket in each hand
      Lead     : Boolean := False;          --  leading a horse: its lead in the dominant hand
      Has_Halter : Boolean := False;
      At_Shafts, Swing_Cart : Boolean := False;
      At_Rail, At_Pile, Stowing_Pile : Boolean := False;
      Handling_Pack, Raising_Rack, Fitting_Parcel : Boolean := False;
      Hand_Size : Float := 1.0;  --  width and height of a tie clear of the stack
      Rack_Lip : Float := -1.0;  --  negative on the cart
      Under_Shelf : Boolean := False;
      Rail_Phase, Board_Z, Clear_Z : Float := 0.0;
      Bedding : Float := -1.0;
      Making_Pallet : Boolean := False;
      Roll_Turn : Float := 0.0;
      On_Bed, Bundle : Frame;
      Stones : Castle.Props.Stone_Places (1 .. 4);
      Passing : Natural range 0 .. 2 := 0;  --  whole fish crossing a cart's side board,
      Fish_At : Castle.Fish_Stock.Resting (1 .. 2);  --  and where they lie on its bed
      Cart_P : Vec3 := (0.0, 0.0, 0.0);
      Cart_Turn : Float := 0.0;
      Halter   : Vec3 := (0.0, 0.0, 0.0);
      Lead_W   : S1.Filter;                --  0 .. 1: that hand back by the hip with it
      Log_W    : S1.Filter;                --  0 .. 1: the off hand up on it
      Work_W   : S1.Filter;                --  0 .. 1: how far into the work pose
      Work     : Motion_Kind := Stand;      --  the work that pose is of (kept while it fades out)
      Lie_W    : S1.Filter;                --  0 .. 1: lying down
      Side_W   : S1.Filter;                --  0 .. 1: and on its side, curled up (asleep)
      Bed_Surface : Float := -1.0;
      Bed_Tuck : Float := 0.0;
      Faces    : Boolean := False;         --  asleep, it turns its face to
      Faces_P  : Vec3 := (0.0, 0.0, 0.0);  --  this (Lie_Facing)
      Tool_W   : S1.Filter;                --  0 .. 1: its tool from where it is stowed into the hand
      Shovel_W : S1.Filter;                --  0 .. 1: a shovel in the hands (Shovels)
      Shovel_Hold : Float := 0.0;          --  seconds it stays in them yet
      Muck_Stall : Float := -1.0;          --  one sweep across the stall, or a normal dig
      Dressing : Dressing_Step := No_Dressing;
      Has_Soil : Boolean := False;
      Soil : Frame;
      Dig_Phase : Float := -1.0;           --  one stroke, or use the lineup clock
      Dig_Dir  : Vec3 := (0.0, 0.0, 0.0);  --  the way up its haft as it is meant (Dig_Held; none yet: 0)
      Tool_Hold : Float := 0.0;            --  seconds the tool stays in the hand yet
      --  how it shows it
      Root     : S3.Filter;
      Heading  : S1.Filter;
      Hip_Z    : S1.Filter;
      Lean     : S1.Filter;
      Arms     : Arm_Filters;
      Gaze     : S3.Filter;            --  (yaw, pitch, 0) of the head
      Sway     : S1.Filter;
      Feet     : Feet_Array;
      Last     : Side := Right;
      Clock    : Float := 0.0;
      Next_Glance : Float := 0.0;
      Glance   : Vec3 := (0.0, 0.0, 0.0);
      Shift    : Float := 0.0;         --  standing: which leg takes the weight
      Next_Shift : Float := 0.0;
      Ground   : Float := 0.0;
      Lively   : Float := 1.0;         --  frequency scale: children quick, elders slow
      Bounce   : Float := 0.7;         --  damping: lower is springier
      P        : Pose;
      After_Load : Load_Release;
   end record;

   Serfs   : array (1 .. Max_Serfs) of Serf;
   N_Serfs : Natural := 0;

   function Count return Natural is (N_Serfs);

   function Dominant (I : Positive) return Side is (Serfs (I).G.Hand);

   function Describe (I : Positive) return String is
     (if I <= N_Serfs then Castle.Bodies.Describe (Serfs (I).G, Serfs (I).O) else "");

   function Where (I : Positive) return Vec3 is
     (if I <= N_Serfs then (S3.Value (Serfs (I).Root).X, S3.Value (Serfs (I).Root).Y, Serfs (I).Ground)
      else (0.0, 0.0, 0.0));

   function Posed (I : Positive) return Pose is (Serfs (I).P);
   function Frames_Of (I : Positive) return Frames is (Serfs (I).Last_F);
   function Frames_Home (I : Positive) return Frames is (Serfs (I).Last_Home);
   function Rig_Of (I : Positive) return Rig is (Serfs (I).R);

   function Hash01 (S : Serf; K, J : Integer) return Float is (Unit (Hash_2 (S.G.Seed + 99, K, J)));

   --  A serf's look as voxel parts, made from its rig and skin (Castle.Bodies.Voxels.Voxel_People;
   --  the game's --no-voxel: none, drawn as boxes as it was).  0 when there is none: off, no slot
   --  free, or a look too big for its parts (drawn as boxes, and said once).
   Scratch_Look : Castle.Bodies.Voxels.Look_Access := null;
   Too_Big_Said : Boolean := False;
   function Voxel_Look_Of (R : Rig; Skin : Skin_Pixels) return Natural is
   begin
      if not Castle.Bodies.Voxels.Voxel_People
        or else Castle.Figures.Voxel_Looks_Used = Castle.Figures.Max_Vox_Looks
      then
         return 0;
      end if;
      if Castle.Bodies.Voxels."=" (Scratch_Look, null) then
         Scratch_Look := new Castle.Bodies.Voxels.Voxel_Look;
      end if;
      Castle.Bodies.Voxels.Build (R, Skin, Scratch_Look.all, Brief_Mesh => False, Fingers => Reference_Body and then Serf_Detail);
      return Castle.Figures.New_Voxel_Look (Scratch_Look.all);
   exception
      when Constraint_Error =>
         if not Too_Big_Said then
            Too_Big_Said := True;
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "serfs: a look too big for its voxel parts, drawn as boxes");
         end if;
         return 0;
   end Voxel_Look_Of;

   --  A growing villager keeps the feet, gaze and momentum already
   --  in the world. Only the response of the joints changes with age.
   procedure Set_Gait (S : in out Serf; First : Boolean) is
      procedure Set (F : in out S1.Filter; P : S1.Params; X : Float) is
      begin
         if First then
            F := S1.Make (P, X);
         else
            S1.Tune (F, P);
         end if;
      end Set;

      procedure Set (F : in out S3.Filter; P : S3.Params; X : Vec3) is
      begin
         if First then
            F := S3.Make (P, X);
         else
            S3.Tune (F, P);
         end if;
      end Set;
   begin
      S.Lively := (if S.G.Age < Working_Age then 1.35 elsif S.G.Age > 60.0 then 0.7
                   else 0.9 + 0.2 * Hash01 (S, 1, 0));
      S.Bounce := 0.55 + 0.35 * Hash01 (S, 2, 0) + (if S.G.Age > 60.0 then 0.2 else 0.0);
      Set (S.Root, (1.6 * S.Lively, 0.9, 0.5), Flat (S.Target));
      Set (S.Heading, (1.1 * S.Lively, 0.9, 0.0), S.Facing);
      Set (S.Hip_Z, (3.0 * S.Lively, 0.6 + 0.2 * S.Bounce, 0.0), S.Ground + S.R.Hip);
      Set (S.Lean, (1.5, 1.0, 0.0), 0.0);
      Set (S.Sway, (1.2 * S.Lively, 0.8, 0.0), 0.0);
      Set (S.Gaze, (1.2 * S.Lively, S.Bounce, -0.2), (0.0, 0.0, 0.0));
      Set (S.Work_W, (2.0 * S.Lively, 1.0, 0.0), 0.0);
      Set (S.Log_W, (2.5 * S.Lively, 1.0, 0.0), 0.0);
      Set (S.Bowl_W, (2.5 * S.Lively, 1.0, 0.0), 0.0);
      Set (S.Lead_W, (2.5 * S.Lively, 1.0, 0.0), 0.0);
      Set (S.Lie_W, (0.9 * S.Lively, 1.0, 0.0), 0.0);
      Set (S.Side_W, (0.9 * S.Lively, 1.0, 0.0), 0.0);
      Set (S.Tool_W, (2.2 * S.Lively, 1.0, 0.0), 0.0);
      Set (S.Shovel_W, (2.2 * S.Lively, 1.0, 0.0), 0.0);
      for Sd in Side loop
         Set (S.Arms (Sd), (2.8 * S.Lively, 0.45 + 0.25 * S.Bounce, 0.0), 0.0);   --  trails the legs by about 30 degrees
      end loop;
   end Set_Gait;

   procedure Spawn (G : Genome; O : Outfit; Where : Vec3; Facing : Float;
                    Walker : Boolean; To : Vec3; Speed : Float; Driven : Boolean := False)
   is
      Skin : Skin_Pixels;
   begin
      if N_Serfs = Max_Serfs or else Castle.Figures.Looks_Used = Castle.Figures.Max_Looks then
         return;
      end if;
      N_Serfs := N_Serfs + 1;
      declare
         S  : Serf renames Serfs (N_Serfs);
         Gz : constant Float := Ground_At (Where.X, Where.Y, Where.Z);
      begin
         S := (others => <>);
         S.Used := True;
         S.G := G;
         S.O := O;
         S.Driven := Driven;
         Build (G, O, S.R, Skin, Sword => not Driven);
         S.Slot := Castle.Figures.New_Look (S.R, Skin);
         S.Vox := Voxel_Look_Of (S.R, Skin);
         S.Target := (Where.X, Where.Y, Gz);
         S.Prev_Target := S.Target;
         S.Ground := Gz;
         S.Walker := Walker;
         S.A := S.Target;
         S.B := To;                            --  Z < 0: whatever floor is highest there
         S.Speed := Speed;
         S.Facing := (if Walker then Heading_Of (To - Where, Facing) else Facing);
         Set_Gait (S, First => True);
         S.P := Standing (S.R, S.Target, S.Facing);
         for Sd in Side loop
            S.Feet (Sd).Pos := S.P.Foot (Sd);
            S.Feet (Sd).Base := S.P.Foot (Sd).Z;
            S.Feet (Sd).From := S.P.Foot (Sd);
            S.Feet (Sd).To := S.P.Foot (Sd);
            S.Feet (Sd).Head := S.Facing;
         end loop;
         S.Next_Glance := 0.5 + 2.0 * Hash01 (S, 3, 0);
         S.Next_Shift := 1.0 + 3.0 * Hash01 (S, 4, 0);
      end;
   end Spawn;

   procedure Spawn_Lineup (N : Positive; Centre : Vec3; Facing : Float; Seed : U64; Winter : Boolean;
                           Each_Turned : Float := 0.0) is
      Across : constant Vec3 := (-Sin (Facing), Cos (Facing), 0.0);   --  their left: the first stands leftmost seen from in front
   begin
      for I in 1 .. N loop
         declare
            G : constant Genome :=
              Random_Genome (Derive (Seed, U64 (I)), Child => I mod 5 = 0, Elder => I mod 7 = 3);
            --  Keep the original six preview looks in seed order.
            O : constant Outfit := (Job => Job_Kind'Val (I mod (Job_Kind'Pos (Lord) + 1)),
                                    Winter => Winter, Cloak_Off => False);
            Off : constant Float := (Float (I) - Float (N + 1) / 2.0) * 0.9;
         begin
            Spawn (G, O, Centre + Across * Off, Facing + Each_Turned, False, Centre, 0.0);
         end;
      end loop;
   end Spawn_Lineup;

   procedure Spawn_Walker (From, To : Vec3; Seed : U64; Job : Job_Kind; Winter : Boolean;
                           Speed : Float := 1.3) is
      Top : constant Float := Castle.Nav.Surface_Z (From.X, From.Y);
   begin
      Spawn (Random_Genome (Seed), (Job, Winter, False), (From.X, From.Y, (if Top >= 0.0 then Top else From.Z)),
             0.0, True, (To.X, To.Y, -1.0), Speed);
   end Spawn_Walker;

   ------------------------------------------------------------------ routes

   procedure Plan_Route (S : in out Serf) is
      Goal : constant Vec3 := (if S.To_B then S.B else S.A);
      --  (kept to the ground round its two ends: the game holds the whole map
      --  since 2026-11-14, and an end that cannot be got to would be looked
      --  for over all of it)
      Mid  : constant Vec3 := ((S.A.X + S.B.X) / 2.0, (S.A.Y + S.B.Y) / 2.0, 0.0);
      Half : constant Float := Sqrt ((S.A.X - S.B.X) ** 2 + (S.A.Y - S.B.Y) ** 2) / 2.0;
   begin
      S.Route := Castle.Nav.Plan ((S.Target.X, S.Target.Y, S.Ground), Goal,
                                  Within => Castle.Nav.Within_M (Mid.X, Mid.Y, Half + Walker_Round_M));
      S.Plan_Ms := Castle.Nav.Last_Stats.Seconds * 1000.0;
      S.Looked := Castle.Nav.Last_Stats.Looked_At;
      S.Leg := 1;
      S.Along := 0.0;
      S.Check_At := S.Clock + 0.5;
      S.Blocked := S.Route.Result /= Castle.Nav.Found;
      if S.Route.Result = Castle.Nav.None or else S.Route.N < 2 then
         S.Route.N := 0;
         S.Pause := 2.0;               --  nowhere walkable from here: wait, then try again
         S.Pace := 0.0;
      end if;
   end Plan_Route;

   procedure Plan_Walkers is
   begin
      for I in 1 .. N_Serfs loop
         if Serfs (I).Walker and then Serfs (I).Route.N = 0 and then Serfs (I).Pause <= 0.0 then
            Plan_Route (Serfs (I));
         end if;
      end loop;
   end Plan_Walkers;

   function Route_Summary (I : Positive) return String is
      use Castle.Text;
      S : Serf renames Serfs (I);
   begin
      if I > N_Serfs or else not S.Walker then
         return "";
      end if;
      return Castle.Nav.Outcome'Image (S.Route.Result) & ", " & Img (Castle.Nav.Length (S.Route), 1) & " m, "
        & Img (Castle.Nav.Total_Time (S.Route), 1) & " s at a walk; planned in " & Img (S.Plan_Ms, 2)
        & " ms, " & Img (S.Looked) & " floors looked at";
   end Route_Summary;

   --  Along the route at the pace each leg takes (slower uphill, wading,
   --  on sand), speeding up and slowing down at 2 m/s/s, and every half
   --  second a look whether the ground under the rest of it has changed.
   procedure Walk (S : in out Serf; Dt : Float) is
      R : Castle.Nav.Route renames S.Route;
   begin
      if S.Pause > 0.0 then
         S.Pause := S.Pause - Dt;
         return;
      end if;
      if R.N < 2 then
         Plan_Route (S);
         if R.N < 2 then
            return;
         end if;
      end if;
      if S.Clock >= S.Check_At then
         S.Check_At := S.Clock + 0.5;
         if Castle.Nav.Changed (R) then
            --  a route that falls short is planned again too: the change may
            --  have opened the way (a bridge built, a wall dug through)
            if R.Result = Castle.Nav.Found and then Castle.Nav.Still_Good (R, S.Leg) then
               Castle.Nav.Restamp (R);
            else
               Plan_Route (S);            --  dug up or built over: from here, again
               if R.N < 2 then
                  return;
               end if;
            end if;
         end if;
      end if;
      declare
         Seg_L : constant Float := R.Pts (S.Leg + 1).D - R.Pts (S.Leg).D;
         Seg_T : constant Float := R.Pts (S.Leg + 1).T - R.Pts (S.Leg).T;
         Want  : constant Float :=
           (if Seg_T > 0.001 and then Seg_L > 0.001 then Seg_L / Seg_T else Castle.Nav.Walk_Speed)
           * S.Speed / Castle.Nav.Walk_Speed;
         Left  : constant Float := R.Pts (R.N).D - (R.Pts (S.Leg).D + S.Along);
         Move  : Float;
      begin
         if Want > S.Pace then
            S.Pace := Float'Min (Want, S.Pace + 2.0 * Dt);
         else
            S.Pace := Float'Max (Want, S.Pace - 3.0 * Dt);
         end if;
         S.Pace := Float'Min (S.Pace, Sqrt (2.0 * 2.0 * Float'Max (0.0, Left)));
         Move := S.Pace * Dt;
         while Move > 0.0 and then S.Leg < R.N loop
            declare
               L : constant Float := R.Pts (S.Leg + 1).D - R.Pts (S.Leg).D;
            begin
               if S.Along + Move < L then
                  S.Along := S.Along + Move;
                  Move := 0.0;
               else
                  Move := Move - (L - S.Along);
                  S.Leg := S.Leg + 1;
                  S.Along := 0.0;
               end if;
            end;
         end loop;
         if S.Leg >= R.N or else Left < 0.02 then
            --  there, or as near as it can get: turn round after a breather
            S.Target := R.Pts (R.N).P;
            S.To_B := not S.To_B;
            S.Pause := 1.5;
            S.Pace := 0.0;
            R.N := 0;
         else
            declare
               A : constant Vec3 := R.Pts (S.Leg).P;
               B : constant Vec3 := R.Pts (S.Leg + 1).P;
               L : constant Float := R.Pts (S.Leg + 1).D - R.Pts (S.Leg).D;
               T : constant Float := (if L > 0.0 then S.Along / L else 0.0);
            begin
               S.Target := (A.X + (B.X - A.X) * T, A.Y + (B.Y - A.Y) * T, A.Z);
            end;
         end if;
      end;
   end Walk;

   Palette : constant array (0 .. 5) of Castle.Marks.Colour :=
     [(1.0, 0.85, 0.3, 0.75), (0.45, 0.85, 1.0, 0.75), (0.75, 1.0, 0.45, 0.75),
      (1.0, 0.6, 0.85, 0.75), (1.0, 1.0, 1.0, 0.7), (0.7, 0.6, 1.0, 0.75)];

   procedure Submit_Routes is
      Lift : constant Vec3 := (0.0, 0.0, 0.08);
   begin
      for I in 1 .. N_Serfs loop
         declare
            S : Serf renames Serfs (I);
            R : Castle.Nav.Route renames S.Route;
            C : constant Castle.Marks.Colour :=
              (if S.Blocked then (1.0, 0.25, 0.2, 0.8) else Palette (I mod Palette'Length));
         begin
            if S.Walker and then R.N >= 2 and then S.Leg < R.N then
               --  each leg lies at the height of its start: the height changes only at points
               Castle.Marks.Strip ((S.Target.X, S.Target.Y, R.Pts (S.Leg).P.Z) + Lift,
                                   (R.Pts (S.Leg + 1).P.X, R.Pts (S.Leg + 1).P.Y, R.Pts (S.Leg).P.Z) + Lift, 0.15, C);
               for K in S.Leg + 1 .. R.N - 1 loop
                  Castle.Marks.Strip (R.Pts (K).P + Lift,
                                      (R.Pts (K + 1).P.X, R.Pts (K + 1).P.Y, R.Pts (K).P.Z) + Lift, 0.15, C);
               end loop;
               declare
                  E : constant Vec3 := R.Pts (R.N).P + Lift;
                  H : constant Float := 0.3;
               begin
                  Castle.Marks.Strip (E + (-H, -H, 0.0), E + (H, -H, 0.0), 0.06, C);
                  Castle.Marks.Strip (E + (H, -H, 0.0), E + (H, H, 0.0), 0.06, C);
                  Castle.Marks.Strip (E + (H, H, 0.0), E + (-H, H, 0.0), 0.06, C);
                  Castle.Marks.Strip (E + (-H, H, 0.0), E + (-H, -H, 0.0), 0.06, C);
               end;
            end if;
         end;
      end loop;
   end Submit_Routes;

   ------------------------------------------------------------------ feet

   --  A swinging foot: across in an ease-in-out, up early when stepping up
   --  and down late when stepping down, lifted on an arc over the way.
   --  Until 70 % of the swing its target follows Land, where the body will
   --  want it when it lands; then it is committed.
   procedure Swing (F : in out Foot_State; Dt : Float; Land : Vec3; Want_Head : Float) is
   begin
      F.T := Float'Min (1.0, F.T + Dt / F.Dur);
      if F.T < 0.7 then
         F.To := Land;
         F.To_Head := Want_Head;
      end if;
      declare
         Hz   : constant Float := Smooth (F.T);
         Up   : constant Float := F.To.Z - F.From.Z;
         Vz   : constant Float :=
           (if Up > 0.01 then 1.0 - (1.0 - F.T) ** 2 elsif Up < -0.01 then F.T ** 2 else Hz);
         Lift : constant Float := (if Up >= 0.0 then 0.06 + 0.45 * Up else 0.05 - 0.15 * Up);
      begin
         F.Base := F.From.Z + Up * Vz;
         F.Pos := (F.From.X + (F.To.X - F.From.X) * Hz, F.From.Y + (F.To.Y - F.From.Y) * Hz,
                   F.Base + Lift * Sin (Pi * F.T));
         F.Head := F.From_Head + (Unwrap (F.To_Head, F.From_Head) - F.From_Head) * Hz;
      end;
   end Swing;

   --  The chop: a wind-up, a quick swing, the bit held in the wood; 1 at the trunk, 0 wound up.
   function Chop_Stroke (Clock : Float) return Float is
      Ph : constant Float := Clock / 1.4 - Float'Floor (Clock / 1.4);
   begin
      return (if Ph < 0.55 then 1.0 - Smooth (Ph / 0.55)
              elsif Ph < 0.68 then ((Ph - 0.55) / 0.13) ** 2
              else 1.0 - 0.06 * Sin (Pi * (Ph - 0.68) / 0.32));
   end Chop_Stroke;

   --  The dig, over Dig_Period: where the shovel's edge is from the spot, and where the off hand holds
   --  its crutch from the hips, in the body's own terms (along its forward, toward its dominant side,
   --  up; metres), and how far the trunk is turned toward the throw (0 .. 1).  The dominant hand is on
   --  the haft between them, Dig_Low up it from the edge.
   --  (Dig_Held: and how far the trunk is bent to it, radians, and the hips let down, metres: the hands
   --  are on a haft whose foot is in the ground half a metre before the feet)
   type Dig_Key is record
      Fwd, Side, Up : Float;     --  the edge, from the spot
      Of_F, Of_S, Of_U : Float;  --  the crutch, from the hips
      Turn          : Float;
      Lean, Crouch  : Float;
   end record;
   Dig_Keys : constant array (0 .. 4) of Dig_Key :=
     [(0.0, 0.0, 0.12, 0.28, -0.10, 0.20, 0.0, 0.45, 0.08),       --  poised over the spot
      (0.04, 0.0, -0.10, 0.30, -0.08, 0.10, 0.0, 0.65, 0.12),     --  driven in
      (-0.10, 0.0, 0.40, 0.18, -0.05, 0.04, 0.2, 0.40, 0.08),     --  levered down at the crutch, the blade lifted with its earth
      (-0.10, 0.45, 0.70, 0.18, 0.05, 0.10, 1.0, 0.15, 0.04),     --  swung up and out to the dominant side, the earth thrown
      (0.0, 0.0, 0.12, 0.28, -0.10, 0.20, 0.0, 0.45, 0.08)];      --  and back
   Dig_At : constant array (0 .. 4) of Float := [0.0, 0.28, 0.5, 0.74, 1.0];

   function Dig_Now (Clock : Float) return Dig_Key is
      Ph : constant Float := Clock / Dig_Period - Float'Floor (Clock / Dig_Period);
   begin
      for K in 0 .. 3 loop
         if Ph < Dig_At (K + 1) then
            declare
               T : constant Float := Smooth ((Ph - Dig_At (K)) / (Dig_At (K + 1) - Dig_At (K)));
               A : Dig_Key renames Dig_Keys (K);
               B : Dig_Key renames Dig_Keys (K + 1);
               function L (X, Y : Float) return Float is (X + (Y - X) * T);
            begin
               return (L (A.Fwd, B.Fwd), L (A.Side, B.Side), L (A.Up, B.Up), L (A.Of_F, B.Of_F), L (A.Of_S, B.Of_S),
                       L (A.Of_U, B.Of_U), L (A.Turn, B.Turn), L (A.Lean, B.Lean), L (A.Crouch, B.Crouch));
            end;
         end if;
      end loop;
      return Dig_Keys (0);
   end Dig_Now;

   --  Aiming and chopping, the chest turned toward the side of the dominant hand (Clear_Of_Head): so
   --  far that the bow's shoulder leads; with the axe, back as it is wound up and a little past the
   --  front as it strikes.  Radians, left (as Pose.Twist).
   function Work_Twist (S : Serf) return Float is
      Sd : constant Float := Out_Of (S.G.Hand);
   begin
      case S.Work is
         when Aim  => return -Sd * Aim_Turn;
         when Chop =>
            declare
               T : constant Float := Chop_Stroke (S.Clock);
            begin
               return -Sd * (Chop_Turn * (1.0 - T) - Chop_Follow * T);
            end;
         when Dig  => return -Sd * Dig_Turn * Dig_Now (S.Clock).Turn;     --  (Shovels: toward the throw)
         when others => return 0.0;
      end case;
   end Work_Twist;

   Upper_Of : constant array (Side) of Bone := [Left => Upper_Arm_L, Right => Upper_Arm_R];

   --  A load across the shoulders, behind the head (Across_Back, the reference body's).
   function Deer_Back (S : Serf) return Boolean is
     (Across_Back and then Castle.Bodies.Reference_Body and then S.Across and then S.Log);

   --  A load on the shoulder kept clear of the head (Loads_Clear, the reference body's).
   function Load_Kept (S : Serf) return Boolean is
     (Loads_Clear and then Castle.Bodies.Reference_Body and then S.Shoulder and then S.Log);

   Hand_Bone : constant array (Side) of Bone := [Left => Hand_L, Right => Hand_R];
   Fore_Bone : constant array (Side) of Bone := [Left => Forearm_L, Right => Forearm_R];

   function Palm_Of (F : Frames; Sd : Side) return Vec3 is (F (Hand_Bone (Sd)).O - F (Hand_Bone (Sd)).Z * Px);

   --  Lift before tipping, then level the cup before lowering it.
   function Cup_Lift (S : Serf) return Float is
     (Smooth (Clamp ((S.Sip - 0.19) / 0.29, 0.0, 1.0)) * Smooth (Clamp ((0.91 - S.Sip) / 0.24, 0.0, 1.0)));
   function Cup_Tip (S : Serf) return Float is
     (Smooth (Clamp ((S.Sip - 0.44) / 0.13, 0.0, 1.0)) * Smooth (Clamp ((0.71 - S.Sip) / 0.09, 0.0, 1.0)));

   function Has_Pail (S : Serf) return Boolean is
     (S.Buckets or else (S.Tools.Issued and then Castle.Hand_Tools.Holds_Pail (S.Tools.Gear, False)));

   function Can_Fish (S : Serf) return Boolean is
     (S.Used and then S.Driven and then S.G.Age >= Working_Age and then S.Motion in Stand | Walk
      and then S.Tools.Work.Kind = EQ.Free and then S.Building.Kind = CW.No_Work
      and then S.Hive.Action = No_Hive_Work and then S.Talk_Phase < 0.0 and then S.Dressing = No_Dressing
      and then S.Stage.Rungs = 0 and then S.On_Ladder < 0.0 and then S.Hoist < 0.0 and then S.Rung_Up = 0.0
      and then not (S.At_Shafts or S.At_Rail or S.At_Pile or S.Log or S.Bowl or S.Lead or Has_Pail (S)));

   --  Keep the short paddle below a high course if the shaft cannot
   --  reach it safely. The builder can still prepare the loose bunch.
   function At_Eave (S : Serf) return Boolean is
     (S.On_Step >= 0.0 and then S.Building.Target.Z <= S.Step_Base.O.Z + 2.50);

   function Braced (S : Serf) return Boolean is
     (Load_Grip and then S.Grip_Half > 0.0 and then Load_Kept (S));

   function Lift (S : Serf) return Float is
     (Clamp (S1.Value (S.Log_W), 0.0, 1.0) * (1.0 - Clamp (S1.Value (S.Work_W), 0.0, 1.0)));

   function Head_Half_Px (R : Rig) return Float is
      W : Float := 0.0;
   begin
      for K in 1 .. R.Count loop
         if R.Boxes (K).On = Head then
            W := Float'Max (W, Float'Max (abs R.Boxes (K).Lo.X, abs (R.Boxes (K).Lo.X + R.Boxes (K).Size.X)));
         end if;
      end loop;
      return W;
   end Head_Half_Px;

   --  The load and the reaching hand need the same point, even on a
   --  twisting torso. The shoulder joint is fixed in the chest frame.
   function Shoulder_Base (S : Serf; C : Frame; Half_W : Float) return Vec3 is
      Off : constant Side := Other (S.G.Hand);
      J : constant Vec3 := S.R.Joint (Upper_Of (Off));
      Joint : constant Vec3 := C.O + C.X * J.X + C.Y * J.Y + C.Z * J.Z;
      Out_M : Float := 0.06;
   begin
      if Loads_Clear and then Castle.Bodies.Reference_Body and then Half_W > 0.0 then
         Out_M := Float'Max (Out_M, Head_Half_Px (S.R) * Px + Half_W + Load_Clear - abs J.X);
      end if;
      return Joint + C.X * (Out_M * Out_Of (Off)) + C.Z * 0.07;
   end Shoulder_Base;

   --  Clear_Of_Head is the reference body's.
   function Head_Kept return Boolean is (Clear_Of_Head and then Castle.Bodies.Reference_Body);

   function Drawing_Bow (S : Serf) return Boolean is
     (Head_Kept and then S.Driven and then S.Motion = Aim and then S.O.Job = Hunter
      and then (not S.Tools.Issued or else S.Tools.Gear (EQ.Bow))
      and then S.Tools.Work.Kind = EQ.Free and then S.Rod.Action = No_Fishing);

   --  Kept_On_Ground: whether it is of this one now (driven by the colony, on its feet, not on a ladder)
   function Kept (S : Serf) return Boolean is
     (Kept_On_Ground and then S.Driven and then S.Up_Want = 0.0 and then S.Motion not in Lie | Sleep | Sit_Eat);
   --  (what Ground_At reads)
   function Solid_At (Bx, By, Bz : Integer) return Boolean is
     (if Made_Up_Ground /= null then Made_Up_Ground (Bx, By, Bz)
      else Class_Of (Castle.World_Blocks.Block_At (Bx, By, Bz).Mat) = Solid);
   --  A ladder can project well past its carrier. Look along both
   --  rails before turning through an alley or lowering by a wall.
   --  Allow for the upper rail turning out and the head of the stride.
   function Ladder_Incline (Rest : Vec3; Heading : Float) return Float is
      Fw : constant Vec3 := (Cos (Heading), Sin (Heading), 0.0);
   begin
      for J in 1 .. 23 loop
         for D in -1 .. 1 loop
            if D /= 0 then
               declare
                  Spot : constant Vec3 := Rest + Fw * (0.10 * Float (J * D));
                  X : constant Integer := Integer (Float'Floor (Spot.X * 4.0));
                  Y : constant Integer := Integer (Float'Floor (Spot.Y * 4.0));
                  Z : constant Integer := Integer (Float'Floor (Spot.Z * 4.0));
               begin
                  if Solid_At (X, Y, Z) or else Solid_At (X, Y, Z - 2) or else Solid_At (X, Y, Z + 2) then
                     return Arccos (Clamp ((0.10 * Float (J) - 0.52) / CW.Half_Ladder_M, 0.0, 1.0)) / (0.5 * Pi);
                  end if;
               end;
            end if;
         end loop;
      end loop;
      return 0.0;
   end Ladder_Incline;

   --  Kept_On_Ground: where the colony has one, T, on ground.  T itself where its own block column has ground in
   --  the three rows under it (or it stands on no row of blocks, or in the ground); else the nearest point to T
   --  over one of the eight columns round it that bears at T's height, Kept_Inset in from the edge crossed; T
   --  where there is none.
   function Borne (T : Vec3) return Vec3 is
      Bx : constant Integer := Integer (Float'Floor (T.X * 4.0));
      By : constant Integer := Integer (Float'Floor (T.Y * 4.0));
      Fz : constant Integer := Integer (Float'Floor ((T.Z + 0.01) * 4.0));
      Best   : Vec3 := T;
      Best_D : Float := Float'Last;
   begin
      if abs (T.Z - Float (Fz) * 0.25) > 0.01 or else Solid_At (Bx, By, Fz)
        or else (for some D in 1 .. 3 => Solid_At (Bx, By, Fz - D))
      then
         return T;
      end if;
      for X in Bx - 1 .. Bx + 1 loop
         for Y in By - 1 .. By + 1 loop
            if (X /= Bx or else Y /= By) and then Solid_At (X, Y, Fz - 1) and then not Solid_At (X, Y, Fz) then
               declare
                  Px : constant Float :=
                    (if X = Bx then T.X else Clamp (T.X, Float (X) * 0.25 + Kept_Inset, Float (X + 1) * 0.25 - Kept_Inset));
                  Py : constant Float :=
                    (if Y = By then T.Y else Clamp (T.Y, Float (Y) * 0.25 + Kept_Inset, Float (Y + 1) * 0.25 - Kept_Inset));
                  D  : constant Float := (Px - T.X) ** 2 + (Py - T.Y) ** 2;
               begin
                  if D < Best_D then
                     Best_D := D;
                     Best := (Px, Py, T.Z);
                  end if;
               end;
            end if;
         end loop;
      end loop;
      return Best;
   end Borne;

   --  Keep the chest clear when arms reach at waist height.
   function Waist_High (Kind : EQ.Action) return Boolean is
     (Kind in EQ.Take_Tool | EQ.Return_Tool | EQ.Hang_Tool | EQ.Unhook_Tool | EQ.Fit_Shelf
        | EQ.Lift_Food | EQ.Carry_Food | EQ.Tip_Food | EQ.Service_Tool | EQ.Give_Tool | EQ.Receive_Tool | EQ.Seed_Work);

   --  Down to a pile or over a cart's side with whole fish, or for them.
   function Reaching_For_Fish (S : Serf) return Boolean is
     (S.Tools.Work.Food = EQ.River_Fish
      and then (S.Passing > 0 or else S.Tools.Work.Kind = EQ.Lift_Food
                or else (S.Tools.Work.Kind = EQ.Carry_Food and then S.Tools.Work.Progress < 1.0)));

   function Axe_Face (Haft : Vec3; Dom : Side; Kind : CW.Cut_Kind) return Vec3 is
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      Across : constant Vec3 := Cross (Up, Haft);
   begin
      if Dot (Across, Across) < 1.0E-6 then
         return (1.0, 0.0, 0.0);
      end if;
      return Normalize (if Kind = CW.Cut_Stump then Cross (Across, Haft) else Across * Out_Of (Dom));
   end Axe_Face;

   procedure Chop_Pose (S : in out Serf) is separate;
   function Spade_At (Edge, Axis : Vec3) return Frame is
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      --  The leading face tilts under the soil as the shaft lowers.
      Right : constant Vec3 := Normalize (Cross (Up, Axis));
   begin
      return (Right, Cross (Axis, Right), Axis, Edge);
   end Spade_At;

   Muck_Release : constant := 0.61;
   Heap_Release : constant := 0.72;
   function On_Blade (Blade : Frame) return Frame is
     (Blade.X * (-1.0), Blade.Z, Blade.Y, Blade.O + Blade.Y * 0.012 + Blade.Z * 0.125);

   procedure Dig_Pose (S : in out Serf) is separate;
   function At_Spade (S : Serf) return Boolean is
     (Dig_Held and then Head_Kept and then S.Driven and then (S.Motion = Dig or else S.Dressing = Carry_Muck)
      and then S.Building.Kind = CW.No_Work and then S.Tools.Work.Kind = EQ.Free);

   --  The shafts are fixed at the front of the cart. Each hand is
   --  8 cm short of its tip. Facing the bed reverses the two sides.
   function Shaft_Base (S : Serf; Sd : Side) return Vec3 is
     (Castle.Props.Shaft_Root (S.Cart_P, S.Cart_Turn, (Sd = Left) xor S.Swing_Cart));

   procedure Take_Shafts (S : in out Serf) is
      Along : constant Vec3 := (Cos (S.Cart_Turn), Sin (S.Cart_Turn), 0.0);
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      Radius : constant := 1.17;
      Arm : constant Float := (S.R.Upper_Arm + S.R.Forearm + Px) * 0.94;
      Lift : Float := 0.04;
      C : Frame;
   begin
      S.P.At_Palm := True;
      S.P.Lean := (if S.Swing_Cart then 0.28 else 0.14);
      S.P.Bend := (if S.Swing_Cart then 0.14 else 0.04);
      S.P.Twist := 0.0;
      S.P.Look_Pitch := (if S.Swing_Cart then 0.16 else 0.05);
      S.P.Look_Yaw := 0.0;
      C := Chest_Frame (S.R, S.P);
      --  Intersect the arc of the grip with the shoulder's reach.
      --  Use the higher of the two minimum angles so both arms can
      --  bend and the pair stays level as a boot rises on a step.
      for Sd in Side loop
         declare
            J : constant Vec3 := S.R.Joint (Upper_Of (Sd));
            D : constant Vec3 := C.O + C.X * J.X + C.Y * J.Y + C.Z * J.Z - Shaft_Base (S, Sd);
            Ahead : constant Float := Dot (D, Along);
            Span : constant Float := Sqrt (Ahead ** 2 + D.Z ** 2);
         begin
            if Span > 0.01 then
               Lift := Float'Max (Lift, Arctan (D.Z, Ahead)
                 - Arccos (Clamp ((Dot (D, D) + Radius ** 2 - Arm ** 2) / (2.0 * Span * Radius), -1.0, 1.0)));
            end if;
         end;
      end loop;
      for Sd in Side loop
         S.P.Hand (Sd) := Shaft_Base (S, Sd) + Along * (Radius * Cos (Lift)) + Up * (Radius * Sin (Lift));
         S.P.Reach (Sd) := True;
         S.P.Elbows (Sd) := (if S.Swing_Cart then 0.65 else 0.1);
         S.P.Pole_At (Sd) := (0.0, 0.0, 0.0);
      end loop;
   end Take_Shafts;

   procedure Move_Freight (S : in out Serf) is separate;
   procedure Fit_Rack (S : in out Serf) is separate;
   procedure Tend (S : in out Serf) is separate;
   procedure Fish (S : in out Serf) is separate;
   procedure Move_Rack_Log (S : in out Serf) is separate;
   procedure Move_Pile_Load (S : in out Serf) is separate;
   Untied : constant := 0.48;
   procedure Spread_Straw (S : in out Serf) is separate;
   procedure Smooth_Pallet (S : in out Serf) is separate;

   --  Remember the last reaching pose relative to the unloaded body.
   --  The worker can be crouched or leaning out over a high course.
   procedure Let_Go (S : in out Serf; Before : Vec3) is
      P : Pose renames S.P;
   begin
      S.After_Load := (1.0, (if S.At_Pile then 0.54 else 0.36), P.Pelvis - Before,
                       P.Lean, P.Tilt, P.Bend, P.Twist, P.Look_Yaw, P.Look_Pitch,
                       [for Sd in Side => P.Hand (Sd) - P.Pelvis], P.Elbows, S.Bedding >= 0.0);
   end Let_Go;

   --  The goods already belong to the stack. Rise through the
   --  first empty step. Keep the feet on their ordinary course and
   --  let an immediately following job take over both hands.
   procedure Leave_Load (S : in out Serf; Dt : Float) is
      A : Load_Release renames S.After_Load;
      P : Pose renames S.P;
      F : Frames;
      W : Float;
   begin
      A.Left := Float'Max (0.0, A.Left - Dt / A.Span);
      if A.Left = 0.0 then
         return;
      end if;
      W := Smooth (A.Left);
      Solve (S.R, P, F);
      P.Pelvis := P.Pelvis + A.Shift * W;
      P.Tilt := P.Tilt + (A.Tilt - P.Tilt) * W;
      P.Look_Yaw := P.Look_Yaw + (A.Yaw - P.Look_Yaw) * W;
      P.Look_Pitch := P.Look_Pitch + (A.Pitch - P.Look_Pitch) * W;
      P.Lean := P.Lean + (A.Lean - P.Lean) * W;
      P.Bend := P.Bend + (A.Bend - P.Bend) * W;
      P.Twist := P.Twist + (A.Twist - P.Twist) * W;
      P.At_Palm := True;
      for Sd in Side loop
         declare
            Free : constant Vec3 := Palm_Of (F, Sd);
         begin
            P.Reach (Sd) := True;
            P.Hand (Sd) := Free + (P.Pelvis + A.Arms (Sd) - Free) * W;
            P.Elbows (Sd) := P.Elbows (Sd) + W * (A.Elbows (Sd) - P.Elbows (Sd));
         end;
      end loop;
   end Leave_Load;

   Take_Bar : constant := 0.10;  --  first tenth of fitting, hand over from lowering
   procedure Assemble_Parcel (S : in out Serf) is separate;

   function Turning_From_Load (S : Serf) return Boolean is
     (S.After_Load.Left > 0.0 and then (1.0 - S.After_Load.Left) * S.After_Load.Span < 0.36);

   procedure Animate (S : in out Serf; Dt : Float; Eye : Vec3) is
      R : Rig renames S.R;
      At_Frame_On_Load : constant Boolean := S.Clock = 0.0
        and then (S.At_Shafts or else S.At_Rail or else S.Hive.Action /= No_Hive_Work or else S.Talk_Phase >= 0.0
                  or else S.Rod.Action /= No_Fishing
                  or else S.Building.Braced > 0 or else S.Building.Kind in CW.Ladder_Work or else S.Stage_Held >= 0.0);
      function Aim_Pitch (From : Vec3) return Float is
        (Clamp (Arctan (S.Ground + 0.93 * R.Height - S.Spot.Z,
                        Float'Max (0.5, Len (Flat (S.Spot - From)))), -0.3, 0.45));

      Seated_On_Load : constant Boolean := S.Clock = 0.0 and then S.Dining and then S.Motion = Sit_Eat;
      --  (Kept_On_Ground: where it is led to, and whether there is ground there at the colony's height for it: only
      --  then is it kept from going down.  One the colony has over nothing at all goes down to its own ground, as
      --  before)
      Led   : constant Vec3 := (if Kept (S) then Borne (S.Target) else S.Target);
      Led_Z : constant Integer := Integer (Float'Floor ((Led.Z + 0.01) * 4.0));
      Held  : constant Boolean :=
        Kept (S) and then abs (Led.Z - Float (Led_Z) * 0.25) <= 0.01
        and then (for some D in 1 .. 3 =>
                    Solid_At (Integer (Float'Floor (Led.X * 4.0)), Integer (Float'Floor (Led.Y * 4.0)), Led_Z - D));
      --  (the ground at a place of its own, its own column's, but not down a hole the colony has not stepped it
      --  into: more than a step down, to ground more than a step under where the colony has it)
      function Footing (X, Y : Float) return Float is
         G : constant Float := Ground_At (X, Y, S.Ground);
      begin
         return (if Held and then G < S.Ground - 0.51 and then S.Target.Z > G + 0.51 then S.Ground else G);
      end Footing;

      --  Swing predicts past the current turn. A raised verge ahead of
      --  the toe is a step only once the route itself goes up. Shorten
      --  the stride to the last clear place instead of lifting a knee
      --  for a wall the worker is about to turn away from.
      function Plant (Base, Aim : Vec3) return Vec3 is
         Level : constant Float := Float'Max (S.Ground, Led.Z) + 0.01;
         Z : constant Float := Footing (Aim.X, Aim.Y);
         Here : Vec3 := (Base.X, Base.Y, S.Ground);
         There : Vec3 := Aim;
      begin
         if not Held or else Z <= Level then
            return (Aim.X, Aim.Y, Z + R.Ankle);
         end if;
         for Pass in 1 .. 5 loop
            declare
               Mid : Vec3 := (Here + There) * 0.5;
            begin
               Mid.Z := Footing (Mid.X, Mid.Y);
               if Mid.Z <= Level then
                  Here := Mid;
               else
                  There := Mid;
               end if;
            end;
         end loop;
         Here.Z := Here.Z + R.Ankle;
         return Here;
      end Plant;
   begin
      if S.Rod.Action /= No_Fishing then
         if Can_Fish (S) then
            --  No fading shot, blade or previous load in a hand
            --  already holding the pole or its catch.
            S.Work := Stand;
            S.Tool_Hold := 0.0;
            S.Shovel_Hold := 0.0;
            S1.Snap (S.Work_W, 0.0);
            S1.Snap (S.Tool_W, 0.0);
            S1.Snap (S.Shovel_W, 0.0);
            S1.Snap (S.Log_W, 0.0);
            S1.Snap (S.Bowl_W, 0.0);
            S1.Snap (S.Lead_W, 0.0);
            S1.Snap (S.Lie_W, 0.0);
            S1.Snap (S.Side_W, 0.0);
         else
            S.Rod.Action := No_Fishing;
         end if;
      end if;
      --  Someone first seen carrying a load has already picked it up.
      --  Later pickups still ease into the pose.
      if S.Clock = 0.0 and then S.Lead then
         S1.Snap (S.Lead_W, 1.0);
      end if;
      if S.Clock = 0.0 and then S.Bowl then
         S1.Snap (S.Bowl_W, 1.0);
      end if;
      if S.Clock = 0.0 and then S.Driven and then S.Motion in Lie | Sleep then
         --  Both were already down when the view opened. Only a sleeper rolls over.
         S3.Snap (S.Root, Flat (S.Target));
         S1.Snap (S.Heading, Heading_Of (S.Spot - S.Target, S.Facing));
         S1.Snap (S.Lie_W, 1.0);
         S1.Snap (S.Side_W, (if S.Motion = Sleep then 1.0 else 0.0));
      elsif S.Clock = 0.0 and then S.Sip >= 0.0 then
         S3.Snap (S.Root, Flat (S.Target));
         S1.Snap (S.Heading, Heading_Of (S.Spot - S.Target, S.Facing));
         S1.Snap (S.Work_W, 1.0);
         S1.Snap (S.Lean, 0.24 - 0.22 * Cup_Lift (S));
         S.P.Look_Pitch := 0.42 - 0.52 * Cup_Lift (S);
      elsif Seated_On_Load then
         --  The simulation walks to the clear aisle beside the stool.
         --  A diner first seen here has already moved onto the seat.
         S3.Snap (S.Root, Flat (S.Target));
         S1.Snap (S.Heading, Heading_Of (S.Spot - S.Target, S.Facing));
         S1.Snap (S.Hip_Z, S.Ground + Seat_Hip);
         S1.Snap (S.Work_W, 1.0);
         S1.Snap (S.Lean, 0.10);
         S3.Snap (S.Gaze, (0.0, 0.22, 0.0));
         S.P.Look_Pitch := 0.22;
      elsif S.Clock = 0.0 and then At_Spade (S) and then S.Dressing /= Carry_Muck then
         S3.Snap (S.Root, Flat (S.Target));
         S1.Snap (S.Heading, Heading_Of (S.Spot - S.Target, S.Facing));
         S1.Snap (S.Work_W, 1.0);
      elsif S.Clock = 0.0 and then Drawing_Bow (S) then
         --  The draw is already under way when a save opens. A paused
         --  frame has no elapsed time to bring the bow off the back.
         --  The nock uses the head frame before this tick's gaze update.
         S.Work := Aim;
         S.P.Look_Yaw := -Work_Twist (S);
         S.P.Look_Pitch := Aim_Pitch (S.Target);
         S3.Snap (S.Gaze, (S.P.Look_Yaw, S.P.Look_Pitch, 0.0));
         S3.Snap (S.Root, Flat (S.Target));
         S1.Snap (S.Heading, Heading_Of (S.Spot - S.Target, S.Facing));
         S1.Snap (S.Work_W, 1.0);
         S1.Snap (S.Tool_W, 1.0);
      elsif S.Clock = 0.0 and then S.Cutting.Kind /= CW.No_Cut then
         S3.Snap (S.Root, Flat (S.Target));
         S1.Snap (S.Heading, Heading_Of (S.Spot - S.Target, S.Facing));
         S1.Snap (S.Work_W, 1.0);
         S1.Snap (S.Tool_W, 1.0);
      elsif S.Clock = 0.0 and then (S.At_Rail or else S.Hive.Action not in No_Hive_Work | Carry_Skep
                                    or else S.Rod.Action not in No_Fishing | Carry_Rod
                                    or else S.Talk_Phase >= 0.0) then
         S3.Snap (S.Root, Flat (S.Target));
         S1.Snap (S.Heading, Heading_Of (S.Spot - S.Target, S.Facing));
      elsif S.Clock = 0.0 and then Deer_Back (S) then
         --  The animal is already on the shoulders when a save opens.
         S1.Snap (S.Log_W, 1.0);
         S1.Snap (S.Lean, Across_Lean);
      elsif S.Clock = 0.0 and then Braced (S) then
         S1.Snap (S.Log_W, 1.0);
      elsif S.Clock = 0.0 and then S.Tools.Work.Kind /= EQ.Free then
         S1.Snap (S.Heading, Heading_Of
           ((if S.Tools.Work.Kind = EQ.Set_Stones then S.Tools.Work.Target else S.Spot) - S.Target, S.Facing));
         if S.Tools.Work.Kind not in EQ.Carry_Food | EQ.Carry_Tool | EQ.Carry_Stones | EQ.Carry_Crock | EQ.Carry_Pouch then
            S1.Snap (S.Work_W, 1.0);
         end if;
      elsif S.Clock = 0.0 and then (S.Building.Kind /= CW.No_Work or else S.Rung_Up > 0.0) then
         S1.Snap (S.Heading, Heading_Of (S.Spot - S.Target, S.Facing));
         if S.Building.Kind not in CW.No_Work | CW.Take_From_Rests then
            S1.Snap (S.Work_W, 1.0);
         end if;
         S.Up := S.Up_Want;
      end if;
      S.Clock := S.Clock + Dt;
      if S.On_Ladder >= 0.0 then
         S.Up := S.Up_Want;
      else
         S.Up := S.Up + (S.Up_Want - S.Up) * Float'Min (1.0, 4.0 * Dt);
      end if;
      --  (into a building drawn turned, or out of it: turned with it in a moment, no jump)
      if S.Turn_A /= S.Turn_Want then
         if Turn_Paced then
            --  (at a walk: by how far it is from the point it is turned about, and how fast it goes)
            declare
               At_R : constant Vec3 := S3.Value (S.Root);
               R_M  : constant Float :=
                 Float'Max (0.5, Sqrt ((At_R.X - S.Turn_P.X) ** 2 + (At_R.Y - S.Turn_P.Y) ** 2));
               Most : constant Float := Float'Max (Turn_Slide, Turn_Crab * Len (Flat (S3.Rate (S.Root)))) * Dt / R_M;
            begin
               S.Turn_A := S.Turn_A + Clamp (S.Turn_Want - S.Turn_A, -Most, Most);
            end;
         else
            S.Turn_A := S.Turn_A + (S.Turn_Want - S.Turn_A) * Float'Min (1.0, 6.0 * Dt);
         end if;
         if abs (S.Turn_A - S.Turn_Want) < 2.0E-3 then
            S.Turn_A := S.Turn_Want;
         end if;
         S.Turn_C := (if S.Turn_A = 0.0 then 1.0 else Cos (S.Turn_A));
         S.Turn_S := (if S.Turn_A = 0.0 then 0.0 else Sin (S.Turn_A));
      end if;

      --  1. where it is meant to be: walkers go back and forth along routes
      S.Prev_Target := S.Target;
      if S.Walker then
         Walk (S, Dt);
      end if;

      --  2. the body follows it
      S3.Update (S.Root, Dt, Flat (if Kept (S) then Led else S.Target));     --  (a walker's is set just above)
      declare
         --  A shaft is rigid. Keep the puller's stance with the axle,
         --  using the filtered velocity only to time the next footfall.
         Root : constant Vec3 := (if S.At_Shafts then Flat (S.Target) else S3.Value (S.Root));
         V    : constant Vec3 := Flat (S3.Rate (S.Root));
         Spd  : constant Float := Len (V);
         Walking : constant Boolean := Spd > 0.12;
         Bite : constant Float := Smooth (0.5 + 0.5 * Sin (2.0 * Pi * 0.45 * S.Clock));
         Working : constant Boolean := S.Driven and then S.Motion in Pick | Put_Down | Chop | Aim | Eat | Stir | Sit_Eat | Dig;
         --  A handler remains in the horse-leading job through a
         --  transfer. Turn to the pot even while the last step settles.
         --  A stockhand can approach the pile along its side. Turn
         --  the shoulders to the pile before lowering the loaded tray.
         --  The same with whole fish, but only while standing: they are
         --  still coming up on the first steps away from it.
         Set_Tray : constant Boolean := S.Tools.Work.Kind = EQ.Set_Stones;
         Transfer : constant Boolean :=
           S.Sip >= 0.0 or else Set_Tray or else S.At_Rail or else S.Hive.Action not in No_Hive_Work | Carry_Skep
           or else (Spd <= 0.25 and then Reaching_For_Fish (S))
           or else S.Rod.Action not in No_Fishing | Carry_Rod
           or else S.Tools.Work.Kind in EQ.Fill_Crock | EQ.Stow_Crock .. EQ.Set_Crock;
         Want_H : constant Float :=
           (if Set_Tray then Heading_Of (S.Tools.Work.Target - S.Target, S1.Value (S.Heading))
            elsif Transfer then Heading_Of (S.Spot - S.Target, S1.Value (S.Heading))
            elsif Spd > 0.25 then Arctan (V.Y, V.X)
            elsif S.Talk_Phase >= 0.0 or else (Working and then S.Motion /= Eat)
              or else (S.Driven and then S.Motion in Lie | Sleep)
            then Heading_Of (S.Spot - Root, S1.Value (S.Heading))   --  face the work (lying: feet to it)
            elsif S.Walker or else S.Driven then S1.Value (S.Heading) else S.Facing);
         Sitting : constant Boolean := S.Driven and then S.Motion = Sit_Eat and then Spd < 0.35;
         W : Float;                         --  how far into the work pose
         H, Step_T : Float;
         Fw, Rt : Vec3;
         Desired : Points;
         Rise : Float := 0.0;               --  sin pi T of the foot in the air
         Stance : Side := Left;
         Swinging : Boolean := False;
      begin
         S.Ground := Footing (Root.X, Root.Y);
         S1.Update (S.Work_W, Dt, (if Working and then Spd < 0.35 then 1.0 else 0.0));
         S1.Update (S.Lie_W, Dt, (if S.Driven and then S.Motion in Lie | Sleep and then Spd < 0.35 then 1.0 else 0.0));
         S1.Update (S.Side_W, Dt, (if S.Driven and then S.Motion = Sleep and then Spd < 0.35 then 1.0 else 0.0));
         W := Clamp (S1.Value (S.Work_W), 0.0, 1.0);
         if Working then
            S.Work := S.Motion;   --  the work pose fades out of this one, not toward the next motion's
         end if;
         --  its tool: in the hand while it works with it, and a little after
         declare
            Out_Now : constant Boolean := S.Driven
              and then ((S.Motion = Chop and then (if S.Tools.Issued then S.Tools.Gear (EQ.Axe) else S.O.Job = Forester))
                        or else (S.O.Job = Hunter and then S.Motion in Sneak | Aim));
         begin
            if Out_Now then
               S.Tool_Hold := (if S.Motion = Chop then Axe_Hold_S else Bow_Hold_S);
            else
               S.Tool_Hold := Float'Max (0.0, S.Tool_Hold - Dt);
            end if;
            S1.Update (S.Tool_W, Dt, (if Out_Now or else S.Tool_Hold > 0.0 then 1.0 else 0.0));
         end;
         --  the shovel: in the hands while it digs, and a moment after
         if Dig_Held and then Head_Kept then
            S.Shovel_Hold := (if At_Spade (S) then Shovel_Hold_S else 0.0);
            S1.Snap (S.Shovel_W, (if At_Spade (S) then 1.0 else 0.0));
         elsif S.Stage.Rungs > 0 or else S.Building.Kind /= CW.No_Work or else S.Tools.Work.Kind /= EQ.Free then
            S.Shovel_Hold := 0.0;
            S1.Snap (S.Shovel_W, 0.0);
            S.Tool_Hold := 0.0;
            S1.Snap (S.Tool_W, 0.0);
         elsif S.Driven and then S.Motion = Dig then
            S.Shovel_Hold := Shovel_Hold_S;
         else
            S.Shovel_Hold := Float'Max (0.0, S.Shovel_Hold - Dt);
         end if;
         S1.Update (S.Shovel_W, Dt, (if S.Shovel_Hold > 0.0 then 1.0 else 0.0));
         --  A second tuft can be behind the reaper. Turn to face it
         --  while gathering the stems, before drawing the blade.
         if S.Stage_Held >= 0.0 then
            S1.Snap (S.Heading, Heading_Of (S.Stage.Forward, S.Facing));
         elsif S.At_Shafts then
            S1.Snap (S.Heading, S.Cart_Turn + (if S.Swing_Cart then Pi else 0.0));
         elsif S.Building.Kind = CW.Take_From_Rests then
            S1.Snap (S.Heading, Heading_Of (S.Spot - S.Target, S.Facing)
                     + Castle.Wrights.Turn_From_Rests (S.Building, S.G.Hand));
         else
            S1.Update (S.Heading, (if Transfer or else S.Tools.Work.Kind = EQ.Reap_Straw then 2.6 * Dt else Dt),
                       Unwrap (Want_H, S1.Value (S.Heading)));
         end if;
         H := S1.Value (S.Heading);
         Fw := (Cos (H), Sin (H), 0.0);
         Rt := (Sin (H), -Cos (H), 0.0);
         --  steps quicken with speed: the speed the body is meant to have,
         --  so the first step out is already a walking step
         Step_T := Clamp (0.52 - 0.1 * Float'Max (Spd, Len (Flat (S.Target - S.Prev_Target)) / Dt), 0.3, 0.52)
           / S.Lively ** 0.3;
         --  Pivot in short steps as the body rises. A full stride
         --  backwards leaves the inside foot beyond the leg's reach.
         if Held and then Walking then
            Step_T := Float'Min (Step_T, 0.76 * (R.Thigh + R.Shin) / Spd);
         end if;
         if Turning_From_Load (S) and then S.Tools.Work.Kind = EQ.Free then
            Step_T := Float'Min (Step_T, 0.22);
         end if;

         --  3. the feet: where each wants to be, half a step ahead of the hip.
         --  A foot lands that far ahead and lifts as far behind, so the feet
         --  stay within V Step_T / 2 of the hip: a quarter metre at a walk,
         --  which the short legs reach with a 5 cm dip of the pelvis.
         for Sd in Side loop
            declare
               --  sitting, the feet go out in front of the seat
               D : constant Vec3 :=
                 (if Sitting and then W > 0.3 then Root + Fw * 0.42 + Rt * (Out_Of (Sd) * (R.Hip_Half + 0.05))
                  else Root + Rt * (Out_Of (Sd) * R.Hip_Half) + V * (0.42 * Step_T));
            begin
               Desired (Sd) := Plant (Root, D);
               --  A saved stroke starts with the boots already planted
               --  facing the timber. Do not take a turning step on load.
               if Seated_On_Load or else At_Frame_On_Load then
                  S.Feet (Sd).Pos := Desired (Sd);
                  S.Feet (Sd).Base := Desired (Sd).Z;
                  S.Feet (Sd).Head := H;
               end if;
            end;
         end loop;
         for Sd in Side loop
            if S.Feet (Sd).T < 1.0 then
               declare
                  F    : Foot_State renames S.Feet (Sd);
                  Land : Vec3 := Desired (Sd) + V * ((1.0 - F.T) * F.Dur);
                  Planted : constant Vec3 := S.Feet (Other (Sd)).Pos;
                  Lag : constant Float := Len (Flat (Desired (Other (Sd)) - Planted));
                  Across : constant Vec3 := Flat (Land - Planted);
                  --  The other boot stays down. Bound the prediction by
                  --  the leg length, allowing a long catch-up step only
                  --  when the body has already travelled farther.
                  Limit : constant Float := Float'Max (R.Thigh + R.Shin, Len (Flat (Root - Planted)));
               begin
                  if Held and then Dot (Across, Across) > Limit ** 2 then
                     Land := Planted + Across * (Limit / Len (Across));
                  end if;
                  --  Plant the turning step promptly at the cart. A
                  --  trailing boot otherwise pulls the hips down as
                  --  both shoulders turn across the last stride.
                  Swing (F, Dt * ((if Transfer or else (Turning_From_Load (S) and then F.Dur > 0.30) then 1.6 else 1.0)
                                   + 4.0 * Float'Max (0.0, Lag - 0.6)),
                         Plant (Root, Land), H);
               end;
               if S.Feet (Sd).T >= 1.0 then
                  S.Feet (Sd).Pos := S.Feet (Sd).To;
                  S.Feet (Sd).Base := S.Feet (Sd).To.Z;
                  S.Last := Sd;
               else
                  Swinging := True;
                  Rise := Sin (Pi * S.Feet (Sd).T);
                  Stance := Other (Sd);
               end if;
            end if;
         end loop;
         if not Swinging then
            --  the next step: the other foot, unless only this one is out of place
            declare
               Th   : constant Float := (if Walking then 0.06 else 0.09);
               Next : constant Side := Other (S.Last);
               Err  : array (Side) of Float;
               Go   : Side;
               Any  : Boolean := False;
            begin
               for Sd in Side loop
                  Err (Sd) := Len (Flat (Desired (Sd) - S.Feet (Sd).Pos))
                    + 2.0 * abs (Desired (Sd).Z - S.Feet (Sd).Pos.Z);
               end loop;
               if Err (Next) > Th then
                  Go := Next;
                  Any := True;
               elsif Err (S.Last) > Th then
                  Go := S.Last;
                  Any := True;
               end if;
               if Any then
                  declare
                     F : Foot_State renames S.Feet (Go);
                  begin
                     F.From := F.Pos;
                     F.From_Head := F.Head;
                     F.To := Desired (Go);
                     F.To_Head := H;
                     F.T := 0.0;
                     F.Dur := (if Walking then Step_T else 0.35);
                     F.Base := F.Pos.Z;
                  end;
               end if;
            end;
         end if;

         --  4. the pelvis rides on the feet: lowest with both down, highest
         --  as the free foot passes, over the standing foot, and never so
         --  high a leg can't reach the ground
         declare
            Hip_Want : Float :=
              (S.Feet (Left).Base + S.Feet (Right).Base) / 2.0 - R.Ankle + R.Hip
              - (if Walking then 0.025 - 0.02 * Rise else 0.004 * (1.0 + Sin (2.0 * Pi * 0.22 * S.Clock)));
            Reach_Z : Float := Float'Last;
            Sway_Want : Float;
         begin
            for Sd in Side loop
               declare
                  Hip_At : constant Vec3 := Root + Rt * (Out_Of (Sd) * R.Hip_Half);
                  Hd : constant Float := Len (Flat (S.Feet (Sd).Pos - Hip_At));
                  L  : constant Float := R.Thigh + R.Shin - 0.01;
               begin
                  Reach_Z := Float'Min (Reach_Z, S.Feet (Sd).Pos.Z + Sqrt (Float'Max (0.0, L * L - Hd * Hd)));
               end;
            end loop;
            Hip_Want := Float'Min (Hip_Want, Reach_Z)
              - W * (if S.Sip >= 0.0 then Float'Max (0.0, 0.14 * (R.Height - 1.12)) * (1.0 - Cup_Lift (S))
                     elsif Waist_High (S.Tools.Work.Kind) then 0.08
                     elsif S.Building.Kind in CW.Hollow_Bowl | CW.Seat_Staves | CW.Fit_Handle then 0.015
                     elsif S.Building.Kind /= CW.No_Work then
                       Clamp (0.24 - (S.Spot.Z - S.Ground - S.Up) * 0.14, 0.015, 0.24)
                     else (case S.Work is when Put_Down => 0.3, when Chop => 0.06, when Aim => 0.03, when Eat => 0.02,
                                    when Stir => 0.05, when Sit_Eat => 0.0,
                                    when Dig => (if Dig_Held then Dig_Now (S.Clock).Crouch else 0.10), when others => 0.16))
              - (if S.Motion = Sneak then 0.12 else 0.0);   --  crouching to the work, or creeping
            if S.Work = Sit_Eat then                       --  down onto the seat
               Hip_Want := Hip_Want + W * (S.Ground + Seat_Hip - Hip_Want);
               Reach_Z := Float'Max (Reach_Z, S.Ground + Seat_Hip);
            end if;
            S1.Update (S.Hip_Z, Dt, Hip_Want);
            if Walking or else Swinging then
               Sway_Want := (if Swinging then Out_Of (Stance) * 0.03 * Rise else 0.0);
            else
               if S.Clock > S.Next_Shift then        --  standing: shift the weight now and then
                  S.Shift := (if S.Shift > 0.0 then -1.0 else 1.0) * (0.5 + 0.5 * Hash01 (S, 5, Integer (S.Clock)));
                  S.Next_Shift := S.Clock + 2.5 + 4.0 * Hash01 (S, 6, Integer (S.Clock));
               end if;
               Sway_Want := 0.022 * S.Shift;
            end if;
            S1.Update (S.Sway, Dt, Sway_Want);
            --  lean into the walk, more going uphill, back a little going down
            declare
               Ahead : constant Vec3 := Root + Fw * 0.6;
               Slope : constant Float :=
                 (if Walking then Clamp ((Footing (Ahead.X, Ahead.Y) - S.Ground) / 0.6, -1.0, 1.0)
                  else 0.0);
            begin
               S1.Update (S.Lean, Dt, (if Walking then 0.03 + 0.05 * Spd + 0.18 * Slope else 0.0)
                                      + (if S.G.Age > 60.0 then 0.08 else 0.0)
                                      + W * (if S.Tools.Work.Kind in EQ.Give_Tool | EQ.Receive_Tool then 0.05
                                             elsif S.Sip >= 0.0 then 0.24 - 0.22 * Cup_Lift (S)
                                             elsif S.Dining then 0.16 - 0.12 * Bite
                                             elsif Waist_High (S.Tools.Work.Kind) then 0.25
                                             elsif S.Building.Kind in CW.Hollow_Bowl | CW.Seat_Staves | CW.Fit_Handle then 0.08
                                             elsif S.Building.Kind /= CW.No_Work then
                                               Clamp (0.34 - (S.Spot.Z - S.Ground - S.Up) * 0.20, 0.0, 0.34)
                                             else (case S.Work is when Put_Down => 0.5, when Chop => 0.1,
                                                              when Dig => (if Dig_Held then Dig_Now (S.Clock).Lean else 0.2),
                                                              when Aim => 0.02, when Eat => 0.06, when Stir => 0.18,
                                                              when Sit_Eat => 0.12, when others => 0.3))
                                      + (if S.Motion = Sneak then 0.28 else 0.0)
                                      + (if Deer_Back (S) then Across_Lean * Clamp (S1.Value (S.Log_W), 0.0, 1.0) * (1.0 - W)
                                         else 0.0));
            end;
            S.P.Pelvis := (Root.X, Root.Y, Float'Min (S1.Value (S.Hip_Z), Reach_Z))
              + Rt * S1.Value (S.Sway);
            S.P.Tilt := -1.4 * S1.Value (S.Sway);
         end;

         S.P.Heading := H;
         S.P.Lean := S1.Value (S.Lean);
         S.P.Bend := 0.012 * Sin (2.0 * Pi * 0.22 * S.Clock) + (if S.G.Age > 60.0 then 0.12 else 0.0)
           + 0.2 * W * (if S.Tools.Work.Kind in EQ.Give_Tool | EQ.Receive_Tool then 0.0
                        elsif S.Sip >= 0.0 then 0.62 - 0.54 * Cup_Lift (S)
                        elsif S.Dining then 0.5 - 0.40 * Bite
                        elsif S.Building.Kind /= CW.No_Work then 0.45
                        elsif Head_Kept and then S.Work in Chop | Aim then Upright else 1.0);

         --  5. the arms swing against the legs and lag behind them
         declare
            Stride : constant Float := Float'Max (0.3, Spd * Step_T);
            Gain   : constant Float := (if Has_Pail (S) then 0.1 else 0.35) * Float'Min (1.0, Spd / 1.2);
            --  standing at rest, on the reference body: the elbows out from the sides and the arms bent a
            --  little more (Rest_Arms), gone as it walks or works
            Rest_W : constant Float :=
              (if Rest_Arms and then Castle.Bodies.Reference_Body
               then (1.0 - Float'Min (1.0, Spd / 0.6)) * (1.0 - W) else 0.0);
         begin
            for Sd in Side loop
               declare
                  Ahead : constant Float := Dot (S.Feet (Other (Sd)).Pos - S.Feet (Sd).Pos, Fw) / Stride;
               begin
                  S1.Update (S.Arms (Sd), Dt, Gain * Clamp (Ahead, -1.0, 1.0));
                  S.P.Swing (Sd) := S1.Value (S.Arms (Sd));
                  S.P.Elbow (Sd) := 0.18 + (if Walking then 0.12 else 0.0)
                    + 0.35 * Float'Max (0.0, S.P.Swing (Sd)) + Rest_Elbow * Rest_W;
                  S.P.Spread (Sd) := 0.05 + 0.03 * Float'Max (0.0, S.G.Build) + (if Has_Pail (S) then 0.14 else 0.0)
                    + Rest_Spread * Rest_W;
                  S.P.Fore_In (Sd) := Rest_Fore_In * Rest_W;
               end;
            end loop;
            S.P.Twist := -0.25 * (S1.Value (S.Arms (Left)) - S1.Value (S.Arms (Right))) * 0.5;
            --  Turn, then lift one relaxed forearm. Keep the gesture
            --  small at close quarters and let it settle if interrupted.
            if S.Talk_Phase >= 0.0 and then S.Speaking and then not Walking then
               S.Gesture := Smooth (Float'Max (0.0, 1.0 - abs (S.Talk_Phase - 0.50) / 0.28))
                 * Clamp ((Len (Flat (S.Spot - Root)) - 0.45) / 0.45, 0.0, 1.0);
            else
               S.Gesture := Float'Max (0.0, S.Gesture - 4.0 * Dt);
            end if;
            if S.Gesture > 0.0 then
               S.P.Swing (S.G.Hand) := S.P.Swing (S.G.Hand) + 0.37 * S.Gesture;
               S.P.Elbow (S.G.Hand) := S.P.Elbow (S.G.Hand) + 0.96 * S.Gesture;
            end if;
            if Head_Kept or else S.Work = Dig then
               S.P.Twist := S.P.Twist + W * Work_Twist (S);    --  (aiming, chopping, digging: the chest turned with it)
            end if;
            --  at work the hands go to the spot: picking, into the bush in turn,
            --  each on a small circle; putting down, both to just over it;
            --  chopping, both on the haft, wound up over the dominant shoulder
            --  and swung down into the trunk.  Weighed from where they hang by
            --  W, so they reach out and back.  A log on the shoulder is held
            --  there by the off hand while the work leaves it free.
            S1.Update (S.Log_W, Dt, (if S.Log then 1.0 else 0.0));
            S1.Update (S.Bowl_W, Dt, (if S.Bowl then 1.0 else 0.0));
            S1.Update (S.Lead_W, Dt, (if S.Lead then 1.0 else 0.0));
            declare
               LW   : constant Float := Lift (S);
               BW   : constant Float := Clamp (S1.Value (S.Bowl_W), 0.0, 1.0) * (1.0 - W);   --  (the bowl, not eating)
               LdW  : constant Float := Clamp (S1.Value (S.Lead_W), 0.0, 1.0) * (1.0 - W);   --  (a lead, not working)
               Dom  : constant Side := S.G.Hand;
               Off  : constant Side := Other (Dom);
               Up   : constant Vec3 := (0.0, 0.0, 1.0);
               --  the chop: a wind-up, a quick swing, the bit held in the wood
               Ph   : constant Float := S.Clock / 1.4 - Float'Floor (S.Clock / 1.4);
               Reach_Out : constant Float :=
                 Clamp (Len (Flat (S.Spot - S.P.Pelvis)) - 0.48, 0.22, 0.45);
               Trunk_M : constant Float := R.Joint (Chest).Z + (R.Boxes (2).Lo.Z + R.Boxes (2).Size.Z) * Px;
               --  (the hips to the head's foot: Clear_Of_Head swings in proportion to it)
               Hit  : constant Vec3 := S.P.Pelvis + Fw * Reach_Out + Rt * (Out_Of (Dom) * 0.04)
                 + Up * (if Head_Kept then Hit_Up * Trunk_M else 0.3);
               Wound : constant Vec3 :=
                 (if Head_Kept
                  then S.P.Pelvis + Rt * (Out_Of (Dom) * Wound_Out * R.Height / 1.6) - Fw * (Wound_Back * R.Height / 1.6)
                       + Up * (Wound_Up * Trunk_M)
                  else S.P.Pelvis + Rt * (Out_Of (Dom) * 0.2) - Fw * 0.02 + Up * (0.4 * R.Height));
               Chop_T : constant Float :=
                 (if Ph < 0.55 then 1.0 - Smooth (Ph / 0.55)
                  elsif Ph < 0.68 then ((Ph - 0.55) / 0.13) ** 2
                  else 1.0 - 0.06 * Sin (Pi * (Ph - 0.68) / 0.32));
               Axe_Hand : constant Vec3 := Wound + (Hit - Wound) * Chop_T   --  1: at the trunk
                 + (if Head_Kept then Rt * (Out_Of (Dom) * Swing_Out * Sin (Pi * Clamp (Chop_T, 0.0, 1.0)))
                    else (0.0, 0.0, 0.0));
               Shoulder_Mid : constant Vec3 := S.P.Pelvis + Up * (0.3 * R.Height);
               Up_Haft : constant Vec3 := Axe_Hand - Shoulder_Mid;
               --  eating, the hands before the chest (Hands_Before_Chest): in the chest's own frame,
               --  metres from its joint at the waist (X the body's right, Y forward, Z up the trunk)
               Chest_F   : constant Frame := Chest_Frame (R, S.P);
               Chest_Top : constant Float := (R.Boxes (2).Lo.Z + R.Boxes (2).Size.Z) * Px;   --  the shoulders' height
               Mouth_Z   : constant Float := R.Joint (Head).Z - 0.02 * Chest_Top;      --  the hand at the mouth
               Chest_Fr  : constant Float := 0.5 * R.Boxes (2).Size.Y * Px;    --  the chest's front
               function Before_Chest (X, Y, Z : Float) return Vec3 is
                 (Chest_F.O + Chest_F.X * X + Chest_F.Y * Y + Chest_F.Z * Z);
               --  (Clear_Of_Head) the head as it was last posed, its own box (a serf's third) and the
               --  head at its widest, its hair, ears and hood with it: before the mouth, where the hand
               --  comes up to as it eats; beside the face at the mouth's height, where the string is drawn
               Head_F : constant Frame := (if Head_Kept then Head_Frame (R, S.P) else Chest_F);
               Hb     : Box renames R.Boxes (3);
               Mouth_Px : constant Vec3 :=           --  the face's front at the mouth's row (the jaw narrowed)
                 (Hb.Lo.X + 0.5 * Hb.Size.X,
                  Hb.Lo.Y + 0.5 * Hb.Size.Y * (1.0 + (1.0 - Hb.Taper * (1.0 - Mouth_Up_Px / Hb.Size.Z))),
                  Hb.Lo.Z + Mouth_Up_Px);
               --  digging (Shovels): the shovel's edge and the way up its haft, from the spot at least
               --  Dig_Reach before the feet, on the ground there
               Dig_K    : constant Dig_Key := Dig_Now (S.Clock);
               --  (no further than Dig_Reach_Most: a patch worked from beside it may lie a metre or more
               --  off; and on the ground there no more than Dig_Rise over or under the feet's: a bank)
               Dig_Fwd  : constant Float :=
                 Float'Min (Dig_Reach_Most, Float'Max (Dig_Reach, Dot (Flat (S.Spot - Root), Fw)));
               Dig_Spot : constant Vec3 :=
                 (Root.X + Fw.X * Dig_Fwd, Root.Y + Fw.Y * Dig_Fwd,
                  Clamp (Ground_At (Root.X + Fw.X * Dig_Fwd, Root.Y + Fw.Y * Dig_Fwd, S.Ground),
                         S.Ground - Dig_Rise, S.Ground + Dig_Rise) - S.Up);
               --  (Dig_Held: the edge Dig_Aside toward the dominant side of the spot until it is swung
               --  out, so that the haft lies across the body and each hand holds it on its own side:
               --  with the edge before the body's middle both were on the off side, the arms crossed)
               Dig_Edge : constant Vec3 :=
                 Dig_Spot + Fw * Dig_K.Fwd
                 + Rt * (Out_Of (Dom) * (Dig_K.Side + (if Dig_Held then Dig_Aside * (1.0 - Dig_K.Turn) else 0.0)))
                 + Up * Dig_K.Up;
               --  (the crutch in proportion to the body: a child's below its chin too)
               Dig_Grip : constant Vec3 :=
                 S.P.Pelvis + Fw * (Dig_K.Of_F * R.Height / 1.6) + Rt * (Out_Of (Dom) * Dig_K.Of_S * R.Height / 1.6)
                 + Up * (Dig_K.Of_U * Trunk_M / 0.565);
               Dig_Haft : constant Vec3 := Normalize (Dig_Grip - Dig_Edge);
               Food_At : constant Vec3 :=
                 (if S.Bowl then Before_Chest (0.0, Chest_Fr + 0.14, 0.5 * Chest_Top + 0.09)   --  (into the bowl)
                  else Before_Chest (Out_Of (Dom) * 0.05, Chest_Fr + 0.14, 0.55 * Chest_Top));
               function Before_Mouth return Vec3 is
                 (Place (Head_F, Mouth_Px) + Head_F.Y * Mouth_Clear - Head_F.Z * Mouth_Drop);
               function Cup_Grip (Sd : Side) return Vec3 is
                  Rise : constant Float := Cup_Lift (S);
                  Edge : constant Vec3 := S.Spot - Fw * 0.15 + Up * 0.838;
                  Lips : constant Vec3 := Place (Head_F, Mouth_Px) + Fw * 0.108
                    - Up * (0.060 - 0.047 * Cup_Tip (S));
                  --  Rise over the rim before bringing the cup in.
                  C : constant Vec3 := Edge + (Lips - Edge) * Rise + Up * (0.42 * Rise * (1.0 - Rise));
               begin
                  return C + Rt * (Out_Of (Sd) * 0.087);
               end Cup_Grip;
               --  the bow's shoulder, as the chest is turned, and the arm from it out toward the mark
               Bow_Shoulder : constant Vec3 :=
                 Before_Chest (R.Joint (Upper_Of (Off)).X, R.Joint (Upper_Of (Off)).Y, R.Joint (Upper_Of (Off)).Z);
               function Toward_Mark return Vec3 is
                 (Bow_Shoulder + Normalize (S.Spot - Bow_Shoulder) * (Bow_Reach * (R.Upper_Arm + R.Forearm)));
               function Beside_Face return Vec3 is
                 (Place (Head_F, (Out_Of (Dom) * (Head_Half_Px (R) + 2.5), Hb.Lo.Y + 0.5 * Hb.Size.Y + 1.0, Mouth_Px.Z + 0.5)));
               --  (Axe_Grip) the dominant hand Grip_Apart up the haft from the off one, or as far up it as its
               --  arm reaches: at the end of the stroke, the arms out, a short serf's slides down toward the
               --  end, as a chopper's does
               Dom_Shoulder : constant Vec3 :=
                 Before_Chest (R.Joint (Upper_Of (Dom)).X, R.Joint (Upper_Of (Dom)).Y, R.Joint (Upper_Of (Dom)).Z);
               function Grip_Up return Float is
                  U    : constant Vec3 := Up_Haft * (1.0 / Float'Max (0.05, Len (Up_Haft)));
                  D    : constant Vec3 := Axe_Hand - Dom_Shoulder;
                  Arm  : constant Float := Grip_Reach * (R.Upper_Arm + R.Forearm);
                  B    : constant Float := Dot (U, D);
                  Disc : constant Float := B * B - (Dot (D, D) - Arm * Arm);
               begin
                  return (if Disc < 0.0 then Grip_Least
                          else Float'Max (Grip_Least, Float'Min (Grip_Apart, -B + Sqrt (Disc))));
               end Grip_Up;
               --  (Dig_Held) **The hands on the haft where their arms reach**: the dominant hand's place
               --  on the haft brought toward its shoulder by what it lies out of its arm's reach, the
               --  shovel with it; the other hand at the crutch, or as far up the haft toward it as its
               --  own arm reaches (Dig_Apart_Least at the least).  The shovel is drawn along the haft
               --  as it is meant (S.Dig_Dir), through the dominant hand: not from one hand to the other,
               --  which drew it the other way round whenever the hands, short of their places, changed
               --  theirs along it.
               Dig_Arm  : constant Float := Grip_Reach * (R.Upper_Arm + R.Forearm);
               Dig_Dom0 : constant Vec3 := Dig_Edge + Dig_Haft * Dig_Low;
               Dig_Out  : constant Float := Len (Dig_Dom0 - Dom_Shoulder);
               Dig_Dom  : constant Vec3 :=
                 (if Dig_Held and then Dig_Out > Dig_Arm then Dom_Shoulder + (Dig_Dom0 - Dom_Shoulder) * (Dig_Arm / Dig_Out)
                  else Dig_Dom0);
               Dig_Full : constant Float := Castle.Props.Shovel_Grip_M - Dig_Low;
               function Dig_Apart return Float is
                  D    : constant Vec3 := Dig_Dom - Bow_Shoulder;
                  B    : constant Float := Dot (Dig_Haft, D);
                  Disc : constant Float := B * B - (Dot (D, D) - Dig_Arm * Dig_Arm);
               begin
                  return (if Disc < 0.0 then Dig_Apart_Least
                          else Float'Max (Dig_Apart_Least, Float'Min (Dig_Full, -B + Sqrt (Disc))));
               end Dig_Apart;
            begin
               if S.Work = Dig then
                  S.Dig_Dir := Dig_Haft;
               elsif S.Dining then
                  --  Dip into the stew, lift clear of the rim, then tip
                  --  towards the mouth. The solved palm holds the handle.
                  declare
                     Soup : constant Vec3 := S.Spot + Up * (1.9 * Px);
                     Lips : constant Vec3 := Place (Head_F, Mouth_Px) + Head_F.Y * 0.03;
                  begin
                     S.Spoon_End := Soup + (Lips - Soup) * Bite + Up * (0.22 * Bite * (1.0 - Bite));
                  end;
               end if;
               for Sd in Side loop
                  declare
                     Rest : constant Vec3 := S.P.Pelvis + Rt * (Out_Of (Sd) * (R.Hip_Half + 0.14)) + Fw * 0.03
                                             - (0.0, 0.0, 0.06);
                     Ph2  : constant Float := (if Sd = Left then 0.0 else Pi);
                     A    : constant Float := 2.0 * Pi * 0.8 * S.Clock + Ph2;
                     Goal : constant Vec3 :=
                       (case S.Work is
                           when Pick =>
                              S.Spot - (0.0, 0.0, S.Up) + Rt * (Out_Of (Sd) * 0.09) - Fw * 0.04 + Fw * (0.05 * Sin (A))
                              + (0.0, 0.0, 0.05 * Cos (A)),
                           --  (Axe_Grip, with the low chop: the off hand at the haft's end, where the dominant
                           --  one was, and the dominant hand up the haft at the axe's middle)
                           when Chop =>
                             (if Axe_Grip and then Head_Kept then
                                (if Sd = Off then Axe_Hand
                                 else Axe_Hand + Up_Haft * (Grip_Up / Float'Max (0.05, Len (Up_Haft))))
                              elsif Sd = Dom then Axe_Hand
                              else Axe_Hand + Up_Haft * (0.1 / Float'Max (0.05, Len (Up_Haft)))),
                           --  the shovel: the dominant hand down its haft, the other at its crutch
                           when Dig =>
                             (if Dig_Held then (if Sd = Dom then Dig_Dom else Dig_Dom + Dig_Haft * Dig_Apart)
                              elsif Sd = Dom then Dig_Edge + Dig_Haft * Dig_Low
                              else Dig_Edge + Dig_Haft * Float'Min (Len (Dig_Grip - Dig_Edge), Castle.Props.Shovel_Grip_M)),
                           --  the bow out in front in the off hand, the arm all but straight,
                           --  the string drawn level to the cheek
                           when Aim =>
                             (if Sd = Dom then
                                (if Head_Kept then Beside_Face
                                 else S.P.Pelvis + Up * (0.4 * R.Height) + Fw * 0.03 + Rt * (Out_Of (Dom) * 0.07))
                              elsif Head_Kept then Toward_Mark
                              else S.P.Pelvis + Up * (0.385 * R.Height) + Fw * 0.46 + Rt * (Out_Of (Off) * 0.03)),
                           --  the dominant hand round in the pot, the other at its rim
                           when Stir =>
                             (if Sd = Dom then
                                S.Spot + (0.08 * Cos (2.0 * Pi * 0.5 * S.Clock), 0.08 * Sin (2.0 * Pi * 0.5 * S.Clock),
                                          0.2)
                              else S.Spot + Rt * (Out_Of (Off) * 0.2) - Fw * 0.05 + Up * 0.12),
                           --  food at the chest in the off hand, the other hand to the mouth and back
                           when Eat | Sit_Eat =>
                             (if S.Sip >= 0.0 then Cup_Grip (Sd)
                              elsif S.Dining and then Sd = Dom then
                                S.Spoon_End + Rt * (Out_Of (Dom) * 0.14)
                                  + Fw * (0.20 * Bite - 0.13) + Up * (0.10 - 0.12 * Bite)
                              elsif S.Dining then
                                S.Spot + Rt * (Out_Of (Off) * 0.16) - Fw * 0.12 + Up * 0.07
                              elsif Hands_Before_Chest then
                                (if Sd = Dom and then Head_Kept then
                                   --  from the food (in the bowl, when there is one) up to before the mouth, as
                                   --  the head is tipped, and back
                                   Food_At + (Before_Mouth - Food_At) * Bite
                                 elsif Sd = Dom then
                                   --  from the food, held at the chest, up to the mouth and back
                                   Before_Chest (Out_Of (Dom) * (0.06 - 0.03 * Bite),
                                                 Chest_Fr + 0.14 - 0.02 * Bite,
                                                 0.55 * Chest_Top + Bite * (Mouth_Z - 0.55 * Chest_Top))
                                 else Before_Chest (Out_Of (Off) * 0.05, Chest_Fr + 0.13, 0.5 * Chest_Top))
                              elsif Sd = Dom then
                                S.P.Pelvis + Up * (0.27 * R.Height) + Fw * 0.2
                                + (Up * (0.13 * R.Height) - Fw * 0.08)
                                  * Smooth (0.5 + 0.5 * Sin (2.0 * Pi * 0.45 * S.Clock))
                                + Rt * (Out_Of (Dom) * 0.03)
                              else S.P.Pelvis + Up * (0.26 * R.Height) + Fw * 0.2 + Rt * (Out_Of (Off) * 0.04)),
                           when others => S.Spot - (0.0, 0.0, S.Up) + Rt * (Out_Of (Sd) * 0.1) + (0.0, 0.0, 0.12));
                     Steady : constant Vec3 :=
                       S.P.Pelvis + Rt * (Out_Of (Off) * (R.Hip_Half + 0.06)) + Fw * 0.12
                       + Up * (0.36 * R.Height);
                  begin
                     S.P.Elbows (Sd) :=
                       (if Hands_Before_Chest and then S.Work in Eat | Sit_Eat then W
                        elsif Head_Kept and then S.Work = Chop and then Sd = Off then W   --  (across the chest)
                        else 0.0);
                     --  (the string drawn: its elbow out to the side and back, at the shoulder's height,
                     --  wherever the chest is turned)
                     S.P.Pole_At (Sd) :=
                       (if Head_Kept and then S.Work = Aim and then Sd = Dom and then W > 0.02
                        then Head_F.X * Out_Of (Dom) - Head_F.Y * 0.5 else (0.0, 0.0, 0.0));
                     if Sd = Off and then Braced (S) then
                        --  Lift from the work spot to the shoulder in one
                        --  reach. The hand extends two pixels past its wrist.
                        declare
                           Brace : constant Vec3 := Shoulder_Base (S, Chest_F, S.Grip_Half)
                             + Fw * Float'Min (0.20, 0.38 * (R.Upper_Arm + R.Forearm)) - Up * (2.0 * Px);
                        begin
                           S.P.Reach (Sd) := True;
                           S.P.Elbows (Sd) := LW;
                           S.P.Hand (Sd) := Rest + (Goal - Rest) * W + (Brace - Rest) * LW
                             + Rt * (Out_Of (Off) * S.Grip_Half * 4.0 * LW * (1.0 - LW));
                        end;
                     elsif S.Dining and then Sd = Off then
                        --  Keep the hand beneath the bowl while lowering
                        --  it to the table and lifting it again to leave.
                        declare
                           Carry : constant Vec3 := Before_Chest (Out_Of (Off) * 0.05, Chest_Fr + 0.13, 0.5 * Chest_Top);
                        begin
                           S.P.Reach (Sd) := True;
                           S.P.Hand (Sd) := Carry + (Goal - Carry) * W;
                        end;
                     elsif W > 0.02 then
                        S.P.Reach (Sd) := True;
                        S.P.Hand (Sd) := Rest + (Goal - Rest) * W;
                     elsif Deer_Back (S) and then LW > 0.02 then
                        --  (both hands up before the shoulders, holding the load's legs)
                        S.P.Reach (Sd) := True;
                        S.P.Elbows (Sd) := LW;
                        S.P.Hand (Sd) := Rest + (Before_Chest (Out_Of (Sd) * (abs R.Joint (Upper_Of (Sd)).X + Across_Out),
                                                               R.Joint (Upper_Of (Sd)).Y + Across_Fwd,
                                                               Chest_Top - Across_Down) - Rest) * LW;
                     elsif Sd = Dom and then LdW > 0.02 then
                        --  (the lead held a little behind the hip and out from it, toward the horse
                        --  behind)
                        S.P.Reach (Sd) := True;
                        S.P.Hand (Sd) := Rest + (S.P.Pelvis + Rt * (Out_Of (Dom) * (R.Hip_Half + Lead_Out))
                                                 - Fw * Lead_Back + Up * (Lead_Up * R.Height / 1.6) - Rest) * LdW;
                     elsif Sd = Off and then BW > 0.02 then
                        --  (the bowl held before the chest, as an eater holds its food: Bowls)
                        S.P.Reach (Sd) := True;
                        S.P.Elbows (Sd) := BW;
                        S.P.Hand (Sd) := Rest + (Before_Chest (Out_Of (Off) * 0.05, Chest_Fr + 0.13, 0.5 * Chest_Top) - Rest)
                                                * BW;
                     elsif Sd = Off and then LW > 0.02 and then Load_Kept (S) then
                        --  (steadying the load before the shoulder, out of the face's way: Loads_Clear)
                        S.P.Reach (Sd) := True;
                        S.P.Elbows (Sd) := LW;
                        S.P.Hand (Sd) := Rest + (Before_Chest (Out_Of (Off) * (abs R.Joint (Upper_Of (Off)).X + Steady_Out),
                                                               R.Joint (Upper_Of (Off)).Y + Steady_Fwd,
                                                               Chest_Top - Steady_Down) - Rest) * LW;
                     elsif Sd = Off and then LW > 0.02 then
                        S.P.Reach (Sd) := True;
                        S.P.Hand (Sd) := Rest + (Steady - Rest) * LW;
                     else
                        S.P.Reach (Sd) := False;
                     end if;
                  end;
               end loop;
               --  aiming, the bow (in the off hand) is turned upright across the
               --  arm held out, not left pointing along it
               S.P.Grip := [others => 0.0];
               if S.Work = Aim then
                  S.P.Grip (Off) := W;
               end if;
            end;
         end;

         --  6. the head: into turns when walking; standing, a look around now
         --  and then, sometimes at whoever is watching
         declare
            Yaw, Pitch : Float;
         begin
            if S.Clock > S.Next_Glance then
               declare
                  K : constant Integer := Integer (S.Clock * 10.0);
               begin
                  if Hash01 (S, 7, K) < 0.3 then
                     declare
                        To_Eye : constant Float := Heading_Of (Eye - Root, H);
                     begin
                        S.Glance := (Clamp (Unwrap (To_Eye, H) - H, -1.0, 1.0), -0.25, 0.0);
                     end;
                  else
                     S.Glance := (1.4 * (Hash01 (S, 8, K) - 0.5), 0.35 * Hash01 (S, 9, K) - 0.12, 0.0);
                  end if;
                  S.Next_Glance := S.Clock + 1.5 + 3.0 * Hash01 (S, 10, K);
               end;
            end if;
            if Walking then
               Yaw := Clamp (0.8 * (Unwrap (Want_H, H) - H), -0.6, 0.6) + 0.3 * S.Glance.X;
               Pitch := 0.12;
            else
               Yaw := S.Glance.X;
               Pitch := S.Glance.Y;
            end if;
            if S.G.Age > 60.0 then
               Pitch := Pitch - 0.1;             --  a stooped back looks up to see ahead
            end if;
            if S.Building.Kind = CW.Take_From_Rests or else S.Hoist >= 0.0 then
               --  Keep looking along the rails as the high side comes
               --  past the ear, before the load itself changes hands.
               Yaw := Yaw * (1.0 - Load_Still);
            elsif Load_Kept (S) then
               Yaw := Yaw * (1.0 - Load_Still * Clamp (S1.Value (S.Log_W), 0.0, 1.0));   --  (under a load)
            end if;
            if Deer_Back (S) then
               --  (under a deer: looking down a little, and hardly turning the head)
               Pitch := Pitch + Across_Look * Clamp (S1.Value (S.Log_W), 0.0, 1.0);
               Yaw := Yaw * (1.0 - Across_Still * Clamp (S1.Value (S.Log_W), 0.0, 1.0));
            end if;
            if Head_Kept then
               --  at work, eyes on it; turned back to it from the chest's turn; aiming, at the mark
               Yaw := Yaw * (1.0 - W) - W * Work_Twist (S);
               Pitch := Pitch + W * ((case S.Work is
                                         when Chop => Chop_Look,
                                         when Eat => (if S.Sip >= 0.0 then 0.42 - 0.52 * Cup_Lift (S) else 0.45),
                                         when Sit_Eat => (if S.Dining then 0.35 - 0.26 * Bite else 0.45),
                                         when Aim => Aim_Pitch (Root),
                                         when others => 0.45) - Pitch);
            else
               Yaw := Yaw * (1.0 - W);
               Pitch := Pitch + W * (0.45 - Pitch);   --  at work, eyes on it
            end if;
            if S.Talk_Phase >= 0.0 then
               --  Look into the turn and across any change of ground
               --  height. The listener nods once towards the end.
               Yaw := Clamp (Unwrap (Want_H, H) - H, -0.65, 0.65);
               Pitch := Clamp (Arctan (S.Target.Z - S.Spot.Z, Float'Max (0.5, Len (Flat (S.Spot - Root)))),
                               -0.30, 0.30);
               if not S.Speaking then
                  Pitch := Pitch + 0.25 * Smooth (Float'Max (0.0, 1.0 - abs (S.Talk_Phase - 0.69) / 0.15));
               end if;
               if At_Frame_On_Load then
                  S3.Snap (S.Gaze, (Yaw, Pitch, 0.0));
               end if;
            end if;
            S3.Update (S.Gaze, Dt, (Yaw, Pitch, 0.0));
            S.P.Look_Yaw := Clamp (S3.Value (S.Gaze).X, -1.1, 1.1);
            S.P.Look_Pitch := Clamp (S3.Value (S.Gaze).Y, -0.5, 0.6);
            if Head_Kept and then S.G.Age < Working_Age and then S.Work in Pick | Put_Down | Stir then
               --  The trunk already leans towards the hands. On a small
               --  frame the chin needs a little more room over the wrists.
               declare
                  Down : constant Float := Clamp (0.30 + 3.0 * (R.Height - 1.20), 0.30, 0.60);
               begin
                  S.P.Look_Pitch := Float'Min (S.P.Look_Pitch, Float'Max (-0.50, Down - S.P.Lean - S.P.Bend));
               end;
            end if;
         end;

         for Sd in Side loop
            S.P.Foot (Sd) := S.Feet (Sd).Pos;
            S.P.Foot_Heading (Sd) := S.Feet (Sd).Head;
         end loop;
         S.P.At_Palm := S.Sip >= 0.0;
         S.P.Knee_Out := 0.0;
         if S.Building.Kind = CW.Take_From_Rests then
            --  Anchor the pickup to the work spot even on a paused
            --  load. Ease into the carrier's posture on the last step.
            declare
               T : constant Float := Smooth (Clamp ((S.Building.Progress - 0.85) / 0.15, 0.0, 1.0));
               Base : constant Vec3 := S.Target + (0.0, 0.0, R.Hip);
            begin
               S.P.Pelvis := Base + (S.P.Pelvis - Base) * T;
               S.P.Lean := S.P.Lean * T;
               S.P.Twist := S.P.Twist * T;
               S.P.Tilt := S.P.Tilt * T;
               S.P.Bend := S.P.Bend * T;
            end;
         end if;
         if S.Stage.Rungs > 0 then
            --  A support fixes all contacts in world coordinates.
            --  Never add the interpolated height a second time.
            S.After_Load.Left := 0.0;
            if S.Stage_Held >= 0.0 then
               Castle.Wrights.Carry_Stage (R, S.P, S.G.Hand, S.Target, S.Stage.Forward,
                                           S.Stage_Held, S.Stage_Stride, S.Stage_Load, S.Holding);
            else
               Castle.Wrights.Climb_Stage (R, S.P, S.G.Hand, S.Stage, S.Stage_Phase, S.Building, S.Holding,
                                           S.Stage_Opening, S.Stage_Offset);
            end if;
            return;
         elsif S.Hoist >= 0.0 or else S.Building.Kind = CW.Take_From_Rests then
            declare
               Rest : constant Vec3 := Shoulder_Base (S, Chest_Frame (R, S.P), 0.03);
               Tilt : constant Float := Ladder_Incline (Rest, S.P.Heading);
            begin
               --  Clear a closing gap immediately, ease back down in the open.
               S.Incline := Float'Max (Tilt, S.Incline - 1.6 * Dt);
               if S.Building.Kind = CW.Take_From_Rests then
                  Castle.Wrights.Take_Up (R, S.P, S.G.Hand, S.Building, Rest, S.Incline, S.Rails, S.Holding);
               else
                  Castle.Wrights.Hoist (R, S.P, S.G.Hand, Rest, S.Ladder_Foot, S.Ladder_Top,
                                        S.Hoist, S.Incline, S.Rails, S.Holding);
               end if;
            end;
            return;
         elsif S.On_Ladder >= 0.0 and then S.On_Ladder < 1.0 then
            Castle.Wrights.Climb (R, S.P, S.Ladder_Foot, S.Ladder_Top, S.On_Ladder, S.Up);
            return;
         elsif S.On_Ladder = 1.0 then
            Castle.Wrights.Balance (R, S.P, S.Rung, 1.0);
         elsif S.Rung_Up > 0.0 then
            Castle.Wrights.Balance (R, S.P, S.Rung, Clamp (S.Up / S.Rung_Up, 0.0, 1.0));
         end if;
         if S.At_Shafts or else S.At_Rail or else S.Hive.Action /= No_Hive_Work or else S.Cutting.Kind /= CW.No_Cut
           or else S.Rod.Action /= No_Fishing
           or else S.Building.Kind /= CW.No_Work or else S.Tools.Work.Kind /= EQ.Free
           or else S.Motion not in Stand | Walk or else S.Log or else S.Bowl or else S.Buckets
         then
            S.After_Load.Left := 0.0;
         end if;
         if S.At_Shafts then
            Take_Shafts (S);
         elsif S.At_Pile then
            declare
               Before : constant Vec3 := S.P.Pelvis;
            begin
               Move_Pile_Load (S);
               if S.Making_Pallet then
                  Smooth_Pallet (S);
               elsif S.Bedding >= 0.0 then
                  Spread_Straw (S);
               end if;
               if S.Stowing_Pile then
                  Let_Go (S, Before);
               end if;
            end;
         elsif S.Raising_Rack then
            Fit_Rack (S);
         elsif S.Fitting_Parcel then
            Assemble_Parcel (S);
         elsif S.At_Rail and then S.Rack_Lip >= 0.0 then
            Move_Rack_Log (S);
         elsif S.At_Rail and then S.Passing = 0 and then S.Tools.Work.Kind not in EQ.Rail_Stones then
            Move_Freight (S);
         elsif S.Hive.Action /= No_Hive_Work then
            Tend (S);
         elsif S.Rod.Action /= No_Fishing then
            Fish (S);
         elsif S.Cutting.Kind /= CW.No_Cut then
            Chop_Pose (S);
         elsif At_Spade (S) then
            Dig_Pose (S);
         elsif S.Building.Kind /= CW.No_Work then
            if S.On_Step >= 0.0 then
               Castle.Wrights.Mount_Step (R, S.P, S.Step_Base, S.On_Step);
               if S.Fork_Clear then
                  Castle.Wrights.Lift_Fork (R, S.P, S.G.Hand, S.Step_Base, S.On_Step, S.Building, S.Fork);
               end if;
            end if;
            if not S.Fork.Active then
               if S.Passing_To > 0 and then S.On_Ladder = 1.0 then
                  --  Face the eave with the hips, turn from the waist.
                  S.P.Heading := Arctan (S.Rung.Y.Y, S.Rung.Y.X);
               end if;
               Castle.Wrights.Reach (R, S.P, S.G.Hand, S.Building, S.Up,
                                     On_Step => At_Eave (S), Pass_Turn => S.Pass_Turn);
            end if;
         elsif S.Tools.Work.Kind = EQ.Set_Stones
           or else (S.Tools.Work.Kind = EQ.Carry_Food and then Reaching_For_Fish (S))
         then
            declare
               At_Ease : constant Pose := S.P;
               Last : constant := 0.22;  --  of a transfer over a cart's side
            begin
               Castle.Hand_Tools.Reach (R, S.P, S.G.Hand, S.Tools.Work);
               Let_Go (S, At_Ease.Pelvis);
               if S.Passing > 0 and then S.Rail_Phase > 1.0 - Last then
                  --  The fish are down on the bed, or about to leave it.
                  --  The arms go back to the sides, or come up from them.
                  S.P := At_Ease;
                  S.After_Load.Left := (1.0 - S.Rail_Phase) / Last;
                  Leave_Load (S, 0.0);
               end if;
            end;
         elsif S.Tools.Work.Kind /= EQ.Free then
            Castle.Hand_Tools.Reach (R, S.P, S.G.Hand, S.Tools.Work);
         elsif S.After_Load.Left > 0.0 then
            Leave_Load (S, Dt);
         end if;
      end;
   end Animate;

   function Spawn_Driven (G : Genome; O : Outfit; Where : Vec3; Facing : Float) return Natural is
      Before : constant Natural := N_Serfs;
   begin
      Spawn (G, O, Where, Facing, False, Where, 1.3, Driven => True);
      if N_Serfs = Before then
         return 0;
      end if;
      return N_Serfs;
   end Spawn_Driven;

   procedure Turn_About (I : Positive; Pivot : Vec3; Radians : Float) is
   begin
      if I <= N_Serfs then
         Serfs (I).Turn_Want := Radians;
         if Serfs (I).Turn_Fresh then             --  (the first said of it, a serf just made: at once)
            Serfs (I).Turn_Fresh := False;
            if Turn_Paced and then Radians /= 0.0 then
               Serfs (I).Turn_P := Pivot;
               Serfs (I).Turn_A := Radians;
               Serfs (I).Turn_C := Cos (Radians);
               Serfs (I).Turn_S := Sin (Radians);
            end if;
         end if;
         if Radians /= 0.0 then
            if Serfs (I).Turn_A = 0.0 then
               Serfs (I).Turn_P := Pivot;          --  (into a turn: about its point)
            elsif Serfs (I).Turn_P /= Pivot then
               Serfs (I).Turn_P := Pivot;          --  (from one turned house straight into another: at once)
               Serfs (I).Turn_A := Radians;
            end if;
         end if;
      end if;
   end Turn_About;

   --  A point and a way of serf S's, as it is drawn (Turn_About).
   function Turned_Way (S : Serf; V : Vec3) return Vec3 is
     (if S.Turn_S = 0.0 then V else (S.Turn_C * V.X - S.Turn_S * V.Y, S.Turn_S * V.X + S.Turn_C * V.Y, V.Z));
   function Turned (S : Serf; P : Vec3) return Vec3 is
     (if S.Turn_S = 0.0 then P
      else (S.Turn_P.X, S.Turn_P.Y, 0.0) + Turned_Way (S, (P.X - S.Turn_P.X, P.Y - S.Turn_P.Y, P.Z)));

   procedure Perch (I : Positive; Up : Float; Foot, Top : Vec3 := (0.0, 0.0, 0.0);
                    Progress : Float := -1.0; Hoist : Float := -1.0) is
   begin
      if I <= N_Serfs then
         if Serfs (I).On_Ladder >= 0.0 and then Progress < 0.0 then
            Serfs (I).Up := 0.0;
         end if;
         Serfs (I).On_Ladder := -1.0;
         if Serfs (I).Hoist < 0.0 then
            Serfs (I).Incline := 0.0;
         end if;
         Serfs (I).Hoist := Hoist;
         if Hoist >= 0.0 then
            Serfs (I).Ladder_Foot := Foot;
            Serfs (I).Ladder_Top := Top;
         end if;
         Serfs (I).Up_Want := Float'Max (0.0, Up);
         if Building_Tools and then (Up > 0.0 or else Progress >= 0.0) and then Top.Z > Foot.Z then
            Serfs (I).Ladder_Foot := Foot;
            Serfs (I).Ladder_Top := Top;
            Serfs (I).On_Ladder := Progress;
            Serfs (I).Rung := Castle.Props.Ladder_Rung (Foot, Top);
            --  Submit raises all the bones together after solving the pose.
            Serfs (I).Rung.O.Z := Serfs (I).Rung.O.Z - Serfs (I).Up_Want;
            Serfs (I).Rung_Up := Up;
         elsif Up > 0.0 or else Serfs (I).Up < 0.005 then
            Serfs (I).Rung_Up := 0.0;
         end if;
      end if;
   end Perch;

   procedure Pass_Thatch (Lead, Receiver : Positive) is
   begin
      if Lead <= N_Serfs and then Receiver <= N_Serfs and then Lead /= Receiver
        and then Serfs (Lead).Building.Kind = CW.Lift_Thatch
        and then Serfs (Receiver).Building.Kind = CW.Lift_Thatch
      then
         declare
            A : Serf renames Serfs (Lead);
            B : Serf renames Serfs (Receiver);
            D : constant Vec3 := Turned (B, B.Target) - Turned (A, A.Target);
         begin
            A.Pass_Turn := (if Dot (D, Turned_Way (A, A.Rung.X)) > 0.0 then -1.05 else 1.05);
         end;
         Serfs (Lead).Passing_To := Receiver;
         Serfs (Receiver).Taking_From := Lead;
      end if;
   end Pass_Thatch;

   procedure On_Scaffold (I : Positive; S : Castle.Construction.Scaffold; Phase : Float; Opening : Float := 1.0;
                          Offset : Float := 0.0; Walking : Boolean := False) is
   begin
      if I <= N_Serfs and then S.Rungs > 0 then
         declare
            A : Serf renames Serfs (I);
         begin
            A.Stage := S;
            A.Stage_Opening := Clamp (Opening, 0.0, 1.0);
            A.Stage_Phase := (if A.Stage_Opening < 1.0 then 0.0 else Clamp (Phase, 0.0, 1.0));
            A.Stage_Offset := (if A.Stage_Phase = 1.0 then Clamp (Offset, -CW.Scaffold_Span_M, CW.Scaffold_Span_M)
                               else 0.0);
            A.Up := 0.0;
            A.Up_Want := 0.0;
            A.Rung_Up := 0.0;
            A.On_Ladder := -1.0;
            A.Hoist := -1.0;
            A.Motion := Stand;
            A.Tools.Work := EQ.At_Rest;
            A.Cutting := CW.Axe_Down;
            if A.Stage_Phase < 1.0 or else Walking or else A.Building.Kind not in CW.Daub_Work then
               A.Building := CW.At_Rest;
            end if;
         end;
      end if;
   end On_Scaffold;

   procedure Carry_Scaffold (I : Positive; Bearing : Vec3; Held, Stride : Float) is
   begin
      if I <= N_Serfs then
         declare
            A : Serf renames Serfs (I);
         begin
            On_Scaffold (I, (A.Target, Bearing, CW.Packed_Rungs), 0.0, 0.0);
            A.Motion := Walk;
            A.Stage_Held := Clamp (Held, 0.0, 1.0);
            A.Stage_Stride := Clamp (Stride, 0.0, 1.0);
         end;
      end if;
   end Carry_Scaffold;

   function Scaffold_In_Hand (I : Positive) return CW.Scaffold is
     (if I <= N_Serfs and then Serfs (I).Stage_Held >= 0.0 then Serfs (I).Stage_Load else CW.No_Scaffold);

   function Fitting_Rungs (I : Positive) return Boolean is (Serfs (I).Building.Kind in CW.Ladder_Work);

   function Fork_Of (I : Positive) return Castle.Wrights.Thatch_Fork is
      S : Serf renames Serfs (I);
      F : Castle.Wrights.Thatch_Fork renames S.Fork;
   begin
      return (F.Active, Turned (S, F.Heel), Turned (S, F.Socket),
              (Turned_Way (S, F.Face.X), Turned_Way (S, F.Face.Y), F.Face.Z, Turned (S, F.Face.O)));
   end Fork_Of;

   function Ladder_Frame (I : Positive) return Frame is
      S : Serf renames Serfs (I);
   begin
      return (Turned_Way (S, S.Rails.X), Turned_Way (S, S.Rails.Y), Turned_Way (S, S.Rails.Z), Turned (S, S.Rails.O));
   end Ladder_Frame;

   procedure Drive (I : Positive; Where : Vec3; M : Motion_Kind; Spot : Vec3; Log : Boolean := False;
                    Buckets : Boolean := False; Across : Boolean := False; Shoulder : Boolean := False;
                    Bowl : Boolean := False; Lead : Boolean := False; Grip_Half : Float := 0.0;
                    Building : Castle.Construction.Stroke := Castle.Construction.At_Rest;
                    Tools : Tool_View := (others => <>); Dining : Boolean := False;
                    Cutting : Castle.Construction.Axe_Stroke := Castle.Construction.Axe_Down;
                    Dig_Phase : Float := -1.0; Drink_Phase : Float := -1.0; Work_Step : Boolean := False;
                    Fork_Clear : Boolean := True; Muck_Stall : Float := -1.0) is
   begin
      if I <= N_Serfs then
         Serfs (I).Driven := True;       --  (a serf of a lineup put to work: --lineup-does)
         Serfs (I).Lead := Lead;
         Serfs (I).Has_Halter := False;
         Serfs (I).At_Shafts := False;
         Serfs (I).At_Rail := False;
         Serfs (I).Passing := 0;
         Serfs (I).Hive.Action := No_Hive_Work;
         Serfs (I).Rod.Action := No_Fishing;
         Serfs (I).Talk_Phase := -1.0;
         Serfs (I).Handling_Pack := False;
         Serfs (I).Raising_Rack := False;
         Serfs (I).Fitting_Parcel := False;
         Serfs (I).At_Pile := False;
         Serfs (I).Bedding := -1.0;
         Serfs (I).Making_Pallet := False;
         Serfs (I).Rack_Lip := -1.0;
         Serfs (I).Target := Where;
         --  (--no-shovel, and a child, which carries no tools: shown as before, crouched and reaching)
         Serfs (I).Motion :=
           (if M = Dig and then (not Shovels or else Serfs (I).G.Age < Working_Age
                                 or else (Muck_Stall >= 0.0 and then not Tools.Gear (EQ.Shovel))) then Pick else M);
         Serfs (I).Dig_Phase := Dig_Phase;
         Serfs (I).Muck_Stall := Muck_Stall;
         Serfs (I).Dressing := No_Dressing;
         Serfs (I).Spot := Spot;
         Serfs (I).Tools := Tools;
         if Tools.Work.Kind /= EQ.Free then
            Serfs (I).Spot := Tools.Work.Target;
         end if;
         Serfs (I).Log := Log and then Tools.Work.Kind not in EQ.Reap_Straw | EQ.Seed_Work | EQ.Bank_Hearth;
         Serfs (I).Buckets := Buckets;
         Serfs (I).Across := Across;
         Serfs (I).Shoulder := Shoulder and then Tools.Work.Kind not in EQ.Reap_Straw | EQ.Seed_Work | EQ.Bank_Hearth;
         Serfs (I).Grip_Half := Grip_Half;
         Serfs (I).Sip := (if M = Eat then Drink_Phase else -1.0);
         Serfs (I).Bowl := Bowl and then Bowls;
         Serfs (I).Dining := Dining and then M in Sit_Eat | Stand and then Serfs (I).Bowl and then Head_Kept;
         Serfs (I).Building :=
           (if Building_Tools and then Serfs (I).G.Age >= Working_Age and then M in Stand | Pick
              and then (not Log or else Building.Kind in CW.Ladder_Work)
              and then not (Buckets or Bowl or Lead) then Building else CW.At_Rest);
         Serfs (I).Passing_To := 0;
         Serfs (I).Pass_Turn := 0.0;
         Serfs (I).Taking_From := 0;
         Serfs (I).On_Step := -1.0;
         Serfs (I).Stage := CW.No_Scaffold;
         Serfs (I).Stage_Held := -1.0;
         Serfs (I).Fork_Clear := Fork_Clear;
         if not Fork_Clear then
            Serfs (I).Fork.Active := False;
         end if;
         if Work_Step and then Serfs (I).Building.Kind in CW.Lay_Thatch | CW.Dress_Thatch then
            declare
               Fw : constant Vec3 := CW.Step_Facing (Where, Spot);
            begin
               Serfs (I).Step_Base := ((Fw.Y, -Fw.X, 0.0), Fw, (0.0, 0.0, 1.0), Where);
               Serfs (I).On_Step := Building.Progress;
               Serfs (I).Building.Progress := Clamp ((Building.Progress - 0.2) / 0.6, 0.0, 1.0);
            end;
         else
            Serfs (I).Fork.Active := False;
         end if;
         if Fitting_Rungs (I) then
            Serfs (I).Log := False;
            Serfs (I).Shoulder := False;
         end if;
         Serfs (I).Cutting :=
           (if Head_Kept and then Axe_Grip and then Axe_Edge and then Serfs (I).G.Age >= Working_Age
              and then M in Stand | Chop and then Tools.Work.Kind = EQ.Free and then not Log
              and then (not Tools.Issued or else Tools.Gear (EQ.Axe)) then Cutting else CW.Axe_Down);
         if Serfs (I).Cutting.Kind /= CW.No_Cut then
            Serfs (I).Spot := Cutting.Mark;
            Serfs (I).Motion := Chop;
         elsif Serfs (I).Building.Kind /= CW.No_Work then
            Serfs (I).Spot := Building.Target;
            Serfs (I).Motion := (if Building.Kind = CW.Take_From_Rests then Stand else Pick);
         end if;
      end if;
   end Drive;

   procedure Dress_Field (I : Positive; Phase : Float; Loaded : Boolean; Heap : Boolean := False) is
      S : Serf renames Serfs (I);
   begin
      if Shovels and then S.G.Age >= Working_Age and then S.Tools.Issued and then S.Tools.Gear (EQ.Shovel)
        and then S.Tools.Work.Kind = EQ.Free
      then
         if S.Muck_Stall >= 0.0 then
            if Heap and then not Loaded and then S.Motion = Dig then
               S.Dressing := Lift_Bedding;
            end if;
         elsif Phase < 0.0 and then Loaded and then S.Motion in Walk | Stand then
            S.Dressing := Carry_Muck;
            S.Dig_Phase := 0.0;
         elsif Phase >= 0.0 and then S.Motion = Dig then
            S.Dressing := (if Heap then (if Loaded then Tip_Heap else Recover_Muck)
                           elsif Loaded then Cast_Muck else Fill_Spade);
            S.Dig_Phase := Float'Min (1.0, Phase);
         end if;
      end if;
   end Dress_Field;

   procedure Hold_Shafts (I : Positive; Cart : Vec3; Turn : Float; Swing : Boolean) is
   begin
      if I <= N_Serfs then
         Serfs (I).At_Shafts := True;
         Serfs (I).Swing_Cart := Swing;
         Serfs (I).Cart_P := Cart;
         Serfs (I).Cart_Turn := Turn;
         if not Swing then
            --  On a reversal the old pull route cuts back towards the
            --  axle. Walk round with the bar while the bed pivots.
            Serfs (I).Target.X := Cart.X + Cos (Turn) * 2.30;
            Serfs (I).Target.Y := Cart.Y + Sin (Turn) * 2.30;
         end if;
      end if;
   end Hold_Shafts;

   procedure Converse (I : Positive; Partner : Vec3; Speaking : Boolean; Phase : Float) is
      S : Serf renames Serfs (I);
   begin
      if S.Motion = Stand and then S.Tools.Work.Kind = EQ.Free and then S.Building.Kind = CW.No_Work
        and then S.Hive.Action = No_Hive_Work and then not (S.Log or S.Buckets or S.Bowl or S.Lead)
      then
         S.Spot := Partner;
         S.Speaking := Speaking;
         S.Talk_Phase := Clamp (Phase, 0.0, 1.0);
      end if;
   end Converse;

   procedure Work_Hive (I : Positive; Action : Hive_Work; Phase : Float; Base : Vec3) is
      S : Serf renames Serfs (I);
   begin
      if S.G.Age >= Working_Age and then S.Tools.Work.Kind = EQ.Free and then Action /= No_Hive_Work then
         S.Hive := (Action => Action, Phase => Clamp (Phase, 0.0, 1.0), Base => Base, others => <>);
         if Action /= Carry_Skep then
            S.Spot := Base;
            S.Motion := Stand;
         end if;
      end if;
   end Work_Hive;

   procedure Work_Rod (I : Positive; Action : Fishing_Work; Phase : Float; Target : Vec3 := (0.0, 0.0, 0.0);
                       Rack : Frame := (others => <>); Which : Positive := 1; Has_Catch : Boolean := False;
                       Lake_Fish : Natural := 0; Raise_By : Float := 0.0) is
      S : Serf renames Serfs (I);
   begin
      if Action = No_Fishing or else Which not in FT.Slot
        or else Lake_Fish not in FT.Line_Count or else not Can_Fish (S)
      then
         S.Rod.Action := No_Fishing;
         return;
      end if;
      S.Rod := (Action, Clamp (Phase, 0.0, 1.0), Target, Rack, Which, Has_Catch or Lake_Fish > 0, Lake_Fish,
                (if Action = Give_Catch and then Lake_Fish > 0 then 1.0
                 elsif Action = Carry_Rod then Clamp (Raise_By, 0.0, 1.0) else 0.0));
      if Action in Take_Rod | Return_Rod and then FT.On_Floor (Rack) then
         --  Keep facing the fallen cane until its butt clears the
         --  floor. A blocked side may have forced the other approach.
         declare
            Pivot : constant := 0.46;
            A : constant Float := 0.5 * Pi * Smooth (Clamp ((Taken (S.Rod) - Pivot) / 0.39, 0.0, 1.0));
            Face : constant Float := (if Dot (FT.Rack_Grip (Rack, Which) - S.Target, Rack.X) > 0.0 then 1.0 else -1.0);
         begin
            S.Spot := S.Target + Rack.X * (Face * Cos (A)) + Rack.Z * Sin (A);
            --  Once settled, pivot in time with the pitch of the
            --  pole. A lagging shoulder brings the butt into a knee.
            if Taken (S.Rod) >= Pivot then
               S1.Snap (S.Heading, Heading_Of (S.Spot - S.Target, S.Facing));
            end if;
         end;
      elsif Action in Take_Rod | Return_Rod then
         --  Turn to leave along the rack, on the rod side. The
         --  butt has room to swing down outside the sill.
         declare
            A : constant Float := 0.5 * Pi * Smooth (Clamp ((Taken (S.Rod) - 0.20) / 0.38, 0.0, 1.0));
         begin
            S.Spot := S.Target + Rack.Y * Cos (A) + Rack.X * (Out_Of (S.G.Hand) * Sin (A));
         end;
      elsif Action /= Carry_Rod then
         S.Spot := Target;
      end if;
      if Action /= Carry_Rod then
         S.Motion := Stand;
      end if;
   end Work_Rod;

   procedure Work_At_Rail (I : Positive; Across : Vec3; Rest : Frame;
                           Board_Z, Clear_Z, Half, Progress : Float; Stowing : Boolean) is
      S : Serf renames Serfs (I);
   begin
      S.At_Rail := True;
      S.Motion := Stand;
      S.Spot := S.Target + Across;
      S.Log := True;
      S.Shoulder := True;
      S.Grip_Half := Half;
      S.Rail_Phase := (if Stowing then Progress else 1.0 - Progress);
      S.On_Bed := Rest;
      S.Board_Z := Board_Z;
      S.Clear_Z := Clear_Z;
      S1.Snap (S.Log_W, 1.0 - Smooth (Clamp ((S.Rail_Phase - 0.1) / 0.5, 0.0, 1.0)));
   end Work_At_Rail;

   procedure Work_With_Pack (I : Positive; Across, Place : Vec3; Turn, Half, Progress : Float;
                             Stowing : Boolean; Cart_Z : Float := -1.0; Rim_Clearance : Float := 0.71) is
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      X : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
      Board : constant Float := (if Cart_Z < 0.0 then -1.0 else Cart_Z + Castle.Props.Cart_Side_M);
      Top : constant Float := (if Cart_Z < 0.0 then Place.Z + 0.53 else Float'Max (Place.Z, Board + Rim_Clearance));
   begin
      Work_At_Rail (I, Across, (X, Cross (Up, X), Up, Place), Board, Top, Half, Progress, Stowing);
      Serfs (I).Handling_Pack := True;
   end Work_With_Pack;

   procedure Raise_Rack (I : Positive; Rack : Frame; Fold : Float) is
      S : Serf renames Serfs (I);
   begin
      S.At_Rail := True;
      S.Raising_Rack := True;
      S.On_Bed := Rack;
      S.Rail_Phase := Fold;
      S.Motion := Stand;
      S.Spot := Rack.O + Rack.X * Dot (S.Target - Rack.O, Rack.X);
   end Raise_Rack;

   procedure Fit_Parcel (I : Positive; Grip, Along : Vec3; Progress : Float) is
      S : Serf renames Serfs (I);
      Up : constant Vec3 := (0.0, 0.0, 1.0);
   begin
      if S.Driven and then S.G.Age >= Working_Age and then S.Motion in Stand | Put_Down
        and then S.Tools.Work.Kind = EQ.Free and then S.Building.Kind = CW.No_Work
        and then S.Hive.Action = No_Hive_Work and then S.Rod.Action = No_Fishing
        and then not (S.At_Shafts or S.At_Rail or S.Log or S.Buckets or S.Bowl or S.Lead)
      then
         S.At_Rail := True;
         S.Fitting_Parcel := True;
         S.On_Bed := (Along, Cross (Up, Along), Up, Grip);
         S.Rail_Phase := Clamp (Progress, 0.0, 1.0);
         S.Motion := (if S.Rail_Phase < Take_Bar then Put_Down else Stand);
         S.Spot := Grip - Up * 0.12;
      end if;
   end Fit_Parcel;

   procedure Work_At_Rack (I : Positive; Across, Rest : Vec3; Outside : Boolean; Slot : Positive;
                           Progress : Float; Stowing : Boolean) is
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      Lip : constant Float := (if not Outside then 0.06 elsif Slot = 1 then 0.0 else 0.08);
   begin
      Work_At_Rail (I, Across, (Cross (Across, Up), Across, Up, Rest), Rest.Z, Rest.Z + Lip,
                    Castle.Props.Log_Half_M, Progress, Stowing);
      Serfs (I).Rack_Lip := Lip;
      Serfs (I).Under_Shelf := not Outside;
   end Work_At_Rack;

   procedure Work_At_Pile (I : Positive; Rest : Frame; Progress : Float; Stowing : Boolean;
                           Share : Float := 1.0) is
      D : constant Vec3 := Normalize (Rest.X);
      Fw : constant Vec3 := (if Dot (Rest.O - Serfs (I).Target, D) >= 0.0 then D else D * (-1.0));
   begin
      Work_At_Rail (I, Fw, Rest, Rest.O.Z, Rest.O.Z,
                    (if Rest.Y.Z > 0.0 then Castle.Props.Sheaf_Half_M else Castle.Props.Log_Half_M),
                    Progress, Stowing);
      Serfs (I).At_Pile := True;
      Serfs (I).Stowing_Pile := Stowing;
      Serfs (I).Hand_Size := Sqrt (Share);
   end Work_At_Pile;

   procedure Lower_Sheaf (I : Positive; Progress, Share, Down : Float; Contact : Vec3) is
      S : Serf renames Serfs (I);
      Fw : constant Vec3 := Normalize (Flat (Contact - S.Target));
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      Rt : constant Vec3 := Cross (Fw, Up);
      Size : constant Float := Sqrt (Share);
      --  As at a stack, the tied sheaf rolls onto its side. Keep
      --  its underside on the floor and its near end clear of the toes.
      Rest : constant Vec3 := Contact + (Up - Rt) * (Castle.Props.Sheaf_Half_M * Size);
   begin
      Work_At_Pile (I, (Fw, Up * Size, Rt * Size, Rest), Float'Min (1.0, Progress / Down),
                    Stowing => True, Share => Share);
      S.Bedding := Progress;
   end Lower_Sheaf;

   procedure Bed_Stall (I : Positive; Progress, Share : Float) is
   begin
      Lower_Sheaf (I, Progress, Share, 0.38, Serfs (I).Spot);
   end Bed_Stall;

   procedure Lay_Pallet (I : Positive; Progress, Share : Float; Contact, Across : Vec3) is
      S : Serf renames Serfs (I);
   begin
      Lower_Sheaf (I, Progress, Share, Pallet_Open, Contact);
      S.Making_Pallet := True;
      --  Either end may lead. Turn through at most a quarter turn.
      S.Roll_Turn := Arctan (Cross (S.On_Bed.X, Across).Z, Dot (S.On_Bed.X, Across));
      if S.Roll_Turn > Pi * 0.5 then
         S.Roll_Turn := S.Roll_Turn - Pi;
      elsif S.Roll_Turn < -Pi * 0.5 then
         S.Roll_Turn := S.Roll_Turn + Pi;
      end if;
   end Lay_Pallet;

   procedure Work_With_Tray (I : Positive; Across : Vec3; Board_Z, Progress : Float; Stowing : Boolean;
                             Places : Castle.Props.Stone_Places) is
      S : Serf renames Serfs (I);
   begin
      S.At_Rail := True;
      S.Motion := Stand;
      S.Spot := S.Target + Across;
      S.Stones (1 .. Places'Length) := Places;
      S.Tools.Work := (Kind => (if Stowing then EQ.Stow_Stones else EQ.Unload_Stones),
                       Target => (S.Spot.X, S.Spot.Y, Board_Z), Progress => Progress,
                       Amount => Places'Length, others => <>);
   end Work_With_Tray;

   procedure Work_With_Fish (I : Positive; Across, Cart : Vec3; Progress : Float; Stowing : Boolean;
                             Places : Castle.Fish_Stock.Resting) is
      S : Serf renames Serfs (I);
   begin
      S.At_Rail := True;
      S.Motion := Stand;
      S.Spot := S.Target + Across;
      S.Rail_Phase := Clamp ((if Stowing then Progress else 1.0 - Progress), 0.0, 1.0);
      S.Board_Z := Cart.Z + Castle.Props.Cart_Side_M;
      S.Passing := Places'Length;
      S.Fish_At (1 .. S.Passing) := Places;
      --  The one further over the bed goes first. Judge by the cart: the
      --  shoulders may still be turning to it.
      if S.Passing = 2 and then Dot (S.Fish_At (1).O - S.Fish_At (2).O, Across) < 0.0 then
         declare
            Far : constant Frame := S.Fish_At (2);
         begin
            S.Fish_At (2) := S.Fish_At (1);
            S.Fish_At (1) := Far;
         end;
      end if;
      S.Tools.Work := Castle.Hand_Tools.Over_Side (S.Target, Across, Cart, S.Rail_Phase);
   end Work_With_Fish;

   function Rail_Load (I : Positive) return Frame is
      S : Serf renames Serfs (I);
      F : Frame renames S.Bundle;
   begin
      return (if S.Bedding >= 0.0 then
                 (Turned_Way (S, F.X), Turned_Way (S, F.Y), Turned_Way (S, F.Z), Turned (S, F.O))
              elsif S.Rack_Lip < 0.0 then F
              else (Turned_Way (S, F.X), Turned_Way (S, F.Y), F.Z, Turned (S, F.O)));
   end Rail_Load;

   procedure Hold_Lead (I : Positive; Halter : Vec3) is
   begin
      if I <= N_Serfs and then Serfs (I).Lead then
         Serfs (I).Has_Halter := True;
         Serfs (I).Halter := Halter;
      end if;
   end Hold_Lead;

   function Hand_At (I : Positive; S : Side) return Vec3 is
      F : Frames;
   begin
      if I > N_Serfs then
         return (0.0, 0.0, 0.0);
      end if;
      Solve (Serfs (I).R, Serfs (I).P, F);
      return Turned (Serfs (I), F (if S = Left then Hand_L else Hand_R).O);
   end Hand_At;

   function Log_Rest (I : Positive; Half_W : Float := 0.0; Half_Length : Float := 0.35) return Vec3 is
   begin
      if I > N_Serfs then
         return (0.0, 0.0, 0.0);
      end if;
      declare
         S    : Serf renames Serfs (I);
         Base : Vec3 := Shoulder_Base (S, Chest_Frame (S.R, S.P), Half_W);
      begin
         if Braced (S) and then Half_W = S.Grip_Half then
            --  Slide the load onto the shoulder as the hand rises. Keep
            --  a palm under it even when a short arm falls shy of its aim.
            declare
               F : Frames;
               Off : constant Side := Other (S.G.Hand);
               Hand : Frame renames F (Hand_Bone (Off));
               Fw : constant Vec3 := (Cos (S.P.Heading), Sin (S.P.Heading), 0.0);
               Rt : constant Vec3 := (Fw.Y, -Fw.X, 0.0);
               Reach : constant Float := Clamp (Half_Length - Px, 0.0, 0.30);
               Palm, Slide : Vec3;
            begin
               Solve (S.R, S.P, F);
               Palm := Palm_Of (F, Off);
               Slide := (Base - Palm) * Lift (S);
               Base := Palm + Fw * Clamp (Dot (Slide, Fw), -Reach, Reach)
                 + Rt * Clamp (Dot (Slide, Rt), Px - Half_W, Half_W - Px);
               --  The rounded knuckles lie just inside the hand's box.
               Base.Z := Palm.Z + Px * (abs Hand.X.Z + abs Hand.Y.Z + abs Hand.Z.Z - 0.3);
            end;
         end if;
         return Turned (S, Base);
      end;
   end Log_Rest;

   function Heading (I : Positive) return Float is
     (if I > N_Serfs then 0.0
      elsif Serfs (I).Turn_S = 0.0 then Serfs (I).P.Heading
      else Serfs (I).P.Heading + Arctan (Serfs (I).Turn_S, Serfs (I).Turn_C));

   function Shoulders_Top (I : Positive) return Vec3 is
      F : Frames;
   begin
      if I > N_Serfs then
         return (0.0, 0.0, 0.0);
      end if;
      Solve (Serfs (I).R, Serfs (I).P, F);
      return Turned (Serfs (I), (F (Upper_Arm_L).O + F (Upper_Arm_R).O) * 0.5 + F (Chest).Z * 0.06 - F (Chest).Y * 0.04);
   end Shoulders_Top;

   function Across_Rest (I : Positive; Half_Depth : Float) return Vec3 is
      F : Frames;
   begin
      if I > N_Serfs then
         return (0.0, 0.0, 0.0);
      elsif not (Across_Back and then Castle.Bodies.Reference_Body) then
         return Shoulders_Top (I) + (0.0, 0.0, 0.08);
      end if;
      declare
         S    : Serf renames Serfs (I);
         Back : Float := 0.0;           --  the head at its farthest back, its hair with it (body pixels)
         Top  : constant Float := (S.R.Boxes (2).Lo.Z + S.R.Boxes (2).Size.Z) * Px;   --  the shoulders' top
      begin
         Solve (S.R, S.P, F);
         for K in 1 .. S.R.Count loop
            if S.R.Boxes (K).On = Head then
               --  Allow for the actual tilt of the neck and hair hanging
               --  below it. The load runs across the shoulders in chest space.
               declare
                  B : Box renames S.R.Boxes (K);
                  H : Frame renames F (Head);
                  Axis : constant Vec3 := F (Chest).Y;
                  function Rear (V : Vec3; Lo, Width : Float) return Float is
                     Along : constant Float := Dot (V, Axis);
                  begin
                     return -(if Along < 0.0 then Lo + Width else Lo) * Along;
                  end Rear;
               begin
                  Back := Float'Max (Back, Rear (H.X, B.Lo.X, B.Size.X)
                                       + Rear (H.Y, B.Lo.Y, B.Size.Y)
                                       + Rear (H.Z, B.Lo.Z, B.Size.Z));
               end;
            end if;
         end loop;
         return Turned (S, F (Chest).O + F (Chest).Z * (Top + 0.02)
                           + F (Chest).Y * (S.R.Joint (Head).Y - Back * Px - Half_Depth - Across_Clear));
      end;
   end Across_Rest;

   function Bowl_Rest (I : Positive) return Vec3 is
      F : Frames;
   begin
      if I > N_Serfs then
         return (0.0, 0.0, 0.0);
      end if;
      declare
         S   : Serf renames Serfs (I);
         Off : constant Bone := (if Other (S.G.Hand) = Left then Hand_L else Hand_R);
      begin
         Solve (S.R, S.P, F);
         --  (the hand's middle, a pixel from the wrist along it, and half its height up)
         declare
            Hand : constant Vec3 := F (Off).O - F (Off).Z * Px + (0.0, 0.0, Px);
            Set_Down : constant Float := (if S.Dining then Smooth (Clamp (S1.Value (S.Work_W), 0.0, 1.0)) else 0.0);
         begin
            return Turned (S, Hand + (S.Spot - Hand) * Set_Down);
         end;
      end;
   end Bowl_Rest;

   function Deer_Across (I : Positive; C : Castle.Deer.Class) return Castle.Deer.Pose is
      D    : constant Castle.Deer.Dims := Castle.Deer.Dims_Of (C);
      H    : constant Float := Heading (I);
      Rt   : constant Vec3 := (Sin (H), -Cos (H), 0.0);
      Fw   : constant Vec3 := (Cos (H), Sin (H), 0.0);
      Top  : constant Vec3 := Across_Rest (I, 3.0 * Px * D.Size);
      Held : constant Boolean := Across_Back and then Castle.Bodies.Reference_Body;
      --  (how far the hands are on its legs: none while they are at work, butchering it at a stockpile
      --  with it still across the shoulders, as they reach for the ground; the legs hang then)
      Hold : constant Float := (if I > N_Serfs then 0.0 else Lift (Serfs (I)));
      P    : Castle.Deer.Pose;
   begin
      P.Hips := Top + Rt * (0.5 * D.Spine);
      P.Shoulders := Top - Rt * (0.5 * D.Spine);
      P.Neck := 2.7;                          --  the head hanging
      for L in Castle.Deer.Leg loop
         declare
            Root : constant Vec3 := (if Castle.Deer.Is_Fore (L) then P.Shoulders else P.Hips);
            Len  : constant Float := 0.9 * (if Castle.Deer.Is_Fore (L) then D.Fore_Upper + D.Fore_Lower
                                            else D.Hind_Upper + D.Hind_Lower);
         begin
            if Held then
               --  (straight from where it leaves the body, through the hand, and on: a leg bent here would
               --  bend toward the middle, into the head)
               declare
                  At_Root : constant Vec3 := Root + Fw * (if Castle.Deer.Is_Left (L) then -D.Half_W else D.Half_W);
                  Hand    : constant Vec3 := Hand_At (I, (if Castle.Deer.Is_Fore (L) then Left else Right))
                    + Fw * (if Castle.Deer.Is_Left (L) then 0.03 else -0.03);
               begin
                  P.Hoof (L) := Root - (0.0, 0.0, Len)
                    + (At_Root + Normalize (Hand - At_Root) * (Len / 0.9 * 0.97) - (Root - (0.0, 0.0, Len))) * Hold;
               end;
            else
               P.Hoof (L) := Root - (0.0, 0.0, Len);
            end if;
         end;
      end loop;
      return P;
   end Deer_Across;

   function Age_Of (I : Positive) return Float is (Serfs (I).G.Age);

   procedure Restyle (I : Positive; O : Outfit; G : Genome) is
   begin
      if I <= N_Serfs then
         if Serfs (I).G.Age /= G.Age then
            Serfs (I).G := G;
            Set_Gait (Serfs (I), First => False);
         end if;
         Restyle (I, O);
      end if;
   end Restyle;

   procedure Restyle (I : Positive; O : Outfit) is
      Skin : Skin_Pixels;
   begin
      if I <= N_Serfs then
         declare
            S : Serf renames Serfs (I);
         begin
            S.O := O;
            Castle.Figures.Free_Look (S.Slot);
            if S.Vox > 0 then
               Castle.Figures.Free_Voxel_Look (S.Vox);
            end if;
            Build (S.G, O, S.R, Skin, Sword => not S.Driven);
            S.Slot := Castle.Figures.New_Look (S.R, Skin);
            S.Vox := Voxel_Look_Of (S.R, Skin);
         end;
      end if;
   end Restyle;

   procedure Clear is
   begin
      for I in 1 .. N_Serfs loop
         if Serfs (I).Used then
            Castle.Figures.Free_Look (Serfs (I).Slot);
            if Serfs (I).Vox > 0 then
               Castle.Figures.Free_Voxel_Look (Serfs (I).Vox);
            end if;
            Serfs (I).Used := False;
         end if;
      end loop;
      N_Serfs := 0;
   end Clear;

   procedure Update (Dt : Float; Eye : Vec3) is
   begin
      for I in 1 .. N_Serfs loop
         if Serfs (I).Used and then Dt > 0.0 then
            Animate (Serfs (I), Float'Min (Dt, 0.25), Eye);
         elsif Serfs (I).Used and then Serfs (I).Clock = 0.0
           and then (Serfs (I).Tools.Work.Kind /= EQ.Free or else Serfs (I).Bowl or else Serfs (I).Sip >= 0.0
                     or else Serfs (I).Lead or else Serfs (I).Talk_Phase >= 0.0
                     or else Serfs (I).At_Shafts or else Serfs (I).At_Rail or else Serfs (I).Hive.Action /= No_Hive_Work
                     or else Serfs (I).Rod.Action /= No_Fishing
                     or else Drawing_Bow (Serfs (I))
                     or else (Serfs (I).Driven and then Serfs (I).Motion in Lie | Sleep)
                     or else Serfs (I).On_Ladder >= 0.0 or else Serfs (I).Hoist >= 0.0 or else Serfs (I).Rung_Up > 0.0
                     or else Serfs (I).Stage.Rungs > 0
                     or else Braced (Serfs (I)) or else Deer_Back (Serfs (I))
                     or else Serfs (I).Building.Kind /= CW.No_Work
                     or else Serfs (I).Cutting.Kind /= CW.No_Cut or else At_Spade (Serfs (I)))
         then
            --  Resolve a newly loaded pose once, even in a paused game.
            Animate (Serfs (I), 1.0 / 60.0, Eye);
         end if;
      end loop;
   end Update;

   procedure Ride (I : Positive; Saddle : Frame; Ground : Vec3; Down : Float) is
      S : Serf renames Serfs (I);
      R : Rig renames S.R;
      Up : constant Vec3 := (0.0, 0.0, 1.0);
      H : constant Float := Heading_Of (Saddle.Y, 0.0);
      Face : constant Vec3 := (Cos (H), Sin (H), 0.0);
      Sideways : constant Vec3 := (Sin (H), -Cos (H), 0.0);
      Land : constant Pose := Standing (R, Ground, H);
      Swing : constant Float := Smooth (Clamp (Down / 0.58, 0.0, 1.0));
      Slide : constant Float := Smooth (Clamp ((Down - 0.34) / 0.48, 0.0, 1.0));
      Drop : constant Float := Smooth (Clamp ((Down - 0.57) / 0.43, 0.0, 1.0));
      Seat : constant Vec3 := Saddle.O + Up * (0.113 + 0.055 * Sin (Pi * Swing)) - Sideways * (0.57 * Slide);
      P : Pose renames S.P;
   begin
      S.Rod.Action := No_Fishing;
      S.Up := 0.0;
      P := Land;
      P.Pelvis := Seat + (Land.Pelvis - Seat) * Drop;
      P.Lean := 0.045 * (1.0 - Drop) + 0.24 * Sin (Pi * Swing);
      P.Bend := 0.055 * (1.0 - Drop);
      P.Look_Pitch := -0.08 + 0.18 * Sin (Pi * Down);
      P.Knee_Out := 0.82 * (1.0 - Slide);
      P.At_Palm := True;
      for Sd in Side loop
         declare
            Sign : constant Float := Out_Of (Sd);
            Boot : Vec3 := Saddle.O + Sideways * (Sign * 0.37) + Face * 0.13
              - Up * (0.76 * (R.Thigh + R.Shin) - 0.11);
         begin
            if Sd = Right then
               --  Lift the far boot over the croup before sliding down.
               Boot := Boot - Sideways * (0.78 * Swing) - Face * (0.47 * Float'Min (1.0, R.Height / 1.7) * Sin (Pi * Swing))
                 + Up * (0.70 * Float'Min (1.0, R.Height / 1.7) * Sin (Pi * Swing));
            else
               Boot := Boot - Sideways * (0.25 * Slide);
            end if;
            P.Foot (Sd) := Boot + (Land.Foot (Sd) - Boot) * Drop;
            P.Foot_Heading (Sd) := H - Sign * 0.20 * (1.0 - Drop);
            P.Reach (Sd) := True;
            P.Elbows (Sd) := 0.65;
            P.Hand (Sd) := P.Pelvis + Face * (R.Height * (0.205 - 0.145 * Drop))
              + Sideways * (Sign * (0.09 + 0.15 * Drop))
              + Up * (R.Height * (0.135 - 0.17 * Drop));
         end;
      end loop;
   end Ride;

   --  Asleep it lies on its side, a little curled up (John, 2026-11-12:
   --  "have serfs sleep on their side"): which side is its own, from its seed.
   --  (told to face something as it sleeps, it lies on the side that turns
   --  its belly that way: lying back from the way it faced, on its right
   --  side its belly is to what was its right)
   function Lies_On (S : Serf) return Side is
      H : constant Float := S1.Value (S.Heading);
      R : constant Vec3 := S3.Value (S.Root);
   begin
      if S.Faces then
         return (if Sin (H) * (S.Faces_P.X - R.X) - Cos (H) * (S.Faces_P.Y - R.Y) > 0.0 then Right else Left);
      end if;
      return (if Hash01 (S, 11, 0) < 0.5 then Left else Right);
   end Lies_On;

   procedure Lie_Facing (I : Positive; On : Boolean; P : Vec3 := (0.0, 0.0, 0.0);
                         Pallet_Top : Float := -1.0; Tuck_M : Float := 0.0) is
   begin
      --  Keep the sleeper on the same shoulder as they rise. Changing
      --  from the fire-facing side to their usual side mid-roll flips
      --  both knees and the cloak before the first step.
      if I <= N_Serfs and then (Serfs (I).Motion = Sleep or else Lies (I) < 0.01) then
         Serfs (I).Faces := On;
         Serfs (I).Faces_P := P;
         Serfs (I).Bed_Surface := Pallet_Top;
         Serfs (I).Bed_Tuck := Tuck_M;
      end if;
   end Lie_Facing;

   --  The pose it is drawn in: as animated; asleep (Side_W), with its legs
   --  drawn up (the upper one further), its arms folded before its chest,
   --  its back and its neck a little bent.
   function Posed (S : Serf) return Pose is
      W : constant Float := Clamp (S1.Value (S.Side_W), 0.0, 1.0);
      P : Pose := S.P;
   begin
      if W < 0.01 then
         return P;
      end if;
      declare
         Fw : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
      begin
         for Sd in Side loop
            declare
               Upper : constant Boolean := Sd /= Lies_On (S);
            begin
               P.Foot (Sd) := P.Foot (Sd)
                 + (Fw * (if Upper then 0.32 else 0.22) + (0.0, 0.0, (if Upper then 0.25 else 0.14))) * W;
               P.Reach (Sd) := P.Reach (Sd) and then W < 0.5;
               --  (the upper arm across its chest, the hand down before it: it lies under its cloak)
               P.Swing (Sd) := P.Swing (Sd) + ((if Upper then 0.45 else 0.6) - P.Swing (Sd)) * W;
               P.Elbow (Sd) := P.Elbow (Sd) + ((if Upper then 1.4 else 2.1) - P.Elbow (Sd)) * W;
               P.Spread (Sd) := P.Spread (Sd) + ((if Upper then -0.55 else 0.04) - P.Spread (Sd)) * W;
            end;
         end loop;
         P.Bend := P.Bend + (0.2 - P.Bend) * W;
         P.Look_Pitch := P.Look_Pitch + (0.25 - P.Look_Pitch) * W;
         P.Look_Yaw := P.Look_Yaw * (1.0 - W);
         P.Twist := P.Twist * (1.0 - W);
      end;
      return P;
   end Posed;

   --  The mattress spans a slope. The ground beneath the feet can
   --  be two rows below its surface. Translate after the roll so the
   --  rise changes neither heading nor the length of the body.
   function Bed_Rise (S : Serf) return Float is
     (Clamp (S.Bed_Surface - S.Ground, 0.0, 0.60) * Clamp (S1.Value (S.Lie_W), 0.0, 1.0));

   --  Lying down (Lie_W): the whole body tipped back about a line on the
   --  ground behind its heels, so that it ends on its back, its head where
   --  the way it faced was behind it; and asleep (Side_W) rolled onto its
   --  side as it goes down, that shoulder and hip on the ground.
   procedure Lay_Down (S : Serf; F : in out Frames) is
      W : constant Float := Float'Min (1.0, Float'Max (0.0, S1.Value (S.Lie_W)));
   begin
      if W < 0.01 then
         return;
      end if;
      declare
         H     : constant Float := S1.Value (S.Heading);
         Fw    : constant Vec3 := (Cos (H), Sin (H), 0.0);
         Rt    : constant Vec3 := (Sin (H), -Cos (H), 0.0);
         Root  : constant Vec3 := S3.Value (S.Root);
         Pivot : constant Vec3 := (Root.X, Root.Y, S.Ground + 0.03) - Fw * 0.15;
         A     : constant Float := W * Pi / 2.0;
         --  the roll: about the line of its spine as it lies (0.15 m over
         --  the pivot's ground), toward the side it sleeps on; and up, so
         --  that the lower shoulder rests on the ground
         Spine : constant Vec3 := Pivot + (0.0, 0.0, 0.15);
         Along_It : constant Vec3 := Fw * (-1.0);
         Ws    : constant Float := Float'Min (W, Clamp (S1.Value (S.Side_W), 0.0, 1.0));
         Roll  : constant Float := (if Lies_On (S) = Right then -1.0 else 1.0) * Ws * Pi / 2.0;
         Half  : constant Float := abs S.R.Joint (Upper_Arm_L).X + 0.05;       --  half its width at the shoulders
         Lift  : constant Vec3 :=
           (0.0, 0.0, Bed_Rise (S) + Ws * Float'Max (0.0, Half - 0.16)) + Fw * (S.Bed_Tuck * W);
      begin
         for B in F'Range loop
            F (B) := (X => Rotate (F (B).X, Rt, A), Y => Rotate (F (B).Y, Rt, A), Z => Rotate (F (B).Z, Rt, A),
                      O => Pivot + Rotate (F (B).O - Pivot, Rt, A));
            F (B) := (X => Rotate (F (B).X, Along_It, Roll), Y => Rotate (F (B).Y, Along_It, Roll),
                      Z => Rotate (F (B).Z, Along_It, Roll),
                      O => Spine + Rotate (F (B).O - Spine, Along_It, Roll) + Lift);
         end loop;
      end;
   end Lay_Down;

   function Cloak_Of (I : Positive) return RGB is
     (if I <= N_Serfs then Serfs (I).R.Cloak else (0.3, 0.3, 0.3));
   function Height_Of (I : Positive) return Float is (if I <= N_Serfs then Serfs (I).R.Height else 1.7);

   function Lies (I : Positive) return Float is
     (if I <= N_Serfs then Clamp (S1.Value (Serfs (I).Lie_W), 0.0, 1.0) else 0.0);

   procedure Lying_Frame (I : Positive; Hips, Along, Belly : out Vec3) is
      F : Frames;
   begin
      Hips := (0.0, 0.0, 0.0);
      Along := (1.0, 0.0, 0.0);
      Belly := (0.0, 1.0, 0.0);
      if I > N_Serfs then
         return;
      end if;
      declare
         S  : Serf renames Serfs (I);
         H  : constant Float := S1.Value (S.Heading);
         Up : Vec3;
         Fy : Vec3;
      begin
         Solve (S.R, Posed (S), F);
         Lay_Down (S, F);
         Hips := (F (Pelvis).O.X, F (Pelvis).O.Y, S.Ground + Bed_Rise (S));
         Up := Flat (F (Chest).O - F (Pelvis).O);
         Along := (if Len (Up) > 0.02 then Up * (1.0 / Len (Up)) else (-Cos (H), -Sin (H), 0.0));
         --  (its belly's way, square to the way it lies)
         Fy := Flat (F (Chest).Y);
         Fy := Fy - Along * Dot (Fy, Along);
         Belly := (if Len (Fy) > 0.05 then Fy * (1.0 / Len (Fy)) else (-Along.Y, Along.X, 0.0));
         Hips := Turned (S, Hips);
         Along := Turned_Way (S, Along);
         Belly := Turned_Way (S, Belly);
      end;
   end Lying_Frame;

   --  A frame T of the way from A to B (eased), its axes kept square.
   function Between (A, B : Frame; T : Float) return Frame is
      U  : constant Float := Smooth (Clamp (T, 0.0, 1.0));
      Z  : constant Vec3 := Normalize (A.Z + (B.Z - A.Z) * U);
      Y0 : constant Vec3 := A.Y + (B.Y - A.Y) * U;
      Y1 : constant Vec3 := Y0 - Z * Dot (Y0, Z);
      Y  : constant Vec3 := (if Dot (Y1, Y1) > 1.0E-6 then Normalize (Y1) else Normalize (Cross (Z, A.X)));
   begin
      return (X => Cross (Y, Z), Y => Y, Z => Z, O => A.O + (B.O - A.O) * U);
   end Between;

   --  The axe in the hands, from the body's frames F as they are drawn: its end in the hand that holds
   --  it there (Axe_Grip's off hand with the low chop, else the dominant one), the haft from it through
   --  the other; its bit (+Y) turned forward and down, as it was, or (Axe_Edge, with the low chop) its edge
   --  leading the swing: the way the axe's head goes round the body as the stroke sweeps it from out
   --  behind the dominant side across the front.
   function Axe_In_Hand (S : Serf; F : Frames) return Frame is
      Dom  : constant Side := S.G.Hand;
      H    : constant Float := S.P.Heading;
      Fw   : constant Vec3 := (Cos (H), Sin (H), 0.0);
      Up   : constant Vec3 := (0.0, 0.0, 1.0);
      End_Hand : constant Side := (if Axe_Grip and then Head_Kept then Other (Dom) else Dom);
      A    : constant Vec3 := Palm_Of (F, End_Hand);
      D    : constant Vec3 := Palm_Of (F, Other (End_Hand)) - A;
      Zh   : constant Vec3 :=
        (if Len (D) > 0.03 then D * (1.0 / Len (D)) else F (Fore_Bone (End_Hand)).Z * (-1.0));
      O    : constant Vec3 := A - Zh * 0.05;
      Head_At : constant Vec3 := O + Zh * Castle.Props.Axe_Head_M;
      Round : constant Vec3 := Cross (Up, Head_At - F (Pelvis).O) * Out_Of (Dom);
      Yh0  : constant Vec3 :=
        (if S.Cutting.Kind /= CW.No_Cut then Axe_Face (Zh, Dom, S.Cutting.Kind)
         elsif Axe_Edge and then Head_Kept and then Dot (Round, Round) > 1.0E-4 then Round else Fw * 0.5 - Up);
      Yh1  : constant Vec3 := Yh0 - Zh * Dot (Yh0, Zh);
      Yh   : constant Vec3 := (if Dot (Yh1, Yh1) > 1.0E-6 then Normalize (Yh1) else Fw);
   begin
      return (X => Cross (Yh, Zh), Y => Yh, Z => Zh, O => O);
   end Axe_In_Hand;

   function Axe_Held (I : Positive; F : Frames) return Frame is (Axe_In_Hand (Serfs (I), F));

   --  A job can change before a worker has returned the tool.
   function Equipped (S : Serf) return Job_Kind is
     (if not S.Tools.Issued then S.O.Job
      elsif S.Tools.Gear (EQ.Axe) and then not
        (S.Tools.Work.Kind in EQ.Return_Tool | EQ.Hang_Tool and then S.Tools.Work.Which = EQ.Axe) then Forester
      elsif S.Tools.Gear (EQ.Bow) and then not
        (S.Tools.Work.Kind in EQ.Return_Tool | EQ.Hang_Tool and then S.Tools.Work.Which = EQ.Bow) then Hunter
      else Idle);

   function Shovel_Axis (S : Serf; F : Frames) return Vec3 is
      D : constant Vec3 := Palm_Of (F, Other (S.G.Hand)) - Palm_Of (F, S.G.Hand);
   begin
      return (if Dig_Held and then Len (S.Dig_Dir) > 0.5 then Turned_Way (S, S.Dig_Dir)
              elsif Len (D) > 0.03 then Normalize (D) else (0.0, 0.0, 1.0));
   end Shovel_Axis;

   --  One hand at the balance point between patches. Tip the blade
   --  behind the boot, edge-on to the leg. The exchange pose owns the
   --  tool during a return, including the last frame before release.
   function Carry_Spade (S : Serf) return Boolean is
     (S.Tools.Issued and then S.Tools.Gear (EQ.Shovel) and then S.Tools.Work.Kind = EQ.Free
      and then S.G.Age >= Working_Age and then S.Motion in Walk | Stand and then S.Rod.Action = No_Fishing);

   function Spade_Frame (S : Serf; F : Frames) return Frame is
      H : constant Float := S.P.Heading;
      Forward : constant Vec3 := (Cos (H), Sin (H), 0.0);
      Z : constant Vec3 := Shovel_Axis (S, F);
      Y0 : constant Vec3 := Forward - Z * Dot (Forward, Z);
      Y : constant Vec3 := (if Dot (Y0, Y0) > 1.0E-6 then Normalize (Y0) else Forward);
   begin
      if At_Spade (S) then
         return Spade_At (Palm_Of (F, Other (S.G.Hand)) - Z * Castle.Props.Shovel_Bar_M, Z);
      elsif Carry_Spade (S) then
         declare
            Across : constant Vec3 := (Sin (H), -Cos (H), 0.0);
            Palm : constant Vec3 := Palm_Of (F, S.G.Hand);
            Along : constant Vec3 := Normalize (Forward - Across * (0.14 * Out_Of (S.G.Hand)));
            --  Lower the handle as the hand drops on the last crouch.
            Rise : constant Float := Clamp ((Palm.Z - S.Ground - 0.14) / Castle.Props.Shovel_Carry_M, -0.5, 0.52);
            Shaft : constant Vec3 := Along * Sqrt (1.0 - Rise * Rise) + (0.0, 0.0, Rise);
            Blade : constant Vec3 := Normalize (Cross (Across, Shaft));
         begin
            return (Blade, Cross (Shaft, Blade), Shaft, Palm - Shaft * Castle.Props.Shovel_Carry_M);
         end;
      end if;
      return (Cross (Y, Z), Y, Z, Palm_Of (F, S.G.Hand) - Z * Dig_Low);
   end Spade_Frame;

   function Shovel_Held (I : Positive; F : Frames) return Frame is (Spade_Frame (Serfs (I), F));

   function Bow_Angle (S : Serf) return Float is
     (0.35 + (0.5 * Pi - 0.35) * (if S.Work = Aim then Smooth (Clamp (S1.Value (S.Work_W), 0.0, 1.0)) else 0.0));

   procedure Show_Body (S : Serf; F : Frames; H : Float) is separate;
   function Axe_Bit (Tool : Frame) return Vec3 is
     (Tool.O + Tool.Z * Castle.Props.Axe_Head_M + Tool.Y * Castle.Props.Axe_Bit_M);

   --  Use the underside of the same worn swaths as the bed. The iron
   --  slips under the mat, carries it, then slides out against the floor.
   procedure Scoop (Blade : Frame; Phase : Float; Hauling : Boolean) is
      function Sweep (A, B : Float) return Float is
        (Smooth (Clamp ((Phase - A) / (B - A), 0.0, 1.0)));
      Full : constant Float := Sweep (0.20, 0.37) - (if Hauling then 0.0 else Sweep (0.72, 0.82));
   begin
      if Hauling and then Full > 0.005 then
         --  Gather from the iron edge towards the socket, then keep
         --  this same load for the walk out through the open stall.
         declare
            Load : Frame := On_Blade (Blade);
         begin
            Load.O := Load.O - Load.Y * (0.11 * (1.0 - Full));
            Load.Y := Load.Y * Full;
            Load.Z := Load.Z * Full;
            Castle.Props.Put_In (Castle.Props.Muck_Clump, Load);
         end;
      elsif Full > 0.005 then
         Castle.Props.Spread_Litter
           ((Blade.X * (-0.10), Blade.Z * (0.10 * Full), Blade.Y * (1.08 * Full),
             Blade.O + Blade.Y * 0.012 + Blade.Z * (0.125 * Full)), Wear => 5);
      end if;
   end Scoop;

   --  The tool of its job, from the body's frames F as they are drawn (see
   --  the spec).  Stowed, the axe hangs head up behind the hip of the
   --  dominant side, its bit flat to the body and turned inward, its haft
   --  down and a little out; the bow lies flat across the back, its upper
   --  limb over the off shoulder.  In the hands, the axe's haft runs from
   --  the dominant hand through the other, its bit leading the stroke; the
   --  bow is in the off hand, carried level while stalking and stood
   --  upright to shoot, its string drawn to the other hand with an arrow
   --  on it.
   procedure Show_Tool (S : Serf; F : Frames) is
      T    : constant Float := Clamp (S1.Value (S.Tool_W), 0.0, 1.0);
      Dom  : constant Side := S.G.Hand;
      Off  : constant Side := Other (Dom);
      Sd   : constant Float := Out_Of (Dom);
      Hips : Box renames S.R.Boxes (1);
      Ribs : Box renames S.R.Boxes (2);
      Out_Px : constant Float := (if S.O.Winter then Cloak_Px else 0.0);
      H    : constant Float := S.P.Heading;
      Fw   : constant Vec3 := (Cos (H), Sin (H), 0.0);
      Rt   : constant Vec3 := (Sin (H), -Cos (H), 0.0);
      Up   : constant Vec3 := (0.0, 0.0, 1.0);
      function Palm (Sd : Side) return Vec3 is (F (Hand_Bone (Sd)).O - F (Hand_Bone (Sd)).Z * Px);
   begin
      --  a shovel in the hands, digging (Shovels; a child is never driven to dig: it carries no tools),
      --  the haft from the dominant hand through the other, its blade's face forward
      if Carry_Spade (S) or else S1.Value (S.Shovel_W) > 0.01 then
         declare
            Blade : constant Frame := Spade_Frame (S, F);
         begin
            Castle.Props.Put_In (Castle.Props.Shovel, Blade);
            if At_Spade (S) then
               if S.Muck_Stall >= 0.0 then
                  Scoop (Blade, S.Muck_Stall, S.Dressing = Lift_Bedding);
               elsif S.Has_Soil then
                  Castle.Props.Put_In ((if S.Dressing in Cast_Muck | Tip_Heap
                                        then Castle.Props.Muck_Clump else Castle.Props.Spadeful),
                                       (Turned_Way (S, S.Soil.X), Turned_Way (S, S.Soil.Y), Turned_Way (S, S.Soil.Z),
                                        Turned (S, S.Soil.O)));
               elsif S.Dressing = Carry_Muck
                 or else (S.Dressing in Fill_Spade | Recover_Muck and then S.Dig_Phase >= Muck_Taken)
                 or else (S.Dressing = Cast_Muck and then S.Dig_Phase <= Muck_Release)
                 or else (S.Dressing = Tip_Heap and then S.Dig_Phase <= Heap_Release)
               then
                  Castle.Props.Put_In (Castle.Props.Muck_Clump, On_Blade (Blade));
               end if;
            end if;
         end;
      elsif S.Tools.Issued and then S.Tools.Gear (EQ.Shovel) and then S.G.Age >= Working_Age
        and then S.Tools.Work.Kind not in EQ.Hang_Tool | EQ.Return_Tool
      then
         --  Both hands busy, for example at a meal or carrying earth.
         declare
            P : Frame renames F (Pelvis);
            Shaft : constant Vec3 := P.Z * 0.8 + P.Y * 0.6;
            End_At : constant Vec3 := P.O + P.X * (Sd * 0.24) - P.Y * 0.13 - Shaft * 0.50;
         begin
            Castle.Props.Put_In (Castle.Props.Shovel, (P.X, Cross (Shaft, P.X), Shaft, End_At));
         end;
      end if;
      if S.G.Age < Working_Age then
         return;
      end if;
      case Equipped (S) is
         when Forester =>
            declare
               P    : Frame renames F (Pelvis);
               Zs   : constant Vec3 := Normalize (P.Z - P.X * (Sd * 0.2) + P.Y * 0.1);
               Ys0  : constant Vec3 := P.X * (-Sd);
               Ys   : constant Vec3 := Normalize (Ys0 - Zs * Dot (Ys0, Zs));
               Head : constant Vec3 :=
                 Place (P, (Sd * (0.5 * Hips.Size.X - 1.2), Hips.Lo.Y - 1.0 - Out_Px, Hips.Lo.Z + Hips.Size.Z - 1.0));
               Stow : constant Frame :=
                 (X => Cross (Ys, Zs), Y => Ys, Z => Zs, O => Head - Zs * Castle.Props.Axe_Head_M);
            begin
               if T < 0.01 then
                  Castle.Props.Put_In (Castle.Props.Axe, Stow);
               else
                  Castle.Props.Put_In (Castle.Props.Axe, Between (Stow, Axe_In_Hand (S, F), T));
               end if;
            end;
         when Hunter =>
            declare
               C    : Frame renames F (Chest);
               Zs   : constant Vec3 := Normalize (C.Z * 0.82 - C.X * (Sd * 0.57));
               Xs   : constant Vec3 := C.Y * (-1.0);
               Ys   : constant Vec3 := Cross (Zs, Xs);
               Mid  : constant Vec3 := Place (C, (0.0, Ribs.Lo.Y - 0.9 - Out_Px, Ribs.Lo.Z + 0.5 * Ribs.Size.Z));
               Slung : constant Frame :=
                 (X => Xs, Y => Ys, Z => Zs, O => Mid + Ys * (0.5 * Castle.Props.Bow_Brace_M));
               --  with a load across the shoulders (a deer brought home) it is
               --  let down level across the small of the back, under the load
               Zl   : constant Vec3 := C.X * (-Sd);
               Yl   : constant Vec3 := Cross (Zl, Xs);
               Low  : constant Frame :=
                 (X => Xs, Y => Yl, Z => Zl,
                  O => Place (C, (0.0, Ribs.Lo.Y - 0.9 - Out_Px, Ribs.Lo.Z + 0.15 * Ribs.Size.Z))
                       + Yl * (0.5 * Castle.Props.Bow_Brace_M));
               Stow : constant Frame := Between (Slung, Low, S1.Value (S.Log_W));
               --  the quiver: on the belt behind the hip of the drawing hand,
               --  leaning out to that side, the arrows' ends up by the elbow
               --  (seated, it is swung up along the belt, clear of the seat)
               P    : Frame renames F (Pelvis);
               Sat  : constant Float :=
                 (if S.Work = Sit_Eat then Smooth (Clamp (S1.Value (S.Work_W), 0.0, 1.0)) else 0.0);
               Tilt : constant Float := Quiver_Tilt + (Quiver_Sat - Quiver_Tilt) * Sat;
               Zq   : constant Vec3 := Normalize (P.Z * Cos (Tilt) + P.X * (Sd * Sin (Tilt)) - P.Y * 0.12);
               Yq   : constant Vec3 := Normalize (P.Y - Zq * Dot (P.Y, Zq));
               Mouth : constant Vec3 :=
                 Place (P, (Sd * (0.5 * Hips.Size.X - 0.2), Hips.Lo.Y - 1.4 - Out_Px, Hips.Lo.Z + Hips.Size.Z + 0.6));
            begin
               Castle.Props.Put_In
                 (Castle.Props.Quiver,
                  (X => Cross (Yq, Zq), Y => Yq, Z => Zq, O => Mouth - Zq * Castle.Props.Quiver_Mouth_M));
               if T < 0.01 then
                  Castle.Props.Put_Bow (Stow);
               else
                  declare
                     Aim_W : constant Float :=
                       (if S.Work = Aim then Smooth (Clamp (S1.Value (S.Work_W), 0.0, 1.0)) else 0.0);
                     Th    : constant Float := Bow_Angle (S);   --  level at the side, upright to shoot
                     In_Hand : constant Frame :=
                       (X => Rt, Y => Fw * Sin (Th) - Up * Cos (Th), Z => Fw * Cos (Th) + Up * Sin (Th), O => Palm (Off));
                     G     : constant Frame := Between (Stow, In_Hand, T);
                     Draw  : constant Float :=
                       (if S.Motion = Aim then T * Smooth (Clamp ((Aim_W - 0.4) / 0.55, 0.0, 1.0)) else 0.0);
                  begin
                     if Draw > 0.01 then
                        declare
                           Rest : constant Vec3 := Castle.Props.Bow_Rest (G);
                           Nock : constant Vec3 := Rest + (Palm (Dom) - Rest) * Draw;
                           Dir  : constant Vec3 := Normalize (G.O - Nock);
                           Ax0  : constant Vec3 := Rt - Dir * Dot (Rt, Dir);
                           Ax   : constant Vec3 := Normalize (Ax0);
                        begin
                           Castle.Props.Put_Bow (G, Held => True, Nock => Nock);
                           if Draw > 0.3 then          --  the arrow on the string, its point past the grip
                              Castle.Props.Put_In (Castle.Props.Arrow,
                                                   (X => Ax, Y => Cross (Dir * (-1.0), Ax), Z => Dir * (-1.0), O => Nock));
                           end if;
                        end;
                     else
                        Castle.Props.Put_Bow (G);
                     end if;
                  end;
               end if;
            end;
         when others =>
            null;
      end case;
   end Show_Tool;

   procedure Show_Line (S : Serf; Free : Vec3; Heading : Float) is
      V : Rod_Visit renames S.Rod;
      Right_Handed : constant Boolean := S.G.Hand = Right;
      Still : constant Float := (if V.Action = Carry_Rod then S.P.Swing (Other (S.G.Hand)) * 0.35 else 0.0);
   begin
      if V.Action /= Give_Catch or else V.Phase <= 0.38 then
         FT.Put_Lake_Catch (Free, Heading, Right_Handed, V.Lake, Still);
         return;
      end if;

      --  Slide one fish off the line, turn it to the iron, then
      --  draw back with the rest. Keep the lip attached while the
      --  hand withdraws, up to the tick that fills this hook.
      FT.Put_Lake_Catch (Free, Heading, Right_Handed, V.Lake - 1);
      declare
         Up : constant Vec3 := (0.0, 0.0, 1.0);
         Lip : constant Frame := FT.On_Lake_Line (Free, Heading, Right_Handed, V.Lake);
         U : constant Float := Smooth (Clamp ((V.Phase - 0.38) / (Catch_Transfer - 0.38), 0.0, 1.0));
         A : constant Float := Heading_Of (Lip.X, Heading);
         B : constant Float := Unwrap (Heading_Of (Turned_Way (S, V.Rack.X), A), A);
         Yaw : constant Float := A + (B - A) * U;
         X : constant Vec3 := Vec3'(Cos (Yaw), Sin (Yaw), 0.0) * Lip.Z.Z;
         Point : constant Vec3 := Lip.O + (Turned (S, V.Rack.O) - Lip.O) * U + Up * (0.22 * U * (1.0 - U));
      begin
         Castle.Hut_Fittings.Put_Fish ((X, Cross (Up, X), Lip.Z, Point));
      end;
   end Show_Line;

   procedure Show_Rod (S : Serf; F : Frames; Heading : Float) is
      V : Rod_Visit renames S.Rod;
      Hand : constant Vec3 := Palm_Of (F, S.G.Hand);
      Off : constant Side := Other (S.G.Hand);
      Free : constant Vec3 := Palm_Of (F, Off);
   begin
      case V.Action is
         when No_Fishing => null;
         when Take_Rod | Return_Rod =>
            if Rod_In_Hand (V.Action, V.Phase) then
               declare
                  Rack : constant Frame := (Turned_Way (S, V.Rack.X), Turned_Way (S, V.Rack.Y),
                                            Turned_Way (S, V.Rack.Z), Turned (S, V.Rack.O));
                  Along : constant Float :=
                    Heading_Of ((if FT.On_Floor (Rack) then Rack.Z else Rack.X * Out_Of (S.G.Hand)), Heading);
                  Turn : constant Float := Smooth (Clamp ((Taken (V) - 0.80) / 0.20, 0.0, 1.0));
               begin
                  FT.Put_Transfer (Rack, V.Which, Hand, Along + (Unwrap (Heading, Along) - Along) * Turn, Taken (V));
                  if V.Lake > 0 then
                     Castle.Hut_Fittings.Put_Loose
                       (Turned (S, V.Target), V.Lake, Free, Heading, S.G.Hand = Right, Taken (V));
                  end if;
               end;
            end if;
         when Cast_Line | Hold_Line | Retrieve_Line =>
            if V.Action = Retrieve_Line and then V.Has_Catch then
               FT.Put_Landing (Hand, Free, Turned (S, V.Target), Heading, V.Phase, V.Phase >= Catch_Hooked,
                               Lake => V.Lake, Right_Handed => S.G.Hand = Right);
            else
               FT.Put_Fishing (Hand, Turned (S, V.Target), Heading, Cast (V));
            end if;
         when Carry_Rod | Give_Catch =>
            FT.Put_Carried (Hand, Heading, V.Rise);
            if V.Lake > 0 then
               Show_Line (S, Free, Heading);
            elsif V.Action = Carry_Rod and then V.Has_Catch then
               FT.Put_Catch (Free, Heading, Clamp (S.P.Swing (Off) * 0.5, -0.18, 0.18));
            elsif V.Action = Give_Catch and then V.Phase < Catch_Transfer then
               FT.Put_Catch (Free, Heading);
            end if;
      end case;
   end Show_Rod;

   --  Pull on the carrying loops while the roll is beyond arm's
   --  length. The loops fold back against the binding as the palms
   --  come underneath. Both ends follow the rotating bundle.
   procedure Show_Pack_Loops (S : Serf; F : Frames) is
      B : Frame renames S.Bundle;
      Take : constant Float := Smooth (Clamp ((1.0 - S.Rail_Phase) / 0.08, 0.0, 1.0))
        * Smooth (Clamp ((S.Rail_Phase - 0.50) / 0.13, 0.0, 1.0));
      Edge : constant Float := Clamp (Dot (S.Target - B.O, B.Y), -S.Grip_Half, S.Grip_Half);
   begin
      for Sd in Side loop
         declare
            Band : constant Vec3 := B.O + B.X * (if Sd = S.G.Hand then 0.19 else -0.19);
            Root : constant Vec3 := Band + B.Y * (0.8 * Edge) + B.Z * 0.06;
            Pull : constant Vec3 := Root + (Palm_Of (F, Sd) - Root) * Take;
         begin
            Castle.Props.Put_Stretched (Castle.Props.Lead_Rope, Root - B.X * 0.065, Pull);
            Castle.Props.Put_Stretched (Castle.Props.Lead_Rope, Root + B.X * 0.065, Pull);
         end;
      end loop;
   end Show_Pack_Loops;

   procedure Submit is
      F : Frames;

      procedure Pass (Lead, Receiver : Positive) is
      begin
         if Serfs (Lead).Building.Progress >= 0.30 then
            Castle.Props.Put_In
              (Castle.Props.Straw_Bunch,
               Castle.Wrights.Passed_Thatch (Serfs (Lead).Last_F, Heading (Lead) + Serfs (Lead).P.Twist,
                                              Serfs (Receiver).Last_F, Heading (Receiver),
                                              Serfs (Receiver).Building.Progress));
         end if;
      end Pass;
   begin
      Castle.Figures.Begin_Frame;
      for I in 1 .. N_Serfs loop
         declare
            S : Serf renames Serfs (I);
         begin
            if S.Used then
               Solve (S.R, Posed (S), F);
               Lay_Down (S, F);
               if S.Up > 0.005 or else S.On_Ladder >= 0.0 then   --  even the first few millimetres
                  for B in Bone loop
                     F (B).O := F (B).O + (0.0, 0.0, S.Up);
                  end loop;
               end if;
               S.Last_Home := F;
               if S.Turn_S /= 0.0 then             --  (within a building drawn turned: all of it through that turn)
                  for B in Bone loop
                     F (B) := (X => Turned_Way (S, F (B).X), Y => Turned_Way (S, F (B).Y), Z => Turned_Way (S, F (B).Z),
                               O => Turned (S, F (B).O));
                  end loop;
               end if;
               Show_Body (S, F, Heading (I));
               S.Last_F := F;
               Show_Tool (S, F);
               if S.Rod.Action /= No_Fishing and then Can_Fish (S) then
                  Show_Rod (S, F, Heading (I));
               end if;
               if S.Making_Pallet then
                  if S.Bedding < Pallet_Open then
                     Castle.Props.Put_In (Castle.Props.Sheaf, Rail_Load (I));
                  end if;
               elsif S.Bedding >= Untied then
                  Castle.Props.Spread_Litter (Rail_Load (I));
               elsif S.Bedding >= 0.0 then
                  Castle.Props.Put_In (Castle.Props.Sheaf, Rail_Load (I));
               end if;
               if S.Handling_Pack and then S.Rail_Phase in 0.50 .. 1.0 then
                  Show_Pack_Loops (S, F);
               end if;
               if S.Sip in 0.16 .. 0.94 and then S1.Value (S.Work_W) > 0.8 then
                  declare
                     L : constant Vec3 := Palm_Of (F, Left);
                     R : constant Vec3 := Palm_Of (F, Right);
                     X : constant Vec3 := Normalize (Flat (R - L));
                     Up : constant Vec3 := (0.0, 0.0, 1.0);
                     Fw : constant Vec3 := Cross (Up, X);
                     Tip : constant Float := 0.68 * Cup_Tip (S);
                     Y : constant Vec3 := Fw * Cos (Tip) + Up * Sin (Tip);
                  begin
                     Castle.Props.Put_In (Castle.Props.Drinking_Cup (S.Sip < 0.58),
                                          (X, Y, Cross (X, Y), (L + R) * 0.5));
                  end;
               end if;
               if S.Dining and then S1.Value (S.Work_W) > 0.8 then
                  declare
                     Palm : constant Vec3 := Palm_Of (F, S.G.Hand);
                     Y : constant Vec3 := Normalize (Turned (S, S.Spoon_End) - Palm);
                     X : constant Vec3 := Normalize (Cross (Y, (0.0, 0.0, 1.0)));
                  begin
                     Castle.Props.Put_In (Castle.Props.Eating_Spoon, (X, Y, Cross (X, Y), Palm));
                  end;
               end if;
               if S.Tools.Issued and then S.G.Age >= Working_Age then
                  Castle.Hand_Tools.Show (F, Heading (I), S.G.Hand, S.Tools.Work, S.Tools.Gear,
                                          S.Building.Kind /= CW.No_Work and then not Castle.Wrights.Stowed (S.Building),
                                          S.Buckets);
                  if S.Tools.Work.Kind in EQ.Rail_Stones then
                     declare
                        Work : EQ.Hand_Work renames S.Tools.Work;
                        Held : constant Frame := Castle.Hand_Tools.In_Hand (F, Heading (I), S.G.Hand, Work);
                     begin
                        for J in 1 .. Work.Amount loop
                           Castle.Props.Put_In (Castle.Props.Stone, Castle.Hand_Tools.Stone_At_Rail
                             (Held, S.Stones (J).Rest, S.Stones (J).Clear_Z, Work, J));
                        end loop;
                     end;
                  elsif S.Passing > 0 then
                     Castle.Fish_Stock.Pass (Castle.Hand_Tools.In_Hand (F, Heading (I), S.G.Hand, S.Tools.Work),
                                             S.Fish_At (1 .. S.Passing), S.Board_Z, S.Rail_Phase);
                  end if;
               end if;
               if S.Building.Kind /= CW.No_Work then
                  declare
                     Job : CW.Stroke := S.Building;
                  begin
                     if S.On_Step >= 0.0 then
                        Castle.Wrights.Show_Step
                          ((Turned_Way (S, S.Step_Base.X), Turned_Way (S, S.Step_Base.Y),
                            S.Step_Base.Z, Turned (S, S.Step_Base.O)));
                     end if;
                     Job.Target := Turned (S, Job.Target);
                     --  Whichever worker comes last has both sets of
                     --  world-space hands, with the ladder and turns.
                     if S.Passing_To > 0 then
                        if S.Passing_To < I then
                           Pass (I, S.Passing_To);
                        end if;
                     elsif S.Taking_From > 0 then
                        if S.Taking_From < I then
                           Pass (S.Taking_From, I);
                        end if;
                     elsif S.Fork.Active then
                        Castle.Wrights.Show_Fork (Fork_Of (I), Job);
                     else
                        Castle.Wrights.Show
                          (Castle.Wrights.Held (F, Heading (I), S.G.Hand, Job, On_Step => At_Eave (S)),
                           Job, S.G.Hand, Ladder_Frame (I), On_Step => At_Eave (S),
                           Loose_Straw => S.On_Step >= 0.0 and then not At_Eave (S));
                     end if;
                  end;
               end if;
               declare
                  Root : constant Vec3 := S3.Value (S.Root);
               begin
                  Castle.Figures.Add_Shadow (Turned (S, (Root.X, Root.Y, S.Ground)), 0.14 * S.R.Height + 0.05);
               end;
            end if;
         end;
      end loop;
   end Submit;

end Castle.Serfs;
