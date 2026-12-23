with Interfaces;
with Castle.Math;    use Castle.Math;
with Castle.Hash;
with Castle.Maps;
with Castle.Deer_Habitat;
with Castle.Deer;
with Castle.Nav;

--  Deer in contact with people. Castle.Deer_Ranges keeps the original
--  population, including the groups the player can see before settling.
--  Once a group is here its members, movements and losses are saved.
--  The older stake-centred opening stays available for comparison.
--
--  Each herd has a node: where the herd is, which way it travels and how it
--  gets there.  The node grazes a while, then plans a route (Castle.Nav) to
--  another spot 15 to 30 m off and walks it. In a new world a herd
--  feeds near its own clearing. A flight can take it farther across
--  the ground held for the simulation. Each deer wanders round the node,
--  chooses a new spot a few metres from it now and then, walks (or trots,
--  if far) to it and grazes, idles or stands alert there.  A deer steps
--  over the walking map itself, a step at a time: up at most a step, down
--  at most a metre, never into water too deep to wade.
--
--  Fear: someone walking within Fear_M of a deer (a hunter stalking within
--  Stalked_M), or an arrow loosed at the herd (Scare), panics it.  One who
--  stands still frightens no herd, however near and for however long
--  (John, 2026-11-13: "a person standing still doesn't frighten a herd";
--  until then anyone within Fear_M did, walking or not, again every
--  Settle_S for as long as they stood there): not startled, and a herd in
--  flight not turned.  The herds as they were (Set_Scatter) are frightened
--  by anyone near, as they were.  The node
--  flees, 30 m or so straight away from the danger, and the herd flees
--  with it (John, 2026-11-11: "when the herd node move away and deer panic
--  they start to rubberband and swing around, they also don't mind
--  submerging themselves in water"; first rules and values, his to tune):
--    1. A deer runs with the node, locked to its own place round it: as
--       fast as it needs to keep that place and no faster than it can run,
--       never back toward the danger to find it (ahead of its place, it
--       runs on slower and is caught up).  The flight goes down the herd
--       in a chain from the deer nearest the danger: that one sets off at
--       once with the node, each next nearest Chain_S after the one before,
--       head up until its turn.  (John, 2026-11-13: "instead of panic
--       running them in different directions, lock them to the node and
--       they run with the node, from the closest to the hunter in a chain
--       reaction".  Before that a deer started on a heading of its own for
--       a little over half a second.)
--    2. Its flight is over when the node has stopped and it has come to
--       its place (or after Flight_Max_S, whatever happens).
--    3. A herd in flight is not startled again: only someone within
--       Close_M of one of its deer turns it, the node planning a new way
--       and the deer following, none of them starting afresh.
--    4. With nowhere for the node to flee to (cornered at the edge of its
--       range, or with no dry way out), the herd stays with it, heads up:
--       none bolts by itself (they did, a second or two each, before his
--       words above).
--    5. A deer turns at no more than Turn_Rate (Flight_Turn in flight), and
--       the way it turned aside round something is the way it then faces:
--       it does not flick from heading to heading, step to step.
--    6. A deer left more than Trail_M behind its place does not make
--       straight for it (round a pool or a crag that way lies nowhere): it
--       takes the way the node went, the route the node planned, which the
--       herd keeps after the node has arrived, heading for a point of it
--       Trail_Ahead_M past where it is nearest.  Only the node plans.
--    7. A deer keeps out of water: calm, it steps onto no floor under
--       water at all (Deer_Wade_B rows); in flight, a quarter of a metre
--       (Flight_Wade_B).  One that finds itself deeper may step to water no
--       deeper than it stands in, and, calm, makes for the node itself
--       until it is out.  The node's ways are planned dry the same, its
--       grazing and its flight, and herds are placed on dry ground.
--    8. Water blocks a herd, and it knows (John, 2026-11-13: "let them
--       know that water blocks them"): a place the node cannot get to
--       that dry on the ground within Dry_Reach_M of the stake is not
--       fled to or grazed to at all (Castle.Nav.Plan's Within and Refuse:
--       the walking map keeps pieces of ground for dry going), and the
--       next direction is tried.  (It was made for as far as the bank,
--       after a search of Herd_Budget floors each time.)
--  Set_Scatter (True) is the herds as they were before these: each deer
--  bounding off on a heading of its own for three to six seconds, then back
--  to the node wherever it has got to, startled again every three seconds
--  while someone is near, wading wherever a serf can.  The older reference
--  runs are kept with it (--deer-scatter).
--
--  In spring each grown doe may have a fawn (a herd keeps to Max_In_Herd).
--  Deer grow up by age: a fawn is a doe or a young stag at a year old, a
--  young stag a stag at two.  Main thread only.
package Castle.Herds is

   Max_Herds   : constant := 8;
   Max_Deer    : constant := 64;
   Max_In_Herd : constant := 10;

   Fear_M      : constant := 15.0;   --  someone walking this near a deer startles the herd
   Stalked_M   : constant := 7.0;    --  a hunter stalking, this near
   Near_Stake_M : constant := 32.0;  --  herds keep at least this far from the stake (out of the band's way)
   Range_M     : constant := 70.0;   --  a village hunter's reach, also the old herds' limit
   Feed_M      : constant := 38.0;   --  feeding grounds about each original clearing
   Encounter_M : constant := 30.0;   --  notice a family before people can startle it
   Contacts_Per_Hour : constant := 30.0;  --  once per two real seconds at normal speed
   Arrive_Days : constant := 3.0;    --  every so often two deer wander in to join a herd under Full_Herd
   Full_Herd   : constant := 5;

   --  the herd's flight together, and water (first values; see above)
   Flee_M        : constant := 30.0;  --  how far the node flees
   Flee_Pace     : constant := 5.0;   --  m/s, the node in flight (as they were: 4, and the deer outran it)
   Chain_S       : constant := 0.25;  --  a flight goes down the herd from the deer nearest the danger: each next
                                      --  nearest sets off this long after the one before
   Flight_Max_S  : constant := 30.0;
   Flight_Slow   : constant := 2.0;   --  m/s: the least a deer ahead of its place runs on at
   Keep_Gain     : constant := 1.0;   --  m/s faster for each metre it is behind its place
   Arrive_M      : constant := 2.5;   --  this near its place, the node stopped, its flight is over
   Trail_M       : constant := 8.0;
   Trail_Ahead_M : constant := 3.0;
   Close_M       : constant := 8.0;
   Settle_S      : constant := 3.0;   --  a herd is not startled within this long of the last time
   Turn_Again_S  : constant := 1.5;   --  nor, in flight, turned again within this long
   Turn_Rate     : constant := 2.5;   --  rad/s
   Flight_Turn   : constant := 4.5;
   Deer_Wade_B   : constant := 0;     --  rows of water (quarter metres)
   Flight_Wade_B : constant := 1;
   Herd_Budget   : constant := 40_000;   --  floors a herd's dry way is searched for over, at most
   Dry_Reach_M   : constant := 76.0;     --  a herd's ways are looked for on the ground within this far of the
                                         --  stake and nowhere else (Range_M and a little: every stack any part
                                         --  of which is that near is ground the colony keeps loaded wherever
                                         --  the camera is, so a herd's answer is the same looked at or not)

   procedure Set_Scatter (On : Boolean);
   function Scatter return Boolean;
   --  The herds as they were (see above).  Off unless set; saved.

   --  **A herd is put down only where a deer can walk off** (John,
   --  2026-11-22, with a picture of deer up a spruce: "get stuck in the tree
   --  if they spawn in inside a tree?").  A herd was put on the highest floor
   --  the walking map has at the place drawn for it, and where a trunk two
   --  blocks thick stands that is the trunk's top, among its leaves: of 800
   --  herds put down at 400 stakes round the reference stake, 14 were put
   --  3.6 to 6.4 m up a tree and one on a boulder (colony_run --herd-scan),
   --  all five deer with it, none of which can step down more than a metre.
   --  Now a place is taken only if, stepping as a deer steps (up a step,
   --  down a metre, into no water), ground Leave_M away can be got to from
   --  it; one that fails is passed over for the next drawn, as one in water
   --  is.  So a herd is not put on a tree's top, on a boulder with sides
   --  over a metre, or in a pen.  Set_Walk_Off (False), --herds-anywhere:
   --  as it was.  Not saved: it is how a herd is put down, once.
   Leave_M : constant := 6.0;
   procedure Set_Walk_Off (On : Boolean);
   function Walk_Off return Boolean;
   function Can_Walk_Off (P : Vec3) return Boolean;
   --  That test of the place P, whether the rule is on or not: for the
   --  tools (colony_run --herd-scan counts the deer that cannot).

   type Person is record
      P        : Vec3;
      Stalking : Boolean := False;
      Still    : Boolean := False;   --  it has not moved over the ground in this step
   end record;
   type People is array (Positive range <>) of Person;

   procedure Set_Ground (Within : Castle.Nav.Region);
   --  The ground the herds' ways may be looked for on: the colony's own
   --  (Castle.Colony.Set_Ground_Stacks), told at every step.  The herds as
   --  given an independent home plan on all of it. Legacy groups fleeing
   --  together keep within Dry_Reach_M of the stake.

   --  The colony supplies only frames already going up. Bound encloses
   --  the frame in metres about Centre, or is zero for an open lot.
   --  Ask Drawn_On for the actual walls, including turns and cut corners.
   --  The list starts at 1 and is indexed like Drawn_On. Rebuilt on load.
   type Frame is record
      Centre : Vec3 := (0.0, 0.0, 0.0);
      Bound  : Float := 0.0;
   end record;
   type Frames is array (Positive range <>) of Frame;
   type Frame_Test is access function (K : Positive; X, Y, Margin : Float) return Boolean;
   Wall_Clearance_M : constant := Castle.Deer.Head_Reach_M;
   procedure Set_Frames (List : Frames; Drawn_On : not null Frame_Test)
     with Pre => List'First = 1 and List'Length <= Castle.Nav.Max_Drawn;
   function In_Building (X, Y : Float) return Boolean;
   --  The same bounds for a grazing family before contact and a running deer.

   procedure Open_World (W : Castle.Maps.World; Enabled : Boolean := True);
   --  Survey once, independently of streamed terrain and the settlement.
   --  Modes travel with settlements in saves. Enabled selects fresh games.
   function World_Deer return Boolean;
   function In_Contact (Id : Castle.Deer_Habitat.Site_Id) return Boolean;
   function Home_Of (H : Positive) return Natural;  --  0 for an older herd

   procedure Reset;   --  forget encounters, keep the host's map

   procedure Found (Stake : Vec3; Seed : Castle.Hash.U64);
   --  Mark the beginning of the village hunt. Contact resumes on the first
   --  step with ground. In legacy settlements this places the original pair.

   procedure Step (Dt : Float; Hours : Long_Float; Near : People);
   --  One step of the colony's clock.  Near: everyone who might startle
   --  the deer.  Hours: the game clock (seasons, ages).

   procedure Kill (K : Positive);
   --  Deer K is shot: it is gone from its herd (Castle.Colony keeps the
   --  carcass).

   procedure Scare (Aimed_At, From : Vec3);
   --  Danger at Aimed_At (an arrow loosed), from From (the hunter): the herd
   --  of the deer nearest Aimed_At, within Fear_M, panics away from From.

   ------------------------------------------------------- what there is

   function Herd_Count return Natural;
   function Node (H : Positive) return Vec3;
   function In_Herd (H : Positive) return Natural;
   function Panicked (H : Positive) return Boolean;   --  any of its deer still in panic
   function Frights return Natural;
   --  How many times a herd has been frightened since Reset, by someone
   --  near or by an arrow, whether or not it found a way to flee (checks
   --  and measuring: colony_run --nav-stats).  Not saved.

   function Deer_Slots return Natural;                --  K in 1 .. Deer_Slots for the ones below
   function Alive (K : Positive) return Boolean;
   function Herd_Of (K : Positive) return Natural;
   function Class_Of (K : Positive) return Castle.Deer.Class;
   function Breeding_Doe (K : Positive) return Boolean;   --  alive and old enough to breed
   function Where (K : Positive; Blend : Float := 1.0) return Vec3;
   --  The ground point under it; Blend: how far from the last step to this
   --  (Castle.Colony.Blend), to draw between steps.
   function Doing (K : Positive) return Castle.Deer.Standing_Mode;   --  when it stands
   function In_Panic (K : Positive) return Boolean;
   function Seed_Of (K : Positive) return Castle.Hash.U64;
   function Facing (K : Positive) return Float;

   ------------------------------------------------------- saves

   type Bytes is array (Natural range <>) of Interfaces.Unsigned_8;
   function Save return Bytes;
   procedure Load (B : Bytes; Ok : out Boolean);

end Castle.Herds;
