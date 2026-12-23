with Castle.Math; use Castle.Math;

--  A farmstead starts with three strips, one per course. Each further
--  group uses the same seasonal clock. Keep the survey separate from the
--  player's zones. It claims no terrain, blocks no walk or building order
--  and gives no produce. A course names a place in the rotation.
package Castle.Arable is
   Width_M  : constant := 7.0;
   Bay_M    : constant := 4.0;           --  one seed portion per 28 square metres
   Short_Bays : constant := 4;
   --  A worked metre is one stroke. Even 9 * 28 fits the saved
   --  one-byte counts for turned soil, harvest and the grass cut.
   subtype Bay_Count is Positive range 2 .. 9;
   subtype Group_Count is Positive range 1 .. 3;
   Strips_Per_Group : constant := 3;
   subtype Number is Positive range 1 .. Strips_Per_Group * Group_Count'Last;
   subtype Bearing is Natural range 0 .. 7;   --  eighth turns from east
   type Course is (Winter_Grain, Spring_Crop, Fallow);
   --  A hand turns a square metre at a time. Keep one date per
   --  sown section so a late delivery never ages with the first row.
   Metres_Across : constant := 7;
   Metres_Per_Bay : constant := 4;
   Area_Per_Bay : constant := Metres_Across * Metres_Per_Bay;
   type Crop_Kind is (Bare, Roots, Corn);
   --  Keep one whole measure for sowing. The kitchen counts loose
   --  grain by the handful, the same unit as grain from wild stalks.
   Handfuls_Per_Measure : constant := 6;
   type Yield is record
      Food, Seed, Sheaves : Natural;
   end record;
   function Per_Bay (Crop : Crop_Kind; Short : Boolean; Dressed : Boolean := False) return Yield;
   type Dates is array (1 .. Bay_Count'Last) of Natural;
   type Seedbed is record
      Turned : Natural range 0 .. Area_Per_Bay * Bay_Count'Last := 0;
      Crop   : Crop_Kind := Bare;
      Sown   : Natural range 0 .. Bay_Count'Last := 0;
      When_Sown : Dates := [others => 0];
      Reaped : Natural range 0 .. Area_Per_Bay * Bay_Count'Last := 0;
   end record;
   --  Summer is one-based. A strip cut late still belongs to the
   --  summer just past. Keep its stubble through autumn and winter.
   Drying_S : constant := 1_440;
   subtype Patch_Count is Natural range 0 .. Area_Per_Bay * Bay_Count'Last;
   type Swath is record
      Summer : Natural := 0;
      Mown   : Patch_Count := 0;
      Green  : Patch_Count := 0;  --  square metres with grass to cut
      Dry_At : Natural := 0;      --  colony second after one day's curing
      Cleared : Boolean := False;
   end record;
   type Water_Survey is array (1 .. Bay_Count'Last) of Boolean;
   type Strip is record
      Centre : Vec3;
      Way    : Bearing := 0;
      Bays   : Bay_Count := Short_Bays;
      Water  : Water_Survey := [others => False];
      Dressed : Water_Survey := [others => False];  --  one application per physical bay until harvest
      Bed    : Seedbed;
      Cut    : Swath;
      Last_Harvest : Natural := 0;    --  stubble until the next crop or regrowth
   end record;
   function Next_Bay (S : Strip) return Natural;
   --  The first section still due a dressing, or zero when complete.
   type Water_Reach is (Rainfed, Part, All_Bays);
   function Coverage (S : Strip) return Water_Reach is
     (if (for all K in 1 .. S.Bays => S.Water (K)) then All_Bays
      elsif (for some K in 1 .. S.Bays => S.Water (K)) then Part else Rainfed);
   function Length_M (S : Strip) return Float is (Bay_M * Float (S.Bays));
   --  Half the bounding square, including a little for rounding.
   function Reach_M (S : Strip) return Float is
     (if S.Way mod 2 = 0 then Length_M (S) / 2.0 else 0.354 * (Length_M (S) + Width_M));
   function Area (S : Strip) return Positive is (Area_Per_Bay * S.Bays);
   function Marked (S : Strip) return Boolean is (S.Centre.Z > 0.0);
   type Lands is array (Number) of Strip;
   type Holding is record
      Strips : Lands;
      Groups : Group_Count := 1;
      Longer : Boolean := False;    --  permit longer runs on idle ground
      --  All strips share a clock, including land added after a road
      --  displaced a strip. The crop year starts at autumn sowing.
      First : Course := Spring_Crop;
      Year  : Natural := 0;
      Retry : Natural := 0;              --  colony second after a failed survey
   end record;
   function Limit (H : Holding) return Number is (H.Groups * Strips_Per_Group);
   function Long_Layout (H : Holding) return Boolean is
     (H.Longer or else (for some S of H.Strips (1 .. Limit (H)) => Marked (S) and then S.Bays > Short_Bays));
   function Along (Way : Bearing) return Vec3;
   function Across (Way : Bearing) return Vec3;
   function Point (S : Strip; U, V : Float) return Vec3 is
     (S.Centre + Along (S.Way) * U + Across (S.Way) * V);
   function Section (S : Strip; Patch : Natural) return Positive;
   function Row_Centre (S : Strip; Patch : Natural) return Vec3;
   --  Inverse of Row_Centre, in walking order. Area (S) means outside.
   function Patch_At (S : Strip; P : Vec3) return Natural;
   function Ripe_Day (Crop : Crop_Kind; Sown : Natural) return Natural;
   function Ripe (S : Strip; Day : Natural) return Boolean;
   --  Reap one complete four-metre section before taking its produce
   --  home. Furrows cross sections, so the two walks differ.
   function Reap_Point (S : Strip; Patch : Natural) return Vec3;
   function Reap_Order (S : Strip; Patch : Natural) return Natural;
   function Crop_Year (Day : Natural) return Natural;
   function Growth (Crop : Crop_Kind; Sown, Day : Natural) return Float;
   function Cast_Point (S : Strip; Pass : Natural) return Vec3;
   function Inside (S : Strip; P : Vec3; Margin : Float := 0.0) return Boolean;
   function Overlap (A, B : Strip) return Boolean;
   function Crosses (S : Strip; A, B : Vec3; Margin : Float) return Boolean;

   function Start (Day : Natural) return Holding;
   function Phase (H : Holding; N : Number; Day : Natural) return Course;
   type Plan is (Quick_Vegetables, Spring_Grain, Autumn_Grain, Growing_Roots, Growing_Corn,
                 Missing_Seed, Wait_For_Spring, Wait_For_Autumn, Rest_Grass, Closing_Cut,
                 Curing_Hay, Gather_Hay, Stubble, Lift_Roots, Reap_Grain, Harvested);
   function Summer_No (Day : Natural) return Positive;
   function Hay_Count (S : Strip) return Natural;
   function Meadow_Work (H : Holding; N : Number; Day, Second : Natural) return Plan;
   function Needs_Cut (H : Holding; N : Number; Day : Natural) return Boolean;
   --  Demand breaks a tie only while both crops can still be sown.
   function Next_Work (C : Course; Day, Grain, Seed : Natural; Prefer_Grain : Boolean := False) return Plan;
   function Advice (Work : Plan) return String;
end Castle.Arable;
