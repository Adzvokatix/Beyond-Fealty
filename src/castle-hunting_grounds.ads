with Castle.Herds;
with Castle.Math; use Castle.Math;
with Castle.Nav;

--  Read the hunt from a proposed lodge without disturbing a family.
--  On the simulation thread. Only Arrive and Observe request routes.
package Castle.Hunting_Grounds is
   type Claims is array (1 .. Castle.Herds.Max_Deer) of Boolean;
   No_Claims : constant Claims := [others => False];
   --  Live prey slots already under pursuit or aim, across all grounds.
   --  Rebuild from the workers. Omit the hunter making a recheck.

   type Verdict is
     (Huntable, Scout, No_Game, Too_Few, Fawn, Last_Doe, Claimed,
      In_Flight, At_Limit, Outside_Range, Not_Held, Square_Only, No_Approach,
      Arrived, No_Arrival, No_Exit);
   function Feedback (V : Verdict) return String;

   type Report is record
      Status : Verdict := No_Game;
      Families, Undisturbed, Depleted : Natural := 0;
      In_Reach, Fawns : Natural := 0;  --  living deer at their current feet
      Available : Natural := 0;        --  contacted families open to a hunt
      Target : Natural := 0;           --  nearest eligible live slot
      Clearing : Natural := 0;         --  nearest undisturbed site to scout
   end record;

   function Survey
     (Lodge : Vec3; Hours : Long_Float; Within : Castle.Nav.Region;
      Spare_Last : Natural; Busy : Claims := No_Claims) return Report;
   --  Use the colony's clock, held ground and Spare_Last. The hunt
   --  extends Herds.Range_M from Lodge. A clearing is a lead, never
   --  a shooting target. Contact and route checks remain with the caller.

   function Nearby_Clearing (Id : Natural; Lodge : Vec3) return Boolean;
   --  On reload only the permanent home needs to be close enough.
   --  The walk and actual deer are checked again after streaming.

   function Assess
     (K : Positive; Lodge : Vec3; Within : Castle.Nav.Region;
      Spare_Last : Natural; Busy : Claims := No_Claims) return Verdict;
   --  Check the current occupant of slot K at assignment and again
   --  before loosing. Only Huntable permits a shot.

   type Watch is record
      Status : Verdict := No_Approach;
      Feet : Vec3 := (0.0, 0.0, 0.0);
   end record;

   procedure Arrive
     (Lodge, Origin, Home : Vec3; Within : Castle.Nav.Region;
      Result : out Watch; Way : out Castle.Nav.Route; Budget : Positive := 24_000;
      Clear : access function (P : Vec3) return Boolean := null;
      Weight : Float := Castle.Nav.Heuristic_Weight);
   --  Lodge.Z is the expected ground level, Home a walkable point.
   --  Arrived gives a walk to Feet and proves a way from there to
   --  Home. A single point means already there. Otherwise Way.N = 0.
   --  Clear can exclude occupied stops not on the walking map.
   --  The budget covers all plans, both ways.
   --  With path pull enabled, Arrive and Observe can take the
   --  ordinary weight times the pull for long cross-country walks.

   procedure Observe
     (Id : Natural; Lodge, Origin : Vec3; Hours : Long_Float;
      Within : Castle.Nav.Region; Spare_Last : Natural;
      Result : out Watch; Way : out Castle.Nav.Route; Budget : Positive := 12_000;
      Weight : Float := Castle.Nav.Heuristic_Weight);
   --  Id is Survey's Clearing. Scout gives an exact walk, including
   --  the single-point route when already there. Otherwise Way.N = 0.

   function Recheck
     (Id : Natural; Lodge, Feet : Vec3; Hours : Long_Float;
      Within : Castle.Nav.Region; Spare_Last : Natural) return Verdict;
   --  Scout while this exact lookout still works. After contact, go
   --  back to the live herd and its current permissions.
end Castle.Hunting_Grounds;
